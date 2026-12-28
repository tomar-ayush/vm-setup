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
[[ "$APP_NAME" =~ ^[a-z][a-z0-9-]*$ && -f "/etc/$APP_NAME.env" ]] || fail "Run 4-create-app-account.sh first."
ask APP_REPO "Git address of your app (git@github.com:you/app.git for a private one)"
ask APP_BRANCH "Branch to run" main
ask APP_PACKAGES "Ubuntu packages it needs, such as python3-venv or nodejs npm (empty for none)" "" optional
ask APP_BUILD "Command that prepares it, such as npm ci && npm run build (empty for none)" "" optional
ask APP_START "Command that starts it, such as node server.js"
ask APP_PORT "Port it listens on" 8000
[[ "$APP_PORT" =~ ^[0-9]+$ ]] || fail "The port must be a number."
ask DOMAIN "Domain that points to this VM (empty for none, then there is no HTTPS)" "" optional
[[ -z "$DOMAIN" ]] || ask TLS_EMAIL "Email address for the HTTPS certificate"
HOME_DIR="/opt/$APP_NAME"
DEPLOY="/usr/local/sbin/deploy-$APP_NAME"

step "Packages"
read -ra EXTRA <<<"$APP_PACKAGES"
apt-get update -q
apt-get install -y -q sudo git curl nginx certbot python3-certbot-nginx "${EXTRA[@]}"

if [[ "$APP_REPO" == git@* || "$APP_REPO" == ssh://* ]] && [[ ! -f "$HOME_DIR/.ssh/id_ed25519" ]]; then
  step "Key for the private repository"
  sudo -u "$APP_NAME" -H mkdir -p -m 700 "$HOME_DIR/.ssh"
  sudo -u "$APP_NAME" -H ssh-keygen -q -t ed25519 -N "" -C "$APP_NAME@$(hostname)" -f "$HOME_DIR/.ssh/id_ed25519"
  echo "On GitHub open your app's repository, Settings, Deploy keys, Add deploy key."
  echo "Paste this key and leave write access off:"
  echo
  cat "$HOME_DIR/.ssh/id_ed25519.pub"
  echo
  read -rp "Press Enter when the key is added. "
fi

step "Service"
printf '#!/usr/bin/env bash\nexec %s\n' "$APP_START" > "$HOME_DIR/start.sh"
chmod 755 "$HOME_DIR/start.sh"
cat > "/etc/systemd/system/$APP_NAME.service" <<EOF
[Unit]
Description=$APP_NAME
After=network-online.target
Wants=network-online.target

[Service]
User=$APP_NAME
Group=$APP_NAME
WorkingDirectory=$HOME_DIR/code
EnvironmentFile=/etc/$APP_NAME.env
ExecStart=$HOME_DIR/start.sh
Restart=always
RestartSec=5
NoNewPrivileges=true
PrivateTmp=true
ProtectSystem=full
ProtectHome=true

[Install]
WantedBy=multi-user.target
EOF
systemctl daemon-reload
systemctl enable -q "$APP_NAME"

step "Deploy command $DEPLOY"
{
  printf '#!/usr/bin/env bash\nset -euo pipefail\n\nAPP=%q\nREPO=%q\nBRANCH=%q\nBUILD=%q\nPORT=%q\n' \
    "$APP_NAME" "$APP_REPO" "$APP_BRANCH" "$APP_BUILD" "$APP_PORT"
  cat <<'EOF'
CODE="/opt/$APP/code"
COMMIT="${1:-}"
[[ -z "$COMMIT" || "$COMMIT" =~ ^[0-9a-f]{40}$ ]] || { echo "Not a commit id." >&2; exit 2; }

exec 9>"/run/lock/deploy-$APP"
flock 9
cd "/opt/$APP"
as_app() { sudo -u "$APP" -H env GIT_SSH_COMMAND="ssh -o StrictHostKeyChecking=accept-new" "$@"; }
release() {
  as_app git -C "$CODE" checkout -q --force --detach "$1" || return 1
  if [[ -n "$BUILD" ]]; then
    (cd "$CODE" && as_app bash -c "$BUILD") || return 1
  fi
  systemctl restart "$APP" || return 1
  for _ in {1..30}; do
    sleep 1
    curl -s -o /dev/null -m 5 "http://127.0.0.1:$PORT/" && return 0
  done
  return 1
}

[[ -d "$CODE/.git" ]] || as_app git clone -q --branch "$BRANCH" "$REPO" "$CODE"
as_app git -C "$CODE" fetch -q origin "$BRANCH"
OLD="$(as_app git -C "$CODE" rev-parse HEAD)"
NEW="${COMMIT:-$(as_app git -C "$CODE" rev-parse "origin/$BRANCH")}"
as_app git -C "$CODE" merge-base --is-ancestor "$NEW" "origin/$BRANCH" ||
  { echo "$NEW is not on the branch $BRANCH." >&2; exit 2; }

if release "$NEW"; then
  echo "$APP now runs ${NEW:0:7}."
  exit 0
fi
echo "${NEW:0:7} did not start. Look at: journalctl -u $APP -n 50" >&2
if [[ "$OLD" != "$NEW" ]] && release "$OLD"; then
  echo "The previous version ${OLD:0:7} runs again." >&2
fi
exit 1
EOF
} > "$DEPLOY"
chmod 750 "$DEPLOY"
"$DEPLOY"

step "Web server"
SITE="/etc/nginx/sites-available/$APP_NAME"
if ! grep -q "server_name ${DOMAIN:-_};" "$SITE" 2>/dev/null || ! grep -q "127.0.0.1:$APP_PORT;" "$SITE"; then
  cat > "$SITE" <<EOF
server {
    listen 80;
    listen [::]:80;
    server_name ${DOMAIN:-_};
    server_tokens off;

    location / {
        proxy_pass http://127.0.0.1:$APP_PORT;
        proxy_http_version 1.1;
        proxy_set_header Host \$host;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto \$scheme;
        proxy_set_header Upgrade \$http_upgrade;
        proxy_set_header Connection "upgrade";
    }
}
EOF
fi
ln -sf "$SITE" "/etc/nginx/sites-enabled/$APP_NAME"
rm -f /etc/nginx/sites-enabled/default
nginx -t
systemctl enable -q nginx
systemctl reload-or-restart nginx
if [[ -n "$DOMAIN" ]]; then
  step "HTTPS for $DOMAIN"
  certbot --nginx -n --agree-tos --keep-until-expiring --redirect -m "$TLS_EMAIL" -d "$DOMAIN"
fi

echo
if [[ -n "$DOMAIN" ]]; then
  echo "Done. Your app runs at https://$DOMAIN"
else
  echo "Done. Your app runs at http://$(hostname -I | cut -d' ' -f1)"
fi
