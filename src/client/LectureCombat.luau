--!strict
-- Lecture d'un combat dans l'arène du joueur. Le serveur a tout calculé (ReglesCombat.Deroule) et a posé le personnage sur
-- la tribune ; ici, tout est visuel et purement local : on clone les robots de ReplicatedStorage.Robots (les ennemis :
-- ReplicatedStorage.RobotsCorrompus, un boss deux fois plus grand) aux emplacements de l'arène de la parcelle
-- (Disposition.ARENES, ARENE) sous une caméra de combat (CameraCombat : plongée sur le ring), on joue chaque coup à sa date (le robot s'élance vers sa cible, un éclat, les dégâts et la
-- barre de vie), un robot détruit rétrécit et disparaît, puis on prévient l'interface quand le combat est fini à l'écran.
-- Le calendrier, la validation et les courbes sont dans DeroulCombat (pur, testé). Si World n'a pas encore construit l'arène,
-- les robots sont posés aux mêmes coordonnées, sans décor ; s'il manque un modèle corrompu, le robot du joueur, assombri.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local CameraCombat = require(ReplicatedStorage.Partage.CameraCombat)
local DeroulCombat = require(ReplicatedStorage.Partage.DeroulCombat)
local Disposition = require(ReplicatedStorage.Partage.Disposition)
local Nombres = require(ReplicatedStorage.Partage.Nombres)
local ReglesCombat = require(ReplicatedStorage.Partage.ReglesCombat)
local CameraCabine = require(script.Parent.CameraCabine)
local Style = require(script.Parent.Interface.Style)

type Robot = {
	combattant: ReglesCombat.Combattant,
	modele: Model,
	sol: Vector3, -- sous les pieds
	lacet: number,
	hauteur: number, -- du pivot (Corps) au sol, à l'échelle 1
	echelle: number, -- 1, ou 2 pour un boss
	remplissage: Frame,
	degats: TextLabel,
	barre: BillboardGui,
	direction: Vector3?, -- vers la cible du coup en cours
	elan: number?, -- os.clock() du coup en cours
	mort: number?, -- os.clock() de la destruction
}

type CameraAvant = { type: Enum.CameraType, sujet: Instance?, champ: number }

local AVERTI: { [string]: boolean } = {}
local TEINTE_CORROMPU = Color3.fromRGB(34, 12, 18)

local LectureCombat = {}

local dossier: Folder? = nil
local robots: { [string]: Robot } = {}
local lecture: DeroulCombat.Lecture? = nil
local depart = 0
local boucle: RBXScriptConnection? = nil
local suite: (() -> ())? = nil
local fini = false
-- Caméra de combat (Scriptable, en plongée sur le ring) : `cameraAvant` est ce qu'il faut rendre ; nil = caméra normale.
local cameraAvant: CameraAvant? = nil
local origineArene: Vector3? = nil
local tailleVue: Vector2? = nil
local connexionsCamera: { RBXScriptConnection } = {}

local function avertir(message: string)
	if not AVERTI[message] then
		AVERTI[message] = true
		warn(`[LectureCombat] {message}`)
	end
end

--- Rend la caméra normale (suivre le personnage) : fin du combat, retour sur la parcelle, mort, départ.
local function rendreCamera()
	for _, connexion in connexionsCamera do
		connexion:Disconnect()
	end
	table.clear(connexionsCamera)
	local avant = cameraAvant
	cameraAvant, origineArene, tailleVue = nil, nil, nil
	local camera = Workspace.CurrentCamera
	if not (avant and camera) then
		return
	end
	local personnage = Players.LocalPlayer.Character
	local humanoide = if personnage then personnage:FindFirstChildOfClass("Humanoid") else nil
	camera.CameraType = avant.type
	camera.CameraSubject = humanoide or avant.sujet
	camera.FieldOfView = avant.champ
end

--- Cadre le ring selon le format de l'écran (recalculé quand la fenêtre change).
local function cadrerCamera()
	local camera = Workspace.CurrentCamera
	local origine = origineArene
	if not (camera and origine and cameraAvant) then
		return
	end
	local vue = camera.ViewportSize
	if tailleVue == vue or vue.X < 1 or vue.Y < 1 then
		return
	end
	tailleVue = vue
	local cadrage = CameraCombat.cadrer(vue.X / vue.Y)
	local p, c = cadrage.position, cadrage.cible
	camera.FieldOfView = cadrage.champ
	camera.CFrame = CFrame.lookAt(origine + Vector3.new(p.x, p.y, p.z), origine + Vector3.new(c.x, c.y, c.z))
