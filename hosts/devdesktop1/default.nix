# devdesktop1 host configuration
# Desktop workstation with Sway
#
# MIGRATION NOTE: This host replaces tacit-ronin from the old flake.
# The goal is to match tacit-ronin's functionality as closely as possible
# on first deployment. Key features to preserve:
# - Sway desktop environment
# - VLAN networking (trunk + VLAN 17 static)
# - NFS client mounts
# - Bluetooth and gaming support

{ config, pkgs, lib, inputs, ... }:

let
  networkSpec = inputs.module-library.lib.networkSpec;
in
{
  imports = [
    ./hardware-configuration.nix

    # Composition profiles
    inputs.module-library.nixosModules.profile-workstation
    inputs.module-library.nixosModules.profile-storage-nfs

    # Host-specific modules (not in profiles)
    inputs.module-library.nixosModules.vial
    inputs.module-library.nixosModules.iface-trunk
    inputs.module-library.nixosModules.iface-static-vlan
  ];

  # Hostname
  networking.hostName = "devdesktop1";

  # Boot configuration (EFI system with systemd-boot)
  boot.loader.systemd-boot.enable = true;
  boot.loader.efi.canTouchEfiVariables = true;

  # System state version
  system.stateVersion = "25.11";

  # Timezone
  time.timeZone = "Australia/Brisbane";

  # Identity - who uses this machine
  my.identity = {
    username = "andrew";
    profile = "main";
  };

  # Host-specific networking
  networking.hosts = {
    ${networkSpec.hosts.bmhost1.infra} = [ "bmhost1" ];
  };

  # Network configuration using module-library modules
  networking.useNetworkd = true;
  systemd.network = {
    enable = true;
    wait-online.enable = false;
  };

  # Configure trunk interface (enp6s0)
  net.iface.trunk.enp6s0 = {
    matchName = "enp6s0";
  };

  # Configure VLAN 17 with static IP
  net.iface.static-vlan.vlan17 = {
    parent = "enp6s0";
    vlanId = networkSpec.vlans.cabled-static.id;
    address = "${networkSpec.hosts.devdesktop1.cabled-static}/24";
    gateway = networkSpec.vlans.cabled-static.gateway;
    dns = [ networkSpec.vlans.cabled-static.gateway ];
  };

}
