# Shared sops secrets configuration for VMs
# Provides encrypted secrets decrypted at boot time via sops-nix
#
# Prerequisites:
# - Age key at /run/secrets-key/age.key (via virtiofs mount from host)
# - Encrypted secrets in ../secrets/common.yaml
#
# Usage:
#   my.secrets.enable = true;

{ config, lib, pkgs, ... }:

let
  cfg = config.my.secrets;
  username = config.my.identity.username;
in {
  options.my.secrets = {
    enable = lib.mkEnableOption "sops-nix secrets management for VMs";
  };

  config = lib.mkIf cfg.enable {
    # Ensure virtiofs secrets mount is available before sops runs
    # This overrides the default mount options to add neededForBoot
    fileSystems."/run/secrets-key" = {
      neededForBoot = true;
    };

    # Include virtiofs in initrd so the secrets mount works early
    boot.initrd.availableKernelModules = [ "virtiofs" ];

    # Sops configuration
    sops = {
      defaultSopsFile = ../secrets/common.yaml;
      age.keyFile = "/run/secrets-key/age.key";
      # Disable SSH key fallback - only use our dedicated age key
      age.sshKeyPaths = [];

      secrets = {
        "users/root/hashedPassword" = { neededForUsers = true; };
        "ssh/id_ed25519" = { mode = "0600"; };
        "ssh/id_ed25519.pub" = { mode = "0644"; };
        "ssh/authorized_keys" = { mode = "0644"; };
      } // lib.optionalAttrs (username != null) {
        "users/${username}/hashedPassword" = { neededForUsers = true; };
      };
    };

    # Root password from sops - force to override any defaults (e.g., initialPassword from headless module)
    users.users.root = {
      hashedPasswordFile = lib.mkForce config.sops.secrets."users/root/hashedPassword".path;
      hashedPassword = lib.mkForce null;
      password = lib.mkForce null;
      initialPassword = lib.mkForce null;
      initialHashedPassword = lib.mkForce null;
    };

    # User password via user-loader (guarded on username being set)
    my.identity.hashedPasswordFile = lib.mkIf (username != null)
      config.sops.secrets."users/${username}/hashedPassword".path;

    # SSH key deployment - runs after sops activation
    system.activationScripts.deploySSHKeys = lib.stringAfter [ "setupSecrets" ] (''
      # Deploy to root
      mkdir -p /root/.ssh
      chmod 700 /root/.ssh
      cp ${config.sops.secrets."ssh/id_ed25519".path} /root/.ssh/id_ed25519
      cp ${config.sops.secrets."ssh/id_ed25519.pub".path} /root/.ssh/id_ed25519.pub
      cp ${config.sops.secrets."ssh/authorized_keys".path} /root/.ssh/authorized_keys
      chmod 600 /root/.ssh/id_ed25519
      chmod 644 /root/.ssh/id_ed25519.pub /root/.ssh/authorized_keys
      chown -R root:root /root/.ssh
    '' + lib.optionalString (username != null) ''

      # Deploy to ${username} (if user exists)
      if id ${username} &>/dev/null; then
        mkdir -p /home/${username}/.ssh
        chmod 700 /home/${username}/.ssh
        cp ${config.sops.secrets."ssh/id_ed25519".path} /home/${username}/.ssh/id_ed25519
        cp ${config.sops.secrets."ssh/id_ed25519.pub".path} /home/${username}/.ssh/id_ed25519.pub
        cp ${config.sops.secrets."ssh/authorized_keys".path} /home/${username}/.ssh/authorized_keys
        chmod 600 /home/${username}/.ssh/id_ed25519
        chmod 644 /home/${username}/.ssh/id_ed25519.pub /home/${username}/.ssh/authorized_keys
        chown -R ${username}:users /home/${username}/.ssh
      fi
    '');
  };
}
