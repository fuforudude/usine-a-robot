--!strict
-- Lecture 3D d'un combat tour par tour (spec 2026-12-18-v3-combat-tour-par-tour), purement locale : le serveur a tout
-- décidé et envoie ses événements (remote EvenementCombat, types dans partage/MoteurCombat) ; Interface/CombatTour les
-- passe ici un par un. On pose les 3 + 3 robots aux emplacements de l'arène de la parcelle (Disposition.ARENES, ARENE),
-- sous la caméra du ring (CameraCombat), avec au-dessus de chacun ses PV, son bouclier, ses statuts et la recharge de sa
-- spéciale ; on joue l'animation générique de chaque capacité (coup, tir, soin, bouclier, special), puis ses résultats.
--
-- Modèles : ReplicatedStorage.Robots.<robot> (ennemis : RobotsCorrompus.<robot>, sinon le robot du joueur assombri), mis à
-- l'échelle Disposition.ARENE.echelle (un boss : le double). Sans modèle, un bloc de la couleur du rôle : le combat reste
-- jouable.
-- Animations : client/AnimationsRobots (contrat de World en tête de outils/monde/Robots.luau : pièces Corps, BrasArme, Arme,
-- attaches PivotArme et PointTir) ; les résultats se montrent à PosesRobots.IMPACT[animation] de la durée. Un modèle sans
-- ces pièces (bloc de remplacement) bouge en entier par Tween (élan, saut).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local CameraCombat = require(ReplicatedStorage.Partage.CameraCombat)
local Disposition = require(ReplicatedStorage.Partage.Disposition)
local MoteurCombat = require(ReplicatedStorage.Partage.MoteurCombat)
local Nombres = require(ReplicatedStorage.Partage.Nombres)
local PosesRobots = require(ReplicatedStorage.Partage.PosesRobots)
local Reglages = require(ReplicatedStorage.Partage.Reglages)
local VueCombat = require(ReplicatedStorage.Partage.VueCombat)
local AnimationsRobots = require(script.Parent.AnimationsRobots)
local CameraCabine = require(script.Parent.CameraCabine)
local ApercuRobot = require(script.Parent.Interface.Composants.ApercuRobot)
local Style = require(script.Parent.Interface.Style)
local Textes = require(script.Parent.Interface.Textes)

type Evenement = MoteurCombat.Evenement
type Robot = {
	id: string,
	modele: Model,
	sol: Vector3, -- sous les pieds
	lacet: number,
	hauteur: number, -- du pivot au sol, à l'échelle du robot
	sommet: number, -- du pivot au haut du robot
	barre: BillboardGui,
	remplissage: Frame,
	bouclier: Frame,
	vie: TextLabel,
	statuts: Frame,
	recharge: TextLabel,
	flottants: Frame,
	transparences: { [BasePart]: number },
	surbrillance: Highlight,
	abattu: boolean,
}
type CameraAvant = { type: Enum.CameraType, sujet: Instance?, champ: number }

local TEINTE_CORROMPU = Color3.fromRGB(34, 12, 18)
local COULEURS_STATUT: { [string]: Color3 } = {
	brulure = Style.COULEURS.orange,
	etourdi = Style.COULEURS.argent,
	provocation = Style.COULEURS.danger,
	renforce = Style.COULEURS.accent,
	affaibli = Style.COULEURS.inactif,
	vulnerable = Style.COULEURS.violet,
	protege = Style.COULEURS.info,
	regeneration = Color3.fromRGB(60, 200, 150),
}
local COULEUR_SOIN = Color3.fromRGB(110, 240, 140)
local COULEUR_BOUCLIER = Color3.fromRGB(110, 190, 255)

local LectureTour = {}

local dossier: Folder? = nil
local robots: { [string]: Robot } = {}
local etat: VueCombat.Combattants = {}
local cameraAvant: CameraAvant? = nil
local origineArene: Vector3? = nil
local tailleVue: Vector2? = nil
local connexionsCamera: { RBXScriptConnection } = {}
local avertis: { [string]: boolean } = {}
local acteurCourant: string? = nil

