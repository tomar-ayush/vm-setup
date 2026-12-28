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

ask WEBSITE "Will this VM serve a website or API to the internet? (yes/no)" yes

step "Firewall"
apt-get update -q
apt-get install -y -q ufw
ufw default deny incoming
ufw default allow outgoing
ufw allow OpenSSH
if [[ "$WEBSITE" == yes ]]; then
  ufw allow 80/tcp
  ufw allow 443/tcp
fi
ufw --force enable
ufw status verbose
