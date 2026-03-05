# DNS service tests for router1
# Tests: Unbound service, internal DNS resolution, reverse DNS, cache

start_all()

# Wait for router to be fully up
router1.wait_for_unit("multi-user.target", timeout=60)

with subtest("Unbound service running"):
    router1.wait_for_unit("unbound.service", timeout=30)
    status = router1.succeed("systemctl is-active unbound.service")
    assert status.strip() == "active"

with subtest("Unbound listening on UDP/TCP 53"):
    output = router1.succeed("ss -ulnp | grep ':53 '")
    assert "unbound" in output
    output = router1.succeed("ss -tlnp | grep ':53 '")
    assert "unbound" in output

with subtest("Internal DNS forward lookup"):
    test_records = [
        ("services.example.net", "10.88.20.10"),
        ("bmhost1.example.net", "10.88.1.50"),
        ("router.example.net", "10.88.20.1"),
    ]
    for hostname, expected_ip in test_records:
        result = router1.succeed(f"dig +short @127.0.0.1 {hostname} A")
        assert result.strip() == expected_ip, f"Expected {hostname} -> {expected_ip}, got {result.strip()}"

with subtest("Internal DNS reverse lookup"):
    test_records = [
        ("10.88.20.10", "services.example.net."),
        ("10.88.1.50", "bmhost1.example.net."),
    ]
    for ip, expected_hostname in test_records:
        result = router1.succeed(f"dig +short @127.0.0.1 -x {ip}")
        assert result.strip() == expected_hostname, f"Expected PTR {ip} -> {expected_hostname}, got {result.strip()}"

with subtest("Router VLAN gateway DNS records"):
    test_records = [
        ("router-infra.example.net", "10.88.1.1"),
        ("router-servers.example.net", "10.88.10.1"),
        ("router-vms.example.net", "10.88.20.1"),
    ]
    for hostname, expected_ip in test_records:
        result = router1.succeed(f"dig +short @127.0.0.1 {hostname} A")
        assert result.strip() == expected_ip, f"Expected {hostname} -> {expected_ip}, got {result.strip()}"

with subtest("DNS cache working"):
    router1.succeed("dig @127.0.0.1 services.example.net")
    stats = router1.succeed("unbound-control stats_noreset")
    assert "total.num.queries" in stats

with subtest("Wildcard subdomain redirect for services"):
    # *.services.example.net should resolve to the services1 IP (10.88.20.10)
    # This validates the redirect zone in unbound config
    result = router1.succeed("dig +short @127.0.0.1 random.services.example.net A")
    assert result.strip() == "10.88.20.10", \
        f"Expected random.services.example.net -> 10.88.20.10, got {result.strip()}"

    result = router1.succeed("dig +short @127.0.0.1 traefik.services.example.net A")
    assert result.strip() == "10.88.20.10", \
        f"Expected traefik.services.example.net -> 10.88.20.10, got {result.strip()}"

with subtest("Router uses local DNS, not ISP-pushed servers (useDns=false)"):
    # The router should use 127.0.0.1 for DNS, not ISP DNS servers
    # This validates the useDns = false setting on the WAN interface
    resolv = router1.succeed("cat /etc/resolv.conf")
    assert "127.0.0.1" in resolv, \
        f"Router should use 127.0.0.1 for DNS, resolv.conf: {resolv}"

    # Verify no ISP DNS servers leaked in (192.0.2.x range)
    assert "192.0.2" not in resolv, \
        f"ISP DNS should not appear in resolv.conf: {resolv}"
