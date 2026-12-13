# L'assistant `homelab wizard`

![Assistant homelab wizard](assets/wizard.gif)

`homelab wizard` pose une douzaine de questions dans une interface plein écran, avec des cases à cocher, puis lance l'installation. Il ne fait rien de plus que les commandes `init`, `bootstrap`, `enable` et `--install-cron` : à la fin, il **affiche les commandes équivalentes**, pour que tout ce qui a été choisi dans l'assistant puisse être refait sans lui.

## Les écrans

| # | Question | Commande équivalente |
|---|---|---|
| 1–2 | Nom de la machine, fuseau horaire | `init --hostname --tz` |
| 3 | Liaison des interfaces : Tailscale, LAN, local, partout | `init --bind` |
| 4 | Préparation : durcissement, Tailscale, SSH Tailscale, mises à jour auto, anti-veille | `init --no-hardening --no-tailscale --tailscale-ssh --no-unattended --keep-sleep` |
| 5 | Taille du swap | `init --swap` |
| 6 | Clé Tailscale (seulement si Tailscale n'est pas déjà connecté) | `init --tailscale-authkey` |
| 7 | Domaine public pour Cloudflare Tunnel | `init --domain` |
| 8–9 | Notifications : Telegram, ntfy ou Discord | `init --telegram-token --telegram-chat`, `--ntfy`, `--discord` |
| 10 | Profil de départ (ou « perso ») | `init --profile` |
| 11 | Une case par service, pré-cochée selon le profil et les services déjà actifs | `enable <services…>` |
| 12–13 | Sauvegarde nocturne + rétention, bilan de santé quotidien | `backup --install-cron`, `doctor --install-cron`, `init --backup-retention` |
| 14 | Quoi exécuter : tout / configuration + services / configuration seule | `bootstrap` ou non |

Puis un récapitulatif avec les commandes équivalentes ; rien n'est exécuté avant d'avoir répondu **Oui**. Les jetons (Telegram, Discord, ntfy, clé Tailscale) sont masqués à l'écran.

Si une configuration existe déjà, l'assistant reprend ses valeurs comme valeurs par défaut : relancer `homelab wizard` permet d'ajouter des services ou de changer une option.

## Les modes d'affichage

| Mode | Quand | Forcer |
|---|---|---|
| whiptail | Par défaut s'il est installé (Debian/Ubuntu : paquet `whiptail`) | `HL_UI=whiptail` ou `--ui whiptail` |
| dialog | Si whiptail est absent | `HL_UI=dialog` |
| texte | Pas de terminal interactif, `--yes`, ou aucun des deux outils | `homelab wizard --text` |

Le mode texte numérote les choix. Pour les listes à cocher : Entrée garde la sélection proposée, `3 7 gitea` remplace la sélection, `+gitea -dozzle` ajoute ou retire.

## Sans rien exécuter

```bash
homelab --dry-run wizard         # pose les questions, montre le plan, n'exécute rien
homelab --yes --dry-run wizard   # plan avec toutes les valeurs par défaut
```

## Rejouer une installation

Après exécution, `/srv/homelab/wizard-replay.sh` contient les commandes lancées (`chmod 600`, car il contient tes jetons). Sur une autre machine, après avoir installé homelab-forge :

```bash
bash wizard-replay.sh
```

## Automatiser les réponses

Le mode texte lit les réponses sur l'entrée standard, une par ligne (ligne vide = valeur par défaut). C'est ainsi que l'assistant est testé en CI :

```bash
printf '%s\n' srv1 Europe/Paris lan -tailscale 0 '' 1 minimal '+gitea' '' '' config | homelab wizard --text
```

Pour une installation non interactive, préfère toutefois les commandes directes (`homelab --yes setup …`), dont l'interface est stable.
