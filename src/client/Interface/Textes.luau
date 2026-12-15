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

	-- Robots du tapis regroupés en lot : badge au-dessus du robot affiché
	lot = "×%d",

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
