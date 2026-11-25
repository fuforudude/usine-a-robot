--!strict
-- Exemple de module partagé (client et serveur) : des fonctions pures, faciles à tester.
local Calculs = {}

--- Dégâts subis après l'armure, jamais négatifs.
function Calculs.degats(bruts: number, armure: number): number
	return math.max(0, bruts - armure)
end

return Calculs
