# Changelog

## 1.1.1 — 2026-12-13

- Correctif : le catalogue (`list`, `info`, `wizard`…) plantait quand la variable `USER` n'est pas définie (conteneurs Docker, certains services systemd) à cause d'une note du service `ttyd`. Détecté par la vérification automatique de la release 1.1.0.
- Test de non-régression : catalogue et assistant exécutés sans `USER`.

## 1.1.0 — 2026-12-13

### Assistant plein écran
- `homelab wizard` : 14 écrans (whiptail, dialog, ou mode texte `--text`) — machine, liaison réseau, durcissement, Tailscale, notifications, profil puis une case à cocher par service, sauvegardes et bilan de santé planifiés.
- Récapitulatif avec les **commandes équivalentes** (jetons masqués), enregistrées dans `wizard-replay.sh` (chmod 600) ; reprend la configuration existante comme valeurs par défaut ; `--dry-run` montre le plan sans rien exécuter.
- Nouvelles options de `init` : `--no-unattended`, `--keep-sleep`, `--tailscale-ssh`, `--backup-retention N`, `--backup-remote DEST`.

### Versions publiées et installation en une ligne
- `curl -fsSL https://limack0.github.io/homelab-forge/install.sh | bash` installe la dernière **release** GitHub, vérifiée par **SHA-256**, avec remplacement atomique ; plus besoin de git.
- Options `--version`, `--edge`, `--user` (sans sudo), `--dir`, `--bin-dir`, `--tarball` (hors ligne), `--uninstall`.
- `homelab self-update [--version vX.Y.Z | --edge]` ; les installations v1.0 (git) migrent automatiquement.
- Workflow Release : contrôle tag/version/changelog, tests, archive + `SHA256SUMS`, puis installation réelle de la version publiée sur Ubuntu 24.04 et Debian 12.

### Documentation
- Site GitHub Pages : https://limack0.github.io/homelab-forge — démos asciinema interactives, catalogue filtrable, documentation en HTML.
- GIF de démonstration dans le README ; nouvelles pages `docs/INSTALL.md` et `docs/WIZARD.md`.
- `scripts/demo/record.py` régénère les démos sans fuite de données de la machine qui enregistre.

### Corrections
- `enabled_names` ne renvoie plus d'erreur quand aucun service n'est activé (pouvait interrompre des commandes sous `set -e`).

## 1.0.0 — 2026-12-13

Première version publique.

- CLI `homelab` : init, bootstrap, setup, enable/disable, profils, up/down/restart, status, logs, update, secrets.
- Bootstrap : paquets, fuseau, swap, anti-veille, unattended-upgrades, Docker, Tailscale, ufw, fail2ban, SSH.
- 47 services, 9 profils.
- Sauvegardes avec dump PostgreSQL, rétention, rsync distant, restauration.
- `doctor` + notifications Telegram / ntfy / Discord, tâches cron.
- Cloudflare Tunnel (`tunnel setup`, `expose`), `tailscale serve`.
- Multi-machines : `node join` / `node add` (Prometheus file_sd, Portainer agent).
- Génération automatique du tableau de bord Homepage.
