--!strict
-- Carte d'un robot à toucher pour le mettre dans une équipe (combats tour par tour et tower defense) : image, nom, rôle,
-- niveau et, en haut à droite, sa place dans l'équipe.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MiseEnPageCombat = require(ReplicatedStorage.Partage.MiseEnPageCombat)
local ApercuRobot = require(script.Parent.ApercuRobot)
local BoutonComposant = require(script.Parent.Bouton)
local Style = require(script.Parent.Parent.Style)

export type Carte = { bouton: BoutonComposant.Bouton, rang: TextLabel, niveau: TextLabel }

local CarteRobot = {}

CarteRobot.COULEUR = Style.COULEURS.fondClair

function CarteRobot.creer(parent: Instance, robot: string, ordre: number): Carte
	local bouton = BoutonComposant.creer(parent, robot, "", CarteRobot.COULEUR, Vector2.new(64, 64))
	bouton.texte.Visible = false
	bouton.racine.LayoutOrder = ordre
	local image = Instance.new("Frame")
	image.Name = "Image"
	image.BackgroundColor3 = Style.COULEURS.fondSombre
	image.BackgroundTransparency = 0.5
	image.Position = UDim2.fromScale(0.07, 0.06)
	image.Size = UDim2.fromScale(0.86, 0.52)
	image.ZIndex = 3
	local coins = Instance.new("UICorner")
	coins.CornerRadius = UDim.new(0, 8)
	coins.Parent = image
	image.Parent = bouton.face
	ApercuRobot.creer(image, "Robot", robot).ZIndex = 4
	local nom = Style.texte(bouton.face, "Nom", ApercuRobot.nom(robot), {
		gras = true,
		contour = 1.5,
		tailleMin = MiseEnPageCombat.TEXTE_MIN,
		tailleMax = 13,
	})
	nom.Position = UDim2.fromScale(0.04, 0.6)
	nom.Size = UDim2.fromScale(0.92, 0.2)
	nom.ZIndex = 4
	local role = ApercuRobot.pastilleRole(bouton.face, robot)
	role.Position = UDim2.fromScale(0.04, 0.8)
	role.Size = UDim2.fromScale(0.5, 0.15)
	role.ZIndex = 5
	for _, enfant in role:GetDescendants() do
		if enfant:IsA("GuiObject") then
			enfant.ZIndex = 6
		end
	end
	local niveau = Style.texte(bouton.face, "Niveau", "", {
		titre = true,
		contour = 1.5,
		couleur = Style.COULEURS.argent,
		tailleMin = MiseEnPageCombat.TEXTE_MIN,
		tailleMax = 13,
		alignement = Enum.TextXAlignment.Right,
	})
	niveau.Position = UDim2.fromScale(0.5, 0.8)
	niveau.Size = UDim2.fromScale(0.46, 0.15)
	niveau.ZIndex = 5
	-- Place dans l'équipe (1, 2, 3), en haut à droite.
	local pastille = Instance.new("Frame")
	pastille.Name = "Place"
	pastille.AnchorPoint = Vector2.new(1, 0)
	pastille.Position = UDim2.fromScale(0.97, 0.03)
	pastille.Size = UDim2.fromScale(0.26, 0.2)
	pastille.BackgroundColor3 = Style.COULEURS.argent
	pastille.BorderSizePixel = 0
	pastille.Visible = false
	pastille.ZIndex = 6
	local rond = Instance.new("UICorner")
	rond.CornerRadius = UDim.new(0.5, 0)
	rond.Parent = pastille
	Style.contour(pastille, 1.5)
	local rang = Style.texte(pastille, "Rang", "", { titre = true, contour = 1.5, tailleMin = 10, tailleMax = 16 })
	rang.ZIndex = 7
	pastille.Parent = bouton.face
	return { bouton = bouton, rang = rang, niveau = niveau }
end

return CarteRobot
