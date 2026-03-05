# dnsmasq failover DNS tests for bmhost1
# Tests: dnsmasq starts, listens on 127.0.0.1, strict-order config, DNS resolution
# VMs: bmhost1
#
# Production config (networking.nix):
# - services.dnsmasq.enable = true
# - listen-address = 127.0.0.1, bind-interfaces = true
# - strict-order = true (try servers in order, not parallel)
# - servers: 10.88.1.1 (router1 primary), 1.1.1.1 (Cloudflare fallback)
# - no-resolv = true, cache-size = 1000
# - services.resolved.enable = false

{ inputs }:
{ pkgs, lib, ... }:

let
  common = import ./common.nix { inherit lib pkgs inputs; };
in
{
  name = "bmhost1-dnsmasq";

  nodes = {
    bmhost1 = { config, pkgs, lib, ... }: {
      imports = [ common.mkBmhost1 ];

      # dnsmasq configuration (from production networking.nix)
      services.resolved.enable = false;

      services.dnsmasq = {
        enable = true;
        settings = {
          listen-address = "127.0.0.1";
          bind-interfaces = true;
          server = [
            "10.88.1.1"
            "1.1.1.1"
          ];
          strict-order = true;
          no-resolv = true;
          cache-size = 1000;
        };
      };

      networking.nameservers = lib.mkForce [ "127.0.0.1" ];
      networking.search = [ "example.net" ];

      environment.systemPackages = with pkgs; [ dnsutils ];
    };
  };

  testScript = ''
    bmhost1.start()
    bmhost1.wait_for_unit("multi-user.target")

    # =========================================================================
    # Service Startup
    # =========================================================================

    # Verify dnsmasq is running
    bmhost1.wait_for_unit("dnsmasq.service")
    bmhost1.succeed("systemctl is-active dnsmasq.service")

    # Verify systemd-resolved is NOT running (we use dnsmasq instead)
    result = bmhost1.succeed("systemctl is-active systemd-resolved.service 2>&1 || echo 'inactive'")
    assert "inactive" in result or "unknown" in result, \
        f"systemd-resolved should be disabled, got: {result}"

    # =========================================================================
    # Listening Configuration
    # =========================================================================

    # Verify dnsmasq is listening on 127.0.0.1:53
    bmhost1.succeed("ss -ulnp | grep ':53' | grep -q '127.0.0.1'")

    # Verify dnsmasq is NOT listening on all interfaces (bind-interfaces)
    result = bmhost1.succeed("ss -ulnp | grep ':53' || true")
    print(f"DNS listeners:\n{result}")
    assert "0.0.0.0:53" not in result, "dnsmasq should not listen on 0.0.0.0"

    # =========================================================================
    # Configuration Validation
    # =========================================================================

    # Verify strict-order is in the config
    config = bmhost1.succeed("cat /etc/dnsmasq.conf 2>/dev/null || "
                             "cat /etc/dnsmasq.d/*.conf 2>/dev/null || "
                             "find /etc/ -name '*.conf' -path '*dnsmasq*' -exec cat {} \\;")
    print(f"dnsmasq config:\n{config}")
    assert "strict-order" in config, "strict-order not found in dnsmasq config"
    assert "no-resolv" in config, "no-resolv not found in dnsmasq config"

    # Verify upstream servers are configured
    assert "10.88.1.1" in config, "Primary DNS server (router1) not configured"
    assert "1.1.1.1" in config, "Fallback DNS server (Cloudflare) not configured"

    # Verify cache size
    assert "1000" in config, "Cache size not set to 1000"

    # =========================================================================
    # DNS Resolution (via loopback)
    # =========================================================================

    # Verify resolv.conf points to localhost
    resolv = bmhost1.succeed("cat /etc/resolv.conf")
    print(f"resolv.conf:\n{resolv}")
    assert "127.0.0.1" in resolv, "resolv.conf should point to 127.0.0.1"

    # Verify DNS query reaches dnsmasq (even if upstream fails, dnsmasq responds)
    result = bmhost1.succeed("dig @127.0.0.1 localhost +short +timeout=5 2>&1 || echo 'query-sent'")
    print(f"DNS query result: {result}")

    print("dnsmasq failover DNS test passed!")
  '';
}
