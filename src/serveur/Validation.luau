--!strict
-- Contrôles communs aux demandes des clients, en fonctions pures.
local MARGE_BOUTON = 1 -- studs autour du bouton : les pieds y touchent encore quand le centre du corps en sort un peu
local HAUTEUR_BOUTON = 6 -- studs au plus entre le bouton et le centre du corps

local Validation = {}

--- Une position NaN est refusée (la comparaison est fausse).
function Validation.aPortee(a: Vector3, b: Vector3, portee: number): boolean
	return (a - b).Magnitude <= portee
end

--- Le centre du corps est-il au-dessus du bouton ? `taille` : celle de Disposition, le long des axes du monde (les
--- parcelles ne tournent que de 180 degrés). Une position NaN est refusée.
function Validation.surBouton(corps: Vector3, bouton: Vector3, taille: { x: number, y: number, z: number }): boolean
	local ecart = corps - bouton
	return math.abs(ecart.X) <= taille.x / 2 + MARGE_BOUTON
		and math.abs(ecart.Z) <= taille.z / 2 + MARGE_BOUTON
		and ecart.Y >= 0
		and ecart.Y <= HAUTEUR_BOUTON
end

--- `derniere` : instant de la dernière demande retenue, nil s'il n'y en a pas eu.
function Validation.delaiRespecte(derniere: number?, maintenant: number, delai: number): boolean
	return derniere == nil or maintenant - derniere >= delai
end

return Validation
