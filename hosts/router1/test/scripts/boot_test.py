# Boot and networking initialization tests for router1
# Tests: async boot, WAN DHCP acquisition, VLAN interface creation

from time import sleep

start_all()

# Phase 1: Router boots to multi-user without network
with subtest("Async boot - router reaches multi-user.target"):
    router1.wait_for_unit("multi-user.target", timeout=60)
    status = router1.succeed("systemctl is-active multi-user.target")
    assert status.strip() == "active"

# Phase 2: ISP DHCP server is ready
with subtest("ISP DHCP server ready"):
    isp.wait_for_unit("kea-dhcp4-server.service")
    assert "active" in isp.succeed("systemctl is-active kea-dhcp4-server")

# Phase 3: WAN DHCP acquisition
# Note: In tests, interface renaming is disabled to avoid race conditions
# See: https://github.com/NixOS/nixpkgs/issues/39069
with subtest("WAN DHCP address acquisition"):
    ip = ""
    for i in range(10):
        ip = router1.succeed("ip -j addr show eth1 | jq -r '.[0].addr_info[0].local'").strip()
        if ip.startswith("192"):
            break
        sleep(1.5)
    assert ip.startswith("192"), f"Failed to acquire WAN IP, got: {ip}"

# Phase 4: L3 connectivity
with subtest("Ping ISP gateway"):
    router1.succeed("ping -c 1 192.0.2.1")

# Phase 5: All VLAN interfaces created with correct IPs
with subtest("VLAN interfaces have correct IPs"):
    expected_vlans = {
        "vlan10": "10.88.1.1",
        "vlan11": "10.89.100.1",
        "vlan12": "10.89.110.1",
        "vlan13": "10.89.50.1",
        "vlan14": "10.89.60.1",
        "vlan15": "10.88.100.1",
        "vlan16": "10.88.110.1",
        "vlan17": "10.88.50.1",
        "vlan18": "10.88.60.1",
        "vlan19": "10.88.10.1",
        "vlan20": "10.88.20.1",
    }

    for iface, expected_ip in expected_vlans.items():
        # Wait for interface
        for attempt in range(5):
            exit_code, _ = router1.execute(f"ip link show {iface}")
            if exit_code == 0:
                break
            sleep(2)

        # Check IP
        ip = ""
        for attempt in range(5):
            exit_code, output = router1.execute(
                f"ip -j addr show {iface} | jq -r '.[0].addr_info[0].local // empty'"
            )
            if exit_code == 0:
                ip = output.strip()
                if ip == expected_ip:
                    break
            sleep(2)

        assert ip == expected_ip, f"{iface} expected {expected_ip}, got '{ip}'"
