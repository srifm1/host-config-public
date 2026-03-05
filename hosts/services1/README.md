# services1 Configuration

VM for running services, headless configuration.

## Migration Status

Fully migrated from `services-vm` in the old flake structure to the new module-library architecture.

## Current Configuration

- **Role**: VM (virtual machine)
- **Desktop**: None (headless)
- **User**: andrew (main profile)
- **Networking**: Static IP on eth0 (10.88.20.10/24)
- **Profile**: profile-server-vm + profile-storage-virtiofs

## Services

- **Media stack**: Jellyfin, Sonarr, Radarr, Prowlarr, Jellyseerr, qBittorrent (via module-library)
- **Gaming**: FoundryVTT (via module-library)
- **DevOps**: Gitea (via module-library)
- **Reverse proxy**: Traefik (via module-library)

## Network Configuration

Static IP configuration on VLAN 20 (VM network):
- IP: 10.88.20.10/24
- Gateway: 10.88.20.1
- DNS: 10.88.20.1
