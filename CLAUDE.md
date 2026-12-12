# Usine à Robots

Tycoon Roblox : chaque joueur reçoit une parcelle, y achète des machines qui fabriquent des robots sur convoyeurs, les vend, agrandit l'usine, puis renaît avec un multiplicateur. Jusqu'à 6 joueurs par serveur. Ni combat ni achats Robux en v1. Spec : `docs/specs/2026-11-25-tycoon-v1.md`.

## Jeu Roblox
- Code Luau dans `src/` (`serveur/`, `client/`, `partage/`), synchronisé dans Studio par Rojo (`rojo serve`). Studio n'est jamais la source du code : une modification faite dans Studio est perdue si elle n'est pas reportée dans `src/`.
- Cartes et décors dans `monde/` (fichiers .rbxm), générés par les scripts Lune de `outils/monde/` ; `outils/monde/monde.json` dit qui en est l'auteur. Une carte retouchée à la main dans Studio (« auteur » : « utilisateur ») n'est plus jamais régénérée.
- Objets générés ou importés dans Studio (arbres, rochers…) : stockés par identifiants d'assets dans `bibliotheque/objets.json`, recréés par `outils/monde/objet.luau` (`R.charger`). Pour en ajouter un : lancer `outils/monde/lire-objet.luau` dans Studio (execute_luau) et coller l'entrée rendue. Plus d'enregistrement .rbxm à la main.
- Tests TestEZ dans `tests/` (`*.spec.luau`), absents de la version publiée. En local, sans Roblox : `lune run outils/tests/lancer-specs.luau` (`tests/partage`, `tests/serveur`, et les services sur faux Roblox dans `outils/tests/services`, après `wally install`). Types : `node outils/analyser-types.mjs`. Carte : `lune run outils/monde/controler.luau`.
- `roblox verifier` (format, lint, construction), `roblox tests` (tests dans le cloud, place de test), `roblox publier test`. `roblox publier prod` seulement avec l'accord explicite de l'utilisateur.
- Places : `.claude/roblox.json`. Historique des publications : `docs/publications.md`.
- Creator Hub : 6 joueurs au plus par serveur, sur les places de test et de production (deux expériences séparées).