local function avertir(message: string)
	if not avertis[message] then
		avertis[message] = true
		warn(`[LectureTour] {message}`)
	end
end

-- Caméra -------------------------------------------------------------------------------------------------------------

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

local function prendreCamera(origine: Vector3)
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	if cameraAvant then
		origineArene = origine
		tailleVue = nil
		cadrerCamera()
		return
	end
	CameraCabine.liberer() -- la caméra de la cabine (Scriptable) ne doit pas devenir la « caméra d'avant »
	cameraAvant = { type = camera.CameraType, sujet = camera.CameraSubject, champ = camera.FieldOfView }
	origineArene = origine
	camera.CameraType = Enum.CameraType.Scriptable
	cadrerCamera()
	table.insert(connexionsCamera, camera:GetPropertyChangedSignal("ViewportSize"):Connect(cadrerCamera))
	-- Un autre script (mort, réapparition) peut reprendre la caméra : on la recadre à chaque image tant qu'on la tient.
	table.insert(
		connexionsCamera,
		RunService.RenderStepped:Connect(function()
			if camera.CameraType ~= Enum.CameraType.Scriptable then
				camera.CameraType = Enum.CameraType.Scriptable
				tailleVue = nil
			end
			cadrerCamera()
		end)
	)
end

-- Robots -------------------------------------------------------------------------------------------------------------

local function bloc(c: MoteurCombat.CombattantVu): Model
	local modele = Instance.new("Model")
	local corps = Instance.new("Part")
	corps.Name = "Corps"
	corps.Size = Vector3.new(3, 4, 3)
	corps.Position = Vector3.new(0, 2, 0)
	corps.Color = ApercuRobot.COULEURS_ROLE[c.role] or Style.COULEURS.fondClair
	corps.Material = Enum.Material.SmoothPlastic
	corps.Parent = modele
	modele.PrimaryPart = corps
	return modele
end

local function cloner(c: MoteurCombat.CombattantVu): (Model, boolean)
	local principal = ReplicatedStorage:FindFirstChild("Robots")
	local corrompus = ReplicatedStorage:FindFirstChild(Disposition.NOMS.robotsCorrompus)
	local source = if c.camp == "ennemi" and corrompus then corrompus:FindFirstChild(c.robot) else nil
	local assombrir = false
	if not source then
		source = if principal then principal:FindFirstChild(c.robot) else nil
		assombrir = c.camp == "ennemi"
	end
	if not (source and source:IsA("Model") and source.PrimaryPart) then
		avertir(`modèle absent de ReplicatedStorage.Robots : {c.robot} (bloc de remplacement)`)
		return bloc(c), c.camp == "ennemi"
	end
	local copie = source:Clone()
	local marques = copie:FindFirstChild("Marques")
	if marques then
		marques:Destroy()
	end
	return copie, assombrir
end

local function pastille(parent: Instance, nom: string, couleur: Color3, texte: string): TextLabel
	local fond = Instance.new("Frame")
	fond.Name = nom
	fond.BackgroundColor3 = couleur
	fond.BorderSizePixel = 0
	fond.Size = UDim2.fromOffset(38, 16)
	local coins = Instance.new("UICorner")
	coins.CornerRadius = UDim.new(0.5, 0)
	coins.Parent = fond
	Style.contour(fond, 1.5)
	local etiquette = Style.texte(fond, "Texte", texte, { titre = true, contour = 1, tailleMin = 9, tailleMax = 12 })
	fond.Parent = parent
	return etiquette
end

