--!strict
-- Lecture 3D d'une partie de tower defense (spec 2026-12-22-tower-defense), purement locale : Interface/TowerDefense
-- applique chaque EvenementTD à l'état (partage/VueTowerDefense) puis le passe ici. Les ennemis avancent le long du
-- chemin d'après leur dernier « mouvement » (aucune position n'est envoyée).
-- Fluidité : modèles et effets sont réutilisés (réserves), et tous les ennemis bougent d'un seul BulkMoveTo par image.
-- Effets par rôle, à la couleur du rôle : attaquant trait et impact, tank onde au sol, soigneur faisceau et éclat,
-- soutien faisceau (or : renforce, violet : affaiblit) ; spéciale : grande onde sous le robot. Sous les pieds d'un
-- robot ou d'un ennemi touché par un effet qui dure, un anneau de couleur.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Disposition = require(ReplicatedStorage.Partage.Disposition)
local Reglages = require(ReplicatedStorage.Partage.Reglages)
local ReglesTowerDefense = require(ReplicatedStorage.Partage.ReglesTowerDefense)
local VueCombat = require(ReplicatedStorage.Partage.VueCombat)
local VueTowerDefense = require(ReplicatedStorage.Partage.VueTowerDefense)
local AnimationsRobots = require(script.Parent.AnimationsRobots)
local ApercuRobot = require(script.Parent.Interface.Composants.ApercuRobot)
local Style = require(script.Parent.Interface.Style)
local Textes = require(script.Parent.Interface.Textes)

local TD, PLAN = Reglages.TOWER_DEFENSE, Disposition.TOWER_DEFENSE

local DUREE_GESTE = 0.45 -- s : animation d'une capacité (les robots rapides agissent toutes les secondes)
local VOL = 0.15 -- s : un ennemi détruit reste le temps que le tir arrive
-- Une partie coop en infini dépasse 900 cibles par seconde : on n'en anime qu'une partie, les barres restent justes.
local CIBLES_PAR_ACTION = 3
local EFFETS_PAR_SECONDE = 60
local TEINTE_CORROMPU = Color3.fromRGB(34, 12, 18)
local COULEURS_EFFET: { [string]: Color3 } = {
	ralenti = Color3.fromRGB(90, 220, 255),
	bloque = Color3.fromRGB(60, 110, 255),
	affaibli = Style.COULEURS.violet,
	renforce = Style.COULEURS.argent,
}

type Visuel = {
	cle: string, -- réserve d'où il vient
	numero: number, -- id courant, 0 une fois rendu à la réserve (arrête les gestes en cours)
	modele: Model,
	corps: BasePart,
	parts: { BasePart }, -- tout sauf le corps, anneau compris
	decalages: { CFrame }, -- leur place dans le repère du corps
	couleurs: { [BasePart]: Color3 },
	hauteur: number, -- du sol au corps, à l'échelle
	anneau: BasePart,
	effet: string?,
	gui: BillboardGui,
	fond: Frame,
	remplissage: Frame,
	texte: TextLabel,
	cadre: CFrame, -- du corps
	occupe: boolean,
	panneFin: number?, -- temps de partie où la panne finit
}

local LectureTD = {}

local dossier: Folder? = nil
local partie: VueTowerDefense.Partie? = nil
local origine = Vector3.zero
local ennemis: { [number]: Visuel } = {}
local robots: { [number]: Visuel } = {}
local reserves: { [string]: { Visuel } } = {}
local reserveEffets: { [Enum.PartType]: { Part } } = {}
local quota: VueTowerDefense.Quota = { debut = 0, pris = 0 }
local boucle: RBXScriptConnection? = nil
local base: { fond: Frame, remplissage: Frame }? = nil -- la barre de la base
local basePosition = Vector3.zero
local vieBaseVue = 0
local aBouger: { BasePart } = {}
local cadres: { CFrame } = {}

local function inerte(part: BasePart)
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
end

