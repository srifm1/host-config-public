# hosts/bmhost1/zfs.nix
{ config, pkgs, lib, ... }:
{
  # Not booting from ZFS, but this keeps tooling happy
  boot.supportedFilesystems = [ "zfs" ];
  # Import (non-root) pools at boot – list your pool names here once created
  boot.zfs.extraPools = [ "storage" ];

  # Good idea on LSI HBAs (usually autoloaded, but explicit doesn't hurt)
  boot.kernelModules = [ "mpt3sas" ];

  # Host ID is required for reliable pool import at boot
  # Use first 8 chars of your machine-id
  networking.hostId = "14836d09";  # e.g. "a1b2c3d4"

  # Housekeeping
  services.zfs = {
    autoScrub.enable = true;   # weekly scrub timers
    autoSnapshot.enable = false;  # using sanoid instead
  };

  # Sanoid for automated ZFS snapshots
  services.sanoid = {
    enable = true;
    interval = "*:0/15";  # Run every 15 minutes

    datasets = {
      # /storage/data - frequent snapshots for active data
      "storage/data" = {
        autosnap = true;
        autoprune = true;
        frequently = 8;     # 15min snapshots, keep 8 (2 hours)
        hourly = 22;        # keep 22 (hours 2-24)
        daily = 27;         # keep 27 (days 1-28)
        monthly = 12;       # keep 12 (weeks 4-52)
        yearly = 0;         # unlimited
      };

      # /storage/backups - daily snapshots only
      "storage/backups" = {
        autosnap = true;
        autoprune = true;
        frequently = 0;
        hourly = 0;
        daily = 27;         # keep 27 (days 1-28)
        monthly = 12;       # keep 12 (weeks 4-52)
        yearly = 0;         # unlimited
      };
    };
  };
}
