#!/usr/bin/env bash
source "$(dirname "$0")/lib.sh"
need ADMIN_USER
id "$ADMIN_USER" &>/dev/null || fail "$ADMIN_USER does not exist. Run 01-admin-user.sh first."
KEYS="$(getent passwd "$ADMIN_USER" | cut -d: -f6)/.ssh/authorized_keys"
[[ -s "$KEYS" ]] || fail "$ADMIN_USER has no SSH key. Run 01-admin-user.sh first, or you lock yourself out."
[[ " $(id -nG "$ADMIN_USER") " == *" sudo "* ]] || fail "$ADMIN_USER cannot use sudo. Run 01-admin-user.sh first."

step "Updates"
apt-get update -q
apt-get upgrade -y -q
install_packages ufw fail2ban python3-systemd unattended-upgrades openssh-server
cat > /etc/apt/apt.conf.d/20auto-upgrades <<'EOF'
APT::Periodic::Update-Package-Lists "1";
APT::Periodic::Unattended-Upgrade "1";
EOF

step "Firewall"
ufw default deny incoming
ufw default allow outgoing
ufw allow OpenSSH
ufw --force enable

step "Block repeated failed logins"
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

step "SSH: keys only, no root login"
HARDENING=/etc/ssh/sshd_config.d/00-hardening.conf
cat > "$HARDENING" <<'EOF'
PermitRootLogin no
PasswordAuthentication no
KbdInteractiveAuthentication no
PubkeyAuthentication yes
X11Forwarding no
EOF
install -d -m 755 /run/sshd
if ! sshd -t; then
  rm -f "$HARDENING"
  fail "The SSH settings are not valid, so they were removed again."
fi
systemctl try-reload-or-restart ssh

echo
echo "Done. Keep this window open and log in from a new terminal as $ADMIN_USER."
echo "If that fails, undo it here:  rm $HARDENING && systemctl try-reload-or-restart ssh"
[[ ! -f /var/run/reboot-required ]] || echo "An update needs a restart:  sudo reboot"
