#!/usr/bin/env bash
# Démo « tour de la CLI », jouée par scripts/demo/record.py dans asciinema.
# Simule la frappe puis exécute réellement chaque commande (HL_ROOT jetable, liaison 127.0.0.1).
set -uo pipefail
PS="\e[1;32mdemo@homelab\e[0m:\e[1;34m~\e[0m\$ "
type_cmd() {
  printf '%b' "$PS"
  local s="$1" i
  for ((i = 0; i < ${#s}; i++)); do printf '%s' "${s:i:1}"; sleep 0.035; done
  sleep 0.4; echo
}
say() { printf '\e[2m# %s\e[0m\n' "$1"; sleep 1.2; }
x() { type_cmd "$1"; bash -c "$1"; sleep "${2:-1.8}"; echo; }

clear
say "homelab-forge : un homelab complet en ligne de commande"
x "homelab version" 1
x "homelab list --category monitoring" 2.5
x "homelab info vaultwarden" 2.5
say "1. Configuration (ou : homelab wizard pour l'assistant plein écran)"
x "homelab --yes init --hostname homelab --bind local --tz Europe/Paris --swap 0 --no-tailscale --profile minimal" 2
say "2. Préparation de la machine — aperçu sans rien exécuter"
x "homelab --dry-run bootstrap --only docker,firewall" 3
say "3. Des services en une commande : secrets générés, ports liés à l'IP choisie"
x "homelab enable it-tools --port 18086" 1.5
x "homelab enable uptime-kuma --port 13001" 1.5
x "homelab status" 2.5
say "4. Exploitation : sauvegardes, diagnostic, notifications"
x "homelab backup uptime-kuma" 2
x "homelab backup --list" 2
x "homelab doctor | head -12" 3
say "Et aussi : homelab expose <svc> <domaine> (Cloudflare Tunnel), ts-serve, node add, self-update…"
sleep 2
