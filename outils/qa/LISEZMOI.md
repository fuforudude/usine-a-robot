# Préparer un état de jeu pour la QA

`outils/qa/qa.luau` lit et règle le profil d'un joueur dans Studio, pose la parcelle dans un état nommé, simule une ancienne
sauvegarde et remet tout comme avant. Il passe par les vrais services (`Donnees`, `Usine`, `Parcelles`, `Combats`) et le
vrai `ProfileStore`. Il est hors de `src/` : ni `default.project.json` ni `rojo build` ne l'incluent. Les specs de
`outils/tests/services/Qa.spec.luau` le font tourner sous Lune.

## Lancer
`execute_luau`, test en jeu (mode Play), contexte serveur, **après l'arrivée du joueur**. Texte à passer : tout le contenu de
`qa.luau`, dont on remplace **seulement la ligne 5** `local COMMANDE = { action = "lire" }`. La sortie est un texte : le
profil après l'action. Une erreur commence par `[qa]`.

## Commandes (la table `COMMANDE`)
| COMMANDE | Effet |
|---|---|
| `{ action = "lire" }` | Rend le profil (version, argent, collecteur, étages, achats, combat, stockage). Ne change rien. |
| `{ action = "etat", nom = "rez_complet", argent = 0 }` | Repart d'une sauvegarde neuve simulée, puis achète tout. `nom` : `neuf`, `rez_complet`, `etage1_complet`, `tout_debloque` (tous les étages et tous les niveaux de combat). `argent` : solde final (0 par défaut). |
| `{ action = "regler", argent = 500, collecteur = 20, etages = 1, achats = { "presse_engrenages" }, combat = { niveauMax = 3, trophees = 10, pieces = 40, ameliorations = { presse_boulons = 2 } } }` | Pose ces champs tels quels (état de départ : aucune règle d'achat). Tous facultatifs. `achats` remplace la liste (l'offert reste). Tout est vérifié avant le moindre changement. |
| `{ action = "acheter", ids = { "presse_engrenages", "polissage" }, payer = true }` | Achète par les vraies règles (`Regles.refusAchat`, `Usine.contact`) ; refus = erreur avec la raison (`prerequis_manquant`, `trop_pauvre`…). `payer = true` ajoute seulement l'argent manquant. |
| `{ action = "ancienne", version = 1, nom = "rez_complet", argent = 321 }` | Écrit une sauvegarde de cette version (1 à la version courante ; `nom` comme pour `etat`, sans étages avant la version 2), que `Donnees.charger` relit et migre. Une version plus récente est refusée : elle renverrait le joueur. |
| `{ action = "restaurer" }` | Remet tout comme avant (voir plus bas). |

Autre joueur que le premier : ajouter `joueur = "NomDuJoueur"` dans la table.

## Ce que ça fait au stockage
La première commande qui change quelque chose passe `ProfileStore` en `Mock` (en mémoire), recharge le joueur depuis une
sauvegarde neuve simulée, et marque son stockage `SIMULE`. **Sa vraie sauvegarde n'est jamais écrite**. Les commandes suivantes
gardent l'état simulé (`etat` et `ancienne` repartent à neuf). `lire` dit si le joueur est sur `REEL` ou `SIMULE`.

## Tout remettre
`{ action = "restaurer" }` : efface les sauvegardes simulées, rend `ProfileStore` au vrai DataStore et recharge chaque joueur
depuis sa vraie sauvegarde. À faire avant d'arrêter le test si le joueur doit retrouver son vrai profil. Arrêter le test sans
restaurer ne casse rien : le mock n'existe qu'en mémoire.

## Limites
- Rien de tout cela n'a été essayé dans Studio : seulement sous Lune, sur le faux Roblox. Si `lire` répond « profil pas chargé
  (ou module Donnees non partagé) », `execute_luau` ne partage pas les modules avec les scripts du jeu : le dire.
- Les pièces en vol et un combat en cours sont perdus au rechargement (comme au départ d'un joueur).
