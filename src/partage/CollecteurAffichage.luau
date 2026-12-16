--!strict
-- Collecteur côté affichage : fonctions pures (seulement Nombres), testées dans Lune. Le serveur crédite et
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

--- Montant du collecteur écrit comme l'argent : abrégé, `serre` pour une place étroite (HUD, « +X »).
function CollecteurAffichage.texteMontant(montant: number, serre: boolean?): string
	return Nombres.abreger(montant, nil, serre)
end

--- Le « +X » du vidage : `modele` est Textes.gainCollecteur (« +%s »), le montant est serré.
function CollecteurAffichage.texteGain(modele: string, montant: number): string
	return string.format(modele, CollecteurAffichage.texteMontant(montant, true))
end

--- Centre (px) d'un élément de position absolue `x, y` et de taille `l, h`, dans un calque dont le coin haut gauche est
--- en `origineX, origineY` : là où poser un « +X » d'un calque sans disposition pour qu'il soit sur cet élément.
function CollecteurAffichage.centreDans(
	x: number,
	y: number,
	l: number,
	h: number,
	origineX: number,
	origineY: number
): (number, number)
	return x + l / 2 - origineX, y + h / 2 - origineY
end

return CollecteurAffichage
