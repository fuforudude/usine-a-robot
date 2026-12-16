--!strict
-- Collecteur côté affichage : fonctions pures (ni game, ni require de Roblox), testées dans Lune. Le serveur crédite et
-- vide le collecteur ; le client lit son montant dans EtatJoueur.collecteur et ne fait que le montrer.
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

--- Montant vidé entre deux états : le collecteur ne baisse que quand le propriétaire le vide (le serveur seul décide),
--- donc toute baisse est un vidage. nil au premier état (`avant` absent), sans baisse, ou si la baisse est inférieure à 1.
function CollecteurAffichage.vidage(avant: number?, apres: number): number?
	if avant == nil or apres >= avant then
		return nil
	end
	local vide = avant - apres
	if vide < 1 then
		return nil
	end
	return vide
end

return CollecteurAffichage
