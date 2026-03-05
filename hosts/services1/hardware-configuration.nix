# Hardware configuration for services1 (VM)
# Compatible with make-disk-image.nix for building fresh VM images

{ config, lib, pkgs, modulesPath, ... }:

{
  imports = [ ];

  # Use the hw-guest profile for VM-optimized settings
  # (imported via default.nix)

  # Minimal VM hardware config
  boot.initrd.availableKernelModules = [ "virtio_pci" "virtio_scsi" "virtio_blk" "ahci" "xhci_pci" "sr_mod" ];
  boot.initrd.kernelModules = [ ];
  boot.kernelModules = [ "kvm-amd" ];
  boot.extraModulePackages = [ ];

  # Use labels for filesystem mounting (compatible with make-disk-image)
  fileSystems."/" = lib.mkDefault {
    device = "/dev/disk/by-label/nixos";
    fsType = "ext4";
  };

  fileSystems."/boot" = lib.mkDefault {
    device = "/dev/disk/by-label/ESP";
    fsType = "vfat";
  };

  swapDevices = [ ];

  nixpkgs.hostPlatform = lib.mkDefault "x86_64-linux";
}
