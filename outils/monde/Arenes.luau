-- Les arènes de combat (spec 2026-12-15-combats, contrat World) : Workspace.Monde.Arenes, une arène par parcelle, posée
-- au-dessus du vide à Disposition.ARENES[n], hors de la carte. Décor seulement : le serveur n'y lit rien (il pose le
-- personnage sur la tribune, ARENE.tribune), le client y place les robots (ARENE.joueurs et ARENE.ennemis, au sol).
--
-- Repère d'une arène : origine au centre du dessus de son sol, axes du monde ; le joueur et ses robots côté -Z, les
-- ennemis côté +Z. Style cartoon industriel de la passe de détail, couleur de la parcelle en accent :
-- - sol de tôle et marquage du ring (cercle, disques bleus et rouges des emplacements J1..J3 et E1..E3), cordes et
--   poteaux du ring ;
-- - murs d'enceinte (personne ne tombe dans le vide), portes des deux camps, fanions ;
-- - tribune sous auvent, rambarde basse (le combat se voit par-dessus) ;
-- - écran bleu contre rouge au-dessus des ennemis, quatre mâts de projecteurs ;
-- - coque et réacteurs sous le sol : vue de loin, l'arène flotte.
-- Les emplacements des robots sont libres (boss compris, à l'échelle 2) : controler.luau le vérifie.
return function(R, Disposition)
	local NOMS, ARENE = Disposition.NOMS, Disposition.ARENE
	local MATERIAU, FORME = R.Enum.Material, R.Enum.PartType

	local function rgb(r, v, b)
		return R.Color3.fromRGB(r, v, b)
	end

	-- Palette de Parcelles.luau, accents des parcelles dans le même ordre.
	local SOMBRE, ACIER, BLANC = rgb(52, 58, 70), rgb(150, 160, 172), rgb(240, 242, 245)
	local ROUGE, ORANGE, JAUNE = rgb(226, 72, 66), rgb(245, 140, 50), rgb(250, 200, 60)
	local VERT, CYAN, BLEU = rgb(88, 190, 98), rgb(80, 210, 230), rgb(62, 128, 220)
	local VIOLET, OR, BOIS = rgb(145, 95, 215), rgb(255, 190, 40), rgb(176, 112, 64)
	local ACCENTS = { ROUGE, BLEU, VERT, ORANGE, VIOLET, CYAN }
	local TOLE = rgb(88, 96, 110)

	local racine = R.Instance.new("Folder")
	racine.Name = NOMS.arenes

	local function nouveau(classe, nom, parent)
		local instance = R.Instance.new(classe)
		instance.Name = nom
		instance.Parent = parent
		return instance
	end

	local t = ARENE.taille
	local demiX, demiZ = t.x / 2, t.z / 2
	local PAS = 0.06 -- écart des couches peintes au sol (controler.luau : couchesDistinctes)

	for numero, o in Disposition.ARENES do
		local accent = ACCENTS[(numero - 1) % #ACCENTS + 1]
		local arene = nouveau("Model", NOMS.prefixeArene .. numero, racine)
		arene.ModelStreamingMode = R.Enum.ModelStreamingMode.Atomic -- streaming : l'arène arrive entière
		local origine = R.CFrame.new(o.x, o.y, o.z)

		-- Une pièce dans le repère de l'arène. options : axe ("X", "Y", "Z" : cylindre, taille vue), boule, angles
		-- (degrés), cadre (CFrame en plus, après la position), materiau, transparence, traversable.
		local function poseur(dossier)
			local parent = nouveau("Folder", dossier, arene)
			return function(nom, taille, centre, couleur, options)
				local opt = options or {}
				local p = R.Instance.new("Part")
				p.Name = nom
				local a = opt.angles or { 0, 0, 0 }
				local cf = origine
					* R.CFrame.new(centre[1], centre[2], centre[3])
					* (opt.cadre or R.CFrame.new())
					* R.CFrame.Angles(math.rad(a[1]), math.rad(a[2]), math.rad(a[3]))
				local x, y, z = taille[1], taille[2], taille[3]
				if opt.axe then
					p.Shape = FORME.Cylinder
					if opt.axe == "Y" then
						x, y, cf = y, x, cf * R.CFrame.Angles(0, 0, math.pi / 2)
					elseif opt.axe == "Z" then
						x, z, cf = z, x, cf * R.CFrame.Angles(0, math.pi / 2, 0)
					end
				elseif opt.boule then
					p.Shape = FORME.Ball
				end
				p.Size = R.Vector3.new(x, y, z)
				p.CFrame = cf
				p.Anchored = true
				p.CanTouch = false
				p.CanCollide = not opt.traversable
				p.CanQuery = not opt.traversable
				p.CastShadow = not opt.traversable
				p.Material = opt.materiau or MATERIAU.Metal
				p.Color = couleur
				p.Transparency = opt.transparence or 0
				p.TopSurface = R.Enum.SurfaceType.Smooth
				p.BottomSurface = R.Enum.SurfaceType.Smooth
				p.Parent = parent
				return p
			end
		end

		-- Sol : tôle sur toute la taille du plan, dessus à y = 0 ; marquage en couches minces empilées.
		local sol = poseur("Sol")
		sol("Sol", { t.x, 2, t.z }, { 0, -1, 0 }, TOLE, { materiau = MATERIAU.DiamondPlate })
		local function couche(nom, rang, taille, centre, couleur, options)
			local o2 = options or {}
			o2.traversable = true
			o2.materiau = o2.materiau or MATERIAU.SmoothPlastic
			local haut = rang * PAS
			return sol(nom, { taille[1], haut, taille[2] }, { centre[1], haut / 2, centre[2] }, couleur, o2)
		end
		couche("Cercle", 1, { 36, 36 }, { 0, 0 }, BLANC, { axe = "Y" })
		couche("Cercle", 2, { 34, 34 }, { 0, 0 }, rgb(70, 78, 92), { axe = "Y" })
		-- Un disque par emplacement (J1..J3 bleus, E1..E3 rouges), à la taille du robot en combat ; celui du boss (E1) double.
		local zJoueurs = ARENE.joueurs[1].z
		for camp, liste in { { BLEU, ARENE.joueurs }, { ROUGE, ARENE.ennemis } } do
			for k, e in liste[2] do
				local d = 2.4 * ARENE.echelle * (if camp == 2 and k == 1 then 2 else 1) + 1.2
				couche("Emplacement", 3, { d, d }, { e.x, e.z }, liste[1], { axe = "Y" })
			end
		end

		-- Ring : quatre poteaux à coussin, deux cordes par côté, au-delà des emplacements des robots.
		local ring = poseur("Ring")
		local rx, rz = 24, 20
		for _, sx in { -1, 1 } do
			for _, sz in { -1, 1 } do
				ring("Poteau", { 1, 4.4, 1 }, { sx * rx, 2.2, sz * rz }, SOMBRE, { axe = "Y" })
				ring("Coussin", { 1.4, 2.4, 1.4 }, { sx * rx, 2.6, sz * rz }, if sz < 0 then BLEU else ROUGE)
			end
		end
		for _, y in { 1.6, 3.1 } do
			for _, s in { -1, 1 } do
				ring("Corde", { 0.25, 0.25, 2 * rz }, { s * rx, y, 0 }, BLANC, { axe = "Z", traversable = true })
				ring("Corde", { 2 * rx, 0.25, 0.25 }, { 0, y, s * rz }, BLANC, { axe = "X", traversable = true })
			end
		end

		-- Murs d'enceinte, du dessous du sol à 10 studs, bandeau de la couleur de la parcelle.
		local murs = poseur("Murs")
		for _, s in { -1, 1 } do
			murs("Mur", { 2, 12, t.z + 4 }, { s * (demiX + 1), 4, 0 }, SOMBRE)
			murs("Mur", { t.x, 12, 2 }, { 0, 4, s * (demiZ + 1) }, SOMBRE)
			murs("Bandeau", { 2.4, 1, t.z + 4.4 }, { s * (demiX + 1), 10.5, 0 }, accent)
			murs("Bandeau", { t.x, 1, 2.4 }, { 0, 10.5, s * (demiZ + 1) }, accent)
		end
		-- Portes des deux camps (rien n'en sort : les robots apparaissent à leur place), fanions sur les murs latéraux.
		murs("Porte", { 12, 7, 0.4 }, { 0, 3.5, demiZ - 0.2 }, ROUGE)
		murs("Linteau", { 13, 1, 0.6 }, { 0, 7.5, demiZ - 0.3 }, JAUNE)
		murs("Porte", { 0.4, 7, 10 }, { -demiX + 0.2, 3.5, zJoueurs }, BLEU)
		murs("Linteau", { 0.6, 1, 11 }, { -demiX + 0.3, 7.5, zJoueurs }, JAUNE)
		for i, z in { -24, -8, 8, 24 } do
			for _, s in { -1, 1 } do
				local couleur = if (i + (s + 1) / 2) % 2 == 0 then accent else BLANC
				murs("Fanion", { 0.2, 3, 2 }, { s * (demiX - 0.1), 8.4, z }, couleur, {
					materiau = MATERIAU.Fabric,
					traversable = true,
				})
			end
		end

		-- Tribune : le joueur s'y tient (ARENE.tribune.position = hauteur de son HumanoidRootPart, 3 studs au-dessus du
		-- plancher), tourné vers le ring ; une marche devant, bancs derrière lui, rambarde basse, auvent sur deux colonnes.
		local tr = ARENE.tribune
		local tribune = poseur("Tribune")
		local pont = tr.position.y - 3 -- dessus du plancher de la tribune
		local largeur, profondeur = tr.taille.x, tr.taille.z
		local avant = tr.position.z + profondeur / 2 -- bord côté ring
		local fond = tr.position.z - profondeur / 2
		local dalle = { materiau = MATERIAU.Concrete }
		tribune("Gradin", { largeur, pont, profondeur - 2 }, { 0, pont / 2, fond + (profondeur - 2) / 2 }, ACIER, dalle)
		tribune("Marche", { largeur, pont / 2, 2 }, { 0, pont / 4, avant - 1 }, ACIER, dalle)
		tribune("Liseret", { largeur, 0.4, 0.4 }, { 0, pont - 0.2, avant - 1.8 }, JAUNE, { materiau = MATERIAU.Neon })
		tribune("Banc", { largeur - 4, 1, 1.4 }, { 0, pont + 0.5, fond + 1 }, BOIS, { materiau = MATERIAU.WoodPlanks })
		tribune(
			"Dossier",
			{ largeur - 4, 1.2, 0.3 },
			{ 0, pont + 1.6, fond + 0.35 },
			BOIS,
			{ materiau = MATERIAU.WoodPlanks }
		)
		for k = 0, 4 do
			tribune("Poteau", { 0.3, 2.3, 0.3 }, { -largeur / 2 + largeur * k / 4, pont + 1.15, avant - 2.3 }, SOMBRE)
		end
		tribune("Rambarde", { largeur + 0.3, 0.3, 0.3 }, { 0, pont + 2.45, avant - 2.3 }, JAUNE)
		for _, s in { -1, 1 } do
			tribune("Colonne", { 1, 10, 1 }, { s * (largeur / 2 - 0.5), pont + 5, fond + 0.5 }, SOMBRE)
		end
		tribune("Auvent", { largeur + 4, 0.6, profondeur + 2 }, { 0, pont + 10.3, tr.position.z }, accent)
		tribune(
			"Rive",
			{ largeur + 4, 0.3, 0.3 },
			{ 0, pont + 9.85, avant + 0.85 },
			JAUNE,
			{ materiau = MATERIAU.Neon }
		)

		-- Écran au-dessus du mur des ennemis : bleu contre rouge, éclair d'or au milieu.
		local ecran = poseur("Ecran")
		local zMur = demiZ + 1
		for _, x in { -9, 9 } do
			ecran("Pied", { 1.2, 3, 1.2 }, { x, 12.5, zMur }, SOMBRE)
		end
		ecran("Cadre", { 26, 9, 1.2 }, { 0, 18.5, zMur }, SOMBRE)
		ecran("Image", { 12, 7.4, 0.2 }, { -6, 18.5, zMur - 0.65 }, BLEU, { materiau = MATERIAU.Neon })
		ecran("Image", { 12, 7.4, 0.2 }, { 6, 18.5, zMur - 0.65 }, ROUGE, { materiau = MATERIAU.Neon })
		ecran(
			"Eclair",
			{ 1, 6.5, 0.3 },
			{ 0, 18.5, zMur - 0.75 },
			OR,
			{ materiau = MATERIAU.Neon, angles = { 0, 0, 20 } }
		)

		-- Mâts de projecteurs aux quatre coins, tournés vers le centre du ring.
		local eclairage = poseur("Eclairage")
		for _, sx in { -1, 1 } do
			for _, sz in { -1, 1 } do
				local x, z = sx * (demiX + 1), sz * (demiZ + 1)
				eclairage("Mat", { 1.2, 16, 1.2 }, { x, 19, z }, SOMBRE, { axe = "Y" })
				local tete = { x, 27.5, z }
				local lacet = math.atan2(x, z) -- l'avant (-Z) regarde l'origine
				local plongee = -math.atan2(27.5, math.sqrt(x * x + z * z))
				local cadre = R.CFrame.Angles(0, lacet, 0) * R.CFrame.Angles(plongee, 0, 0)
				local projecteur = eclairage(
					"Projecteur",
					{ 3, 2, 1.4 },
					tete,
					BLANC,
					{ cadre = cadre, materiau = MATERIAU.Neon }
				)
				local lumiere = R.Instance.new("SpotLight")
				lumiere.Face = R.Enum.NormalId.Front
				lumiere.Angle = 70
				lumiere.Range = 60
				lumiere.Brightness = 2.5
				lumiere.Color = rgb(255, 244, 220)
				lumiere.Shadows = false
				lumiere.Parent = projecteur
			end
		end

		-- Coque sous le sol, quille de la couleur de la parcelle, réacteurs : l'arène flotte.
		local coque = poseur("Coque")
		coque("Coque", { t.x + 4, 6, t.z + 4 }, { 0, -5, 0 }, SOMBRE)
		coque("Quille", { t.x - 20, 6, t.z - 20 }, { 0, -11, 0 }, accent)
		for _, sx in { -1, 1 } do
			for _, sz in { -1, 1 } do
				coque("Reacteur", { 6, 2, 6 }, { sx * 14, -15, sz * 16 }, CYAN, { axe = "Y", materiau = MATERIAU.Neon })
			end
		end
	end

	return racine
end
