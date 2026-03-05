# router1 host configuration
# Minimal async-boot router with VLANs, DHCP, DNS, WireGuard, and OpenVPN
#
# MIGRATION NOTE: This host replaces router-vm from the old flake.
# Full rewrite with module-library integration. The test suite should
# catch any functional regressions. Expect some issues on first deployment.

{ config, pkgs, lib, inputs, ... }:

let
  specs = import ./specs.nix;
  networkSpec = inputs.module-library.lib.networkSpec;
  dnsRecords = networkSpec.dns // { domain = networkSpec.domain; };
  wgPeers = import ./wireguard-peers.nix;

  # Helper to format VLAN names
  mkVlanName = id: "vlan${toString id}";

  # Helper to strip CIDR notation
  stripCidr = ip: builtins.head (builtins.split "/" ip);

  # Helper to get network base from gateway IP (e.g., 10.88.1.1 -> 10.88.1)
  getNetworkBase = ip:
    let parts = lib.splitString "." (stripCidr ip);
    in "${builtins.elemAt parts 0}.${builtins.elemAt parts 1}.${builtins.elemAt parts 2}";

  # Classify VLAN into zone based on name and dhcp flag
  # - iot: IoT devices (isolated)
  # - infra: Infrastructure VLANs (full access)
  # - client: WiFi DHCP clients (restricted - less trusted)
  # - trusted-client: Cabled clients and static IPs (full internal access)
  classifyZone = vlan:
    if lib.hasInfix "iot" vlan.name then "iot"
    else if builtins.elem vlan.name [ "infra" "servers" "vms" ] then "infra"
    else if lib.hasPrefix "cabled" vlan.name then "trusted-client"
    else if vlan.dhcp then "client"
    else "trusted-client";

  # Get VLANs for a specific zone
  vlansForZone = zone: builtins.filter (v: classifyZone v == zone) specs.vlans;

  # Get interface names for a zone
  zoneInterfaces = zone: map (v: mkVlanName v.id) (vlansForZone zone);

  # WireGuard interface names from specs
  wgP2sIf = specs.wireguard.p2s.interface;
  wgS2sIf = specs.wireguard.s2s.interface;

  # Generate reverse DNS name (e.g., 10.88.20.10 -> 10.77.10.88.in-addr.arpa.)
  mkReverseName = ip:
    let parts = lib.splitString "." ip;
    in "${builtins.elemAt parts 3}.${builtins.elemAt parts 2}.${builtins.elemAt parts 1}.${builtins.elemAt parts 0}.in-addr.arpa.";

  # Generate forward DNS entries
  forwardEntries = lib.mapAttrsToList
    (name: ip: ''"${name}.${dnsRecords.domain}. A ${ip}"'')
    dnsRecords.records;

  # Generate reverse DNS entries
  reverseEntries = lib.mapAttrsToList
    (name: ip: ''"${mkReverseName ip} PTR ${name}.${dnsRecords.domain}."'')
    dnsRecords.records;

  # Generate router gateway records for each VLAN
  routerVlanEntries = map (vlan:
    let ip = stripCidr vlan.ip;
    in ''"router-${vlan.name}.${dnsRecords.domain}. A ${ip}"''
  ) specs.vlans;

