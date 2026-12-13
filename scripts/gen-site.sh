#!/usr/bin/env bash
# Construit le site GitHub Pages dans un dossier (défaut : _site) :
#   site/ (page + style + lecteur asciinema + démos) + install.sh + catalogue généré + docs en HTML.
# Utilisé par .github/workflows/pages.yml ; en local : scripts/gen-site.sh /tmp/site && python3 -m http.server -d /tmp/site
set -Eeuo pipefail
REPO="$(cd "$(dirname "$0")/.." && pwd)"
OUT="${1:-$REPO/_site}"
GH="https://github.com/limack0/homelab-forge"

esc() { sed -e 's/&/\&amp;/g' -e 's/</\&lt;/g' -e 's/>/\&gt;/g'; }

rm -rf "$OUT"; mkdir -p "$OUT/docs"
cp -a "$REPO/site/." "$OUT/"
rm -f "$OUT/doc.html"
cp "$REPO/install.sh" "$OUT/install.sh"
cp -a "$REPO/docs/assets" "$OUT/docs/assets"
touch "$OUT/.nojekyll"

VERSION="$(sed -n 's/^HL_VERSION="\(.*\)"/\1/p' "$REPO/homelab")"
NSERVICES="$(find "$REPO/services" -mindepth 2 -maxdepth 2 -name service.conf | wc -l)"
NPROFILES="$(find "$REPO/profiles" -name '*.list' | wc -l)"
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT

# ---- Catalogue ----
{
  echo '<table id="catalog"><thead><tr><th>Service</th><th>Catégorie</th><th>Port</th><th>Description</th></tr></thead><tbody>'
  for d in "$REPO"/services/*/; do
    ( DESCRIPTION="" CATEGORY="" PORT="" WEBSITE=""
      # shellcheck disable=SC1091
      source "$d/service.conf"
      n="$(basename "$d")"
      name="$n"; [ -n "$WEBSITE" ] && name="<a href=\"$WEBSITE\">$n</a>"
      printf '<tr><td>%s</td><td class="cat">%s</td><td class="port">%s</td><td>%s</td></tr>\n' \
        "$name" "$CATEGORY" "${PORT:-—}" "$(printf '%s' "$DESCRIPTION" | esc)" )
  done
  echo '</tbody></table>'
} >"$TMP/services.html"

# ---- Profils ----
{
  echo '<div class="profiles">'
  for f in "$REPO"/profiles/*.list; do
    p="$(basename "$f" .list)"
    desc="$(sed -n '1s/^# *//p' "$f" | esc)"
    svcs="$(grep -vE '^\s*(#|$)' "$f" | tr '\n' ' ')"
    printf '<div><b>%s</b><p>%s</p><small>%s</small></div>\n' "$p" "$desc" "$svcs"
  done
  echo '</div>'
} >"$TMP/profiles.html"

# ---- Documentation : Markdown → HTML (pandoc), liens .md réécrits ----
# fichier source | page | titre | résumé
DOCS="docs/INSTALL.md|installation|Installation et mises à jour|Commande en une ligne, versions, vérification SHA-256, mode sans sudo, désinstallation
docs/WIZARD.md|assistant|L'assistant homelab wizard|Les écrans, les modes whiptail/dialog/texte, rejouer une installation
docs/SERVICES.md|services|Catalogue des services|Ports, options --set et secrets générés de chaque service
docs/ARCHITECTURE.md|architecture|Architecture|Organisation sur le disque, choix de conception, cycle de vie
docs/CUSTOMIZE.md|personnalisation|Personnalisation|Surcharges compose, GPU, chemins de données, disques
docs/SECURITY.md|securite|Sécurité|Modèle de menace, liaisons réseau, secrets, exposition publique
CONTRIBUTING.md|contribuer|Contribuer|Ajouter un service, tests, enregistrer les démos, publier une version
CHANGELOG.md|changelog|Historique des versions|Nouveautés de chaque version"

: >"$TMP/docs.html"
have_pandoc=0; command -v pandoc >/dev/null && have_pandoc=1
[ "$have_pandoc" = 1 ] || echo "pandoc absent : les cartes de documentation pointeront vers GitHub" >&2
while IFS='|' read -r src page title summary; do
  [ -f "$REPO/$src" ] || { echo "manquant : $src" >&2; exit 1; }
  if [ "$have_pandoc" = 1 ]; then
    pandoc -f gfm -t html5 --template "$REPO/site/doc.html" --metadata pagetitle="$title" "$REPO/$src" -o "$OUT/docs/$page.html"
    href="docs/$page.html"
  else
    href="$GH/blob/main/$src"
  fi
  printf '<a href="%s"><b>%s</b><span>%s</span></a>\n' "$href" "$title" "$(printf '%s' "$summary" | esc)" >>"$TMP/docs.html"
done <<<"$DOCS"

if [ "$have_pandoc" = 1 ]; then
  # Liens entre documents : NOM.md → page.html ; autres liens relatifs → fichiers sur GitHub.
  map=""
  while IFS='|' read -r src page _; do map+="$(basename "$src")=$page.html;"; done <<<"$DOCS"
  for f in "$OUT"/docs/*.html; do
    MAP="$map" GH="$GH" perl -0pi -e '
      my %m = map { split /=/ } grep { length } split /;/, $ENV{MAP};
      s{href="(?!https?:|#|mailto:)(?:\.\./|docs/|\./)*([A-Za-z0-9_.-]+\.md)(#[^"]*)?"}{ exists $m{$1} ? qq{href="$m{$1}}.($2//"").q{"} : qq{href="$ENV{GH}/blob/main/$1}.($2//"").q{"} }ge;
      s{href="(?!https?:|#|mailto:|\.\./|[a-z]+\.html)(?:\./)*([^"]+)"}{href="$ENV{GH}/blob/main/$1"}g;
    ' "$f"
  done
fi

# ---- Assemblage de la page d'accueil ----
splice() { # splice MARQUEUR FICHIER
  awk -v m="<!--$1-->" -v f="$2" 'index($0, m) { while ((getline l < f) > 0) print l; next } { print }' "$OUT/index.html" >"$TMP/idx" \
    && mv "$TMP/idx" "$OUT/index.html"
}
splice SERVICES "$TMP/services.html"
splice PROFILES "$TMP/profiles.html"
splice DOCS "$TMP/docs.html"
sed -i -e "s/{{VERSION}}/$VERSION/g" -e "s/{{NSERVICES}}/$NSERVICES/g" -e "s/{{NPROFILES}}/$NPROFILES/g" "$OUT/index.html"

if grep -q '{{\|<!--SERVICES\|<!--DOCS\|<!--PROFILES' "$OUT/index.html"; then echo "Marqueur non remplacé dans index.html" >&2; exit 1; fi
if [ ! -s "$OUT/casts/wizard.cast" ] || [ ! -s "$OUT/casts/cli-tour.cast" ]; then
  echo "Démos asciinema manquantes (python3 scripts/demo/record.py)" >&2; exit 1
fi
echo "Site généré dans $OUT (v$VERSION, $NSERVICES services, $(find "$OUT" -type f | wc -l) fichiers)"
