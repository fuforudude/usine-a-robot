--!strict
-- Attaque (spec 2026-12-16-armes-course-portail) : utiliser une arme en main (clic, gâchette droite, toucher l'écran)
-- envoie au serveur le point visé (remote Attaquer). Le serveur choisit seul la cible et les dégâts.
-- Ressenti (spec 2026-12-17-ressenti-ascenseur) : à chaque coup que le serveur accepterait, un geste de coup ou un recul
-- de l'arme dans la main (soudure de la poignée), un son (Reglages.SONS) et des étincelles à l'impact ou un flash à la
-- bouche. Purement visuel : le serveur ne sait rien de tout cela.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Disposition = require(ReplicatedStorage.Partage.Disposition)
local Reglages = require(ReplicatedStorage.Partage.Reglages)
local ReglesArmes = require(ReplicatedStorage.Partage.ReglesArmes)
local Remotes = require(ReplicatedStorage.Partage.Remotes)
local Ressenti = require(ReplicatedStorage.Partage.Ressenti)
local RetourClic = require(script.Parent.RetourClic)

local R = Reglages.RESSENTI

local branches: { [Instance]: boolean } = setmetatable({}, { __mode = "k" }) :: any -- outils déjà écoutés
local connexions: { RBXScriptConnection } = {}
local derniers: { [Instance]: number } = setmetatable({}, { __mode = "k" }) :: any -- dernier coup ressenti, par outil
local gestes: { [Weld]: boolean } = setmetatable({}, { __mode = "k" }) :: any -- soudures en plein geste

local Attaque = {}

-- Fait bouger l'arme dans la main : la soudure RightGrip (créée par Roblox à l'équipement) tient la poignée, on déplace
-- seulement son côté poignée (C1), côté client, puis on le remet. Sans soudure trouvée, pas de geste (le son et l'éclat
-- restent). Corps à corps : la poignée bascule ; à distance : elle recule et la bouche se relève (Ressenti.reculC1).
local function geste(personnage: Model, arme: Reglages.Arme)
	local main = personnage:FindFirstChild("RightHand") or personnage:FindFirstChild("Right Arm")
	local soudure = if main then main:FindFirstChild("RightGrip") else nil
	if not soudure or not soudure:IsA("Weld") or gestes[soudure] then
		return
	end
	gestes[soudure] = true
	local origine = soudure.C1
	local cible = if arme.distance
		then Ressenti.reculC1(origine, R.recul, R.cabrage)
		else origine * CFrame.Angles(math.rad(-R.angleCoup), 0, 0)
	local aller = TweenService:Create(soudure, TweenInfo.new(R.dureeCoup * 0.35, Enum.EasingStyle.Quad), { C1 = cible })
	local retour = TweenService:Create(
		soudure,
		TweenInfo.new(R.dureeCoup * 0.65, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut),
		{ C1 = origine }
	)
	aller.Completed:Once(function()
		retour:Play()
	end)
	retour.Completed:Once(function()
		soudure.C1 = origine
		gestes[soudure] = nil
	end)
	aller:Play()
end

-- La bouche de l'arme : le bout de la pièce « Canon » (pistolet, fusil) ou « Bouche » (canon à plasma) quand elle existe,
-- en suivant son axe (le cylindre est long de Size.X, l'arme pointe vers -Z de sa poignée) ; sinon le bout de la poignée.
local function bouche(outil: Tool, poignee: BasePart): Vector3
	local canon = outil:FindFirstChild("Canon", true) or outil:FindFirstChild("Bouche", true)
	local avant = poignee.CFrame.LookVector
	if canon and canon:IsA("BasePart") then
		return Ressenti.boucheCanon(canon.Position, canon.CFrame.RightVector, canon.Size.X, avant)
	end
	return poignee.Position + avant * (poignee.Size.Z / 2)
end

local function ressentir(outil: Tool, visee: Vector3)
	local arme = ReglesArmes.arme(outil:GetAttribute(Disposition.ATTRIBUTS.arme))
	local personnage = outil.Parent
	local poignee = outil:FindFirstChild("Handle")
	if not arme or not personnage or not personnage:IsA("Model") or not poignee or not poignee:IsA("BasePart") then
		return
	end
	local maintenant = os.clock()
	if not ReglesArmes.coupPermis(derniers[outil], maintenant, arme) then
		return -- le serveur ignorerait ce coup : rien à ressentir
	end
	derniers[outil] = maintenant
	geste(personnage, arme)
	RetourClic.son(Ressenti.sonArme(arme), poignee)
	if arme.distance then
		RetourClic.flash(bouche(outil, poignee))
	else
		local racine = personnage:FindFirstChild("HumanoidRootPart")
		local origine = if racine and racine:IsA("BasePart") then racine.Position else poignee.Position
		RetourClic.etincelles(Ressenti.pointImpact(origine, visee, arme.portee))
	end
end

function Attaque.demarrer()
	local joueur = Players.LocalPlayer
	local souris = joueur:GetMouse() -- suit aussi le toucher sur mobile : le point tapé est la visée
	local remote = Remotes.obtenir("Attaquer")

	local function surOutil(outil: Instance)
		if outil:IsA("Tool") and outil:GetAttribute(Disposition.ATTRIBUTS.arme) ~= nil and not branches[outil] then
			branches[outil] = true
			-- Déconnectée avec l'outil, détruit à la mort.
			outil.Activated:Connect(function()
				local visee = souris.Hit.Position
				remote:FireServer(visee)
				xpcall(ressentir, function(erreur: unknown) -- un effet raté ne coupe jamais le coup
					warn(`[Attaque] ressenti : {erreur}`)
				end, outil, visee)
			end)
		end
	end
	local function surPersonnage(personnage: Model)
		for _, enfant in personnage:GetChildren() do
			surOutil(enfant)
		end
		personnage.ChildAdded:Connect(surOutil) -- un outil équipé entre dans le personnage ; déconnectée à sa destruction
	end
	table.insert(connexions, joueur.CharacterAdded:Connect(surPersonnage))
	if joueur.Character then
		surPersonnage(joueur.Character)
	end
end

function Attaque.arreter()
	for _, connexion in connexions do
		connexion:Disconnect()
	end
	table.clear(connexions)
end

return Attaque
