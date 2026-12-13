# shellcheck shell=bash
# Configuration : assistant `init`, chargement et édition de homelab.conf.

conf_file() { echo "$HL_ROOT/homelab.conf"; }

load_config_soft() {
  local f; f="$(conf_file)"
  # shellcheck disable=SC1090
  [ -f "$f" ] && source "$f"
  HL_NETWORK="${HL_NETWORK:-homelab}"
  init_docker_cmd
  return 0
}

load_config() {
  [ -f "$(conf_file)" ] || die "Aucune configuration dans $HL_ROOT. Lance d'abord : homelab init  (ou --root DIR)"
  load_config_soft
  : "${HL_BIND_IP:?HL_BIND_IP manquant dans homelab.conf}"
}

# Écrit/remplace KEY=valeur dans homelab.conf (valeur échappée pour bash).
conf_set() {
  local key="$1" val="$2" f tmp; f="$(conf_file)"
  [[ $key =~ ^[A-Z_][A-Z0-9_]*$ ]] || die "Clé invalide : $key"
  if is_dry; then echo "[dry-run] $f : $key=$val"; return; fi
  tmp="$(mktemp)"
  if [ -f "$f" ] && grep -q "^$key=" "$f"; then
    grep -v "^$key=" "$f" >"$tmp" || true
  elif [ -f "$f" ]; then cat "$f" >"$tmp"; fi
  printf '%s=%q\n' "$key" "$val" >>"$tmp"
  install -m 600 "$tmp" "$f"; rm -f "$tmp"
}

ensure_root_dir() {
  if [ -d "$HL_ROOT" ] && [ -w "$HL_ROOT" ]; then is_dry || mkdir -p "$HL_ROOT"/{services,backups,nodes}; return; fi
  if is_dry; then echo "[dry-run] mkdir -p $HL_ROOT"; return; fi
  mkdir -p "$HL_ROOT" 2>/dev/null || { as_root mkdir -p "$HL_ROOT"; as_root chown "$(id -u):$(id -g)" "$HL_ROOT"; }
  [ -w "$HL_ROOT" ] || { as_root chown "$(id -u):$(id -g)" "$HL_ROOT"; }
  mkdir -p "$HL_ROOT"/{services,backups,nodes}

}

resolve_bind_ip() {
  case "$1" in
    tailscale) local t; t="$(tailscale_ip)"; echo "${t:-TAILSCALE_PENDING}" ;;
    lan) lan_ip ;;
    local) echo 127.0.0.1 ;;
    all) echo 0.0.0.0 ;;
    *) echo "$1" ;;  # IP explicite
  esac
}

cmd_init() {
  local profile="" bind="" tz="" domain="" hostname_="" swap="" ssh_port="" force=0
  local hardening="" tailscale="" ts_key="" tg_token="" tg_chat="" ntfy="" discord="" email=""
  local unattended=1 nosleep=1 ts_ssh=0 retention=7 bremote=""
  while [ $# -gt 0 ]; do
    case "$1" in
      --non-interactive|--defaults) HL_YES=1 ;;
      --profile) profile="$2"; shift ;;
      --bind) bind="$2"; shift ;;
      --tz|--timezone) tz="$2"; shift ;;
      --domain) domain="$2"; shift ;;
      --hostname) hostname_="$2"; shift ;;
      --swap) swap="$2"; shift ;;
      --ssh-port) ssh_port="$2"; shift ;;
      --no-hardening) hardening=0 ;;
      --no-tailscale) tailscale=0 ;;
      --tailscale-authkey) ts_key="$2"; shift ;;
      --telegram-token) tg_token="$2"; shift ;;
      --telegram-chat) tg_chat="$2"; shift ;;
      --ntfy) ntfy="$2"; shift ;;
      --discord) discord="$2"; shift ;;
      --acme-email) email="$2"; shift ;;
      --no-unattended) unattended=0 ;;
      --keep-sleep) nosleep=0 ;;
      --tailscale-ssh) ts_ssh=1 ;;
      --backup-retention) retention="$2"; shift ;;
      --backup-remote) bremote="$2"; shift ;;
      --force) force=1 ;;
      *) die "init : option inconnue $1" ;;
    esac
    shift
  done

  if [ -f "$(conf_file)" ] && [ "$force" != 1 ]; then
    warn "Une configuration existe déjà : $(conf_file)"
    confirm "La remplacer ?" n || { info "Rien n'a été modifié."; return 0; }
  fi

  step "Configuration du homelab"
  local def_tz; def_tz="$(cat /etc/timezone 2>/dev/null || timedatectl show -p Timezone --value 2>/dev/null || echo UTC)"
  [ -n "$hostname_" ] || ask hostname_ "Nom de la machine" "$(hostname)"
  [ -n "$tz" ] || ask tz "Fuseau horaire" "$def_tz"
  [ -n "$bind" ] || {
    echo "  Où exposer les interfaces d'administration ?"
    echo "    tailscale : uniquement sur ton réseau privé Tailscale (recommandé)"
    echo "    lan       : sur le réseau local     local : 127.0.0.1 seulement     all : partout (déconseillé)"
    ask_choice bind "Liaison" tailscale tailscale lan local all
  }
  [ -n "$domain" ] || ask domain "Domaine public (pour Cloudflare Tunnel, vide = aucun)" ""
  [ -n "$profile" ] || {
    echo "  Profils : $(profile_names | tr '\n' ' ')"
    ask profile "Profil de services à installer" "minimal"
  }
  [ -n "$swap" ] || ask swap "Taille du swap à garantir (ex. 4G, 0 = ne pas toucher)" "4G"
  [ -n "$ssh_port" ] || ssh_port=22
  [ -n "$hardening" ] || { if confirm "Activer le durcissement (pare-feu ufw, fail2ban, SSH par clé) ?" y; then hardening=1; else hardening=0; fi; }
  [ -n "$tailscale" ] || { if [ "$bind" = tailscale ]; then tailscale=1; elif confirm "Installer Tailscale (VPN mesh) ?" y; then tailscale=1; else tailscale=0; fi; }
  if [ -z "$tg_token" ] && [ -z "$ntfy" ] && [ -z "$discord" ] && [ "$HL_YES" != 1 ] && confirm "Configurer les notifications Telegram ?" n; then
    ask tg_token "  Token du bot (@BotFather)" ""
    ask tg_chat "  chat_id" ""
  fi

  ensure_root_dir
  local f; f="$(conf_file)"
  if ! is_dry; then
    cat >"$f" <<CONF
