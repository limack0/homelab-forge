# Sécurité

## Ce que fait le bootstrap

| Mesure | Détail |
|---|---|
| Pare-feu | ufw : entrant refusé, SSH en `limit`, Tailscale et ponts Docker autorisés |
| fail2ban | jail sshd, bannissement 1 h après 5 échecs, tailnet en liste blanche |
| SSH | root interdit ; mot de passe désactivé **uniquement si** une clé est présente dans `authorized_keys` (pas de risque de te verrouiller dehors) ; config validée par `sshd -t` avant rechargement |
| Mises à jour | unattended-upgrades (sécurité) |
| Logs Docker | rotation 3 × 10 Mo |
| Disponibilité | veille masquée (un serveur endormi = services coupés) |

## Ce que fait l'outil

- Ports publiés sur `HL_BIND_IP` uniquement (Tailscale par défaut).
- Secrets aléatoires de 32 caractères, `.env` et `homelab.conf` en `chmod 600`.
- `homelab config show` masque les jetons.
- `homelab expose` demande confirmation et rappelle de vérifier l'authentification du service.

## Ce qui reste de ta responsabilité

- **Avant d'exposer un service sur Internet**, assure-toi qu'il a une authentification solide (certains — it-tools, stirling-pdf, dozzle, searxng — n'en ont pas). Pour ceux-là, ajoute [Cloudflare Access](https://developers.cloudflare.com/cloudflare-one/applications/) devant le tunnel, ou garde-les sur le tailnet.
- Change les mots de passe par défaut des services qui en imposent un (mealie, calibre-web) — `homelab enable` te le rappelle.
- Désactive les inscriptions publiques (Vaultwarden : `--set VW_SIGNUPS_ALLOWED=false`) après avoir créé ton compte.
- `portainer`, `dozzle`, `homepage`, `cadvisor` ont accès au socket Docker (= root sur l'hôte) : ne les expose jamais publiquement.
- Teste tes restaurations : une sauvegarde jamais restaurée n'est pas une sauvegarde.

## Signaler une vulnérabilité

Ouvre une [issue privée de sécurité](https://github.com/limack0/homelab-forge/security/advisories/new) plutôt qu'une issue publique.
