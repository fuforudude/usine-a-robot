--!strict
-- Tous les textes affichés au joueur, en français. Les chaînes avec %s ou %d se remplissent par string.format.
-- Pour traduire : dupliquer ce module par langue ; l'interface n'écrit aucun texte ailleurs.

return {
	-- Chargement
	chargement = "Chargement de ton usine…",
	connexionImpossible = "Connexion au serveur impossible. Quitte la partie et reviens.",

	-- HUD
	argent = "Argent",
	revenu = "Revenu",
	parSeconde = "%s/s",
	etages = "Étages",

	-- Collecteur : pastille du HUD, écran du modèle de la parcelle, « +X » quand on le vide
	collecteur = "Collecteur",
	collecteurAstuce = "Marche sur la plaque",
	gainCollecteur = "+%s",

	-- Robots du tapis regroupés en lot : badge au-dessus du robot affiché
	lot = "×%d",

	-- Combats : choix de l'équipe
	choixTitre = "Arène de combat",
	choixAstuce = "Touche un robot pour l'ajouter à l'équipe.",
	choixIncomplete = "Choisis encore %d robot(s).",
	choixAucun = "Achète une machine pour débloquer un robot.",
	placeVide = "+",
	niveau = "Niveau %d",
	niveauBoss = "Niveau %d · BOSS",
	niveauGagne = "Déjà gagné",
	niveauNouveau = "À gagner",
	precedent = "<",
	suivant = ">",
	ennemis = "Ennemis : %s",
	ennemiGroupe = "%d× %s",
	ennemiBoss = "BOSS %s",
	gainsPremiere = "1re victoire : +%s, %d trophées, %d pièces",
	gainsRejouer = "Déjà gagné : +%d pièces de combat",
	lancer = "Lancer",
	ameliorer = "Améliorer",
	pastilleNombre = "×%d",

	-- Combats : statistiques d'un robot (carte, amélioration)
	statVie = "PV %s",
	statAttaque = "ATQ %s",
	statCadence = "%s coup/s",

	-- Combats : amélioration
	amelioTitre = "Améliorer tes robots",
	amelioPieces = "Pièces de combat",
	amelioNiveau = "Niv. %d",
	amelioBouton = "Améliorer",
	amelioCout = "%d pièces",
	amelioManque = "Il manque %d",
	amelioVie = "PV %s > %s",
	amelioAttaque = "ATQ %s > %s",
	amelioVide = "Achète une machine pour débloquer un robot.",

	-- Combats : fin
	finVictoire = "Victoire !",
	finDefaite = "Défaite",
	finPremiere = "Première victoire du niveau %d !",
	finRejouee = "Niveau %d déjà gagné : seulement des pièces.",
	finDefaiteInfo = "Aucun gain cette fois, mais rien n'est perdu : améliore tes robots et réessaie.",
	finArgent = "Argent",
	finTrophees = "Trophées",
	finPieces = "Pièces de combat",
	finRetour = "Tu retournes sur ta parcelle.",
	finContinuer = "Continuer",
	finAmeliorer = "Améliorer",

	-- Gains hors ligne
	horsLigneTitre = "Bon retour !",
	horsLigneCorps = "Pendant ton absence (%s), ton usine a rapporté %s.",
	horsLigneRegle = "Tu reçois %d %% de ton revenu, pour %s d'absence au plus.",
	horsLignePlafonne = "Ton absence dépasse ce maximum : le surplus n'est pas compté.",
	horsLigneFermer = "Super !",

	-- Notifications (genre -> mot qui accompagne la couleur)
	genreInfo = "Info",
	genreSucces = "Succès",
	genreErreur = "Erreur",

	-- Étiquettes du monde
	prix = "Prix : %s",
	manque = "Il manque %s",
	parcelleLibre = "Parcelle libre",
	parcelleNumero = "Parcelle %d",
}
