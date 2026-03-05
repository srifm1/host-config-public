# Common node definitions for services1 tests
# Shared between all test files to avoid duplication
#
# NOTE: Tests use tmpfs for /storage instead of virtiofs (no host available)
# NOTE: FoundryVTT skipped - requires proprietary package
# NOTE: Gitea included - tests git forge service at port 3000

{ lib, pkgs, inputs }:

let
  testMocks = import ../../../test-lib/mocks.nix { inherit lib; };
in
{
  # ===========================================================================
  # SERVICES1 NODE (simplified for testing - no virtiofs, no FoundryVTT)
  # ===========================================================================
  mkServices1 = { config, pkgs, lib, ... }@moduleArgs: {
    imports = [
      testMocks.hmMock
      testMocks.identityMock
      testMocks.commonTestOverrides

      # Module library imports - server VM profile
      # (bundles headless + hw-guest + all TUI app modules)
      inputs.module-library.nixosModules.profile-server-vm

      # Media services
      inputs.module-library.nixosModules.media-common
      inputs.module-library.nixosModules.jellyfin
      inputs.module-library.nixosModules.sonarr
      inputs.module-library.nixosModules.radarr
      inputs.module-library.nixosModules.prowlarr
      inputs.module-library.nixosModules.jellyseerr
      inputs.module-library.nixosModules.qbittorrent

      # DevOps
      inputs.module-library.nixosModules.gitea

      # Web/Reverse proxy
      inputs.module-library.nixosModules.traefik
    ];

    # Basic host configuration
    networking.hostName = "services1";

    # Test VM settings
    # Jellyfin requires 2GiB minimum free space, plus ~1.5GB for other service DBs
    # Need enough RAM + disk for all services to run properly
    virtualisation = {
      memorySize = 4096;
      diskSize = 4096;  # 4GB disk for root filesystem - Jellyfin needs 2GB free
      cores = 2;
      interfaces = {
        eth1.vlan = 1;  # Services network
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
        address = [ "10.88.20.10/24" "10.88.20.11/24" ];
        networkConfig.ConfigureWithoutCarrier = true;
      };
    };

    systemd.network.wait-online.enable = false;

    # Create /storage with tmpfs (substitute for virtiofs)
    # Jellyfin requires 2GiB minimum free space for data directory
    # Other *arr services consume ~1.5GB during their DB migrations at startup
    fileSystems."/storage" = {
      device = "tmpfs";
      fsType = "tmpfs";
      options = [ "size=4G" "mode=755" ];
    };

    # Create storage directories for media services
    # NOTE: Jellyfin uses /var/lib/jellyfin in tests (configured via module override above)
    # This avoids the tmpfs storage space issue (Jellyfin requires 2GB free)
    systemd.tmpfiles.rules = [
      "d /storage/backups 0755 root root -"
      "d /storage/data 0755 root root -"
      "d /storage/media 0755 root root -"
      "d /storage/data/sonarr 0750 sonarr media -"
      "d /storage/data/radarr 0750 radarr media -"
      "d /storage/data/prowlarr 0750 root media -"
      "d /storage/data/jellyseerr 0750 root media -"
      "d /storage/data/qbittorrent 0750 qbittorrent media -"
      "d /storage/data/gitea 0750 gitea gitea -"
      "d /storage/media/movies 0775 root media -"
      "d /storage/media/tv 0775 root media -"
      "d /storage/media/downloads 0775 root media -"
    ];

    # ==========================================================================
    # Media Services Configuration
    # ==========================================================================

    # Shared media group and directories
    services.media-common = {
      enable = true;
      group = "media";
      mediaDir = "/storage/media";
      dataDir = "/storage/data";
    };

    # Media server
    # Use /var/lib/jellyfin for tests - the root filesystem has more space than tmpfs
    # Jellyfin requires 2GB free space on its data directory
    services.jellyfin-server = {
      enable = true;
      dataDir = lib.mkForce "/var/lib/jellyfin";
    };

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
    # DevOps - Gitea
    # ==========================================================================
    services.gitea-server = {
      enable = true;
      domain = "git.services.test";
      dataDir = "/storage/data/gitea";
      httpPort = 3000;
      sshPort = 2222;
    };

    # ==========================================================================
    # Reverse Proxy - Traefik
    # ==========================================================================
    services.traefik-server = {
      enable = true;
      domain = "services.test";
      dashboardEnable = true;

      services = {
        jellyfin = {
          domain = "jellyfin.services.test";
          backend = "http://localhost:8096";
        };
        sonarr = {
          domain = "sonarr.services.test";
          backend = "http://localhost:8989";
        };
        radarr = {
          domain = "radarr.services.test";
          backend = "http://localhost:7878";
        };
        prowlarr = {
          domain = "prowlarr.services.test";
          backend = "http://localhost:9696";
        };
        jellyseerr = {
          domain = "jellyseerr.services.test";
          backend = "http://localhost:5055";
        };
        qbittorrent = {
          domain = "qbittorrent.services.test";
          backend = "http://localhost:8090";
        };
        gitea = {
          domain = "git.services.test";
          backend = "http://localhost:3000";
        };
      };
    };

    # ==========================================================================
    # Service Resilience (Restart policies for resilience testing)
    # Module-library services already have Restart=on-failure configured
    # We just ensure the RestartSec is reasonably fast for testing
    # ==========================================================================
    systemd.services.jellyfin.serviceConfig.Restart = lib.mkForce "on-failure";
    systemd.services.sonarr.serviceConfig.Restart = lib.mkForce "on-failure";
    systemd.services.radarr.serviceConfig.Restart = lib.mkForce "on-failure";
    systemd.services.prowlarr.serviceConfig.Restart = lib.mkForce "on-failure";
    systemd.services.jellyseerr.serviceConfig.Restart = lib.mkForce "on-failure";
    systemd.services.qbittorrent-nox.serviceConfig.Restart = lib.mkForce "on-failure";
    systemd.services.traefik.serviceConfig.Restart = lib.mkForce "on-failure";
    systemd.services.gitea.serviceConfig.Restart = lib.mkForce "on-failure";

    environment.systemPackages = with pkgs; [ curl jq nftables ];
  };

  # ===========================================================================
  # HTTP CLIENT NODE (on services network)
  # ===========================================================================
  mkClient = { config, pkgs, ... }: {
    virtualisation.vlans = [ 1 ];

    networking.firewall.enable = false;
    networking.useNetworkd = true;
    networking.useDHCP = false;
    networking.networkmanager.enable = false;

    systemd.network = {
      enable = true;
      networks."10-eth1" = {
        matchConfig.Name = "eth1";
        address = [ "10.88.20.100/24" ];
        networkConfig.ConfigureWithoutCarrier = true;
      };
    };

    systemd.network.wait-online.enable = false;

    # Hostname resolution for Traefik routing tests
    # NixOS VM tests have immutable /etc/hosts, so we must use extraHosts
    networking.extraHosts = ''
      10.88.20.10 jellyfin.services.test
      10.88.20.10 sonarr.services.test
      10.88.20.10 radarr.services.test
      10.88.20.10 prowlarr.services.test
      10.88.20.10 jellyseerr.services.test
      10.88.20.10 qbittorrent.services.test
      10.88.20.10 git.services.test
    '';

    environment.systemPackages = with pkgs; [ curl jq ];
  };
}