--- Copie inerte du modèle d'un robot, à l'échelle, et la hauteur de son corps au-dessus du sol. corrompu : version
--- ennemie. Sans modèle, un bloc de la couleur de son rôle.
function LectureTD.creerModele(robot: string, corrompu: boolean, echelle: number): (Model, number)
	local principal = ReplicatedStorage:FindFirstChild("Robots")
	local corrompus = ReplicatedStorage:FindFirstChild(Disposition.NOMS.robotsCorrompus)
	local source = if corrompu and corrompus then corrompus:FindFirstChild(robot) else nil
	local assombrir = false
	if not source then
		source = if principal then principal:FindFirstChild(robot) else nil
		assombrir = corrompu
	end
	local modele: Model
	if source and source:IsA("Model") and source.PrimaryPart then
		modele = source:Clone()
		local marques = modele:FindFirstChild("Marques")
		if marques then
			marques:Destroy()
		end
	else
		modele = Instance.new("Model")
		local bloc = Instance.new("Part")
		bloc.Name = "Corps"
		bloc.Size = Vector3.new(1.6, 2.4, 1.6)
		bloc.Position = Vector3.new(0, 1.2, 0)
		bloc.Color = ApercuRobot.COULEURS_ROLE[ApercuRobot.role(robot) or "tank"]
		bloc.Parent = modele
		modele.PrimaryPart = bloc
		assombrir = corrompu
	end
	for _, part in modele:GetDescendants() do
		if part:IsA("BasePart") then
			inerte(part)
			part.CastShadow = false
			if assombrir then
				part.Color = part.Color:Lerp(TEINTE_CORROMPU, 0.6)
			end
		end
	end
	local hauteur = (modele.PrimaryPart :: BasePart).Position.Y -- contrat World : pieds à y = 0, Corps au pivot
	modele:ScaleTo(echelle)
	return modele, hauteur * echelle
end

local function barre(adorne: BasePart, largeur: number, decalageY: number): (BillboardGui, Frame, Frame, TextLabel)
	local gui = Instance.new("BillboardGui")
	gui.Name = "Vie"
	gui.Size = UDim2.fromOffset(largeur, 26)
	gui.StudsOffset = Vector3.new(0, decalageY, 0)
	gui.AlwaysOnTop = true
	gui.LightInfluence = 0
	gui.MaxDistance = 300
	gui.Adornee = adorne
	local texte = Style.texte(gui, "Texte", "", { titre = true, contour = 1.5, tailleMin = 9, tailleMax = 14 })
	texte.Size = UDim2.new(1, 0, 0, 16)
	local fond = Instance.new("Frame")
	fond.Name = "Fond"
	fond.AnchorPoint = Vector2.new(0.5, 1)
	fond.Position = UDim2.fromScale(0.5, 1)
	fond.Size = UDim2.new(1, -4, 0, 7)
	fond.BackgroundColor3 = Style.COULEURS.fondSombre
	fond.BorderSizePixel = 0
	Style.contour(fond, 1.5)
	local remplissage = Instance.new("Frame")
	remplissage.Name = "Remplissage"
	remplissage.BorderSizePixel = 0
	remplissage.Size = UDim2.fromScale(1, 1)
	remplissage.Parent = fond
	fond.Parent = gui
	gui.Parent = adorne
	return gui, fond, remplissage, texte
end

--- Barre de vie : montrée seulement entamée (ou toujours : boss, base).
local function majVie(fond: Frame, remplissage: Frame, vie: number, vieMax: number, toujours: boolean)
	local fraction = VueCombat.fraction(vie, vieMax)
	fond.Visible = toujours or fraction < 1
	remplissage.Size = UDim2.fromScale(fraction, 1)
	remplissage.BackgroundColor3 = if fraction > 0.5
		then Style.COULEURS.accent
		elseif fraction > 0.25 then Style.COULEURS.orange
		else Style.COULEURS.danger
end

local function placer(v: Visuel, cadre: CFrame)
	v.cadre = cadre
	v.corps.CFrame = cadre
	for i, part in v.parts do
		part.CFrame = cadre * v.decalages[i]
	end
end

