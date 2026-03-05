# UniFi controller tests for bmhost1
# Tests: UniFi service starts, resource limits, port binding
# VMs: bmhost1
#
# Production config (networking.nix):
# - services.unifi.enable = true
# - Binds to 10.88.1.50 (vlan10 infrastructure)
# - Ports: 8080, 8443, 8843, 8880, 6789 (TCP), 3478, 10001 (UDP)
# - LimitNOFILE/LimitNPROC = 4096

{ inputs }:
{ pkgs, lib, ... }:

let
  common = import ./common.nix { inherit lib pkgs inputs; };
in
{
  name = "bmhost1-unifi";

  nodes = {
    bmhost1 = { config, pkgs, lib, ... }: {
      imports = [ common.mkBmhost1 ];

      # UniFi controller (from production networking.nix)
      services.unifi = {
        enable = true;
        openFirewall = false;
        unifiPackage = pkgs.unifi;
        mongodbPackage = pkgs.mongodb-ce;
      };

      # Resource limits (from production)
      systemd.services.unifi.serviceConfig = {
        LimitNOFILE = 4096;
        LimitNPROC = 4096;
      };

      # UniFi + MongoDB need more memory
      virtualisation.memorySize = lib.mkForce 2048;
    };
  };

  testScript = ''
    bmhost1.start()
    bmhost1.wait_for_unit("multi-user.target")

    # Verify UniFi service is running
    bmhost1.wait_for_unit("unifi.service", timeout=120)
    bmhost1.succeed("systemctl is-active unifi.service")

    # Verify service resource limits are set
    limit_nofile = bmhost1.succeed("systemctl show unifi.service -p LimitNOFILE")
    assert "4096" in limit_nofile, f"LimitNOFILE not set: {limit_nofile}"

    limit_nproc = bmhost1.succeed("systemctl show unifi.service -p LimitNPROC")
    assert "4096" in limit_nproc, f"LimitNPROC not set: {limit_nproc}"

    # Verify UniFi is listening (port 8443 for HTTPS API)
    bmhost1.wait_until_succeeds(
        "ss -tlnp | grep -q 8443",
        timeout=120
    )

    # Verify HTTP port 8080 is listening (device inform)
    bmhost1.wait_until_succeeds(
        "ss -tlnp | grep -q 8080",
        timeout=60
    )

    print("UniFi controller test passed!")
  '';
}
