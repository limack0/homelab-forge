# Catalogue des services

> Fichier généré par `scripts/gen-services-doc.sh` — ne pas éditer à la main.

Chaque service s'active avec `homelab enable <nom>`. Les ports sont ceux par défaut (modifiables avec `--port`).

## Admin

| Service | Port | Description | Options (`--set`) | Secrets générés |
|---|---|---|---|---|
| [portainer](https://www.portainer.io) | 9000 | Interface web de gestion Docker (multi-machines) | — | — |
| ttyd | 7681 | Terminal web vers l'hôte (via SSH), protégé par mot de passe | `TTYD_USER` `SSH_USER` `SSH_PORT`  | `TTYD_PASSWORD`  |

## Agent

| Service | Port | Description | Options (`--set`) | Secrets générés |
|---|---|---|---|---|
| node-exporter | — | Métriques système de la machine (CPU, RAM, disques, réseau) | — | — |
| portainer-agent | — | Agent Portainer pour piloter cette machine depuis un Portainer central | — | — |

## Ai

| Service | Port | Description | Options (`--set`) | Secrets générés |
|---|---|---|---|---|
| ollama | 11434 | Modèles de langage en local (API compatible OpenAI) | — | — |
| open-webui | 8180 | Interface de chat type ChatGPT pour Ollama ou toute API compatible OpenAI | — | `WEBUI_SECRET_KEY`  |

## Arr

| Service | Port | Description | Options (`--set`) | Secrets générés |
|---|---|---|---|---|
| bazarr | 6767 | Sous-titres automatiques pour Sonarr/Radarr | `DATA_DIR`  | — |
| jellyseerr | 5055 | Demandes de films/séries pour ta famille (lié à Jellyfin + *arr) | — | — |
| lidarr | 8686 | Téléchargement et organisation automatiques de la musique | `DATA_DIR`  | — |
| prowlarr | 9696 | Gestionnaire d'indexeurs pour Sonarr/Radarr/Lidarr | — | — |
| qbittorrent | 8083 | Client BitTorrent avec interface web | `DATA_DIR` `TORRENT_PORT`  | — |
| radarr | 7878 | Téléchargement et organisation automatiques des films | `DATA_DIR`  | — |
| sonarr | 8989 | Téléchargement et organisation automatiques des séries | `DATA_DIR`  | — |

## Automation

| Service | Port | Description | Options (`--set`) | Secrets générés |
|---|---|---|---|---|
| [n8n](https://n8n.io) | 5678 | Automatisation de workflows (alternative à Zapier/Make) | `N8N_VERSION` `N8N_PUBLIC_URL`  | `N8N_ENCRYPTION_KEY`  |
| [ntfy](https://ntfy.sh) | 8088 | Serveur de notifications push auto-hébergé (appli Android/iOS) | `NTFY_BASE_URL`  | — |

## Cloud

| Service | Port | Description | Options (`--set`) | Secrets générés |
|---|---|---|---|---|
| [nextcloud](https://nextcloud.com) | 8082 | Cloud personnel : fichiers, agenda, contacts, synchronisation | `NC_ADMIN_USER` `NC_TRUSTED_DOMAINS`  | `NC_DB_PASSWORD` `NC_ADMIN_PASSWORD`  |

## Dashboard

| Service | Port | Description | Options (`--set`) | Secrets générés |
|---|---|---|---|---|
| [homepage](https://gethomepage.dev) | 3010 | Tableau de bord d'accueil, généré automatiquement depuis tes services | `HOMEPAGE_ALLOWED_HOSTS`  | — |

## Dev

| Service | Port | Description | Options (`--set`) | Secrets générés |
|---|---|---|---|---|
| code-server | 8443 | VS Code dans le navigateur | `CODE_WORKSPACE`  | `CODE_PASSWORD`  |
| [gitea](https://about.gitea.com) | 3300 | Forge Git auto-hébergée (dépôts, PR, CI Actions) | `GITEA_SSH_PORT` `GITEA_ROOT_URL`  | — |

## Documents

| Service | Port | Description | Options (`--set`) | Secrets générés |
|---|---|---|---|---|
| [paperless](https://docs.paperless-ngx.com) | 8200 | Gestion documentaire avec OCR (scans, factures, courriers) | `PAPERLESS_ADMIN_USER` `PAPERLESS_OCR_LANGUAGE` `PAPERLESS_URL`  | `PAPERLESS_DB_PASSWORD` `PAPERLESS_SECRET_KEY` `PAPERLESS_ADMIN_PASSWORD`  |
| [stirling-pdf](https://stirlingpdf.com) | 8084 | Boîte à outils PDF (fusion, découpe, OCR, conversion, signature) | — | — |

## Files

| Service | Port | Description | Options (`--set`) | Secrets générés |
|---|---|---|---|---|
| [filebrowser](https://github.com/sigoden/dufs) | 8095 | Explorateur de fichiers web léger (upload, téléchargement, WebDAV) | `FILES_USER` `FILES_DIR`  | `FILES_PASSWORD`  |
| minio | 9003 | Stockage objet compatible S3 (sauvegardes, applis) | `MINIO_ROOT_USER` `MINIO_API_PORT`  | `MINIO_ROOT_PASSWORD`  |
| [syncthing](https://syncthing.net) | 8384 | Synchronisation de fichiers pair-à-pair entre tes appareils | `SYNC_DIR`  | — |

## Home

| Service | Port | Description | Options (`--set`) | Secrets générés |
|---|---|---|---|---|
| [homeassistant](https://www.home-assistant.io) | 8123 | Domotique : pilote et automatise tous tes objets connectés | — | — |

## Media

| Service | Port | Description | Options (`--set`) | Secrets générés |
|---|---|---|---|---|
| audiobookshelf | 13378 | Livres audio et podcasts, avec appli mobile | `AUDIOBOOKS_DIR` `PODCASTS_DIR`  | — |
| calibre-web | 8085 | Bibliothèque d'ebooks avec lecture en ligne et envoi vers liseuse | `BOOKS_DIR`  | — |
| [immich](https://immich.app) | 2283 | Photos et vidéos (alternative à Google Photos), reconnaissance faciale | `IMMICH_VERSION` `UPLOAD_DIR`  | `IMMICH_DB_PASSWORD`  |
| [jellyfin](https://jellyfin.org) | 8096 | Serveur multimédia (films, séries, musique) — alternative à Plex | `MEDIA_DIR`  | — |
| navidrome | 4533 | Streaming de ta bibliothèque musicale (compatible Subsonic) | `MUSIC_DIR`  | — |

## Monitoring

| Service | Port | Description | Options (`--set`) | Secrets générés |
|---|---|---|---|---|
| cadvisor | 8098 | Métriques par conteneur (CPU, RAM, réseau) pour Prometheus | — | — |
| diun | — | Prévient (Telegram/ntfy) quand une nouvelle version d'image est disponible | `DIUN_SCHEDULE` `DIUN_TG_TOKEN` `DIUN_TG_CHAT`  | — |
| [dozzle](https://dozzle.dev) | 8889 | Journaux de tous les conteneurs en temps réel dans le navigateur | — | — |
| [grafana](https://grafana.com) | 3000 | Tableaux de bord de métriques (Prometheus préconfiguré + dashboard Node Exporter Full) | `GF_ADMIN_USER`  | `GF_ADMIN_PASSWORD`  |
| prometheus | 9090 | Base de métriques (scrape node-exporter, cAdvisor, nœuds distants) | `PROM_RETENTION`  | — |
| [uptime-kuma](https://uptime.kuma.pet) | 3001 | Surveillance de disponibilité (HTTP, ping, ports) avec alertes | — | — |

## Network

| Service | Port | Description | Options (`--set`) | Secrets générés |
|---|---|---|---|---|
| [adguard](https://adguard.com/adguard-home.html) | 3002 | DNS bloqueur de publicités et traqueurs pour tout le réseau | `ADGUARD_SETUP_PORT`  | — |
| cloudflared | — | Cloudflare Tunnel : publie des services sur Internet sans ouvrir de port | `CF_MODE` `CF_CONFIG_PATH` `TUNNEL_TOKEN`  | — |
| pihole | 8053 | DNS bloqueur de publicités (alternative à AdGuard Home) | — | `PIHOLE_PASSWORD`  |
| [wg-easy](https://wg-easy.github.io/wg-easy) | 51821 | Serveur VPN WireGuard avec interface web (alternative à Tailscale) | `WG_PORT`  | — |

## Science

| Service | Port | Description | Options (`--set`) | Secrets générés |
|---|---|---|---|---|
| jupyter | 8890 | JupyterLab (Python scientifique : numpy, pandas, scipy, matplotlib) | `JUPYTER_IMAGE`  | `JUPYTER_TOKEN`  |

## Security

| Service | Port | Description | Options (`--set`) | Secrets générés |
|---|---|---|---|---|
| [vaultwarden](https://github.com/dani-garcia/vaultwarden) | 8081 | Gestionnaire de mots de passe compatible Bitwarden | `VW_DOMAIN` `VW_SIGNUPS_ALLOWED`  | `VW_ADMIN_TOKEN`  |

## Tools

| Service | Port | Description | Options (`--set`) | Secrets générés |
|---|---|---|---|---|
| actual | 5006 | Budget personnel (méthode des enveloppes), rapide et local | — | — |
| freshrss | 8089 | Lecteur de flux RSS auto-hébergé | — | — |
| it-tools | 8086 | Couteau suisse du développeur (encodeurs, générateurs, convertisseurs) | — | — |
| mealie | 9925 | Gestionnaire de recettes et planificateur de repas | `MEALIE_BASE_URL`  | — |
| [searxng](https://docs.searxng.org) | 8087 | Métamoteur de recherche privé, sans pistage | `SEARXNG_BASE_URL`  | `SEARXNG_SECRET`  |

## Profils

| Profil | Description | Services |
|---|---|---|
| `ai` | IA locale : Ollama + Open WebUI (prévoir 8 Go de RAM minimum, idéalement un GPU) | ollama open-webui  |
| `dev` | Atelier de développement : forge Git, éditeur web, terminal, outils, notebooks | gitea code-server ttyd it-tools jupyter  |
| `full` | Le homelab complet de référence (≈ celui de l'auteur) : admin, monitoring, productivité, dev, fichiers | portainer homepage uptime-kuma dozzle prometheus node-exporter cadvisor grafana diun vaultwarden paperless nextcloud immich n8n stirling-pdf gitea code-server ttyd jupyter jellyfin syncthing filebrowser searxng ntfy  |
| `media` | Centre multimédia automatisé (Jellyfin + suite *arr + torrents + demandes) | jellyfin jellyseerr sonarr radarr prowlarr bazarr qbittorrent  |
| `minimal` | L'essentiel pour administrer et surveiller une machine | portainer homepage uptime-kuma dozzle  |
| `monitoring` | Observabilité complète : métriques machine + conteneurs, tableaux de bord, disponibilité, alertes de mises à jour | prometheus node-exporter cadvisor grafana uptime-kuma dozzle diun  |
| `network` | Réseau : DNS filtrant, VPN WireGuard, recherche privée, notifications push | adguard wg-easy searxng ntfy  |
| `node` | Machine secondaire : uniquement les agents (à piloter depuis la machine principale) | node-exporter portainer-agent  |
| `productivity` | Vie numérique auto-hébergée : mots de passe, documents, cloud, photos, automatisation | vaultwarden paperless nextcloud immich n8n stirling-pdf  |
