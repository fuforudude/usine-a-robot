--!strict
-- Écran de fin d'un combat tour par tour (spec 2026-12-18-v3-combat-tour-par-tour), sur place, au-dessus de l'arène :
-- victoire ou défaite, l'XP gagnée par chaque robot engagé (et son niveau s'il a monté), les pièces de combat et le
-- petit bonus d'argent. Deux choix : « Combat suivant » (l'étape suivante, ou « Réessayer » la même après une défaite)
-- et « Retour à l'usine ». Les gains sont déjà crédités par le serveur : on ne fait que les montrer.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MiseEnPageCombat = require(ReplicatedStorage.Partage.MiseEnPageCombat)
local MoteurCombat = require(ReplicatedStorage.Partage.MoteurCombat)
local Nombres = require(ReplicatedStorage.Partage.Nombres)
local ApercuRobot = require(script.Parent.Composants.ApercuRobot)
local BoutonComposant = require(script.Parent.Composants.Bouton)
local Fenetre = require(script.Parent.Composants.Fenetre)
local Icones = require(script.Parent.Composants.Icones)
local Style = require(script.Parent.Style)
local Textes = require(script.Parent.Textes)

type Fin = { etape: number, victoire: boolean, abandon: boolean, gains: MoteurCombat.Gains, etapeSuivante: number? }

local ATTENTE = 2 -- s : boutons grisés après un clic (le temps que le serveur réponde)

local FinTour = {}

local fenetre: Fenetre.Fenetre? = nil
local message: TextLabel? = nil
local rangee: Frame? = nil
local gains: Frame? = nil
local textePieces: TextLabel? = nil
local texteArgent: TextLabel? = nil
local suivant: BoutonComposant.Bouton? = nil
local retour: BoutonComposant.Bouton? = nil
local etapeSuivante: number? = nil
local surSuivant: ((number) -> ())? = nil
local surRetour: (() -> ())? = nil
local connexions: { RBXScriptConnection } = {}

local function bloc(parent: Instance, nom: string, hauteur: number, ordre: number): Frame
	local cadre = Instance.new("Frame")
	cadre.Name = nom
	cadre.BackgroundTransparency = 1
	cadre.Size = UDim2.fromScale(1, hauteur)
	cadre.LayoutOrder = ordre
	cadre.Parent = parent
	return cadre
end

local function rangeeHorizontale(parent: Instance, ecart: number): UIListLayout
	local liste = Instance.new("UIListLayout")
	liste.FillDirection = Enum.FillDirection.Horizontal
	liste.HorizontalAlignment = Enum.HorizontalAlignment.Center
	liste.VerticalAlignment = Enum.VerticalAlignment.Center
	liste.Padding = UDim.new(0, ecart)
	liste.SortOrder = Enum.SortOrder.LayoutOrder
	liste.Parent = parent
	return liste
end

--- Une carte par robot engagé : image, nom, XP gagnée, niveau passé s'il a monté.
function FinTour.carteRobot(
	parent: Instance,
	robot: string,
	rang: number,
	xp: number,
	niveaux: { avant: number, apres: number }?
)
	local carte = Instance.new("Frame")
	carte.Name = robot
	carte.LayoutOrder = rang
	carte.Size = UDim2.fromScale(0.3, 1)
	carte.BackgroundColor3 = Style.COULEURS.fondSombre
	carte.BackgroundTransparency = 0.35
	carte.BorderSizePixel = 0
	local coins = Instance.new("UICorner")
	coins.CornerRadius = UDim.new(0, 10)
	coins.Parent = carte
	Style.contour(carte, 2, ApercuRobot.COULEURS_ROLE[ApercuRobot.role(robot) or "tank"])
	local image = Instance.new("Frame")
	image.BackgroundTransparency = 1
	image.Position = UDim2.fromScale(0.05, 0.03)
	image.Size = UDim2.fromScale(0.9, 0.5)
	image.Parent = carte
	ApercuRobot.creer(image, "Image", robot)
	local nom =
		Style.texte(carte, "Nom", ApercuRobot.nom(robot), { gras = true, contour = 1, tailleMin = 10, tailleMax = 15 })
	nom.Position = UDim2.fromScale(0.04, 0.53)
	nom.Size = UDim2.fromScale(0.92, 0.17)
	local gain = Style.texte(carte, "Xp", string.format(Textes.tourXp, xp), {
		titre = true,
		contour = 1.5,
		couleur = Style.COULEURS.info,
		tailleMin = 11,
		tailleMax = 18,
	})
	gain.Position = UDim2.fromScale(0.04, 0.7)
	gain.Size = UDim2.fromScale(0.92, 0.14)
	if niveaux then
		local monte = Style.texte(carte, "Niveau", string.format(Textes.tourMonte, niveaux.avant, niveaux.apres), {
			titre = true,
			contour = 1.5,
			couleur = Style.COULEURS.argent,
			tailleMin = 10,
			tailleMax = 16,
		})
		monte.Position = UDim2.fromScale(0.04, 0.84)
		monte.Size = UDim2.fromScale(0.92, 0.14)
	end
	carte.Parent = parent
