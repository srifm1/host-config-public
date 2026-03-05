# bmhost1 host configuration
# Server with ZFS storage, VM hosting, and network bridging
# Migrated from original flake bmhost1 configuration
#
# MIGRATION NOTES (2024-12):
# - Hardened for chicken-and-egg boot problem: router VM runs on this host,
#   but NFS/SMB need network routes that router provides
# - Added Restart=on-failure to NFS and SMB services (networking.nix)
# - Added LimitNOFILE/LimitNPROC to UniFi service (from old config)
# - Disabled systemd.network.wait-online to prevent boot hangs
# - ZFS config (zfs.nix) and hardware-configuration.nix are unchanged from
#   the original flake - hostId preserved for pool import safety

{ config, pkgs, lib, inputs, ... }:

{
  imports = [
    ./hardware-configuration.nix
    ./zfs.nix
    ./networking.nix
    ./shares.nix
    ./vms.nix

    # Composition profile (headless + hw-server + TUI apps)
    inputs.module-library.nixosModules.profile-server-physical

    # Host-specific: GNOME desktop (overrides headless from profile)
    inputs.module-library.nixosModules.gnome
    inputs.module-library.nixosModules.apps-gui-core
    inputs.module-library.nixosModules.apps-gui-dev
    inputs.module-library.nixosModules.apps-gui-productivity

    # Server services
    inputs.module-library.nixosModules.nfs-server
    inputs.module-library.nixosModules.smb-server
    inputs.module-library.nixosModules.nixvirt-host
  ];

  # Disable NetworkManager - we use systemd-networkd for complex bridging
  networking.networkmanager.enable = lib.mkForce false;

  # Override hw-server headless defaults for GNOME desktop
  hardware.graphics.enable = true;
  services.xserver.enable = true;

  # Hostname
  networking.hostName = "bmhost1";

  # System version
  system.stateVersion = "24.05";

  # Identity
  my.identity = {
    username = "andrew";
    profile = "main";
  };

  # Set default libvirt URI so virsh commands work without -c qemu:///system
  environment.sessionVariables.LIBVIRT_DEFAULT_URI = "qemu:///system";

  # ==========================================================================
  # VM Image Backup - Daily sync from SSD to ZFS
  # ==========================================================================
  systemd.services.vm-image-backup = {
    description = "Backup VM images to ZFS storage";
    serviceConfig = {
      Type = "oneshot";
      ExecStart = "${pkgs.rsync}/bin/rsync -av --delete /var/lib/vms/ /storage/backups/vms/";
    };
  };

  systemd.timers.vm-image-backup = {
    wantedBy = [ "timers.target" ];
    timerConfig = {
      OnCalendar = "daily";
      Persistent = true;
    };
  };
}
