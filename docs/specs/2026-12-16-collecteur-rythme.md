# Usine à Robots : collecteur, rythme des achats, chute des robots

Statut : validée (2026-12-16)

## Besoin du joueur
En jouant, le joueur a toujours quelque chose à faire : un achat en vue toutes les 30 s environ, et un collecteur à aller vider. Les robots sortent des machines de façon vivante (ils tombent sur le tapis) et ne sont plus regroupés en lots « ×N ».

## Décisions de l'utilisateur
| Sujet | Options présentées | Choix |
|---|---|---|
| Gains hors ligne | Supprimer, petit bonus de retour, garder | Garder tel quel (25 % du revenu, 4 h au plus, versés directement au compte) |
| Rythme | ~30 s, ~1 min, ~2 min entre deux achats | ~30 s au plus entre deux achats, en jouant |
| Action active | Juste le rythme, collecteur à vider, bonus en cliquant | Collecteur à vider |
| Capacité du collecteur | 30 s, 1 min, 3 min de revenu | Sans limite |
| Vider le collecteur | Marcher dessus, invite « Collecter » | Marcher sur une plaque |
| Place du collecteur | Près de la bouche jaune, à l'entrée | Près de la bouche jaune (point de vente) |
| Gains des combats et hors ligne | Direct au compte, par le collecteur | Direct au compte : seules les ventes de robots passent par le collecteur |
| Collecteur au départ du joueur | Sauvegardé, versé au compte, perdu | Sauvegardé : retrouvé au retour |
| Naissance des robots | Tombent de la sortie, éjectés en arc, tombent du haut | Ils apparaissent à la sortie de la machine, un peu en hauteur, et tombent sur le tapis avec un petit rebond |
| Lots « ×N » | — | Supprimés : un robot = un robot à l'écran ; tant pis s'ils se chevauchent à pleine production |

Conséquence assumée : le collecteur étant sans limite, un joueur qui reste connecté sans jouer continue d'accumuler ; il doit seulement venir vider le collecteur pour dépenser.

