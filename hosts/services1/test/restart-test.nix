# services1 Service Resilience Test
# Validates: Services restart automatically after crash (SIGKILL)
#
# VMs: services1 only

{ inputs }:

let
  common = import ./common.nix { inherit inputs; lib = inputs.nixpkgs.lib; pkgs = inputs.nixpkgs.legacyPackages.x86_64-linux; };
in {
  name = "services1-restart";

  nodes = {
    services1 = common.mkServices1;
  };

  testScript = ''
    start_all()

    # Wait for system boot
    services1.wait_for_unit("multi-user.target")

    # ==========================================================================
    # Test Jellyfin restart resilience
    # ==========================================================================
    services1.wait_for_unit("jellyfin.service")
    services1.succeed("systemctl is-active jellyfin.service")

    # Kill service with SIGKILL (simulates crash)
    services1.succeed("systemctl kill --signal=SIGKILL jellyfin.service || true")

    # Wait for service to restart automatically
    services1.wait_for_unit("jellyfin.service", timeout=60)
    services1.succeed("systemctl is-active jellyfin.service")

    # ==========================================================================
    # Test Sonarr restart resilience
    # ==========================================================================
    services1.wait_for_unit("sonarr.service")
    services1.succeed("systemctl is-active sonarr.service")

    services1.succeed("systemctl kill --signal=SIGKILL sonarr.service || true")
    services1.wait_for_unit("sonarr.service", timeout=60)
    services1.succeed("systemctl is-active sonarr.service")

    # ==========================================================================
    # Test Traefik restart resilience
    # ==========================================================================
    services1.wait_for_unit("traefik.service")
    services1.succeed("systemctl is-active traefik.service")

    services1.succeed("systemctl kill --signal=SIGKILL traefik.service || true")
    services1.wait_for_unit("traefik.service", timeout=60)
    services1.succeed("systemctl is-active traefik.service")

    # ==========================================================================
    # Test Radarr restart resilience
    # ==========================================================================
    services1.wait_for_unit("radarr.service")
    services1.succeed("systemctl is-active radarr.service")

    services1.succeed("systemctl kill --signal=SIGKILL radarr.service || true")
    services1.wait_for_unit("radarr.service", timeout=60)
    services1.succeed("systemctl is-active radarr.service")

    # ==========================================================================
    # Test Prowlarr restart resilience
    # ==========================================================================
    services1.wait_for_unit("prowlarr.service")
    services1.succeed("systemctl is-active prowlarr.service")

    services1.succeed("systemctl kill --signal=SIGKILL prowlarr.service || true")
    services1.wait_for_unit("prowlarr.service", timeout=60)
    services1.succeed("systemctl is-active prowlarr.service")

    # ==========================================================================
    # Test Jellyseerr restart resilience
    # ==========================================================================
    services1.wait_for_unit("jellyseerr.service")
    services1.succeed("systemctl is-active jellyseerr.service")

    services1.succeed("systemctl kill --signal=SIGKILL jellyseerr.service || true")
    services1.wait_for_unit("jellyseerr.service", timeout=60)
    services1.succeed("systemctl is-active jellyseerr.service")

    # ==========================================================================
    # Test qBittorrent restart resilience
    # ==========================================================================
    services1.wait_for_unit("qbittorrent-nox.service")
    services1.succeed("systemctl is-active qbittorrent-nox.service")

    services1.succeed("systemctl kill --signal=SIGKILL qbittorrent-nox.service || true")
    services1.wait_for_unit("qbittorrent-nox.service", timeout=60)
    services1.succeed("systemctl is-active qbittorrent-nox.service")

    # ==========================================================================
    # Test Gitea restart resilience
    # ==========================================================================
    services1.wait_for_unit("gitea.service")
    services1.succeed("systemctl is-active gitea.service")

    services1.succeed("systemctl kill --signal=SIGKILL gitea.service || true")
    services1.wait_for_unit("gitea.service", timeout=60)
    services1.succeed("systemctl is-active gitea.service")

    # ==========================================================================
    # Verify services still respond after restarts
    # ==========================================================================
    services1.wait_until_succeeds("curl -sf http://localhost:8096/health || curl -sf http://localhost:8096", timeout=30)  # Jellyfin
    services1.wait_until_succeeds("curl -sf http://localhost:8989", timeout=30)  # Sonarr
    services1.wait_until_succeeds("curl -sf http://localhost:7878", timeout=30)  # Radarr
    services1.wait_until_succeeds("curl -sf http://localhost:9696", timeout=30)  # Prowlarr
    services1.wait_until_succeeds("curl -sf http://localhost:5055", timeout=30)  # Jellyseerr
    services1.wait_until_succeeds("curl -sf http://localhost:8090", timeout=30)  # qBittorrent
    services1.wait_until_succeeds("curl -sf http://localhost:3000", timeout=30)  # Gitea
    services1.wait_until_succeeds("curl -sf http://localhost:8080/api/overview", timeout=30)  # Traefik
  '';
}
