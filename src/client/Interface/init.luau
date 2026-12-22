--!strict
-- Interface du jeu : monte tous les écrans, les montre au premier EtatJoueur (avant : « Chargement »), les détruit à l'arrêt.
-- Un écran qui plante n'entraîne pas les autres : chaque étape est protégée et l'erreur est écrite dans la console.
local ArgentTest = require(script.ArgentTest)
local Chargement = require(script.Chargement)
local CombatTour = require(script.CombatTour)
local EcranCollecteur = require(script.EcranCollecteur)
local Etages = require(script.Etages)
local Etat = require(script.Etat)
local EtiquettesMonde = require(script.EtiquettesMonde)
local Hud = require(script.Hud)
local Notifications = require(script.Notifications)
local Textes = require(script.Textes)
local TowerDefense = require(script.TowerDefense)

local Interface = {}

local actif = false
local desabonner: (() -> ())? = nil

local function proteger(nom: string, fonction: () -> ())
	xpcall(fonction, function(erreur: unknown)
		warn(`[Interface] {nom} : {erreur}`)
	end)
end

local function montrerJeu()
	Chargement.cacher()
	proteger("Hud", Hud.afficher)
	proteger("CombatTour", CombatTour.afficher)
	proteger("ArgentTest", ArgentTest.afficher)
end

--- Monte les écrans, puis connecte les remotes et attend le premier état du serveur.
function Interface.demarrer()
	if actif then
		return
	end
	actif = true
	proteger("Notifications", Notifications.monter)
	proteger("Chargement", Chargement.monter)
	proteger("Hud", Hud.monter)
	proteger("EtiquettesMonde", EtiquettesMonde.monter)
	proteger("EcranCollecteur", EcranCollecteur.monter)
	proteger("CombatTour", CombatTour.monter)
	proteger("Etages", Etages.monter)
	proteger("TowerDefense", TowerDefense.monter)
	proteger("ArgentTest", ArgentTest.monter)

	Notifications.afficher()
	Chargement.afficher()
	-- Enregistré après les écrans : leurs mises à jour passent avant l'ouverture de l'interface.
	desabonner = Etat.surEtat(function(_etat, premier)
		if premier then
			montrerJeu()
		end
	end)
	-- Les remotes en dernier : tous les écrans écoutent déjà quand le premier état arrive.
	Etat.demarrer(function(raison)
		warn(`[Interface] serveur injoignable : {raison}`)
		Chargement.echec(Textes.connexionImpossible)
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
	proteger("ArgentTest", ArgentTest.detruire)
	proteger("Etages", Etages.detruire)
	proteger("TowerDefense", TowerDefense.detruire)
	proteger("CombatTour", CombatTour.detruire)
	proteger("EcranCollecteur", EcranCollecteur.detruire)
	EtiquettesMonde.detruire()
	Hud.detruire()
	Chargement.detruire()
	Notifications.detruire()
	Etat.arreter()
end

return Interface
