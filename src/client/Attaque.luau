--!strict
-- Attaque (spec 2026-12-16-armes-course-portail) : utiliser une arme en main (clic, gâchette droite, toucher l'écran)
-- envoie au serveur le point visé et un numéro de coup (remote Attaquer). Le serveur choisit seul la cible et les dégâts.
-- Ressenti (specs 2026-12-17-ressenti-ascenseur et 2026-12-17-armes-etages) : à chaque coup que le serveur accepterait,
-- le tireur voit aussitôt (prédit) un geste ample de haut en bas au corps à corps (bras et arme, sans étincelles) ou un
-- recul, un flash et son tir (Tirs : projectile ou rayon) à distance, et entend un son (Reglages.SONS). Les autres joueurs
-- voient le même coup quand le serveur l'annonce (remote Coup) ; un projectile s'arrête où le serveur le dit (Impact).
-- Purement visuel : le serveur ne sait rien de tout cela.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Disposition = require(ReplicatedStorage.Partage.Disposition)
local Reglages = require(ReplicatedStorage.Partage.Reglages)
local ReglesArmes = require(ReplicatedStorage.Partage.ReglesArmes)
local Remotes = require(ReplicatedStorage.Partage.Remotes)
local Ressenti = require(ReplicatedStorage.Partage.Ressenti)
local RetourClic = require(script.Parent.RetourClic)
local Tirs = require(script.Parent.Tirs)

local R = Reglages.RESSENTI

local branches: { [Instance]: boolean } = setmetatable({}, { __mode = "k" }) :: any -- outils déjà écoutés
local connexions: { RBXScriptConnection } = {}
local derniers: { [Instance]: number } = setmetatable({}, { __mode = "k" }) :: any -- dernier coup ressenti, par outil
local gestes: { [Weld]: boolean } = setmetatable({}, { __mode = "k" }) :: any -- soudures en plein geste
local numero = 0 -- coups envoyés par ce client : relie l'Impact d'un projectile à son affichage prédit

local Attaque = {}

-- Une étape d'un geste : sa durée, son accélération, le côté poignée de l'arme et le C0 de l'épaule à atteindre.
type Etape = { duree: number, sens: Enum.EasingDirection, c1: CFrame, c0: CFrame }

-- L'épaule droite (Motor6D) d'un personnage R15 ou R6, nil sinon (jointures d'un autre genre : seule l'arme bouge).
local function epaule(personnage: Model): Motor6D?
	local bras = personnage:FindFirstChild("RightUpperArm")
	local torse = personnage:FindFirstChild("Torso")
	local jointure = if bras
		then bras:FindFirstChild("RightShoulder")
		elseif torse then torse:FindFirstChild("Right Shoulder")
		else nil
	return if jointure and jointure:IsA("Motor6D") then jointure else nil
end

-- Fait bouger l'arme dans la main : la soudure RightGrip (créée par Roblox à l'équipement) tient la poignée, on déplace
-- seulement son côté poignée (C1), côté client, puis on le remet. Sans soudure trouvée, pas de geste (le son reste).
-- À distance : la poignée recule et la bouche se relève (Ressenti.reculC1). Corps à corps : élan (bras levé, arme
-- basculée en arrière), frappe de haut en bas (arme vers l'avant, bras qui redescend), retour (Ressenti.basculeC1,
-- leverBras) ; la bascule part de la tenue de l'arme, quel que soit son Grip.
local function geste(personnage: Model, arme: Reglages.Arme)
	local main = personnage:FindFirstChild("RightHand") or personnage:FindFirstChild("Right Arm")
	local soudure = if main then main:FindFirstChild("RightGrip") else nil
	if not soudure or not soudure:IsA("Weld") or gestes[soudure] then
		return
	end
	gestes[soudure] = true
	local origine = soudure.C1
	local jointure = if arme.distance then nil else epaule(personnage)
	local origineEpaule = if jointure then jointure.C0 else CFrame.identity
	local etapes: { Etape } = if arme.distance
		then {
			{
				duree = R.dureeCoup * 0.35,
				sens = Enum.EasingDirection.Out,
				c1 = Ressenti.reculC1(origine, R.recul, R.cabrage),
				c0 = origineEpaule,
			},
			{ duree = R.dureeCoup * 0.65, sens = Enum.EasingDirection.InOut, c1 = origine, c0 = origineEpaule },
		}
		else {
			{
				duree = R.dureeGeste * 0.3,
				sens = Enum.EasingDirection.Out,
				c1 = Ressenti.basculeC1(origine, -R.elan),
				c0 = Ressenti.leverBras(origineEpaule, R.bras),
			},
			{
				duree = R.dureeGeste * 0.25,
				sens = Enum.EasingDirection.In,
				c1 = Ressenti.basculeC1(origine, R.angleCoup),
				c0 = Ressenti.leverBras(origineEpaule, -R.bras / 2),
			},
			{ duree = R.dureeGeste * 0.45, sens = Enum.EasingDirection.InOut, c1 = origine, c0 = origineEpaule },
		}
	local function jouer(rang: number)
		local etape = etapes[rang]
		if not etape then
			soudure.C1 = origine
			if jointure then
				jointure.C0 = origineEpaule
			end
			gestes[soudure] = nil
			return
		end
		local info = TweenInfo.new(etape.duree, Enum.EasingStyle.Quad, etape.sens)
		local tween = TweenService:Create(soudure, info, { C1 = etape.c1 })
		if jointure then
			TweenService:Create(jointure, info, { C0 = etape.c0 }):Play()
		end
		tween.Completed:Once(function()
			jouer(rang + 1)
		end)
		tween:Play()
	end
	jouer(1)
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

