# WireGuard VPN tests for router1
# Tests: P2S tunnel, S2S tunnel, VPN zone access levels, isolation
# VMs: router1, isp, infra_host, wg_p2s_client, wg_s2s_peer

{ inputs }:
{ pkgs, lib, ... }:

let
  common = import ./common.nix { inherit lib pkgs inputs; };
in
{
  name = "router1-wireguard";

  nodes = {
    router1 = common.mkRouter;
    isp = common.mkIsp;
    infra_host = common.mkInfraHost;
    wg_p2s_client = common.mkWgP2sClient;
    wg_s2s_peer = common.mkWgS2sPeer;
  };

  testScript = builtins.readFile ./scripts/wireguard_test.py;
}
