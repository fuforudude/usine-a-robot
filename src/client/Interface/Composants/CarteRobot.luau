--!strict
-- Image d'un robot (ViewportFrame sur son modèle de ReplicatedStorage.Robots, vu de trois quarts avant) et carte d'un robot :
-- un Bouton (Composants/Bouton) qui porte l'image, le nom et les statistiques. Sert au choix de l'équipe et aux améliorations.
-- Sans modèle (World ne l'a pas livré), l'image est l'initiale du robot : l'écran reste utilisable.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MiseEnPageCombat = require(ReplicatedStorage.Partage.MiseEnPageCombat)
local Nombres = require(ReplicatedStorage.Partage.Nombres)
local Reglages = require(ReplicatedStorage.Partage.Reglages)
local BoutonComposant = require(script.Parent.Bouton)
local Style = require(script.Parent.Parent.Style)
local Textes = require(script.Parent.Parent.Textes)

export type Carte = {
	bouton: BoutonComposant.Bouton,
	type: string,
	pastille: TextLabel, -- « ×N » : combien de places de l'équipe portent ce robot
	apercu: GuiObject,
}

local CarteRobot = {}

local CHAMP = 30 -- degrés : champ de la caméra de l'image
local avertis: { [string]: boolean } = {}

--- Nom du robot à l'écran : celui de sa machine dans le catalogue.
function CarteRobot.nom(type: string): string
	local achat = Reglages.PAR_ID[type]
	return if achat then achat.nom else type
end

--- Statistiques d'un robot en trois lignes (vie, attaque, cadence).
function CarteRobot.texteStats(stats: Reglages.Statistiques): string
	return table.concat({
		string.format(Textes.statVie, Nombres.abreger(stats.vie, 1)),
		string.format(Textes.statAttaque, Nombres.abreger(stats.attaque, 1)),
		string.format(Textes.statCadence, Nombres.abreger(stats.cadence, 1)),
	}, "\n")
end

--- Image du robot : le modèle cadré par sa boîte englobante. Le parent donne la taille (Scale ou Offset) à l'appelant.
function CarteRobot.apercu(parent: Instance, nom: string, type: string): GuiObject
	local racine = ReplicatedStorage:FindFirstChild("Robots")
	local modele = if racine then racine:FindFirstChild(type) else nil
	if not (modele and modele:IsA("Model")) then
		if not avertis[type] then
			avertis[type] = true
			warn(`[CarteRobot] robot absent de ReplicatedStorage.Robots : {type}`)
		end
		local initiale = Style.texte(parent, nom, string.upper(string.sub(CarteRobot.nom(type), 1, 1)), {
			titre = true,
			contour = 2,
			couleur = Style.COULEURS.texteDiscret,
			tailleMin = 12,
			tailleMax = 40,
		})
		return initiale
	end
	local vue = Instance.new("ViewportFrame")
	vue.Name = nom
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

--- Carte d'un robot : image en haut, nom, puis vie, attaque et cadence. La taille est donnée par l'appelant (cellule d'une grille).
function CarteRobot.creer(parent: Instance, nom: string, type: string, couleur: Color3): Carte
	local bouton = BoutonComposant.creer(parent, nom, "", couleur, Vector2.new(60, 60))
	bouton.texte.Visible = false
	local face = bouton.face
	local cadreImage = Instance.new("Frame")
	cadreImage.Name = "Image"
	cadreImage.BackgroundColor3 = Style.COULEURS.fondSombre
	cadreImage.BackgroundTransparency = 0.45
	cadreImage.BorderSizePixel = 0
	cadreImage.Position = UDim2.fromScale(0.07, MiseEnPageCombat.CARTE.image.y)
	cadreImage.Size = UDim2.fromScale(0.86, MiseEnPageCombat.CARTE.image.h)
	cadreImage.ZIndex = 3
	local coins = Instance.new("UICorner")
	coins.CornerRadius = UDim.new(0, 8)
	coins.Parent = cadreImage
	cadreImage.Parent = face
	local image = CarteRobot.apercu(cadreImage, "Robot", type)
	image.Size = UDim2.fromScale(1, 1)
	image.ZIndex = 4

	local titre = Style.texte(face, "NomRobot", CarteRobot.nom(type), {
		gras = true,
		contour = 1.5,
		tailleMin = MiseEnPageCombat.TEXTE_MIN,
		tailleMax = 14,
	})
	-- Le nom complet, sur deux lignes au besoin (jamais coupé : MiseEnPageCombat.CARTE.nom est sa place).
	titre.Position = UDim2.fromScale((1 - MiseEnPageCombat.CARTE.texte) / 2, MiseEnPageCombat.CARTE.nom.y)
	titre.Size = UDim2.fromScale(MiseEnPageCombat.CARTE.texte, MiseEnPageCombat.CARTE.nom.h)
	titre.ZIndex = 4
	local stats = Style.texte(face, "Stats", "", {
		gras = true,
		couleur = Style.COULEURS.texteDiscret,
		tailleMin = MiseEnPageCombat.TEXTE_MIN,
		tailleMax = 13,
	})
	stats.Position = UDim2.fromScale((1 - MiseEnPageCombat.CARTE.texte) / 2, MiseEnPageCombat.CARTE.stats.y)
	stats.Size = UDim2.fromScale(MiseEnPageCombat.CARTE.texte, MiseEnPageCombat.CARTE.stats.h)
	stats.ZIndex = 4

	local fond = Instance.new("Frame")
	fond.Name = "Pastille"
	fond.AnchorPoint = Vector2.new(1, 0)
	fond.Position = UDim2.fromScale(0.97, 0.03)
	fond.Size = UDim2.fromScale(0.36, 0.17)
	fond.BackgroundColor3 = Style.COULEURS.accent
	fond.BorderSizePixel = 0
	fond.Visible = false
	fond.ZIndex = 6
	local coinsFond = Instance.new("UICorner")
	coinsFond.CornerRadius = UDim.new(0.5, 0)
	coinsFond.Parent = fond
	Style.contour(fond, 1.5)
	local nombre = Style.texte(
		fond,
		"Nombre",
		"",
		{ titre = true, contour = 1.5, tailleMin = MiseEnPageCombat.TEXTE_MIN, tailleMax = 16 }
	)
	nombre.ZIndex = 7
	fond.Parent = face
	return { bouton = bouton, type = type, pastille = nombre, apercu = image }
end

--- Écrit les statistiques sous le nom.
function CarteRobot.afficherStats(carte: Carte, stats: Reglages.Statistiques)
	local texte = carte.bouton.face:FindFirstChild("Stats")
	if texte and texte:IsA("TextLabel") then
		texte.Text = CarteRobot.texteStats(stats)
	end
end

--- Pastille « ×N » en haut à droite ; cachée à 0.
function CarteRobot.afficherNombre(carte: Carte, nombre: number)
	local fond = carte.pastille.Parent
	if fond and fond:IsA("GuiObject") then
		fond.Visible = nombre > 0
	end
	carte.pastille.Text = string.format(Textes.pastilleNombre, nombre)
end

return CarteRobot
