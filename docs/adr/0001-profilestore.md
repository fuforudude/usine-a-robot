# ADR 0001 : ProfileStore pour les données des joueurs

Statut : accepté
Date : 2026-11-25

## Contexte
Une progression perdue ou écrasée par un autre serveur est le pire bug du jeu.

## Décision
`src/serveur/Donnees.luau` est le seul module qui touche aux données ; il utilise ProfileStore (`lm-loleris/profilestore@1.0.3`, dépendance serveur Wally). Choix validé par l'utilisateur.

## Conséquences
Le verrou de session et les nouvelles tentatives sont fournis. Les données portent une version de schéma. Un profil qui ne se charge pas renvoie le joueur, sans profil vide.