--- PV (barre et nombres, bouclier en bleu par-dessus), niveau, recharge de la spéciale et statuts, au-dessus du robot.
local function creerBarre(r: Robot, c: MoteurCombat.CombattantVu)
	local gui = r.barre
	gui.Name = "Etat"
	gui.Size = UDim2.fromOffset(124, 74)
	gui.StudsOffset = Vector3.new(0, r.sommet + 0.6, 0)
	gui.AlwaysOnTop = true
	gui.LightInfluence = 0
	gui.MaxDistance = 250
	gui.ResetOnSpawn = false

	local ligne = Instance.new("Frame")
	ligne.Name = "Ligne"
	ligne.BackgroundTransparency = 1
	ligne.Position = UDim2.fromOffset(0, 20)
	ligne.Size = UDim2.new(1, 0, 0, 16)
	ligne.Parent = gui
	local niveau = pastille(
		ligne,
		"Niveau",
		if c.boss then Style.COULEURS.danger else Style.COULEURS.fond,
		if c.boss then Textes.tourBoss else string.format(Textes.tourNiveau, c.niveau)
	);
	(niveau.Parent :: Frame).Size = UDim2.fromOffset(if c.boss then 44 else 46, 16)
	r.recharge = pastille(ligne, "Recharge", Style.COULEURS.violet, Textes.tourSpe)
	local fondRecharge = r.recharge.Parent :: Frame
	fondRecharge.AnchorPoint = Vector2.new(1, 0)
	fondRecharge.Position = UDim2.fromScale(1, 0)
	fondRecharge.Size = UDim2.fromOffset(50, 16)

	local cadre = Instance.new("Frame")
	cadre.Name = "Barre"
	cadre.Position = UDim2.fromOffset(0, 38)
	cadre.Size = UDim2.new(1, 0, 0, 18)
	cadre.BackgroundColor3 = Style.COULEURS.fondSombre
	cadre.BorderSizePixel = 0
	local coins = Instance.new("UICorner")
	coins.CornerRadius = UDim.new(0, 6)
	coins.Parent = cadre
	Style.contour(cadre, 2, if c.camp == "joueur" then Style.COULEURS.info else Style.COULEURS.danger)
	local remplissage = Instance.new("Frame")
	remplissage.Name = "Remplissage"
	remplissage.Position = UDim2.fromOffset(2, 2)
	remplissage.Size = UDim2.new(1, -4, 1, -4)
	remplissage.BackgroundColor3 = Style.COULEURS.accent
	remplissage.BorderSizePixel = 0
	local coinsRemplissage = Instance.new("UICorner")
	coinsRemplissage.CornerRadius = UDim.new(0, 4)
	coinsRemplissage.Parent = remplissage
	Style.degrade(remplissage, 170)
	remplissage.Parent = cadre
	local bouclier = remplissage:Clone()
	bouclier.Name = "Bouclier"
	bouclier.BackgroundColor3 = COULEUR_BOUCLIER
	bouclier.BackgroundTransparency = 0.15
	bouclier.Size = UDim2.new(0, 0, 0, 5)
	bouclier.Position = UDim2.new(0, 2, 1, -7)
	bouclier.Parent = cadre
	local vie = Style.texte(cadre, "Vie", "", { titre = true, contour = 1.5, tailleMin = 9, tailleMax = 13 })
	vie.ZIndex = 3
	cadre.Parent = gui
	r.remplissage, r.bouclier, r.vie = remplissage, bouclier, vie

	local statuts = Instance.new("Frame")
	statuts.Name = "Statuts"
	statuts.BackgroundTransparency = 1
	statuts.Position = UDim2.fromOffset(0, 58)
	statuts.Size = UDim2.new(1, 0, 0, 16)
	local liste = Instance.new("UIListLayout")
	liste.FillDirection = Enum.FillDirection.Horizontal
	liste.HorizontalAlignment = Enum.HorizontalAlignment.Center
	liste.Padding = UDim.new(0, 2)
	liste.Parent = statuts
	statuts.Parent = gui
	r.statuts = statuts

	local flottants = Instance.new("Frame")
	flottants.Name = "Flottants"
	flottants.BackgroundTransparency = 1
	flottants.Size = UDim2.new(1, 0, 0, 20)
	flottants.Parent = gui
	r.flottants = flottants
end

