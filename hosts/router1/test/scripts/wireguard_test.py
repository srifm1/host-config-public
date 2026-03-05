# WireGuard VPN tests for router1
# Tests: P2S tunnel, S2S tunnel, VPN zone access levels, isolation

from time import sleep


def wait_for_interface(machine, interface, timeout=30):
    """Wait for a network interface to exist"""
    for _ in range(timeout):
        exit_code, _ = machine.execute(f"ip link show {interface}")
        if exit_code == 0:
            return True
        sleep(1)
    return False


def get_router_wan_ip():
    """Get router's actual WAN IP (from DHCP)
    Note: In tests, interface renaming is disabled to avoid race conditions.
    See: https://github.com/NixOS/nixpkgs/issues/39069
    So WAN interface is eth1, not wan.
    """
    for _ in range(30):
        output = router1.succeed(
            "ip -j addr show eth1 | jq -r '[.[0].addr_info[] | select(.family==\"inet\")][0].local // empty'"
        ).strip()
        if output.startswith("192.0.2."):
            return output
        sleep(1)
    return ""


def update_peer_endpoint(client, interface, new_ip, port):
    """Update WireGuard peer endpoint to correct router IP"""
    pubkey = client.succeed(f"wg show {interface} peers | head -1").strip()
    if pubkey:
        client.succeed(f"wg set {interface} peer {pubkey} endpoint {new_ip}:{port}")


def wait_for_tunnel(machine, interface, timeout=30):
    """Wait for WireGuard tunnel to establish handshake"""
    for _ in range(timeout):
        exit_code, _ = machine.execute(
            f"wg show {interface} | grep -q 'latest handshake'"
        )
        if exit_code == 0:
            return True
        sleep(1)
    return False


start_all()

# Wait for router and ISP to be up
router1.wait_for_unit("multi-user.target", timeout=60)
isp.wait_for_unit("kea-dhcp4-server.service")

# =========================================================================
# WIREGUARD SERVICE TESTS
# =========================================================================

with subtest("WireGuard interfaces exist"):
    assert wait_for_interface(router1, "wg-p2s", 30), "wg-p2s interface not created"
    assert wait_for_interface(router1, "wg-s2s", 30), "wg-s2s interface not created"

with subtest("WireGuard interfaces have correct IPs"):
    wait_for_interface(router1, "wg-p2s", 30)
    wait_for_interface(router1, "wg-s2s", 30)

    p2s_ip = router1.succeed("ip -j addr show wg-p2s | jq -r '.[0].addr_info[0].local'")
    assert p2s_ip.strip() == "10.77.100.1"

    s2s_ip = router1.succeed("ip -j addr show wg-s2s | jq -r '.[0].addr_info[0].local'")
    assert s2s_ip.strip() == "10.77.200.1"

with subtest("WireGuard listening on UDP ports"):
    wait_for_interface(router1, "wg-p2s", 30)
    output = router1.succeed("ss -ulnp | grep -E '51820|51821'")
    assert "51820" in output
    assert "51821" in output

with subtest("Firewall allows WireGuard ports from WAN"):
    rules = router1.succeed("nft list chain inet filter input")
    assert "51820" in rules
    assert "51821" in rules

with subtest("VPN and trusted zone interface sets exist"):
    # P2S is in trusted-client zone (not a separate vpn-client zone)
    trusted_set = router1.succeed("nft list set inet filter trusted_client_ifs")
    assert "wg-p2s" in trusted_set, "wg-p2s should be in trusted_client_ifs set"

    # S2S is in vpn-infra zone
    infra_set = router1.succeed("nft list set inet filter vpn_infra_ifs")
    assert "wg-s2s" in infra_set

# =========================================================================
# P2S (POINT-TO-SITE) TESTS
# =========================================================================

with subtest("P2S tunnel establishment"):
    wait_for_interface(router1, "wg-p2s", 30)
    router_ip = get_router_wan_ip()
    assert router_ip, "Router has no WAN IP"

    wait_for_interface(wg_p2s_client, "wg0", 30)
    wg_p2s_client.succeed(f"ping -c 1 -W 5 {router_ip}")
    update_peer_endpoint(wg_p2s_client, "wg0", router_ip, 51820)
    wg_p2s_client.execute("ping -c 1 -W 5 10.77.100.1")
    assert wait_for_tunnel(wg_p2s_client, "wg0"), "WireGuard handshake not established"

