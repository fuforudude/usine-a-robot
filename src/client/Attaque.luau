--!strict
-- Attaque (spec 2026-12-16-armes-course-portail) : utiliser une arme en main (clic, gâchette droite, toucher l'écran)
-- envoie au serveur le point visé et un numéro de coup (remote Attaquer). Le serveur choisit seul la cible et les dégâts.
-- Ressenti (specs 2026-12-17-ressenti-ascenseur et 2026-12-17-armes-etages) : à chaque coup que le serveur accepterait,
-- le tireur voit aussitôt (prédit) un geste ample de haut en bas au corps à corps (bras et arme, sans étincelles) ou un
-- recul, un flash et son tir (Tirs : projectile ou rayon) à distance, et entend un son (Reglages.SONS). Le tir prédit
-- suit le trajet que le serveur jouera (Visee.trajet, aide à la visée comprise), et se recale sur celui que le serveur
-- annonce (remote Coup) s'il en diffère : ce qu'on voit toucher est ce qui touche. Les autres joueurs voient le même coup
-- quand le serveur l'annonce ; un projectile s'arrête où le serveur le dit (Impact). Purement visuel : le serveur ne sait
-- rien de tout cela.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Disposition = require(ReplicatedStorage.Partage.Disposition)
local Reglages = require(ReplicatedStorage.Partage.Reglages)
local ReglesArmes = require(ReplicatedStorage.Partage.ReglesArmes)
local Remotes = require(ReplicatedStorage.Partage.Remotes)
local Ressenti = require(ReplicatedStorage.Partage.Ressenti)
local Visee = require(ReplicatedStorage.Partage.Visee)
local RetourClic = require(script.Parent.RetourClic)
local Tirs = require(script.Parent.Tirs)

local R = Reglages.RESSENTI
-- studs : un tir prédit qui finit plus loin que ça de celui du serveur (comptés depuis la racine du tireur, qui n'est pas
-- tout à fait au même endroit chez lui et au serveur) est recalé sur lui
local ECART_RECALAGE = 1.5
local MEMOIRE_PREDITS = 64 -- tirs prédits retenus en attendant leur Coup (un coup refusé n'en reçoit jamais)

local branches: { [Instance]: boolean } = setmetatable({}, { __mode = "k" }) :: any -- outils déjà écoutés
local connexions: { RBXScriptConnection } = {}
local dernierCoup: number? = nil -- dernier coup envoyé, compté par joueur comme le serveur (ReglesArmes.coupPermis)
local gestes: { [Weld]: boolean } = setmetatable({}, { __mode = "k" }) :: any -- soudures en plein geste
local predits: { [number]: Vector3 } = {} -- bout du trajet prédit (depuis la racine) de chaque tir à distance
local numero = 0 -- coups envoyés par ce client : relie l'Impact d'un projectile à son affichage prédit

-- Une épaule en plein geste : sa jointure, son repère dans le torse, l'Animator du personnage et le début du geste.
-- La jointure est rangée selon son genre (contrainte ou moteur), les deux ayant un Transform.
type Bras = {
	jointure: Instance,
	contrainte: AnimationConstraint?,
	moteur: Motor6D?,
	repere: CFrame,
	animateur: Animator?,
	debut: number,
}
local bras: { Bras } = {}

local Attaque = {}

-- Une étape d'un geste de l'arme : sa durée, son accélération et le côté poignée de l'arme à atteindre.
type Etape = { duree: number, sens: Enum.EasingDirection, c1: CFrame }

-- L'épaule droite d'un personnage et son repère dans le torse : AnimationConstraint d'un R15 (Avatar Joint Upgrade,
-- repère = son Attachment0), sinon Motor6D (R15 ancien ou R6, repère = C0). Nil sans l'une ni l'autre : seule l'arme
-- bouge.
local function epaule(personnage: Model): (Instance?, CFrame)
	for _, nom in { "RightShoulder", "Right Shoulder" } do
		local jointure = personnage:FindFirstChild(nom, true)
		if jointure and jointure:IsA("AnimationConstraint") then
			local attache = jointure.Attachment0
			return jointure, if attache then attache.CFrame else CFrame.identity
		elseif jointure and jointure:IsA("Motor6D") then
			return jointure, jointure.C0
		end
	end
	return nil, CFrame.identity
end

-- Le bras lancé par un geste au corps à corps (Ressenti.angleBras) : à chaque image, avant la physique, un décalage
-- s'ajoute à la pose que l'Animator vient d'écrire dans le Transform de l'épaule (méthode de l'Avatar Joint Upgrade, qui
-- vaut aussi pour un Motor6D). Rien quand l'Animator ralentit son évaluation : il ne réécrirait pas le Transform, et le
-- décalage s'accumulerait.
local function poserBras()
	local maintenant = os.clock()
	for i = #bras, 1, -1 do
		local enCours = bras[i]
		local t = maintenant - enCours.debut
		if t >= R.dureeGeste or not enCours.jointure.Parent then
			table.remove(bras, i)
		elseif not (enCours.animateur and enCours.animateur.EvaluationThrottled) then
			local decalage = Ressenti.leverBras(enCours.repere, Ressenti.angleBras(t))
			local contrainte, moteur = enCours.contrainte, enCours.moteur
			if contrainte then
				contrainte.Transform = decalage * contrainte.Transform
			end
			if moteur then
				moteur.Transform = decalage * moteur.Transform
			end
		end
	end
end

local function leverBras(personnage: Model)
	local jointure, repere = epaule(personnage)
	if not jointure then
		return
	end
	for i, enCours in bras do
		if enCours.jointure == jointure then
			table.remove(bras, i) -- un nouveau coup reprend le geste du début
			break
		end
	end
	local animateur = personnage:FindFirstChildWhichIsA("Animator", true)
	table.insert(bras, {
		jointure = jointure,
		contrainte = if jointure:IsA("AnimationConstraint") then jointure else nil,
		moteur = if jointure:IsA("Motor6D") then jointure else nil,
		repere = repere,
		animateur = animateur,
		debut = os.clock(),
	})
end

-- Fait bouger l'arme dans la main : la soudure RightGrip (créée par Roblox à l'équipement) tient la poignée, on déplace
-- seulement son côté poignée (C1), côté client, puis on le remet. Sans soudure trouvée, pas de geste (le son reste).
-- À distance : la poignée recule et la bouche se relève (Ressenti.reculC1). Corps à corps : élan (bras levé, arme
-- basculée en arrière), frappe de haut en bas (arme vers l'avant, bras qui redescend), retour (Ressenti.basculeC1 pour
-- l'arme, leverBras pour le bras, aux mêmes temps) ; la bascule part de la tenue de l'arme, quel que soit son Grip.
local function geste(personnage: Model, arme: Reglages.Arme)
	local main = personnage:FindFirstChild("RightHand") or personnage:FindFirstChild("Right Arm")
	local soudure = if main then main:FindFirstChild("RightGrip") else nil
	if not soudure or not soudure:IsA("Weld") or gestes[soudure] then
		return
	end
	gestes[soudure] = true
	local origine = soudure.C1
	if not arme.distance then
		leverBras(personnage)
	end
	local etapes: { Etape } = if arme.distance
		then {
			{
				duree = R.dureeCoup * 0.35,
				sens = Enum.EasingDirection.Out,
				c1 = Ressenti.reculC1(origine, R.recul, R.cabrage),
			},
			{ duree = R.dureeCoup * 0.65, sens = Enum.EasingDirection.InOut, c1 = origine },
		}
		else {
			{ duree = R.dureeGeste * 0.3, sens = Enum.EasingDirection.Out, c1 = Ressenti.basculeC1(origine, -R.elan) },
			{
				duree = R.dureeGeste * 0.25,
				sens = Enum.EasingDirection.In,
				c1 = Ressenti.basculeC1(origine, R.angleCoup),
			},
			{ duree = R.dureeGeste * 0.45, sens = Enum.EasingDirection.InOut, c1 = origine },
		}
	local function jouer(rang: number)
		local etape = etapes[rang]
		if not etape then
			soudure.C1 = origine
			gestes[soudure] = nil
			return
		end
		local info = TweenInfo.new(etape.duree, Enum.EasingStyle.Quad, etape.sens)
		local tween = TweenService:Create(soudure, info, { C1 = etape.c1 })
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

-- Le coup du joueur local, prédit (il n'attend pas le serveur). Le tir part de la bouche de l'arme le long du trajet que
-- le serveur jouera (Visee.trajet, de la racine) : vers la cible de l'aide à la visée, sinon vers le bout du trajet.
local function ressentir(outil: Tool, arme: Reglages.Arme, visee: Vector3, n: number)
	local id = outil:GetAttribute(Disposition.ATTRIBUTS.arme)
	local personnage = outil.Parent
	local poignee = outil:FindFirstChild("Handle")
	if
		typeof(id) ~= "string"
		or not personnage
		or not personnage:IsA("Model")
		or not poignee
		or not poignee:IsA("BasePart")
	then
		return
	end
	geste(personnage, arme)
	RetourClic.son(Ressenti.sonArme(arme), poignee)
	local racine = Visee.racine(personnage)
	if not arme.distance or not racine then
		return
	end
	local joueur = Players.LocalPlayer
	local champs = CollectionService:GetTagged(Disposition.TAGS.champForce) -- traversés par les coups, comme au serveur
	local trajet = Visee.trajet(joueur, racine, visee, arme, champs)
	predits[n], predits[n - MEMOIRE_PREDITS] = trajet.fin - racine.Position, nil
	local cible = trajet.cible
	tirer(joueur, n, id, arme, bouche(outil, poignee), if cible and arme.projectile then cible.position else trajet.fin)
end

-- Son propre coup, annoncé par le serveur : s'il l'a envoyé ailleurs que prévu (la cible a bougé entre-temps), le tir
-- montré est recalé sur le sien. Un projectile change de route en vol ; un rayon est redessiné jusqu'où il s'arrête.
local function recaler(id: string, n: number, depart: Vector3, fin: Vector3)
	local predit = predits[n]
	predits[n] = nil
	local arme = ReglesArmes.arme(id)
	if not predit or not arme or (fin - depart - predit).Magnitude <= ECART_RECALAGE then
		return
	end
	local joueur = Players.LocalPlayer
	if arme.projectile then
		Tirs.recaler(cle(joueur, n), fin)
		return
	end
	local personnage = joueur.Character
	local outil = if personnage then personnage:FindFirstChildOfClass("Tool") else nil
	local poignee = if outil then outil:FindFirstChild("Handle") else nil
	if outil and poignee and poignee:IsA("BasePart") then
		Tirs.lancer(cle(joueur, n), id, arme, bouche(outil, poignee), fin)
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
	table.insert(connexions, RunService.PreSimulation:Connect(poserBras))

	local function surOutil(outil: Instance)
		if outil:IsA("Tool") and outil:GetAttribute(Disposition.ATTRIBUTS.arme) ~= nil and not branches[outil] then
			branches[outil] = true
			-- Déconnectée avec l'outil, détruit à la mort.
			outil.Activated:Connect(function()
				local arme = ReglesArmes.arme(outil:GetAttribute(Disposition.ATTRIBUTS.arme))
				local maintenant = os.clock()
				if not arme or not ReglesArmes.coupPermis(dernierCoup, maintenant, arme) then
					return -- trop tôt : ni envoyé, ni montré (le serveur aurait pu le refuser)
				end
				dernierCoup = maintenant
				local visee = souris.Hit.Position
				numero += 1
				remote:FireServer(visee, numero)
				xpcall(ressentir, function(erreur: unknown) -- un effet raté ne coupe jamais le coup
					warn(`[Attaque] ressenti : {erreur}`)
				end, outil, arme, visee, numero)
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
				typeof(auteur) ~= "Instance"
				or not auteur:IsA("Player")
				or typeof(id) ~= "string"
				or typeof(n) ~= "number"
				or typeof(depart) ~= "Vector3"
				or typeof(fin) ~= "Vector3"
			then
				return
			end
			if auteur == joueur then -- son propre coup est déjà montré : recalé au besoin
				xpcall(recaler, function(erreur: unknown)
					warn(`[Attaque] recalage : {erreur}`)
				end, id, n, depart, fin)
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
	table.clear(bras)
	table.clear(predits)
	for _, connexion in connexions do
		connexion:Disconnect()
	end
	table.clear(connexions)
end

return Attaque