local function afficherEtat(r: Robot)
	local c = etat[r.id]
	if not c then
		return
	end
	local fraction = VueCombat.fraction(c.vie, c.vieMax)
	local couleur = if fraction > 0.5
		then Style.COULEURS.accent
		elseif fraction > 0.25 then Style.COULEURS.orange
		else Style.COULEURS.danger
	TweenService:Create(r.remplissage, TweenInfo.new(0.2), {
		Size = UDim2.new(fraction, -4 * fraction, 1, -4),
		BackgroundColor3 = couleur,
	}):Play()
	r.remplissage.Visible = fraction > 0
	local partBouclier = VueCombat.fraction(c.bouclier, c.vieMax)
	r.bouclier.Size = UDim2.new(partBouclier, -4 * partBouclier, 0, 5)
	r.bouclier.Visible = partBouclier > 0
	r.vie.Text = if c.vie > 0 then `{Nombres.abreger(c.vie, 0)}/{Nombres.abreger(c.vieMax, 0)}` else Textes.tourDetruit
	r.recharge.Text = if c.recharge > 0 then string.format(Textes.tourSpeRecharge, c.recharge) else Textes.tourSpe
	local fondRecharge = r.recharge.Parent :: Frame
	fondRecharge.BackgroundColor3 = if c.recharge > 0 then Style.COULEURS.inactif else Style.COULEURS.violet
	for _, enfant in r.statuts:GetChildren() do
		if enfant:IsA("Frame") then
			enfant:Destroy()
		end
	end
	local noms: { string } = {}
	for statut, tours in c.statuts do
		if tours > 0 then
			table.insert(noms, statut)
		end
	end
	table.sort(noms)
	for _, statut in noms do
		local texte = string.format(Textes.statutTours, Textes.statuts[statut] or statut, c.statuts[statut])
		local etiquette = pastille(r.statuts, statut, COULEURS_STATUT[statut] or Style.COULEURS.fond, texte);
		(etiquette.Parent :: Frame).Size = UDim2.fromOffset(40, 16)
	end
	r.barre.Enabled = true
end

local function poser(r: Robot, decalage: Vector3, rotation: number)
	local pivot = r.sol + Vector3.new(0, r.hauteur, 0) + decalage
	r.modele:PivotTo(CFrame.new(pivot) * CFrame.Angles(0, r.lacet + rotation, 0))
end

local function creerRobot(c: MoteurCombat.CombattantVu, origine: Vector3)
	local emplacements = if c.camp == "joueur" then Disposition.ARENE.joueurs else Disposition.ARENE.ennemis
	local place = emplacements[c.emplacement]
	local parent = dossier
	if not (place and parent) then
		avertir(`emplacement {c.emplacement} absent pour {c.id}`)
		return
	end
	local modele, assombrir = cloner(c)
	local transparences: { [BasePart]: number } = {}
	for _, part in modele:GetDescendants() do
		if part:IsA("BasePart") then
			part.Anchored = true
			part.CanCollide = false
			part.CanTouch = false
			part.CanQuery = false
			if assombrir then
				part.Color = part.Color:Lerp(TEINTE_CORROMPU, 0.6)
			end
			transparences[part] = part.Transparency
		end
	end
	local echelle = Disposition.ARENE.echelle * (if c.boss then 2 else 1)
	local corps = modele.PrimaryPart :: BasePart
	local boite, taille = modele:GetBoundingBox()
	local hauteur = corps.Position.Y -- contrat World : pieds à y = 0, Corps au pivot
	local sommet = boite.Position.Y + taille.Y / 2 - corps.Position.Y
	if echelle ~= 1 then
		modele:ScaleTo(echelle)
	end
	local surbrillance = Instance.new("Highlight")
	surbrillance.FillTransparency = 1
	surbrillance.OutlineTransparency = 0
	surbrillance.DepthMode = Enum.HighlightDepthMode.Occluded
	surbrillance.Enabled = false
	surbrillance.Parent = modele
	local r: Robot = {
		id = c.id,
		modele = modele,
		sol = origine + Vector3.new(place.x, place.y, place.z),
		lacet = if c.camp == "joueur" then math.pi else 0,
		hauteur = hauteur * echelle,
		sommet = sommet * echelle,
		barre = Instance.new("BillboardGui"),
		remplissage = Instance.new("Frame"),
		bouclier = Instance.new("Frame"),
		vie = Instance.new("TextLabel"),
		statuts = Instance.new("Frame"),
		recharge = Instance.new("TextLabel"),
		flottants = Instance.new("Frame"),
		transparences = transparences,
		surbrillance = surbrillance,
		abattu = false,
	}
	creerBarre(r, c)
	modele.Name = c.id
	poser(r, Vector3.zero, 0)
	modele.Parent = parent
	r.barre.Adornee = corps
	r.barre.Parent = modele
	robots[c.id] = r
	afficherEtat(r)
