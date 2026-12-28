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

ask APP_NAME "Short name of your app"
[[ "$APP_NAME" =~ ^[a-z][a-z0-9-]*$ && "$APP_NAME" != root ]] || fail "Use small letters, digits and -."
if id "$APP_NAME" &>/dev/null && [[ "$(getent passwd "$APP_NAME" | cut -d: -f6)" != "/opt/$APP_NAME" ]]; then
  fail "The user $APP_NAME exists already and is not an app account. Choose another name."
fi

step "Account $APP_NAME"
id "$APP_NAME" &>/dev/null ||
  useradd --system --create-home --home-dir "/opt/$APP_NAME" --shell /usr/sbin/nologin "$APP_NAME"
chmod 750 "/opt/$APP_NAME"
passwd -l "$APP_NAME" >/dev/null
[[ " $(id -nG "$APP_NAME") " != *" sudo "* ]] || fail "$APP_NAME can use sudo. Remove it with: deluser $APP_NAME sudo"

step "File for passwords and keys of the app"
[[ -f "/etc/$APP_NAME.env" ]] || install -m 600 /dev/null "/etc/$APP_NAME.env"

echo
echo "Done. $APP_NAME cannot log in and cannot use sudo."
echo "Its folder is /opt/$APP_NAME. Put its settings, one NAME=value per line, in /etc/$APP_NAME.env"
