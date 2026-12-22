--!strict
-- Fin d'une partie de tower defense : vagues réussies, XP et niveaux de chaque robot, pièces de combat, carte ouverte ou
-- record battu, puis « Rejouer » ou « Retour à l'usine ». Les gains sont déjà crédités par le serveur. Après un départ en
-- cours de partie (le joueur est déjà à l'usine), un seul bouton « Fermer », qui ne demande rien au serveur.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MiseEnPageCombat = require(ReplicatedStorage.Partage.MiseEnPageCombat)
local Reglages = require(ReplicatedStorage.Partage.Reglages)
local BoutonComposant = require(script.Parent.Composants.Bouton)
local Fenetre = require(script.Parent.Composants.Fenetre)
local Icones = require(script.Parent.Composants.Icones)
local FinTour = require(script.Parent.FinTour)
local Style = require(script.Parent.Style)
local Textes = require(script.Parent.Textes)

local ATTENTE = 2 -- s : boutons grisés après « Rejouer »

local FinTD = {}

local fenetre: Fenetre.Fenetre? = nil
local message: TextLabel? = nil
local robots: Frame? = nil
local pieces: TextLabel? = nil
local rejouer: BoutonComposant.Bouton? = nil
local retour: BoutonComposant.Bouton? = nil
local quittee = false -- écran d'un départ

local function bloc(parent: Instance, nom: string, hauteur: number, ordre: number): Frame
	local cadre = Instance.new("Frame")
	cadre.Name = nom
	cadre.BackgroundTransparency = 1
	cadre.Size = UDim2.fromScale(1, hauteur)
	cadre.LayoutOrder = ordre
	local liste = Instance.new("UIListLayout")
	liste.FillDirection = Enum.FillDirection.Horizontal
	liste.HorizontalAlignment = Enum.HorizontalAlignment.Center
	liste.VerticalAlignment = Enum.VerticalAlignment.Center
	liste.Padding = UDim.new(0, 8)
	liste.SortOrder = Enum.SortOrder.LayoutOrder
	liste.Parent = cadre
	cadre.Parent = parent
	return cadre
end

function FinTD.monter(surRejouer: () -> (), surRetour: () -> ())
	if fenetre then
		return
	end
	local function fermer()
		if quittee then
			FinTD.cacher()
		else
			surRetour()
		end
	end
	local f = Fenetre.creer({
		nom = "FinTD",
		ordre = 62,
		titre = Textes.tdVictoire,
		couleur = Style.COULEURS.accent,
		taille = function(zoneL: number, zoneH: number): (number, number)
			return MiseEnPageCombat.panneau(zoneL, zoneH, 640, 420)
		end,
		surFermer = fermer,
	})
	fenetre = f
	local marges = Instance.new("UIPadding")
	for _, cote in { "PaddingLeft", "PaddingRight", "PaddingTop", "PaddingBottom" } do
		(marges :: any)[cote] = UDim.new(0, MiseEnPageCombat.MARGE + 2)
	end
	marges.Parent = f.contenu
	local pile = Instance.new("UIListLayout")
	pile.SortOrder = Enum.SortOrder.LayoutOrder
	pile.Padding = UDim.new(0.02, 0)
	pile.Parent = f.contenu

	local texte = Style.texte(f.contenu, "Message", "", { gras = true, tailleMin = 12, tailleMax = 20 })
	texte.Size = UDim2.fromScale(1, 0.16)
	texte.LayoutOrder = 1
	message = texte
	robots = bloc(f.contenu, "Robots", 0.42, 2)
	local gains = bloc(f.contenu, "Gains", 0.14, 3)
	local icone = Icones.piece(gains, "Icone", Style.COULEURS.violet)
	Icones.dimensionner(icone, 0.8)
	icone.LayoutOrder = 1
	local total = Style.texte(gains, "Valeur", "", {
		titre = true,
		contour = 2,
		couleur = Style.COULEURS.violet,
		tailleMin = 14,
		tailleMax = 30,
		alignement = Enum.TextXAlignment.Left,
	})
	total.Size = UDim2.fromScale(0.2, 1)
	total.LayoutOrder = 2
	pieces = total

	local actions = bloc(f.contenu, "Actions", 0.2, 4)
	local boutonRetour = BoutonComposant.creer(actions, "Retour", Textes.tourRetourUsine, Style.COULEURS.fondClair)
	boutonRetour.racine.Size = UDim2.fromScale(0.44, 1)
	boutonRetour.racine.LayoutOrder = 1
	local boutonRejouer = BoutonComposant.creer(actions, "Rejouer", Textes.tdRejouer, Style.COULEURS.accent)
	boutonRejouer.racine.Size = UDim2.fromScale(0.44, 1)
	boutonRejouer.racine.LayoutOrder = 2
	rejouer, retour = boutonRejouer, boutonRetour
	boutonRetour.racine.Activated:Connect(fermer)
	boutonRejouer.racine.Activated:Connect(function()
		BoutonComposant.activer(boutonRejouer, false)
		surRejouer()
		task.delay(ATTENTE, function()
			BoutonComposant.activer(boutonRejouer, true)
		end)
	end)
end

--- L'événement « fin » pour l'équipe engagée. parti : le joueur est déjà rentré à l'usine (« Fermer » seul).
function FinTD.afficher(ev: any, equipe: { string }, parti: boolean)
	local f = fenetre
	if not (f and message and robots and pieces and rejouer and retour) then
		return
	end
	quittee = parti
	local victoire = ev.raison == "victoire"
	Fenetre.titrer(
		f,
		if ev.raison == "depart" then Textes.tdQuittee elseif victoire then Textes.tdVictoire else Textes.tdDefaite,
		if ev.raison == "depart"
			then Style.COULEURS.info
			elseif victoire then Style.COULEURS.accent
			else Style.COULEURS.danger
	)
	local lignes = { string.format(Textes.tdVagues, ev.vagues) }
	local ouverte = ev.carteOuverte and Reglages.TOWER_DEFENSE.cartes[ev.carteOuverte]
	if ouverte then
		table.insert(lignes, string.format(Textes.tdCarteOuverte, ouverte.nom))
	end
	if ev.record then
		table.insert(lignes, string.format(Textes.tdRecordBattu, ev.vagues))
	end
	message.Text = table.concat(lignes, "\n")
	for _, enfant in robots:GetChildren() do
		if enfant:IsA("Frame") then
			enfant:Destroy()
		end
	end
	for rang, robot in equipe do
		FinTour.carteRobot(robots, robot, rang, ev.gains.xp, ev.gains.niveaux[robot])
	end
	for _, enfant in robots:GetChildren() do
		if enfant:IsA("Frame") then
			enfant.Size = UDim2.new(0.2, -8, 1, 0) -- jusqu'à 5 robots
		end
	end
	pieces.Text = string.format(Textes.tourGainPieces, ev.gains.pieces)
	BoutonComposant.activer(rejouer, true)
	rejouer.racine.Visible = not quittee
	retour.texte.Text = if quittee then Textes.tdFermer else Textes.tourRetourUsine
	local principal = if quittee then retour else rejouer
	Fenetre.ouvrir(f, principal.racine)
	BoutonComposant.pulser(principal)
end

function FinTD.cacher()
	if fenetre then
		Fenetre.cacher(fenetre)
	end
end

function FinTD.detruire()
	if fenetre then
		Fenetre.detruire(fenetre)
	end
	fenetre, message, robots, pieces, rejouer, retour = nil, nil, nil, nil, nil, nil
end

return FinTD