end

--- Prend la caméra : Scriptable, en plongée sur le ring depuis la tribune. Rendue si le personnage meurt ou est remplacé.
local function prendreCamera(parcelle: number)
	local camera = Workspace.CurrentCamera
	local origine = Disposition.ARENES[parcelle]
	if not (camera and origine) then
		return
	end
	rendreCamera()
	CameraCabine.liberer() -- la caméra de la cabine (Scriptable) ne doit pas devenir la « caméra d'avant » du combat
	cameraAvant = { type = camera.CameraType, sujet = camera.CameraSubject, champ = camera.FieldOfView }
	origineArene = Vector3.new(origine.x, origine.y, origine.z)
	camera.CameraType = Enum.CameraType.Scriptable
	cadrerCamera()
	local joueur = Players.LocalPlayer
	table.insert(connexionsCamera, joueur.CharacterRemoving:Connect(rendreCamera))
	local personnage = joueur.Character
	local humanoide = if personnage then personnage:FindFirstChildOfClass("Humanoid") else nil
	if humanoide then
		table.insert(connexionsCamera, humanoide.Died:Connect(rendreCamera))
	end
end

--- Un clone du robot de ce combattant (marques retirées, parts immobiles et sans collision), ou nil si le modèle manque.
local function cloner(c: ReglesCombat.Combattant): Model?
	local principal = ReplicatedStorage:FindFirstChild("Robots")
	local corrompus = ReplicatedStorage:FindFirstChild(Disposition.NOMS.robotsCorrompus)
	local source = if c.camp == "ennemi" and corrompus then corrompus:FindFirstChild(c.type) else nil
	local assombrir = false
	if not source then
		source = if principal then principal:FindFirstChild(c.type) else nil
		assombrir = c.camp == "ennemi"
		if assombrir then
			avertir(`ReplicatedStorage.{Disposition.NOMS.robotsCorrompus}.{c.type} absent : robot du joueur assombri`)
		end
	end
	if not (source and source:IsA("Model") and source.PrimaryPart) then
		avertir(`robot absent de ReplicatedStorage.Robots : {c.type}`)
		return nil
	end
	local copie = source:Clone()
	local marques = copie:FindFirstChild("Marques")
	if marques then
		marques:Destroy()
	end
	for _, part in copie:GetDescendants() do
		if part:IsA("BasePart") then
			part.Anchored = true
			part.CanCollide = false
			part.CanQuery = false
			part.CanTouch = false
			if assombrir then
				part.Color = part.Color:Lerp(TEINTE_CORROMPU, 0.6)
			end
		end
	end
	return copie
end

--- Barre de vie au-dessus du robot : cadre sombre, remplissage, et une étiquette pour les dégâts qui s'envolent.
local function creerBarre(robot: Model, camp: ReglesCombat.Camp, echelle: number): (BillboardGui, Frame, TextLabel)
	local gui = Instance.new("BillboardGui")
	gui.Name = "Vie"
	gui.Size = UDim2.fromOffset(84, 46)
	gui.StudsOffset = Vector3.new(0, 1.2 * echelle + 1.6, 0)
	gui.AlwaysOnTop = true
	gui.LightInfluence = 0
	gui.MaxDistance = 200
	local cadre = Instance.new("Frame")
	cadre.Name = "Cadre"
	cadre.AnchorPoint = Vector2.new(0.5, 1)
	cadre.Position = UDim2.fromScale(0.5, 1)
	cadre.Size = UDim2.new(1, 0, 0, 16)
	cadre.BackgroundColor3 = Style.COULEURS.fondSombre
	cadre.BorderSizePixel = 0
	local coins = Instance.new("UICorner")
	coins.CornerRadius = UDim.new(0, 6)
	coins.Parent = cadre
	Style.contour(cadre, 2, if camp == "joueur" then Style.COULEURS.info else Style.COULEURS.danger)
	local remplissage = Instance.new("Frame")
	remplissage.Name = "Remplissage"
	remplissage.Position = UDim2.fromOffset(2, 2)
	remplissage.Size = UDim2.new(1, -4, 1, -4)
	remplissage.BackgroundColor3 = Style.COULEURS.accent
	remplissage.BorderSizePixel = 0
	local coinsRemplissage = Instance.new("UICorner")
	coinsRemplissage.CornerRadius = UDim.new(0, 4)
	coinsRemplissage.Parent = remplissage
	remplissage.Parent = cadre
	cadre.Parent = gui
	local degats = Style.texte(
		gui,
		"Degats",
		"",
		{ titre = true, contour = 2, couleur = Style.COULEURS.argent, tailleMin = 12, tailleMax = 24 }
	)
	degats.AnchorPoint = Vector2.new(0.5, 0)
	degats.Position = UDim2.fromScale(0.5, 0)
	degats.Size = UDim2.new(1, 0, 0, 22)
	degats.TextTransparency = 1
	local corps = robot.PrimaryPart :: BasePart
	gui.Adornee = corps
	gui.Parent = corps
	return gui, remplissage, degats
