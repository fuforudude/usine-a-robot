--!strict
-- HUD : argent, revenu par seconde, renaissances et multiplicateur, en haut au centre (sous le menu Roblox, loin des
-- commandes tactiles du bas). Tout vient de l'EtatJoueur du serveur.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Nombres = require(ReplicatedStorage.Partage.Nombres)
local MiseEnPage = require(ReplicatedStorage.Partage.MiseEnPage)
local Regles = require(ReplicatedStorage.Partage.Regles)
local Etat = require(script.Parent.Etat)
local Style = require(script.Parent.Style)
local Textes = require(script.Parent.Textes)

local Hud = {}

local ecran: ScreenGui? = nil
local valeurArgent: TextLabel? = nil
local valeurRevenu: TextLabel? = nil
local valeurRenaissances: TextLabel? = nil
local desabonner: (() -> ())? = nil
local connexions: { RBXScriptConnection } = {}
local connexionCamera: RBXScriptConnection? = nil -- taille de la caméra courante

--- Une colonne : petite légende au-dessus d'une grande valeur. Rend l'étiquette de la valeur.
local function colonne(parent: Instance, nom: string, legende: string, largeur: number, couleur: Color3): TextLabel
	local cadre = Instance.new("Frame")
	cadre.Name = nom
	cadre.BackgroundTransparency = 1
	cadre.Size = UDim2.fromScale(largeur, 1)
	local petit = Style.texte(cadre, "Legende", legende, { couleur = Style.COULEURS.texteDiscret, tailleMax = 16 })
	petit.Size = UDim2.fromScale(1, 0.3)
	local grand = Style.texte(cadre, "Valeur", "…", { gras = true, couleur = couleur, tailleMax = 34 })
	grand.Position = UDim2.fromScale(0, 0.3)
	grand.Size = UDim2.fromScale(1, 0.7)
	cadre.Parent = parent
	return grand
end

local function mettreAJour(etat: Etat.EtatJoueur)
	if not (valeurArgent and valeurRevenu and valeurRenaissances) then
		return
	end
	-- Argent arrondi vers le bas (contrat EtatJoueur), revenu avec une décimale car il vaut souvent 6,25 ou 1,5.
	valeurArgent.Text = Nombres.abreger(math.floor(etat.argent))
	valeurRevenu.Text = string.format(Textes.parSeconde, Nombres.abreger(etat.revenu, 1))
	valeurRenaissances.Text = string.format(
		Textes.renaissancesValeur,
		math.floor(etat.renaissances),
		Nombres.abreger(Regles.multiplicateur(etat.renaissances), 1)
	)
end

--- Cadre plus compact sur un petit écran (téléphone en paysage) ; suit les rotations et redimensionnements.
local function adapter(panneau: Frame, limite: UISizeConstraint)
	local camera = workspace.CurrentCamera
	local cadre = MiseEnPage.hud(if camera then camera.ViewportSize.Y else 720) -- la caméra connaît la taille même écran caché
	panneau.Size = UDim2.fromScale(cadre.largeur, cadre.hauteur)
	limite.MinSize = Vector2.new(cadre.minLargeur, cadre.minHauteur)
end

--- Écoute la taille de la fenêtre de la caméra courante (elle peut être remplacée) et adapte le cadre.
local function suivreCamera(panneau: Frame, limite: UISizeConstraint)
	if connexionCamera then
		connexionCamera:Disconnect()
		connexionCamera = nil
	end
	local camera = workspace.CurrentCamera
	if camera then
		connexionCamera = camera:GetPropertyChangedSignal("ViewportSize"):Connect(function()
			adapter(panneau, limite)
		end)
	end
	adapter(panneau, limite)
end

--- Crée l'écran (une seule fois), caché jusqu'à afficher().
function Hud.monter()
	if ecran then
		return
	end
	local neuf = Style.creerEcran("Hud", 10)
	local panneau = Style.panneau(neuf, "Panneau")
	panneau.AnchorPoint = Vector2.new(0.5, 0)
	panneau.Position = UDim2.fromScale(0.5, 0.012)
	panneau.Size = UDim2.fromScale(0.6, 0.13)
	local limite = Instance.new("UISizeConstraint")
	limite.MinSize = Vector2.new(280, 64)
	limite.MaxSize = Vector2.new(560, 100)
	limite.Parent = panneau
	local marge = Instance.new("UIPadding")
	marge.PaddingLeft = UDim.new(0.03, 0)
	marge.PaddingRight = UDim.new(0.03, 0)
	marge.PaddingTop = UDim.new(0.08, 0)
	marge.PaddingBottom = UDim.new(0.08, 0)
	marge.Parent = panneau
	local ligne = Instance.new("UIListLayout")
	ligne.FillDirection = Enum.FillDirection.Horizontal
	ligne.SortOrder = Enum.SortOrder.LayoutOrder
	ligne.Parent = panneau

	valeurArgent = colonne(panneau, "Argent", Textes.argent, 0.34, Style.COULEURS.argent)
	valeurRevenu = colonne(panneau, "Revenu", Textes.revenu, 0.28, Style.COULEURS.accent)
	valeurRenaissances = colonne(panneau, "Renaissances", Textes.renaissances, 0.38, Style.COULEURS.texte)

	neuf.Parent = Style.interfaceJoueur()
	ecran = neuf
	suivreCamera(panneau, limite)
	table.insert(
		connexions,
		workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
			suivreCamera(panneau, limite)
		end)
	)
	desabonner = Etat.surEtat(function(etat)
		mettreAJour(etat)
	end)
	local deja = Etat.courant()
	if deja then
		mettreAJour(deja)
	end
end

function Hud.afficher()
	if ecran then
		ecran.Enabled = true
	end
end

function Hud.cacher()
	if ecran then
		ecran.Enabled = false
	end
end

function Hud.detruire()
	if desabonner then
		desabonner()
		desabonner = nil
	end
	for _, connexion in connexions do
		connexion:Disconnect()
	end
	table.clear(connexions)
	if connexionCamera then
		connexionCamera:Disconnect()
		connexionCamera = nil
	end
	if ecran then
		ecran:Destroy()
	end
	ecran, valeurArgent, valeurRevenu, valeurRenaissances = nil, nil, nil, nil
end

return Hud
