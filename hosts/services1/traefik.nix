# Traefik Reverse Proxy Configuration for services-vm
# Routes all services via HTTP on port 80 using subdomain routing

{ config, lib, pkgs, inputs, ... }:

let
  networkSpec = inputs.module-library.lib.networkSpec;
  serviceDomain = "services.${networkSpec.domain}";
in
{
  services.traefik-server = {
    enable = true;
    domain = serviceDomain;
    dashboardEnable = true;
    openFirewall = true;

    services = {
      # Media Stack Services
      sonarr = {
        domain = "sonarr.${serviceDomain}";
        backend = "http://localhost:8989";
      };

      radarr = {
        domain = "radarr.${serviceDomain}";
        backend = "http://localhost:7878";
      };

      prowlarr = {
        domain = "prowlarr.${serviceDomain}";
        backend = "http://localhost:9696";
      };

      jellyfin = {
        domain = "jellyfin.${serviceDomain}";
        backend = "http://localhost:8096";
      };

      jellyseerr = {
        domain = "jellyseerr.${serviceDomain}";
        backend = "http://localhost:5055";
      };

      flaresolverr = {
        domain = "flaresolverr.${serviceDomain}";
        backend = "http://localhost:8191";
      };

      qbittorrent = {
        domain = "qbittorrent.${serviceDomain}";
        backend = "http://localhost:8090";
      };

      # FoundryVTT
      foundry = {
        domain = "foundry.${serviceDomain}";
        backend = "http://localhost:30000";
      };

      # FoundryVTT REST API Relay
      foundry-api = {
        domain = "foundry-api.${serviceDomain}";
        backend = "http://localhost:3010";
      };

      # Traefik Dashboard
      traefik = {
        domain = "traefik.${serviceDomain}";
        backend = "http://localhost:8080";
      };

      # Web Terminal (on devvm1)
      ttyd = {
        domain = "ttyd.${serviceDomain}";
        backend = "http://${networkSpec.hosts.devvm1.vms}:7681";
      };

      # Gitea
      gitea = {
        domain = "git.${serviceDomain}";
        backend = "http://localhost:3000";
      };

      # ccflare
      ccflare = {
        domain = "ccflare.${serviceDomain}";
        backend = "http://localhost:18080";
      };

      # UniFi Controller (on bmhost1)
      unifi = {
        domain = "unifi.${serviceDomain}";
        backend = "https://${networkSpec.hosts.bmhost1.infra}:8443";
      };
    };
  };
}
