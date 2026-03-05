# Shared test mock modules
# Provides mock modules for home-manager and identity options used across all test common.nix files.
# Avoids copy-pasting the same mock definitions in every test host.
#
# Usage:
#   let mocks = import ../../test-lib/mocks.nix { inherit lib; };
#   in { imports = [ mocks.hmMock mocks.identityMock ]; }

{ lib }:
{
  # Mock home-manager options (not importing full HM module in tests)
  hmMock = { lib, ... }: {
    options.home-manager.users = lib.mkOption {
      type = lib.types.attrs;
      default = {};
    };
    options.home-manager.useGlobalPkgs = lib.mkEnableOption "mock";
    options.home-manager.useUserPackages = lib.mkEnableOption "mock";
    options.home-manager.backupFileExtension = lib.mkOption { default = ""; };
  };

  # Mock my.* options from module-library (for identity, etc.)
  identityMock = { lib, ... }: {
    options.my.identity.username = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
    };
    options.my.identity.profile = lib.mkOption {
      type = lib.types.str;
      default = "main";
    };
  };

  # Common test overrides for root password, identity, and nixpkgs
  commonTestOverrides = { lib, ... }: {
    # Root access for tests
    users.users.root = {
      password = lib.mkForce "";
      hashedPassword = lib.mkForce null;
      hashedPasswordFile = lib.mkForce null;
    };

    # Disable user loader for tests
    my.identity.username = lib.mkForce null;

    # Fix license/recursion issues
    nixpkgs.config = lib.mkForce { };
    nixpkgs.overlays = lib.mkForce [];
  };
}
