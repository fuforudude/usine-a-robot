-- Lit des objets dans Studio et rend leurs entrées pour bibliotheque/objets.json (à coller dans ce fichier).
-- À lancer par execute_luau (mode Edit), après avoir réglé SOURCE et PACKAGES ci-dessous :
--   SOURCE : le dossier (ou l'objet) à lire, par exemple workspace.AGENERER_World ;
--   PACKAGES : l'identifiant du package d'origine de chaque objet, s'il n'a plus de PackageLink.
-- Chaque objet est une MeshPart, ou un Model qui en contient une seule (le package inséré tel quel). Le nom de l'entrée
-- est celui de l'objet. Rend un texte JSON, ou une erreur qui dit ce qui empêche de recréer l'objet.
local SOURCE = workspace.AGENERER_World
local PACKAGES = {} -- { Arbre = 70537970835375, … }

local HttpService = game:GetService("HttpService")

local function vecteur(v)
	return { v.X, v.Y, v.Z }
end

local function entree(objet)
	local piece = objet
	if not objet:IsA("MeshPart") then
		local pieces = {}
		for _, d in objet:GetDescendants() do
			if d:IsA("BasePart") then
				table.insert(pieces, d)
			end
		end
		assert(
			#pieces == 1 and pieces[1]:IsA("MeshPart"),
			`{objet.Name} : une seule MeshPart attendue, {#pieces} pièces`
		)
		piece = pieces[1]
	end
	for _, d in piece:GetDescendants() do
		assert(
			d:IsA("SurfaceAppearance") or d:IsA("PackageLink"),
			`{objet.Name} : {d.ClassName} « {d.Name} » non pris en charge par objets.json`
		)
	end
	local lien = objet:FindFirstChildWhichIsA("PackageLink", true)
	local package = PACKAGES[objet.Name] or (lien and tonumber(string.match(lien.PackageId, "%d+")))
	local resultat = {
		package = package,
		MeshId = piece.MeshId,
		TextureID = piece.TextureID ~= "" and piece.TextureID or nil,
		Size = vecteur(piece.Size),
		InitialSize = vecteur(piece.MeshSize), -- taille du maillage d'origine : Roblox met le maillage à l'échelle Size / InitialSize
		Material = piece.Material.Name,
		Color = { math.round(piece.Color.R * 255), math.round(piece.Color.G * 255), math.round(piece.Color.B * 255) },
		CollisionFidelity = piece.CollisionFidelity.Name,
		RenderFidelity = piece.RenderFidelity.Name,
		DoubleSided = piece.DoubleSided or nil,
		Transparency = piece.Transparency ~= 0 and piece.Transparency or nil,
	}
	local apparence = piece:FindFirstChildWhichIsA("SurfaceAppearance")
	if apparence then
		resultat.SurfaceAppearance = {}
		for _, carte in { "ColorMap", "NormalMap", "RoughnessMap", "MetalnessMap" } do
			if apparence[carte] ~= "" then
				resultat.SurfaceAppearance[carte] = apparence[carte]
			end
		end
		if apparence.Color ~= Color3.new(1, 1, 1) then
			local c = apparence.Color
			resultat.SurfaceAppearance.Color = { math.round(c.R * 255), math.round(c.G * 255), math.round(c.B * 255) }
		end
		if apparence.AlphaMode ~= Enum.AlphaMode.Overlay then
			resultat.SurfaceAppearance.AlphaMode = apparence.AlphaMode.Name
		end
	end
	return resultat
end

local objets = {}
for _, objet in if SOURCE:IsA("Folder") then SOURCE:GetChildren() else { SOURCE } do
	objets[objet.Name] = entree(objet)
end
return HttpService:JSONEncode(objets)
