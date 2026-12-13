# shellcheck shell=bash
# Catalogue et cycle de vie des services (un projet Docker Compose par service).

catalog_dir() { echo "$HL_REPO/services"; }
svc_dir() { echo "$HL_ROOT/services/$1"; }
svc_exists() { [ -f "$(catalog_dir)/$1/service.conf" ] && [ -f "$(catalog_dir)/$1/compose.yml" ]; }
svc_enabled() { [ -f "$(svc_dir "$1")/.enabled" ]; }
catalog_names() { find "$(catalog_dir)" -mindepth 2 -maxdepth 2 -name service.conf -printf '%h\n' | xargs -n1 basename | sort; }
enabled_names() { [ -d "$HL_ROOT/services" ] || return 0; find "$HL_ROOT/services" -mindepth 2 -maxdepth 2 -name .enabled -printf '%h\n' 2>/dev/null | xargs -r -n1 basename | grep -E '^[a-z0-9-]+$' | while read -r n; do svc_exists "$n" && echo "$n"; done | sort; return 0; }

# Charge les métadonnées d'un service dans des variables M_*.
# shellcheck disable=SC2034  # variables M_* consommées par les autres modules
load_meta() {
  local name="$1"
  svc_exists "$name" || die "Service inconnu : $name (voir homelab list)"
  M_NAME="$name"
  local DESCRIPTION="" CATEGORY="misc" PORT="" INTERNAL_PORT="" CONTAINER="hl-$name" SECRETS="" VARS="" \
        REQUIRES="" URL_PATH="" ICON="" BACKUP_PG="" BACKUP_EXCLUDE="" NOTES="" WEBSITE="" SCHEME="http"
  # shellcheck disable=SC1090
  source "$(catalog_dir)/$name/service.conf"
  M_DESCRIPTION="$DESCRIPTION"; M_CATEGORY="$CATEGORY"; M_PORT="$PORT"; M_INTERNAL_PORT="$INTERNAL_PORT"
  M_CONTAINER="$CONTAINER"; M_SECRETS="$SECRETS"; M_VARS="$VARS"; M_REQUIRES="$REQUIRES"; M_URL_PATH="$URL_PATH"
  M_ICON="${ICON:-$name.png}"; M_BACKUP_PG="$BACKUP_PG"; M_BACKUP_EXCLUDE="$BACKUP_EXCLUDE"; M_NOTES="$NOTES"
  M_WEBSITE="$WEBSITE"; M_SCHEME="$SCHEME"
}

env_get() { # env_get fichier CLE
  [ -f "$1" ] || return 0
  grep -E "^$2=" "$1" | tail -n1 | cut -d= -f2- | sed -E 's/^"(.*)"$/\1/'
}

svc_port() { env_get "$(svc_dir "$1")/.env" HL_PORT; }

display_host() {
  case "${HL_BIND_IP:-}" in
    0.0.0.0|"") lan_ip ;;
    *) echo "$HL_BIND_IP" ;;
  esac
}

svc_url() {
  local name="$1" port; load_meta "$name"; port="$(svc_port "$name")"; port="${port:-$M_PORT}"
  [ -n "$port" ] || return 0
  echo "$M_SCHEME://$(display_host):$port$M_URL_PATH"
}

dc() { # dc <service> <args docker compose...>
  local name="$1"; shift
  local dir; dir="$(svc_dir "$name")"
  local files=(-f "$dir/compose.yml")
  [ -f "$dir/compose.override.yml" ] && files+=(-f "$dir/compose.override.yml")
  # shellcheck disable=SC2086
  run $DOCKER compose -p "hl-$name" --project-directory "$dir" --env-file "$dir/.env" "${files[@]}" "$@"
}

port_in_use() {
  local port="$1" self="$2" other
  [ -n "$port" ] && [ "$port" != 0 ] || return 1
  for other in $(enabled_names); do
    [ "$other" = "$self" ] && continue
    [ "$(svc_port "$other")" = "$port" ] && { echo "service $other"; return 0; }
  done
  if [ "${HL_SKIP_PORT_CHECK:-0}" != 1 ] && has ss && ! svc_enabled "$self" && ss -Hltn "sport = :$port" 2>/dev/null | grep -q .; then echo "un autre processus"; return 0; fi
  return 1
}

