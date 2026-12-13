# shellcheck shell=bash
# Assistant interactif plein écran (`homelab wizard`) : whiptail ou dialog si disponibles,
# sinon questions en mode texte. Il ne fait qu'assembler des appels aux commandes existantes
# (init, bootstrap, enable, backup/doctor --install-cron) et affiche les commandes équivalentes,
# pour que tout ce qui est fait à la souris soit reproductible en ligne de commande.

WZ_UI=text
WZ_TITLE="homelab-forge"
WZ_STEP=0
WZ_STEPS=14
WZ_H=24; WZ_W=80; WZ_LIST=12

wz_pick_ui() {
  local want="${HL_UI:-auto}"
  case "$want" in
    text) WZ_UI=text ;;
    whiptail|dialog) has "$want" || die "$want n'est pas installé (HL_UI=$want)"; WZ_UI="$want" ;;
    auto)
      WZ_UI=text
      if [ -t 0 ] && [ -t 1 ] && [ "$HL_YES" != 1 ] && [ "${TERM:-dumb}" != dumb ]; then
        if has whiptail; then WZ_UI=whiptail; elif has dialog; then WZ_UI=dialog; fi
      fi ;;
    *) die "HL_UI doit valoir auto, whiptail, dialog ou text" ;;
  esac
}

# Boutons en français (options différentes selon l'outil).
wz_btn() {
  if [ "$WZ_UI" = dialog ]; then printf '%s\n' --ok-label OK --cancel-label Annuler --yes-label Oui --no-label Non
  else printf '%s\n' --ok-button OK --cancel-button Annuler --yes-button Oui --no-button Non; fi
}

wz_size() { # hauteur / largeur adaptées au terminal
  local l c; read -r l c < <(stty size 2>/dev/null || echo "24 80")
  WZ_H=$(( l > 30 ? 26 : l - 3 )); WZ_W=$(( c > 90 ? 84 : c - 4 )); WZ_LIST=$(( WZ_H - 9 ))
  [ "$WZ_LIST" -lt 4 ] && WZ_LIST=4
  return 0
}

wz_next() { WZ_STEP=$((WZ_STEP + 1)); }
wz_back() { echo "$WZ_TITLE $HL_VERSION — étape $WZ_STEP/$WZ_STEPS"; }

# Lance whiptail/dialog ; la réponse passe par stderr (échange de descripteurs).
wz_box() {
  local out rc
  local btn=(); mapfile -t btn < <(wz_btn)
  out="$("$WZ_UI" "${btn[@]}" --backtitle "$(wz_back)" --title "$WZ_TITLE" "$@" 3>&1 1>&2 2>&3)" && rc=0 || rc=$?
  printf '%s' "$out"; return "$rc"
}
wz_cancel() { [ "$WZ_UI" != text ] && clear; info "Assistant annulé : rien n'a été modifié."; exit 0; }

# Lecture texte : lit stdin même hors TTY (tests), défaut sur ligne vide ou fin de flux.
wz_read() { # noms préfixés __r_ : la variable cible de l'appelant s'appelle souvent « ans »
  local __r_var="$1" __r_prompt="$2" __r_def="$3" __r_in=""
  if [ "$HL_YES" = 1 ]; then printf -v "$__r_var" '%s' "$__r_def"; return; fi
  printf '%s%s%s %s' "$C_BOLD" "$__r_prompt" "$C_RESET" "${__r_def:+[$__r_def] }" >&2
  IFS= read -r __r_in || true
  [ -t 0 ] || echo >&2
  printf -v "$__r_var" '%s' "${__r_in:-$__r_def}"
}

wz_head() { printf '\n%s[%s/%s]%s %s\n' "$C_DIM" "$WZ_STEP" "$WZ_STEPS" "$C_RESET" "${1:-}" >&2; }

# wz_input VAR "question" défaut [secret]
wz_input() {
  local __v="$1" q="$2" def="$3" secret="${4:-0}" ans
  wz_next
  if [ "$WZ_UI" = text ]; then
    wz_head; wz_read ans "$q" "$def"
  else
    local kind=--inputbox; [ "$secret" = 1 ] && kind=--passwordbox
    ans="$(wz_box "$kind" "$q" 10 "$WZ_W" "$def")" || wz_cancel
  fi
  printf -v "$__v" '%s' "$ans"
}

