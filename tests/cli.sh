#!/usr/bin/env bash
# Tests de la CLI sans démarrer de conteneur (exécutables en CI comme en local).
set -Euo pipefail
REPO="$(cd "$(dirname "$0")/.." && pwd)"
HL="$REPO/homelab"
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
export HL_ROOT="$TMP/root" HL_YES=1 NO_COLOR=1 HL_SKIP_PORT_CHECK=0
pass=0; fail=0
t() { local name="$1"; shift; if "$@" >"$TMP/out" 2>&1; then pass=$((pass+1)); echo "✓ $name"; else fail=$((fail+1)); echo "✗ $name"; sed 's/^/    /' "$TMP/out"; fi; }
tf() { local name="$1"; shift; if "$@" >"$TMP/out" 2>&1; then fail=$((fail+1)); echo "✗ $name (aurait dû échouer)"; sed 's/^/    /' "$TMP/out"; else pass=$((pass+1)); echo "✓ $name"; fi; }
envv() { grep "^$2=" "$HL_ROOT/services/$1/.env" | cut -d= -f2-; }

t "version" bash -c "$HL version | grep -q homelab-forge"
t "help" bash -c "$HL help | grep -q bootstrap"
tf "commande inconnue" "$HL" foobar
tf "enable sans init" "$HL" enable it-tools --no-start
t "init non interactif" "$HL" init --bind local --tz UTC --swap 0 --no-tailscale --profile minimal --domain example.org
t "conf écrite en 600" bash -c "[ \"\$(stat -c %a $HL_ROOT/homelab.conf)\" = 600 ]"
t "config get" bash -c "[ \"\$($HL config get HL_BIND_IP)\" = 127.0.0.1 ]"
t "config set" bash -c "$HL config set BACKUP_RETENTION_DAYS=30 && [ \"\$($HL config get BACKUP_RETENTION_DAYS)\" = 30 ]"
t "config show masque les jetons" bash -c "$HL config set NOTIFY_TELEGRAM_TOKEN=supersecret && ! $HL config show | grep -q supersecret"
t "list" bash -c "$HL list | grep -q paperless"
t "list --category" bash -c "$HL list --category arr | grep -q sonarr && ! $HL list --category arr | grep -q paperless"
t "info" bash -c "$HL info immich | grep -q UPLOAD_DIR"
tf "service inconnu" "$HL" enable nexiste-pas --no-start
t "profils listés" bash -c "$HL profile | grep -q media"
t "enable --no-start" "$HL" enable paperless --no-start --port 18200
t ".env en 600" bash -c "[ \"\$(stat -c %a $HL_ROOT/services/paperless/.env)\" = 600 ]"
t "port appliqué" bash -c "[ \"\$(grep ^HL_PORT= $HL_ROOT/services/paperless/.env)\" = HL_PORT=18200 ]"
S1="$(envv paperless PAPERLESS_DB_PASSWORD)"; export S1
t "secret généré (32)" bash -c "[ \${#S1} -eq 32 ]"
t "re-enable conserve secrets et port" bash -c "$HL enable paperless --no-start --set PAPERLESS_OCR_LANGUAGE=deu && [ \"\$(grep ^PAPERLESS_DB_PASSWORD= $HL_ROOT/services/paperless/.env | cut -d= -f2)\" = \"\$S1\" ] && grep -q ^HL_PORT=18200 $HL_ROOT/services/paperless/.env && grep -q ^PAPERLESS_OCR_LANGUAGE=deu $HL_ROOT/services/paperless/.env"
t "jeton @ROOT@ résolu" bash -c "$HL enable jellyfin --no-start --port 18096 && grep -q \"^MEDIA_DIR=$HL_ROOT/data/media\" $HL_ROOT/services/jellyfin/.env"
tf "conflit de port entre services" "$HL" enable it-tools --no-start --port 18200
t "dépendances (grafana → prometheus)" bash -c "HL_SKIP_PORT_CHECK=1 $HL enable grafana --no-start --port 18300 && [ -f $HL_ROOT/services/prometheus/.enabled ] && [ -f $HL_ROOT/services/node-exporter/.enabled ]"
t "fichiers initiaux copiés" bash -c "[ -f $HL_ROOT/services/prometheus/prometheus.yml ] && [ -f $HL_ROOT/services/grafana/provisioning/datasources/prometheus.yml ]"
t "hook node-exporter" bash -c "grep -q '^NODE_EXPORTER_LISTEN=172.17.0.1:9100' $HL_ROOT/services/node-exporter/.env"
t "node add → file_sd" bash -c "$HL node add nas 100.64.0.9 && grep -q '100.64.0.9:9100' $HL_ROOT/services/prometheus/targets/nodes.json && $HL node list | grep -q nas"
t "node remove" bash -c "$HL node remove nas && ! grep -q 100.64.0.9 $HL_ROOT/services/prometheus/targets/nodes.json"
t "secrets" bash -c "$HL secrets paperless | grep -q PAPERLESS_ADMIN_PASSWORD"
t "disable conserve les données" bash -c "$HL disable jellyfin >/dev/null 2>&1; [ -d $HL_ROOT/services/jellyfin ] && [ ! -f $HL_ROOT/services/jellyfin/.enabled ]"
t "list --enabled" bash -c "$HL list --enabled | grep -q paperless && ! $HL list --enabled | grep -q jellyfin"
t "dry-run bootstrap" bash -c "$HL --dry-run bootstrap --skip docker,network | grep -q '\[dry-run\]'"
t "bootstrap --list" bash -c "HL_ROOT=/nonexistent $HL bootstrap --list | grep -q fail2ban"
t "dry-run enable n'écrit rien" bash -c "$HL --dry-run enable it-tools --port 18187 && [ ! -e $HL_ROOT/services/it-tools/.env ]"
t "expose refuse sans tunnel" bash -c "! $HL expose paperless docs 2>&1 >/dev/null | grep -q publié"
t "backup --list" "$HL" backup --list
t "notify sans canal → erreur claire" bash -c "$HL config set NOTIFY_TELEGRAM_TOKEN= && ! $HL notify test 2>&1 | grep -q envoyée"

echo; echo "$pass réussis, $fail échoués"
[ "$fail" -eq 0 ]
