--!strict
-- HUD : argent, revenu par seconde et nombre d'étages, en haut au centre (sous le menu Roblox, loin des
-- commandes tactiles du bas), et dessous la pastille du collecteur (montant à vider, « +X » qui file vers l'argent quand
-- il est vidé). Tout vient de l'EtatJoueur du serveur.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local CollecteurAffichage = require(ReplicatedStorage.Partage.CollecteurAffichage)
local Nombres = require(ReplicatedStorage.Partage.Nombres)
local MiseEnPage = require(ReplicatedStorage.Partage.MiseEnPage)
local Cadre = require(script.Parent.Composants.Cadre)
local Icones = require(script.Parent.Composants.Icones)
local Etat = require(script.Parent.Etat)
local Style = require(script.Parent.Style)
local Textes = require(script.Parent.Textes)

local Hud = {}

local GAIN_LARGEUR, GAIN_HAUTEUR = 80, 22 -- px : boîte du « +X » du vidage (texte borné par VALEUR_MIN et VALEUR_MAX)

local ecran: ScreenGui? = nil
local valeurArgent: TextLabel? = nil
local valeurRevenu: TextLabel? = nil
local valeurEtages: TextLabel? = nil
local echelleArgent: UIScale? = nil -- « pop » du compteur d'argent
local echelleEtages: UIScale? = nil
local derniereReelle: number? = nil
local derniersEtages: number? = nil
local pastilleCollecteur: Frame? = nil
local valeurCollecteur: TextLabel? = nil
local calqueGains: Frame? = nil -- transparent, sans disposition, sur tout l'écran : porte les « +X » qui volent
local dernierCollecteur: number? = nil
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

--- Pastille du collecteur sous le HUD : icône, libellé, montant. Taille et place : MiseEnPage.pastille (dans adapter).
local function pastille(parent: Instance): (Frame, TextLabel)
	local p = MiseEnPage.PASTILLE
	local cadre = Instance.new("Frame")
	cadre.Name = "Collecteur"
	cadre.AnchorPoint = Vector2.new(0.5, 0)
	cadre.BackgroundColor3 = Style.COULEURS.fondSombre
	cadre.BackgroundTransparency = 0.25
	cadre.BorderSizePixel = 0
	local coins = Instance.new("UICorner")
	coins.CornerRadius = UDim.new(0, 7)
	coins.Parent = cadre
	Style.contour(cadre, 1.5, Style.assombrir(Style.COULEURS.orange, 0.35))
	local marge = Instance.new("UIPadding")
	marge.PaddingLeft = UDim.new(p.margeX, 0)
	marge.PaddingRight = UDim.new(p.margeX, 0)
	marge.PaddingTop = UDim.new(p.margeY, 0)
	marge.PaddingBottom = UDim.new(p.margeY, 0)
	marge.Parent = cadre
	local ligne = Instance.new("UIListLayout")
	ligne.FillDirection = Enum.FillDirection.Horizontal
	ligne.VerticalAlignment = Enum.VerticalAlignment.Center
	ligne.SortOrder = Enum.SortOrder.LayoutOrder
	ligne.Padding = UDim.new(p.ecartInterne, 0)
	ligne.Parent = cadre

	local icone = Icones.piece(cadre, "Icone", Style.COULEURS.orange)
	icone.LayoutOrder = 1
	Icones.dimensionner(icone, p.icone, 1 - p.legende - p.valeur - 2 * p.ecartInterne)
	local libelle = Style.texte(cadre, "Legende", Textes.collecteur, {
		gras = true,
		couleur = Style.COULEURS.texteDiscret,
		tailleMin = MiseEnPage.LEGENDE_MIN,
		tailleMax = MiseEnPage.LEGENDE_MAX,
		alignement = Enum.TextXAlignment.Left,
	})
	libelle.LayoutOrder = 2
	libelle.Size = UDim2.fromScale(p.legende, 1)
	local valeur = Style.texte(cadre, "Valeur", "0", {
		titre = true,
		contour = 2,
		couleur = Style.COULEURS.orange,
		tailleMin = MiseEnPage.VALEUR_MIN,
		tailleMax = MiseEnPage.VALEUR_MAX,
		alignement = Enum.TextXAlignment.Right,
	})
	valeur.LayoutOrder = 3
	valeur.Size = UDim2.fromScale(p.valeur, 1)
	cadre.Parent = parent
	return cadre, valeur
end

