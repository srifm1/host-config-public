{
  description = "NixOS system configurations";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-25.11";

    home-manager = {
      url = "github:nix-community/home-manager/release-25.11";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    module-library.url = "git+ssh://gitea@gitea.services.example.net/flakes/module-library.git";

    # NixVirt for VM domain XML generation (NixVirt.lib.domain.writeXML)
    # The NixOS module is imported via module-library's nixvirt-host
    # Follow module-library's NixVirt to ensure both use the same version
    NixVirt.follows = "module-library/NixVirt";

    # sops-nix for secrets management
    sops-nix = {
      url = "github:Mic92/sops-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs = { self, nixpkgs, home-manager, module-library, ... }@inputs:
    let
      system = "x86_64-linux";

      # Create pkgs with unfree and overlay for tests
      pkgsUnfree = import nixpkgs {
        inherit system;
        config.allowUnfree = true;
        overlays = [ module-library.overlays.default ];
      };

      # Minimal system builder - the flake is "dumb"
      # All logic lives in modules (in module-library), not here
      mkSystem = import ./utils/mkSystem.nix { inherit inputs system; };

    in
    {
      # All host configurations - just directory mappings
      nixosConfigurations = {
        router1 = mkSystem ./hosts/router1;
        devdesktop1 = mkSystem ./hosts/devdesktop1;
        devlaptop1 = mkSystem ./hosts/devlaptop1;
        devlaptop2 = mkSystem ./hosts/devlaptop2;
        services1 = mkSystem ./hosts/services1;
        bmhost1 = mkSystem ./hosts/bmhost1;
        devserver1 = mkSystem ./hosts/devserver1;
        devvm1 = mkSystem ./hosts/devvm1;
      };

      # Test checks - use pkgsUnfree so the test runner's pkgs already has allowUnfree
      # Split into separate tests for parallel execution: nix flake check -j0
      checks.${system} = {
        # Individual router1 tests (run in parallel)
        # Pass inputs so tests can access module-library
        router1-boot = pkgsUnfree.testers.nixosTest ((import ./hosts/router1/test/boot-test.nix) { inherit inputs; });
        router1-dns = pkgsUnfree.testers.nixosTest ((import ./hosts/router1/test/dns-test.nix) { inherit inputs; });
        router1-dhcp = pkgsUnfree.testers.nixosTest ((import ./hosts/router1/test/dhcp-test.nix) { inherit inputs; });
        router1-firewall = pkgsUnfree.testers.nixosTest ((import ./hosts/router1/test/firewall-test.nix) { inherit inputs; });
        router1-wireguard = pkgsUnfree.testers.nixosTest ((import ./hosts/router1/test/wireguard-test.nix) { inherit inputs; });
        router1-openvpn = pkgsUnfree.testers.nixosTest ((import ./hosts/router1/test/openvpn-test.nix) { inherit inputs; });

        # bmhost1 tests - NFS/SMB server with service resilience
        bmhost1-boot = pkgsUnfree.testers.nixosTest ((import ./hosts/bmhost1/test/boot-test.nix) { inherit inputs; });
        bmhost1-nfs = pkgsUnfree.testers.nixosTest ((import ./hosts/bmhost1/test/nfs-test.nix) { inherit inputs; });
        bmhost1-smb = pkgsUnfree.testers.nixosTest ((import ./hosts/bmhost1/test/smb-test.nix) { inherit inputs; });
        bmhost1-restart = pkgsUnfree.testers.nixosTest ((import ./hosts/bmhost1/test/restart-test.nix) { inherit inputs; });
        bmhost1-nixvirt = pkgsUnfree.testers.nixosTest ((import ./hosts/bmhost1/test/nixvirt-test.nix) { inherit inputs; });
        bmhost1-unifi = pkgsUnfree.testers.nixosTest ((import ./hosts/bmhost1/test/unifi-test.nix) { inherit inputs; });
        bmhost1-zfs = pkgsUnfree.testers.nixosTest ((import ./hosts/bmhost1/test/zfs-test.nix) { inherit inputs; });
        bmhost1-dnsmasq = pkgsUnfree.testers.nixosTest ((import ./hosts/bmhost1/test/dnsmasq-test.nix) { inherit inputs; });
        bmhost1-firewall = pkgsUnfree.testers.nixosTest ((import ./hosts/bmhost1/test/firewall-test.nix) { inherit inputs; });

        # services1 tests - media services, Traefik routing, resilience
        services1-boot = pkgsUnfree.testers.nixosTest ((import ./hosts/services1/test/boot-test.nix) { inherit inputs; });
        services1-media = pkgsUnfree.testers.nixosTest ((import ./hosts/services1/test/media-test.nix) { inherit inputs; });
        services1-traefik = pkgsUnfree.testers.nixosTest ((import ./hosts/services1/test/traefik-test.nix) { inherit inputs; });
        services1-restart = pkgsUnfree.testers.nixosTest ((import ./hosts/services1/test/restart-test.nix) { inherit inputs; });
        services1-snat = pkgsUnfree.testers.nixosTest ((import ./hosts/services1/test/snat-test.nix) { inherit inputs; });

        # devvm1 tests - headless dev VM with TUI apps
        devvm1-boot = pkgsUnfree.testers.nixosTest ((import ./hosts/devvm1/test/boot-test.nix) { inherit inputs; });

        # Resilience tests - reboot recovery, network-down boot, network flapping
        router1-resilience = pkgsUnfree.testers.nixosTest ((import ./hosts/router1/test/resilience-test.nix) { inherit inputs; });
        bmhost1-resilience = pkgsUnfree.testers.nixosTest ((import ./hosts/bmhost1/test/resilience-test.nix) { inherit inputs; });
        services1-resilience = pkgsUnfree.testers.nixosTest ((import ./hosts/services1/test/resilience-test.nix) { inherit inputs; });
      };

      # VM disk images - build with: nix build .#router1-image
      # Then copy: cp result/nixos.qcow2 /var/lib/vms/router1/disk.qcow2
      packages.${system} =
        let
          mkVmImage = nixosCfg: import "${nixpkgs}/nixos/lib/make-disk-image.nix" {
            inherit (nixosCfg) config pkgs;
            lib = nixpkgs.lib;
            format = "qcow2";
            partitionTableType = "efi";
            diskSize = "auto";
            additionalSpace = "10G";
            bootSize = "4G";
          };
        in
        {
          router1-image = mkVmImage self.nixosConfigurations.router1;
          services1-image = mkVmImage self.nixosConfigurations.services1;
          devvm1-image = mkVmImage self.nixosConfigurations.devvm1;
        };
    };
}