## Critères d'acceptation (jouables)
1. Un robot vendu à la bouche jaune n'augmente plus l'argent du compte : son prix s'ajoute au collecteur de la parcelle, dont le montant est affiché sur le collecteur et dans le HUD.
2. Le propriétaire qui marche sur la plaque du collecteur fait passer tout son contenu dans son compte (montant affiché brièvement) ; un autre joueur qui marche dessus ne prend rien et ne vide rien.
3. Quitter puis revenir rend le collecteur avec le même montant ; les gains hors ligne et ceux des combats arrivent directement au compte, comme avant.
4. En jouant activement (vider le collecteur dès qu'on peut acheter, acheter dès qu'on a l'argent), on n'attend jamais plus de 30 s environ entre deux achats, du premier bouton jusqu'au dernier de l'étage 1 (vérifié par la simulation d'équilibrage).
5. Chaque robot apparaît à la sortie de sa machine, au-dessus du tapis, tombe avec un petit rebond puis suit le tapis ; l'argent compte toujours au moment où il disparaît dans la bouche jaune.
6. Plus aucun badge « ×N » ni regroupement : chaque robot fabriqué est visible (dans la limite d'affichage existante de 2500).
7. 60 images/s tenues avec 6 usines complètes.

## Contrats (fixés ici pour travailler en parallèle)
- Profil : champ `collecteur` (nombre, sauvegardé), ajouté par une migration (valeur 0).
- `EtatJoueur` : champ `collecteur` envoyé au client avec le reste.
- Monde : dans chaque parcelle, un modèle `Collecteur` près de la bouche jaune du rez-de-chaussée, avec une pièce `Plaque` (tag `PlaqueCollecteur`) et une pièce `Ecran` qui reçoit l'affichage du montant.
- Le serveur seul crédite et vide le collecteur ; la plaque est vérifiée côté serveur (propriétaire de la parcelle, personnage vivant, anti-rebond).

## Tâches
1. **Gameplay** : ventes vers le collecteur, vidage par la plaque (serveur), profil et migration, `EtatJoueur.collecteur`, nouvel équilibrage à 30 s (prix des boutons et de l'étage, revenus, avec la simulation et ses tests), suppression des lots « ×N » (client), animation de chute à la naissance des robots sans décaler le moment de la vente. Présente les nouveaux chiffres d'équilibrage.
2. **World** : modèle `Collecteur` détaillé près de la bouche jaune de chaque parcelle, `Plaque` et `Ecran` selon le contrat, contrôles de la carte.
3. **UI** : montant du collecteur sur son `Ecran` et dans le HUD, retour visuel « +X » au vidage, lisible sur téléphone.

## Décisions après l'équilibrage (2026-12-16)
- **Durée** : avec un achat toutes les 30 s environ, l'usine complète (rez-de-chaussée et étage 1) se finit en 17,6 min environ au lieu de 95. Accepté pour cette version ; la partie s'allongera en ajoutant du contenu (étage 2, plus de boutons), avec la même règle des 30 s.
- **Gains hors ligne** : supprimés (plus rien n'est gagné hors du jeu, plus d'écran « Bon retour ! »). Remplace la décision « garder tel quel » ci-dessus.
- **Gains des combats** : réduits pour qu'une première victoire vaille environ un achat au moment où le niveau est accessible.
- **Achat automatique en restant sur un bouton** : retiré (l'argent n'arrive plus seul, il faut vider le collecteur).

### Mise en oeuvre (2026-12-16)
- **Hors ligne supprimé** : calcul, versement, réglage, remote `GainHorsLigne`, écran « Bon retour ! » et ses textes. Le champ `dernierDepart` reste dans la sauvegarde, ancien et jamais lu ; le champ `revenu` (sa base de calcul) n'est plus gardé, il se recalculait des achats.
- **Gains des combats** : l'argent d'une première victoire reste « revenu x secondes », avec de nouvelles `secondes` par niveau (8, 12, 12, 15, 15, 14, 12, 23, 16, 13 au lieu de 120 à 300). Chacune vaut environ l'achat suivant au moment où le niveau devient accessible dans la partie simulée (test « Gains des combats », tests/partage/Equilibrage.spec.luau). Trophées et pièces inchangés ; rejouer ne rapporte toujours pas d'argent.
- **Revue Gameplay (2026-12-16)** : rester immobile sur la plaque vide aussi (sondage serveur toutes les `Reglages.COLLECTEUR.sondage` = 0,5 s, propriétaire seul, mêmes contrôles) ; un contact à vide n'arme pas l'anti-rebond ; la simulation d'équilibrage marche maintenant les vrais trajets (positions de `Disposition`, 16 studs/s, escalier compté) : plus longue attente 29 s, aucun prix changé.

## Décision sur l'affichage (2026-12-16)
- **Rien de plus à l'écran du joueur** : le HUD garde ses trois ressources, sans pastille « Collecteur » ni « +X » au vidage ; seul le compteur d'argent monte (avec son petit « pop »). Principe : le moins d'éléments possible à l'écran du joueur.
- **Écran du coffre gardé** : le montant reste affiché sur l'`Ecran` du collecteur, dans le monde.

## Décors et murs (ajout validé le 2026-12-16)
- **Décors dans l'étage** : chaque décor acheté tient dans la hauteur de son étage (sous le plancher de l'étage du dessus) et à l'intérieur des murs de la parcelle. L'immeuble reste un bloc qu'on empile ; plus rien ne dépasse (cheminée, antenne, panneaux solaires, entrepôt, statue, cuve… sont refaits à cette échelle).
- **Mur avant** : un bouton d'achat de plus au rez-de-chaussée (`mur_avant`), avec une porte d'entrée par laquelle on passe à pied ; l'accès au collecteur, aux boutons et à l'escalier reste libre.
- **Murs de l'étage 1** : gauche, droite, fond et avant, achetables comme en bas, le mur avant de l'étage sans gêner l'arrivée de l'escalier.
- Les nouveaux achats suivent la règle des 30 s (simulation d'équilibrage).
- Tâches : **Gameplay** d'abord (identifiants, prix, emplacements des boutons et des murs dans `Disposition`, simulation), puis **World** (murs, porte, décors refaits, contrôles de hauteur dans `controler.luau`).

### Murs : contrats posés par Gameplay (2026-12-16)
- **Achats** : `mur_avant` (rez-de-chaussée, après `mur_fond`, 42 000) ; étage 1 : `mur_gauche_etage_1` (2 500 000, après l'atelier d'androïdes), `mur_droit_etage_1` (6 500 000, après le turbo), `mur_fond_etage_1` (13 500 000, après l'hologramme), `mur_avant_etage_1` (35 000 000, dernier achat de l'étage). L'étage 1 s'ouvre quand tout le rez-de-chaussée est acheté, `mur_avant` compris.
- **Emprises** (`Disposition.BATIMENTS` / `Disposition.ETAGES[1].batiments`) : `mur_avant` (0, -51), 84 x 12 x 2, deux pans de part et d'autre de `ouverture` (x = -10 à 10 : le portail). Étage 1, 12 de haut, 1 d'épaisseur, posés sur le plancher : gauche x = -42 à -41, z = -48 à 45 ; droit x = 30 à 31, z = -48 à 50 ; fond z = 49 à 50, x = -42 à 30 ; avant z = -48 à -47, x = -41 à 30. Aucun ne touche la trémie, l'escalier ni le palier.
- **Porte** (`Disposition.PORTE`) : passage libre x = -6 à 6, y = 0 à 9, dans l'axe de la place et de l'apparition ; le chemin apparition -> plaque (5,2 s à pied) coupe le mur à x = -1,2.
- **Enseigne** : montée sur le mur avant (y = 12, z = -51), sinon le mur la cache depuis la place. Poteaux du cadre à refaire par World.
- **Hauteur utile** (`Disposition.hauteurUtile(étage)`) : 19 studs au rez-de-chaussée (sous le plancher de l'étage 1) ; l'étage 1, dernier, reprend 19.
- **Retouches après revue et QA (2026-12-16)** : enseigne ramenée à 12 x 7 (haut à y = 19) ; boutons `mur_avant` (-12, -44) et `portail` (12, -44), à 4 studs du couloir de la porte (test : aucun bouton de la porte à l'apparition, 3 studs de marge) ; garde-corps de l'étage 1 prolongé derrière le palier et l'escalier, dans l'épaisseur du mur du fond ; parabole de l'antenne en cône évasé tourné vers le ciel ; `hauteurUtile` refuse un étage sans plan. `controler.luau` contrôle aussi la hauteur des pièces posées directement sous la parcelle (l'enseigne).

