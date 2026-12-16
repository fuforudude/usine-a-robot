--!strict
-- Contrôles communs aux demandes des clients, en fonctions pures.
local Validation = {}

--- Une position NaN est refusée (la comparaison est fausse).
function Validation.aPortee(a: Vector3, b: Vector3, portee: number): boolean
	return (a - b).Magnitude <= portee
end

--- `derniere` : instant de la dernière demande retenue, nil s'il n'y en a pas eu.
function Validation.delaiRespecte(derniere: number?, maintenant: number, delai: number): boolean
	return derniere == nil or maintenant - derniere >= delai
end

return Validation
