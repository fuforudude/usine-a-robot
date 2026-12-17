--!strict
-- Caméra fixe dans la cabine (spec 2026-12-17-ressenti-ascenseur) : tant qu'une cabine est en trajet (attribut EnTrajet posé
-- par le serveur) et que le personnage est dedans, la caméra est Scriptable, posée dans un coin haut de la cabine
-- (ReglesCabine.camera, repère du Plancher) et recalée à chaque image : elle suit la cabine, voit le joueur et la vitre, et ne
-- traverse jamais la cage. À l'arrivée (ou si le personnage sort ou meurt), caméra normale : Custom, sujet = Humanoid.
-- Le calcul chaque image ne tourne que pendant un trajet (BindToRenderStep lié à la demande).
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Disposition = require(ReplicatedStorage.Partage.Disposition)
local ReglesCabine = require(ReplicatedStorage.Partage.ReglesCabine)

local NOMS, ATTRIBUTS, TAGS = Disposition.NOMS, Disposition.ATTRIBUTS, Disposition.TAGS
local ATTRIBUT_TRAJET = "EnTrajet" -- sur la Cabine, posé par le serveur
local ETAPE = "CameraCabine"
local CHAMP = 80 -- degrés : plus large que la normale, la cabine est étroite
local PRIORITE = Enum.RenderPriority.Camera.Value + 1 -- après la caméra du jeu

type Suivie = { cabine: Model, plancher: BasePart, connexion: RBXScriptConnection }

local CameraCabine = {}

local suivies: { [Instance]: Suivie } = {} -- par bâtiment
local connexions: { RBXScriptConnection } = {}
local lie = false
local prise: { cabine: Model, champ: number }? = nil -- la cabine dont la caméra est prise, et le champ d'avant

local function dedans(plancher: BasePart): boolean
	local personnage = Players.LocalPlayer.Character
	local racine = if personnage then personnage:FindFirstChild("HumanoidRootPart") else nil
	if not (racine and racine:IsA("BasePart")) then
		return false
	end
	local p = plancher.CFrame:PointToObjectSpace(racine.Position)
	return ReglesCabine.dedans({ x = p.X, y = p.Y, z = p.Z })
end

--- Caméra normale : Custom sur l'Humanoid (si le personnage est mort, Roblox donne le sujet au prochain).
local function rendre()
	local avant = prise
	prise = nil
	local camera = Workspace.CurrentCamera
	if not (avant and camera) then
		return
	end
	local personnage = Players.LocalPlayer.Character
	local humanoide = if personnage then personnage:FindFirstChildOfClass("Humanoid") else nil
	camera.CameraType = Enum.CameraType.Custom
	if humanoide then
		camera.CameraSubject = humanoide
	end
	camera.FieldOfView = avant.champ
end

local function enTrajet(s: Suivie): boolean
	return s.cabine:GetAttribute(ATTRIBUT_TRAJET) == true and s.cabine:IsDescendantOf(Workspace)
end

--- À chaque image d'un trajet : prend la caméra de la cabine où le joueur se trouve, la recale, la rend dès qu'il en sort.
local function etape()
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	local courante = prise
	if courante then
		local s: Suivie? = nil
		for _, suivie in suivies do
			if suivie.cabine == courante.cabine then
				s = suivie
			end
		end
		if not (s and enTrajet(s) and dedans(s.plancher)) then
			rendre()
			return
		end
	else
		for _, suivie in suivies do
			if enTrajet(suivie) and dedans(suivie.plancher) then
				prise = { cabine = suivie.cabine, champ = camera.FieldOfView }
				camera.CameraType = Enum.CameraType.Scriptable
				camera.FieldOfView = CHAMP
				break
			end
		end
	end
	local active = prise
	if not active then
		return
	end
	local plancher = active.cabine.PrimaryPart
	if not plancher then
		return
	end
	local position, cible = ReglesCabine.camera()
	local repere = plancher.CFrame
	camera.CFrame = CFrame.lookAt(
		repere:PointToWorldSpace(Vector3.new(position.x, position.y, position.z)),
		repere:PointToWorldSpace(Vector3.new(cible.x, cible.y, cible.z))
	)
end

--- Lie l'étape chaque image tant qu'une cabine roule, la délie (et rend la caméra) sinon.
local function evaluer()
	local roule = false
	for _, suivie in suivies do
		if enTrajet(suivie) then
			roule = true
			break
		end
	end
	if roule and not lie then
		lie = true
		RunService:BindToRenderStep(ETAPE, PRIORITE, etape)
	elseif not roule and lie then
		lie = false
		RunService:UnbindFromRenderStep(ETAPE)
		rendre()
	end
end

local function oublier(batiment: Instance)
	local suivie = suivies[batiment]
	if suivie then
		suivie.connexion:Disconnect()
		suivies[batiment] = nil
		evaluer()
	end
end

local function suivre(batiment: Instance)
	if batiment:GetAttribute(ATTRIBUTS.achatId) ~= Disposition.ASCENSEUR.id or suivies[batiment] then
		return
	end
	local cabine = batiment:FindFirstChild(NOMS.cabine)
	local plancher = if cabine and cabine:IsA("Model") then cabine.PrimaryPart else nil
	if not (cabine and plancher) then
		return
	end
	suivies[batiment] = {
		cabine = cabine :: Model,
		plancher = plancher,
		connexion = cabine:GetAttributeChangedSignal(ATTRIBUT_TRAJET):Connect(evaluer),
	}
	evaluer()
end

function CameraCabine.demarrer()
	table.insert(connexions, CollectionService:GetInstanceAddedSignal(TAGS.batiment):Connect(suivre))
	table.insert(connexions, CollectionService:GetInstanceRemovedSignal(TAGS.batiment):Connect(oublier))
	for _, batiment in CollectionService:GetTagged(TAGS.batiment) do
		suivre(batiment)
	end
end

function CameraCabine.arreter()
	for _, connexion in connexions do
		connexion:Disconnect()
	end
	table.clear(connexions)
	for batiment in suivies do
		oublier(batiment)
	end
	if lie then
		lie = false
		RunService:UnbindFromRenderStep(ETAPE)
	end
	rendre()
end

return CameraCabine