# wz_yesno "question" y|n  → code retour
wz_yesno() {
  local q="$1" def="${2:-y}" ans
  if [ "$WZ_UI" = text ]; then
    while :; do
      wz_read ans "$q (o/n)" "$([ "$def" = y ] && echo o || echo n)"
      case "$ans" in [oOyY]*) return 0 ;; [nN]*) return 1 ;; esac
      warn "Réponds o ou n"
    done
  fi
  local extra=(); [ "$def" = n ] && extra=(--defaultno)
  mapfile -t -O "${#extra[@]}" extra < <(wz_btn)
  "$WZ_UI" --backtitle "$(wz_back)" --title "$WZ_TITLE" "${extra[@]}" --yesno "$q" 12 "$WZ_W"
}

# wz_radio VAR "question" défaut tag "desc" tag "desc" ...
wz_radio() {
  local __v="$1" q="$2" def="$3"; shift 3
  local tags=() descs=() ans i
  while [ $# -gt 0 ]; do tags+=("$1"); descs+=("$2"); shift 2; done
  wz_next
  if [ "$WZ_UI" = text ]; then
    wz_head "$q"
    for i in "${!tags[@]}"; do printf '  %2d) %-14s %s\n' $((i + 1)) "${tags[$i]}" "${descs[$i]}" >&2; done
    while :; do
      wz_read ans "Choix (numéro ou nom)" "$def"
      if [[ $ans =~ ^[0-9]+$ ]] && [ "$ans" -ge 1 ] && [ "$ans" -le ${#tags[@]} ]; then ans="${tags[$((ans - 1))]}"; fi
      for i in "${tags[@]}"; do [ "$i" = "$ans" ] && { printf -v "$__v" '%s' "$ans"; return; }; done
      warn "Choix invalide : $ans"
      [ "$HL_YES" = 1 ] && die "Valeur par défaut invalide : $ans"
    done
  fi
  local args=() st
  for i in "${!tags[@]}"; do st=OFF; [ "${tags[$i]}" = "$def" ] && st=ON; args+=("${tags[$i]}" "${descs[$i]}" "$st"); done
  wz_size
  ans="$(wz_box --radiolist "$q" "$WZ_H" "$WZ_W" "$WZ_LIST" "${args[@]}")" || wz_cancel
  printf -v "$__v" '%s' "${ans:-$def}"
}

# wz_check VAR "question" tag "desc" on|off ...   → VAR = tags cochés, séparés par des espaces
wz_check() {
  local __v="$1" q="$2"; shift 2
  local tags=() descs=() states=() ans i
  while [ $# -gt 0 ]; do tags+=("$1"); descs+=("$2"); states+=("$3"); shift 3; done
  wz_next
  if [ "$WZ_UI" != text ]; then
    local args=()
    for i in "${!tags[@]}"; do args+=("${tags[$i]}" "${descs[$i]}" "$([ "${states[$i]}" = on ] && echo ON || echo OFF)"); done
    wz_size
    ans="$(wz_box --separate-output --checklist "$q" "$WZ_H" "$WZ_W" "$WZ_LIST" "${args[@]}")" || wz_cancel
    printf -v "$__v" '%s' "$(printf '%s' "$ans" | tr '\n' ' ' | sed 's/ *$//')"
    return
  fi
  wz_head "$q"
  local sel=() box
  for i in "${!tags[@]}"; do
    box="[ ]"; [ "${states[$i]}" = on ] && { box="[x]"; sel+=("${tags[$i]}"); }
    printf '  %2d) %s %-16s %s\n' $((i + 1)) "$box" "${tags[$i]}" "${descs[$i]}" >&2
  done
  echo "  Entrée = garder [x] · liste de numéros/noms = remplacer · +nom/-nom = ajouter/retirer · 'aucun' = vider" >&2
  wz_read ans "Sélection" ""
  local -a toks=(); read -r -a toks <<<"$ans"
  if [ ${#toks[@]} -gt 0 ]; then
    local t name op edit=0 s keep
    for t in "${toks[@]}"; do case "$t" in +*|-*) edit=1 ;; esac; done
    [ "$edit" = 0 ] && sel=()
    for t in "${toks[@]}"; do
      if [ "$t" = aucun ] || [ "$t" = none ]; then sel=(); continue; fi
      op=+; case "$t" in +*) t="${t#+}" ;; -*) op=-; t="${t#-}" ;; esac
      name=""
      if [[ $t =~ ^[0-9]+$ ]] && [ "$t" -ge 1 ] && [ "$t" -le ${#tags[@]} ]; then name="${tags[$((t - 1))]}"
      else for i in "${tags[@]}"; do [ "$i" = "$t" ] && name="$t"; done; fi
      [ -n "$name" ] || { warn "Ignoré (inconnu) : $t"; continue; }
      if [ "$op" = + ]; then sel+=("$name")
      else keep=(); for s in "${sel[@]}"; do [ "$s" = "$name" ] || keep+=("$s"); done; sel=("${keep[@]}"); fi
    done
  fi
  # dédoublonne en gardant l'ordre de la liste
  local out=() s
  for i in "${tags[@]}"; do for s in "${sel[@]}"; do [ "$s" = "$i" ] && { out+=("$i"); break; }; done; done
  printf -v "$__v" '%s' "${out[*]}"
}

wz_msg() {
  if [ "$WZ_UI" = text ]; then printf '\n%s\n' "$1" >&2; return; fi
  wz_size
  local btn=(); mapfile -t btn < <(wz_btn)
  "$WZ_UI" "${btn[@]}" --backtitle "$WZ_TITLE $HL_VERSION" --title "$WZ_TITLE" --msgbox "$1" 16 "$WZ_W"
}

# Affiche le récapitulatif et demande confirmation.
wz_confirm_plan() {
  local text="$1"
  if [ "$WZ_UI" = text ]; then
    printf '\n%s── Récapitulatif%s\n%s\n\n' "$C_CYAN$C_BOLD" "$C_RESET" "$text" >&2
    is_dry && return 0
    wz_yesno "Lancer ?" y; return
  fi
  wz_size
  local btn=(); mapfile -t btn < <(wz_btn)
  "$WZ_UI" "${btn[@]}" --backtitle "$WZ_TITLE $HL_VERSION — récapitulatif" --title "Lancer ?" --scrolltext --yesno "$text" "$WZ_H" "$WZ_W"
}

# Valeur existante de homelab.conf (pour reprendre une configuration) sinon défaut.
wz_conf() { local k="$1" d="$2"; if [ -n "${!k:-}" ]; then echo "${!k}"; else echo "$d"; fi; }
wz_onoff() { [ "$(wz_conf "$1" "$2")" = 1 ] && echo on || echo off; }

# Joint des mots en une ligne shell correctement échappée.
wz_cmdline() { local line="" a; for a in "$@"; do line+="$(printf '%q' "$a") "; done; echo "${line% }"; }
wz_mask() { sed -E 's/(--(tailscale-authkey|telegram-token|discord|ntfy) )[^ ]+/\1***/g'; }

cmd_wizard() {
  while [ $# -gt 0 ]; do
    case "$1" in
      --text) HL_UI=text ;;
      --ui) HL_UI="$2"; shift ;;
      *) die "wizard : option inconnue $1 (--text, --ui whiptail|dialog|text)" ;;
    esac
    shift
  done
  wz_pick_ui
  wz_size
  load_config_soft   # une configuration existante sert de valeurs par défaut

  wz_msg "Bienvenue dans homelab-forge $HL_VERSION.

Cet assistant prépare ta machine et installe tes services en une douzaine de questions.
Rien n'est exécuté avant le récapitulatif final, qui affiche aussi les commandes équivalentes pour refaire la même installation sans assistant.

Dossier du homelab : $HL_ROOT"

  # Identité
  local hostname_ tz def_tz
  wz_input hostname_ "Nom de la machine" "$(wz_conf HL_HOSTNAME "$(hostname)")"
  def_tz="$(cat /etc/timezone 2>/dev/null || timedatectl show -p Timezone --value 2>/dev/null || echo UTC)"
  wz_input tz "Fuseau horaire (ex. Europe/Paris, Africa/Abidjan)" "$(wz_conf TZ "$def_tz")"

  # Liaison réseau
  local bind; wz_radio bind "Où rendre accessibles les interfaces d'administration ?" "$(wz_conf HL_BIND tailscale)" \
    tailscale "Réseau privé Tailscale uniquement (recommandé)" \
    lan "Réseau local (LAN)" \
    local "Cette machine seulement (127.0.0.1)" \
    all "Partout, 0.0.0.0 (déconseillé)"

  # Préparation de la machine
  local opts hardening=0 tailscale=0 unattended=0 nosleep=0 ts_ssh=0 swap
  wz_check opts "Préparation de la machine (Docker est toujours installé)" \
    hardening "Pare-feu ufw + fail2ban + SSH par clé uniquement" "$(wz_onoff BOOT_HARDENING 1)" \
    tailscale "VPN mesh Tailscale" "$(wz_onoff BOOT_TAILSCALE 1)" \
    tailscale-ssh "SSH via Tailscale (tailscale up --ssh)" "$(wz_onoff TAILSCALE_SSH 0)" \
    unattended "Mises à jour de sécurité automatiques" "$(wz_onoff BOOT_UNATTENDED 1)" \
    nosleep "Empêcher la mise en veille (portable, mini-PC)" "$(wz_onoff BOOT_DISABLE_SLEEP 1)"
  [[ " $opts " == *" hardening "* ]] && hardening=1
  [[ " $opts " == *" tailscale "* ]] && tailscale=1
  [[ " $opts " == *" tailscale-ssh "* ]] && { ts_ssh=1; tailscale=1; }
  [[ " $opts " == *" unattended "* ]] && unattended=1
  [[ " $opts " == *" nosleep "* ]] && nosleep=1
  if [ "$bind" = tailscale ] && [ "$tailscale" = 0 ]; then
    warn "Liaison « tailscale » choisie : Tailscale est activé d'office."; tailscale=1
  fi
  wz_input swap "Swap minimum à garantir (ex. 4G ; 0 = ne pas toucher)" "$(wz_conf BOOT_SWAP_SIZE 4G)"
  local ts_key=""
  if [ "$tailscale" = 1 ] && ! { has tailscale && tailscale status >/dev/null 2>&1; }; then
    wz_input ts_key "Clé d'authentification Tailscale (tskey-auth-…). Vide = un lien de connexion sera affiché" "$(wz_conf TAILSCALE_AUTHKEY "")" 1
  else wz_next; fi

  # Domaine
  local domain; wz_input domain "Domaine public pour Cloudflare Tunnel (vide = aucun)" "$(wz_conf HL_DOMAIN "")"

  # Notifications
  local notif tg_token="" tg_chat="" ntfy="" discord="" d_n=aucune
  [ -n "${NOTIFY_NTFY_URL:-}" ] && d_n=ntfy
  [ -n "${NOTIFY_DISCORD_WEBHOOK:-}" ] && d_n=discord
  [ -n "${NOTIFY_TELEGRAM_TOKEN:-}" ] && d_n=telegram
  wz_radio notif "Canal des rapports et alertes (doctor, sauvegardes)" "$d_n" \
    aucune "Pas de notification" telegram "Bot Telegram" ntfy "ntfy (auto-hébergé ou ntfy.sh)" discord "Webhook Discord"
  case "$notif" in
    telegram)
      wz_input tg_token "Token du bot Telegram (donné par @BotFather)" "$(wz_conf NOTIFY_TELEGRAM_TOKEN "")" 1
      WZ_STEP=$((WZ_STEP - 1)); wz_input tg_chat "chat_id Telegram" "$(wz_conf NOTIFY_TELEGRAM_CHAT_ID "")" ;;
    ntfy) wz_input ntfy "URL du sujet ntfy (ex. https://ntfy.sh/mon-sujet)" "$(wz_conf NOTIFY_NTFY_URL "")" ;;
    discord) wz_input discord "URL du webhook Discord" "$(wz_conf NOTIFY_DISCORD_WEBHOOK "")" 1 ;;
    *) wz_next ;;
  esac

  # Profil de départ
  local profile p rargs=()
  for p in $(profile_names); do rargs+=("$p" "$(sed -n '1s/^# *//p' "$HL_REPO/profiles/$p.list" | cut -c1-58)"); done
  rargs+=(perso "Partir de zéro et tout choisir")
  wz_radio profile "Profil de départ (la liste s'ajuste à l'étape suivante)" "$(wz_conf HL_PROFILE minimal)" "${rargs[@]}"

  # Services
  local pre=" " n cargs=()
  [ "$profile" != perso ] && pre=" $(grep -vE '^\s*(#|$)' "$HL_REPO/profiles/$profile.list" | tr '\n' ' ') "
  pre+="$(enabled_names | tr '\n' ' ') "
  for n in $(catalog_names); do
    load_meta "$n"
    cargs+=("$n" "$(printf '%-10s %s' "$M_CATEGORY" "$M_DESCRIPTION" | cut -c1-$((WZ_W - 30)))" \
            "$([[ $pre == *" $n "* ]] && echo on || echo off)")
  done
  local services; wz_check services "Services à installer (Espace pour cocher / décocher)" "${cargs[@]}"

  # Maintenance
  local maint d_d=on retention=7
  [ "$notif" = aucune ] && d_d=off
  wz_check maint "Maintenance automatique" \
    backup "Sauvegarde chaque nuit à 3 h (bases PostgreSQL incluses)" on \
    doctor "Bilan de santé chaque matin à 8 h (envoyé par notification)" "$d_d"
  if [[ " $maint " == *" backup "* ]]; then
    wz_input retention "Nombre de jours de sauvegardes à conserver" "$(wz_conf BACKUP_RETENTION_DAYS 7)"
    [[ $retention =~ ^[0-9]+$ ]] || { warn "Rétention invalide ($retention) : 7 jours."; retention=7; }
  else wz_next; fi

  # Exécution
  local action
  wz_radio action "Que faut-il exécuter maintenant ?" tout \
    tout "Configurer + préparer la machine + installer les services" \
    services "Configurer + installer les services (machine déjà prête)" \
    config "Écrire la configuration seulement"

  # ---- Plan : commandes équivalentes ----
  local init=(homelab --yes init --force --hostname "$hostname_" --tz "$tz" --bind "$bind" --swap "$swap"
              --profile "$([ "$profile" = perso ] && echo minimal || echo "$profile")" --backup-retention "$retention")
  [ -n "$domain" ] && init+=(--domain "$domain")
  [ "$hardening" = 0 ] && init+=(--no-hardening)
  [ "$tailscale" = 0 ] && init+=(--no-tailscale)
  [ "$ts_ssh" = 1 ] && init+=(--tailscale-ssh)
  [ -n "$ts_key" ] && init+=(--tailscale-authkey "$ts_key")
  [ "$unattended" = 0 ] && init+=(--no-unattended)
  [ "$nosleep" = 0 ] && init+=(--keep-sleep)
  [ -n "$tg_token" ] && init+=(--telegram-token "$tg_token")
  [ -n "$tg_chat" ] && init+=(--telegram-chat "$tg_chat")
  [ -n "$ntfy" ] && init+=(--ntfy "$ntfy")
  [ -n "$discord" ] && init+=(--discord "$discord")

  local plan=() svc_arr=()
  read -r -a svc_arr <<<"$services"
  plan+=("$(wz_cmdline "${init[@]}")")
  [ "$action" = tout ] && plan+=("homelab --yes bootstrap")
  if [ "$action" != config ]; then
    [ ${#svc_arr[@]} -gt 0 ] && plan+=("$(wz_cmdline homelab --yes enable "${svc_arr[@]}")")
    [[ " $maint " == *" backup "* ]] && plan+=('homelab backup --install-cron "0 3 * * *"')
    [[ " $maint " == *" doctor "* ]] && plan+=('homelab doctor --install-cron "0 8 * * *"')
  fi

  local summary
  summary="Machine      : $hostname_ ($tz)
Liaison      : $bind${domain:+   ·   domaine : $domain}
Préparation  : $([ "$action" = tout ] && echo oui || echo non) — durcissement=$hardening tailscale=$tailscale maj-auto=$unattended anti-veille=$nosleep swap=$swap
Notification : $notif
Services (${#svc_arr[@]}) : ${services:-aucun}
Maintenance  : ${maint:-aucune}$([[ " $maint " == *" backup "* ]] && echo " (rétention $retention j)")

Commandes équivalentes :
$(printf '  %s\n' "${plan[@]}" | wz_mask)"

  wz_confirm_plan "$summary" || wz_cancel
  [ "$WZ_UI" != text ] && clear
  if is_dry; then
    [ "$WZ_UI" != text ] && printf '%s\n\n' "$summary"
    info "[dry-run] rien n'a été exécuté."
    return 0
  fi

  # ---- Exécution ----
  HL_YES=1
  cmd_init "${init[@]:3}"
  { echo "#!/usr/bin/env bash"
    echo "# Rejoue l'installation choisie dans 'homelab wizard' le $(date -Iseconds)"
    echo "set -e"; printf 'export HL_ROOT=%q\n' "$HL_ROOT"; printf '%s\n' "${plan[@]}"; } >"$HL_ROOT/wizard-replay.sh"
  chmod 600 "$HL_ROOT/wizard-replay.sh"
  load_config
  if [ "$action" = tout ]; then cmd_bootstrap; load_config; fi
  if [ "$action" != config ]; then
    [ ${#svc_arr[@]} -gt 0 ] && cmd_enable "${svc_arr[@]}"
    [[ " $maint " == *" backup "* ]] && cmd_backup --install-cron "0 3 * * *"
    [[ " $maint " == *" doctor "* ]] && cmd_doctor --install-cron "0 8 * * *"
  fi
  step "Terminé"
  [ "$action" != config ] && { cmd_status || true; }
  echo
  ok "Commandes rejouables enregistrées dans $HL_ROOT/wizard-replay.sh (chmod 600, contient tes jetons)"
}
