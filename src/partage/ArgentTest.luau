--!strict
-- Bouton d'argent de test (spec 2026-12-17-argent-de-test) : qui y a droit et combien il verse, en fonctions pures.
-- Le serveur décide de tout ; le client n'affiche le bouton que si EtatJoueur.testeur.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Reglages = require(ReplicatedStorage.Partage.Reglages)

local ArgentTest = {}

--- Droit au bouton : Studio, la place de test, ou un compte de Reglages.TEST.comptes.
function ArgentTest.droit(estStudio: boolean, placeId: number, userId: number): boolean
	return estStudio or placeId == Reglages.TEST.placeId or table.find(Reglages.TEST.comptes, userId) ~= nil
end

--- Joueur qu'on ne peut pas voler : un testeur en production (hors Studio et hors place de test). Il reste attaquable,
--- mais aucun argent ne passe à son tueur ni au dernier attaquant ; sur la place de test et dans Studio, le vol est normal.
function ArgentTest.protegeDuVol(estStudio: boolean, placeId: number, userId: number): boolean
	return ArgentTest.droit(estStudio, placeId, userId) and not estStudio and placeId ~= Reglages.TEST.placeId
end

--- Somme à verser au collecteur pour tout pouvoir acheter : le prix de tout ce qui n'est pas encore acheté (catalogue du
--- rez-de-chaussée et des étages, et bouton de chaque étage pas encore atteint), moins argent et collecteur, jamais
--- négative. Lue dans Reglages.CATALOGUE et Reglages.ETAGES : un étage ajouté y compte sans rien changer ici.
function ArgentTest.montant(achats: { [string]: boolean }, etages: number, argent: number, collecteur: number): number
	local reste = 0
	for _, achat in Reglages.CATALOGUE do
		if not achats[achat.id] then
			reste += achat.prix
		end
	end
	for numero, etage in Reglages.ETAGES do
		if numero > etages then
			reste += etage.prix
		end
	end
	return math.max(0, reste - argent - collecteur)
end

return ArgentTest
