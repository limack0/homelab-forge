#!/usr/bin/env bash
# Génère docs/SERVICES.md à partir du catalogue (lancé par la CI pour vérifier qu'il est à jour).
set -Eeuo pipefail
REPO="$(cd "$(dirname "$0")/.." && pwd)"
{
  echo "# Catalogue des services"
  echo
  echo "> Fichier généré par \`scripts/gen-services-doc.sh\` — ne pas éditer à la main."
  echo
  echo "Chaque service s'active avec \`homelab enable <nom>\`. Les ports sont ceux par défaut (modifiables avec \`--port\`)."
  echo
  for cat in $(for d in "$REPO"/services/*/; do (source "$d/service.conf"; echo "$CATEGORY"); done | sort -u); do
    echo "## ${cat^}"
    echo
    echo "| Service | Port | Description | Options (\`--set\`) | Secrets générés |"
    echo "|---|---|---|---|---|"
    for d in "$REPO"/services/*/; do
      ( DESCRIPTION="" CATEGORY="" PORT="" VARS="" SECRETS="" WEBSITE=""
        # shellcheck disable=SC1091
        source "$d/service.conf"
        [ "$CATEGORY" = "$cat" ] || exit 0
        n="$(basename "$d")"; [ -n "$WEBSITE" ] && n="[$n]($WEBSITE)"
        vars=""; for v in $VARS; do vars+="\`${v%%=*}\` "; done
        sec=""; for s in $SECRETS; do sec+="\`$s\` "; done
        echo "| $n | ${PORT:-—} | $DESCRIPTION | ${vars:-—} | ${sec:-—} |" )
    done
    echo
  done
  echo "## Profils"
  echo
  echo "| Profil | Description | Services |"
  echo "|---|---|---|"
  for p in "$REPO"/profiles/*.list; do
    echo "| \`$(basename "$p" .list)\` | $(sed -n '1s/^# *//p' "$p") | $(grep -vE '^\s*(#|$)' "$p" | tr '\n' ' ') |"
  done
} > "$REPO/docs/SERVICES.md"
echo "docs/SERVICES.md régénéré"
