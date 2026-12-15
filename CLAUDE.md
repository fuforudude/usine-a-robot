# Usine à Robots

Tycoon Roblox, 6 joueurs au plus par serveur (réglage dans le Creator Hub ; places de test et de production : deux expériences séparées). Ni combat ni achats Robux en v1. Spec : `docs/specs/2026-11-25-tycoon-v1.md`.

## Règles du jeu et du dépôt
- Studio n'est jamais la source du code : tout vit dans `src/` (Rojo). Une modification faite dans Studio est perdue si elle n'est pas reportée dans `src/`.
- Cartes et décors : `monde/` (.rbxm) est généré par les scripts Lune de `outils/monde/`. `outils/monde/monde.json` dit qui est l'auteur d'une carte : `"auteur": "utilisateur"` signifie retouchée à la main, jamais régénérée.
- Objets générés ou importés dans Studio : stockés par identifiants d'assets dans `bibliotheque/objets.json`, recréés par `outils/monde/objet.luau`. Pour en ajouter un : lancer `outils/monde/lire-objet.luau` dans Studio (execute_luau) et coller l'entrée rendue, sans enregistrer de .rbxm à la main.
- Places : `.claude/roblox.json`. Historique des publications : `docs/publications.md`.

## Vérifier
- `lourd node outils/tout-verifier.mjs` : la commande de la CI (format, lint, types, tests, carte, Rojo). Elle régénère `monde/` : une carte pas à jour est réécrite, à commiter. `--cartes` pour la seule partie carte.
- `roblox verifier` : la vérification locale du plugin (format, lint, types, construction).
- Pendant le travail : `lune run outils/monde/controler.luau`, `node outils/analyser-types.mjs`. Les tests Lune (`outils/tests/lancer-specs.luau`, après `wally install`) passent par la commande de la CI.
- Tests TestEZ dans `tests/` (`*.spec.luau`), absents de la version publiée.
- Aucune clé Open Cloud en local ni dans le dépôt : jamais `roblox tests` ni `roblox publier` depuis la machine.
- Un hook `Stop` (`.claude/hooks/verif-luau.mjs`) lance `stylua --check` (`src tests outils`) et `selene` (`src`) sur les `.luau` modifiés.

## CI et publication
- Check `verifier` sur chaque PR vers `main`. Carte commitée = carte générée (génération déterministe) : tout octet changé dans `monde/` est un échec (sauf écart flottant, voir `docs/claude/ci-publication.md`).
- Publication par la CI seulement, après fusion sur `main` : test automatique. La production attend l'approbation de l'utilisateur (onglet Actions, « Review deployments ») : Claude ne l'approuve ni ne la déclenche jamais. Une clé Open Cloud par expérience, secret `ROBLOX_API_KEY` de son environnement GitHub (`test`, `production`), jamais un secret du dépôt.
- Procédure détaillée, workflows et réglages restants : `docs/claude/ci-publication.md`, `docs/publications.md`.

## Corrigé deux fois
Une correction demandée deux fois par l'utilisateur s'ajoute ici, en une ligne, avec la règle à suivre.
