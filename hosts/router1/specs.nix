# Hardware specification for router1
# This is the single source of truth for hardware definitions.
# Used by both the system configuration and the test runner.
{
  memory = 4096;
  cores = 4;

  # PHYSICAL HARDWARE (2 Cables)
  interfaces = {
    wan = {
      bridge = "br-wan";
      mac = "52:54:00:00:01:01";
    };
    trunk = {
      bridge = "br-lan";
      mac = "52:54:00:00:01:02";
    };
  };

  # LOGICAL SEGMENTATION (VLANs)
  vlans = [
    { id = 10; name = "infra"; ip = "10.88.1.1/24"; dhcp = true; }
    { id = 11; name = "client-wifi-dhcp"; ip = "10.89.100.1/24"; dhcp = true; }
    { id = 12; name = "iot-wifi-dhcp"; ip = "10.89.110.1/24"; dhcp = true; }
    { id = 15; name = "client-wifi-static"; ip = "10.88.100.1/24"; dhcp = false; }
    { id = 16; name = "iot-wifi-static"; ip = "10.88.110.1/24"; dhcp = false; }
    { id = 13; name = "cabled-dhcp"; ip = "10.89.50.1/24"; dhcp = true; }
    { id = 14; name = "cabled-iot-dhcp"; ip = "10.89.60.1/24"; dhcp = true; }
    { id = 17; name = "cabled-static"; ip = "10.88.50.1/24"; dhcp = false; }
    { id = 18; name = "cabled-iot-static"; ip = "10.88.60.1/24"; dhcp = false; }
    { id = 19; name = "servers"; ip = "10.88.10.1/24"; dhcp = false; }
    { id = 20; name = "vms"; ip = "10.88.20.1/24"; dhcp = false; }
  ];

  # OPENVPN OUTBOUND VPN
  # Source-based routing: hosts in vpnSources route internet via VPN tunnel
  openvpn = {
    enable = true;
    interface = "tun0";
    fwmark = 100;
    vpnSources = [
      "10.88.20.11" # services1 media services (qbittorrent, *arr apps)
    ];
  };

  # WIREGUARD VPN
  wireguard = {
    # Point-to-Site: Remote clients (phones, laptops)
    p2s = {
      interface = "wg-p2s";
      port = 51820;
      network = "10.77.100.0/24";
      gateway = "10.77.100.1/24";
    };
    # Site-to-Site: Inter-router tunnels
    s2s = {
      interface = "wg-s2s";
      port = 51821;
      network = "10.77.200.0/30";
      gateway = "10.77.200.1/30";
    };
  };
}