with subtest("P2S can ping router VPN gateway"):
    router_ip = get_router_wan_ip()
    wait_for_interface(wg_p2s_client, "wg0", 30)
    update_peer_endpoint(wg_p2s_client, "wg0", router_ip, 51820)
    wg_p2s_client.succeed("ping -c 2 -W 5 10.77.100.1")

with subtest("P2S CAN ping internal network (trusted-client zone)"):
    router_ip = get_router_wan_ip()
    wait_for_interface(wg_p2s_client, "wg0", 30)
    update_peer_endpoint(wg_p2s_client, "wg0", router_ip, 51820)
    infra_host.wait_for_unit("multi-user.target")
    wg_p2s_client.succeed("ping -c 2 -W 5 10.88.1.50")

with subtest("P2S can resolve internal DNS"):
    router_ip = get_router_wan_ip()
    wait_for_interface(wg_p2s_client, "wg0", 30)
    update_peer_endpoint(wg_p2s_client, "wg0", router_ip, 51820)
    result = wg_p2s_client.succeed("dig +short @10.77.100.1 services.example.net A")
    assert result.strip() == "10.88.20.10"

with subtest("P2S can reach port 8443 on infra (trusted-client, full access)"):
    router_ip = get_router_wan_ip()
    wait_for_interface(wg_p2s_client, "wg0", 30)
    update_peer_endpoint(wg_p2s_client, "wg0", router_ip, 51820)
    infra_host.wait_for_unit("test-service-allowed.service")
    wg_p2s_client.succeed("nc -z -w 5 10.88.1.50 8443")

with subtest("P2S can reach ANY port on infra (trusted-client, full access)"):
    router_ip = get_router_wan_ip()
    wait_for_interface(wg_p2s_client, "wg0", 30)
    update_peer_endpoint(wg_p2s_client, "wg0", router_ip, 51820)
    infra_host.wait_for_unit("test-service-blocked.service")
    wg_p2s_client.succeed("nc -z -w 5 10.88.1.50 9999")

# =========================================================================
# S2S (SITE-TO-SITE) TESTS
# =========================================================================

with subtest("S2S tunnel establishment"):
    wait_for_interface(router1, "wg-s2s", 30)
    router_ip = get_router_wan_ip()
    assert router_ip, "Router has no WAN IP"

    wait_for_interface(wg_s2s_peer, "wg0", 30)
    update_peer_endpoint(wg_s2s_peer, "wg0", router_ip, 51821)
    wg_s2s_peer.execute("ping -c 1 -W 5 10.77.200.1")
    assert wait_for_tunnel(wg_s2s_peer, "wg0"), "S2S WireGuard handshake not established"

with subtest("S2S can ping router VPN gateway"):
    router_ip = get_router_wan_ip()
    wait_for_interface(wg_s2s_peer, "wg0", 30)
    update_peer_endpoint(wg_s2s_peer, "wg0", router_ip, 51821)
    wg_s2s_peer.succeed("ping -c 2 -W 5 10.77.200.1")

with subtest("S2S can reach infra (full access)"):
    router_ip = get_router_wan_ip()
    wait_for_interface(wg_s2s_peer, "wg0", 30)
    update_peer_endpoint(wg_s2s_peer, "wg0", router_ip, 51821)
    infra_host.wait_for_unit("multi-user.target")
    wg_s2s_peer.succeed("ping -c 2 -W 5 10.88.1.50")

with subtest("S2S has infra-level access (ANY port)"):
    router_ip = get_router_wan_ip()
    wait_for_interface(wg_s2s_peer, "wg0", 30)
    update_peer_endpoint(wg_s2s_peer, "wg0", router_ip, 51821)
    infra_host.wait_for_unit("test-service-blocked.service")
    wg_s2s_peer.succeed("nc -z -w 5 10.88.1.50 9999")

with subtest("Bidirectional: infra can reach S2S peer"):
    router_ip = get_router_wan_ip()
    wait_for_interface(wg_s2s_peer, "wg0", 30)
    update_peer_endpoint(wg_s2s_peer, "wg0", router_ip, 51821)
    wg_s2s_peer.succeed("ping -c 1 -W 5 10.77.200.1")
    wait_for_tunnel(wg_s2s_peer, "wg0")
    infra_host.succeed("ping -c 2 -W 5 10.77.200.2")
