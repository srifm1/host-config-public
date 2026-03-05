# devvm1 host configuration
# Headless dev sandbox VM with TUI apps
# Resources: 8GB RAM, 8 cores
# Network: VLAN 20 (br20), IP 10.88.20.50/24

{ config, pkgs, lib, inputs, ... }:

let
  networkSpec = inputs.module-library.lib.networkSpec;
in
{
  imports = [
    ./hardware-configuration.nix

    # Composition profiles
    inputs.module-library.nixosModules.profile-server-vm
    inputs.module-library.nixosModules.profile-storage-virtiofs

    # Host-specific modules
    inputs.module-library.nixosModules.iface-static-native
    inputs.module-library.nixosModules.ttyd
  ];

  # Hostname
  networking.hostName = "devvm1";

  # System version
  system.stateVersion = "24.05";

  # Identity
  my.identity = {
    username = "andrew";
    profile = "main";
  };

  # Secrets management via sops-nix
  my.secrets.enable = true;

  # Static networking configuration using module-library
  net.iface.static-native.eth0 = {
    matchName = "eth0";
    address = "${networkSpec.hosts.devvm1.vms}/24";
    gateway = networkSpec.vlans.vms.gateway;
    dns = [ networkSpec.vlans.vms.gateway ];
    requiredForOnline = true;
  };

  # Hosts file entries
  networking.hosts = {
    ${networkSpec.hosts.bmhost1.infra} = [ "bmhost1" ];
    ${networkSpec.hosts.services1.vms} = [ "services1" ];
  };

  # Override profile's secrets mount point
  services.virtiofs-client.mounts.secrets-key.mountPoint = "/run/secrets-key";

  # ==========================================================================
  # ttyd - Web terminal for phone access
  # ==========================================================================
  services.ttyd-server = {
    enable = true;
    port = 7681;
    user = "andrew";
    loginShell = true;
    openFirewall = true;
    clientOptions = {
      fontSize = "16";
      cursorBlink = "true";
    };
  };

  # ==========================================================================
  # Additional packages
  # ==========================================================================
  environment.systemPackages = with pkgs; [
    shpool  # Terminal session multiplexer
  ];
}
