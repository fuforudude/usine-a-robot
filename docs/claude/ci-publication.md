# CI et publication (détail)

Pointeur depuis `CLAUDE.md`. Historique et réglages restants : `docs/publications.md`.

## verifier.yml
- `.github/workflows/verifier.yml` : check `verifier` sur chaque PR vers `main` (et appelé par `publier.yml`). Sans secret. Installe les outils de `rokit.toml` (action locale `.github/actions/outils`), `wally install`, la bibliothèque standard Roblox de Selene, puis lance `node outils/tout-verifier.mjs`.
- `outils/tout-verifier.mjs` enchaîne et s'arrête au premier échec en disant lequel : `stylua --check src tests outils`, `selene src`, `node outils/analyser-types.mjs`, `node --test outils/publier.test.mjs outils/integrer.test.mjs`, tests Lune (`outils/tests/lancer-specs.luau`), génération de la carte et carte commitée = carte générée (déterministe : tout octet changé dans `monde/` est un échec, sauf si l'empreinte arrondie de `outils/monde/empreinte.luau` est identique, écart flottant entre machines accepté avec un avertissement), `outils/monde/controler.luau`, `rojo build`. Une quinzaine de secondes en local.
- Équivalent local : `lourd node outils/tout-verifier.mjs` (`--cartes` pour la seule partie carte).

## publier.yml
- À chaque push sur `main` : `verifier`, puis `construire` (artefact `jeu-rbxl`), puis `publier-test` (environnement GitHub `test`, expérience de test, automatique), puis `publier-prod` (environnement `production`, derrière approbation). `construire` régénère la carte et relance son contrôle (`node outils/tout-verifier.mjs --cartes`) avant `rojo build` : la carte publiée est la carte vérifiée. Le même `jeu.rbxl` va en test puis en production. Chaque cible a son groupe de concurrence (`publier-test`, `publier-prod`), jamais annulé.
- Publication par la CI après fusion (`outils/publier.mjs`) : plus de publication manuelle depuis Studio ni par `roblox publier`. Deux clés Open Cloud, une par expérience : secret `ROBLOX_API_KEY` de son environnement (`test` ou `production`, limités à la branche `main`), jamais du dépôt, jamais en local. Les identifiants des places viennent de `.claude/roblox.json` : s'ils valent 0 (production pas encore créée), le job s'arrête avec un message.
- Approuver la production : onglet Actions, exécution « Publier », « Review deployments », cocher `production`, « Approve and deploy ». Sans approbation, rien n'est publié en production.
- Version publiée : résumé de l'exécution (numéro de version Roblox et commit), pour `publier-test` et `publier-prod`.
