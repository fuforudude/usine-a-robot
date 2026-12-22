# Préparer un état de jeu pour la QA

Les actions de QA lisent et règlent le profil d'un joueur dans Studio, posent la parcelle dans un état nommé, simulent une
ancienne sauvegarde et remettent tout comme avant. Elles passent par les vrais services (`Donnees`, `Usine`, `Parcelles`,
`Combats`) et le vrai `ProfileStore`, **dans la VM du jeu** : un script d'`execute_luau` qui ferait `require` des modules en
reçoit ses propres copies (`Parcelles.numero` et `Donnees.obtenir` vides, `leaderstats` détruit pour de bon).

## Le pont
`src/serveur/Qa.luau` (code des actions) crée, **seulement si `RunService:IsStudio()`**, une `BindableFunction` `PontQa` dans
`ServerStorage` (jamais visible des clients). Sur un serveur publié, `Qa.demarrer()` ne fait rien : le pont n'existe pas.
`outils/qa/qa.luau` n'est plus que le petit script qui appelle le pont. Pas de `loadstring`. Les specs de
`outils/tests/services/Qa.spec.luau` font tourner le tout sous Lune.

## Lancer
`execute_luau`, test en jeu (mode Play), contexte serveur, **après l'arrivée du joueur**. Texte à passer : tout le contenu de
`outils/qa/qa.luau`, dont on remplace **seulement la ligne 4** `local COMMANDE = { action = "lire" }`. Exemple :
```lua
local COMMANDE = { action = "etat", nom = "rez_complet", argent = 500 }

local pont = game:GetService("ServerStorage"):FindFirstChild("PontQa")
	or error("[qa] pont absent : lancer le test en jeu (Play) dans Studio, côté serveur", 0)
local reponse = pont:Invoke(COMMANDE)
if not reponse.ok then
	error(reponse.texte, 0)
end
return reponse.texte
```
La sortie est un texte : le profil après l'action. Une erreur commence par `[qa]`. « pont absent » : pas en mode Play, ou
contexte client, ou joueur pas encore arrivé (le pont est créé au démarrage du serveur).

## Commandes (la table `COMMANDE`)
| COMMANDE | Effet |
|---|---|
| `{ action = "lire" }` | Rend le profil (version, argent, collecteur, étages, achats, combat, stockage). Ne change rien. |
| `{ action = "etat", nom = "rez_complet", argent = 0 }` | Repart d'une sauvegarde neuve simulée, puis achète tout. `nom` : `neuf`, `rez_complet`, `etage1_complet`, `tout_debloque` (tous les étages et toutes les étapes de combat). `argent` : solde final (0 par défaut). |
| `{ action = "regler", argent = 500, collecteur = 20, etages = 1, cartesFinies = 1, achats = { "presse_engrenages" }, combat = { etapeMax = 3, pieces = 40, robots = { presse_boulons = { niveau = 4, xp = 0, rangs = { base = 2 } } } } }` | Pose ces champs tels quels (état de départ : aucune règle d'achat). Tous facultatifs. `achats` remplace la liste (l'offert reste). `cartesFinies` (0 à 3) : cartes de tower defense finies. Tout est vérifié avant le moindre changement. |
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
- Le pont n'a pas été essayé dans Studio : seulement sous Lune, sur le faux Roblox (y compris « hors Studio, pas de pont »).
  Si `Invoke` lève une erreur au lieu de rendre `{ ok, texte }`, ou si `PontQa` reste introuvable en Play, le dire.
- La commande traverse le pont par copie : que des valeurs simples (nombres, textes, tables), pas de fonctions.
- Les pièces en vol et un combat en cours sont perdus au rechargement (comme au départ d'un joueur).
