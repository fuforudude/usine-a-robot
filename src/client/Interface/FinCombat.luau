--!strict
-- Écran de fin de combat : victoire (bandeau vert) ou défaite (bandeau rouge), puis les gains (argent, trophées, pièces de
-- combat) et deux boutons, Améliorer et Continuer. Il s'ouvre quand le combat est fini À L'ÉCRAN : le serveur a déjà crédité
-- les gains au lancement (l'état du joueur les contient), l'écran les annonce seulement à la fin. Une défaite ne coûte rien.
-- Les tailles viennent de MiseEnPageCombat.fin.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MiseEnPageCombat = require(ReplicatedStorage.Partage.MiseEnPageCombat)
local Nombres = require(ReplicatedStorage.Partage.Nombres)
local ReglesCombat = require(ReplicatedStorage.Partage.ReglesCombat)
local BoutonComposant = require(script.Parent.Composants.Bouton)
local Fenetre = require(script.Parent.Composants.Fenetre)
local Icones = require(script.Parent.Composants.Icones)
local Style = require(script.Parent.Style)
local Textes = require(script.Parent.Textes)

type Case = { racine: Frame, valeur: TextLabel, echelle: UIScale }

local FinCombat = {}

local fenetre: Fenetre.Fenetre? = nil
local enVictoire = true -- la mise en page diffère : une défaite n'a pas de cases de gains
local mesure: MiseEnPageCombat.Fin = MiseEnPageCombat.fin(705, 280, true)
local message: TextLabel? = nil
local info: TextLabel? = nil
local rangeeGains: Frame? = nil
local cases: { Case } = {}
local rangeeActions: Frame? = nil
local ameliorer: BoutonComposant.Bouton? = nil
local continuer: BoutonComposant.Bouton? = nil
local surAmeliorer: (() -> ())? = nil
local surFermer: (() -> ())? = nil
local connexions: { RBXScriptConnection } = {}

local function placer()
	if not (message and info and rangeeGains and rangeeActions and ameliorer and continuer) then
		return
	end
	local m = mesure
	local marge, ecart = MiseEnPageCombat.MARGE, MiseEnPageCombat.ECART + 2
	local l = m.interieur.l
	local y = marge
	message.Position = UDim2.fromOffset(marge, y)
	message.Size = UDim2.fromOffset(l, m.hauteurMessage)
	y += m.hauteurMessage + ecart
	rangeeGains.Visible = m.gains
	if m.gains then
		rangeeGains.Position = UDim2.fromOffset(marge, y)
		rangeeGains.Size = UDim2.fromOffset(l, m.hauteurGains)
		local largeurCase = math.floor((l - 2 * MiseEnPageCombat.ECART) / 3)
		for _, c in cases do
			c.racine.Size = UDim2.fromOffset(largeurCase, m.hauteurGains)
		end
		y += m.hauteurGains + ecart
	end
	info.Position = UDim2.fromOffset(marge, y)
	info.Size = UDim2.fromOffset(l, m.hauteurInfo)
	y += m.hauteurInfo + ecart
	rangeeActions.Position = UDim2.fromOffset(marge, y)
	rangeeActions.Size = UDim2.fromOffset(l, m.hauteurActions)
	ameliorer.racine.Size = UDim2.fromOffset(m.bouton.l, m.bouton.h)
	continuer.racine.Size = UDim2.fromOffset(m.bouton.l, m.bouton.h)
end

local function creerCase(
	parent: Instance,
	rang: number,
	icone: (Instance) -> Frame,
	legende: string,
	couleur: Color3
): Case
	local racine = Instance.new("Frame")
	racine.Name = legende
	racine.LayoutOrder = rang
	racine.BackgroundColor3 = Style.COULEURS.fondSombre
	racine.BackgroundTransparency = 0.3
	racine.BorderSizePixel = 0
	local coins = Instance.new("UICorner")
	coins.CornerRadius = UDim.new(0, 10)
	coins.Parent = racine
	Style.contour(racine, 1.5, Style.assombrir(couleur, 0.4))
	local marge = Instance.new("UIPadding")
	marge.PaddingLeft = UDim.new(0, 6)
	marge.PaddingRight = UDim.new(0, 6)
	marge.PaddingTop = UDim.new(0, 4)
	marge.PaddingBottom = UDim.new(0, 4)
	marge.Parent = racine
	local pictogramme = icone(racine)
	pictogramme.AnchorPoint = Vector2.new(0, 0.5)
	pictogramme.Position = UDim2.fromScale(0, 0.5)
	pictogramme.Size = UDim2.fromScale(0.3, 0.9)
	local valeur = Style.texte(racine, "Valeur", "0", {
		titre = true,
		contour = 2,
		couleur = couleur,
		alignement = Enum.TextXAlignment.Left,
		tailleMin = 12,
		tailleMax = 30,
	})
	valeur.AnchorPoint = Vector2.new(1, 0)
	valeur.Position = UDim2.fromScale(1, 0)
	valeur.Size = UDim2.fromScale(0.66, 0.58)
	local echelle = Instance.new("UIScale")
	echelle.Parent = valeur
	local texte = Style.texte(racine, "Legende", legende, {
		gras = true,
		couleur = Style.COULEURS.texteDiscret,
		alignement = Enum.TextXAlignment.Left,
		tailleMin = MiseEnPageCombat.TEXTE_MIN,
		tailleMax = 14,
	})
	texte.AnchorPoint = Vector2.new(1, 1)
	texte.Position = UDim2.fromScale(1, 1)
	texte.Size = UDim2.fromScale(0.66, 0.38)
	racine.Parent = parent
	return { racine = racine, valeur = valeur, echelle = echelle }
end

--- Crée l'écran (une seule fois), caché jusqu'à afficher().
function FinCombat.monter()
	if fenetre then
		return
	end
	local f = Fenetre.creer({
		nom = "FinCombat",
		ordre = 62,
		titre = Textes.finVictoire,
		couleur = Style.COULEURS.accent,
		taille = function(zoneL: number, zoneH: number): (number, number)
			mesure = MiseEnPageCombat.fin(zoneL, zoneH, enVictoire)
			return mesure.panneau.l, mesure.panneau.h
		end,
		surTaille = placer,
		surFermer = function()
			if surFermer then
				surFermer()
			end
		end,
	})
	fenetre = f
	local contenu = f.contenu
	message = Style.texte(contenu, "Message", "", { gras = true, tailleMin = 11, tailleMax = 24 })
	local gains = Instance.new("Frame")
	gains.Name = "Gains"
	gains.BackgroundTransparency = 1
	local ligne = Instance.new("UIListLayout")
	ligne.FillDirection = Enum.FillDirection.Horizontal
	ligne.VerticalAlignment = Enum.VerticalAlignment.Center
	ligne.SortOrder = Enum.SortOrder.LayoutOrder
	ligne.Padding = UDim.new(0, MiseEnPageCombat.ECART)
	ligne.Parent = gains
	cases = {
		creerCase(gains, 1, function(parent)
			return Icones.piece(parent, "Icone")
		end, Textes.finArgent, Style.COULEURS.argent),
		creerCase(gains, 2, function(parent)
			return Icones.trophee(parent, "Icone")
		end, Textes.finTrophees, Style.COULEURS.orange),
		creerCase(gains, 3, function(parent)
			return Icones.piece(parent, "Icone", Style.COULEURS.violet)
		end, Textes.finPieces, Style.COULEURS.violet),
	}
	gains.Parent = contenu
	rangeeGains = gains
	info = Style.texte(
		contenu,
		"Info",
		Textes.finRetour,
		{ couleur = Style.COULEURS.texteDiscret, tailleMin = MiseEnPageCombat.TEXTE_MIN, tailleMax = 14 }
	)

	local actions = Instance.new("Frame")
	actions.Name = "Actions"
	actions.BackgroundTransparency = 1
	local boutonAmeliorer =
		BoutonComposant.creer(actions, "Ameliorer", Textes.finAmeliorer, Style.COULEURS.orange, Vector2.new(120, 48))
	boutonAmeliorer.racine.AnchorPoint = Vector2.new(0, 0.5)
	boutonAmeliorer.racine.Position = UDim2.fromScale(0.04, 0.5)
	local boutonContinuer =
		BoutonComposant.creer(actions, "Continuer", Textes.finContinuer, Style.COULEURS.accent, Vector2.new(120, 48))
	boutonContinuer.racine.AnchorPoint = Vector2.new(1, 0.5)
	boutonContinuer.racine.Position = UDim2.fromScale(0.96, 0.5)
	actions.Parent = contenu
	rangeeActions, ameliorer, continuer = actions, boutonAmeliorer, boutonContinuer
	table.insert(
		connexions,
		boutonContinuer.racine.Activated:Connect(function()
			Fenetre.fermer(f)
		end)
	)
	table.insert(
		connexions,
		boutonAmeliorer.racine.Activated:Connect(function()
			if surAmeliorer then
				surAmeliorer()
			end
		end)
	)
	placer()
end

--- Ce que fait le bouton Améliorer (ouvrir l'écran d'amélioration) et ce qui suit la fermeture : donnés par Combats.
function FinCombat.brancher(ameliorerSuite: (() -> ())?, fermerSuite: (() -> ())?)
	surAmeliorer, surFermer = ameliorerSuite, fermerSuite
end

--- Ouvre l'écran avec le résultat du combat. Les gains montent d'un cran l'un après l'autre (« pop », 0,3 s au plus).
function FinCombat.afficher(deroule: ReglesCombat.Deroule)
	local f = fenetre
	if not (f and message and info and continuer) then
		return
	end
	if f.ouvert then
		Fenetre.cacher(f)
	end
	local victoire = deroule.victoire
	enVictoire = victoire -- avant Fenetre.ouvrir, qui calcule la mise en page
	Fenetre.titrer(
		f,
		if victoire then Textes.finVictoire else Textes.finDefaite,
		if victoire then Style.COULEURS.accent else Style.COULEURS.danger
	)
	if victoire then
		message.Text = string.format(if deroule.premiere then Textes.finPremiere else Textes.finRejouee, deroule.niveau)
		message.TextColor3 = if deroule.premiere then Style.COULEURS.argent else Style.COULEURS.texte
	else
		message.Text = Textes.finDefaiteInfo
		message.TextColor3 = Style.COULEURS.texte
	end
	local valeurs = { deroule.gains.argent, deroule.gains.trophees, deroule.gains.pieces }
	for rang, c in cases do
		c.racine.Visible = victoire
		c.valeur.Text = "+" .. Nombres.abreger(math.floor(valeurs[rang]))
	end
	Fenetre.ouvrir(f, continuer.racine)
	if victoire then
		for rang, c in cases do
			task.delay(0.1 * rang, function()
				if f.ouvert then
					Style.pop(c.echelle, 0.2)
				end
			end)
		end
	end
end

function FinCombat.cacher()
	if fenetre then
		Fenetre.cacher(fenetre)
	end
end

function FinCombat.estOuvert(): boolean
	return fenetre ~= nil and fenetre.ouvert
end

function FinCombat.detruire()
	for _, connexion in connexions do
		connexion:Disconnect()
	end
	table.clear(connexions)
	if fenetre then
		Fenetre.detruire(fenetre)
	end
	fenetre, message, info, rangeeGains, rangeeActions, ameliorer, continuer = nil, nil, nil, nil, nil, nil, nil
	table.clear(cases)
	surAmeliorer, surFermer = nil, nil
end

return FinCombat
