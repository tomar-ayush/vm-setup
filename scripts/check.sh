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

BAD=0
check() {
  if bash -c "$2" &>/dev/null; then echo "ok    $1"; else echo "FAIL  $1"; BAD=1; fi
}
install -d -m 755 /run/sshd

check "SSH passwords are off" "sshd -T | grep -qx 'passwordauthentication no'"
check "root cannot log in over SSH" "sshd -T | grep -qx 'permitrootlogin no'"
check "addresses that keep failing are blocked" "fail2ban-client status sshd"
check "security updates install themselves" "apt-config dump | grep -q 'Unattended-Upgrade \"1\"'"
check "firewall is on and closed by default" "ufw status verbose | grep -q 'deny (incoming)'"
check "no update is waiting for a restart" "[[ ! -f /var/run/reboot-required ]]"
check "disk is less than 85% full" "(( \$(df --output=pcent / | tail -1 | tr -dc 0-9) < 85 ))"
for deploy in /usr/local/sbin/deploy-*; do
  [[ -f "$deploy" ]] || continue
  app="${deploy##*/deploy-}"
  port="$(sed -n 's/^PORT=//p' "$deploy")"
  check "$app is running" "systemctl is-active $app"
  check "$app answers" "curl -s -o /dev/null -m 5 http://127.0.0.1:$port/"
  check "$app cannot use sudo" "! id -nG $app | grep -qw sudo"
  check "only nginx reaches $app from outside" "! ss -Hltn | awk '{print \$4}' | grep -qE '^(0\.0\.0\.0|\*|\[::\]):$port\$'"
done
if [[ -f /etc/wireguard/wg0.conf ]]; then
  for ip in $(awk '/^AllowedIPs/ {sub("/.*", "", $3); print $3}' /etc/wireguard/wg0.conf); do
    check "private network reaches $ip" "ping -c1 -W3 $ip"
  done
fi

echo
echo "Programs that listen for the outside, if the firewall lets them:"
ss -Hltnp | awk '$4 !~ /^(127\.|\[::1\])/ {split($6, name, "\""); port = $4; sub(/.*:/, "", port); print "  port " port ": " name[2]}' | sort -u
exit "$BAD"
