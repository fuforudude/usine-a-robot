--!strict
-- Interface du jeu : monte tous les écrans, les montre au premier EtatJoueur (avant : « Chargement »), les détruit à l'arrêt.
-- Un écran qui plante n'entraîne pas les autres : chaque étape est protégée et l'erreur est écrite dans la console.
local Chargement = require(script.Chargement)
local Etat = require(script.Etat)
local EtiquettesMonde = require(script.EtiquettesMonde)
local GainsHorsLigne = require(script.GainsHorsLigne)
local Hud = require(script.Hud)
local Notifications = require(script.Notifications)
local Renaissance = require(script.Renaissance)
local Textes = require(script.Textes)

local Interface = {}

local actif = false
local desabonner: (() -> ())? = nil

local function proteger(nom: string, fonction: () -> ())
	local ok, erreur = pcall(fonction)
	if not ok then
		warn(`[Interface] {nom} : {erreur}`)
	end
end

local function montrerJeu()
	Chargement.cacher()
	proteger("Hud", Hud.afficher)
	proteger("Renaissance", Renaissance.afficher)
	proteger("GainsHorsLigne", GainsHorsLigne.afficher)
end

--- Connecte les remotes au plus tôt, monte les écrans et attend le premier état du serveur.
function Interface.demarrer()
	if actif then
		return
	end
	actif = true
	-- Les remotes d'abord : un état envoyé pendant qu'on construit les écrans est gardé, pas perdu.
	Etat.demarrer(function(raison)
		warn(`[Interface] serveur injoignable : {raison}`)
		Chargement.echec(Textes.connexionImpossible)
	end)
	proteger("Notifications", Notifications.monter)
	proteger("Chargement", Chargement.monter)
	proteger("Hud", Hud.monter)
	proteger("Renaissance", Renaissance.monter)
	proteger("GainsHorsLigne", GainsHorsLigne.monter)
	proteger("EtiquettesMonde", EtiquettesMonde.monter)

	Notifications.afficher()
	if Etat.courant() then
		montrerJeu()
	else
		Chargement.afficher()
	end
	-- Enregistré après les écrans : leurs mises à jour passent avant l'ouverture de l'interface.
	desabonner = Etat.surEtat(function(_etat, premier)
		if premier then
			montrerJeu()
		end
	end)
end

--- Détruit les écrans, déconnecte tout.
function Interface.detruire()
	if not actif then
		return
	end
	actif = false
	if desabonner then
		desabonner()
		desabonner = nil
	end
	EtiquettesMonde.detruire()
	GainsHorsLigne.detruire()
	Renaissance.detruire()
	Hud.detruire()
	Chargement.detruire()
	Notifications.detruire()
	Etat.arreter()
end

return Interface
