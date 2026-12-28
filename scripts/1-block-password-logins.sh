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

ask SSH_KEY "Your PUBLIC SSH key (the whole line from the .pub file)"
ssh-keygen -lf - <<<"$SSH_KEY" >/dev/null 2>&1 || fail "That is not a valid public SSH key. Nothing was changed."

step "Your SSH key"
for user in root "${SUDO_USER:-root}"; do
  home="$(getent passwd "$user" | cut -d: -f6)"
  install -d -m 700 -o "$user" -g "$(id -gn "$user")" "$home/.ssh"
  touch "$home/.ssh/authorized_keys"
  grep -qxF "$SSH_KEY" "$home/.ssh/authorized_keys" || printf '\n%s\n' "$SSH_KEY" >> "$home/.ssh/authorized_keys"
  chown "$user:$(id -gn "$user")" "$home/.ssh/authorized_keys"
  chmod 600 "$home/.ssh/authorized_keys"
done

step "No more password logins"
RULES=/etc/ssh/sshd_config.d/00-hardening.conf
if [[ ! -f "$RULES" ]]; then
  cat > "$RULES" <<'EOF'
PermitRootLogin prohibit-password
PasswordAuthentication no
KbdInteractiveAuthentication no
PubkeyAuthentication yes
X11Forwarding no
EOF
fi
install -d -m 755 /run/sshd
if ! sshd -t; then
  rm -f "$RULES"
  fail "The SSH settings are not valid, so they were removed again."
fi
systemctl try-reload-or-restart ssh

step "Updates"
apt-get update -q
apt-get upgrade -y -q
apt-get install -y -q fail2ban python3-systemd unattended-upgrades sudo curl
cat > /etc/apt/apt.conf.d/20auto-upgrades <<'EOF'
APT::Periodic::Update-Package-Lists "1";
APT::Periodic::Unattended-Upgrade "1";
EOF

step "Block addresses that keep failing to log in"
cat > /etc/fail2ban/jail.d/sshd.local <<'EOF'
[sshd]
enabled = true
backend = systemd
maxretry = 5
findtime = 10m
bantime = 1h
EOF
systemctl enable fail2ban
systemctl restart fail2ban

echo
echo "Done. Keep this window open and test your key from a new terminal:"
echo "  ssh ${SUDO_USER:-root}@$(hostname -I | cut -d' ' -f1)"
echo "If it does not work, undo it here:  rm $RULES && systemctl try-reload-or-restart ssh"
[[ ! -f /var/run/reboot-required ]] || echo "An update needs a restart once your key works:  reboot"
