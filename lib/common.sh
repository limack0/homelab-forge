# shellcheck shell=bash
# Fonctions communes : journalisation, exécution (dry-run), confirmations, détection système.

HL_ROOT="${HL_ROOT:-/srv/homelab}"
HL_DRY_RUN="${HL_DRY_RUN:-0}"
HL_YES="${HL_YES:-0}"
HL_VERBOSE="${HL_VERBOSE:-0}"
HL_NETWORK="${HL_NETWORK:-homelab}"

if [ -t 1 ] && [ -z "${NO_COLOR:-}" ]; then
  C_RESET=$'\e[0m'; C_BOLD=$'\e[1m'; C_DIM=$'\e[2m'
  C_RED=$'\e[31m'; C_GREEN=$'\e[32m'; C_YELLOW=$'\e[33m'; C_BLUE=$'\e[34m'; C_CYAN=$'\e[36m'
else
  C_RESET=""; C_BOLD=""; C_DIM=""; C_RED=""; C_GREEN=""; C_YELLOW=""; C_BLUE=""; C_CYAN=""
fi

info()  { printf '%s==>%s %s\n' "$C_BLUE$C_BOLD" "$C_RESET" "$*"; }
ok()    { printf '%s ✓%s  %s\n' "$C_GREEN" "$C_RESET" "$*"; }
warn()  { printf '%s !%s  %s\n' "$C_YELLOW" "$C_RESET" "$*" >&2; }
err()   { printf '%s ✗%s  %s\n' "$C_RED" "$C_RESET" "$*" >&2; }
die()   { err "$*"; exit 1; }
debug() { [ "$HL_VERBOSE" = 1 ] && printf '%s   %s%s\n' "$C_DIM" "$*" "$C_RESET" >&2; return 0; }
step()  { printf '\n%s── %s%s\n' "$C_CYAN$C_BOLD" "$*" "$C_RESET"; }

is_dry() { [ "$HL_DRY_RUN" = 1 ]; }

# Exécute une commande (ou l'affiche en dry-run).
run() {
  if is_dry; then printf '%s[dry-run]%s %s\n' "$C_DIM" "$C_RESET" "$*"; return 0; fi
  debug "+ $*"
  "$@"
}

# Exécute une chaîne shell (pipes, redirections) ou l'affiche en dry-run.
run_sh() {
  if is_dry; then printf '%s[dry-run]%s %s\n' "$C_DIM" "$C_RESET" "$1"; return 0; fi
  debug "+ $1"
  bash -c "$1"
}

# Préfixe sudo si nécessaire.
SUDO=""
if [ "$(id -u)" -ne 0 ]; then
  if command -v sudo >/dev/null 2>&1; then SUDO="sudo"; fi
fi
as_root() { if [ -n "$SUDO" ]; then run sudo "$@"; else run "$@"; fi; }
as_root_sh() { if [ -n "$SUDO" ]; then run_sh "sudo bash -c $(printf '%q' "$1")"; else run_sh "$1"; fi; }

# Écrit un fichier (contenu sur stdin) en root, ou l'affiche en dry-run.
write_root_file() {
  local dest="$1" mode="${2:-644}" tmp
  tmp="$(mktemp)"; cat >"$tmp"
  if is_dry; then
    printf '%s[dry-run]%s écrire %s :\n' "$C_DIM" "$C_RESET" "$dest"; sed 's/^/    /' "$tmp"; rm -f "$tmp"; return 0
  fi
  ${SUDO:+sudo} install -D -m "$mode" "$tmp" "$dest"; rm -f "$tmp"
}

confirm() {
  local prompt="${1:-Continuer ?}" default="${2:-n}" ans
  [ "$HL_YES" = 1 ] && return 0
  if [ ! -t 0 ]; then [ "$default" = y ]; return; fi
  if [ "$default" = y ]; then prompt="$prompt [O/n] "; else prompt="$prompt [o/N] "; fi
  read -r -p "$prompt" ans || true
  ans="${ans:-$default}"
  [[ $ans =~ ^[oOyY] ]]
}

# ask VAR "Question" "défaut"  — interactif sauf --yes / pas de TTY.
ask() {
  local __var="$1" prompt="$2" default="${3:-}" ans
  if [ "$HL_YES" = 1 ] || [ ! -t 0 ]; then printf -v "$__var" '%s' "$default"; return; fi
  read -r -p "$prompt ${default:+[$default] }" ans || true
  printf -v "$__var" '%s' "${ans:-$default}"
}

