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

	-- Bouton d'essai (réservé aux testeurs)
	argentTest = "Argent de test",

	-- Collecteur : écran du modèle de la parcelle
	collecteur = "Collecteur",
	collecteurAstuce = "Marche sur la plaque",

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

	-- Notifications (genre -> mot qui accompagne la couleur)
	genreInfo = "Info",
	genreSucces = "Succès",
	genreErreur = "Erreur",

	-- Ascenseur : popup des étages
	etagesTitre = "Étages",
	niveauRez = "Rez-de-chaussée",
	niveauEtage = "Étage %d",
	niveauIci = "%s (ici)",

	-- Étiquettes du monde
	prix = "Prix : %s",
	manque = "Il manque %s",
	parcelleLibre = "Parcelle libre",
	parcelleNumero = "Parcelle %d",

	-- Combats tour par tour (V3) : choix de l'équipe et de l'étape
	tourChoixTitre = "Arène de combat",
	tourEquipe = "Ton équipe",
	tourEquipeAstuce = "Touche 3 robots pour former ton équipe.",
	tourEquipeManque = "Choisis encore %d robot(s).",
	tourAucunRobot = "Achète une usine pour débloquer un robot.",
	tourChapitre = "Chapitre %d",
	tourChapitreFerme = "Débloque un robot de cet étage pour ouvrir ce chapitre.",
	tourEtape = "%d",
	tourEtapeTitre = "Étape %d",
	tourEtapeBoss = "Étape %d · BOSS",
	tourEtapeGagnee = "Gagnée : rejouable",
	tourEtapeJouable = "À gagner",
	tourEtapeFermee = "Gagne l'étape d'avant pour l'ouvrir.",
	tourEnnemi = "%s niv. %d",
	tourEnnemiBoss = "BOSS %s niv. %d",
	tourLancer = "Combattre",
	tourAmeliorer = "Améliorer",
	tourNiveau = "Niv. %d",
	roles = {
		tank = "Tank",
		attaquant = "Attaquant",
		soigneur = "Soigneur",
		soutien = "Soutien",
	} :: { [string]: string },

	-- Combats tour par tour : pendant le combat
	tourBandeau = "Étape %d · Manche %d",
	tourAuJoueur = "À toi : %s",
	tourAEnnemi = "Tour de l'ennemi",
	tourChoisirCible = "Touche la cible de « %s »",
	tourVitesse = "×2",
	tourQuitter = "Abandonner",
	tourRetour = "Retour",
	tourRecharge = "%d",
	tourPassive = "Passive",
	tourSpe = "SPÉ",
	tourSpeRecharge = "SPÉ %d",
	tourBoss = "BOSS",
	tourDetruit = "Détruit",
	tourReleve = "Relevé !",
	tourRempart = "Rempart !",
	tourPasse = "Étourdi",
	tourDegats = "-%s",
	tourSoin = "+%s",
	tourBouclier = "+%s",
	statuts = {
		brulure = "BRÛ",
		etourdi = "ÉTO",
		provocation = "PROV",
		renforce = "ATQ+",
		affaibli = "ATQ-",
		vulnerable = "DÉF-",
		protege = "DÉF+",
		regeneration = "RÉG",
	} :: { [string]: string },
	statutTours = "%s %d",

	-- Combats tour par tour : fin
	tourVictoire = "Victoire !",
	tourDefaite = "Défaite",
	tourAbandon = "Combat abandonné",
	tourPremiere = "Étape %d gagnée pour la première fois !",
	tourRejouee = "Étape %d gagnée à nouveau.",
	tourDefaiteInfo = "Aucun gain cette fois : améliore tes robots et réessaie.",
	tourXp = "+%d XP",
	tourMonte = "Niv. %d > %d",
	tourGainPieces = "+%d",
	tourGainArgent = "+%s",
	tourSuivant = "Combat suivant",
	tourReessayer = "Réessayer",
	tourRetourUsine = "Retour à l'usine",

	-- Combats tour par tour : amélioration des robots
	tourAmelioTitre = "Améliorer tes robots",
	tourPieces = "%d pièces de combat",
	tourXpBarre = "XP %d / %d",
	tourXpMax = "Niveau max",
	tourStats = "PV %s · ATQ %s · VIT %s",
	tourCapaciteBase = "Base",
	tourCapaciteSpeciale = "Spéciale · recharge %d",
	tourCapacitePassive = "Passive",
	tourRang = "Rang %d/%d",
	tourCout = "%d",
	tourRangMax = "Max",
}
