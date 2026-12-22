--!strict
-- Potions (spec 2026-12-17-armes-etages) : distributeurs (ProximityPrompt « Prendre », une potion toutes les
-- POTIONS.delai secondes par joueur et par distributeur), potion bue à l'activation du Tool (effet de POTIONS.duree
-- secondes, par un attribut du Player), effet et potion perdus à la mort. Règles : partage/ReglesPotions. Aucun remote :
-- la prise passe par l'invite, la boisson par Tool.Activated, tous deux vérifiés ici.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Disposition = require(ReplicatedStorage.Partage.Disposition)
local Reglages = require(ReplicatedStorage.Partage.Reglages)
local ReglesPotions = require(ReplicatedStorage.Partage.ReglesPotions)
local Parcelles = require(script.Parent.Parcelles)
local Validation = require(script.Parent.Validation)

local POTIONS = Reglages.POTIONS
local NOMS, TAGS, ATTRIBUTS = Disposition.NOMS, Disposition.TAGS, Disposition.ATTRIBUTS
local MARGE_PRISE = 4 -- studs de plus que l'invite : le personnage a pu bouger pendant l'aller-retour réseau
local ATTRIBUT_EFFET: { [string]: string } =
	{ vitesse = ATTRIBUTS.multiplicateurVitesse, degats = ATTRIBUTS.multiplicateurDegats }

local prises: { [Player]: { [BasePart]: number } } = {} -- dernière prise, par joueur et par distributeur
local jetons: { [Player]: { [string]: number } } = {} -- effet en cours (par attribut) : un délai plus ancien n'y touche pas
local branches: { [Instance]: boolean } = {} -- bâtiments déjà branchés

local Potions = {}

-- L'humanoïde et la racine d'un personnage vivant, sinon nil.
local function vivant(personnage: Model?): (Humanoid?, BasePart?)
	local humanoide = if personnage then personnage:FindFirstChildOfClass("Humanoid") else nil
	local racine = if personnage then personnage:FindFirstChild("HumanoidRootPart") else nil
	if humanoide and humanoide.Health > 0 and racine and racine:IsA("BasePart") then
		return humanoide, racine
	end
	return nil, nil
end

-- Les potions (Tools) que le joueur porte, dans son sac ou en main.
local function potionsDe(joueur: Player): { Tool }
	local liste: { Tool } = {}
	local function chercher(conteneur: Instance?)
		if not conteneur then
			return
		end
		for _, outil in conteneur:GetChildren() do
			if outil:IsA("Tool") and outil:GetAttribute(ATTRIBUTS.potion) ~= nil then
				table.insert(liste, outil)
			end
		end
	end
	chercher(joueur:FindFirstChildOfClass("Backpack"))
	chercher(joueur.Character)
	return liste
end

-- Plus d'effet : l'attribut tombe, et tout délai en cours devient sans objet. Un joueur déjà parti (mort qui suit son
-- départ) n'a plus d'entrée : on ne la recrée pas (fuite).
local function effacer(joueur: Player)
	if not jetons[joueur] then
		return
	end
	jetons[joueur] = {}
	for _, attribut in ATTRIBUT_EFFET do
		joueur:SetAttribute(attribut :: string, nil)
	end
end

local function appliquer(joueur: Player, potion: Reglages.Potion)
	local attribut = ATTRIBUT_EFFET[potion.effet]
	local siens = jetons[joueur]
	if not siens then
		return -- joueur parti
	end
	local jeton = (siens[attribut] or 0) + 1
	siens[attribut] = jeton
	joueur:SetAttribute(attribut, potion.multiplicateur)
	task.delay(POTIONS.duree, function()
		if jetons[joueur] == siens and siens[attribut] == jeton then
			joueur:SetAttribute(attribut, nil)
		end
	end)
end

-- Boire : la potion doit être en main d'un personnage vivant (un client ne peut activer un Tool qu'il ne tient pas,
-- mais le serveur le vérifie).
local function boire(joueur: Player, outil: Tool, potion: Reglages.Potion)
	local personnage = joueur.Character
	if not outil.Parent or outil.Parent ~= personnage or not vivant(personnage) or Parcelles.estAilleurs(joueur) then
		return -- en tower defense, la potion est gardée pour après
	end
	outil:Destroy()
	appliquer(joueur, potion)
end

