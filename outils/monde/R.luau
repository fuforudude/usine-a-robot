-- R : les constructeurs Roblox de Lune donnés à chaque construction, plus :
-- - R.charger(nom) : l'objet <nom> de bibliotheque/objets.json (généré ou importé dans Studio, stocké par ses
--   identifiants d'assets), recréé par objet.luau ;
-- - R.placer(objet, cframe) : déplace un objet (pièce ou modèle) pour que sa pièce de référence
--   (PrimaryPart, sinon la première pièce trouvée) soit à cframe, en gardant la forme de l'objet ;
-- - R.construction(nom) : la fonction de construction outils/monde/<nom>.luau, pour bâtir sur une autre (RobotsCorrompus
--   part des Robots).
-- Partagé par generer.luau et controler.luau. L'aperçu dans Studio (agent World) fournit les mêmes fonctions, écrites
-- de la même façon (recopier placer et objet.luau tels quels).
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")
local serde = require("@lune/serde")

local objets = serde.decode("json", fs.readFile("bibliotheque/objets.json"))
local objet = luau.load(fs.readFile("outils/monde/objet.luau"), { debugName = "objet.luau" })()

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

-- Message reconnu par controler.luau : la construction attend un objet pas encore ajouté à objets.json.
local MANQUANT = "introuvable : l'objet n'est pas encore dans bibliotheque/objets.json"

return setmetatable({
	placer = placer,
	construction = function(nom: string)
		return luau.load(fs.readFile(`outils/monde/{nom}.luau`), { debugName = nom })()
	end,
	MANQUANT = MANQUANT,
	charger = function(nom: string)
		if not objets[nom] then
			error(`{nom} {MANQUANT}`)
		end
		return objet(roblox, nom, objets[nom])
	end,
}, { __index = roblox })
