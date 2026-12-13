# Autocomplétion bash pour homelab
_homelab() {
  local cur prev cmd repo
  cur="${COMP_WORDS[COMP_CWORD]}"; prev="${COMP_WORDS[COMP_CWORD-1]}"
  repo="$(dirname "$(readlink -f "$(command -v homelab)")")"
  local cmds="wizard self-update init bootstrap setup list info enable disable profile up down restart status logs update secrets backup restore doctor notify tunnel expose unexpose ts-serve node homepage config version help"
  local i; cmd=""
  for ((i = 1; i < COMP_CWORD; i++)); do case "${COMP_WORDS[i]}" in -*) ;; *) cmd="${COMP_WORDS[i]}"; break ;; esac; done
  if [ -z "$cmd" ]; then COMPREPLY=($(compgen -W "$cmds --root --dry-run --yes --verbose" -- "$cur")); return; fi
  case "$cmd" in
    enable|info|expose|ts-serve)
      COMPREPLY=($(compgen -W "$(ls "$repo/services" 2>/dev/null) --port --set --no-start" -- "$cur")) ;;
    disable|up|down|restart|logs|update|secrets|backup|restore)
      local root="${HL_ROOT:-/srv/homelab}"
      COMPREPLY=($(compgen -W "$(ls "$root/services" 2>/dev/null) --purge --install-cron --list" -- "$cur")) ;;
    profile) COMPREPLY=($(compgen -W "$(ls "$repo/profiles" 2>/dev/null | sed 's/\.list$//')" -- "$cur")) ;;
    bootstrap) COMPREPLY=($(compgen -W "--only --skip --list packages timezone swap nosleep unattended docker tailscale firewall fail2ban ssh network" -- "$cur")) ;;
    tunnel) COMPREPLY=($(compgen -W "setup token status" -- "$cur")) ;;
    node) COMPREPLY=($(compgen -W "join add remove list --with-cadvisor" -- "$cur")) ;;
    config) COMPREPLY=($(compgen -W "show path edit get set" -- "$cur")) ;;
    doctor) COMPREPLY=($(compgen -W "--notify --quiet --install-cron --remove-cron" -- "$cur")) ;;
    wizard) COMPREPLY=($(compgen -W "--text --ui" -- "$cur")) ;;
    self-update) COMPREPLY=($(compgen -W "--version --edge --force" -- "$cur")) ;;
    init) COMPREPLY=($(compgen -W "--no-unattended --keep-sleep --tailscale-ssh --backup-retention --backup-remote --acme-email --non-interactive --profile --bind --tz --domain --hostname --swap --ssh-port --no-hardening --no-tailscale --tailscale-authkey --telegram-token --telegram-chat --ntfy --discord --force" -- "$cur")) ;;
  esac
}
complete -F _homelab homelab
