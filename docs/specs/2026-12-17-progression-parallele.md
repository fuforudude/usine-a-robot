# Usine à Robots : progression en chaînes parallèles

Statut : validée (2026-12-17)

## Besoin du joueur
Avoir toujours plusieurs achats possibles en même temps et choisir son ordre : le jeu est vivant et dynamique, au lieu d'une file unique d'achats.

## Décisions de l'utilisateur
| Sujet | Options présentées | Choix |
|---|---|---|
| Catégories | — | 5 catégories : **usines** (fabriquent les robots), **buffers** (portes de modification), **décorations**, **utilitaires** (murs, portails, armes, ascenseur), **étages** |
| Déblocage | — | Acheter une usine débloque l'usine suivante ; un buffer, le buffer suivant ; un utilitaire, l'utilitaire suivant. Les décorations se débloquent à des jalons. L'étage suivant s'achète quand tout l'étage en cours est acheté |
| Liens entre chaînes | Indépendantes, lien léger | Indépendantes : seul le prix freine. Un buffer augmente la valeur de chaque robot qui passe dedans (toute la chaîne de production) |
| Visibilité | 3-4 à la fois, tout visible | Tout visible : chaque chaîne montre son prochain achat |
| Utilitaires du rez | Murs puis sécurité, tout en une chaîne | Portail d'entrée → mur gauche → mur droit → mur du fond → mur avant → portail de sécurité. Les armes forment leur propre chaîne : clé à molette → masse → pistolet à rivets → fusil laser → canon à plasma |
| Décorations | 2 par étage, rez seulement | 4 par niveau, discrètes, sauf la dernière qui se voit bien (comme la statue) |

Proposition (à valider) : les jalons des décorations suivent les murs du niveau. 1re déco au 1er mur acheté, 2e au 2e mur, 3e au 3e mur, 4e (la grande) au 4e mur. Au rez : bureau et statue sont deux des quatre ; deux nouvelles discrètes s'ajoutent. Aux étages 1 et 2 : quatre nouvelles chacune.

Règle constante gardée : jamais plus de 30 s sans achat possible en jouant (simulation `Equilibrage.spec.luau`), et désormais plusieurs achats possibles à la fois la plupart du temps.

## Critères d'acceptation (jouables)
1. Dès le début, les boutons du premier achat de chaque chaîne du rez sont visibles (usine 1, buffer 1, utilitaire 1, arme 1 si le prix le permet de l'afficher, déco selon jalon).
2. Acheter un élément d'une chaîne fait apparaître le suivant de cette chaîne, sans rien exiger des autres chaînes.
3. Une décoration apparaît quand son jalon est atteint ; trois sont discrètes, la quatrième se voit de loin.
4. Le bouton de l'étage suivant n'apparaît que lorsque tout le niveau en cours est acheté (usines, buffers, utilitaires, armes, décorations).
5. Les étages 1 et 2 suivent les mêmes règles (leurs utilitaires : murs, puis ascenseur à l'étage 2).
6. Simulation verte : plusieurs achats possibles la plupart du temps, jamais plus de 30 s d'attente ; durée totale annoncée.
7. Anciennes sauvegardes : tous les achats gardés ; un joueur qui avait un achat « hors ordre » n'est pas bloqué.

## Tâches
1. **Gameplay** (d'abord, contrats) : catégorie de chaque achat dans `Reglages`, prérequis réécrits en chaînes, règle de l'étage (tout le niveau), jalons des décorations, positions des nouveaux boutons et emprises des nouvelles décorations dans `Disposition`, équilibrage et simulation, compatibilité des sauvegardes. Base : `agents/etage-2-gameplay`.
2. **World** (sur les contrats) : 2 nouvelles décorations discrètes au rez, 4 par étage (3 discrètes, 1 visible), boutons placés.

## Décisions après Gameplay (2026-12-17)
- Prix des trois niveaux proposés par Gameplay (partie complète 31,7 min, étage 1 à 15 min, étage 2 à 23 min, attente max 29 s, 2 achats ou plus possibles 79 % du temps) : acceptés pour essai.
- Ascenseur : premier utilitaire de l'étage 2 (avant les murs), pour servir pendant toute la construction de l'étage. Option écartée : en dernier à 1 milliard. Prix appliqués : ascenseur 55 M, puis mur gauche 61 M (les autres murs inchangés) ; partie complète 31,7 min, 79 % des choix avec 2 achats possibles ou plus, attente max 29 s. Une sauvegarde avec des murs de l'étage 2 sans ascenseur reste jouable (l'ascenseur est alors proposé tout de suite).
- Un joueur qui économise pour l'achat le plus cher d'une chaîne sans acheter de machine peut mettre plus de 12 h : accepté (chaque chaîne montre toujours un achat moins cher). Option écartée : prérequis minimal d'usines.
- Jalons des décorations : 1er, 2e, 3e et 4e mur du niveau (proposition appliquée).
