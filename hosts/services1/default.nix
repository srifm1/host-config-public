# services1 host configuration
# VM for running services, headless
# Migrated from services-vm

{ config, pkgs, lib, inputs, ... }:

let
  networkSpec = inputs.module-library.lib.networkSpec;
in
{
  imports = [
    ./hardware-configuration.nix
    ./traefik.nix

    # Composition profiles
    inputs.module-library.nixosModules.profile-server-vm
    inputs.module-library.nixosModules.profile-storage-virtiofs

    # Host-specific modules
    inputs.module-library.nixosModules.iface-static-native
    inputs.module-library.nixosModules.media-common
    inputs.module-library.nixosModules.jellyfin
    inputs.module-library.nixosModules.sonarr
    inputs.module-library.nixosModules.radarr
    inputs.module-library.nixosModules.prowlarr
    inputs.module-library.nixosModules.jellyseerr
    inputs.module-library.nixosModules.qbittorrent
    inputs.module-library.nixosModules.foundryvtt
    inputs.module-library.nixosModules.foundryvtt-relay
    inputs.module-library.nixosModules.gitea
    inputs.module-library.nixosModules.ccflare
    inputs.module-library.nixosModules.traefik
  ];

  # Hostname
  networking.hostName = "services1";

  # System version
  system.stateVersion = "24.05";

  # Identity
  my.identity = {
    username = "andrew";
    profile = "main";
  };

  # Static networking configuration using module-library
  net.iface.static-native.eth0 = {
    matchName = "eth0";
    address = [ "${networkSpec.hosts.services1.vms}/24" "${networkSpec.hosts.services1."vms-vpn"}/24" ];  # Primary + VPN source for media services
    gateway = networkSpec.vlans.vms.gateway;
    dns = [ networkSpec.vlans.vms.gateway ];
    requiredForOnline = true;
  };

  # ==========================================================================
  # SNAT rules - Force media services to use VPN source IP
  # ==========================================================================
  networking.nftables.enable = true;
  networking.nftables.checkRuleset = false;  # Users don't exist at build time
  networking.nftables.tables.media-snat = {
    family = "ip";
    content = ''
      chain postrouting {
        type nat hook postrouting priority srcnat; policy accept;

        # Force media services to use VPN source IP (${networkSpec.hosts.services1."vms-vpn"})
        # Traffic from these users gets SNATed so router policy-routes it through VPN
        meta skuid "qbittorrent" ip saddr ${networkSpec.hosts.services1.vms} snat to ${networkSpec.hosts.services1."vms-vpn"}
        meta skuid "sonarr" ip saddr ${networkSpec.hosts.services1.vms} snat to ${networkSpec.hosts.services1."vms-vpn"}
        meta skuid "radarr" ip saddr ${networkSpec.hosts.services1.vms} snat to ${networkSpec.hosts.services1."vms-vpn"}
        meta skuid "prowlarr" ip saddr ${networkSpec.hosts.services1.vms} snat to ${networkSpec.hosts.services1."vms-vpn"}
      }
    '';
  };

  # Hosts file entries
  networking.hosts = {
    ${networkSpec.hosts.bmhost1.infra} = [ "bmhost1" ];
  };

  # Secrets management via sops-nix
  my.secrets.enable = true;

  # Override profile's secrets mount point
  services.virtiofs-client.mounts.secrets-key.mountPoint = "/run/secrets-key";

  # ==========================================================================
  # Media Services
  # ==========================================================================

  # Shared media group and directories
  services.media-common = {
    enable = true;
    group = "media";
    mediaDir = "/storage/media";
    dataDir = "/storage/data";
  };

  # Media server
  services.jellyfin-server.enable = true;

  # TV/Movie managers
  services.sonarr-server.enable = true;
  services.radarr-server.enable = true;

  # Indexer manager
  services.prowlarr-server.enable = true;

  # Request interface
  services.jellyseerr-server.enable = true;

  # Torrent client
  services.qbittorrent-server.enable = true;

  # ==========================================================================
  # Gaming
  # ==========================================================================
  services.foundryvtt-server = {
    enable = true;
    openFirewall = true;
    # dataDir defaults to /storage/data/foundryvtt
  };

  services.foundryvtt-relay-server = {
    enable = true;
    openFirewall = true;
    settings = {
      DB_TYPE = "sqlite";
    };
  };

  # ==========================================================================
  # Proxy - ccflare
  # ==========================================================================
  services.ccflare-server = {
    enable = true;
    port = 18080;
  };

  # ==========================================================================
  # DevOps - Gitea
  # ==========================================================================
  services.gitea-server = {
    enable = true;
    domain = "git.services.${networkSpec.domain}";
    dataDir = "/storage/data/gitea";
    httpPort = 3000;
    sshPort = 2222;
    openFirewall = true;  # For SSH access
  };

}
