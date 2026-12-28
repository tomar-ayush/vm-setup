#!/usr/bin/env bash
source "$(dirname "$0")/lib.sh"
need APP_NAME APP_REPO APP_BRANCH APP_START APP_PORT
[[ "$APP_NAME" =~ ^[a-z][a-z0-9-]*$ ]] || fail "APP_NAME may only have small letters, digits and dashes."
HOME_DIR="/opt/$APP_NAME"
CODE="$HOME_DIR/code"
ENV_FILE="/etc/$APP_NAME.env"
as_app() { sudo -u "$APP_NAME" -H "$@"; }

step "Packages"
read -ra EXTRA <<<"${APP_PACKAGES:-}"
install_packages sudo git nginx certbot python3-certbot-nginx curl ufw "${EXTRA[@]}"

step "User $APP_NAME"
id "$APP_NAME" &>/dev/null ||
  useradd --system --create-home --home-dir "$HOME_DIR" --shell /usr/sbin/nologin "$APP_NAME"

if [[ "$APP_REPO" == git@* || "$APP_REPO" == ssh://* ]]; then
  step "Key for the private repository"
  if [[ ! -f "$HOME_DIR/.ssh/id_ed25519" ]]; then
    as_app mkdir -p -m 700 "$HOME_DIR/.ssh"
    as_app ssh-keygen -q -t ed25519 -N "" -C "$APP_NAME@$(hostname)" -f "$HOME_DIR/.ssh/id_ed25519"
    echo "Add this as a read-only deploy key to the repository, then run this script again:"
    echo
    cat "$HOME_DIR/.ssh/id_ed25519.pub"
    exit 0
  fi
  export GIT_SSH_COMMAND="ssh -o StrictHostKeyChecking=accept-new"
fi

step "Code"
if [[ -d "$CODE/.git" ]]; then
  as_app --preserve-env=GIT_SSH_COMMAND git -C "$CODE" fetch -q origin "$APP_BRANCH"
  as_app git -C "$CODE" checkout -q "$APP_BRANCH"
  as_app git -C "$CODE" merge --ff-only "origin/$APP_BRANCH"
else
  as_app --preserve-env=GIT_SSH_COMMAND git clone -q --branch "$APP_BRANCH" "$APP_REPO" "$CODE"
fi

if [[ -n "${APP_BUILD:-}" ]]; then
  step "Build"
  (cd "$CODE" && as_app bash -c "$APP_BUILD")
fi

step "Service"
[[ -f "$ENV_FILE" ]] || install -m 600 /dev/null "$ENV_FILE"
cat > "$HOME_DIR/start.sh" <<EOF
#!/usr/bin/env bash
exec $APP_START
EOF
chmod 755 "$HOME_DIR/start.sh"
cat > "/etc/systemd/system/$APP_NAME.service" <<EOF
[Unit]
Description=$APP_NAME
After=network-online.target
Wants=network-online.target

[Service]
User=$APP_NAME
Group=$APP_NAME
WorkingDirectory=$CODE
EnvironmentFile=$ENV_FILE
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
systemctl enable "$APP_NAME"
systemctl restart "$APP_NAME"

step "Web server"
SITE="/etc/nginx/sites-available/$APP_NAME"
if [[ ! -f "$SITE" ]] || ! grep -q "server_name ${DOMAIN:-_};" "$SITE" || ! grep -q "127.0.0.1:$APP_PORT;" "$SITE"; then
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
systemctl enable nginx
systemctl reload-or-restart nginx
ufw allow 80/tcp
ufw allow 443/tcp

if [[ -n "${DOMAIN:-}" ]]; then
  need TLS_EMAIL
  step "HTTPS for $DOMAIN"
  certbot --nginx -n --agree-tos --keep-until-expiring --redirect -m "$TLS_EMAIL" -d "$DOMAIN"
fi

step "Check"
for _ in {1..20}; do
  if curl -s -o /dev/null -m 5 "http://127.0.0.1:$APP_PORT/"; then
    echo "$APP_NAME answers on port $APP_PORT."
    exit 0
  fi
  sleep 1
done
fail "$APP_NAME does not answer on port $APP_PORT. Look at:  journalctl -u $APP_NAME -n 50"
