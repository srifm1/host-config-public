# Firewall tests for router1
# Tests: nftables rules, zone sets, NAT, traffic flow between zones

from time import sleep

INFRA_IP = "10.88.1.50"


def wait_for_dhcp(machine, interface, expected_prefix, timeout=45):
    """Wait for a machine to get a DHCP lease on the specified interface"""
    for i in range(timeout):
        exit_code, output = machine.execute(
            f"ip -j addr show {interface} | jq -r '.[0].addr_info[] | select(.family==\"inet\") | .local // empty'"
        )
        ip = output.strip() if exit_code == 0 else ""
        if ip and ip.startswith(expected_prefix):
            return ip
        if i > 0 and i % 10 == 0:
            machine.execute(f"networkctl reconfigure {interface}")
        sleep(1)
    return ""


start_all()

# Wait for router to be fully up
router1.wait_for_unit("multi-user.target", timeout=60)

# =========================================================================
# FIREWALL CONFIGURATION TESTS
# =========================================================================

with subtest("nftables service running"):
    router1.wait_for_unit("nftables.service", timeout=30)
    status = router1.succeed("systemctl is-active nftables")
    assert status.strip() == "active"

with subtest("Filter and NAT tables exist"):
    output = router1.succeed("nft list tables")
    assert "inet filter" in output
    assert "ip nat" in output

with subtest("Zone sets populated correctly"):
    # Infra zone
    infra_set = router1.succeed("nft list set inet filter infra_ifs")
    assert "vlan10" in infra_set
    assert "vlan19" in infra_set
    assert "vlan20" in infra_set

    # Trusted client zone (includes wg-p2s per production config)
    trusted_set = router1.succeed("nft list set inet filter trusted_client_ifs")
    assert "vlan15" in trusted_set
    assert "vlan17" in trusted_set
    assert "wg-p2s" in trusted_set, "wg-p2s should be in trusted_client_ifs"

    # Client zone
    client_set = router1.succeed("nft list set inet filter client_ifs")
    assert "vlan11" in client_set
    assert "vlan13" in client_set

    # IoT zone
    iot_set = router1.succeed("nft list set inet filter iot_ifs")
    assert "vlan12" in iot_set
    assert "vlan14" in iot_set
    assert "vlan16" in iot_set
    assert "vlan18" in iot_set

with subtest("DHCP interfaces set populated"):
    dhcp_set = router1.succeed("nft list set inet filter dhcp_ifs")
    assert "vlan10" in dhcp_set
    assert "vlan11" in dhcp_set
    assert "vlan12" in dhcp_set
    assert "vlan13" in dhcp_set
    assert "vlan14" in dhcp_set

with subtest("NAT masquerade rules exist"):
    nat_rules = router1.succeed("nft list table ip nat")
    assert "masquerade" in nat_rules
    assert "10.88.0.0/16" in nat_rules
    assert "10.89.0.0/16" in nat_rules

with subtest("Input chain has drop policy"):
    input_chain = router1.succeed("nft list chain inet filter input")
    assert "policy drop" in input_chain

with subtest("Forward chain has drop policy"):
    forward_chain = router1.succeed("nft list chain inet filter forward")
    assert "policy drop" in forward_chain

with subtest("Connection tracking enabled"):
    input_chain = router1.succeed("nft list chain inet filter input")
    assert "ct state established,related accept" in input_chain

with subtest("WAN interface exists"):
    # Note: In tests, interface renaming is disabled to avoid race conditions
    # See: https://github.com/NixOS/nixpkgs/issues/39069
    # So WAN interface is eth1, not wan
    wan_found = False
    for _ in range(30):
        exit_code, output = router1.execute("ip link show eth1")
        if exit_code == 0:
            wan_found = True
            break
        sleep(1)
    assert wan_found, "WAN interface (eth1) not found after 30 seconds"

# =========================================================================
# TRAFFIC FLOW TESTS
# =========================================================================

with subtest("Infra can reach client zone"):
    infra_host.wait_for_unit("multi-user.target", timeout=60)
    client_ip = wait_for_dhcp(client_host, "vlan11", "10.89.100.")
    assert client_ip, "Client has no IPv4 on vlan11"
    infra_host.succeed(f"ping -c 1 -W 2 {client_ip}")

with subtest("Infra can reach IoT zone"):
    iot_ip = wait_for_dhcp(iot_host, "vlan12", "10.89.110.")
    assert iot_ip, "IoT host has no IPv4 on vlan12"
    infra_host.succeed(f"ping -c 1 -W 2 {iot_ip}")

with subtest("Client can reach WAN"):
    for attempt in range(15):
        exit_code, output = client_host.execute("ip route show default | grep -q via")
        if exit_code == 0:
            break
        sleep(1)
    client_host.succeed("ping -c 1 -W 2 192.0.2.1")

with subtest("Client can reach infra on allowed port 8443"):
    infra_host.wait_for_unit("test-service-allowed.service")
    client_host.succeed(f"nc -z -w 2 {INFRA_IP} 8443")

with subtest("Client CANNOT reach infra on blocked port 9999"):
    infra_host.wait_for_unit("test-service-blocked.service")
    exit_code, output = client_host.execute(f"nc -z -w 2 {INFRA_IP} 9999")
    assert exit_code != 0, "Client should NOT reach infra port 9999"

with subtest("IoT can reach WAN"):
    for i in range(45):
        exit_code, output = iot_host.execute("ip route show default | grep -q via")
        if exit_code == 0:
            break
        if i > 0 and i % 10 == 0:
            iot_host.execute("networkctl reconfigure vlan12")
        sleep(1)
    iot_host.succeed("ping -c 1 -W 2 192.0.2.1")

with subtest("IoT CANNOT reach infra (isolation)"):
    exit_code, output = iot_host.execute(f"ping -c 1 -W 2 {INFRA_IP}")
    assert exit_code != 0, "IoT should NOT reach infra"
