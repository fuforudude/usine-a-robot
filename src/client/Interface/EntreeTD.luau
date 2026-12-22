--!strict
-- Écran d'entrée du tower defense (spec 2026-12-22-tower-defense) : à gauche Solo ou Coop, la carte (fermée tant que la
-- précédente n'est pas finie), le mode infini, puis Jouer / Rejoindre ; à droite, jusqu'à 5 types de robots débloqués.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MiseEnPageCombat = require(ReplicatedStorage.Partage.MiseEnPageCombat)
local ProgressionCombat = require(ReplicatedStorage.Partage.ProgressionCombat)
local Reglages = require(ReplicatedStorage.Partage.Reglages)
local VueCombat = require(ReplicatedStorage.Partage.VueCombat)
local VueTowerDefense = require(ReplicatedStorage.Partage.VueTowerDefense)
local BoutonComposant = require(script.Parent.Composants.Bouton)
local Cadre = require(script.Parent.Composants.Cadre)
local CarteRobot = require(script.Parent.Composants.CarteRobot)
local Fenetre = require(script.Parent.Composants.Fenetre)
local Etat = require(script.Parent.Etat)
local Style = require(script.Parent.Style)
local Textes = require(script.Parent.Textes)

local TD = Reglages.TOWER_DEFENSE
-- s : « Jouer » reste grisé jusqu'à la partie, la salle ou un refus ; secours si rien ne vient (le serveur charge le
-- terrain jusqu'à 3 s).
local ATTENTE = 8

local EntreeTD = {}

local fenetre: Fenetre.Fenetre? = nil
local cartesRobots: { [string]: CarteRobot.Carte } = {}
local boutonsCartes: { BoutonComposant.Bouton } = {}
local solo: BoutonComposant.Bouton? = nil
local coop: BoutonComposant.Bouton? = nil
local infini: BoutonComposant.Bouton? = nil
local jouer: BoutonComposant.Bouton? = nil
local compte: TextLabel? = nil
local desabonner: (() -> ())? = nil

local enCoop = false
local carte = 1
local enInfini = false
local equipe: { string } = {}
local enAttente = false
local envoi = 0 -- numéro du dernier envoi, pour son délai de secours
local desabonnerMessage: (() -> ())? = nil

