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

## Tests

```bash
tests/cli.sh                    # CLI, assistant (mode texte), installateur — sans démarrer de conteneur
tests/validate-services.sh      # catalogue
```

L'assistant se teste en mode texte : les réponses sont lues sur l'entrée standard (`printf '%s\n' … | homelab --dry-run wizard --text`). Toujours `--dry-run` ou l'action « config » dans les tests : sinon de vrais conteneurs démarrent.

## Site et démos

- Le site (`site/`) est publié sur GitHub Pages par `.github/workflows/pages.yml` ; aperçu local : `scripts/gen-site.sh /tmp/site && python3 -m http.server -d /tmp/site` (pandoc pour les pages de doc).
- Les démos asciinema (`site/casts/*.cast`) et les GIF du README (`docs/assets/*.gif`) se régénèrent avec :
  ```bash
  python3 -m venv .venv && .venv/bin/pip install asciinema pexpect
  PATH=.venv/bin:$PATH .venv/bin/python scripts/demo/record.py --agg /chemin/vers/agg \
      --replace /mon/point/de/montage=/mnt/data --forbid mon-domaine.fr
  ```
  Le script travaille dans un dossier jetable, force le nom de machine `homelab`, remplace les chemins locaux et **refuse l'enregistrement** si le nom de ta machine, ton dossier personnel ou un texte `--forbid` y apparaît. Relis quand même le résultat avant de commiter : le dépôt est public.

## Publier une version

1. `HL_VERSION` dans `homelab` + section `## X.Y.Z — AAAA-MM-JJ` dans `CHANGELOG.md`.
2. `git tag vX.Y.Z && git push origin vX.Y.Z` — le workflow Release fait le reste (voir [docs/INSTALL.md](docs/INSTALL.md)).

## Style

- Bash strict (`set -Eeuo pipefail`), compatible shellcheck.
- Toute action système passe par `run`/`as_root`/`write_root_file` pour respecter `--dry-run`.
- Messages utilisateur en français, clairs, avec la commande à lancer en cas d'erreur.
