# shellcheck shell=bash
# Génère la configuration du tableau de bord Homepage à partir des services activés.

homepage_autorefresh() { svc_enabled homepage 2>/dev/null && ! is_dry && cmd_homepage >/dev/null; return 0; }

cmd_homepage() {
  svc_enabled homepage || die "Homepage n'est pas activé (homelab enable homepage)"
  local cfg; cfg="$(svc_dir homepage)/config"; mkdir -p "$cfg"
  local cats n
  cats="$(for n in $(enabled_names); do load_meta "$n"; [ -n "$(svc_port "$n")" ] && [ "$(svc_port "$n")" != 0 ] && echo "$M_CATEGORY"; done | sort -u)"
  {
    echo "# Généré par 'homelab homepage' — sera réécrit. Personnalise plutôt bookmarks.yaml / widgets.yaml."
    local c; for c in $cats; do
      echo "- ${c^}:"
      for n in $(enabled_names); do
        load_meta "$n"; [ "$M_CATEGORY" = "$c" ] || continue
        local p; p="$(svc_port "$n")"; [ -n "$p" ] && [ "$p" != 0 ] || continue
        echo "    - ${n^}:"
        echo "        href: $(svc_url "$n")"
        echo "        description: \"${M_DESCRIPTION//\"/\'}\""
        echo "        icon: $M_ICON"
        echo "        server: local"
        echo "        container: $M_CONTAINER"
      done
    done
  } >"$cfg/services.yaml"
  cat >"$cfg/docker.yaml" <<'YML'
local:
  socket: /var/run/docker.sock
YML
  [ -f "$cfg/settings.yaml" ] || cat >"$cfg/settings.yaml" <<YML
title: ${HL_HOSTNAME:-Homelab}
theme: dark
color: slate
headerStyle: clean
layout:
  Monitoring: { style: row, columns: 4 }
YML
  [ -f "$cfg/widgets.yaml" ] || cat >"$cfg/widgets.yaml" <<'YML'
- resources:
    cpu: true
    memory: true
    disk: /
    uptime: true
- datetime:
    format: { dateStyle: long, timeStyle: short }
YML
  for f in bookmarks.yaml custom.css custom.js; do [ -f "$cfg/$f" ] || : >"$cfg/$f"; done
  ok "Homepage régénéré ($(enabled_names | wc -l) services) → $(svc_url homepage)"
}