end

-- Effets -------------------------------------------------------------------------------------------------------------

local function centre(r: Robot): Vector3
	return r.sol + Vector3.new(0, r.hauteur, 0)
end

--- Un nombre ou un mot qui jaillit au-dessus du robot puis s'efface (non bloquant).
local function flottant(r: Robot, texte: string, couleur: Color3)
	local etiquette =
		Style.texte(r.flottants, "Flottant", texte, { titre = true, contour = 2, couleur = couleur, tailleMax = 24 })
	etiquette.Position = UDim2.fromOffset(math.random(-14, 14), 6)
	local echelle = Instance.new("UIScale")
	echelle.Scale = 0.6
	echelle.Parent = etiquette
	TweenService:Create(echelle, TweenInfo.new(0.15, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 })
		:Play()
	local depart = TweenService:Create(etiquette, TweenInfo.new(0.7, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
		Position = etiquette.Position - UDim2.fromOffset(0, 26),
		TextTransparency = 1,
	})
	depart.Completed:Once(function()
		etiquette:Destroy()
	end)
	task.delay(0.25, function()
		if etiquette.Parent then
			depart:Play()
		end
	end)
end

--- Une boule ou bulle qui grossit et s'efface au point donné.
local function eclat(au: Vector3, couleur: Color3, taille: number, duree: number, materiau: Enum.Material?)
	local parent = dossier
	if not parent then
		return
	end
	local boule = Instance.new("Part")
	boule.Shape = Enum.PartType.Ball
	boule.Material = materiau or Enum.Material.Neon
	boule.Color = couleur
	boule.Anchored = true
	boule.CanCollide = false
	boule.CanQuery = false
	boule.CanTouch = false
	boule.CastShadow = false
	boule.Size = Vector3.one * taille * 0.4
	boule.Position = au
	boule.Parent = parent
	local tween = TweenService:Create(boule, TweenInfo.new(duree, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.one * taille,
		Transparency = 1,
	})
	tween.Completed:Once(function()
		boule:Destroy()
	end)
	tween:Play()
end

--- Un projectile lumineux de `de` à `vers` en `duree` s (non bloquant).
local function projectile(de: Vector3, vers: Vector3, couleur: Color3, duree: number)
	local parent = dossier
	if not parent then
		return
	end
	local balle = Instance.new("Part")
	balle.Shape = Enum.PartType.Ball
	balle.Material = Enum.Material.Neon
	balle.Color = couleur
	balle.Anchored = true
	balle.CanCollide = false
	balle.CanQuery = false
	balle.CanTouch = false
	balle.CastShadow = false
	balle.Size = Vector3.one * 1.1
	balle.Position = de
	balle.Parent = parent
	local tween = TweenService:Create(balle, TweenInfo.new(duree, Enum.EasingStyle.Linear), { Position = vers })
	tween.Completed:Once(function()
		balle:Destroy()
	end)
	tween:Play()
end

--- Mouvement du modèle pendant `duree` s : `profil(t)` (t de 0 à 1) rend le décalage et la rotation. Non bloquant.
local function mouvement(r: Robot, duree: number, profil: (number) -> (Vector3, number))
	task.spawn(function()
		local debut = os.clock()
		while r.modele.Parent and not r.abattu do
			local t = math.min(1, (os.clock() - debut) / duree)
			local decalage, rotation = profil(t)
			poser(r, decalage, rotation)
			if t >= 1 then
				break
			end
			RunService.Heartbeat:Wait()
		end
		if r.modele.Parent and not r.abattu then
			poser(r, Vector3.zero, 0)
		end
	end)
end

