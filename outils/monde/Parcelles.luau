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
	local COULEUR_BOUTON = { generateur = VERT, ameliorateur = JAUNE, decor = CYAN }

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
		poser("Linteau", { 20, 2.4, 1.8 }, { 0, 10.4, 0 }, accent)
		engrenage(poser, { 0, 11.8, 0 }, 4.2, 1.4, OR)
	end

	local function mur(poser, accent, taille)
		local selonX = taille.x > taille.z
		local longueur = math.max(taille.x, taille.z)
		local function pan(nom, l, h, e, d, y, couleur, options)
			local t = if selonX then { l, h, e } else { e, h, l }
			poser(nom, t, if selonX then { d, y, 0 } else { 0, y, d }, couleur, options)
		end
		pan("Bas", longueur - 1, 4, 1.4, 0, 2, BLANC, { materiau = MATERIAU.Concrete })
		pan("Plinthe", longueur - 1, 0.6, 1.6, 0, 0.3, accent)
		pan("Vitre", longueur - 1, 5.5, 0.5, 0, 6.75, VERRE, { transparence = 0.5 })
		pan("Haut", longueur - 1, 1.5, 1.4, 0, 10.25, BLANC)
		pan("Bandeau", longueur, 1, 2, 0, 11.5, accent)
		for i = 0, 3 do
			pan("Pilier", 2, 11.1, 2, (longueur - 2) * (i / 3 - 0.5), 5.55, SOMBRE) -- finit dans le bandeau
		end
	end
	decors.mur_gauche, decors.mur_droit, decors.mur_fond = mur, mur, mur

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

	function decors.cuve(poser)
		poser("Pieds", { 7, 2, 1 }, { 0, 1, 0 }, SOMBRE)
		poser("Pieds", { 1, 2, 7 }, { 0, 1, 0 }, SOMBRE)
		poser("Reservoir", { 7.4, 7.6, 7.4 }, { 0, 5.8, 0 }, VERT, { axe = "Y" })
		poser("Dome", { 4.6, 4.6, 4.6 }, { 0, 9.6, 0 }, ACIER, { boule = true })
		for _, y in { 2.6, 9 } do
			poser("Cerclage", { 7.9, 0.6, 7.9 }, { 0, y, 0 }, SOMBRE, { axe = "Y" })
		end
		poser("Jauge", { 0.4, 5, 0.8 }, { -3.75, 5.8, 0 }, JAUNE, NEON)
		poser("Tuyau", { 0.8, 9, 0.8 }, { 3.1, 4.5, 3.1 }, ACIER, { axe = "Y" })
		poser("Vanne", { 1.6, 0.3, 1.6 }, { 3.1, 3, 3.1 }, ROUGE, { axe = "Y", traversable = true })
	end

	function decors.antenne(poser)
		poser("Socle", { 6, 1, 6 }, { 0, 0.5, 0 }, SOMBRE)
		poser("Mat", { 2.4, 12, 2.4 }, { 0, 7, 0 }, ROUGE)
		poser("Mat", { 1.6, 9, 1.6 }, { 0, 17.5, 0 }, BLANC)
		poser("Fleche", { 0.6, 7, 0.6 }, { 0, 25.5, 0 }, ROUGE, { axe = "Y" })
		poser("Bras", { 5, 0.5, 0.5 }, { 0, 19, 0 }, ACIER, { traversable = true })
		poser("Bras", { 0.5, 0.5, 5 }, { 0, 22, 0 }, ACIER, { traversable = true })
		poser("Parabole", { 0.6, 4, 4 }, { -2, 14, 0 }, BLANC, { axe = "X", angles = { 0, 0, -15 } })
		poser("Balise", { 1.2, 1.2, 1.2 }, { 0, 29.3, 0 }, ROUGE, { boule = true, materiau = MATERIAU.Neon })
	end

	function decors.cheminee(poser)
		poser("Socle", { 8, 5, 8 }, { 0, 2.5, 0 }, BRIQUE)
		poser("Conduit", { 5.6, 20, 5.6 }, { 0, 15, 0 }, BLANC, { axe = "Y" })
		for _, y in { 11, 16.5, 22 } do
			poser("Bande", { 6, 2, 6 }, { 0, y, 0 }, ROUGE, { axe = "Y" })
		end
		poser("Couronne", { 6.8, 2.6, 6.8 }, { 0, 26.3, 0 }, SOMBRE, { axe = "Y" })
	end

	function decors.panneaux_solaires(poser)
		poser("Socle", { 9, 0.6, 11.6 }, { 0, 0.3, 0 }, ACIER)
		for _, z in { -3, 3 } do
			poser("Pied", { 1, 5.6, 1 }, { 0, 3.2, z }, SOMBRE)
			poser("Panneau", { 9.8, 0.4, 5.4 }, { 0, 6.2, z }, rgb(34, 62, 140), {
				angles = { -30, 0, 0 },
				reflet = 0.25,
			})
		end
	end

	function decors.entrepot(poser, accent)
		poser("Corps", { 9.4, 9.4, 15.4 }, { 0, 4.7, 0 }, ACIER)
		poser("Bandeau", { 9.6, 0.8, 15.6 }, { 0, 8.6, 0 }, accent)
		for _, sens in { -1, 1 } do
			local options = { biseau = true, angles = { 0, -90 * sens, 0 } }
			poser("Toit", { 16, 4.4, 5 }, { 2.5 * sens, 11.6, 0 }, SOMBRE, options)
		end
		poser("Porte", { 0.3, 6.4, 9 }, { -4.8, 3.2, 0 }, ORANGE, { traversable = true })
		for _, y in { 2, 4.4 } do
			poser("Lame", { 0.35, 0.4, 9 }, { -4.8, y, 0 }, SOMBRE, { traversable = true })
		end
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
		local points, largeur, dessus = Disposition.TAPIS.points, Disposition.TAPIS.largeur, Disposition.TAPIS.dessus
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
		local COUCHES = { joint = 1, carrelage = 2, marquage = 3, travail = 4, arrivee = 5, centre = 6 }
		local function couche(nom, rang, taille, centre, couleur, options)
			local haut = COUCHES[rang] * PAS
			local o = table.clone(options or PEINTURE)
			o.traversable = true
			return poser(nom, { taille[1], haut, taille[2] }, { centre[1], haut / 2, centre[2] }, couleur, o)
		end

		-- Joints de la dalle tous les 8 studs (le béton se lit en panneaux), sous le carrelage.
		local t = Disposition.TAILLE_PARCELLE
		local joint = rgb(150, 156, 166)
		for x = -t.x / 2 + 8, t.x / 2 - 8, 8 do
			couche("Joint", "joint", { 0.15, t.z }, { x, 0 }, joint)
		end
		for z = -t.z / 2 + 8, t.z / 2 - 8, 8 do
			couche("Joint", "joint", { t.x, 0.15 }, { 0, z }, joint)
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

		-- Quatre lampadaires dans les coins, couleur de la parcelle : de vraies lumières pour les soirs et l'intérieur.
		for _, coin in { { -40.5, -48.5 }, { 38.5, -48.5 }, { -40.5, 48.5 }, { 38.5, 48.5 } } do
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

		-- Cadre de l'enseigne : deux poteaux et un fronton, l'enseigne reste une seule Part (le nom y est affiché).
		local e = Disposition.ENSEIGNE
		for _, sens in { -1, 1 } do
			poser(
				"Poteau",
				{ 1.2, e.taille.y + 0.5, 1.2 }, -- finit dans le fronton
				{ e.position.x + sens * (e.taille.x / 2 + 0.6), (e.taille.y + 0.5) / 2, e.position.z },
				SOMBRE
			)
		end
		poser("Fronton", { e.taille.x + 2.4, 1, 2.4 }, { e.position.x, e.taille.y + 0.5, e.position.z }, accent)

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

		-- Établi au fond à gauche, palettes chargées près de l'entrée.
		poser("Plateau", { 6, 0.4, 2.4 }, { -34, 3, 46 }, CARTON, { materiau = MATERIAU.WoodPlanks })
		for _, x in { -36.6, -31.4 } do
			poser("Pied", { 0.4, 2.8, 2.2 }, { x, 1.4, 46 }, SOMBRE)
		end
		poser("Caisse", { 1.4, 0.8, 0.7 }, { -35, 3.6, 46 }, ROUGE, { angles = { 0, 12, 0 } })
		for _, palette in { { 34, -44, 8 }, { -11, -47, -15 } } do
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

	local FAMILLES = {
		generateur = generateur,
		ameliorateur = ameliorateur,
		decor = function(id, poser, accent, taille)
			decors[id](poser, accent, taille)
		end,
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
		local e = Disposition.ENSEIGNE
		poseur(parcelle, e)(NOMS.enseigne, { e.taille.x, e.taille.y, e.taille.z }, { 0, e.taille.y / 2, 0 }, accent)

		local boutons = nouveau("Folder", NOMS.boutons, parcelle)
		local batiments = nouveau("Folder", NOMS.batiments, parcelle)
		for _, achat in Reglages.ACHATS do
			local id, genre = achat.id, achat.effet.genre

			-- L'achat offert n'a pas de bouton dans Disposition.
			local b = Disposition.BOUTONS[id]
			if b then
				local taille = { b.taille.x, b.taille.y, b.taille.z }
				local bouton = poseur(boutons, b)(id, taille, { 0, b.taille.y / 2, 0 }, COULEUR_BOUTON[genre], NEON)
				bouton.CanTouch = true
				bouton.CanQuery = true
				bouton:AddTag(TAGS.bouton)
				bouton:SetAttribute(ATTRIBUTS.achatId, id)
				bouton:SetAttribute(ATTRIBUTS.parcelle, numero)
			end

			local place = Disposition.BATIMENTS[id]
			local batiment = nouveau("Model", id, batiments)
			batiment:AddTag(TAGS.batiment)
			batiment:SetAttribute(ATTRIBUTS.achatId, id)
			batiment:SetAttribute(ATTRIBUTS.parcelle, numero)
			FAMILLES[genre](id, poseur(batiment, place), accent, place.taille)
		end
	end

	return parcelles
end
