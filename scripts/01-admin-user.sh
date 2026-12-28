#!/usr/bin/env bash
source "$(dirname "$0")/lib.sh"
need ADMIN_USER ADMIN_SSH_KEY
[[ "$ADMIN_USER" != root ]] || fail "ADMIN_USER must not be root."
ssh-keygen -lf - <<<"$ADMIN_SSH_KEY" >/dev/null 2>&1 || fail "ADMIN_SSH_KEY is not a valid public key."

step "User $ADMIN_USER"
command -v sudo >/dev/null || install_packages sudo
id "$ADMIN_USER" &>/dev/null || adduser --disabled-password --gecos "" "$ADMIN_USER"
usermod -aG sudo "$ADMIN_USER"

step "SSH key"
HOME_DIR="$(getent passwd "$ADMIN_USER" | cut -d: -f6)"
GROUP="$(id -gn "$ADMIN_USER")"
KEYS="$HOME_DIR/.ssh/authorized_keys"
install -d -m 700 -o "$ADMIN_USER" -g "$GROUP" "$HOME_DIR/.ssh"
touch "$KEYS"
grep -qxF "$ADMIN_SSH_KEY" "$KEYS" || echo "$ADMIN_SSH_KEY" >> "$KEYS"
chown "$ADMIN_USER:$GROUP" "$KEYS"
chmod 600 "$KEYS"

step "sudo"
SUDOERS="/etc/sudoers.d/90-$ADMIN_USER"
if [[ "${SUDO_PASSWORD:-yes}" == no ]]; then
  echo "$ADMIN_USER ALL=(ALL) NOPASSWD:ALL" > "$SUDOERS"
  chmod 440 "$SUDOERS"
  visudo -cqf "$SUDOERS"
else
  rm -f "$SUDOERS"
  if [[ "$(passwd -S "$ADMIN_USER" | cut -d' ' -f2)" != P ]]; then
    echo "Choose the password $ADMIN_USER types for sudo."
    passwd "$ADMIN_USER"
  fi
fi

echo
echo "Done. Test it from your computer in a new terminal before the next step:"
echo "  ssh $ADMIN_USER@$(hostname -I | cut -d' ' -f1) sudo whoami"
