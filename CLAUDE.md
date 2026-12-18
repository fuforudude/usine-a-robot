# Usine à Robots

Tycoon Roblox, 6 joueurs au plus par serveur (une parcelle chacun). **Carte du projet** : lis-la au lieu de relire tout `src/`. En cas de doute, le code et les specs de `docs/specs/` font foi ; chemins relatifs à la racine.

## Le jeu aujourd'hui
- Le joueur achète en marchant sur des boutons : machines (robots sur un tapis), portes (marques et multiplicateurs), décors et murs. Le serveur décide de tout ; le client n'affiche que.
- **Chaînes parallèles** (spec `2026-12-17-progression-parallele`) : chaque achat a une `categorie` (`usine`, `buffer`, `utilitaire`, `arme`, `decoration` ; `etage` pour un bouton d'étage). Chaque catégorie d'un niveau est une chaîne (prérequis = le précédent seul), toutes visibles en même temps ; la k-ième décoration d'un niveau s'ouvre au k-ième mur. L'étage suivant : tout le niveau acheté.
- **Étages** (spec `2026-12-15-etages`) : plus de renaissance. Une fois le rez-de-chaussée complet, on achète l'étage 1. Chaque étage (spec `2026-12-17-armes-etages`) : 9 usines, 10 buffers, une potion puis 4 murs (ascenseur d'abord à l'étage 2), une arme, 4 décorations. `Reglages.ETAGES` : en ajouter un = une entrée + son plan dans `Disposition.ETAGES` + sa construction World.
- **Collecteur** (spec `2026-12-16-collecteur-rythme`) : les ventes de robots vont au collecteur de la parcelle, qu'on vide en marchant sur la plaque (propriétaire seul). Combats et autres gains vont directement au compte. Robots non regroupés (plus de « ×N »), ils tombent à la naissance.
- **Potions** (spec `2026-12-17-armes-etages`) : `potion_vitesse` (étage 1), `potion_force` (étage 2). L'achat montre un distributeur (invite « Prendre », une potion par minute et par joueur), le Tool se boit à l'activation : effet de 30 s par attribut du Player, perdu à la mort. Réglages : `Reglages.POTIONS`.
- **Rythme** : un achat environ toutes les 30 s en jouant, 31 min pour tout finir (simulation `tests/partage/Equilibrage.spec.luau`, qui marche les vrais trajets).
- **Combats** (spec `2026-12-18-v3-combat-tour-par-tour`) : tour par tour, 3 robots différents contre 3 robots corrompus (IA), ordre des tours par vitesse. 28 robots (un par usine, débloqué par son achat), chacun un rôle (tank, attaquant, soigneur, soutien ; stats du rôle seul) et 3 capacités (base, spéciale avec recharge, passive). 30 étapes en 3 chapitres (un par niveau de l'immeuble, ouvert avec un robot de cet étage), boss à chaque 10e. XP par robot (niveaux 1 à 10), pièces de combat pour améliorer les capacités (rangs 0 à 5), petit bonus d'argent à la 1re victoire. Le serveur fait avancer le combat et attend le choix du joueur ; pas de téléportation à la fin. Équilibrage : `tests/partage/EquilibrageCombat.spec.luau` (imprime les chiffres).
- **Aucun gain hors ligne** (supprimé). Profil sauvegardé avec ProfileStore (`docs/adr/0001-profilestore.md`).
- **HUD minimal** : trois ressources (argent, revenu/s, étages). Voir « Agents : cadre standard ».

## Carte du code
Rojo : `default.project.json` (jeu), `test.project.json` (tests). Studio n'est jamais la source du code.

`src/partage/` (serveur et client, sans état) :
- `Reglages` : toute la valeur d'équilibrage et le catalogue (`ACHATS`, `ETAGES`, `CATALOGUE`, `PAR_ID`, `ETAGE_DE`, `COMBAT`, `COLLECTEUR`, `ASCENSEUR`, `SONS` (identifiants des sons), `RESSENTI` (durées et amplitudes des effets), `DONNEES`). Données pures, chargeable dans Lune.
- `Disposition` : plan du monde (positions, tailles, tapis, étages, arènes, murs, porte) et contrat des instances (`NOMS`, `ATTRIBUTS`, `TAGS`). Données pures.
- `Regles` : règles d'achat (`refusAchat`, `boutonVisible`, `prix`), revenu, `dureeTrajet` (source unique de l'instant de vente).
- `ReglesPotions` : potion d'un achat, cadence des distributeurs, vitesse et dégâts sous effet.
- `MoteurCombat` : moteur pur et déterministe du tour par tour (ordre, capacités, statuts, passives, recharges, fin, IA, `simuler`) et types des événements envoyés au client. `ProgressionCombat` : robots débloqués, XP, améliorations, étapes et chapitres, validation d'un lancement, récompenses.
- `Remotes` : création et accès des RemoteEvent, type `EtatJoueur`. `Nombres` : affichage des nombres (arrondi vers le bas). `Ressenti` : règles pures du retour au clic et des effets d'arme (achats nouveaux, son d'une arme, geste du bras). `FileLecture` (file des événements de combat jouée dans l'ordre, un seul lecteur), `Visee` : le trajet d'un coup (`ReglesArmes.trajet` sur les personnages et la ligne de vue du jeu), le même pour le serveur qui le joue et le client du tireur qui le montre aussitôt.
- `PlacementRobots`, `MarquesRobots` : où est un robot sur le tapis, sa chute, quelles portes il a franchies.
- `CollecteurAffichage`, `MiseEnPage`, `MiseEnPageCombat`, `VueCombat` (équipe, étapes, résultats appliqués, cibles, arc du menu radial), `CameraCombat` (cadrage du ring) : logique pure de l'interface.

`src/serveur/` (point d'entrée `init.server.luau` : `Remotes.obtenir` d'abord, puis `Donnees`, `Parcelles`, `Usine`, `Combats`, `Armes`, `Potions`, `Ascenseurs`, `Joueurs`, `Qa`) :
- `Donnees` : seul accès aux sauvegardes (ProfileStore). `Profils` : lecture, migrations, achat, vidage du collecteur (pur).
- `Joueurs` : arrivée et départ (parcelle, données, partie). `Parcelles` : attribution, boutons, bâtiments et étages montrés ou masqués (Parent nil), plaques du collecteur.
- `Usine` : partie d'un joueur (production vers le collecteur, achats, `EtatJoueur`, `leaderstats`). `Chaine` : naissance et vente des pièces (pur). `Combats` : combats tour par tour (session par joueur, IA des ennemis, rythme des animations, crédit de la victoire, abandon). `Validation` : contrôles des demandes. `Potions` : distributeurs (invite « Prendre »), boisson (`Tool.Activated`), effet et mort.
- `Ascenseurs` (spec `2026-12-17-etage-2-ascenseur`) : cabine de chaque parcelle sur une glissière en servo, portes de palier, ProximityPrompt « Appeler » par palier et une seule « Utiliser » dans la cabine (le client ouvre le popup des étages, puis remote `ChoisirNiveau`), attribut `EnTrajet`, départ retardé tant que le seuil est occupé, secours du puits. `Cabine` : ses règles pures (file des arrêts, trajet, validation des demandes, calage, puits).

`src/client/` (point d'entrée `init.client.luau`) :
- `AnimationPieces` : robots sur les tapis (une piste par étage), sur `NaissancePiece`. `AnimationsRobots` : joue une animation de capacité sur un robot posé (pièces `Corps`, `BrasArme`, `Arme`, attaches `PivotArme` et `PointTir`, contrat en tête de `outils/monde/Robots.luau`). `Attaque` : coups des armes (remote `Attaquer`) et leur ressenti (geste ample au corps à corps, recul et flash à distance, son), prédit pour le tireur, rejoué chez les autres sur `Coup`. `Tirs` : visuels des projectiles, rayons et explosions (modèles de World dans `ReplicatedStorage.Projectiles`, contrat en tête de `outils/monde/Projectiles.luau`). `RetourClic` (spec `2026-12-17-ressenti-ascenseur`) : retour au clic réutilisable (`sur(objet)`, `achat(id)`, `etincelles`, `flash`, `son`), branché seul sur toute invite déclenchée et sur les boutons achetés.
- `Interface/` : `init` monte tout ; `Etat` (reçoit `EtatJoueur` et `Message`), `Hud`, `EtiquettesMonde` (nom et prix des boutons), `EcranCollecteur` (montant sur `Ecran`), `Notifications`, `Chargement`, `Style`, `Textes` (tous les textes français), `Composants/` (Bouton, Cadre, Fenetre, Icones). Combats tour par tour : `CombatTour` (invite de l'arène, file des `EvenementCombat` jouée dans l'ordre, barre x2 / Abandonner, HUD masqué en combat), `ChoixEquipe`, `MenuRadial`, `FinTour`, `AmeliorationRobots`, `Composants/ApercuRobot` ; lecture 3D : `src/client/LectureTour` (robots, PV / bouclier / statuts / recharge au-dessus, robots à `Disposition.ARENE.echelle` (boss ×2), animations par `AnimationsRobots` avec les résultats montrés à `PosesRobots.IMPACT`, repli en Tween pour un modèle sans `PivotArme`).

`outils/` : `tout-verifier.mjs` (tout le contrôle), `analyser-types.mjs`, `publier.mjs`. `outils/monde/` : générateurs Lune de `monde/*.rbxm` (`Carte`, `Parcelles`, `Decor`, `Robots`, `RobotsCorrompus`, `Arenes`, `Armes` : Tools de `ServerStorage.Armes`, corps à corps tenus tête en haut par leur `Grip` ; `Potions` : Tools de `ServerStorage.Potions` ; `Projectiles` : visuels des tirs dans `ReplicatedStorage.Projectiles` (`Rivet`, `Plasma`, `ExplosionPlasma`, `Laser`, `Arc`)), `generer.luau`, `controler.luau` (conformité à Disposition et Reglages, budget de pièces), `monde.json` (auteur de chaque carte), `R.luau`, `objet.luau`, `lire-objet.luau`, `empreinte.luau`. `outils/tests/` : `lancer-specs.luau` (mini TestEZ dans Lune) et `BancServeur.luau` (faux Roblox pour `services/`). `tests/` : specs `*.spec.luau` (`partage/`, `serveur/`), `Lanceur.luau` (cloud et Studio). `bibliotheque/objets.json` : objets générés. `.claude/roblox.json` : places.

## Contrats
**Remotes** (`src/partage/Remotes.luau`, créés par le serveur dans `ReplicatedStorage.Remotes`) :
- Serveur vers client (armes, spec `2026-12-17-armes-etages`) : `Coup(auteur, arme, numero, depart, fin)` à tous pour chaque coup accepté ; `Impact(auteur, numero, position)` à tous quand un projectile (simulé par le serveur, `Armes.avancerTirs`) s'arrête. Dégâts déjà donnés.
- Serveur vers client : `EtatJoueur(etat)` au propriétaire, état complet à chaque changement ; `NaissancePiece(parcelle, trajet, depart)` à tous (trajet = id du générateur, depart = `GetServerTimeNow()`) ; `Message(texte, genre)` ; `EvenementCombat(evenement)` au joueur : `debut`, puis `tour` (choix = ouvrir le menu radial) et `action` (animation, résultats, `duree` attendue par le serveur), `vitesse`, et `fin` (gains déjà crédités) ; types dans `MoteurCombat`.
- Client vers serveur (armes) : `Attaquer(visee, numero?)` ; le serveur choisit la cible (`ReglesArmes.cible`, corps à corps à plat avec le regard ; trajet par `Visee.trajet`, que le client du tireur prédit à l'identique et recale sur `Coup`), cadence par joueur avec la marge `JOUEURS.toleranceCadence`, simule les projectiles (`ReglesArmes.impact`, `souffle`) et lit l'attribut `MultiplicateurDegats` du joueur (`ReglesPotions.degats`).
- Client vers serveur (combats, délai `COMBAT.delaiDemande` par remote) : `LancerEtape(equipe, etape)` (3 robots différents débloqués ; aussi « Combat suivant ») ; `ChoisirCapacite("base" | "speciale", cible?)` (ignoré si pas son tour, recharge, cible invalide : `MoteurCombat.refusChoix`) ; `VitesseCombat(rapide)` ; `QuitterCombat()` (abandon sans gain, retour sur la parcelle ; sans délai) ; `AmeliorerCapacite(robot, "base" | "speciale" | "passive")`.
- Client vers serveur : `ChoisirNiveau(niveau)` (étage choisi dans le popup de la cabine : entier de 0 à `EtatJoueur.etages`, joueur dans la cabine (`ReglesCabine.dansLaCabine`, règle commune au serveur, au popup et à la caméra), cadence `ASCENSEUR.delaiDemande` ; refus silencieux). Demande malformée ou trop rapprochée ignorée.
- Potions : aucun remote (invite du distributeur, puis `Tool.Activated`, vérifiés par le serveur : portée, vivant, potion en main, délai).
- Achats et vidage du collecteur : aucun remote, le serveur écoute `Touched` sur les boutons et sur la plaque.

**`EtatJoueur`** : `argent`, `collecteur`, `revenu`, `etages`, `achats` (`{[id]: true}`), `combat` (`etapeMax`, `pieces`, `robots` : `{ [robot]: { niveau, xp, rangs = { base, speciale, passive } } }`, absent = niveau 1).

**Tags** (`Disposition.TAGS`) : `Parcelle`, `Bouton`, `Batiment`, `Etage`, `EntreeArene`, `PlaqueCollecteur`, `PorteArme`, `ChampForce`, `Distributeur`. **Attributs** (`ATTRIBUTS`) : `Parcelle`, `ProprietaireId`, `ProprietaireNom`, `AchatId`, `Etage`, `Niveau` (sur la `Cabine` : dernier arrêt atteint, 0 à 2), `EnTrajet` (sur la `Cabine`, boolean : vrai du départ jusqu'au calage ; l'UI y cale la caméra). **Noms** (`Disposition.NOMS`) : `Monde`, `Carte`, `Apparition`, `Parcelles`, `Parcelle<n>`, `Dalle`, `Tapis`, `Vente`, `Enseigne`, `Boutons`, `Batiments`, `Etages`, `Etage<n>`, `Arenes`, `Arene<n>`, `RobotsCorrompus`, `Collecteur`, `Plaque`, `Ecran`, `Cabine`, `Plancher` (sa PrimaryPart, porte l'invite `Utiliser` = `inviteCabine`), `PortePalier<n>`, `TrappeAscenseur`. Détail des instances : en-tête de `Disposition.luau`.

**Joueur** : attribut `Parcelle` (1 à 6, absent sans parcelle) ; `MultiplicateurVitesse` et `MultiplicateurDegats` (number, absents sans potion en cours : lus par `Course` côté client et par le combat côté serveur, via `ReglesPotions.vitesse` / `degats`) ; dossier `leaderstats` avec `Étages` et `Étape` (plus haute étape de combat gagnée). Parcelle : `ProprietaireId` (0 si libre), `ProprietaireNom`.

**Profil** : `Reglages.DONNEES.version` = 4. Champs : `version`, `argent`, `collecteur`, `achats`, `etages`, `combat`, `dernierDepart` (ancien, jamais lu), `renaissances` (ancien, jamais lu). Migrations (`src/serveur/Profils.luau`, table `MIGRATIONS`, testées dans `tests/serveur/Profils.spec.luau`) : 1 vers 2 (`revenu` retiré, `etages = 0`, `combat` vide), 2 vers 3 (`collecteur = 0`), 3 vers 4 (combats tour par tour : progression de combat V2 remise à zéro, usine intacte). Changer le profil = incrémenter `version` + une migration + un test.

## Commandes (depuis la racine, outils via `rokit install` et `wally install`)
- Tout vérifier (comme la CI) : `lourd node outils/tout-verifier.mjs` ; `--cartes` pour la seule partie carte. Elle régénère `monde/`.
- Régénérer une carte : `lune run outils/monde/generer.luau <Nom>` (ex. `Parcelles`) ; sans nom, toutes celles dont `monde.json` donne `claude` comme auteur.
- Specs Lune : `lune run outils/tests/lancer-specs.luau [motif]` (motif : ne lance que les specs dont le nom le contient, ex. `EquilibrageCombat`). Contrôler la carte : `lune run outils/monde/controler.luau`.
- Types : `node outils/analyser-types.mjs`. Format : `stylua --check src tests outils`. Lint : `selene src`.
- Hook `Stop` (`.claude/hooks/verif-luau.mjs`) : `stylua --check` (`src tests outils`) et `selene` (`src`) sur les `.luau` modifiés.

## CI et publication
- Check `verifier` sur chaque PR vers `main`. Carte commitée = carte générée (génération déterministe) : tout octet changé dans `monde/` est un échec (sauf écart flottant, voir `docs/claude/ci-publication.md`).
- Publication par la CI seulement, après fusion sur `main` : test automatique. La production attend l'approbation de l'utilisateur (onglet Actions, « Review deployments ») : Claude ne l'approuve ni ne la déclenche jamais. Une clé Open Cloud par expérience, secret `ROBLOX_API_KEY` de son environnement GitHub (`test`, `production`), jamais un secret du dépôt.
- Procédure détaillée, workflows et réglages restants : `docs/claude/ci-publication.md`, `docs/publications.md`.

## Agents : cadre standard
Le Game Director ne répète plus ces règles dans chaque consigne.
- **Git** : travailler dans son worktree, sur la branche de base indiquée ; pousser sa branche `agents/*`, jamais `main`. Commits en français, au nom de l'utilisateur (identité git inchangée), SANS ligne `Co-Authored-By`.
- **Machine** : toute commande lourde passe par `lourd`. Pas de mode surveillance ; arrêter ses processus avant de rendre la main.
- **Studio** : instance « Usine de robots (test) », place 131433330214094. Son id MCP change à chaque ouverture : appeler `list_roblox_studios`. Ne jamais sauvegarder ni publier la place (liée au cloud), ne jamais toucher aux autres places ouvertes. Arrêter tout test en jeu avant de rendre la main. Un seul agent à la fois pilote Studio, et seulement si la consigne dit « Studio est à toi ».
- **Rojo** : `rojo serve` tourne sur le port 34873, depuis le dossier principal, sur la branche d'intégration.
- **Données de test** : le DataStore n'est pas accessible dans Studio, ProfileStore passe sur son Mock. Pour préparer un état de jeu, utiliser `outils/qa/qa.luau` (mode d'emploi : `outils/qa/LISEZMOI.md`), passé à `execute_luau` en Play côté serveur (il appelle le pont `ServerStorage.PontQa`, créé par `src/serveur/Qa.luau` seulement dans Studio) ; toujours finir par l'action `restaurer`.
- **Intégrer des branches** : `node outils/integrer.mjs <branche>…` fusionne dans la branche courante (jamais `main`), lance `tout-verifier` une fois et pousse ; s'arrête sans pousser sur conflit ou échec.
- **Publication** : pas de clé Open Cloud en local, donc ni `roblox tests` ni `roblox publier` depuis la machine.
- **Budget de la carte** : le plafond de pièces (`BUDGET` dans `outils/monde/controler.luau`) n'est jamais relevé sans décision de l'utilisateur.
- **Interface** : le moins d'éléments possible sur l'écran du joueur ; rien de nouveau dans le HUD sans décision de l'utilisateur.
- **Rapport** : 15 lignes au plus : ce qui est fait, les chiffres, ce qui n'a pas été vu, et une éventuelle DÉCISION REQUISE. Le détail va dans un fichier si besoin.

## Pièges connus
- Rojo perd les propriétés `Ref` en synchro live : d'où les `Bone` imbriqués des flèches des tapis (`outils/monde/Parcelles.luau`).
- `AssemblyLinearVelocity` n'est pas sérialisé dans les .rbxm : la vitesse des bandes de tapis est écrite par Lune (`Parcelles.luau`).
- La vente se fait à la bouche jaune, à `Regles.dureeTrajet` : source unique pour le crédit serveur et la disparition du robot. Ne jamais la recalculer ailleurs.
- Fins de ligne en LF (StyLua, `.gitattributes`) ; indentation par tabulations, 120 colonnes.
- La carte commitée doit être identique à la carte générée : régénérer et commiter `monde/` à chaque changement d'un générateur ou de `Disposition`/`Reglages`. Ne pas régénérer une carte dont l'auteur est `utilisateur`.
- **Streaming** (`StreamingEnabled`) : côté client, tout se suit par les tags (`GetInstanceAddedSignal`/`RemovedSignal`, un retrait peut venir du streaming) ; les parcelles sont en `PersistentPerPlayer` (le serveur y ajoute leur propriétaire). Avant toute téléportation : `Parcelles.precharger` (attente bornée), puis `Parcelles.poser`.
- Boutons et bâtiments sont masqués par `Parent = nil`, jamais par transparence ni destruction ; le client suit les tags par `GetInstanceAddedSignal`/`RemovedSignal`.
- Un étage ou un collecteur absent de la carte est ignoré avec un avertissement, pas une erreur : une vieille carte ne casse pas le serveur.
- `Reglages` et `Disposition` doivent rester des données pures (ni `game`, ni `require`) pour se charger dans Lune.
- Aucun texte écrit hors de `Textes.luau` côté client ; le client n'invente aucun prix ni gain.
- Pas de modification dans Studio sans report dans `src/` ou dans un générateur de `outils/monde/` : elle serait perdue.

## Corrigé deux fois
Une correction demandée deux fois par l'utilisateur s'ajoute ici, en une ligne, avec la règle à suivre.
