#!/usr/bin/env bash
set -euo pipefail

fail() { echo "$*" >&2; exit 1; }
step() { printf "\n==> %s\n" "$*"; }
ask() {
  local value=""
  [[ -n "${!1+set}" ]] && return
  while [[ -z "$value" ]]; do
    read -rp "$2${3:+ [$3]}: " value || fail "No answer given."
    value="${value:-${3:-}}"
    [[ -n "$value" || "${4:-}" == optional ]] && break
  done
  printf -v "$1" "%s" "$value"
}
[[ $EUID -eq 0 ]] || fail "Run this script as root or with sudo."
export DEBIAN_FRONTEND=noninteractive

CONF=/etc/wireguard/wg0.conf
command -v ufw >/dev/null || fail "Run 3-firewall.sh first."

step "WireGuard"
command -v wg >/dev/null || { apt-get update -q; apt-get install -y -q wireguard; }
if [[ ! -f "$CONF" ]]; then
  ask PRIVATE_IP "Private address of this VM, different on each VM" 10.10.0.1
  [[ "$PRIVATE_IP" =~ ^10\.[0-9]+\.[0-9]+\.[0-9]+$ ]] || fail "Use an address that starts with 10, such as 10.10.0.1."
  (umask 077; printf '[Interface]\nAddress = %s/24\nListenPort = 51820\nPrivateKey = %s\n' "$PRIVATE_IP" "$(wg genkey)" > "$CONF")
fi
systemctl enable -q wg-quick@wg0
systemctl restart wg-quick@wg0

echo
echo "This VM on the private network:"
echo "  private address: $(awk '/^Address/ {sub("/.*", "", $3); print $3}' "$CONF")"
echo "  public key:      $(wg show wg0 public-key)"
echo
echo "Add the other VMs. Leave the key empty when you have no more."
while true; do
  unset PEER_KEY PEER_IP PEER_PRIVATE_IP
  ask PEER_KEY "Public key of another VM" "" optional
  [[ -n "$PEER_KEY" ]] || break
  [[ "$PEER_KEY" =~ ^[A-Za-z0-9+/]{43}=$ ]] || { echo "That is not a WireGuard public key."; continue; }
  grep -qF "$PEER_KEY" "$CONF" && { echo "That VM is already added."; continue; }
  ask PEER_IP "Its public IP address"
  ask PEER_PRIVATE_IP "Its private address"
  [[ "$PEER_PRIVATE_IP" =~ ^10\.[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "That is not a private address."; continue; }
  ufw allow from "$PEER_IP" to any port 51820 proto udp
  printf '\n[Peer]\nPublicKey = %s\nEndpoint = %s:51820\nAllowedIPs = %s/32\nPersistentKeepalive = 25\n' \
    "$PEER_KEY" "$PEER_IP" "$PEER_PRIVATE_IP" >> "$CONF"
done
systemctl restart wg-quick@wg0

step "Connections"
awk '/^AllowedIPs/ {sub("/.*", "", $3); print $3}' "$CONF" | while read -r ip; do
  if ping -c2 -W3 "$ip" >/dev/null 2>&1; then
    echo "$ip answers."
  else
    echo "$ip does not answer yet. Add this VM there too, then check again: ping $ip"
  fi
done
