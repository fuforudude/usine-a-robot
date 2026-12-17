-- Les potions (spec 2026-12-17-armes-etages) : ServerStorage.Potions, un Tool par potion de Reglages.POTIONS, nommé par son id d'achat, avec
-- sa Part « Handle ». Gameplay le clone dans le Backpack quand le joueur prend une potion au distributeur.
-- Une fiole ronde de verre, son liquide lumineux (pièce « Liquide », dont Parcelles.luau reprend la couleur sur le
-- distributeur), un col et un bouchon de liège. Repère : Handle (la panse) à l'origine, col vers +Y ; le Grip met la main
-- sous la panse (au centre, la main la cachait), fiole debout. Pièces soudées au Handle comme les armes (Armes.luau, Weld et C0).
return function(R, Disposition, Reglages)
	local MATERIAU = R.Enum.Material
	local function rgb(r, v, b)
		return R.Color3.fromRGB(r, v, b)
	end
	local VERRE, LIEGE = rgb(220, 235, 245), rgb(170, 120, 75)

	-- Couleur du liquide selon l'effet : vitesse en bleu électrique, dégâts (force) en rouge.
	local COULEURS = { vitesse = rgb(60, 190, 255), degats = rgb(235, 60, 50) }

	local function piece(nom, taille, y, couleur, forme, materiau)
		local p = R.Instance.new("Part")
		p.Name = nom
		p.Shape = forme
		local cf = R.CFrame.new(0, y, 0)
		if forme == R.Enum.PartType.Cylinder then
			cf *= R.CFrame.Angles(0, 0, math.pi / 2) -- cylindre debout : son axe (X) le long de Y
		end
		p.Size = taille
		p.CFrame = cf
		p.Color = couleur
		p.Material = materiau
		p.Anchored = false
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.Massless = true
		p.TopSurface = R.Enum.SurfaceType.Smooth
		p.BottomSurface = R.Enum.SurfaceType.Smooth
		return p
	end

	local dossier = R.Instance.new("Folder")
	dossier.Name = Disposition.NOMS.potions
	local ids = {}
	for id in Reglages.POTIONS.potions do
		table.insert(ids, id)
	end
	table.sort(ids) -- ordre fixe : le .rbxm généré ne change pas d'un tirage à l'autre
	for _, id in ids do
		local effet = Reglages.POTIONS.potions[id].effet
		local couleur = assert(COULEURS[effet], `potion sans couleur : {id} ({effet})`)
		local outil = R.Instance.new("Tool")
		outil.Name = id
		outil.RequiresHandle = true
		outil.CanBeDropped = false
		outil.Grip = R.CFrame.new(0, -0.5, 0)
		local BOULE, CYLINDRE = R.Enum.PartType.Ball, R.Enum.PartType.Cylinder
		local handle = piece("Handle", R.Vector3.new(1, 1, 1), 0, VERRE, BOULE, MATERIAU.Glass)
		handle.Transparency = 0.45
		handle.Parent = outil
		for _, p in
			{
				piece("Liquide", R.Vector3.new(0.8, 0.8, 0.8), -0.04, couleur, BOULE, MATERIAU.Neon),
				piece("Col", R.Vector3.new(0.5, 0.32, 0.32), 0.62, VERRE, CYLINDRE, MATERIAU.Glass),
				piece("Bouchon", R.Vector3.new(0.3, 0.36, 0.36), 0.9, LIEGE, CYLINDRE, MATERIAU.Wood),
			}
		do
			if p.Name == "Col" then
				p.Transparency = 0.2 -- plus opaque que la panse : sinon le bouchon semble flotter
			end
			p.Parent = handle
			local soudure = R.Instance.new("Weld")
			soudure.Part0 = handle
			soudure.Part1 = p
			soudure.C0 = handle.CFrame:Inverse() * p.CFrame
			soudure.Parent = p
		end
		outil.Parent = dossier
	end
	return dossier
end
