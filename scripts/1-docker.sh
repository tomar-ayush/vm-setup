#!/bin/bash
set -euo pipefail
[[ $EUID == 0 ]] || { echo "Run it with sudo." >&2; exit 1; }

if ! command -v docker >/dev/null; then
  export DEBIAN_FRONTEND=noninteractive
  apt-get update -q
  apt-get install -y -q ca-certificates curl
  install -m 0755 -d /etc/apt/keyrings
  curl -fsSL https://download.docker.com/linux/ubuntu/gpg -o /etc/apt/keyrings/docker.asc
  chmod a+r /etc/apt/keyrings/docker.asc
  echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/ubuntu $(. /etc/os-release && echo "$VERSION_CODENAME") stable" \
    > /etc/apt/sources.list.d/docker.list
  apt-get update -q
  apt-get install -y -q docker-ce docker-ce-cli containerd.io docker-compose-plugin
fi

install -d /etc/systemd/system/docker.service.d
cat > /etc/systemd/system/docker.service.d/wireguard.conf <<'EOF'
[Unit]
Wants=wg-quick@wg0.service
After=wg-quick@wg0.service
EOF
systemctl daemon-reload
systemctl enable --now docker

CARD=$(ip -4 route show default | awk '{print $5; exit}')
if ! grep -q "DOCKER-USER" /etc/ufw/after.rules; then
  cp /etc/ufw/after.rules /etc/ufw/after.rules.before-docker
  cat >> /etc/ufw/after.rules <<EOF

*filter
:DOCKER-USER - [0:0]
-A DOCKER-USER -i $CARD -m conntrack --ctstate NEW -j DROP
COMMIT
EOF
fi
ufw reload

docker --version
iptables -S DOCKER-USER
