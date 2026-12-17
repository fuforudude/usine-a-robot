--!strict
-- Visuels des tirs (spec 2026-12-17-armes-etages), côté client seulement : projectile qui vole, rayon instantané (laser,
-- arc électrique), explosion. Modèles de World dans ReplicatedStorage.Projectiles (VISUELS),
-- sinon un visuel simple fait ici. Le serveur décide seul des touchés (remotes Coup et Impact) : rien ici ne compte.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Disposition = require(ReplicatedStorage.Partage.Disposition)
local Reglages = require(ReplicatedStorage.Partage.Reglages)

local R = Reglages.RESSENTI
local NOMS = Disposition.NOMS
-- Visuel de World (ReplicatedStorage.Projectiles, contrat en tête de outils/monde/Projectiles.luau) de chaque arme à
-- distance, et de l'explosion.
local VISUELS: { [string]: string } =
	{ cheminee = "Rivet", entrepot = "Plasma", panneaux_solaires = "Laser", lance_eclairs = "Arc" }
local EXPLOSION = "ExplosionPlasma"
local ATTENTE_IMPACT = 2 -- s : un projectile arrivé au bout de sa portée attend l'Impact du serveur (explosion) au plus

-- Un projectile affiché, du tireur (prédit) ou d'un autre joueur. objet nil : arrivé au bout, il attend l'Impact.
type Vol = {
	objet: PVInstance?,
	position: Vector3,
	direction: Vector3,
	reste: number, -- studs à parcourir
	vitesse: number,
	explosion: number?,
}

local enVol: { [string]: Vol } = {}
local dossier: Folder? = nil
local connexion: RBXScriptConnection? = nil
local hasard = Random.new()

local Tirs = {}

local function conteneur(): Folder
	local actuel = dossier
	if actuel and actuel.Parent then
		return actuel
	end
	local neuf = Instance.new("Folder")
	neuf.Name = "Tirs"
	neuf.Parent = Workspace
	dossier = neuf
	return neuf
end

-- Un visuel ne gêne rien : ni collision, ni toucher, ni rayon (souris comprise), ni ombre.
local function neutraliser(objet: Instance)
	for _, partie in { objet, unpack(objet:GetDescendants()) } do
		if partie:IsA("BasePart") then
			partie.Anchored, partie.CanCollide, partie.CanTouch, partie.CanQuery = true, false, false, false
			partie.CastShadow = false
		end
	end
end

-- Le visuel de World de ce nom (ReplicatedStorage.Projectiles), cloné ; nil s'il manque.
local function modele(nom: string): (BasePart | Model)?
	local projectiles = ReplicatedStorage:FindFirstChild(NOMS.projectiles)
	local trouve = if projectiles then projectiles:FindFirstChild(nom) else nil
	if trouve and (trouve:IsA("BasePart") or trouve:IsA("Model")) then
		local copie = trouve:Clone()
		neutraliser(copie)
		return copie
	end
	return nil
end

local function neon(forme: Enum.PartType, taille: Vector3, couleur: Color3): Part
	local partie = Instance.new("Part")
	partie.Shape = forme
	partie.Material = Enum.Material.Neon
	partie.Color = couleur
	partie.Size = taille
	neutraliser(partie)
	return partie
end

local function effacer(partie: BasePart, duree: number, taille: Vector3?)
	local but: { [string]: any } = { Transparency = 1 }
	if taille then
		but.Size = taille
	end
	local tween = TweenService:Create(partie, TweenInfo.new(duree, Enum.EasingStyle.Quad), but)
	tween.Completed:Once(function()
		partie:Destroy()
	end)
	tween:Play()
end

local function exploser(position: Vector3, rayon: number)
	local trouve = modele(EXPLOSION)
	local partie: BasePart = if trouve and trouve:IsA("BasePart")
		then trouve
		else neon(Enum.PartType.Ball, Vector3.one, Color3.fromRGB(190, 90, 255))
	partie.Size = Vector3.one
	partie.Position = position
	partie.Transparency = 0.2
	partie.Parent = conteneur()
	effacer(partie, 0.3, Vector3.one * rayon * 2)
end

-- Un trait de rayon de `a` à `b` : la Part de World étirée sur Z, sinon un trait de néon.
local function trait(id: string, a: Vector3, b: Vector3, epaisseur: number, couleur: Color3)
	local longueur = (b - a).Magnitude
	if not (longueur > 1e-3 and longueur < math.huge) then
		return
	end
	local trouve = modele(VISUELS[id] or id)
	local partie: BasePart = if trouve and trouve:IsA("BasePart")
		then trouve
		else neon(Enum.PartType.Block, Vector3.new(epaisseur, epaisseur, 1), couleur)
	partie.Size = Vector3.new(partie.Size.X, partie.Size.Y, longueur)
	partie.CFrame = CFrame.lookAt((a + b) / 2, b)
	partie.Parent = conteneur()
	effacer(partie, R.dureeRayon)
