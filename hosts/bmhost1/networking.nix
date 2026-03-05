{ config, lib, pkgs, inputs, ... }:

let
  networkSpec = inputs.module-library.lib.networkSpec;
in
{
  # bmhost1 Simplified Network Configuration
  #
  # Architecture:
  #   enp9s0 (WAN) → br-wan → router1 VM (wan interface, DHCP from ISP)
  #   enp8s0 (LAN) → br-lan → router1 VM (trunk interface, all VLANs)
  #                    ↓
  #   vlan10 on br-lan → bmhost1 infrastructure access (10.88.1.50)
  #   vlan20 on br-lan → br20 → services1 VM network

  networking = {
    useNetworkd = true;
    useDHCP = false;
  };

  systemd.network.enable = true;

  # Kernel modules for bridging and VLANs
  boot.kernelModules = [
    "bridge"
    "8021q"
    "br_netfilter"
    "tun"
  ];

  boot.kernel.sysctl = {
    "net.ipv4.ip_forward" = 1;
    "net.ipv6.conf.all.forwarding" = 1;
    # Disable bridge netfilter for pure L2 bridging
    "net.bridge.bridge-nf-call-iptables" = 0;
    "net.bridge.bridge-nf-call-ip6tables" = 0;
    "net.bridge.bridge-nf-call-arptables" = 0;
  };

  # Bridge definitions
  networking.bridges = {
    # WAN bridge - passes physical WAN to router1 VM (isolated from host)
    "br-wan" = { interfaces = [ "enp9s0" ]; };

    # LAN trunk bridge - passes physical LAN to router1 VM (carries all VLANs)
    "br-lan" = { interfaces = [ "enp8s0" ]; };

    # VM network bridge - for services1 VM
    "br20" = { interfaces = [ "vlan20" ]; };
  };

  # VLAN interfaces on LAN trunk bridge
  networking.vlans = {
    # Infrastructure VLAN - bmhost1's network access
    "vlan10" = { id = 10; interface = "br-lan"; };
    # VM network VLAN - for services1
    "vlan20" = { id = 20; interface = "br-lan"; };
  };

  # Disable DHCP on physical interfaces
  networking.interfaces.enp8s0.useDHCP = false;
  networking.interfaces.enp9s0.useDHCP = false;

  systemd.network.networks = {
    # Physical LAN interface - enslaved to br-lan
    "10-enp8s0" = {
      matchConfig.Name = "enp8s0";
      networkConfig = {
        Bridge = "br-lan";
        ConfigureWithoutCarrier = true;
      };
      linkConfig.RequiredForOnline = "no";
    };

    # Physical WAN interface - enslaved to br-wan (isolated from host)
    "10-enp9s0" = {
      matchConfig.Name = "enp9s0";
      networkConfig = {
        Bridge = "br-wan";
        ConfigureWithoutCarrier = true;
        DHCP = "no";
        IPv6AcceptRA = false;
        LinkLocalAddressing = "no";
      };
      linkConfig.RequiredForOnline = "no";
    };

    # WAN bridge - no IP, just passes traffic to router1 VM
    "20-br-wan" = {
      matchConfig.Name = "br-wan";
      networkConfig = {
        ConfigureWithoutCarrier = true;
        DHCP = "no";
        IPv4Forwarding = "no";
        IPv6Forwarding = "no";
      };
      linkConfig.RequiredForOnline = "no";
    };

    # LAN trunk bridge - no IP, passes all VLAN traffic to router1 VM
    "20-br-lan" = {
      matchConfig.Name = "br-lan";
      networkConfig = {
        ConfigureWithoutCarrier = true;
        DHCP = "no";
        VLAN = [ "vlan10" "vlan20" ];
      };
      linkConfig.RequiredForOnline = "no";
    };

    # Infrastructure VLAN - bmhost1's network access
    "30-vlan10" = {
      matchConfig.Name = "vlan10";
      address = [ "${networkSpec.hosts.bmhost1.infra}/24" ];
      routes = [{
        Gateway = networkSpec.vlans.infra.gateway;
        Destination = "0.0.0.0/0";
      }];
      networkConfig.ConfigureWithoutCarrier = true;
      linkConfig.RequiredForOnline = "no";
    };

    # VM network bridge - for services1 VM
    "30-br20" = {
      matchConfig.Name = "br20";
      networkConfig = {
        ConfigureWithoutCarrier = true;
        DHCP = "no";
      };
      linkConfig.RequiredForOnline = "no";
    };
  };

  # DNS - local dnsmasq with strict failover
  # Primary: router1 on infrastructure VLAN (10.88.1.1)
  # Fallback: Cloudflare (1.1.1.1) - only if router1 is unreachable
  networking.nameservers = [ "127.0.0.1" ];
  networking.search = [ "example.net" ];

  # Disable systemd-resolved - we use dnsmasq
  services.resolved.enable = false;

  # dnsmasq as local DNS forwarder with strict failover
  services.dnsmasq = {
    enable = true;
    settings = {
      # Only listen locally
      listen-address = "127.0.0.1";
      bind-interfaces = true;

      # DNS servers - tried in order, only falls back if no response
      server = [
        networkSpec.vlans.infra.gateway  # Local router (primary)
        "1.1.1.1"    # Cloudflare (fallback)
      ];

      # CRITICAL: Try servers in order, not parallel
      strict-order = true;

      # Don't read /etc/resolv.conf (we manage servers here)
      no-resolv = true;

      # Cache for performance
      cache-size = 1000;
    };
  };

  # Firewall
  networking.firewall = {
    enable = true;
    trustedInterfaces = [ "vlan10" "br20" ];

    # NFS/SMB on infrastructure network
    interfaces.vlan10 = {
      allowedTCPPorts = [
        111 2049  # NFS
        139 445   # SMB
        8080 8443 8843 8880 6789  # UniFi
      ];
      allowedUDPPorts = [
        111 2049  # NFS
        137 138   # NetBIOS
        3478 10001  # UniFi
      ];
    };

    extraCommands = ''
      # Block host from accessing WAN directly (router1 handles WAN)
      iptables -I INPUT -i enp9s0 -j DROP
      iptables -I OUTPUT -o enp9s0 -j DROP

      # Allow bridged traffic
      iptables -I FORWARD -m physdev --physdev-is-bridged -j ACCEPT
    '';
  };

  # UniFi controller
  services.unifi = {
    enable = true;
    openFirewall = false;
    unifiPackage = pkgs.unifi;
    mongodbPackage = pkgs.mongodb-ce;
  };

  systemd.services.unifi = {
    after = [ "network-online.target" "sys-subsystem-net-devices-vlan10.device" ];
    wants = [ "network-online.target" ];
    serviceConfig = {
      Environment = [
        "UNIFI_HTTP_BIND_ADDRESS=${networkSpec.hosts.bmhost1.infra}"
        "UNIFI_HTTPS_BIND_ADDRESS=${networkSpec.hosts.bmhost1.infra}"
      ];
      LimitNOFILE = 4096;
      LimitNPROC = 4096;
    };
  };

  # Service resilience - retry on failure (router1 may not be up yet)
  systemd.services."nfs-server".serviceConfig = {
    Restart = "on-failure";
    RestartSec = 20;
  };

  systemd.services."nfs-mountd".serviceConfig = {
    Restart = "on-failure";
    RestartSec = 20;
  };

  systemd.services."samba-smbd".serviceConfig = {
    Restart = "on-failure";
    RestartSec = 20;
  };

  systemd.services."samba-nmbd".serviceConfig = {
    Restart = "on-failure";
    RestartSec = 20;
  };

  # Don't wait for network-online - services handle retries
  systemd.network.wait-online.enable = false;

  # Network utilities
  environment.systemPackages = with pkgs; [
    bridge-utils
    vlan
    ethtool
    tcpdump
    iproute2
    iputils
  ];
}
