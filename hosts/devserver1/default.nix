# devserver1 host configuration
# Minimal placeholder for future physical server
# Server role, headless

{ config, pkgs, lib, inputs, ... }:

{
  imports = [
    ./hardware-configuration.nix

    # Composition profile
    inputs.module-library.nixosModules.profile-server-physical

    # TODO: Add networking configuration once hardware is set up
    # inputs.module-library.nixosModules.iface-static-native
    # or
    # inputs.module-library.nixosModules.iface-dhcp-native
  ];

  # Hostname
  networking.hostName = "devserver1";

  # System version
  system.stateVersion = "24.05";

  # Identity
  my.identity = {
    username = "andrew";
    profile = "main";
  };

  # TODO: Configure networking once hardware is available
  # net.iface.static-native.eth0 = {
  #   matchName = "eth0";
  #   address = "X.X.X.X/24";
  #   gateway = "X.X.X.1";
  #   dns = [ "X.X.X.1" ];
  #   requiredForOnline = true;
  # };

  # TODO: Add server-specific services as needed:
  # - SSH server (already included in hw-server profile)
  # - Docker/Podman containers
  # - Development tools
  # - Database servers
  # - etc.
}
