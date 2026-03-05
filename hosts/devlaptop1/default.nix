# devlaptop1 host configuration
# Development laptop with GNOME desktop, NVIDIA graphics, and WireGuard VPN
# User: andrew

{ config, lib, pkgs, inputs, ... }:

let
  networkSpec = inputs.module-library.lib.networkSpec;
in
{
  imports = [
    ./hardware-configuration.nix

    # Composition profiles
    inputs.module-library.nixosModules.profile-workstation
    inputs.module-library.nixosModules.profile-storage-nfs

    # Host-specific overrides (laptop with GNOME instead of Sway)
    inputs.module-library.nixosModules.gnome
    inputs.module-library.nixosModules.hw-laptop
    inputs.module-library.nixosModules.nvidia
    inputs.module-library.nixosModules.vial
    inputs.module-library.nixosModules.wireguard-client
  ];

  # Hostname
  networking.hostName = "devlaptop1";

  # Timezone
  time.timeZone = "Australia/Brisbane";

  # Identity configuration
  my.identity = {
    username = "andrew";
    profile = "main";
  };

  # Desktop-specific configuration
  desktops.gnome.laptop = true;

  # =================================================================
  # WireGuard VPN Client (connect to router1 P2S)
  # =================================================================
  services.client.networking.wireguard = {
    enable = true;
    interfaces.wg-home = {
      ips = [ "10.77.100.10/32" ];
      privateKeyFile = "/etc/wireguard/private";
      peers = [
        {
          # router1 P2S server
          publicKey = "OUe3SbAImGvrdvX2bWRDQQkJg/PvmzucqqLxSYxP7g8=";
          endpoint = "example.net:${toString networkSpec.wireguard.p2s.port}";
          allowedIPs = [
            "10.88.0.0/16"   # Internal VLANs (static)
            "10.89.0.0/16"   # Internal VLANs (DHCP)
            networkSpec.wireguard.p2s.network # WireGuard P2S network
          ];
          persistentKeepalive = 25;
        }
      ];
    };
  };

  # SSH server
  services.openssh.enable = true;

  # System state version
  system.stateVersion = "25.11";
}
