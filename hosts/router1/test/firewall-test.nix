# Firewall tests for router1
# Tests: nftables rules, zone sets, NAT, traffic flow between zones
# VMs: router1, isp, infra_host, client_host, iot_host

{ inputs }:
{ pkgs, lib, ... }:

let
  common = import ./common.nix { inherit lib pkgs inputs; };
in
{
  name = "router1-firewall";

  nodes = {
    router1 = common.mkRouter;
    isp = common.mkIsp;
    infra_host = common.mkInfraHost;
    client_host = common.mkClientHost;
    iot_host = common.mkIotHost;
  };

  testScript = builtins.readFile ./scripts/firewall_test.py;
}
