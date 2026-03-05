# NFS functionality tests for bmhost1
# Tests: Client can mount NFS exports, read/write files through NFS
# VMs: bmhost1, nfs_client

{ inputs }:
{ pkgs, lib, ... }:

let
  common = import ./common.nix { inherit lib pkgs inputs; };
in
{
  name = "bmhost1-nfs";

  nodes = {
    bmhost1 = common.mkBmhost1;
    nfs_client = common.mkNfsClient;
  };

  testScript = ''
    start_all()

    # Wait for bmhost1 services
    bmhost1.wait_for_unit("multi-user.target")
    bmhost1.wait_for_unit("nfs-server.service")

    # Wait for client
    nfs_client.wait_for_unit("multi-user.target")

    # Verify NFS exports are available from the server
    exports = bmhost1.succeed("exportfs -v")
    assert "/storage/media" in exports, "media export not visible"

    # Test: Client can see NFS exports via showmount
    nfs_client.wait_until_succeeds("showmount -e 10.88.10.50", timeout=30)
    showmount_output = nfs_client.succeed("showmount -e 10.88.10.50")
    assert "/storage/media" in showmount_output, "media export not in showmount"

    # Test: Client can mount NFS export
    nfs_client.succeed("mount -t nfs 10.88.10.50:/storage/media /mnt/nfs")
    nfs_client.succeed("mountpoint /mnt/nfs")

    # Test: Write a file through NFS
    nfs_client.succeed("echo 'NFS test content' > /mnt/nfs/test-file.txt")

    # Test: Read the file back through NFS
    content = nfs_client.succeed("cat /mnt/nfs/test-file.txt")
    assert "NFS test content" in content, "File content mismatch"

    # Verify file exists on server side
    server_content = bmhost1.succeed("cat /storage/media/test-file.txt")
    assert "NFS test content" in server_content, "File not visible on server"

    # Test: Unmount cleanly
    nfs_client.succeed("umount /mnt/nfs")
    nfs_client.succeed("test ! -f /mnt/nfs/test-file.txt")  # Should not be accessible after unmount
  '';
}
