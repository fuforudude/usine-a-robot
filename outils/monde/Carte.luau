-- Construction de la carte : le terrain, la place centrale et le point d'apparition, d'après Disposition.
--
-- Reçoit R (constructeurs Roblox) et Disposition : outils/monde/generer.luau la charge dans Lune ; pour un aperçu dans
-- Studio, passer require(ReplicatedStorage.Partage.Disposition).
return function(R, Disposition)
	local NOMS, TERRAIN, PLACE = Disposition.NOMS, Disposition.TERRAIN, Disposition.PLACE
	local MATERIAU, FORME = R.Enum.Material, R.Enum.PartType

	local function rgb(r, v, b)
		return R.Color3.fromRGB(r, v, b)
	end

	local HERBE, DALLAGE, ALLEE = rgb(104, 178, 84), rgb(226, 220, 205), rgb(250, 200, 90)
	local SOMBRE, BLANC, OR = rgb(52, 58, 70), rgb(240, 242, 245), rgb(255, 190, 40)

	local carte = R.Instance.new("Model")
	carte.Name = NOMS.carte

	local function dossier(nom)
		local d = R.Instance.new("Folder")
		d.Name = nom
		d.Parent = carte
		return d
	end

	-- options : classe, forme, angles (CFrame), materiau, traversable (décor qu'on ne heurte pas).
	local function piece(parent, nom, taille, centre, couleur, options)
		local o = options or {}
		local p = R.Instance.new(o.classe or "Part")
		p.Name = nom
		if o.forme then
			p.Shape = o.forme
		end
		p.Size = R.Vector3.new(taille[1], taille[2], taille[3])
		p.CFrame = R.CFrame.new(centre[1], centre[2], centre[3]) * (o.angles or R.CFrame.new(0, 0, 0))
		p.Anchored = true
		p.CanTouch = false
		p.CanCollide = not o.traversable
		p.CanQuery = not o.traversable
		p.CastShadow = not o.traversable
		p.Material = o.materiau or MATERIAU.SmoothPlastic
		p.Color = couleur
		p.TopSurface = R.Enum.SurfaceType.Smooth
		p.BottomSurface = R.Enum.SurfaceType.Smooth
		p.Parent = parent
		return p
	end

	-- Sol : l'herbe entoure la place, dessus à y = 0 partout, sans recouvrement.
	local sol = dossier("Sol")
	local y, bordX, bordZ = -TERRAIN.y / 2, (TERRAIN.x - PLACE.x) / 2, (TERRAIN.z - PLACE.z) / 2
	piece(sol, "Place", { PLACE.x, TERRAIN.y, PLACE.z }, { 0, y, 0 }, DALLAGE)
	for _, sens in { -1, 1 } do
		piece(sol, "Herbe", { TERRAIN.x, TERRAIN.y, bordZ }, { 0, y, sens * (PLACE.z + bordZ) / 2 }, HERBE)
		piece(sol, "Herbe", { bordX, TERRAIN.y, PLACE.z }, { sens * (PLACE.x + bordX) / 2, y, 0 }, HERBE)
	end

	-- Muret plus haut qu'un saut (7 studs) : on ne tombe pas de la carte.
	for _, sens in { -1, 1 } do
		piece(sol, "Muret", { TERRAIN.x, 10, 2 }, { 0, 5, sens * (TERRAIN.z / 2 - 1) }, rgb(70, 140, 66))
		piece(sol, "Muret", { 2, 10, TERRAIN.z - 4 }, { sens * (TERRAIN.x / 2 - 1), 5, 0 }, rgb(70, 140, 66))
	end

	-- Colonnes de parcelles (x distincts) et milieux entre deux voisines, lus dans le plan.
	local colonnes = {}
	for _, parcelle in Disposition.PARCELLES do
		if not table.find(colonnes, parcelle.position.x) then
			table.insert(colonnes, parcelle.position.x)
		end
	end
	table.sort(colonnes)
	local milieux = {}
	for i = 1, #colonnes - 1 do
		table.insert(milieux, (colonnes[i] + colonnes[i + 1]) / 2)
	end

	-- Marquage au sol : une allée le long de la place, une vers chaque entrée, un rond sous chaque monument.
	local place = dossier("Place")
	local couche = R.CFrame.Angles(0, 0, math.pi / 2) -- cylindre à plat
	local function rond(x, diametre, couleur)
		local options = { forme = FORME.Cylinder, angles = couche, traversable = true }
		piece(place, "Rond", { 0.3, diametre, diametre }, { x, 0, 0 }, couleur, options)
	end
	local function allee(taille, centre)
		piece(place, "Allee", taille, centre, ALLEE, { traversable = true })
	end
	allee({ colonnes[#colonnes] - colonnes[1] + 12, 0.1, 8 }, { 0, 0, 0 })
	for _, x in colonnes do
		allee({ 12, 0.2, PLACE.z }, { x, 0, 0 })
	end
	rond(0, 30, BLANC)

	-- Monuments : un grand engrenage sur socle entre deux colonnes, visible de partout.
	for _, x in milieux do
		rond(x, 24, BLANC)
		piece(place, "Socle", { 10, 2, 6 }, { x, 1, 0 }, SOMBRE)
		for i = 0, 2 do
			local angles = R.CFrame.Angles(0, 0, math.rad(60 * i))
			piece(place, "Dents", { 14, 3.2, 2 }, { x, 8.6, 0 }, OR, { angles = angles })
		end
		local debout = R.CFrame.Angles(0, math.pi / 2, 0)
		piece(place, "Disque", { 2.4, 11, 11 }, { x, 8.6, 0 }, OR, { forme = FORME.Cylinder, angles = debout })
		piece(place, "Moyeu", { 3, 4, 4 }, { x, 8.6, 0 }, SOMBRE, { forme = FORME.Cylinder, angles = debout })
	end

	-- Deux lampadaires de part et d'autre de chaque entrée.
	local eclairage = dossier("Eclairage")
	for _, parcelle in Disposition.PARCELLES do
		local z = math.sign(parcelle.position.z) * (PLACE.z / 2 - 3)
		for _, cote in { -1, 1 } do
			local x = parcelle.position.x + cote * 12
			piece(eclairage, "Mat", { 0.8, 12, 0.8 }, { x, 6, z }, SOMBRE)
			local options = { forme = FORME.Ball, materiau = MATERIAU.Neon, traversable = true }
			-- Neon ambré sombre et translucide : un Neon presque blanc sature à l'écran (la place n'a aucun BloomEffect).
			local lampe = piece(eclairage, "Lampe", { 2, 2, 2 }, { x, 12.9, z }, rgb(214, 140, 62), options)
			lampe.Transparency = 0.25
		end
	end

	-- Arbres dans les bandes d'herbe : entre les parcelles et le long des deux petits côtés.
	math.randomseed(20261125)
	local vegetation = dossier("Vegetation")
	local function arbre(x, z)
		local h = 5 + math.random() * 3
		local t = 6 + math.random() * 3
		local feuillage = { forme = FORME.Ball, traversable = true }
		x, z = x + (math.random() - 0.5) * 4, z + (math.random() - 0.5) * 6
		piece(vegetation, "Tronc", { 1.6, h, 1.6 }, { x, h / 2, z }, rgb(128, 88, 56))
		piece(vegetation, "Feuillage", { t, t, t }, { x, h + t * 0.3, z }, rgb(70, 150, 70), feuillage)
	end
	local bandes = table.clone(milieux)
	table.insert(bandes, -(TERRAIN.x / 2 - 8))
	table.insert(bandes, TERRAIN.x / 2 - 8)
	for _, x in bandes do
		for _, part in { 0.15, 0.4, 0.65, 0.9 } do
			for _, sens in { -1, 1 } do
				arbre(x, sens * (PLACE.z / 2 + Disposition.TAILLE_PARCELLE.z * part))
			end
		end
	end

	local apparition = piece(carte, NOMS.apparition, { 10, 0.4, 10 }, { 0, 0.2, 0 }, rgb(80, 210, 230), {
		classe = "SpawnLocation",
	})
	apparition.Neutral = true
	apparition.Duration = 0

	return carte
end
