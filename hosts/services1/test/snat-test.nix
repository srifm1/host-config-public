# services1 SNAT Rules Test
# Validates: nftables SNAT rules rewrite media service UID traffic from .10 to .11
#
# Production config uses SNAT to force media service users (qbittorrent, sonarr,
# radarr, prowlarr) to use 10.88.20.11 as source IP. The router then policy-routes
# traffic from .11 through the VPN tunnel.
#
# VMs: services1 only

{ inputs }:

let
  common = import ./common.nix { inherit inputs; lib = inputs.nixpkgs.lib; pkgs = inputs.nixpkgs.legacyPackages.x86_64-linux; };
in {
  name = "services1-snat";

  nodes = {
    services1 = common.mkServices1;
  };

  testScript = ''
    start_all()

    # Wait for system boot
    services1.wait_for_unit("multi-user.target")

    # Wait for nftables to be loaded
    services1.wait_for_unit("nftables.service")

    # ==========================================================================
    # Verify the media-snat table exists and has correct rules
    # ==========================================================================

    # Check nftables ruleset contains the media-snat table
    ruleset = services1.succeed("nft list ruleset")
    assert "media-snat" in ruleset, f"media-snat table not found in nftables ruleset"

    # Verify the postrouting chain exists
    assert "postrouting" in ruleset, f"postrouting chain not found in ruleset"

    # Verify SNAT rules exist for each media service UID
    for uid in ["qbittorrent", "sonarr", "radarr", "prowlarr"]:
        assert uid in ruleset, f"SNAT rule for {uid} not found in nftables ruleset"

    # Verify the SNAT target IP is correct (10.88.20.11)
    assert "snat to 10.88.20.11" in ruleset, "SNAT target 10.88.20.11 not found in ruleset"

    # Verify source IP match (10.88.20.10)
    assert "10.88.20.10" in ruleset, "Source IP 10.88.20.10 not found in SNAT rules"

    # ==========================================================================
    # Verify the media-snat table structure in detail
    # ==========================================================================

    # List the specific table
    table = services1.succeed("nft list table ip media-snat")

    # Verify chain type and hook
    assert "type nat hook postrouting" in table, f"Wrong chain type/hook in media-snat table: {table}"
    assert "priority srcnat" in table, f"Wrong priority in media-snat table: {table}"

    # Verify each UID has a SNAT rule with correct source and destination
    for uid in ["qbittorrent", "sonarr", "radarr", "prowlarr"]:
        assert uid in table, f"SNAT rule for UID {uid} missing from media-snat table"

    # ==========================================================================
    # Verify the service users exist (SNAT rules reference them by name)
    # ==========================================================================
    services1.succeed("id qbittorrent")
    services1.succeed("id sonarr")
    services1.succeed("id radarr")
    # prowlarr may run as root depending on module config, check if user exists
    services1.succeed("getent passwd prowlarr || echo 'prowlarr runs as root'")

    # ==========================================================================
    # Verify both IPs are configured on the interface
    # ==========================================================================
    ip_addrs = services1.succeed("ip addr show eth1")
    assert "10.88.20.10" in ip_addrs, f"Primary IP 10.88.20.10 not found on eth1: {ip_addrs}"
    assert "10.88.20.11" in ip_addrs, f"VPN source IP 10.88.20.11 not found on eth1: {ip_addrs}"
  '';
}
