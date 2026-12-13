# shellcheck shell=bash
# Exposition : Cloudflare Tunnel (public, sans ouvrir de port) et tailscale serve (HTTPS privé).

cf_dir() { svc_dir cloudflared; }
cf_auth_dir() { echo "$HL_ROOT/.cloudflared-auth"; }

cf_cli() { # exécute cloudflared dans un conteneur jetable, avec les identifiants persistés
  run $DOCKER run --rm -i ${CF_TTY:-} --user "$(id -u):$(id -g)" -e HOME=/work \
    -v "$(cf_auth_dir):/work/.cloudflared" cloudflare/cloudflared:latest "$@"
}

cmd_tunnel() {
  local sub="${1:-help}"; shift || true
  case "$sub" in
    setup) tunnel_setup "$@" ;;
    token)
      local tok="${1:?Usage : homelab tunnel token <TOKEN>  (tunnel géré depuis le tableau de bord Cloudflare)}"
      enable_one cloudflared "" 1 "TUNNEL_TOKEN=$tok" "CF_MODE=token" "CF_CONFIG_PATH=/etc/cloudflared/token.yml"
      ok "Tunnel en mode token : configure les hôtes publics dans Cloudflare Zero Trust → Tunnels." ;;
    status) cmd_status | grep -E 'SERVICE|cloudflared' ; [ -f "$(cf_dir)/config.yml" ] && grep -E 'hostname:' "$(cf_dir)/config.yml" | sed 's/^ *- hostname: /  publié : /' ;;
    *) cat <<USAGE
Usage :
  homelab tunnel setup         Crée un tunnel géré localement (connexion au compte Cloudflare via un lien)
  homelab tunnel token <TOKEN> Utilise un tunnel créé dans le tableau de bord Cloudflare
  homelab tunnel status        Liste les hôtes publiés
USAGE
    ;;
  esac
}

tunnel_setup() {
  [ -n "${HL_DOMAIN:-}" ] || die "Définis d'abord ton domaine (géré par Cloudflare) : homelab config set HL_DOMAIN=exemple.com"
  run mkdir -p "$(cf_auth_dir)"
  if [ ! -f "$(cf_auth_dir)/cert.pem" ]; then
    info "Ouvre le lien affiché et autorise le domaine $HL_DOMAIN"
    CF_TTY="-t" cf_cli tunnel login
  fi
  local name="${CF_TUNNEL_NAME:-homelab}" id
  id="$($DOCKER run --rm --user "$(id -u):$(id -g)" -e HOME=/work -v "$(cf_auth_dir):/work/.cloudflared" \
        cloudflare/cloudflared:latest tunnel list -o json 2>/dev/null | jq -r --arg n "$name" '.[] | select(.name==$n) | .id' | head -n1 || true)"
  if [ -z "$id" ]; then
    cf_cli tunnel create "$name"
    is_dry && id="00000000-0000-0000-0000-000000000000" || \
    id="$($DOCKER run --rm --user "$(id -u):$(id -g)" -e HOME=/work -v "$(cf_auth_dir):/work/.cloudflared" \
          cloudflare/cloudflared:latest tunnel list -o json | jq -r --arg n "$name" '.[] | select(.name==$n) | .id' | head -n1)"
  fi
  [ -n "$id" ] || die "Impossible de récupérer l'identifiant du tunnel"
  enable_one cloudflared "" 0 "CF_MODE=config" "CF_CONFIG_PATH=/etc/cloudflared/config.yml" "TUNNEL_TOKEN="
  if ! is_dry; then
    [ -f "$(cf_auth_dir)/$id.json" ] && install -m 600 "$(cf_auth_dir)/$id.json" "$(cf_dir)/creds.json"
    if ! grep -q "^tunnel: $id" "$(cf_dir)/config.yml" 2>/dev/null; then
      cat >"$(cf_dir)/config.yml" <<YML
tunnel: $id
credentials-file: /etc/cloudflared/creds.json
ingress:
  - service: http_status:404
YML
    fi
    chmod 644 "$(cf_dir)/config.yml"
  fi
  ensure_network; dc cloudflared up -d
  ok "Tunnel '$name' ($id) prêt. Publie un service : homelab expose <service> <sous-domaine>.$HL_DOMAIN"
}

