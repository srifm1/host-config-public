# Main User Profile
# Identity-agnostic - username comes from config.home.username set by user-loader
# This profile provides the standard desktop user experience

{ config, pkgs, lib, ... }:

{
  imports = [
    ../../modules/bash.nix
    ../../modules/dotfiles.nix
    ../../modules/ssh.nix
    ../../modules/git.nix
    ../../modules/scripts.nix
  ];

  # Set the dotfiles path for this profile (relative to this file)
  my.profile.dotfilesPath = ./dotfiles;

  # Home Manager state version
  home.stateVersion = "24.05";

  # Environment variables
  home.sessionVariables = {
    EDITOR = "nvim";
    BROWSER = "firefox";
    TERMINAL = "alacritty";
    # LS_COLORS - no background colors, high contrast foreground
    # Removes the awful yellow bg on 777 files, uses bright foreground instead
    LS_COLORS = builtins.concatStringsSep ":" [
      "di=1;36"       # directories: bold cyan
      "ln=1;33"       # symlinks: bold yellow
      "so=1;35"       # sockets: bold magenta
      "pi=1;33"       # pipes: bold yellow
      "ex=1;32"       # executables: bold green
      "bd=1;33"       # block devices: bold yellow
      "cd=1;33"       # char devices: bold yellow
      "su=1;31"       # setuid: bold red (no bg)
      "sg=1;31"       # setgid: bold red (no bg)
      "tw=1;36"       # sticky other-writable: bold cyan (no bg)
      "ow=1;36"       # other-writable: bold cyan (no bg)
      "st=1;36"       # sticky: bold cyan (no bg)
      "or=1;31"       # orphan symlink: bold red
      "mi=1;31"       # missing file: bold red
      "*.tar=1;35"    # archives: bold magenta
      "*.gz=1;35"
      "*.zip=1;35"
      "*.7z=1;35"
      "*.rar=1;35"
    ];
  };

  # Enable Home Manager to manage itself
  programs.home-manager.enable = true;
}
