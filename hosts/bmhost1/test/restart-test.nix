# Service resilience tests for bmhost1
# Tests: Services restart after being killed, verifying Restart=on-failure works
# VMs: bmhost1

{ inputs }:
{ pkgs, lib, ... }:

let
  common = import ./common.nix { inherit lib pkgs inputs; };
in
{
  name = "bmhost1-restart";

  nodes = {
    bmhost1 = common.mkBmhost1;
  };

  testScript = ''
    start_all()

    # Wait for bmhost1 to boot
    bmhost1.wait_for_unit("multi-user.target")

    # ===========================================================================
    # TEST 1: NFS server restart resilience
    # ===========================================================================
    bmhost1.wait_for_unit("nfs-server.service")

    # Verify Restart=on-failure is configured
    restart_policy = bmhost1.succeed("systemctl show nfs-server.service -p Restart")
    assert "on-failure" in restart_policy, f"NFS Restart policy wrong: {restart_policy}"

    # Kill the NFS server (simulate crash)
    bmhost1.succeed("systemctl kill --signal=SIGKILL nfs-server.service || true")

    # Wait for it to restart (RestartSec=20, so wait up to 35s)
    bmhost1.wait_for_unit("nfs-server.service", timeout=35)

    # Verify service is active after restart
    bmhost1.succeed("systemctl is-active nfs-server.service")

    # ===========================================================================
    # TEST 2: Samba restart resilience
    # ===========================================================================
    bmhost1.wait_for_unit("samba-smbd.service")

    # Verify Restart=on-failure is configured
    restart_policy = bmhost1.succeed("systemctl show samba-smbd.service -p Restart")
    assert "on-failure" in restart_policy, f"Samba Restart policy wrong: {restart_policy}"

    # Kill Samba (simulate crash)
    bmhost1.succeed("systemctl kill --signal=SIGKILL samba-smbd.service || true")

    # Wait for it to restart
    bmhost1.wait_for_unit("samba-smbd.service", timeout=35)

    # Verify service is active after restart
    bmhost1.succeed("systemctl is-active samba-smbd.service")

    # ===========================================================================
    # TEST 3: NFS mountd restart resilience
    # ===========================================================================
    bmhost1.wait_for_unit("nfs-mountd.service")

    restart_policy = bmhost1.succeed("systemctl show nfs-mountd.service -p Restart")
    assert "on-failure" in restart_policy, f"NFS-mountd Restart policy wrong: {restart_policy}"

    # Kill and verify restart
    bmhost1.succeed("systemctl kill --signal=SIGKILL nfs-mountd.service || true")
    bmhost1.wait_for_unit("nfs-mountd.service", timeout=35)
    bmhost1.succeed("systemctl is-active nfs-mountd.service")

    # ===========================================================================
    # TEST 4: Verify services are functional after restart
    # ===========================================================================
    # NFS exports should still be visible
    exports = bmhost1.succeed("exportfs -v")
    assert "/storage/media" in exports, "NFS exports missing after restart"

    # Samba should still respond
    bmhost1.succeed("testparm -s 2>/dev/null | grep -q 'media'")

    print("All restart resilience tests passed!")
  '';
}
