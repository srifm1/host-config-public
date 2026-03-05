# devlaptop2 host configuration
# Development laptop with Sway desktop and NVIDIA graphics
#
# MIGRATION NOTE: This host replaces coyote-tango from the old flake.
# No functional continuity required - this is a fresh configuration.

{ config, lib, pkgs, inputs, ... }:

{
  imports = [
    ./hardware-configuration.nix

    # Composition profiles
    inputs.module-library.nixosModules.profile-workstation
    inputs.module-library.nixosModules.profile-storage-nfs

    # Host-specific overrides (laptop with NVIDIA)
    inputs.module-library.nixosModules.hw-laptop
    inputs.module-library.nixosModules.nvidia
  ];

  # Hostname
  networking.hostName = "devlaptop2";

  # Identity configuration
  my.identity = {
    username = "andrew";
    profile = "main";
  };

  # System state version
  system.stateVersion = "24.05";
}