end

-- Un arc électrique de `a` à `b` : quelques traits en zigzag autour de la ligne droite.
local function arc(id: string, a: Vector3, b: Vector3)
	local axe = b - a
	if not (axe.Magnitude > 1e-3 and axe.Magnitude < math.huge) then
		return
	end
	local cote = axe:Cross(Vector3.yAxis)
	cote = if cote.Magnitude > 1e-3 then cote.Unit else Vector3.xAxis
	local haut = cote:Cross(axe).Unit
	local segments = math.clamp(math.floor(axe.Magnitude / 4), 3, 12)
	local precedent = a
	for i = 1, segments do
		local point = if i == segments
			then b
			else a + axe * (i / segments) + cote * hasard:NextNumber(-0.8, 0.8) + haut * hasard:NextNumber(
				-0.8,
				0.8
			)
		trait(id, precedent, point, 0.15, Color3.fromRGB(140, 200, 255))
		precedent = point
	end
end

--- Montre le tir `cle` (auteur et numéro) de l'arme `id` : rayon instantané de `depart` à `fin`, ou projectile qui part
--- de `depart` vers `fin` (bout de sa portée) à sa vitesse, jusqu'à son Impact.
function Tirs.lancer(cle: string, id: string, arme: Reglages.Arme, depart: Vector3, fin: Vector3)
	local projectile = arme.projectile
	if not projectile then
		if arme.eclair then
			arc(id, depart, fin)
		else
			trait(id, depart, fin, 0.2, Color3.fromRGB(255, 60, 60))
		end
		return
	end
	local axe = fin - depart
	if not (axe.Magnitude > 1e-3 and axe.Magnitude < math.huge) then
		return
	end
	local objet: PVInstance = modele(VISUELS[id] or id)
		or neon(Enum.PartType.Ball, Vector3.one * projectile.rayon * 2, Color3.fromRGB(255, 170, 60))
	objet:PivotTo(CFrame.lookAt(depart, fin))
	objet.Parent = conteneur()
	local ancien = enVol[cle]
	if ancien and ancien.objet then
		ancien.objet:Destroy()
	end
	enVol[cle] = {
		objet = objet,
		position = depart,
		direction = axe.Unit,
		reste = axe.Magnitude,
		vitesse = projectile.vitesse,
		explosion = projectile.explosion,
	}
end

--- Le projectile `cle` encore en vol change de route vers `fin` (bout du trajet annoncé par le serveur, Coup), d'où il
--- est : le tir montré rejoint celui qui compte.
function Tirs.recaler(cle: string, fin: Vector3)
	local vol = enVol[cle]
	local axe = if vol then fin - vol.position else Vector3.zero
	if vol and vol.objet and axe.Magnitude > 1e-3 then
		vol.direction, vol.reste = axe.Unit, axe.Magnitude
	end
end

--- Le projectile `cle` s'arrête en `position` (décidé par le serveur) : il disparaît, et explose si son arme explose.
function Tirs.impact(cle: string, position: Vector3)
	local vol = enVol[cle]
	if not vol then
		return
	end
	enVol[cle] = nil
	if vol.objet then
		vol.objet:Destroy()
	end
	if vol.explosion then
		exploser(position, vol.explosion)
	end
end

local function avancer(dt: number)
	for cle, vol in enVol do
		local objet = vol.objet
		if not objet then
			continue
		end
		local pas = math.min(vol.vitesse * dt, vol.reste)
		vol.position += vol.direction * pas
		vol.reste -= pas
		if vol.reste > 0 then
			objet:PivotTo(CFrame.lookAt(vol.position, vol.position + vol.direction))
			continue
		end
		objet:Destroy()
		vol.objet = nil
		task.delay(ATTENTE_IMPACT, function() -- Impact jamais venu (coup refusé par le serveur) : oublié
			if enVol[cle] == vol then
				enVol[cle] = nil
			end
		end)
	end
end

function Tirs.demarrer()
	if not connexion then
		connexion = RunService.Heartbeat:Connect(avancer)
	end
end

function Tirs.arreter()
	if connexion then
		connexion:Disconnect()
		connexion = nil
	end
	for _, vol in enVol do
		if vol.objet then
			vol.objet:Destroy()
		end
	end
	table.clear(enVol)
	if dossier then
		dossier:Destroy()
		dossier = nil
	end
end

return Tirs
