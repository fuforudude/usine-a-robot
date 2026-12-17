-- Les armes (spec 2026-12-16-armes-course-portail, contrat World de Disposition) : ServerStorage.Armes, un Tool par
-- achat d'effet « arme », nommé par son id, avec sa Part « Handle ». Gameplay le clone dans le Backpack et le renomme.
-- Style de l'usine : métal peint, formes trapues, une touche lumineuse pour les armes à distance.
--
-- Repère d'une arme (tel qu'écrit dans MODELES) : la poignée (Handle) à l'origine, l'arme pointe vers -Z, le haut vers
-- +Y. Avec Grip à l'identité, la main tient le centre du Handle ainsi, l'arme pointée devant le joueur (R15 et R6) :
-- c'est la tenue des armes à distance ; GRIPS remonte la main en haut d'une crosse de pistolet. Corps à corps (spec
-- 2026-12-17-armes-etages) : le Grip bascule l'arme d'un quart de tour, tête vers le haut, comme une arme brandie ; le
-- modèle, lui, garde son repère (les porte-armes de Parcelles.luau en dépendent). Tout est ramené à ECHELLE (2/3 des
-- mesures écrites, à l'échelle du personnage). Au plus 5 pièces par arme : Parcelles.luau en pose une copie agrandie sur chaque porte-arme
-- (budget de pièces de la carte).
-- Les pièces sont rangées sous le Handle et soudées à lui par une Weld rangée dans la pièce : ses deux bouts sont ses
-- ancêtres, donc existent avant elle quand rojo serve la crée (voir le piège des Ref dans CLAUDE.md). Pas de
-- WeldConstraint : son décalage (CFrame0/CFrame1, cachés) n'est pas écrit par Lune, les pièces tombaient toutes au
-- centre du Handle dans la main.
return function(R, _Disposition, Reglages)
	local MATERIAU = R.Enum.Material
	local function rgb(r, v, b)
		return R.Color3.fromRGB(r, v, b)
	end
	local SOMBRE, ACIER, BLANC = rgb(52, 58, 70), rgb(150, 160, 172), rgb(240, 242, 245)
	local ROUGE, ORANGE, JAUNE = rgb(226, 72, 66), rgb(245, 140, 50), rgb(250, 200, 60)
	local CYAN, VIOLET, ROSE, OR = rgb(80, 210, 230), rgb(145, 95, 215), rgb(240, 90, 220), rgb(255, 190, 40)
	local ELECTRIQUE = rgb(150, 200, 255)
	local NEON = { materiau = MATERIAU.Neon }
	local ECHELLE = 2 / 3
	local GAINE = { materiau = MATERIAU.Fabric } -- poignée caoutchoutée

	-- Chaque arme : ses pièces { nom, taille, centre, couleur, options } ; la première est le Handle.
	-- options : axe ("X", "Y", "Z" : cylindre, taille telle qu'on la voit), boule, materiau.
	local MODELES = {
		-- Clé à molette : manche gainé, tige plate, tête à mâchoire ouverte et molette dorée.
		cuve = {
			{ "Handle", { 0.5, 0.55, 1.6 }, { 0, 0, 0.2 }, ORANGE, GAINE },
			{ "Tige", { 0.3, 0.7, 2.4 }, { 0, 0, -1.8 }, ACIER },
			{ "Tete", { 0.45, 2, 0.8 }, { 0, 0.1, -3.3 }, ACIER },
			{ "Machoire", { 0.45, 0.55, 1.3 }, { 0, 0.82, -4.25 }, ACIER },
			{ "Molette", { 0.6, 0.6, 1 }, { 0, -0.45, -4.1 }, OR, { axe = "Z" } },
		},
		-- Masse hydraulique : long manche, tête rouge traversée d'un piston, bague de pression lumineuse.
		antenne = {
			{ "Handle", { 0.5, 0.5, 1.6 }, { 0, 0, 0.3 }, SOMBRE, GAINE },
			{ "Manche", { 0.4, 0.4, 3.2 }, { 0, 0, -2.1 }, ACIER, { axe = "Z" } },
			{ "Tete", { 1.6, 2.4, 1.6 }, { 0, 0, -4.4 }, ROUGE, { axe = "Y" } },
			{ "Piston", { 0.9, 3.4, 0.9 }, { 0, 0, -4.4 }, ACIER, { axe = "Y" } },
			{ "Bague", { 1.75, 0.5, 1.75 }, { 0, 0, -4.4 }, ORANGE, { axe = "Y", materiau = MATERIAU.Neon } },
		},
		-- Pistolet à rivets : crosse, corps orange, barillet de rivets jaune, canon et rivet doré.
		cheminee = {
			{ "Handle", { 0.5, 1.3, 0.7 }, { 0, -0.2, 0.1 }, SOMBRE, GAINE },
			{ "Corps", { 0.8, 1, 2.4 }, { 0, 0.9, -0.6 }, ORANGE },
			{ "Barillet", { 1, 1.1, 1.1 }, { 0, 1.55, 0.2 }, JAUNE, { axe = "X" } },
			{ "Canon", { 0.5, 0.5, 1.4 }, { 0, 1, -2.4 }, ACIER, { axe = "Z" } },
			{ "Rivet", { 0.3, 0.3, 0.5 }, { 0, 1, -3.3 }, OR, { axe = "Z" } },
		},
		-- Fusil laser : corps blanc, crosse sombre, canon d'acier et cellule d'énergie cyan sur le dessus.
		panneaux_solaires = {
			{ "Handle", { 0.45, 1.2, 0.6 }, { 0, -0.2, 0 }, SOMBRE, GAINE },
			{ "Corps", { 0.7, 0.9, 3.6 }, { 0, 0.75, -0.8 }, BLANC },
			{ "Crosse", { 0.55, 0.7, 0.8 }, { 0, 0.75, 1.2 }, SOMBRE }, -- courte : plus longue, elle traverse le bras
			{ "Canon", { 0.4, 0.4, 1.6 }, { 0, 0.8, -3.4 }, ACIER, { axe = "Z" } },
			{ "Cellule", { 0.3, 0.3, 3 }, { 0, 1.3, -0.9 }, CYAN, NEON },
		},
		-- Canon à plasma : fût violet cerclé d'or, large bouche et noyau de plasma lumineux. Au gabarit du fusil laser en
		-- un peu plus massif (QA : plus gros, il cachait le personnage en vue à la troisième personne).
		entrepot = {
			{ "Handle", { 0.5, 1.2, 0.7 }, { 0, -0.2, 0.2 }, SOMBRE, GAINE },
			{ "Fut", { 1, 1, 3.6 }, { 0, 0.8, -1 }, VIOLET, { axe = "Z" } },
			{ "Bobine", { 1.2, 1.2, 0.4 }, { 0, 0.8, -0.3 }, OR, { axe = "Z" } },
			{ "Bouche", { 1.3, 1.3, 0.5 }, { 0, 0.8, -2.9 }, SOMBRE, { axe = "Z" } },
			{ "Noyau", { 0.9, 0.9, 0.9 }, { 0, 0.8, -3.15 }, ROSE, { boule = true, materiau = MATERIAU.Neon } },
		},
		-- Tronçonneuse (étage 1) : poignée gainée, moteur jaune, guide d'acier bordé de sa chaîne sombre, nez arrondi.
		tronconneuse = {
			{ "Handle", { 0.5, 0.55, 1.4 }, { 0, 0, 0.3 }, SOMBRE, GAINE },
			{ "Moteur", { 1, 1.3, 1.7 }, { 0, 0.1, -1.1 }, JAUNE },
			{ "Guide", { 0.2, 0.8, 3.2 }, { 0, 0, -3.5 }, ACIER },
			{ "Chaine", { 0.14, 1.05, 3.3 }, { 0, 0, -3.5 }, SOMBRE, { materiau = MATERIAU.DiamondPlate } },
			{ "Nez", { 0.14, 1.05, 1.05 }, { 0, 0, -5.15 }, SOMBRE, { axe = "X" } },
		},
		-- Lance-éclairs (étage 2) : crosse, corps d'acier sombre, bobine de cuivre, canon et électrode bleu électrique.
		lance_eclairs = {
			{ "Handle", { 0.5, 1.2, 0.7 }, { 0, -0.2, 0.2 }, SOMBRE, GAINE },
			{ "Corps", { 0.8, 0.9, 2.6 }, { 0, 0.8, -0.7 }, ACIER },
			{ "Bobine", { 1.2, 1.2, 1.4 }, { 0, 0.8, -1.2 }, OR, { axe = "Z", materiau = MATERIAU.Foil } },
			{ "Canon", { 0.45, 0.45, 1.4 }, { 0, 0.8, -2.6 }, SOMBRE, { axe = "Z" } },
			{
				"Electrode",
				{ 0.7, 0.7, 0.7 },
				{ 0, 0.8, -3.4 },
				ELECTRIQUE,
				{ boule = true, materiau = MATERIAU.Neon },
			},
		},
	}

	-- Hauteur de la main sur le Handle (studs) : en haut de la crosse des armes à feu, au milieu sinon.
	local GRIPS = { cheminee = 0.35, panneaux_solaires = 0.35, entrepot = 0.35, lance_eclairs = 0.35 }

	local function piece(d)
		local nom, taille, centre, couleur, o = d[1], d[2], d[3], d[4], d[5] or {}
		local p = R.Instance.new("Part")
		p.Name = nom
		local cf = R.CFrame.new(centre[1] * ECHELLE, centre[2] * ECHELLE, centre[3] * ECHELLE)
		local x, y, z = taille[1] * ECHELLE, taille[2] * ECHELLE, taille[3] * ECHELLE
		if o.axe then
			p.Shape = R.Enum.PartType.Cylinder -- l'axe d'un cylindre Roblox est son X
			if o.axe == "Y" then
				x, y, cf = y, x, cf * R.CFrame.Angles(0, 0, math.pi / 2)
			elseif o.axe == "Z" then
				x, z, cf = z, x, cf * R.CFrame.Angles(0, math.pi / 2, 0)
			end
		elseif o.boule then
			p.Shape = R.Enum.PartType.Ball
		end
		p.Size = R.Vector3.new(x, y, z)
		p.CFrame = cf
		p.Color = couleur
		p.Material = o.materiau or MATERIAU.Metal
		p.Anchored = false
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.Massless = true
		p.TopSurface = R.Enum.SurfaceType.Smooth
		p.BottomSurface = R.Enum.SurfaceType.Smooth
		return p
	end

	local armes = R.Instance.new("Folder")
	armes.Name = "Armes"
	for _, achat in Reglages.CATALOGUE do
		if achat.effet.genre ~= "arme" then
			continue
		end
		local modele = assert(MODELES[achat.id], `arme sans modèle : {achat.id}`)
		local outil = R.Instance.new("Tool")
		outil.Name = achat.id
		outil.RequiresHandle = true
		outil.CanBeDropped = false
		outil.Grip = R.CFrame.new(0, (GRIPS[achat.id] or 0) * ECHELLE, 0)
		if not achat.effet.arme.distance then
			outil.Grip *= R.CFrame.Angles(-math.pi / 2, 0, 0) -- la tête (-Z du modèle) monte
		end
		local handle = piece(modele[1])
		handle.Parent = outil
		for i = 2, #modele do
			local p = piece(modele[i])
			p.Parent = handle
			local soudure = R.Instance.new("Weld")
			soudure.Part0 = handle
			soudure.Part1 = p
			soudure.C0 = handle.CFrame:Inverse() * p.CFrame
			soudure.Parent = p
		end
		outil.Parent = armes
	end
	return armes
end