local function cle(auteur: Player, n: number): string
	return `{auteur.UserId}:{n}`
end

-- Le tir d'une arme à distance, de la bouche `depart` : un rayon jusqu'à `fin`, ou un projectile vers `fin` sur toute
-- sa portée.
local function tirer(auteur: Player, n: number, id: string, arme: Reglages.Arme, depart: Vector3, fin: Vector3)
	RetourClic.flash(depart)
	if arme.projectile then
		local axe = fin - depart
		if axe.Magnitude < 1e-3 then
			return
		end
		fin = depart + axe.Unit * arme.portee
	end
	Tirs.lancer(cle(auteur, n), id, arme, depart, fin)
end

-- Le coup du joueur local, prédit (il n'attend pas le serveur).
local function ressentir(outil: Tool, visee: Vector3, n: number)
	local id = outil:GetAttribute(Disposition.ATTRIBUTS.arme)
	local arme = ReglesArmes.arme(id)
	local personnage = outil.Parent
	local poignee = outil:FindFirstChild("Handle")
	if
		not arme
		or typeof(id) ~= "string"
		or not personnage
		or not personnage:IsA("Model")
		or not poignee
		or not poignee:IsA("BasePart")
	then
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
		local depart = bouche(outil, poignee)
		tirer(Players.LocalPlayer, n, id, arme, depart, Ressenti.pointImpact(depart, visee, arme.portee))
	end
end

-- Le coup d'un autre joueur, annoncé par le serveur (remote Coup) : son geste, son son, et son tir parti de la bouche de
-- son arme quand on la voit (sinon de sa racine, `depart`), dans la direction que le serveur a choisie.
local function montrer(auteur: Player, id: string, n: number, depart: Vector3, fin: Vector3)
	local arme = ReglesArmes.arme(id)
	if not arme then
		return
	end
	local personnage = auteur.Character
	local outil = if personnage then personnage:FindFirstChildOfClass("Tool") else nil
	local poignee = if outil then outil:FindFirstChild("Handle") else nil
	if personnage then
		geste(personnage, arme)
	end
	local tenue = if outil and poignee and poignee:IsA("BasePart") then poignee else nil
	if tenue then
		RetourClic.son(Ressenti.sonArme(arme), tenue)
	end
	if arme.distance then
		local bout = if outil and tenue then bouche(outil, tenue) else depart
		tirer(auteur, n, id, arme, bout, if arme.projectile then bout + (fin - depart) else fin)
	end
end

function Attaque.demarrer()
	local joueur = Players.LocalPlayer
	local souris = joueur:GetMouse() -- suit aussi le toucher sur mobile : le point tapé est la visée
	local remote = Remotes.obtenir("Attaquer")
	Tirs.demarrer()

	local function surOutil(outil: Instance)
		if outil:IsA("Tool") and outil:GetAttribute(Disposition.ATTRIBUTS.arme) ~= nil and not branches[outil] then
			branches[outil] = true
			-- Déconnectée avec l'outil, détruit à la mort.
			outil.Activated:Connect(function()
				local visee = souris.Hit.Position
				numero += 1
				remote:FireServer(visee, numero)
				xpcall(ressentir, function(erreur: unknown) -- un effet raté ne coupe jamais le coup
					warn(`[Attaque] ressenti : {erreur}`)
				end, outil, visee, numero)
			end)
		end
	end
	local function surPersonnage(personnage: Model)
		-- La souris traverse son propre corps et son arme : sinon, une cible collée à soi est souvent « visée » sur soi.
		souris.TargetFilter = personnage
		for _, enfant in personnage:GetChildren() do
			surOutil(enfant)
		end
		personnage.ChildAdded:Connect(surOutil) -- un outil équipé entre dans le personnage ; déconnectée à sa destruction
	end
	table.insert(connexions, joueur.CharacterAdded:Connect(surPersonnage))
	if joueur.Character then
		surPersonnage(joueur.Character)
	end

	table.insert(
		connexions,
		Remotes.obtenir("Coup").OnClientEvent:Connect(function(auteur, id, n, depart, fin)
			if
				auteur == joueur -- son propre coup est déjà affiché
				or typeof(auteur) ~= "Instance"
				or not auteur:IsA("Player")
				or typeof(id) ~= "string"
				or typeof(n) ~= "number"
				or typeof(depart) ~= "Vector3"
				or typeof(fin) ~= "Vector3"
			then
				return
			end
			xpcall(montrer, function(erreur: unknown)
				warn(`[Attaque] coup d'un autre joueur : {erreur}`)
			end, auteur, id, n, depart, fin)
		end)
	)
	table.insert(
		connexions,
		Remotes.obtenir("Impact").OnClientEvent:Connect(function(auteur, n, position)
			if typeof(auteur) == "Instance" and auteur:IsA("Player") and typeof(n) == "number" then
				if typeof(position) == "Vector3" then
					Tirs.impact(cle(auteur, n), position)
				end
			end
		end)
	)
end

function Attaque.arreter()
	Tirs.arreter()
	for _, connexion in connexions do
		connexion:Disconnect()
	end
	table.clear(connexions)
end

return Attaque
