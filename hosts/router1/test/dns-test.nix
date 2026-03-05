# DNS service tests for router1
# Tests: Unbound service, internal DNS resolution, reverse DNS, cache
# VMs: router1 only

{ inputs }:
{ pkgs, lib, ... }:

let
  common = import ./common.nix { inherit lib pkgs inputs; };
in
{
  name = "router1-dns";

  nodes = {
    router1 = common.mkRouter;
    isp = common.mkIsp;  # Needed for WAN DHCP so router fully boots
  };

  testScript = builtins.readFile ./scripts/dns_test.py;
}
