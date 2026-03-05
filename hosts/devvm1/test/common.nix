# Common node definitions for devvm1 tests
# Shared between all test files to avoid duplication
#
# NOTE: Tests use tmpfs for /storage instead of virtiofs (no host available)

{ lib, pkgs, inputs }:

let
  testMocks = import ../../../test-lib/mocks.nix { inherit lib; };
in
{
  # ===========================================================================
  # DEVVM1 NODE (simplified for testing - no virtiofs)
  # ===========================================================================
  mkDevvm1 = { config, pkgs, lib, ... }@moduleArgs: {
    imports = [
      testMocks.hmMock
      testMocks.identityMock
      testMocks.commonTestOverrides

      # Module library imports - server VM profile
      # (bundles headless + hw-guest + all TUI app modules)
      inputs.module-library.nixosModules.profile-server-vm
    ];

    # Basic host configuration
    networking.hostName = "devvm1";

    # Test VM settings
    virtualisation = {
      memorySize = 2048;
      diskSize = 2048;
      cores = 2;
      interfaces = {
        eth1.vlan = 1;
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
        address = [ "10.88.20.50/24" ];
        networkConfig.ConfigureWithoutCarrier = true;
      };
    };

    systemd.network.wait-online.enable = false;

    # Create /storage with tmpfs (substitute for virtiofs)
    fileSystems."/storage" = {
      device = "tmpfs";
      fsType = "tmpfs";
      options = [ "size=512M" "mode=755" ];
    };

    systemd.tmpfiles.rules = [
      "d /storage/backups 0755 root root -"
      "d /storage/data 0755 root root -"
      "d /storage/media 0755 root root -"
    ];

    environment.systemPackages = with pkgs; [ curl jq ];
  };
}
