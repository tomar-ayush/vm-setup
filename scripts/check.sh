#!/usr/bin/env bash
source "$(dirname "$0")/lib.sh"
BAD=0
check() {
  if bash -c "$2" &>/dev/null; then echo "ok    $1"; else echo "FAIL  $1"; BAD=1; fi
}
install -d -m 755 /run/sshd

check "root cannot log in over SSH" "sshd -T | grep -qx 'permitrootlogin no'"
check "SSH passwords are off" "sshd -T | grep -qx 'passwordauthentication no'"
check "firewall is on and closed by default" "ufw status verbose | grep -q 'deny (incoming)'"
check "failed logins are blocked" "fail2ban-client status sshd"
check "security updates install themselves" "apt-config dump | grep -q 'Unattended-Upgrade \"1\"'"
check "no update is waiting for a restart" "[[ ! -f /var/run/reboot-required ]]"
check "disk is less than 85% full" "(( \$(df --output=pcent / | tail -1 | tr -dc 0-9) < 85 ))"
if [[ -n "${APP_NAME:-}" && -f "/etc/systemd/system/$APP_NAME.service" ]]; then
  check "$APP_NAME is running" "systemctl is-active $APP_NAME"
  check "$APP_NAME answers" "curl -s -o /dev/null -m 5 http://127.0.0.1:$APP_PORT/"
  check "nginx is running" "systemctl is-active nginx"
  [[ -z "${DOMAIN:-}" ]] || check "https://$DOMAIN works" "curl -sf -o /dev/null -m 10 https://$DOMAIN/"
fi
if [[ -f /etc/wireguard/wg0.conf ]]; then
  while read -r _ _ private_ip; do
    [[ -z "$private_ip" ]] || check "private network reaches $private_ip" "ping -c1 -W3 $private_ip"
  done <<<"${WG_PEERS:-}"
fi

echo
echo "Programs reachable from outside this VM, if the firewall lets them:"
ss -Hltnp | awk '$4 !~ /^(127\.|\[::1\])/ {split($6, name, "\""); port = $4; sub(/.*:/, "", port); print "  port " port ": " name[2]}' | sort -u
exit "$BAD"
