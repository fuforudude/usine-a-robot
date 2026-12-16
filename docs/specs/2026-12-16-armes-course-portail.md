# Usine à Robots : course, armes et vol d'argent, portail de base, étage à pleine largeur

Statut : validée (2026-12-16)

## Besoin du joueur
Le joueur peut courir, s'armer et attaquer les autres pour leur voler leur argent ; il protège sa base par un portail et dépense vite pour ne pas se faire voler. L'immeuble est un vrai bloc : les murs du bas montent jusqu'au plancher de l'étage, qui a la même largeur que le rez-de-chaussée.

## Décisions de l'utilisateur
| Sujet | Options présentées | Choix |
|---|---|---|
| Course | Touche maintenue, endurance, toujours rapide | Touche maintenue (Maj sur PC, gâchette sur manette), sans limite |
| Course sur mobile | Petit bouton, non | Pas de bouton : pas de course sur mobile (aucun élément ajouté à l'écran) |
| Argent volé | Compte entier, argent porté, une part | « Argent porté » = l'argent du compte : le tueur prend l'argent du compte de la victime (25 % depuis la QA, voir « Après la QA »). Le collecteur, lui, n'est pas volable : il est l'endroit sûr |
| Se mettre à l'abri | En dépensant, dans sa base, coffre | En dépensant seulement |
| Armes | Boutons de décor → armes, râtelier unique | Les boutons de décor de la rangée de droite du rez-de-chaussée deviennent des armes ; la statue (et le bureau) restent des décors |
| Type d'armes | Corps à corps, distance, les deux | Les deux : premières armes au corps à corps, les plus chères à distance |
| Prendre une arme | — | Acheter une arme fait apparaître un **porte-arme** à son emplacement (gardé, sauvegardé). Cliquer sur un porte-arme met l'arme dans l'inventaire. On peut se servir sur **n'importe quel** porte-arme, même dans une base ennemie |
| Inventaire | — | Il se vide à la mort |
| Zone de combat | Partout sauf sa base, partout, hors des bases | Partout, y compris dans les bases |
| Mort | Réapparition protégée, sans protection | Réapparition dans sa base après quelques secondes, avec quelques secondes d'invulnérabilité |
| Portail | Toute la parcelle, la porte seulement | Un champ de force dans la porte du mur avant : seul le propriétaire passe |
| Arrivée du portail | Avec le mur avant, bouton à part | Un bouton d'achat à part (« Portail de sécurité »), dans la règle des 30 s, après le mur avant |
| Étage | — | Les murs du rez-de-chaussée montent jusqu'au plancher de l'étage (plus d'écart) ; le plancher de l'étage 1 a la même emprise que le rez-de-chaussée ; l'étage reste à sa hauteur |

Hypothèse à confirmer : « les déco à gauche » = la rangée de 5 décors le long d'un mur latéral (cuve, antenne, cheminée, panneaux solaires, entrepôt) ; le bureau près de l'entrée et la statue au centre restent des décors.

## Critères d'acceptation (jouables)
1. Sur PC, maintenir Maj fait courir (vitesse plus grande), relâcher fait marcher ; manette : une gâchette ; aucun élément ajouté à l'écran.
2. Acheter un bouton d'arme fait apparaître un porte-arme à son emplacement ; cliquer dessus met l'arme dans l'inventaire (barre d'outils Roblox) ; n'importe quel joueur peut se servir sur n'importe quel porte-arme.
3. Les armes blessent les autres joueurs partout ; la plus faible est au corps à corps, les plus chères tirent à distance ; les dégâts sont décidés par le serveur.
4. Tuer un joueur transfère 25 % de l'argent de son compte au tueur (aussi en cas de mort ou de départ dans les 10 s après un coup), avec un message aux deux ; le collecteur de la victime n'est pas touché.
5. La victime réapparaît dans sa base avec un inventaire vide et quelques secondes d'invulnérabilité.
6. Après l'achat du « Portail de sécurité », un autre joueur ne peut plus passer la porte du mur avant ; le propriétaire passe librement.
7. Les murs du rez-de-chaussée touchent le plancher de l'étage ; le plancher de l'étage couvre toute l'emprise du rez-de-chaussée ; plus de vide entre les deux.
8. Les porte-armes et le portail sont sauvegardés comme les autres achats ; l'inventaire ne l'est pas.

## Propositions à valider (Gameplay les chiffre)
- Vitesse de course, points de vie, dégâts, cadence et portée de chaque arme, durée d'invulnérabilité, prix des armes et du portail (règle des 30 s).
- Anti-triche : coups validés par le serveur (distance, cadence, cible vivante), pas de vol sur un joueur invulnérable, pas de gain en se tuant soi-même ou entre comptes d'un même serveur au-delà de ce qui est permis par la règle.

## Tâches
1. **Gameplay** (d'abord, contrats) : catalogue (5 armes à la place des 5 décors, portail de sécurité), vie et dégâts côté serveur, transfert d'argent à la mort, réapparition protégée, course (client, vitesse fixée dans `Reglages`), remotes d'attaque validés, profil inchangé sauf nouveaux identifiants d'achat ; fournit les noms des porte-armes et du portail dans `Disposition`.
2. **World** : 5 porte-armes et leurs 5 armes (modèles détaillés, style de l'usine), champ de force de la porte, murs du rez-de-chaussée jusqu'au plancher, plancher de l'étage à pleine emprise, contrôles de la carte, budget de pièces tenu.
3. **UI** : rien de nouveau à l'écran ; seulement les messages de vol (via `Message` existant) et le texte des étiquettes des nouveaux boutons.

## Décisions après la mise en oeuvre (2026-12-16)
- Touche Maj : elle sert à courir ; le verrouillage de souris de Roblox est désactivé (`StarterPlayer.EnableMouseLockOption = false`). Option écartée : courir avec Ctrl.
- Chiffres proposés par Gameplay, acceptés pour essai : 100 PV ; marche 16, course 26 studs/s ; réapparition 3 s, invulnérabilité 5 s (frapper l'arrête) ; portail de sécurité 46 000.

| Arme (id) | Prix | Type | Dégâts | Cadence | Portée |
|---|---|---|---|---|---|
| Clé à molette (`cuve`) | 51 000 | corps à corps | 15 | 1,5/s | 7 |
| Masse hydraulique (`antenne`) | 120 000 | corps à corps | 30 | 1/s | 8 |
| Pistolet à rivets (`cheminee`) | 360 000 | distance | 15 | 2/s | 60 |
| Fusil laser (`panneaux_solaires`) | 670 000 | distance | 35 | 1/s | 75 |
| Canon à plasma (`entrepot`) | 1 500 000 | distance | 55 | 0,8/s | 90 |

## Après la relecture (2026-12-16)
- Fuite du vol (Reset, chute dans le vide, départ du serveur) : le serveur retient le dernier attaquant et l'heure de son coup ; toute mort ou tout départ dans les 10 s qui suivent verse l'argent à cet attaquant. Option écartée : retirer le bouton Réinitialiser (contournable, ne couvre ni la chute ni le départ).
- Le corps à corps exige aussi la ligne de vue (on ne frappe plus à travers un mur).
- Les coups (corps à corps et tirs) traversent le champ de force du portail : il bloque le passage, pas les attaques.
- Limite connue, non corrigée : un plantage du serveur entre les deux sauvegardes peut dupliquer l'argent volé.

## Après la QA (2026-12-16)
- Vol : le tueur prend **25 %** du compte de la victime (et non plus tout). Option écartée : tout le compte (un kill valait plus que toutes les armes à l'étage 1). La règle du dernier attaquant (10 s) s'applique avec ces 25 %.
- Temps pour tuer (1,25 s au canon à 4 s à la clé) et 5 s de protection : gardés pour l'essai à plusieurs.
- Retouches : canon à plasma trop gros en main, champ de force du portail presque invisible, accès à l'escalier gêné par les limons.
