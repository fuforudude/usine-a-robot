--!strict
-- Écran de choix du combat, ouvert par le prompt de l'arène : à gauche les robots débloqués (cartes avec leurs statistiques),
-- à droite l'équipe de 3 places (le même robot peut revenir), le niveau (< >, boss signalés), ce que rapporte une victoire,
-- et les boutons Améliorer et Lancer. L'écran n'envoie que l'intention (LancerCombat : équipe et niveau) ; le serveur
-- revalide tout et répond par Combat (ou par un Message d'erreur). Le plan visuel suit les autres écrans : métal peint bleu
-- nuit, bandeau violet, boutons en relief ; les tailles viennent de MiseEnPageCombat.choix.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local EquipeCombat = require(ReplicatedStorage.Partage.EquipeCombat)
local MiseEnPageCombat = require(ReplicatedStorage.Partage.MiseEnPageCombat)
local Nombres = require(ReplicatedStorage.Partage.Nombres)
local Remotes = require(ReplicatedStorage.Partage.Remotes)
local Reglages = require(ReplicatedStorage.Partage.Reglages)
local BoutonComposant = require(script.Parent.Composants.Bouton)
local CarteRobot = require(script.Parent.Composants.CarteRobot)
local Fenetre = require(script.Parent.Composants.Fenetre)
local Etat = require(script.Parent.Etat)
local Style = require(script.Parent.Style)
local Textes = require(script.Parent.Textes)

local DELAI_ATTENTE = 1.5 -- s : le bouton Lancer reste grisé après une demande (le serveur en accepte une par seconde)

local ChoixCombat = {}

local fenetre: Fenetre.Fenetre? = nil
local mesure: MiseEnPageCombat.Choix = MiseEnPageCombat.choix(705, 280)
local equipe: EquipeCombat.Equipe = EquipeCombat.vide()
local initialisee = false
local niveau = 1
local enAttente = false
local remoteLancer: RemoteEvent? = nil
local surAmeliorer: (() -> ())? = nil

local grille: ScrollingFrame? = nil
local disposition: UIGridLayout? = nil
local cartes: { [string]: CarteRobot.Carte } = {}
local places: { BoutonComposant.Bouton } = {}
local vuesPlaces: { [number]: { type: string, objet: GuiObject } } = {}
local rangees: { slots: Frame, niveau: Frame, detail: TextLabel, actions: Frame }? = nil
local precedent: BoutonComposant.Bouton? = nil
local suivant: BoutonComposant.Bouton? = nil
local texteNiveau: TextLabel? = nil
local texteStatut: TextLabel? = nil
local ameliorer: BoutonComposant.Bouton? = nil
local lancer: BoutonComposant.Bouton? = nil
local desabonner: (() -> ())? = nil
local connexions: { RBXScriptConnection } = {}

local COULEUR_CARTE = Style.assombrir(Style.COULEURS.info, 0.35)

--- Texte « Ennemis : 3× Presse à boulons » ou « Ennemis : BOSS Atelier de capteurs ».
local function texteEnnemis(n: number): string
	local morceaux: { string } = {}
	for _, groupe in EquipeCombat.ennemis(n) do
		local nom = CarteRobot.nom(groupe.type)
		if groupe.boss then
			table.insert(morceaux, string.format(Textes.ennemiBoss, nom))
		elseif groupe.nombre > 1 then
			table.insert(morceaux, string.format(Textes.ennemiGroupe, groupe.nombre, nom))
		else
			table.insert(morceaux, nom)
		end
	end
	return string.format(Textes.ennemis, table.concat(morceaux, ", "))
end

--- Remet à jour tout l'écran depuis l'état du joueur (cartes visibles, équipe, niveau, boutons).
local function rafraichir()
	local f = fenetre
	local etat = Etat.courant()
	if not (f and etat and rangees and precedent and suivant and texteNiveau and texteStatut and lancer) then
		return
	end
	local combat = EquipeCombat.combatDe(etat.combat)
	local achats = etat.achats
	if not initialisee then
		initialisee = true
		equipe = EquipeCombat.meilleure(achats)
	else
		equipe = EquipeCombat.valider(equipe, achats)
	end
	niveau = EquipeCombat.deplacerNiveau(niveau, 0, combat)
	local jouable = EquipeCombat.niveaux(combat)
	local dernier = #jouable

	local debloques = EquipeCombat.debloques(achats)
	for type, carte in cartes do
		carte.bouton.racine.Visible = table.find(debloques, type) ~= nil
		local stats = EquipeCombat.statistiques(type, combat)
		if stats then
			CarteRobot.afficherStats(carte, stats)
		end
		CarteRobot.afficherNombre(carte, EquipeCombat.compter(equipe, type))
	end

	for rang, bouton in places do
		local type = equipe.types[rang]
		local actif = equipe.actif == rang
		BoutonComposant.colorer(bouton, if actif then Style.COULEURS.accent else Style.COULEURS.fondClair)
		bouton.texte.Text = if type == "" then Textes.placeVide else ""
		local vue: { type: string, objet: GuiObject }? = vuesPlaces[rang]
		if vue and vue.type ~= type then
			vue.objet:Destroy()
			vuesPlaces[rang] = nil
			vue = nil
		end
		if type ~= "" and not vue then
			local objet = CarteRobot.apercu(bouton.face, "Robot", type)
			objet.Size = UDim2.fromScale(0.84, 0.84)
			objet.Position = UDim2.fromScale(0.08, 0.06)
			objet.ZIndex = 4
			vuesPlaces[rang] = { type = type, objet = objet }
		end
	end

	local info = jouable[niveau]
	texteNiveau.Text = string.format(if info and info.boss then Textes.niveauBoss else Textes.niveau, niveau)
	texteStatut.Text = if niveau > combat.niveauMax then Textes.niveauNouveau else Textes.niveauGagne
	texteStatut.TextColor3 = if niveau > combat.niveauMax then Style.COULEURS.argent else Style.COULEURS.texteDiscret
	BoutonComposant.activer(precedent, niveau > 1)
	BoutonComposant.activer(suivant, niveau < dernier)

	local apercu = EquipeCombat.apercu(niveau, combat, etat.revenu)
	local gains = if apercu.premiere
		then string.format(
			Textes.gainsPremiere,
			Nombres.abreger(apercu.gains.argent),
			apercu.gains.trophees,
			apercu.gains.pieces
		)
		else string.format(Textes.gainsRejouer, apercu.gains.pieces)
	local vides = EquipeCombat.compter(equipe, "")
	local debut = if vides == 0
		then texteEnnemis(niveau)
		elseif vides == Reglages.COMBAT.equipe then Textes.choixAstuce
		else string.format(Textes.choixIncomplete, vides)
	rangees.detail.Text = debut .. "\n" .. gains

	BoutonComposant.activer(lancer, EquipeCombat.peutLancer(equipe, niveau, achats, combat) and not enAttente)
end

local function lancerCombat()
	local etat = Etat.courant()
	if not (etat and lancer and not enAttente) then
		return
	end
	local combat = EquipeCombat.combatDe(etat.combat)
	if not EquipeCombat.peutLancer(equipe, niveau, etat.achats, combat) then
		return
	end
	enAttente = true
	BoutonComposant.activer(lancer, false)
	if remoteLancer then
		remoteLancer:FireServer(table.clone(equipe.types), niveau)
	end
	task.delay(DELAI_ATTENTE, function()
		enAttente = false
		rafraichir()
	end)
end

--- Place les éléments en pixels d'après la mesure (au montage, et quand l'écran change).
local function placer()
	if not (grille and disposition and rangees and precedent and suivant and texteNiveau and ameliorer and lancer) then
		return
	end
	local m = mesure
	local ecart = MiseEnPageCombat.ECART
	grille.Position = UDim2.fromOffset(m.gauche.x, m.gauche.y)
	grille.Size = UDim2.fromOffset(m.gauche.l, m.gauche.h)
	grille.ScrollBarThickness = MiseEnPageCombat.BARRE
	disposition.CellSize = UDim2.fromOffset(m.carte.l, m.carte.h)
	disposition.CellPadding = UDim2.fromOffset(ecart, ecart)

	local y = m.droite.y
	local x, l = m.droite.x, m.droite.l
	rangees.slots.Position = UDim2.fromOffset(x, y)
	rangees.slots.Size = UDim2.fromOffset(l, m.hauteurSlots)
	for _, bouton in places do
		bouton.racine.Size = UDim2.fromOffset(m.slot, m.slot)
	end
	y += m.hauteurSlots + ecart
	rangees.niveau.Position = UDim2.fromOffset(x, y)
	rangees.niveau.Size = UDim2.fromOffset(l, m.hauteurNiveau)
	if precedent and suivant then
		precedent.racine.Size = UDim2.fromOffset(m.fleche, m.hauteurNiveau)
		suivant.racine.Size = UDim2.fromOffset(m.fleche, m.hauteurNiveau)
	end
	local centre = texteNiveau.Parent :: Frame
	centre.Position = UDim2.fromOffset(m.fleche + ecart, 0)
	centre.Size = UDim2.fromOffset(l - 2 * (m.fleche + ecart), m.hauteurNiveau)
	y += m.hauteurNiveau + ecart
	rangees.detail.Position = UDim2.fromOffset(x, y)
	rangees.detail.Size = UDim2.fromOffset(l, m.hauteurDetail)
	y += m.hauteurDetail + ecart
	rangees.actions.Position = UDim2.fromOffset(x, y)
	rangees.actions.Size = UDim2.fromOffset(l, m.hauteurActions)
	ameliorer.racine.Size = UDim2.fromOffset(m.ameliorer, m.hauteurActions)
	lancer.racine.Size = UDim2.fromOffset(m.lancer, m.hauteurActions)
