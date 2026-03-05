# services1 Boot Test
# Validates: System boots, storage directories exist, all services start
#
# VMs: services1 only

{ inputs }:

let
  common = import ./common.nix { inherit inputs; lib = inputs.nixpkgs.lib; pkgs = inputs.nixpkgs.legacyPackages.x86_64-linux; };
in {
  name = "services1-boot";

  nodes = {
    services1 = common.mkServices1;
  };

  testScript = ''
    start_all()

    # Wait for system boot
    services1.wait_for_unit("multi-user.target")

    # Check storage directories exist
    # Note: In tests, jellyfin uses /var/lib/jellyfin due to storage constraints
    services1.succeed("test -d /storage")
    services1.succeed("test -d /storage/data")
    services1.succeed("test -d /storage/media")
    services1.succeed("test -d /var/lib/jellyfin")
    services1.succeed("test -d /storage/data/sonarr")
    services1.succeed("test -d /storage/data/radarr")
    services1.succeed("test -d /storage/data/prowlarr")
    services1.succeed("test -d /storage/data/jellyseerr")
    services1.succeed("test -d /storage/data/qbittorrent")
    services1.succeed("test -d /storage/data/gitea")
    services1.succeed("test -d /storage/media/movies")
    services1.succeed("test -d /storage/media/tv")
    services1.succeed("test -d /storage/media/downloads")

    # Wait for all media services to start
    services1.wait_for_unit("jellyfin.service")
    services1.wait_for_unit("sonarr.service")
    services1.wait_for_unit("radarr.service")
    services1.wait_for_unit("prowlarr.service")
    services1.wait_for_unit("jellyseerr.service")
    services1.wait_for_unit("qbittorrent-nox.service")

    # Wait for devops services
    services1.wait_for_unit("gitea.service")

    # Wait for reverse proxy
    services1.wait_for_unit("traefik.service")

    # Verify services are running (not failed)
    services1.succeed("systemctl is-active jellyfin.service")
    services1.succeed("systemctl is-active sonarr.service")
    services1.succeed("systemctl is-active radarr.service")
    services1.succeed("systemctl is-active prowlarr.service")
    services1.succeed("systemctl is-active jellyseerr.service")
    services1.succeed("systemctl is-active qbittorrent-nox.service")
    services1.succeed("systemctl is-active gitea.service")
    services1.succeed("systemctl is-active traefik.service")
  '';
}
