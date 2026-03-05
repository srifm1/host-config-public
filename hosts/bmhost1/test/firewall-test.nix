# Firewall WAN isolation tests for bmhost1
# Tests: iptables rules block direct WAN access, bridged traffic allowed,
#        trusted interfaces configured, NFS/SMB/UniFi ports open
# VMs: bmhost1
#
# Production config (networking.nix):
# - networking.firewall.enable = true
# - trustedInterfaces = [ "vlan10" "br20" ]
# - iptables: INPUT/OUTPUT DROP on enp9s0 (WAN isolation)
# - iptables: FORWARD ACCEPT for bridged traffic (physdev-is-bridged)
# - Interface-specific ports: NFS (111,2049), SMB (139,445), UniFi (8080,8443,...)

{ inputs }:
{ pkgs, lib, ... }:

let
  common = import ./common.nix { inherit lib pkgs inputs; };
in
{
  name = "bmhost1-firewall";

  nodes = {
    bmhost1 = { config, pkgs, lib, ... }: {
      imports = [ common.mkBmhost1 ];

      # Override: re-enable firewall for this test (common.nix disables it)
      networking.firewall = {
        enable = lib.mkForce true;
        trustedInterfaces = [ "eth1" ];  # Test equivalent of vlan10

        # Simplified port opening (production uses interfaces.vlan10)
        allowedTCPPorts = [
          111 2049      # NFS
          139 445       # SMB
          8080 8443 8843 8880 6789  # UniFi
        ];
        allowedUDPPorts = [
          111 2049      # NFS
          137 138       # NetBIOS
          3478 10001    # UniFi
        ];

        extraCommands = ''
          # Block host from accessing WAN directly (production: enp9s0)
          # In test, we use a dummy interface name to validate extraCommands
          iptables -I INPUT -i dummy-wan -j DROP
          iptables -I OUTPUT -o dummy-wan -j DROP

          # Allow bridged traffic
          iptables -I FORWARD -m physdev --physdev-is-bridged -j ACCEPT
        '';
      };

      environment.systemPackages = with pkgs; [ iptables ];
    };
  };

  testScript = ''
    bmhost1.start()
    bmhost1.wait_for_unit("multi-user.target")
    bmhost1.wait_for_unit("firewall.service")

    # =========================================================================
    # Firewall Service
    # =========================================================================

    bmhost1.succeed("systemctl is-active firewall.service")

    # =========================================================================
    # WAN Isolation Rules (extraCommands)
    # =========================================================================

    # Verify INPUT DROP rule for WAN interface exists
    input_rules = bmhost1.succeed("iptables -L INPUT -v -n")
    print(f"INPUT rules:\n{input_rules}")
    assert "dummy-wan" in input_rules, "WAN INPUT DROP rule not found"

    # Verify OUTPUT DROP rule for WAN interface exists
    output_rules = bmhost1.succeed("iptables -L OUTPUT -v -n")
    print(f"OUTPUT rules:\n{output_rules}")
    assert "dummy-wan" in output_rules, "WAN OUTPUT DROP rule not found"

    # =========================================================================
    # Bridged Traffic Forwarding
    # =========================================================================

    forward_rules = bmhost1.succeed("iptables -L FORWARD -v -n")
    print(f"FORWARD rules:\n{forward_rules}")
    assert "physdev" in forward_rules or "PHYSDEV" in forward_rules, \
        "Bridged traffic FORWARD rule not found"

    # =========================================================================
    # Port Openings
    # =========================================================================

    # Verify NFS port is open (TCP 2049)
    bmhost1.succeed("iptables -L INPUT -v -n | grep -q 2049")

    # Verify SMB port is open (TCP 445)
    bmhost1.succeed("iptables -L INPUT -v -n | grep -q 445")

    # =========================================================================
    # Trusted Interfaces
    # =========================================================================

    # Verify trusted interface gets ACCEPT rules (eth1 = test equiv of vlan10)
    input_rules_full = bmhost1.succeed("iptables -L INPUT -v -n")
    assert "eth1" in input_rules_full, "Trusted interface eth1 not in INPUT rules"

    print("Firewall WAN isolation test passed!")
  '';
}
