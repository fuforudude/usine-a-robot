# Usine à Robots : passe de détail

Statut : validée
Date : 2026-12-03

## Besoin
Le joueur arrive dans une usine de robots cartoon, colorée et vivante, au niveau de détail attendu par le plugin Roblox 0.2.0, sans rien changer aux règles du jeu.

## Périmètre
- Dedans : éclairage (Lighting Future, `eclairage/`), sols et horizon, bâtiments et décor avec objets détaillés (`bibliotheque/`), interface avec profondeur et matières.
- Hors périmètre : règles, prix, sauvegarde, remotes, positions de `Disposition.luau`.

## Critères d'acceptation
- [ ] Lighting en Future, avec Atmosphere, Bloom, ColorCorrection et SunRays dans `eclairage/` ; néons des boutons lisibles sans éblouir.
- [ ] Chaque générateur, améliorateur et décor se reconnaît à sa silhouette ; aucun grand aplat en Plastic ou SmoothPlastic sans détail.
- [ ] La vue à hauteur du joueur ne finit jamais sur le vide.
- [ ] Noms, tags, attributs, emprises et passages restent conformes à `Disposition` : `lune run outils/monde/controler.luau` sans défaut.
- [ ] Toujours 60 images/s sur une parcelle complète, budget de pièces et de triangles annoncé.
- [ ] Interface : plan visuel suivi, cadres avec profondeur, boutons avec états (survol, appui, désactivé), lisible sur téléphone.
- [ ] Les objets générés dans Studio sont enregistrés dans `bibliotheque/` et la carte se régénère par Lune.

## Décisions techniques
| Question | Options envisagées | Choix | Raison |
|---|---|---|---|
| Ampleur | Passe complète, éclairage et UI, plus tard | Passe complète | Niveau attendu par le plugin 0.2.0 |
| Style | Cartoon coloré, industriel réaliste, futuriste néon | Cartoon coloré | Lisible sur mobile, une couleur par parcelle |
| Réaction du compteur d'argent | Gains cumulés, seuil, à chaque état | Gains cumulés, environ une fois par seconde | Plus calme, aucun gain oublié |
| Son de clic | Son livré avec Roblox, aucun | `rbxasset://sounds/volume_slider.ogg` | Sûr de marcher, remplaçable plus tard |

## Tâches
1. World (Studio à lui) : plan de détail, éclairage, objets générés ou pris au Creator Store, constructions mises à jour, liste des objets à enregistrer. Durée estimée : 1 h 30
2. UI (après la correction tablette en cours) : plan visuel, profondeur, matières, états des boutons. Durée estimée : 50 min
3. Revue et QA en jeu. Durée estimée : 40 min

Durée estimée du jalon : 3 h, enregistrements de l'utilisateur en plus
