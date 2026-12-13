#!/usr/bin/env bash
# Installe, met à jour ou désinstalle homelab-forge et la commande `homelab`.
#
#   curl -fsSL https://limack0.github.io/homelab-forge/install.sh | bash
#   curl -fsSL https://limack0.github.io/homelab-forge/install.sh | bash -s -- --version v1.1.0
#
# Options :
#   --version vX.Y.Z   version publiée précise (défaut : la dernière)
#   --edge             branche main via git (dernières nouveautés, moins testées)
#   --user             installation sans sudo : ~/.local/share/homelab-forge + ~/.local/bin/homelab
#   --dir DIR          dossier d'installation (défaut : /opt/homelab-forge, ou ~/.local/share/homelab-forge avec --user)
#   --bin-dir DIR      où créer le lien `homelab` (défaut : /usr/local/bin, ou ~/.local/bin)
#   --tarball FICHIER  installe une archive locale (hors ligne / tests), vérifiée si --sha256sums est donné
#   --sha256sums F     fichier SHA256SUMS pour --tarball
#   --uninstall        supprime l'outil (jamais les données de /srv/homelab)
#
# Variables équivalentes : HOMELAB_FORGE_VERSION, HOMELAB_FORGE_DIR, HOMELAB_FORGE_REPO (propriétaire/dépôt).
#
# Tout le script est dans une fonction appelée à la dernière ligne : un téléchargement
# interrompu n'exécute rien à moitié.

set -Eeuo pipefail