local function creerVisuel(cle: string, robot: string, corrompu: boolean, echelle: number, boss: boolean): Visuel
	local modele, hauteur = LectureTD.creerModele(robot, corrompu, echelle)
	local corps = modele.PrimaryPart :: BasePart
	local anneau = Instance.new("Part")
	anneau.Name = "Anneau"
	anneau.Shape = Enum.PartType.Cylinder
	anneau.Material = Enum.Material.Neon
	anneau.Size = Vector3.new(0.12, 2.2 * echelle, 2.2 * echelle)
	anneau.Transparency = 1
	anneau.CastShadow = false
	inerte(anneau)
	local parts: { BasePart } = {}
	local decalages: { CFrame } = {}
	local couleurs: { [BasePart]: Color3 } = {}
	for _, part in modele:GetDescendants() do
		if part:IsA("BasePart") then
			couleurs[part] = part.Color
			if part ~= corps then
				table.insert(parts, part)
				table.insert(decalages, corps.CFrame:ToObjectSpace(part.CFrame))
			end
		end
	end
	table.insert(parts, anneau)
	table.insert(decalages, CFrame.new(0, 0.1 - hauteur, 0) * CFrame.Angles(0, 0, math.pi / 2))
	anneau.Parent = modele
	local boite, taille = modele:GetBoundingBox()
	local sommet = boite.Position.Y + taille.Y / 2 - corps.Position.Y
	local gui, fond, remplissage, texte = barre(corps, if boss then 110 else 46, sommet + 0.7)
	return {
		cle = cle,
		numero = 0,
		modele = modele,
		corps = corps,
		parts = parts,
		decalages = decalages,
		couleurs = couleurs,
		hauteur = hauteur,
		anneau = anneau,
		effet = nil,
		gui = gui,
		fond = fond,
		remplissage = remplissage,
		texte = texte,
		cadre = CFrame.identity,
		occupe = false,
		panneFin = nil,
	}
end

local function prendre(robot: string, corrompu: boolean, boss: boolean, numero: number): Visuel
	local cle = `{corrompu}:{boss}:{robot}`
	local libres = reserves[cle]
	local v = if libres then table.remove(libres) else nil
	if not v then
		v = creerVisuel(cle, robot, corrompu, PLAN.echelle * (if boss then PLAN.echelleBoss else 1), boss)
	end
	local pris = v :: Visuel
	pris.numero = numero
	pris.effet = nil
	pris.anneau.Transparency = 1
	pris.texte.Text = if boss then Textes.tdBoss else ""
	return pris
end

local function rendre(v: Visuel)
	v.numero = 0
	v.panneFin = nil
	for part, couleur in v.couleurs do
		part.Color = couleur
	end
	v.modele.Parent = nil
	local libres = reserves[v.cle]
	if not libres then
		libres = {}
		reserves[v.cle] = libres
	end
	table.insert(libres, v)
end

-- Effets (réserve de parts) --------------------------------------------------------------------------------------------

local function effet(
	forme: Enum.PartType,
	couleur: Color3,
	taille: Vector3,
	cadre: CFrame,
	tailleFin: Vector3,
	duree: number
)
	local parent = dossier
	if not parent then
		return
	end
	local libres: { Part } = reserveEffets[forme] or {}
	reserveEffets[forme] = libres
	local trouvee: Part? = table.remove(libres)
	if not trouvee then
		local neuve = Instance.new("Part")
		neuve.Shape = forme
		neuve.Material = Enum.Material.Neon
		neuve.CastShadow = false
		inerte(neuve)
		trouvee = neuve
	end
	local prise = trouvee :: Part
	prise.Color = couleur
	prise.Size = taille
	prise.CFrame = cadre
	prise.Transparency = 0.15
	prise.Parent = parent
	local tween = TweenService:Create(prise, TweenInfo.new(duree, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = tailleFin,
		Transparency = 1,
	})
	tween.Completed:Once(function()
		if dossier == parent then
			prise.Parent = nil
			table.insert(libres, prise)
		end
	end)
	tween:Play()
end

local function eclat(au: Vector3, couleur: Color3, taille: number)
	effet(Enum.PartType.Ball, couleur, Vector3.one * taille * 0.4, CFrame.new(au), Vector3.one * taille, 0.25)
end

local function trait(de: Vector3, vers: Vector3, couleur: Color3, epaisseur: number)
	local longueur = (vers - de).Magnitude
	if longueur < 0.1 then
		return
	end
	effet(
		Enum.PartType.Block,
		couleur,
		Vector3.new(epaisseur, epaisseur, longueur),
		CFrame.lookAt((de + vers) / 2, vers),
		Vector3.new(0.05, 0.05, longueur),
		0.22
	)
end

