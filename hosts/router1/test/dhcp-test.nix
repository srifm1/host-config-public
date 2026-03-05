# DHCP service tests for router1
# Tests: Kea DHCP4 service, lease acquisition, DHCP options
# VMs: router1, isp, client_host

{ inputs }:
{ pkgs, lib, ... }:

let
  common = import ./common.nix { inherit lib pkgs inputs; };
in
{
  name = "router1-dhcp";

  nodes = {
    router1 = common.mkRouter;
    isp = common.mkIsp;
    client_host = common.mkClientHost;
  };

  testScript = builtins.readFile ./scripts/dhcp_test.py;
}
