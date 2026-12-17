--!strict
-- L'ascenseur de chaque parcelle (spec 2026-12-17-etage-2-ascenseur) : une cabine pilotée par le serveur entre le
-- rez-de-chaussée et les étages 1 et 2. Règles pures : Cabine. Contrat des instances : Disposition (ASCENSEUR).
--
-- Choix technique : la cabine est un assemblage physique (parts soudées au plancher, désancrées) qui glisse sur un
-- PrismaticConstraint en servo, possédé par le serveur. Le serveur déplace la consigne (TargetPosition) en douceur à
-- chaque image. Un personnage debout sur une pièce physique en mouvement est porté par Roblox (il prend la vitesse de
-- son sol) : il ne tombe pas à la descente et ne s'enfonce pas à la montée, contrairement à une pièce ancrée déplacée
-- par CFrame ou TweenService, que le personnage ne suit pas (il saute à la descente, traverse ou tressaute à la montée).
-- Filets : portes de palier fermées hors de l'arrêt (personne ne tombe dans le puits) et ouvertes seulement quand la
-- cabine est réellement à l'arrêt (CurrentPosition) ; départ retardé tant qu'un personnage occupe le seuil (rien n'est
-- coincé entre cabine et linteau, comme le détecteur d'une vraie porte) ; tout joueur trouvé dans le puits (sous la
-- cabine, sur son toit) est reposé dans la cabine, au départ puis toutes les Reglages.ASCENSEUR.sondage secondes.
-- Tout joueur peut s'en servir (intrus compris). Demandes (spec 2026-12-17-ressenti-ascenseur) : dehors, une invite
-- « Appeler » par palier (ProximityPrompt) ; dedans, une seule invite « Utiliser » qui ne fait rien côté serveur : le
-- client ouvre le popup des étages et envoie le remote ChoisirNiveau. Le serveur revérifie tout (Cabine.refus et
-- Cabine.refusChoix : niveau, étage acheté par le propriétaire, distance, cadence). Attribut EnTrajet sur la cabine.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Disposition = require(ReplicatedStorage.Partage.Disposition)
local Reglages = require(ReplicatedStorage.Partage.Reglages)
local ReglesCabine = require(ReplicatedStorage.Partage.ReglesCabine)
local Remotes = require(ReplicatedStorage.Partage.Remotes)
local Cabine = require(script.Parent.Cabine)
local Donnees = require(script.Parent.Donnees)

