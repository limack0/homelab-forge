# Contribuer

Merci ! Les contributions les plus utiles : nouveaux services, corrections de compose, traductions (anglais), retours sur d'autres distributions.

## Ajouter un service

1. Crée `services/<nom>/service.conf` et `services/<nom>/compose.yml` (inspire-toi de `services/it-tools` pour un service simple, `services/paperless` pour un service avec base de données).
2. Règles du catalogue :
   - `container_name: hl-<nom>` (et `hl-<nom>-db`, `hl-<nom>-redis`… pour les annexes) ;
   - ports publiés sous la forme `"${HL_BIND_IP}:${HL_PORT}:<port interne>"` — jamais `0.0.0.0` codé en dur ;
   - données dans `${HL_DATA}` (bind mount, pour que les sauvegardes les incluent) ;
   - `restart: unless-stopped` ; bloc `networks: default: name: ${HL_NETWORK}, external: true` ;
   - mots de passe dans `SECRETS`, jamais en clair ;
   - `PORT` par défaut unique dans le catalogue (vérifié par la CI) ;
   - base PostgreSQL : renseigne `BACKUP_PG` et exclue le dossier brut avec `BACKUP_EXCLUDE`.
3. Ajoute-le à un profil si pertinent.
4. `scripts/gen-services-doc.sh` pour régénérer `docs/SERVICES.md`.
5. Vérifie :
   ```bash
   tests/validate-services.sh      # métadonnées, ports, docker compose config
   tests/cli.sh                    # tests de la CLI
   shellcheck -x homelab lib/*.sh
   ```

## Style

- Bash strict (`set -Eeuo pipefail`), compatible shellcheck.
- Toute action système passe par `run`/`as_root`/`write_root_file` pour respecter `--dry-run`.
- Messages utilisateur en français, clairs, avec la commande à lancer en cas d'erreur.
