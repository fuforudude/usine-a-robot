-- R : les constructeurs Roblox de Lune donnés à chaque construction, plus :
-- - R.charger(nom) : une copie de bibliotheque/<nom>.rbxm (objet généré ou importé dans Studio, puis enregistré) ;
-- - R.placer(objet, cframe) : déplace un objet (pièce ou modèle) pour que sa pièce de référence
--   (PrimaryPart, sinon la première pièce trouvée) soit à cframe, en gardant la forme de l'objet.
-- Partagé par generer.luau et controler.luau. L'aperçu dans Studio (agent World) fournit les mêmes fonctions, écrites
-- de la même façon (recopier placer telle quelle).
local fs = require("@lune/fs")
local roblox = require("@lune/roblox")

local function placer(objet, cframe)
	if objet:IsA("BasePart") then
		objet.CFrame = cframe
		return objet
	end
	local reference = objet.PrimaryPart
	if not reference then
		for _, d in objet:GetDescendants() do
			if d:IsA("BasePart") then
				reference = d
				break
			end
		end
	end
	assert(reference, `{objet.Name} ne contient aucune pièce`)
	local depart = reference.CFrame
	for _, d in objet:GetDescendants() do
		if d:IsA("BasePart") then
			d.CFrame = cframe * depart:ToObjectSpace(d.CFrame)
		end
	end
	return objet
end

-- Message reconnu par controler.luau : la construction attend un objet pas encore enregistré.
local MANQUANT = "introuvable : l'objet n'a pas encore été enregistré dans la bibliothèque"

return setmetatable({
	placer = placer,
	MANQUANT = MANQUANT,
	charger = function(nom: string)
		local chemin = `bibliotheque/{nom}.rbxm`
		if not fs.isFile(chemin) then
			error(`{chemin} {MANQUANT}`)
		end
		return roblox.deserializeModel(fs.readFile(chemin))[1]:Clone()
	end,
}, { __index = roblox })
