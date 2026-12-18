--!strict
-- Image d'un robot pour les écrans des combats tour par tour : son modèle (ReplicatedStorage.Robots) dans un
-- ViewportFrame, vu de trois quarts avant ; sans modèle (World ne l'a pas livré), son initiale sur la couleur de son
-- rôle. Plus le nom affiché d'un robot et la couleur de chaque rôle, communs à ces écrans.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Reglages = require(ReplicatedStorage.Partage.Reglages)
local Style = require(script.Parent.Parent.Style)
local Textes = require(script.Parent.Parent.Textes)

local ApercuRobot = {}

local CHAMP = 30 -- degrés : champ de la caméra de l'image

-- Couleur de chaque rôle (pastilles, fonds) : bleu tank, rouge attaquant, vert soigneur, jaune soutien.
ApercuRobot.COULEURS_ROLE = {
	tank = Color3.fromRGB(90, 140, 230),
	attaquant = Color3.fromRGB(235, 90, 80),
	soigneur = Color3.fromRGB(80, 200, 110),
	soutien = Color3.fromRGB(235, 180, 50),
} :: { [string]: Color3 }

--- Nom du robot à l'écran : celui de son usine dans le catalogue.
function ApercuRobot.nom(robot: string): string
	local achat = Reglages.PAR_ID[robot]
	return if achat then achat.nom else robot
end

--- Rôle d'un robot de combat (nil s'il n'en est pas un).
function ApercuRobot.role(robot: string): Reglages.Role?
	local definition = Reglages.COMBAT.robots[robot]
	return if definition then definition.role else nil
end

--- Pastille arrondie du rôle (« Tank »...), à placer et dimensionner par l'appelant.
function ApercuRobot.pastilleRole(parent: Instance, robot: string): Frame
	local role = ApercuRobot.role(robot) or "tank"
	local fond = Instance.new("Frame")
	fond.Name = "Role"
	fond.BackgroundColor3 = ApercuRobot.COULEURS_ROLE[role]
	fond.BorderSizePixel = 0
	local coins = Instance.new("UICorner")
	coins.CornerRadius = UDim.new(0.5, 0)
	coins.Parent = fond
	Style.contour(fond, 1.5)
	Style.texte(fond, "Texte", Textes.roles[role] or role, { titre = true, contour = 1, tailleMin = 9, tailleMax = 14 })
	fond.Parent = parent
	return fond
end

--- Image du robot, qui remplit son parent.
function ApercuRobot.creer(parent: Instance, nom: string, robot: string): GuiObject
	local racine = ReplicatedStorage:FindFirstChild("Robots")
	local modele = if racine then racine:FindFirstChild(robot) else nil
	if not (modele and modele:IsA("Model")) then
		local fond = Instance.new("Frame")
		fond.Name = nom
		fond.Size = UDim2.fromScale(1, 1)
		fond.BackgroundColor3 = Style.assombrir(ApercuRobot.COULEURS_ROLE[ApercuRobot.role(robot) or "tank"], 0.35)
		fond.BorderSizePixel = 0
		local coins = Instance.new("UICorner")
		coins.CornerRadius = UDim.new(0, 8)
		coins.Parent = fond
		Style.texte(fond, "Initiale", string.upper(string.sub(ApercuRobot.nom(robot), 1, 1)), {
			titre = true,
			contour = 2,
			tailleMin = 12,
			tailleMax = 40,
		})
		fond.Parent = parent
		return fond
	end
	local vue = Instance.new("ViewportFrame")
	vue.Name = nom
	vue.Size = UDim2.fromScale(1, 1)
	vue.BackgroundTransparency = 1
	vue.Ambient = Color3.fromRGB(150, 150, 165)
	vue.LightColor = Color3.new(1, 1, 1)
	vue.LightDirection = Vector3.new(-0.5, -1, 0.7)
	local copie = modele:Clone()
	local marques = copie:FindFirstChild("Marques")
	if marques then
		marques:Destroy()
	end
	copie.Parent = vue
	local boite, taille = copie:GetBoundingBox()
	local rayon = math.max(taille.X, taille.Y, taille.Z) / 2
	local distance = rayon / math.tan(math.rad(CHAMP / 2)) * 1.3
	local camera = Instance.new("Camera")
	camera.FieldOfView = CHAMP
	camera.CFrame = CFrame.lookAt(boite.Position + Vector3.new(0.55, 0.35, -1).Unit * distance, boite.Position)
	camera.Parent = vue
	vue.CurrentCamera = camera
	vue.Parent = parent
	return vue
end

return ApercuRobot
