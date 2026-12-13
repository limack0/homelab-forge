# Architecture

## Principes

1. **Zéro dépendance** : Bash 4.4+, coreutils, Docker. Pas d'Ansible, pas de Python, pas d'agent.
2. **Idempotent** : toute commande peut être relancée sans casser l'existant (secrets conservés, fichiers de config jamais écrasés).
3. **Lisible** : un service = un dossier `services/<nom>/` avec un `compose.yml` standard. Si tu abandonnes l'outil demain, tes stacks restent des projets Docker Compose ordinaires.
4. **Privé par défaut, public par choix** : liaison des ports à `HL_BIND_IP`, publication explicite via tunnel.

## Composants

```
homelab                  point d'entrée (analyse des options, dispatch)
lib/common.sh            journalisation, dry-run, sudo, crontab, helpers
lib/config.sh            assistant init, homelab.conf
lib/bootstrap.sh         préparation de l'hôte (étapes boot_*)
lib/services.sh          catalogue, enable/disable, rendu du .env, profils, status
lib/backup.sh            sauvegarde/restauration
lib/notify.sh            Telegram, ntfy, Discord
lib/expose.sh            Cloudflare Tunnel, tailscale serve
lib/nodes.sh             multi-machines (cibles Prometheus)
lib/doctor.sh            diagnostic
lib/homepage.sh          génération du tableau de bord
services/<nom>/          catalogue (service.conf, compose.yml, files/, hook.sh)
profiles/<nom>.list      ensembles de services
```

## Anatomie d'un service

```
services/paperless/
├── service.conf   # métadonnées (variables bash)
├── compose.yml    # Docker Compose, variables ${…} résolues depuis .env
├── files/         # (optionnel) config initiale copiée une seule fois
└── hook.sh        # (optionnel) exécuté après le rendu du .env
```

`service.conf` :

| Variable | Rôle |
|---|---|
| `DESCRIPTION`, `CATEGORY` | Affichage (`list`, Homepage) |
| `PORT` | Port hôte par défaut (vide = pas d'interface web) |
| `INTERNAL_PORT` | Port dans le conteneur (pour `expose`) |
| `CONTAINER` | Conteneur principal (défaut `hl-<nom>`) |
| `SECRETS` | Variables générées aléatoirement (32 caractères) |
| `VARS` | Options `CLE=défaut` modifiables avec `--set`. Jetons : `@ROOT@`, `@HOST@`, `@DOMAIN@`, `@TG_TOKEN@`, `@TG_CHAT@` |
| `REQUIRES` | Services activés automatiquement avant |
| `BACKUP_PG` | `conteneur:utilisateur:base` → `pg_dump` avant l'archive |
| `BACKUP_EXCLUDE` | Chemins exclus de l'archive (ex. dossier brut de PostgreSQL) |
| `URL_PATH`, `SCHEME`, `ICON`, `WEBSITE`, `NOTES` | Affichage |

Variables toujours disponibles dans `compose.yml` : `HL_BIND_IP`, `HL_PORT`, `HL_DATA` (dossier de données du service), `HL_ROOT`, `HL_NETWORK`, `HL_DOMAIN`, `HL_HOSTNAME`, `TZ`, `PUID`, `PGID`.

## Rendu du `.env`

À chaque `enable`, le `.env` est reconstruit : valeurs communes depuis `homelab.conf`, puis pour chaque secret la valeur existante (sinon une nouvelle), pour chaque option la valeur `--set`, sinon l'existante, sinon le défaut. On peut donc relancer `enable` pour changer une option sans perdre ses mots de passe.

## Réseau

- Un réseau Docker externe `homelab` relie toutes les stacks : les services se joignent par nom de conteneur.
- Les ports sont publiés sur `HL_BIND_IP` :
  - `tailscale` → IP 100.x de la machine (recommandé : accessible depuis tous tes appareils, invisible d'Internet)
  - `lan` → IP locale ; `local` → 127.0.0.1 ; `all` → 0.0.0.0
- Docker insère ses règles iptables avant ufw : un port publié sur `0.0.0.0` est joignable même si ufw le « bloque ». D'où la liaison explicite.
- Le bootstrap autorise les ponts Docker (`172.16.0.0/12`) à joindre l'hôte : sans ça, ufw bloque silencieusement Prometheus → node-exporter ou un conteneur → un service de l'hôte.
- Services en réseau hôte (node-exporter, homeassistant) : protégés par ufw, pas par la liaison Docker.

## Exposition publique

`homelab tunnel setup` crée un tunnel Cloudflare géré localement (`config.yml` + identifiants). `homelab expose svc hote` ajoute une règle d'entrée `hote → http://hl-svc:port` et l'enregistrement DNS. Aucun port n'est ouvert sur la box. Mode alternatif : `homelab tunnel token` pour un tunnel géré dans le tableau de bord Cloudflare.

## Planification

Les tâches récurrentes (sauvegarde, rapport) passent par la **crontab de l'utilisateur**, avec un marqueur `# homelab:<nom>` pour les remplacer proprement. C'est plus fiable que les planificateurs internes des applications.

## Multi-machines

- Machine secondaire : `homelab node join` → node-exporter (lié à son IP Tailscale) + portainer-agent.
- Machine principale : `homelab node add <nom> <ip>` → fichier `file_sd` de Prometheus, rechargé automatiquement ; ajout de l'agent dans Portainer.
