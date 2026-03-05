# Resilience tests for services1
# Tests: Reboot recovery (crash + graceful), network-down boot, network flapping
# VMs: services1, client
#
# Goal: Validate system fully recovers after power loss / network failure
# Success criteria: Tests build and run, not necessarily pass

{ inputs }:

let
  common = import ./common.nix { inherit inputs; lib = inputs.nixpkgs.lib; pkgs = inputs.nixpkgs.legacyPackages.x86_64-linux; };
in {
  name = "services1-resilience";

  nodes = {
    services1 = common.mkServices1;
    client = common.mkClient;
  };

  testScript = ''
    from time import sleep

    # Helper to check all services are responding
    def verify_all_services(machine, host="localhost"):
        ports = {
            "jellyfin": 8096,
            "sonarr": 8989,
            "radarr": 7878,
            "prowlarr": 9696,
            "jellyseerr": 5055,
            "qbittorrent": 8090,
            "gitea": 3000,
            "traefik": 8080,
        }
        for name, port in ports.items():
            machine.wait_until_succeeds(f"curl -sf http://{host}:{port} || curl -sf http://{host}:{port}/api/", timeout=60)
            print(f"  {name} responding on port {port}")

    # ===========================================================================
    # SCENARIO 1: Reboot Recovery (Power Loss Simulation)
    # ===========================================================================

    with subtest("Initial boot and service verification"):
        start_all()
        services1.wait_for_unit("multi-user.target")

        # Wait for all services
        services1.wait_for_unit("jellyfin.service")
        services1.wait_for_unit("sonarr.service")
        services1.wait_for_unit("radarr.service")
        services1.wait_for_unit("prowlarr.service")
        services1.wait_for_unit("jellyseerr.service")
        services1.wait_for_unit("qbittorrent-nox.service")
        services1.wait_for_unit("gitea.service")
        services1.wait_for_unit("traefik.service")

        # Verify all HTTP endpoints respond
        print("Verifying all services respond after initial boot...")
        verify_all_services(services1)

    with subtest("Sudden power loss (crash) and recovery"):
        # Simulate power yanked from wall
        services1.crash()
        services1.start()
        services1.wait_for_unit("multi-user.target", timeout=120)

        # Verify storage directories exist after crash
        # Note: In tests, jellyfin uses /var/lib/jellyfin due to storage constraints
        services1.succeed("test -d /var/lib/jellyfin")
        services1.succeed("test -d /storage/media")

        # Wait for all services to come back
        services1.wait_for_unit("jellyfin.service", timeout=90)
        services1.wait_for_unit("sonarr.service", timeout=90)
        services1.wait_for_unit("radarr.service", timeout=90)
        services1.wait_for_unit("prowlarr.service", timeout=90)
        services1.wait_for_unit("jellyseerr.service", timeout=90)
        services1.wait_for_unit("qbittorrent-nox.service", timeout=90)
        services1.wait_for_unit("gitea.service", timeout=90)
        services1.wait_for_unit("traefik.service", timeout=90)

        # Verify no failed units
        failed = services1.succeed("systemctl --failed --no-legend || true")
        assert failed.strip() == "", f"Failed units after crash: {failed}"

        # Verify all HTTP endpoints respond
        print("Verifying all services respond after crash recovery...")
        verify_all_services(services1)

    with subtest("Graceful reboot and recovery"):
        # Clean shutdown then restart
        services1.shutdown()
        services1.start()
        services1.wait_for_unit("multi-user.target", timeout=120)

        # Wait for all services
        services1.wait_for_unit("jellyfin.service", timeout=90)
        services1.wait_for_unit("sonarr.service", timeout=90)
        services1.wait_for_unit("traefik.service", timeout=90)

        # Verify no failed units
        failed = services1.succeed("systemctl --failed --no-legend || true")
        assert failed.strip() == "", f"Failed units after graceful reboot: {failed}"

        # Verify HTTP endpoints
        print("Verifying services respond after graceful reboot...")
        verify_all_services(services1)

    # ===========================================================================
    # SCENARIO 2: Network Interruption During Operation
    # ===========================================================================
    # NOTE: Can't truly test "boot without network" because block()/unblock()
    # require a running QEMU process. Instead, test network interruption on
    # a running system - this validates the retry/recovery behavior.

    with subtest("Network interruption - services must recover"):
        # Verify services are running
        services1.wait_for_unit("jellyfin.service")
        services1.wait_for_unit("traefik.service")

        # Console should still work
        services1.wait_for_unit("getty@tty1.service")

        # Block network (simulate cable unplugged)
        services1.block()
        sleep(10)

        # Console should still work during network outage
        services1.succeed("systemctl is-active getty@tty1.service")

        # Restore network
        services1.unblock()
        sleep(15)

        # Services should still be accessible after network restored
        print("Network restored, verifying services respond...")
        verify_all_services(services1)

    # ===========================================================================
    # SCENARIO 3: Network Flapping During Operation
    # ===========================================================================

    with subtest("Network flapping - services must recover"):
        # Ensure clean state - verify services are responding
        client.wait_for_unit("multi-user.target")
        client.wait_until_succeeds("curl -sf http://10.88.20.10:8096", timeout=30)

        print("Services running, simulating network flap...")

        # Network dies
        services1.block()
        sleep(15)  # Let services notice

        # Network restored
        services1.unblock()
        sleep(10)  # Wait for reconnection

        # All services must recover
        print("Network restored, verifying client can reach all services...")
        verify_all_services(client, "10.88.20.10")

    print("All services1 resilience tests completed!")
  '';
}
