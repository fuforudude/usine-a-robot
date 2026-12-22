--!strict
-- Cadre commun à tous les écrans : métal peint bleu nuit à coins arrondis, contour sombre, dégradé, épaisseur (bande
-- plus foncée en bas, qui fait office d'ombre portée), reflet en haut, rivets aux coins et, au choix, un bandeau de
-- titre coloré. L'appelant place et dimensionne `racine` ; tout ce qu'il y met (UIPadding, UIListLayout, textes,
-- boutons) va dans `contenu`.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MiseEnPageCombat = require(ReplicatedStorage.Partage.MiseEnPageCombat)
local Style = require(script.Parent.Parent.Style)

export type OptionsCadre = {
	couleur: Color3?, -- fond de la face (défaut : Style.COULEURS.fond)
	rayon: number?, -- px
	rivets: boolean?,
	titre: string?, -- bandeau de titre en haut
	couleurBandeau: Color3?,
}
export type Cadre = {
	racine: Frame,
	contenu: Frame, -- zone libre : sous le bandeau s'il y en a un
	titre: TextLabel?,
}

local EPAISSEUR = 5 -- px : bande d'ombre sous la face
local HAUTEUR_BANDEAU = 0.17 -- part de la hauteur de la face

local Cadre = {}

local function rivet(parent: Instance, x: number, y: number, couleur: Color3)
	local point = Instance.new("Frame")
	point.Name = "Rivet"
	point.AnchorPoint = Vector2.new(0.5, 0.5)
	point.Position = UDim2.new(x, if x == 0 then 11 else -11, y, if y == 0 then 11 else -11)
	point.Size = UDim2.fromOffset(9, 9)
	point.BackgroundColor3 = couleur
	point.BorderSizePixel = 0
	point.ZIndex = 3 -- au-dessus du bandeau et du contenu
	local coins = Instance.new("UICorner")
	coins.CornerRadius = UDim.new(0.5, 0)
	coins.Parent = point
	Style.contour(point, 1.5)
	point.Parent = parent
end

function Cadre.panneau(parent: Instance, nom: string, options: OptionsCadre?): Cadre
	local reglages: OptionsCadre = options or {}
	local couleur = reglages.couleur or Style.COULEURS.fond
	local rayon = UDim.new(0, reglages.rayon or 16)

	-- La racine est la couche sombre (l'épaisseur), la face se pose dessus en laissant dépasser EPAISSEUR px en bas.
	local racine = Instance.new("Frame")
	racine.Name = nom
	racine.BackgroundColor3 = Style.assombrir(couleur, 0.55)
	racine.BorderSizePixel = 0
	local coinsRacine = Instance.new("UICorner")
	coinsRacine.CornerRadius = rayon
	coinsRacine.Parent = racine
	Style.contour(racine, 3)

	local face = Instance.new("Frame")
	face.Name = "Face"
	face.BackgroundColor3 = couleur
	face.BorderSizePixel = 0
	face.Size = UDim2.new(1, 0, 1, -EPAISSEUR)
	local coinsFace = Instance.new("UICorner")
	coinsFace.CornerRadius = rayon
	coinsFace.Parent = face
	Style.degrade(face)
	face.Parent = racine

	local reflet = Instance.new("Frame")
	reflet.Name = "Reflet"
	reflet.AnchorPoint = Vector2.new(0.5, 0)
	reflet.Position = UDim2.new(0.5, 0, 0, 5)
	reflet.Size = UDim2.new(0.86, 0, 0, 3)
	reflet.BackgroundColor3 = Color3.new(1, 1, 1)
	reflet.BackgroundTransparency = 0.8
	reflet.BorderSizePixel = 0
	local coinsReflet = Instance.new("UICorner")
	coinsReflet.CornerRadius = UDim.new(0.5, 0)
	coinsReflet.Parent = reflet
	reflet.Parent = face

	local haut = 0
	local titre: TextLabel? = nil
	if reglages.titre then
		haut = HAUTEUR_BANDEAU
		local couleurBandeau = reglages.couleurBandeau or Style.COULEURS.argent
		local bandeau = Instance.new("Frame")
		bandeau.Name = "Bandeau"
		bandeau.BackgroundColor3 = couleurBandeau
		bandeau.BorderSizePixel = 0
		bandeau.Size = UDim2.fromScale(1, HAUTEUR_BANDEAU)
		bandeau.ZIndex = 2
		-- ClipsDescendants ignore UICorner : le bandeau a les mêmes coins que la face, et une bande droite sur sa
		-- moitié basse redresse ses coins du bas.
		local coinsBandeau = Instance.new("UICorner")
		coinsBandeau.CornerRadius = rayon
		coinsBandeau.Parent = bandeau
		local bande = Instance.new("Frame")
		bande.Name = "Bande"
		bande.AnchorPoint = Vector2.new(0, 1)
		bande.Position = UDim2.fromScale(0, 1)
		bande.Size = UDim2.fromScale(1, 0.5)
		bande.BackgroundColor3 = couleurBandeau
		bande.BorderSizePixel = 0
		bande.Parent = bandeau
		local filet = Instance.new("Frame") -- trait sombre sous le bandeau
		filet.Name = "Filet"
		filet.AnchorPoint = Vector2.new(0, 1)
		filet.Position = UDim2.fromScale(0, 1)
		filet.Size = UDim2.new(1, 0, 0, 3)
		filet.BackgroundColor3 = Style.assombrir(couleurBandeau, 0.6)
		filet.BorderSizePixel = 0
		filet.ZIndex = 2
		filet.Parent = bandeau
		titre =
			Style.texte(bandeau, "Titre", reglages.titre, { titre = true, contour = 2, tailleMin = 14, tailleMax = 34 })
		if titre then
			titre.Size = UDim2.fromScale(0.8, 0.84)
			titre.AnchorPoint = Vector2.new(0.5, 0.5)
			titre.Position = UDim2.fromScale(0.5, 0.47)
		end
		bandeau.Parent = face
	end

	if reglages.rivets then
		local metal = Style.eclaircir(couleur, 0.45)
		rivet(face, 0, 0, metal)
		rivet(face, 1, 0, metal)
		rivet(face, 0, 1, metal)
		rivet(face, 1, 1, metal)
	end

	local contenu = Instance.new("Frame")
	contenu.Name = "Contenu"
	contenu.BackgroundTransparency = 1
	contenu.BorderSizePixel = 0
	contenu.Position = UDim2.fromScale(0, haut)
	contenu.Size = UDim2.fromScale(1, 1 - haut)
	contenu.ZIndex = 2
	contenu.Parent = face

	racine.Parent = parent
	return { racine = racine, contenu = contenu, titre = titre }
end

--- Zone qui défile verticalement, fond sombre translucide.
function Cadre.defilant(parent: Instance, nom: string): ScrollingFrame
	local zone = Instance.new("ScrollingFrame")
	zone.Name = nom
	zone.BackgroundColor3 = Style.COULEURS.fondSombre
	zone.BackgroundTransparency = 0.45
	zone.BorderSizePixel = 0
	zone.CanvasSize = UDim2.new()
	zone.AutomaticCanvasSize = Enum.AutomaticSize.Y
	zone.ScrollingDirection = Enum.ScrollingDirection.Y
	zone.ScrollBarThickness = MiseEnPageCombat.BARRE
	zone.ScrollBarImageColor3 = Style.COULEURS.texteDiscret
	local coins = Instance.new("UICorner")
	coins.CornerRadius = UDim.new(0, 8)
	coins.Parent = zone
	local marges = Instance.new("UIPadding")
	marges.PaddingTop = UDim.new(0, 4)
	marges.PaddingBottom = UDim.new(0, 4)
	marges.PaddingLeft = UDim.new(0, 4)
	marges.PaddingRight = UDim.new(0, MiseEnPageCombat.BARRE + 2)
	marges.Parent = zone
	zone.Parent = parent
	return zone
end

return Cadre
