# Usine à Robots V3 : combats tour par tour

Statut : validée dans la conversation (2026-12-18). Premier jalon de la V3. Le tower defense est le jalon suivant (hors de cette spec).

## Besoin
Les combats V2 (temps réel, auto) manquent de contenu, l'affichage des ressources cache les PV, la téléportation retour casse le rythme et les robots se ressemblent. La V3 en fait un mode à part : combats tour par tour avec capacités, progression propre aux robots, robots reconnaissables.

## Décisions de l'utilisateur
| Sujet | Choix |
|---|---|
| Premier jalon | Tour par tour seul ; tower defense ensuite |
| Format | Équipe de 3 contre 3 ; à chaque tour on choisit une capacité pour un robot, ordre des tours selon la vitesse |
| Adversaire | IA (robots corrompus) uniquement |
| Capacités | 3 par robot : attaque de base, spéciale avec recharge, passive |
| Progression | XP par robot (niveaux 1 à 10) + monnaie de combat (« pièces de combat ») qui améliore les capacités ; l'argent de l'usine n'achète rien en combat |
| Équilibre | Même puissance totale à niveau égal ; chaque robot a un rôle (tank, attaquant, soigneur, soutien) et des capacités différentes ; les robots tardifs apportent rôles et combos, pas plus de stats |
| Récompenses | Surtout des pièces de combat, plus un petit bonus d'argent d'usine |
| Sauvegardes V2 | La progression de combat V2 repart à zéro (jeu pas encore public) ; l'usine n'est pas touchée |
| Déblocage | Acheter une usine débloque son robot pour le combat (niveau 1) |
| Étapes | 30 étapes en 3 chapitres (rez, étage 1, étage 2), 10 chacun, boss à la 10e ; les ennemis montent en niveau, pas en stats folles |
| Fin de combat | Écran sur place : « Combat suivant » ou « Retour à l'usine » ; on reste dans l'arène tant qu'on enchaîne |
| Contrôles | Menu radial : au tour d'un robot, ses capacités en cercle autour de lui, puis on touche la cible ; ressources de l'usine masquées pendant le combat |
| Rythme | Animations courtes (~1 s) par capacité, bouton « vitesse ×2 » ; combat d'environ 2 min |
| Robots | Modèle unique et reconnaissable pour chacun des 27 robots (et sa version corrompue) |

## Critères d'acceptation
1. Depuis l'usine, un joueur choisit 3 robots débloqués et lance l'étape suivante ; le combat se joue au tour par tour, ordre selon la vitesse, capacités choisies au menu radial (souris, toucher, manette).
2. Chaque robot a 3 capacités distinctes liées à son rôle ; la spéciale a une recharge visible ; la passive agit sans action.
3. L'IA joue ses tours de façon crédible (cible les blessés, soigne, utilise ses spéciales).
4. Victoire : XP pour les robots engagés, pièces de combat, petit bonus d'argent ; écran « Combat suivant / Retour à l'usine » sans téléportation forcée.
5. Les pièces de combat améliorent les capacités d'un robot ; à niveau égal aucun robot ne domine (simulation d'équilibrage).
6. 30 étapes, 3 chapitres, boss à chaque 10e ; un chapitre ne s'ouvre qu'avec les robots de l'étage correspondant (ou sa difficulté s'y adapte).
7. Les ressources de l'usine sont masquées en combat ; les PV restent lisibles.
8. Le serveur décide de tout (tour, dégâts, résultat) ; le client ne fait qu'afficher et envoyer son choix ; un choix invalide (pas son tour, capacité en recharge, cible morte) est ignoré.
9. Profil : nouvelle version avec migration (progression de combat V2 remise à zéro, usine intacte), testée sur une ancienne sauvegarde.
10. Les 27 robots sont reconnaissables à l'œil (captures côte à côte).

## Tâches
1. **Gameplay** : moteur pur du tour par tour, rôles et 3 capacités des 27 robots, IA, XP, pièces de combat, améliorations, 30 étapes, récompenses, remotes, migration du profil ; contrats publiés tôt pour UI et World ; chiffres d'équilibrage présentés à l'utilisateur.
2. **UI** : choix de l'équipe, menu radial, PV et recharges, vitesse ×2, écran de fin, écran d'amélioration des robots, masquage des ressources en combat.
3. **World** : 27 modèles de robots uniques et leurs versions corrompues, poses et animations courtes des capacités (selon les contrats de Gameplay), arène adaptée au 3 contre 3.