# ask_choice VAR "Question" défaut choix1 choix2 ...
ask_choice() {
  local __var="$1" prompt="$2" default="$3"; shift 3
  local choices="$*" ans
  while :; do
    ask ans "$prompt ($choices)" "$default"
    for c in "$@"; do [ "$ans" = "$c" ] && { printf -v "$__var" '%s' "$ans"; return; }; done
    warn "Choix invalide : $ans"
    [ "$HL_YES" = 1 ] && die "Valeur invalide en mode non interactif : $ans"
  done
}

has() { command -v "$1" >/dev/null 2>&1; }
require_cmd() { for c in "$@"; do has "$c" || die "Commande requise introuvable : $c"; done; }

rand_secret() {
  local len="${1:-32}"
  if has openssl; then openssl rand -base64 $((len * 2)) | tr -dc 'A-Za-z0-9' | head -c "$len"
  else tr -dc 'A-Za-z0-9' </dev/urandom | head -c "$len"; fi
}
rand_hex() { local len="${1:-32}"; if has openssl; then openssl rand -hex "$((len / 2))"; else tr -dc 'a-f0-9' </dev/urandom | head -c "$len"; fi; }

os_id() { ( . /etc/os-release 2>/dev/null && echo "${ID:-unknown}" ) || echo unknown; }
os_like() { ( . /etc/os-release 2>/dev/null && echo "${ID_LIKE:-}" ) || true; }
is_debian_family() { case "$(os_id) $(os_like)" in *debian*|*ubuntu*) return 0 ;; *) return 1 ;; esac; }

tailscale_ip() { has tailscale && tailscale ip -4 2>/dev/null | head -n1 || true; }
lan_ip() { ip -4 route get 1.1.1.1 2>/dev/null | awk '{for(i=1;i<=NF;i++) if($i=="src"){print $(i+1); exit}}'; }

docker_ok() { has docker && docker info >/dev/null 2>&1; }
DOCKER="docker"
init_docker_cmd() {
  if ! docker info >/dev/null 2>&1 && [ -n "$SUDO" ] && sudo -n docker info >/dev/null 2>&1; then DOCKER="sudo docker"; fi
}

ensure_network() {
  is_dry && { run docker network create "$HL_NETWORK"; return; }
  $DOCKER network inspect "$HL_NETWORK" >/dev/null 2>&1 || $DOCKER network create "$HL_NETWORK" >/dev/null
}

# Installe/remplace une ligne de crontab identifiée par un marqueur.
install_cron() {
  local marker="$1" schedule="$2" command="$3" current
  current="$(crontab -l 2>/dev/null | grep -v "# homelab:$marker\$" || true)"
  local line="$schedule $command # homelab:$marker"
  if is_dry; then printf '%s[dry-run]%s crontab += %s\n' "$C_DIM" "$C_RESET" "$line"; return; fi
  printf '%s\n%s\n' "$current" "$line" | sed '/^$/d' | crontab -
  ok "Tâche planifiée : $line"
}
remove_cron() {
  local marker="$1"
  is_dry && { echo "[dry-run] crontab -= homelab:$marker"; return; }
  crontab -l 2>/dev/null | grep -v "# homelab:$marker\$" | crontab - || true
}

# Chemin absolu de la commande homelab (pour cron).
hl_bin() { if has homelab; then command -v homelab; else echo "$HL_REPO/homelab"; fi; }

# Essaie une commande shell sans privilèges, puis avec sudo, puis via Docker (root dans un conteneur
# avec chroot sur l'hôte — utile pour les fichiers root créés par les conteneurs, sans TTY pour sudo).
try_root_sh() {
  is_dry && { run_sh "$1"; return; }
  bash -c "$1" 2>/dev/null && return 0
  if [ -n "$SUDO" ] && { [ -t 0 ] || sudo -n true 2>/dev/null; }; then sudo bash -c "$1"; return; fi
  if docker info >/dev/null 2>&1; then
    debug "fallback docker (root) : $1"
    docker run --rm -v /:/host alpine:3 chroot /host /bin/sh -c "$1"; return
  fi
  return 1
}

# Remplit une chaîne à une largeur visible (compte les caractères, pas les octets).
pad() { local s="$1" w="$2"; printf '%s%*s' "$s" $((w > ${#s} ? w - ${#s} : 0)) ''; }
