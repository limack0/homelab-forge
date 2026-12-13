# shellcheck shell=bash
# Diagnostic de santé du homelab, avec rapport optionnel par notification.

cmd_doctor() {
  local do_notify=0 sched="" only_problems=0
  while [ $# -gt 0 ]; do
    case "$1" in
      --notify) do_notify=1 ;;
      --quiet) only_problems=1 ;;
      --install-cron) sched="${2:-0 8 * * *}"; shift ;;
      --remove-cron) remove_cron doctor; ok "Rapport planifié retiré"; return ;;
      *) die "doctor : option inconnue $1" ;;
    esac
    shift
  done
  if [ -n "$sched" ]; then install_cron doctor "$sched" "$(hl_bin) --root $HL_ROOT doctor --notify >/dev/null 2>&1"; return; fi

  local report=() crit=0 warns=0
  _ok()   { report+=("✅ $*"); }
  _warn() { report+=("⚠️ $*"); warns=$((warns + 1)); }
  _crit() { report+=("❌ $*"); crit=$((crit + 1)); }

  # Docker
  if docker_ok || $DOCKER info >/dev/null 2>&1; then _ok "Docker $($DOCKER version --format '{{.Server.Version}}' 2>/dev/null)"
  else _crit "Docker indisponible"; fi

  # Disques
  local line pct mnt
  while read -r line; do
    pct="${line%% *}"; pct="${pct%\%}"; mnt="${line#* }"
    if [ "$pct" -ge 95 ]; then _crit "Disque $mnt plein à $pct%"
    elif [ "$pct" -ge 85 ]; then _warn "Disque $mnt à $pct%"
    else _ok "Disque $mnt : $pct%"; fi
  done < <(df -P -x tmpfs -x devtmpfs -x squashfs -x overlay -x efivarfs 2>/dev/null | awk 'NR>1 && $2>1048576 {print $5" "$6}' | sort -u -k2,2)

  # Mémoire / charge
  local avail total
  read -r total avail < <(free -m | awk '/^Mem:/{print $2" "$7}')
  if [ "$((avail * 100 / total))" -lt 10 ]; then _warn "Mémoire disponible faible : ${avail} Mo / ${total} Mo"
  else _ok "Mémoire disponible : ${avail} Mo / ${total} Mo"; fi
  local load cpus; load="$(cut -d' ' -f1 /proc/loadavg)"; cpus="$(nproc)"
  if awk -v l="$load" -v c="$cpus" 'BEGIN{exit !(l > c*2)}'; then _warn "Charge élevée : $load ($cpus CPU)"; else _ok "Charge : $load ($cpus CPU)"; fi

  # Conteneurs du homelab
  if $DOCKER info >/dev/null 2>&1; then
    local bad; bad="$($DOCKER ps -a --format '{{.Names}}|{{.State}}|{{.Status}}|{{.Label "com.docker.compose.project"}}' \
      | awk -F'|' '$4 ~ /^hl-/ && !($2 == "running" && $3 !~ /unhealthy/) && $3 !~ /^Exited \(0\)/ {print $1" ("$3")"}' || true)"
    local n_en; n_en="$(enabled_names | wc -l)"
    if [ -n "$bad" ]; then while read -r line; do _crit "Conteneur en échec : $line"; done <<<"$bad"
    else _ok "$n_en service(s) activé(s), tous les conteneurs tournent"; fi
    local n; for n in $(enabled_names); do
      [ "$($DOCKER ps -a -q --filter "label=com.docker.compose.project=hl-$n" | wc -l)" -eq 0 ] && _crit "Service $n activé mais arrêté"
    done
  fi

  # Réseau / sécurité
  if [ "${BOOT_TAILSCALE:-0}" = 1 ]; then
    if [ -n "$(tailscale_ip)" ]; then _ok "Tailscale : $(tailscale_ip)"; else _crit "Tailscale déconnecté"; fi
    [ "${HL_BIND:-}" = tailscale ] && [ -n "$(tailscale_ip)" ] && [ "$(tailscale_ip)" != "${HL_BIND_IP:-}" ] && \
      _crit "L'IP Tailscale a changé ($(tailscale_ip) ≠ $HL_BIND_IP) : homelab config set HL_BIND=tailscale && homelab enable \$(homelab list --enabled …)"
  fi
  if [ "${BOOT_HARDENING:-0}" = 1 ]; then
    if ${SUDO:+sudo -n} ufw status 2>/dev/null | grep -q 'Status: active'; then _ok "Pare-feu actif"
    elif [ -n "$SUDO" ] && ! sudo -n true 2>/dev/null; then :
    else _warn "Pare-feu ufw inactif"; fi
    systemctl is-active --quiet fail2ban 2>/dev/null && _ok "fail2ban actif" || _warn "fail2ban inactif"
  fi
  if [ "${BOOT_DISABLE_SLEEP:-0}" = 1 ]; then
    [ "$(systemctl is-enabled sleep.target 2>/dev/null)" = masked ] && _ok "Mise en veille bloquée" || _warn "La machine peut se mettre en veille"
  fi
  [ -f /var/run/reboot-required ] && _warn "Redémarrage requis (mises à jour noyau)"

  # Sauvegardes
  if crontab -l 2>/dev/null | grep -q '# homelab:backup$'; then
    local bdir="${BACKUP_DIR:-$HL_ROOT/backups}" n last age
    for n in $(enabled_names); do
      last="$(find "$bdir/$n" -name '*.tar.gz' -printf '%T@\n' 2>/dev/null | sort -n | tail -1)"
      if [ -z "$last" ]; then _warn "Aucune sauvegarde pour $n"; continue; fi
      age=$(( ($(date +%s) - ${last%.*}) / 3600 ))
      [ "$age" -gt 48 ] && _warn "Dernière sauvegarde de $n il y a ${age} h"
    done
  else
    [ -n "$(enabled_names)" ] && _warn "Aucune sauvegarde planifiée (homelab backup --install-cron)"
  fi

  local header; header="🩺 ${HL_HOSTNAME:-$(hostname)} — $(date '+%F %H:%M') — "
  if [ "$crit" -gt 0 ]; then header+="$crit problème(s) critique(s)"; elif [ "$warns" -gt 0 ]; then header+="$warns avertissement(s)"; else header+="tout va bien"; fi
  local out="$header" r
  for r in "${report[@]}"; do
    [ "$only_problems" = 1 ] && [[ $r == ✅* ]] && continue
    out+=$'\n'"$r"
  done
  echo "$out"
  [ "$do_notify" = 1 ] && notify "$out"
  [ "$crit" -eq 0 ]
}
