# Usine à Robots V3 : tower defense

Statut : validée
Date : 2026-12-22

## Besoin
Un joueur qui a débloqué des robots à l'usine veut un second mode pour s'en servir : les poser le long d'un chemin pour arrêter des vagues de robots corrompus, seul ou à plusieurs, avec la même progression que les combats tour par tour.

## Périmètre
- Dedans : solo et coop 2 à 4 dans le même serveur, 3 cartes de 15 vagues, mode infini, classement, gains.
- Hors périmètre : coop entre serveurs, armes du joueur pendant la partie, objets payants, quatrième carte.

## Décisions de l'utilisateur
| Sujet | Choix |
|---|---|
| Joueurs | Solo ou coop, choisi à l'entrée |
| Coop | Salle d'attente : 2 à 4 joueurs du serveur, départ quand tous sont prêts ou après 30 s ; chacun a son énergie et ses robots, la base à défendre est commune |
| Placement | Quadrillage invisible : on a l'impression de poser où on veut, le robot se cale sur une case ; aucun socle visible |
| Équipe | 5 types de robots choisis avant la partie, autant d'exemplaires que l'énergie le permet |
| Énergie | Propre à la partie : un peu au départ, puis chaque ennemi détruit en donne. L'argent de l'usine ne sert à rien ici |
| Progression | Partagée avec les combats : mêmes niveaux 1 à 10, mêmes améliorations, mêmes pièces ; les deux modes donnent XP et pièces |
| Rôles | Attaquant : tire. Tank : près du chemin, ralentit ou bloque un moment. Soigneur : répare la base et les tanks. Soutien : renforce les robots voisins, affaiblit les ennemis |
| Renforts | 3 paliers payés en énergie ; au palier 3 la capacité spéciale se déclenche seule ; revente à 70 % de l'énergie dépensée |
| Joueur | Son personnage est sur le terrain ; il pose, renforce et revend, ne se bat pas, les ennemis l'ignorent ; armes et inventaire cachés |
| Structure | 3 cartes de 15 vagues, boss à la 15e ; finir une carte ouvre la suivante et le mode infini de la carte finie |
| Décors | Carte 1 : décharge de robots rouillés. Carte 2 : ville en ruine la nuit. Carte 3 : noyau corrompu, violet et lave |
| Durée | Environ 8 min par carte ; bouton « vague suivante » ; vitesse ×2 en solo seulement |
| Défaite ou départ | On garde XP et pièces des vagues réussies ; gros bonus de victoire ; en coop, les robots d'un joueur parti restent et les autres continuent |
| Record | Meilleure vague du mode infini sauvegardée ; panneau à l'entrée avec les 10 meilleurs joueurs du jeu (solo) |
| Tank à bout de vie | En panne 10 s, puis il revient à la moitié de sa vie |
| Classement | Une liste de 10 par carte : panneau à 3 colonnes |
| Infini en coop | Jouable, donne XP et pièces, mais seul le solo compte pour le record et le classement |
| « Vague suivante » en coop | Il faut plus de la moitié des joueurs présents |
| Quitter en cours de partie | Retour à l'usine, puis écran des gains (vagues, XP, pièces) avec un bouton « Fermer » |
| Difficulté | Carte 1 facile (100 % de réussite en solo avec 5 robots de niveau 1), cartes 2 et 3 inchangées |
| Équilibre des rôles | Attaquant nettement renforcé, soutien un peu baissé : chaque rôle compte autant |
| Coop | Vagues adoucies à 3 et 4 joueurs : jamais plus dur que seul. Gains inchangés |
| Lieu | Terrain créé loin de l'usine au lancement, supprimé à la fin ; l'usine continue de produire |

Rappels des décisions passées : interface minimale (rien de nouveau dans le HUD de l'usine) ; à niveau égal un robot débloqué tard n'est pas plus fort ; ressources de l'usine masquées pendant une partie ; aucune téléportation forcée entre deux parties (« Rejouer » ou « Retour à l'usine »).

