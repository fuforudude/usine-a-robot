-- Les robots qui roulent sur les tapis (spec 2026-12-13-robots-v2, contrat World) : ReplicatedStorage.Robots, un Model par
-- générateur (identifiant de Reglages.CATALOGUE : les 10 du bas, puis ceux de chaque étage), cloné par le client
-- (AnimationPieces). RobotsCorrompus.luau en tire la version ennemie des combats.
--
-- Repère de chaque robot : debout, avant vers -Z (LookVector), haut vers +Y, centré sur l'origine en X et Z, dessous des
-- pieds ou des roues à y = 0. PrimaryPart = Corps, un bloc SANS rotation : Corps.CFrame vaut CFrame.new(0, hauteur, 0),
-- donc pour poser le robot on place Corps à (point du dessus du tapis + hauteur) orienté dans le sens de la marche, et
-- chaque autre pièce garde son décalage Corps.CFrame:ToObjectSpace(piece.CFrame). Tout tient dans 2,4 x 2,4 x 2,4 studs,
-- marques comprises.
--
-- Marques : dossier Marques > un dossier par améliorateur de l'étage du robot (un robot ne roule que sur son étage). Ses pièces ont Transparency = 1 (le client les rend visibles,
-- Transparency = 0) ; une marque de couleur ou de matière porte les attributs Couleur (Color3), Matiere (nom d'un
-- Enum.Material) et Cible (noms de pièces du robot, enfants directs du modèle, séparés par des virgules). Deux marques
-- sur la même cible : la dernière franchie l'emporte (ordre du tapis, qui est celui de Reglages.catalogue(étage)). Les marques à
-- pièces sont posées d'après la boîte de Corps et de Tete, chacune à sa place (avant, dos, tête, bas du corps) : elles se
-- cumulent sans se recouvrir.
--
-- Budget : au plus 8 pièces visibles par robot neuf, 3 par marque, aucune MeshPart ni script ; seul Corps projette une
-- ombre (environ 450 robots en vol avec 6 usines complètes).
return function(R, _Disposition, Reglages)
	local MATERIAU, FORME = R.Enum.Material, R.Enum.PartType

	local function rgb(r, v, b)
		return R.Color3.fromRGB(r, v, b)
	end

	-- Palette de Parcelles.luau (passe de détail, style cartoon).
	local SOMBRE, ACIER, BLANC = rgb(52, 58, 70), rgb(150, 160, 172), rgb(240, 242, 245)
	local ROUGE, ORANGE, JAUNE = rgb(226, 72, 66), rgb(245, 140, 50), rgb(250, 200, 60)
	local VERT, CYAN, BLEU = rgb(88, 190, 98), rgb(80, 210, 230), rgb(62, 128, 220)
	local VIOLET, ROSE, OR = rgb(145, 95, 215), rgb(240, 120, 175), rgb(255, 190, 40)
	local CUIVRE, NOIR, VERRE = rgb(214, 128, 70), rgb(30, 34, 44), rgb(180, 225, 250)

	-- Une pièce. options : axe ("X", "Y", "Z" : cylindre), boule, angles (degrés), materiau, transparence.
	local function piece(parent, nom, taille, centre, couleur, options)
		local o = options or {}
		local p = R.Instance.new("Part")
		p.Name = nom
		local a = o.angles or { 0, 0, 0 }
		local cf = R.CFrame.new(centre[1], centre[2], centre[3])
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
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = nom == "Corps"
		p.Material = o.materiau or MATERIAU.Metal
		p.Color = couleur
		p.Transparency = o.transparence or 0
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

	local NEON, VITRE = { materiau = MATERIAU.Neon }, { materiau = MATERIAU.Glass }
	local CAOUTCHOUC = { materiau = MATERIAU.Rubber }

	-- Chaque robot : ses pièces (dans son repère), la couleur vive de sa peinture et les pièces que le chromage recouvre
	-- (membres et tête, pas le Corps : la peinture reste visible). Du plus simple au plus abouti, une silhouette et une
	-- couleur dominante chacun.
	local ROBOTS = {
		-- Petit bloc d'acier à tête jaune, posé sans jambes : le premier robot.
		presse_boulons = {
			peinture = ROUGE,
			chrome = "Tete",
			pieces = function(m)
				piece(m, "Corps", { 1, 0.8, 0.8 }, { 0, 0.4, 0 }, ACIER)
				piece(m, "Tete", { 0.6, 0.4, 0.6 }, { 0, 1, 0 }, JAUNE)
				piece(m, "Oeil", { 0.16, 0.16, 0.16 }, { -0.15, 1.02, -0.3 }, SOMBRE, { boule = true })
				piece(m, "Oeil", { 0.16, 0.16, 0.16 }, { 0.15, 1.02, -0.3 }, SOMBRE, { boule = true })
			end,
		},
		-- Monocycle orange sur une roue dentée, un seul œil.
		presse_engrenages = {
			peinture = BLEU,
			chrome = "Roue,Moyeu,Tete",
			pieces = function(m)
				piece(m, "Roue", { 0.35, 0.9, 0.9 }, { 0, 0.45, 0 }, SOMBRE, { axe = "X", materiau = MATERIAU.Rubber })
				piece(m, "Moyeu", { 0.45, 0.4, 0.4 }, { 0, 0.45, 0 }, ACIER, { axe = "X" })
				piece(m, "Corps", { 1.1, 0.8, 0.8 }, { 0, 1.2, 0 }, ORANGE)
				piece(m, "Tete", { 0.7, 0.45, 0.6 }, { 0, 1.825, 0 }, ORANGE)
				piece(
					m,
					"Oeil",
					{ 0.24, 0.24, 0.24 },
					{ 0, 1.85, -0.3 },
					JAUNE,
					{ boule = true, materiau = MATERIAU.Neon }
				)
			end,
		},
		-- Rouge, bras-câbles jaunes qui pendent.
		atelier_cables = {
			peinture = CYAN,
			chrome = "Pied,Tete,Bras",
			pieces = function(m)
				piece(m, "Pied", { 0.9, 0.25, 0.8 }, { 0, 0.125, 0 }, SOMBRE, CAOUTCHOUC)
				piece(m, "Corps", { 0.9, 1, 0.7 }, { 0, 0.75, 0 }, ROUGE)
				piece(m, "Tete", { 0.6, 0.5, 0.55 }, { 0, 1.5, 0 }, ROUGE)
				piece(m, "Oeil", { 0.4, 0.12, 0.05 }, { 0, 1.55, -0.29 }, NOIR)
				piece(
					m,
					"Bras",
					{ 0.18, 1.1, 0.18 },
					{ -0.57, 0.75, 0 },
					JAUNE,
					{ axe = "Y", materiau = MATERIAU.Rubber }
				)
				piece(
					m,
					"Bras",
					{ 0.18, 1.1, 0.18 },
					{ 0.57, 0.75, 0 },
					JAUNE,
					{ axe = "Y", materiau = MATERIAU.Rubber }
				)
			end,
		},
		-- Char vert à chenilles, pot d'échappement sur le dos.
		atelier_moteurs = {
			peinture = ORANGE,
			chrome = "Chenille,Tete,Pot",
			pieces = function(m)
				piece(m, "Chenille", { 0.35, 0.45, 1.3 }, { -0.5, 0.225, 0 }, SOMBRE, CAOUTCHOUC)
				piece(m, "Chenille", { 0.35, 0.45, 1.3 }, { 0.5, 0.225, 0 }, SOMBRE, CAOUTCHOUC)
				piece(m, "Corps", { 1, 0.75, 1 }, { 0, 0.775, 0 }, VERT)
				piece(m, "Tete", { 0.6, 0.45, 0.55 }, { 0, 1.375, -0.1 }, VERT)
				piece(m, "Oeil", { 0.16, 0.16, 0.16 }, { -0.14, 1.4, -0.375 }, SOMBRE, { boule = true })
				piece(m, "Oeil", { 0.16, 0.16, 0.16 }, { 0.14, 1.4, -0.375 }, SOMBRE, { boule = true })
				piece(m, "Pot", { 0.2, 0.6, 0.2 }, { 0.3, 1.45, 0.32 }, ACIER, { axe = "Y" })
			end,
		},
		-- Pile noire à bande cuivrée, borne sur la tête, œil vert sur le ventre.
		atelier_batteries = {
			peinture = JAUNE,
			chrome = "Jambe,Tete,Bras",
			pieces = function(m)
				piece(m, "Jambe", { 0.25, 0.45, 0.3 }, { -0.22, 0.225, 0 }, SOMBRE)
				piece(m, "Jambe", { 0.25, 0.45, 0.3 }, { 0.22, 0.225, 0 }, SOMBRE)
				piece(m, "Corps", { 0.85, 1.1, 0.85 }, { 0, 1, 0 }, NOIR)
				piece(m, "Bande", { 0.89, 0.35, 0.89 }, { 0, 1.35, 0 }, CUIVRE)
				piece(m, "Tete", { 0.3, 0.22, 0.3 }, { 0, 1.66, 0 }, ACIER)
				piece(m, "Oeil", { 0.5, 0.12, 0.05 }, { 0, 0.95, -0.43 }, rgb(150, 240, 60), NEON)
				piece(m, "Bras", { 0.18, 0.55, 0.2 }, { -0.53, 1.05, 0 }, CUIVRE)
				piece(m, "Bras", { 0.18, 0.55, 0.2 }, { 0.53, 1.05, 0 }, CUIVRE)
			end,
		},
		-- Cyan, tête ronde à grosse lentille, deux antennes.
		atelier_capteurs = {
			peinture = ROSE,
			chrome = "Jambe,Tete,Antenne",
			pieces = function(m)
				piece(m, "Jambe", { 0.22, 0.5, 0.25 }, { -0.25, 0.25, 0 }, ACIER)
				piece(m, "Jambe", { 0.22, 0.5, 0.25 }, { 0.25, 0.25, 0 }, ACIER)
				piece(m, "Corps", { 0.9, 0.7, 0.75 }, { 0, 0.85, 0 }, CYAN)
				piece(m, "Tete", { 0.8, 0.8, 0.8 }, { 0, 1.6, 0 }, CYAN, { boule = true })
				piece(
					m,
					"Oeil",
					{ 0.45, 0.45, 0.16 },
					{ 0, 1.62, -0.32 },
					rgb(40, 60, 120),
					{ axe = "Z", materiau = MATERIAU.Glass }
				)
				piece(m, "Antenne", { 0.06, 0.32, 0.06 }, { -0.22, 2.08, 0 }, SOMBRE, { axe = "Y" })
				piece(m, "Antenne", { 0.06, 0.32, 0.06 }, { 0.22, 2.08, 0 }, SOMBRE, { axe = "Y" })
			end,
		},
		-- Violet sur une roue, deux gros bras à pinces orange.
		atelier_bras = {
			peinture = VERT,
			chrome = "Roue,Tete,Bras,Pince",
			pieces = function(m)
				piece(m, "Roue", { 0.6, 0.5, 0.5 }, { 0, 0.25, 0 }, SOMBRE, { axe = "X", materiau = MATERIAU.Rubber })
				piece(m, "Corps", { 0.9, 0.8, 0.7 }, { 0, 0.85, 0 }, VIOLET)
				piece(m, "Tete", { 0.55, 0.45, 0.5 }, { 0, 1.475, 0 }, VIOLET)
				piece(m, "Oeil", { 0.35, 0.1, 0.05 }, { 0, 1.5, -0.27 }, JAUNE, NEON)
				piece(m, "Bras", { 0.3, 0.85, 0.35 }, { -0.62, 0.95, 0 }, ACIER)
				piece(m, "Bras", { 0.3, 0.85, 0.35 }, { 0.62, 0.95, 0 }, ACIER)
				piece(m, "Pince", { 0.42, 0.3, 0.5 }, { -0.62, 0.4, -0.05 }, ORANGE)
				piece(m, "Pince", { 0.42, 0.3, 0.5 }, { 0.62, 0.4, -0.05 }, ORANGE)
			end,
		},
		-- Bolide bleu, plat et long, quatre roues, cabine à l'avant.
		atelier_chassis = {
			peinture = JAUNE,
			chrome = "Roue,Tete",
			pieces = function(m)
				for _, x in { -0.665, 0.665 } do
					for _, z in { -0.55, 0.55 } do
						piece(
							m,
							"Roue",
							{ 0.25, 0.55, 0.55 },
							{ x, 0.275, z },
							SOMBRE,
							{ axe = "X", materiau = MATERIAU.Rubber }
						)
					end
				end
				piece(m, "Corps", { 1, 0.6, 1.6 }, { 0, 0.65, 0 }, BLEU)
				piece(m, "Tete", { 0.8, 0.45, 0.6 }, { 0, 1.175, -0.2 }, BLEU)
				piece(m, "Phare", { 0.22, 0.08, 0.05 }, { -0.32, 0.59, -0.82 }, JAUNE, NEON)
				piece(m, "Phare", { 0.22, 0.08, 0.05 }, { 0.32, 0.59, -0.82 }, JAUNE, NEON)
			end,
		},
		-- Rose, cerveau sous un dôme de verre.
		atelier_cerveaux = {
			peinture = CYAN,
			chrome = "Jambe,Bras,Collier",
			pieces = function(m)
				piece(m, "Jambe", { 0.25, 0.5, 0.3 }, { -0.25, 0.25, 0 }, ACIER)
				piece(m, "Jambe", { 0.25, 0.5, 0.3 }, { 0.25, 0.25, 0 }, ACIER)
				piece(m, "Corps", { 0.95, 0.75, 0.8 }, { 0, 0.875, 0 }, ROSE)
				piece(m, "Collier", { 0.7, 0.1, 0.7 }, { 0, 1.3, 0 }, SOMBRE, { axe = "Y" })
				piece(
					m,
					"Tete",
					{ 0.8, 0.8, 0.8 },
					{ 0, 1.63, 0 },
					VERRE,
					{ boule = true, materiau = MATERIAU.Glass, transparence = 0.5 }
				)
				piece(
					m,
					"Cerveau",
					{ 0.5, 0.5, 0.5 },
					{ 0, 1.62, 0 },
					rgb(255, 150, 190),
					{ boule = true, materiau = MATERIAU.SmoothPlastic }
				)
				piece(m, "Bras", { 0.2, 0.6, 0.25 }, { -0.58, 0.95, 0 }, ACIER)
				piece(m, "Bras", { 0.2, 0.6, 0.25 }, { 0.58, 0.95, 0 }, ACIER)
			end,
		},
		-- Le plus abouti : humanoïde blanc et or, écran noir en guise de visage, le plus grand.
		chaine_robots = {
			peinture = ROUGE,
			chrome = "Jambe,Tete,Bras,Antenne",
			pieces = function(m)
				piece(m, "Jambe", { 0.3, 0.75, 0.35 }, { -0.24, 0.375, 0 }, BLANC)
				piece(m, "Jambe", { 0.3, 0.75, 0.35 }, { 0.24, 0.375, 0 }, BLANC)
				piece(m, "Corps", { 1, 0.85, 0.7 }, { 0, 1.175, 0 }, BLANC)
				piece(m, "Tete", { 0.65, 0.5, 0.6 }, { 0, 1.85, 0 }, BLANC)
				piece(m, "Oeil", { 0.48, 0.18, 0.05 }, { 0, 1.88, -0.3 }, NOIR, VITRE)
				piece(m, "Bras", { 0.24, 0.8, 0.3 }, { -0.64, 1.2, 0 }, OR)
				piece(m, "Bras", { 0.24, 0.8, 0.3 }, { 0.64, 1.2, 0 }, OR)
				piece(m, "Antenne", { 0.06, 0.28, 0.06 }, { 0.2, 2.24, 0 }, OR, { axe = "Y" })
			end,
		},
		-- Étage 1 : plus grands et plus lourds de machine en machine, jusqu'au colosse qui remplit les 2,4 studs.
		-- Drone jaune et sarcelle sur son patin, dôme de verre, quatre rotors aux coins.
		atelier_drones = {
			pieces = function(m)
				piece(m, "Patin", { 0.9, 0.2, 1.1 }, { 0, 0.1, 0 }, SOMBRE, CAOUTCHOUC)
				piece(m, "Corps", { 1.1, 0.5, 1.1 }, { 0, 0.45, 0 }, rgb(60, 180, 160))
				piece(
					m,
					"Tete",
					{ 0.7, 0.7, 0.7 },
					{ 0, 0.85, 0.05 },
					rgb(40, 60, 120),
					{ boule = true, materiau = MATERIAU.Glass }
				)
				piece(m, "Oeil", { 0.34, 0.12, 0.05 }, { 0, 0.5, -0.575 }, JAUNE, NEON)
				for _, sx in { -1, 1 } do
					for _, sz in { -1, 1 } do
						piece(m, "Rotor", { 0.75, 0.08, 0.75 }, { 0.75 * sx, 0.74, 0.75 * sz }, JAUNE, { axe = "Y" })
					end
				end
			end,
		},
		-- Androïde argenté, élancé, visière violette.
		atelier_androides = {
			pieces = function(m)
				piece(m, "Jambe", { 0.26, 0.8, 0.3 }, { -0.2, 0.4, 0 }, SOMBRE)
				piece(m, "Jambe", { 0.26, 0.8, 0.3 }, { 0.2, 0.4, 0 }, SOMBRE)
				piece(m, "Corps", { 0.8, 0.8, 0.55 }, { 0, 1.2, 0 }, rgb(205, 210, 220))
				piece(m, "Tete", { 0.5, 0.55, 0.5 }, { 0, 1.9, 0 }, rgb(205, 210, 220))
				piece(m, "Oeil", { 0.4, 0.12, 0.05 }, { 0, 1.95, -0.275 }, VIOLET, NEON)
				piece(m, "Bras", { 0.2, 0.8, 0.25 }, { -0.52, 1.15, 0 }, VIOLET)
				piece(m, "Bras", { 0.2, 0.8, 0.25 }, { 0.52, 1.15, 0 }, VIOLET)
			end,
		},
		-- Mecha rouge brique, trapu, cockpit vitré et deux canons d'épaule.
		atelier_mechas = {
			pieces = function(m)
				piece(m, "Jambe", { 0.4, 0.7, 0.5 }, { -0.32, 0.35, 0 }, SOMBRE)
				piece(m, "Jambe", { 0.4, 0.7, 0.5 }, { 0.32, 0.35, 0 }, SOMBRE)
				piece(m, "Corps", { 1.2, 0.9, 0.9 }, { 0, 1.15, 0 }, rgb(200, 60, 40))
				piece(m, "Tete", { 0.55, 0.4, 0.55 }, { 0, 1.8, 0.05 }, rgb(200, 60, 40))
				piece(m, "Oeil", { 0.45, 0.16, 0.05 }, { 0, 1.82, -0.25 }, CYAN, NEON)
				piece(m, "Canon", { 0.25, 0.25, 1 }, { -0.72, 1.35, -0.25 }, SOMBRE, { axe = "Z" })
				piece(m, "Canon", { 0.25, 0.25, 1 }, { 0.72, 1.35, -0.25 }, SOMBRE, { axe = "Z" })
			end,
		},
		-- Titan bleu nuit aux bras d'or, œil d'or.
		atelier_titans = {
			pieces = function(m)
				piece(m, "Jambe", { 0.45, 0.8, 0.55 }, { -0.35, 0.4, 0 }, SOMBRE)
				piece(m, "Jambe", { 0.45, 0.8, 0.55 }, { 0.35, 0.4, 0 }, SOMBRE)
				piece(m, "Corps", { 1.4, 1, 0.9 }, { 0, 1.3, 0 }, rgb(40, 70, 140))
				piece(m, "Tete", { 0.6, 0.45, 0.6 }, { 0, 2.025, 0 }, rgb(40, 70, 140))
				piece(m, "Oeil", { 0.45, 0.12, 0.05 }, { 0, 2.05, -0.3 }, OR, NEON)
				piece(m, "Bras", { 0.35, 1, 0.45 }, { -0.9, 1.2, 0 }, OR)
				piece(m, "Bras", { 0.35, 1, 0.45 }, { 0.9, 1.2, 0 }, OR)
			end,
		},
		-- Colosse noir de forge, couronne d'or, œil de braise : le plus grand.
		forge_colosses = {
			pieces = function(m)
				piece(m, "Jambe", { 0.5, 0.7, 0.6 }, { -0.4, 0.35, 0 }, rgb(60, 50, 50))
				piece(m, "Jambe", { 0.5, 0.7, 0.6 }, { 0.4, 0.35, 0 }, rgb(60, 50, 50))
				piece(m, "Corps", { 1.6, 1.1, 1 }, { 0, 1.25, 0 }, rgb(48, 44, 52))
				piece(m, "Tete", { 0.7, 0.45, 0.6 }, { 0, 2.025, 0 }, rgb(48, 44, 52))
				piece(m, "Oeil", { 0.5, 0.12, 0.05 }, { 0, 2.05, -0.3 }, ORANGE, NEON)
				piece(m, "Couronne", { 0.8, 0.12, 0.7 }, { 0, 2.31, 0 }, OR, { materiau = MATERIAU.Foil })
				piece(m, "Bras", { 0.4, 1.1, 0.5 }, { -1, 1.15, 0 }, rgb(60, 50, 50))
				piece(m, "Bras", { 0.4, 1.1, 0.5 }, { 1, 1.15, 0 }, rgb(60, 50, 50))
			end,
		},
		-- Étage 2 (spec 2026-12-17-etage-2-ascenseur) : palette néon (magenta, émeraude, ivoire et or, cuivre, bleu abysse),
		-- une silhouette chacun : mi-humain, araignée de guet, chevalier, géant à fournaise, serpent de mer.
		-- Cyborg magenta, moitié droite du visage en chrome à l'œil rouge, bras et jambe droits mécaniques.
		atelier_cyborgs = {
			pieces = function(m)
				local chrome = rgb(205, 212, 222)
				piece(m, "Jambe", { 0.32, 0.8, 0.38 }, { -0.24, 0.4, 0 }, SOMBRE)
				piece(m, "Jambe", { 0.32, 0.8, 0.38 }, { 0.24, 0.4, 0 }, chrome)
				piece(m, "Corps", { 0.95, 0.85, 0.6 }, { 0, 1.225, 0 }, rgb(215, 70, 150))
				piece(m, "Tete", { 0.6, 0.55, 0.55 }, { 0, 1.95, 0 }, rgb(240, 150, 190))
				piece(m, "Plaque", { 0.32, 0.6, 0.6 }, { 0.16, 1.95, 0 }, chrome, { materiau = MATERIAU.Foil })
				piece(m, "Oeil", { 0.14, 0.14, 0.06 }, { 0.16, 2, -0.32 }, ROUGE, NEON)
				piece(m, "Bras", { 0.22, 0.8, 0.26 }, { -0.6, 1.2, 0 }, rgb(215, 70, 150))
				piece(m, "Bras", { 0.28, 0.85, 0.32 }, { 0.63, 1.17, 0 }, chrome, { materiau = MATERIAU.Foil })
			end,
		},
		-- Sentinelle émeraude : araignée de guet sur quatre pattes inclinées, tête ronde à grosse lentille, antenne.
		atelier_sentinelles = {
			pieces = function(m)
				local inclinaison, demi = math.rad(25), { 0.08, 0.55 } -- pattes de 0,16 x 1,1, pied posé à y = 0
				local y = demi[2] * math.cos(inclinaison) + demi[1] * math.sin(inclinaison)
				for _, p in
					{
						{ 0.55, 0, { 0, 0, 25 } },
						{ -0.55, 0, { 0, 0, -25 } },
						{ 0, 0.55, { -25, 0, 0 } },
						{ 0, -0.55, { 25, 0, 0 } },
					}
				do
					piece(m, "Patte", { 0.16, 1.1, 0.16 }, { p[1], y, p[2] }, SOMBRE, { angles = p[3] })
				end
				piece(m, "Corps", { 0.9, 0.45, 0.9 }, { 0, 1.25, 0 }, rgb(40, 180, 130))
				piece(m, "Tete", { 0.85, 0.85, 0.85 }, { 0, 1.8, 0 }, rgb(30, 140, 105), { boule = true })
				piece(
					m,
					"Oeil",
					{ 0.5, 0.5, 0.14 },
					{ 0, 1.82, -0.38 },
					rgb(150, 255, 120),
					{ axe = "Z", materiau = MATERIAU.Neon }
				)
				piece(m, "Antenne", { 0.05, 0.35, 0.05 }, { 0.2, 2.2, 0.05 }, SOMBRE, { axe = "Y" })
			end,
		},
		-- Gardien ivoire : chevalier au bouclier d'or (gauche) et à la lance (droite), fente de visière ambre, cimier.
		atelier_gardiens = {
			pieces = function(m)
				local ivoire = rgb(235, 225, 200)
				piece(m, "Jambe", { 0.34, 0.8, 0.4 }, { -0.25, 0.4, 0 }, SOMBRE)
				piece(m, "Jambe", { 0.34, 0.8, 0.4 }, { 0.25, 0.4, 0 }, SOMBRE)
				piece(m, "Corps", { 1, 0.9, 0.65 }, { 0, 1.25, 0 }, ivoire)
				piece(m, "Tete", { 0.55, 0.55, 0.55 }, { 0, 1.975, 0 }, ivoire)
				piece(m, "Oeil", { 0.45, 0.1, 0.06 }, { 0, 2, -0.29 }, rgb(255, 170, 40), NEON)
				piece(m, "Cimier", { 0.12, 0.2, 0.6 }, { 0, 2.3, 0 }, OR)
				piece(m, "Bouclier", { 0.12, 0.95, 0.75 }, { -0.66, 1.2, -0.05 }, OR, { materiau = MATERIAU.Foil })
				piece(m, "Lance", { 0.08, 2.2, 0.08 }, { 0.62, 1.1, -0.1 }, ACIER, { axe = "Y" })
			end,
		},
		-- Géant de cuivre, trapu, fournaise lumineuse au ventre, tête ronde : remplit les 2,4 studs.
		fonderie_geants = {
			pieces = function(m)
				local cuivre, fer = rgb(190, 105, 60), rgb(70, 55, 45)
				piece(m, "Jambe", { 0.55, 0.65, 0.6 }, { -0.42, 0.325, 0 }, fer)
				piece(m, "Jambe", { 0.55, 0.65, 0.6 }, { 0.42, 0.325, 0 }, fer)
				piece(m, "Corps", { 1.5, 1.15, 1 }, { 0, 1.225, 0 }, cuivre)
				piece(m, "Fournaise", { 0.8, 0.5, 0.06 }, { 0, 1.15, -0.52 }, ORANGE, NEON)
				piece(m, "Tete", { 0.6, 0.6, 0.6 }, { 0, 2, 0 }, rgb(150, 80, 45), { boule = true })
				piece(m, "Oeil", { 0.36, 0.1, 0.06 }, { 0, 2.03, -0.29 }, JAUNE, NEON)
				piece(m, "Bras", { 0.42, 1.2, 0.5 }, { -0.97, 1.15, 0 }, fer)
				piece(m, "Bras", { 0.42, 1.2, 0.5 }, { 0.97, 1.15, 0 }, fer)
			end,
		},
		-- Léviathan bleu abysse : serpent de mer dressé sur sa queue, gueule en avant, bandeau d'yeux cyan, nageoires.
		forge_leviathans = {
			pieces = function(m)
				local abysse, nageoire = rgb(24, 70, 120), rgb(40, 170, 180)
				piece(m, "Queue", { 0.55, 0.6, 0.8 }, { 0, 0.3, 0.8 }, abysse)
				piece(m, "Corps", { 1, 0.8, 1 }, { 0, 0.95, 0 }, abysse)
				piece(m, "Tete", { 0.8, 0.55, 0.85 }, { 0, 1.75, -0.5 }, abysse)
				piece(m, "Machoire", { 0.7, 0.18, 0.7 }, { 0, 1.38, -0.58 }, rgb(16, 44, 80))
				piece(m, "Oeil", { 0.75, 0.12, 0.06 }, { 0, 1.85, -0.94 }, CYAN, NEON)
				piece(m, "Nageoire", { 0.1, 0.6, 0.7 }, { 0, 1.6, 0.25 }, nageoire, { angles = { 30, 0, 0 } })
				for _, cote in { -1, 1 } do
					local options = { angles = { 0, 0, -20 * cote } }
					piece(m, "Aileron", { 0.6, 0.08, 0.4 }, { 0.75 * cote, 0.9, 0 }, nageoire, options)
				end
			end,
		},
		-- Étage 1, usines ajoutées (spec 2026-12-17-armes-etages) : automate de laiton, exosquelette, golem, goliath.
		-- Automate de laiton à remontoir : clé dans le dos, œil vert d'horloge.
		atelier_automates = {
			pieces = function(m)
				local laiton = rgb(200, 160, 70)
				piece(m, "Jambe", { 0.28, 0.75, 0.32 }, { -0.22, 0.375, 0 }, SOMBRE)
				piece(m, "Jambe", { 0.28, 0.75, 0.32 }, { 0.22, 0.375, 0 }, SOMBRE)
				piece(m, "Corps", { 0.85, 0.85, 0.6 }, { 0, 1.175, 0 }, laiton)
				piece(m, "Tete", { 0.55, 0.5, 0.5 }, { 0, 1.85, 0 }, laiton)
				piece(m, "Oeil", { 0.35, 0.12, 0.05 }, { 0, 1.88, -0.275 }, VERT, NEON)
				piece(m, "Cle", { 0.12, 0.12, 0.5 }, { 0, 1.25, 0.55 }, CUIVRE, { axe = "Z" })
				piece(m, "Bras", { 0.2, 0.75, 0.25 }, { -0.55, 1.15, 0 }, CUIVRE)
				piece(m, "Bras", { 0.2, 0.75, 0.25 }, { 0.55, 1.15, 0 }, CUIVRE)
			end,
		},
		-- Exosquelette : pilote sombre dans un cadre orange de sécurité, jambes et bras renforcés, visière jaune.
		atelier_exosquelettes = {
			pieces = function(m)
				piece(m, "Jambe", { 0.38, 0.85, 0.42 }, { -0.3, 0.425, 0 }, ORANGE)
				piece(m, "Jambe", { 0.38, 0.85, 0.42 }, { 0.3, 0.425, 0 }, ORANGE)
				piece(m, "Corps", { 1, 0.9, 0.6 }, { 0, 1.3, 0 }, NOIR)
				piece(m, "Cadre", { 1.2, 0.4, 0.2 }, { 0, 1.75, 0.4 }, ORANGE) -- haut du dos : les marques du dos restent visibles
				piece(m, "Tete", { 0.55, 0.5, 0.55 }, { 0, 2, 0 }, ORANGE)
				piece(m, "Oeil", { 0.45, 0.16, 0.05 }, { 0, 2.02, -0.3 }, JAUNE, NEON)
				piece(m, "Bras", { 0.3, 0.9, 0.36 }, { -0.68, 1.25, 0 }, ORANGE)
				piece(m, "Bras", { 0.3, 0.9, 0.36 }, { 0.68, 1.25, 0 }, ORANGE)
			end,
		},
		-- Golem de pierre et de fer, massif, œil vert de rune.
		atelier_golems = {
			pieces = function(m)
				local pierre, rune = rgb(120, 118, 112), rgb(110, 255, 140)
				local roche = { materiau = MATERIAU.Slate }
				piece(m, "Jambe", { 0.5, 0.7, 0.55 }, { -0.36, 0.35, 0 }, pierre, roche)
				piece(m, "Jambe", { 0.5, 0.7, 0.55 }, { 0.36, 0.35, 0 }, pierre, roche)
				piece(m, "Corps", { 1.4, 1.05, 0.95 }, { 0, 1.225, 0 }, pierre, roche)
				piece(m, "Tete", { 0.6, 0.45, 0.55 }, { 0, 1.975, 0 }, rgb(95, 92, 88), roche)
				piece(m, "Oeil", { 0.4, 0.12, 0.05 }, { 0, 2, -0.3 }, rune, NEON)
				piece(m, "Bras", { 0.45, 1.2, 0.55 }, { -0.95, 1.1, 0 }, rgb(95, 92, 88), roche)
				piece(m, "Bras", { 0.45, 1.2, 0.55 }, { 0.95, 1.1, 0 }, rgb(95, 92, 88), roche)
			end,
		},
		-- Goliath d'acier bleu-gris à cornes d'or, le plus grand de l'étage 1.
		forge_goliaths = {
			pieces = function(m)
				local acier = rgb(80, 95, 115)
				piece(m, "Jambe", { 0.5, 0.75, 0.6 }, { -0.42, 0.375, 0 }, SOMBRE)
				piece(m, "Jambe", { 0.5, 0.75, 0.6 }, { 0.42, 0.375, 0 }, SOMBRE)
				piece(m, "Corps", { 1.6, 1.05, 1 }, { 0, 1.275, 0 }, acier)
				piece(m, "Tete", { 0.65, 0.45, 0.6 }, { 0, 2.025, 0 }, acier)
				piece(m, "Oeil", { 0.5, 0.12, 0.05 }, { 0, 2.05, -0.3 }, ROUGE, NEON)
				piece(m, "Cornes", { 1, 0.15, 0.15 }, { 0, 2.3, 0 }, OR, { materiau = MATERIAU.Foil })
				piece(m, "Bras", { 0.4, 1.15, 0.5 }, { -1, 1.2, 0 }, SOMBRE)
				piece(m, "Bras", { 0.4, 1.15, 0.5 }, { 1, 1.2, 0 }, SOMBRE)
			end,
		},
		-- Étage 2, usines ajoutées : mastodonte, béhémoth, hydre, dragon.
		-- Mastodonte : éléphant de fonte sur quatre pattes, trompe en avant, œil ambre.
		atelier_mastodontes = {
			pieces = function(m)
				local fonte = rgb(90, 80, 100)
				for _, p in { { -0.4, -0.4 }, { 0.4, -0.4 }, { -0.4, 0.4 }, { 0.4, 0.4 } } do
					piece(m, "Patte", { 0.35, 0.7, 0.35 }, { p[1], 0.35, p[2] }, SOMBRE)
				end
				piece(m, "Corps", { 1.2, 0.9, 1.5 }, { 0, 1.15, 0.1 }, fonte)
				-- Tête assez en arrière pour que la nuée de nanites (marque de l'étage 2) tienne devant elle.
				piece(m, "Tete", { 0.75, 0.7, 0.55 }, { 0, 1.6, -0.7 }, fonte)
				piece(m, "Oeil", { 0.5, 0.1, 0.05 }, { 0, 1.75, -1 }, rgb(255, 170, 40), NEON)
				piece(m, "Trompe", { 0.22, 0.9, 0.22 }, { 0, 0.95, -0.9 }, SOMBRE)
			end,
		},
		-- Béhémoth vert sombre, massif et voûté, corne frontale d'ivoire.
		atelier_behemoths = {
			pieces = function(m)
				local vert = rgb(40, 90, 60)
				piece(m, "Jambe", { 0.55, 0.7, 0.6 }, { -0.42, 0.35, 0 }, SOMBRE)
				piece(m, "Jambe", { 0.55, 0.7, 0.6 }, { 0.42, 0.35, 0 }, SOMBRE)
				piece(m, "Corps", { 1.5, 1.1, 1.1 }, { 0, 1.25, 0 }, vert)
				piece(m, "Tete", { 0.7, 0.5, 0.6 }, { 0, 1.85, -0.35 }, vert)
				piece(m, "Oeil", { 0.5, 0.1, 0.05 }, { 0, 1.88, -0.675 }, rgb(200, 255, 80), NEON)
				piece(m, "Corne", { 0.14, 0.45, 0.14 }, { 0, 2.15, -0.4 }, rgb(235, 225, 200), { axe = "Y" })
				piece(m, "Bras", { 0.45, 1.1, 0.55 }, { -0.97, 1.05, 0 }, SOMBRE)
				piece(m, "Bras", { 0.45, 1.1, 0.55 }, { 0.97, 1.05, 0 }, SOMBRE)
			end,
		},
		-- Hydre turquoise à trois têtes sur un même corps.
		atelier_hydres = {
			pieces = function(m)
				local ecaille, ventre = rgb(30, 150, 150), rgb(20, 100, 110)
				piece(m, "Socle", { 1.1, 0.5, 1.2 }, { 0, 0.25, 0.1 }, ventre)
				piece(m, "Corps", { 1, 0.8, 1 }, { 0, 0.9, 0 }, ecaille)
				piece(m, "Tete", { 0.55, 0.5, 0.65 }, { 0, 1.55, -0.3 }, ecaille)
				piece(m, "Oeil", { 0.45, 0.1, 0.05 }, { 0, 1.62, -0.65 }, JAUNE, NEON)
				-- Les deux têtes de côté, au bout de leur cou penché vers l'extérieur.
				for _, cote in { -1, 1 } do
					local options = { angles = { 0, 0, -25 * cote } }
					piece(m, "Cou", { 0.3, 1, 0.3 }, { 0.55 * cote, 1.55, -0.1 }, ecaille, options)
					piece(m, "Crane", { 0.4, 0.4, 0.5 }, { 0.75 * cote, 2.05, -0.2 }, ecaille)
				end
			end,
		},
		-- Dragon pourpre aux ailes de cuivre, tête en avant, œil de braise.
		forge_dragons = {
			pieces = function(m)
				local pourpre = rgb(110, 30, 60)
				piece(m, "Jambe", { 0.45, 0.7, 0.55 }, { -0.35, 0.35, 0.1 }, SOMBRE)
				piece(m, "Jambe", { 0.45, 0.7, 0.55 }, { 0.35, 0.35, 0.1 }, SOMBRE)
				piece(m, "Corps", { 1.1, 0.9, 1.2 }, { 0, 1.15, 0.1 }, pourpre)
				piece(m, "Tete", { 0.6, 0.5, 0.75 }, { 0, 1.85, -0.55 }, pourpre)
				piece(m, "Oeil", { 0.5, 0.1, 0.05 }, { 0, 1.92, -0.95 }, ORANGE, NEON)
				for _, cote in { -1, 1 } do
					local options = { angles = { 0, 0, 30 * cote }, materiau = MATERIAU.Foil }
					piece(m, "Aile", { 0.9, 0.08, 0.8 }, { 0.75 * cote, 1.75, 0.3 }, CUIVRE, options)
				end
			end,
		},
	}

	-- Les marques, posées d'après la boîte de Corps (c) et de Tete (t) : chacune a sa place.
	--   avant du corps, haut : plastron (blindage), médaille devant (certification), étincelles aux coins (polissage) ;
	--   dos du corps, haut : plaque soudée à gauche (soudure), cadran à droite (calibrage) ;
	--   bas du corps : carton et ruban tout autour (emballage) ;   tête : visière devant et led derrière (programmation),
	--   casque dessus (blindage).
	local MARQUES = {
		polissage = function(d, c)
			for _, cote in { -1, 1 } do
				piece(d, "Etincelle", { 0.2, 0.2, 0.2 }, { cote * c.l * 0.38, c.haut - 0.02, c.avant - 0.12 }, BLANC, {
					materiau = MATERIAU.Neon,
					angles = { 45, 0, 45 },
				})
			end
			return { Matiere = "SmoothPlastic", Cible = "Corps" }
		end,
		peinture = function(_, _, _, robot)
			return { Couleur = robot.peinture, Cible = "Corps" }
		end,
		soudure = function(d, c)
			local x, y = -c.l * 0.22, c.y + c.h * 0.18
			piece(d, "Plaque", { c.l * 0.4, c.h * 0.35, 0.06 }, { x, y, c.dos + 0.03 }, rgb(90, 96, 108))
			piece(d, "Cordon", { c.l * 0.4 + 0.04, 0.06, 0.04 }, { x, y, c.dos + 0.08 }, rgb(255, 140, 40), NEON)
		end,
		vernis = function()
			return { Matiere = "Glass", Cible = "Corps,Tete" }
		end,
		calibrage = function(d, c)
			local x, y = c.l * 0.22, c.y + c.h * 0.18
			local diametre = math.min(c.l, c.h) * 0.35
			piece(
				d,
				"Cadran",
				{ diametre, diametre, 0.06 },
				{ x, y, c.dos + 0.03 },
				BLANC,
				{ axe = "Z", materiau = MATERIAU.SmoothPlastic }
			)
			piece(
				d,
				"Aiguille",
				{ 0.04, diametre * 0.45, 0.04 },
				{ x, y, c.dos + 0.08 },
				ROUGE,
				{ angles = { 0, 0, -35 } }
			)
		end,
		programmation = function(d, _, t)
			piece(
				d,
				"Visiere",
				{ t.l * 0.85, t.h * 0.25, 0.06 },
				{ t.x, t.y + t.h * 0.05, t.avant - 0.03 },
				rgb(90, 230, 255),
				NEON
			)
			piece(
				d,
				"Led",
				{ 0.14, 0.14, 0.14 },
				{ t.x, t.y, t.dos + 0.05 },
				rgb(120, 255, 120),
				{ boule = true, materiau = MATERIAU.Neon }
			)
		end,
		chromage = function(_, _, _, robot)
			return { Couleur = rgb(214, 220, 230), Matiere = "Foil", Cible = robot.chrome }
		end,
		blindage = function(d, c, t)
			local tole = { materiau = MATERIAU.DiamondPlate }
			local acier = rgb(78, 84, 96)
			piece(d, "Plastron", { c.l * 0.8, c.h * 0.45, 0.08 }, { 0, c.y + c.h * 0.2, c.avant - 0.04 }, acier, tole)
			piece(d, "Casque", { t.l + 0.1, 0.1, t.p + 0.1 }, { t.x, t.y + t.h / 2 + 0.05, t.z }, acier, tole)
		end,
		emballage = function(d, c)
			local y, h = c.bas + c.h * 0.16, c.h * 0.32
			piece(
				d,
				"Carton",
				{ c.l + 0.16, h, c.p + 0.16 },
				{ 0, y, c.z },
				rgb(196, 148, 96),
				{ materiau = MATERIAU.Cardboard }
			)
			piece(
				d,
				"Ruban",
				{ 0.14, h + 0.02, c.p + 0.2 },
				{ 0, y + 0.01, c.z },
				rgb(220, 60, 70),
				{ materiau = MATERIAU.SmoothPlastic }
			)
		end,
		certification = function(d, c)
			local diametre = math.min(c.l, c.h) * 0.28
			local y = c.y + c.h * 0.22
			piece(
				d,
				"Medaille",
				{ diametre, diametre, 0.14 },
				{ 0, y, c.avant - 0.07 },
				OR,
				{ axe = "Z", materiau = MATERIAU.Foil }
			)
			piece(
				d,
				"Attache",
				{ diametre * 0.4, diametre * 0.6, 0.12 },
				{ 0, y + diametre * 0.6, c.avant - 0.06 },
				BLEU,
				{
					materiau = MATERIAU.Fabric,
				}
			)
		end,
		-- Étage 1 (ses robots ne passent que par ses portes) : pistes d'or devant le bas du corps, épaulières de plasma sur
		-- le haut du corps, réacteurs au dos, corps et tête en hologramme, yeux du noyau quantique.
		circuits_dores = function(d, c)
			for _, part in { 0.1, 0.3 } do
				local y = c.y - c.h * part
				piece(d, "Circuit", { c.l * 0.6, 0.05, 0.04 }, { 0, y, c.avant - 0.02 }, OR, NEON)
			end
		end,
		bouclier_plasma = function(d, c)
			for _, cote in { -1, 1 } do
				local centre = { cote * c.l / 2, c.haut + 0.06, c.z }
				piece(d, "Epauliere", { 0.28, 0.12, c.p * 0.8 }, centre, rgb(90, 220, 255), NEON)
			end
		end,
		turbo = function(d, c)
			for _, cote in { -1, 1 } do
				local centre = { cote * c.l * 0.25, c.y, c.dos + 0.175 }
				piece(d, "Reacteur", { 0.22, 0.22, 0.35 }, centre, ORANGE, { axe = "Z", materiau = MATERIAU.Neon })
			end
		end,
		hologramme = function()
			return { Couleur = rgb(120, 230, 255), Matiere = "ForceField", Cible = "Corps,Tete" }
		end,
		noyau_quantique = function()
			return { Couleur = rgb(170, 90, 255), Matiere = "Neon", Cible = "Oeil" }
		end,
		-- Étage 2 : aimant en fer à cheval au dos, cœur de fusion devant le corps, nuée de nanites autour de la tête,
		-- matrice lumineuse sur la tête, corps et tête en verre noir (singularité).
		aimants_supra = function(d, c)
			local y, z = c.y, c.dos + 0.07
			piece(d, "Pole", { 0.16, c.h * 0.45, 0.14 }, { -c.l * 0.18, y, z }, ROUGE)
			piece(d, "Pole", { 0.16, c.h * 0.45, 0.14 }, { c.l * 0.18, y, z }, BLEU)
			piece(d, "Champ", { c.l * 0.36 - 0.16, 0.08, 0.08 }, { 0, y, z }, CYAN, NEON)
		end,
		reacteur_fusion = function(d, c)
			local diametre = math.min(c.l, c.h) * 0.32
			local y = c.y + c.h * 0.08
			piece(d, "Confinement", { diametre * 1.5, diametre * 1.5, 0.06 }, { 0, y, c.avant - 0.03 }, ACIER, {
				axe = "Z",
			})
			piece(
				d,
				"Fusion",
				{ diametre, diametre, diametre },
				{ 0, y, c.avant - diametre * 0.25 },
				rgb(255, 210, 130),
				{
					boule = true,
					materiau = MATERIAU.Neon,
				}
			)
		end,
		nanites = function(d, _, t)
			local essaim = {
				{ t.x - t.l / 2 - 0.12, t.y + t.h * 0.25, t.z },
				{ t.x + t.l / 2 + 0.14, t.y - t.h * 0.1, t.z - t.p * 0.25 },
				{ t.x + t.l * 0.2, t.y + t.h * 0.3, t.avant - 0.12 },
			}
			for _, centre in essaim do
				piece(d, "Nanite", { 0.12, 0.12, 0.12 }, centre, rgb(120, 255, 200), {
					materiau = MATERIAU.Neon,
					angles = { 45, 45, 0 },
				})
			end
		end,
		matrice_neurale = function(d, _, t)
			piece(d, "Matrice", { t.l * 0.7, 0.06, t.p * 0.7 }, { t.x, t.haut + 0.03, t.z }, rgb(230, 70, 200), NEON)
			piece(d, "Lien", { 0.14, 0.14, 0.14 }, { t.x, t.y, t.dos + 0.05 }, rgb(230, 70, 200), {
				boule = true,
				materiau = MATERIAU.Neon,
			})
		end,
		singularite = function()
			return { Couleur = rgb(28, 16, 48), Matiere = "Glass", Cible = "Corps,Tete" }
		end,
		-- Étage 1, portes ajoutées (spec 2026-12-17-armes-etages), aux places encore libres : réservoir d'azote en haut du
		-- dos, gyroscopes sur les flancs, gravure en haut de l'avant, plaque de titane en bas du dos, antenne de l'IA sur
		-- la tête.
		refroidissement_azote = function(d, c)
			local centre = { 0, c.y + c.h * 0.3, c.dos + 0.12 }
			piece(
				d,
				"Azote",
				{ c.l * 0.5, 0.22, 0.22 },
				centre,
				rgb(170, 230, 255),
				{ axe = "X", materiau = MATERIAU.Ice }
			)
		end,
		gyroscopes = function(d, c)
			for _, cote in { -1, 1 } do
				local diametre = math.min(c.h, c.p) * 0.5
				local centre = { cote * (c.l / 2 + 0.03), c.y, c.z }
				piece(d, "Gyroscope", { 0.06, diametre, diametre }, centre, rgb(120, 255, 210), {
					axe = "X",
					materiau = MATERIAU.Neon,
				})
			end
		end,
		gravure_laser = function(d, c)
			local y = c.y + c.h * 0.28
			piece(d, "Gravure", { c.l * 0.5, 0.05, 0.04 }, { 0, y, c.avant - 0.02 }, ROUGE, NEON)
			piece(d, "Gravure", { 0.05, c.h * 0.3, 0.04 }, { 0, y - c.h * 0.12, c.avant - 0.02 }, ROUGE, NEON)
		end,
		alliage_titane = function(d, c)
			local centre = { 0, c.y - c.h * 0.28, c.dos + 0.03 }
			piece(d, "Titane", { c.l * 0.7, c.h * 0.3, 0.06 }, centre, rgb(170, 180, 195), {
				materiau = MATERIAU.DiamondPlate,
			})
		end,
		-- Sur le côté droit de la tête (au-dessus, elle dépasserait les 2,4 studs des plus grands).
		ia_embarquee = function(d, _, t)
			local x, z = t.x + t.l / 2 + 0.03, t.z
			piece(d, "Antenne", { 0.05, 0.3, 0.05 }, { x, t.y + 0.05, z }, SOMBRE, { axe = "Y" })
			piece(d, "Led", { 0.12, 0.12, 0.12 }, { x, t.y + 0.24, z }, rgb(80, 255, 120), {
				boule = true,
				materiau = MATERIAU.Neon,
			})
		end,
		-- Étage 2, portes ajoutées : cristaux sur les épaules, œil d'antimatière, anneau temporel au bas du corps, synapse
		-- en bas de l'avant, étoile naine derrière la tête (au-dessus, elle dépasserait les 2,4 studs).
		cristaux_energie = function(d, c)
			for _, cote in { -1, 1 } do
				local centre = { cote * c.l * 0.32, c.haut + 0.1, c.z }
				piece(d, "Cristal", { 0.2, 0.2, 0.2 }, centre, rgb(90, 255, 200), {
					materiau = MATERIAU.Neon,
					angles = { 45, 0, 45 },
				})
			end
		end,
		coeur_antimatiere = function()
			return { Couleur = rgb(250, 250, 255), Matiere = "Neon", Cible = "Oeil" }
		end,
		distorsion_temporelle = function(d, c)
			local diametre = math.max(c.l, c.p) + 0.2
			piece(d, "Anneau", { diametre, 0.08, diametre }, { c.x, c.bas + 0.08, c.z }, VIOLET, {
				axe = "Y",
				materiau = MATERIAU.Neon,
			})
		end,
		conscience_artificielle = function(d, c)
			local y = c.y - c.h * 0.3
			piece(d, "Synapse", { c.l * 0.45, 0.08, 0.05 }, { 0, y, c.avant - 0.025 }, rgb(255, 120, 220), NEON)
		end,
		etoile_naine = function(d, _, t)
			piece(d, "Etoile", { 0.25, 0.25, 0.25 }, { t.x, t.y + t.h * 0.2, t.dos + 0.18 }, rgb(255, 240, 150), {
				boule = true,
				materiau = MATERIAU.Neon,
			})
		end,
	}

	-- Boîte d'un bloc ou d'une boule sans rotation.
	local function boite(p)
		local c, s = p.CFrame.Position, p.Size
		return {
			x = c.X,
			y = c.Y,
			z = c.Z,
			l = s.X,
			h = s.Y,
			p = s.Z,
			haut = c.Y + s.Y / 2,
			bas = c.Y - s.Y / 2,
			avant = c.Z - s.Z / 2,
			dos = c.Z + s.Z / 2,
		}
	end

	local racine = R.Instance.new("Folder")
	racine.Name = "Robots"
	for _, achat in Reglages.CATALOGUE do -- ordre du catalogue (bas puis étages) : génération déterministe
		local robot = ROBOTS[achat.id]
		if achat.effet.genre ~= "generateur" then
			continue
		end
		assert(robot, `robot manquant pour le générateur {achat.id}`)
		local modele = nouveau("Model", achat.id, racine)
		robot.pieces(modele)
		local corps, tete = modele:FindFirstChild("Corps"), modele:FindFirstChild("Tete")
		modele.PrimaryPart = corps
		local marques = nouveau("Folder", "Marques", modele)
		-- Les marques des portes de son étage : un robot ne quitte pas le tapis de son étage.
		for _, amelioration in Reglages.catalogue(Reglages.ETAGE_DE[achat.id]) do
			if amelioration.effet.genre ~= "ameliorateur" then
				continue
			end
			local dossier = nouveau("Folder", amelioration.id, marques)
			local attributs = MARQUES[amelioration.id](dossier, boite(corps), boite(tete), robot)
			for _, p in dossier:GetChildren() do
				p.Transparency = 1
			end
			for _, nom in { "Couleur", "Matiere", "Cible" } do -- ordre fixe : octets du .rbxm stables
				if attributs and attributs[nom] ~= nil then
					dossier:SetAttribute(nom, attributs[nom])
				end
			end
		end
	end
	return racine
end
