--!strict
-- Potions (spec 2026-12-17-armes-etages), en fonctions pures : le serveur décide avec (src/serveur/Potions.luau), le
-- client (Course) et le combat (Armes) appliquent l'effet.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Reglages = require(ReplicatedStorage.Partage.Reglages)

local POTIONS = Reglages.POTIONS
local MULTIPLICATEUR_MAX = 3 -- au-delà, un attribut est jugé absurde et ignoré

local ReglesPotions = {}

--- La potion de cet identifiant d'achat, nil si ce n'en est pas une (ou pas une chaîne).
function ReglesPotions.potion(id: unknown): Reglages.Potion?
	return if typeof(id) == "string" then POTIONS.potions[id] else nil
end

--- Un joueur peut-il prendre une potion à ce distributeur à `maintenant`, la précédente prise y ayant eu lieu à
--- `derniere` (nil : jamais) ?
function ReglesPotions.prisePermise(derniere: number?, maintenant: number): boolean
	return derniere == nil or maintenant - derniere >= POTIONS.delai
end

-- Le multiplicateur lu sur un attribut : 1 s'il est absent ou absurde.
local function multiplicateur(valeur: unknown): number
	if typeof(valeur) == "number" and valeur >= 1 and valeur <= MULTIPLICATEUR_MAX then
		return valeur
	end
	return 1
end

--- Vitesse de marche ou de course avec l'attribut MultiplicateurVitesse du joueur (nil : aucun effet).
function ReglesPotions.vitesse(base: number, valeur: unknown): number
	return base * multiplicateur(valeur)
end

--- Dégâts d'un coup avec l'attribut MultiplicateurDegats de l'attaquant (nil : aucun effet).
function ReglesPotions.degats(base: number, valeur: unknown): number
	return base * multiplicateur(valeur)
end

return ReglesPotions