# Construit le .env d'un service en conservant les valeurs existantes.
render_env() {
  local name="$1" port_override="$2"; shift 2
  local -a sets=("$@")
  local dir env tmp; dir="$(svc_dir "$name")"; env="$dir/.env"; tmp="$(mktemp)"
  load_meta "$name"
  local port; port="${port_override:-$(env_get "$env" HL_PORT)}"; [ "$port" = 0 ] && port=""; port="${port:-$M_PORT}"
  if [ -n "$port" ]; then
    local who; if who="$(port_in_use "$port" "$name")"; then
      rm -f "$tmp"; die "Port $port déjà utilisé par $who. Choisis-en un autre : homelab enable $name --port <N>"
    fi
  fi
  {
    echo "# Généré par homelab-forge — personnalise via 'homelab enable $name --set CLE=val'"
    echo "HL_SERVICE=$name"
    echo "HL_BIND_IP=$HL_BIND_IP"
    echo "HL_PORT=${port:-0}"
    echo "HL_DATA=$dir/data"
    echo "HL_ROOT=$HL_ROOT"
    echo "HL_NETWORK=$HL_NETWORK"
    echo "HL_DOMAIN=${HL_DOMAIN:-}"
    echo "HL_HOSTNAME=${HL_HOSTNAME:-$(hostname)}"
    echo "TZ=${TZ:-UTC}"
    echo "PUID=${PUID:-1000}"
    echo "PGID=${PGID:-1000}"
    local s v
    for s in $M_SECRETS; do
      v="$(env_get "$env" "$s")"; [ -n "$v" ] || v="$(rand_secret 32)"
      echo "$s=$v"
    done
    local kv k def
    for kv in $M_VARS; do
      k="${kv%%=*}"; def="${kv#*=}"; def="${def//@ROOT@/$HL_ROOT}"; def="${def//@DOMAIN@/${HL_DOMAIN:-}}"; def="${def//@HOST@/$(display_host)}"
      def="${def//@TG_TOKEN@/${NOTIFY_TELEGRAM_TOKEN:-}}"; def="${def//@TG_CHAT@/${NOTIFY_TELEGRAM_CHAT_ID:-}}"
      v="$(env_get "$env" "$k")"; [ -n "$v" ] || v="$def"
      for s in "${sets[@]}"; do [ "${s%%=*}" = "$k" ] && v="${s#*=}"; done
      echo "$k=$v"
    done
  } >"$tmp"
  # --set pour des clés hors VARS : ajoutées telles quelles (variables libres de compose.override.yml)
  for s in "${sets[@]}"; do grep -q "^${s%%=*}=" "$tmp" || echo "$s" >>"$tmp"; done
  if is_dry; then echo "[dry-run] écrire $env"; sed -E 's/(PASS|SECRET|TOKEN|KEY)([A-Z_]*)=.*/\1\2=***/' "$tmp" | sed 's/^/    /'; rm -f "$tmp"; return; fi
  install -m 600 "$tmp" "$env"; rm -f "$tmp"
}

enable_one() {
  local name="$1" port="$2" start="$3"; shift 3
  load_meta "$name"
  local req; for req in $M_REQUIRES; do
    svc_enabled "$req" || { info "$name nécessite $req"; enable_one "$req" "" "$start"; }
  done
  load_meta "$name"
  local dir; dir="$(svc_dir "$name")"
  step "Activation de $name — $M_DESCRIPTION"
  if ! is_dry; then
    mkdir -p "$dir/data"
    cp "$(catalog_dir)/$name/compose.yml" "$dir/compose.yml"
    # Fichiers de configuration initiaux : copiés une seule fois (jamais écrasés).
    if [ -d "$(catalog_dir)/$name/files" ]; then
      local rel; while IFS= read -r rel; do
        [ -e "$dir/$rel" ] || install -D -m 644 "$(catalog_dir)/$name/files/$rel" "$dir/$rel"
      done < <(cd "$(catalog_dir)/$name/files" && find . -type f -printf '%P\n')
    fi
  fi
  render_env "$name" "$port" "$@"
  # Hook optionnel (ex. génération d'une config dépendante de l'env)
  if [ -x "$(catalog_dir)/$name/hook.sh" ] && ! is_dry; then
    HL_SVC_DIR="$dir" HL_BIND_IP="$HL_BIND_IP" "$(catalog_dir)/$name/hook.sh" post-render || warn "hook $name a échoué"
  fi
  is_dry || touch "$dir/.enabled"
  case "$name" in prometheus|node-exporter) nodes_render ;; esac
  if [ "$start" = 1 ]; then
    ensure_network
    dc "$name" up -d --remove-orphans
  fi
  ok "$name activé${M_PORT:+ → $(svc_url "$name")}"
  [ -n "$M_NOTES" ] && printf '   %s%s%s\n' "$C_DIM" "$M_NOTES" "$C_RESET"
  return 0
}

