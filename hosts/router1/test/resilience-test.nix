# Resilience tests for router1
# Tests: Reboot recovery (crash + graceful), WAN-down boot, WAN flapping
# VMs: router1, isp, vpn_server, client_host
#
# Goal: Validate router fully recovers after power loss / WAN failure
# Success criteria: All services including OpenVPN recover after crash

{ inputs }:
{ pkgs, lib, ... }:

let
  common = import ./common.nix { inherit lib pkgs inputs; };
  ovpnKeys = common.ovpnKeys;
in
{
  name = "router1-resilience";

  nodes = {
    # Override router1 to point at test VPN server with credentials
    router1 = { config, pkgs, lib, ... }: {
      imports = [ common.mkRouter ];

      # Override OpenVPN config to connect to test server
      services.openvpn.servers.provider = lib.mkForce {
        autoStart = true;
        config = ''
          client
          dev tun0
          dev-type tun
          proto udp
          remote 192.0.2.200 1194
          resolv-retry infinite
          nobind
          persist-key
          persist-tun
          ca /etc/openvpn/test-ca.crt
          auth-user-pass /etc/openvpn/credentials
          verb 3
        '';
      };

      # Provide CA cert and credentials
      environment.etc."openvpn/test-ca.crt".text = ovpnKeys.ca.cert;
      environment.etc."openvpn/credentials".text = ''
        testuser
        testpass
      '';
    };

    isp = common.mkIsp;
    vpn_server = common.mkVpnServer;
    client_host = common.mkClientHost;
  };

  testScript = ''
    from time import sleep

    # Helper: verify VLAN interfaces have expected IPs
    def verify_vlan_ips(machine):
        expected = {
            "vlan10": "10.88.1.1",
            "vlan11": "10.89.100.1",
            "vlan12": "10.89.110.1",
            "vlan19": "10.88.10.1",
            "vlan20": "10.88.20.1",
        }
        for iface, expected_ip in expected.items():
            ip = machine.succeed(f"ip -j addr show {iface} 2>/dev/null | jq -r '.[0].addr_info[0].local // empty'").strip()
            assert ip == expected_ip, f"{iface} expected {expected_ip}, got {ip}"
            print(f"  {iface}: {ip} OK")

    # Helper: verify key services are running
    def verify_services(machine):
        services = [
            "nftables.service",
            "systemd-networkd.service",
            "kea-dhcp4-server.service",
            "unbound.service",
            "openvpn-provider.service",
        ]
        for svc in services:
            status = machine.succeed(f"systemctl is-active {svc}").strip()
            assert status == "active", f"{svc} is {status}, expected active"
            print(f"  {svc}: active")

    # ===========================================================================
    # SCENARIO 1: Reboot Recovery (Power Loss Simulation)
    # ===========================================================================

    with subtest("Initial boot and service verification"):
        start_all()
        router1.wait_for_unit("multi-user.target")

        # Wait for ISP DHCP and VPN server
        isp.wait_for_unit("kea-dhcp4-server.service")
        vpn_server.wait_for_unit("openvpn-server.service")

        # Wait for WAN DHCP acquisition
        router1.wait_until_succeeds(
            "ip -j addr show eth1 | jq -r '.[0].addr_info[0].local' | grep -q '^192'",
            timeout=60
        )

        print("Verifying VLAN interfaces...")
        verify_vlan_ips(router1)

        print("Verifying services...")
        verify_services(router1)

    with subtest("Sudden power loss (crash) and recovery"):
        # Simulate power yanked from wall
        router1.crash()
        router1.start()
        router1.wait_for_unit("multi-user.target", timeout=120)

        # Re-acquire WAN DHCP
        router1.wait_until_succeeds(
            "ip -j addr show eth1 | jq -r '.[0].addr_info[0].local' | grep -q '^192'",
            timeout=60
        )

        # Verify no failed units
        failed = router1.succeed("systemctl --failed --no-legend || true")
        assert failed.strip() == "", f"Failed units after crash: {failed}"

        print("Verifying VLAN interfaces after crash...")
        verify_vlan_ips(router1)

        print("Verifying services after crash...")
        verify_services(router1)

        # Verify internal services work (wait for DNS to be ready after crash recovery)
        # router.example.net -> 10.88.20.1 (Router's VM VLAN address per internal-dns.nix)
        router1.wait_until_succeeds(
            "dig @127.0.0.1 router.example.net +short | grep -q '10.88.20.1'",
            timeout=30
        )

    with subtest("Graceful reboot and recovery"):
        # Clean shutdown then restart
        router1.shutdown()
        router1.start()
        router1.wait_for_unit("multi-user.target", timeout=120)

        # Re-acquire WAN DHCP
        router1.wait_until_succeeds(
            "ip -j addr show eth1 | jq -r '.[0].addr_info[0].local' | grep -q '^192'",
            timeout=60
        )

        # Verify no failed units
        failed = router1.succeed("systemctl --failed --no-legend || true")
        assert failed.strip() == "", f"Failed units after graceful reboot: {failed}"

        print("Verifying services after graceful reboot...")
        verify_services(router1)

    # ===========================================================================
    # SCENARIO 2: WAN Interruption During Operation
    # ===========================================================================
    # NOTE: Can't truly test "boot without WAN" because block()/unblock()
    # require a running QEMU process. Instead, test WAN interruption on
    # a running system - this validates ISP outage handling.

    with subtest("WAN interruption - internal services must continue"):
        # Verify services are running
        verify_services(router1)

        # Block WAN (simulate ISP outage)
        router1.block()
        sleep(5)

        # Console should still work
        router1.wait_for_unit("getty@tty1.service")

        # Internal services should continue working during WAN outage
        router1.succeed("dig @127.0.0.1 router.example.net +short | grep -q '10.88.20.1'")
        router1.succeed("systemctl is-active kea-dhcp4-server.service")

        # Internal VLANs should remain configured
        verify_vlan_ips(router1)

        # Restore WAN
        router1.unblock()
        sleep(10)

        # WAN DHCP should reacquire
        router1.wait_until_succeeds(
            "ip -j addr show eth1 | jq -r '.[0].addr_info[0].local' | grep -q '^192'",
            timeout=60
        )

        print("WAN restored after outage")

    # ===========================================================================
    # SCENARIO 3: WAN Flapping (ISP Outage During Operation)
    # ===========================================================================

    with subtest("WAN flapping - must recover"):
        # Ensure clean state
        router1.wait_until_succeeds(
            "ip -j addr show eth1 | jq -r '.[0].addr_info[0].local' | grep -q '^192'",
            timeout=30
        )

        # Verify client can get DHCP before flap
        client_host.wait_for_unit("multi-user.target")
        client_host.wait_until_succeeds(
            "ip -j addr show vlan11 | jq -r '.[0].addr_info[0].local' | grep -q '^10.89.100'",
            timeout=60
        )

        print("WAN and client operational, simulating WAN flap...")

        # WAN dies (ISP outage)
        router1.block()
        sleep(15)

        # Internal services should still work during outage
        router1.succeed("dig @127.0.0.1 router.example.net +short | grep -q '10.88.20.1'")

        # DHCP should still work for internal clients
        # (already have lease, but Kea should still be running)
        router1.succeed("systemctl is-active kea-dhcp4-server.service")

        # WAN restored
        router1.unblock()
        sleep(10)

        # WAN DHCP should reacquire
        router1.wait_until_succeeds(
            "ip -j addr show eth1 | jq -r '.[0].addr_info[0].local' | grep -q '^192'",
            timeout=120
        )

        # Verify NAT/routing resumes - client should be able to reach ISP
        # (ISP's IP is 192.0.2.1)
        client_host.wait_until_succeeds("ping -c1 192.0.2.1", timeout=60)

        print("WAN recovered, NAT/routing working")

    print("All router1 resilience tests completed!")
  '';
}