local ASCENSEUR, REGLAGES = Disposition.ASCENSEUR, Reglages.ASCENSEUR
local NOMS, ATTRIBUTS, TAGS = Disposition.NOMS, Disposition.ATTRIBUTS, Disposition.TAGS
local FORCE = 1e7 -- force du servo : la cabine et six personnages, avec une large marge
local SEUIL = 1.4 -- studs : épaisseur du volume du seuil, centré sur la porte (0,6 de jeu jusqu'à la cabine)
local CALAGE_MAX = 5 -- s : la porte s'ouvre au plus tard alors, même si la cabine n'a pas atteint son arrêt

type Ascenseur = {
	batiment: Instance,
	cabine: Model,
	plancher: BasePart,
	glissiere: PrismaticConstraint,
	etat: Cabine.Etat,
	portes: { [number]: BasePart },
	transparences: { [number]: number }, -- transparence d'origine de chaque porte (fermée)
	utiliser: ProximityPrompt, -- dans la cabine, une seule : le client ouvre le popup des étages
	appels: { [number]: ProximityPrompt }, -- sur la porte de chaque palier
	calage: number?, -- arrivée de la consigne : instant limite d'attente de la cabine réelle, portes fermées ; nil : calée
	peutPartir: () -> boolean,
}

local ascenseurs: { [Instance]: Ascenseur } = {}
local dernieres: { [Player]: number } = {} -- instant de la dernière demande retenue, par joueur

local Ascenseurs = {}

-- Étages achetés par le propriétaire de cette cabine (celui de la parcelle du bâtiment), 0 sans propriétaire chargé :
-- le niveau n est desservi si n <= étages.
local function etagesAchetes(a: Ascenseur): number
	local numero = a.batiment:GetAttribute(ATTRIBUTS.parcelle)
	for _, joueur in Players:GetPlayers() do
		if numero ~= nil and joueur:GetAttribute(ATTRIBUTS.parcelle) == numero then
			local profil = Donnees.obtenir(joueur)
			return if profil then profil.etages else 0
		end
	end
	return 0
end

-- Le niveau où la cabine est arrêtée portes ouvertes ; nil pendant un trajet ou tant que la porte attend son calage.
local function arretDe(a: Ascenseur): number?
	return if a.etat.arrivee == nil and a.calage == nil then a.etat.niveau else nil
end

-- Invites « Appeler » : pas là où la cabine attend, ni à un palier d'un étage pas encore acheté (le serveur refuserait).
-- Aussi rappelée à chaque sondage : l'achat d'un étage n'a pas d'événement ici.
local function majAppels(a: Ascenseur)
	local arret, servis = arretDe(a), etagesAchetes(a)
	for niveau, invite in a.appels do
		invite.Enabled = niveau ~= arret and niveau <= servis
	end
end

-- Portes et invites selon l'état : la porte du niveau où la cabine est arrêtée est ouverte, les autres fermées ; on
-- n'appelle pas la cabine là où elle attend, et on n'ouvre pas le popup des étages pendant le trajet (EnTrajet).
local function appliquer(a: Ascenseur)
	local arret = arretDe(a)
	for niveau, porte in a.portes do
		local ouverte = niveau == arret
		porte.CanCollide = not ouverte
		porte.CanQuery = not ouverte -- ouverte : ne bloque pas les tirs
		porte.Transparency = if ouverte then 1 else a.transparences[niveau]
	end
	a.utiliser.Enabled = arret ~= nil
	a.cabine:SetAttribute(ATTRIBUTS.enTrajet, arret == nil)
	majAppels(a)
	if arret then
		a.cabine:SetAttribute(ATTRIBUTS.niveau, arret)
	end
end

local function racineVivante(joueur: Player): BasePart?
	local personnage = joueur.Character
	local humanoide = if personnage then personnage:FindFirstChildOfClass("Humanoid") else nil
	local racine = if personnage then personnage:FindFirstChild("HumanoidRootPart") else nil
	if humanoide and humanoide.Health > 0 and racine and racine:IsA("BasePart") then
		return racine
	end
	return nil
end

local function envoyer(a: Ascenseur, joueur: Player, niveau: number)
	dernieres[joueur] = os.clock()
	if Cabine.demander(a.etat, niveau) then
		appliquer(a)
	end
end

-- Appel d'un palier (invite « Appeler »).
local function demander(a: Ascenseur, joueur: Player, niveau: number, cible: BasePart)
	local racine = racineVivante(joueur)
	local maintenant = os.clock()
	if
		not racine
		or Cabine.refus(
			niveau,
			(racine.Position - cible.Position).Magnitude,
			dernieres[joueur],
			maintenant,
			etagesAchetes(a)
		)
	then
		return
	end
	envoyer(a, joueur, niveau)
end

-- Remote ChoisirNiveau(niveau) : la cabine où se trouve le joueur (ReglesCabine.dansLaCabine, comme le popup et la caméra) ;
-- sur un palier ou ailleurs, aucune : refus silencieux, comme tout refus. Rien n'est cru du client, qui n'envoie qu'un nombre.
local function choisir(joueur: Player, niveau: unknown)
	local racine = racineVivante(joueur)
	if not racine then
		return
	end
	local ici: Ascenseur? = nil
	for _, a in ascenseurs do
		if a.plancher:IsDescendantOf(Workspace) and ReglesCabine.dansLaCabine(a.plancher.CFrame, racine.Position) then
			ici = a
			break
		end
	end
	if not ici or Cabine.refusChoix(niveau, true, dernieres[joueur], os.clock(), etagesAchetes(ici)) then
		return
	end
	envoyer(ici, joueur, niveau :: number)
end

local function invite(parent: BasePart, action: string): ProximityPrompt
	local p = Instance.new("ProximityPrompt") -- Style par défaut : lisible, touchable sur mobile
	p.ObjectText = "Ascenseur"
	p.ActionText = action
	p.HoldDuration = 0
	p.MaxActivationDistance = REGLAGES.portee
	p.RequiresLineOfSight = false
	p.Parent = parent
	return p
end

-- Un personnage occupe-t-il le seuil de la porte où la cabine est arrêtée (à cheval entre palier et cabine) ?
local function seuilLibre(a: Ascenseur): boolean
	local porte = a.portes[a.etat.niveau]
	if not porte or not porte:IsDescendantOf(Workspace) then
		return true
	end
	local personnages = {}
	for _, joueur in Players:GetPlayers() do
		if joueur.Character then
			table.insert(personnages, joueur.Character)
		end
	end
	if #personnages == 0 then
		return true
	end
	local filtre = OverlapParams.new()
	filtre.FilterType = Enum.RaycastFilterType.Include
	filtre.FilterDescendantsInstances = personnages
	local volume = Vector3.new(SEUIL, porte.Size.Y, porte.Size.Z) -- X de la porte : son épaisseur (World)
	return #Workspace:GetPartBoundsInBox(porte.CFrame, volume, filtre) == 0
end

-- Tout joueur dans le puits de cette cabine (sous elle, sur son toit) est reposé dans la cabine.
local function secourir(a: Ascenseur)
	if not a.plancher:IsDescendantOf(Workspace) then
		return
	end
	local dessus = a.plancher.CFrame * CFrame.new(0, a.plancher.Size.Y / 2, 0)
	for _, joueur in Players:GetPlayers() do
		local racine = racineVivante(joueur)
		if racine then
			local p = dessus:PointToObjectSpace(racine.Position)
			if Cabine.coince(p.X, p.Y, p.Z) then
				(joueur.Character :: Model):PivotTo(dessus * CFrame.new(0, 3, 0))
			end
		end
	end
end

-- Soude la cabine à son plancher, la désancre et la pose sur une glissière verticale (servo) ancrée au bâtiment.
local function monter(cabine: Model, plancher: BasePart, batiment: Instance): PrismaticConstraint
	local rail = Instance.new("Part")
	rail.Name = "Rail"
	rail.Size = Vector3.new(0.2, 0.2, 0.2)
	rail.CFrame = CFrame.new(plancher.Position)
	rail.Anchored, rail.CanCollide, rail.CanTouch, rail.CanQuery = true, false, false, false
	rail.Transparency = 1
	rail.Parent = batiment
	local axe = Instance.new("Attachment")
	axe.CFrame = CFrame.fromMatrix(Vector3.zero, Vector3.yAxis, -Vector3.xAxis) -- X de l'attache : vers le haut
	axe.Parent = rail
	local attache = Instance.new("Attachment")
	attache.CFrame = plancher.CFrame:ToObjectSpace(rail.CFrame * axe.CFrame)
	attache.Parent = plancher
	for _, partie in cabine:GetDescendants() do
		if partie:IsA("BasePart") and partie ~= plancher then
			local soudure = Instance.new("WeldConstraint")
			soudure.Part0, soudure.Part1 = plancher, partie
			soudure.Parent = partie
		end
	end
	for _, partie in cabine:GetDescendants() do
		if partie:IsA("BasePart") then
			partie.Anchored = false
		end
	end
	local glissiere = Instance.new("PrismaticConstraint")
	glissiere.Attachment0, glissiere.Attachment1 = axe, attache
	glissiere.ActuatorType = Enum.ActuatorType.Servo
	glissiere.ServoMaxForce = FORCE
	glissiere.Speed = REGLAGES.vitesse * 2 -- la consigne avance au plus à vitesse ; le servo la rattrape
	glissiere.LimitsEnabled = true
	glissiere.LowerLimit = 0
	glissiere.UpperLimit = Cabine.decalage(Cabine.niveaux() - 1)
	glissiere.TargetPosition = 0
	glissiere.Parent = rail
	return glissiere
end

-- Le serveur possède la cabine (aucun client ne la pilote). À refaire chaque fois qu'elle revient dans le Workspace.
local function posseder(plancher: BasePart)
	if plancher:IsDescendantOf(Workspace) then
		pcall(plancher.SetNetworkOwner, plancher, nil)
	end
end

local function brancher(batiment: Instance)
	if batiment:GetAttribute(ATTRIBUTS.achatId) ~= ASCENSEUR.id then
		return
	end
	local deja = ascenseurs[batiment]
	if deja then -- montré à nouveau (nouveau propriétaire) : la cabine repart d'un arrêt
		Cabine.reprendre(deja.etat, os.clock())
		deja.glissiere.TargetPosition = Cabine.decalage(deja.etat.niveau)
		deja.calage = os.clock() + CALAGE_MAX -- la cabine réelle a pu s'arrêter en route : portes fermées jusqu'à elle
		posseder(deja.plancher)
		appliquer(deja)
		return
	end
	local trouvee = batiment:FindFirstChild(NOMS.cabine)
	local trouve = if trouvee and trouvee:IsA("Model")
		then trouvee.PrimaryPart or trouvee:FindFirstChild(NOMS.plancherCabine)
		else nil
	if not trouvee or not trouvee:IsA("Model") or not trouve or not trouve:IsA("BasePart") then
		warn(`[Ascenseurs] ascenseur sans Cabine ni Plancher, ignoré : {batiment:GetFullName()}`)
		return
	end
	local cabine, plancher = trouvee :: Model, trouve :: BasePart
	local a: Ascenseur
	a = {
		batiment = batiment,
		cabine = cabine,
		plancher = plancher,
		glissiere = monter(cabine, plancher, batiment),
		etat = Cabine.neuve(os.clock()),
		portes = {},
		transparences = {},
		utiliser = invite(plancher, "Utiliser"),
		appels = {},
		calage = nil,
		peutPartir = function()
			return a.calage == nil and seuilLibre(a)
		end,
	}
	a.utiliser.Name = NOMS.inviteCabine
	for niveau = 0, Cabine.niveaux() - 1 do
		local trouveePorte = batiment:FindFirstChild(`{NOMS.portePalier}{niveau}`, true)
		if trouveePorte and trouveePorte:IsA("BasePart") then
			local porte = trouveePorte :: BasePart
			a.portes[niveau], a.transparences[niveau] = porte, porte.Transparency
			a.appels[niveau] = invite(porte, "Appeler")
			a.appels[niveau].Triggered:Connect(function(joueur)
				demander(a, joueur, niveau, porte)
			end)
		else
			warn(`[Ascenseurs] {batiment:GetFullName()} : pas de porte de palier au niveau {niveau}`)
		end
	end
	ascenseurs[batiment] = a
	posseder(plancher)
	appliquer(a)
end

-- Chaque image : consigne de chaque cabine ; au départ, puits vidé et portes fermées ; à l'arrivée, portes ouvertes
-- une fois la cabine réelle calée sur son arrêt.
local function avancer()
	local maintenant = os.clock()
	for _, a in ascenseurs do
		local avant = a.etat.arrivee
		local decalage, evenement = Cabine.avancer(a.etat, maintenant, a.peutPartir)
		if avant or evenement then
			a.glissiere.TargetPosition = decalage
		end
		if evenement == "depart" then
			secourir(a) -- personne sur le toit (1,5 stud sous le toit de la cage à l'étage 2) ni dessous
		elseif evenement == "arrivee" then
			a.calage = maintenant + CALAGE_MAX
		end
		local calage = a.calage
		if calage and (Cabine.calee(a.glissiere.CurrentPosition, a.etat.niveau) or maintenant >= calage) then
			a.calage = nil
			appliquer(a)
		elseif evenement then
			appliquer(a)
		end
	end
end

-- Au plus 6 cabines x 6 joueurs par passage, à l'arrêt comme en trajet.
local function secourirTout()
	for _, a in ascenseurs do
		secourir(a)
		majAppels(a)
	end
end

function Ascenseurs.demarrer()
	CollectionService:GetInstanceAddedSignal(TAGS.batiment):Connect(brancher)
	for _, batiment in CollectionService:GetTagged(TAGS.batiment) do
		brancher(batiment)
	end
	Remotes.obtenir("ChoisirNiveau").OnServerEvent:Connect(choisir)
	Players.PlayerRemoving:Connect(function(joueur)
		dernieres[joueur] = nil
	end)
	RunService.Heartbeat:Connect(avancer)
	task.spawn(function()
		local signale = false
		while true do
			task.wait(REGLAGES.sondage)
			-- Une erreur n'arrête pas la surveillance ; signalée une fois.
			xpcall(secourirTout, function(erreur: unknown)
				if not signale then
					signale = true
					warn(`[Ascenseurs] secours du puits : {erreur}`)
				end
			end)
		end
	end)
end

return Ascenseurs
