#!/usr/bin/env bash
# Écoute sur l'IP de liaison ; en mode local/all, sur l'interface docker0 (joignable par Prometheus).
set -e
case "$HL_BIND_IP" in 127.0.0.1|0.0.0.0) listen="172.17.0.1:9100" ;; *) listen="$HL_BIND_IP:9100" ;; esac
echo "NODE_EXPORTER_LISTEN=$listen" >> "$HL_SVC_DIR/.env"