## Critères d'acceptation
- [ ] À l'entrée du tower defense, le joueur choisit Solo ou Coop, une carte ouverte et jusqu'à 5 types de robots débloqués (moins s'il en a moins), puis la partie démarre.
- [ ] En coop, 2 à 4 joueurs voient la même salle d'attente ; la partie part quand tous sont prêts ou après 30 s ; un seul joueur présent à 30 s peut attendre encore ou passer en solo.
- [ ] En mode pose, un fantôme du robot suit le doigt, la souris ou le viseur manette, se cale sur une case, est vert si la pose est possible et rouge sinon, et montre sa portée ; hors du mode pose, aucun quadrillage ne se voit.
- [ ] Poser retire l'énergie ; sans assez d'énergie, sur le chemin ou sur une case occupée, rien n'est posé.
- [ ] Toucher un de ses robots propose Renforcer (coût, palier) et Vendre (70 %) ; on ne peut ni renforcer ni vendre le robot d'un autre.
- [ ] Chaque rôle a l'effet décrit plus haut, visible à l'écran.
- [ ] Un ennemi arrivé à la base lui retire de la vie ; à zéro, la partie est perdue. À la fin de la vague 15, elle est gagnée.
- [ ] L'écran de fin montre vagues réussies, XP, pièces, puis « Rejouer » ou « Retour à l'usine ». Les gains sont crédités une seule fois, départ et déconnexion compris.
- [ ] Finir la carte 1 ouvre la carte 2 et l'infini de la carte 1 ; le record infini solo survit à une reconnexion, et le panneau affiche les 10 meilleurs de chaque carte.
- [ ] Pendant une partie, l'usine du joueur continue de produire ; six parties solo en même temps ne se gênent pas ; un terrain fini ne laisse aucune pièce.
- [ ] Le serveur décide de tout ; un appel invalide (robot verrouillé, sixième type, case hors terrain, énergie insuffisante, robot d'un autre, rafale) est ignoré.
- [ ] Un profil V3 actuel se charge sans rien perdre.
- [ ] À niveau égal, aucun robot ni rôle n'est indispensable ou inutile (simulation) ; une carte dure 7 à 9 min.

## Décisions techniques
| Question | Options envisagées | Choix | Raison |
|---|---|---|---|
| Où jouer | Terrain à la demande, autre place Roblox | Terrain à la demande | Pas de chargement, l'usine continue de produire |
| Calcul de la partie | Convention du projet | Le serveur calcule positions et dégâts sans pièces physiques ; chaque client affiche | Autorité serveur et peu de réseau, comme les tapis de l'usine |
| Classement | Convention Roblox | OrderedDataStore, à côté du profil ProfileStore | Solution standard pour un classement global |

## Tâches
1. **Gameplay, contrats** : remotes, type de l'état envoyé, réglages (cartes, vagues, coûts, effets des rôles), plan des terrains (chemin, cases, base) dans `Disposition`. Fourni à UI et World. Durée estimée : 20 min.
2. **Gameplay, moteur** : simulation pure et testée, sessions solo et coop, salle d'attente, gains, record, classement, profil, équilibrage par simulation. Chiffres présentés à l'utilisateur. Durée estimée : 45 min.
3. **UI** : entrée (mode, carte, équipe), salle d'attente, barre de partie (vague, vie de la base, énergie, 5 robots), pose au quadrillage invisible, renforcer et vendre, affichage des ennemis et des tirs, écran de fin. Souris, toucher, manette. Durée estimée : 40 min.
4. **World** : 3 terrains (modèles clonés, hors budget de la carte de l'usine), entrée du mode et panneau du classement sur la place centrale. Studio pour les aperçus. Durée estimée : 45 min.

Tâche 1 d'abord, puis 2, 3 et 4 en parallèle. Durée estimée du jalon : 2 h 30, relecture, QA et livraison comprises, hors temps de réponse de l'utilisateur.

## Impacts
- Données : nouveaux champs du profil (cartes finies, records), migration si nécessaire ; un OrderedDataStore de classement.
- Écrans : tous nouveaux, HUD de l'usine inchangé.
- Carte : 11 980 pièces sur 12 000 aujourd'hui ; l'entrée et le panneau doivent tenir dans ce budget en allégeant ailleurs.

## Questions ouvertes
- Renforcement des vagues en coop selon le nombre de joueurs : proposé par Gameplay avec les chiffres.
- Coûts, vie de la base et gains : proposés par Gameplay, validés par l'utilisateur.
