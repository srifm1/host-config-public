# WireGuard peer definitions for router1
# This file is gitignored - contains keys and peer configurations
#
# To set up WireGuard keys on router1:
#   mkdir -p /etc/wireguard
#   wg genkey > /etc/wireguard/wg-p2s-private
#   wg genkey > /etc/wireguard/wg-s2s-private
#   chmod 600 /etc/wireguard/*
#
# To get public keys for clients:
#   cat /etc/wireguard/wg-p2s-private | wg pubkey
#   cat /etc/wireguard/wg-s2s-private | wg pubkey

{
  p2s = {
    privateKeyFile = "/etc/wireguard/wg-p2s-private";
    peers = [
      # Add peers here, e.g.:
      # {
      #   # device-name
      #   publicKey = "BASE64_PUBLIC_KEY";
      #   allowedIPs = [ "10.77.100.x/32" ];
      # }
    ];
  };

  s2s = {
    privateKeyFile = "/etc/wireguard/wg-s2s-private";
    peers = [
      # Example S2S peer (remote router):
      # {
      #   publicKey = "REMOTE_ROUTER_PUBLIC_KEY";
      #   endpoint = "remote-site.example.com:51821";
      #   allowedIPs = [
      #     "10.77.200.2/32"    # Peer's tunnel IP
      #     "10.77.50.0/24"     # Peer's internal network
      #   ];
      #   persistentKeepalive = 25;
      # }
    ];
  };
}
