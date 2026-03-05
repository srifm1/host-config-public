# DHCP service tests for router1
# Tests: Kea DHCP4 service, lease acquisition, DHCP options

from time import sleep

start_all()

# Wait for router to be fully up
router1.wait_for_unit("multi-user.target", timeout=60)

with subtest("Kea DHCP4 service running"):
    router1.wait_for_unit("kea-dhcp4-server.service", timeout=30)
    status = router1.succeed("systemctl is-active kea-dhcp4-server.service")
    assert status.strip() == "active"

with subtest("Kea process running"):
    output = router1.succeed("pgrep -a kea-dhcp4")
    assert "kea-dhcp4" in output

with subtest("Client acquires DHCP lease on VLAN 11"):
    client_host.wait_for_unit("multi-user.target", timeout=60)
    client_host.execute("networkctl reconfigure vlan11")

    lease_acquired = False
    for attempt in range(15):
        exit_code, output = client_host.execute(
            "ip -j addr show vlan11 | jq -r '.[0].addr_info[] | select(.family==\"inet\") | .local // empty'"
        )
        if exit_code == 0 and output.strip():
            ip = output.strip()
            if ip.startswith("10.89.100."):
                lease_acquired = True
                break
        sleep(2)

    assert lease_acquired, f"Failed to acquire DHCP lease, last output: {output}"

with subtest("DHCP options received (router, DNS)"):
    # Check default route
    routes = client_host.succeed("ip route show default")
    assert "via 10.89.100.1" in routes

    # Check DNS was configured
    dns_status = client_host.succeed("resolvectl dns vlan11")
    assert "10.89.100.1" in dns_status

with subtest("Client can ping router gateway"):
    client_host.succeed("ping -c 2 10.89.100.1")

with subtest("Client DNS resolution via DHCP server"):
    result = client_host.succeed("dig +short @10.89.100.1 services.example.net A")
    assert result.strip() == "10.88.20.10", f"DNS resolution failed, got: {result.strip()}"
