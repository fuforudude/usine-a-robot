--!strict
-- Panneau « Bon retour ! » : ce que l'usine a rapporté pendant l'absence. L'argent est déjà versé (compris dans
-- l'EtatJoueur) : le panneau ne fait que l'annoncer, il ne demande rien au serveur.
local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

ReplicatedStorage:WaitForChild("Partage") -- le serveur peut le répliquer après le démarrage du script
local Nombres = require(ReplicatedStorage.Partage.Nombres)
local Reglages = require(ReplicatedStorage.Partage.Reglages)
local Etat = require(script.Parent.Etat)
local Style = require(script.Parent.Style)
local Textes = require(script.Parent.Textes)

local ACTION_FERMER = "UsineGainsHorsLigneFermer"

local GainsHorsLigne = {}

local ecran: ScreenGui? = nil
local fond: Frame? = nil
local echelle: UIScale? = nil
local texteCorps: TextLabel? = nil
local texteRegle: TextLabel? = nil
local bouton: TextButton? = nil
local connexions: { RBXScriptConnection } = {}
local desabonner: (() -> ())? = nil
local selectionAvant: GuiObject? = nil
local ouvert = false

local function fermer()
	if not ouvert then
		return
	end
	ouvert = false
	ContextActionService:UnbindAction(ACTION_FERMER)
	if fond then
		fond.Visible = false
	end
	if bouton and GuiService.SelectedObject == bouton then
		GuiService.SelectedObject = selectionAvant
	end
	selectionAvant = nil
end

local function ouvrir(montant: number, duree: number)
	if not (fond and echelle and texteCorps and texteRegle and bouton) then
		return
	end
	texteCorps.Text = string.format(Textes.horsLigneCorps, Nombres.duree(duree), Nombres.abreger(math.floor(montant)))
	local plafond = Reglages.HORS_LIGNE.plafond
	local regle =
		string.format(Textes.horsLigneRegle, math.floor(Reglages.HORS_LIGNE.part * 100 + 0.5), Nombres.duree(plafond))
	if duree > plafond then
		regle ..= " " .. Textes.horsLignePlafonne
	end
	texteRegle.Text = regle
	if ouvert then
		return -- déjà affiché : le texte est à jour, rien d'autre à faire
	end
	ouvert = true
	if ecran then
		ecran.Enabled = true -- un gain annoncé veut dire que le jeu est affiché
	end
	fond.Visible = true
	echelle.Scale = 0.92
	TweenService:Create(echelle, TweenInfo.new(Style.DUREE_ANIMATION), { Scale = 1 }):Play()
	ContextActionService:BindActionAtPriority(ACTION_FERMER, function(_nom, etatEntree)
		if etatEntree == Enum.UserInputState.Begin then
			fermer()
		end
		return Enum.ContextActionResult.Sink
	end, false, Enum.ContextActionPriority.High.Value + 1, Enum.KeyCode.ButtonB, Enum.KeyCode.Backspace)
	if string.sub(UserInputService:GetLastInputType().Name, 1, 7) == "Gamepad" then
		selectionAvant = GuiService.SelectedObject
		GuiService.SelectedObject = bouton
	end
end

--- Crée l'écran (une seule fois) et écoute les gains. Le panneau s'ouvre tout seul quand le serveur en annonce un.
function GainsHorsLigne.monter()
	if ecran then
		return
	end
	local neuf = Style.creerEcran("GainsHorsLigne", 50)
	local voile = Instance.new("Frame")
	voile.Name = "Voile"
	voile.BackgroundColor3 = Color3.new(0, 0, 0)
	voile.BackgroundTransparency = 0.45
	voile.BorderSizePixel = 0
	voile.Size = UDim2.fromScale(1, 1)
	voile.Active = true
	voile.Visible = false
	voile.ZIndex = 10
	local panneau = Style.panneau(voile, "Panneau")
	panneau.AnchorPoint = Vector2.new(0.5, 0.5)
	panneau.Position = UDim2.fromScale(0.5, 0.5)
	panneau.Size = UDim2.fromScale(0.7, 0.66)
	panneau.ZIndex = 11
	local limite = Instance.new("UISizeConstraint")
	limite.MinSize = Vector2.new(300, 230)
	limite.MaxSize = Vector2.new(500, 400)
	limite.Parent = panneau
	local taille = Instance.new("UIScale")
	taille.Parent = panneau
	local marge = Instance.new("UIPadding")
	marge.PaddingLeft = UDim.new(0.05, 0)
	marge.PaddingRight = UDim.new(0.05, 0)
	marge.PaddingTop = UDim.new(0.05, 0)
	marge.PaddingBottom = UDim.new(0.05, 0)
	marge.Parent = panneau
	local colonne = Instance.new("UIListLayout")
	colonne.FillDirection = Enum.FillDirection.Vertical
	colonne.HorizontalAlignment = Enum.HorizontalAlignment.Center
	colonne.SortOrder = Enum.SortOrder.LayoutOrder
	colonne.Padding = UDim.new(0.02, 0)
	colonne.Parent = panneau

	local titre = Style.texte(panneau, "Titre", Textes.horsLigneTitre, { gras = true, tailleMax = 32 })
	titre.LayoutOrder = 1
	titre.Size = UDim2.fromScale(1, 0.16)
	titre.ZIndex = 12
	local corps = Style.texte(panneau, "Corps", "", { gras = true, couleur = Style.COULEURS.argent, tailleMax = 26 })
	corps.LayoutOrder = 2
	corps.Size = UDim2.fromScale(1, 0.3)
	corps.ZIndex = 12
	local regle = Style.texte(panneau, "Regle", "", { couleur = Style.COULEURS.texteDiscret, tailleMax = 18 })
	regle.LayoutOrder = 3
	regle.Size = UDim2.fromScale(1, 0.27)
	regle.ZIndex = 12
	local fermerBouton =
		Style.bouton(panneau, "Fermer", Textes.horsLigneFermer, Style.COULEURS.accent, Vector2.new(140, 48))
	fermerBouton.LayoutOrder = 4
	fermerBouton.Size = UDim2.fromScale(0.6, 0.2)
	fermerBouton.ZIndex = 12
	local texteBouton = fermerBouton:FindFirstChild("Texte") :: TextLabel
	texteBouton.ZIndex = 13

	table.insert(connexions, fermerBouton.Activated:Connect(fermer))
	voile.Parent = neuf
	neuf.Parent = Style.interfaceJoueur()
	ecran, fond, echelle, texteCorps, texteRegle, bouton = neuf, voile, taille, corps, regle, fermerBouton
	desabonner = Etat.surGain(ouvrir)
end

--- afficher() active l'écran (le panneau lui-même ne s'ouvre qu'à un gain) ; cacher() ferme le panneau et masque l'écran.
function GainsHorsLigne.afficher()
	if ecran then
		ecran.Enabled = true
	end
end

function GainsHorsLigne.cacher()
	fermer()
	if ecran then
		ecran.Enabled = false
	end
end

function GainsHorsLigne.detruire()
	fermer()
	if desabonner then
		desabonner()
		desabonner = nil
	end
	for _, connexion in connexions do
		connexion:Disconnect()
	end
	table.clear(connexions)
	if ecran then
		ecran:Destroy()
	end
	ecran, fond, echelle, texteCorps, texteRegle, bouton = nil, nil, nil, nil, nil, nil
	ouvert = false
end

return GainsHorsLigne
