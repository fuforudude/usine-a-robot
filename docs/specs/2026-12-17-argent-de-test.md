# Usine à Robots : bouton d'argent de test

Statut : validée dans la conversation (2026-12-17)

## Besoin
L'utilisateur veut tout essayer vite (armes, portail, étages) sans attendre la progression : un bouton remplit le collecteur de la somme nécessaire pour tout acheter.

## Décisions de l'utilisateur
| Sujet | Options présentées | Choix |
|---|---|---|
| Où il marche | Place de test seule ; test + son compte | Place de test (et Studio) pour tout le monde, **et** en production pour le seul compte `fuforudude` (UserId 648492337) |
| Forme | Bouton au sol ; bouton à l'écran | Bouton à l'écran, visible seulement pour qui y a droit (exception assumée à la règle « interface minimale ») |
| Montant | 1 milliard ; tout le nécessaire | Tout le nécessaire : la somme des prix de tout ce qui reste à acheter (rez-de-chaussée, étages et leurs achats), moins l'argent déjà sur le compte et dans le collecteur, jamais négative |
| Destination | — | Le collecteur (il faut le vider sur la plaque pour s'en servir) |

## Critères d'acceptation
1. Sur la place de test (ou dans Studio), chaque joueur voit un petit bouton « Argent de test » ; un appui remplit son collecteur de la somme qui manque pour tout acheter ; en vidant la plaque, il peut acheter tout le reste.
2. Sur une autre place (production), seul le compte 648492337 voit et peut utiliser le bouton ; pour tout autre joueur, le bouton n'existe pas et le remote est ignoré côté serveur.
3. Le serveur décide seul du droit et du montant ; un appui trop rapproché est ignoré ; le montant est sauvegardé comme le reste du collecteur.

## Contrats
- Remote client → serveur `ArgentTest()` (sans argument), dans `src/partage/Remotes.luau`.
- `EtatJoueur.testeur: boolean` : vrai si le joueur a droit au bouton (le client n'affiche le bouton que dans ce cas).
- Réglages dans `Reglages` : `TEST.placeId = 131433330214094`, `TEST.comptes = { 648492337 }`, délai entre deux appuis.

## Tâches
1. **Gameplay** : remote, droit (`RunService:IsStudio()` ou `game.PlaceId == TEST.placeId` ou UserId dans `TEST.comptes`), calcul du montant (règle pure testée), crédit du collecteur, `testeur` dans l'état.
2. **UI** : bouton discret, lisible sur ordinateur, mobile et manette, visible seulement si `etat.testeur`, texte dans `Textes.luau`.

## Après la relecture (2026-12-17)
- Hors Studio et hors place de test (donc en production), un joueur qui a droit au bouton ne peut pas être volé à sa mort : il reste attaquable, mais aucun argent ne passe à son tueur (ni au dernier attaquant). Sur la place de test et dans Studio, le vol reste normal. Option écartée : accepter qu'un tueur récupère de l'argent de test en production.
