--!strict
-- Petit panneau « Chargement » montré jusqu'au premier EtatJoueur (ou un message d'échec si le serveur ne répond pas).
local Style = require(script.Parent.Style)
local Textes = require(script.Parent.Textes)

local Chargement = {}

local ecran: ScreenGui? = nil
local etiquette: TextLabel? = nil

function Chargement.monter()
	if ecran then
		return
	end
	local neuf = Style.creerEcran("Chargement", 5)
	local panneau = Style.panneau(neuf, "Panneau")
	panneau.AnchorPoint = Vector2.new(0.5, 0.5)
	panneau.Position = UDim2.fromScale(0.5, 0.45)
	panneau.Size = UDim2.fromScale(0.5, 0.14)
	local limite = Instance.new("UISizeConstraint")
	limite.MinSize = Vector2.new(240, 56)
	limite.MaxSize = Vector2.new(480, 100)
	limite.Parent = panneau
	local marge = Instance.new("UIPadding")
	marge.PaddingLeft = UDim.new(0.05, 0)
	marge.PaddingRight = UDim.new(0.05, 0)
	marge.PaddingTop = UDim.new(0.15, 0)
	marge.PaddingBottom = UDim.new(0.15, 0)
	marge.Parent = panneau
	etiquette = Style.texte(panneau, "Texte", Textes.chargement, { gras = true, tailleMax = 26 })
	neuf.Parent = Style.interfaceJoueur()
	ecran = neuf
end

function Chargement.afficher()
	if ecran then
		ecran.Enabled = true
	end
end

function Chargement.cacher()
	if ecran then
		ecran.Enabled = false
	end
end

--- Remplace le texte par un message d'échec, en rouge, et montre le panneau.
function Chargement.echec(texte: string)
	if etiquette then
		etiquette.Text = texte
		etiquette.TextColor3 = Style.COULEURS.danger
	end
	Chargement.afficher()
end

function Chargement.detruire()
	if ecran then
		ecran:Destroy()
	end
	ecran, etiquette = nil, nil
end

return Chargement
