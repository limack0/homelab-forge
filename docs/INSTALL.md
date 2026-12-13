# Installation et mises à jour

## En une ligne

```bash
curl -fsSL https://limack0.github.io/homelab-forge/install.sh | bash
```

Ce que fait l'installateur, dans l'ordre :

1. trouve la **dernière version publiée** (redirection de `github.com/…/releases/latest`, sans passer par l'API, donc sans limite de requêtes) ;
2. télécharge `homelab-forge-vX.Y.Z.tar.gz` et `SHA256SUMS` depuis la [release GitHub](https://github.com/limack0/homelab-forge/releases) ;
3. **vérifie la somme SHA-256** de l'archive — en cas d'écart, il s'arrête sans rien modifier ;
4. prépare la nouvelle version à côté de l'ancienne, puis échange les deux dossiers d'un coup (`/opt/homelab-forge`) ;
5. crée le lien `/usr/local/bin/homelab` et l'autocomplétion bash.

Tout le script est contenu dans une fonction appelée à la dernière ligne : si le téléchargement est interrompu, bash n'exécute rien à moitié. Seuls `curl` (ou `wget`), `tar` et `sha256sum` sont nécessaires — plus besoin de git.

## Options

On les passe après `bash -s --` :

```bash
curl -fsSL https://limack0.github.io/homelab-forge/install.sh | bash -s -- --version v1.1.0
```

| Option | Effet |
|---|---|
| `--version vX.Y.Z` | Installe une version précise (aussi pour revenir en arrière) |
| `--edge` | Suit la branche `main` via git (nouveautés pas encore publiées) |
| `--user` | Sans sudo : `~/.local/share/homelab-forge` et `~/.local/bin/homelab` |
| `--dir DIR` | Dossier d'installation |
| `--bin-dir DIR` | Dossier du lien `homelab` |
| `--tarball F --sha256sums S` | Installe une archive déjà téléchargée (machine hors ligne) |
| `--uninstall` | Supprime l'outil ; **tes services et leurs données ne sont jamais touchés** |

Variables d'environnement équivalentes : `HOMELAB_FORGE_VERSION`, `HOMELAB_FORGE_DIR`, `HOMELAB_FORGE_REPO` (pour un fork : `propriétaire/dépôt`).

Sans `sudo` disponible et sans être root, l'installateur passe tout seul en mode `--user`.

## Lire avant d'exécuter

```bash
curl -fsSLO https://limack0.github.io/homelab-forge/install.sh
less install.sh
bash install.sh
```

## Vérifier une archive à la main

```bash
V=v1.1.0
curl -fsSLO https://github.com/limack0/homelab-forge/releases/download/$V/homelab-forge-$V.tar.gz
curl -fsSLO https://github.com/limack0/homelab-forge/releases/download/$V/SHA256SUMS
sha256sum --check --ignore-missing SHA256SUMS
```

## Machine sans Internet

Télécharge l'archive et `SHA256SUMS` ailleurs, copie-les, puis :

```bash
bash install.sh --tarball homelab-forge-v1.1.0.tar.gz --sha256sums SHA256SUMS
```

(Les images Docker des services, elles, doivent quand même être téléchargées.)

## Mettre à jour

```bash
homelab self-update                    # dernière version
homelab self-update --version v1.0.0   # version précise (retour arrière)
homelab self-update --edge             # branche main
```

`self-update` relance l'installateur embarqué avec le même dossier. Une installation v1.0 (faite avec `git clone` dans `/opt/homelab-forge`) passe automatiquement aux versions publiées. Un dépôt git de développement n'est jamais écrasé : utilise `git pull`.

La mise à jour de l'outil ne touche ni `homelab.conf`, ni tes services. Pour mettre à jour les **images** des services : `homelab update`.

## Désinstaller

```bash
homelab down                         # arrête les services (facultatif)
curl -fsSL https://limack0.github.io/homelab-forge/install.sh | bash -s -- --uninstall
# tes données restent dans /srv/homelab tant que tu ne les supprimes pas
```

## Publier une version (mainteneurs)

1. Mettre `HL_VERSION` à jour dans `homelab` et ajouter une section `## X.Y.Z — AAAA-MM-JJ` dans `CHANGELOG.md`.
2. `git tag vX.Y.Z && git push origin vX.Y.Z`.
3. Le workflow **Release** vérifie la cohérence tag / version / changelog, relance les tests, publie l'archive et `SHA256SUMS`, puis installe la version publiée sur Ubuntu 24.04 et Debian 12 avec la commande en une ligne.
