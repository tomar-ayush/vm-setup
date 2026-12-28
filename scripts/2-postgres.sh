#!/bin/bash
set -euo pipefail
[[ $EUID == 0 ]] || { echo "Run it with sudo." >&2; exit 1; }
ip -4 addr show wg0 | grep -q "10.10.0.1/" || { echo "Run it only on VM1 (10.10.0.1)." >&2; exit 1; }

SECRETS=/opt/tenders/secrets/postgres.env
install -d -m 700 /opt/tenders/secrets
if [[ ! -f $SECRETS ]]; then
  (umask 077; for name in POSTGRES_PASSWORD APP_PASSWORD GRAFANA_PASSWORD; do echo "$name=$(openssl rand -hex 24)"; done > $SECRETS)
fi
source $SECRETS

docker network inspect tenders >/dev/null 2>&1 || docker network create tenders
if ! docker container inspect postgres >/dev/null 2>&1; then
  docker run -d --name postgres --network tenders --restart unless-stopped --log-driver journald --shm-size 1g \
    -e POSTGRES_PASSWORD="$POSTGRES_PASSWORD" \
    -v postgres-data:/var/lib/postgresql/data \
    -p 127.0.0.1:5432:5432 -p 10.10.0.1:5432:5432 \
    postgres:17 \
    -c max_connections=300 -c shared_buffers=8GB -c effective_cache_size=20GB \
    -c work_mem=16MB -c maintenance_work_mem=1GB -c max_wal_size=4GB
fi
docker start postgres >/dev/null
until docker exec postgres pg_isready -h 127.0.0.1 -U postgres -q; do sleep 1; done

docker exec -i postgres psql -U postgres -v ON_ERROR_STOP=1 -q <<EOF
SELECT 'CREATE ROLE tenders LOGIN' WHERE NOT EXISTS (SELECT FROM pg_roles WHERE rolname = 'tenders')\gexec
SELECT 'CREATE ROLE grafana_ro LOGIN' WHERE NOT EXISTS (SELECT FROM pg_roles WHERE rolname = 'grafana_ro')\gexec
ALTER ROLE tenders PASSWORD '$APP_PASSWORD';
ALTER ROLE grafana_ro PASSWORD '$GRAFANA_PASSWORD';
ALTER ROLE grafana_ro SET default_transaction_read_only = on;
ALTER ROLE grafana_ro SET statement_timeout = '30s';
SELECT 'CREATE DATABASE tenders OWNER tenders' WHERE NOT EXISTS (SELECT FROM pg_database WHERE datname = 'tenders')\gexec
\c tenders
CREATE EXTENSION IF NOT EXISTS pg_trgm;
EOF
docker ps --filter name=postgres
echo "Passwords are in $SECRETS"