hf_main() {
  local repo="${HOMELAB_FORGE_REPO:-limack0/homelab-forge}"
  local version="${HOMELAB_FORGE_VERSION:-}" dest="${HOMELAB_FORGE_DIR:-}" bin_dir="" mode=release
  local user_mode=0 tarball="" sums="" uninstall=0

  say()  { printf '\033[1;34m==>\033[0m %s\n' "$*"; }
  warn() { printf '\033[33m !\033[0m  %s\n' "$*" >&2; }
  die()  { printf '\033[31m ✗ %s\033[0m\n' "$*" >&2; exit 1; }
  has()  { command -v "$1" >/dev/null 2>&1; }

  while [ $# -gt 0 ]; do
    case "$1" in
      --version) version="${2:?--version vX.Y.Z}"; shift ;;
      --edge|--main) mode=edge ;;
      --user) user_mode=1 ;;
      --dir) dest="${2:?--dir DIR}"; shift ;;
      --bin-dir) bin_dir="${2:?--bin-dir DIR}"; shift ;;
      --tarball) tarball="${2:?--tarball FICHIER}"; mode=tarball; shift ;;
      --sha256sums) sums="${2:?--sha256sums FICHIER}"; shift ;;
      --uninstall) uninstall=1 ;;
      -h|--help) sed -n '2,17p' "$0" 2>/dev/null | sed 's/^# \{0,1\}//' || true; return 0 ;;
      *) die "Option inconnue : $1 (--help)" ;;
    esac
    shift
  done
  [ -n "$version" ] && [[ $version != v* ]] && version="v$version"

  [ "$(uname -s)" = Linux ] || die "homelab-forge fonctionne sous Linux uniquement."

  # Mode utilisateur : demandé, ou déduit (pas root et pas de sudo, ou dossier dans $HOME).
  if [ "$user_mode" = 0 ] && [ "$(id -u)" -ne 0 ] && ! has sudo; then
    warn "sudo introuvable : installation dans ton dossier personnel (--user)."; user_mode=1
  fi
  if [ "$user_mode" = 0 ] && [ -n "$dest" ] && [ "$(id -u)" -ne 0 ] && [[ $dest == "$HOME"/* ]]; then user_mode=1; fi
  local SUDO=""
  if [ "$user_mode" = 1 ]; then
    dest="${dest:-$HOME/.local/share/homelab-forge}"; bin_dir="${bin_dir:-$HOME/.local/bin}"
  else
    dest="${dest:-/opt/homelab-forge}"; bin_dir="${bin_dir:-/usr/local/bin}"
    [ "$(id -u)" -eq 0 ] || SUDO="sudo"
  fi
  local comp_dir=/etc/bash_completion.d
  [ "$user_mode" = 1 ] && comp_dir="${XDG_DATA_HOME:-$HOME/.local/share}/bash-completion/completions"

  if [ "$uninstall" = 1 ]; then
    say "Désinstallation de $dest"
    $SUDO rm -rf "$dest"
    if [ -L "$bin_dir/homelab" ]; then $SUDO rm -f "$bin_dir/homelab"; fi
    if [ -L "$comp_dir/homelab" ]; then $SUDO rm -f "$comp_dir/homelab"; fi
    say "Terminé. Tes services et leurs données (/srv/homelab par défaut) n'ont pas été touchés."
    return 0
  fi

  local tmp; tmp="$(mktemp -d)"
  # shellcheck disable=SC2064
  trap "rm -rf '$tmp'" EXIT

  fetch() { # fetch URL FICHIER
    if has curl; then curl -fsSL --retry 3 -o "$2" "$1"
    elif has wget; then wget -q -O "$2" "$1"
    else die "curl ou wget est requis."; fi
  }
  sha_check() { # sha_check FICHIER SHA256SUMS
    local name want got; name="$(basename "$1")"
    want="$(awk -v f="$name" '$2 == f || $2 == "*"f {print $1}' "$2")"
    [ -n "$want" ] || die "Aucune somme pour $name dans $(basename "$2")"
    if has sha256sum; then got="$(sha256sum "$1" | awk '{print $1}')"
    elif has shasum; then got="$(shasum -a 256 "$1" | awk '{print $1}')"
    else die "sha256sum ou shasum est requis pour vérifier l'archive."; fi
    [ "$want" = "$got" ] || die "Somme SHA-256 invalide pour $name (attendu $want, obtenu $got). Installation annulée."
    say "Intégrité vérifiée (SHA-256)"
  }

  # Dernière version publiée : on suit la redirection de /releases/latest (pas de limite d'API).
  if [ "$mode" = release ] && [ -z "$version" ]; then
    local eff=""
    if has curl; then eff="$(curl -fsSLI -o /dev/null -w '%{url_effective}' "https://github.com/$repo/releases/latest" 2>/dev/null || true)"
    else eff="$(wget -q -S --spider "https://github.com/$repo/releases/latest" 2>&1 | awk '/Location:/ {print $2}' | tail -1 || true)"; fi
    version="${eff##*/tag/}"
    if [ -z "$eff" ] || [ "$version" = "$eff" ]; then
      warn "Aucune version publiée trouvée : installation depuis la branche main."; mode=edge; version=""
    fi
  fi

  local src="$tmp/src"
  case "$mode" in
    release|tarball)
      has tar || die "tar est requis."
      if [ "$mode" = release ]; then
        local base="https://github.com/$repo/releases/download/$version"
        tarball="$tmp/homelab-forge-$version.tar.gz"; sums="$tmp/SHA256SUMS"
        say "Téléchargement de homelab-forge $version"
        fetch "$base/homelab-forge-$version.tar.gz" "$tarball" || die "Version introuvable : $version (voir https://github.com/$repo/releases)"
        fetch "$base/SHA256SUMS" "$sums" || die "SHA256SUMS introuvable pour $version"
      fi
      [ -f "$tarball" ] || die "Archive introuvable : $tarball"
      if [ -n "$sums" ]; then sha_check "$tarball" "$sums"; else warn "Archive locale non vérifiée (pas de --sha256sums)."; fi
      mkdir -p "$src"; tar -xzf "$tarball" -C "$src" --strip-components=1
      [ -x "$src/homelab" ] || die "Archive invalide : exécutable homelab absent." ;;
    edge)
      if ! has git; then
        say "Installation de git"
        if has apt-get; then $SUDO apt-get update -qq && $SUDO apt-get install -y -qq git
        elif has dnf; then $SUDO dnf install -y -q git
        elif has pacman; then $SUDO pacman -Sy --noconfirm git
        else die "Installe git puis relance."; fi
      fi
      if [ -d "$dest/.git" ]; then
        say "Mise à jour de $dest (branche main)"
        $SUDO git -C "$dest" pull --ff-only -q
        src=""
      else
        say "Téléchargement de la branche main"
        git clone -q --depth 1 "https://github.com/$repo.git" "$src"
      fi ;;
  esac

  # Remplacement atomique : nouvelle copie à côté, puis échange des dossiers.
  if [ -n "$src" ]; then
    $SUDO mkdir -p "$(dirname "$dest")"
    $SUDO rm -rf "$dest.new" "$dest.old"
    $SUDO cp -a "$src" "$dest.new"
    [ -n "$SUDO" ] && $SUDO chown -R root:root "$dest.new"
    if [ -e "$dest" ]; then $SUDO mv "$dest" "$dest.old"; fi
    $SUDO mv "$dest.new" "$dest"
    $SUDO rm -rf "$dest.old"
  fi

  $SUDO mkdir -p "$bin_dir"
  $SUDO ln -sfn "$dest/homelab" "$bin_dir/homelab"
  if [ -d "$comp_dir" ] || [ "$user_mode" = 1 ]; then
    { $SUDO mkdir -p "$comp_dir" && $SUDO ln -sfn "$dest/completions/homelab.bash" "$comp_dir/homelab"; } || true
  fi

  say "Installé : $("$dest/homelab" version)  →  $bin_dir/homelab"
  case ":$PATH:" in *":$bin_dir:"*) ;; *) warn "$bin_dir n'est pas dans ton PATH : ajoute  export PATH=\"$bin_dir:\$PATH\"  à ~/.bashrc" ;; esac
  cat <<'TXT'

  Étapes suivantes :
    homelab wizard        # assistant plein écran : tout se choisit avec des cases à cocher
  ou en ligne de commande :
    homelab init          # configuration
    homelab bootstrap     # prépare la machine (Docker, Tailscale, pare-feu…)
    homelab profile       # liste les profils, puis : homelab profile minimal

  Mise à jour : homelab self-update
TXT
}

hf_main "$@"
