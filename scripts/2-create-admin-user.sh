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

RULES=/etc/ssh/sshd_config.d/00-hardening.conf
[[ -f "$RULES" && -s /root/.ssh/authorized_keys ]] || fail "Run 1-block-password-logins.sh first."
ask ADMIN_USER "Name of your new user"
[[ "$ADMIN_USER" =~ ^[a-z][a-z0-9_-]*$ && "$ADMIN_USER" != root ]] || fail "Use small letters, digits, - and _, and not root."

step "User $ADMIN_USER"
id "$ADMIN_USER" &>/dev/null || adduser --disabled-password --gecos "" "$ADMIN_USER"
usermod -aG sudo "$ADMIN_USER"
HOME_DIR="$(getent passwd "$ADMIN_USER" | cut -d: -f6)"
GROUP="$(id -gn "$ADMIN_USER")"
install -d -m 700 -o "$ADMIN_USER" -g "$GROUP" "$HOME_DIR/.ssh"
[[ -s "$HOME_DIR/.ssh/authorized_keys" ]] ||
  install -m 600 -o "$ADMIN_USER" -g "$GROUP" /root/.ssh/authorized_keys "$HOME_DIR/.ssh/authorized_keys"

if [[ "$(passwd -S "$ADMIN_USER" | cut -d' ' -f2)" != P ]]; then
  step "Password for sudo"
  echo "It only works for sudo. It cannot be used to log in over SSH."
  passwd "$ADMIN_USER"
fi

step "Close root login"
if ! grep -qx "PermitRootLogin no" "$RULES"; then
  START="$(date +%s)"
  echo "Now log in from a new terminal on your computer:"
  echo "  ssh $ADMIN_USER@$(hostname -I | cut -d' ' -f1)"
  echo "Waiting for that login. Ctrl+C stops here and leaves root login with your key open."
  until journalctl -q -t sshd -t sshd-session --since "@$START" | grep "Accepted publickey for $ADMIN_USER " >/dev/null; do
    sleep 2
  done
  sed -i 's/^PermitRootLogin .*/PermitRootLogin no/' "$RULES"
  sshd -t
  systemctl try-reload-or-restart ssh
fi

echo
echo "Done. Root can no longer log in over SSH. From now on use $ADMIN_USER, and sudo for admin commands."
