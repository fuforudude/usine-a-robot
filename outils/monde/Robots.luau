-- Les robots (spec 2026-12-13-robots-v2, V3 2026-12-18-v3-combat-tour-par-tour, contrat World) : ReplicatedStorage.Robots,
-- un Model par générateur (identifiant de Reglages.CATALOGUE : les 10 du bas, puis ceux de chaque étage). Le même modèle
-- roule sur les tapis (AnimationPieces), illustre les cartes de l'interface (ApercuRobot) et combat dans l'arène, mis à l'échelle
-- Disposition.ARENE.echelle (x2 de plus pour un boss). RobotsCorrompus.luau en tire la version ennemie.
--
-- Repère de chaque robot : debout, avant vers -Z (LookVector), haut vers +Y, centré sur l'origine en X et Z, dessous des
-- pieds ou des roues à y = 0. PrimaryPart = Corps, un bloc ou une boule SANS rotation : Corps.CFrame vaut
-- CFrame.new(0, hauteur, 0), donc pour poser le robot on place Corps à (point du dessus du tapis + hauteur) orienté dans le
-- sens de la marche, et chaque autre pièce garde son décalage Corps.CFrame:ToObjectSpace(piece.CFrame). Tout tient dans
-- 2,4 x 2,4 x 2,4 studs, marques comprises.
--
-- Le rôle se lit à la silhouette (Reglages.COMBAT.robots[id].role) :
--   attaquant : fin et armé (pièces « Arme » : lame, canon, hache, griffes, crocs) ;
--   tank : large et massif, le plus souvent un « Bouclier » (engrenage, lame de bulldozer, enclume, dalle, écu) ;
--   soigneur : corps rond (boule) et « Croix » verte lumineuse sur la poitrine, parfois une fiole en main ;
--   soutien : « Antenne » lumineuses bleues (deux en général).
-- Chacun garde en plus sa tête, sa couleur et un détail de son usine (boulon, engrenage, câbles, pot d'échappement...).
--
-- CONTRAT DES ANIMATIONS (client/AnimationsRobots les joue ; l'UI n'a qu'à l'appeler) :
--   Corps          PrimaryPart : tout le robot suit Corps (élan, recul, saut, tour sur lui-même).
--   Tete           la tête (hochement), une pièce au moins par robot.
--   BrasArme, Arme le geste : ces pièces tournent ensemble autour de l'attache PivotArme (axe X du repère du robot,
--                  angle positif = vers l'avant et le haut). Facultatives (un robot sans bras se penche en entier).
--   Attachments de Corps : PivotArme (épaule du bras armé, ou base de l'arme) et PointTir (bouche du canon, bout de
--                  l'arme ou antenne : départ d'un tir ou d'un soin). Présents sur chaque robot.
--   Les autres pièces (Oeil, Croix, Antenne, Bouclier...) suivent Corps sans bouger entre elles.
--
-- Marques : dossier Marques > un dossier par améliorateur de l'étage du robot (un robot ne roule que sur son étage). Ses
-- pièces ont Transparency = 1 (le client les rend visibles, Transparency = 0) ; une marque de couleur ou de matière porte
-- les attributs Couleur (Color3), Matiere (nom d'un Enum.Material) et Cible (noms de pièces du robot, enfants directs du
-- modèle, séparés par des virgules). Deux marques sur la même cible : la dernière franchie l'emporte (ordre du tapis, qui
-- est celui de Reglages.catalogue(étage)). Les marques à pièces sont posées d'après la boîte de Corps et de Tete, chacune
-- à sa place (avant, dos, tête, bas du corps) : elles se cumulent sans se recouvrir.
--
-- Budget : au plus 10 pièces visibles par robot neuf, 3 par marque, aucune MeshPart ni script ; seul Corps projette une
-- ombre (le client plafonne les pièces en vol sur les tapis : AnimationPieces, PLAFOND_PIECES).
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
	-- Couleurs des rôles : croix des soigneurs, antennes des soutiens, lames des attaquants.
	local SOIN, SIGNAL, LAME = rgb(90, 255, 140), rgb(90, 200, 255), rgb(215, 225, 235)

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

	-- Repères des rôles.
	local function croix(m, y, z, taille) -- deux pièces ; la seconde un peu en retrait (pas de faces confondues)
		local s = taille or 0.36
		piece(m, "Croix", { s, s / 3, 0.06 }, { 0, y, z }, SOIN, NEON)
		piece(m, "Croix", { s / 3, s, 0.06 }, { 0, y, z + 0.01 }, SOIN, NEON)
	end
	local function antenne(m, x, y, z, hauteur)
		piece(m, "Antenne", { 0.07, hauteur, 0.07 }, { x, y, z }, SIGNAL, { axe = "Y", materiau = MATERIAU.Neon })
	end
	local function paire(m, nom, taille, centre, couleur, options) -- deux pièces symétriques en X
		for _, s in { -1, 1 } do
			piece(m, nom, taille, { s * centre[1], centre[2], centre[3] }, couleur, options)
		end
	end

	-- Chaque robot : ses pièces (dans son repère), l'épaule du geste (pivot) et le point de tir (tir), la couleur vive de
	-- sa peinture (marque du rez) et les pièces que le chromage recouvre (membres et tête, pas le Corps : la peinture
	-- reste visible).
	local ROBOTS = {
		-- Rez-de-chaussée.
		-- Attaquant : petit presseur d'acier à tête jaune, lance-boulon au bras droit.
		presse_boulons = {
			peinture = ROUGE,
			chrome = "Tete,Bras,BrasArme",
			pivot = { 0.45, 1.2, 0 },
			tir = { 0.45, 1.6, -0.2 },
			pieces = function(m)
				paire(m, "Jambe", { 0.22, 0.6, 0.26 }, { 0.17, 0.3, 0 }, SOMBRE)
				piece(m, "Corps", { 0.7, 0.7, 0.55 }, { 0, 0.95, 0 }, ACIER)
				piece(m, "Tete", { 0.55, 0.4, 0.5 }, { 0, 1.5, 0 }, JAUNE)
				paire(m, "Oeil", { 0.14, 0.14, 0.14 }, { 0.13, 1.52, -0.25 }, SOMBRE, { boule = true })
				piece(m, "Bras", { 0.16, 0.6, 0.2 }, { -0.45, 0.95, 0 }, ACIER)
				piece(m, "BrasArme", { 0.16, 0.6, 0.2 }, { 0.45, 0.95, 0 }, ACIER)
				piece(m, "Arme", { 0.12, 0.9, 0.12 }, { 0.45, 1.05, -0.2 }, LAME, { axe = "Y" })
				piece(m, "Arme", { 0.38, 0.24, 0.38 }, { 0.45, 1.6, -0.2 }, ROUGE, { axe = "Y" })
			end,
		},
		-- Tank : monocycle orange sur sa roue, large, un engrenage pour bouclier.
		presse_engrenages = {
			peinture = BLEU,
			chrome = "Roue,Moyeu,Tete,Bras,BrasArme",
			pivot = { 0.98, 1.65, 0 },
			tir = { 0.98, 0.95, -0.3 },
			pieces = function(m)
				piece(m, "Roue", { 0.5, 1, 1 }, { 0, 0.5, 0 }, SOMBRE, { axe = "X", materiau = MATERIAU.Rubber })
				piece(m, "Moyeu", { 0.6, 0.45, 0.45 }, { 0, 0.5, 0 }, ACIER, { axe = "X" })
				piece(m, "Corps", { 1.6, 0.9, 1 }, { 0, 1.4, 0 }, ORANGE)
				piece(m, "Tete", { 0.7, 0.45, 0.6 }, { 0, 2.075, 0 }, ORANGE)
				piece(
					m,
					"Oeil",
					{ 0.24, 0.24, 0.24 },
					{ 0, 2.1, -0.3 },
					JAUNE,
					{ boule = true, materiau = MATERIAU.Neon }
				)
				piece(m, "Bouclier", { 1.1, 1.1, 0.15 }, { 0, 1.35, -0.6 }, ACIER, { axe = "Z" })
				piece(m, "Dent", { 1.45, 0.24, 0.12 }, { 0, 1.35, -0.6 }, ACIER, { angles = { 0, 0, 45 } })
				piece(m, "Dent", { 1.45, 0.24, 0.12 }, { 0, 1.35, -0.6 }, ACIER, { angles = { 0, 0, -45 } })
				piece(m, "Bras", { 0.35, 0.8, 0.45 }, { -0.98, 1.3, 0 }, SOMBRE)
				piece(m, "BrasArme", { 0.35, 0.8, 0.45 }, { 0.98, 1.3, 0 }, SOMBRE)
			end,
		},
		-- Soigneur : boule rouge aux bras-câbles jaunes, prise au bout du câble droit, bobine dans le dos.
		atelier_cables = {
			peinture = CYAN,
			chrome = "Pied,Tete,Bras,BrasArme",
			pivot = { 0.62, 1.25, 0 },
			tir = { 0.62, 0.2, 0 },
			pieces = function(m)
				piece(m, "Pied", { 0.8, 0.25, 0.7 }, { 0, 0.125, 0 }, SOMBRE, CAOUTCHOUC)
				piece(m, "Corps", { 1.1, 1.1, 1.1 }, { 0, 0.8, 0 }, ROUGE, { boule = true })
				piece(m, "Tete", { 0.6, 0.45, 0.55 }, { 0, 1.55, 0 }, ROUGE)
				piece(m, "Oeil", { 0.4, 0.12, 0.05 }, { 0, 1.6, -0.29 }, NOIR)
				croix(m, 0.85, -0.57)
				piece(m, "Bras", { 0.16, 1, 0.16 }, { -0.62, 0.8, 0 }, JAUNE, { axe = "Y", materiau = MATERIAU.Rubber })
				piece(
					m,
					"BrasArme",
					{ 0.16, 1, 0.16 },
					{ 0.62, 0.8, 0 },
					JAUNE,
					{ axe = "Y", materiau = MATERIAU.Rubber }
				)
				piece(m, "Arme", { 0.22, 0.2, 0.22 }, { 0.62, 0.2, 0 }, CUIVRE)
				piece(m, "Bobine", { 0.5, 0.5, 0.5 }, { 0, 0.95, 0.6 }, JAUNE, { axe = "X" })
			end,
		},
		-- Attaquant : char vert à chenilles, tourelle et long canon, pot d'échappement et piston.
		atelier_moteurs = {
			peinture = ORANGE,
			chrome = "Chenille,Tete,Pot",
			pivot = { 0, 1.25, 0 },
			tir = { 0, 1.25, -1.15 },
			pieces = function(m)
				paire(m, "Chenille", { 0.3, 0.45, 1.3 }, { 0.42, 0.225, 0 }, SOMBRE, CAOUTCHOUC)
				piece(m, "Corps", { 0.75, 0.6, 1 }, { 0, 0.75, 0 }, VERT)
				piece(m, "Tete", { 0.55, 0.4, 0.55 }, { 0, 1.25, 0.05 }, VERT)
				paire(m, "Oeil", { 0.14, 0.14, 0.14 }, { 0.13, 1.3, -0.23 }, SOMBRE, { boule = true })
				piece(m, "Pot", { 0.18, 0.6, 0.18 }, { 0.25, 1.35, 0.45 }, ACIER, { axe = "Y" })
				piece(m, "Piston", { 0.14, 0.35, 0.14 }, { -0.25, 1.22, 0.4 }, CUIVRE, { axe = "Y" })
				piece(m, "Arme", { 0.16, 0.16, 0.9 }, { 0, 1.2, -0.65 }, SOMBRE, { axe = "Z" })
				piece(m, "Arme", { 0.26, 0.26, 0.15 }, { 0, 1.2, -1.05 }, ROUGE, { axe = "Z" })
			end,
		},
		-- Soutien : pile noire à bande cuivrée, borne sur la tête, deux antennes, œil vert sur le ventre.
		atelier_batteries = {
			peinture = JAUNE,
			chrome = "Jambe,Tete,Bras",
			pivot = { 0, 1.45, 0 },
			tir = { 0.3, 2.05, 0 },
			pieces = function(m)
				paire(m, "Jambe", { 0.25, 0.45, 0.3 }, { 0.22, 0.225, 0 }, SOMBRE)
				piece(m, "Corps", { 0.85, 1, 0.85 }, { 0, 0.95, 0 }, NOIR)
				piece(m, "Bande", { 0.89, 0.3, 0.89 }, { 0, 1.25, 0 }, CUIVRE)
				piece(m, "Tete", { 0.3, 0.22, 0.3 }, { 0, 1.56, 0 }, ACIER)
				piece(m, "Oeil", { 0.5, 0.12, 0.05 }, { 0, 0.9, -0.43 }, rgb(150, 240, 60), NEON)
				antenne(m, -0.3, 1.75, 0, 0.6)
				antenne(m, 0.3, 1.75, 0, 0.6)
				paire(m, "Bras", { 0.18, 0.55, 0.2 }, { 0.53, 1, 0 }, CUIVRE)
			end,
		},
		-- Soutien : cyan, tête ronde à grosse lentille, deux antennes, parabole au flanc.
		atelier_capteurs = {
			peinture = ROSE,
			chrome = "Jambe,Tete,Parabole",
			pivot = { 0, 1.2, 0 },
			tir = { 0.22, 2.24, 0 },
			pieces = function(m)
				paire(m, "Jambe", { 0.22, 0.5, 0.25 }, { 0.25, 0.25, 0 }, ACIER)
				piece(m, "Corps", { 0.9, 0.7, 0.75 }, { 0, 0.85, 0 }, CYAN)
				piece(m, "Tete", { 0.8, 0.8, 0.8 }, { 0, 1.6, 0 }, CYAN, { boule = true })
				piece(m, "Oeil", { 0.45, 0.45, 0.16 }, { 0, 1.62, -0.32 }, rgb(40, 60, 120), {
					axe = "Z",
					materiau = MATERIAU.Glass,
				})
				antenne(m, -0.22, 2.1, 0, 0.36)
				antenne(m, 0.22, 2.1, 0, 0.36)
				piece(m, "Parabole", { 0.08, 0.55, 0.55 }, { 0.5, 0.95, 0 }, BLANC, { axe = "X" })
			end,
		},
		-- Tank : violet sur sa roue, large, plaque blindée au ventre, deux gros bras à pinces orange.
		atelier_bras = {
			peinture = VERT,
			chrome = "Roue,Tete,Bras,BrasArme,Pince,Arme",
			pivot = { 0.83, 1.4, 0 },
			tir = { 0.83, 0.4, -0.35 },
			pieces = function(m)
				piece(m, "Roue", { 0.7, 0.6, 0.6 }, { 0, 0.3, 0 }, SOMBRE, { axe = "X", materiau = MATERIAU.Rubber })
				piece(m, "Corps", { 1.3, 0.9, 0.9 }, { 0, 1.05, 0 }, VIOLET)
				piece(m, "Tete", { 0.6, 0.45, 0.55 }, { 0, 1.725, 0 }, VIOLET)
				piece(m, "Oeil", { 0.4, 0.1, 0.05 }, { 0, 1.75, -0.3 }, JAUNE, NEON)
				piece(m, "Bouclier", { 1, 0.6, 0.1 }, { 0, 1.05, -0.5 }, ACIER, { materiau = MATERIAU.DiamondPlate })
				piece(m, "Bras", { 0.35, 0.95, 0.42 }, { -0.83, 1.05, 0 }, ACIER)
				piece(m, "BrasArme", { 0.35, 0.95, 0.42 }, { 0.83, 1.05, 0 }, ACIER)
				piece(m, "Pince", { 0.48, 0.34, 0.55 }, { -0.83, 0.4, -0.05 }, ORANGE)
				piece(m, "Arme", { 0.48, 0.34, 0.55 }, { 0.83, 0.4, -0.05 }, ORANGE)
			end,
		},
		-- Tank : bolide bleu blindé, quatre roues, lame de bulldozer devant, gyrophare sur la cabine.
		atelier_chassis = {
			peinture = JAUNE,
			chrome = "Roue,Tete",
			pivot = { 0, 0.6, -0.8 },
			tir = { 0, 0.8, -1.05 },
			pieces = function(m)
				for _, x in { -0.665, 0.665 } do
					for _, z in { -0.5, 0.5 } do
						piece(m, "Roue", { 0.25, 0.55, 0.55 }, { x, 0.275, z }, SOMBRE, {
							axe = "X",
							materiau = MATERIAU.Rubber,
						})
					end
				end
				piece(m, "Corps", { 1.1, 0.6, 1.5 }, { 0, 0.65, 0 }, BLEU)
				piece(m, "Tete", { 0.8, 0.45, 0.6 }, { 0, 1.175, 0.1 }, BLEU)
				paire(m, "Phare", { 0.22, 0.1, 0.05 }, { 0.22, 1.2, -0.225 }, JAUNE, NEON)
				piece(m, "Bouclier", { 1.4, 0.6, 0.12 }, { 0, 0.55, -0.92 }, ACIER, { angles = { -15, 0, 0 } })
				piece(
					m,
					"Gyrophare",
					{ 0.22, 0.22, 0.22 },
					{ 0, 1.5, 0.1 },
					ORANGE,
					{ boule = true, materiau = MATERIAU.Neon }
				)
			end,
		},
		-- Soigneur : boule rose, cerveau sous un dôme de verre, fiole verte dans la main droite.
		atelier_cerveaux = {
			peinture = CYAN,
			chrome = "Jambe,Bras,BrasArme",
			pivot = { 0.58, 1.2, 0 },
			tir = { 0.58, 0.6, -0.05 },
			pieces = function(m)
				paire(m, "Jambe", { 0.25, 0.45, 0.3 }, { 0.25, 0.225, 0 }, ACIER)
				piece(m, "Corps", { 1, 1, 1 }, { 0, 0.9, 0 }, ROSE, { boule = true })
				piece(m, "Tete", { 0.8, 0.8, 0.8 }, { 0, 1.75, 0 }, VERRE, {
					boule = true,
					materiau = MATERIAU.Glass,
					transparence = 0.5,
				})
				piece(m, "Cerveau", { 0.5, 0.5, 0.5 }, { 0, 1.74, 0 }, rgb(255, 150, 190), {
					boule = true,
					materiau = MATERIAU.SmoothPlastic,
				})
				croix(m, 0.95, -0.52, 0.32)
				piece(m, "Bras", { 0.2, 0.55, 0.25 }, { -0.58, 0.95, 0 }, ACIER)
				piece(m, "BrasArme", { 0.2, 0.55, 0.25 }, { 0.58, 0.95, 0 }, ACIER)
				piece(m, "Arme", { 0.2, 0.3, 0.2 }, { 0.58, 0.55, -0.05 }, SOIN, {
					axe = "Y",
					materiau = MATERIAU.Glass,
					transparence = 0.2,
				})
			end,
		},
		-- Attaquant : humanoïde blanc et or, écran noir en guise de visage, épée au poing.
		chaine_robots = {
			peinture = ROUGE,
			chrome = "Jambe,Tete,Bras,BrasArme,Antenne",
			pivot = { 0.52, 1.5, 0 },
			tir = { 0.52, 1.95, -0.2 },
			pieces = function(m)
				paire(m, "Jambe", { 0.28, 0.75, 0.32 }, { 0.2, 0.375, 0 }, BLANC)
				piece(m, "Corps", { 0.8, 0.8, 0.55 }, { 0, 1.15, 0 }, BLANC)
				piece(m, "Tete", { 0.6, 0.5, 0.55 }, { 0, 1.8, 0 }, BLANC)
				piece(m, "Oeil", { 0.48, 0.18, 0.05 }, { 0, 1.83, -0.28 }, NOIR, VITRE)
				piece(m, "Bras", { 0.22, 0.75, 0.28 }, { -0.52, 1.15, 0 }, OR)
				piece(m, "BrasArme", { 0.22, 0.75, 0.28 }, { 0.52, 1.15, 0 }, OR)
				piece(m, "Arme", { 0.08, 1.1, 0.22 }, { 0.52, 1.39, -0.2 }, LAME, { materiau = MATERIAU.Foil })
				piece(m, "Arme", { 0.32, 0.08, 0.14 }, { 0.52, 0.8, -0.2 }, OR)
				piece(m, "Antenne", { 0.06, 0.28, 0.06 }, { 0.2, 2.19, 0 }, OR, { axe = "Y" })
			end,
		},
		-- Étage 1.
		-- Attaquant : drone sarcelle sur son patin, dôme de verre, quatre rotors jaunes, deux canons dessous.
		atelier_drones = {
			pivot = { 0, 0.3, -0.45 },
			tir = { 0, 0.3, -1.15 },
			pieces = function(m)
				piece(m, "Patin", { 0.9, 0.2, 1.1 }, { 0, 0.1, 0 }, SOMBRE, CAOUTCHOUC)
				piece(m, "Corps", { 1.1, 0.5, 1.1 }, { 0, 0.45, 0 }, rgb(60, 180, 160))
				piece(m, "Tete", { 0.7, 0.7, 0.7 }, { 0, 0.85, 0.05 }, rgb(40, 60, 120), {
					boule = true,
					materiau = MATERIAU.Glass,
				})
				piece(m, "Oeil", { 0.34, 0.12, 0.05 }, { 0, 0.55, -0.575 }, JAUNE, NEON)
				for _, sx in { -1, 1 } do
					for _, sz in { -1, 1 } do
						piece(m, "Rotor", { 0.75, 0.08, 0.75 }, { 0.75 * sx, 0.74, 0.75 * sz }, JAUNE, { axe = "Y" })
					end
				end
				paire(m, "Arme", { 0.18, 0.18, 0.7 }, { 0.32, 0.3, -0.8 }, ROUGE, { axe = "Z" })
			end,
		},
		-- Soigneur : androïde argenté au buste rond, visière violette, fiole dans la main droite.
		atelier_androides = {
			pivot = { 0.55, 1.55, 0 },
			tir = { 0.55, 0.72, -0.05 },
			pieces = function(m)
				local argent = rgb(205, 210, 220)
				paire(m, "Jambe", { 0.24, 0.8, 0.28 }, { 0.18, 0.4, 0 }, SOMBRE)
				piece(m, "Corps", { 0.95, 0.95, 0.95 }, { 0, 1.25, 0 }, argent, { boule = true })
				piece(m, "Tete", { 0.48, 0.5, 0.48 }, { 0, 1.95, 0 }, argent)
				piece(m, "Oeil", { 0.4, 0.12, 0.05 }, { 0, 2, -0.265 }, VIOLET, NEON)
				croix(m, 1.3, -0.5, 0.32)
				piece(m, "Bras", { 0.18, 0.75, 0.22 }, { -0.55, 1.2, 0 }, VIOLET)
				piece(m, "BrasArme", { 0.18, 0.75, 0.22 }, { 0.55, 1.2, 0 }, VIOLET)
				piece(m, "Arme", { 0.2, 0.3, 0.2 }, { 0.55, 0.72, -0.05 }, SOIN, {
					axe = "Y",
					materiau = MATERIAU.Glass,
					transparence = 0.2,
				})
			end,
		},
		-- Tank : mecha rouge brique, trapu, cockpit vitré, canon d'épaule, écu au bras gauche, poing droit.
		atelier_mechas = {
			pivot = { 0.85, 1.5, 0 },
			tir = { 0.5, 1.72, -0.65 },
			pieces = function(m)
				local brique = rgb(200, 60, 40)
				paire(m, "Jambe", { 0.42, 0.7, 0.5 }, { 0.33, 0.35, 0 }, SOMBRE)
				piece(m, "Corps", { 1.4, 0.9, 0.95 }, { 0, 1.15, 0 }, brique)
				piece(m, "Tete", { 0.55, 0.4, 0.55 }, { 0, 1.8, 0.05 }, brique)
				piece(m, "Oeil", { 0.45, 0.16, 0.05 }, { 0, 1.82, -0.25 }, CYAN, NEON)
				piece(m, "Canon", { 0.22, 0.22, 0.8 }, { 0.5, 1.72, -0.2 }, SOMBRE, { axe = "Z" })
				piece(m, "Bras", { 0.25, 0.8, 0.4 }, { -0.82, 1.15, 0 }, SOMBRE)
				piece(m, "Bouclier", { 0.14, 1.1, 0.95 }, { -1.03, 1.05, -0.05 }, ACIER, {
					materiau = MATERIAU.DiamondPlate,
				})
				piece(m, "BrasArme", { 0.3, 0.8, 0.4 }, { 0.85, 1.15, 0 }, SOMBRE)
				piece(m, "Arme", { 0.4, 0.35, 0.45 }, { 0.85, 0.6, -0.02 }, brique)
			end,
		},
		-- Attaquant : titan bleu nuit, élancé, bras d'or, cimier d'or, grande épée.
		atelier_titans = {
			pivot = { 0.67, 1.6, 0 },
			tir = { 0.67, 2.15, -0.22 },
			pieces = function(m)
				local nuit = rgb(40, 70, 140)
				paire(m, "Jambe", { 0.34, 0.8, 0.42 }, { 0.26, 0.4, 0 }, SOMBRE)
				piece(m, "Corps", { 1.05, 0.95, 0.7 }, { 0, 1.275, 0 }, nuit)
				piece(m, "Tete", { 0.5, 0.45, 0.5 }, { 0, 1.95, 0 }, nuit)
				piece(m, "Oeil", { 0.4, 0.12, 0.05 }, { 0, 1.98, -0.255 }, OR, NEON)
				piece(m, "Crete", { 0.1, 0.2, 0.5 }, { 0, 2.275, 0 }, OR)
				piece(m, "Bras", { 0.28, 0.85, 0.36 }, { -0.67, 1.25, 0 }, OR)
				piece(m, "BrasArme", { 0.28, 0.85, 0.36 }, { 0.67, 1.25, 0 }, OR)
				piece(m, "Arme", { 0.1, 1.3, 0.26 }, { 0.67, 1.5, -0.22 }, LAME, { materiau = MATERIAU.Foil })
				piece(m, "Arme", { 0.42, 0.1, 0.16 }, { 0.67, 0.82, -0.22 }, OR)
			end,
		},
		-- Tank : colosse noir de forge, couronne d'or, œil de braise, enclume en plastron, marteau de forge.
		forge_colosses = {
			pivot = { 1, 1.65, 0 },
			tir = { 1, 0.45, -0.3 },
			pieces = function(m)
				local fer, noir = rgb(60, 50, 50), rgb(48, 44, 52)
				paire(m, "Jambe", { 0.5, 0.7, 0.6 }, { 0.42, 0.35, 0 }, fer)
				piece(m, "Corps", { 1.6, 1.1, 1 }, { 0, 1.25, 0 }, noir)
				piece(m, "Tete", { 0.7, 0.45, 0.6 }, { 0, 2.025, 0 }, noir)
				piece(m, "Oeil", { 0.5, 0.12, 0.05 }, { 0, 2.05, -0.3 }, ORANGE, NEON)
				piece(m, "Couronne", { 0.8, 0.12, 0.7 }, { 0, 2.31, 0 }, OR, { materiau = MATERIAU.Foil })
				piece(
					m,
					"Bouclier",
					{ 1.1, 0.55, 0.12 },
					{ 0, 1.2, -0.56 },
					rgb(85, 80, 85),
					{ materiau = MATERIAU.Slate }
				)
				piece(m, "Bras", { 0.4, 1.1, 0.5 }, { -1, 1.15, 0 }, fer)
				piece(m, "BrasArme", { 0.4, 1.1, 0.5 }, { 1, 1.15, 0 }, fer)
				piece(m, "Arme", { 0.4, 0.4, 0.6 }, { 1, 0.4, -0.1 }, SOMBRE)
			end,
		},
		-- Soutien : automate de laiton à remontoir (clé dans le dos), œil vert d'horloge, antennes de télégraphe.
		atelier_automates = {
			pivot = { 0, 1.5, 0 },
			tir = { 0.17, 2.3, 0 },
			pieces = function(m)
				local laiton = rgb(200, 160, 70)
				paire(m, "Jambe", { 0.26, 0.75, 0.3 }, { 0.2, 0.375, 0 }, SOMBRE)
				piece(m, "Corps", { 0.85, 0.85, 0.6 }, { 0, 1.175, 0 }, laiton)
				piece(m, "Tete", { 0.5, 0.45, 0.45 }, { 0, 1.825, 0 }, laiton)
				piece(m, "Oeil", { 0.32, 0.12, 0.05 }, { 0, 1.85, -0.25 }, VERT, NEON)
				piece(m, "Cle", { 0.12, 0.12, 0.5 }, { 0, 1.25, 0.55 }, CUIVRE, { axe = "Z" })
				antenne(m, -0.17, 2.18, 0, 0.36)
				antenne(m, 0.17, 2.18, 0, 0.36)
				paire(m, "Bras", { 0.2, 0.75, 0.25 }, { 0.55, 1.15, 0 }, CUIVRE)
			end,
		},
		-- Soutien : exosquelette, pilote sombre dans un cadre orange de sécurité, antennes aux coins du cadre.
		atelier_exosquelettes = {
			pivot = { 0, 1.6, 0 },
			tir = { 0.5, 2.3, 0.45 },
			pieces = function(m)
				paire(m, "Jambe", { 0.36, 0.85, 0.42 }, { 0.28, 0.425, 0 }, ORANGE)
				piece(m, "Corps", { 0.95, 0.85, 0.6 }, { 0, 1.275, 0 }, NOIR)
				piece(m, "Cadre", { 1.15, 0.35, 0.2 }, { 0, 1.6, 0.4 }, ORANGE) -- haut du dos : les marques du dos restent visibles
				piece(m, "Tete", { 0.5, 0.48, 0.5 }, { 0, 1.94, 0 }, ORANGE)
				piece(m, "Oeil", { 0.42, 0.15, 0.05 }, { 0, 1.96, -0.275 }, JAUNE, NEON)
				antenne(m, -0.5, 2, 0.45, 0.6)
				antenne(m, 0.5, 2, 0.45, 0.6)
				paire(m, "Bras", { 0.28, 0.85, 0.34 }, { 0.64, 1.25, 0 }, ORANGE)
			end,
		},
		-- Tank : golem de pierre, massif, rune verte au poitrail et à l'œil, dalle de pierre au bras gauche.
		atelier_golems = {
			pivot = { 0.95, 1.6, 0 },
			tir = { 0.95, 0.5, -0.3 },
			pieces = function(m)
				local pierre, sombre, rune = rgb(120, 118, 112), rgb(95, 92, 88), rgb(110, 255, 140)
				local roche = { materiau = MATERIAU.Slate }
				paire(m, "Jambe", { 0.5, 0.7, 0.55 }, { 0.36, 0.35, 0 }, pierre, roche)
				piece(m, "Corps", { 1.4, 1.05, 0.95 }, { 0, 1.225, 0 }, pierre, roche)
				piece(m, "Tete", { 0.55, 0.45, 0.5 }, { 0, 1.975, 0 }, sombre, roche)
				piece(m, "Oeil", { 0.38, 0.12, 0.05 }, { 0, 2, -0.255 }, rune, NEON)
				piece(
					m,
					"Rune",
					{ 0.3, 0.3, 0.05 },
					{ 0, 1.3, -0.49 },
					rune,
					{ materiau = MATERIAU.Neon, angles = { 0, 0, 45 } }
				)
				piece(m, "Bras", { 0.45, 1.2, 0.55 }, { -0.95, 1.1, 0 }, sombre, roche)
				piece(m, "BrasArme", { 0.45, 1.2, 0.55 }, { 0.95, 1.1, 0 }, sombre, roche)
				piece(m, "Bouclier", { 0.5, 0.9, 0.15 }, { -0.95, 1.05, -0.36 }, pierre, roche)
			end,
		},
		-- Attaquant : goliath d'acier bleu-gris à cornes d'or, hache de guerre.
		forge_goliaths = {
			pivot = { 0.72, 1.6, 0 },
			tir = { 0.72, 1.85, -0.7 },
			pieces = function(m)
				local acier = rgb(80, 95, 115)
				paire(m, "Jambe", { 0.4, 0.75, 0.5 }, { 0.3, 0.375, 0 }, SOMBRE)
				piece(m, "Corps", { 1.1, 1, 0.8 }, { 0, 1.25, 0 }, acier)
				piece(m, "Tete", { 0.55, 0.42, 0.55 }, { 0, 1.96, 0 }, acier)
				piece(m, "Oeil", { 0.45, 0.12, 0.05 }, { 0, 1.98, -0.28 }, ROUGE, NEON)
				piece(m, "Cornes", { 0.9, 0.14, 0.14 }, { 0, 2.24, 0 }, OR, { materiau = MATERIAU.Foil })
				piece(m, "Bras", { 0.32, 1, 0.42 }, { -0.72, 1.2, 0 }, SOMBRE)
				piece(m, "BrasArme", { 0.32, 1, 0.42 }, { 0.72, 1.2, 0 }, SOMBRE)
				piece(m, "Arme", { 0.1, 1.4, 0.1 }, { 0.72, 1.35, -0.22 }, rgb(110, 80, 60), { axe = "Y" })
				piece(m, "Arme", { 0.08, 0.55, 0.5 }, { 0.72, 1.85, -0.47 }, LAME, { materiau = MATERIAU.Foil })
			end,
		},
		-- Étage 2 (palette néon : magenta, émeraude, ivoire et or, cuivre, bleu abysse...).
		-- Soigneur : cyborg magenta au buste rond, moitié droite du visage en chrome à l'œil rouge, bras droit mécanique.
		atelier_cyborgs = {
			pivot = { 0.6, 1.55, 0 },
			tir = { 0.6, 0.75, 0 },
			pieces = function(m)
				local chrome = rgb(205, 212, 222)
				piece(m, "Jambe", { 0.3, 0.75, 0.36 }, { -0.22, 0.375, 0 }, SOMBRE)
				piece(m, "Jambe", { 0.3, 0.75, 0.36 }, { 0.22, 0.375, 0 }, chrome)
				piece(m, "Corps", { 1, 1, 1 }, { 0, 1.2, 0 }, rgb(215, 70, 150), { boule = true })
				piece(m, "Tete", { 0.55, 0.5, 0.5 }, { 0, 1.93, 0 }, rgb(240, 150, 190))
				piece(m, "Plaque", { 0.29, 0.54, 0.54 }, { 0.15, 1.93, 0 }, chrome, { materiau = MATERIAU.Foil })
				piece(m, "Oeil", { 0.14, 0.14, 0.06 }, { 0.15, 1.97, -0.28 }, ROUGE, NEON)
				croix(m, 1.25, -0.52, 0.34)
				piece(m, "Bras", { 0.22, 0.8, 0.26 }, { -0.6, 1.15, 0 }, rgb(215, 70, 150))
				piece(m, "BrasArme", { 0.26, 0.8, 0.3 }, { 0.6, 1.15, 0 }, chrome, { materiau = MATERIAU.Foil })
			end,
		},
		-- Soutien : sentinelle émeraude, araignée de guet sur quatre pattes inclinées, grosse lentille, deux antennes.
		atelier_sentinelles = {
			pivot = { 0, 1.25, 0 },
			tir = { 0.2, 2.35, 0.05 },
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
				piece(m, "Oeil", { 0.5, 0.5, 0.14 }, { 0, 1.82, -0.38 }, rgb(150, 255, 120), {
					axe = "Z",
					materiau = MATERIAU.Neon,
				})
				antenne(m, -0.2, 2.2, 0.05, 0.35)
				antenne(m, 0.2, 2.2, 0.05, 0.35)
			end,
		},
		-- Tank : gardien ivoire, chevalier à l'écu d'or (bras gauche) et à la lance dressée (bras droit), cimier.
		atelier_gardiens = {
			pivot = { 0.7, 1.55, 0 },
			tir = { 0.7, 2.15, 0 },
			pieces = function(m)
				local ivoire = rgb(235, 225, 200)
				paire(m, "Jambe", { 0.36, 0.8, 0.42 }, { 0.26, 0.4, 0 }, SOMBRE)
				piece(m, "Corps", { 1.15, 0.9, 0.7 }, { 0, 1.25, 0 }, ivoire)
				piece(m, "Tete", { 0.55, 0.55, 0.55 }, { 0, 1.975, 0 }, ivoire)
				piece(m, "Oeil", { 0.45, 0.1, 0.06 }, { 0, 2, -0.29 }, rgb(255, 170, 40), NEON)
				piece(m, "Cimier", { 0.12, 0.14, 0.6 }, { 0, 2.32, 0 }, OR)
				piece(m, "Bras", { 0.26, 0.8, 0.32 }, { -0.7, 1.2, 0 }, ivoire)
				piece(m, "Bouclier", { 0.14, 1.15, 0.9 }, { -0.9, 1.15, -0.1 }, OR, { materiau = MATERIAU.Foil })
				piece(m, "BrasArme", { 0.26, 0.8, 0.32 }, { 0.7, 1.2, 0 }, ivoire)
				piece(m, "Arme", { 0.08, 2.2, 0.08 }, { 0.7, 1.1, -0.18 }, ACIER, { axe = "Y" })
			end,
		},
		-- Tank : géant de cuivre, trapu, fournaise lumineuse au ventre, tête ronde, deux cheminées de fonderie au dos.
		fonderie_geants = {
			pivot = { 0.97, 1.7, 0 },
			tir = { 0, 1.15, -0.6 },
			pieces = function(m)
				local cuivre, fer = rgb(190, 105, 60), rgb(70, 55, 45)
				paire(m, "Jambe", { 0.55, 0.65, 0.6 }, { 0.42, 0.325, 0 }, fer)
				piece(m, "Corps", { 1.5, 1.15, 1 }, { 0, 1.225, 0 }, cuivre)
				piece(m, "Fournaise", { 0.8, 0.5, 0.06 }, { 0, 1.15, -0.52 }, ORANGE, NEON)
				piece(m, "Tete", { 0.6, 0.6, 0.6 }, { 0, 2, 0 }, rgb(150, 80, 45), { boule = true })
				piece(m, "Oeil", { 0.36, 0.1, 0.06 }, { 0, 2.03, -0.29 }, JAUNE, NEON)
				paire(m, "Cheminee", { 0.22, 0.5, 0.22 }, { 0.45, 2, 0.3 }, fer, { axe = "Y" })
				piece(m, "Bras", { 0.42, 1.2, 0.5 }, { -0.97, 1.15, 0 }, fer)
				piece(m, "BrasArme", { 0.42, 1.2, 0.5 }, { 0.97, 1.15, 0 }, fer)
			end,
		},
		-- Attaquant : léviathan bleu abysse, serpent de mer dressé sur sa queue, mâchoire à crocs, nageoires.
		forge_leviathans = {
			pivot = { 0, 1.45, -0.25 },
			tir = { 0, 1.55, -1.05 },
			pieces = function(m)
				local abysse, nageoire = rgb(24, 70, 120), rgb(40, 170, 180)
				piece(m, "Queue", { 0.55, 0.6, 0.8 }, { 0, 0.3, 0.8 }, abysse)
				piece(m, "Corps", { 1, 0.8, 1 }, { 0, 0.95, 0 }, abysse)
				piece(m, "Tete", { 0.8, 0.55, 0.85 }, { 0, 1.75, -0.5 }, abysse)
				piece(m, "Oeil", { 0.75, 0.12, 0.06 }, { 0, 1.85, -0.94 }, CYAN, NEON)
				piece(m, "Nageoire", { 0.1, 0.6, 0.7 }, { 0, 1.6, 0.25 }, nageoire, { angles = { 30, 0, 0 } })
				for _, cote in { -1, 1 } do
					piece(m, "Aileron", { 0.6, 0.08, 0.4 }, { 0.75 * cote, 0.9, 0 }, nageoire, {
						angles = { 0, 0, -20 * cote },
					})
				end
				piece(m, "Arme", { 0.7, 0.18, 0.7 }, { 0, 1.38, -0.58 }, rgb(16, 44, 80))
				paire(m, "Arme", { 0.12, 0.3, 0.12 }, { 0.22, 1.55, -0.86 }, BLANC)
			end,
		},
		-- Soutien : mastodonte, éléphant de fonte sur quatre pattes, trompe en avant, deux antennes de relais au dos.
		atelier_mastodontes = {
			pivot = { 0, 1.4, -0.9 },
			tir = { 0.35, 2.25, 0.4 },
			pieces = function(m)
				local fonte = rgb(90, 80, 100)
				for _, p in { { -0.4, -0.4 }, { 0.4, -0.4 }, { -0.4, 0.4 }, { 0.4, 0.4 } } do
					piece(m, "Patte", { 0.35, 0.7, 0.35 }, { p[1], 0.35, p[2] }, SOMBRE)
				end
				piece(m, "Corps", { 1.2, 0.9, 1.5 }, { 0, 1.15, 0 }, fonte)
				-- Tête assez en arrière pour que la nuée de nanites (marque de l'étage 2) tienne devant elle.
				piece(m, "Tete", { 0.75, 0.7, 0.55 }, { 0, 1.6, -0.7 }, fonte)
				piece(m, "Oeil", { 0.5, 0.1, 0.05 }, { 0, 1.75, -1 }, rgb(255, 170, 40), NEON)
				piece(m, "Trompe", { 0.22, 0.9, 0.22 }, { 0, 0.95, -0.9 }, SOMBRE)
				antenne(m, -0.35, 1.85, 0.4, 0.8)
				antenne(m, 0.35, 1.85, 0.4, 0.8)
			end,
		},
		-- Attaquant : béhémoth vert sombre, voûté, corne frontale d'ivoire, griffes au bras droit.
		atelier_behemoths = {
			pivot = { 0.87, 1.55, 0 },
			tir = { 0.87, 0.55, -0.95 },
			pieces = function(m)
				local vert = rgb(40, 90, 60)
				paire(m, "Jambe", { 0.5, 0.7, 0.6 }, { 0.38, 0.35, 0 }, SOMBRE)
				piece(m, "Corps", { 1.3, 1.1, 1.1 }, { 0, 1.25, 0 }, vert)
				piece(m, "Tete", { 0.7, 0.5, 0.6 }, { 0, 1.85, -0.35 }, vert)
				piece(m, "Oeil", { 0.5, 0.1, 0.05 }, { 0, 1.88, -0.675 }, rgb(200, 255, 80), NEON)
				piece(m, "Corne", { 0.14, 0.45, 0.14 }, { 0, 2.15, -0.4 }, rgb(235, 225, 200), { axe = "Y" })
				piece(m, "Bras", { 0.4, 1.1, 0.5 }, { -0.87, 1.05, 0 }, SOMBRE)
				piece(m, "BrasArme", { 0.4, 1.1, 0.5 }, { 0.87, 1.05, 0 }, SOMBRE)
				for _, dx in { -0.13, 0.13 } do
					piece(m, "Arme", { 0.1, 0.1, 0.75 }, { 0.87 + dx, 0.55, -0.55 }, rgb(235, 225, 200))
				end
			end,
		},
		-- Soigneur : hydre turquoise à trois têtes sur un corps rond, croix verte au poitrail.
		atelier_hydres = {
			pivot = { 0, 1.3, -0.3 },
			tir = { 0, 1.62, -0.7 },
			pieces = function(m)
				local ecaille, ventre = rgb(30, 150, 150), rgb(20, 100, 110)
				piece(m, "Socle", { 1.1, 0.5, 1.2 }, { 0, 0.25, 0.1 }, ventre)
				piece(m, "Corps", { 1, 1, 1 }, { 0, 0.9, 0 }, ecaille, { boule = true })
				piece(m, "Tete", { 0.55, 0.5, 0.65 }, { 0, 1.55, -0.3 }, ecaille)
				piece(m, "Oeil", { 0.45, 0.1, 0.05 }, { 0, 1.62, -0.65 }, JAUNE, NEON)
				croix(m, 0.85, -0.52, 0.3)
				-- Les deux têtes de côté, au bout de leur cou penché vers l'extérieur.
				for _, cote in { -1, 1 } do
					piece(
						m,
						"Cou",
						{ 0.3, 1, 0.3 },
						{ 0.55 * cote, 1.55, -0.1 },
						ecaille,
						{ angles = { 0, 0, -25 * cote } }
					)
					piece(m, "Crane", { 0.4, 0.4, 0.5 }, { 0.75 * cote, 2.05, -0.2 }, ecaille)
				end
			end,
		},
		-- Attaquant : dragon pourpre aux ailes de cuivre, gueule de braise en avant, queue à pointe.
		forge_dragons = {
			pivot = { 0, 1.7, -0.3 },
			tir = { 0, 1.65, -1.05 },
			pieces = function(m)
				local pourpre = rgb(110, 30, 60)
				paire(m, "Jambe", { 0.45, 0.7, 0.55 }, { 0.35, 0.35, 0.1 }, SOMBRE)
				piece(m, "Corps", { 1.1, 0.9, 1.2 }, { 0, 1.15, 0 }, pourpre)
				piece(m, "Tete", { 0.6, 0.5, 0.75 }, { 0, 1.9, -0.5 }, pourpre)
				piece(m, "Oeil", { 0.5, 0.1, 0.05 }, { 0, 1.97, -0.9 }, ORANGE, NEON)
				piece(m, "Arme", { 0.5, 0.16, 0.6 }, { 0, 1.6, -0.62 }, ORANGE, NEON)
				for _, cote in { -1, 1 } do
					piece(m, "Aile", { 0.9, 0.08, 0.8 }, { 0.75 * cote, 1.75, 0.3 }, CUIVRE, {
						angles = { 0, 0, 30 * cote },
						materiau = MATERIAU.Foil,
					})
				end
				piece(m, "Queue", { 0.3, 0.3, 0.6 }, { 0, 0.85, 0.85 }, pourpre)
				piece(m, "Crete", { 0.08, 0.3, 0.5 }, { 0, 1.72, 0.2 }, CUIVRE)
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
			piece(d, "AntenneIA", { 0.05, 0.3, 0.05 }, { x, t.y + 0.05, z }, SOMBRE, { axe = "Y" })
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
		-- Attaches du contrat des animations, dans le repère de Corps (sans rotation : un simple décalage).
		for _, repere in { { "PivotArme", robot.pivot }, { "PointTir", robot.tir } } do -- ordre fixe : octets stables
			local point = repere[2]
			local attache = nouveau("Attachment", repere[1], corps)
			attache.CFrame = R.CFrame.new(point[1], point[2] - corps.CFrame.Position.Y, point[3])
		end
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
