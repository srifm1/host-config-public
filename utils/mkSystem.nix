# mkSystem utility function
# Creates a nixosSystem with standard configuration structure
# Usage: mkSystem { inputs, system } ./hosts/hostname

{ inputs, system }:

let
  nixpkgs = inputs.nixpkgs;
  home-manager = inputs.home-manager;
  module-library = inputs.module-library;
  sops-nix = inputs.sops-nix;
in

hostPath: nixpkgs.lib.nixosSystem {
  inherit system;
  specialArgs = { inherit inputs; };
  modules = [
    # The host configuration (source of truth)
    hostPath

    # Home Manager integration
    home-manager.nixosModules.home-manager

    # Secrets management
    sops-nix.nixosModules.sops

    # Core infrastructure modules
    ./user-loader.nix
    ./sops-secrets.nix

    # Nixpkgs configuration and system defaults
    ({ lib, ... }: {
      nixpkgs.config.allowUnfree = true;
      nixpkgs.overlays = [
        module-library.overlays.default
      ];
      nix.settings.experimental-features = [ "nix-command" "flakes" ];

      # Limit boot generations to prevent EFI partition filling up
      boot.loader.systemd-boot.configurationLimit = lib.mkDefault 5;

      # Default identity - hosts can override
      my.identity.username = lib.mkDefault "andrew";
      my.identity.profile = lib.mkDefault "main";

      # Default timezone
      time.timeZone = lib.mkDefault "Australia/Brisbane";
    })

    # Home Manager defaults
    {
      home-manager.useGlobalPkgs = true;
      home-manager.useUserPackages = true;
      home-manager.backupFileExtension = "backup";
    }
  ];
}
