# SSH Client Configuration Module
# Identity-agnostic - connection configs are environment-specific, not user-specific

{ config, pkgs, lib, ... }:

{
  programs.ssh = {
    enable = true;

    # Disable default matchBlocks."*" config - we set our own below
    enableDefaultConfig = false;

    # SSH client configuration
    # Note: These are environment/infrastructure specific, not user-identity specific
    matchBlocks = {
      # Default configuration for all hosts (replaces enableDefaultConfig)
      "*" = {
        # Use our extraConfig for all connections
      };

      # Godaddy vm
      "godaddy" = {
        hostname = "97.74.84.134";
        user = "andrew";
        proxyJump = "bastion";
      };
      # PFM Production
      "pfmprod" = {
        hostname = "4.196.101.121";
        user = "pfmroot";
      };
      # UBH Secure Chat
      "ubhsecurechat" = {
        hostname = "4.200.115.3";
        user = "ubhadmin";
      };
    };

    # Additional SSH client options
    extraConfig = ''
      ServerAliveInterval 60
      ServerAliveCountMax 3

      # Reuse SSH connections
      ControlMaster auto
      ControlPath ~/.ssh/control-%h-%p-%r
      ControlPersist 10m

      # Security settings
      StrictHostKeyChecking ask
      HashKnownHosts yes
    '';
  };
}