end

--- Crée l'écran (une seule fois), caché jusqu'à afficher().
function ChoixCombat.monter()
	if fenetre then
		return
	end
	local f = Fenetre.creer({
		nom = "ChoixCombat",
		ordre = 60,
		titre = Textes.choixTitre,
		couleur = Style.COULEURS.violet,
		taille = function(zoneL: number, zoneH: number): (number, number)
			mesure = MiseEnPageCombat.choix(zoneL, zoneH)
			return mesure.panneau.l, mesure.panneau.h
		end,
		surTaille = placer,
	})
	fenetre = f
	local contenu = f.contenu

	-- Les robots : une carte par type, visible quand il est débloqué (ordre du catalogue : du plus faible au plus fort).
	local defilant = Instance.new("ScrollingFrame")
	defilant.Name = "Robots"
	defilant.BackgroundColor3 = Style.COULEURS.fondSombre
	defilant.BackgroundTransparency = 0.45
	defilant.BorderSizePixel = 0
	defilant.CanvasSize = UDim2.new()
	defilant.AutomaticCanvasSize = Enum.AutomaticSize.Y
	defilant.ScrollingDirection = Enum.ScrollingDirection.Y
	defilant.ScrollBarImageColor3 = Style.COULEURS.texteDiscret
	defilant.ZIndex = 2
	local coins = Instance.new("UICorner")
	coins.CornerRadius = UDim.new(0, 8)
	coins.Parent = defilant
	local grilleLayout = Instance.new("UIGridLayout")
	grilleLayout.SortOrder = Enum.SortOrder.LayoutOrder
	grilleLayout.Parent = defilant
	for rang, type in EquipeCombat.ordre() do
		local carte = CarteRobot.creer(defilant, type, type, COULEUR_CARTE)
		carte.bouton.racine.LayoutOrder = rang
		table.insert(
			connexions,
			carte.bouton.racine.Activated:Connect(function()
				equipe = EquipeCombat.choisir(equipe, type)
				rafraichir()
				local rangPlace = 1
				for i = 1, Reglages.COMBAT.equipe do
					if equipe.types[i] == type then
						rangPlace = i
					end
				end
				if places[rangPlace] then
					BoutonComposant.pulser(places[rangPlace])
				end
			end)
		)
		cartes[type] = carte
	end
	defilant.Parent = contenu
	grille, disposition = defilant, grilleLayout

	-- L'équipe : trois places, la place active en vert.
	local rangeeSlots = Instance.new("Frame")
	rangeeSlots.Name = "Equipe"
	rangeeSlots.BackgroundTransparency = 1
	local alignement = Instance.new("UIListLayout")
	alignement.FillDirection = Enum.FillDirection.Horizontal
	alignement.HorizontalAlignment = Enum.HorizontalAlignment.Center
	alignement.VerticalAlignment = Enum.VerticalAlignment.Center
	alignement.SortOrder = Enum.SortOrder.LayoutOrder
	alignement.Padding = UDim.new(0, MiseEnPageCombat.ECART)
	alignement.Parent = rangeeSlots
	for rang = 1, Reglages.COMBAT.equipe do
		local place = BoutonComposant.creer(
			rangeeSlots,
			`Place{rang}`,
			Textes.placeVide,
			Style.COULEURS.fondClair,
			Vector2.new(48, 48)
		)
		place.racine.LayoutOrder = rang
		table.insert(
			connexions,
			place.racine.Activated:Connect(function()
				equipe = EquipeCombat.toucherPlace(equipe, rang)
				rafraichir()
			end)
		)
		places[rang] = place
	end
	rangeeSlots.Parent = contenu

	-- Le niveau : < nom du niveau et statut >.
	local rangeeNiveau = Instance.new("Frame")
	rangeeNiveau.Name = "Niveau"
	rangeeNiveau.BackgroundTransparency = 1
	local avant =
		BoutonComposant.creer(rangeeNiveau, "Precedent", Textes.precedent, Style.COULEURS.info, Vector2.new(48, 48))
	avant.racine.AnchorPoint = Vector2.new(0, 0.5)
	avant.racine.Position = UDim2.fromScale(0, 0.5)
	local apres =
		BoutonComposant.creer(rangeeNiveau, "Suivant", Textes.suivant, Style.COULEURS.info, Vector2.new(48, 48))
	apres.racine.AnchorPoint = Vector2.new(1, 0.5)
	apres.racine.Position = UDim2.fromScale(1, 0.5)
	local centre = Instance.new("Frame")
	centre.Name = "Centre"
	centre.BackgroundColor3 = Style.COULEURS.fondSombre
	centre.BackgroundTransparency = 0.45
	centre.BorderSizePixel = 0
	local coinsCentre = Instance.new("UICorner")
	coinsCentre.CornerRadius = UDim.new(0, 8)
	coinsCentre.Parent = centre
	local nomNiveau = Style.texte(centre, "Nom", "", { titre = true, contour = 2, tailleMin = 12, tailleMax = 22 })
	nomNiveau.Size = UDim2.fromScale(1, 0.6)
	local statut = Style.texte(centre, "Statut", "", { gras = true, tailleMin = 9, tailleMax = 14 })
	statut.Position = UDim2.fromScale(0, 0.58)
	statut.Size = UDim2.fromScale(1, 0.38)
	centre.Parent = rangeeNiveau
	rangeeNiveau.Parent = contenu
	precedent, suivant, texteNiveau, texteStatut = avant, apres, nomNiveau, statut
	table.insert(
		connexions,
		avant.racine.Activated:Connect(function()
			local etat = Etat.courant()
			if etat then
				niveau = EquipeCombat.deplacerNiveau(niveau, -1, EquipeCombat.combatDe(etat.combat))
				rafraichir()
			end
		end)
	)
	table.insert(
		connexions,
		apres.racine.Activated:Connect(function()
			local etat = Etat.courant()
			if etat then
				niveau = EquipeCombat.deplacerNiveau(niveau, 1, EquipeCombat.combatDe(etat.combat))
				rafraichir()
			end
		end)
	)

	-- Ce que rapporte une victoire, contre qui, ou ce qui manque pour lancer.
	local detail = Style.texte(
		contenu,
		"Detail",
		"",
		{ couleur = Style.COULEURS.texteDiscret, tailleMin = 9, tailleMax = 14, gras = true }
	)

	-- Les actions : Améliorer (orange) et Lancer (vert, le plus visible).
	local rangeeActions = Instance.new("Frame")
	rangeeActions.Name = "Actions"
	rangeeActions.BackgroundTransparency = 1
	local boutonAmeliorer =
		BoutonComposant.creer(rangeeActions, "Ameliorer", Textes.ameliorer, Style.COULEURS.orange, Vector2.new(96, 48))
	boutonAmeliorer.racine.AnchorPoint = Vector2.new(0, 0.5)
	boutonAmeliorer.racine.Position = UDim2.fromScale(0, 0.5)
	local boutonLancer =
		BoutonComposant.creer(rangeeActions, "Lancer", Textes.lancer, Style.COULEURS.accent, Vector2.new(96, 48))
	boutonLancer.racine.AnchorPoint = Vector2.new(1, 0.5)
	boutonLancer.racine.Position = UDim2.fromScale(1, 0.5)
	rangeeActions.Parent = contenu
	ameliorer, lancer = boutonAmeliorer, boutonLancer
	rangees = { slots = rangeeSlots, niveau = rangeeNiveau, detail = detail, actions = rangeeActions }
	table.insert(connexions, boutonLancer.racine.Activated:Connect(lancerCombat))
	table.insert(
		connexions,
		boutonAmeliorer.racine.Activated:Connect(function()
			if surAmeliorer then
				surAmeliorer()
			end
		end)
	)

	-- Navigation à la manette : de la grille vers les places, le niveau et les boutons, dans l'ordre de lecture.
	task.spawn(function()
		local ok, remote = pcall(function()
			return Remotes.obtenir("LancerCombat")
		end)
		if ok then
			remoteLancer = remote
		else
			warn(`[ChoixCombat] LancerCombat introuvable : {remote}`)
		end
	end)
	placer()
	desabonner = Etat.surEtat(function()
		if f.ouvert then
			rafraichir()
		end
	end)