local function onde(au: Vector3, couleur: Color3, rayon: number)
	effet(
		Enum.PartType.Cylinder,
		couleur,
		Vector3.new(0.2, rayon, rayon),
		CFrame.new(au) * CFrame.Angles(0, 0, math.pi / 2),
		Vector3.new(0.2, rayon * 2, rayon * 2),
		0.35
	)
end

--- Combien de ces effets montrer maintenant (plafond commun à toute la partie).
local function accorder(voulu: number): number
	return VueTowerDefense.quota(quota, os.clock(), voulu, EFFETS_PAR_SECONDE)
end

-- Boucle ---------------------------------------------------------------------------------------------------------------

local function montrerEffet(v: Visuel, nom: string?)
	if v.effet == nom then
		return
	end
	v.effet = nom
	v.anneau.Transparency = if nom then 0.35 else 1
	if nom then
		v.anneau.Color = COULEURS_EFFET[nom]
	end
end

local function image()
	local p = partie
	if not p then
		return
	end
	local temps = ReglesTowerDefense.tempsPartie(p.horloge, Workspace:GetServerTimeNow())
	table.clear(aBouger)
	table.clear(cadres)
	for id, v in ennemis do
		local ennemi = p.ennemis[id]
		if ennemi then
			local distance = ReglesTowerDefense.distanceEnnemi(p.carte, ennemi.mouvement, temps)
			local point, lacet = ReglesTowerDefense.pointChemin(p.carte, distance)
			local pas = if ennemi.mouvement.vitesse > 0 then math.abs(math.sin(temps * 7 + id)) * 0.25 else 0
			local cadre = CFrame.new(origine + Vector3.new(point.x, v.hauteur + pas, point.z))
				* CFrame.Angles(0, math.rad(lacet), 0)
			v.cadre = cadre
			table.insert(aBouger, v.corps)
			table.insert(cadres, cadre)
			for i, part in v.parts do
				table.insert(aBouger, part)
				table.insert(cadres, cadre * v.decalages[i])
			end
			montrerEffet(v, VueTowerDefense.effet(ennemi.effets, temps))
		end
	end
	Workspace:BulkMoveTo(aBouger, cadres, Enum.BulkMoveMode.FireCFrameChanged)
	for id, v in robots do
		local robot = p.robots[id]
		if robot then
			montrerEffet(v, VueTowerDefense.effet(robot.effets, temps))
			if v.panneFin then
				local texte = string.format(Textes.tdPanne, VueTowerDefense.secondes(v.panneFin, temps))
				if v.texte.Text ~= texte then
					v.texte.Text = texte
				end
			end
		end
	end
end

-- Événements -----------------------------------------------------------------------------------------------------------

local function etoiles(palier: number): string
	return string.rep("★", palier)
end

local function ajouterRobot(p: VueTowerDefense.Partie, id: number)
	local robot = p.robots[id]
	if not (robot and dossier) then
		return
	end
	local v = prendre(robot.robot, false, false, id)
	local centre = ReglesTowerDefense.centreCase(robot.colonne, robot.rangee)
	v.occupe = false
	placer(v, CFrame.new(origine + Vector3.new(centre.x, v.hauteur, centre.z)))
	majVie(v.fond, v.remplissage, robot.vie, robot.vieMax, false)
	v.modele.Parent = dossier
	robots[id] = v
	eclat(v.cadre.Position, ApercuRobot.COULEURS_ROLE[ApercuRobot.role(robot.robot) or "tank"], 5)
end

local function ajouterEnnemi(p: VueTowerDefense.Partie, id: number)
	local ennemi = p.ennemis[id]
	if not (ennemi and dossier) then
		return
	end
	local v = prendre(ennemi.robot, true, ennemi.boss, id)
	local point, lacet = ReglesTowerDefense.pointChemin(p.carte, ennemi.mouvement.distance)
	placer(v, CFrame.new(origine + Vector3.new(point.x, v.hauteur, point.z)) * CFrame.Angles(0, math.rad(lacet), 0))
	majVie(v.fond, v.remplissage, ennemi.vie, ennemi.vieMax, ennemi.boss)
	v.modele.Parent = dossier
	ennemis[id] = v
end

