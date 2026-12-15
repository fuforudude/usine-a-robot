--!strict
-- Petites icônes dessinées en code (formes arrondies et contours sombres), faute d'images téléversées : pièce,
-- engrenage, immeuble, trophée et pastille à symbole. Chaque fonction rend un cadre carré transparent : l'appelant donne la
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

--- Pièce d'or : anneau foncé, face dorée avec reflet. `couleur` change la face (pièce de combat violette).
function Icones.piece(parent: Instance, nom: string, couleur: Color3?): Frame
	local cadre = conteneur(parent, nom)
	local teinte = couleur or Style.COULEURS.argent
	local fonce = if couleur then Style.assombrir(couleur, 0.4) else OR_FONCE
	local bord = forme(cadre, "Bord", fonce, 1, 0.5)
	Style.contour(bord, 2)
	local face = forme(bord, "Face", teinte, 0.74, 0.5)
	Style.degrade(face, 190)
	Style.contour(face, 1.5, fonce)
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

--- Immeuble de trois étages (une façade sombre, trois rangées de deux fenêtres claires), pour le nombre d'étages.
function Icones.immeuble(parent: Instance, nom: string, couleur: Color3): Frame
	local cadre = conteneur(parent, nom)
	local sombre = Style.COULEURS.fondSombre
	local contour = forme(cadre, "Contour", sombre, 1, 0.18)
	contour.Size = UDim2.fromScale(0.74, 1)
	local facade = forme(contour, "Facade", couleur, 1, 0.14)
	facade.Size = UDim2.fromScale(0.84, 0.88)
	Style.degrade(facade, 200)
	for rang = 0, 2 do
		for colonne = 0, 1 do
			local fenetre = forme(facade, "Fenetre", sombre, 1, 0.2)
			fenetre.AnchorPoint = Vector2.new(0, 0)
			fenetre.Size = UDim2.fromScale(0.3, 0.2)
			fenetre.Position = UDim2.fromScale(0.15 + 0.4 * colonne, 0.12 + 0.28 * rang)
		end
	end
	return cadre
end

--- Trophée : une coupe dorée à deux anses, sur un socle.
function Icones.trophee(parent: Instance, nom: string): Frame
	local cadre = conteneur(parent, nom)
	local sombre = Style.COULEURS.fondSombre
	local dore = Style.COULEURS.argent
	for _, cote in { 0.08, 0.92 } do
		local anse = forme(cadre, "Anse", sombre, 0.34, 0.5)
		anse.Position = UDim2.fromScale(cote, 0.3)
		local trou = forme(anse, "Trou", dore, 0.6, 0.5)
		trou.BackgroundColor3 = Style.COULEURS.fond
	end
	local coupe = forme(cadre, "Coupe", dore, 1, 0.3)
	coupe.Size = UDim2.fromScale(0.56, 0.58)
	coupe.Position = UDim2.fromScale(0.5, 0.34)
	Style.degrade(coupe, 190)
	Style.contour(coupe, 1.5, OR_FONCE)
	local tige = forme(cadre, "Tige", dore, 1, 0.1)
	tige.Size = UDim2.fromScale(0.16, 0.2)
	tige.Position = UDim2.fromScale(0.5, 0.7)
	Style.contour(tige, 1.2, OR_FONCE)
	local socle = forme(cadre, "Socle", dore, 1, 0.2)
	socle.Size = UDim2.fromScale(0.5, 0.16)
	socle.Position = UDim2.fromScale(0.5, 0.88)
	Style.contour(socle, 1.5, OR_FONCE)
	return cadre
end

--- Croix de fermeture : deux barres blanches à contour sombre qui se croisent.
function Icones.croix(parent: Instance, nom: string): Frame
	local cadre = conteneur(parent, nom)
	for passe = 1, 2 do
		for _, angle in { 45, -45 } do
			local barre = forme(
				cadre,
				"Barre",
				if passe == 1 then Style.COULEURS.fondSombre else Color3.new(1, 1, 1),
				1,
				0.4,
				angle
			)
			barre.Size = if passe == 1 then UDim2.fromScale(0.26, 0.92) else UDim2.fromScale(0.16, 0.84)
		end
	end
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
