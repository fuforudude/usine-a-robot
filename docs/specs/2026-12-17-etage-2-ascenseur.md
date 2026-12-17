# Usine à Robots : étage 2, ascenseur et streaming

Statut : validée (2026-12-17)

## Besoin du joueur
Une fois l'étage 1 complet, le joueur achète l'étage 2 : une nouvelle chaîne plus rentable, posée sur l'étage 1, et un ascenseur pour circuler entre les trois niveaux. Le jeu reste fluide sur téléphone avec 6 joueurs.

## Décisions de l'utilisateur
| Sujet | Options présentées | Choix |
|---|---|---|
| Contenu | Comme l'étage 1 ; avec une nouveauté | Comme l'étage 1 (5 ateliers, 5 portes, 4 murs), plus une nouveauté |
| Nouveauté | Ascenseur, toit-terrasse avec tourelle, robot géant | Ascenseur |
| Fonctionnement | Cabine qui monte, plaque de téléportation | Une vraie cabine qui monte et descend entre les 3 niveaux, avec des boutons dans la cabine |
| Accès | Propriétaire seul, tout le monde | Tout le monde (y compris un intrus déjà dans la base) |
| Obtention | Achat de l'étage 2, gratuit avec l'étage 2 | Un bouton d'achat de l'étage 2, dans la règle des 30 s |
| Pièces | Streaming + plafond, étage allégé, plafond seul | `StreamingEnabled` activé et plafond de pièces relevé à environ 12 000 |

## Critères d'acceptation (jouables)
1. L'étage 1 complet (mur avant de l'étage 1 compris), un bouton « Étage 2 » apparaît ; l'acheter fait apparaître le plancher de l'étage 2 sur l'étage 1, à pleine emprise, sans vide entre les deux (les murs de l'étage 1 montent jusqu'à son plancher, comme au rez-de-chaussée).
2. L'étage 2 a sa chaîne (5 ateliers, 5 portes), ses 4 murs achetables et ses robots ; on y accède par un escalier depuis l'étage 1.
3. Les prix et revenus de l'étage 2 gardent un achat environ toutes les 30 s (simulation verte, trajets réels compris).
4. L'ascenseur acheté : une cabine dessert le rez-de-chaussée, l'étage 1 et l'étage 2 ; dans la cabine, un bouton par niveau ; elle monte et descend en douceur, sans faire tomber ni coincer les joueurs ; tout joueur peut la prendre ; le serveur pilote la cabine.
5. Avec `StreamingEnabled`, tout marche comme avant : robots sur les tapis, étiquettes des boutons, écran du collecteur, arènes de combat, porte-armes, portail, enseigne ; rien ne disparaît sous les pieds du joueur.
6. À 6 parcelles pleines, la carte tient sous le nouveau plafond, et le jeu reste fluide (mesure de la QA).
7. Les anciennes sauvegardes restent valides ; le nouvel étage et l'ascenseur sont sauvegardés comme les autres achats.

## Propositions à faire par les agents
- Gameplay : prix du bouton « Étage 2 », des ateliers, portes, murs et de l'ascenseur ; vitesse de la cabine ; réglages de streaming (modes des modèles, rayon) avec leurs conséquences.
- World : place de l'ascenseur (cage visible, accessible aux trois niveaux sans gêner chaînes, escaliers et trémies), style de l'étage 2 (variante de l'étage 1, palette propre).

## Tâches
1. **Gameplay** (d'abord, contrats) : `Reglages.ETAGES[2]` (catalogue complet), `Disposition` de l'étage 2 et de l'ascenseur (emprise, niveaux, noms, tags), remotes de l'ascenseur, cabine pilotée par le serveur, activation de `StreamingEnabled` et adaptation des scripts serveur et client qui supposent toutes les instances présentes, tests et simulation.
2. **World** (sur les contrats) : étage 2 et ses murs, murs de l'étage 1 montés jusqu'au plancher de l'étage 2, cage et cabine de l'ascenseur, modes de streaming des modèles, plafond de pièces relevé à 12 000 dans `controler.luau`.
3. **UI** : rien de nouveau à l'écran ; adaptation au streaming des étiquettes et de l'écran du collecteur si Gameplay ne la couvre pas.
4. **QA** : parcours complet jusqu'à l'étage 2 (avec le bouton d'argent de test), ascenseur à plusieurs, mesure des performances.

## Décisions après Gameplay (2026-12-17)
- Prix et revenus de l'étage 2 proposés par Gameplay (bouton « Étage 2 » à 58 M, ascenseur à 84 M, mur avant à 580 M ; attentes de 24 à 28 s, partie complète 25,9 min) : acceptés pour essai.
- Les robots de l'étage 2 battent le boss du niveau 10 sans amélioration : accepté jusqu'à la refonte des combats en V3 (tâche 106). Option écartée : ajouter des niveaux maintenant, ou exclure ces robots des combats.
- Bouton « Appeler » sur chaque porte de palier (ajout de Gameplay) : gardé.
- Streaming : rayon 96 / 192, parcelles `PersistentPerPlayer` pour le propriétaire (Atomic pour les autres), carte `Persistent`, arènes `Atomic`.

## Après la QA (2026-12-17)
- Ascenseur 1,5 fois plus rapide (décision de l'utilisateur) : 15 studs/s, portes ouvertes 2 s, rez → étage 2 en 4,2 s environ. Option écartée : ×2.
- Départ retardé tant qu'un personnage occupe le seuil ; toit et puits vidés à chaque départ ; boutons de cabine sur V, F et R (pas de conflit avec la barre d'armes).
