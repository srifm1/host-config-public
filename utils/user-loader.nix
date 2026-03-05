# User Loader Module - "The Brain"
# Declarative user identity that hosts use to request users
# Replaces flake-level user injection with host-level declaration

{ config, pkgs, lib, inputs, ... }:

let
  cfg = config.my.identity;
in
{
  options.my.identity = {
    username = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      description = "The system username. Set this to enable user configuration.";
    };

    profile = lib.mkOption {
      type = lib.types.str;
      default = "main";
      description = "The user profile to load from users/profiles/";
    };

    hashedPasswordFile = lib.mkOption {
      type = lib.types.nullOr lib.types.path;
      default = null;
      description = "Path to file containing hashed password for this user";
    };
  };

  config = lib.mkIf (cfg.username != null) {
    # Configure the NixOS system user
    users.users.${cfg.username} = {
      isNormalUser = true;
      description = cfg.username;
      extraGroups = [ "wheel" "video" "audio" ]
        ++ lib.optional config.networking.networkmanager.enable "networkmanager"
        ++ lib.optional config.virtualisation.libvirtd.enable "libvirtd";
    } // lib.optionalAttrs (cfg.hashedPasswordFile != null) {
      hashedPasswordFile = cfg.hashedPasswordFile;
    };

    # Pass inputs to home-manager so modules can access flake inputs
    home-manager.extraSpecialArgs = { inherit inputs; };

    # Configure Home Manager for this user
    # The profile path is dynamically constructed from cfg.profile
    home-manager.users.${cfg.username} = import ../users/profiles/${cfg.profile};
  };
}
