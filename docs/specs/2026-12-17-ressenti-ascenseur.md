# Usine à Robots : ressenti des clics, armes en main, ascenseur à popup

Statut : validée dans la conversation (2026-12-17)

## Besoin
Après essai sur la place de test : les armes sont mal tenues en main ; les actions (armes, ascenseur, porte-armes, boutons) ne se « sentent » pas ; la caméra saute ou traverse la cage dans l'ascenseur ; les boutons d'étage de la cabine ne tiendront pas avec beaucoup d'étages.

## Décisions de l'utilisateur
| Sujet | Options présentées | Choix |
|---|---|---|
| Retour au clic | Bouton qui s'enfonce, petit son, étincelles (plusieurs possibles) | Les trois : l'objet s'enfonce et s'éclaire un instant, un « clic » mécanique court, quelques étincelles au point d'action |
| Caméra dans la cabine | Vue fixe intérieure, caméra libre corrigée | Vue fixe intérieure pendant le trajet (voit le joueur et la vitre), rendue à l'arrivée |
| Boutons de la cabine | Popup seul, popup + touches | Popup seul : une invite « Utiliser » dans la cabine ouvre la liste des étages, on clique sur l'étage voulu. Les touches V/F/R disparaissent. Le bouton « Appeler » des paliers reste |

## Critères d'acceptation
1. Les 5 armes sont tenues correctement par la poignée, orientées vers l'avant, en vue à la 3e personne (captures).
2. Frapper ou tirer se ressent : animation de coup ou de recul, son, éclat (étincelles au point d'impact ou flash à la bouche).
3. Prendre une arme, appeler l'ascenseur, choisir un étage, appuyer sur un bouton d'achat : l'objet s'enfonce et s'éclaire, un clic sonne, quelques étincelles.
4. Dans la cabine, « Utiliser » ouvre un petit popup listant les niveaux achetés (rez, étage 1, étage 2…), utilisable à la souris, au toucher et à la manette, extensible à 10 étages et plus (défilement) ; cliquer un niveau envoie la cabine et ferme le popup ; quitter la cabine le ferme.
5. Pendant le trajet, la caméra est fixe à l'intérieur de la cabine et ne traverse rien ; elle redevient normale à l'arrivée.
6. Le serveur valide chaque demande d'étage (niveau acheté, joueur dans la cabine, cadence).

## Contrats
- Remote client → serveur `ChoisirNiveau(niveau: number)` : remplace les invites `BoutonNiveau0-2`. Le serveur vérifie que le joueur est dans la cabine (distance), que le niveau existe et est desservi, et la cadence.
- Invite unique `Utiliser` sur la cabine (ProximityPrompt), gérée côté client pour ouvrir le popup.
- Attribut ou état côté client indiquant que la cabine est en trajet (pour la caméra fixe) : `Cabine` attribut `EnTrajet: boolean` posé par le serveur.

## Tâches
1. **Gameplay** : remote `ChoisirNiveau` et sa validation, suppression des invites V/F/R, attribut `EnTrajet`, animation et effets d'attaque des armes (client), retour au clic sur les invites et boutons d'achat (module client partagé).
2. **UI** : popup des étages (liste défilante, souris, toucher, manette), caméra fixe dans la cabine pendant `EnTrajet`.
3. **World** (Studio à lui) : poignées (`Grip`) des 5 armes corrigées et vérifiées sur captures ; son de clic et sons d'armes trouvés (Creator Store, identifiants dans le dépôt).
