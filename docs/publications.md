# Publications

Chaque version publiée est tracée dans le résumé de l'exécution du workflow « Publier » (onglet Actions) : numéro de version Roblox et commit.

Expériences :
- test : « Usine à Robots (test) », universe `10785939650`, place `131433330214094` (https://www.roblox.com/games/131433330214094).
- production : pas encore créée (identifiants à 0 dans `.claude/roblox.json`). Tant qu'ils valent 0, le job `publier-prod` s'arrête avec un message ; la publication de test n'est pas touchée.

## Publier une version
1. Ouvrir une PR vers `main` : le check `verifier` doit être vert.
2. Fusionner la PR. Le workflow « Publier » se lance seul : contrôles, construction, puis publication sur l'expérience de test.
3. Essayer la version sur l'expérience de test (Roblox).
4. Pour la production : onglet Actions, ouvrir l'exécution, « Review deployments », cocher `production`, « Approve and deploy ». Sans approbation, rien ne part en production. **N'approuver que l'exécution la plus récente** : une ancienne exécution en attente publierait une version dépassée.
5. Lire le numéro de version dans le résumé de l'exécution. Pour revenir en arrière, rétablir une version précédente dans Creator Hub (Versions), ou republier une ancienne version : *Re-run all jobs* sur l'ancienne exécution de « Publier ».

## Réglages à faire soi-même (une fois, dans cet ordre)
- [ ] 1. Créer l'expérience de production depuis Studio : ouvrir le jeu (Rojo), *File > Publish to Roblox > Create new experience*, nom « Usine à Robots ». Relever son **Universe ID** et son **Place ID** (Creator Hub, ⋯, Copier). Y régler 6 joueurs au plus par serveur, comme sur l'expérience de test.
- [ ] 2. Créer les environnements GitHub `test` et `production` (Settings, Environments). Pour chacun : *Deployment branches* = `main` seulement. Pour `production` : s'ajouter soi-même en *Required reviewer*.
- [ ] 3. Créer **deux clés Open Cloud** (create.roblox.com, Open Cloud, API Keys), une par expérience, avec le droit `universe-places` en écriture sur cette seule expérience. *Accepted IP Addresses* : `0.0.0.0/0` (les machines GitHub changent d'adresse). Noter la date d'expiration de chaque clé pour la renouveler à temps.
- [ ] 4. Ranger chaque clé dans les secrets **de son environnement** (Settings, Environments, `test` ou `production`, Environment secrets) sous le nom `ROBLOX_API_KEY`. Jamais dans les secrets du dépôt, jamais en local ni dans le dépôt.
- [ ] 5. Reporter les identifiants de production (étape 1) dans `.claude/roblox.json` (`places.prod`), par une PR.
- [ ] 6. Protéger `main` (Settings, Branches) : PR obligatoire, check `verifier` obligatoire.
- [ ] 7. Conseillé : Settings, Actions, General : exiger l'approbation des workflows pour les contributeurs extérieurs.

## Historique
Voir les exécutions du workflow « Publier » ; ajouter ici les retours en arrière et incidents notables.
