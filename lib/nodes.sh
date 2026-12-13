# shellcheck shell=bash
# Multi-machines : agents sur les nœuds secondaires, cibles Prometheus sur la machine principale.

nodes_dir() { echo "$HL_ROOT/nodes"; }

cmd_node() {
  local sub="${1:-list}"; shift || true
  case "$sub" in
    join)
      info "Installation des agents de nœud sur ${HL_HOSTNAME:-$(hostname)}"
      local svcs="node-exporter portainer-agent"; [ "${1:-}" = --with-cadvisor ] && svcs="$svcs cadvisor"
      # shellcheck disable=SC2086
      cmd_enable $svcs
      echo
      ok "Nœud prêt. Sur la machine principale, exécute :"
      echo "    homelab node add ${HL_HOSTNAME:-$(hostname)} $(display_host)"
      echo "  puis dans Portainer : Environments → Add → Agent → $(display_host):9001" ;;
    add)
      local name="${1:?Usage : homelab node add <nom> <ip> [port]}" ip="${2:?ip manquante}" port="${3:-9100}"
      [[ $name =~ ^[A-Za-z0-9._-]+$ ]] || die "Nom invalide"
      run mkdir -p "$(nodes_dir)"
      is_dry || printf '%s:%s\n' "$ip" "$port" >"$(nodes_dir)/$name"
      nodes_render; ok "Nœud $name ($ip:$port) ajouté au monitoring" ;;
    remove|rm)
      local name="${1:?Usage : homelab node remove <nom>}"
      run rm -f "$(nodes_dir)/$name"; nodes_render; ok "Nœud $name retiré" ;;
    list|ls)
      printf "${C_BOLD}%-20s %s${C_RESET}\n" NŒUD CIBLE
      printf '%-20s %s (local)\n' "${HL_HOSTNAME:-$(hostname)}" "$(node_local_target)"
      local f; for f in "$(nodes_dir)"/*; do [ -f "$f" ] && printf '%-20s %s\n' "$(basename "$f")" "$(cat "$f")"; done; return 0 ;;
    *) die "Usage : homelab node [join|add|remove|list]" ;;
  esac
}

node_local_target() {
  case "${HL_BIND_IP:-}" in 127.0.0.1|0.0.0.0|"") echo "172.17.0.1:9100" ;; *) echo "$HL_BIND_IP:9100" ;; esac
}

# Régénère le fichier file_sd de Prometheus (rechargé automatiquement toutes les 30 s).
nodes_render() {
  svc_enabled prometheus || { debug "prometheus non activé : cibles stockées pour plus tard"; return 0; }
  local out; out="$(svc_dir prometheus)/targets/nodes.json"
  is_dry && { echo "[dry-run] régénérer $out"; return; }
  mkdir -p "$(dirname "$out")"
  {
    echo "["
    printf '  {"targets": ["%s"], "labels": {"node": "%s"}}' "$(node_local_target)" "${HL_HOSTNAME:-$(hostname)}"
    local f; for f in "$(nodes_dir)"/*; do
      [ -f "$f" ] || continue
      printf ',\n  {"targets": ["%s"], "labels": {"node": "%s"}}' "$(cat "$f")" "$(basename "$f")"
    done
    printf '\n]\n'
  } >"$out"
}
