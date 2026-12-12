--!strict
-- Bouton commun : bouton « peint » en relief (contour sombre, face dégradée avec reflet, épaisseur en bas), au moins
-- 44 x 44 px, sélectionnable à la manette. Quatre états, tous animés en moins de 0,3 s :
--   normal ; survolé (souris ou sélection manette, jamais au toucher) : plus clair, échelle x 1,05 ; appuyé : plus foncé, la face
--   s'enfonce, échelle x 0,96 ; désactivé : gris, plus d'événement, plus de sélection.
-- Un clic joue Style.SON_CLIC par SoundService. La taille (Scale) et la place sont à donner par l'appelant sur `racine` ;
-- le contenu supplémentaire (progression, icône) se pose dans `face`.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local MiseEnPage = require(ReplicatedStorage.Partage.MiseEnPage)
local Style = require(script.Parent.Parent.Style)

export type Bouton = {
	racine: TextButton,
	face: Frame, -- le dessus du bouton : il s'enfonce à l'appui
	texte: TextLabel, -- le libellé, dans la face
	couleur: Color3, -- couleur du bouton actif
	actif: boolean,
	survol: boolean,
	appui: boolean,
	echelle: UIScale,
	trait: UIStroke,
}

local HAUTEUR_FACE = 0.86 -- le reste, en bas, est l'épaisseur
local INFO = TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

local Bouton = {}

--- Pose l'apparence qui correspond à l'état courant.
local function appliquer(bouton: Bouton)
	local teinte = if bouton.actif then bouton.couleur else Style.COULEURS.inactif
	local enfonce = bouton.actif and bouton.appui
	if bouton.actif and bouton.appui then
		teinte = Style.assombrir(teinte, 0.12)
	elseif bouton.actif and bouton.survol then
		teinte = Style.eclaircir(teinte, 0.2)
	end
	local echelle = if enfonce
		then 0.96
		elseif bouton.actif and bouton.survol then MiseEnPage.ECHELLE_BOUTON.survol
		else 1
	TweenService:Create(bouton.racine, INFO, { BackgroundColor3 = Style.assombrir(teinte, 0.45) }):Play()
	TweenService:Create(bouton.trait, INFO, { Color = Style.assombrir(teinte, 0.75) }):Play()
	TweenService:Create(bouton.echelle, INFO, { Scale = echelle }):Play()
	TweenService:Create(bouton.face, INFO, {
		BackgroundColor3 = teinte,
		Position = UDim2.fromScale(0, if enfonce then 1 - HAUTEUR_FACE - 0.06 else 0),
	}):Play()
	TweenService:Create(bouton.texte, INFO, {
		TextColor3 = if bouton.actif then Style.COULEURS.texte else Style.COULEURS.texteDiscret,
	}):Play()
end

