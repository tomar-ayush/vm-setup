#!/usr/bin/env bash
source "$(dirname "$0")/lib.sh"
need WG_ADDRESS
KEY=/etc/wireguard/private.key

step "WireGuard"
command -v wg >/dev/null || install_packages wireguard
umask 077
[[ -f "$KEY" ]] || wg genkey > "$KEY"
echo "Public key of this VM: $(wg pubkey < "$KEY")"
if [[ -z "${WG_PEERS//[[:space:]]/}" ]]; then
  echo "Put the other VMs in WG_PEERS in setup.conf, then run this script again."
  exit 0
fi

step "Settings"
NEW="$(mktemp)"
trap 'rm -f "$NEW"' EXIT
cat > "$NEW" <<EOF
[Interface]
Address = $WG_ADDRESS
ListenPort = 51820
PrivateKey = $(cat "$KEY")
EOF
while read -r public_key public_ip private_ip; do
  [[ -n "$public_key" ]] || continue
  [[ -n "$private_ip" ]] || fail "Each line of WG_PEERS needs: public_key public_ip private_ip"
  cat >> "$NEW" <<EOF

[Peer]
PublicKey = $public_key
Endpoint = $public_ip:51820
AllowedIPs = $private_ip/32
PersistentKeepalive = 25
EOF
  ufw allow from "$public_ip" to any port 51820 proto udp
done <<<"$WG_PEERS"
install -m 600 "$NEW" /etc/wireguard/wg0.conf
systemctl enable wg-quick@wg0
systemctl restart wg-quick@wg0
wg show wg0 | grep -v "private key"