local function rafraichir()
	local etat = Etat.courant()
	if not (etat and fenetre and fenetre.ouvert and solo and coop and infini and jouer and compte) then
		return
	end
	local cartes = etat.towerDefense
	BoutonComposant.colorer(solo, if enCoop then Style.COULEURS.fondClair else Style.COULEURS.violet)
	BoutonComposant.colorer(coop, if enCoop then Style.COULEURS.violet else Style.COULEURS.fondClair)
	for numero, bouton in boutonsCartes do
		local vue = cartes[numero]
		local ouverte = vue ~= nil and vue.ouverte
		local texte = string.format(Textes.tdCarte, numero, TD.cartes[numero].nom)
		if not ouverte then
			texte ..= "\n" .. Textes.tdCarteFermee
		elseif vue.record > 0 then
			texte ..= "\n" .. string.format(Textes.tdRecord, vue.record)
		end
		bouton.texte.Text = texte
		BoutonComposant.activer(bouton, ouverte)
		BoutonComposant.colorer(bouton, if numero == carte then Style.COULEURS.accent else Style.COULEURS.fondClair)
	end
	local choisie = cartes[carte]
	local infiniOuvert = choisie ~= nil and choisie.infini
	enInfini = enInfini and infiniOuvert
	BoutonComposant.activer(infini, infiniOuvert)
	BoutonComposant.colorer(infini, if enInfini then Style.COULEURS.orange else Style.COULEURS.fondClair)
	for robot, vue in cartesRobots do
		local rang = table.find(equipe, robot)
		vue.bouton.racine.Visible = etat.achats[robot] == true
		BoutonComposant.colorer(vue.bouton, if rang then Style.COULEURS.accent else CarteRobot.COULEUR)
		local pastille = vue.rang.Parent :: Frame
		pastille.Visible = rang ~= nil
		vue.rang.Text = if rang then tostring(rang) else ""
		vue.niveau.Text = string.format(Textes.tourNiveau, ProgressionCombat.progression(etat.combat, robot).niveau)
	end
	compte.Text = if #VueCombat.debloques(etat.achats) == 0
		then Textes.tdAucunRobot
		else string.format(Textes.tdEquipe, #equipe, TD.equipeMax)
	jouer.texte.Text = if enCoop then Textes.tdRejoindre else Textes.tdJouer
	BoutonComposant.activer(jouer, not enAttente and VueTowerDefense.peutLancer(equipe, etat.achats, choisie, enInfini))
end

local function bouton(
	parent: Instance,
	nom: string,
	texte: string,
	taille: UDim2,
	ordre: number
): BoutonComposant.Bouton
	local b = BoutonComposant.creer(parent, nom, texte, Style.COULEURS.fondClair, Vector2.new(48, 48))
	b.racine.Size = taille
	b.racine.LayoutOrder = ordre
	return b
end

--- surLancer(carte, infini, equipe, coop) : le joueur a appuyé sur Jouer ou Rejoindre.
function EntreeTD.monter(surLancer: (number, boolean, { string }, boolean) -> ())
	if fenetre then
		return
	end
	local f = Fenetre.creer({
		nom = "EntreeTD",
		ordre = 60,
		titre = Textes.tdTitre,
		couleur = Style.COULEURS.orange,
		taille = function(zoneL: number, zoneH: number): (number, number)
			return MiseEnPageCombat.panneau(zoneL, zoneH, 860, 540)
		end,
	})
	fenetre = f
	local marge = MiseEnPageCombat.MARGE

	local gauche = Instance.new("Frame")
	gauche.Name = "Gauche"
	gauche.BackgroundTransparency = 1
	gauche.Position = UDim2.fromOffset(marge, marge)
	gauche.Size = UDim2.new(0.42, -marge * 2, 1, -marge * 2)
	gauche.Parent = f.contenu
	local choix = Cadre.defilant(gauche, "Choix")
	choix.BackgroundTransparency = 1
	choix.Size = UDim2.new(1, 0, 1, -60)
	local pile = Instance.new("UIListLayout")
	pile.SortOrder = Enum.SortOrder.LayoutOrder
	pile.Padding = UDim.new(0, 6)
	pile.Parent = choix

	local modes = Instance.new("Frame")
	modes.Name = "Modes"
	modes.BackgroundTransparency = 1
	modes.Size = UDim2.new(1, 0, 0, 50)
	modes.LayoutOrder = 1
	local ligne = Instance.new("UIListLayout")
	ligne.FillDirection = Enum.FillDirection.Horizontal
	ligne.Padding = UDim.new(0, 4)
	ligne.SortOrder = Enum.SortOrder.LayoutOrder
	ligne.Parent = modes
	local boutonSolo = bouton(modes, "Solo", Textes.tdSolo, UDim2.new(0.5, -2, 1, 0), 1)
	local boutonCoop = bouton(modes, "Coop", Textes.tdCoop, UDim2.new(0.5, -2, 1, 0), 2)
	modes.Parent = choix
	boutonSolo.racine.Activated:Connect(function()
		enCoop = false
		rafraichir()
	end)
	boutonCoop.racine.Activated:Connect(function()
		enCoop = true
		rafraichir()
	end)
	solo, coop = boutonSolo, boutonCoop

	for numero in TD.cartes do
		local b = bouton(choix, `Carte{numero}`, "", UDim2.new(1, 0, 0, 56), 1 + numero)
		b.racine.Activated:Connect(function()
			carte = numero
			rafraichir()
		end)
		boutonsCartes[numero] = b
	end
	local boutonInfini = bouton(choix, "Infini", Textes.tdInfini, UDim2.new(1, 0, 0, 50), 10)
	boutonInfini.racine.Activated:Connect(function()
		enInfini = not enInfini
		rafraichir()
	end)
	infini = boutonInfini

	local boutonJouer = bouton(gauche, "Jouer", Textes.tdJouer, UDim2.new(1, 0, 0, 54), 1)
	boutonJouer.racine.AnchorPoint = Vector2.new(0, 1)
	boutonJouer.racine.Position = UDim2.fromScale(0, 1)
	BoutonComposant.colorer(boutonJouer, Style.COULEURS.accent)
	boutonJouer.racine.Activated:Connect(function()
		enAttente = true
		envoi += 1
		local numero = envoi
		surLancer(carte, enInfini, table.clone(equipe), enCoop)
		rafraichir()
		task.delay(ATTENTE, function()
			if numero == envoi then
				enAttente = false
				rafraichir()
			end
		end)
	end)
	jouer = boutonJouer

	local droite = Instance.new("Frame")
	droite.Name = "Droite"
	droite.BackgroundTransparency = 1
	droite.Position = UDim2.new(0.42, 0, 0, marge)
	droite.Size = UDim2.new(0.58, -marge, 1, -marge * 2)
	droite.Parent = f.contenu
	local titre = Style.texte(droite, "Equipe", "", { gras = true, tailleMin = 12, tailleMax = 18 })
	titre.Size = UDim2.new(1, 0, 0, 22)
	compte = titre
	local robots = Cadre.defilant(droite, "Robots")
	robots.Position = UDim2.fromOffset(0, 26)
	robots.Size = UDim2.new(1, 0, 1, -26)
	local grille = Instance.new("UIGridLayout")
	grille.CellSize = UDim2.new(1 / 3, -4, 0, 112)
	grille.CellPadding = UDim2.fromOffset(4, 4)
	grille.SortOrder = Enum.SortOrder.LayoutOrder
	grille.Parent = robots
	for ordre, robot in VueCombat.ordre() do
		local vue = CarteRobot.creer(robots, robot, ordre)
		vue.bouton.racine.Activated:Connect(function()
			equipe = VueTowerDefense.basculer(equipe, robot)
			BoutonComposant.pulser(vue.bouton)
			rafraichir()
		end)
		cartesRobots[robot] = vue
	end

	desabonner = Etat.surEtat(function()
		rafraichir()
	end)
	desabonnerMessage = Etat.surMessage(function(_texte, genre)
		if genre == "erreur" then -- refus du serveur
			enAttente = false
			rafraichir()
		end
	end)
end

function EntreeTD.afficher()
	local f, etat = fenetre, Etat.courant()
	if not (f and etat) or f.ouvert then
		return
	end
	equipe = VueTowerDefense.equipeDepart(equipe, etat.achats)
	Fenetre.ouvrir(f, jouer and jouer.racine)
	rafraichir()
end

function EntreeTD.cacher()
	enAttente = false -- la partie ou la salle est là
	if fenetre then
		Fenetre.cacher(fenetre)
	end
end

--- L'équipe choisie (pour « Jouer en solo » depuis la salle d'attente).
function EntreeTD.equipe(): { string }
	return table.clone(equipe)
end

function EntreeTD.detruire()
	if desabonner then
		desabonner()
		desabonner = nil
	end
	if desabonnerMessage then
		desabonnerMessage()
		desabonnerMessage = nil
	end
	enAttente = false
	if fenetre then
		Fenetre.detruire(fenetre) -- les boutons, et leurs connexions, disparaissent avec elle
	end
	fenetre, solo, coop, infini, jouer, compte = nil, nil, nil, nil, nil, nil
	table.clear(cartesRobots)
	table.clear(boutonsCartes)
end

return EntreeTD
