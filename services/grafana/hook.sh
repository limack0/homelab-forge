#!/usr/bin/env bash
# Télécharge le dashboard "Node Exporter Full" (grafana.com #1860) et le relie à la source Prometheus.
set -e
f="$HL_SVC_DIR/provisioning/dashboards/node-exporter-full.json"
[ -s "$f" ] && exit 0
if curl -fsSL -m 30 https://grafana.com/api/dashboards/1860/revisions/latest/download -o "$f.tmp"; then
  sed 's/\${DS_PROMETHEUS}/prometheus/g' "$f.tmp" > "$f" && rm -f "$f.tmp"
else
  rm -f "$f.tmp"; echo "dashboard non téléchargé (pas d'accès Internet ?)" >&2
fi