cmd_enable() {
  local port="" start=1 names=() sets=()
  while [ $# -gt 0 ]; do
    case "$1" in
      --port|-p) port="$2"; shift ;;
      --set|-s) sets+=("$2"); shift ;;
      --no-start) start=0 ;;
      -*) die "enable : option inconnue $1" ;;
      *) names+=("$1") ;;
    esac
    shift
  done
  [ ${#names[@]} -gt 0 ] || die "Usage : homelab enable <service...> [--port N] [--set CLE=val] [--no-start]"
  [ -n "$port" ] && [ ${#names[@]} -gt 1 ] && die "--port ne s'utilise qu'avec un seul service"
  [ "$HL_BIND_IP" = TAILSCALE_PENDING ] && die "IP Tailscale inconnue : lance 'homelab bootstrap' (ou homelab config set HL_BIND=lan)."
  [ "$start" = 1 ] && ! is_dry && ! docker_ok && [ "$DOCKER" = docker ] && die "Docker n'est pas disponible : lance 'homelab bootstrap --only docker'."
  local n; for n in "${names[@]}"; do svc_exists "$n" || die "Service inconnu : $n (voir homelab list)"; done
  for n in "${names[@]}"; do enable_one "$n" "$port" "$start" "${sets[@]}"; done
  homepage_autorefresh
}

cmd_disable() {
  local purge=0 names=()
  while [ $# -gt 0 ]; do
    case "$1" in --purge) purge=1 ;; -*) die "disable : option inconnue $1" ;; *) names+=("$1") ;; esac; shift
  done
  [ ${#names[@]} -gt 0 ] || die "Usage : homelab disable <service...> [--purge]"
  local n dir; for n in "${names[@]}"; do
    dir="$(svc_dir "$n")"; [ -d "$dir" ] || { warn "$n n'est pas installé"; continue; }
    if [ "$purge" = 1 ]; then
      confirm "Supprimer DÉFINITIVEMENT les données de $n ($dir) ?" n || continue
      dc "$n" down -v --remove-orphans || true
      try_root_sh "rm -rf '$dir'" || die "Suppression impossible : $dir"
      ok "$n supprimé avec ses données"
    else
      dc "$n" down --remove-orphans || true
      run rm -f "$dir/.enabled"
      ok "$n désactivé (données conservées dans $dir)"
    fi
  done
  homepage_autorefresh
}

targets_or_enabled() { if [ $# -gt 0 ]; then printf '%s\n' "$@"; else enabled_names; fi; }

cmd_up() {
  ensure_network
  local n; for n in $(targets_or_enabled "$@"); do
    [ -f "$(svc_dir "$n")/.env" ] || die "$n n'est pas activé (homelab enable $n)"
    info "Démarrage de $n"; dc "$n" up -d --remove-orphans
  done
}
cmd_down() { local n; for n in $(targets_or_enabled "$@"); do info "Arrêt de $n"; dc "$n" down; done; }
cmd_restart() { local n; for n in $(targets_or_enabled "$@"); do info "Redémarrage de $n"; dc "$n" restart; done; }

cmd_logs() {
  local name="${1:?Usage : homelab logs <service> [-f]}"; shift
  dc "$name" logs --tail=200 "$@"
}

cmd_update() {
  local n; for n in $(targets_or_enabled "$@"); do
    info "Mise à jour de $n"
    # rafraîchit compose.yml depuis le catalogue (les surcharges restent dans compose.override.yml)
    is_dry || cp "$(catalog_dir)/$n/compose.yml" "$(svc_dir "$n")/compose.yml"
    dc "$n" pull -q && dc "$n" up -d --remove-orphans
  done
  run $DOCKER image prune -f >/dev/null
  ok "Mise à jour terminée"
}

cmd_status() {
  local names; names="$(enabled_names)"
  [ -n "$names" ] || { info "Aucun service activé. Essaie : homelab profile minimal"; return 0; }
  printf "${C_BOLD}%-16s %s  %-44s %s${C_RESET}\n" SERVICE "$(pad ÉTAT 9)" URL CONTENEURS
  local n state running total url
  for n in $names; do
    running="$($DOCKER ps --filter "label=com.docker.compose.project=hl-$n" --filter status=running -q 2>/dev/null | wc -l)"
    total="$($DOCKER ps -a --filter "label=com.docker.compose.project=hl-$n" -q 2>/dev/null | wc -l)"
    if [ "$total" -eq 0 ]; then state="${C_YELLOW}$(pad arrêté 9)${C_RESET}"
    elif [ "$running" -eq "$total" ]; then state="${C_GREEN}$(pad ok 9)${C_RESET}"
    else state="${C_RED}$(pad dégradé 9)${C_RESET}"; fi
    url="$(svc_url "$n")"
    printf "%-16s %s  %-44s %s/%s\n" "$n" "$state" "${url:--}" "$running" "$total"
  done
}

cmd_list() {
  local only_enabled=0 cat=""
  while [ $# -gt 0 ]; do
    case "$1" in --enabled) only_enabled=1 ;; --category|-c) cat="$2"; shift ;; *) die "list : option inconnue $1" ;; esac; shift
  done
  printf "${C_BOLD}%-15s %-13s %-6s %-3s %s${C_RESET}\n" SERVICE CATÉGORIE PORT ON DESCRIPTION
  local n mark
  for n in $(catalog_names); do
    load_meta "$n"
    [ -n "$cat" ] && [ "$M_CATEGORY" != "$cat" ] && continue
    mark=" "; svc_enabled "$n" 2>/dev/null && mark="${C_GREEN}●${C_RESET}"
    [ "$only_enabled" = 1 ] && [ "$mark" = " " ] && continue
    printf "%-15s %-13s %-6s %-3s %s\n" "$n" "$M_CATEGORY" "${M_PORT:--}" "$mark" "$M_DESCRIPTION"
  done
  echo; echo "Catégories : $(for n in $(catalog_names); do load_meta "$n"; echo "$M_CATEGORY"; done | sort -u | tr '\n' ' ')"
}

cmd_info() {
  local n="${1:?Usage : homelab info <service>}"; load_meta "$n"
  echo "${C_BOLD}$n${C_RESET} — $M_DESCRIPTION"
  echo "  Catégorie     : $M_CATEGORY"
  echo "  Port (défaut) : ${M_PORT:--}"
  [ -n "$M_WEBSITE" ] && echo "  Site          : $M_WEBSITE"
  [ -n "$M_REQUIRES" ] && echo "  Dépend de     : $M_REQUIRES"
  [ -n "$M_VARS" ] && echo "  Options       : $M_VARS  (--set CLE=val)"
  [ -n "$M_SECRETS" ] && echo "  Secrets auto  : $M_SECRETS"
  [ -n "$M_NOTES" ] && echo "  Notes         : $M_NOTES"
  echo "  Images        : $(grep -E '^\s+image:' "$(catalog_dir)/$n/compose.yml" | awk '{print $2}' | tr '\n' ' ')"
  if svc_enabled "$n"; then echo "  État          : ${C_GREEN}activé${C_RESET} → $(svc_url "$n")  ($(svc_dir "$n"))"; else echo "  État          : non activé"; fi
}

cmd_secrets() {
  local n="${1:?Usage : homelab secrets <service>}" env; env="$(svc_dir "$n")/.env"
  [ -f "$env" ] || die "$n n'est pas activé"
  load_meta "$n"
  echo "${C_BOLD}$n${C_RESET}  $(svc_url "$n")"
  local k; for k in $M_SECRETS; do printf '  %-28s %s\n' "$k" "$(env_get "$env" "$k")"; done
  for k in $M_VARS; do k="${k%%=*}"; case "$k" in *USER*|*EMAIL*|*LOGIN*) printf '  %-28s %s\n' "$k" "$(env_get "$env" "$k")" ;; esac; done
  [ -z "$M_SECRETS" ] && echo "  (aucun secret généré : le compte se crée au premier accès à l'interface)"
  return 0
}

# ---- Profils ----
profile_names() { find "$HL_REPO/profiles" -name '*.list' -printf '%f\n' | sed 's/\.list$//' | sort; }

cmd_profile() {
  if [ $# -eq 0 ]; then
    local p; for p in $(profile_names); do
      printf "  ${C_BOLD}%-13s${C_RESET} %s\n                %s\n" "$p" "$(sed -n '1s/^# *//p' "$HL_REPO/profiles/$p.list")" \
        "$(grep -v '^#' "$HL_REPO/profiles/$p.list" | tr '\n' ' ')"
    done
    echo; echo "Active un profil : homelab profile <nom>"; return
  fi
  load_config
  local file="$HL_REPO/profiles/$1.list"; [ -f "$file" ] || die "Profil inconnu : $1"
  local svcs; svcs="$(grep -vE '^\s*(#|$)' "$file" | tr '\n' ' ')"
  info "Profil $1 : $svcs"
  confirm "Activer ces services ?" y || return 0
  # shellcheck disable=SC2086
  cmd_enable $svcs
  conf_set HL_PROFILE "$1"
}
