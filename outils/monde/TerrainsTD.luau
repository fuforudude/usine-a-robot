-- Les trois terrains du tower defense (spec 2026-12-22-tower-defense, contrat World en tête de Disposition) :
-- ServerStorage.TerrainsTD, un Model par carte (decharge, ville, noyau), cloné par Gameplay à chaque partie.
--
-- Repère d'un terrain : origine au centre du dessus du sol, axes du monde. La zone de jeu (TOWER_DEFENSE.zone) reste nue :
-- le chemin et des taches plates, jamais plus haut que 0,2. Tout le décor est autour, dans l'emprise :
-- - decharge : cimetière de robots rouillés sous un ciel de poussière ocre (colosse assis, presse, grue, fumées) ;
-- - ville : ruines la nuit (immeubles éventrés, lampadaires, enseignes mourantes, voitures, bouche de métro) ;
-- - noyau : une plaque de basalte au-dessus de la lave, cristaux, câbles et le cœur corrompu qui bat.
-- L'éclairage global est commun aux joueurs restés à l'usine : le ciel de chaque terrain est une enveloppe de panneaux
-- Neon sombres (couleur propre, sans éclairage), fermée en haut pour la ville et le noyau (le soleil n'y entre pas), et la
-- lumière vient de PointLight du terrain. Aucun script : ce qui bouge (fumée, braises, battement) est en ParticleEmitter.
--
-- COLLISIONS : seuls le sol, la base, l'enceinte (invisible, au ras de la zone) et l'enveloppe sont solides ; l'enveloppe
-- arrête la caméra avant le vide. Le reste se traverse : la caméra passe devant le décor sans sursauter.
return function(R, Disposition, Reglages)
	local NOMS, TD = Disposition.NOMS, Disposition.TOWER_DEFENSE
	local MATERIAU, FORME = R.Enum.Material, R.Enum.PartType
	local ZX, ZZ = TD.zone.x / 2, TD.zone.z / 2 -- demi-zone de jeu
	local EX, EZ = TD.emprise.x / 2, TD.emprise.z / 2 -- demi-emprise
	local BAS, HAUT = -20, 70 -- l'emprise en hauteur
	local PAS = 0.05 -- écart des couches peintes au sol (controler.luau : couchesDistinctes)

	local function rgb(r, v, b)
		return R.Color3.fromRGB(r, v, b)
	end
	local function hasard(a, b)
		return a + math.random() * (b - a)
	end
	local function choix(liste)
		return liste[math.random(#liste)]
	end
	local function melange(a, b, part)
		return R.Color3.new(a.R + (b.R - a.R) * part, a.G + (b.G - a.G) * part, a.B + (b.B - a.B) * part)
	end
	-- Plus clair ou plus sombre, même teinte : jamais deux copies identiques.
	local function varier(couleur, amplitude)
		local k = 1 + (math.random() - 0.5) * 2 * (amplitude or 0.12)
		return R.Color3.new(math.min(1, couleur.R * k), math.min(1, couleur.G * k), math.min(1, couleur.B * k))
	end
	local function angles(a)
		return R.CFrame.Angles(math.rad(a[1]), math.rad(a[2]), math.rad(a[3]))
	end

	local racine = R.Instance.new("Folder")
	racine.Name = NOMS.terrainsTD
	-- Robots neufs de l'usine, dont on fait des carcasses (RobotsCorrompus.luau part aussi d'eux).
	local robots = R.construction("Robots")(R, Disposition, Reglages)

	local SOMBRE, ACIER, BLANC, CYAN = rgb(44, 48, 58), rgb(150, 160, 172), rgb(232, 236, 242), rgb(70, 215, 240)
	local ROUGE = rgb(255, 58, 40)

	-- Les outils d'un terrain : dossiers, pièces et éléments communs aux trois cartes.
	local function terrain(id, graine)
		math.randomseed(graine)
		local plan = TD.cartes[id]
		local modele = R.Instance.new("Model")
		modele.Name = id
		modele.WorldPivotData = R.CFrame.new(0, 0, 0) -- le pivot de PivotTo : l'origine du plan, pas le centre de la boîte
		modele.ModelStreamingMode = R.Enum.ModelStreamingMode.PersistentPerPlayer
		modele.Parent = racine
		local T = { plan = plan, modele = modele }
		local dossier = modele

		function T.dossier(nom, classe)
			dossier = R.Instance.new(classe or "Folder")
			dossier.Name = nom
			dossier.Parent = modele
			return dossier
		end

		-- o : a (degrés), rep (CFrame d'où part le centre), mat, tr, axe ("X", "Y", "Z" : cylindre, taille vue), boule,
		-- biseau (WedgePart : monte vers +Z), cf (CFrame entier), solide, ombre (false : aucune), reflet.
		function T.piece(nom, taille, centre, couleur, o)
			o = o or {}
			local p = R.Instance.new(if o.biseau then "WedgePart" else "Part")
			p.Name = nom
			local x, y, z = taille[1], taille[2], taille[3]
			local cf = o.cf or R.CFrame.new(centre[1], centre[2], centre[3])
			if o.rep then
				cf = o.rep * cf
			end
			if o.a then
				cf *= angles(o.a)
			end
			if o.axe then
				p.Shape = FORME.Cylinder
				if o.axe == "Y" then
					x, y, cf = y, x, cf * R.CFrame.Angles(0, 0, math.pi / 2)
				elseif o.axe == "Z" then
					x, z, cf = z, x, cf * R.CFrame.Angles(0, math.pi / 2, 0)
				end
			elseif o.boule then
				p.Shape = FORME.Ball
			end
			p.Size = R.Vector3.new(x, y, z)
			p.CFrame = cf
			p.Anchored = true
			p.CanTouch = false
			p.CanCollide = o.solide == true
			p.CanQuery = o.solide == true
			p.CastShadow = o.ombre or o.ombre == nil and o.mat ~= "Neon"
			p.Material = MATERIAU[o.mat or "Metal"]
			p.Color = couleur
			p.Transparency = o.tr or 0
			p.Reflectance = o.reflet or 0
			p.TopSurface = R.Enum.SurfaceType.Smooth
			p.BottomSurface = R.Enum.SurfaceType.Smooth
			p.Parent = dossier
			return p
		end
		local piece = T.piece

		function T.lumiere(parent, couleur, portee, force)
			local l = R.Instance.new("PointLight")
			l.Color, l.Range, l.Brightness, l.Shadows = couleur, portee, force, false
			l.Parent = parent
			return l
		end
		-- Lumière sans source visible, au-dessus de la zone (lueur du ciel, de la lave) : une attache du sol.
		function T.lueur(x, y, z, couleur, portee, force)
			local a = R.Instance.new("Attachment")
			a.Name = "Lueur"
			a.CFrame = T.dalle.CFrame:Inverse() * R.CFrame.new(x, y, z)
			a.Parent = T.dalle
			T.lumiere(a, couleur, portee, force)
		end
		-- Particules, peu nombreuses (mobile). reglages : propriétés du ParticleEmitter.
		function T.particules(parent, nom, reglages)
			local e = R.Instance.new("ParticleEmitter")
			e.Name = nom
			for cle, valeur in reglages do
				e[cle] = valeur
			end
			e.Parent = parent
		end
		function T.fumee(parent, couleur, taille, rythme)
			T.particules(parent, "Fumee", {
				Texture = "rbxasset://textures/particles/smoke_main.dds",
				Color = R.ColorSequence.new(couleur, melange(couleur, BLANC, 0.25)),
				Size = R.NumberSequence.new(taille * 0.3, taille),
				Transparency = R.NumberSequence.new(0.45, 1),
				Lifetime = R.NumberRange.new(4, 6),
				Rate = rythme,
				Speed = R.NumberRange.new(3, 4.5),
				SpreadAngle = R.Vector2.new(12, 12),
				RotSpeed = R.NumberRange.new(-20, 20),
				Acceleration = R.Vector3.new(0.6, 0.4, 0),
				LightInfluence = 0.6,
			})
		end

		-- Enveloppe : le ciel du terrain, en bandes du bas vers le haut ({ y du haut de la bande, couleur }), et un plafond.
		-- nuit : le plafond et les murs arrêtent le soleil.
		function T.enveloppe(bandes, plafond, nuit)
			T.dossier("Ciel")
			local y = BAS
			for _, bande in bandes do
				local h = bande[1] - y
				for _, s in { -1, 1 } do
					local o = { mat = "Neon", solide = true, ombre = nuit }
					piece("Ciel", { 1, h, 2 * EZ }, { s * (EX - 0.5), y + h / 2, 0 }, bande[2], o)
					piece("Ciel", { 2 * EX - 2, h, 1 }, { 0, y + h / 2, s * (EZ - 0.5) }, bande[2], o)
				end
				y = bande[1]
			end
			local p = piece(
				"Plafond",
				{ 2 * EX, 1, 2 * EZ },
				{ 0, HAUT - 0.5, 0 },
				plafond,
				{ mat = "Neon", solide = true }
			)
			p.CastShadow = nuit
		end

		-- Sol de la zone, et le chemin en deux couches (bord puis chaussée) : un pan par tronçon, les angles au tronçon
		-- suivant, sans recouvrement. s : sol, matSol, bord, matBord, chemin, matChemin, fleche, matFleche.
		function T.sol(s)
			T.dossier("Sol", "Model")
			T.dalle = piece(
				"Dalle",
				{ TD.zone.x, 4, TD.zone.z },
				{ 0, -2, 0 },
				s.sol,
				{ mat = s.matSol, solide = true }
			)
			local points, demi = plan.chemin, TD.largeurChemin / 2
			for i = 1, #points - 1 do
				local a, b = points[i], points[i + 1]
				local dx, dz = math.sign(b.x - a.x), math.sign(b.z - a.z)
				for couche, retrait in { 0, 0.7 } do
					local large = demi - retrait
					local debut = if i > 1 then demi - retrait else 0
					local fin = if i < #points - 1 then demi - retrait else 0
					local ax, az = a.x - dx * debut, a.z - dz * debut
					local bx, bz = b.x - dx * fin, b.z - dz * fin
					if couche == 2 and i < #points - 1 then -- la chaussée rejoint celle du tronçon suivant
						bx, bz = b.x - dx * large, b.z - dz * large
					end
					local haut = PAS * (couche + 1)
					piece(
						if couche == 1 then "Bord" else "Chemin",
						{
							math.abs(bx - ax) + math.abs(dz) * 2 * large,
							haut,
							math.abs(bz - az) + math.abs(dx) * 2 * large,
						},
						{ (ax + bx) / 2, haut / 2, (az + bz) / 2 },
						if couche == 1 then s.bord else s.chemin,
						{ mat = if couche == 1 then s.matBord else s.matChemin, ombre = false }
					)
				end
			end
			-- Chevrons dans le sens de la marche, à pas régulier, jamais dans un angle.
			local longueur = Disposition.longueurLigne(points)
			local d = 6
			while d < longueur - 4 do
				local p, i = Disposition.pointLigne(points, d)
				local a, b = points[i], points[i + 1]
				local bout =
					math.min(math.abs(p.x - a.x) + math.abs(p.z - a.z), math.abs(p.x - b.x) + math.abs(p.z - b.z))
				if bout > 5 or i == 1 and p.x < 0 then
					local rep = R.CFrame.new(p.x, 2 * PAS, p.z)
						* R.CFrame.Angles(0, math.atan2(-(b.x - a.x), -(b.z - a.z)), 0) -- avant (-Z) vers la base
					for _, cote in { -1, 1 } do
						piece("Fleche", { 0.6, 4 * PAS, 2.6 }, { cote * 0.72, 0, 0 }, s.fleche, {
							rep = rep,
							a = { 0, cote * 45, 0 },
							mat = s.matFleche,
							ombre = false,
						})
					end
				end
				d += 13
			end
			-- Le reste du sol, autour de la zone (sauf au-dessus de la lave).
			if s.autour then
				local bx, bz = EX - ZX, EZ - ZZ
				for _, c in { -1, 1 } do
					local o = { mat = s.matAutour, solide = true }
					piece("Autour", { 2 * EX, 4, bz }, { 0, -2, c * (ZZ + bz / 2) }, s.autour, o)
					piece("Autour", { bx, 4, 2 * ZZ }, { c * (ZX + bx / 2), -2, 0 }, s.autour, o)
				end
			end
		end

		-- Taches plates et irrégulières dans la zone, hors du chemin et de la base, sans se toucher : le sol n'est pas nu et
		-- rien n'y dessine une case (tailles, angles et places au hasard). faire(x, z, rayon) pose la tache.
		function T.taches(nombre, rayonMin, rayonMax, faire)
			local posees, essais = {}, 0
			while #posees < nombre and essais < 4000 do
				essais += 1
				local r = hasard(rayonMin, rayonMax)
				local x, z = hasard(-ZX + r, ZX - r), hasard(-ZZ + r, ZZ - r)
				local libre = true
				for i = 1, #plan.chemin - 1 do
					local a, b = plan.chemin[i], plan.chemin[i + 1]
					local px = math.clamp(x, math.min(a.x, b.x), math.max(a.x, b.x))
					local pz = math.clamp(z, math.min(a.z, b.z), math.max(a.z, b.z))
					libre = libre and math.max(math.abs(x - px), math.abs(z - pz)) > r + TD.largeurChemin / 2 + 0.3
				end
				local b = plan.base
				libre = libre
					and (
						math.abs(x - b.position.x) > r + b.taille.x / 2
						or math.abs(z - b.position.z) > r + b.taille.z / 2
					)
				for _, t in posees do
					libre = libre and math.max(math.abs(x - t[1]), math.abs(z - t[2])) > r + t[3] + 0.3
				end
				if libre then
					table.insert(posees, { x, z, r })
					faire(x, z, r)
				end
			end
		end

		-- Murs invisibles au ras de la zone, plus hauts que tout saut : le décor bas reste visible par-dessus.
		function T.enceinte()
			T.dossier("Enceinte")
			for _, s in { -1, 1 } do
				for _, m in
					{
						{ { 2, 24, 2 * ZZ + 4 }, { s * (ZX + 1), 12, 0 } },
						{ { 2 * ZX, 24, 2 }, { 0, 12, s * (ZZ + 1) } },
					}
				do
					piece("Enceinte", m[1], m[2], BLANC, { solide = true, tr = 1, ombre = false })
				end
			end
		end

		-- La base à défendre : la même centrale bleue et propre sur les trois cartes, on la reconnaît d'un coup d'œil. Repère :
		-- avant (-Z) vers le chemin, 16 de large, 12 de profondeur, 14 de haut.
		function T.base(accent)
			local base = T.dossier(NOMS.baseTD, "Model")
			local p = plan.base.position
			local rep = R.CFrame.new(p.x, p.y, p.z) * R.CFrame.Angles(0, math.rad(plan.base.lacet), 0)
			local function b(nom, taille, centre, couleur, o)
				o = o or {}
				o.rep = rep
				o.solide = o.solide ~= false
				return piece(nom, taille, centre, couleur, o)
			end
			b("Socle", { 16, 1, 12 }, { 0, 0.5, 0 }, SOMBRE, { mat = "DiamondPlate" })
			b("Estrade", { 14, 0.8, 10 }, { 0, 1.4, 0.4 }, ACIER)
			b("Lisere", { 14.2, 0.25, 10.2 }, { 0, 1.55, 0.4 }, CYAN, { mat = "Neon", solide = false })
			local coeur = b("Coeur", { 4.4, 7, 4.4 }, { 0, 5.3, 0.4 }, CYAN, { axe = "Y", mat = "Neon" })
			base.PrimaryPart = coeur
			T.lumiere(coeur, CYAN, 26, 2)
			b("Bague", { 5.4, 0.8, 5.4 }, { 0, 2.2, 0.4 }, SOMBRE, { axe = "Y" })
			b("Bague", { 5, 0.5, 5 }, { 0, 5.4, 0.4 }, BLANC, { axe = "Y" })
			b("Bague", { 6, 1, 6 }, { 0, 9.2, 0.4 }, SOMBRE, { axe = "Y" })
			b("Toit", { 7, 0.7, 7 }, { 0, 10, 0.4 }, accent, { axe = "Y" })
			b("Dome", { 3.6, 3.6, 3.6 }, { 0, 10.4, 0.4 }, BLANC, { boule = true })
			b("Antenne", { 0.3, 2.4, 0.3 }, { 0, 12.6, 0.4 }, SOMBRE, { axe = "Y", solide = false })
			b("Signal", { 0.8, 0.8, 0.8 }, { 0, 13.6, 0.4 }, CYAN, { boule = true, mat = "Neon", solide = false })
			for _, s in { -1, 1 } do
				b("Tour", { 3, 8, 3.4 }, { s * 5.4, 5.8, 1.6 }, BLANC)
				b("Bandeau", { 3.2, 1, 3.6 }, { s * 5.4, 8.2, 1.6 }, accent)
				b("Pente", { 3, 1.6, 3.4 }, { s * 5.4, 10.6, 1.6 }, SOMBRE, { biseau = true })
				b("Voyant", { 1.6, 0.5, 0.2 }, { s * 5.4, 6.4, -0.15 }, CYAN, { mat = "Neon", solide = false })
				b("Tuyau", { 3, 0.9, 0.9 }, { s * 3.2, 4, 1.8 }, ACIER, { axe = "X", solide = false })
				-- Boucliers inclinés de part et d'autre de l'arrivée du chemin.
				b("Bouclier", { 4, 3.4, 0.7 }, { s * 5.6, 2.5, -4.6 }, accent, { a = { -14, s * -14, 0 } })
				b("Pied", { 0.7, 1.6, 1.8 }, { s * 5.6, 1.8, -3.4 }, SOMBRE)
			end
		end

		-- Une carcasse : les pièces d'un robot de l'usine, agrandies, rouillées, yeux éteints (ou de cette couleur).
		function T.carcasse(robot, echelle, cf, rouille, part, yeux)
			for _, p in robots:FindFirstChild(robot):GetChildren() do
				if not p:IsA("BasePart") then
					continue
				end
				local c = p:Clone()
				c:ClearAllChildren() -- attaches des animations
				local oeil = p.Name == "Oeil" or p.Name == "Phare" or p.Name == "Cerveau"
				c.Name = "Carcasse"
				c.Size = p.Size * echelle
				c.CFrame = cf * (p.CFrame - p.CFrame.Position + p.CFrame.Position * echelle)
				c.Color = if oeil then yeux or rgb(30, 28, 28) else varier(melange(p.Color, rouille, part), 0.12)
				c.Material = if oeil and yeux
					then MATERIAU.Neon
					elseif oeil then MATERIAU.Glass
					else MATERIAU.CorrodedMetal
				c.Transparency = 0
				c.CastShadow = true
				c.Parent = dossier
			end
		end

		-- Un objet de la bibliothèque, base au sol, taille et angle au hasard, teinté (sa texture est multipliée).
		function T.objet(nom, x, y, z, teinte, echelle)
			local objet = R.charger(nom)
			local apparence = objet:FindFirstChildWhichIsA("SurfaceAppearance") or R.Instance.new("SurfaceAppearance")
			if apparence.ColorMap == "" then
				apparence.ColorMap = objet.TextureID
			end
			apparence.Color = varier(teinte, 0.1)
			apparence.Parent = objet
			objet.TextureID = ""
			objet.Size = objet.Size * echelle
			objet.CFrame = R.CFrame.new(x, y, z)
				* angles({ hasard(-5, 5), hasard(0, 360), hasard(-5, 5) })
				* R.CFrame.new(0, objet.Size.Y / 2 - 0.15 * echelle, 0)
			objet.Anchored = true
			objet.CanTouch, objet.CanCollide, objet.CanQuery, objet.CastShadow = false, false, false, true
			objet.Parent = dossier
		end

		-- Câble qui pend de a à b (x, y, z), en `pans` cylindres ; fleche : creux au milieu.
		function T.cable(a, b, fleche, epaisseur, couleur, pans, o)
			local function pt(t)
				return R.Vector3.new(
					a[1] + (b[1] - a[1]) * t,
					a[2] + (b[2] - a[2]) * t - fleche * 4 * t * (1 - t),
					a[3] + (b[3] - a[3]) * t
				)
			end
			for i = 1, pans do
				local p, q = pt((i - 1) / pans), pt(i / pans)
				local options, d = table.clone(o or {}), (q - p).Unit
				options.axe = "Z"
				options.cf = R.CFrame.new((p + q) / 2) -- CFrame.lookAt rend une rotation fausse dans Lune
					* R.CFrame.Angles(0, math.atan2(-d.X, -d.Z), 0)
					* R.CFrame.Angles(math.asin(d.Y), 0, 0)
				piece("Cable", { epaisseur, epaisseur, (q - p).Magnitude + epaisseur * 0.4 }, nil, couleur, options)
			end
		end

		-- Pic d'horizon : un biseau de profil, sa pente se découpe sur le ciel (à gauche ou à droite). Au bord nord ou sud
		-- (axe "z") ou est ou ouest (axe "x"), cote : -1 ou 1, s : place le long du bord, plan2 : recul vers le ciel.
		function T.pic(nom, axe, cote, s, large, haut, pied, recul, couleur, matiere)
			local bord = (if axe == "z" then EZ else EX) - 4 - recul
			local tourne = choix({ 0, 180 }) + (if axe == "z" then 90 else 0)
			local limite = (if axe == "z" then EX else EZ) - 1.5 - large / 2
			s = math.clamp(s, -limite, limite)
			local centre = if axe == "z"
				then { s, pied + haut / 2, cote * bord }
				else { cote * bord, pied + haut / 2, s }
			piece(nom, { 4, haut, large }, centre, couleur, { biseau = true, a = { 0, tourne, 0 }, mat = matiere })
		end

		-- Un tas : un dôme à demi enterré (reculé s'il mord sur la zone), ou un bloc de roche penché (roc), et des débris
		-- qui en sortent, jamais dans la zone.
		function T.tas(x, z, rayon, hauteur, nombre, dome, matDome, debris, taille, y, roc)
			y = y or 0
			local r = (hauteur * hauteur + rayon * rayon) / (2 * hauteur)
			if roc then
				local a = { hasard(-9, 9), hasard(0, 360), hasard(-9, 9) }
				piece(
					"Tas",
					{ rayon * 1.3, hauteur * 1.1, rayon * 1.15 },
					{ x, y + hauteur * 0.4, z },
					dome,
					{ a = a, mat = matDome }
				)
			else
				local mordX, mordZ = ZX + r - math.abs(x), ZZ + r - math.abs(z)
				if mordX > 0 and mordZ > 0 then
					if mordX < mordZ then
						x += math.sign(x) * mordX
					else
						z += math.sign(z) * mordZ
					end
				end
				local centre = { x, y + hauteur * 0.82 - r, z }
				piece("Tas", { 2 * r, 2 * r, 2 * r }, centre, dome, { boule = true, mat = matDome })
			end
			for _ = 1, nombre do
				local angle, d = hasard(0, 2 * math.pi), rayon * math.sqrt(math.random())
				local px, pz = x + d * math.cos(angle), z + d * math.sin(angle)
				local py = y + math.sqrt(math.max(0, r * r - d * d)) + hauteur - r
				local t = hasard(0.5, 1) * taille
				if
					(math.abs(px) > ZX + t or math.abs(pz) > ZZ + t)
					and math.abs(px) < EX - t
					and math.abs(pz) < EZ - t
				then
					local couleur = varier(choix(debris), 0.18)
					local o = { mat = "CorrodedMetal", a = { hasard(-40, 40), hasard(0, 360), hasard(-40, 40) } }
					local genre = math.random()
					if genre < 0.25 then
						o.axe = "X"
						piece("Debris", { t * 1.6, t * 0.4, t * 0.4 }, { px, py, pz }, couleur, o)
					elseif genre < 0.4 then
						o.axe = "X"
						piece("Debris", { t * 0.35, t, t }, { px, py, pz }, couleur, o)
					else
						local forme = { t * hasard(0.7, 1.2), t * hasard(0.2, 0.8), t * hasard(0.5, 1) }
						piece("Debris", forme, { px, py, pz }, couleur, o)
					end
				end
			end
		end
		return T
	end

	-- 1. La décharge -----------------------------------------------------------------------------------------------------
	do
		local T = terrain("decharge", 20261222)
		local piece = T.piece
		local TERRE, ROUILLE, BRUN = rgb(146, 104, 68), rgb(164, 84, 44), rgb(92, 56, 40)
		local JAUNE, POUSSIERE, GRIS = rgb(222, 160, 50), rgb(206, 156, 100), rgb(126, 118, 110)
		local VERT, BLEU = rgb(96, 120, 92), rgb(84, 108, 124) -- vieilles peintures
		local FERRAILLE =
			{ ROUILLE, ROUILLE, ROUILLE, BRUN, BRUN, GRIS, GRIS, rgb(180, 128, 56), VERT, BLEU, rgb(188, 108, 60) }

		T.enveloppe({
			{ 14, rgb(150, 98, 58) },
			{ 28, rgb(168, 114, 68) },
			{ 42, rgb(180, 126, 78) },
			{ 56, rgb(186, 136, 88) },
			{ HAUT - 1, rgb(190, 144, 96) },
		}, rgb(192, 148, 102), false)
		T.sol({
			sol = TERRE,
			matSol = "Ground",
			bord = rgb(98, 66, 44),
			matBord = "Mud",
			chemin = rgb(208, 174, 118),
			matChemin = "Sand",
			fleche = rgb(196, 98, 34),
			matFleche = "SmoothPlastic",
			autour = rgb(116, 80, 54),
			matAutour = "Ground",
		})
		T.taches(34, 1.2, 4, function(x, z, r)
			local genre = math.random()
			if genre < 0.45 then -- flaque d'huile ou terre remuée
				local couleur = choix({ rgb(120, 82, 54), rgb(128, 90, 60), rgb(168, 124, 82) })
				piece(
					"Tache",
					{ 2 * r, PAS, 2 * r },
					{ x, PAS / 2, z },
					couleur,
					{ axe = "Y", mat = "Mud", ombre = false }
				)
			elseif genre < 0.7 then -- tôle enfoncée dans le sol
				local o = { a = { 0, hasard(0, 180), 0 }, mat = "CorrodedMetal", ombre = false }
				piece(
					"Tole",
					{ r * 1.2, 2 * PAS, r * 0.8 },
					{ x, 0, z },
					varier(choix({ ROUILLE, BRUN, GRIS }), 0.1),
					o
				)
			else -- traînée de sable
				local o = { a = { 0, hasard(0, 180), 0 }, mat = "Sand", ombre = false }
				piece("Trainee", { r * 1.8, 2 * PAS, r * 0.35 }, { x, 0, z }, rgb(176, 134, 90), o)
			end
		end)
		T.enceinte()
		T.base(rgb(245, 140, 50))

		-- Portail : la gueule du broyeur, mâchoires dentées et feux rouges.
		T.dossier(NOMS.portailTD, "Model")
		local entree = T.plan.chemin[1]
		local P = R.CFrame.new(-ZX, 0, entree.z)
		piece("Fond", { 1, 11, 10 }, { -9, 5.5, 0 }, rgb(24, 12, 10), { rep = P, mat = "SmoothPlastic" })
		local lueur = piece("Lueur", { 0.3, 8, 7 }, { -8.2, 4.2, 0 }, ROUGE, { rep = P, mat = "Neon", tr = 0.25 })
		T.lumiere(lueur, ROUGE, 26, 2.5)
		piece("Seuil", { 7.6, 0.3, 8 }, { -4.2, 0.15, 0 }, BRUN, { rep = P, mat = "DiamondPlate" })
		for _, s in { -1, 1 } do
			piece("Montant", { 8, 13, 3 }, { -5.4, 6.5, s * 6 }, varier(ROUILLE), { rep = P, mat = "CorrodedMetal" })
			piece("Bande", { 0.3, 9, 1.4 }, { -1.3, 5, s * 6 }, JAUNE, { rep = P })
			piece("Verin", { 5, 1.4, 1.4 }, { -5, 14.6, s * 4 }, GRIS, { rep = P, axe = "X" })
			piece("Feu", { 0.5, 1.6, 1.6 }, { -1.1, 11, s * 6 }, ROUGE, { rep = P, axe = "X", mat = "Neon" })
		end
		piece("Machoire", { 8, 5, 15 }, { -5.4, 13, 0 }, varier(ROUILLE), { rep = P, mat = "CorrodedMetal" })
		piece("Capot", { 15, 4, 8 }, { -5.4, 17.4, 0 }, BRUN, { rep = P, a = { 0, -90, 0 }, biseau = true })
		for k = -2, 2 do
			piece("Dent", { 1.6, 2.2, 1.6 }, { -2, 10, k * 1.7 }, ACIER, { rep = P, a = { 180, 90, 0 }, biseau = true })
		end

		-- Clôture de tôles dépareillées, au ras de la zone, plus basse que le regard.
		T.dossier("Cloture")
		local function tole(x, z, lacet, large)
			local h = hasard(1.8, 4.2)
			local o = { mat = "CorrodedMetal", a = { hasard(-9, 9), lacet + hasard(-5, 5), hasard(-5, 5) } }
			piece("Tole", { large, h, 0.4 }, { x, h / 2 - 0.2, z }, varier(choix(FERRAILLE), 0.15), o)
		end
		for _, s in { -1, 1 } do
			local x = -ZX
			while x < ZX - 2 do
				local l = hasard(4.5, 9)
				if math.random() < 0.88 then
					tole(x + l / 2, s * (ZZ + hasard(1.6, 2.4)), 0, l)
				end
				x += l * 0.95
			end
			local z = -ZZ
			while z < ZZ - 2 do
				local l = hasard(4.5, 8)
				if s > 0 or math.abs(z + l / 2 - entree.z) > 12 then
					tole(s * (ZX + hasard(1.6, 2.4)), z + l / 2, 90, l)
				end
				z += l * 0.95
			end
		end

		-- Le colosse assis dans la ferraille, face aux joueurs qui arrivent, un œil encore allumé ; carcasses à demi enterrées.
		T.dossier("Carcasses")
		local OEIL = rgb(255, 150, 40)
		T.carcasse(
			"fonderie_geants",
			12,
			R.CFrame.new(-64, -5, 8) * angles({ 0, -96, 0 }) * angles({ -8, 0, 9 }),
			ROUILLE,
			0.62,
			OEIL
		)
		T.carcasse("atelier_titans", 7, R.CFrame.new(20, 1, 57) * angles({ -58, 20, 12 }), ROUILLE, 0.55)
		T.carcasse("atelier_mechas", 5.5, R.CFrame.new(-34, -2, -51) * angles({ 14, 160, -24 }), BRUN, 0.5)
		T.carcasse("atelier_hydres", 7, R.CFrame.new(64, -3, -26) * angles({ 10, 70, 16 }), ROUILLE, 0.55)
		for _, c in
			{
				{ "chaine_robots", 2.6, 55, 0, 6, { -70, 40, 0 } },
				{ "atelier_golems", 3, -44, 0.5, 44, { 78, 30, 0 } },
				{ "atelier_androides", 2.8, -54, 0, 27, { -12, -80, 34 } },
				{ "atelier_automates", 3, 40, 0, -42.5, { -8, 170, -28 } },
			}
		do
			T.carcasse(c[1], c[2], R.CFrame.new(c[3], c[4], c[5]) * angles(c[6]), ROUILLE, hasard(0.4, 0.65))
		end

		-- La presse à compacter, ses cubes de ferraille, et la grue à aimant.
		T.dossier("Machines")
		local PR = R.CFrame.new(6, 0, -52) * R.CFrame.Angles(0, math.pi, 0)
		piece("Socle", { 18, 2, 11 }, { 0, 1, 0 }, GRIS, { rep = PR, mat = "Concrete" })
		for _, s in { -1, 1 } do
			piece("Colonne", { 2.6, 22, 5 }, { s * 7.4, 12, 0 }, JAUNE, { rep = PR })
			piece("Hachure", { 2.7, 1.6, 5.1 }, { s * 7.4, 5, 0 }, SOMBRE, { rep = PR })
			piece("Hachure", { 2.7, 1.6, 5.1 }, { s * 7.4, 9, 0 }, SOMBRE, { rep = PR })
			piece("Piston", { 2, 9, 2 }, { s * 3, 18, 0 }, ACIER, { rep = PR, axe = "Y" })
		end
		piece("Sommier", { 19, 4, 7 }, { 0, 24, 0 }, varier(ROUILLE), { rep = PR, mat = "CorrodedMetal" })
		piece("Plateau", { 11.6, 3, 8 }, { 0, 12.5, 0 }, SOMBRE, { rep = PR, mat = "DiamondPlate" })
		piece(
			"Ecrase",
			{ 8, 4.4, 6 },
			{ 0, 4.2, 0 },
			varier(BLEU),
			{ rep = PR, a = { 0, 6, 0 }, mat = "CorrodedMetal" }
		)
		local gyrophare = piece(
			"Gyrophare",
			{ 1.6, 1.4, 1.6 },
			{ 0, 26.7, 0 },
			OEIL,
			{ rep = PR, axe = "Y", mat = "Neon" }
		)
		T.lumiere(gyrophare, OEIL, 30, 2)
		for _, c in
			{
				{ 20, 0, -46 },
				{ 24.6, 0, -47 },
				{ 22, 4, -46.4 },
				{ 26, 0, -52 },
				{ -10, 0, -47 },
				{ -14.6, 0, -45.6 },
				{ -12, 4, -46.6 },
				{ 54, 0, -8 },
				{ 55, 4, -8.6 },
				{ 54.6, 0, -13 },
				{ -52, 0, -6 },
				{ -53, 0, -10.8 },
				{ -52.6, 4, -8 },
			}
		do
			local t = hasard(3.7, 4.3)
			piece("Cube", { t, 4, t }, { c[1], c[2] + 2, c[3] }, varier(choix(FERRAILLE), 0.15), {
				mat = "CorrodedMetal",
				a = { 0, hasard(-14, 14), 0 },
			})
		end
		local GR = R.CFrame.new(-16, 0, 54) * R.CFrame.Angles(0, math.rad(24), 0)
		piece("Chenilles", { 9, 2.4, 10 }, { 0, 1.2, 0 }, SOMBRE, { rep = GR, mat = "DiamondPlate" })
		piece("Cabine", { 7, 6, 8 }, { 0, 5.6, 0 }, JAUNE, { rep = GR })
		piece("Vitre", { 5, 2.6, 0.3 }, { 0, 6.8, -4.1 }, rgb(70, 90, 96), { rep = GR, mat = "Glass" })
		piece("Contrepoids", { 6, 3.6, 3 }, { 0, 5, 5.2 }, GRIS, { rep = GR, mat = "Concrete" })
		piece("Fleche", { 1.6, 1.6, 32 }, { 13, 20, -2 }, JAUNE, { rep = GR, a = { 0, -90, 0 }, cf = nil })
		piece("Mat", { 1.8, 14, 1.8 }, { 0, 14, 0 }, JAUNE, { rep = GR })
		T.cable({ -16, 21, 54 }, { -0.5, 12, 47.5 }, 0, 0.3, SOMBRE, 1)
		piece("Aimant", { 5, 1.4, 5 }, { -0.5, 11, 47.5 }, SOMBRE, { axe = "Y" })
		piece("Epave", { 5, 2.6, 3.4 }, { -0.5, 9, 47.5 }, varier(VERT), { a = { 12, 30, -18 }, mat = "CorrodedMetal" })

		-- Tas proches, puis montagnes de ferraille de plus en plus pâles : l'horizon.
		T.dossier("Tas")
		for _, t in
			{
				{ -32, 52, 11, 8 },
				{ 40, 50, 11, 9 },
				{ 60, 40, 10, 10 },
				{ -62, 38, 12, 12 },
				{ 30, -55, 10, 8 },
				{ -58, -46, 12, 11 },
				{ 58, -46, 11, 11 },
				{ -24, -58, 9, 9 },
				{ 62, 12, 10, 8 },
				{ -66, -8, 8, 7 },
			}
		do
			T.tas(t[1], t[2], t[3], t[4], 16, varier(rgb(104, 66, 44), 0.1), "Ground", FERRAILLE, 7)
		end
		T.dossier("Horizon")
		local LOIN = { rgb(108, 68, 44), rgb(136, 90, 58) }
		for _, s in { -1, 1 } do
			for rang = 0, 1 do -- deux rangs : le plus loin, plus haut et plus pâle
				for k = 0, 5 do
					local couleur = varier(LOIN[rang + 1], 0.07)
					local place = -65 + 26 * k + 13 * rang + hasard(-5, 5)
					T.pic(
						"Montagne",
						"z",
						s,
						place,
						hasard(30, 44),
						hasard(20, 30) + 14 * rang,
						-3,
						7 - 5 * rang,
						couleur,
						"Ground"
					)
				end
				for k = 0, 4 do
					local couleur = varier(LOIN[rang + 1], 0.07)
					local place = -52 + 26 * k + 13 * rang + hasard(-5, 5)
					T.pic(
						"Montagne",
						"x",
						s,
						place,
						hasard(28, 42),
						hasard(20, 30) + 14 * rang,
						-3,
						7 - 5 * rang,
						couleur,
						"Ground"
					)
				end
			end
		end
		-- Cheminées qui fument au loin, pylône penché.
		for i, c in { { -72, -30, 46 }, { 34, 63, 42 }, { -44, 63, 50 }, { 73, 34, 40 } } do
			local couleur = varier(rgb(150, 96, 62), 0.06)
			local tuyau = piece(
				"Cheminee",
				{ 5, c[3], 5 },
				{ c[1], c[3] / 2, c[2] },
				couleur,
				{ axe = "Y", mat = "Brick" }
			)
			piece("Bande", { 5.4, 2, 5.4 }, { c[1], c[3] - 4, c[2] }, rgb(200, 84, 52), { axe = "Y" })
			if i <= 3 then
				local bouche = piece("Bouche", { 4, 0.4, 4 }, { c[1], c[3] + 0.1, c[2] }, BRUN, { axe = "Y" })
				T.fumee(bouche, rgb(96, 78, 66), 14, 3)
			end
			tuyau.CastShadow = false
		end

		-- Fûts en feu, barils et caisses rouillés, au pied de la clôture.
		T.dossier("Props")
		for _, f in { { -51.5, -37.5 }, { 51.5, 38.5 }, { -51, 40 }, { 30, -39.5 }, { -20, 40 } } do
			piece("Fut", { 2.6, 3.4, 2.6 }, { f[1], 1.7, f[2] }, varier(BRUN), { axe = "Y", mat = "CorrodedMetal" })
			local braise = piece(
				"Braise",
				{ 2.2, 0.3, 2.2 },
				{ f[1], 3.4, f[2] },
				rgb(255, 130, 40),
				{ axe = "Y", mat = "Neon" }
			)
			T.lumiere(braise, rgb(255, 140, 60), 24, 2.2)
			T.particules(braise, "Flamme", {
				Texture = "rbxasset://textures/particles/fire_main.dds",
				Color = R.ColorSequence.new(rgb(255, 190, 80), rgb(220, 60, 20)),
				Size = R.NumberSequence.new(2.2, 0.4),
				Transparency = R.NumberSequence.new(0.2, 1),
				Lifetime = R.NumberRange.new(0.5, 0.9),
				Rate = 9,
				Speed = R.NumberRange.new(3, 5),
				SpreadAngle = R.Vector2.new(8, 8),
				LightEmission = 0.8,
			})
		end
		local TEINTE = rgb(200, 150, 110)
		for _, o in
			{
				{ "Baril", -51, 12 },
				{ "Baril", -51.8, 14.4 },
				{ "Baril", 51.4, -18 },
				{ "Baril", 52.6, -20 },
				{ "Baril", 12, 40.6 },
				{ "Baril", 14.8, 41.4 },
				{ "Baril", -38, -40.6 },
				{ "Caisses", 8, 41 },
				{ "Caisses", 52, 14 },
				{ "Caisses", -26, -41 },
				{ "Rocher", 44, 44 },
				{ "Rocher", -8, 44 },
				{ "Rocher", 53, -34 },
			}
		do
			T.objet(o[1], o[2], 0, o[3], TEINTE, hasard(0.9, 1.25))
		end
		for _ = 1, 16 do -- pneus et roues
			local s, x = choix({ -1, 1 }), hasard(-46, 46)
			local d = hasard(2, 3.4)
			piece("Pneu", { d, 0.9, d }, { x, 0.45 + hasard(0, 0.3), s * hasard(39.5, 43) }, rgb(40, 36, 36), {
				axe = "Y",
				a = { hasard(-16, 16), 0, hasard(-16, 16) },
				mat = "SmoothPlastic",
			})
		end
		-- Poussière qui traverse la zone, très légère.
		T.particules(T.dalle, "Poussiere", {
			Texture = "rbxasset://textures/particles/smoke_main.dds",
			Color = R.ColorSequence.new(POUSSIERE),
			Size = R.NumberSequence.new(10, 18),
			Transparency = R.NumberSequence.new({
				R.NumberSequenceKeypoint.new(0, 1),
				R.NumberSequenceKeypoint.new(0.4, 0.9),
				R.NumberSequenceKeypoint.new(1, 1),
			}),
			Lifetime = R.NumberRange.new(6, 9),
			Rate = 3,
			Speed = R.NumberRange.new(1, 2),
			Acceleration = R.Vector3.new(0.8, 0, 0),
			LightInfluence = 0.5,
		})
	end

	-- 2. La ville en ruine, la nuit --------------------------------------------------------------------------------------
	do
		local T = terrain("ville", 20261223)
		local piece = T.piece
		local BETON, BRIQUE, NUIT = rgb(104, 108, 124), rgb(124, 72, 66), rgb(24, 28, 54)
		local ROSE, TURQUOISE, AMBRE = rgb(255, 62, 168), rgb(50, 220, 240), rgb(255, 188, 104)
		local GRAVATS = { BETON, rgb(84, 86, 100), BRIQUE, rgb(132, 134, 146) }

		T.enveloppe({
			{ 6, rgb(58, 46, 84) },
			{ 16, rgb(44, 40, 82) },
			{ 30, rgb(30, 32, 70) },
			{ 48, rgb(20, 22, 54) },
			{ HAUT - 1, rgb(12, 14, 38) },
		}, rgb(9, 11, 30), true)
		T.sol({
			sol = rgb(122, 126, 142),
			matSol = "Pavement",
			bord = rgb(244, 196, 84),
			matBord = "SmoothPlastic",
			chemin = rgb(48, 50, 62),
			matChemin = "Asphalt",
			fleche = rgb(236, 238, 244),
			matFleche = "SmoothPlastic",
			autour = rgb(74, 78, 94),
			matAutour = "Concrete",
		})
		T.taches(32, 1, 3.8, function(x, z, r)
			local genre = math.random()
			if genre < 0.35 then -- flaque, qui prend la lumière des enseignes
				local o = { axe = "Y", mat = "SmoothPlastic", reflet = 0.25, ombre = false }
				piece("Flaque", { 2 * r, PAS, 2 * r }, { x, PAS / 2, z }, rgb(66, 78, 112), o)
			elseif genre < 0.45 then
				piece(
					"Plaque",
					{ 2.4, 2 * PAS, 2.4 },
					{ x, PAS, z },
					rgb(70, 72, 82),
					{ axe = "Y", mat = "DiamondPlate", ombre = false }
				)
			elseif genre < 0.75 then -- bitume rapiécé
				local o = { a = { 0, hasard(0, 180), 0 }, mat = "Asphalt", ombre = false }
				piece("Rapiecage", { r * 1.3, 2 * PAS, r * 0.8 }, { x, 0, z }, rgb(98, 102, 118), o)
			else -- fissure en deux traits
				local a = hasard(0, 180)
				for k, d in { -1, 1 } do
					piece("Fissure", { r, 2 * PAS, 0.22 }, { x + d * r * 0.45, 0, z }, rgb(54, 56, 70), {
						a = { 0, a * 0.2 + d * 22, 0 },
						mat = "Concrete",
						ombre = false,
					})
				end
			end
		end)
		T.enceinte()
		T.base(rgb(62, 128, 220))
		for _, x in { -30, 4, 34 } do -- clair de lune : on lit toute la zone
			T.lueur(x, 30, 0, rgb(150, 170, 255), 58, 1.1)
		end

		-- Portail : une bouche de métro effondrée, tunnel rouge.
		T.dossier(NOMS.portailTD, "Model")
		local entree = T.plan.chemin[1]
		local P = R.CFrame.new(-ZX, 0, entree.z)
		piece("Fond", { 1, 10.6, 10 }, { -12, 5.3, 0 }, rgb(20, 10, 16), { rep = P, mat = "SmoothPlastic" })
		local lueur = piece("Lueur", { 0.3, 8, 7.4 }, { -11.2, 4.4, 0 }, ROUGE, { rep = P, mat = "Neon", tr = 0.2 })
		T.lumiere(lueur, ROUGE, 28, 2.5)
		piece("Seuil", { 10.6, 0.3, 8 }, { -5.7, 0.15, 0 }, rgb(48, 50, 62), { rep = P, mat = "Asphalt" })
		for _, s in { -1, 1 } do
			piece("Pied", { 10.4, 11, 2.4 }, { -6.6, 5.5, s * 5.6 }, varier(BETON), { rep = P, mat = "Concrete" })
			piece("Carrelage", { 0.3, 7, 1.2 }, { -1.3, 4, s * 5.6 }, rgb(176, 186, 200), { rep = P, mat = "Brick" })
			piece(
				"Rampe",
				{ 10, 4, 1.4 },
				{ -6.4, 13, s * 6 },
				BETON,
				{ rep = P, a = { 0, 0, s * 3 }, mat = "Concrete" }
			)
			piece("Globe", { 1.8, 1.8, 1.8 }, { -1, 12.4, s * 6.4 }, ROUGE, { rep = P, boule = true, mat = "Neon" })
		end
		piece("Linteau", { 11, 3, 14 }, { -6.6, 12, 0 }, varier(BETON), { rep = P, a = { 2, 0, 0 }, mat = "Concrete" })
		piece("Enseigne", { 0.4, 1.8, 7 }, { -0.9, 12.2, -0.4 }, rgb(70, 24, 34), { rep = P, a = { 8, 0, 0 } })
		piece("Tube", { 0.3, 0.5, 5.6 }, { -0.6, 12.2, -0.4 }, ROUGE, { rep = P, a = { 8, 0, 0 }, mat = "Neon" })
		piece(
			"Dalle",
			{ 7, 1, 6 },
			{ -6.5, 15.6, 3 },
			varier(BETON),
			{ rep = P, a = { 16, 20, -22 }, mat = "Concrete" }
		)
		piece("Dalle", { 5, 1, 5 }, { -8, 15, -4 }, varier(BRIQUE), { rep = P, a = { -12, 50, 18 }, mat = "Brick" })

		-- Immeuble éventré : corps, étages à nu côté place (dalles, poteaux), mur du fond, haut cassé en escalier, fenêtres
		-- dont quelques-unes encore éclairées. lacet : son avant (-Z) regarde la zone.
		local function immeuble(x, z, lacet, l, etages, p, couleur, mat)
			local rep = R.CFrame.new(x, 0, z) * R.CFrame.Angles(0, math.rad(lacet), 0)
			local H = 6 -- hauteur d'un étage
			local cote = choix({ -1, 1 }) -- côté éventré
			local plein, trou = l * hasard(0.5, 0.62), 0
			trou = l - plein
			local xp, xt = -cote * trou / 2, cote * plein / 2
			local h = etages * H
			couleur = varier(couleur, 0.12)
			local function b(nom, taille, centre, teinte, o)
				o = o or {}
				o.rep = rep
				return piece(nom, taille, centre, teinte, o)
			end
			b("Corps", { plein, h, p }, { xp, h / 2, 0 }, couleur, { mat = mat })
			local sombre = melange(couleur, NUIT, 0.6)
			b("Fond", { trou, h - H, 0.8 }, { xt, (h - H) / 2, p / 2 - 0.4 }, sombre, { mat = mat })
			for e = 1, etages - 1 do
				local recul = hasard(0, 0.35) * p -- les dalles s'arrêtent où elles ont cassé
				b("Etage", { trou + 0.4, 0.7, p - recul }, { xt, e * H, recul / 2 }, varier(BETON), {
					mat = "Concrete",
					a = { if e == etages - 1 then -9 else 0, 0, if e == etages - 1 then cote * -7 else 0 },
				})
			end
			b(
				"Poteau",
				{ 0.9, h - H, 0.9 },
				{ cote * (l / 2 - 0.6), (h - H) / 2, -p * 0.12 },
				varier(BETON),
				{ mat = "Concrete" }
			)
			b(
				"Ruine",
				{ plein * 0.55, H * hasard(0.5, 0.9), p * 0.7 },
				{ xp - cote * plein * 0.2, h + H * 0.25, p * 0.1 },
				couleur,
				{
					mat = mat,
				}
			)
			-- Bandeau de fenêtres par étage sur la façade, puis deux ou trois fenêtres allumées par-dessus.
			for e = 1, etages do
				b(
					"Vitres",
					{ plein - 2, 2.6, 0.3 },
					{ xp, e * H - 2.6, -p / 2 },
					rgb(30, 34, 58),
					{ mat = "Glass", ombre = false }
				)
				if e % 2 == 0 then
					b(
						"Trumeau",
						{ 0.9, 3, 0.4 },
						{ xp + hasard(-0.2, 0.2) * plein, e * H - 2.6, -p / 2 - 0.1 },
						couleur,
						{ mat = mat }
					)
				end
			end
			local premier = math.random(0, etages - 1)
			for k = 1, math.min(3, etages - 1) do
				local teinte = choix({ AMBRE, AMBRE, rgb(255, 214, 140), rgb(120, 200, 255) })
				b("Fenetre", { 1.8, 2.2, 0.3 }, {
					xp + choix({ -0.33, -0.12, 0.14, 0.34 }) * plein,
					((premier + k) % etages + 1) * H - 2.6,
					-p / 2 - 0.12,
				}, teinte, { mat = "Neon" })
			end
			return rep, h, xp, plein
		end
		T.dossier("Immeubles")
		local places = {
			-- x, z, lacet, largeur, étages, profondeur : l'avant vers la zone
			{ -62, -6, -90, 22, 7, 13, BETON },
			{ -61, -30, -90, 18, 4, 12, BRIQUE },
			{ -63, 45, -60, 15, 5, 12, BRIQUE },
			{ -34, 53, 0, 20, 5, 13, BETON },
			{ -10, 52, 0, 17, 3, 12, BRIQUE },
			{ 12, 54, 0, 19, 6, 14, rgb(92, 98, 122) },
			{ 36, 52, 0, 18, 4, 12, BETON },
			{ 62, 34, 90, 19, 6, 13, BRIQUE },
			{ 61, 8, 90, 20, 3, 12, BETON },
			{ 63, -20, 90, 20, 5, 13, rgb(92, 98, 122) },
			{ 44, -53, 180, 18, 4, 12, BRIQUE },
			{ 20, -54, 180, 20, 6, 14, BETON },
			{ -4, -52, 180, 17, 3, 12, rgb(92, 98, 122) },
			{ -28, -53, 180, 20, 5, 13, BRIQUE },
		}
		local toits = {}
		for i, b in places do
			local rep, h, xp, plein =
				immeuble(b[1], b[2], b[3], b[4], b[5], b[6], b[7], if b[7] == BRIQUE then "Brick" else "Concrete")
			toits[i] = { rep = rep, h = h, xp = xp, plein = plein, p = b[6] }
		end

		-- Enseignes mourantes : un cadre, un tube allumé, un tube éteint.
		T.dossier("Enseignes")
		for k, e in
			{
				{ 1, 22, ROSE, 3, 13 },
				{ 4, 16, TURQUOISE, 7, 3 },
				{ 6, 20, ROSE, 3, 12 },
				{ 8, 18, TURQUOISE, 3, 12 },
				{ 10, 14, rgb(170, 110, 255), 8, 3 },
				{ 12, 21, TURQUOISE, 3, 11 },
				{ 14, 15, ROSE, 7, 3 },
				{ 7, 12, AMBRE, 6, 2.6 },
			}
		do
			local t = toits[e[1]]
			local l, h = e[4], e[5]
			local z = -t.p / 2 - 0.7
			local rep = t.rep
				* R.CFrame.new(t.xp + (if l < h then t.plein * 0.3 else 0), e[2], z)
				* angles({ 0, 0, hasard(-6, 6) })
			piece("Cadre", { l, h, 0.6 }, { 0, 0, 0 }, rgb(34, 34, 48), { rep = rep })
			local debout = l < h
			local vif = if debout then { l * 0.6, h * 0.5, 0.3 } else { l * 0.5, h * 0.55, 0.3 }
			local place = if debout then { 0, h * 0.2, -0.4 } else { -l * 0.2, 0, -0.4 }
			local tube = piece("Neon", vif, place, e[3], { rep = rep, mat = "Neon" })
			local mort = if debout then { l * 0.6, h * 0.28, 0.3 } else { l * 0.3, h * 0.55, 0.3 }
			local place2 = if debout then { 0, -h * 0.26, -0.4 } else { l * 0.28, 0, -0.4 }
			piece("Eteint", mort, place2, melange(e[3], NUIT, 0.72), { rep = rep, mat = "Glass" })
			if k <= 4 then
				T.lumiere(tube, e[3], 30, 2)
			end
		end

		-- Silhouettes des tours au loin, quelques fenêtres, la lune.
		T.dossier("Horizon")
		local function tour(x, z, l, p, h)
			local couleur = varier(rgb(26, 28, 58), 0.2)
			piece("Tour", { l, h, p }, { x, h / 2 - 2, z }, couleur, { mat = "SmoothPlastic" })
			if math.random() < 0.6 then
				piece(
					"Tour",
					{ l * 0.5, 8, p * 0.6 },
					{ x + l * hasard(-0.2, 0.2), h + 1, z },
					couleur,
					{ mat = "SmoothPlastic" }
				)
			end
			for _ = 1, 2 do
				local lampe = varier(choix({ AMBRE, rgb(255, 150, 90) }), 0.2)
				local yF = hasard(h * 0.45, h * 0.9)
				if math.abs(x) > math.abs(z) * EX / EZ then
					local cx = x - math.sign(x) * (l / 2 + 0.1)
					piece("Fenetre", { 0.2, 1.2, 1.2 }, { cx, yF, z + hasard(-0.3, 0.3) * p }, lampe, { mat = "Neon" })
				else
					local cz = z - math.sign(z) * (p / 2 + 0.1)
					piece("Fenetre", { 1.2, 1.2, 0.2 }, { x + hasard(-0.3, 0.3) * l, yF, cz }, lampe, { mat = "Neon" })
				end
			end
		end
		for _, s in { -1, 1 } do
			for k = 0, 6 do
				tour(-66 + 22 * k + hasard(-3, 3), s * 64.5, hasard(12, 19), 5, hasard(30, 58))
			end
			for k = 0, 3 do
				tour(s * 75, -42 + 27 * k + hasard(-3, 3), 6, hasard(12, 20), hasard(32, 60))
			end
		end
		piece("Halo", { 0.3, 13, 13 }, { -78.8, 52, -20 }, rgb(48, 54, 96), { axe = "X", mat = "Neon" })
		piece("Lune", { 0.6, 9, 9 }, { -78.7, 52, -20 }, rgb(226, 230, 246), { axe = "X", mat = "Neon" })

		-- Rue : lampadaires (deux tombés), voitures écrasées, barrières de béton, gravats.
		T.dossier("Rue")
		local function lampadaire(x, z, vx, vz, couche)
			local rep = R.CFrame.new(x, 0, z) * R.CFrame.Angles(0, math.atan2(-vx, -vz), 0)
			if couche then
				rep *= R.CFrame.new(0, 0.6, 0) * angles({ 0, couche, 84 })
			end
			piece("Socle", { 1.6, 1.2, 1.6 }, { 0, 0.6, 0 }, SOMBRE, { rep = rep, axe = "Y" })
			piece("Mat", { 0.6, 13, 0.6 }, { 0, 6.5, 0 }, SOMBRE, { rep = rep, axe = "Y" })
			piece("Crosse", { 0.5, 0.5, 4 }, { 0, 13, -1.6 }, SOMBRE, { rep = rep, a = { 8, 0, 0 } })
			local lampe = piece(
				"Lampe",
				{ 1.3, 0.5, 2.2 },
				{ 0, 12.8, -3.2 },
				if couche then rgb(90, 84, 76) else AMBRE,
				{
					rep = rep,
					mat = if couche then "Glass" else "Neon",
				}
			)
			if not couche then
				T.lumiere(lampe, AMBRE, 34, 2.2)
			end
		end
		lampadaire(-40, -41.5, 0, 1)
		lampadaire(-12, 41.5, 0, -1)
		lampadaire(12, -41.5, 0, 1)
		lampadaire(38, 41.5, 0, -1)
		lampadaire(53.5, -6, -1, 0)
		lampadaire(-53.5, 4, 1, 0)
		lampadaire(-28, -40.5, 0, 1, 30)
		lampadaire(24, 41, 0, -1, 200)
		local function voiture(x, z, lacet, couleur, roulis)
			local rep = R.CFrame.new(x, 0, z) * angles({ 0, lacet, 0 }) * angles({ 0, 0, roulis or 0 })
			couleur = varier(couleur, 0.15)
			local o = { rep = rep, mat = "CorrodedMetal" }
			piece("Chassis", { 4, 1.5, 8.4 }, { 0, 1.5, 0 }, couleur, o)
			piece(
				"Capot",
				{ 3.8, 0.8, 2.6 },
				{ 0, 2.4, -2.7 },
				couleur,
				{ rep = rep, a = { 12, 0, 4 }, mat = "CorrodedMetal" }
			)
			piece(
				"Cabine",
				{ 3.6, 1.3, 3.8 },
				{ 0.2, 2.8, 0.8 },
				rgb(36, 42, 62),
				{ rep = rep, a = { 0, 4, -7 }, mat = "Glass" }
			)
			piece(
				"Toit",
				{ 3.7, 0.3, 3.4 },
				{ 0.2, 3.5, 0.8 },
				couleur,
				{ rep = rep, a = { 5, 4, -10 }, mat = "CorrodedMetal" }
			)
			for _, zr in { -2.6, 2.6 } do
				piece(
					"Roues",
					{ 4.4, 1.7, 1.7 },
					{ 0, 0.85, zr },
					rgb(26, 26, 32),
					{ rep = rep, axe = "X", mat = "SmoothPlastic" }
				)
			end
			return rep
		end
		voiture(-20, -41.6, 82, rgb(172, 66, 58))
		voiture(4, -42.4, 104, rgb(70, 112, 150), 6)
		voiture(0, 41.8, 96, rgb(206, 160, 66))
		voiture(-28, 42.4, 70, rgb(96, 128, 96), -8)
		voiture(53, 20, 14, rgb(150, 150, 164))
		voiture(-53.4, -14, 170, rgb(70, 112, 150), 5)
		local phare = voiture(30, -42, 60, rgb(176, 104, 54)) -- un phare encore allumé
		piece("Phare", { 0.9, 0.5, 0.2 }, { 1.2, 1.7, -4.3 }, rgb(255, 236, 190), { rep = phare, mat = "Neon" })
		-- Barrières de béton au ras de la zone, décalées et penchées, avec des trous.
		local function barriere(x, z, lacet)
			local a = { 0, lacet + hasard(-7, 7), hasard(-4, 4) }
			piece(
				"Barriere",
				{ 6.4, 2.6, 1.3 },
				{ x, hasard(1.05, 1.25), z },
				varier(rgb(140, 142, 156), 0.1),
				{ a = a, mat = "Concrete" }
			)
			if math.random() < 0.4 then
				local rep = R.CFrame.new(x, 1.7, z) * angles(a)
				piece(
					"Bande",
					{ 5, 0.7, 1.4 },
					{ 0, 0, 0 },
					choix({ rgb(214, 84, 60), rgb(240, 190, 80) }),
					{ rep = rep }
				)
			end
		end
		for _, s in { -1, 1 } do
			for k = 0, 11 do
				if math.random() < 0.8 then
					barriere(-44 + 8 * k + hasard(-1, 1), s * hasard(37.6, 38.4), 0)
				end
			end
			for k = 0, 7 do
				local z = -31 + 8.8 * k
				if (s > 0 or math.abs(z - entree.z) > 9) and math.random() < 0.8 then
					barriere(s * hasard(49.6, 50.4), z, 90)
				end
			end
		end
		T.dossier("Gravats")
		for _, t in
			{
				{ -50, -44, 6, 4 },
				{ -44, 46, 6, 3.5 },
				{ 51, 46, 6, 4.5 },
				{ 52, -40, 6, 4 },
				{ 1, 46, 5, 2.5 },
				{ -14, -46, 5, 3 },
				{ 32, -46, 5, 2.6 },
				{ -54, 10, 4.5, 3 },
			}
		do
			T.tas(t[1], t[2], t[3], t[4], 6, varier(rgb(84, 86, 100), 0.1), "Slate", GRAVATS, 3)
		end
		for _, c in { { -46, -38.4 }, { 18, 39 }, { 20.4, 39.8 }, { 49.8, 29 }, { -9, -39 } } do
			T.objet("Cone", c[1], 0, c[2], rgb(255, 255, 255), hasard(0.95, 1.2))
		end
		for _, c in { { 45, -40.6 }, { 47.4, -41.6 }, { -49.8, -24 }, { 8, 41 } } do
			T.objet("Baril", c[1], 0, c[2], rgb(150, 160, 190), hasard(0.95, 1.15))
		end
		-- Fils électriques arrachés entre les toits, un feu dans une ruine, des étincelles.
		T.cable({ -57, 26, -37 }, { -33, 27, -51 }, 5, 0.3, rgb(20, 20, 30), 5)
		T.cable({ 21, 32, 50 }, { 59, 30, 40 }, 6, 0.3, rgb(20, 20, 30), 5)
		local foyer = piece(
			"Foyer",
			{ 5, 0.6, 4 },
			{ 61, 18.6, 8 },
			rgb(255, 120, 50),
			{ mat = "Neon", a = { 0, 12, 0 } }
		)
		T.lumiere(foyer, rgb(255, 130, 60), 32, 2.4)
		T.fumee(foyer, rgb(54, 50, 66), 13, 3)
		local toit = piece(
			"Gravat",
			{ 5, 1, 5 },
			{ -28, 31, -52 },
			rgb(60, 60, 76),
			{ a = { 8, 30, 0 }, mat = "Concrete" }
		)
		T.fumee(toit, rgb(48, 48, 68), 12, 2)
		local boitier = piece("Boitier", { 1.4, 2, 1 }, { -50.8, 22, -30 }, rgb(70, 74, 90))
		T.particules(boitier, "Etincelles", {
			Color = R.ColorSequence.new(rgb(190, 230, 255)),
			Size = R.NumberSequence.new(0.35, 0),
			Lifetime = R.NumberRange.new(0.5, 1),
			Rate = 7,
			Speed = R.NumberRange.new(4, 9),
			SpreadAngle = R.Vector2.new(70, 70),
			Acceleration = R.Vector3.new(0, -22, 0),
			LightEmission = 1,
		})
	end

	-- 3. Le noyau corrompu -----------------------------------------------------------------------------------------------
	do
		local T = terrain("noyau", 20261224)
		local piece = T.piece
		local BASALTE, ROCHE, NOIR = rgb(100, 82, 132), rgb(58, 44, 80), rgb(30, 20, 42)
		local MAGENTA, VIOLET, LAVE = rgb(226, 48, 246), rgb(128, 60, 240), rgb(255, 112, 32)
		local LAC = -9 -- dessus de la lave

		T.enveloppe({
			{ -4, rgb(150, 50, 40) },
			{ 8, rgb(104, 34, 70) },
			{ 22, rgb(70, 28, 86) },
			{ 42, rgb(44, 20, 70) },
			{ HAUT - 1, rgb(26, 12, 46) },
		}, rgb(20, 9, 36), true)
		T.sol({
			sol = BASALTE,
			matSol = "Slate",
			bord = MAGENTA,
			matBord = "Neon",
			chemin = rgb(196, 176, 222),
			matChemin = "Slate",
			fleche = rgb(255, 104, 30),
			matFleche = "Neon",
		})
		T.taches(30, 1.2, 4, function(x, z, r)
			local genre = math.random()
			if genre < 0.5 then -- basalte plus sombre ou plus clair
				local couleur = choix({ rgb(70, 54, 96), rgb(76, 60, 104), rgb(98, 80, 128) })
				piece(
					"Tache",
					{ 2 * r, PAS, 2 * r },
					{ x, PAS / 2, z },
					couleur,
					{ axe = "Y", mat = "Basalt", ombre = false }
				)
			elseif genre < 0.75 then -- plaque brisée
				local o = { a = { 0, hasard(0, 180), 0 }, mat = "Basalt", ombre = false }
				piece("Plaque", { r * 1.3, 2 * PAS, r * 0.8 }, { x, 0, z }, varier(ROCHE, 0.1), o)
			else -- veine éteinte : trois traits brisés, plus sombres que le bord du chemin
				local a = hasard(0, 360)
				local rep = R.CFrame.new(x, 0, z) * angles({ 0, a, 0 })
				for k = -1, 1 do
					local o = { rep = rep, a = { 0, k * 28, 0 }, mat = "Neon", ombre = false }
					piece(
						"Veine",
						{ r * 0.62, 2 * PAS, 0.2 },
						{ k * r * 0.56, 0, math.abs(k) * r * 0.12 },
						rgb(112, 44, 150),
						o
					)
				end
			end
		end)
		T.enceinte()
		T.base(rgb(250, 200, 60))
		for _, l in { { -32, 0 }, { 30, 0 } } do
			T.lueur(l[1], 28, l[2], rgb(206, 150, 255), 60, 1.6)
		end

		-- Le lac de lave et sa lueur, la roche sous la plaque.
		T.dossier("Lave")
		piece(
			"Lave",
			{ 2 * EX - 2, 2, 2 * EZ - 2 },
			{ 0, LAC - 1, 0 },
			rgb(255, 106, 34),
			{ mat = "CrackedLava", ombre = false }
		)
		piece("Culot", { 2 * ZX - 8, 8, 2 * ZZ - 8 }, { 0, -8, 0 }, ROCHE, { mat = "Basalt" })
		for k = 1, 26 do -- croûtes qui dérivent
			local s, long = choix({ -1, 1 }), math.random() < 0.6
			local d = hasard(3, 8)
			local x = if long then hasard(-70, 70) else s * hasard(54, 72)
			local z = if long then s * hasard(42, 60) else hasard(-50, 50)
			local h = 0.3 + 0.06 * k -- chacune à sa hauteur
			piece("Croute", { d, h, d * 0.8 }, { x, LAC + h / 2 - 0.1, z }, varier(NOIR, 0.2), {
				a = { 0, hasard(0, 180), 0 },
				mat = "Basalt",
			})
		end
		local BRAISES = {
			Color = R.ColorSequence.new(rgb(255, 190, 90), rgb(255, 60, 20)),
			Size = R.NumberSequence.new(0.5, 0),
			Lifetime = R.NumberRange.new(4, 7),
			Rate = 7,
			Speed = R.NumberRange.new(3, 6),
			SpreadAngle = R.Vector2.new(20, 20),
			LightEmission = 1,
		}
		for _, c in { { 0, 52, 110, 18 }, { 0, -52, 110, 18 }, { -64, 0, 18, 70 }, { 64, 0, 18, 70 } } do
			local ilot = piece("Bulle", { c[3] * 0.1, 0.6, c[4] * 0.1 }, { c[1], LAC + 0.2, c[2] }, rgb(255, 170, 70), {
				mat = "Neon",
				a = { 0, hasard(10, 60), 0 },
			})
			T.lumiere(ilot, LAVE, 50, 2.6)
			T.particules(ilot, "Braises", BRAISES)
		end

		-- Portail : un anneau de roche et une membrane qui luit, au bout d'une passerelle.
		T.dossier(NOMS.portailTD, "Model")
		local entree = T.plan.chemin[1]
		local P = R.CFrame.new(-ZX, 0, entree.z)
		piece("Passerelle", { 10, 2, 9.4 }, { -5, -1, 0 }, ROCHE, { rep = P, mat = "Basalt" })
		piece("Voile", { 10, 0.15, 6.6 }, { -5, 0.075, 0 }, rgb(196, 176, 222), { rep = P, mat = "Slate" })
		local membrane = piece(
			"Membrane",
			{ 0.4, 11, 11 },
			{ -7, 5.4, 0 },
			MAGENTA,
			{ rep = P, axe = "X", mat = "Neon", tr = 0.3 }
		)
		piece("Oeil", { 0.6, 5.5, 5.5 }, { -6.9, 5.4, 0 }, ROUGE, { rep = P, axe = "X", mat = "Neon" })
		T.lumiere(membrane, rgb(255, 60, 160), 28, 2.8)
		T.particules(membrane, "Vortex", {
			Color = R.ColorSequence.new(MAGENTA, ROUGE),
			Size = R.NumberSequence.new(0.9, 0),
			Lifetime = R.NumberRange.new(0.8, 1.5),
			Rate = 10,
			Speed = R.NumberRange.new(2, 5),
			SpreadAngle = R.Vector2.new(180, 180),
			LightEmission = 1,
		})
		for k = 0, 9 do
			local a = math.rad(36 * k)
			local rep = P * R.CFrame.new(-7, 5.4, 0) * R.CFrame.Angles(a, 0, 0)
			piece(
				"Anneau",
				{ 3, 2.6, 4.8 },
				{ 0, 6.8, 0 },
				varier(ROCHE, 0.15),
				{ rep = rep, mat = "Basalt", a = { 0, 0, hasard(-6, 6) } }
			)
			if k % 2 == 0 then
				piece(
					"Epine",
					{ 1.4, hasard(3, 6), 1.8 },
					{ 0, 9.6, 0 },
					varier(NOIR),
					{ rep = rep, biseau = true, mat = "Basalt" }
				)
			else
				piece("Rune", { 0.3, 0.7, 2.2 }, { 1.6, 6.8, 0 }, LAVE, { rep = rep, mat = "Neon" })
			end
		end

		-- Le cœur : une sphère qui bat (halo en particules, une par seconde), serrée dans une cage de griffes, tenue par des
		-- câbles qui plongent dans la lave et la roche. Face aux joueurs qui arrivent.
		T.dossier("Coeur")
		local CX, CY, CZ = 2, 27, 57
		local coeur = piece("Coeur", { 15, 15, 15 }, { CX, CY, CZ }, rgb(255, 60, 120), { boule = true, mat = "Neon" })
		T.lumiere(coeur, rgb(255, 70, 170), 60, 3.4)
		T.particules(coeur, "Battement", {
			Texture = "rbxasset://textures/particles/smoke_main.dds",
			Color = R.ColorSequence.new(rgb(255, 90, 170), VIOLET),
			Size = R.NumberSequence.new(14, 30),
			Transparency = R.NumberSequence.new(0.35, 1),
			Lifetime = R.NumberRange.new(1.1),
			Rate = 0.9,
			Speed = R.NumberRange.new(0),
			LockedToPart = true,
			LightEmission = 1,
			ZOffset = 6,
		})
		for k = 0, 7 do -- griffes : deux pans par méridien, ouverts vers la zone
			local a = 45 * k + 22
			local rep = R.CFrame.new(CX, CY, CZ) * R.CFrame.Angles(0, 0, math.rad(a))
			piece(
				"Griffe",
				{ 2.4, 7, 9 },
				{ 0, 8.6, 0.5 },
				varier(NOIR, 0.2),
				{ rep = rep, a = { 8, 0, 0 }, mat = "Basalt" }
			)
			piece("Griffe", { 1.8, 6.5, 2.4 }, { 0, 5.8, -5.6 }, varier(ROCHE, 0.2), {
				rep = rep,
				a = { -58, 0, 0 },
				biseau = true,
				mat = "Basalt",
			})
		end
		for k = 0, 3 do -- veines sur le cœur
			local rep = R.CFrame.new(CX, CY, CZ) * R.CFrame.Angles(0, 0, math.rad(45 * k + 5))
			piece("Veine", { 0.8, 15.4, 15.4 }, { 0, 0, 0 }, rgb(120, 16, 70), { rep = rep, axe = "X", mat = "Slate" })
		end
		piece("Pilier", { 9, 32, 9 }, { CX, 2, CZ + 4 }, ROCHE, { axe = "Y", mat = "Basalt" })
		local GAINE = rgb(40, 28, 56)
		for _, c in
			{
				{ { -8, 27, 58 }, { -46, 46, 62 }, 8 },
				{ { 12, 27, 58 }, { 48, 50, 62 }, 8 },
				{ { -7, 22, 56 }, { -34, -8, 50 }, 6 },
				{ { 11, 22, 56 }, { 38, -8, 50 }, 6 },
				{ { -7, 32, 58 }, { -74, 40, 46 }, 14 },
				{ { 11, 32, 58 }, { 74, 38, 47 }, 14 },
			}
		do
			T.cable(c[1], c[2], c[3], 1.7, GAINE, 6, { mat = "Metal" })
		end
		for _, c in { { { -6, 20, 54 }, { -24, 0, 44 }, 5 }, { { 10, 20, 54 }, { 28, 0, 44 }, 5 } } do
			T.cable(c[1], c[2], c[3], 0.8, MAGENTA, 5, { mat = "Neon" }) -- la corruption qui coule vers la plaque
		end

		-- Cristaux : des éclats à deux pans qui sortent d'un socle de roche, par bouquets.
		T.dossier("Cristaux")
		local function cristal(x, y, z, h, l, penche, lacet, couleur, mat, tr)
			local rep = R.CFrame.new(x, y, z) * angles({ 0, lacet, 0 }) * angles({ penche, 0, 0 })
			for _, s in { -1, 1 } do
				piece("Cristal", { l, h, l * 0.5 }, { 0, h / 2, s * l * 0.25 }, couleur, {
					rep = rep,
					a = { 0, if s > 0 then 180 else 0, 0 },
					biseau = true,
					mat = mat,
					tr = tr,
				})
			end
		end
		local TEINTES = { VIOLET, MAGENTA, rgb(96, 52, 210), rgb(160, 80, 240) }
		local function bouquet(x, y, z, taille, nombre, eclaire)
			local tour0 = hasard(0, 360)
			for k = 1, nombre do
				local h = taille * (if k == 1 then 1 else hasard(0.4, 0.75))
				local a = tour0 + 360 * k / (nombre - 1)
				local d = if k == 1 then 0 else taille * 0.16
				local vif = k == 1 or math.random() < 0.3
				cristal(
					x + d * math.sin(math.rad(a)),
					y - 0.5,
					z + d * math.cos(math.rad(a)),
					h,
					h * hasard(0.2, 0.28),
					if k == 1 then hasard(-8, 8) else hasard(18, 38),
					a,
					varier(choix(TEINTES), 0.1),
					if vif then "Neon" else "Glass",
					if vif then 0 else 0.15
				)
			end
			if eclaire then
				local pied = piece(
					"Socle",
					{ taille * 0.5, 1, taille * 0.5 },
					{ x, y, z },
					ROCHE,
					{ axe = "Y", mat = "Basalt" }
				)
				T.lumiere(pied, VIOLET, 30, 2)
			end
		end
		-- Îlots dans la lave, chacun avec son bouquet.
		for i, c in
			{
				{ -62, -48, 11, 9, 17 },
				{ -30, -54, 9, 7, 13 },
				{ 4, -55, 10, 8, 16 },
				{ 36, -53, 9, 7, 12 },
				{ 62, -42, 11, 9, 18 },
				{ 64, -8, 9, 8, 13 },
				{ 63, 24, 10, 9, 16 },
				{ -64, 4, 10, 8, 15 },
				{ -62, 34, 10, 9, 17 },
				{ -38, 54, 8, 7, 11 },
				{ 42, 54, 8, 7, 11 },
			}
		do
			T.tas(c[1], c[2], c[3], c[4], 3, varier(ROCHE, 0.12), "Basalt", { ROCHE, NOIR }, 5, LAC - 1, true)
			bouquet(c[1], LAC + c[4] - 2, c[2], c[5], 4, i % 2 == 1)
		end
		-- Bord de la plaque : dents de basalte et petits cristaux, plus bas que le regard, jamais alignés.
		T.dossier("Bord")
		local function bord(x, z)
			if math.random() < 0.3 then
				cristal(
					x,
					-0.4,
					z,
					hasard(2, 4.2),
					hasard(0.8, 1.3),
					hasard(-18, 18),
					hasard(0, 360),
					varier(choix(TEINTES)),
					"Neon"
				)
			else
				local h = hasard(3, 7)
				piece("Dent", { hasard(2.5, 5), h, hasard(2, 3.4) }, { x, h / 2 - 3, z }, varier(ROCHE, 0.25), {
					biseau = math.random() < 0.6,
					a = { hasard(-8, 8), hasard(0, 360), hasard(-8, 8) },
					mat = "Basalt",
				})
			end
		end
		for _, s in { -1, 1 } do
			local x = -ZX
			while x < ZX do
				bord(x, s * (ZZ + hasard(3.8, 4.8)))
				x += hasard(3.4, 6)
			end
			local z = -ZZ
			while z < ZZ do
				if s > 0 or math.abs(z - entree.z) > 10 then
					bord(s * (ZX + hasard(3.8, 4.8)), z)
				end
				z += hasard(3.4, 6)
			end
		end

		-- La caverne : colonnes de basalte et pics au loin, stalactites.
		T.dossier("Horizon")
		for _, s in { -1, 1 } do
			for rang = 0, 1 do -- pics serrés, le rang du fond plus haut et plus rouge de la lueur du lac
				local teinte = if rang == 0 then rgb(40, 22, 58) else rgb(66, 28, 74)
				for k = 0, 6 do
					local place = -66 + 22 * k + 11 * rang + hasard(-5, 5)
					local h = hasard(24, 40) + 14 * rang
					T.pic("Pic", "z", s, place, hasard(14, 24), h, LAC, 7 - 5 * rang, varier(teinte, 0.15), "Basalt")
				end
				for k = 0, 5 do
					local place = -54 + 22 * k + 11 * rang + hasard(-5, 5)
					local h = hasard(24, 40) + 14 * rang
					T.pic("Pic", "x", s, place, hasard(14, 24), h, LAC, 7 - 5 * rang, varier(teinte, 0.15), "Basalt")
				end
			end
		end
		for _ = 1, 18 do
			local s, long = choix({ -1, 1 }), math.random() < 0.6
			local h = hasard(8, 24)
			local x = if long then hasard(-70, 70) else s * hasard(56, 70)
			local z = if long then s * hasard(46, 58) else hasard(-44, 44)
			piece(
				"Stalactite",
				{ hasard(3, 7), h, hasard(3, 6) },
				{ x, HAUT - 1 - h / 2, z },
				varier(rgb(44, 22, 62), 0.2),
				{
					biseau = true,
					a = { 180, hasard(0, 360), 0 },
					mat = "Basalt",
				}
			)
		end
		for _, c in
			{
				{ -55, 43, 1.3 },
				{ 55, 43, 1.4 },
				{ 54, -41, 1.2 },
				{ -20, -45, 1.1 },
				{ 24, 45, 1 },
				{ -56, 14, 1 },
			}
		do
			T.objet("Rocher", c[1], -2, c[2], rgb(110, 84, 140), c[3])
		end
	end

	return racine
end