--- Vrai si le modèle suit le contrat d'animation de World (Corps et son attache PivotArme) : AnimationsRobots peut le jouer.
local function aPoses(r: Robot): boolean
	local corps = r.modele.PrimaryPart
	local pivot = if corps then corps:FindFirstChild("PivotArme") else nil
	return corps ~= nil and corps.Name == "Corps" and pivot ~= nil and pivot:IsA("Attachment")
end

--- Entoure l'acteur du tour (or pour le joueur, rouge pour l'ennemi), et lui seul.
local function marquerActeur()
	for id, r in robots do
		local c = etat[id]
		r.surbrillance.Enabled = id == acteurCourant and not r.abattu
		r.surbrillance.FillTransparency = 1
		r.surbrillance.OutlineColor = if c and c.camp == "joueur" then Style.COULEURS.argent else Style.COULEURS.danger
	end
end

local function abattre(r: Robot, abattu: boolean)
	if r.abattu == abattu then
		return
	end
	r.abattu = abattu
	for part, transparence in r.transparences do
		if part.Parent then
			TweenService:Create(part, TweenInfo.new(0.25), {
				Transparency = if abattu then math.max(transparence, 0.75) else transparence,
			}):Play()
		end
	end
	local pivot = r.sol + Vector3.new(0, r.hauteur * (if abattu then 0.4 else 1), 0)
	r.modele:PivotTo(CFrame.new(pivot) * CFrame.Angles(0, r.lacet, 0) * CFrame.Angles(if abattu then 0.5 else 0, 0, 0))
	r.surbrillance.Enabled = false
end

--- Montre un résultat : nombre flottant, éclat, mise à jour de la barre.
local function montrerResultat(resultat: MoteurCombat.Resultat)
	local r = robots[resultat.cible]
	if not r then
		return
	end
	VueCombat.appliquer(etat, { resultat })
	local genre = resultat.genre
	local valeur = Nombres.abreger(resultat.valeur, 0)
	if genre == "degats" then
		flottant(r, string.format(Textes.tourDegats, valeur), Style.COULEURS.danger)
		eclat(centre(r), Color3.fromRGB(255, 200, 90), 3, 0.25)
		mouvement(r, 0.2, function(t)
			return Vector3.new(math.sin(t * math.pi * 4) * 0.4 * (1 - t), 0, 0), 0
		end)
	elseif genre == "soin" then
		flottant(r, string.format(Textes.tourSoin, valeur), COULEUR_SOIN)
	elseif genre == "bouclier" then
		flottant(r, string.format(Textes.tourBouclier, valeur), COULEUR_BOUCLIER)
	elseif genre == "statut" and resultat.statut then
		flottant(
			r,
			Textes.statuts[resultat.statut] or resultat.statut,
			COULEURS_STATUT[resultat.statut] or Color3.new(1, 1, 1)
		)
	elseif genre == "detruit" then
		abattre(r, true)
	elseif genre == "releve" then
		abattre(r, false)
		flottant(r, Textes.tourReleve, COULEUR_SOIN)
		eclat(centre(r), COULEUR_SOIN, 6, 0.3)
	elseif genre == "rempart" then
		flottant(r, Textes.tourRempart, Style.COULEURS.argent)
		eclat(centre(r), Style.COULEURS.argent, 6, 0.3)
	elseif genre == "passe" then
		flottant(r, Textes.tourPasse, Style.COULEURS.argent)
	end
	afficherEtat(r)
end

--- Les cibles d'une action : la cible choisie, sinon celles de ses résultats (dans l'ordre).
local function ciblesAction(ev: { cible: string?, resultats: { MoteurCombat.Resultat } }): { Robot }
	local liste: { Robot } = {}
	local vus: { [string]: boolean } = {}
	local function ajouter(id: string?)
		if id and not vus[id] and robots[id] then
			vus[id] = true
			table.insert(liste, robots[id])
		end
	end
	ajouter(ev.cible)
	for _, resultat in ev.resultats do
		ajouter(resultat.cible)
	end
	return liste
end

local function attendre(secondes: number)
	if secondes > 0 then
		task.wait(secondes)
	end
end

