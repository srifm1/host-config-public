# SMB functionality tests for bmhost1
# Tests: Client can access SMB shares, list shares, read/write files
# VMs: bmhost1, smb_client

{ inputs }:
{ pkgs, lib, ... }:

let
  common = import ./common.nix { inherit lib pkgs inputs; };
in
{
  name = "bmhost1-smb";

  nodes = {
    bmhost1 = common.mkBmhost1;
    smb_client = common.mkSmbClient;
  };

  testScript = ''
    start_all()

    # Wait for bmhost1 services
    bmhost1.wait_for_unit("multi-user.target")
    bmhost1.wait_for_unit("samba-smbd.service")

    # Wait for client
    smb_client.wait_for_unit("multi-user.target")

    # Verify Samba is running on server
    bmhost1.succeed("systemctl is-active samba-smbd.service")

    # Create a test file on server for reading
    bmhost1.succeed("echo 'SMB test from server' > /storage/media/server-file.txt")

    # Test: Client can list shares (guest access)
    smb_client.wait_until_succeeds(
        "smbclient -L //10.88.10.50 -N 2>&1 | grep -i media",
        timeout=30
    )

    # Test: Client can connect to media share (guest access)
    smb_client.succeed(
        "smbclient //10.88.10.50/media -N -c 'ls' 2>&1 | grep -q server-file.txt"
    )

    # Test: Client can read file from share
    content = smb_client.succeed(
        "smbclient //10.88.10.50/media -N -c 'get server-file.txt -' 2>/dev/null"
    )
    assert "SMB test from server" in content, "Could not read file content"

    # Test: Client can write file to share
    smb_client.succeed(
        "echo 'SMB test from client' | smbclient //10.88.10.50/media -N -c 'put - client-file.txt' 2>/dev/null"
    )

    # Verify file was written on server
    bmhost1.succeed("test -f /storage/media/client-file.txt")
    server_content = bmhost1.succeed("cat /storage/media/client-file.txt")
    assert "SMB test from client" in server_content, "Client file not on server"

    # Verify firewall allows SMB (port 445)
    # Since we disabled firewall in test, just verify the service is accessible
    smb_client.succeed("nc -zv 10.88.10.50 445")
  '';
}