--- Crée le bouton (parent à donner). Taille minimale en pixels : 88 x 44 par défaut.
function Bouton.creer(parent: Instance, nom: string, texte: string, couleur: Color3, tailleMin: Vector2?): Bouton
	local racine = Instance.new("TextButton")
	racine.Name = nom
	racine.AutoButtonColor = false -- les états sont gérés ici
	racine.BackgroundColor3 = Style.assombrir(couleur, 0.45)
	racine.BorderSizePixel = 0
	racine.Selectable = true
	racine.Text = ""
	local coins = Instance.new("UICorner")
	coins.CornerRadius = UDim.new(0, 12)
	coins.Parent = racine
	local trait = Style.contour(racine, MiseEnPage.CONTOUR_BOUTON, Style.assombrir(couleur, 0.75))
	local minimum = Instance.new("UISizeConstraint")
	minimum.MinSize = tailleMin or Vector2.new(88, 44)
	minimum.Parent = racine
	local echelle = Instance.new("UIScale")
	echelle.Parent = racine

	local face = Instance.new("Frame")
	face.Name = "Face"
	face.BackgroundColor3 = couleur
	face.BorderSizePixel = 0
	face.Size = UDim2.fromScale(1, HAUTEUR_FACE)
	local coinsFace = Instance.new("UICorner")
	coinsFace.CornerRadius = UDim.new(0, 12)
	coinsFace.Parent = face
	Style.degrade(face, 200)
	local reflet = Instance.new("Frame")
	reflet.Name = "Reflet"
	reflet.AnchorPoint = Vector2.new(0.5, 0)
	reflet.Position = UDim2.fromScale(0.5, 0.07)
	reflet.Size = UDim2.fromScale(0.84, 0.13)
	reflet.BackgroundColor3 = Color3.new(1, 1, 1)
	reflet.BackgroundTransparency = 0.7
	reflet.BorderSizePixel = 0
	local coinsReflet = Instance.new("UICorner")
	coinsReflet.CornerRadius = UDim.new(0.5, 0)
	coinsReflet.Parent = reflet
	reflet.Parent = face
	local etiquette = Style.texte(face, "Texte", texte, { titre = true, contour = 2, tailleMin = 12, tailleMax = 24 })
	etiquette.AnchorPoint = Vector2.new(0.5, 0.5)
	etiquette.Position = UDim2.fromScale(0.5, 0.52)
	etiquette.Size = UDim2.fromScale(0.88, 0.68)
	etiquette.ZIndex = 2
	face.Parent = racine

	-- Cadre blanc arrondi quand la manette sélectionne le bouton.
	local selection = Instance.new("Frame")
	selection.Name = "Selection"
	selection.BackgroundTransparency = 1
	selection.Size = UDim2.fromScale(1, 1)
	local coinsSelection = Instance.new("UICorner")
	coinsSelection.CornerRadius = UDim.new(0, 14)
	coinsSelection.Parent = selection
	Style.contour(selection, 3, Color3.new(1, 1, 1))
	racine.SelectionImageObject = selection

	local bouton: Bouton = {
		racine = racine,
		face = face,
		texte = etiquette,
		couleur = couleur,
		actif = true,
		survol = false,
		appui = false,
		echelle = echelle,
		trait = trait,
	}
	racine.MouseEnter:Connect(function()
		-- Au toucher, MouseLeave n'arrive souvent pas : le bouton resterait agrandi.
		if UserInputService:GetLastInputType() == Enum.UserInputType.Touch then
			return
		end
		bouton.survol = true
		appliquer(bouton)
	end)
	racine.MouseLeave:Connect(function()
		bouton.survol, bouton.appui = false, false
		appliquer(bouton)
	end)
	racine.SelectionGained:Connect(function()
		bouton.survol = true
		appliquer(bouton)
	end)
	racine.SelectionLost:Connect(function()
		bouton.survol = false
		appliquer(bouton)
	end)
	racine.MouseButton1Down:Connect(function()
		bouton.appui = true
		appliquer(bouton)
	end)
	racine.MouseButton1Up:Connect(function()
		bouton.appui = false
		appliquer(bouton)
	end)
	if Style.SON_CLIC ~= "" then
		local son = Instance.new("Sound")
		son.Name = "Clic"
		son.SoundId = Style.SON_CLIC
		son.Volume = 0.5
		son.Parent = racine
		racine.Activated:Connect(function()
			SoundService:PlayLocalSound(son)
		end)
	end
	racine.Parent = parent
	return bouton
end

--- Change la couleur du bouton actif (par exemple vert quand l'action devient possible).
function Bouton.colorer(bouton: Bouton, couleur: Color3)
	bouton.couleur = couleur
	appliquer(bouton)
end

--- Active ou désactive : désactivé, le bouton est gris, ne réagit plus et sort de la sélection à la manette.
function Bouton.activer(bouton: Bouton, actif: boolean)
	bouton.actif = actif
	bouton.survol, bouton.appui = false, false
	bouton.racine.Interactable = actif
	appliquer(bouton)
end

--- Petit « pop » pour attirer l'œil (l'action vient de devenir possible).
function Bouton.pulser(bouton: Bouton)
	Style.pop(bouton.echelle, MiseEnPage.ECHELLE_BOUTON.pop - 1)
end

return Bouton
