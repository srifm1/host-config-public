# Boot and networking initialization tests for router1
# Tests: async boot, WAN DHCP acquisition, VLAN interface creation
# VMs: router1, isp

{ inputs }:
{ pkgs, lib, ... }:

let
  common = import ./common.nix { inherit lib pkgs inputs; };
in
{
  name = "router1-boot";

  nodes = {
    router1 = common.mkRouter;
    isp = common.mkIsp;
  };

  testScript = builtins.readFile ./scripts/boot_test.py;
}
