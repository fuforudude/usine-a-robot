--!strict
-- Collecteur côté affichage (écran du coffre) : fonctions pures (seulement Nombres), testées dans Lune. Le serveur crédite et
-- vide le collecteur ; le client lit son montant dans EtatJoueur.collecteur et ne fait que le montrer.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Nombres = require(ReplicatedStorage.Partage.Nombres)

local CollecteurAffichage = {}

--- Montant du collecteur dans un EtatJoueur reçu. Tolérant : champ absent (serveur plus ancien), non numérique, NaN,
--- infini ou négatif donnent 0 ; arrondi vers le bas comme l'argent (jamais plus que le joueur n'a).
function CollecteurAffichage.lire(etat: unknown): number
	if typeof(etat) ~= "table" then
		return 0
	end
	local valeur = (etat :: { [string]: unknown }).collecteur
	if typeof(valeur) ~= "number" or valeur ~= valeur or valeur <= 0 or valeur == math.huge then
		return 0
	end
	return math.floor(valeur)
end

--- Montant du collecteur écrit comme l'argent, abrégé (« 1,5 M »).
function CollecteurAffichage.texteMontant(montant: number): string
	return Nombres.abreger(montant)
end

return CollecteurAffichage
