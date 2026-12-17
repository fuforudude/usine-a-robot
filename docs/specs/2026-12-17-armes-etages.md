# Usine à Robots : armes revues, étages aussi riches que le rez

Statut : validée dans la conversation (2026-12-17). Dernier lot avant la V3.

## Besoin
Après essai sur la place de test (captures de l'utilisateur) :
- les armes de corps à corps sont tenues à l'horizontale, trop grosses, et ne font pas (ou pas assez) de dégâts au contact ;
- les armes à distance ne montrent rien quand on tire ;
- les étages 1 et 2 (l'utilisateur dit « étages 2 et 3 », rez = 1) ont moins de contenu que le rez.

## Décisions de l'utilisateur
| Sujet | Choix |
|---|---|
| Corps à corps | Tenue verticale (tête vers le haut), dégâts au contact, grand mouvement de frappe, **pas d'étincelles** |
| Taille des armes | Plus petites : environ 2/3 de l'actuel, à l'échelle du personnage |
| Tir à distance | Mixte : pistolet à rivets = rivet qui vole (projectile lent, esquivable) ; fusil laser = rayon instantané visible ; canon à plasma = grosse boule lente + petite explosion. Dégât **seulement si le projectile ou le rayon touche** |
| Contenu des étages 1 et 2 | Autant d'usines (9) et de buffers (10) qu'au rez, 4 décorations (existent déjà), + 2 utilitaires par étage : une arme et un « utile » |
| Utiles | Étage 1 : potion de vitesse (+50 % de vitesse). Étage 2 : potion de force (+50 % de dégâts) |
| Potion | Comme les porte-armes : l'achat pose un distributeur ; on clique pour prendre une potion (Tool dans l'inventaire) ; on la boit : effet 30 s ; le distributeur redonne une potion 60 s plus tard (par joueur) ; perdue à la mort ; utilisable par tout le monde, même chez les autres |
| Armes des étages | Étage 1 : tronçonneuse (corps à corps plus fort). Étage 2 : lance-éclairs (distance plus forte) |
| Équilibrage | Gameplay propose les prix (durée totale visée ~30 min comme aujourd'hui) et les présente avant de finir |

## Identifiants (contrats)
- Armes : `tronconneuse` (étage 1, càc), `lance_eclairs` (étage 2, distance, type de tir à proposer : arc électrique instantané conseillé).
- Utiles : `potion_vitesse` (étage 1), `potion_force` (étage 2), catégorie `utilitaire`, Tools dans `ServerStorage.Potions`, distributeurs taggés `Distributeur` avec invite « Prendre ».
- Nouvelles usines et buffers : identifiants choisis par Gameplay, publiés dans `Reglages` avant le travail de World sur leur placement.

## Critères d'acceptation
1. Les 3 armes de corps à corps (+ tronçonneuse) sont tenues verticalement, à l'échelle du personnage ; frapper un joueur au contact retire de la vie ; le geste est ample et lisible, sans étincelles.
2. Chaque tir à distance montre son projectile ou son rayon ; un rivet ou une boule esquivée ne fait aucun dégât ; le serveur décide du touché (pas le client).
3. Les étages 1 et 2 ont chacun 9 usines, 10 buffers, 4 décorations, 1 arme et 1 potion, en chaînes parallèles comme au rez, et tiennent physiquement dans l'étage.
4. Prendre une potion, la boire : effet visible 30 s (vitesse ou dégâts), puis retour à la normale ; mort = effet et potion perdus ; nouvelle potion au bout de 60 s.
5. Durée totale de jeu proche de 30 min ; aucun achat bloqué ; profil compatible (pas de perte de données pour les joueurs existants).

## Tâches
1. **Gameplay A (catalogue et potions)** : nouvelles usines et buffers des étages 1 et 2, arme et potion de chaque étage dans le catalogue, prix proposés, potions côté serveur (distributeur, cadence, effet, mort), migration du profil si nécessaire.
2. **Gameplay B (combat)** : dégâts au corps à corps, geste ample sans étincelles, projectiles et rayons validés côté serveur, statistiques de la tronçonneuse et du lance-éclairs.
3. **World** : armes redimensionnées et corps à corps vertical, modèles de la tronçonneuse, du lance-éclairs, des potions et des distributeurs, visuels des projectiles ; puis placement des nouvelles usines et buffers dans les étages 1 et 2 (après Gameplay A).

## Décisions après Gameplay A
- Prix croissants avec l'étage (demande de l'utilisateur : « plus on monte plus les étages doivent être chers ») : dans chaque catégorie, le moins cher d'un étage coûte au moins 2× le plus cher de l'étage du dessous ; bouton étage 1 ≥ 1,9 M, chaque bouton suivant ≥ 2× le précédent. Partie complète 33,9 min, attente max 29,7 s. Accepté pour essai.
- Identifiants des nouvelles machines : étage 1 `atelier_automates`, `atelier_exosquelettes`, `atelier_golems`, `forge_goliaths` ; buffers `refroidissement_azote`, `gyroscopes`, `gravure_laser`, `alliage_titane`, `ia_embarquee`. Étage 2 `atelier_mastodontes`, `atelier_behemoths`, `atelier_hydres`, `forge_dragons` ; buffers `cristaux_energie`, `coeur_antimatiere`, `distorsion_temporelle`, `conscience_artificielle`, `etoile_naine`. Les 8 usines sont aussi 8 robots de combat.
- Chaque potion est le premier utilitaire de son étage (à l'étage 2, juste après l'ascenseur) ; l'arme forme sa propre chaîne.
- Limite connue : boutons de l'étage 2 à 27-30 s d'attente en marchant, ne pas les éloigner des escaliers ; carte à 11 956 pièces sur 12 000.
