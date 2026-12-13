# Personnalisation

## Surcharger un service sans toucher au catalogue

Crée `/srv/homelab/services/<svc>/compose.override.yml` : il est fusionné automatiquement et n'est jamais écrasé par `homelab update`.

```yaml
# /srv/homelab/services/jellyfin/compose.override.yml — transcodage matériel Intel/AMD
services:
  jellyfin:
    devices:
      - /dev/dri:/dev/dri
    group_add:
      - "993"   # gid du groupe render : getent group render | cut -d: -f3
```

```yaml
# GPU NVIDIA pour ollama (nécessite nvidia-container-toolkit)
services:
  ollama:
    deploy:
      resources:
        reservations:
          devices:
            - driver: nvidia
              count: all
              capabilities: [gpu]
```

```yaml
# Monter un disque supplémentaire dans Nextcloud
services:
  nextcloud:
    volumes:
      - /mnt/disque2/partage:/mnt/partage
```

Puis `homelab up <svc>`.

## Options et chemins

```bash
homelab info immich                                   # liste les options
homelab enable immich --set UPLOAD_DIR=/mnt/photos    # change une option (secrets conservés)
homelab enable jellyfin --set MEDIA_DIR=/mnt/media --port 8097
```

Les dossiers de médias par défaut suivent la structure recommandée par les guides *arr :

```
/srv/homelab/data/
├── media/{movies,tv,music,books,audiobooks}
├── torrents/
└── photos/
```

## Configuration globale

```bash
homelab config show
homelab config set TZ=Europe/Paris BACKUP_RETENTION_DAYS=30
homelab config set HL_BIND=lan       # puis relance `homelab enable <svc>` pour chaque service
```

Clés principales de `homelab.conf` :

| Clé | Défaut | Rôle |
|---|---|---|
| `HL_BIND` / `HL_BIND_IP` | tailscale | Où publier les ports |
| `HL_DOMAIN` | — | Domaine Cloudflare pour `expose` |
| `BOOT_PACKAGES` / `BOOT_EXTRA_PACKAGES` | outils de base | Paquets du bootstrap |
| `BOOT_SWAP_SIZE` | 4G | Swap minimum garanti (0 = ne pas toucher) |
| `BOOT_DISABLE_SLEEP` | 1 | Masque la veille, ignore le capot |
| `BOOT_HARDENING` / `BOOT_SSH_HARDENING` | 1 | ufw + fail2ban / durcissement sshd |
| `SSH_PORT` | 22 | Port SSH (géré aussi pour ssh.socket) |
| `BOOT_TAILSCALE`, `TAILSCALE_AUTHKEY`, `TAILSCALE_SSH` | | Tailscale |
| `NOTIFY_TELEGRAM_TOKEN`, `NOTIFY_TELEGRAM_CHAT_ID`, `NOTIFY_NTFY_URL`, `NOTIFY_DISCORD_WEBHOOK` | | Notifications |
| `NOTIFY_ON_BACKUP_SUCCESS` | 0 | Notifier aussi les sauvegardes réussies |
| `BACKUP_DIR`, `BACKUP_RETENTION_DAYS`, `BACKUP_REMOTE`, `BACKUP_STOP_CONTAINERS` | | Sauvegardes |

## Ajouter ton propre service

Copie un dossier de `services/` (ex. `it-tools`) dans le dépôt, adapte `service.conf` et `compose.yml`, puis `homelab enable mon-service`. Voir [CONTRIBUTING.md](../CONTRIBUTING.md) pour le proposer à tout le monde.
