--!strict
-- Petites icônes dessinées en code (formes arrondies et contours sombres), faute d'images téléversées : pièce,
-- engrenage, étoile et pastille à symbole. Chaque fonction rend un cadre carré transparent : l'appelant donne la
-- HAUTEUR avec Icones.dimensionner (largeur pleine, la hauteur borne : voir MiseEnPage.tailleIcone).
-- Quand des icônes sur mesure existeront (rbxassetid), il suffira de remplacer le corps de ces fonctions.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MiseEnPage = require(ReplicatedStorage.Partage.MiseEnPage)
local Style = require(script.Parent.Parent.Style)

local Icones = {}

local OR_FONCE = Color3.fromRGB(214, 140, 20)

local function conteneur(parent: Instance, nom: string): Frame
	local cadre = Instance.new("Frame")
	cadre.Name = nom
	cadre.BackgroundTransparency = 1
	cadre.BorderSizePixel = 0
	cadre.Size = UDim2.fromScale(1, 1)
	local ratio = Instance.new("UIAspectRatioConstraint") -- FitWithinMaxSize : carré dans la taille donnée
	ratio.AspectRatio = 1
	ratio.Parent = cadre
	cadre.Parent = parent
	return cadre
end

-- Forme centrée dans son parent, `part` = fraction du côté du parent.
local function forme(
	parent: Instance,
	nom: string,
	couleur: Color3,
	part: number,
	rayon: number,
	rotation: number?
): Frame
	local cadre = Instance.new("Frame")
	cadre.Name = nom
	cadre.AnchorPoint = Vector2.new(0.5, 0.5)
	cadre.Position = UDim2.fromScale(0.5, 0.5)
	cadre.Size = UDim2.fromScale(part, part)
	cadre.BackgroundColor3 = couleur
	cadre.BorderSizePixel = 0
	cadre.Rotation = rotation or 0
	local coins = Instance.new("UICorner")
	coins.CornerRadius = UDim.new(rayon, 0)
	coins.Parent = cadre
	cadre.Parent = parent
	return cadre
end

--- Donne à l'icône `hauteur` fois la hauteur de son parent, en carré. Jamais une largeur Scale nulle : avec
--- FitWithinMaxSize, le cadre rétrécit pour tenir dans sa taille, et une largeur nulle le laisse à 0 x 0.
function Icones.dimensionner(icone: Frame, hauteur: number, largeur: number?)
	local taille = MiseEnPage.tailleIcone(hauteur, largeur)
	icone.Size = UDim2.fromScale(taille.x, taille.y)
end

--- Pièce d'or : anneau foncé, face dorée avec reflet.
function Icones.piece(parent: Instance, nom: string): Frame
	local cadre = conteneur(parent, nom)
	local bord = forme(cadre, "Bord", OR_FONCE, 1, 0.5)
	Style.contour(bord, 2)
	local face = forme(bord, "Face", Style.COULEURS.argent, 0.74, 0.5)
	Style.degrade(face, 190)
	Style.contour(face, 1.5, OR_FONCE)
	local reflet = forme(face, "Reflet", Color3.new(1, 1, 1), 0.28, 0.5)
	reflet.AnchorPoint = Vector2.new(0, 0)
	reflet.Position = UDim2.fromScale(0.18, 0.14)
	reflet.BackgroundTransparency = 0.45
	return cadre
end

--- Engrenage : huit dents (quatre barres croisées) autour d'un disque percé.
function Icones.engrenage(parent: Instance, nom: string, couleur: Color3): Frame
	local cadre = conteneur(parent, nom)
	local sombre = Style.COULEURS.fondSombre
	-- Première passe : le contour (un peu plus gros, sombre) ; seconde passe : la couleur.
	for passe = 1, 2 do
		local teinte = if passe == 1 then sombre else couleur
		for rang = 0, 3 do
			local barre = forme(cadre, "Dent", teinte, 1, 0.2, rang * 45)
			barre.Size = if passe == 1 then UDim2.fromScale(0.33, 1) else UDim2.fromScale(0.26, 0.9)
		end
		forme(cadre, "Disque", teinte, if passe == 1 then 0.8 else 0.7, 0.5)
	end
	forme(cadre, "Trou", sombre, 0.26, 0.5)
	return cadre
end

--- Étoile à huit branches (deux carrés arrondis superposés), pour la renaissance.
function Icones.etoile(parent: Instance, nom: string, couleur: Color3): Frame
	local cadre = conteneur(parent, nom)
	local sombre = Style.COULEURS.fondSombre
	forme(cadre, "ContourA", sombre, 0.86, 0.22, 0)
	forme(cadre, "ContourB", sombre, 0.86, 0.22, 45)
	local a = forme(cadre, "A", couleur, 0.72, 0.2, 0)
	local b = forme(cadre, "B", couleur, 0.72, 0.2, 45)
	Style.degrade(a, 215)
	Style.degrade(b, 215)
	return cadre
end

--- Pastille ronde colorée avec un symbole d'un ou deux caractères (« i », « ! », « + »).
function Icones.pastille(parent: Instance, nom: string, couleur: Color3, symbole: string): Frame
	local cadre = conteneur(parent, nom)
	local disque = forme(cadre, "Disque", couleur, 1, 0.5)
	Style.degrade(disque, 195)
	Style.contour(disque, 2, Style.assombrir(couleur, 0.65))
	local texte =
		Style.texte(disque, "Symbole", symbole, { titre = true, contour = 1.5, tailleMin = 8, tailleMax = 40 })
	texte.Size = UDim2.fromScale(1, 1)
	return cadre
end

return Icones
