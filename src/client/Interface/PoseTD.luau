--!strict
-- Fantôme de pose du tower defense : le robot choisi suit la souris, le dernier toucher ou le viseur de la manette, se
-- cale sur une case (jamais montrée : le joueur croit poser où il veut), vert ou rouge selon ReglesTowerDefense.refusPose
-- (la règle du serveur), avec sa portée. Le même disque de portée sert au robot dont le panneau est ouvert.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Disposition = require(ReplicatedStorage.Partage.Disposition)
local ReglesTowerDefense = require(ReplicatedStorage.Partage.ReglesTowerDefense)
local VueTowerDefense = require(ReplicatedStorage.Partage.VueTowerDefense)
local LectureTD = require(script.Parent.Parent.LectureTD)
local Style = require(script.Parent.Style)

local DEVANT = 10 -- studs : où apparaît le fantôme au toucher, devant le personnage

local PoseTD = {}

local partie: VueTowerDefense.Partie? = nil
local robot: string? = nil
local modele: Model? = nil
local hauteur = 0
local surbrillance: Highlight? = nil
local disque: BasePart? = nil
local viseur: ScreenGui? = nil
local boucle: RBXScriptConnection? = nil
local colonne, rangee = 1, 1
local point: Vector2? = nil -- dernier toucher (la souris et le viseur se lisent à chaque image)

local function inerte(part: BasePart)
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = false
end

local function centreEcran(): Vector2
	local camera = Workspace.CurrentCamera
	return if camera then camera.ViewportSize / 2 else Vector2.zero
end

--- Point (x, z) du terrain, dans son repère, sous ce point de la fenêtre.
local function sol(ecran: Vector2): (number?, number?)
	local camera = Workspace.CurrentCamera
	if not camera then
		return nil, nil
	end
	local rayon = camera:ViewportPointToRay(ecran.X, ecran.Y)
	local o, d, origine = rayon.Origin, rayon.Direction, LectureTD.origine()
	local x, z = VueTowerDefense.pointSol(o.X, o.Y, o.Z, d.X, d.Y, d.Z, origine.Y)
	if not (x and z) then
		return nil, nil
	end
	return x - origine.X, z - origine.Z
end

--- Montre la portée (studs) autour de ce point du terrain ; nil : la cache.
function PoseTD.montrerPortee(centre: Vector3?, rayon: number?, couleur: Color3?)
	if not (centre and rayon) then
		if disque then
			disque.Parent = nil
		end
		return
	end
	local d = disque
	if not d then
		local neuf = Instance.new("Part")
		neuf.Name = "PorteeTD"
		neuf.Shape = Enum.PartType.Cylinder
		neuf.Material = Enum.Material.Neon
		neuf.Transparency = 0.8
		inerte(neuf)
		disque, d = neuf, neuf
	end
	local part = d :: BasePart
	part.Color = couleur or Style.COULEURS.argent
	part.Size = Vector3.new(0.1, rayon * 2, rayon * 2)
	part.CFrame = CFrame.new(centre.X, LectureTD.origine().Y + 0.25, centre.Z) * CFrame.Angles(0, 0, math.pi / 2)
	part.Parent = Workspace
end

local function monterViseur()
	local ecran = Style.creerEcran("ViseurTD", 14)
	ecran.ScreenInsets = Enum.ScreenInsets.None -- centre de la fenêtre, comme le rayon
	local rond = Instance.new("Frame")
	rond.Name = "Viseur"
	rond.AnchorPoint = Vector2.new(0.5, 0.5)
	rond.Position = UDim2.fromScale(0.5, 0.5)
	rond.Size = UDim2.fromOffset(12, 12)
	rond.BackgroundColor3 = Style.COULEURS.texte
	rond.BorderSizePixel = 0
	local coins = Instance.new("UICorner")
	coins.CornerRadius = UDim.new(0.5, 0)
	coins.Parent = rond
	Style.contour(rond, 2)
	rond.Parent = ecran
	ecran.Parent = Style.interfaceJoueur()
	viseur = ecran
