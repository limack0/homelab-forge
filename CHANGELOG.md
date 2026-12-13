# Changelog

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
