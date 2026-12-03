--!strict
-- Petit panneau « Chargement » montré jusqu'au premier EtatJoueur (ou un message d'échec si le serveur ne répond pas).
-- Un engrenage tourne lentement pendant l'attente (animation continue, jamais bloquante, arrêtée avec l'écran).
local TweenService = game:GetService("TweenService")

local Cadre = require(script.Parent.Composants.Cadre)
local Icones = require(script.Parent.Composants.Icones)
local Style = require(script.Parent.Style)
local Textes = require(script.Parent.Textes)

local Chargement = {}

local ecran: ScreenGui? = nil
local etiquette: TextLabel? = nil
local engrenage: Frame? = nil
local rotation: Tween? = nil
local enEchec = false -- retenu : afficher() ne relance pas l'engrenage après un échec

local function arreterRotation()
	if rotation then
		rotation:Cancel()
		rotation = nil
	end
end

function Chargement.monter()
	if ecran then
		return
	end
	local neuf = Style.creerEcran("Chargement", 5)
	local cadre = Cadre.panneau(neuf, "Panneau", { rivets = true })
	local panneau = cadre.racine
	panneau.AnchorPoint = Vector2.new(0.5, 0.5)
	panneau.Position = UDim2.fromScale(0.5, 0.45)
	panneau.Size = UDim2.fromScale(0.5, 0.16)
	local limite = Instance.new("UISizeConstraint")
	limite.MinSize = Vector2.new(260, 64)
	limite.MaxSize = Vector2.new(480, 100)
	limite.Parent = panneau
	local marge = Instance.new("UIPadding")
	marge.PaddingLeft = UDim.new(0.07, 0)
	marge.PaddingRight = UDim.new(0.05, 0)
	marge.PaddingTop = UDim.new(0.15, 0)
	marge.PaddingBottom = UDim.new(0.15, 0)
	marge.Parent = cadre.contenu
	local ligne = Instance.new("UIListLayout")
	ligne.FillDirection = Enum.FillDirection.Horizontal
	ligne.VerticalAlignment = Enum.VerticalAlignment.Center
	ligne.SortOrder = Enum.SortOrder.LayoutOrder
	ligne.Padding = UDim.new(0.04, 0)
	ligne.Parent = cadre.contenu

	local roue = Icones.engrenage(cadre.contenu, "Engrenage", Style.COULEURS.argent)
	roue.LayoutOrder = 1
	roue.Size = UDim2.fromScale(0, 1)
	local texte = Style.texte(cadre.contenu, "Texte", Textes.chargement, { titre = true, contour = 2, tailleMax = 26 })
	texte.LayoutOrder = 2
	texte.Size = UDim2.fromScale(0.72, 1)
	etiquette, engrenage = texte, roue
	neuf.Parent = Style.interfaceJoueur()
	ecran = neuf
end

function Chargement.afficher()
	if ecran then
		ecran.Enabled = true
	end
	if engrenage and not rotation and not enEchec then
		engrenage.Rotation = 0
		local tour = TweenService:Create(
			engrenage,
			TweenInfo.new(3, Enum.EasingStyle.Linear, Enum.EasingDirection.In, -1),
			{ Rotation = 360 }
		)
		tour:Play()
		rotation = tour
	end
end

function Chargement.cacher()
	arreterRotation()
	if ecran then
		ecran.Enabled = false
	end
end

--- Remplace le texte par un message d'échec, en rouge, et montre le panneau (l'engrenage s'arrête : l'attente est finie).
function Chargement.echec(texte: string)
	if etiquette then
		etiquette.Text = texte
		etiquette.TextColor3 = Style.COULEURS.danger
	end
	enEchec = true
	Chargement.afficher()
	arreterRotation()
end

function Chargement.detruire()
	arreterRotation()
	if ecran then
		ecran:Destroy()
	end
	ecran, etiquette, engrenage, enEchec = nil, nil, nil, false
end

return Chargement
