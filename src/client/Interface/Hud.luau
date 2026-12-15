--!strict
-- HUD : argent, revenu par seconde, renaissances et multiplicateur, en haut au centre (sous le menu Roblox, loin des
-- commandes tactiles du bas). Tout vient de l'EtatJoueur du serveur.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Nombres = require(ReplicatedStorage.Partage.Nombres)
local MiseEnPage = require(ReplicatedStorage.Partage.MiseEnPage)
local Regles = require(ReplicatedStorage.Partage.Regles)
local Cadre = require(script.Parent.Composants.Cadre)
local Icones = require(script.Parent.Composants.Icones)
local Etat = require(script.Parent.Etat)
local Style = require(script.Parent.Style)
local Textes = require(script.Parent.Textes)

local Hud = {}

local ecran: ScreenGui? = nil
local valeurArgent: TextLabel? = nil
local valeurRevenu: TextLabel? = nil
local valeurRenaissances: TextLabel? = nil
local echelleArgent: UIScale? = nil -- « pop » du compteur d'argent
local echelleRenaissances: UIScale? = nil
local alveoleArgent: Frame? = nil -- porte les « +10 » flottants (zone libre sous le texte)
local derniereArgent: number? = nil
local dernieresRenaissances: number? = nil
local gainEnAttente = 0 -- gains pas encore annoncés : cumulés en un seul « +total »
local filAnnonce: thread? = nil -- annonce programmée
local derniereAnnonce: number? = nil -- os.clock() de la dernière annonce
local desabonner: (() -> ())? = nil
local connexions: { RBXScriptConnection } = {}
local connexionCamera: RBXScriptConnection? = nil -- taille de la caméra courante

type Colonne = {
	textes: Frame, -- sans disposition automatique : on peut y poser des éléments libres
	legende: TextLabel,
	valeur: TextLabel,
	echelle: UIScale,
}

-- Légendes des colonnes, avec leur libellé court : on met le court quand le long ne se lit pas à 10 px au moins.
local legendes: { { etiquette: TextLabel, cle: MiseEnPage.CleColonne, longue: string, courte: string? } } = {}

--- Une colonne : alvéole sombre avec une icône, une petite légende au-dessus d'une grande valeur.
local function colonne(
	parent: Instance,
	cle: MiseEnPage.CleColonne, -- clé de MiseEnPage.HUD.colonnes : jamais le nom affiché
	nom: string, -- nom de l'instance
	legende: string,
	courte: string?,
	couleur: Color3,
	icone: (Instance) -> Frame
): Colonne
	local mesures = MiseEnPage.HUD
	local alveole = Instance.new("Frame")
	alveole.Name = nom
	alveole.BackgroundColor3 = Style.COULEURS.fondSombre
	alveole.BackgroundTransparency = 0.35
	alveole.BorderSizePixel = 0
	alveole.Size = UDim2.fromScale(mesures.colonnes[cle], 1)
	local coins = Instance.new("UICorner")
	coins.CornerRadius = UDim.new(0, 7)
	coins.Parent = alveole
	Style.contour(alveole, 1.5, Style.assombrir(couleur, 0.35))
	local marge = Instance.new("UIPadding")
	marge.PaddingLeft = UDim.new(mesures.alveoleGauche, 0)
	marge.PaddingRight = UDim.new(mesures.alveoleDroite, 0)
	marge.PaddingTop = UDim.new(mesures.alveoleY, 0)
	marge.PaddingBottom = UDim.new(mesures.alveoleY, 0)
	marge.Parent = alveole
	local ligne = Instance.new("UIListLayout")
	ligne.FillDirection = Enum.FillDirection.Horizontal
	ligne.VerticalAlignment = Enum.VerticalAlignment.Center
	ligne.SortOrder = Enum.SortOrder.LayoutOrder
	ligne.Padding = UDim.new(mesures.ecartIcone, 0)
	ligne.Parent = alveole

	local pictogramme = icone(alveole)
	pictogramme.LayoutOrder = 1
	Icones.dimensionner(pictogramme, mesures.icone, 1 - mesures.textes - mesures.ecartIcone)
	local textes = Instance.new("Frame")
	textes.Name = "Textes"
	textes.BackgroundTransparency = 1
	textes.LayoutOrder = 2
	textes.Size = UDim2.fromScale(mesures.textes, 1)
	local petit = Style.texte(textes, "Legende", legende, {
		gras = true,
		couleur = Style.COULEURS.texteDiscret,
		tailleMin = MiseEnPage.LEGENDE_MIN,
		tailleMax = MiseEnPage.LEGENDE_MAX,
		alignement = Enum.TextXAlignment.Left,
	})
	petit.Size = UDim2.fromScale(1, mesures.legende)
	table.insert(legendes, { etiquette = petit, cle = cle, longue = legende, courte = courte })
	local grand = Style.texte(textes, "Valeur", "…", {
		titre = true,
		contour = 2,
		couleur = couleur,
		tailleMin = MiseEnPage.VALEUR_MIN, -- jamais sous 10 px : ce sont des formats courts qui tiennent, pas une police minuscule
		tailleMax = MiseEnPage.VALEUR_MAX,
		alignement = Enum.TextXAlignment.Left,
	})
	grand.AnchorPoint = Vector2.new(0, 0.5) -- le « pop » grandit vers la droite, sans bouger le bord gauche
	grand.Position = UDim2.fromScale(0, mesures.legende + (1 - mesures.legende) / 2)
	grand.Size = UDim2.fromScale(1, 1 - mesures.legende)
	local echelle = Instance.new("UIScale")
	echelle.Parent = grand
	textes.Parent = alveole
	alveole.Parent = parent
	return { textes = textes, legende = petit, valeur = grand, echelle = echelle }
