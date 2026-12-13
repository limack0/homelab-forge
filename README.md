# homelab-forge

[![CI](https://github.com/limack0/homelab-forge/actions/workflows/ci.yml/badge.svg)](https://github.com/limack0/homelab-forge/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/limack0/homelab-forge?label=version)](https://github.com/limack0/homelab-forge/releases/latest)
[![Licence MIT](https://img.shields.io/badge/licence-MIT-green)](LICENSE)

**Monte un homelab complet en ligne de commande** — de la machine vierge aux services en ligne : durcissement, Docker, VPN Tailscale, 47 services prêts à l'emploi, monitoring, sauvegardes, notifications, exposition publique via Cloudflare Tunnel et multi-machines.

```bash
curl -fsSL https://limack0.github.io/homelab-forge/install.sh | bash
homelab wizard
```

🌐 **Site, démos interactives et documentation : https://limack0.github.io/homelab-forge**

![Démo : homelab wizard](docs/assets/wizard.gif)

*English summary at the bottom.*

---

## Pourquoi

Monter un homelab, c'est cent petites décisions répétées à chaque machine : pare-feu, fail2ban, swap, empêcher le portable-serveur de se mettre en veille, Docker, Tailscale, puis un `docker-compose.yml` par service, des mots de passe à générer, des ports à ne pas mélanger, des sauvegardes à planifier… `homelab-forge` encode ces choix une fois pour toutes, avec des **réglages sûrs par défaut** :

- 🔒 **Interfaces d'administration jamais exposées sur Internet par accident** : chaque port est lié à ton IP Tailscale (ou LAN, ou 127.0.0.1) — Docker contourne ufw, donc on ne publie jamais sur `0.0.0.0` par défaut.
- 🌍 **Publication volontaire et sans ouvrir de port** : `homelab expose nextcloud cloud.mondomaine.com` via Cloudflare Tunnel, ou HTTPS privé avec `homelab ts-serve`.
- 🔑 **Secrets générés automatiquement**, stockés en `chmod 600`, conservés lors des mises à jour.
- 💾 **Sauvegardes cohérentes** : dump PostgreSQL à chaud + archive des données, rétention, copie distante rsync, restauration en une commande.
- 🩺 **Diagnostic et rapports** : `homelab doctor` (disques, RAM, conteneurs en échec, Tailscale, pare-feu, âge des sauvegardes) envoyé chaque matin sur Telegram, ntfy ou Discord.
- 🧩 **Un service = un dossier** : facile à lire, à surcharger, à contribuer.

## Prérequis

- Une machine **Linux** (Ubuntu 22.04+/Debian 12+ recommandés pour le bootstrap automatique ; les autres distributions fonctionnent si Docker est déjà installé).
- Un utilisateur avec `sudo`.
- Optionnel : un compte [Tailscale](https://tailscale.com) (gratuit), un domaine sur [Cloudflare](https://cloudflare.com) pour publier des services.

## Démarrage rapide

```bash
# 1. Installer l'outil : dernière version publiée, archive vérifiée par SHA-256
curl -fsSL https://limack0.github.io/homelab-forge/install.sh | bash
#    (sans sudo : … | bash -s -- --user   ·   version précise : … | bash -s -- --version v1.1.0)

# 2a. Assistant plein écran : questions + cases à cocher, puis installe tout
homelab wizard
```

L'assistant affiche à la fin les **commandes équivalentes** et les enregistre dans `wizard-replay.sh`. Détails : [docs/WIZARD.md](docs/WIZARD.md). Options d'installation, vérification manuelle, machines hors ligne : [docs/INSTALL.md](docs/INSTALL.md).

Ou étape par étape, en ligne de commande :

```bash
# 2b. Configurer
homelab init

# 3. Préparer la machine : paquets, fuseau, swap, anti-veille, MAJ auto, Docker, Tailscale, ufw, fail2ban, SSH
homelab bootstrap

# 4. Installer des services
homelab profile minimal            # Portainer, Homepage, Uptime Kuma, Dozzle
homelab enable vaultwarden immich  # ou à la carte
homelab status
```

![Démo : la ligne de commande](docs/assets/cli-tour.gif)

Tout en une fois, sans questions :

```bash
homelab --yes setup --bind tailscale --profile full --tz Europe/Paris \
  --tailscale-authkey tskey-auth-xxxx --telegram-token 123:ABC --telegram-chat 123456
```

## Commandes

| Commande | Rôle |
|---|---|
| `homelab wizard [--text]` | Assistant plein écran (whiptail/dialog, ou texte) : configuration, préparation, services, maintenance |
| `homelab init` | Configuration par questions → `homelab.conf` (toutes les options aussi en drapeaux) |
| `homelab bootstrap [--only a,b] [--skip a,b] [--list]` | Prépare l'hôte, étapes idempotentes |
| `homelab setup` | `init` + `bootstrap` + profil |
| `homelab list [--enabled] [--category media]` | Catalogue des services |
| `homelab info <svc>` | Détails : images, options, secrets, état |
| `homelab enable <svc…> [--port N] [--set CLE=val] [--no-start]` | Active un service (dépendances incluses) |
| `homelab disable <svc…> [--purge]` | Désactive (données conservées, sauf `--purge`) |
| `homelab profile [nom]` | Liste/active un profil |
| `homelab up\|down\|restart [svc…]` | Cycle de vie |
| `homelab status` | État et URL de chaque service |
| `homelab logs <svc> [-f]` | Journaux |
| `homelab update [svc…]` | `pull` + redémarrage + nettoyage des images |
| `homelab secrets <svc>` | Identifiants générés |
| `homelab backup [svc…] [--install-cron "0 3 * * *"] [--list]` | Sauvegardes |
| `homelab restore <svc> <archive>` | Restauration (fichiers + base PostgreSQL) |
| `homelab doctor [--notify] [--install-cron "0 8 * * *"]` | Bilan de santé |
| `homelab notify <message\|test>` | Notification Telegram / ntfy / Discord |
| `homelab tunnel setup` / `tunnel token <T>` | Cloudflare Tunnel |
| `homelab expose <svc> <hôte>` / `unexpose <hôte>` | Publication sur Internet |
| `homelab ts-serve <svc> [--https-port N]` | HTTPS valide sur le tailnet |
| `homelab node join` / `node add <nom> <ip>` | Multi-machines (Prometheus + Portainer) |
| `homelab homepage` | Régénère le tableau de bord |
| `homelab config show\|get\|set\|edit` | Configuration |
| `homelab self-update [--version vX.Y.Z\|--edge]` | Met à jour l'outil (archive vérifiée par SHA-256) |

Options globales : `--root DIR` (défaut `/srv/homelab`), `--dry-run` (n'exécute rien, montre tout), `--yes`, `--verbose`.

## Services (47)

| Catégorie | Services |
|---|---|
| Administration | portainer, portainer-agent, homepage, ttyd, dozzle |
| Monitoring | prometheus, node-exporter, cadvisor, grafana (dashboard Node Exporter Full préchargé), uptime-kuma, diun |
| Automatisation | n8n, ntfy |
| Sécurité | vaultwarden |
| Documents / outils | paperless, stirling-pdf, it-tools, searxng, mealie, actual, freshrss |
| Cloud / fichiers | nextcloud, syncthing, filebrowser, minio |
| Médias | immich, jellyfin, navidrome, audiobookshelf, calibre-web |
| *arr | sonarr, radarr, lidarr, bazarr, prowlarr, qbittorrent, jellyseerr |
| Dev / science | gitea, code-server, jupyter |
| IA locale | ollama, open-webui |
| Réseau | adguard, pihole, wg-easy, cloudflared |
| Domotique | homeassistant |

Détail des ports, options et secrets : **[docs/SERVICES.md](docs/SERVICES.md)**.

Profils : `minimal`, `monitoring`, `productivity`, `media`, `dev`, `network`, `ai`, `node`, `full`.

## Exemples

```bash
# Changer le port et une option
homelab enable gitea --port 3000 --set GITEA_SSH_PORT=2200

# Monitoring de 3 machines
homelab profile monitoring                    # sur la machine principale
homelab node join                             # sur chaque machine secondaire
homelab node add nas 100.64.0.12              # de retour sur la principale

# Publier Nextcloud sur Internet
homelab config set HL_DOMAIN=mondomaine.com
homelab tunnel setup
homelab expose nextcloud cloud                # → https://cloud.mondomaine.com

# Vaultwarden en HTTPS sur le tailnet uniquement
homelab ts-serve vaultwarden

# Sauvegarde tous les jours à 3 h, copie sur un NAS, rapport de santé à 8 h
homelab config set BACKUP_REMOTE=nas:/volume1/backups/homelab BACKUP_RETENTION_DAYS=14
homelab backup --install-cron "0 3 * * *"
homelab doctor --install-cron "0 8 * * *"
```

## Organisation sur le disque

```
/srv/homelab/
├── homelab.conf                 # ta configuration (chmod 600)
├── services/
│   └── paperless/
│       ├── compose.yml          # copié depuis le catalogue (rafraîchi par `update`)
│       ├── compose.override.yml # TES personnalisations (jamais écrasé)
│       ├── .env                 # ports, chemins, secrets générés (chmod 600)
│       └── data/                # données persistantes
├── backups/<service>/<service>-AAAAMMJJ-HHMMSS.tar.gz
└── nodes/                       # machines suivies par Prometheus
```

Chaque service est un projet Docker Compose indépendant (`hl-<service>`), tous reliés au réseau Docker `homelab` — ils se joignent par nom de conteneur (`http://hl-prometheus:9090`).

## Documentation

- [Installation, mises à jour, versions](docs/INSTALL.md)
- [L'assistant `homelab wizard`](docs/WIZARD.md)
- [Architecture et choix de conception](docs/ARCHITECTURE.md)
- [Personnalisation (overrides, GPU, chemins, disques)](docs/CUSTOMIZE.md)
- [Sécurité](docs/SECURITY.md)
- [Catalogue complet](docs/SERVICES.md)
- [Contribuer / ajouter un service](CONTRIBUTING.md)

## Désinstaller

```bash
homelab down                             # arrête tout (facultatif)
curl -fsSL https://limack0.github.io/homelab-forge/install.sh | bash -s -- --uninstall
# tes données restent dans /srv/homelab tant que tu ne les supprimes pas
```

---

## English summary

`homelab-forge` is a dependency-free Bash CLI that turns a fresh Linux box into a hardened, Docker-based homelab: `homelab bootstrap` (packages, swap, no-sleep, unattended upgrades, Docker, Tailscale, ufw, fail2ban, SSH hardening), 47 ready-made services (`homelab enable immich`), profiles, auto-generated secrets, Homepage dashboard, Prometheus/Grafana monitoring across nodes, PostgreSQL-aware backups and restore, Telegram/ntfy/Discord reports, and public exposure through Cloudflare Tunnel or private HTTPS through `tailscale serve`. Install with `curl -fsSL https://limack0.github.io/homelab-forge/install.sh | bash` (SHA-256-verified release), then run the full-screen `homelab wizard`, which prints the equivalent CLI commands. Website with interactive demos: https://limack0.github.io/homelab-forge. Admin UIs are bound to your Tailscale IP by default, never `0.0.0.0`. The CLI and docs are in French; contributions with English translations are welcome.

## Licence

[MIT](LICENSE)
