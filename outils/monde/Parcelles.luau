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
		p.Material = o.materiau or MATERIAU.SmoothPlastic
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
		poser("Socle", { 7.8, 0.6, 7.8 }, { 0, 0.3, 0 }, SOMBRE)
		poser("Corps", { 6.4, 4.8, 6 }, { 0, 3, 0.6 }, COULEUR_GENERATEUR[id])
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
		poser("Carton", { 3.6, 1.1, 3.2 }, { 0, 8.4, 0 }, CARTON)
		poser("Ruban", { 0.8, 1.15, 3.3 }, { 0, 8.4, 0 }, ROUGE, { traversable = true })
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
		pan("Bas", longueur - 1, 4, 1.4, 0, 2, BLANC)
		pan("Vitre", longueur - 1, 5.5, 0.5, 0, 6.75, VERRE, { transparence = 0.5 })
		pan("Haut", longueur - 1, 1.5, 1.4, 0, 10.25, BLANC)
		pan("Bandeau", longueur, 1, 2, 0, 11.5, accent)
		for i = 0, 3 do
			pan("Pilier", 2, 11, 2, (longueur - 2) * (i / 3 - 0.5), 5.5, SOMBRE)
		end
	end
	decors.mur_gauche, decors.mur_droit, decors.mur_fond = mur, mur, mur

	function decors.bureau(poser, accent)
		poser("Corps", { 11, 8.4, 9 }, { 0, 4.2, 0 }, BLANC)
		poser("Vitres", { 11.2, 2, 9.2 }, { 0, 6.7, 0 }, BLEU, { traversable = true, reflet = 0.2 })
		poser("Porte", { 3, 5.4, 0.3 }, { 0, 2.7, -4.6 }, SOMBRE, { traversable = true })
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

	-- Trois tronçons jointifs sans se recouvrir : les impairs vont jusqu'au bout des angles, les pairs s'y arrêtent.
	local function tapis(parent, repere, accent)
		local points, largeur = Disposition.TAPIS.points, Disposition.TAPIS.largeur
		for i = 1, #points - 1 do
			local a, b = points[i], points[i + 1]
			local dx, dz = math.abs(b.x - a.x), math.abs(b.z - a.z)
			local longueur = math.max(dx, dz) + if i % 2 == 1 then largeur else -largeur
			local centre = { (a.x + b.x) / 2, a.y / 2, (a.z + b.z) / 2 }
			local function taille(l, h)
				return if dx > dz then { longueur, h, l } else { l, h, longueur }
			end
			local troncon = piece(parent, repere, `Troncon{i}`, taille(largeur, a.y), centre, accent)
			centre[2] = a.y
			-- La bande dépasse de 0,025 : juste assez pour se voir entre les rails.
			piece(troncon, repere, "Bande", taille(largeur - 1, 0.05), centre, SOMBRE, { traversable = true })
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
		piece(parcelle, repere, NOMS.dalle, { t.x, 0.5, t.z }, { 0, -0.25, 0 }, rgb(205, 209, 214))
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