--- « +X » qui part du montant du collecteur et file vers l'argent, puis s'efface (0,28 s puis 0,2 s, ne bloque rien).
--- Posé dans un calque sans disposition (la pastille et le HUD en ont une, qui imposerait la place du « +X ») et placé par
--- différences de AbsolutePosition avec ce calque : les marges des cadres sont déjà comprises, aucune hypothèse sur
--- l'origine du ScreenGui.
local function envolee(montant: number)
	local calque, source, but = calqueGains, valeurCollecteur, valeurArgent
	if not (calque and source and but) then
		return
	end
	local function centre(objet: GuiObject): UDim2
		local x, y = CollecteurAffichage.centreDans(
			objet.AbsolutePosition.X,
			objet.AbsolutePosition.Y,
			objet.AbsoluteSize.X,
			objet.AbsoluteSize.Y,
			calque.AbsolutePosition.X,
			calque.AbsolutePosition.Y
		)
		return UDim2.fromOffset(x, y)
	end
	local gain = Style.texte(calque, "Gain", CollecteurAffichage.texteGain(Textes.gainCollecteur, montant), {
		titre = true,
		contour = 2,
		couleur = Style.COULEURS.accent,
		tailleMin = MiseEnPage.VALEUR_MIN,
		tailleMax = MiseEnPage.VALEUR_MAX,
	})
	gain.AnchorPoint = Vector2.new(0.5, 0.5)
	gain.Size = UDim2.fromOffset(GAIN_LARGEUR, GAIN_HAUTEUR)
	gain.Position = centre(source)
	gain.ZIndex = 5
	local trait = gain:FindFirstChildOfClass("UIStroke")
	local vol = TweenService:Create(
		gain,
		TweenInfo.new(0.28, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Position = centre(but) }
	)
	vol:Play()
	vol.Completed:Once(function()
		if not gain.Parent then
			return
		end
		if echelleArgent then
			Style.pop(echelleArgent, 0.12)
		end
		local fondu = TweenInfo.new(0.2)
		TweenService:Create(gain, fondu, { TextTransparency = 1 }):Play()
		if trait then
			TweenService:Create(trait, fondu, { Transparency = 1 }):Play()
		end
		task.delay(0.25, function()
			gain:Destroy()
		end)
	end)
end

local function mettreAJour(etat: Etat.EtatJoueur)
	if not (valeurArgent and valeurRevenu and valeurEtages) then
		return
	end
	-- Argent arrondi vers le bas (contrat EtatJoueur), revenu avec une décimale car il vaut souvent 6,25 ou 1,5.
	local argent = math.floor(Etat.argentAffiche(etat))
	local reel = math.floor(etat.argent)
	local etages = math.floor(etat.etages)
	local avant = derniereReelle
	-- Un gain met simplement le compteur à jour (les ventes arrivent plusieurs fois par seconde : aucun « +N »). Une perte
	-- (achat) fait grossir le compteur et le fait rougir tout de suite. On juge sur l'argent réel : le compteur qui se
	-- cale sur les gains d'un combat (retenus, puis annoncés) n'est jamais une perte.
	if avant and echelleArgent and reel < avant then
		Style.pop(echelleArgent, 0.08)
		valeurArgent.TextColor3 = Style.COULEURS.danger
		TweenService:Create(valeurArgent, TweenInfo.new(0.28), { TextColor3 = Style.COULEURS.argent }):Play()
	end
	if echelleEtages and derniersEtages and etages ~= derniersEtages then
		Style.pop(echelleEtages, 0.15)
	end
	derniereReelle, derniersEtages = reel, etages
	valeurArgent.Text = Nombres.abreger(argent, nil, true)
	valeurRevenu.Text = string.format(Textes.parSeconde, Nombres.abreger(etat.revenu, 1, true))
	valeurEtages.Text = tostring(etages)
	-- Collecteur : champ absent = 0 (serveur plus ancien). Toute baisse est un vidage par le propriétaire.
	local collecteur = CollecteurAffichage.lire(etat)
	if valeurCollecteur then
		valeurCollecteur.Text = CollecteurAffichage.texteMontant(collecteur, true)
	end
	local vide = CollecteurAffichage.vidage(dernierCollecteur, collecteur)
	dernierCollecteur = collecteur
	if vide then
		envolee(vide)
	end
end

--- Cadre plus compact sur un petit écran (téléphone en paysage) ; suit les rotations et redimensionnements.
local function adapter(panneau: Frame, limite: UISizeConstraint)
	local taille = Style.zoneSure(ecran) -- zone du ScreenGui (insets déduits), pas la fenêtre entière
	local cadre = MiseEnPage.hud(taille.Y)
	panneau.Size = UDim2.fromScale(cadre.largeur, cadre.hauteur)
	limite.MinSize = Vector2.new(cadre.minLargeur, cadre.minHauteur)
	if pastilleCollecteur then
		local mesure = MiseEnPage.pastille(taille.X, taille.Y)
		pastilleCollecteur.Size = UDim2.fromOffset(mesure.largeur, mesure.hauteur)
		pastilleCollecteur.Position = UDim2.new(0.5, 0, 0.012, mesure.haut)
	end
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
	local etages = colonne(cadre.contenu, "etages", "Etages", Textes.etages, nil, Style.COULEURS.texte, function(parent)
		return Icones.immeuble(parent, "Icone", Style.COULEURS.violet)
	end)
	valeurArgent, valeurRevenu, valeurEtages = argent.valeur, revenu.valeur, etages.valeur
	pastilleCollecteur, valeurCollecteur = pastille(neuf)
	local calque = Instance.new("Frame") -- après la pastille : dessiné par-dessus
	calque.Name = "Envolees"
	calque.BackgroundTransparency = 1
	calque.BorderSizePixel = 0
	calque.Size = UDim2.fromScale(1, 1)
	calque.Active = false
	calque.Parent = neuf
	calqueGains = calque
	echelleArgent, echelleEtages = argent.echelle, etages.echelle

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
	ecran, valeurArgent, valeurRevenu, valeurEtages = nil, nil, nil, nil
	pastilleCollecteur, valeurCollecteur, dernierCollecteur, calqueGains = nil, nil, nil, nil
	echelleArgent, echelleEtages = nil, nil
	table.clear(legendes)
	derniereReelle, derniersEtages = nil, nil
end

return Hud
