--!strict
-- Choix de l'équipe et de l'étape d'un combat tour par tour (spec 2026-12-18-v3-combat-tour-par-tour), ouvert par
-- l'invite de l'arène. À gauche : l'équipe (3 places) et les robots débloqués, chacun avec son rôle et son niveau ; à
-- droite : les 3 chapitres (un chapitre fermé reste visible, avec ce qui l'ouvre), leurs 10 étapes (boss à la 10e,
-- gagnées en vert, la jouable en or, les autres grisées), les ennemis de l'étape choisie, puis Améliorer et Combattre.
-- Combattre envoie LancerEtape(equipe, etape) ; le serveur valide et répond par EvenementCombat « debut » (ou un
-- Message d'erreur).
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MiseEnPageCombat = require(ReplicatedStorage.Partage.MiseEnPageCombat)
local ProgressionCombat = require(ReplicatedStorage.Partage.ProgressionCombat)
local Reglages = require(ReplicatedStorage.Partage.Reglages)
local Remotes = require(ReplicatedStorage.Partage.Remotes)
local VueCombat = require(ReplicatedStorage.Partage.VueCombat)
local ApercuRobot = require(script.Parent.Composants.ApercuRobot)
local BoutonComposant = require(script.Parent.Composants.Bouton)
local Fenetre = require(script.Parent.Composants.Fenetre)
local Etat = require(script.Parent.Etat)
local Style = require(script.Parent.Style)
local Textes = require(script.Parent.Textes)

type Carte = { bouton: BoutonComposant.Bouton, rang: TextLabel, niveau: TextLabel }

local ATTENTE = 2 -- s : Combattre grisé après un envoi, le temps que le serveur réponde
local COULEUR_CARTE = Style.COULEURS.fondClair
local COULEUR_CHOISI = Style.COULEURS.accent

local ChoixEquipe = {}

local fenetre: Fenetre.Fenetre? = nil
local cartes: { [string]: Carte } = {}
local places: { BoutonComposant.Bouton } = {}
local onglets: { BoutonComposant.Bouton } = {}
local boutonsEtapes: { [number]: BoutonComposant.Bouton } = {}
local detailTitre: TextLabel? = nil
local detailTexte: TextLabel? = nil
local astuce: TextLabel? = nil
local combattre: BoutonComposant.Bouton? = nil
local remoteLancer: RemoteEvent? = nil
local surAmeliorer: (() -> ())? = nil
local connexions: { RBXScriptConnection } = {}
local desabonner: (() -> ())? = nil

local equipe: { string } = {}
local chapitre = 1
local etape = 1
local enAttente = false

local function combatDe(etat: Etat.EtatJoueur)
	return etat.combat or { etapeMax = 0, pieces = 0, robots = {} }
end

local function niveauDe(etat: Etat.EtatJoueur, robot: string): number
	local progression = combatDe(etat).robots[robot]
	return if progression then progression.niveau else 1
end

local function texteEnnemis(numero: number): string
	local definition = Reglages.COMBAT.etapes[numero]
	if not definition then
		return ""
	end
	local lignes: { string } = {}
	for _, ennemi in definition.ennemis do
		local nom = ApercuRobot.nom(ennemi.robot)
		table.insert(
			lignes,
			string.format(if ennemi.boss then Textes.tourEnnemiBoss else Textes.tourEnnemi, nom, ennemi.niveau)
		)
	end
	return table.concat(lignes, "\n")
end

local function rafraichir()
	local etat = Etat.courant()
	if not (etat and fenetre and fenetre.ouvert) then
		return
	end
	local combat = combatDe(etat)
	-- Robots : visibles une fois débloqués ; la place dans l'équipe en pastille.
	for robot, carte in cartes do
		local rang = table.find(equipe, robot)
		carte.bouton.racine.Visible = etat.achats[robot] == true
		BoutonComposant.colorer(carte.bouton, if rang then COULEUR_CHOISI else COULEUR_CARTE)
		local pastille = carte.rang.Parent :: Frame
		pastille.Visible = rang ~= nil
		carte.rang.Text = if rang then tostring(rang) else ""
		carte.niveau.Text = string.format(Textes.tourNiveau, niveauDe(etat, robot))
	end
	-- Équipe : trois places, l'image du robot ou « + ».
	for rang, place in ipairs(places) do
		local robot = equipe[rang]
		local image = place.face:FindFirstChild("Image")
		if image then
			image:Destroy()
		end
		place.texte.Visible = robot == nil
		if robot then
			local cadre = Instance.new("Frame")
			cadre.Name = "Image"
			cadre.BackgroundTransparency = 1
			cadre.Position = UDim2.fromScale(0.08, 0.06)
			cadre.Size = UDim2.fromScale(0.84, 0.84)
			cadre.ZIndex = 3
			cadre.Parent = place.face
			ApercuRobot.creer(cadre, "Robot", robot).ZIndex = 3
		end
		BoutonComposant.colorer(place, if robot then COULEUR_CHOISI else Style.COULEURS.fond)
	end
	-- Chapitres et étapes.
	local ouverts: { boolean } = {}
	for numero, onglet in ipairs(onglets) do
		ouverts[numero] = ProgressionCombat.chapitreOuvert(numero, etat.achats)
		BoutonComposant.colorer(
			onglet,
			if numero == chapitre
				then Style.COULEURS.violet
				elseif ouverts[numero] then Style.COULEURS.fondClair
				else Style.COULEURS.inactif
		)
	end
	local ouvert = ouverts[chapitre] == true
	for numero, bouton in boutonsEtapes do
		local dansChapitre = Reglages.COMBAT.etapes[numero].chapitre == chapitre
		bouton.racine.Visible = dansChapitre
		if dansChapitre then
			local etatEtape = VueCombat.etatEtape(numero, combat.etapeMax, ouvert)
			local boss = Reglages.COMBAT.etapes[numero].ennemis[1].boss
			local couleur = if etatEtape == "gagnee"
				then Style.COULEURS.accent
				elseif etatEtape == "jouable" then Style.COULEURS.orange
				else Style.COULEURS.inactif
			if boss and etatEtape ~= "fermee" then
				couleur = Style.COULEURS.danger
			end
			BoutonComposant.colorer(bouton, couleur)
			bouton.texte.Text = if boss then Textes.tourBoss else string.format(Textes.tourEtape, numero)
			bouton.trait.Thickness = if numero == etape then 4 else MiseEnPageCombat.ECART - 1
			bouton.trait.Color = if numero == etape then Color3.new(1, 1, 1) else Style.COULEURS.trait
		end
	end
	local etatChoisi = VueCombat.etatEtape(etape, combat.etapeMax, ouvert)
	if detailTitre and detailTexte then
		local boss = Reglages.COMBAT.etapes[etape].ennemis[1].boss
		detailTitre.Text = string.format(if boss then Textes.tourEtapeBoss else Textes.tourEtapeTitre, etape)
		local statut = if not ouvert
			then Textes.tourChapitreFerme
			elseif etatChoisi == "gagnee" then Textes.tourEtapeGagnee
			elseif etatChoisi == "jouable" then Textes.tourEtapeJouable
			else Textes.tourEtapeFermee
		detailTexte.Text = statut .. "\n" .. texteEnnemis(etape)
	end
	local complete = VueCombat.equipeComplete(equipe, etat.achats)
	if astuce then
		astuce.Text = if #VueCombat.debloques(etat.achats) == 0
			then Textes.tourAucunRobot
			elseif complete then Textes.tourEquipe
			else string.format(Textes.tourEquipeManque, Reglages.COMBAT.equipe - #equipe)
	end
	if combattre then
		BoutonComposant.activer(combattre, complete and etatChoisi ~= "fermee" and not enAttente)
	end
end

local function lancer()
	local etat = Etat.courant()
	if not (etat and remoteLancer and not enAttente) then
		return
	end
	local ouvert = ProgressionCombat.chapitreOuvert(chapitre, etat.achats)
	if
		not VueCombat.equipeComplete(equipe, etat.achats)
		or VueCombat.etatEtape(etape, combatDe(etat).etapeMax, ouvert) == "fermee"
	then
		return
	end
	enAttente = true
	remoteLancer:FireServer(table.clone(equipe), etape)
	rafraichir()
	task.delay(ATTENTE, function()
		enAttente = false
		rafraichir()
	end)
end

local function choisirChapitre(numero: number)
	local etat = Etat.courant()
	if not etat then
		return
	end
	chapitre = numero
	etape =
		VueCombat.etapeParDefaut(numero, combatDe(etat).etapeMax, ProgressionCombat.chapitreOuvert(numero, etat.achats))
	rafraichir()
end

local function colonne(parent: Instance, nom: string, x: number, largeur: number): Frame
	local cadre = Instance.new("Frame")
	cadre.Name = nom
	cadre.BackgroundTransparency = 1
	cadre.Position = UDim2.new(x, MiseEnPageCombat.MARGE, 0, MiseEnPageCombat.MARGE)
	cadre.Size = UDim2.new(largeur, -MiseEnPageCombat.MARGE * 2, 1, -MiseEnPageCombat.MARGE * 2)
	cadre.Parent = parent
	return cadre
end

local function defilant(parent: Instance, nom: string): ScrollingFrame
	local zone = Instance.new("ScrollingFrame")
	zone.Name = nom
	zone.BackgroundColor3 = Style.COULEURS.fondSombre
	zone.BackgroundTransparency = 0.45
	zone.BorderSizePixel = 0
	zone.CanvasSize = UDim2.new()
	zone.AutomaticCanvasSize = Enum.AutomaticSize.Y
	zone.ScrollingDirection = Enum.ScrollingDirection.Y
	zone.ScrollBarThickness = MiseEnPageCombat.BARRE
	zone.ScrollBarImageColor3 = Style.COULEURS.texteDiscret
	local coins = Instance.new("UICorner")
	coins.CornerRadius = UDim.new(0, 8)
	coins.Parent = zone
	local marges = Instance.new("UIPadding")
	marges.PaddingTop = UDim.new(0, 4)
	marges.PaddingBottom = UDim.new(0, 4)
	marges.PaddingLeft = UDim.new(0, 4)
	marges.PaddingRight = UDim.new(0, MiseEnPageCombat.BARRE + 2)
	marges.Parent = zone
	zone.Parent = parent
	return zone
end

local function carteRobot(parent: Instance, robot: string, ordre: number): Carte
	local bouton = BoutonComposant.creer(parent, robot, "", COULEUR_CARTE, Vector2.new(64, 64))
	bouton.texte.Visible = false
	bouton.racine.LayoutOrder = ordre
	local image = Instance.new("Frame")
	image.Name = "Image"
	image.BackgroundColor3 = Style.COULEURS.fondSombre
	image.BackgroundTransparency = 0.5
	image.Position = UDim2.fromScale(0.07, 0.06)
	image.Size = UDim2.fromScale(0.86, 0.52)
	image.ZIndex = 3
	local coins = Instance.new("UICorner")
	coins.CornerRadius = UDim.new(0, 8)
	coins.Parent = image
	image.Parent = bouton.face
	ApercuRobot.creer(image, "Robot", robot).ZIndex = 4
	local nom = Style.texte(bouton.face, "Nom", ApercuRobot.nom(robot), {
		gras = true,
		contour = 1.5,
		tailleMin = MiseEnPageCombat.TEXTE_MIN,
		tailleMax = 13,
	})
	nom.Position = UDim2.fromScale(0.04, 0.6)
	nom.Size = UDim2.fromScale(0.92, 0.2)
	nom.ZIndex = 4
	local role = ApercuRobot.pastilleRole(bouton.face, robot)
	role.Position = UDim2.fromScale(0.04, 0.8)
	role.Size = UDim2.fromScale(0.5, 0.15)
	role.ZIndex = 5
	for _, enfant in role:GetDescendants() do
		if enfant:IsA("GuiObject") then
			enfant.ZIndex = 6
		end
	end
	local niveau = Style.texte(bouton.face, "Niveau", "", {
		titre = true,
		contour = 1.5,
		couleur = Style.COULEURS.argent,
		tailleMin = MiseEnPageCombat.TEXTE_MIN,
		tailleMax = 13,
		alignement = Enum.TextXAlignment.Right,
	})
	niveau.Position = UDim2.fromScale(0.5, 0.8)
	niveau.Size = UDim2.fromScale(0.46, 0.15)
	niveau.ZIndex = 5
	-- Place dans l'équipe (1, 2, 3), en haut à droite.
	local pastille = Instance.new("Frame")
	pastille.Name = "Place"
	pastille.AnchorPoint = Vector2.new(1, 0)
	pastille.Position = UDim2.fromScale(0.97, 0.03)
	pastille.Size = UDim2.fromScale(0.26, 0.2)
	pastille.BackgroundColor3 = Style.COULEURS.argent
	pastille.BorderSizePixel = 0
	pastille.Visible = false
	pastille.ZIndex = 6
	local rond = Instance.new("UICorner")
	rond.CornerRadius = UDim.new(0.5, 0)
	rond.Parent = pastille
	Style.contour(pastille, 1.5)
	local rang = Style.texte(pastille, "Rang", "", { titre = true, contour = 1.5, tailleMin = 10, tailleMax = 16 })
	rang.ZIndex = 7
	pastille.Parent = bouton.face
	return { bouton = bouton, rang = rang, niveau = niveau }
end

function ChoixEquipe.monter()
	if fenetre then
		return
	end
	local f = Fenetre.creer({
		nom = "ChoixEquipe",
		ordre = 60,
		titre = Textes.tourChoixTitre,
		couleur = Style.COULEURS.violet,
		taille = function(zoneL: number, zoneH: number): (number, number)
			return MiseEnPageCombat.panneau(zoneL, zoneH, 860, 540)
		end,
	})
	fenetre = f
	local contenu = f.contenu

	-- Gauche : l'équipe, puis les robots.
	local gauche = colonne(contenu, "Gauche", 0, 0.54)
	local rangeeEquipe = Instance.new("Frame")
	rangeeEquipe.Name = "Equipe"
	rangeeEquipe.BackgroundTransparency = 1
	rangeeEquipe.Size = UDim2.new(1, 0, 0, 64)
	local listeEquipe = Instance.new("UIListLayout")
	listeEquipe.FillDirection = Enum.FillDirection.Horizontal
	listeEquipe.VerticalAlignment = Enum.VerticalAlignment.Center
	listeEquipe.Padding = UDim.new(0, 6)
	listeEquipe.SortOrder = Enum.SortOrder.LayoutOrder
	listeEquipe.Parent = rangeeEquipe
	for rang = 1, Reglages.COMBAT.equipe do
		local place = BoutonComposant.creer(rangeeEquipe, `Place{rang}`, "+", Style.COULEURS.fond, Vector2.new(56, 56))
		place.racine.Size = UDim2.fromOffset(60, 60)
		place.racine.LayoutOrder = rang
		table.insert(
			connexions,
			place.racine.Activated:Connect(function()
				local robot = equipe[rang]
				if robot then
					equipe = VueCombat.basculer(equipe, robot)
					rafraichir()
				end
			end)
		)
		table.insert(places, place)
	end
	local texteAstuce = Style.texte(rangeeEquipe, "Astuce", "", {
		gras = true,
		couleur = Style.COULEURS.texteDiscret,
		tailleMin = MiseEnPageCombat.TEXTE_MIN,
		tailleMax = 15,
		alignement = Enum.TextXAlignment.Left,
	})
	texteAstuce.Size = UDim2.new(1, -3 * 66, 1, 0)
	texteAstuce.LayoutOrder = 10
	astuce = texteAstuce
	rangeeEquipe.Parent = gauche

	local robots = defilant(gauche, "Robots")
	robots.Position = UDim2.fromOffset(0, 70)
	robots.Size = UDim2.new(1, 0, 1, -70)
	local grille = Instance.new("UIGridLayout")
	grille.CellSize = UDim2.new(1 / 3, -4, 0, 112)
	grille.CellPadding = UDim2.fromOffset(4, 4)
	grille.SortOrder = Enum.SortOrder.LayoutOrder
	grille.Parent = robots
	for ordre, robot in VueCombat.ordre() do
		local carte = carteRobot(robots, robot, ordre)
		table.insert(
			connexions,
			carte.bouton.racine.Activated:Connect(function()
				equipe = VueCombat.basculer(equipe, robot)
				BoutonComposant.pulser(carte.bouton)
				rafraichir()
			end)
		)
		cartes[robot] = carte
	end

	-- Droite : chapitres, étapes, détail (défilant au besoin), puis les actions, toujours visibles.
	local droite = colonne(contenu, "Droite", 0.54, 0.46)
	local haut = defilant(droite, "Etapes")
	haut.BackgroundTransparency = 1
	haut.Size = UDim2.new(1, 0, 1, -60)
	local pile = Instance.new("UIListLayout")
	pile.SortOrder = Enum.SortOrder.LayoutOrder
	pile.Padding = UDim.new(0, 6)
	pile.Parent = haut

	local rangeeOnglets = Instance.new("Frame")
	rangeeOnglets.Name = "Chapitres"
	rangeeOnglets.BackgroundTransparency = 1
	rangeeOnglets.Size = UDim2.new(1, 0, 0, 50)
	rangeeOnglets.LayoutOrder = 1
	local listeOnglets = Instance.new("UIListLayout")
	listeOnglets.FillDirection = Enum.FillDirection.Horizontal
	listeOnglets.Padding = UDim.new(0, 4)
	listeOnglets.SortOrder = Enum.SortOrder.LayoutOrder
	listeOnglets.Parent = rangeeOnglets
	for numero = 1, VueCombat.chapitres() do
		local onglet = BoutonComposant.creer(
			rangeeOnglets,
			`Chapitre{numero}`,
			string.format(Textes.tourChapitre, numero),
			Style.COULEURS.fondClair,
			Vector2.new(48, 48)
		)
		onglet.racine.Size = UDim2.new(1 / 3, -3, 1, 0)
		onglet.racine.LayoutOrder = numero
		table.insert(
			connexions,
			onglet.racine.Activated:Connect(function()
				choisirChapitre(numero)
			end)
		)
		table.insert(onglets, onglet)
	end
	rangeeOnglets.Parent = haut

	local etapes = Instance.new("Frame")
	etapes.Name = "Grille"
	etapes.BackgroundTransparency = 1
	etapes.Size = UDim2.new(1, 0, 0, 0)
	etapes.AutomaticSize = Enum.AutomaticSize.Y
	etapes.LayoutOrder = 2
	local grilleEtape = Instance.new("UIGridLayout")
	grilleEtape.CellSize = UDim2.new(0.2, -4, 0, 48)
	grilleEtape.CellPadding = UDim2.fromOffset(4, 4)
	grilleEtape.SortOrder = Enum.SortOrder.LayoutOrder
	grilleEtape.Parent = etapes
	for numero in Reglages.COMBAT.etapes do
		local bouton = BoutonComposant.creer(
			etapes,
			`Etape{numero}`,
			tostring(numero),
			Style.COULEURS.inactif,
			Vector2.new(48, 48)
		)
		bouton.racine.LayoutOrder = numero
		table.insert(
			connexions,
			bouton.racine.Activated:Connect(function()
				etape = numero
				rafraichir()
			end)
		)
		boutonsEtapes[numero] = bouton
	end
	etapes.Parent = haut

	local detail = Instance.new("Frame")
	detail.Name = "Detail"
	detail.BackgroundColor3 = Style.COULEURS.fondSombre
	detail.BackgroundTransparency = 0.4
	detail.Size = UDim2.new(1, 0, 0, 104)
	detail.LayoutOrder = 3
	local coinsDetail = Instance.new("UICorner")
	coinsDetail.CornerRadius = UDim.new(0, 8)
	coinsDetail.Parent = detail
	local titre = Style.texte(detail, "Titre", "", {
		titre = true,
		contour = 1.5,
		tailleMin = 12,
		tailleMax = 18,
		alignement = Enum.TextXAlignment.Left,
	})
	titre.Position = UDim2.new(0, 8, 0, 4)
	titre.Size = UDim2.new(1, -16, 0, 22)
	local texte = Style.texte(detail, "Ennemis", "", {
		couleur = Style.COULEURS.texteDiscret,
		tailleMin = MiseEnPageCombat.TEXTE_MIN,
		tailleMax = 14,
		alignement = Enum.TextXAlignment.Left,
	})
	texte.TextYAlignment = Enum.TextYAlignment.Top
	texte.Position = UDim2.new(0, 8, 0, 28)
	texte.Size = UDim2.new(1, -16, 1, -32)
	detail.Parent = haut
	detailTitre, detailTexte = titre, texte

	local actions = Instance.new("Frame")
	actions.Name = "Actions"
	actions.AnchorPoint = Vector2.new(0, 1)
	actions.BackgroundTransparency = 1
	actions.Position = UDim2.fromScale(0, 1)
	actions.Size = UDim2.new(1, 0, 0, 54)
	local listeActions = Instance.new("UIListLayout")
	listeActions.FillDirection = Enum.FillDirection.Horizontal
	listeActions.HorizontalAlignment = Enum.HorizontalAlignment.Right
	listeActions.Padding = UDim.new(0, 6)
	listeActions.SortOrder = Enum.SortOrder.LayoutOrder
	listeActions.Parent = actions
	local boutonAmeliorer = BoutonComposant.creer(actions, "Ameliorer", Textes.tourAmeliorer, Style.COULEURS.info)
	boutonAmeliorer.racine.Size = UDim2.new(0.42, -3, 1, 0)
	boutonAmeliorer.racine.LayoutOrder = 1
	local boutonCombattre = BoutonComposant.creer(actions, "Combattre", Textes.tourLancer, Style.COULEURS.accent)
	boutonCombattre.racine.Size = UDim2.new(0.58, -3, 1, 0)
	boutonCombattre.racine.LayoutOrder = 2
	actions.Parent = droite
	combattre = boutonCombattre
	table.insert(connexions, boutonCombattre.racine.Activated:Connect(lancer))
	table.insert(
		connexions,
		boutonAmeliorer.racine.Activated:Connect(function()
			if surAmeliorer then
				surAmeliorer()
			end
		end)
	)

	desabonner = Etat.surEtat(function()
		rafraichir()
	end)
	task.spawn(function()
		local ok, remote = pcall(function()
			return Remotes.obtenir("LancerEtape")
		end)
		if ok then
			remoteLancer = remote
		else
			warn(`[ChoixEquipe] remote LancerEtape introuvable : {remote}`)
		end
	end)
end

function ChoixEquipe.surAmeliorer(fonction: (() -> ())?)
	surAmeliorer = fonction
end

--- Ouvre l'écran : l'équipe précédente (ou les derniers robots débloqués), le chapitre de l'étape à gagner.
function ChoixEquipe.afficher()
	local f = fenetre
	local etat = Etat.courant()
	if not (f and etat) or f.ouvert then
		return
	end
	local combat = combatDe(etat)
	equipe = VueCombat.equipeDepart(equipe, etat.achats)
	local suivante = math.min(combat.etapeMax + 1, #Reglages.COMBAT.etapes)
	chapitre = Reglages.COMBAT.etapes[suivante].chapitre
	etape = VueCombat.etapeParDefaut(chapitre, combat.etapeMax, ProgressionCombat.chapitreOuvert(chapitre, etat.achats))
	enAttente = false
	Fenetre.ouvrir(f, combattre and combattre.racine)
	rafraichir()
end

function ChoixEquipe.cacher()
	if fenetre then
		Fenetre.cacher(fenetre)
	end
end

function ChoixEquipe.estOuvert(): boolean
	return fenetre ~= nil and fenetre.ouvert
end

function ChoixEquipe.detruire()
	if desabonner then
		desabonner()
		desabonner = nil
	end
	for _, connexion in connexions do
		connexion:Disconnect()
	end
	table.clear(connexions)
	if fenetre then
		Fenetre.detruire(fenetre)
	end
	fenetre, detailTitre, detailTexte, astuce, combattre = nil, nil, nil, nil, nil
	table.clear(cartes)
	table.clear(places)
	table.clear(onglets)
	table.clear(boutonsEtapes)
	remoteLancer, surAmeliorer = nil, nil
end

return ChoixEquipe
