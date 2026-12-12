-- Recrée un objet de bibliotheque/objets.json : une MeshPart à la taille, la texture et l'apparence de l'objet
-- d'origine, ancrée, prête pour R.placer. Utilisé par R.charger (Lune) ; l'aperçu dans Studio recopie ce fichier tel quel
-- et donne en plus R.creerMaillage, car un script de Studio ne peut pas écrire MeshId (« lacking capability ») :
--   creerMaillage = function(id) return game:GetService("AssetService"):CreateMeshPartAsync(Content.fromUri(id)) end
--   charger = function(nom) return objet(R, nom, require(game.ServerStorage.Bibliotheque.objets)[nom]) end
-- InitialSize est la taille d'origine du maillage (MeshSize dans Studio) : Roblox affiche le maillage à l'échelle
-- Size / InitialSize. Lune doit l'écrire dans le fichier ; dans Studio, CreateMeshPartAsync la remplit.
-- Dans l'aperçu Studio (execute_luau), seule l'écriture de MeshId est refusée : CollisionFidelity, RenderFidelity,
-- DoubleSided et SurfaceAppearance (ColorMap, Color, AlphaMode) s'écrivent sans erreur (essayé sur l'Arbre).
-- CollisionFidelity : Lune 0.8.9 ne l'écrit pas dans le .rbxm (ni ne la relit), et une enveloppe (Hull) demande les
-- données de collision que seul Studio calcule : dans monde/*.rbxm, la collision est la boîte de la pièce (Box).
return function(R, nom: string, e)
	local function vecteur(t)
		return R.Vector3.new(t[1], t[2], t[3])
	end
	local piece
	if R.creerMaillage then
		piece = R.creerMaillage(e.MeshId)
	else
		piece = R.Instance.new("MeshPart")
		piece.MeshId = e.MeshId
		piece.InitialSize = vecteur(e.InitialSize)
	end
	piece.Name = nom
	piece.TextureID = e.TextureID or ""
	piece.Size = vecteur(e.Size)
	piece.Material = R.Enum.Material[e.Material]
	piece.Color = R.Color3.fromRGB(e.Color[1], e.Color[2], e.Color[3])
	piece.CollisionFidelity = R.Enum.CollisionFidelity[e.CollisionFidelity]
	piece.RenderFidelity = R.Enum.RenderFidelity[e.RenderFidelity]
	piece.DoubleSided = e.DoubleSided == true
	piece.Transparency = e.Transparency or 0
	piece.Anchored = true
	if e.SurfaceAppearance then
		local apparence = R.Instance.new("SurfaceAppearance")
		for propriete, valeur in e.SurfaceAppearance do
			if propriete == "Color" then
				apparence.Color = R.Color3.fromRGB(valeur[1], valeur[2], valeur[3])
			elseif propriete == "AlphaMode" then
				apparence.AlphaMode = R.Enum.AlphaMode[valeur]
			else
				apparence[propriete] = valeur -- ColorMap, NormalMap, RoughnessMap, MetalnessMap
			end
		end
		apparence.Parent = piece
	end
	return piece
end