cmd_expose() {
  local n="${1:?Usage : homelab expose <service> <nom-d-hote> [--no-dns]}" host="${2:?nom d’hôte manquant (ex. cloud.$HL_DOMAIN)}" dns=1
  [ "${3:-}" = --no-dns ] && dns=0
  [[ $host == *.* ]] || host="$host.${HL_DOMAIN:?HL_DOMAIN non défini}"
  svc_enabled "$n" || die "$n n'est pas activé"
  svc_enabled cloudflared || die "Aucun tunnel : lance d'abord 'homelab tunnel setup'"
  [ "$(env_get "$(cf_dir)/.env" CF_MODE)" = token ] && die "Tunnel en mode token : ajoute l'hôte dans le tableau de bord Cloudflare (cible : http://$(svc_target "$n"))"
  load_meta "$n"
  local cfg; cfg="$(cf_dir)/config.yml"
  grep -q "hostname: $host\$" "$cfg" && die "$host est déjà publié"
  local target; target="$(svc_target "$n")"
  warn "$host sera accessible depuis Internet. Assure-toi que $n a une authentification solide."
  confirm "Publier $n sur https://$host ?" y || return 0
  if ! is_dry; then
    awk -v h="$host" -v t="$M_SCHEME://$target" '
      /^  - service: http_status:404/ && !done { print "  - hostname: " h; print "    service: " t; if (t ~ /^https/) { print "    originRequest:"; print "      noTLSVerify: true" } done=1 }
      { print }' "$cfg" >"$cfg.tmp" && mv "$cfg.tmp" "$cfg"
  fi
  [ "$dns" = 1 ] && cf_cli tunnel route dns "${CF_TUNNEL_NAME:-homelab}" "$host"
  dc cloudflared restart
  ok "$n publié : https://$host"
}

svc_target() { # adresse joignable depuis le conteneur cloudflared (réseau homelab partagé)
  load_meta "$1"
  if [ -n "$M_INTERNAL_PORT" ]; then echo "$M_CONTAINER:$M_INTERNAL_PORT"
  else echo "$(display_host):$(svc_port "$1")"; fi
}

cmd_unexpose() {
  local host="${1:?Usage : homelab unexpose <nom-d-hote>}" cfg; cfg="$(cf_dir)/config.yml"
  [[ $host == *.* ]] || host="$host.${HL_DOMAIN:-}"
  grep -q "hostname: $host\$" "$cfg" || die "$host n'est pas publié"
  if ! is_dry; then
    awk -v h="$host" '
      $0 == "  - hostname: " h { skip=1; next }
      skip && /^    / { next }
      { skip=0; print }' "$cfg" >"$cfg.tmp" && mv "$cfg.tmp" "$cfg"
  fi
  dc cloudflared restart
  ok "$host retiré (pense à supprimer l'enregistrement DNS CNAME dans Cloudflare si besoin)"
}

cmd_ts_serve() {
  local n="${1:?Usage : homelab ts-serve <service> [--https-port 443] [--off]}"; shift
  local hport=443 off=0
  while [ $# -gt 0 ]; do case "$1" in --https-port) hport="$2"; shift ;; --off) off=1 ;; *) die "option inconnue $1" ;; esac; shift; done
  has tailscale || die "Tailscale n'est pas installé"
  if [ "$off" = 1 ]; then as_root tailscale serve --https="$hport" off; ok "tailscale serve retiré du port $hport"; return; fi
  local port; port="$(svc_port "$n")"; [ -n "$port" ] && [ "$port" != 0 ] || die "$n n'a pas d'interface web"
  [ "$hport" = "$port" ] && die "Choisis un --https-port différent du port du service ($port)"
  as_root tailscale serve --bg --https="$hport" "http://$(display_host):$port"
  local dnsname; dnsname="$(tailscale status --json 2>/dev/null | jq -r '.Self.DNSName' | sed 's/\.$//')"
  ok "$n disponible en HTTPS sur le tailnet : https://${dnsname:-<machine>.ts.net}$([ "$hport" = 443 ] || echo ":$hport")"
}