end

local function poser(r: Robot, decalage: Vector3, facteur: number)
	if facteur ~= 1 then
		r.modele:ScaleTo(r.echelle * facteur)
	end
	local pivot = r.sol + Vector3.new(0, r.hauteur * r.echelle * facteur, 0) + decalage
	r.modele:PivotTo(CFrame.new(pivot) * CFrame.Angles(0, r.lacet, 0))
end

local function creerRobot(c: ReglesCombat.Combattant, parcelle: number)
	local place = DeroulCombat.position(c, parcelle)
	local modele = cloner(c)
	if not (place and modele and dossier) then
		return
	end
	local echelle = DeroulCombat.echelle(c)
	local corps = modele.PrimaryPart :: BasePart
	local hauteur = corps.Position.Y -- contrat World : robot debout à l'origine, pieds à y = 0, Corps au pivot
	local barre, remplissage, degats = creerBarre(modele, c.camp, echelle)
	local robot: Robot = {
		combattant = c,
		modele = modele,
		sol = Vector3.new(place.x, place.y, place.z),
		lacet = DeroulCombat.lacet(c.camp),
		hauteur = hauteur,
		echelle = echelle,
		remplissage = remplissage,
		degats = degats,
		barre = barre,
		direction = nil,
		elan = nil,
		mort = nil,
	}
	modele.Name = c.id
	if echelle ~= 1 then
		modele:ScaleTo(echelle)
	end
	poser(robot, Vector3.zero, 1)
	modele.Parent = dossier
	robots[c.id] = robot
end

local function colorerBarre(robot: Robot, fraction: number)
	local etat = DeroulCombat.etatVie(fraction)
	local couleur = if etat == "haute"
		then Style.COULEURS.accent
		elseif etat == "moyenne" then Style.COULEURS.orange
		else Style.COULEURS.danger
	TweenService:Create(robot.remplissage, TweenInfo.new(0.12), {
		Size = UDim2.new(fraction, -4 * fraction, 1, -4),
		BackgroundColor3 = couleur,
	}):Play()
	robot.remplissage.Visible = fraction > 0
end

--- Éclat à l'endroit touché : une boule lumineuse qui grossit et s'efface en 0,25 s.
local function eclat(au: Vector3, camp: ReglesCombat.Camp)
	if not dossier then
		return
	end
	local boule = Instance.new("Part")
	boule.Shape = Enum.PartType.Ball
	boule.Material = Enum.Material.Neon
	boule.Color = if camp == "joueur" then Color3.fromRGB(255, 220, 90) else Color3.fromRGB(255, 90, 70)
	boule.Anchored = true
	boule.CanCollide = false
	boule.CanQuery = false
	boule.CanTouch = false
	boule.CastShadow = false
	boule.Size = Vector3.new(0.8, 0.8, 0.8)
	boule.Position = au
	boule.Parent = dossier
	local tween = TweenService:Create(boule, TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.new(2.6, 2.6, 2.6),
		Transparency = 1,
	})
	tween.Completed:Once(function()
		boule:Destroy()
	end)
	tween:Play()
end

--- Dégâts qui montent au-dessus de la cible puis s'effacent (0,28 s).
local function afficherDegats(robot: Robot, degats: number)
	local etiquette = robot.degats
	etiquette.Text = "-" .. Nombres.abreger(degats, 0)
	etiquette.TextTransparency = 0
	etiquette.Position = UDim2.fromScale(0.5, 0.15)
	TweenService:Create(etiquette, TweenInfo.new(0.28, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Position = UDim2.fromScale(0.5, -0.1),
		TextTransparency = 1,
	}):Play()
end

