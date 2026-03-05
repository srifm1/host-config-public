# Resilience tests for bmhost1
# Tests: Reboot recovery (crash + graceful), network-down boot, network recovery
# VMs: bmhost1, nfs_client
#
# Goal: Validate system fully recovers after power loss / network failure
# Success criteria: Tests build and run, not necessarily pass

{ inputs }:
{ pkgs, lib, ... }:

let
  common = import ./common.nix { inherit lib pkgs inputs; };
in
{
  name = "bmhost1-resilience";

  nodes = {
    bmhost1 = common.mkBmhost1;
    nfs_client = common.mkNfsClient;
  };

  testScript = ''
    from time import sleep

    # ===========================================================================
    # SCENARIO 1: Reboot Recovery (Power Loss Simulation)
    # ===========================================================================

    with subtest("Initial boot and service verification"):
        start_all()
        bmhost1.wait_for_unit("multi-user.target")
        bmhost1.wait_for_unit("nfs-server.service")
        bmhost1.wait_for_unit("samba-smbd.service")
        bmhost1.succeed("exportfs -v | grep -q /storage/media")

    with subtest("Sudden power loss (crash) and recovery"):
        # Simulate power yanked from wall
        bmhost1.crash()
        bmhost1.start()
        bmhost1.wait_for_unit("multi-user.target", timeout=120)
        bmhost1.wait_for_unit("nfs-server.service", timeout=60)
        bmhost1.wait_for_unit("samba-smbd.service", timeout=60)

        # Verify no failed units
        failed = bmhost1.succeed("systemctl --failed --no-legend || true")
        assert failed.strip() == "", f"Failed units after crash: {failed}"

        # Verify functionality restored
        bmhost1.succeed("exportfs -v | grep -q /storage/media")
        bmhost1.succeed("testparm -s 2>/dev/null | grep -q media")

    with subtest("Graceful reboot and recovery"):
        # Clean shutdown then restart
        bmhost1.shutdown()
        bmhost1.start()
        bmhost1.wait_for_unit("multi-user.target", timeout=120)
        bmhost1.wait_for_unit("nfs-server.service", timeout=60)
        bmhost1.wait_for_unit("samba-smbd.service", timeout=60)

        # Verify no failed units
        failed = bmhost1.succeed("systemctl --failed --no-legend || true")
        assert failed.strip() == "", f"Failed units after graceful reboot: {failed}"

        # Verify functionality restored
        bmhost1.succeed("exportfs -v | grep -q /storage/media")

    # ===========================================================================
    # SCENARIO 2: Network Interruption During Operation
    # ===========================================================================
    # NOTE: Can't truly test "boot without network" because block()/unblock()
    # require a running QEMU process. Instead, test network interruption on
    # a running system - this validates the retry/recovery behavior.

    with subtest("Network interruption - services must recover"):
        # Verify services are running
        bmhost1.wait_for_unit("nfs-server.service")
        bmhost1.wait_for_unit("samba-smbd.service")
        nfs_client.wait_for_unit("multi-user.target")

        # Block network (simulate cable unplugged)
        bmhost1.block()
        sleep(5)

        # Console should still work even with network down
        bmhost1.wait_for_unit("getty@tty1.service")

        # Restore network
        bmhost1.unblock()
        sleep(10)

        # Services should still be accessible after network restored
        nfs_client.wait_until_succeeds("showmount -e 10.88.10.50", timeout=60)
        bmhost1.succeed("exportfs -v | grep -q /storage/media")

    # ===========================================================================
    # SCENARIO 3: Network Recovery
    # ===========================================================================

    with subtest("Network failure and recovery with active client"):
        # Ensure clean state - both systems up
        bmhost1.succeed("systemctl is-active nfs-server.service")
        nfs_client.wait_for_unit("multi-user.target")

        # Client mounts and writes
        nfs_client.succeed("mount -t nfs 10.88.10.50:/storage/media /mnt/nfs")
        nfs_client.succeed("echo 'resilience-test-data' > /mnt/nfs/resilience-test.txt")

        # Verify data exists on server
        bmhost1.succeed("cat /storage/media/resilience-test.txt | grep -q 'resilience-test-data'")

        # Network dies
        bmhost1.block()
        sleep(5)

        # Network restored
        bmhost1.unblock()
        sleep(10)

        # Client can still access (NFS should handle reconnection)
        nfs_client.wait_until_succeeds(
            "cat /mnt/nfs/resilience-test.txt | grep -q 'resilience-test-data'",
            timeout=60
        )

        # Clean up
        nfs_client.succeed("umount /mnt/nfs || true")

    print("All bmhost1 resilience tests completed!")
  '';
}
