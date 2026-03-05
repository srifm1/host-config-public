# services1 Traefik Routing Test
# Validates: Host-based reverse proxy routing works correctly
#
# VMs: services1, client

{ inputs }:

let
  common = import ./common.nix { inherit inputs; lib = inputs.nixpkgs.lib; pkgs = inputs.nixpkgs.legacyPackages.x86_64-linux; };
in {
  name = "services1-traefik";

  nodes = {
    services1 = common.mkServices1;
    client = common.mkClient;
  };

  testScript = ''
    start_all()

    # Wait for systems to be ready
    services1.wait_for_unit("multi-user.target")
    client.wait_for_unit("multi-user.target")

    # Wait for Traefik and all backend services
    services1.wait_for_unit("traefik.service")
    services1.wait_for_unit("jellyfin.service")
    services1.wait_for_unit("sonarr.service")
    services1.wait_for_unit("radarr.service")
    services1.wait_for_unit("prowlarr.service")
    services1.wait_for_unit("jellyseerr.service")
    services1.wait_for_unit("qbittorrent-nox.service")
    services1.wait_for_unit("gitea.service")

    # Wait for network connectivity
    client.wait_until_succeeds("ping -c1 10.88.20.10", timeout=30)

    # Note: Hostname resolution is provided by networking.extraHosts in mkClient
    # (NixOS VM tests have immutable /etc/hosts)

    # Test Host header routing through Traefik port 80
    # Note: Using -H 'Host:' to test the routing, -L to follow redirects
    client.wait_until_succeeds("curl -sf -H 'Host: jellyfin.services.test' http://10.88.20.10 || curl -sf http://jellyfin.services.test", timeout=60)
    client.wait_until_succeeds("curl -sf -H 'Host: sonarr.services.test' http://10.88.20.10 || curl -sf http://sonarr.services.test", timeout=60)
    client.wait_until_succeeds("curl -sf -H 'Host: radarr.services.test' http://10.88.20.10 || curl -sf http://radarr.services.test", timeout=60)
    client.wait_until_succeeds("curl -sf -H 'Host: prowlarr.services.test' http://10.88.20.10 || curl -sf http://prowlarr.services.test", timeout=60)
    client.wait_until_succeeds("curl -sf -H 'Host: jellyseerr.services.test' http://10.88.20.10 || curl -sf http://jellyseerr.services.test", timeout=60)
    client.wait_until_succeeds("curl -sf -H 'Host: qbittorrent.services.test' http://10.88.20.10 || curl -sf http://qbittorrent.services.test", timeout=60)
    client.wait_until_succeeds("curl -sf -H 'Host: git.services.test' http://10.88.20.10 || curl -sf http://git.services.test", timeout=60)

    # Verify Traefik has routers configured via API
    routers = services1.succeed("curl -sf http://localhost:8080/api/http/routers")
    assert "jellyfin" in routers, f"jellyfin router not found in: {routers}"
    assert "sonarr" in routers, f"sonarr router not found in: {routers}"
    assert "radarr" in routers, f"radarr router not found in: {routers}"
    assert "prowlarr" in routers, f"prowlarr router not found in: {routers}"
    assert "jellyseerr" in routers, f"jellyseerr router not found in: {routers}"
    assert "qbittorrent" in routers, f"qbittorrent router not found in: {routers}"
    assert "gitea" in routers, f"gitea router not found in: {routers}"

    # Verify Traefik has services configured
    services = services1.succeed("curl -sf http://localhost:8080/api/http/services")
    assert "jellyfin" in services, f"jellyfin service not found in: {services}"
    assert "sonarr" in services, f"sonarr service not found in: {services}"
    assert "radarr" in services, f"radarr service not found in: {services}"
    assert "prowlarr" in services, f"prowlarr service not found in: {services}"
    assert "jellyseerr" in services, f"jellyseerr service not found in: {services}"
    assert "qbittorrent" in services, f"qbittorrent service not found in: {services}"
    assert "gitea" in services, f"gitea service not found in: {services}"
  '';
}