end

--- Point de la fenêtre que vise le joueur : souris, viseur de la manette ou dernier toucher.
local function visee(): Vector2?
	local entree = UserInputService.PreferredInput
	if entree == Enum.PreferredInput.Gamepad then
		return centreEcran()
	elseif entree == Enum.PreferredInput.KeyboardAndMouse then
		return UserInputService:GetMouseLocation()
	end
	return point
end

local function image()
	local p, id, m, s = partie, robot, modele, surbrillance
	if not (p and id and m and s) then
		return
	end
	local ou = visee()
	if ou then
		local x, z = sol(ou)
		if x and z then
			colonne, rangee = ReglesTowerDefense.caseProche(x, z)
		end
		point = nil -- un toucher n'est lu qu'une fois : la caméra peut ensuite tourner sans déplacer le fantôme
	end
	local centre = ReglesTowerDefense.centreCase(colonne, rangee)
	local origine = LectureTD.origine()
	local position = origine + Vector3.new(centre.x, 0, centre.z)
	m:PivotTo(CFrame.new(position + Vector3.new(0, hauteur, 0)))
	local couleur = if PoseTD.refus() then Style.COULEURS.danger else Style.COULEURS.accent
	s.FillColor, s.OutlineColor = couleur, couleur
	PoseTD.montrerPortee(position, ReglesTowerDefense.portee(id, 0), couleur)
end

--- Raison pour laquelle le serveur refuserait la pose ici (nil : possible).
function PoseTD.refus(): ReglesTowerDefense.RefusPose?
	local p = partie
	if not p then
		return "robot_invalide"
	end
	return ReglesTowerDefense.refusPose(p, robot, colonne, rangee)
end

--- La case visée, si la pose y est possible.
function PoseTD.case(): (number?, number?)
	if PoseTD.refus() then
		return nil, nil
	end
	return colonne, rangee
end

function PoseTD.robot(): string?
	return robot
end

--- Un toucher sur le terrain : le fantôme y va.
function PoseTD.toucher(ou: Vector2)
	point = ou
end

function PoseTD.arreter()
	if boucle then
		boucle:Disconnect()
		boucle = nil
	end
	if modele then
		modele:Destroy()
		modele = nil
	end
	if viseur then
		viseur.Enabled = false
	end
	robot, surbrillance, point = nil, nil, nil
	PoseTD.montrerPortee(nil)
end

function PoseTD.commencer(p: VueTowerDefense.Partie, id: string)
	PoseTD.arreter()
	partie, robot = p, id
	local copie, h = LectureTD.creerModele(id, false, Disposition.TOWER_DEFENSE.echelle)
	for _, part in copie:GetDescendants() do
		if part:IsA("BasePart") then
			part.Transparency = math.max(part.Transparency, 0.4)
		end
	end
	local s = Instance.new("Highlight")
	s.FillTransparency = 0.45
	s.DepthMode = Enum.HighlightDepthMode.Occluded
	s.Parent = copie
	copie.Parent = Workspace
	modele, hauteur, surbrillance = copie, h, s

	-- Au toucher, le fantôme part de devant le personnage ; ensuite il va où le joueur touche.
	local personnage = Players.LocalPlayer.Character
	local racine = personnage and personnage.PrimaryPart
	if racine then
		local devant = racine.Position + racine.CFrame.LookVector * DEVANT - LectureTD.origine()
		colonne, rangee = ReglesTowerDefense.caseProche(devant.X, devant.Z)
	end
	if viseur then
		viseur.Enabled = UserInputService.PreferredInput == Enum.PreferredInput.Gamepad
	end
	boucle = RunService.RenderStepped:Connect(image)
	image()
end

--- Viseur au centre de l'écran, pour choisir un robot à la manette (pendant toute la partie).
function PoseTD.montrerViseur(visible: boolean)
	if visible and not viseur then
		monterViseur()
	end
	if viseur then
		viseur.Enabled = visible and UserInputService.PreferredInput == Enum.PreferredInput.Gamepad
	end
end

return PoseTD