end

local function gain(parent: Instance, nom: string, couleur: Color3?, ordre: number): TextLabel
	local cadre = Instance.new("Frame")
	cadre.Name = nom
	cadre.LayoutOrder = ordre
	cadre.BackgroundTransparency = 1
	cadre.Size = UDim2.fromScale(0.3, 1)
	rangeeHorizontale(cadre, 6)
	local icone = Icones.piece(cadre, "Icone", couleur)
	Icones.dimensionner(icone, 0.8)
	icone.LayoutOrder = 1
	local texte = Style.texte(cadre, "Valeur", "", {
		titre = true,
		contour = 2,
		couleur = couleur or Style.COULEURS.argent,
		tailleMin = 14,
		tailleMax = 30,
		alignement = Enum.TextXAlignment.Left,
	})
	texte.Size = UDim2.fromScale(0.6, 1)
	texte.LayoutOrder = 2
	cadre.Parent = parent
	return texte
end

local function attendre()
	for _, bouton in { suivant, retour } do
		if bouton then
			BoutonComposant.activer(bouton, false)
		end
	end
	task.delay(ATTENTE, function()
		if retour then
			BoutonComposant.activer(retour, true)
		end
		if suivant then
			BoutonComposant.activer(suivant, etapeSuivante ~= nil)
		end
	end)
end

function FinTour.monter()
	if fenetre then
		return
	end
	local f = Fenetre.creer({
		nom = "FinTour",
		ordre = 62,
		titre = Textes.tourVictoire,
		couleur = Style.COULEURS.accent,
		taille = function(zoneL: number, zoneH: number): (number, number)
			return MiseEnPageCombat.panneau(zoneL, zoneH, 560, 420)
		end,
		surFermer = function()
			if surRetour then
				surRetour()
			end
		end,
	})
	fenetre = f
	local contenu = f.contenu
	local marges = Instance.new("UIPadding")
	for _, cote in { "PaddingLeft", "PaddingRight", "PaddingTop", "PaddingBottom" } do
		(marges :: any)[cote] = UDim.new(0, MiseEnPageCombat.MARGE + 2)
	end
	marges.Parent = contenu
	local pile = Instance.new("UIListLayout")
	pile.SortOrder = Enum.SortOrder.LayoutOrder
	pile.HorizontalAlignment = Enum.HorizontalAlignment.Center
	pile.Padding = UDim.new(0.02, 0)
	pile.Parent = contenu

	message =
		Style.texte(bloc(contenu, "Message", 0.13, 1), "Texte", "", { gras = true, tailleMin = 12, tailleMax = 22 })
	local robots = bloc(contenu, "Robots", 0.44, 2)
	rangeeHorizontale(robots, 8)
	rangee = robots
	local cadreGains = bloc(contenu, "Gains", 0.14, 3)
	rangeeHorizontale(cadreGains, 16)
	textePieces = gain(cadreGains, "Pieces", Style.COULEURS.violet, 1)
	texteArgent = gain(cadreGains, "Argent", nil, 2)
	gains = cadreGains

	local actions = bloc(contenu, "Actions", 0.2, 4)
	rangeeHorizontale(actions, 12)
	local boutonRetour = BoutonComposant.creer(actions, "Retour", Textes.tourRetourUsine, Style.COULEURS.fondClair)
	boutonRetour.racine.Size = UDim2.fromScale(0.44, 1)
	boutonRetour.racine.LayoutOrder = 1
	local boutonSuivant = BoutonComposant.creer(actions, "Suivant", Textes.tourSuivant, Style.COULEURS.accent)
	boutonSuivant.racine.Size = UDim2.fromScale(0.44, 1)
	boutonSuivant.racine.LayoutOrder = 2
	suivant, retour = boutonSuivant, boutonRetour
	table.insert(
		connexions,
		boutonSuivant.racine.Activated:Connect(function()
			local etape = etapeSuivante
			if etape and surSuivant then
				attendre()
				surSuivant(etape)
			end
		end)
	)
	table.insert(
		connexions,
		boutonRetour.racine.Activated:Connect(function()
			if surRetour then
				surRetour()
			end
		end)
	)