local function jouerCoup(coup: ReglesCombat.Coup, maintenant: number)
	local attaquant, cible = robots[coup.de], robots[coup.vers]
	if not (attaquant and cible) then
		return
	end
	local a, b = attaquant.sol, cible.sol
	local dx, dz = DeroulCombat.direction({ x = a.X, y = a.Y, z = a.Z }, { x = b.X, y = b.Y, z = b.Z })
	attaquant.direction = Vector3.new(dx, 0, dz)
	attaquant.elan = maintenant
	eclat(cible.sol + Vector3.new(0, cible.hauteur * cible.echelle, 0), attaquant.combattant.camp)
	afficherDegats(cible, coup.degats)
	local fraction = DeroulCombat.fractionVie(cible.combattant, coup.vie)
	colorerBarre(cible, fraction)
	if coup.vie <= 0 and not cible.mort then
		cible.mort = maintenant
		cible.elan = nil
		cible.barre.Enabled = false
	end
end

local function animer(maintenant: number)
	for id, robot in robots do
		local mort = robot.mort
		if mort then
			local part = DeroulCombat.disparition(maintenant - mort)
			if part <= 0 then
				robot.modele:Destroy()
				robots[id] = nil
			else
				poser(robot, Vector3.zero, math.max(part, 0.05))
			end
		elseif robot.elan and robot.direction then
			local ecoule = maintenant - robot.elan
			if ecoule >= DeroulCombat.DUREE_ELAN then
				robot.elan, robot.direction = nil, nil
				poser(robot, Vector3.zero, 1)
			else
				poser(robot, robot.direction * (DeroulCombat.AVANCE_ELAN * DeroulCombat.elan(ecoule)), 1)
			end
		end
	end
end

--- Retire robots, éclats et écoute : l'arène est rendue vide (appelée aussi avant chaque nouveau combat).
function LectureCombat.nettoyer()
	if boucle then
		boucle:Disconnect()
		boucle = nil
	end
	for _, robot in robots do
		robot.modele:Destroy()
	end
	table.clear(robots)
	rendreCamera()
	if dossier then
		dossier:Destroy()
		dossier = nil
	end
	lecture, suite, fini = nil, nil, false
end

--- Joue ce déroulé (déjà validé par DeroulCombat.valide). `quandFini` est appelé une fois, quand le combat est fini à l'écran :
--- c'est alors, et pas avant, qu'on annonce le résultat. Sans parcelle ou sans modèles, rien n'est posé mais le calendrier
--- tourne quand même, pour que l'écran de fin vienne à l'heure.
function LectureCombat.jouer(deroule: ReglesCombat.Deroule, quandFini: () -> ())
	LectureCombat.nettoyer()
	local neuf = Instance.new("Folder")
	neuf.Name = "CombatVisuel" -- n'existe que chez ce client
	neuf.Parent = Workspace
	dossier = neuf
	local parcelle = Players.LocalPlayer:GetAttribute(Disposition.ATTRIBUTS.parcelle)
	if typeof(parcelle) == "number" then
		for _, c in deroule.combattants do
			creerRobot(c, parcelle)
		end
		prendreCamera(parcelle)
	else
		avertir("joueur sans parcelle : le combat se joue sans robots")
	end
	lecture = DeroulCombat.nouvelle(deroule)
	suite = quandFini
	fini = false
	depart = os.clock()
	boucle = RunService.Heartbeat:Connect(function()
		local courante = lecture
		if not courante then
			return
		end
		local maintenant = os.clock()
		local ecoule = maintenant - depart
		-- D'abord : même si un coup ou une animation lève une erreur, la caméra revient au retour du joueur sur sa parcelle.
		if cameraAvant and ecoule >= DeroulCombat.instantRetour(courante.deroule) then
			rendreCamera()
		end
		for _, coup in DeroulCombat.avancer(courante, ecoule) do
			jouerCoup(coup, maintenant)
		end
		animer(maintenant)
		cadrerCamera()
		if not fini and DeroulCombat.terminee(courante, ecoule) then
			fini = true
			local appel = suite
			if appel then
				task.spawn(appel)
			end
		end
		-- Le serveur ramène le joueur sur sa parcelle COMBAT.retour s après le dernier coup : l'arène se vide une seconde après.
		if fini and ecoule >= DeroulCombat.instantRetour(courante.deroule) + 1 then
			LectureCombat.nettoyer()
		end
	end)
end

function LectureCombat.enCours(): boolean
	return lecture ~= nil and not fini
end

--- Le serveur refuse-t-il encore un nouveau combat ? Vrai jusqu'au retour du joueur sur sa parcelle (fin du combat + COMBAT.retour),
--- donc aussi entre la fin à l'écran et le retour, quand enCours() est déjà faux.
function LectureCombat.occupe(): boolean
	local courante = lecture
	return courante ~= nil and os.clock() - depart < DeroulCombat.instantRetour(courante.deroule)
end

return LectureCombat
