# bmhost1 NAS shares configuration
{ config, pkgs, lib, inputs, ... }:

let
  networkSpec = inputs.module-library.lib.networkSpec;

  # Common NFS clients for all exports
  nfsClients = [
    { address = networkSpec.vlans.cabled-static.subnet; options = "rw,sync,no_subtree_check,no_root_squash"; }
    { address = networkSpec.vlans.vms.subnet; options = "rw,sync,no_subtree_check,no_root_squash"; }
    { address = networkSpec.vlans.cabled-dhcp.subnet; options = "rw,sync,no_subtree_check,no_root_squash"; }
    { address = networkSpec.wireguard.p2s.network; options = "rw,sync,no_subtree_check,no_root_squash"; }
  ];
in
{
  # Configure Samba shares via module-library smb-server module
  services.smb-server = {
    enable = true;
    serverString = "bmhost1 NAS";
    openFirewall = true;
    enablePerformanceTuning = true;

    shares = {
      backups = {
        path = "/storage/backups";
        comment = "Backup Storage";
        validUsers = "@users";
      };
      data = {
        path = "/storage/data";
        comment = "Data Storage";
        validUsers = "@users";
      };
      media = {
        path = "/storage/media";
        comment = "Media Storage";
        guestOk = true;
      };
    };
  };

  # Configure NFS exports via structured module
  services.nfs-server = {
    enable = true;
    exports = {
      backups = {
        path = "/storage/backups";
        clients = nfsClients;
      };
      data = {
        path = "/storage/data";
        clients = nfsClients;
      };
      media = {
        path = "/storage/media";
        clients = nfsClients;
      };
    };
  };

  # Ensure the andrew user can manage Samba passwords
  # Run 'sudo smbpasswd -a andrew' after deployment to set password
  users.users.andrew.extraGroups = [ "users" ];
}