local function montrerResultats(resultats: { MoteurCombat.Resultat }, duree: number)
	local pas = if #resultats > 1 then math.min(0.12, duree / #resultats) else 0
	for rang, resultat in resultats do
		montrerResultat(resultat)
		if rang < #resultats then
			attendre(pas)
		end
	end
end

-- API ----------------------------------------------------------------------------------------------------------------

--- Vide l'arène (robots, effets) et rend la caméra normale.
function LectureTour.nettoyer()
	for _, r in robots do
		r.modele:Destroy()
	end
	table.clear(robots)
	table.clear(etat)
	acteurCourant = nil
	rendreCamera()
	if dossier then
		dossier:Destroy()
		dossier = nil
	end
end

--- « debut » : pose les combattants et prend la caméra. Un combat suivant remplace le précédent sans rendre la caméra.
function LectureTour.debut(ev: { combattants: { MoteurCombat.CombattantVu } })
	for _, r in robots do
		r.modele:Destroy()
	end
	table.clear(robots)
	if dossier then
		dossier:Destroy()
	end
	local neuf = Instance.new("Folder")
	neuf.Name = "CombatTourVisuel" -- n'existe que chez ce client
	neuf.Parent = Workspace
	dossier = neuf
	etat = VueCombat.copier(ev.combattants)
	local parcelle = Players.LocalPlayer:GetAttribute(Disposition.ATTRIBUTS.parcelle)
	local point = if typeof(parcelle) == "number" then Disposition.ARENES[parcelle] else nil
	if not point then
		avertir("joueur sans parcelle : combat sans arène")
		return
	end
	local origine = Vector3.new(point.x, point.y, point.z)
	for _, c in ev.combattants do
		creerRobot(c, origine)
	end
	prendreCamera(origine)
	-- Présentation : chaque robot apparaît d'un petit saut.
	for _, r in robots do
		mouvement(r, 0.3, function(t)
			return Vector3.new(0, math.sin(t * math.pi) * 1.2, 0), 0
		end)
	end
end

--- « tour » : met en avant l'acteur, montre ses effets de début de tour, sa recharge. Rend après les avoir montrés.
function LectureTour.tour(ev: { acteur: string, recharge: number, resultats: { MoteurCombat.Resultat }, duree: number })
	acteurCourant = ev.acteur
	marquerActeur()
	local r, c = robots[ev.acteur], etat[ev.acteur]
	if r and c then
		c.recharge = ev.recharge
		afficherEtat(r)
	end
	montrerResultats(ev.resultats, ev.duree * 0.6)
end

