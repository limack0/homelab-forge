# shellcheck shell=bash
# Notifications : Telegram, ntfy, Discord (tous les canaux configurés reçoivent le message).

notify() {
  local msg="$1" sent=0
  is_dry && { echo "[dry-run] notification : $msg"; return 0; }
  if [ -n "${NOTIFY_TELEGRAM_TOKEN:-}" ] && [ -n "${NOTIFY_TELEGRAM_CHAT_ID:-}" ]; then
    curl -fsS -m 15 "https://api.telegram.org/bot${NOTIFY_TELEGRAM_TOKEN}/sendMessage" \
      --data-urlencode "chat_id=${NOTIFY_TELEGRAM_CHAT_ID}" --data-urlencode "text=${msg}" >/dev/null \
      && sent=$((sent + 1)) || warn "Échec Telegram"
  fi
  if [ -n "${NOTIFY_NTFY_URL:-}" ]; then
    curl -fsS -m 15 -H "Title: homelab ${HL_HOSTNAME:-}" --data-binary "$msg" "$NOTIFY_NTFY_URL" >/dev/null \
      && sent=$((sent + 1)) || warn "Échec ntfy"
  fi
  if [ -n "${NOTIFY_DISCORD_WEBHOOK:-}" ]; then
    local payload; payload="$(jq -n --arg c "$msg" '{content:$c}' 2>/dev/null || printf '{"content":"%s"}' "${msg//\"/\\\"}")"
    curl -fsS -m 15 -H 'Content-Type: application/json' -d "$payload" "$NOTIFY_DISCORD_WEBHOOK" >/dev/null \
      && sent=$((sent + 1)) || warn "Échec Discord"
  fi
  [ "$sent" -gt 0 ] || debug "aucun canal de notification configuré"
  return 0
}

cmd_notify() {
  [ $# -gt 0 ] || die "Usage : homelab notify <message>  |  homelab notify test"
  if [ -z "${NOTIFY_TELEGRAM_TOKEN:-}${NOTIFY_NTFY_URL:-}${NOTIFY_DISCORD_WEBHOOK:-}" ]; then
    die "Aucun canal configuré. Ex. : homelab config set NOTIFY_TELEGRAM_TOKEN=xxx NOTIFY_TELEGRAM_CHAT_ID=123
     ou : homelab config set NOTIFY_NTFY_URL=https://ntfy.sh/mon-sujet-secret"
  fi
  local msg="$*"; [ "$msg" = test ] && msg="🔔 Test de notification depuis ${HL_HOSTNAME:-$(hostname)} ($(date '+%F %T'))"
  notify "$msg"; ok "Notification envoyée"
}