in
{
  imports = [
    ./hardware-configuration.nix
    inputs.module-library.nixosModules.headless
    inputs.module-library.nixosModules.hw-guest
    inputs.module-library.nixosModules.iface-dhcp-native
    inputs.module-library.nixosModules.iface-static-vlan
    inputs.module-library.nixosModules.iface-trunk
    inputs.module-library.nixosModules.kea
    inputs.module-library.nixosModules.unbound
    inputs.module-library.nixosModules.nftables
    inputs.module-library.nixosModules.wireguard-server
    inputs.module-library.nixosModules.openvpn-client
    inputs.module-library.nixosModules.virtiofs-client

    # TUI application suites
    inputs.module-library.nixosModules.apps-tui-core
    inputs.module-library.nixosModules.apps-tui-dev
    inputs.module-library.nixosModules.apps-tui-productivity
  ];

  # Hostname
  networking.hostName = "router1";

  # System state version
  system.stateVersion = "25.11";

  # Identity - who uses this machine
  my.identity.username = "andrew";
  my.identity.profile = "main";

  # Secrets management via sops-nix
  my.secrets.enable = true;

  # Virtiofs mount for secrets key from host
  services.virtiofs-client = {
    enable = true;
    mounts.secrets = {
      tag = "secrets-key";
      mountPoint = "/run/secrets-key";
    };
  };

  # Kernel Forwarding & Hardening
  boot.kernel.sysctl = {
    "net.ipv4.ip_forward" = 1;
    "net.ipv6.conf.all.disable_ipv6" = 1;
    "net.ipv4.conf.all.rp_filter" = 1;
    "net.ipv4.conf.default.rp_filter" = 1;
    "net.ipv4.icmp_echo_ignore_broadcasts" = 1;
  };

  # Boot Stability: Don't wait for any interface
  systemd.network.wait-online.enable = false;

  # =================================================================
  # Network Interfaces Configuration
  # =================================================================

  # WAN interface (DHCP)
  net.iface.dhcp-native.wan = {
    matchMac = lib.mkDefault specs.interfaces.wan.mac;
    rename = "wan";
    carrierTolerance = true;
    requiredForOnline = false;
    forwarding = true;
    routeMetric = 100;
    useDns = false;  # Don't use ISP DNS, use our own unbound
  };

  # Router uses its own unbound for DNS
  networking.nameservers = [ "127.0.0.1" ];
  networking.search = [ "example.net" ];

  # Disable systemd-resolved - we use unbound directly
  services.resolved.enable = false;

  # LAN trunk interface
  net.iface.trunk.trunk = {
    matchMac = specs.interfaces.trunk.mac;
    rename = "trunk";
    carrierTolerance = true;
    requiredForOnline = false;
    forwarding = false;
  };

  # VLAN interfaces
  net.iface.static-vlan = lib.listToAttrs (map (vlan: {
    name = mkVlanName vlan.id;
    value = {
      parent = "trunk";
      vlanId = vlan.id;
      address = vlan.ip;
      gateway = null;
      dns = [];
      forwarding = true;
      carrierTolerance = true;
      requiredForOnline = false;
    };
  }) specs.vlans);

  # =================================================================
  # DHCP Server (Kea)
  # =================================================================
  services.kea-server = {
    enable = true;
    interfaces = map (v: mkVlanName v.id) (builtins.filter (v: v.dhcp) specs.vlans);
    subnets = map (vlan:
      let
        gateway = stripCidr vlan.ip;
        networkBase = getNetworkBase vlan.ip;
        domainName = if lib.hasInfix "iot" vlan.name
          then "iot.${dnsRecords.domain}"
          else dnsRecords.domain;
      in {
        subnet = "${networkBase}.0/24";
        pools = [ "${networkBase}.100 - ${networkBase}.200" ];
        interface = mkVlanName vlan.id;
        routers = [ gateway ];
        dnsServers = [ gateway ];
        domainName = domainName;
      }
    ) (builtins.filter (v: v.dhcp) specs.vlans);
    validLifetime = 7200;
    maxValidLifetime = 86400;
  };

  # =================================================================
  # DNS Server (Unbound)
  # =================================================================
  services.unbound-server = {
    enable = true;

    # Listen on localhost, VLAN gateway IPs, and WireGuard gateway IPs
    interfaces = [ "127.0.0.1" ]
      ++ (map (v: stripCidr v.ip) specs.vlans)
      ++ [
        (stripCidr specs.wireguard.p2s.gateway)
        (stripCidr specs.wireguard.s2s.gateway)
      ];

    # Allow queries from internal networks and VPN networks
    accessControl = [
      { subnet = "127.0.0.0/8"; action = "allow"; }
      { subnet = "10.88.0.0/16"; action = "allow"; }
      { subnet = "10.89.0.0/16"; action = "allow"; }
      { subnet = specs.wireguard.p2s.network; action = "allow"; }
      { subnet = specs.wireguard.s2s.network; action = "allow"; }
    ];

    # Local zones
    localZones = [
      { zone = "${dnsRecords.domain}."; type = "transparent"; }
    ] ++ (map (zone: { zone = zone; type = "static"; }) dnsRecords.reverseZones)
      # Subdomain redirect zones (wildcard-like behavior)
      ++ (map (sz: { zone = sz.zone; type = "redirect"; }) (dnsRecords.subdomainZones or []));

    # Local DNS records
    localData = forwardEntries ++ reverseEntries ++ routerVlanEntries ++ dnsRecords.extraRecords
      # Subdomain redirect zone A records
      ++ (map (sz: ''"${sz.zone} A ${sz.ip}"'') (dnsRecords.subdomainZones or []));

    # Forward external queries to Cloudflare DNS-over-TLS
    forwardZones = [{
      name = ".";
      forwardAddrs = [
        "1.1.1.1@853#cloudflare-dns.com"
        "1.0.0.1@853#cloudflare-dns.com"
      ];
      forwardTlsUpstream = true;
    }];

    enableIPv6 = false;
    cacheMinTtl = 300;
    cacheMaxTtl = 86400;
    prefetch = true;
    numThreads = 2;
    msgCacheSize = "50m";
    rrsetCacheSize = "100m";
  };

  # =================================================================
  # Firewall (nftables)
  # =================================================================
  services.nftables-firewall = {
    enable = true;

    zones = {
      infra = { interfaces = zoneInterfaces "infra"; };
      trusted-client = { interfaces = zoneInterfaces "trusted-client" ++ [ wgP2sIf ]; };
      client = { interfaces = zoneInterfaces "client"; };
      iot = { interfaces = zoneInterfaces "iot"; };
      vpn-infra = { interfaces = [ wgS2sIf ]; };
      dhcp = { interfaces = map (v: mkVlanName v.id) (builtins.filter (v: v.dhcp) specs.vlans); };
    };

    wanInterface = "wan";

    # Trusted devices - full access regardless of which network they're on
    trustedDevices = [
      { mac = "aa:bb:cc:dd:ee:01"; description = "devlaptop1 wired"; }
      { mac = "aa:bb:cc:dd:ee:02"; description = "devlaptop1 wifi"; }
    ];

    inputRules = ''
      # SSH access
      # - Infra: unlimited
      # - Trusted-client (interface): unlimited
      # - Client: rate limited
      iifname @infra_ifs tcp dport 22 accept
      iifname @trusted_client_ifs tcp dport 22 accept
      iifname @client_ifs tcp dport 22 ct state new limit rate 10/minute accept

      # DNS from all internal networks
      iifname != "wan" tcp dport 53 accept
      iifname != "wan" udp dport 53 accept

      # DHCP from DHCP-enabled networks only
      iifname @dhcp_ifs udp dport 67 accept

      # WireGuard UDP ports from WAN
      iifname "wan" udp dport ${toString specs.wireguard.p2s.port} accept
      iifname "wan" udp dport ${toString specs.wireguard.s2s.port} accept

      # VPN S2S zone access to router services (infra-level)
      iifname @vpn_infra_ifs tcp dport 22 accept
      iifname @vpn_infra_ifs tcp dport 53 accept
      iifname @vpn_infra_ifs udp dport 53 accept
      # Note: P2S clients are now in trusted-client zone, handled above
    '';

    forwardRules = ''
      # Infra zone -> anywhere (full access)
      iifname @infra_ifs accept

      # Trusted-client zone -> anywhere (interface-based)
      iifname @trusted_client_ifs accept

      # Client zone -> internet + limited internal services
      iifname @client_ifs oifname "wan" accept
      iifname @client_ifs oifname "vlan20" tcp dport { 80, 443, 445 } accept
      iifname @client_ifs oifname "vlan10" tcp dport { 445, 8443 } accept

      # VPN S2S zone -> anywhere (infra-level, full trusted access)
      iifname @vpn_infra_ifs accept

      # Note: P2S clients are now in trusted-client zone, handled above

      # Allow infra to reach VPN networks (for management)
      iifname @infra_ifs oifname @vpn_infra_ifs accept

      # IoT zone -> internet only (fully isolated from internal networks)
      iifname @iot_ifs oifname "wan" accept
      iifname @iot_ifs limit rate 5/second log prefix "[nft-iot-block] "
      iifname @iot_ifs drop
    '';

    natRules = ''
      # Masquerade all internal traffic to WAN
      oifname "wan" ip saddr 10.88.0.0/16 masquerade
      oifname "wan" ip saddr 10.89.0.0/16 masquerade

      # Masquerade VPN P2S traffic to WAN (for internet access)
      oifname "wan" ip saddr ${specs.wireguard.p2s.network} masquerade

      # Masquerade traffic exiting via OpenVPN tunnel
      oifname "${specs.openvpn.interface}" masquerade comment "OpenVPN NAT"
    '';

    enableLogging = true;
    logPrefix = "[nft-drop] ";
    logRateLimit = "5/second";
  };

  # =================================================================
  # WireGuard VPN Server
  # =================================================================
  services.wireguard-server = {
    enable = true;
    interfaces = {
      # P2S: Point-to-Site VPN for remote clients (phones, laptops)
      ${wgP2sIf} = {
        ips = [ specs.wireguard.p2s.gateway ];
        listenPort = specs.wireguard.p2s.port;
        privateKeyFile = wgPeers.p2s.privateKeyFile;
        peers = wgPeers.p2s.peers;
        enableForwarding = true;
        disableRpFilter = true;
      };

      # S2S: Site-to-Site VPN for inter-router connections
      ${wgS2sIf} = {
        ips = [ specs.wireguard.s2s.gateway ];
        listenPort = specs.wireguard.s2s.port;
        privateKeyFile = wgPeers.s2s.privateKeyFile;
        peers = wgPeers.s2s.peers;
        enableForwarding = true;
        disableRpFilter = true;
      };
    };
    openFirewall = false;  # We handle firewall rules manually above
  };

  # =================================================================
  # OpenVPN Client (with policy routing and kill switch)
  # =================================================================
  services.client.networking.openvpn = lib.mkIf specs.openvpn.enable {
    enable = true;
    servers.provider = {
      configFile = ./openvpn-config/provider.ovpn;
      credentialsFile = "/etc/openvpn/credentials";
      interface = specs.openvpn.interface;
      autoStart = true;
      ignoreDns = true;
      policyRouting = {
        enable = true;
        fwmark = specs.openvpn.fwmark;
        vpnSources = specs.openvpn.vpnSources;
        wanInterface = "wan";
      };
    };
  };

  # =================================================================
  # Additional Packages
  # =================================================================
  environment.systemPackages = with pkgs; [
    dnsutils
    jq
    nftables
    wireguard-tools
    openvpn
  ];
}
