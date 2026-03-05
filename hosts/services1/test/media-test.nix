# services1 Media Services Test
# Validates: All media services respond on their ports from network client
#
# VMs: services1, client

{ inputs }:

let
  common = import ./common.nix { inherit inputs; lib = inputs.nixpkgs.lib; pkgs = inputs.nixpkgs.legacyPackages.x86_64-linux; };
in {
  name = "services1-media";

  nodes = {
    services1 = common.mkServices1;
    client = common.mkClient;
  };

  testScript = ''
    start_all()

    # Wait for systems to be ready
    services1.wait_for_unit("multi-user.target")
    client.wait_for_unit("multi-user.target")

    # Wait for all services to start
    services1.wait_for_unit("jellyfin.service")
    services1.wait_for_unit("sonarr.service")
    services1.wait_for_unit("radarr.service")
    services1.wait_for_unit("prowlarr.service")
    services1.wait_for_unit("jellyseerr.service")
    services1.wait_for_unit("qbittorrent-nox.service")
    services1.wait_for_unit("gitea.service")
    services1.wait_for_unit("traefik.service")

    # Wait for network connectivity
    client.wait_until_succeeds("ping -c1 10.88.20.10", timeout=30)

    # Test port accessibility from client
    # Jellyfin - port 8096
    client.wait_until_succeeds("curl -sf http://10.88.20.10:8096/health || curl -sf http://10.88.20.10:8096", timeout=60)

    # Sonarr - port 8989
    client.wait_until_succeeds("curl -sf http://10.88.20.10:8989", timeout=60)

    # Radarr - port 7878
    client.wait_until_succeeds("curl -sf http://10.88.20.10:7878", timeout=60)

    # Prowlarr - port 9696
    client.wait_until_succeeds("curl -sf http://10.88.20.10:9696", timeout=60)

    # Jellyseerr - port 5055
    client.wait_until_succeeds("curl -sf http://10.88.20.10:5055", timeout=60)

    # qBittorrent - port 8090
    client.wait_until_succeeds("curl -sf http://10.88.20.10:8090", timeout=60)

    # Gitea - port 3000
    client.wait_until_succeeds("curl -sf http://10.88.20.10:3000", timeout=60)

    # Traefik dashboard - port 8080
    client.wait_until_succeeds("curl -sf http://10.88.20.10:8080/api/overview", timeout=30)
  '';
}
