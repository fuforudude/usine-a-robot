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
| Objets générés : stockage | Fichiers .rbxm enregistrés à la main, identifiants dans le dépôt, mise à jour de Rojo et Lune | Identifiants dans le dépôt (Lune recrée chaque objet), à reporter dans le plugin | Plus d'enregistrement à la main ; les .rbxm de Studio actuels sont illisibles par Rojo 7.4.4 et Lune 0.8.9 |
| Horizon vu d'en haut | Sol lointain, zoom limité, les deux | Zoom limité : `StarterPlayer.CameraMaxZoomDistance = 40` (default.project.json et test.project.json), bord du monde relevé dans `Carte.luau` : un talus continu (bloc de 6 studs, dessus à 3) collé à la haie, une rangée de bosses basses, une rangée de grandes collines (crête 46) qui dépassent la caméra, usines à leur sommet. Collines = SPHÈRES (taille égale sur les trois axes) | Calcul de rayons (champ 70°, 21:9, caméra à 40 studs jusqu'80° de plongée, tout le sol praticable, haie, talus, collines et usines réelles de Carte.luau, caméra qui passe la haie seulement si la ligne vers la cible la franchit au-dessus de 10) : 0 vue avec du vide sur 2,16 millions (0 aussi sans retenue de la caméra pour les plongées de 30° à 80°, 633 600 vues). La première version (ellipsoïdes) en laissait des fentes : Roblox donne à une Ball de taille inégale la collision d'une sphère de la plus petite dimension (rayon vertical mesuré dans Studio), et le calcul supposait des ellipsoïdes et ignorait les caméras hors de la haie. À refaire si TERRAIN, la haie ou le relief du bord changent |
| Feuillage pâle de l'Arbre | Assombrir, régénérer, laisser | Teinte verte plus soutenue appliquée par la construction (`Decor.luau`, SurfaceAppearance.Color 140, 195, 120 : `Color` d'une MeshPart à TextureID est ignorée) | Même objet, rapide |
| Zoom : recul ou bord caché | 20 studs (vide rare, usine vue par morceaux), 40 + bord relevé, 60 + sol lointain | 40 studs, haie ou collines du bord relevées pour cacher le vide | Usine entière visible depuis l'entrée ; remplace la valeur 20 |
| Tronc olive de l'Arbre teinté | Garder, régénérer | Garder | Peu visible dans le style cartoon |
| Confirmation sur très petit écran | Remonter la fenêtre, cacher le HUD | Remonter la fenêtre quand le bas manque (recouvre un peu le HUD sous le voile) | Rien ne change sur les écrans normaux |
| Contrôle des clés de colonne du HUD | Type vérifié, test local par lecture du texte | Type `CleColonne` vérifié par l'analyse de types ; test par lecture du texte supprimé | Les specs tournent aussi dans `roblox tests` |
| Son de clic | Son livré avec Roblox, aucun | `rbxasset://sounds/volume_slider.ogg` | Sûr de marcher, remplaçable plus tard |

## Plan de détail du monde (World)
- Ambiance : une zone industrielle de jouet, ensoleillée, un après-midi clair (ClockTime 14,5), chaque usine à sa couleur.
- Palette : gazon (110, 186, 84), pavés clairs (232, 226, 210), allée ocre (250, 196, 92), métal sombre (52, 58, 70), accent de la parcelle (rouge, bleu, vert, orange, violet, cyan) et son pastel au sol.
- Matériaux : métal peint (Metal) pour les machines, béton (Concrete) en panneaux pour les dalles, carrelage (CeramicTiles) dans le U, tôle (DiamondPlate) pour les socles et emplacements, Pavement, Brick, Grass, LeafyGrass, WoodPlanks, Rubber pour le tapis ; SmoothPlastic seulement pour les bandes peintes et les fleurs.
- Grand : collines rondes et usines lointaines tout autour (horizon), haie arrondie, deux monuments engrenages, lisière d'arbres et de sapins au fond, cheminées, antennes.
- Moyen : 12 lampadaires de la place et 4 par parcelle (PointLight), bancs, bacs à fleurs le long de l'allée, cadre d'enseigne, bac au centre du U, établi, palettes, emplacements de tôle pour chaque futur bâtiment.
- Petit : fleurs, caisses, barils, cônes en groupes dans les coins libres, buissons en touffes, rochers, joints de dalle, rond d'arrivée, bandes jaunes de zone de travail.
- Bâtiments : générateurs aux arêtes arrondies, couvercle et liseré jaune ; améliorateurs sur pieds de tôle avec liseré ; murs à plinthe, portail rayé, bureau avec auvent et clim, cuve avec tuyau et vanne, entrepôt à porte à lames.
- Objets générés (`bibliotheque/`) : Arbre, Sapin, Buisson, Rocher, Caisses, Baril, Cone, posés par `outils/monde/Decor.luau`.

## Tâches
1. World (Studio à lui) : plan de détail, éclairage, objets générés ou pris au Creator Store, constructions mises à jour, liste des objets à enregistrer. Durée estimée : 1 h 30
2. UI (après la correction tablette en cours) : plan visuel, profondeur, matières, états des boutons. Durée estimée : 50 min
3. Revue et QA en jeu. Durée estimée : 40 min

Durée estimée du jalon : 3 h, enregistrements de l'utilisateur en plus
