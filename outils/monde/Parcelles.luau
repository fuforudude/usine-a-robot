-- Construction des 6 parcelles : dalle, tapis, vente, enseigne, un bouton par achat à acheter, un bâtiment par achat.
-- Toutes les positions viennent de Disposition et l'ordre de Reglages.ACHATS (parcours stable : génération déterministe).
--
-- Reçoit R (constructeurs Roblox), Disposition et Reglages : outils/monde/generer.luau les charge dans Lune ; pour un
-- aperçu dans Studio, passer require(ReplicatedStorage.Partage.Disposition) et …Reglages.
--
-- Dans chaque bâtiment, les coordonnées sont celles de son repère : origine au centre de la base, avant vers -Z.
-- Trois familles, reconnaissables de loin : générateur = corps trapu et bec au-dessus du tapis ; améliorateur = portique ;
-- décor = silhouette propre. Corps pleins : un bâtiment qui apparaît sur un joueur le repousse, il ne l'enferme pas.
return function(R, Disposition, Reglages)
	local NOMS, ATTRIBUTS, TAGS = Disposition.NOMS, Disposition.ATTRIBUTS, Disposition.TAGS
	local MATERIAU, FORME = R.Enum.Material, R.Enum.PartType

	local function rgb(r, v, b)
		return R.Color3.fromRGB(r, v, b)
	end

	local SOMBRE, ACIER, BLANC = rgb(52, 58, 70), rgb(150, 160, 172), rgb(240, 242, 245)
	local ROUGE, ORANGE, JAUNE = rgb(226, 72, 66), rgb(245, 140, 50), rgb(250, 200, 60)
	local VERT, CYAN, BLEU = rgb(88, 190, 98), rgb(80, 210, 230), rgb(62, 128, 220)
	local VIOLET, ROSE, OR = rgb(145, 95, 215), rgb(240, 120, 175), rgb(255, 190, 40)
	local CARTON, BRIQUE, VERRE = rgb(196, 148, 96), rgb(176, 92, 74), rgb(150, 210, 240)

	-- Couleur de chaque parcelle (enseigne, rails du tapis, vente, portail, murs).
	local ACCENTS = { ROUGE, BLEU, VERT, ORANGE, VIOLET, CYAN }
	local COULEUR_BOUTON = { generateur = VERT, ameliorateur = JAUNE, decor = CYAN, etage = VIOLET, arme = ROUGE }

	-- Une pièce du repère donné. options : axe ("X", "Y", "Z" : cylindre, taille donnée telle qu'on la voit), boule, biseau,
	-- angles (degrés), materiau, transparence, reflet, traversable.
	local function piece(parent, repere, nom, taille, centre, couleur, options)
		local o = options or {}
		local p = R.Instance.new(if o.biseau then "WedgePart" else "Part")
		p.Name = nom
		local a = o.angles or { 0, 0, 0 }
		local cf = repere
			* R.CFrame.new(centre[1], centre[2], centre[3])
			* R.CFrame.Angles(math.rad(a[1]), math.rad(a[2]), math.rad(a[3]))
		local x, y, z = taille[1], taille[2], taille[3]
		if o.axe then
			p.Shape = FORME.Cylinder -- l'axe d'un cylindre Roblox est son X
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
		p.CanCollide = not o.traversable
		p.CanQuery = not o.traversable
		p.CastShadow = not o.traversable
		p.Material = o.materiau or MATERIAU.Metal -- métal peint : le style cartoon de la passe de détail
		p.Color = couleur
		p.Transparency = o.transparence or 0
		p.Reflectance = o.reflet or 0
		p.TopSurface = R.Enum.SurfaceType.Smooth
		p.BottomSurface = R.Enum.SurfaceType.Smooth
		p.Parent = parent
		return p
	end

	local function nouveau(classe, nom, parent)
		local instance = R.Instance.new(classe)
		instance.Name = nom
		instance.Parent = parent
		return instance
	end

	local function repereDe(emplacement)
		local p = emplacement.position
		return R.CFrame.new(p.x, p.y, p.z) * R.CFrame.Angles(0, math.rad(emplacement.lacet), 0)
	end

	local NEON = { materiau = MATERIAU.Neon, traversable = true }
	local PEINTURE = { materiau = MATERIAU.SmoothPlastic, traversable = true } -- bandes peintes, sans relief

	-- Le tapis que construit tapis() : celui du bas, ou celui d'un étage le temps de tapisEtage (repère relevé au plancher,
	-- dessus relatif à lui). Passé ainsi et non en paramètre pour ne pas toucher aux lignes du tapis voisines des flèches.
	local planTapis = Disposition.TAPIS

	-- Bloc aux arêtes verticales arrondies (cartoon) : deux blocs croisés et quatre colonnes rondes, même encombrement.
	local function blocArrondi(poser, nom, taille, centre, couleur, rayon)
		local x, y, z = taille[1], taille[2], taille[3]
		poser(nom, { x - 2 * rayon, y, z }, centre, couleur)
		poser(nom, { x, y, z - 2 * rayon }, centre, couleur)
		for _, sx in { -1, 1 } do
			for _, sz in { -1, 1 } do
				local c = { centre[1] + sx * (x / 2 - rayon), centre[2], centre[3] + sz * (z / 2 - rayon) }
				poser("Arrondi", { 2 * rayon, y, 2 * rayon }, c, couleur, { axe = "Y" })
			end
		end
	end

	-- Engrenage debout, face à Z, de rayon inférieur à 0,52 x diametre.
	local function engrenage(poser, centre, diametre, epaisseur, couleur)
		for i = 0, 2 do
			local dents = { diametre, diametre * 0.24, epaisseur * 0.8 }
			poser("Dents", dents, centre, couleur, { angles = { 0, 0, 60 * i }, traversable = true })
		end
		local disque = { diametre * 0.78, diametre * 0.78, epaisseur }
		poser("Disque", disque, centre, couleur, { axe = "Z", traversable = true })
		local moyeu = { diametre * 0.3, diametre * 0.3, epaisseur * 1.4 }
		poser("Moyeu", moyeu, centre, SOMBRE, { axe = "Z", traversable = true })
	end

	-- Générateurs : x et z de -4 à 4, y de 0 à 10. Le corps va jusqu'à y = 5,4 ; chacun a sa machine au-dessus. ----------

	local COULEUR_GENERATEUR = {
		presse_boulons = ORANGE,
		presse_engrenages = JAUNE,
		atelier_cables = ROUGE,
		atelier_moteurs = BLEU,
		atelier_batteries = VERT,
		atelier_capteurs = CYAN,
		atelier_bras = VIOLET,
		atelier_chassis = ACIER,
		atelier_cerveaux = ROSE,
		chaine_robots = OR,
		-- Étage 1 : teintes plus profondes, métal plus noble (un cran au-dessus du bas).
		atelier_drones = rgb(60, 180, 160),
		atelier_androides = rgb(205, 210, 220),
		atelier_mechas = rgb(200, 60, 40),
		atelier_titans = rgb(40, 70, 140),
		forge_colosses = rgb(48, 44, 52),
		-- Étage 2 : palette néon, propre à l'étage (magenta, émeraude, ivoire, cuivre, bleu abysse).
		atelier_cyborgs = rgb(215, 70, 150),
		atelier_sentinelles = rgb(40, 180, 130),
		atelier_gardiens = rgb(235, 225, 200),
		fonderie_geants = rgb(190, 105, 60),
		forge_leviathans = rgb(24, 70, 120),
		-- Usines ajoutées (spec 2026-12-17-armes-etages) : couleurs de leurs robots.
		atelier_automates = rgb(200, 160, 70),
		atelier_exosquelettes = ORANGE,
		atelier_golems = rgb(120, 118, 112),
		forge_goliaths = rgb(80, 95, 115),
		atelier_mastodontes = rgb(90, 80, 100),
		atelier_behemoths = rgb(40, 90, 60),
		atelier_hydres = rgb(30, 150, 150),
		forge_dragons = rgb(110, 30, 60),
	}

	local machines = {}

	function machines.presse_boulons(poser)
		for _, x in { -2.6, 2.6 } do
			poser("Colonne", { 0.8, 3.6, 0.8 }, { x, 7.2, 0.6 }, ACIER)
		end
		poser("Traverse", { 6.4, 1, 2.6 }, { 0, 9.4, 0.6 }, SOMBRE)
		poser("Piston", { 2.2, 3.2, 2.2 }, { 0, 7.4, 0.6 }, ACIER, { axe = "Y" })
	end

	function machines.presse_engrenages(poser)
		engrenage(poser, { 0, 7.7, 0.6 }, 4.4, 1.4, ACIER)
	end

	function machines.atelier_cables(poser)
		poser("Cable", { 4.4, 3.2, 3.2 }, { 0, 7.6, 0.6 }, ORANGE, { axe = "X" })
		for _, x in { -2.3, 2.3 } do
			poser("Joue", { 0.6, 4.4, 4.4 }, { x, 7.6, 0.6 }, SOMBRE, { axe = "X" })
		end
	end

	function machines.atelier_moteurs(poser)
		poser("Carter", { 5, 1.2, 4 }, { 0, 6, 0.6 }, SOMBRE)
		for _, sens in { -1, 1 } do
			local options = { axe = "Y", angles = { 0, 0, -35 * sens } }
			poser("Cylindre", { 2, 3.6, 2 }, { 1.7 * sens, 7.6, 0.6 }, ACIER, options)
		end
	end

	function machines.atelier_batteries(poser)
		for _, x in { -1.5, 1.5 } do
			poser("Pile", { 2.4, 3.4, 2.4 }, { x, 7.1, 0.6 }, SOMBRE, { axe = "Y" })
			poser("Borne", { 1.1, 0.8, 1.1 }, { x, 9.2, 0.6 }, VERT, { axe = "Y", materiau = MATERIAU.Neon })
		end
	end

	function machines.atelier_capteurs(poser)
		poser("Pied", { 1.2, 1.4, 1.2 }, { 0, 6.1, 0.6 }, SOMBRE, { axe = "Y" })
		poser("Globe", { 3.6, 3.6, 3.6 }, { 0, 8.1, 0.6 }, BLANC, { boule = true })
		local pupille = { boule = true, materiau = MATERIAU.Neon, traversable = true }
		poser("Pupille", { 1.8, 1.8, 1.8 }, { 0, 8.1, -0.5 }, CYAN, pupille)
	end

	function machines.atelier_bras(poser)
		poser("Pivot", { 3, 1, 3 }, { 0, 5.9, 1.6 }, SOMBRE, { axe = "Y" })
		poser("Bras", { 1, 3.4, 1 }, { 0, 7.6, 1.8 }, ORANGE, { angles = { 12, 0, 0 } })
		poser("AvantBras", { 0.9, 0.9, 4.4 }, { 0, 9, 0 }, ORANGE, { angles = { -8, 0, 0 } })
		poser("Pince", { 2, 1.2, 0.6 }, { 0, 8.5, -2.4 }, SOMBRE)
	end

	function machines.atelier_chassis(poser)
		poser("Bassin", { 2.4, 1, 1.6 }, { 0, 5.9, 0.6 }, SOMBRE)
		poser("Torse", { 4, 2.8, 2.2 }, { 0, 7.8, 0.6 }, BLANC)
		poser("Epaules", { 7, 1.4, 1.4 }, { 0, 8.9, 0.6 }, SOMBRE, { axe = "X" })
		poser("Coeur", { 1.4, 1.4, 2.6 }, { 0, 7.5, 0.6 }, CYAN, { axe = "Z", materiau = MATERIAU.Neon })
	end

	function machines.atelier_cerveaux(poser)
		poser("Collier", { 4, 0.8, 4 }, { 0, 5.8, 0.6 }, SOMBRE, { axe = "Y" })
		poser("Cerveau", { 2.6, 2.6, 2.6 }, { 0, 7.7, 0.6 }, ROSE, { boule = true, materiau = MATERIAU.Neon })
		local bocal = { boule = true, transparence = 0.6, traversable = true }
		poser("Bocal", { 4.4, 4.4, 4.4 }, { 0, 7.7, 0.6 }, VERRE, bocal)
	end

	function machines.chaine_robots(poser)
		poser("Torse", { 3.4, 2, 2 }, { 0, 6.4, 0.6 }, BLANC)
		poser("Tete", { 2.6, 1.6, 2 }, { 0, 8.3, 0.6 }, BLEU)
		poser("Yeux", { 1.8, 0.4, 0.2 }, { 0, 8.5, -0.45 }, CYAN, NEON)
		poser("Antenne", { 0.3, 0.9, 0.3 }, { 0, 9.5, 0.6 }, ROUGE, { axe = "Y", traversable = true })
		for _, x in { -2.3, 2.3 } do
			poser("Bras", { 0.9, 2.4, 0.9 }, { x, 6.7, 0.6 }, BLEU)
		end
	end

	-- Étage 1 : un drone posé sur son mât, un buste d'androïde, une tourelle à deux canons, un poing géant, un four.
	function machines.atelier_drones(poser)
		poser("Mat", { 0.6, 1.6, 0.6 }, { 0, 6.6, 0.6 }, SOMBRE, { axe = "Y" })
		poser("Drone", { 3.4, 0.8, 3.4 }, { 0, 7.8, 0.6 }, JAUNE)
		poser("Oeil", { 1.4, 0.4, 0.2 }, { 0, 7.8, -1.2 }, CYAN, NEON)
		for _, sx in { -1, 1 } do
			for _, sz in { -1, 1 } do
				local rotor = { axe = "Y", traversable = true }
				poser("Rotor", { 1.8, 0.2, 1.8 }, { 1.9 * sx, 8.4, 0.6 + 1.9 * sz }, SOMBRE, rotor)
			end
		end
	end

	function machines.atelier_androides(poser)
		poser("Cou", { 1.2, 1, 1.2 }, { 0, 6.1, 0.6 }, SOMBRE, { axe = "Y" })
		poser("Tete", { 2.8, 3, 2.6 }, { 0, 8.1, 0.6 }, rgb(205, 210, 220))
		poser("Visiere", { 2.2, 0.7, 0.2 }, { 0, 8.4, -0.75 }, VIOLET, NEON)
		for _, x in { -1.55, 1.55 } do
			poser("Oreille", { 0.4, 1.4, 1.4 }, { x, 8.1, 0.6 }, VIOLET, { axe = "X" })
		end
	end

	function machines.atelier_mechas(poser)
		poser("Tourelle", { 3.6, 1.4, 3.6 }, { 0, 6.3, 0.6 }, SOMBRE, { axe = "Y" })
		poser("Blindage", { 4, 1.8, 2.8 }, { 0, 7.9, 1.2 }, rgb(200, 60, 40))
		for _, x in { -0.9, 0.9 } do
			poser("Canon", { 0.8, 0.8, 4 }, { x, 7.6, -0.6 }, SOMBRE, { axe = "Z" })
		end
	end

	function machines.atelier_titans(poser)
		poser("Poignet", { 2.4, 1.6, 2.4 }, { 0, 6.4, 0.6 }, SOMBRE, { axe = "Y" })
		poser("Poing", { 3.6, 2.6, 3 }, { 0, 8.4, 0.6 }, OR)
		poser("Pouce", { 1, 1.6, 1.2 }, { -2.3, 8.2, 0.2 }, OR)
		for i = 0, 2 do
			poser("Phalange", { 0.25, 0.6, 3.1 }, { -1.2 + 1.2 * i, 8.5, 0.6 }, SOMBRE, { traversable = true })
		end
	end

	function machines.forge_colosses(poser)
		poser("Four", { 5, 3.4, 4.4 }, { 0, 7.5, 0.6 }, BRIQUE, { materiau = MATERIAU.Brick })
		poser("Gueule", { 2.6, 1.6, 0.2 }, { 0, 7.2, -1.65 }, ORANGE, NEON)
		poser("Chapeau", { 5.6, 0.6, 5 }, { 0, 9.5, 0.6 }, SOMBRE)
	end

	-- Étage 2 : une tête de cyborg mi-chrome, une parabole de guet, un bouclier et sa lance, un creuset qui coule, un
	-- serpent de mer qui sort de ses anneaux.
	function machines.atelier_cyborgs(poser)
		poser("Cou", { 1.2, 1, 1.2 }, { 0, 6.3, 0.6 }, SOMBRE, { axe = "Y" })
		poser("Crane", { 3, 3, 2.6 }, { 0, 8.3, 0.6 }, rgb(215, 70, 150))
		poser("Demi", { 1.6, 3.2, 2.8 }, { 0.8, 8.3, 0.6 }, rgb(205, 212, 222), { reflet = 0.3 })
		poser("OeilRouge", { 0.8, 0.8, 0.2 }, { 0.8, 8.6, -0.85 }, ROUGE, NEON)
		poser("Oeil", { 0.6, 0.6, 0.2 }, { -0.75, 8.6, -0.75 }, CYAN, NEON)
	end

	function machines.atelier_sentinelles(poser)
		poser("Mat", { 0.8, 2, 0.8 }, { 0, 6.8, 0.6 }, SOMBRE, { axe = "Y" })
		poser("Parabole", { 3.8, 3.8, 0.4 }, { 0, 8.1, 1.2 }, BLANC, { axe = "Z", angles = { 20, 0, 0 } })
		poser(
			"Oeil",
			{ 1.1, 1.1, 1.1 },
			{ 0, 8.1, 0.55 },
			rgb(150, 255, 120),
			{ boule = true, materiau = MATERIAU.Neon }
		)
		poser("Cornet", { 0.3, 0.3, 1.6 }, { 0, 8.1, -0.4 }, SOMBRE, { axe = "Z", traversable = true })
	end

	function machines.atelier_gardiens(poser)
		poser("Bordure", { 4.6, 4.2, 0.4 }, { 0, 7.9, 0.8 }, OR)
		poser("Bouclier", { 4.2, 3.8, 0.6 }, { 0, 7.9, 0.5 }, rgb(70, 95, 180))
		poser("Umbo", { 1.2, 1.2, 1.2 }, { 0, 7.9, 0.2 }, OR, { boule = true, reflet = 0.2 })
		poser("Lance", { 0.3, 3.6, 0.3 }, { 2.7, 7.6, 0.6 }, ACIER, { axe = "Y" })
		poser("Pointe", { 0.5, 0.6, 0.5 }, { 2.7, 9.7, 0.6 }, OR, { angles = { 0, 45, 0 } })
	end

	function machines.fonderie_geants(poser)
		for _, x in { -2.6, 2.6 } do
			poser("Montant", { 0.6, 3.6, 0.6 }, { x, 7.6, 0.6 }, SOMBRE)
		end
		poser("Axe", { 5.8, 0.5, 0.5 }, { 0, 9.1, 0.6 }, ACIER, { axe = "X" })
		poser("Creuset", { 3, 2.8, 3 }, { 0, 7.9, 0.8 }, rgb(70, 55, 45), { axe = "Y", angles = { -25, 0, 0 } })
		poser("Coulee", { 0.6, 2.7, 0.6 }, { 0, 7.15, -1.4 }, ORANGE, NEON)
	end

	function machines.forge_leviathans(poser)
		local abysse, nageoire = rgb(24, 70, 120), rgb(40, 170, 180)
		poser("Anneau", { 2.6, 1.4, 1.4 }, { -1.3, 6.5, 1.8 }, abysse, { axe = "X" })
		poser("Anneau", { 2.6, 1.4, 1.4 }, { 1.3, 6.5, -0.6 }, abysse, { axe = "X" })
		poser("Cou", { 1.1, 2.6, 1.1 }, { 0.2, 7.9, 0.6 }, abysse, { axe = "Y", angles = { 0, 0, 12 } })
		poser("Tete", { 2, 1.1, 2.6 }, { -0.1, 9.3, 0.1 }, abysse)
		poser("Oeil", { 1.6, 0.3, 0.2 }, { -0.1, 9.5, -1.25 }, CYAN, NEON)
		poser("Nageoire", { 0.3, 1.6, 1.6 }, { 0.3, 8.4, 1.6 }, nageoire, { angles = { 35, 0, 0 } })
	end

	-- Usines ajoutées à l'étage 1 (spec 2026-12-17-armes-etages) : un cadran d'horloge et sa clé, un exosquelette vide
	-- dans son cadre, des blocs de pierre runique, une enclume et son marteau.
	function machines.atelier_automates(poser)
		local laiton = rgb(200, 160, 70)
		poser("Cadran", { 3.8, 3.8, 0.6 }, { 0, 8, 0.6 }, laiton, { axe = "Z", materiau = MATERIAU.Foil })
		poser("Face", { 3.2, 3.2, 0.1 }, { 0, 8, 0.25 }, BLANC, { axe = "Z" })
		poser("Aiguille", { 0.25, 1.4, 0.1 }, { 0, 8.5, 0.15 }, SOMBRE, { angles = { 0, 0, -30 } })
		poser("Cle", { 1.6, 0.5, 0.5 }, { 2.6, 8, 0.6 }, CUIVRE, { axe = "X" })
	end

	function machines.atelier_exosquelettes(poser)
		for _, x in { -2.4, 2.4 } do
			poser("Montant", { 0.5, 4, 0.5 }, { x, 7.8, 1.6 }, SOMBRE)
		end
		poser("Torse", { 2.4, 2.2, 1.4 }, { 0, 7.7, 0.6 }, ORANGE)
		poser("Casque", { 1.4, 1.2, 1.4 }, { 0, 9.3, 0.6 }, ORANGE)
		poser("Visiere", { 1, 0.35, 0.1 }, { 0, 9.35, -0.15 }, JAUNE, NEON)
	end

	function machines.atelier_golems(poser)
		local roche = { materiau = MATERIAU.Slate }
		poser("Bloc", { 3.6, 2, 3 }, { 0, 6.8, 0.6 }, rgb(120, 118, 112), roche)
		poser(
			"Bloc",
			{ 2.4, 1.8, 2.2 },
			{ 0.3, 8.7, 0.6 },
			rgb(95, 92, 88),
			{ materiau = MATERIAU.Slate, angles = { 0, 20, 0 } }
		)
		poser("Rune", { 1.4, 0.4, 0.1 }, { 0, 6.9, -0.95 }, rgb(110, 255, 140), NEON)
	end

	function machines.forge_goliaths(poser)
		poser("Enclume", { 4, 1.4, 2.4 }, { 0, 6.5, 0.6 }, SOMBRE)
		poser("Table", { 4.6, 0.6, 2 }, { 0, 7.5, 0.6 }, rgb(80, 95, 115))
		poser("Manche", { 0.35, 3, 0.35 }, { 1.4, 8.5, 0.6 }, CUIVRE, { axe = "Y", angles = { 0, 0, 35 } })
		poser("Marteau", { 1.6, 1, 1 }, { 0.6, 9.1, 0.6 }, SOMBRE, { angles = { 0, 0, 35 } })
	end

	-- Usines ajoutées à l'étage 2 : un crâne à défenses, une corne géante, trois cous dressés, un œuf de dragon en
	-- flammes.
	function machines.atelier_mastodontes(poser)
		poser("Crane", { 3.4, 2.4, 2.6 }, { 0, 7, 0.8 }, rgb(90, 80, 100))
		for _, x in { -1.2, 1.2 } do
			local defense = { axe = "Z", angles = { 20, 0, 0 } }
			poser("Defense", { 0.5, 0.5, 3 }, { x, 7, -1.4 }, rgb(235, 225, 200), defense)
		end
	end

	function machines.atelier_behemoths(poser)
		poser("Plaque", { 4, 1.2, 3.4 }, { 0, 6.4, 0.6 }, rgb(40, 90, 60))
		poser("Corne", { 1.2, 3.4, 1.2 }, { 0, 8.1, 0.6 }, rgb(235, 225, 200), { axe = "Y", angles = { -15, 0, 0 } })
	end

	function machines.atelier_hydres(poser)
		for _, cou in { { -1.6, 15 }, { 0, 0 }, { 1.6, -15 } } do
			local options = { axe = "Y", angles = { 0, 0, cou[2] } }
			poser("Cou", { 0.9, 3.4, 0.9 }, { cou[1], 7.6, 0.6 }, rgb(30, 150, 150), options)
		end
		poser("Oeil", { 0.8, 0.3, 0.1 }, { 0, 9, 0.1 }, JAUNE, NEON)
	end

	function machines.forge_dragons(poser)
		poser("Nid", { 3.6, 0.8, 3.6 }, { 0, 6.2, 0.6 }, SOMBRE, { axe = "Y" })
		poser("Oeuf", { 2.4, 3, 2.4 }, { 0, 8, 0.6 }, rgb(110, 30, 60), { boule = true })
		poser("Flamme", { 2.8, 0.5, 2.8 }, { 0, 6.8, 0.6 }, ORANGE, { axe = "Y", materiau = MATERIAU.Neon })
	end

	local function generateur(id, poser)
		-- Deux dalles posées au sol, dessus à 0,4 (liseré jaune, un peu plus large) et 0,6 (tôle sombre) : jamais deux
		-- dessus à la même hauteur (controler.luau : couchesDistinctes).
		poser("Lisere", { 7.9, 0.4, 7.9 }, { 0, 0.2, 0 }, JAUNE, PEINTURE)
		poser("Socle", { 7.5, 0.6, 7.5 }, { 0, 0.3, 0 }, SOMBRE, { materiau = MATERIAU.DiamondPlate })
		blocArrondi(poser, "Corps", { 6.4, 4.8, 6 }, { 0, 3, 0.6 }, COULEUR_GENERATEUR[id], 0.7)
		poser("Couvercle", { 6.6, 0.4, 6.2 }, { 0, 5.6, 0.6 }, SOMBRE)
		-- Le bec va jusqu'à l'axe du tapis (z = -8), au-dessus de y = 4 ; on peut marcher au travers.
		poser("Bec", { 2.4, 1.2, 5.4 }, { 0, 4.7, -5 }, SOMBRE, { traversable = true })
		poser("Hublot", { 4, 1.4, 0.2 }, { 0, 2.4, -2.5 }, CYAN, NEON)
		machines[id](poser)
	end

	-- Améliorateurs : portique de 10 de large (x), 4 de profondeur (z), 9 de haut. Rien de y = 1 à 7 pour |x| <= 2. -------

	local COULEUR_AMELIORATEUR = {
		polissage = CYAN,
		peinture = ROSE,
		soudure = ORANGE,
		vernis = rgb(190, 120, 60),
		calibrage = BLEU,
		programmation = SOMBRE,
		chromage = ACIER,
		blindage = rgb(92, 110, 84),
		emballage = JAUNE,
		certification = VERT,
		circuits_dores = OR,
		bouclier_plasma = rgb(60, 160, 230),
		turbo = rgb(235, 100, 40),
		hologramme = rgb(120, 220, 230),
		noyau_quantique = rgb(120, 70, 200),
		aimants_supra = rgb(70, 80, 200),
		reacteur_fusion = rgb(240, 120, 40),
		nanites = rgb(60, 200, 150),
		matrice_neurale = rgb(200, 60, 170),
		singularite = rgb(60, 30, 100),
		-- Portes ajoutées (spec 2026-12-17-armes-etages).
		refroidissement_azote = rgb(150, 210, 240),
		gyroscopes = rgb(60, 170, 140),
		gravure_laser = rgb(200, 50, 60),
		alliage_titane = rgb(150, 160, 175),
		ia_embarquee = rgb(50, 140, 80),
		cristaux_energie = rgb(40, 190, 160),
		coeur_antimatiere = rgb(220, 220, 235),
		distorsion_temporelle = rgb(120, 60, 180),
		conscience_artificielle = rgb(220, 90, 180),
		etoile_naine = rgb(240, 190, 60),
	}

	local portiques = {}

	function portiques.polissage(poser)
		for _, x in { -2.8, 2.8 } do
			poser("Rouleau", { 1.4, 6, 1.4 }, { x, 3.6, 0 }, BLANC, { axe = "Y", traversable = true })
		end
		poser("Moteur", { 5, 1.2, 1.2 }, { 0, 8.4, 0 }, BLANC, { axe = "X" })
	end

	function portiques.peinture(poser)
		for i, couleur in { ROUGE, JAUNE, BLEU } do
			poser("Pot", { 1.6, 1.1, 1.6 }, { (i - 2) * 2.6, 8.45, 0 }, couleur, { axe = "Y" })
		end
	end

	function portiques.soudure(poser)
		poser("Arc", { 4, 0.2, 1.4 }, { 0, 7.1, 0 }, ORANGE, NEON)
		for _, sens in { -1, 1 } do
			poser("Torche", { 1.2, 0.7, 0.7 }, { 2.8 * sens, 5.5, 0 }, ROUGE, {
				axe = "X",
				materiau = MATERIAU.Neon,
				traversable = true,
			})
		end
		poser("Hotte", { 4, 1.1, 3.6 }, { 0, 8.45, 0 }, SOMBRE, { biseau = true })
	end

	function portiques.vernis(poser)
		for _, x in { -2.8, 2.8 } do
			poser("Vitre", { 0.3, 6, 3.8 }, { x, 4, 0 }, VERRE, { transparence = 0.5, traversable = true })
		end
		poser("Reservoir", { 6, 1.1, 1.1 }, { 0, 8.4, 0 }, rgb(120, 70, 30), { axe = "X" })
	end

	function portiques.calibrage(poser)
		poser("Cadran", { 1.8, 1.8, 2.8 }, { 0, 8.1, 0 }, BLANC, { axe = "Z" })
		poser("Aiguille", { 0.25, 0.9, 3 }, { 0, 8.1, 0 }, ROUGE, { angles = { 0, 0, -40 }, traversable = true })
		for _, x in { -3.1, 3.1 } do
			poser("Laser", { 0.3, 5.6, 0.3 }, { x, 4, 0 }, ROUGE, NEON)
		end
	end

	function portiques.programmation(poser)
		poser("Ecran", { 6, 1.7, 2.6 }, { 0, 8.1, 0 }, SOMBRE)
		poser("Image", { 5.2, 1.1, 2.8 }, { 0, 8.1, 0 }, VERT, NEON)
		for _, x in { -3.2, 3.2 } do
			poser("Panneau", { 0.2, 4, 2 }, { x, 4, 0 }, VERT, NEON)
		end
	end

	function portiques.chromage(poser)
		for _, x in { -4, 0, 4 } do
			poser("Boule", { 1.7, 1.7, 1.7 }, { x, 8.1, 0 }, BLANC, { boule = true, reflet = 0.5 })
		end
	end

	function portiques.blindage(poser)
		for _, x in { -4.7, 4.7 } do
			poser("Plaque", { 0.6, 8, 4 }, { x, 4, 0 }, SOMBRE, { materiau = MATERIAU.DiamondPlate })
		end
		poser("Toit", { 10, 0.8, 4 }, { 0, 8.4, 0 }, SOMBRE, { materiau = MATERIAU.DiamondPlate })
	end

	function portiques.emballage(poser)
		poser("Carton", { 3.6, 1, 3.2 }, { 0, 8.4, 0 }, CARTON)
		poser("Ruban", { 0.8, 1.2, 3.4 }, { 0, 8.4, 0 }, ROUGE, { traversable = true })
		for _, x in { -4, 4 } do
			poser("Rouleau", { 1.1, 1.1, 2.4 }, { x, 8.4, 0 }, CARTON, { axe = "Z" })
		end
	end

	function portiques.certification(poser)
		poser("Medaille", { 1.8, 1.8, 2.8 }, { 0, 8.1, 0 }, OR, { axe = "Z", materiau = MATERIAU.Neon })
		for _, sens in { -1, 1 } do
			poser("Ruban", { 2.4, 0.7, 1.8 }, { 2 * sens, 8.25, 0 }, ROUGE)
			poser("Feu", { 1.2, 1, 1.2 }, { 4 * sens, 8.4, 0 }, VERT, { axe = "Y", materiau = MATERIAU.Neon })
		end
	end

	-- Étage 1 : une puce et ses pistes d'or, deux émetteurs et leur arc de plasma, une turbine, un projecteur et son
	-- hologramme, un noyau dans son gyroscope.
	function portiques.circuits_dores(poser)
		poser("Puce", { 3.4, 0.8, 2.6 }, { 0, 8.3, 0 }, SOMBRE)
		for _, z in { -0.8, 0, 0.8 } do
			poser("Piste", { 5.2, 0.15, 0.2 }, { 0, 8.78, z }, OR, NEON)
		end
	end

	function portiques.bouclier_plasma(poser)
		poser("Arc", { 4.4, 0.2, 1.2 }, { 0, 7.1, 0 }, CYAN, NEON)
		for _, x in { -2.9, 2.9 } do
			poser(
				"Emetteur",
				{ 1, 1, 1 },
				{ x, 4, 0 },
				CYAN,
				{ boule = true, materiau = MATERIAU.Neon, traversable = true }
			)
		end
		poser("Generateur", { 3, 1.1, 2.4 }, { 0, 8.45, 0 }, SOMBRE, { materiau = MATERIAU.DiamondPlate })
	end

	function portiques.turbo(poser)
		poser("Turbine", { 1.8, 1.8, 3 }, { 0, 8, 0.2 }, SOMBRE, { axe = "Z" })
		poser("Bague", { 1.95, 1.95, 0.4 }, { 0, 8, -1 }, ORANGE, { axe = "Z", materiau = MATERIAU.Neon })
		poser("Ogive", { 1, 1, 1 }, { 0, 8, -1.4 }, ACIER, { boule = true })
	end

	function portiques.hologramme(poser)
		poser("Projecteur", { 2, 0.5, 2 }, { 0, 8.15, 0 }, SOMBRE, { axe = "Y" })
		poser("Holo", { 2.2, 0.6, 2.2 }, { 0, 8.7, 0 }, CYAN, { materiau = MATERIAU.ForceField, traversable = true })
		for _, x in { -3.1, 3.1 } do
			poser("Laser", { 0.3, 5.6, 0.3 }, { x, 4, 0 }, CYAN, NEON)
		end
	end

	function portiques.noyau_quantique(poser)
		poser("Noyau", { 1.4, 1.4, 1.4 }, { 0, 8.2, 0 }, VIOLET, { boule = true, materiau = MATERIAU.Neon })
		for _, angle in { 45, -45 } do
			local anneau = { axe = "X", angles = { 0, angle, 0 }, traversable = true }
			poser("Anneau", { 0.15, 1.6, 1.6 }, { 0, 8.2, 0 }, OR, anneau)
		end
	end

	-- Étage 2 : un aimant rouge et bleu et son champ, un tore et son plasma, une cuve de nanites, une matrice lumineuse,
	-- un trou noir et son disque.
	function portiques.aimants_supra(poser)
		poser("Aimant", { 2.6, 1.1, 2.4 }, { -1.5, 8.45, 0 }, ROUGE)
		poser("Aimant", { 2.6, 1.1, 2.4 }, { 1.5, 8.45, 0 }, BLEU)
		poser("Champ", { 4.4, 0.2, 1.2 }, { 0, 7.1, 0 }, CYAN, NEON)
	end

	function portiques.reacteur_fusion(poser)
		poser("Tore", { 3.6, 0.9, 3.6 }, { 0, 8.35, 0 }, SOMBRE, { axe = "Y" })
		poser(
			"Plasma",
			{ 1.2, 1.2, 1.2 },
			{ 0, 8.4, 0 },
			rgb(255, 210, 140),
			{ boule = true, materiau = MATERIAU.Neon }
		)
		for _, x in { -3.2, 3.2 } do
			poser("Bobine", { 0.2, 4, 2 }, { x, 4, 0 }, ORANGE, NEON)
		end
	end

	function portiques.nanites(poser)
		poser("Cuve", { 4.4, 1.1, 2.8 }, { 0, 8.45, 0 }, VERRE, { transparence = 0.5, traversable = true })
		for _, c in { { -1.2, 8.3, 0.4 }, { 0.3, 8.55, -0.5 }, { 1.4, 8.2, 0.3 } } do
			poser("Nanite", { 0.35, 0.35, 0.35 }, c, rgb(120, 255, 200), {
				materiau = MATERIAU.Neon,
				angles = { 45, 45, 0 },
				traversable = true,
			})
		end
		for _, x in { -1.5, 1.5 } do
			poser("Diffuseur", { 0.5, 0.2, 0.5 }, { x, 7.1, 0 }, rgb(120, 255, 200), NEON)
		end
	end

	function portiques.matrice_neurale(poser)
		poser("Boitier", { 5, 1, 2.6 }, { 0, 8.4, 0 }, SOMBRE)
		poser("Grille", { 4.4, 0.1, 2 }, { 0, 8.95, 0 }, rgb(230, 70, 200), NEON)
		for _, x in { -3.1, 3.1 } do
			poser("Fibre", { 0.2, 5.6, 0.3 }, { x, 4, 0 }, rgb(230, 70, 200), NEON)
		end
	end

	function portiques.singularite(poser)
		poser("Trou", { 1.6, 1.6, 1.6 }, { 0, 8.2, 0 }, rgb(10, 8, 16), { boule = true, reflet = 0.4 })
		poser("Disque", { 3.4, 0.12, 3.4 }, { 0, 8.2, 0 }, rgb(170, 90, 255), {
			axe = "Y",
			materiau = MATERIAU.Neon,
			traversable = true,
		})
	end

	-- Portes ajoutées à l'étage 1 (spec 2026-12-17-armes-etages), sur la traverse (y = 7,9 à 9, haut du portique) : un
	-- réservoir d'azote cerclé de givre, deux paires de gyroscopes, une tête de gravure et ses rayons (de côté, hors du
	-- passage des robots), trois lingots de titane, un écran d'IA.
	function portiques.refroidissement_azote(poser)
		poser("Reservoir", { 4.6, 1, 1 }, { 0, 8.45, 0 }, rgb(200, 230, 245), { axe = "X" })
		for _, x in { -1.5, 1.5 } do
			poser(
				"Givre",
				{ 0.3, 1.1, 1.1 },
				{ x, 8.45, 0 },
				rgb(170, 230, 255),
				{ axe = "X", materiau = MATERIAU.Ice }
			)
		end
	end

	function portiques.gyroscopes(poser)
		for _, x in { -1.3, 1.3 } do
			for _, angle in { 0, 90 } do
				local anneau = { axe = "X", angles = { 0, angle, 0 }, traversable = true }
				poser("Anneau", { 0.12, 1.1, 1.1 }, { x, 8.45, 0 }, rgb(120, 255, 210), anneau)
			end
		end
	end

	function portiques.gravure_laser(poser)
		poser("Tete", { 2, 1, 2 }, { 0, 8.45, 0 }, SOMBRE)
		for _, x in { -3.1, 3.1 } do
			poser("Rayon", { 0.2, 5.6, 0.2 }, { x, 4, 0 }, ROUGE, NEON)
		end
	end

	function portiques.alliage_titane(poser)
		for i, x in { -1.6, 0, 1.6 } do
			local teinte = if i == 2 then rgb(140, 150, 165) else rgb(170, 180, 195)
			poser("Lingot", { 1.4, 0.8, 1.4 }, { x, 8.35, 0 }, teinte, { materiau = MATERIAU.DiamondPlate })
		end
	end

	function portiques.ia_embarquee(poser)
		poser("Ecran", { 3.4, 1, 0.4 }, { 0, 8.45, 0 }, SOMBRE)
		poser("Visage", { 2.8, 0.7, 0.1 }, { 0, 8.45, -0.25 }, rgb(80, 255, 120), NEON)
	end

	-- Portes ajoutées à l'étage 2, sur la traverse : trois cristaux, un cœur blanc dans sa cage, un sablier couché, un
	-- cerveau et ses synapses (de côté), une petite étoile et sa couronne.
	function portiques.cristaux_energie(poser)
		for _, c in { { -1.3, 8.45, 0.4 }, { 0, 8.45, -0.3 }, { 1.3, 8.45, 0.3 } } do
			poser("Cristal", { 0.7, 1, 0.7 }, c, rgb(90, 255, 200), { materiau = MATERIAU.Neon, angles = { 0, 45, 0 } })
		end
	end

	function portiques.coeur_antimatiere(poser)
		poser(
			"Coeur",
			{ 0.9, 0.9, 0.9 },
			{ 0, 8.45, 0 },
			rgb(250, 250, 255),
			{ boule = true, materiau = MATERIAU.Neon }
		)
		for _, angle in { 45, -45 } do
			local cage = { axe = "X", angles = { 0, angle, 0 }, traversable = true }
			poser("Cage", { 0.12, 1.1, 1.1 }, { 0, 8.45, 0 }, SOMBRE, cage)
		end
	end

	function portiques.distorsion_temporelle(poser)
		for _, x in { -0.55, 0.55 } do
			local verre = { boule = true, transparence = 0.5, traversable = true }
			poser("Ampoule", { 1.1, 1.1, 1.1 }, { x, 8.45, 0 }, VERRE, verre)
		end
		poser(
			"Sable",
			{ 0.6, 0.6, 0.6 },
			{ -0.55, 8.4, 0 },
			rgb(170, 90, 255),
			{ boule = true, materiau = MATERIAU.Neon }
		)
	end

	function portiques.conscience_artificielle(poser)
		poser("Cerveau", { 2, 1, 1.6 }, { 0, 8.45, 0 }, rgb(240, 130, 200), { boule = true })
		for _, x in { -3.1, 3.1 } do
			poser("Synapse", { 0.2, 5.6, 0.3 }, { x, 4, 0 }, rgb(255, 120, 220), NEON)
		end
	end

	function portiques.etoile_naine(poser)
		poser("Etoile", { 1, 1, 1 }, { 0, 8.45, 0 }, rgb(255, 240, 150), { boule = true, materiau = MATERIAU.Neon })
		poser("Couronne", { 2.4, 0.12, 2.4 }, { 0, 8.45, 0 }, rgb(240, 190, 60), {
			axe = "Y",
			materiau = MATERIAU.Neon,
			traversable = true,
		})
	end

	local function ameliorateur(id, poser)
		local couleur = COULEUR_AMELIORATEUR[id]
		for _, x in { -4, 4 } do
			poser("Montant", { 1.4, 7.2, 3.2 }, { x, 3.6, 0 }, couleur)
			poser("Pied", { 2, 0.5, 4 }, { x, 0.25, 0 }, SOMBRE, { materiau = MATERIAU.DiamondPlate })
			poser("Lisere", { 1.5, 0.5, 3.3 }, { x, 1.6, 0 }, JAUNE, PEINTURE)
		end
		poser("Traverse", { 9.4, 0.7, 3.2 }, { 0, 7.55, 0 }, couleur)
		portiques[id](poser)
	end

	-- Décors : un par silhouette, dans l'encombrement de Disposition -----------------------------------------------------

	local decors = {}

	function decors.portail(poser, accent)
		for _, x in { -8.1, 8.1 } do
			poser("Pilier", { 3.6, 10, 2 }, { x, 5, 0 }, SOMBRE)
		end
		for _, x in { -8.1, 8.1 } do
			for i, y in { 1.2, 2.8 } do
				poser("Lisere", { 3.7, 0.8, 2 }, { x, y, 0 }, if i == 1 then JAUNE else SOMBRE, PEINTURE)
			end
		end
		-- Linteau sombre jusqu'au haut du portail (y = 14), où l'enseigne (couleur de la parcelle) prend le relais : pas de
		-- jour sous elle. L'engrenage dépasse de sa face côté place (-Z), dans l'épaisseur du portail.
		poser("Linteau", { 20, 4.8, 1.6 }, { 0, 11.6, 0.2 }, SOMBRE)
		engrenage(poser, { 0, 11.6, -0.3 }, 4.2, 1, OR)
	end

	-- Un pan de mur de `longueur`, centré à `d` le long du mur : soubassement de béton, plinthe, vitrage, bandeau à la
	-- couleur de la parcelle, piliers tous les 30 à 45 studs (bouts compris). Épaisseurs proportionnelles à celle du
	-- mur (2 en bas, 1 à l'étage) ; le vitrage prend la hauteur du mur (19 en bas, 12 à l'étage), sans pièce de plus.
	local function pan(poser, accent, selonX, longueur, d, epaisseur, hauteur)
		local k = epaisseur / 2
		local function bande(nom, l, h, e, p, y, couleur, options)
			local t = if selonX then { l, h, e } else { e, h, l }
			poser(nom, t, if selonX then { p, y, 0 } else { 0, y, p }, couleur, options)
		end
		bande("Bas", longueur - 1, 4, 1.4 * k, d, 2, BLANC, { materiau = MATERIAU.Concrete })
		bande("Plinthe", longueur - 1, 0.6, 1.6 * k, d, 0.3, accent)
		local vitre = hauteur - 6.5
		bande("Vitre", longueur - 1, vitre, 0.5 * k, d, 4 + vitre / 2, VERRE, { transparence = 0.5 })
		bande("Haut", longueur - 1, 1.5, 1.4 * k, d, hauteur - 1.75, BLANC)
		bande("Bandeau", longueur, 1, 2 * k, d, hauteur - 0.5, accent)
		local intervalles = math.max(1, math.floor(longueur / 30))
		for i = 0, intervalles do
			local p = d + (longueur - 2) * (i / intervalles - 0.5)
			bande("Pilier", 2, hauteur - 0.9, 2 * k, p, (hauteur - 0.9) / 2, SOMBRE) -- finit dans le bandeau
		end
	end

	local function mur(poser, accent, taille)
		local selonX = taille.x > taille.z
		pan(poser, accent, selonX, math.max(taille.x, taille.z), 0, math.min(taille.x, taille.z), taille.y)
	end
	decors.mur_gauche, decors.mur_droit, decors.mur_fond = mur, mur, mur
	decors.mur_gauche_etage_1, decors.mur_droit_etage_1 = mur, mur
	decors.mur_fond_etage_1, decors.mur_avant_etage_1 = mur, mur
	decors.mur_gauche_etage_2, decors.mur_droit_etage_2 = mur, mur
	decors.mur_fond_etage_2, decors.mur_avant_etage_2 = mur, mur

	-- Ascenseur (Disposition.ASCENSEUR, spec 2026-12-17-etage-2-ascenseur) : cage vitrée sur toute la hauteur, à quatre
	-- poteaux, ceinturée d'un socle, d'un linteau à la couleur de la parcelle au-dessus de chaque porte et d'un chapeau ;
	-- porte côté -X à chaque niveau (PortePalier<n>), voyant de la couleur du niveau au-dessus. Tout le décor est dans
	-- l'épaisseur de la paroi (0,5 stud) : le puits reste libre pour la cabine, qui y glisse avec 0,5 stud de jeu.
	-- Cabine (Model « Cabine », PrimaryPart Plancher) à l'arrêt du bas : parois sur trois côtés (soubassement plein, verre
	-- au-dessus), ouverte côté -X, toit et plafonnier, main courante, tableau de commande décoratif (écran et trois
	-- voyants de la couleur des niveaux) : le serveur pose l'invite « Utiliser » sur le Plancher (spec
	-- 2026-12-17-ressenti-ascenseur), plus de BoutonNiveau<n>.
	local COULEUR_NIVEAU = { VERT, ORANGE, VIOLET }
	function decors.ascenseur(poser, accent, taille, batiment)
		local A = Disposition.ASCENSEUR
		local H, demi = taille.y, taille.x / 2
		local paroi = demi - 0.5 -- face intérieure de la cage
		local milieu = demi - 0.3 -- axe des ceintures (0,4 d'épaisseur) ; le voyant dépasse devant elles
		local VITRE = { transparence = 0.6, materiau = MATERIAU.Glass }
		for _, sx in { -1, 1 } do
			for _, sz in { -1, 1 } do
				poser("Poteau", { 0.5, H, 0.5 }, { sx * (demi - 0.25), H / 2, sz * (demi - 0.25) }, SOMBRE)
			end
		end
		-- Une ceinture : quatre bandes entre les poteaux, de y1 à y2 (sans la face -X pour le socle : les portes).
		local function ceinture(nom, y1, y2, couleur, sansPorte)
			local h, l = y2 - y1, 2 * paroi
			for _, face in { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } } do
				if not (sansPorte and face[1] == -1) then
					local t = if face[1] ~= 0 then { 0.4, h, l } else { l, h, 0.4 }
					poser(nom, t, { face[1] * milieu, (y1 + y2) / 2, face[2] * milieu }, couleur)
				end
			end
		end
		ceinture("Socle", 0, 0.6, SOMBRE, true)
		ceinture("Chapeau", H - 0.6, H, SOMBRE)
		poser("Toit", { 2 * paroi, 0.5, 2 * paroi }, { 0, H - 0.25, 0 }, SOMBRE, { materiau = MATERIAU.DiamondPlate })
		-- Vitrage plein sur +X, +Z et -Z ; côté -X, deux bandes de verre et deux chambranles autour des portes.
		local hautVitre = H - 0.6
		poser("Vitre", { 0.2, hautVitre - 0.6, 2 * paroi }, { demi - 0.25, H / 2, 0 }, VERRE, VITRE)
		for _, sz in { -1, 1 } do
			poser("Vitre", { 2 * paroi, hautVitre - 0.6, 0.2 }, { 0, H / 2, sz * (demi - 0.25) }, VERRE, VITRE)
			local bord = A.porte.largeur / 2
			poser("Chambranle", { 0.4, hautVitre, 0.3 }, { -milieu, hautVitre / 2, sz * (bord + 0.15) }, SOMBRE)
			local large = paroi - bord - 0.3
			local z = sz * (bord + 0.3 + large / 2)
			poser("Vitre", { 0.2, hautVitre, large }, { -(demi - 0.25), hautVitre / 2, z }, VERRE, VITRE)
			-- Guides de la cabine, dans l'épaisseur de la paroi : traversables.
			poser("Guide", { 0.4, H - 1.2, 0.15 }, { 0, H / 2, sz * (paroi + 0.075) }, ACIER, { traversable = true })
		end
		for n, y in A.arrets do
			ceinture("Linteau", y + A.porte.hauteur, y + A.porte.hauteur + 1, accent)
			-- Jusque dans l'épaisseur du plancher du dessus : pas de dessus au niveau de sa trappe (couchesDistinctes).
			local haut = if A.arrets[n + 1] then A.arrets[n + 1] - 0.5 else hautVitre
			local bas = y + A.porte.hauteur + 1
			poser("Vitre", { 0.2, haut - bas, A.porte.largeur }, { -(demi - 0.25), (bas + haut) / 2, 0 }, VERRE, VITRE)
			poser(NOMS.portePalier .. (n - 1), { 0.3, A.porte.hauteur, A.porte.largeur }, {
				-(demi - 0.25),
				y + A.porte.hauteur / 2,
				0,
			}, rgb(120, 130, 145), { reflet = 0.15 })
			poser(
				"Voyant",
				{ 0.1, 0.5, 1.2 },
				{ -(demi - 0.05), y + A.porte.hauteur + 0.5, 0 },
				COULEUR_NIVEAU[n],
				NEON
			)
		end

		-- La cabine, centrée dans la cage, dessous à l'arrêt du rez-de-chaussée.
		local cabine = nouveau("Model", NOMS.cabine, batiment)
		local c, y0 = A.cabine, A.arrets[1]
		local cx, cz = c.x / 2, c.z / 2
		local function dans(nom, t, centre, couleur, options)
			local p = poser(nom, t, { centre[1], y0 + centre[2], centre[3] }, couleur, options)
			p.Parent = cabine
			return p
		end
		local ep = A.epaisseurPlancher
		cabine.PrimaryPart = dans(NOMS.plancherCabine, { c.x, ep, c.z }, { 0, ep / 2, 0 }, SOMBRE, {
			materiau = MATERIAU.DiamondPlate,
		})
		local bas, toit = 3, c.y - 0.4 -- soubassement de ep à bas, verre de bas au toit
		dans("Paroi", { 0.3, bas - ep, c.z }, { cx - 0.15, (ep + bas) / 2, 0 }, accent)
		dans("Vitre", { 0.2, toit - bas, c.z }, { cx - 0.15, (bas + toit) / 2, 0 }, VERRE, VITRE)
		for _, sz in { -1, 1 } do
			dans("Paroi", { c.x, bas - ep, 0.3 }, { 0, (ep + bas) / 2, sz * (cz - 0.15) }, accent)
			dans("Vitre", { c.x, toit - bas, 0.2 }, { 0, (bas + toit) / 2, sz * (cz - 0.15) }, VERRE, VITRE)
			dans(
				"Montant",
				{ 0.3, toit + 0.2 - ep, 0.3 },
				{ -(cx - 0.15), (ep + toit + 0.2) / 2, sz * (cz - 0.15) },
				SOMBRE
			)
		end
		dans("Toit", { c.x, 0.4, c.z }, { 0, c.y - 0.2, 0 }, SOMBRE)
		local plafonnier = dans("Plafonnier", { 3, 0.1, 3 }, { 0, toit - 0.05, 0 }, rgb(255, 236, 205), NEON)
		local lumiere = R.Instance.new("PointLight")
		lumiere.Color, lumiere.Range, lumiere.Brightness, lumiere.Shadows = rgb(255, 236, 205), 12, 1.2, false
		lumiere.Parent = plafonnier
		dans("MainCourante", { 0.15, 0.15, 3.3 }, { cx - 0.4, 3.4, -0.85 }, ACIER, { axe = "Z" })
		dans("Tableau", { 0.1, 5.2, 1.2 }, { cx - 0.35, 5, 1.6 }, SOMBRE)
		dans("EcranCabine", { 0.12, 1.4, 0.9 }, { cx - 0.46, 6.2, 1.6 }, rgb(80, 210, 230), NEON)
		for n = 1, #A.arrets do
			dans("Voyant", { 0.12, 0.35, 0.35 }, { cx - 0.46, 3.2 + 0.6 * n, 1.6 }, COULEUR_NIVEAU[n], {
				axe = "X",
				materiau = MATERIAU.Neon,
				traversable = true,
			})
		end
	end

	-- Mur avant : deux pans de part et d'autre de son ouverture (Disposition, le portail la comble, la porte y passe).
	function decors.mur_avant(poser, accent, taille)
		local o = Disposition.BATIMENTS.mur_avant.ouverture
		local demi, trou = taille.x / 2, o.taille.x / 2
		for _, sens in { -1, 1 } do
			local longueur = demi - trou
			pan(poser, accent, true, longueur, sens * (trou + longueur / 2), taille.z, taille.y)
		end
	end

	function decors.bureau(poser, accent)
		poser("Corps", { 11, 8.4, 9 }, { 0, 4.2, 0 }, BLANC)
		poser("Vitres", { 11.2, 2, 9.2 }, { 0, 6.7, 0 }, BLEU, { traversable = true, reflet = 0.2 })
		poser("Porte", { 3, 5.4, 0.3 }, { 0, 2.7, -4.6 }, SOMBRE, { traversable = true })
		poser("Auvent", { 4.4, 0.3, 1.2 }, { 0, 5.8, -4.4 }, accent, { traversable = true })
		poser("Clim", { 2.4, 1.4, 2 }, { 4, 9.9, 3 }, ACIER, { materiau = MATERIAU.DiamondPlate })
		poser("Toit", { 12, 0.8, 10 }, { 0, 8.8, 0 }, accent)
		poser("Etage", { 7, 3.6, 6 }, { 0, 11, 0 }, BLANC)
		poser("VitresEtage", { 7.2, 1.6, 6.2 }, { 0, 11, 0 }, BLEU, { traversable = true, reflet = 0.2 })
		poser("ToitEtage", { 8, 0.7, 7 }, { 0, 13.15, 0 }, accent)
	end

	-- Portail de sécurité (Disposition.CHAMP_FORCE, la porte) : une seule Part, le champ de force qui bouche toute la
	-- porte. Voile cyan lumineux et translucide (Neon), cadre lumineux (SelectionBox) et une lueur : il se voit de la
	-- place comme une barrière (QA : en ForceField, la porte paraissait vide). Traversable dans le fichier : Gameplay le
	-- rend solide et lui donne son groupe de collision (seul le propriétaire passe). PathfindingModifier : le
	-- pathfinding ignore les groupes de collision, il passe donc au travers (clic pour marcher du propriétaire).
	function decors.portail_securite(poser, _accent, taille)
		local champ = poser(NOMS.champForce, { taille.x, taille.y, taille.z }, { 0, taille.y / 2, 0 }, CYAN, {
			materiau = MATERIAU.Neon,
			transparence = 0.6,
			traversable = true,
		})
		champ:AddTag(TAGS.champForce)
		local lueur = R.Instance.new("PointLight")
		lueur.Color, lueur.Brightness, lueur.Range = CYAN, 2, 12
		lueur.Parent = champ
		-- Adornee : son parent, qui existe avant lui quand rojo serve le crée (piège des Ref, CLAUDE.md).
		local cadre = R.Instance.new("SelectionBox")
		cadre.Adornee = champ
		cadre.Color3, cadre.LineThickness = CYAN, 0.2
		cadre.SurfaceColor3, cadre.SurfaceTransparency = CYAN, 1
		cadre.Parent = champ
		local passage = R.Instance.new("PathfindingModifier")
		passage.PassThrough = true
		passage.Parent = champ
	end

	-- Porte-armes (spec 2026-12-16-armes-course-portail) : à l'emplacement d'un ancien décor, un présentoir mural. Socle
	-- de tôle striée à la couleur de la parcelle, panneau sombre contre le mur (+X) éclairé par une lampe, et l'arme
	-- elle-même (le Tool de Armes.luau) agrandie, accrochée face à l'atelier (-X) : debout si le panneau est plus haut que
	-- large, couchée sinon. Le panneau est la Part « PorteArme » (Gameplay y crée le ProximityPrompt).
	local outils -- le dossier des Tools, construit une fois
	local function porteArme(id, poser, accent, taille)
		poser(
			"Socle",
			{ taille.x * 0.8, 0.8, taille.z * 0.8 },
			{ 0, 0.4, 0 },
			accent,
			{ materiau = MATERIAU.DiamondPlate }
		)
		local h, l = taille.y * 0.8 - 0.8, taille.z * 0.8
		local xPanneau = taille.x * 0.4 - 0.4
		local panneau = poser(NOMS.porteArme, { 0.8, h, l }, { xPanneau, 0.8 + h / 2, 0 }, SOMBRE)
		panneau:AddTag(TAGS.porteArme)
		panneau:SetAttribute(ATTRIBUTS.achatId, id)
		local lampe = R.Instance.new("PointLight")
		lampe.Color, lampe.Brightness, lampe.Range = rgb(255, 236, 200), 1.5, 10
		lampe.Parent = panneau

		outils = outils or R.construction("Armes")(R, Disposition, Reglages)
		local pieces = {}
		local mini, maxi =
			R.Vector3.new(math.huge, math.huge, math.huge), -R.Vector3.new(math.huge, math.huge, math.huge)
		for _, p in outils[id]:GetDescendants() do
			if p:IsA("BasePart") then
				table.insert(pieces, p)
				local c, s = p.CFrame, p.Size / 2
				local demi = R.Vector3.new(
					math.abs(c.RightVector.X) * s.X + math.abs(c.UpVector.X) * s.Y + math.abs(c.LookVector.X) * s.Z,
					math.abs(c.RightVector.Y) * s.X + math.abs(c.UpVector.Y) * s.Y + math.abs(c.LookVector.Y) * s.Z,
					math.abs(c.RightVector.Z) * s.X + math.abs(c.UpVector.Z) * s.Y + math.abs(c.LookVector.Z) * s.Z
				)
				mini, maxi = mini:Min(c.Position - demi), maxi:Max(c.Position + demi)
			end
		end
		local etendue, centre = maxi - mini, (mini + maxi) / 2
		local debout = h > l
		local k = 0.85
			* if debout then math.min(h / etendue.Z, l / etendue.Y) else math.min(l / etendue.Z, h / etendue.Y)
		-- Debout : l'avant de l'arme (-Z) monte (+Y). Le repère de l'emplacement vient du panneau qu'on vient de poser.
		local origine = panneau.CFrame * R.CFrame.new(-0.4 - etendue.X * k / 2 - 0.05, 0, 0)
		if debout then
			origine *= R.CFrame.Angles(math.rad(90), 0, 0)
		end
		for _, p in pieces do
			local copie = p:Clone()
			copie:ClearAllChildren()
			copie.Size = p.Size * k
			copie.CFrame = origine * R.CFrame.new((p.CFrame.Position - centre) * k) * p.CFrame.Rotation
			copie.Anchored, copie.CanCollide, copie.CanQuery, copie.CanTouch = true, false, false, false
			copie.Parent = panneau.Parent
		end
	end

	-- Distributeur de potion (spec 2026-12-17-armes-etages) : une borne adossée au mur (+X), tournée vers l'atelier (-X),
	-- à la couleur de la parcelle : vitrine de verre où brillent deux fioles, enseigne lumineuse à la couleur de la
	-- potion (le liquide du Tool de Potions.luau) et trappe sombre, la Part « Distributeur » (Gameplay y crée l'invite
	-- « Prendre »).
	local potions -- le dossier des Tools de potion, construit une fois
	local function distributeur(id, poser, accent, taille)
		potions = potions or R.construction("Potions")(R)
		local couleur = potions[id].Handle.Liquide.Color
		local d, l, H = taille.x, taille.z, math.min(taille.y, 8)
		poser("Corps", { d * 0.7, H - 0.6, l * 0.85 }, { d * 0.15, (H - 0.6) / 2, 0 }, accent)
		local verre = { transparence = 0.6, traversable = true, materiau = MATERIAU.Glass }
		poser("Vitrine", { d * 0.25, H * 0.42, l * 0.6 }, { -d * 0.325, H * 0.6, 0 }, VERRE, verre)
		-- Trois fioles sur une étagère sombre, derrière la vitre (deux, côte à côte, faisaient des yeux).
		local fiole = { boule = true, materiau = MATERIAU.Neon, traversable = true }
		local yFiole = H * 0.6 - 0.3
		poser("Etagere", { d * 0.22, 0.2, l * 0.58 }, { -d * 0.325, yFiole - 0.45, 0 }, SOMBRE, { traversable = true })
		for _, z in { -0.18, 0, 0.18 } do
			poser("Fiole", { 0.7, 0.7, 0.7 }, { -d * 0.325, yFiole, l * z }, couleur, fiole)
		end
		local enseigne = poser("Enseigne", { d * 0.8, 0.6, l * 0.9 }, { d * 0.1, H - 0.3, 0 }, couleur, NEON)
		local lampe = R.Instance.new("PointLight")
		lampe.Color, lampe.Brightness, lampe.Range = couleur, 1.2, 10
		lampe.Parent = enseigne
		local trappe = poser(NOMS.distributeur, { 0.3, H * 0.12, l * 0.65 }, { -d * 0.2 - 0.15, H * 0.2, 0 }, SOMBRE)
		trappe:AddTag(TAGS.distributeur)
		trappe:SetAttribute(ATTRIBUTS.achatId, id)
	end

	function decors.statue_robot(poser)
		poser("Socle", { 8, 1.6, 8 }, { 0, 0.8, 0 }, SOMBRE)
		poser("Socle", { 6, 1, 6 }, { 0, 2.1, 0 }, ACIER)
		for _, x in { -1.2, 1.2 } do
			poser("Jambe", { 1.6, 4, 1.8 }, { x, 4.6, 0 }, OR)
		end
		poser("Torse", { 4.6, 4.4, 2.8 }, { 0, 8.8, 0 }, OR)
		poser("Coeur", { 1.6, 1.6, 3 }, { 0, 9.2, 0 }, CYAN, { axe = "Z", materiau = MATERIAU.Neon })
		poser("BrasBaisse", { 1.3, 4.4, 1.5 }, { -3.05, 8.6, 0 }, OR)
		poser("BrasLeve", { 1.3, 4.4, 1.5 }, { 3.05, 11.4, 0 }, OR)
		poser("Tete", { 3.4, 2.8, 2.8 }, { 0, 12.6, 0 }, OR)
		poser("Yeux", { 2.4, 0.6, 0.2 }, { 0, 12.9, -1.45 }, CYAN, NEON)
		poser("Antenne", { 0.4, 2, 0.4 }, { 0, 15, 0 }, SOMBRE, { axe = "Y" })
		poser("Boule", { 1.5, 1.5, 1.5 }, { 0, 16.6, 0 }, ROUGE, { boule = true, materiau = MATERIAU.Neon })
	end

	-- Décorations (spec 2026-12-17-progression-parallele) : quatre par niveau. Trois discrètes (5 à 10 pièces, sobres,
	-- dans le style de l'usine) et une grande qui se voit bien, comme la statue. Chacune dans son emprise (Disposition),
	-- origine au sol au centre ; le fin décor est traversable.
	local TRAVERSABLE = { traversable = true }
	local function lueur(piece, couleur, portee)
		local l = R.Instance.new("PointLight")
		l.Color, l.Range, l.Brightness, l.Shadows = couleur, portee, 1.5, false
		l.Parent = piece
	end

	-- Extincteur accroché au mur droit (+X), face à l'usine (-X) : 2 x 4 x 2.
	function decors.extincteur(poser)
		poser("Support", { 0.2, 2, 1.6 }, { 0.9, 2, 0 }, SOMBRE)
		poser("Panneau", { 0.1, 0.7, 0.9 }, { 0.95, 3.5, 0 }, ROUGE, { materiau = MATERIAU.SmoothPlastic })
		poser("Pied", { 1.2, 0.15, 1.2 }, { 0, 0.075, 0 }, SOMBRE, { axe = "Y" })
		poser("Corps", { 1.1, 2.6, 1.1 }, { 0, 1.45, 0 }, ROUGE, { axe = "Y", reflet = 0.1 })
		poser("Dome", { 1.1, 1.1, 1.1 }, { 0, 2.75, 0 }, ROUGE, { boule = true, reflet = 0.1 })
		poser("Etiquette", { 0.05, 0.8, 0.6 }, { -0.56, 1.6, 0 }, BLANC, PEINTURE)
		poser("Valve", { 0.4, 0.4, 0.4 }, { 0, 3.4, 0 }, SOMBRE, { axe = "Y" })
		poser(
			"Poignee",
			{ 0.9, 0.15, 0.25 },
			{ -0.25, 3.65, 0 },
			SOMBRE,
			{ angles = { 0, 0, -15 }, traversable = true }
		)
		poser("Lance", { 0.25, 1.8, 0.25 }, { -0.45, 2.3, 0.45 }, SOMBRE, { axe = "Y", traversable = true })
	end

	-- Plante verte en pot de terre cuite, feuillage en touffes : 3 x 4 x 3.
	function decors.plante_verte(poser)
		local TERRE_CUITE = rgb(184, 98, 62)
		local FEUILLE = { boule = true, materiau = MATERIAU.Grass, traversable = true }
		poser("Pot", { 1.6, 1.3, 1.6 }, { 0, 0.65, 0 }, TERRE_CUITE, { axe = "Y", materiau = MATERIAU.Concrete })
		poser(
			"Rebord",
			{ 1.8, 0.25, 1.8 },
			{ 0, 1.375, 0 },
			rgb(160, 84, 54),
			{ axe = "Y", materiau = MATERIAU.Concrete }
		)
		poser("Terreau", { 1.5, 0.1, 1.5 }, { 0, 1.53, 0 }, rgb(90, 60, 40), { axe = "Y", materiau = MATERIAU.Ground })
		poser("Tige", { 0.2, 1.2, 0.2 }, { 0, 2.1, 0 }, rgb(80, 110, 50), { axe = "Y", traversable = true })
		poser("Feuillage", { 1.6, 1.6, 1.6 }, { 0, 2.9, 0 }, VERT, FEUILLE)
		poser("Feuillage", { 1.2, 1.2, 1.2 }, { 0.6, 2.4, 0.6 }, rgb(70, 160, 80), FEUILLE)
		poser("Feuillage", { 1.1, 1.1, 1.1 }, { -0.6, 2.5, -0.65 }, rgb(105, 200, 95), FEUILLE)
		poser("Feuillage", { 0.9, 0.9, 0.9 }, { 0.1, 3.5, -0.3 }, rgb(90, 180, 90), FEUILLE)
	end

	-- Étage 1 -------------------------------------------------------------------------------------------------------------

	-- Pile de caisses sur palette, dans le coin avant gauche : 4 x 4 x 4.
	function decors.caisses(poser)
		local BOIS = { materiau = MATERIAU.WoodPlanks }
		poser("Palette", { 3.6, 0.4, 3.6 }, { 0, 0.2, 0 }, rgb(150, 110, 70), BOIS)
		poser("Caisse", { 2, 1.8, 2 }, { -0.75, 1.3, -0.75 }, rgb(176, 128, 80), BOIS)
		poser("Sangle", { 0.25, 2, 2.05 }, { -0.75, 1.3, -0.75 }, SOMBRE, TRAVERSABLE)
		poser(
			"Caisse",
			{ 1.6, 1.6, 1.6 },
			{ 0.95, 1.2, 0.85 },
			rgb(160, 118, 72),
			{ materiau = MATERIAU.WoodPlanks, angles = { 0, 12, 0 } }
		)
		poser("Caisse", { 1.4, 1.4, 1.4 }, { -0.5, 2.9, -0.5 }, rgb(186, 140, 90), BOIS)
		poser("Pochoir", { 0.05, 0.5, 0.9 }, { 0.225, 2.9, -0.5 }, JAUNE, PEINTURE)
		poser(
			"Carton",
			{ 1.2, 0.9, 1 },
			{ 0.9, 2.45, 0.6 },
			CARTON,
			{ materiau = MATERIAU.Cardboard, angles = { 0, 20, 0 } }
		)
	end

	-- Fontaine à eau dans le coin avant droit, robinets vers l'usine (-X) : 3 x 5 x 3.
	function decors.fontaine(poser)
		poser("Pied", { 2.4, 0.3, 2.4 }, { 0, 0.15, 0 }, SOMBRE)
		poser("Corps", { 1.4, 3.2, 1.4 }, { 0, 1.9, 0 }, BLANC)
		poser("Bac", { 0.5, 0.15, 1 }, { -0.9, 2.2, 0 }, SOMBRE)
		poser("Robinet", { 0.4, 0.25, 0.25 }, { -0.85, 2.9, -0.3 }, BLEU, { axe = "X" })
		poser("Robinet", { 0.4, 0.25, 0.25 }, { -0.85, 2.9, 0.3 }, ROUGE, { axe = "X" })
		poser("Gobelets", { 0.35, 0.8, 0.35 }, { 0.3, 2.4, 0.875 }, BLANC, { axe = "Y", traversable = true })
		poser(
			"Bonbonne",
			{ 1.2, 1.4, 1.2 },
			{ 0, 4.2, 0 },
			VERRE,
			{ axe = "Y", materiau = MATERIAU.Glass, transparence = 0.4 }
		)
		poser(
			"Eau",
			{ 1, 0.9, 1 },
			{ 0, 4.05, 0 },
			rgb(90, 170, 230),
			{ axe = "Y", transparence = 0.3, traversable = true }
		)
	end

	-- Étagère à pièces contre le mur droit (+X), ouverte vers l'usine : 3 x 6 x 4.
	function decors.etagere(poser)
		for _, z in { -1.8, 1.8 } do
			poser("Cote", { 2.4, 5.8, 0.2 }, { 0.2, 2.9, z }, ACIER)
		end
		poser("Fond", { 0.1, 5.8, 3.4 }, { 1.35, 2.9, 0 }, SOMBRE)
		for _, y in { 0.3, 2.2, 4.1 } do
			poser("Tablette", { 2.4, 0.15, 3.4 }, { 0.2, y, 0 }, ACIER, { materiau = MATERIAU.DiamondPlate })
		end
		poser("Bac", { 1.6, 0.9, 1.2 }, { 0, 0.825, -0.8 }, BLEU)
		poser("Engrenage", { 1.4, 0.3, 1.4 }, { 0, 2.425, 0.8 }, JAUNE, { axe = "Y" })
		poser("Moteur", { 1, 0.8, 1 }, { 0.2, 4.575, -0.6 }, ORANGE)
		poser("Bidon", { 0.7, 1, 0.7 }, { 0, 4.675, 0.9 }, ROUGE, { axe = "Y" })
	end

	-- La grande de l'étage 1 : maquette de fusée sur son pas de tir, tour de lancement côté mur gauche (-X), hublot et
	-- feu clignotant lumineux : 8 x 16 x 8.
	function decors.maquette_fusee(poser, accent)
		poser("Socle", { 7.6, 1, 7.6 }, { 0, 0.5, 0 }, SOMBRE, { axe = "Y", materiau = MATERIAU.DiamondPlate })
		poser("Anneau", { 7.7, 0.15, 7.7 }, { 0, 0.85, 0 }, accent, { axe = "Y", materiau = MATERIAU.Neon })
		poser("Plateau", { 6, 0.4, 6 }, { 0, 1.2, 0 }, ACIER, { axe = "Y" })
		poser("Corps", { 2.6, 8, 2.6 }, { 0.5, 5.4, 0 }, BLANC, { axe = "Y", reflet = 0.1 })
		poser("Bande", { 2.7, 0.8, 2.7 }, { 0.5, 7.5, 0 }, accent, { axe = "Y" })
		poser("Hublot", { 0.15, 0.9, 0.9 }, { 1.8, 9, 0 }, CYAN, { axe = "X", materiau = MATERIAU.Neon })
		poser("Etage", { 2, 2.4, 2 }, { 0.5, 10.6, 0 }, BLANC, { axe = "Y", reflet = 0.1 })
		poser("Coiffe", { 1.5, 1.2, 1.5 }, { 0.5, 12.4, 0 }, ROUGE, { axe = "Y" })
		poser("Coiffe", { 0.9, 1, 0.9 }, { 0.5, 13.5, 0 }, ROUGE, { axe = "Y" })
		poser("Pointe", { 0.4, 1, 0.4 }, { 0.5, 14.5, 0 }, SOMBRE, { axe = "Y" })
		for _, a in { { 1.6, 0, 1.4, 0.3 }, { -1.6, 0, 1.4, 0.3 }, { 0, 1.6, 0.3, 1.4 }, { 0, -1.6, 0.3, 1.4 } } do
			poser("Aileron", { a[3], 2.4, a[4] }, { 0.5 + a[1], 2.6, a[2] }, ROUGE)
		end
		poser("Tour", { 1, 13, 1 }, { -3, 7.9, -1.5 }, SOMBRE, { materiau = MATERIAU.DiamondPlate })
		poser("Bras", { 1.7, 0.5, 0.5 }, { -1.65, 10.5, -1.5 }, ACIER)
		lueur(
			poser("Feu", { 0.6, 0.6, 0.6 }, { -3, 14.7, -1.5 }, ROUGE, { boule = true, materiau = MATERIAU.Neon }),
			ROUGE,
			10
		)
	end

	-- Étage 2 -------------------------------------------------------------------------------------------------------------

	-- Chariot à outils dans le coin avant gauche, tiroirs vers l'usine (+Z) : 4 x 4 x 4.
	function decors.chariot(poser)
		poser("Caisson", { 2.6, 2.4, 2.8 }, { 0, 1.6, 0 }, ROUGE)
		for _, y in { 1.4, 2.2 } do
			poser("Tiroir", { 2.3, 0.08, 0.05 }, { 0, y, 1.425 }, SOMBRE, TRAVERSABLE)
		end
		poser("Plateau", { 3.2, 0.2, 3.2 }, { 0, 2.9, 0 }, SOMBRE, { materiau = MATERIAU.DiamondPlate })
		for _, x in { -1, 1 } do
			poser("Roues", { 0.5, 0.5, 2.9 }, { x, 0.25, 0 }, SOMBRE, { axe = "Z" })
		end
		poser("Poignee", { 0.15, 0.15, 1.4 }, { 1.7, 3.2, 0 }, ACIER, { axe = "Z", traversable = true })
		poser("Cle", { 1.2, 0.15, 0.3 }, { -0.3, 3.075, 0.2 }, ACIER, { angles = { 0, 25, 0 }, traversable = true })
		poser("Boite", { 0.8, 0.5, 0.6 }, { 0.6, 3.25, -0.3 }, JAUNE)
	end

	-- Ventilateur sur pied dans le coin avant droit, soufflant vers l'usine (-X) : 3 x 5 x 3.
	function decors.ventilateur(poser)
		poser("Pied", { 2.4, 0.3, 2.4 }, { 0, 0.15, 0 }, SOMBRE, { axe = "Y" })
		poser("Voyant", { 0.3, 0.12, 0.3 }, { -0.5, 0.36, 0 }, VERT, NEON)
		poser("Mat", { 0.3, 2.9, 0.3 }, { 0, 1.75, 0 }, ACIER, { axe = "Y" })
		poser("Moteur", { 0.9, 0.8, 0.8 }, { 0.25, 3.8, 0 }, SOMBRE, { axe = "X" })
		poser(
			"Grille",
			{ 0.4, 2.4, 2.4 },
			{ -0.4, 3.8, 0 },
			ACIER,
			{ axe = "X", transparence = 0.6, traversable = true }
		)
		for _, a in { 30, 120 } do
			poser("Pale", { 0.1, 2.1, 0.45 }, { -0.4, 3.8, 0 }, BLEU, { angles = { a, 0, 0 }, traversable = true })
		end
		poser("Moyeu", { 0.25, 0.5, 0.5 }, { -0.62, 3.8, 0 }, SOMBRE, { axe = "X", traversable = true })
	end

	-- Tableau des plans sur chevalet contre le mur droit (+X), tourné vers l'usine : 3 x 6 x 4.
	function decors.tableau_plans(poser)
		for _, z in { -1.6, 1.6 } do
			poser("Pied", { 0.3, 5.6, 0.3 }, { 0.6, 2.8, z }, SOMBRE)
			poser("Patin", { 2.4, 0.25, 0.3 }, { 0.3, 0.125, z }, SOMBRE)
		end
		poser("Cadre", { 0.2, 3.2, 3.8 }, { 0.48, 3.8, 0 }, SOMBRE)
		poser("Plan", { 0.15, 3, 3.6 }, { 0.4, 3.8, 0 }, rgb(40, 90, 170), { materiau = MATERIAU.SmoothPlastic })
		local TRAIT = { materiau = MATERIAU.SmoothPlastic, traversable = true }
		poser("Trait", { 0.05, 0.08, 2.6 }, { 0.31, 4.6, 0 }, BLANC, TRAIT)
		poser("Trait", { 0.05, 1.8, 0.08 }, { 0.31, 3.6, -0.6 }, BLANC, TRAIT)
		poser("Schema", { 0.05, 1, 1 }, { 0.31, 3.4, 0.8 }, rgb(200, 225, 250), TRAIT)
		poser("Rouleau", { 0.4, 0.4, 1.4 }, { -0.6, 0.2, 0.8 }, rgb(210, 225, 240), { axe = "Z", traversable = true })
	end

	-- La grande de l'étage 2 : globe holographique (champ de force cyan, cœur et orbite au néon) sur son projecteur, une
	-- console vers l'usine (+X) : 8 x 16 x 8.
	function decors.globe_holographique(poser, accent)
		poser("Socle", { 7, 1.2, 7 }, { 0, 0.6, 0 }, SOMBRE, { axe = "Y", materiau = MATERIAU.DiamondPlate })
		poser("Anneau", { 7.2, 0.2, 7.2 }, { 0, 1, 0 }, accent, { axe = "Y", materiau = MATERIAU.Neon })
		poser("Colonne", { 2.2, 4, 2.2 }, { 0, 3.2, 0 }, ACIER, { axe = "Y", reflet = 0.1 })
		poser("Emetteur", { 3.6, 0.6, 3.6 }, { 0, 5.5, 0 }, SOMBRE, { axe = "Y" })
		poser("Lentille", { 3, 0.15, 3 }, { 0, 5.875, 0 }, CYAN, { axe = "Y", materiau = MATERIAU.Neon })
		poser(
			"Faisceau",
			{ 2, 2, 2 },
			{ 0, 6.95, 0 },
			CYAN,
			{ axe = "Y", materiau = MATERIAU.Neon, transparence = 0.7, traversable = true }
		)
		poser(
			"Globe",
			{ 6.4, 6.4, 6.4 },
			{ 0, 11, 0 },
			CYAN,
			{ boule = true, materiau = MATERIAU.ForceField, traversable = true }
		)
		local coeur = poser(
			"Coeur",
			{ 2.4, 2.4, 2.4 },
			{ 0, 11, 0 },
			BLEU,
			{ boule = true, materiau = MATERIAU.Neon, traversable = true }
		)
		lueur(coeur, CYAN, 18)
		poser(
			"Orbite",
			{ 7.6, 0.08, 7.6 },
			{ 0, 11, 0 },
			CYAN,
			{ axe = "Y", materiau = MATERIAU.Neon, transparence = 0.6, angles = { 20, 0, 0 }, traversable = true }
		)
		for _, x in { -3.4, 3.4 } do
			poser(
				"Satellite",
				{ 0.6, 0.6, 0.6 },
				{ x, 11, 0 },
				BLANC,
				{ boule = true, materiau = MATERIAU.Neon, traversable = true }
			)
		end
		poser("Console", { 1, 1.2, 1.8 }, { 2.6, 1.8, 0 }, SOMBRE)
		poser(
			"Ecran",
			{ 0.8, 0.1, 1.4 },
			{ 2.6, 2.45, 0 },
			CYAN,
			{ materiau = MATERIAU.Neon, angles = { 0, 0, 15 }, traversable = true }
		)
	end

	-- Ce qui est toujours là ---------------------------------------------------------------------------------------------

	-- Le tapis arrive par l'arrière (+Z) : une bouche, et une pièce d'or au-dessus.
	local function vente(poser, accent)
		poser("Corps", { 10, 5.4, 3 }, { 0, 2.7, -1.5 }, SOMBRE)
		for _, x in { -3.6, 3.6 } do
			poser("Joue", { 2.8, 5.4, 3 }, { x, 2.7, 1.5 }, accent)
		end
		poser("Linteau", { 4.4, 1, 3 }, { 0, 4.9, 1.5 }, accent)
		poser("Bouche", { 4.4, 3.4, 0.2 }, { 0, 2.7, 0.1 }, JAUNE, NEON)
		poser("Or", { 4.4, 4.4, 1 }, { 0, 5.8, -1 }, OR, { axe = "Z", reflet = 0.2 })
	end

	-- Collecteur (Disposition.COLLECTEUR) : coffre-fort de tôle où s'entasse l'argent des ventes, hublot sur l'or, fente
	-- lumineuse, tuyau vers la vente, moniteur et pièce d'or au-dessus. Devant, au sol, la plaque dorée à fouler pour le
	-- vider. Noms et tag : contrat de la spec 2026-12-16-collecteur-rythme (Gameplay : tag de Plaque ; UI : Ecran, face
	-- Front, tournée vers -Z). Dessus étagés pour couchesDistinctes (cadre 0,2 ; plaque 0,35 ; symbole 0,43).
	local function collecteur(poser, accent)
		local TOLE = { materiau = MATERIAU.DiamondPlate }
		poser("Cadre", { 6.4, 0.2, 5.2 }, { 0, 0.1, -1.8 }, SOMBRE, TOLE)
		local plaque = poser(NOMS.plaque, { 5.6, 0.35, 4.4 }, { 0, 0.175, -1.8 }, OR, { reflet = 0.15 })
		plaque.CanTouch = true
		plaque:AddTag(TAGS.plaqueCollecteur)
		poser(
			"Symbole",
			{ 2.6, 0.08, 2.6 },
			{ 0, 0.39, -1.8 },
			rgb(255, 232, 140),
			{ axe = "Y", materiau = MATERIAU.Neon, traversable = true }
		)
		for _, x in { -2.95, 2.95 } do
			poser("Borne", { 0.6, 1.2, 0.6 }, { x, 0.6, -4.15 }, JAUNE, { axe = "Y" })
		end

		poser("Socle", { 6.4, 0.5, 3.6 }, { 0, 0.25, 2.7 }, SOMBRE, TOLE)
		poser("Corps", { 5.6, 3.6, 3 }, { 0, 2.3, 2.8 }, accent)
		for _, x in { -2.1, 2.1 } do
			poser("Renfort", { 0.5, 3.8, 3.2 }, { x, 2.4, 2.8 }, SOMBRE) -- finit dans le couvercle
		end
		poser("Couvercle", { 6, 0.5, 3.4 }, { 0, 4.35, 2.8 }, SOMBRE, TOLE)
		local fente = poser("Fente", { 2.4, 0.1, 0.5 }, { 0, 4.65, 1.75 }, JAUNE, NEON)
		local lueur = R.Instance.new("PointLight")
		lueur.Color = rgb(255, 214, 120)
		lueur.Range = 10
		lueur.Brightness = 1.2
		lueur.Shadows = false
		lueur.Parent = fente
		poser("Tas", { 3.4, 1, 0.12 }, { 0, 2.2, 1.24 }, OR, { materiau = MATERIAU.Foil })
		poser("Vitre", { 3.8, 1.4, 0.1 }, { 0, 2.2, 1.13 }, VERRE, { transparence = 0.45, traversable = true })
		poser("Tuyau", { 0.5, 1.1, 1.1 }, { 3.05, 3, 2.8 }, ACIER, { axe = "X" })

		poser("Moniteur", { 5.6, 3.2, 0.7 }, { 0, 6.2, 2.8 }, SOMBRE)
		poser(NOMS.ecran, { 5, 2.6, 0.2 }, { 0, 6.2, 2.35 }, rgb(18, 22, 30), { materiau = MATERIAU.SmoothPlastic })
		poser("Piece", { 2, 2, 0.5 }, { 0, 8.8, 2.8 }, OR, { axe = "Z", reflet = 0.2 })
	end

	-- Tapis roulant, de bas en haut : pieds, châssis (Troncon, couleur de la parcelle) traversé de rouleaux dont les bouts
	-- dépassent sur les côtés, bande de caoutchouc (dessus à TAPIS.dessus), rebords d'acier, flèches qui défilent.
	-- Châssis jointifs sans se recouvrir : les impairs vont jusqu'au bout des angles, les pairs s'y arrêtent.
	-- Les bandes portent le joueur : leur Velocity (vitesse de surface d'une pièce ancrée, enregistrée dans le .rbxm ;
	-- AssemblyLinearVelocity ne l'est pas) l'emporte à Reglages.TAPIS.vitesse. Une bande par tronçon entre les angles, et
	-- une carrée à chaque angle qui pousse en diagonale (entrée + sortie) : le joueur tourne en se recentrant. Rebords,
	-- rouleaux et pieds sont traversables : rien ne bloque le joueur ; il monte sur le tapis par le châssis.
	-- Image du décalque « Conveyor Arrow » 4934594785 (Creator Store, LePerplex) : chevrons sur fond transparent qui
	-- pointent vers Attachment1 (le long du Beam).
	local FLECHES = "rbxassetid://4934594776"
	local function tapis(parent, repere, accent)
		local points, largeur, dessus = planTapis.points, planTapis.largeur, planTapis.dessus
		local vitesse = Reglages.TAPIS.vitesse
		local BANDE, REBORD, PIED, ROULEAU = 0.2, 0.25, 0.5, 0.42 -- épaisseurs, largeur des rebords, diamètre des rouleaux
		local chassis, utile = dessus - BANDE, largeur - 2 * REBORD -- dessus du châssis, largeur de la bande
		local TRAVERSABLE, CAOUTCHOUC = { traversable = true }, { materiau = MATERIAU.Rubber }
		local n = #points

		-- Sens du tronçon i dans le repère de la parcelle (x, z unitaires) et sa longueur.
		local function sens(i)
			local a, b = points[i], points[i + 1]
			local l = math.sqrt((b.x - a.x) ^ 2 + (b.z - a.z) ^ 2)
			return (b.x - a.x) / l, (b.z - a.z) / l, l
		end

		for i = 1, n - 1 do
			local a, b = points[i], points[i + 1]
			local fx, fz, l = sens(i)
			-- Repère du tronçon : origine au sol sous le milieu de l'axe, avant (-Z) dans le sens de marche, droite (+X) en
			-- (-fz, fx). Abscisse s le long de la marche : -l/2 en a, l/2 en b.
			local cadre = repere
				* R.CFrame.new((a.x + b.x) / 2, 0, (a.z + b.z) / 2)
				* R.CFrame.Angles(0, math.atan2(-fx, -fz), 0)
			local function poser(p, nom, taille, s, x, y, couleur, options)
				return piece(p, cadre, nom, { taille[1], taille[2], taille[3] }, { x, y, -s }, couleur, options)
			end
			local h = l / 2
			local bout = if i % 2 == 1 then largeur / 2 else -largeur / 2
			local debut, fin = -h - bout, h + bout -- abscisses des bouts du châssis
			local milieu = (chassis + PIED) / 2
			local troncon = poser(parent, `Troncon{i}`, { largeur, chassis - PIED, fin - debut }, 0, 0, milieu, accent)

			-- Bande entre les angles, jusqu'au bout du châssis aux extrémités du tapis, poussée dans le sens du tronçon.
			local s0 = if i == 1 then debut + REBORD else -h + utile / 2
			local s1 = if i == n - 1 then fin else h - utile / 2
			local bande = poser(
				troncon,
				"Bande",
				{ utile, BANDE, s1 - s0 },
				(s0 + s1) / 2,
				0,
				dessus - BANDE / 2,
				SOMBRE,
				CAOUTCHOUC
			)
			bande.Velocity = bande.CFrame.LookVector * vitesse

			-- Flèches : Beam à plat sur la bande, texture qui défile de Attachment0 (amont) vers Attachment1 à la vitesse du
			-- tapis (TextureSpeed : répétitions par seconde). Bouts : X dans le sens de marche, Y en travers de la bande
			-- (le ruban s'étale selon Y : Y vers le haut le mettrait debout).
			-- Bouts en os imbriqués Bande > Amont > Aval > Fleches, et pas en attachements frères : Rojo 7.4 (rojo serve)
			-- ajoute séparément chaque sous-arbre nouveau d'une pièce existante, dans un ordre quelconque, et laisse à nil
			-- une référence vers un frère pas encore créé. Imbriqués, le Beam est toujours créé avec ou après ses bouts.
			local function extremite(nom, s, parent)
				local noeud = R.Instance.new("Bone")
				noeud.Name = nom
				local cadreBout = R.CFrame.new(0, BANDE / 2 + 0.03, (s0 + s1) / 2 - s)
					* R.CFrame.Angles(0, math.pi / 2, 0)
					* R.CFrame.Angles(math.pi / 2, 0, 0)
				-- CFrame d'un os : relatif à l'os parent s'il y en a un, sinon à la pièce.
				noeud.CFrame = if parent:IsA("Bone") then parent.CFrame:Inverse() * cadreBout else cadreBout
				noeud.Parent = parent
				return noeud
			end
			local amont = extremite("Amont", s0 + 0.5, bande)
			local aval = extremite("Aval", s1 - 0.5, amont)
			local fleches = R.Instance.new("Beam")
			fleches.Name = "Fleches"
			fleches.Attachment0 = amont
			fleches.Attachment1 = aval
			fleches.Texture = FLECHES
			fleches.TextureMode = R.Enum.TextureMode.Wrap
			fleches.TextureLength = 2.5
			fleches.TextureSpeed = vitesse / fleches.TextureLength
			fleches.Width0, fleches.Width1 = 2, 2
			fleches.FaceCamera = false
			fleches.Segments = 1
			fleches.Color = R.ColorSequence.new(JAUNE)
			fleches.Transparency = R.NumberSequence.new(0.2)
			fleches.LightInfluence = 1
			fleches.Parent = aval

			-- Angle couvert par ce châssis (tronçons impairs) au début ou à la fin : bande carrée qui pousse en diagonale.
			-- interieur[s] : côté (-1 gauche, 1 droite) par où arrive ou repart la bande à ce bout, 0 sans angle.
			local interieur = { debut = 0, fin = 0 }
			for _, cote in { "debut", "fin" } do
				local voisin = if cote == "debut" then i - 1 else i + 1
				if voisin < 1 or voisin > n - 1 then
					continue
				end
				local vx, vz = sens(voisin)
				local ox, oz = if cote == "debut" then -vx else vx, if cote == "debut" then -vz else vz -- vers le voisin
				interieur[cote] = if ox * -fz + oz * fx > 0 then 1 else -1
				if bout > 0 then
					local p = points[if cote == "debut" then i else i + 1]
					local angle = piece(
						troncon,
						repere,
						"Angle",
						{ utile, BANDE, utile },
						{ p.x, dessus - BANDE / 2, p.z },
						SOMBRE,
						CAOUTCHOUC
					)
					-- en diagonale : sens d'entrée + sens de sortie
					angle.Velocity = repere:VectorToWorldSpace(R.Vector3.new(fx + vx, 0, fz + vz).Unit * vitesse)
				end
			end

			-- Rebords d'acier de chaque côté, arrêtés côté intérieur d'un angle couvert (la bande y passe) ; un rebord ferme
			-- l'extérieur de cet angle et le début du tapis. La fin reste ouverte : les pièces entrent dans la vente.
			local hautRebord = dessus + 0.25
			local function rebord(taille, s, x)
				poser(
					troncon,
					"Rebord",
					{ taille[1], hautRebord - chassis, taille[2] },
					s,
					x,
					(hautRebord + chassis) / 2,
					ACIER,
					{
						traversable = true,
						reflet = 0.1,
					}
				)
			end
			for _, cote in { -1, 1 } do
				local r0, r1 = debut, fin
				if bout > 0 and interieur.debut == cote then
					r0 = -h + largeur / 2
				end
				if bout > 0 and interieur.fin == cote then
					r1 = h - largeur / 2
				end
				rebord({ REBORD, r1 - r0 }, (r0 + r1) / 2, cote * (largeur - REBORD) / 2)
			end
			if i == 1 or (bout > 0 and interieur.debut ~= 0) then
				rebord({ largeur, REBORD }, debut + REBORD / 2, 0)
			end
			if bout > 0 and interieur.fin ~= 0 then
				rebord({ largeur, REBORD }, fin - REBORD / 2, 0)
			end

			-- Rouleaux tous les 4 studs (leurs bouts dépassent du châssis) et pieds tous les 8.
			for s = debut + 1, fin - 0.5, 4 do
				poser(troncon, "Rouleau", { largeur + 0.16, ROULEAU, ROULEAU }, s, 0, milieu, SOMBRE, {
					axe = "X",
					traversable = true,
				})
			end
			for s = debut + 1.5, fin - 1, 8 do
				poser(troncon, "Pied", { largeur - 0.6, PIED, 0.7 }, s, 0, PIED / 2, SOMBRE, TRAVERSABLE)
			end
		end
	end

	-- Décor permanent d'une parcelle (dossier Decor, toujours visible, hors de tout emplacement du plan : controler.luau) :
	-- sol peint, lampadaires, cadre de l'enseigne, bac à fleurs, palettes, établi. Les objets générés sont dans Decor.luau.
	local function decorParcelle(poser, accent)
		-- Couches du sol, du bas vers le haut, posées sur la dalle (dessus à y = 0). Chaque couche est une plaque pleine du
		-- sol à son dessus, et son dessus est à PAS au moins de celui de la couche d'en dessous : pas de dessus coplanaires
		-- (controler.luau : couchesDistinctes). Au-dessus de COUCHES.centre (0,3), plus rien de plat : les bâtiments.
		local PAS = 0.06
		local COUCHES = { carrelage = 2, marquage = 3, travail = 4, arrivee = 5, centre = 6 }
		local function couche(nom, rang, taille, centre, couleur, options)
			local haut = COUCHES[rang] * PAS
			local o = table.clone(options or PEINTURE)
			o.traversable = true
			return poser(nom, { taille[1], haut, taille[2] }, { centre[1], haut / 2, centre[2] }, couleur, o)
		end

		-- Carrelage pastel dans le U du tapis, allée jaune du portail jusqu'à l'usine, bande de zone de travail.
		local pastel = R.Color3.new(
			accent.R + (1 - accent.R) * 0.65,
			accent.G + (1 - accent.G) * 0.65,
			accent.B + (1 - accent.B) * 0.65
		)
		couche("Carrelage", "carrelage", { 35, 63 }, { 0, 10 }, pastel, { materiau = MATERIAU.CeramicTiles })
		for _, x in { -6.5, 6.5 } do
			couche("Allee", "marquage", { 0.8, 26 }, { x, -38 }, JAUNE)
		end
		couche("ZoneTravail", "travail", { 36, 1.2 }, { 0, -28 }, JAUNE)
		-- Rond d'arrivée du joueur.
		local a = Disposition.APPARITION.position
		local plat = { axe = "Y", materiau = MATERIAU.SmoothPlastic }
		couche("Arrivee", "arrivee", { 9, 9 }, { a.x, a.z }, accent, plat)
		couche("Arrivee", "centre", { 7, 7 }, { a.x, a.z }, pastel, plat)

		-- Emplacement de chaque machine et bâtiment à venir (hors murs et portail) : une plaque de tôle au sol. Une parcelle
		-- qui démarre se lit comme une usine à construire, et la plaque disparaît sous le socle quand le bâtiment arrive.
		for _, achat in Reglages.ACHATS do
			local place, genre = Disposition.BATIMENTS[achat.id], achat.effet.genre
			if genre ~= "ameliorateur" and math.min(place.taille.x, place.taille.z) > 2 then
				local taille = { place.taille.x - 0.4, place.taille.z - 0.4 }
				local centre = { place.position.x, place.position.z }
				couche(
					"Emplacement",
					"marquage",
					taille,
					centre,
					rgb(96, 104, 118),
					{ materiau = MATERIAU.DiamondPlate }
				)
			end
		end

		-- Quatre lampadaires dans les coins, couleur de la parcelle : de vraies lumières pour les soirs et l'intérieur. Celui du
		-- fond à gauche est avancé : l'escalier de l'étage occupe le coin (Disposition.ETAGES[1].escalier).
		for _, coin in { { -40.5, -48.5 }, { 38.5, -48.5 }, { -40.5, 38 }, { 38.5, 48.5 } } do
			local x, z = coin[1], coin[2]
			poser("Socle", { 1.6, 1, 1.6 }, { x, 0.5, z }, SOMBRE, { axe = "Y" })
			poser("Mat", { 0.6, 11, 0.6 }, { x, 6, z }, SOMBRE)
			poser("Chapeau", { 2.6, 0.5, 2.6 }, { x, 12.75, z }, accent, { axe = "Y", traversable = true })
			local lampe = poser("Lampe", { 1.8, 1.8, 1.8 }, { x, 11.6, z }, rgb(214, 140, 62), {
				boule = true,
				materiau = MATERIAU.Neon,
				traversable = true,
				transparence = 0.25,
			})
			local lumiere = R.Instance.new("PointLight")
			lumiere.Color = rgb(255, 214, 160)
			lumiere.Range = 20
			lumiere.Brightness = 1
			lumiere.Shadows = false
			lumiere.Parent = lampe
		end

		-- Support de l'enseigne, au-dessus du portail (Disposition.ENSEIGNE) : deux poteaux du sol jusque sous la poutre de
		-- rive de l'étage (un stud sous le plancher) et une traverse, collés derrière elle côté usine (hors du mur). Elle tient
		-- même avant l'achat du portail, et reste une seule Part (le nom y est affiché).
		local e = Disposition.ENSEIGNE
		local dos, haut = e.position.z + e.taille.z / 2, Disposition.hauteurUtile(0) - 1
		for _, sens in { -1, 1 } do
			local x = e.position.x + sens * (e.taille.x / 2 - 2)
			poser("Poteau", { 1.2, haut, 1.4 }, { x, haut / 2, dos + 0.7 }, SOMBRE)
		end
		local milieu = e.position.y + e.taille.y / 2
		poser("Traverse", { e.taille.x - 2, 1, 0.8 }, { e.position.x, milieu, dos + 0.4 }, accent)

		-- Bac à fleurs au milieu du U : un repère au centre de l'usine.
		poser("Bac", { 4, 1.2, 4 }, { 3, 0.6, 6 }, accent, { axe = "Y" })
		poser("Terre", { 3.4, 0.2, 3.4 }, { 3, 1.25, 6 }, rgb(96, 66, 44), {
			axe = "Y",
			materiau = MATERIAU.Ground,
			traversable = true,
		})
		poser("Buisson", { 3, 2.6, 3 }, { 3, 2.4, 6 }, rgb(82, 168, 72), {
			boule = true,
			materiau = MATERIAU.LeafyGrass,
			traversable = true,
		})

		-- Établi au fond, entre le bouton du mur et la vente (le coin gauche est à l'escalier), palettes près de l'entrée.
		poser("Plateau", { 6, 0.4, 2.4 }, { 10, 3, 47.5 }, CARTON, { materiau = MATERIAU.WoodPlanks })
		for _, x in { 7.4, 12.6 } do
			poser("Pied", { 0.4, 2.8, 2.2 }, { x, 1.4, 47.5 }, SOMBRE)
		end
		poser("Caisse", { 1.4, 0.8, 0.7 }, { 9, 3.6, 47.5 }, ROUGE, { angles = { 0, 12, 0 } })
		for _, palette in { { 34, -44, 8 }, { -17, -45.5, -15 } } do
			local x, z, angle = palette[1], palette[2], palette[3]
			poser(
				"Palette",
				{ 4, 0.5, 4 },
				{ x, 0.25, z },
				CARTON,
				{ materiau = MATERIAU.WoodPlanks, angles = { 0, angle, 0 } }
			)
			poser("Carton", { 3, 2, 3 }, { x, 1.5, z }, rgb(205, 160, 105), {
				materiau = MATERIAU.Cardboard,
				angles = { 0, angle * 1.6, 0 },
			})
		end
	end

	-- Étages (Disposition.ETAGES[n], spec 2026-12-15-etages) -----------------------------------------------------------------
	-- Un étage : plancher percé de sa trémie, poutres de rive et piliers qui le portent au-dessus du bas, réglettes sous le
	-- plancher (il cache le ciel au rez-de-chaussée : elles rendent la lumière perdue), escalier contre le mur du fond,
	-- garde-corps, sol peint, tapis et vente de l'étage. Ses boutons et bâtiments vont dans Boutons et Batiments de la
	-- parcelle, comme ceux du bas. Le tout est masqué par Gameplay tant que l'étage n'est pas acheté.
	-- Piliers et réglettes : là où le bas ne réserve rien (controler.luau le vérifie) ; piliers le long des murs, sous les
	-- poutres de rive ; réglettes au-dessus des allées du bas, hors de la statue (seul bâtiment du bas qui monte à 18).
	local PILIERS = {
		{ -41, -30 },
		{ -41, 0 },
		{ -41, 28 },
		{ 41, -19 },
		{ 41, 13 },
		{ 41, 27 },
		{ -32, -49 },
		{ 20, -49 },
		{ 14.5, 49 }, -- entre l'établi et la vente : le bouton du mur du fond est à côté de la cage de l'ascenseur
		{ 28, 49 },
	}
	local REGLETTES = { { -30, -26 }, { -30, 14 }, { -3, -26 }, { -3, 14 }, { 22, -26 }, { 22, 14 } }

	-- Garde-corps le long d'une ligne brisée posée sur le sol y : poteaux tous les 12 studs au plus, lisse et main courante
	-- (les poteaux finissent dessous : pas deux dessus à la même hauteur).
	local function gardeCorps(poser, points, y)
		for i = 1, #points - 1 do
			local a, b = points[i], points[i + 1]
			local dx, dz = b[1] - a[1], b[2] - a[2]
			local l = math.sqrt(dx * dx + dz * dz)
			local n = math.ceil(l / 12)
			for k = if i == 1 then 0 else 1, n do
				poser("Poteau", { 0.4, 3.2, 0.4 }, { a[1] + dx * k / n, y + 1.6, a[2] + dz * k / n }, SOMBRE)
			end
			local function lisse(nom, haut, epaisseur, couleur)
				local taille = if math.abs(dx) > math.abs(dz)
					then { l + epaisseur, epaisseur, epaisseur }
					else { epaisseur, epaisseur, l + epaisseur }
				poser(nom, taille, { (a[1] + b[1]) / 2, y + haut, (a[2] + b[2]) / 2 }, couleur)
			end
			lisse("Lisse", 1.7, 0.25, SOMBRE)
			lisse("MainCourante", 3.35, 0.3, JAUNE)
		end
	end

	-- Escalier dans son repère (avant -Z : il monte vers l'avant ; largeur selon X) : une marche d'un stud de haut par
	-- stud de montée, deux limons, et la main courante côté vide (-X) rendue dans gardeCorps.
	local function escalier(poser, poserGardeCorps, taille, h)
		local longueur, largeur = math.max(taille.x, taille.z), math.min(taille.x, taille.z) -- taille déjà tournée
		local marches = math.ceil(h)
		local giron, montee = longueur / marches, h / marches
		for k = 1, marches do
			local z = longueur / 2 - (k - 0.5) * giron
			poser("Marche", { largeur - 0.8, 0.5, giron }, { 0, k * montee - 0.25, z }, ACIER, {
				materiau = MATERIAU.DiamondPlate,
			})
		end
		-- Limons : sous la ligne des nez de marche (leur dessus l'affleure, sous chaque marche), pour qu'on monte aussi par
		-- le côté quand le mur bouche le pied de l'escalier (QA) ; du sol au haut, dans l'encombrement de l'escalier.
		-- Ligne des nez : nez(z) = h / 2 - z * h / longueur ; le limon est 0,6 / cos sous elle, à la verticale.
		local pente = math.atan2(h, longueur)
		local sin, cos = math.sin(pente), math.cos(pente)
		local sous = 0.6 / cos
		local bas, haut = 0.6 * cos + sous, h - 0.6 * sin * h / longueur -- nez aux deux bouts du limon
		local milieu = (bas + haut) / 2
		for _, cote in { -1, 1 } do
			poser(
				"Limon",
				{ 0.4, 1.2, (haut - bas) / sin },
				{ cote * (largeur / 2 - 0.2), milieu - sous, (h / 2 - milieu) * longueur / h },
				SOMBRE,
				{ angles = { math.deg(pente), 0, 0 } }
			)
		end
		-- Main courante à 3 studs au-dessus des nez de marche, sur quatre poteaux, du premier (0,3) au haut (-0,45) : les
		-- premières marches restent libres par le côté, sans s'y cogner la tête.
		local x = -(largeur / 2 - 0.2)
		local zMain = -0.075 * longueur
		poserGardeCorps(
			"MainCourante",
			{ 0.3, 0.3, longueur * 0.75 / cos },
			{ x, h / 2 - zMain * h / longueur + 3, zMain },
			JAUNE,
			{ angles = { math.deg(pente), 0, 0 } }
		)
		for _, part in { -0.3, -0.1, 0.1, 0.3 } do
			local z = part * longueur
			local nez = h / 2 - z * h / longueur
			poserGardeCorps("Poteau", { 0.25, 3, 0.25 }, { x, nez + 1.5, z }, SOMBRE)
		end
	end

	-- Palette propre à chaque étage : dalle du plancher, carrelage du U (couleur de la parcelle tirée vers `carrelage` de
	-- `melange`). Étage 1 : béton clair et carrelage pastel ; étage 2 : béton ardoise et dalles de verre sombre.
	local STYLE_ETAGE = {
		{ dalle = rgb(205, 209, 214), carrelage = BLANC, melange = 0.65, materiau = MATERIAU.CeramicTiles },
		{ dalle = rgb(150, 156, 172), carrelage = rgb(36, 38, 52), melange = 0.55, materiau = MATERIAU.Glass },
	}

	-- Rectangles (x1, x2, z1, z2) qui couvrent la dalle moins les trous : découpe en grille sur les bords des trous, puis
	-- fusion des cases libres voisines (en x dans une bande, puis des bandes identiques en z). Peu de pièces, aucune ne se
	-- recouvre.
	local function decouper(x1, x2, z1, z2, trous)
		local xs, zs = { x1, x2 }, { z1, z2 }
		for _, t in trous do
			for _, x in { t[1], t[2] } do
				if x > x1 and x < x2 and not table.find(xs, x) then
					table.insert(xs, x)
				end
			end
			for _, z in { t[3], t[4] } do
				if z > z1 and z < z2 and not table.find(zs, z) then
					table.insert(zs, z)
				end
			end
		end
		table.sort(xs)
		table.sort(zs)
		local function libre(x, z)
			for _, t in trous do
				if x > t[1] and x < t[2] and z > t[3] and z < t[4] then
					return false
				end
			end
			return true
		end
		local rectangles = {}
		for j = 1, #zs - 1 do
			local zm, debut = (zs[j] + zs[j + 1]) / 2, nil
			for i = 1, #xs do
				local ouvert = i < #xs and libre((xs[i] + xs[i + 1]) / 2, zm)
				if ouvert and not debut then
					debut = xs[i]
				elseif not ouvert and debut then
					local dernier = rectangles[#rectangles]
					if dernier and dernier[1] == debut and dernier[2] == xs[i] and dernier[4] == zs[j] then
						dernier[4] = zs[j + 1] -- même largeur que la bande du dessous : on l'allonge
					else
						table.insert(rectangles, { debut, xs[i], zs[j], zs[j + 1] })
					end
					debut = nil
				end
			end
		end
		return rectangles
	end
	assert(#decouper(0, 4, 0, 4, { { 1, 2, 1, 2 } }) == 4, "decouper : un trou au milieu donne 4 rectangles")

	-- Couches du sol peint d'un étage, comme decorParcelle : plaques pleines du plancher (h) à leur dessus, dessus à PAS
	-- d'écart au moins d'une couche à l'autre (controler.luau : couchesDistinctes).
	local function solEtage(poser, plan, accent)
		local h, PAS = plan.hauteur, 0.06
		local COUCHES = { carrelage = 2, marquage = 3, travail = 4 }
		local function couche(nom, rang, x1, x2, z1, z2, couleur, materiau)
			local haut = COUCHES[rang] * PAS
			poser(nom, { x2 - x1, haut, z2 - z1 }, { (x1 + x2) / 2, h + haut / 2, (z1 + z2) / 2 }, couleur, {
				materiau = materiau or MATERIAU.SmoothPlastic,
				traversable = true,
			})
		end
		local p, t = plan.plancher.position, plan.plancher.taille
		local fx1, fx2, fz1, fz2 = p.x - t.x / 2, p.x + t.x / 2, p.z - t.z / 2, p.z + t.z / 2
		local q, u = plan.tremie.position, plan.tremie.taille
		local tx1, tx2, tz1, tz2 = q.x - u.x / 2, q.x + u.x / 2, q.z - u.z / 2, q.z + u.z / 2
		-- Carrelage pastel dans le U du tapis, plaque de tôle sous chaque machine, bande de travail devant les portes de la
		-- base, palier jaune en haut de l'escalier.
		local style = STYLE_ETAGE[plan.numero]
		local pastel = R.Color3.new(
			accent.R + (style.carrelage.R - accent.R) * style.melange,
			accent.G + (style.carrelage.G - accent.G) * style.melange,
			accent.B + (style.carrelage.B - accent.B) * style.melange
		)
		local points, demi = plan.tapis.points, plan.tapis.largeur / 2
		local ux1, ux2 = points[1].x + demi, points[4].x - demi
		local uz1, uz2 = points[2].z + demi, points[1].z
		couche("Carrelage", "carrelage", ux1, ux2, uz1, uz2, pastel, style.materiau)
		for _, achat in Reglages.catalogue(plan.numero) do
			local place = plan.batiments[achat.id]
			if achat.effet.genre == "generateur" then
				local c, s = place.position, place.taille
				local x1, x2, z1, z2 =
					c.x - s.x / 2 + 0.2, c.x + s.x / 2 - 0.2, c.z - s.z / 2 + 0.2, c.z + s.z / 2 - 0.2
				couche("Emplacement", "marquage", x1, x2, z1, z2, rgb(96, 104, 118), MATERIAU.DiamondPlate)
			end
		end
		local base = points[2].z - demi
		couche("ZoneTravail", "travail", ux1, ux2, base - 3.1, base - 1.9, JAUNE)
		couche("Palier", "travail", tx2, tx2 + 6, tz1, tz2, JAUNE, MATERIAU.DiamondPlate)
	end

	local function construireEtage(dossier, numero, poseur, repere, accent, parcelle)
		local plan = table.clone(Disposition.ETAGES[numero])
		plan.numero = numero
		local h = plan.hauteur
		local modele = nouveau("Model", NOMS.prefixeEtage .. numero, dossier)
		modele:AddTag(TAGS.etage)
		modele:SetAttribute(ATTRIBUTS.etage, numero)
		modele:SetAttribute(ATTRIBUTS.parcelle, parcelle)
		local origine = { position = { x = 0, y = 0, z = 0 }, lacet = 0 }
		local function dans(nom)
			local d = nouveau("Folder", nom, modele)
			return poseur(d, origine), d
		end

		-- Plancher : la dalle moins la trémie et le trou de la cage de l'ascenseur, que bouche sa trappe (enfant direct de
		-- l'étage : Gameplay la masque une fois l'ascenseur acheté).
		local poserPlancher = dans("Plancher")
		local p, t = plan.plancher.position, plan.plancher.taille
		local fx1, fx2, fz1, fz2 = p.x - t.x / 2, p.x + t.x / 2, p.z - t.z / 2, p.z + t.z / 2
		local q, u = plan.tremie.position, plan.tremie.taille
		local tx1, tx2, tz1, tz2 = q.x - u.x / 2, q.x + u.x / 2, q.z - u.z / 2, q.z + u.z / 2
		local cg = Disposition.ASCENSEUR.cage
		local cx1, cx2 = cg.position.x - cg.taille.x / 2, cg.position.x + cg.taille.x / 2
		local cz1, cz2 = cg.position.z - cg.taille.z / 2, cg.position.z + cg.taille.z / 2
		local contreMur = tx1 <= fx1 + 0.01 -- trémie qui part du mur gauche (étage 1), sinon au milieu du mur du fond
		local dalle = { materiau = MATERIAU.Concrete }
		local style = STYLE_ETAGE[numero]
		for _, r in decouper(fx1, fx2, fz1, fz2, { { tx1, tx2, tz1, tz2 }, { cx1, cx2, cz1, cz2 } }) do
			local taille = { r[2] - r[1], t.y, r[4] - r[3] }
			local centre = { (r[1] + r[2]) / 2, p.y + t.y / 2, (r[3] + r[4]) / 2 }
			poserPlancher("Dalle", taille, centre, style.dalle, dalle)
		end
		piece(modele, repere, NOMS.trappeAscenseur, { cx2 - cx1, t.y, cz2 - cz1 }, {
			(cx1 + cx2) / 2,
			p.y + t.y / 2,
			(cz1 + cz2) / 2,
		}, rgb(120, 128, 140), { materiau = MATERIAU.DiamondPlate })

		-- Structure : poutres de rive sous les bords (couleur de la parcelle), piliers d'acier sur platine jaune. Au-dessus
		-- de l'étage 1, le plancher repose sur les murs de l'étage du dessous (tous achetés avant lui) : pas de structure.
		local yPoutre = p.y - 0.5
		local poserStructure = if numero == 1 then dans("Structure") else function() end
		poserStructure("Poutre", { t.x, 1, 1 }, { p.x, yPoutre, fz1 + 0.5 }, accent)
		poserStructure("Poutre", { t.x, 1, 1 }, { p.x, yPoutre, fz2 - 0.5 }, accent)
		-- Côté gauche, la poutre s'arrête à la trémie (contre ce bord, l'escalier porte le plancher).
		poserStructure("Poutre", { 1, 1, tz1 - fz1 - 1 }, { fx1 + 0.5, yPoutre, (fz1 + 1 + tz1) / 2 }, accent)
		poserStructure("Poutre", { 1, 1, t.z - 2 }, { fx2 - 0.5, yPoutre, p.z }, accent)
		for _, c in PILIERS do
			poserStructure(
				"Platine",
				{ 1.8, 0.45, 1.8 },
				{ c[1], 0.225, c[2] },
				JAUNE,
				{ materiau = MATERIAU.DiamondPlate }
			)
			poserStructure("Pilier", { 1.4, p.y - 1.45, 1.4 }, { c[1], (p.y - 1 + 0.45) / 2, c[2] }, SOMBRE)
		end

		-- Réglettes sous le plancher : boîtier sombre et tube lumineux, une lumière chacune, sans ombre.
		local poserEclairage = dans("Eclairage")
		for _, c in REGLETTES do
			poserEclairage("Boitier", { 6, 0.4, 1.2 }, { c[1], p.y - 0.2, c[2] }, SOMBRE)
			local tube = poserEclairage("Tube", { 5.4, 0.3, 0.7 }, { c[1], p.y - 0.55, c[2] }, rgb(255, 226, 170), {
				materiau = MATERIAU.Neon,
				traversable = true,
				transparence = 0.2,
			})
			local lumiere = R.Instance.new("PointLight")
			lumiere.Color = rgb(255, 236, 205)
			lumiere.Range = 26
			lumiere.Brightness = 1.4
			lumiere.Shadows = false
			lumiere.Parent = tube
		end

		-- Escalier et garde-corps : le long des bords (0,3 en retrait), autour de la trémie, ouvert à l'arrivée de l'escalier.
		local poserGardeCorps, dossierGardeCorps = dans("GardeCorps")
		local repereEscalier = repere * repereDe(plan.escalier)
		local modeleEscalier = nouveau("Model", "Escalier", modele)
		local function dansEscalier(parent)
			return function(nom, taille, centre, couleur, options)
				return piece(parent, repereEscalier, nom, taille, centre, couleur, options)
			end
		end
		local montee = plan.escalier.taille.y -- de l'étage du dessous à celui-ci
		escalier(dansEscalier(modeleEscalier), dansEscalier(dossierGardeCorps), plan.escalier.taille, montee)
		-- Les murs de l'étage (achats) se posent sur le bord du plancher, un stud de large : le garde-corps court devant eux,
		-- 0,3 en retrait de leur face intérieure. Au fond, il passe derrière le palier et l'escalier, hors du palier (qui
		-- finit à tz2) : avant l'achat du mur du fond, on ne tombe pas derrière. Il est alors dans l'épaisseur de ce mur, caché
		-- dans son soubassement (0,7 d'épaisseur au milieu du stud) une fois le mur acheté.
		local r, mur, fond = 0.3, 1.3, fz2 - 0.6
		if contreMur then
			gardeCorps(poserGardeCorps, {
				{ tx2, tz1 - r },
				{ fx1 + mur, tz1 - r },
				{ fx1 + mur, fz1 + mur },
				{ fx2 - mur, fz1 + mur },
				{ fx2 - mur, fond },
				{ fx1 + mur, fond },
			}, h)
		else
			-- Trémie au milieu du mur du fond (étage 2) : le tour de l'étage, puis le bord de la trémie, 0,2 au-dessus de
			-- son vide (hors du palier de l'ascenseur et des marches), coupé par la cage de l'ascenseur qui le borde, et
			-- arrêté 6 studs avant l'arrivée (la main courante de l'escalier y sort du plancher).
			gardeCorps(poserGardeCorps, {
				{ fx1 + mur, fond },
				{ fx1 + mur, fz1 + mur },
				{ fx2 - mur, fz1 + mur },
				{ fx2 - mur, fond },
				{ fx1 + mur, fond },
			}, h)
			local bord = tz1 + 0.2
			gardeCorps(poserGardeCorps, { { tx2 - 6, bord }, { cx2, bord } }, h)
			gardeCorps(poserGardeCorps, { { cx1, bord }, { tx1 - 0.2, bord }, { tx1 - 0.2, fond } }, h)
		end

		-- Cage d'escalier : le mur gauche de l'étage s'arrête à la trémie ; au bout de celle-ci, un pan du même style ferme le
		-- coin, du dessous du plancher au haut des murs (Disposition : 12 studs). Au-dessus du vide, hors du passage.
		-- Seulement si la trémie part du mur gauche (étage 1) ; le pan monte aussi haut que les murs de l'étage.
		if contreMur then
			local poserCage = dans("CageEscalier")
			local largeurCage, xCage, zCage = tz2 - tz1, fx1 + 0.5, (tz1 + tz2) / 2
			local H = plan.batiments[`mur_gauche_etage_{numero}`].taille.y
			poserCage(
				"Bas",
				{ 1, 5, largeurCage },
				{ xCage, p.y + 2.5, zCage },
				BLANC,
				{ materiau = MATERIAU.Concrete }
			)
			local vitre = H - 6.5
			local options = { transparence = 0.5 }
			poserCage("Vitre", { 0.25, vitre, largeurCage }, { xCage, h + 4 + vitre / 2, zCage }, VERRE, options)
			poserCage("Haut", { 0.7, 1.5, largeurCage }, { xCage, h + H - 1.75, zCage }, BLANC)
			poserCage("Bandeau", { 1, 1, largeurCage }, { xCage, h + H - 0.5, zCage }, accent)
		end

		solEtage(dans("Sol"), plan, accent)

		-- Quelques palettes chargées aux coins avant de l'étage, en attendant son décor.
		local poserAccessoires = dans("Accessoires")
		for _, palette in { { fx1 + 6, fz1 + 5, 10 }, { fx2 - 5, fz1 + 5, -20 } } do
			local x, z, angle = palette[1], palette[2], palette[3]
			poserAccessoires("Palette", { 4, 0.5, 4 }, { x, h + 0.25, z }, CARTON, {
				materiau = MATERIAU.WoodPlanks,
				angles = { 0, angle, 0 },
			})
			poserAccessoires("Carton", { 3, 2, 3 }, { x, h + 1.5, z }, rgb(205, 160, 105), {
				materiau = MATERIAU.Cardboard,
				angles = { 0, angle * 1.6, 0 },
			})
		end

		-- Étage 2 : trois baies de serveurs contre le mur droit, au fond, et deux réservoirs de refroidissement au fond à
		-- gauche, hors des chaînes et des boutons.
		if numero == 2 then
			for i, z in { 26, 30.5, 35 } do
				local voyant = ({ rgb(120, 255, 160), CYAN, rgb(230, 70, 200) })[i]
				poserAccessoires("Baie", { 2.2, 6, 3.4 }, { 38.7, h + 3, z }, SOMBRE)
				poserAccessoires("Facade", { 0.1, 5, 2.6 }, { 37.55, h + 3.1, z }, voyant, NEON)
			end
			for _, z in { 28, 36 } do
				poserAccessoires("Reservoir", { 4, 7, 4 }, { -36, h + 3.5, z }, ACIER, { axe = "Y", reflet = 0.2 })
				poserAccessoires(
					"Jauge",
					{ 4.2, 0.6, 4.2 },
					{ -36, h + 4.5, z },
					CYAN,
					{ axe = "Y", materiau = MATERIAU.Neon }
				)
				poserAccessoires("Calotte", { 3, 0.8, 3 }, { -36, h + 7.4, z }, SOMBRE, { axe = "Y" })
			end
		end

		-- Tapis de l'étage : la même construction que celui du bas, dans un repère relevé à la hauteur du plancher.
		planTapis = { points = plan.tapis.points, largeur = plan.tapis.largeur, dessus = plan.tapis.dessus - h }
		tapis(nouveau("Model", NOMS.tapis, modele), repere * R.CFrame.new(0, h, 0), accent)
		planTapis = Disposition.TAPIS
		vente(poseur(nouveau("Model", NOMS.vente, modele), plan.vente), accent)
	end

	local FAMILLES = {
		generateur = generateur,
		ameliorateur = ameliorateur,
		decor = function(id, poser, accent, taille, batiment)
			decors[id](poser, accent, taille, batiment)
		end,
		arme = porteArme,
		potion = distributeur,
	}

	local parcelles = R.Instance.new("Model")
	parcelles.Name = NOMS.parcelles

	for numero, plan in Disposition.PARCELLES do
		local repere = repereDe(plan)
		local accent = ACCENTS[numero]
		local parcelle = nouveau("Model", NOMS.prefixeParcelle .. numero, parcelles)
		parcelle:AddTag(TAGS.parcelle)
		parcelle:SetAttribute(ATTRIBUTS.parcelle, numero)
		parcelle:SetAttribute(ATTRIBUTS.proprietaireId, 0)
		parcelle:SetAttribute(ATTRIBUTS.proprietaireNom, "")
		-- Streaming (Disposition, STREAMING) : le serveur y ajoute son propriétaire ; chez les autres, d'un bloc.
		parcelle.ModelStreamingMode = R.Enum.ModelStreamingMode.PersistentPerPlayer

		-- Pose des pièces dans le repère d'un emplacement de la parcelle.
		local function poseur(parent, emplacement)
			local origine = repere * repereDe(emplacement)
			return function(nom, taille, centre, couleur, options)
				return piece(parent, origine, nom, taille, centre, couleur, options)
			end
		end

		local t = Disposition.TAILLE_PARCELLE
		local dalle = { materiau = MATERIAU.Concrete }
		piece(parcelle, repere, NOMS.dalle, { t.x, 0.5, t.z }, { 0, -0.25, 0 }, rgb(205, 209, 214), dalle)
		decorParcelle(
			poseur(nouveau("Folder", "Decor", parcelle), { position = { x = 0, y = 0, z = 0 }, lacet = 0 }),
			accent
		)
		tapis(nouveau("Model", NOMS.tapis, parcelle), repere, accent)
		vente(poseur(nouveau("Model", NOMS.vente, parcelle), Disposition.VENTE), accent)
		collecteur(poseur(nouveau("Model", NOMS.collecteur, parcelle), Disposition.COLLECTEUR), accent)
		local e = Disposition.ENSEIGNE
		poseur(parcelle, e)(NOMS.enseigne, { e.taille.x, e.taille.y, e.taille.z }, { 0, e.taille.y / 2, 0 }, accent)

		local boutons = nouveau("Folder", NOMS.boutons, parcelle)
		local batiments = nouveau("Folder", NOMS.batiments, parcelle)
		local function bouton(id, b, couleur)
			local taille = { b.taille.x, b.taille.y, b.taille.z }
			local part = poseur(boutons, b)(id, taille, { 0, b.taille.y / 2, 0 }, couleur, NEON)
			part.CanTouch = true
			part.CanQuery = true
			part:AddTag(TAGS.bouton)
			part:SetAttribute(ATTRIBUTS.achatId, id)
			part:SetAttribute(ATTRIBUTS.parcelle, numero)
		end
		-- Le bas (0) puis chaque étage : ses boutons et bâtiments vont dans les mêmes dossiers, l'étage dans Etages.
		local etages = nouveau("Folder", NOMS.etages, parcelle)
		for n = 0, #Disposition.ETAGES do
			local chaine = Disposition.chaine(n)
			if n > 0 then
				local id = Reglages.ETAGES[n].id
				bouton(id, chaine.boutons[id], COULEUR_BOUTON.etage)
				construireEtage(etages, n, poseur, repere, accent, numero)
			end
			for _, achat in Reglages.catalogue(n) do
				local id, genre = achat.id, achat.effet.genre

				-- L'achat offert n'a pas de bouton dans Disposition.
				local b = chaine.boutons[id]
				if b then
					bouton(id, b, COULEUR_BOUTON[genre])
				end

				local place = chaine.batiments[id]
				local batiment = nouveau("Model", id, batiments)
				batiment:AddTag(TAGS.batiment)
				batiment:SetAttribute(ATTRIBUTS.achatId, id)
				batiment:SetAttribute(ATTRIBUTS.parcelle, numero)
				FAMILLES[genre](id, poseur(batiment, place), accent, place.taille, batiment)
			end
		end
	end

	return parcelles
end
