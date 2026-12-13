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
t "catalogue lisible sans \$USER (conteneurs, cron)" bash -c "env -u USER $HL list >/dev/null && env -u USER HL_ROOT=$TMP/nouser $HL --yes --dry-run wizard 2>&1 | grep -q 'Commandes équivalentes'"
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

# ---- Assistant (mode texte, réponses sur stdin) ----
WZ="$TMP/wz"
t "wizard --yes --dry-run : plan par défaut" bash -c "HL_ROOT=$WZ $HL --yes --dry-run wizard 2>&1 | grep -q 'homelab --yes enable dozzle homepage portainer uptime-kuma' && [ ! -e $WZ/homelab.conf ]"
t "wizard : réponses → commandes équivalentes" bash -c "printf '%s\n' srv1 Africa/Abidjan lan '-tailscale -nosleep' 0 '' 2 123:ABC 42 minimal '+gitea -dozzle' '' '' tout | HL_YES=0 HL_ROOT=$WZ $HL --dry-run wizard --text 2>&1 | tee $TMP/wz.out | grep -q -- '--hostname srv1 --tz Africa/Abidjan --bind lan --swap 0' && grep -q -- '--keep-sleep' $TMP/wz.out && grep -q 'enable gitea homepage portainer uptime-kuma' $TMP/wz.out && grep -q -- '--telegram-token \*\*\*' $TMP/wz.out && ! grep -q 123:ABC $TMP/wz.out"
t "wizard : choix invalide redemandé" bash -c "printf '%s\n' h UTC nimporte local | HL_YES=0 HL_ROOT=$WZ $HL --dry-run wizard --text 2>&1 | grep -q 'Choix invalide'"
t "wizard 'config' : écrit la conf + replay 600, sans service" bash -c "printf '%s\n' wzhost UTC local -tailscale 0 '' 1 perso aucun '' '' config o | HL_YES=0 HL_ROOT=$WZ $HL wizard --text >/dev/null 2>&1 && grep -q '^HL_HOSTNAME=wzhost' $WZ/homelab.conf && [ \"\$(stat -c %a $WZ/wizard-replay.sh)\" = 600 ] && [ -z \"\$(ls -A $WZ/services)\" ]"
t "wizard reprend la conf existante" bash -c "HL_ROOT=$WZ $HL --yes --dry-run wizard 2>&1 | grep -q -- '--hostname wzhost'"
tf "self-update refuse un dépôt git de travail" bash -c "[ -d $REPO/.git ] && $HL self-update"

# ---- Installateur (archive locale vérifiée, mode utilisateur) ----
V="v$("$HL" version | awk '{print $2}')"
mkdir -p "$TMP/dist/homelab-forge-$V"
# archive construite depuis l'arbre de travail, pour tester aussi les modifications non commitées
tar -C "$REPO" --exclude=.git -cf - . | tar -C "$TMP/dist/homelab-forge-$V" -xf -
( cd "$TMP/dist" && tar -czf "homelab-forge-$V.tar.gz" "homelab-forge-$V" && sha256sum "homelab-forge-$V.tar.gz" > SHA256SUMS )
IH="$TMP/home"; mkdir -p "$IH"
t "install --tarball --user (SHA-256 vérifié)" bash -c "HOME=$IH bash $REPO/install.sh --user --tarball $TMP/dist/homelab-forge-$V.tar.gz --sha256sums $TMP/dist/SHA256SUMS 2>&1 | grep -q 'Intégrité vérifiée' && $IH/.local/bin/homelab version | grep -q ${V#v}"
t "install : réinstallation propre" bash -c "HOME=$IH bash $REPO/install.sh --user --tarball $TMP/dist/homelab-forge-$V.tar.gz --sha256sums $TMP/dist/SHA256SUMS >/dev/null 2>&1 && [ ! -e $IH/.local/share/homelab-forge.old ] && [ -x $IH/.local/share/homelab-forge/homelab ]"
awk '{print "0000000000000000000000000000000000000000000000000000000000000000  " $2}' "$TMP/dist/SHA256SUMS" > "$TMP/bad.sums"
tf "install refuse une archive altérée" bash -c "HOME=$IH bash $REPO/install.sh --user --tarball $TMP/dist/homelab-forge-$V.tar.gz --sha256sums $TMP/bad.sums"
t "install --uninstall" bash -c "HOME=$IH bash $REPO/install.sh --user --uninstall >/dev/null && [ ! -e $IH/.local/share/homelab-forge ] && [ ! -L $IH/.local/bin/homelab ]"

echo; echo "$pass réussis, $fail échoués"
[ "$fail" -eq 0 ]
