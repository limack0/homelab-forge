# shellcheck shell=bash
# Préparation de la machine hôte. Chaque étape est idempotente et activable dans homelab.conf.

BOOT_STEPS=(packages timezone swap nosleep unattended docker tailscale firewall fail2ban ssh network)

boot_desc() {
  case "$1" in
    packages)   echo "Mise à jour du système + paquets de base (BOOT_UPDATE, BOOT_PACKAGES)" ;;
    timezone)   echo "Fuseau horaire (TZ)" ;;
    swap)       echo "Swap minimum garanti (BOOT_SWAP_SIZE)" ;;
    nosleep)    echo "Interdit la mise en veille + ignore le capot des portables (BOOT_DISABLE_SLEEP)" ;;
    unattended) echo "Mises à jour de sécurité automatiques (BOOT_UNATTENDED)" ;;
    docker)     echo "Docker Engine + Compose, rotation des logs (BOOT_DOCKER)" ;;
    tailscale)  echo "Tailscale VPN mesh (BOOT_TAILSCALE, TAILSCALE_AUTHKEY, TAILSCALE_SSH)" ;;
    firewall)   echo "Pare-feu ufw : tout refusé sauf SSH et Tailscale (BOOT_HARDENING)" ;;
    fail2ban)   echo "fail2ban contre le brute-force SSH (BOOT_HARDENING)" ;;
    ssh)        echo "SSH : pas de root, mot de passe désactivé si clé présente (BOOT_SSH_HARDENING, SSH_PORT)" ;;
    network)    echo "Réseau Docker partagé + détection de l'IP de liaison" ;;
  esac
}

cmd_bootstrap() {
  local only="" skip=""
  while [ $# -gt 0 ]; do
    case "$1" in
      --only) only="$2"; shift ;;
      --skip) skip="$2"; shift ;;
      --list) for s in "${BOOT_STEPS[@]}"; do printf '  %-11s %s\n' "$s" "$(boot_desc "$s")"; done; return ;;
      *) die "bootstrap : option inconnue $1 (--only a,b --skip a,b --list)" ;;
    esac
    shift
  done
  [ "$(uname -s)" = Linux ] || die "Le bootstrap ne fonctionne que sous Linux."
  if [ -z "$SUDO" ] && [ "$(id -u)" -ne 0 ]; then die "sudo est requis (ou lance en root)."; fi
  [ -n "$SUDO" ] && ! is_dry && { sudo -v || die "sudo refusé."; }

  info "Bootstrap de ${HL_HOSTNAME:-$(hostname)} ($(os_id))"
  for s in "${BOOT_STEPS[@]}"; do
    if [ -n "$only" ] && [[ ",$only," != *",$s,"* ]]; then continue; fi
    if [[ ",$skip," == *",$s,"* ]]; then debug "étape $s ignorée"; continue; fi
    step "$s — $(boot_desc "$s")"
    "boot_$s"
  done
  step "Bootstrap terminé"
  ok "Machine prête. Active des services : homelab profile ${HL_PROFILE:-minimal}"
}

apt_install() {
  is_debian_family || { warn "Distribution non Debian/Ubuntu : installe manuellement : $*"; return 0; }
  as_root_sh "DEBIAN_FRONTEND=noninteractive apt-get install -y -qq $*"
}

boot_packages() {
  if ! is_debian_family; then warn "Gestion des paquets automatique uniquement sur Debian/Ubuntu — étape ignorée."; return; fi
  if [ "${BOOT_UPDATE:-1}" = 1 ]; then
    as_root_sh "DEBIAN_FRONTEND=noninteractive apt-get update -qq && DEBIAN_FRONTEND=noninteractive apt-get -y -qq upgrade"
  fi
  # shellcheck disable=SC2086
  apt_install ${BOOT_PACKAGES:-curl git} ${BOOT_EXTRA_PACKAGES:-}
  ok "Paquets installés"
}

boot_timezone() {
  [ -n "${TZ:-}" ] || return 0
  if has timedatectl; then as_root timedatectl set-timezone "$TZ" && ok "Fuseau : $TZ"; else warn "timedatectl absent"; fi
}