--- « action » : anime l'acteur selon la capacité, puis montre ses résultats à l'instant d'impact de l'animation
--- (PosesRobots.IMPACT). Rend vers la fin de `duree` (le serveur attend toute la durée avant le tour suivant).
function LectureTour.action(ev: {
	acteur: string,
	animation: Reglages.Animation,
	cible: string?,
	resultats: { MoteurCombat.Resultat },
	recharge: number,
	duree: number,
})
	local debut = os.clock()
	local acteur = robots[ev.acteur]
	local duree = math.max(0.3, ev.duree)
	local cibles = ciblesAction(ev)
	local visee: Robot? = nil -- la première cible autre que l'acteur : celle du geste
	for _, cible in cibles do
		if cible ~= acteur then
			visee = cible
			break
		end
	end
	local impact = (PosesRobots.IMPACT[ev.animation] or 0.5) * duree
	local poses = acteur ~= nil and aPoses(acteur)
	if acteur then
		local c = etat[ev.acteur]
		local direction = Vector3.new(0, 0, if c and c.camp == "joueur" then 1 else -1)
		if visee then
			local ecart = visee.sol - acteur.sol
			ecart = Vector3.new(ecart.X, 0, ecart.Z)
			if ecart.Magnitude > 0.1 then
				direction = ecart.Unit
			end
		end
		if poses then
			local contact = 1.2 * (acteur.modele:GetScale() + (if visee then visee.modele:GetScale() else 0))
			task.spawn(AnimationsRobots.jouer, acteur.modele, ev.animation, {
				cible = if visee then centre(visee) else nil,
				duree = duree,
				ecart = contact,
				parent = dossier :: Instance?,
				arreter = function()
					return acteur.abattu or acteur.modele.Parent == nil -- tué pendant son geste (épines) : on ne le relève pas
				end,
			})
			if ev.animation == "tir" then -- AnimationsRobots tire sur la première cible : les autres reçoivent le leur
				for _, cible in cibles do
					if cible ~= acteur and cible ~= visee then
						task.delay(PosesRobots.DEPART_TIR * duree, function()
							projectile(
								centre(acteur),
								centre(cible),
								Style.COULEURS.argent,
								impact - PosesRobots.DEPART_TIR * duree
							)
						end)
					end
				end
			end
		elseif ev.animation == "coup" then
			-- Repli : grand élan vers la cible, puis retour.
			local distance = if visee then math.max(0, math.min(14, (visee.sol - acteur.sol).Magnitude - 4)) else 6
			mouvement(acteur, duree * 0.8, function(t)
				local aller = if t < 0.5 then math.sin(t * math.pi) else math.sin(t * math.pi) ^ 2
				return direction * distance * aller + Vector3.new(0, math.sin(t * math.pi) * 1.2, 0), 0
			end)
		elseif ev.animation == "tir" then
			mouvement(acteur, impact, function(t)
				return -direction * 0.8 * math.sin(t * math.pi), 0
			end)
			for _, cible in cibles do
				if cible ~= acteur then
					projectile(centre(acteur), centre(cible), Style.COULEURS.argent, impact)
				end
			end
		elseif ev.animation == "special" then
			mouvement(acteur, duree * 0.7, function(t)
				return Vector3.new(0, math.sin(t * math.pi) * 3, 0), t * 2 * math.pi
			end)
			eclat(centre(acteur), Style.COULEURS.violet, 7, impact)
		else
			-- soin, bouclier : petit bond sur place.
			mouvement(acteur, duree * 0.5, function(t)
				return Vector3.new(0, math.sin(t * math.pi) * 1.5, 0), 0
			end)
		end
		if c then
			c.recharge = ev.recharge
		end
	end
	attendre(impact)
	if ev.animation == "soin" or ev.animation == "bouclier" then
		local soin = ev.animation == "soin"
		for _, cible in cibles do
			-- AnimationsRobots montre déjà l'effet sur la cible du geste (ou sur l'acteur seul).
			if not (poses and cible == (visee or acteur)) then
				eclat(
					centre(cible),
					if soin then COULEUR_SOIN else COULEUR_BOUCLIER,
					if soin then 6 else 8,
					0.3,
					Enum.Material.ForceField
				)
			end
		end
	end
	montrerResultats(ev.resultats, duree * 0.2)
	if acteur then
		afficherEtat(acteur)
	end
	attendre(duree * 0.9 - (os.clock() - debut))
end

--- État courant des combattants (résultats appliqués), pour le menu radial.
function LectureTour.etat(): VueCombat.Combattants
	return etat
end

--- Où est le robot à l'écran (pixels de la fenêtre, ScreenInsets None) ; nil s'il n'est pas posé ou hors champ.
function LectureTour.ecran(id: string): Vector2?
	local r = robots[id]
	local camera = Workspace.CurrentCamera
	if not (r and camera) then
		return nil
	end
	local point, visible = camera:WorldToViewportPoint(centre(r))
	if not visible then
		return nil
	end
	return Vector2.new(point.X, point.Y)
end

--- Entoure ces robots (cibles possibles) d'une couleur ; nil ou liste vide : plus de cible entourée.
function LectureTour.marquerCibles(ids: { string }?, couleur: Color3?)
	marquerActeur()
	for id, r in robots do
		if ids and table.find(ids, id) then
			r.surbrillance.Enabled = true
			r.surbrillance.OutlineColor = couleur or Style.COULEURS.argent
			r.surbrillance.FillColor = couleur or Style.COULEURS.argent
			r.surbrillance.FillTransparency = 0.7
		end
	end
end

function LectureTour.enCours(): boolean
	return dossier ~= nil
end

return LectureTour