end

--- Ce que font les deux boutons : `suivant(etape)` relance une étape, `retourUsine()` ramène à l'usine.
function FinTour.brancher(suivantFn: (number) -> (), retourFn: () -> ())
	surSuivant, surRetour = suivantFn, retourFn
end

--- Montre le résultat de l'événement « fin », pour l'équipe engagée.
function FinTour.afficher(ev: Fin, equipe: { string })
	local f = fenetre
	if not (f and rangee and gains and message and textePieces and texteArgent and suivant and retour) then
		return
	end
	local victoire = ev.victoire
	Fenetre.titrer(
		f,
		if victoire then Textes.tourVictoire else Textes.tourDefaite,
		if victoire then Style.COULEURS.accent else Style.COULEURS.danger
	)
	message.Text = if not victoire
		then Textes.tourDefaiteInfo
		elseif ev.gains.premiere then string.format(Textes.tourPremiere, ev.etape)
		else string.format(Textes.tourRejouee, ev.etape)
	for _, enfant in rangee:GetChildren() do
		if enfant:IsA("Frame") then
			enfant:Destroy()
		end
	end
	for rang, robot in equipe do
		FinTour.carteRobot(rangee, robot, rang, ev.gains.xp, ev.gains.niveaux[robot])
	end
	rangee.Visible = victoire
	gains.Visible = victoire
	textePieces.Text = string.format(Textes.tourGainPieces, ev.gains.pieces)
	texteArgent.Text = string.format(Textes.tourGainArgent, Nombres.abreger(ev.gains.argent, 0))
	local argent = texteArgent.Parent :: Frame
	argent.Visible = ev.gains.argent > 0
	etapeSuivante = ev.etapeSuivante
	suivant.texte.Text = if ev.etapeSuivante == ev.etape then Textes.tourReessayer else Textes.tourSuivant
	BoutonComposant.activer(suivant, etapeSuivante ~= nil)
	BoutonComposant.activer(retour, true)
	Fenetre.ouvrir(f, if etapeSuivante then suivant.racine else retour.racine)
	BoutonComposant.pulser(if etapeSuivante then suivant else retour)
end

function FinTour.cacher()
	if fenetre then
		Fenetre.cacher(fenetre)
	end
end

function FinTour.estOuvert(): boolean
	return fenetre ~= nil and fenetre.ouvert
end

function FinTour.detruire()
	for _, connexion in connexions do
		connexion:Disconnect()
	end
	table.clear(connexions)
	if fenetre then
		Fenetre.detruire(fenetre)
	end
	fenetre, message, rangee, gains, textePieces, texteArgent, suivant, retour = nil, nil, nil, nil, nil, nil, nil, nil
	surSuivant, surRetour, etapeSuivante = nil, nil, nil
end

return FinTour
