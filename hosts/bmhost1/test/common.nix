# Common node definitions for bmhost1 tests
# Shared between all test files to avoid duplication
#
# NOTE: ZFS cannot be tested in VMs - pool import requires real block devices.
# Tests use tmpfs for /storage instead.

{ lib, pkgs, inputs }:

let
  testMocks = import ../../../test-lib/mocks.nix { inherit lib; };
in
{
  # ===========================================================================
  # BMHOST1 NODE (simplified for testing - no ZFS, uses tmpfs)
  # ===========================================================================
  mkBmhost1 = { config, pkgs, lib, ... }@moduleArgs: {
    imports = [
      testMocks.hmMock
      testMocks.identityMock
      testMocks.commonTestOverrides
    ];

    # Basic host configuration
    networking.hostName = "bmhost1";
    networking.hostId = "14836d09";  # Required for ZFS (even if not using it in tests)

    # Test VM settings
    virtualisation = {
      memorySize = 1024;
      cores = 2;
      interfaces = {
        eth1.vlan = 1;  # Server network (VLAN 19 equivalent)
      };
    };

    # Basic networking
    networking.useNetworkd = true;
    networking.useDHCP = false;
    networking.firewall.enable = false;

    systemd.network = {
      enable = true;
      networks."10-eth1" = {
        matchConfig.Name = "eth1";
        address = [ "10.88.10.50/24" ];
        networkConfig.ConfigureWithoutCarrier = true;
      };
    };

    systemd.network.wait-online.enable = false;

    # Create /storage with tmpfs (substitute for ZFS)
    fileSystems."/storage" = {
      device = "tmpfs";
      fsType = "tmpfs";
      options = [ "size=100M" "mode=755" ];
    };

    # Create share directories
    systemd.tmpfiles.rules = [
      "d /storage/backups 0755 root root -"
      "d /storage/data 0755 root root -"
      "d /storage/media 0777 root root -"
    ];

    # NFS server configuration (simplified for tests)
    services.nfs.server = {
      enable = true;
      exports = ''
        /storage/backups  10.88.10.0/24(rw,sync,no_subtree_check,no_root_squash)
        /storage/data     10.88.10.0/24(rw,sync,no_subtree_check,no_root_squash)
        /storage/media    10.88.10.0/24(rw,sync,no_subtree_check,no_root_squash)
      '';
    };

    # Samba configuration (simplified for tests)
    services.samba = {
      enable = true;
      openFirewall = true;
      settings = {
        global = {
          workgroup = "WORKGROUP";
          "server string" = "bmhost1 NAS";
          "netbios name" = "bmhost1";
          security = "user";
          "map to guest" = "Bad User";
        };
        media = {
          path = "/storage/media";
          browseable = "yes";
          "read only" = "no";
          "guest ok" = "yes";
          comment = "Media Storage";
        };
      };
    };

    # Service resilience (from networking.nix)
    systemd.services."nfs-server" = {
      serviceConfig = {
        Restart = "on-failure";
        RestartSec = 20;
      };
    };

    systemd.services."nfs-mountd" = {
      serviceConfig = {
        Restart = "on-failure";
        RestartSec = 20;
      };
    };

    systemd.services."samba-smbd" = {
      serviceConfig = {
        Restart = "on-failure";
        RestartSec = 20;
      };
    };

    systemd.services."samba-nmbd" = {
      serviceConfig = {
        Restart = "on-failure";
        RestartSec = 20;
      };
    };

    environment.systemPackages = with pkgs; [ nfs-utils samba ];
  };

  # ===========================================================================
  # NFS CLIENT NODE (on server network)
  # ===========================================================================
  mkNfsClient = { config, pkgs, ... }: {
    virtualisation.vlans = [ 1 ];

    networking.firewall.enable = false;
    networking.useNetworkd = true;
    networking.useDHCP = false;
    networking.networkmanager.enable = false;

    systemd.network = {
      enable = true;
      networks."10-eth1" = {
        matchConfig.Name = "eth1";
        address = [ "10.88.10.100/24" ];
        networkConfig.ConfigureWithoutCarrier = true;
      };
    };

    systemd.network.wait-online.enable = false;

    # Create mount point
    systemd.tmpfiles.rules = [
      "d /mnt/nfs 0755 root root -"
    ];

    environment.systemPackages = with pkgs; [ nfs-utils ];
  };

  # ===========================================================================
  # SMB CLIENT NODE (on server network)
  # ===========================================================================
  mkSmbClient = { config, pkgs, ... }: {
    virtualisation.vlans = [ 1 ];

    networking.firewall.enable = false;
    networking.useNetworkd = true;
    networking.useDHCP = false;
    networking.networkmanager.enable = false;

    systemd.network = {
      enable = true;
      networks."10-eth1" = {
        matchConfig.Name = "eth1";
        address = [ "10.88.10.101/24" ];
        networkConfig.ConfigureWithoutCarrier = true;
      };
    };

    systemd.network.wait-online.enable = false;

    environment.systemPackages = with pkgs; [ samba cifs-utils ];
  };
}