local function majRobot(p: VueTowerDefense.Partie, id: number)
	local v, robot = robots[id], p.robots[id]
	if not (v and robot) then
		return
	end
	majVie(v.fond, v.remplissage, robot.vie, robot.vieMax, false)
	if robot.panne and not v.panneFin then
		v.panneFin = ReglesTowerDefense.tempsPartie(p.horloge, Workspace:GetServerTimeNow()) + TD.dureePanne
		for part, couleur in v.couleurs do
			part.Color = couleur:Lerp(Color3.new(0, 0, 0), 0.65)
		end
		placer(v, v.cadre * CFrame.Angles(0.35, 0, 0))
		eclat(v.cadre.Position, Style.COULEURS.danger, 5)
	elseif not robot.panne and v.panneFin then
		v.panneFin = nil
		for part, couleur in v.couleurs do
			part.Color = couleur
		end
		placer(v, CFrame.new(v.cadre.Position))
		v.texte.Text = etoiles(robot.palier)
	end
end

local function majBase(p: VueTowerDefense.Partie)
	local b = base
	if not b then
		return
	end
	majVie(b.fond, b.remplissage, p.vieBase, p.vieBaseMax, true)
	if p.vieBase < vieBaseVue then
		if accorder(1) > 0 then
			eclat(basePosition, Style.COULEURS.danger, 12)
		end
	end
	vieBaseVue = p.vieBase
end

local function majEnnemi(p: VueTowerDefense.Partie, id: number)
	local v, ennemi = ennemis[id], p.ennemis[id]
	if v and ennemi then
		majVie(v.fond, v.remplissage, ennemi.vie, ennemi.vieMax, ennemi.boss)
	end
end

