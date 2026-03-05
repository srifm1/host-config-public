# Common node definitions for router1 tests
# Shared between all split test files to avoid duplication

{ lib, pkgs, inputs }:

let
  specs = import ../specs.nix;
  wgKeys = import ./wireguard-test-keys.nix;
  ovpnKeys = import ./openvpn-test-keys.nix;
  testMocks = import ../../../test-lib/mocks.nix { inherit lib; };
in
{
  inherit specs wgKeys ovpnKeys;

  # ===========================================================================
  # ROUTER1 NODE
  # ===========================================================================
  # mkRouter: captures inputs from common.nix's scope and makes it available to modules
  mkRouter = { config, pkgs, lib, ... }@moduleArgs: {
    imports = [
      # Import router1/default.nix with inputs injected from our closure
      (import ../default.nix (moduleArgs // { inherit inputs; }))
      testMocks.hmMock
      testMocks.identityMock
      testMocks.commonTestOverrides
    ];

    # Configuration (using top-level attributes, not nested config)
    networking.hostName = "router1";

    # Hardware specs
    virtualisation = {
      memorySize = specs.memory;
      cores = specs.cores;
      # Use interfaces instead of vlans to prevent auto-configuration
      # By default, vlans = [1 2] would auto-create network configs for eth1/eth2
      # With interfaces, we can disable auto IP assignment (assignIP defaults to false)
      interfaces = {
        eth1.vlan = 1;  # WAN - DHCP configured by our dhcp-native module
        eth2.vlan = 2;  # Trunk - manually configured for VLANs by our trunk module
      };
    };

    # Management interface
    systemd.network.networks."99-management" = {
      matchConfig.Name = "eth0";
      networkConfig.DHCP = "yes";
      dhcpV4Config.RouteMetric = 2048;
    };

    # WAN interface override for VM - disable renaming to avoid test framework race conditions
    # See: https://github.com/NixOS/nixpkgs/issues/39069
    net.iface.dhcp-native.wan.matchMac = lib.mkForce null;
    net.iface.dhcp-native.wan.matchName = lib.mkForce "eth1";
    net.iface.dhcp-native.wan.rename = lib.mkForce null;

    # LAN trunk interface override for VM - disable renaming
    net.iface.trunk.trunk.matchMac = lib.mkForce null;
    net.iface.trunk.trunk.matchName = lib.mkForce "eth2";
    net.iface.trunk.trunk.rename = lib.mkForce null;

    # Override nftables WAN interface since we disabled renaming (eth1 instead of wan)
    services.nftables-firewall.wanInterface = lib.mkForce "eth1";
    services.nftables-firewall.inputRules = lib.mkForce ''
      # SSH access
      # - Infra: unlimited
      # - Trusted-client (includes wg-p2s): unlimited
      # - Client: rate limited
      iifname @infra_ifs tcp dport 22 accept
      iifname @trusted_client_ifs tcp dport 22 accept
      iifname @client_ifs tcp dport 22 ct state new limit rate 10/minute accept

      # DNS from all internal networks
      iifname != "eth1" tcp dport 53 accept
      iifname != "eth1" udp dport 53 accept

      # DHCP from DHCP-enabled networks only
      iifname @dhcp_ifs udp dport 67 accept

      # WireGuard UDP ports from WAN (eth1 in tests)
      iifname "eth1" udp dport 51820 accept
      iifname "eth1" udp dport 51821 accept

      # VPN S2S zone access to router services (infra-level)
      iifname @vpn_infra_ifs tcp dport 22 accept
      iifname @vpn_infra_ifs tcp dport 53 accept
      iifname @vpn_infra_ifs udp dport 53 accept
      # Note: P2S clients are now in trusted-client zone, handled above
    '';
    services.nftables-firewall.forwardRules = lib.mkForce ''
      # Infra zone -> anywhere (full access)
      iifname @infra_ifs accept

      # Trusted-client zone -> anywhere (includes wg-p2s, interface-based)
      iifname @trusted_client_ifs accept

      # Client zone -> internet + limited internal services
      iifname @client_ifs oifname "eth1" accept
      iifname @client_ifs oifname "vlan20" tcp dport { 80, 443, 445 } accept
      iifname @client_ifs oifname "vlan10" tcp dport { 445, 8443 } accept

      # VPN S2S zone -> anywhere (infra-level, full trusted access)
      iifname @vpn_infra_ifs accept

      # Note: P2S clients are now in trusted-client zone, handled above

      # Allow infra to reach VPN networks (for management)
      iifname @infra_ifs oifname @vpn_infra_ifs accept

      # IoT zone -> internet only (fully isolated from internal networks)
      iifname @iot_ifs oifname "eth1" accept
      iifname @iot_ifs limit rate 5/second log prefix "[nft-iot-block] "
      iifname @iot_ifs drop
    '';
    services.nftables-firewall.natRules = lib.mkForce ''
      oifname "eth1" ip saddr 10.88.0.0/16 masquerade
      oifname "eth1" ip saddr 10.89.0.0/16 masquerade
      oifname "eth1" ip saddr 10.77.0.0/16 masquerade
      oifname "tun0" masquerade comment "OpenVPN NAT"
    '';

    # OpenVPN policy routing also needs eth1
    services.client.networking.openvpn.servers.provider.policyRouting.wanInterface = lib.mkForce "eth1";

    # Override static VLAN parent interface to match unrenamed trunk
    # Must match the structure in router1/default.nix
    net.iface.static-vlan = lib.mkForce (
      let
        mkVlanName = id: "vlan${toString id}";
        localSpecs = import ../specs.nix;
      in
      lib.listToAttrs (map (vlan: {
        name = mkVlanName vlan.id;
        value = {
          parent = "eth2";  # Use unrenamed interface (instead of "trunk")
          vlanId = vlan.id;
          address = vlan.ip;
          gateway = null;
          dns = [];
          forwarding = true;
          carrierTolerance = true;
          requiredForOnline = false;
        };
      }) localSpecs.vlans)
    );

    # Test tools
    environment.systemPackages = with pkgs; [ dnsutils jq nftables wireguard-tools ];

    # WireGuard test keys
    environment.etc."wireguard/wg-p2s-private".text = wgKeys.router.p2s.privateKey;
    environment.etc."wireguard/wg-p2s-private".mode = "0600";
    environment.etc."wireguard/wg-s2s-private".text = wgKeys.router.s2s.privateKey;
    environment.etc."wireguard/wg-s2s-private".mode = "0600";

    # Override WireGuard configuration for tests
    services.wireguard-server.interfaces = lib.mkForce {
      wg-p2s = {
        ips = [ specs.wireguard.p2s.gateway ];
        listenPort = specs.wireguard.p2s.port;
        privateKeyFile = "/etc/wireguard/wg-p2s-private";
        peers = [{
          publicKey = wgKeys.p2sClient.publicKey;
          allowedIPs = [ "10.77.100.10/32" ];
        }];
        enableForwarding = true;
        disableRpFilter = true;
      };
      wg-s2s = {
        ips = [ specs.wireguard.s2s.gateway ];
        listenPort = specs.wireguard.s2s.port;
        privateKeyFile = "/etc/wireguard/wg-s2s-private";
        peers = [{
          publicKey = wgKeys.s2sPeer.publicKey;
          allowedIPs = [ "10.77.200.2/32" "10.77.50.0/24" ];
        }];
        enableForwarding = true;
        disableRpFilter = true;
      };
    };
  };

  # ===========================================================================
  # ISP NODE (DHCP server on WAN segment)
  # ===========================================================================
  mkIsp = { config, pkgs, ... }: {
    virtualisation.vlans = [ 1 ];
    networking.interfaces.eth1.ipv4.addresses = [{
      address = "192.0.2.1";
      prefixLength = 24;
    }];
    services.kea.dhcp4 = {
      enable = true;
      settings = {
        interfaces-config.interfaces = [ "eth1" ];
        lease-database = { type = "memfile"; persist = false; };
        subnet4 = [{
          id = 1;
          subnet = "192.0.2.0/24";
          pools = [{ pool = "192.0.2.100 - 192.0.2.200"; }];
          option-data = [{ name = "routers"; data = "192.0.2.1"; }];
        }];
      };
    };
    networking.firewall.allowedUDPPorts = [ 67 68 ];
  };

  # ===========================================================================
  # INFRA HOST (VLAN 10 - static IP)
  # ===========================================================================
  mkInfraHost = { config, pkgs, ... }: {
    virtualisation.vlans = [ 2 ];

    networking.firewall.enable = false;
    networking.useNetworkd = true;
    networking.useDHCP = false;
    networking.networkmanager.enable = false;

    systemd.network = {
      enable = true;

      netdevs."20-vlan10" = {
        netdevConfig = { Kind = "vlan"; Name = "vlan10"; };
        vlanConfig.Id = 10;
      };

      networks."10-trunk" = {
        matchConfig.Name = "eth1";
        networkConfig = {
          VLAN = [ "vlan10" ];
          LinkLocalAddressing = "no";
          ConfigureWithoutCarrier = true;
        };
        linkConfig.RequiredForOnline = "no";
      };

      networks."30-vlan10" = {
        matchConfig.Name = "vlan10";
        networkConfig = {
          Address = "10.88.1.50/24";
          Gateway = "10.88.1.1";
          DNS = "10.88.1.1";
          ConfigureWithoutCarrier = true;
        };
      };
    };

    systemd.network.wait-online.enable = false;

    # Test services for firewall traffic tests
    systemd.services.test-service-allowed = {
      description = "Test service on allowed port 8443";
      wantedBy = [ "multi-user.target" ];
      after = [ "network.target" ];
      serviceConfig = {
        ExecStart = "${pkgs.python3}/bin/python3 -m http.server 8443 --bind 0.0.0.0";
        Restart = "always";
      };
    };

    systemd.services.test-service-blocked = {
      description = "Test service on blocked port 9999";
      wantedBy = [ "multi-user.target" ];
      after = [ "network.target" ];
      serviceConfig = {
        ExecStart = "${pkgs.python3}/bin/python3 -m http.server 9999 --bind 0.0.0.0";
        Restart = "always";
      };
    };

    environment.systemPackages = with pkgs; [ dnsutils jq netcat ];
  };

  # ===========================================================================
  # CLIENT HOST (VLAN 11 - DHCP)
  # ===========================================================================
  mkClientHost = { config, pkgs, ... }: {
    virtualisation.vlans = [ 2 ];

    networking.firewall.enable = false;
    networking.useNetworkd = true;
    networking.useDHCP = false;
    networking.networkmanager.enable = false;

    systemd.network = {
      enable = true;

      netdevs."20-vlan11" = {
        netdevConfig = { Kind = "vlan"; Name = "vlan11"; };
        vlanConfig.Id = 11;
      };

      networks."10-trunk" = {
        matchConfig.Name = "eth1";
        networkConfig = {
          VLAN = [ "vlan11" ];
          LinkLocalAddressing = "no";
          ConfigureWithoutCarrier = true;
        };
        linkConfig.RequiredForOnline = "no";
      };

      networks."30-vlan11" = {
        matchConfig.Name = "vlan11";
        networkConfig = { DHCP = "yes"; ConfigureWithoutCarrier = true; };
        dhcpV4Config = { UseDNS = true; UseRoutes = true; };
      };
    };

    systemd.network.wait-online.enable = false;
    environment.systemPackages = with pkgs; [ dnsutils netcat jq ];
  };

  # ===========================================================================
  # IOT HOST (VLAN 12 - DHCP, isolated)
  # ===========================================================================
  mkIotHost = { config, pkgs, ... }: {
    virtualisation.vlans = [ 2 ];

    networking.firewall.enable = false;
    networking.useNetworkd = true;
    networking.useDHCP = false;
    networking.networkmanager.enable = false;

    systemd.network = {
      enable = true;

      netdevs."20-vlan12" = {
        netdevConfig = { Kind = "vlan"; Name = "vlan12"; };
        vlanConfig.Id = 12;
      };

      networks."10-trunk" = {
        matchConfig.Name = "eth1";
        networkConfig = {
          VLAN = [ "vlan12" ];
          LinkLocalAddressing = "no";
          ConfigureWithoutCarrier = true;
        };
        linkConfig.RequiredForOnline = "no";
      };

      networks."30-vlan12" = {
        matchConfig.Name = "vlan12";
        networkConfig = { DHCP = "yes"; ConfigureWithoutCarrier = true; };
        dhcpV4Config = { UseDNS = true; UseRoutes = true; };
      };
    };

    systemd.network.wait-online.enable = false;
    environment.systemPackages = with pkgs; [ jq ];
  };

  # ===========================================================================
  # WIREGUARD P2S CLIENT (external, connects via WAN)
  # ===========================================================================
  mkWgP2sClient = { config, pkgs, ... }: {
    virtualisation.vlans = [ 1 ];

    networking.firewall.enable = false;
    networking.useNetworkd = true;
    networking.useDHCP = false;
    networking.networkmanager.enable = false;

    systemd.network = {
      enable = true;
      networks."10-wan" = {
        matchConfig.Name = "eth1";
        address = [ "192.0.2.50/24" ];
        gateway = [ "192.0.2.1" ];
        networkConfig.ConfigureWithoutCarrier = true;
      };
    };

    environment.systemPackages = with pkgs; [ wireguard-tools dnsutils netcat jq ];

    environment.etc."wireguard/wg0-private".text = wgKeys.p2sClient.privateKey;
    environment.etc."wireguard/wg0-private".mode = "0600";

    networking.wireguard.interfaces.wg0 = {
      ips = [ "10.77.100.10/24" ];
      privateKeyFile = "/etc/wireguard/wg0-private";

      peers = [{
        publicKey = wgKeys.router.p2s.publicKey;
        endpoint = "192.0.2.100:${toString specs.wireguard.p2s.port}";
        allowedIPs = [
          "10.88.0.0/16"
          "10.89.0.0/16"
          "10.77.100.0/24"
        ];
        persistentKeepalive = 25;
      }];
    };

    systemd.network.wait-online.enable = false;
  };

  # ===========================================================================
  # WIREGUARD S2S PEER (remote site router)
  # ===========================================================================
  mkWgS2sPeer = { config, pkgs, ... }: {
    virtualisation.vlans = [ 1 ];

    networking.firewall.enable = false;
    networking.useNetworkd = true;
    networking.useDHCP = false;
    networking.networkmanager.enable = false;

    boot.kernel.sysctl."net.ipv4.ip_forward" = 1;

    systemd.network = {
      enable = true;
      networks."10-wan" = {
        matchConfig.Name = "eth1";
        address = [ "192.0.2.60/24" ];
        gateway = [ "192.0.2.1" ];
        networkConfig.ConfigureWithoutCarrier = true;
      };
      networks."20-internal" = {
        matchConfig.Name = "lo";
        address = [ "10.77.50.1/24" ];
      };
    };

    environment.systemPackages = with pkgs; [ wireguard-tools dnsutils netcat jq ];

    environment.etc."wireguard/wg0-private".text = wgKeys.s2sPeer.privateKey;
    environment.etc."wireguard/wg0-private".mode = "0600";

    networking.wireguard.interfaces.wg0 = {
      ips = [ "10.77.200.2/30" ];
      privateKeyFile = "/etc/wireguard/wg0-private";

      peers = [{
        publicKey = wgKeys.router.s2s.publicKey;
        endpoint = "192.0.2.100:${toString specs.wireguard.s2s.port}";
        allowedIPs = [
          "10.88.0.0/16"
          "10.89.0.0/16"
          "10.77.100.0/24"
          "10.77.200.0/30"
        ];
        persistentKeepalive = 25;
      }];
    };

    systemd.network.wait-online.enable = false;
  };

  # ===========================================================================
  # OPENVPN TEST SERVER (mock VPN endpoint on WAN segment)
  # Provides a minimal OpenVPN server for testing tunnel establishment
  # ===========================================================================
  mkVpnServer = { config, pkgs, ... }: {
    virtualisation.vlans = [ 1 ];

    networking.firewall.enable = false;
    networking.useNetworkd = true;
    networking.useDHCP = false;
    networking.networkmanager.enable = false;

    boot.kernel.sysctl."net.ipv4.ip_forward" = 1;

    systemd.network = {
      enable = true;
      networks."10-wan" = {
        matchConfig.Name = "eth1";
        address = [ "192.0.2.200/24" ];
        gateway = [ "192.0.2.1" ];
        networkConfig.ConfigureWithoutCarrier = true;
      };
    };

    systemd.network.wait-online.enable = false;

    environment.systemPackages = with pkgs; [ openvpn netcat ];

    # Pre-generated test keys (from openvpn-test-keys.nix)
    environment.etc."openvpn/server/ca.crt".text = ovpnKeys.ca.cert;
    environment.etc."openvpn/server/ca.key" = {
      text = ovpnKeys.ca.key;
      mode = "0600";
    };
    environment.etc."openvpn/server/server.crt".text = ovpnKeys.server.cert;
    environment.etc."openvpn/server/server.key" = {
      text = ovpnKeys.server.key;
      mode = "0600";
    };
    environment.etc."openvpn/server/dh.pem".text = ovpnKeys.dh;

    # Simple OpenVPN server
    systemd.services.openvpn-server = {
      description = "OpenVPN Test Server";
      wantedBy = [ "multi-user.target" ];
      after = [ "network.target" ];
      serviceConfig = {
        ExecStart = "${pkgs.openvpn}/bin/openvpn --config /etc/openvpn/server.conf";
        Restart = "always";
      };
    };

    environment.etc."openvpn/server.conf".text = ''
      dev tun
      proto udp
      port 1194
      topology subnet
      server 10.99.0.0 255.255.255.0
      ca /etc/openvpn/server/ca.crt
      cert /etc/openvpn/server/server.crt
      key /etc/openvpn/server/server.key
      dh /etc/openvpn/server/dh.pem
      data-ciphers AES-256-GCM:AES-128-GCM
      keepalive 10 60
      persist-key
      persist-tun
      verb 3
      # Push default route so client routes through us
      push "redirect-gateway def1"
      # Simple auth - accept any username/password
      auth-user-pass-verify /etc/openvpn/auth.sh via-env
      script-security 2
      verify-client-cert none
      username-as-common-name
    '';

    # Auth script that accepts any credentials
    environment.etc."openvpn/auth.sh" = {
      mode = "0755";
      text = ''
        #!/bin/sh
        # Accept any username/password for testing
        exit 0
      '';
    };

    # HTTP server on VPN subnet to verify tunnel is working
    systemd.services.vpn-test-http = {
      description = "HTTP server on VPN server for connectivity test";
      wantedBy = [ "multi-user.target" ];
      after = [ "network.target" ];
      serviceConfig = {
        ExecStart = "${pkgs.python3}/bin/python3 -m http.server 80 --bind 0.0.0.0";
        Restart = "always";
      };
    };
  };

  # ===========================================================================
  # VPN SOURCE HOST (VLAN 20 - static IP, configured for VPN routing)
  # IP matches vpnSources in specs.nix (10.88.20.11 = services1 media services)
  # ===========================================================================
  mkVpnSourceHost = { config, pkgs, ... }: {
    virtualisation.vlans = [ 2 ];

    networking.firewall.enable = false;
    networking.useNetworkd = true;
    networking.useDHCP = false;
    networking.networkmanager.enable = false;

    systemd.network = {
      enable = true;

      netdevs."20-vlan20" = {
        netdevConfig = { Kind = "vlan"; Name = "vlan20"; };
        vlanConfig.Id = 20;
      };

      networks."10-trunk" = {
        matchConfig.Name = "eth1";
        networkConfig = {
          VLAN = [ "vlan20" ];
          LinkLocalAddressing = "no";
          ConfigureWithoutCarrier = true;
        };
        linkConfig.RequiredForOnline = "no";
      };

      # IP 10.88.20.11 - matches vpnSources in specs.nix (services1 media services)
      networks."30-vlan20" = {
        matchConfig.Name = "vlan20";
        networkConfig = {
          Address = "10.88.20.11/24";
          Gateway = "10.88.20.1";
          DNS = "10.88.20.1";
          ConfigureWithoutCarrier = true;
        };
      };
    };

    systemd.network.wait-online.enable = false;
    environment.systemPackages = with pkgs; [ dnsutils netcat jq curl ];
  };

  # ===========================================================================
  # EXTERNAL TARGET (on WAN segment, represents internet destination)
  # Used to verify VPN routing - reachable directly from WAN or via VPN
  # ===========================================================================
  mkExternalTarget = { config, pkgs, ... }: {
    virtualisation.vlans = [ 1 ];

    networking.firewall.enable = false;
    networking.useNetworkd = true;
    networking.useDHCP = false;
    networking.networkmanager.enable = false;

    systemd.network = {
      enable = true;
      networks."10-wan" = {
        matchConfig.Name = "eth1";
        address = [ "192.0.2.250/24" ];
        gateway = [ "192.0.2.1" ];
        networkConfig.ConfigureWithoutCarrier = true;
      };
    };

    systemd.network.wait-online.enable = false;

    # HTTP server to test connectivity
    systemd.services.test-http = {
      description = "HTTP server for connectivity test";
      wantedBy = [ "multi-user.target" ];
      after = [ "network.target" ];
      serviceConfig = {
        ExecStart = "${pkgs.python3}/bin/python3 -m http.server 80 --bind 0.0.0.0";
        Restart = "always";
      };
    };

    environment.systemPackages = with pkgs; [ netcat ];
  };
}