-- Le Tool de cette potion : le modèle de World (ServerStorage.Potions.<id>), sinon une fiole de secours.
local function fabriquer(id: string): Tool
	local dossier = ServerStorage:FindFirstChild(NOMS.potions)
	local modele = if dossier then dossier:FindFirstChild(id) else nil
	local outil: Tool
	if modele and modele:IsA("Tool") and modele:FindFirstChild("Handle") then
		outil = modele:Clone()
	else
		outil = Instance.new("Tool")
		local fiole = Instance.new("Part")
		fiole.Name = "Handle"
		fiole.Size = Vector3.new(0.6, 1, 0.6)
		fiole.Color = Color3.fromRGB(150, 80, 220)
		fiole.CanCollide = false
		fiole.Massless = true
		fiole.Parent = outil
	end
	outil.Name = Reglages.PAR_ID[id].nom
	outil.CanBeDropped = false
	outil:SetAttribute(ATTRIBUTS.potion, id)
	return outil
end

-- N'importe quel joueur vivant et proche prend une potion, une de chaque sorte à la fois, au plus une par délai.
local function prendre(joueur: Player, id: string, distributeur: BasePart)
	local potion = ReglesPotions.potion(id)
	local _, racine = vivant(joueur.Character)
	local sac = joueur:FindFirstChildOfClass("Backpack")
	local siennes = prises[joueur]
	if
		not potion
		or not racine
		or not sac
		or not siennes
		or not Validation.aPortee(racine.Position, distributeur.Position, POTIONS.porteePrise + MARGE_PRISE)
		or not ReglesPotions.prisePermise(siennes[distributeur], os.clock())
		or Parcelles.estAilleurs(joueur)
	then
		return
	end
	for _, outil in potionsDe(joueur) do
		if outil:GetAttribute(ATTRIBUTS.potion) == id then
			return
		end
	end
	siennes[distributeur] = os.clock()
	local outil = fabriquer(id)
	outil.Activated:Connect(function() -- déconnecté à la destruction du Tool
		boire(joueur, outil, potion :: Reglages.Potion)
	end)
	outil.Parent = sac
end

-- La part qui porte l'invite : le Distributeur (Part, ou PrimaryPart ou première Part d'un Model), sinon la première
-- Part du bâtiment (vieille carte).
local function partDistributeur(batiment: Instance): BasePart?
	local trouve = batiment:FindFirstChild(NOMS.distributeur, true)
	if trouve and trouve:IsA("Model") then
		trouve = trouve.PrimaryPart or trouve:FindFirstChildWhichIsA("BasePart", true)
	end
	trouve = trouve or batiment:FindFirstChildWhichIsA("BasePart", true)
	return if trouve and trouve:IsA("BasePart") then trouve else nil
end

local function brancher(batiment: Instance)
	local id = batiment:GetAttribute(ATTRIBUTS.achatId)
	if branches[batiment] or not ReglesPotions.potion(id) then
		return
	end
	local distributeur = partDistributeur(batiment)
	if not distributeur then
		warn(`[Potions] distributeur sans Part : {batiment:GetFullName()}`)
		return
	end
	local achat = id :: string
	branches[batiment] = true
	batiment.Destroying:Once(function()
		branches[batiment] = nil
	end)
	local invite = Instance.new("ProximityPrompt")
	invite.ActionText = "Prendre"
	invite.ObjectText = Reglages.PAR_ID[achat].nom
	invite.MaxActivationDistance = POTIONS.porteePrise
	invite.RequiresLineOfSight = false
	invite.Triggered:Connect(function(joueur: Player)
		prendre(joueur, achat, distributeur)
	end)
	invite.Parent = distributeur
end

-- Mort : l'effet s'efface et la potion pas encore bue est perdue (le sac n'est refait qu'à la réapparition).
local function apparaitre(joueur: Player, personnage: Model)
	local humanoide = personnage:WaitForChild("Humanoid", 10)
	if humanoide and humanoide:IsA("Humanoid") then
		humanoide.Died:Connect(function() -- déconnecté à la destruction du personnage
			effacer(joueur)
			for _, outil in potionsDe(joueur) do
				outil:Destroy()
			end
		end)
	end
end

local function arriver(joueur: Player)
	prises[joueur], jetons[joueur] = {}, {}
	joueur.CharacterAdded:Connect(function(personnage)
		apparaitre(joueur, personnage)
	end)
	if joueur.Character then
		task.spawn(apparaitre, joueur, joueur.Character)
	end
end

function Potions.demarrer()
	CollectionService:GetInstanceAddedSignal(TAGS.batiment):Connect(brancher)
	for _, batiment in CollectionService:GetTagged(TAGS.batiment) do
		brancher(batiment)
	end
	Players.PlayerAdded:Connect(arriver)
	Players.PlayerRemoving:Connect(function(joueur)
		prises[joueur], jetons[joueur] = nil, nil
	end)
	for _, joueur in Players:GetPlayers() do
		arriver(joueur)
	end
end

return Potions
