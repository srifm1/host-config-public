# devvm1 Boot Test
# Validates: System boots, storage directories exist, TUI tools available

{ inputs }:

let
  common = import ./common.nix { inherit inputs; lib = inputs.nixpkgs.lib; pkgs = inputs.nixpkgs.legacyPackages.x86_64-linux; };
in {
  name = "devvm1-boot";

  nodes = {
    devvm1 = common.mkDevvm1;
  };

  testScript = ''
    start_all()

    # Wait for system boot
    devvm1.wait_for_unit("multi-user.target")

    # Check storage directories exist
    devvm1.succeed("test -d /storage")
    devvm1.succeed("test -d /storage/data")
    devvm1.succeed("test -d /storage/media")
    devvm1.succeed("test -d /storage/backups")

    # Verify TUI core tools are available
    devvm1.succeed("which curl")
    devvm1.succeed("which wget")
    devvm1.succeed("which jq")

    # Verify TUI dev tools are available
    devvm1.succeed("which git")
    devvm1.succeed("which nvim")
    devvm1.succeed("which htop")
    devvm1.succeed("which rg")

    # Verify system is headless (no display manager)
    devvm1.fail("systemctl is-active display-manager.service || true")

    # Verify SSH is running
    devvm1.wait_for_unit("sshd.service")
    devvm1.succeed("systemctl is-active sshd.service")
  '';
}