end

--- « +10 » qui descend sous le HUD et s'efface (0,28 s).
local function flotter(zone: Frame, texte: string, couleur: Color3)
	local flottant =
		Style.texte(zone, "Flottant", texte, { titre = true, contour = 2, couleur = couleur, tailleMax = 24 })
	flottant.AnchorPoint = Vector2.new(0.5, 0)
	flottant.Position = UDim2.new(0.5, 0, 1, 8)
	flottant.Size = UDim2.new(1, 0, 0, 24)
	flottant.ZIndex = 5
	local info = TweenInfo.new(0.28, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(flottant, info, { Position = UDim2.new(0.5, 0, 1, 24), TextTransparency = 1 }):Play()
	local trait = flottant:FindFirstChildOfClass("UIStroke")
	if trait then
		TweenService:Create(trait, info, { Transparency = 1 }):Play()
	end
	task.delay(0.3, function()
		flottant:Destroy()
	end)
end

--- Annonce les gains cumulés depuis la dernière annonce : un seul « +total » et un pop du compteur.
local function annoncer()
	filAnnonce = nil
	local total = gainEnAttente
	gainEnAttente = 0
	derniereAnnonce = os.clock()
	if total > 0 and echelleArgent and alveoleArgent then
		Style.pop(echelleArgent, 0.15)
		flotter(alveoleArgent, string.format(Textes.gain, Nombres.abreger(total)), Style.COULEURS.argent)
	end
end

local function mettreAJour(etat: Etat.EtatJoueur)
	if not (valeurArgent and valeurRevenu and valeurRenaissances) then
		return
	end
	-- Argent arrondi vers le bas (contrat EtatJoueur), revenu avec une décimale car il vaut souvent 6,25 ou 1,5.
	local argent = math.floor(etat.argent)
	local renaissances = math.floor(etat.renaissances)
	local avant = derniereArgent
	local texteRenaissances = string.format(
		Textes.renaissancesValeur,
		renaissances,
		Nombres.abreger(Regles.multiplicateur(etat.renaissances), 1)
	)
	if avant and echelleArgent and alveoleArgent then
		-- Gain : cumulé, annoncé au plus une fois par seconde (le compteur grossit, un « +total » descend) ; aucun gain
		-- n'est perdu. Perte (achat) : le compteur rougit tout de suite.
		if argent > avant then
			gainEnAttente += argent - avant
			if not filAnnonce then
				filAnnonce = task.delay(
					MiseEnPage.attenteAnnonce(derniereAnnonce, os.clock(), MiseEnPage.DELAI_ANNONCE),
					annoncer
				)
			end
		elseif argent < avant then
			Style.pop(echelleArgent, 0.08)
			valeurArgent.TextColor3 = Style.COULEURS.danger
			TweenService:Create(valeurArgent, TweenInfo.new(0.28), { TextColor3 = Style.COULEURS.argent }):Play()
		end
	end
	if echelleRenaissances and dernieresRenaissances and renaissances ~= dernieresRenaissances then
		Style.pop(echelleRenaissances, 0.15)
	end
	derniereArgent, dernieresRenaissances = argent, renaissances
	valeurArgent.Text = Nombres.abreger(argent, nil, true)
	valeurRevenu.Text = string.format(Textes.parSeconde, Nombres.abreger(etat.revenu, 1, true))
	valeurRenaissances.Text = texteRenaissances
end

--- Cadre plus compact sur un petit écran (téléphone en paysage) ; suit les rotations et redimensionnements.
local function adapter(panneau: Frame, limite: UISizeConstraint)
	local taille = Style.zoneSure(ecran) -- zone du ScreenGui (insets déduits), pas la fenêtre entière
	local cadre = MiseEnPage.hud(taille.Y)
	panneau.Size = UDim2.fromScale(cadre.largeur, cadre.hauteur)
	limite.MinSize = Vector2.new(cadre.minLargeur, cadre.minHauteur)
	for _, legende in legendes do
		legende.etiquette.Text = MiseEnPage.legendeHud(legende.longue, legende.courte, taille.X, taille.Y, legende.cle)
	end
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
	local cadre = Cadre.panneau(neuf, "Panneau", { rayon = 12 })
	local panneau = cadre.racine
	panneau.AnchorPoint = Vector2.new(0.5, 0)
	panneau.Position = UDim2.fromScale(0.5, 0.012)
	local depart = MiseEnPage.hud(720) -- remplacé par adapter() dès que l'écran est monté
	panneau.Size = UDim2.fromScale(depart.largeur, depart.hauteur)
	local limite = Instance.new("UISizeConstraint")
	limite.MinSize = Vector2.new(depart.minLargeur, depart.minHauteur)
	limite.MaxSize = Vector2.new(MiseEnPage.HUD_MAX.largeur, MiseEnPage.HUD_MAX.hauteur)
	limite.Parent = panneau
	local marge = Instance.new("UIPadding")
	marge.PaddingLeft = UDim.new(MiseEnPage.HUD.margeX, 0)
	marge.PaddingRight = UDim.new(MiseEnPage.HUD.margeX, 0)
	marge.PaddingTop = UDim.new(MiseEnPage.HUD.margeY, 0)
	marge.PaddingBottom = UDim.new(MiseEnPage.HUD.margeY, 0)
	marge.Parent = cadre.contenu
	local ligne = Instance.new("UIListLayout")
	ligne.FillDirection = Enum.FillDirection.Horizontal
	ligne.SortOrder = Enum.SortOrder.LayoutOrder
	ligne.Padding = UDim.new(MiseEnPage.HUD.ecartColonnes, 0)
	ligne.Parent = cadre.contenu

	local argent = colonne(
		cadre.contenu,
		"argent",
		"Argent",
		Textes.argent,
		nil,
		Style.COULEURS.argent,
		function(parent)
			return Icones.piece(parent, "Icone")
		end
	)
	local revenu = colonne(
		cadre.contenu,
		"revenu",
		"Revenu",
		Textes.revenu,
		nil,
		Style.COULEURS.accent,
		function(parent)
			return Icones.engrenage(parent, "Icone", Style.COULEURS.accent)
		end
	)
	local renaissances = colonne(
		cadre.contenu,
		"renaissances",
		"Renaissances",
		Textes.renaissances,
		Textes.renaissancesCourt,
		Style.COULEURS.texte,
		function(parent)
			return Icones.etoile(parent, "Icone", Style.COULEURS.violet)
		end
	)
	valeurArgent, valeurRevenu, valeurRenaissances = argent.valeur, revenu.valeur, renaissances.valeur
	echelleArgent, echelleRenaissances, alveoleArgent = argent.echelle, renaissances.echelle, argent.textes

	neuf.Parent = Style.interfaceJoueur()
	ecran = neuf
	suivreCamera(panneau, limite)
	-- La zone réelle peut changer après la fenêtre de la caméra (insets, encoches) : on la suit aussi.
	table.insert(
		connexions,
		neuf:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
			adapter(panneau, limite)
		end)
	)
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
	echelleArgent, echelleRenaissances, alveoleArgent = nil, nil, nil
	table.clear(legendes)
	derniereArgent, dernieresRenaissances, derniereAnnonce, gainEnAttente = nil, nil, nil, 0
	if filAnnonce and coroutine.status(filAnnonce) == "suspended" then
		task.cancel(filAnnonce)
	end
	filAnnonce = nil
end

return Hud