local function action(p: VueTowerDefense.Partie, ev: any)
	local v, robot = robots[ev.robot], p.robots[ev.robot]
	if not (v and robot) then
		return
	end
	local role = ApercuRobot.role(robot.robot) or "attaquant"
	local couleur = ApercuRobot.COULEURS_ROLE[role]
	local capacites = Reglages.COMBAT.robots[robot.robot] :: any
	local animation = capacites[ev.capacite].animation
	local depart = v.cadre.Position
	local vise: Vector3? = nil
	local restants = accorder(math.min(#ev.cibles, CIBLES_PAR_ACTION))
	for _, cible in ev.cibles do
		local point: Vector3? = nil
		if cible.genre == "base" then
			point = basePosition
		else
			local visuel = if cible.genre == "ennemi" then ennemis[cible.id] else robots[cible.id]
			point = if visuel then visuel.cadre.Position else nil
		end
		vise = vise or point
		if point and restants > 0 then
			restants -= 1
			if role == "attaquant" then
				trait(depart, point, couleur, 0.35)
				eclat(point, couleur, 2.5)
			elseif role == "tank" then
				onde(Vector3.new(point.X, origine.Y + 0.2, point.Z), couleur, 3)
			elseif role == "soigneur" then
				trait(depart, point, couleur, 0.3)
				eclat(point, couleur, 3.5)
			else
				trait(depart, point, COULEURS_EFFET[cible.effet or "renforce"] or couleur, 0.2)
			end
		end
	end
	if ev.capacite == "speciale" then
		onde(Vector3.new(depart.X, origine.Y + 0.25, depart.Z), couleur, 8)
		eclat(depart, couleur, 7)
	end
	if not (v.occupe or v.panneFin) then
		v.occupe = true
		if vise then
			local plat = Vector3.new(vise.X, depart.Y, vise.Z)
			if (plat - depart).Magnitude > 0.1 then
				placer(v, CFrame.lookAt(depart, plat))
			end
		end
		local numero = v.numero
		task.spawn(function()
			AnimationsRobots.jouer(v.modele, animation, {
				cible = vise,
				ecart = math.huge, -- un robot posé ne quitte jamais sa case
				sansEffets = true, -- le tir et l'impact sont les effets réutilisés ci-dessus
				duree = DUREE_GESTE,
				parent = dossier :: Instance?,
				arreter = function()
					return v.numero ~= numero or v.panneFin ~= nil
				end,
			})
			v.occupe = false
		end)
	end
	for _, cible in ev.cibles do
		if cible.genre == "ennemi" then
			majEnnemi(p, cible.id)
		elseif cible.genre == "robot" then
			majRobot(p, cible.id)
		else
			majBase(p)
		end
	end
	local vies = ev.vies or {}
	for i = 1, #vies - 1, 2 do
		majEnnemi(p, vies[i])
	end
end

--- Montre un événement déjà appliqué à la partie donnée à `debut`.
function LectureTD.evenement(ev: any)
	local p = partie
	if not p then
		return
	end
	local genre = ev.genre
	if genre == "ennemi" then
		ajouterEnnemi(p, ev.id)
	elseif genre == "ennemiRetire" then
		local v = ennemis[ev.id]
		if not v then
			return
		end
		if ev.detruit then
			-- Il reste dans `ennemis` (plus dans la partie : la boucle ne le bouge plus) : `nettoyer` le reprend aussi.
			majVie(v.fond, v.remplissage, 0, 1, false)
			task.delay(VOL, function()
				if ennemis[ev.id] == v and v.numero == ev.id then
					ennemis[ev.id] = nil
					if accorder(1) > 0 then
						eclat(v.cadre.Position, Style.COULEURS.orange, 4)
					end
					rendre(v)
				end
			end)
		else
			ennemis[ev.id] = nil
			rendre(v)
		end
	elseif genre == "robot" then
		ajouterRobot(p, ev.id)
	elseif genre == "palier" then
		local v = robots[ev.id]
		if v then
			v.texte.Text = etoiles(ev.palier)
			majRobot(p, ev.id) -- la vie maximale a pu changer
			onde(Vector3.new(v.cadre.Position.X, origine.Y + 0.2, v.cadre.Position.Z), Style.COULEURS.argent, 4)
		end
	elseif genre == "robotRetire" then
		local v = robots[ev.id]
		if v then
			robots[ev.id] = nil
			eclat(v.cadre.Position, Style.COULEURS.texteDiscret, 4)
			rendre(v)
		end
	elseif genre == "vieRobot" then
		majRobot(p, ev.id)
	elseif genre == "action" then
		action(p, ev)
	elseif genre == "base" then
		majBase(p)
	end
end

-- API ------------------------------------------------------------------------------------------------------------------

--- Fin de partie : plus rien ne bouge, le terrain reste affiché derrière l'écran de fin.
function LectureTD.figer()
	if boucle then
		boucle:Disconnect()
		boucle = nil
	end
end

function LectureTD.nettoyer()
	LectureTD.figer()
	for _, v in ennemis do
		rendre(v)
	end
	for _, v in robots do
		rendre(v)
	end
	table.clear(ennemis)
	table.clear(robots)
	table.clear(reserveEffets)
	partie, base = nil, nil
	if dossier then
		dossier:Destroy()
		dossier = nil
	end
end

--- « debut » : terrain vide, chemin suivi à partir de maintenant.
function LectureTD.debut(p: VueTowerDefense.Partie)
	LectureTD.nettoyer()
	partie = p
	local ou = PLAN.emplacements[p.emplacement]
	origine = Vector3.new(ou.x, ou.y, ou.z)
	local neuf = Instance.new("Folder")
	neuf.Name = "TowerDefenseVisuel" -- n'existe que chez ce client
	neuf.Parent = Workspace
	dossier = neuf

	local plan = PLAN.cartes[TD.cartes[p.carte].id]
	basePosition = origine + Vector3.new(plan.base.position.x, plan.base.taille.y / 2, plan.base.position.z)
	local repere = Instance.new("Part")
	repere.Name = "Base"
	repere.Transparency = 1
	repere.Size = Vector3.one
	repere.Position = basePosition
	inerte(repere)
	repere.Parent = neuf
	local _, fond, remplissage, texte = barre(repere, 140, plan.base.taille.y / 2 + 2)
	texte.Text = Textes.tdBaseNom
	base = { fond = fond, remplissage = remplissage }
	vieBaseVue = p.vieBase
	majBase(p)
	boucle = RunService.RenderStepped:Connect(image)
end

--- Où est ce robot posé (centre de son corps), nil s'il n'y est pas.
function LectureTD.position(id: number): Vector3?
	local v = robots[id]
	return if v then v.cadre.Position else nil
end

--- Centre du terrain au sol.
function LectureTD.origine(): Vector3
	return origine
end

return LectureTD
