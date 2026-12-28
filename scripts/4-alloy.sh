#!/bin/bash
set -euo pipefail
[[ $EUID == 0 ]] || { echo "Run it with sudo." >&2; exit 1; }

DIR=/opt/tenders/alloy
install -d -m 755 $DIR
install -d /var/log/journal
systemd-tmpfiles --create --prefix /var/log/journal
systemctl restart systemd-journald

cat > $DIR/config.alloy <<'EOF'
loki.relabel "journal" {
  forward_to = []

  rule {
    source_labels = ["__journal__systemd_unit"]
    target_label  = "unit"
  }

  rule {
    source_labels = ["__journal_container_name"]
    target_label  = "container"
  }

  rule {
    source_labels = ["__journal_priority_keyword"]
    target_label  = "level"
  }
}

loki.source.journal "journal" {
  path          = "/var/log/journal"
  max_age       = "12h"
  relabel_rules = loki.relabel.journal.rules
  labels        = {job = "journal", host = sys.env("HOST_NAME")}
  forward_to    = [loki.write.vm1.receiver]
}

loki.write "vm1" {
  endpoint {
    url = "http://10.10.0.1:3100/loki/api/v1/push"
  }
}
EOF

docker rm -f alloy >/dev/null 2>&1 || true
docker run -d --name alloy --network host --restart unless-stopped \
  --group-add "$(getent group systemd-journal | cut -d: -f3)" \
  -e HOST_NAME="$(hostname)" \
  -v $DIR/config.alloy:/etc/alloy/config.alloy:ro \
  -v /var/log/journal:/var/log/journal:ro \
  -v /etc/machine-id:/etc/machine-id:ro \
  -v alloy-data:/var/lib/alloy/data \
  grafana/alloy:v1.21.3 \
  run --server.http.listen-addr=127.0.0.1:12345 --storage.path=/var/lib/alloy/data /etc/alloy/config.alloy
sleep 5
docker ps --filter name=alloy
