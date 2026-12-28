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

ask APP_NAME "Short name of your app, as in step 4"
DEPLOY="/usr/local/sbin/deploy-$APP_NAME"
[[ "$APP_NAME" =~ ^[a-z][a-z0-9-]*$ && -x "$DEPLOY" ]] || fail "Run 6-host-app.sh first."
ask PUBLIC_IP "Public IP address of this VM" "$(hostname -I | cut -d' ' -f1)"
ask DEPLOY_KEY "Deploy PUBLIC key from your first VM (empty on the first VM, a new one is made)" "" optional

step "User deploy, which can only run $DEPLOY"
id deploy &>/dev/null || adduser --disabled-password --gecos "" deploy
echo "deploy ALL=(root) NOPASSWD: $DEPLOY" > "/etc/sudoers.d/deploy-$APP_NAME"
chmod 440 "/etc/sudoers.d/deploy-$APP_NAME"
visudo -cqf "/etc/sudoers.d/deploy-$APP_NAME"

PRIVATE=""
if [[ -z "$DEPLOY_KEY" ]]; then
  TMP="$(mktemp -d)"
  trap 'rm -rf "$TMP"' EXIT
  ssh-keygen -q -t ed25519 -N "" -C "deploy-$APP_NAME" -f "$TMP/key"
  PRIVATE="$(cat "$TMP/key")"
  DEPLOY_KEY="$(cat "$TMP/key.pub")"
fi
ssh-keygen -lf - <<<"$DEPLOY_KEY" >/dev/null 2>&1 || fail "That is not a valid public SSH key."
KEYS=/home/deploy/.ssh/authorized_keys
install -d -m 700 -o deploy -g deploy /home/deploy/.ssh
touch "$KEYS"
LINE="restrict,command=\"sudo $DEPLOY \\\"\$SSH_ORIGINAL_COMMAND\\\"\" $DEPLOY_KEY"
grep -vF "sudo $DEPLOY " "$KEYS" > "$KEYS.new" || true
echo "$LINE" >> "$KEYS.new"
mv "$KEYS.new" "$KEYS"
chown deploy:deploy "$KEYS"
chmod 600 "$KEYS"

step "Put these in GitHub: your app's repository, Settings, Secrets and variables, Actions"
echo "DEPLOY_HOSTS        (one VM per line)"
echo "$PUBLIC_IP"
echo
echo "DEPLOY_KNOWN_HOSTS  (one VM per line)"
echo "$PUBLIC_IP $(cut -d' ' -f1,2 /etc/ssh/ssh_host_ed25519_key.pub)"
if [[ -n "$PRIVATE" ]]; then
  echo
  echo "DEPLOY_KEY          (all lines, shown only once and not kept on this VM)"
  echo "$PRIVATE"
  echo
  echo "For your other VMs, paste this public key when this script asks for it:"
  echo "$DEPLOY_KEY"
fi
