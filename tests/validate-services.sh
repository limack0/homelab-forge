#!/usr/bin/env bash
# Valide chaque service du catalogue : métadonnées, rendu du .env, `docker compose config`, conflits de ports.
set -Eeuo pipefail
REPO="$(cd "$(dirname "$0")/.." && pwd)"
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
export HL_ROOT="$TMP" HL_YES=1 HL_SKIP_PORT_CHECK=1 NO_COLOR=1
"$REPO/homelab" init --bind local --tz UTC --swap 0 --no-tailscale --profile minimal >/dev/null
fail=0
declare -A seen
for d in "$REPO"/services/*/; do
  n="$(basename "$d")"
  for f in service.conf compose.yml; do [ -f "$d/$f" ] || { echo "✗ $n : $f manquant"; fail=1; continue 2; }; done
  # shellcheck disable=SC1091
  ( set +u; source "$d/service.conf"; [ -n "${DESCRIPTION:-}" ] && [ -n "${CATEGORY:-}" ] ) || { echo "✗ $n : DESCRIPTION/CATEGORY manquant"; fail=1; }
  port="$(bash -c "source '$d/service.conf'; echo \${PORT:-}")"
  if [ -n "$port" ]; then
    [ -n "${seen[$port]:-}" ] && { echo "✗ $n : port $port déjà pris par ${seen[$port]}"; fail=1; }
    seen[$port]="$n"
  fi
  grep -q "container_name: hl-$n" "$d/compose.yml" || grep -q 'container_name: hl-' "$d/compose.yml" || { echo "✗ $n : container_name hl-* manquant"; fail=1; }
  if ! out="$("$REPO/homelab" enable "$n" --no-start 2>&1)"; then echo "✗ $n : enable a échoué"; echo "$out"; fail=1; continue; fi
  if command -v docker >/dev/null 2>&1 && docker compose version >/dev/null 2>&1; then
    if ! err="$(cd "$TMP/services/$n" && docker compose --env-file .env -f compose.yml config -q 2>&1)"; then
      echo "✗ $n : docker compose config"; echo "$err"; fail=1; continue
    fi
    if echo "$err" | grep -qi 'variable is not set'; then echo "✗ $n : variable non définie"; echo "$err"; fail=1; continue; fi
  fi
  echo "✓ $n"
done
exit $fail