boot_swap() {
  local want="${BOOT_SWAP_SIZE:-0}"
  [ "$want" = 0 ] && { ok "Swap non modifié"; return; }
  local want_b cur_b missing
  want_b="$(numfmt --from=iec "$want")" || die "BOOT_SWAP_SIZE invalide : $want"
  cur_b="$(free -b | awk '/^Swap:/{print $2}')"
  if [ "$cur_b" -ge "$want_b" ]; then ok "Swap déjà suffisant ($(numfmt --to=iec "$cur_b"))"; return; fi
  missing=$(( (want_b - cur_b) / 1048576 ))
  local f=/swapfile.homelab
  [ -e "$f" ] && { warn "$f existe déjà mais le swap reste insuffisant — vérifie manuellement."; return; }
  as_root_sh "fallocate -l ${missing}M $f || dd if=/dev/zero of=$f bs=1M count=$missing; chmod 600 $f && mkswap $f && swapon $f"
  as_root_sh "grep -q '^$f ' /etc/fstab || echo '$f none swap sw 0 0' >> /etc/fstab"
  ok "Swap ajouté : ${missing} Mo"
}

boot_nosleep() {
  [ "${BOOT_DISABLE_SLEEP:-1}" = 1 ] || { ok "Mise en veille laissée telle quelle"; return; }
  has systemctl || return 0
  as_root systemctl mask sleep.target suspend.target hibernate.target hybrid-sleep.target suspend-then-hibernate.target
  write_root_file /etc/systemd/logind.conf.d/10-homelab.conf <<'CONF'
# homelab-forge : un serveur ne dort jamais, même capot fermé.
[Login]
HandleLidSwitch=ignore
HandleLidSwitchExternalPower=ignore
HandleLidSwitchDocked=ignore
HandleSuspendKey=ignore
HandleHibernateKey=ignore
IdleAction=ignore
CONF
  as_root_sh "systemctl kill -s HUP systemd-logind 2>/dev/null || true"
  ok "Mise en veille désactivée (retour arrière : systemctl unmask sleep.target suspend.target …)"
}

boot_unattended() {
  [ "${BOOT_UNATTENDED:-1}" = 1 ] || return 0
  is_debian_family || { warn "unattended-upgrades : Debian/Ubuntu uniquement"; return; }
  apt_install unattended-upgrades
  write_root_file /etc/apt/apt.conf.d/20auto-upgrades <<'CONF'
APT::Periodic::Update-Package-Lists "1";
APT::Periodic::Unattended-Upgrade "1";
APT::Periodic::AutocleanInterval "7";
CONF
  ok "Mises à jour de sécurité automatiques actives"
}

boot_docker() {
  [ "${BOOT_DOCKER:-1}" = 1 ] || return 0
  if has docker && docker compose version >/dev/null 2>&1; then
    ok "Docker déjà installé ($(docker --version | cut -d, -f1))"
  else
    as_root_sh "curl -fsSL https://get.docker.com | sh"
  fi
  if [ ! -f /etc/docker/daemon.json ]; then
    write_root_file /etc/docker/daemon.json <<'JSON'
{
  "log-driver": "json-file",
  "log-opts": { "max-size": "10m", "max-file": "3" },
  "live-restore": true
}
JSON
    as_root systemctl restart docker
  else
    warn "/etc/docker/daemon.json existe : rotation des logs non modifiée"
  fi
  as_root systemctl enable --now docker >/dev/null 2>&1 || true
  if [ "$(id -u)" -ne 0 ] && ! id -nG | grep -qw docker; then
    as_root usermod -aG docker "$(id -un)"
    warn "Ajouté au groupe docker : reconnecte-toi (ou 'newgrp docker'). En attendant, homelab utilisera sudo."
  fi
  init_docker_cmd
  ok "Docker prêt"
}

boot_tailscale() {
  [ "${BOOT_TAILSCALE:-0}" = 1 ] || { ok "Tailscale non demandé"; return; }
  has tailscale || as_root_sh "curl -fsSL https://tailscale.com/install.sh | sh"
  as_root systemctl enable --now tailscaled >/dev/null 2>&1 || true
  if [ -n "$(tailscale_ip)" ]; then ok "Tailscale connecté : $(tailscale_ip)"; return; fi
  local args=(up --hostname "${HL_HOSTNAME:-$(hostname)}")
  [ -n "${TAILSCALE_AUTHKEY:-}" ] && args+=(--authkey "$TAILSCALE_AUTHKEY")
  [ "${TAILSCALE_SSH:-0}" = 1 ] && args+=(--ssh)
  [ -z "${TAILSCALE_AUTHKEY:-}" ] && info "Ouvre le lien qui va s'afficher pour autoriser cette machine sur ton tailnet."
  as_root tailscale "${args[@]}"
  ok "Tailscale : $(tailscale_ip)"
}