end

--- Ce que fait le bouton Améliorer (ouvrir l'écran d'amélioration) : donné par Combats.
function ChoixCombat.surAmeliorer(fonction: (() -> ())?)
	surAmeliorer = fonction
end

--- Ouvre l'écran, au niveau à gagner, avec la meilleure équipe la première fois et la dernière équipe ensuite.
function ChoixCombat.afficher()
	local f = fenetre
	local etat = Etat.courant()
	if not (f and etat) or f.ouvert then
		return
	end
	niveau = EquipeCombat.niveauParDefaut(EquipeCombat.combatDe(etat.combat))
	enAttente = false
	Fenetre.ouvrir(f, lancer and lancer.racine)
	rafraichir()
end

function ChoixCombat.cacher()
	if fenetre then
		Fenetre.cacher(fenetre)
	end
end

function ChoixCombat.estOuvert(): boolean
	return fenetre ~= nil and fenetre.ouvert
end

function ChoixCombat.detruire()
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
	fenetre, grille, disposition, rangees, precedent, suivant, texteNiveau, texteStatut, ameliorer, lancer =
		nil, nil, nil, nil, nil, nil, nil, nil, nil, nil
	table.clear(cartes)
	table.clear(places)
	table.clear(vuesPlaces)
	remoteLancer, surAmeliorer = nil, nil
	initialisee, enAttente = false, false
end

return ChoixCombat
