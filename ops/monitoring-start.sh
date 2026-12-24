#!/usr/bin/env bash
set -euo pipefail

cd /opt/assignment4/monitoring
install -d -m 0755 runtime
if [ ! -e runtime/grafana-admin-password ]; then
  openssl rand -hex 24 > runtime/grafana-admin-password
  chown 472:0 runtime/grafana-admin-password
  chmod 0600 runtime/grafana-admin-password
fi
if [ ! -e runtime/alertmanager.yml ]; then
  install -m 0644 alertmanager-pending.yml runtime/alertmanager.yml
fi
if [ ! -e runtime/gmail-app-password ]; then
  install -o 65534 -g 65534 -m 0600 /dev/null runtime/gmail-app-password
fi

docker compose up -d
docker compose exec -T prometheus promtool check config /etc/prometheus/prometheus.yml
docker compose exec -T alertmanager amtool check-config /etc/alertmanager/alertmanager.yml