boot_firewall() {
  [ "${BOOT_HARDENING:-1}" = 1 ] || { ok "Pare-feu non demandé"; return; }
  has ufw || apt_install ufw
  local port="${SSH_PORT:-22}"
  as_root ufw default deny incoming
  as_root ufw default allow outgoing
  as_root ufw limit "$port/tcp" comment 'SSH'
  as_root ufw allow 41641/udp comment 'Tailscale direct'
  # Les conteneurs doivent pouvoir joindre l'hôte (Prometheus → node-exporter, ttyd → SSH) : sans cette
  # règle, ufw bloque silencieusement le trafic venant des ponts Docker.
  as_root ufw allow from 172.16.0.0/12 comment 'Ponts Docker -> hote'
  ip link show tailscale0 >/dev/null 2>&1 && as_root ufw allow in on tailscale0 comment 'Tailnet'
  [ "${HL_BIND:-}" = lan ] && for net in 10.0.0.0/8 172.16.0.0/12 192.168.0.0/16; do as_root ufw allow from "$net" comment 'LAN'; done
  as_root ufw --force enable
  ok "ufw actif (SSH port $port autorisé)"
  warn "Rappel : Docker contourne ufw pour les ports publiés — c'est pour ça que homelab lie les ports à HL_BIND_IP."
}

boot_fail2ban() {
  [ "${BOOT_HARDENING:-1}" = 1 ] || return 0
  has fail2ban-client || apt_install fail2ban
  write_root_file /etc/fail2ban/jail.d/homelab.local <<CONF
[DEFAULT]
bantime  = 1h
findtime = 10m
maxretry = 5
ignoreip = 127.0.0.1/8 ::1 100.64.0.0/10

[sshd]
enabled = true
port    = ${SSH_PORT:-22}
backend = systemd
CONF
  as_root systemctl enable fail2ban >/dev/null 2>&1 || true
  as_root systemctl restart fail2ban
  ok "fail2ban actif"
}

boot_ssh() {
  [ "${BOOT_SSH_HARDENING:-1}" = 1 ] || return 0
  [ -d /etc/ssh ] || { warn "OpenSSH non installé"; return; }
  local port="${SSH_PORT:-22}" pw=yes
  if [ -s "$HOME/.ssh/authorized_keys" ]; then pw=no
  else warn "Aucune clé dans ~/.ssh/authorized_keys : l'authentification par mot de passe reste active (ajoute une clé puis relance 'homelab bootstrap --only ssh')."
  fi
  write_root_file /etc/ssh/sshd_config.d/10-homelab.conf <<CONF
# homelab-forge
Port $port
PermitRootLogin no
PasswordAuthentication $pw
KbdInteractiveAuthentication no
MaxAuthTries 4
X11Forwarding no
CONF
  if systemctl is-enabled ssh.socket >/dev/null 2>&1 && [ "$port" != 22 ]; then
    write_root_file /etc/systemd/system/ssh.socket.d/10-homelab.conf <<CONF
[Socket]
ListenStream=
ListenStream=$port
CONF
    as_root systemctl daemon-reload
  fi
  if ! is_dry && ! ${SUDO:+sudo} sshd -t 2>/dev/null; then
    as_root rm -f /etc/ssh/sshd_config.d/10-homelab.conf
    die "Configuration SSH invalide — annulée, rien n'a été appliqué."
  fi
  as_root_sh "systemctl reload ssh 2>/dev/null || systemctl reload sshd 2>/dev/null || systemctl restart ssh.socket 2>/dev/null || true"
  ok "SSH durci (port $port, root interdit, mot de passe : $pw)"
}

boot_network() {
  docker_ok || init_docker_cmd
  ensure_network
  if [ "${HL_BIND:-}" = tailscale ] || [ "${HL_BIND_IP:-}" = TAILSCALE_PENDING ]; then
    local ip; ip="$(resolve_bind_ip "${HL_BIND:-tailscale}")"
    if [ "$ip" != TAILSCALE_PENDING ] && [ "$ip" != "${HL_BIND_IP:-}" ]; then conf_set HL_BIND_IP "$ip"; HL_BIND_IP="$ip"; fi
  fi
  ok "Réseau Docker '$HL_NETWORK' prêt — interfaces liées à ${HL_BIND_IP}"
}
