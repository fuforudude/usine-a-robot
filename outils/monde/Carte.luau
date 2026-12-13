-- Construction de la carte : le terrain, la place centrale, le point d'apparition et l'horizon, d'après Disposition.
--
-- Reçoit R (constructeurs Roblox) et Disposition : outils/monde/generer.luau la charge dans Lune ; pour un aperçu dans
-- Studio, passer require(ReplicatedStorage.Partage.Disposition).
--
-- Style cartoon coloré : pavés clairs, gazon, haies arrondies, métal peint. Rien n'entre dans une parcelle ni dans le
-- couloir de son entrée (controler.luau) ; les objets générés (arbres, rochers, caisses) sont posés par Decor.luau.
return function(R, Disposition)
	local NOMS, TERRAIN, PLACE = Disposition.NOMS, Disposition.TERRAIN, Disposition.PLACE
	local MATERIAU, FORME = R.Enum.Material, R.Enum.PartType

	math.randomseed(20261203)

	local function rgb(r, v, b)
		return R.Color3.fromRGB(r, v, b)
	end
	-- Teinte légèrement décalée (±amplitude sur chaque canal) : jamais deux copies identiques.
	local function varier(couleur, amplitude)
		local function canal(c)
			return math.clamp(c + (math.random() - 0.5) * 2 * amplitude, 0, 1)
		end
		return R.Color3.new(canal(couleur.R), canal(couleur.G), canal(couleur.B))
	end

	local HERBE, DALLAGE, ALLEE = rgb(110, 186, 84), rgb(232, 226, 210), rgb(250, 196, 92)
	local SOMBRE, BLANC, OR = rgb(52, 58, 70), rgb(240, 242, 245), rgb(255, 190, 40)
	local HAIE, BOIS, LAMPE = rgb(64, 146, 70), rgb(176, 112, 64), rgb(255, 196, 120)
	local FLEURS = { rgb(240, 90, 120), rgb(255, 210, 60), rgb(150, 110, 230), rgb(255, 140, 60) }

	local carte = R.Instance.new("Model")
	carte.Name = NOMS.carte

	local function dossier(nom)
		local d = R.Instance.new("Folder")
		d.Name = nom
		d.Parent = carte
		return d
	end

	-- options : classe, forme, angles (CFrame), materiau, traversable (décor qu'on ne heurte pas), sansOmbre.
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
		p.CastShadow = not (o.traversable or o.sansOmbre)
		p.Material = o.materiau or MATERIAU.Metal
		p.Color = couleur
		p.TopSurface = R.Enum.SurfaceType.Smooth
		p.BottomSurface = R.Enum.SurfaceType.Smooth
		p.Parent = parent
		return p
	end

	local DEBOUT = R.CFrame.Angles(0, 0, math.pi / 2) -- cylindre vertical (axe X vers le haut)
	local COUCHE_Z = R.CFrame.Angles(0, math.pi / 2, 0) -- cylindre couché le long de Z

	-- Sol : l'herbe entoure la place, dessus à y = 0 partout, sans recouvrement.
	local sol = dossier("Sol")
	local y, bordX, bordZ = -TERRAIN.y / 2, (TERRAIN.x - PLACE.x) / 2, (TERRAIN.z - PLACE.z) / 2
	piece(sol, "Place", { PLACE.x, TERRAIN.y, PLACE.z }, { 0, y, 0 }, DALLAGE, { materiau = MATERIAU.Pavement })
	for _, sens in { -1, 1 } do
		local gazon = { materiau = MATERIAU.Grass }
		piece(sol, "Herbe", { TERRAIN.x, TERRAIN.y, bordZ }, { 0, y, sens * (PLACE.z + bordZ) / 2 }, HERBE, gazon)
		piece(sol, "Herbe", { bordX, TERRAIN.y, PLACE.z }, { sens * (PLACE.x + bordX) / 2, y, 0 }, HERBE, gazon)
	end

	-- Haie plus haute qu'un saut (7 studs) : on ne tombe pas de la carte. Un boudin arrondi la coiffe.
	local haie = { materiau = MATERIAU.LeafyGrass }
	for _, sens in { -1, 1 } do
		local zH, xH = sens * (TERRAIN.z / 2 - 1), sens * (TERRAIN.x / 2 - 1)
		piece(sol, "Muret", { TERRAIN.x, 9, 2 }, { 0, 4.5, zH }, HAIE, haie)
		piece(sol, "Muret", { 2, 9, TERRAIN.z - 4 }, { xH, 4.5, 0 }, HAIE, haie)
		local boudin = { forme = FORME.Cylinder, materiau = MATERIAU.LeafyGrass }
		piece(sol, "Sommet", { TERRAIN.x, 2, 2 }, { 0, 9, zH }, varier(HAIE, 0.03), boudin)
		boudin.angles = COUCHE_Z
		piece(sol, "Sommet", { TERRAIN.z - 4, 2, 2 }, { xH, 9, 0 }, varier(HAIE, 0.03), boudin)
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

	-- Marquage au sol : une allée le long de la place, une vers chaque entrée, un rond sous chaque monument. Plaques pleines
	-- du sol à leur dessus, empilées par rang : le dessus de chaque rang est à PAS (au moins 0,05, controler.luau :
	-- couchesDistinctes) de celui du rang d'en dessous, jamais deux dessus à la même hauteur.
	local PAS = 0.06
	local place = dossier("Place")
	local couche = R.CFrame.Angles(0, 0, math.pi / 2) -- cylindre à plat
	local function rond(x, diametre, couleur, rang)
		local options = { forme = FORME.Cylinder, angles = couche, traversable = true, materiau = MATERIAU.Marble }
		local haut = rang * PAS
		piece(place, "Rond", { haut, diametre, diametre }, { x, haut / 2, 0 }, couleur, options)
	end
	local function allee(largeur, longueur, x, rang)
		local haut = rang * PAS
		local options = { traversable = true, materiau = MATERIAU.Brick }
		piece(place, "Allee", { largeur, haut, longueur }, { x, haut / 2, 0 }, ALLEE, options)
	end
	allee(colonnes[#colonnes] - colonnes[1] + 12, 8, 0, 1)
	for _, x in colonnes do
		allee(12, PLACE.z, x, 2)
		-- Bordures de l'allée d'entrée : deux bandes blanches qui guident vers la parcelle.
		for _, cote in { -1, 1 } do
			local haut = 2 * PAS
			local bordure = { 0.6, haut, PLACE.z }
			piece(place, "Bordure", bordure, { x + cote * 6.5, haut / 2, 0 }, BLANC, { traversable = true })
		end
	end
	rond(0, 30, BLANC, 3)
	rond(0, 22, rgb(120, 220, 235), 4)

	-- Monuments : un grand engrenage sur socle entre deux colonnes, visible de partout, entouré de bacs à fleurs.
	local mobilier = dossier("Mobilier")
	local function bacAFleurs(x, z)
		local bac = R.Vector3.new(3.2 + math.random() * 1.2, 1.2, 2.2)
		piece(
			mobilier,
			"Bac",
			{ bac.X, bac.Y, bac.Z },
			{ x, 0.6, z },
			varier(BOIS, 0.04),
			{ materiau = MATERIAU.WoodPlanks }
		)
		piece(mobilier, "Terre", { bac.X - 0.4, 0.2, bac.Z - 0.4 }, { x, 1.2, z }, rgb(96, 66, 44), {
			materiau = MATERIAU.Ground,
			traversable = true,
		})
		for i = 1, 3 do
			local d = 0.9 + math.random() * 0.5
			local fx = x + (i - 2) * bac.X * 0.28 + (math.random() - 0.5) * 0.3
			local fz = z + (math.random() - 0.5) * 0.8
			piece(mobilier, "Fleurs", { d, d, d }, { fx, 1.4 + d * 0.3, fz }, FLEURS[math.random(#FLEURS)], {
				forme = FORME.Ball,
				traversable = true,
				materiau = MATERIAU.SmoothPlastic,
			})
		end
	end
	local function banc(x, z, tourne)
		local angles = R.CFrame.Angles(0, if tourne then math.pi else 0, 0)
		local base = R.CFrame.new(x, 0, z) * angles
		local function poser(nom, taille, local3, couleur, materiau)
			local cf = base * R.CFrame.new(local3[1], local3[2], local3[3])
			local p = piece(mobilier, nom, taille, { 0, 0, 0 }, couleur, { materiau = materiau })
			p.CFrame = cf
		end
		poser("Assise", { 6, 0.4, 1.6 }, { 0, 1.5, 0 }, BOIS, MATERIAU.WoodPlanks)
		poser("Dossier", { 6, 1.2, 0.3 }, { 0, 2.6, 0.75 }, BOIS, MATERIAU.WoodPlanks)
		for _, cote in { -2.4, 2.4 } do
			poser("Pied", { 0.4, 1.3, 1.6 }, { cote, 0.65, 0 }, SOMBRE, MATERIAU.Metal)
		end
	end
	for _, x in milieux do
		rond(x, 24, BLANC, 3)
		piece(place, "Socle", { 10, 2, 6 }, { x, 1, 0 }, SOMBRE, { materiau = MATERIAU.Concrete })
		piece(place, "Marche", { 12, 0.6, 8 }, { x, 0.3, 0 }, rgb(200, 204, 210), { materiau = MATERIAU.Concrete })
		for i = 0, 2 do
			local angles = R.CFrame.Angles(0, 0, math.rad(60 * i))
			piece(place, "Dents", { 14, 3.2, 2 }, { x, 8.6, 0 }, OR, { angles = angles })
		end
		local debout = R.CFrame.Angles(0, math.pi / 2, 0)
		piece(place, "Disque", { 2.4, 11, 11 }, { x, 8.6, 0 }, OR, { forme = FORME.Cylinder, angles = debout })
		piece(place, "Moyeu", { 3, 4, 4 }, { x, 8.6, 0 }, SOMBRE, { forme = FORME.Cylinder, angles = debout })
		piece(place, "Axe", { 1.4, 6, 1.4 }, { x, 4.4, 0 }, SOMBRE, { forme = FORME.Cylinder, angles = DEBOUT })
		for _, sens in { -1, 1 } do
			bacAFleurs(x + sens * 9, sens * 4)
			bacAFleurs(x - sens * 9, sens * 4.5)
			banc(x + sens * 4, sens * 18, sens > 0)
		end
	end

	-- Bacs à fleurs le long de l'allée principale, entre les entrées et les monuments : la place n'est jamais nue.
	for _, x in { 24, 84, 132 } do
		for _, sensX in { -1, 1 } do
			for _, sensZ in { -1, 1 } do
				bacAFleurs(sensX * x + (math.random() - 0.5) * 3, sensZ * 8)
			end
		end
	end

	-- Deux lampadaires de part et d'autre de chaque entrée : socle, mât, crosse, globe et vraie lumière.
	local eclairage = dossier("Eclairage")
	for _, parcelle in Disposition.PARCELLES do
		local sensZ = math.sign(parcelle.position.z)
		local z = sensZ * (PLACE.z / 2 - 3)
		for _, cote in { -1, 1 } do
			local x = parcelle.position.x + cote * 12
			piece(
				eclairage,
				"Socle",
				{ 1, 1.8, 1.8 },
				{ x, 0.5, z },
				SOMBRE,
				{ forme = FORME.Cylinder, angles = DEBOUT }
			)
			piece(eclairage, "Mat", { 0.8, 12, 0.8 }, { x, 6, z }, SOMBRE)
			piece(eclairage, "Bague", { 0.5, 1.2, 1.2 }, { x, 8, z }, OR, { forme = FORME.Cylinder, angles = DEBOUT })
			piece(eclairage, "Chapeau", { 0.5, 2.8, 2.8 }, { x, 14.2, z }, SOMBRE, {
				forme = FORME.Cylinder,
				angles = DEBOUT,
				traversable = true,
			})
			local options = { forme = FORME.Ball, materiau = MATERIAU.Neon, traversable = true }
			-- Neon ambré sombre et translucide : un Neon presque blanc sature à l'écran (la place n'a aucun BloomEffect).
			local lampe = piece(eclairage, "Lampe", { 2, 2, 2 }, { x, 12.9, z }, rgb(214, 140, 62), options)
			lampe.Transparency = 0.25
			local lumiere = R.Instance.new("PointLight")
			lumiere.Color = LAMPE
			lumiere.Range = 18
			lumiere.Brightness = 1.2
			lumiere.Shadows = false
			lumiere.Parent = lampe
		end
	end

	-- Arbres dans les bandes d'herbe : deux essences (feuillu rond, sapin en étages), taille et teinte variées.
	local vegetation = dossier("Vegetation")
	local function arbre(x, z)
		local echelle = 0.85 + math.random() * 0.3
		x, z = x + (math.random() - 0.5) * 4, z + (math.random() - 0.5) * 6
		local h = (5 + math.random() * 2) * echelle
		piece(vegetation, "Tronc", { 1.6 * echelle, h, 1.6 * echelle }, { x, h / 2, z }, varier(BOIS, 0.05), {
			materiau = MATERIAU.Wood,
		})
		local vert = varier(rgb(82, 168, 72), 0.06)
		local feuillage = { forme = FORME.Ball, traversable = true, materiau = MATERIAU.LeafyGrass }
		if math.random() < 0.5 then
			local t = (6 + math.random() * 2) * echelle
			piece(vegetation, "Feuillage", { t, t, t }, { x, h + t * 0.3, z }, vert, feuillage)
			local t2 = t * 0.65
			local dx, dz = (math.random() - 0.5) * t * 0.6, (math.random() - 0.5) * t * 0.6
			piece(
				vegetation,
				"Feuillage",
				{ t2, t2, t2 },
				{ x + dx, h + t * 0.62, z + dz },
				varier(vert, 0.03),
				feuillage
			)
		else
			feuillage.forme = FORME.Cylinder
			feuillage.angles = DEBOUT
			for etage = 0, 2 do
				local d = (6.5 - etage * 1.8) * echelle
				local yE = h + etage * 2.2 * echelle
				piece(
					vegetation,
					"Feuillage",
					{ 2.4 * echelle, d, d },
					{ x, yE, z },
					varier(rgb(52, 140, 82), 0.04),
					feuillage
				)
			end
		end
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

	-- Horizon : le bord du monde est relevé. La caméra peut s'éloigner de 40 studs (jusqu'à 44 de haut) : tout rayon qui
	-- passe la haie doit retomber sur du relief, jamais sur le vide ni sous une colline. Hors du terrain, sans collision ni
	-- ombre (le calcul de rayons qui le justifie est dans la spec, ligne « Horizon vu d'en haut ») :
	-- - un talus continu (bloc) derrière la haie : aucune fente entre la haie et les bosses, quelle que soit leur forme ;
	-- - devant, des bosses basses, puis de grandes collines plus hautes que la caméra (crête > 44) qui se recouvrent, avec des
	--   usines à leur sommet.
	-- Les collines sont des SPHÈRES (taille identique sur les trois axes) : Roblox donne à une Ball de taille inégale une
	-- collision et un lancer de rayon en sphère de la plus petite dimension, donc ce qu'on calcule ne serait plus ce qu'on voit.
	local horizon = dossier("Horizon")
	local lointain = { traversable = true, sansOmbre = true }
	local demiX, demiZ = TERRAIN.x / 2, TERRAIN.z / 2
	local ENTRE_HAIE = 2 -- une colline mord de 2 studs, l'épaisseur de la haie, jamais sur l'herbe
	local COLLINES = {} -- pour poser les usines : { x, z, crete, axe, grande }

	-- Colline sphérique de rayon rayon, crête à la hauteur crete ; le centre est sous le sol (yc), le dessous ne se voit pas.
	-- axe : "z" (bords nord et sud) ou "x" ; cote : 1 ou -1 (le bord) ; s : position le long du bord ; grande : colline de la
	-- rangée haute, qui peut porter une usine. Le centre est reculé du bord du terrain pour que la colline touche la haie au
	-- niveau du sol.
	local function colline(axe, cote, s, rayon, crete, couleur, grande)
		local yc = crete - rayon
		local r0 = math.sqrt(rayon ^ 2 - yc ^ 2) -- rayon de la colline au niveau du sol
		local q = r0 - ENTRE_HAIE
		local options = table.clone(lointain)
		options.forme, options.materiau = FORME.Ball, MATERIAU.Grass
		local x, z = s, cote * (demiZ + q)
		if axe == "x" then
			x, z = cote * (demiX + q), s
		end
		piece(horizon, "Colline", { 2 * rayon, 2 * rayon, 2 * rayon }, { x, yc, z }, couleur, options)
		table.insert(COLLINES, { x = x, z = z, crete = crete, axe = axe, grande = grande })
	end
	local VERT_PROCHE, VERT_LOIN = rgb(104, 180, 88), rgb(86, 160, 98)
	local function rangee(rayon, crete, pas, depassement, couleur, jitter, grande)
		for _, axe in { "z", "x" } do
			local demi = if axe == "z" then demiX else demiZ
			for _, cote in { -1, 1 } do
				local s = -demi - depassement
				while s <= demi + depassement do
					local k = 1 + (math.random() - 0.5) * jitter
					colline(
						axe,
						cote,
						s,
						rayon * k,
						crete * (1 + (math.random() - 0.5) * jitter),
						varier(couleur, 0.04),
						grande
					)
					s += pas * (1 + (math.random() - 0.5) * 0.3)
				end
			end
		end
	end
	-- Talus : 6 studs de large, dessus à 3 studs, collé à la haie ; il déborde de 6 studs aux coins pour fermer l'angle.
	local TALUS = 6
	for _, cote in { -1, 1 } do
		local options = table.clone(lointain)
		options.materiau = MATERIAU.Grass
		piece(
			horizon,
			"Talus",
			{ TERRAIN.x + 2 * TALUS, TALUS, TALUS },
			{ 0, 0, cote * (demiZ + TALUS / 2) },
			varier(rgb(104, 180, 88), 0.03),
			options
		)
		piece(
			horizon,
			"Talus",
			{ TALUS, TALUS, TERRAIN.z },
			{ cote * (demiX + TALUS / 2), 0, 0 },
			varier(rgb(104, 180, 88), 0.03),
			options
		)
	end
	rangee(20, 14, 13, 14, VERT_PROCHE, 0.25, false)
	rangee(70, 46, 56, 90, VERT_LOIN, 0.2, true)

	local PASTELS =
		{ rgb(236, 120, 110), rgb(110, 160, 230), rgb(250, 200, 90), rgb(160, 130, 220), rgb(110, 200, 200) }
	local function usine(x, y, z, face)
		local l, h, p = 20 + math.random() * 14, 14 + math.random() * 10, 14 + math.random() * 6
		local angles = R.CFrame.Angles(0, if face then math.pi / 2 else 0, 0)
		local function pose(nom, taille, centre, couleur, options)
			local pc = piece(horizon, nom, taille, { 0, 0, 0 }, couleur, options)
			pc.CFrame = R.CFrame.new(x, y, z)
				* angles
				* R.CFrame.new(centre[1], centre[2], centre[3])
				* (options.angles or R.CFrame.new(0, 0, 0))
			return pc
		end
		pose("Usine", { l, h + 3, p }, { 0, (h - 3) / 2, 0 }, varier(PASTELS[math.random(#PASTELS)], 0.03), lointain)
		local toit = table.clone(lointain)
		toit.classe = "WedgePart"
		pose("Toit", { l, 5, p }, { 0, h + 2.5, 0 }, varier(rgb(80, 86, 100), 0.03), toit)
		local tuyau = table.clone(lointain)
		tuyau.forme, tuyau.angles = FORME.Cylinder, DEBOUT
		local hc = h + 12 + math.random() * 10
		pose("Cheminee", { hc, 4, 4 }, { l * 0.3, hc / 2 - 3, 0 }, BLANC, tuyau)
		pose("Bande", { 2, 4.4, 4.4 }, { l * 0.3, hc - 6, 0 }, rgb(226, 72, 66), tuyau)
	end
	-- Quelques usines au sommet des grandes collines : visibles de loin, jamais en l'air (pied enfoncé de 3 studs).
	for _, c in COLLINES do
		if c.grande and math.random() < 0.28 then
			usine(c.x, c.crete - 2, c.z, c.axe == "x")
		end
	end

	local apparition = piece(carte, NOMS.apparition, { 10, 0.4, 10 }, { 0, 0.2, 0 }, rgb(80, 210, 230), {
		classe = "SpawnLocation",
		materiau = MATERIAU.DiamondPlate,
	})
	apparition.Neutral = true
	apparition.Duration = 0

	return carte
end
