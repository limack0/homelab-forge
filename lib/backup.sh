# shellcheck shell=bash
# Sauvegardes : dump PostgreSQL à chaud + archive du dossier du service, rétention, copie distante.

cmd_backup() {
  local names=() sched="" list=0 rmcron=0
  while [ $# -gt 0 ]; do
    case "$1" in
      --install-cron) sched="${2:-0 3 * * *}"; shift ;;
      --remove-cron) rmcron=1 ;;
      --list) list=1 ;;
      -*) die "backup : option inconnue $1" ;;
      *) names+=("$1") ;;
    esac
    shift
  done
  local bdir="${BACKUP_DIR:-$HL_ROOT/backups}"
  if [ -n "$sched" ]; then install_cron backup "$sched" "$(hl_bin) --root $HL_ROOT --yes backup >> $bdir/backup.log 2>&1"; return; fi
  if [ "$rmcron" = 1 ]; then remove_cron backup; ok "Sauvegarde planifiée retirée"; return; fi
  if [ "$list" = 1 ]; then
    [ -d "$bdir" ] || { info "Aucune sauvegarde."; return; }
    find "$bdir" -name '*.tar.gz' -printf '%TY-%Tm-%Td %TH:%TM  %10s  %p\n' | sort -r | head -50; return
  fi
  run mkdir -p "$bdir/_config"
  is_dry || cp "$(conf_file)" "$bdir/_config/homelab.conf.$(date +%Y%m%d)"
  local n failed=() done_=()
  for n in $(targets_or_enabled "${names[@]}"); do
    if backup_one "$n" "$bdir"; then done_+=("$n"); else failed+=("$n"); fi
  done
  if [ -n "${BACKUP_REMOTE:-}" ]; then
    info "Copie vers $BACKUP_REMOTE"
    run rsync -a --delete "$bdir/" "$BACKUP_REMOTE/" || failed+=("rsync:$BACKUP_REMOTE")
  fi
  if [ ${#failed[@]} -gt 0 ]; then
    notify "❌ Sauvegarde ${HL_HOSTNAME:-}: échec pour ${failed[*]} (ok: ${done_[*]:-aucun})"
    die "Échecs : ${failed[*]}"
  fi
  ok "Sauvegarde terminée : ${done_[*]:-rien à sauvegarder}"
  [ "${NOTIFY_ON_BACKUP_SUCCESS:-0}" = 1 ] && notify "✅ Sauvegarde ${HL_HOSTNAME:-} : ${done_[*]}"
  return 0
}

backup_one() {
  local n="$1" bdir="$2" dir ts out
  dir="$(svc_dir "$n")"; [ -d "$dir" ] || { warn "$n n'est pas installé"; return 1; }
  load_meta "$n"
  ts="$(date +%Y%m%d-%H%M%S)"; out="$bdir/$n/$n-$ts.tar.gz"
  info "Sauvegarde de $n"
  run mkdir -p "$bdir/$n"
  if [ -n "$M_BACKUP_PG" ]; then
    local c u d; IFS=: read -r c u d <<<"$M_BACKUP_PG"
    d="${d:-$u}"
    if $DOCKER ps --format '{{.Names}}' | grep -qx "$c"; then
      run_sh "$DOCKER exec $c pg_dump -U $u --clean --if-exists $d | gzip > '$dir/db-dump.sql.gz'" || { err "pg_dump $n a échoué"; return 1; }
    else warn "$c ne tourne pas : pas de dump SQL (seuls les fichiers seront archivés)"; fi
  fi
  local stopped=0
  if [ "${BACKUP_STOP_CONTAINERS:-0}" = 1 ]; then dc "$n" stop >/dev/null && stopped=1; fi
  local excl=(--exclude="$n/.backup-tmp")
  local e; for e in $M_BACKUP_EXCLUDE; do excl+=(--exclude="$n/$e"); done
  # Archive en tant qu'utilisateur ; si des fichiers appartiennent à root (données de conteneurs), réessaie via sudo.
  local rc=0
  run tar -czf "$out" "${excl[@]}" -C "$HL_ROOT/services" "$n" 2>"$bdir/$n/.tar.err" || rc=$?
  if [ "$rc" -ge 2 ]; then
    warn "Fichiers non lisibles par $(id -un) (créés par un conteneur) : nouvelle tentative avec les droits root"
    local q=""; local x; for x in "${excl[@]}"; do q+=" $(printf '%q' "$x")"; done
    rc=0; try_root_sh "tar -czf '$out'$q -C '$HL_ROOT/services' '$n' 2>'$bdir/$n/.tar.err'; r=\$?; chown $(id -u):$(id -g) '$out'; [ \$r -le 1 ]" || rc=2
  fi
  [ "$stopped" = 1 ] && dc "$n" start >/dev/null
  # GNU tar : code 1 = fichiers modifiés pendant la lecture (archive valide)
  if [ "$rc" -gt 1 ] || { ! is_dry && [ ! -s "$out" ]; }; then
    err "tar a échoué pour $n (code $rc) : $(tail -n2 "$bdir/$n/.tar.err" 2>/dev/null)"; rm -f "$out"; return 1
  fi
  rm -f "$bdir/$n/.tar.err"
  run find "$bdir/$n" -name "$n-*.tar.gz" -mtime "+${BACKUP_RETENTION_DAYS:-7}" -delete
  is_dry || ok "$n → $out ($(du -h "$out" | cut -f1))"
}

cmd_restore() {
  local n="${1:?Usage : homelab restore <service> <archive.tar.gz>}" archive="${2:?archive manquante (homelab backup --list)}"
  [ -f "$archive" ] || die "Archive introuvable : $archive"
  load_meta "$n"
  local dir; dir="$(svc_dir "$n")"
  warn "Restauration de $n depuis $archive : l'état actuel sera déplacé dans $HL_ROOT/.trash/"
  confirm "Continuer ?" n || return 0
  [ -d "$dir" ] && { dc "$n" down || true; mkdir -p "$HL_ROOT/.trash"; try_root_sh "mv '$dir' '$HL_ROOT/.trash/$n.before-restore-$(date +%Y%m%d-%H%M%S)'" || die "Impossible de déplacer $dir"; }
  try_root_sh "tar -xzf '$archive' -C '$HL_ROOT/services'" || die "Extraction impossible : $archive"
  ensure_network
  dc "$n" up -d
  if [ -n "$M_BACKUP_PG" ] && [ -f "$dir/db-dump.sql.gz" ]; then
    local c u d; IFS=: read -r c u d <<<"$M_BACKUP_PG"; d="${d:-$u}"
    info "Attente de PostgreSQL ($c)…"
    for _ in $(seq 1 60); do $DOCKER exec "$c" pg_isready -U "$u" >/dev/null 2>&1 && break; sleep 2; done
    run_sh "gunzip -c '$dir/db-dump.sql.gz' | $DOCKER exec -i $c psql -q -U $u $d >/dev/null"
    dc "$n" restart
  fi
  ok "$n restauré"
}
