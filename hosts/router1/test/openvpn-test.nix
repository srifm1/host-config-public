# OpenVPN policy routing tests for router1
# Tests: VPN tunnel, policy routing, kill switch, internal access
# VMs: router1, isp, vpn_server, vpn_source_host, infra_host, external_target

{ inputs }:
{ pkgs, lib, ... }:

let
  common = import ./common.nix { inherit lib pkgs inputs; };
  specs = common.specs;
  ovpnKeys = common.ovpnKeys;
in
{
  name = "router1-openvpn";

  nodes = {
    # Router with OpenVPN client configured for test server
    router1 = { config, pkgs, lib, ... }: {
      imports = [ common.mkRouter ];

      # Override OpenVPN config to connect to test VPN server
      services.client.networking.openvpn.servers.provider.configFile = lib.mkForce (pkgs.writeText "test-provider.ovpn" ''
        client
        proto udp
        remote 192.0.2.200 1194
        resolv-retry infinite
        nobind
        persist-key
        persist-tun
        ca /etc/openvpn/test-ca.crt
        verb 3
      '');

      # Pre-generated CA cert for client
      environment.etc."openvpn/test-ca.crt".text = ovpnKeys.ca.cert;

      # Test credentials (auth server accepts anything)
      environment.etc."openvpn/credentials".text = ''
        testuser
        testpass
      '';
    };

    isp = common.mkIsp;
    vpn_server = common.mkVpnServer;
    vpn_source_host = common.mkVpnSourceHost;
    infra_host = common.mkInfraHost;
    external_target = common.mkExternalTarget;
  };

  testScript = builtins.readFile ./scripts/openvpn_test.py;
}
