#!/usr/bin/env bash
# Installe (ou met à jour) homelab-forge et la commande `homelab`.
#   curl -fsSL https://raw.githubusercontent.com/limack0/homelab-forge/main/install.sh | bash
set -Eeuo pipefail
REPO_URL="${HOMELAB_FORGE_REPO:-https://github.com/limack0/homelab-forge.git}"
BRANCH="${HOMELAB_FORGE_BRANCH:-main}"

say() { printf '\033[1;34m==>\033[0m %s\n' "$*"; }
die() { printf '\033[31m✗ %s\033[0m\n' "$*" >&2; exit 1; }

[ "$(uname -s)" = Linux ] || die "Linux uniquement."
SUDO=""; [ "$(id -u)" -eq 0 ] || SUDO="sudo"
if [ -n "$SUDO" ] && ! command -v sudo >/dev/null; then die "sudo est requis."; fi

if ! command -v git >/dev/null || ! command -v curl >/dev/null; then
  say "Installation de git et curl"
  if command -v apt-get >/dev/null; then $SUDO apt-get update -qq && $SUDO apt-get install -y -qq git curl
  elif command -v dnf >/dev/null; then $SUDO dnf install -y git curl
  elif command -v pacman >/dev/null; then $SUDO pacman -Sy --noconfirm git curl
  else die "Installe git et curl puis relance."; fi
fi

DEST="${HOMELAB_FORGE_DIR:-/opt/homelab-forge}"
if [ -d "$DEST/.git" ]; then
  say "Mise à jour de $DEST"
  $SUDO git -C "$DEST" pull --ff-only -q
else
  say "Téléchargement dans $DEST"
  $SUDO git clone -q --depth 1 -b "$BRANCH" "$REPO_URL" "$DEST"
fi
$SUDO ln -sf "$DEST/homelab" /usr/local/bin/homelab
if [ -d /etc/bash_completion.d ]; then $SUDO ln -sf "$DEST/completions/homelab.bash" /etc/bash_completion.d/homelab; fi

say "Installé : $(homelab version)"
cat <<TXT

  Étapes suivantes :
    homelab init          # assistant de configuration
    homelab bootstrap     # prépare la machine (Docker, Tailscale, pare-feu…)
    homelab profile       # liste les profils, puis : homelab profile minimal

  Ou tout d'un coup :  homelab setup
TXT
