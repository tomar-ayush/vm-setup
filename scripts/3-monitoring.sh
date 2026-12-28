sudo bash -c "$(cat <<'SCRIPT'
set -euo pipefail

ip -4 addr show wg0 | grep -q "10.10.0.1/" || { echo "Run it only on VM1 (10.10.0.1)." >&2; exit 1; }

DIR=/opt/tenders/monitoring
source /opt/tenders/secrets/postgres.env
install -d -m 750 $DIR
rm -rf $DIR/provisioning
mkdir -p $DIR/provisioning/datasources
cat > $DIR/provisioning/datasources/loki.yaml <<'EOF'
apiVersion: 1

datasources:
  - name: Loki
    uid: loki
    type: loki
    access: proxy
    url: http://loki:3100
    isDefault: true
EOF
cat > $DIR/provisioning/datasources/postgres.yaml <<'EOF'
apiVersion: 1

datasources:
  - name: Tenders DB
    uid: tenderdb
    type: grafana-postgresql-datasource
    access: proxy
    url: postgres:5432
    user: grafana_ro
    jsonData:
      database: tenders
      sslmode: disable
      postgresVersion: 1700
      timescaledb: false
      maxOpenConns: 4
    secureJsonData:
      password: $GRAFANA_PG_PASSWORD
EOF
cp -r /home/*/vms/provisioning/. $DIR/provisioning/ 2>/dev/null || echo "No dashboards found in vms/provisioning; Grafana starts without them."
find $DIR/provisioning -name '._*' -delete
chmod -R a+rX $DIR/provisioning
if [[ ! -f $DIR/.env ]]; then
  (umask 077; echo "GRAFANA_ADMIN_PASSWORD=$(openssl rand -hex 16)" > $DIR/.env)
fi
sed -i '/^GRAFANA_PG_PASSWORD=/d' $DIR/.env
echo "GRAFANA_PG_PASSWORD=$GRAFANA_PASSWORD" >> $DIR/.env

cat > $DIR/loki.yaml <<'EOF'
auth_enabled: false

server:
  http_listen_port: 3100

common:
  instance_addr: 127.0.0.1
  path_prefix: /loki
  replication_factor: 1
  ring:
    kvstore:
      store: inmemory
  storage:
    filesystem:
      chunks_directory: /loki/chunks
      rules_directory: /loki/rules

schema_config:
  configs:
    - from: 2026-01-01
      store: tsdb
      object_store: filesystem
      schema: v13
      index:
        prefix: index_
        period: 24h

limits_config:
  retention_period: 720h

compactor:
  working_directory: /loki/compactor
  retention_enabled: true
  delete_request_store: filesystem
EOF

cat > $DIR/docker-compose.yml <<'EOF'
name: monitoring

services:
  loki:
    image: grafana/loki:3.6.22
    command: -config.file=/etc/loki/config.yaml
    ports:
      - "10.10.0.1:3100:3100"
    volumes:
      - ./loki.yaml:/etc/loki/config.yaml:ro
      - loki-data:/loki
    restart: unless-stopped

  grafana:
    image: grafana/grafana:13.2.6
    ports:
      - "127.0.0.1:3000:3000"
    environment:
      GF_SECURITY_ADMIN_PASSWORD: ${GRAFANA_ADMIN_PASSWORD}
      GRAFANA_PG_PASSWORD: ${GRAFANA_PG_PASSWORD}
      GF_SERVER_ROOT_URL: ${GRAFANA_URL:-http://localhost:3000/}
      GF_SMTP_ENABLED: ${GRAFANA_SMTP_ENABLED:-false}
      GF_SMTP_HOST: smtp.gmail.com:587
      GF_SMTP_USER: ${GRAFANA_SMTP_USER:-}
      GF_SMTP_PASSWORD: ${GRAFANA_SMTP_PASSWORD:-}
      GF_SMTP_FROM_ADDRESS: ${GRAFANA_SMTP_USER:-admin@grafana.localhost}
      GF_SMTP_FROM_NAME: Grafana
      GF_SMTP_STARTTLS_POLICY: MandatoryStartTLS
      GF_USERS_ALLOW_SIGN_UP: "false"
      GF_ANALYTICS_REPORTING_ENABLED: "false"
      GF_ANALYTICS_CHECK_FOR_UPDATES: "false"
    volumes:
      - grafana-data:/var/lib/grafana
      - ./provisioning:/etc/grafana/provisioning:ro
    networks:
      - default
      - tenders
    depends_on:
      - loki
    restart: unless-stopped

networks:
  tenders:
    external: true

volumes:
  loki-data:
  grafana-data:
EOF

chmod 644 $DIR/loki.yaml
docker compose --project-directory $DIR up -d --force-recreate
docker compose --project-directory $DIR ps
echo "The Grafana password is in $DIR/.env"
SCRIPT
)"
