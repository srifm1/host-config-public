# Dotfiles Module
# Takes dotfiles path as an option, copies files into nix store

{ config, pkgs, lib, ... }:

{
  options.my.profile.dotfilesPath = lib.mkOption {
    type = lib.types.path;
    description = "Path to the profile's dotfiles directory";
  };

  config = let
    dotfilesPath = config.my.profile.dotfilesPath;
  in {
    # Neovim - entire config directory
    xdg.configFile."nvim" = {
      source = "${dotfilesPath}/nvim";
      recursive = true;
    };

    # Alacritty - terminal emulator
    xdg.configFile."alacritty" = {
      source = "${dotfilesPath}/alacritty";
      recursive = true;
    };

    # Lazygit - git TUI
    xdg.configFile."lazygit" = {
      source = "${dotfilesPath}/lazygit";
      recursive = true;
    };

    # Vifm - file manager
    xdg.configFile."vifm" = {
      source = "${dotfilesPath}/vifm";
      recursive = true;
    };

    # Waybar - Wayland bar (for Sway desktop)
    xdg.configFile."waybar" = {
      source = "${dotfilesPath}/waybar";
      recursive = true;
    };

    # Sway - Wayland compositor
    xdg.configFile."sway" = {
      source = "${dotfilesPath}/sway";
      recursive = true;
    };

    # SwayNC - Notification center for Sway
    xdg.configFile."swaync" = {
      source = "${dotfilesPath}/swaync";
      recursive = true;
    };

    # NOTE: This module only provides configuration files.
    # Package installation is handled by host imports and composition profiles.
  };
}
