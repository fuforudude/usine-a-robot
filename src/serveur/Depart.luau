--!strict
-- Étape facultative d'un départ de joueur : son erreur est signalée mais n'arrête jamais la suite (la sauvegarde).
local Depart = {}

local function avertirParDefaut(texte: string)
	warn(texte)
end

--- Exécute `tache` ; rend false (après `avertir`, `warn` par défaut) si elle lève une erreur.
function Depart.proteger(nom: string, tache: () -> (), avertir: ((string) -> ())?): boolean
	local resultat: { any } = table.pack(pcall(tache)) -- pcall d'une fonction sans retour : le type n'a pas l'erreur
	local ok = resultat[1] == true
	if not ok then
		(avertir or avertirParDefaut)(`[Joueurs] départ, étape « {nom} » en échec : {resultat[2]}`)
	end
	return ok
end

return Depart