# homelab.conf — généré par homelab-forge $HL_VERSION le $(date -Iseconds)
# Modifie avec : homelab config set CLE=valeur   (ou édite ce fichier)
CONF
    chmod 600 "$f"
  fi
  conf_set HL_HOSTNAME "$hostname_"
  conf_set TZ "$tz"
  conf_set PUID "$(id -u)"
  conf_set PGID "$(id -g)"
  conf_set HL_BIND "$bind"
  conf_set HL_BIND_IP "$(resolve_bind_ip "$bind")"
  conf_set HL_DOMAIN "$domain"
  conf_set HL_PROFILE "$profile"
  conf_set HL_NETWORK homelab
  conf_set ACME_EMAIL "$email"
  # Bootstrap
  conf_set BOOT_UPDATE 1
  conf_set BOOT_PACKAGES "curl wget git htop btop ncdu jq unzip rsync ca-certificates gnupg lsb-release openssl cron"
  conf_set BOOT_EXTRA_PACKAGES ""
  conf_set BOOT_HARDENING "$hardening"
  conf_set BOOT_SSH_HARDENING "$hardening"
  conf_set SSH_PORT "$ssh_port"
  conf_set BOOT_UNATTENDED "$unattended"
  conf_set BOOT_SWAP_SIZE "$swap"
  conf_set BOOT_DISABLE_SLEEP "$nosleep"
  conf_set BOOT_DOCKER 1
  conf_set BOOT_TAILSCALE "$tailscale"
  conf_set TAILSCALE_AUTHKEY "$ts_key"
  conf_set TAILSCALE_SSH "$ts_ssh"
  # Notifications
  conf_set NOTIFY_TELEGRAM_TOKEN "$tg_token"
  conf_set NOTIFY_TELEGRAM_CHAT_ID "$tg_chat"
  conf_set NOTIFY_NTFY_URL "$ntfy"
  conf_set NOTIFY_DISCORD_WEBHOOK "$discord"
  # Sauvegardes
  conf_set BACKUP_DIR "$HL_ROOT/backups"
  conf_set BACKUP_RETENTION_DAYS "$retention"
  conf_set BACKUP_REMOTE "$bremote"
  conf_set BACKUP_STOP_CONTAINERS 0
  # Cloudflare
  conf_set CF_TUNNEL_NAME "homelab-$hostname_"
  ok "Configuration écrite dans $f"
  [ "$bind" = tailscale ] && [ "$(resolve_bind_ip tailscale)" = TAILSCALE_PENDING ] && \
    warn "Tailscale n'est pas encore connecté : l'IP sera détectée après 'homelab bootstrap'."
  echo
  info "Étape suivante : ${C_BOLD}homelab bootstrap${C_RESET} puis ${C_BOLD}homelab profile $profile${C_RESET}"
}

cmd_setup() {
  cmd_init "$@"
  is_dry && [ ! -f "$(conf_file)" ] && { info "[dry-run] la suite nécessite une configuration réelle."; return; }
  load_config
  cmd_bootstrap
  load_config
  [ -n "${HL_PROFILE:-}" ] && cmd_profile "$HL_PROFILE"
  step "Terminé"
  cmd_status || true
}

cmd_config() {
  local sub="${1:-show}"; shift || true
  case "$sub" in
    show) load_config; sed -E 's/^((NOTIFY_TELEGRAM_TOKEN|TAILSCALE_AUTHKEY|NOTIFY_DISCORD_WEBHOOK)=).+/\1***masqué***/' "$(conf_file)" ;;
    path) echo "$(conf_file)" ;;
    edit) load_config; "${EDITOR:-nano}" "$(conf_file)" ;;
    get) load_config; local k="${1:?clé}"; echo "${!k:-}" ;;
    set)
      load_config
      [ $# -gt 0 ] || die "Usage : homelab config set CLE=valeur"
      for kv in "$@"; do
        [[ $kv == *=* ]] || die "Format attendu CLE=valeur : $kv"
        conf_set "${kv%%=*}" "${kv#*=}"; ok "${kv%%=*} mis à jour"
      done
      if printf '%s\n' "$@" | grep -q '^HL_BIND='; then
        load_config; conf_set HL_BIND_IP "$(resolve_bind_ip "$HL_BIND")"
        warn "Liaison modifiée : relance 'homelab enable <svc>' (ou 'homelab up') pour appliquer."
      fi ;;
    *) die "Usage : homelab config [show|path|edit|get K|set K=V]" ;;
  esac
}
