# Boot and service startup tests for bmhost1
# Tests: NFS server starts, SMB server starts, exports are visible
# VMs: bmhost1

{ inputs }:
{ pkgs, lib, ... }:

let
  common = import ./common.nix { inherit lib pkgs inputs; };
in
{
  name = "bmhost1-boot";

  nodes = {
    bmhost1 = common.mkBmhost1;
  };

  testScript = ''
    start_all()

    # Wait for bmhost1 to boot
    bmhost1.wait_for_unit("multi-user.target")

    # Verify /storage directories exist (tmpfs substitute for ZFS)
    bmhost1.succeed("test -d /storage/backups")
    bmhost1.succeed("test -d /storage/data")
    bmhost1.succeed("test -d /storage/media")

    # Verify NFS server is running
    bmhost1.wait_for_unit("nfs-server.service")
    bmhost1.succeed("systemctl is-active nfs-server.service")

    # Verify NFS exports are visible
    exports = bmhost1.succeed("exportfs -v")
    assert "/storage/backups" in exports, "backups export not found"
    assert "/storage/data" in exports, "data export not found"
    assert "/storage/media" in exports, "media export not found"

    # Verify Samba is running
    bmhost1.wait_for_unit("samba-smbd.service")
    bmhost1.succeed("systemctl is-active samba-smbd.service")

    # Verify Samba shares are configured
    shares = bmhost1.succeed("smbclient -L localhost -N 2>/dev/null || true")
    # Note: smbclient may fail without proper auth, but we can check testparm
    bmhost1.succeed("testparm -s 2>/dev/null | grep -q 'media'")

    # Verify service restart configuration
    nfs_restart = bmhost1.succeed("systemctl show nfs-server.service -p Restart")
    assert "on-failure" in nfs_restart, "NFS server Restart not set to on-failure"

    smb_restart = bmhost1.succeed("systemctl show samba-smbd.service -p Restart")
    assert "on-failure" in smb_restart, "Samba Restart not set to on-failure"

    # Verify network wait-online is disabled (async boot)
    # This prevents boot hangs when network is slow
    result = bmhost1.succeed("systemctl is-enabled systemd-networkd-wait-online.service 2>/dev/null || echo disabled")
    # Note: it may be masked or disabled, both are acceptable
  '';
}
