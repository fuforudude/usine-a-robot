--!strict
-- Amélioration des robots de combat (spec 2026-12-18-v3-combat-tour-par-tour), ouverte depuis le choix de l'équipe.
-- En haut : les pièces de combat. À gauche : les robots débloqués (rôle, niveau). À droite, pour le robot choisi : son
-- niveau et son XP, ses statistiques, puis ses trois capacités (base, spéciale, passive) avec leur rang et le coût du
-- rang suivant en pièces de combat. Le bouton envoie AmeliorerCapacite(robot, capacite) ; le serveur débite et renvoie
-- l'EtatJoueur, que l'écran affiche (ou un Message d'erreur).
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MiseEnPageCombat = require(ReplicatedStorage.Partage.MiseEnPageCombat)
local Nombres = require(ReplicatedStorage.Partage.Nombres)
local ProgressionCombat = require(ReplicatedStorage.Partage.ProgressionCombat)
local Reglages = require(ReplicatedStorage.Partage.Reglages)
local Remotes = require(ReplicatedStorage.Partage.Remotes)
local VueCombat = require(ReplicatedStorage.Partage.VueCombat)
local ApercuRobot = require(script.Parent.Composants.ApercuRobot)
local BoutonComposant = require(script.Parent.Composants.Bouton)
local Fenetre = require(script.Parent.Composants.Fenetre)
local Icones = require(script.Parent.Composants.Icones)
local Etat = require(script.Parent.Etat)
local Style = require(script.Parent.Style)
local Textes = require(script.Parent.Textes)

type Ligne = { rang: TextLabel, bouton: BoutonComposant.Bouton, nom: TextLabel, description: TextLabel, titre: TextLabel }

local CAPACITES = { "base", "speciale", "passive" } -- capacités améliorables (remote AmeliorerCapacite)
local ATTENTE = 0.6 -- s : bouton grisé après un envoi

local AmeliorationRobots = {}

local fenetre: Fenetre.Fenetre? = nil
local suite: (() -> ())? = nil
local pieces: TextLabel? = nil
local boutonsRobots: { [string]: BoutonComposant.Bouton } = {}
local niveauxRobots: { [string]: TextLabel } = {}
local nomRobot: TextLabel? = nil
local niveauRobot: TextLabel? = nil
local remplissageXp: Frame? = nil
local texteXp: TextLabel? = nil
local stats: TextLabel? = nil
local image: Frame? = nil
local lignes: { [string]: Ligne } = {}
local remote: RemoteEvent? = nil
local connexions: { RBXScriptConnection } = {}
local desabonner: (() -> ())? = nil
local choisi: string? = nil
local enAttente = false

local function progressionDe(etat: Etat.EtatJoueur, robot: string)
	local p = etat.combat and etat.combat.robots[robot]
	return p or { niveau = 1, xp = 0, rangs = { base = 0, speciale = 0, passive = 0 } }
end

local function rafraichir()
	local etat = Etat.courant()
	if not (etat and fenetre and fenetre.ouvert) then
		return
	end
	local debloques = VueCombat.debloques(etat.achats)
	if not (choisi and etat.achats[choisi]) then
		choisi = debloques[#debloques]
	end
	local total = if etat.combat then etat.combat.pieces else 0
	if pieces then
		pieces.Text = string.format(Textes.tourPieces, total)
	end
	for robot, bouton in boutonsRobots do
		bouton.racine.Visible = etat.achats[robot] == true
		BoutonComposant.colorer(bouton, if robot == choisi then Style.COULEURS.violet else Style.COULEURS.fondClair)
		niveauxRobots[robot].Text = string.format(Textes.tourNiveau, progressionDe(etat, robot).niveau)
	end
	local robot = choisi
	local definition = if robot then Reglages.COMBAT.robots[robot] else nil
	if not (robot and definition) then
		return
	end
	local p = progressionDe(etat, robot)
	if nomRobot and niveauRobot then
		nomRobot.Text = ApercuRobot.nom(robot)
		niveauRobot.Text = string.format(Textes.tourNiveau, p.niveau)
	end
	if image then
		for _, enfant in image:GetChildren() do
			enfant:Destroy()
		end
		ApercuRobot.creer(image, "Robot", robot)
		ApercuRobot.pastilleRole(image, robot).Size = UDim2.fromScale(0.9, 0.2)
	end
	if remplissageXp and texteXp then
		local maximum = p.niveau >= Reglages.COMBAT.niveauMax
		local seuil = ProgressionCombat.xpPourNiveau(p.niveau)
		local part = if maximum then 1 else VueCombat.fraction(p.xp, seuil)
		remplissageXp.Size = UDim2.fromScale(part, 1)
		texteXp.Text = if maximum then Textes.tourXpMax else string.format(Textes.tourXpBarre, p.xp, seuil)
	end
	if stats then
		local s = ProgressionCombat.statistiques(robot, p.niveau)
		stats.Text = string.format(
			Textes.tourStats,
			Nombres.abreger(s.vie, 0),
			Nombres.abreger(s.attaque, 0),
			Nombres.abreger(s.vitesse, 0)
		)
	end
	local rangMax = Reglages.COMBAT.amelioration.rangMax
	for _, capacite in CAPACITES do
		local ligne = lignes[capacite]
		local rang = (
			if capacite == "base"
				then p.rangs.base
				elseif capacite == "speciale" then p.rangs.speciale
				else p.rangs.passive
		) or 0
		local info = if capacite == "base"
			then definition.base
			elseif capacite == "speciale" then definition.speciale
			else definition.passive
		ligne.titre.Text = if capacite == "base"
			then Textes.tourCapaciteBase
			elseif capacite == "speciale" then string.format(
				Textes.tourCapaciteSpeciale,
				definition.speciale.recharge or 0
			)
			else Textes.tourCapacitePassive
		ligne.nom.Text = info.nom
		ligne.description.Text = info.description
		ligne.rang.Text = string.format(Textes.tourRang, rang, rangMax)
		local cout = if rang < rangMax then ProgressionCombat.coutAmelioration(rang) else 0
		local etatBouton = VueCombat.etatAmelioration(rang, rangMax, total, cout)
		ligne.bouton.texte.Text = if etatBouton == "max"
			then Textes.tourRangMax
			else string.format(Textes.tourCout, cout)
		BoutonComposant.activer(ligne.bouton, etatBouton == "possible" and not enAttente)
	end
end

local function ameliorer(capacite: string)
	local robot = choisi
	if not (robot and remote) or enAttente then
		return
	end
	enAttente = true
	remote:FireServer(robot, capacite)
	rafraichir()
	task.delay(ATTENTE, function()
		enAttente = false
		rafraichir()
	end)
end

local function texte(
	parent: Instance,
	nom: string,
	options: Style.OptionsTexte,
	x: number,
	y: number,
	l: number,
	h: number
): TextLabel
	local etiquette = Style.texte(parent, nom, "", options)
	etiquette.Position = UDim2.fromScale(x, y)
	etiquette.Size = UDim2.fromScale(l, h)
	return etiquette
end

local function creerLigne(parent: Instance, capacite: string, ordre: number): Ligne
	local cadre = Instance.new("Frame")
	cadre.Name = capacite
	cadre.LayoutOrder = ordre
	cadre.BackgroundColor3 = Style.COULEURS.fondSombre
	cadre.BackgroundTransparency = 0.4
	cadre.Size = UDim2.new(1, 0, 0, 78)
	local coins = Instance.new("UICorner")
	coins.CornerRadius = UDim.new(0, 8)
	coins.Parent = cadre
	Style.contour(cadre, 1.5, if capacite == "speciale" then Style.COULEURS.violet else Style.COULEURS.trait)
	local gauche = { alignement = Enum.TextXAlignment.Left }
	local titre = texte(cadre, "Titre", {
		gras = true,
		couleur = Style.COULEURS.texteDiscret,
		tailleMin = MiseEnPageCombat.TEXTE_MIN,
		tailleMax = 12,
		alignement = gauche.alignement,
	}, 0.03, 0.05, 0.62, 0.22)
	local nom = texte(cadre, "Nom", {
		titre = true,
		contour = 1.5,
		tailleMin = 12,
		tailleMax = 17,
		alignement = gauche.alignement,
	}, 0.03, 0.27, 0.62, 0.28)
	local description = texte(cadre, "Description", {
		couleur = Style.COULEURS.texteDiscret,
		tailleMin = MiseEnPageCombat.TEXTE_MIN,
		tailleMax = 13,
		alignement = gauche.alignement,
	}, 0.03, 0.55, 0.62, 0.42)
	local rang = texte(cadre, "Rang", {
		titre = true,
		contour = 1.5,
		couleur = Style.COULEURS.argent,
		tailleMin = 11,
		tailleMax = 15,
	}, 0.67, 0.05, 0.31, 0.26)
	local bouton = BoutonComposant.creer(cadre, "Ameliorer", "", Style.COULEURS.accent, Vector2.new(88, 44))
	bouton.racine.Position = UDim2.fromScale(0.67, 0.36)
	bouton.racine.Size = UDim2.fromScale(0.31, 0.58)
	bouton.texte.Position = UDim2.fromScale(0.6, 0.52)
	bouton.texte.Size = UDim2.fromScale(0.56, 0.68)
	local icone = Icones.piece(bouton.face, "Piece", Style.COULEURS.violet)
	icone.AnchorPoint = Vector2.new(0, 0.5)
	icone.Position = UDim2.fromScale(0.08, 0.52)
	Icones.dimensionner(icone, 0.62)
	icone.ZIndex = 3
	table.insert(
		connexions,
		bouton.racine.Activated:Connect(function()
			ameliorer(capacite)
		end)
	)
	cadre.Parent = parent
	return { rang = rang, bouton = bouton, nom = nom, description = description, titre = titre }
end

function AmeliorationRobots.monter()
	if fenetre then
		return
	end
	local f = Fenetre.creer({
		nom = "AmeliorationRobots",
		ordre = 64,
		titre = Textes.tourAmelioTitre,
		couleur = Style.COULEURS.info,
		taille = function(zoneL: number, zoneH: number): (number, number)
			return MiseEnPageCombat.panneau(zoneL, zoneH, 800, 520)
		end,
		surFermer = function()
			local apres = suite
			suite = nil
			if apres then
				apres()
			end
		end,
	})
	fenetre = f
	local contenu = f.contenu
	local m = MiseEnPageCombat.MARGE

	-- En-tête : les pièces de combat.
	local entete = Instance.new("Frame")
	entete.Name = "Pieces"
	entete.BackgroundTransparency = 1
	entete.Position = UDim2.fromOffset(m, m)
	entete.Size = UDim2.new(1, -2 * m, 0, 34)
	local icone = Icones.piece(entete, "Icone", Style.COULEURS.violet)
	Icones.dimensionner(icone, 1)
	local total = Style.texte(entete, "Total", "", {
		titre = true,
		contour = 2,
		couleur = Style.eclaircir(Style.COULEURS.violet, 0.45),
		tailleMin = 14,
		tailleMax = 24,
		alignement = Enum.TextXAlignment.Left,
	})
	total.Position = UDim2.fromOffset(42, 0)
	total.Size = UDim2.new(1, -42, 1, 0)
	entete.Parent = contenu
	pieces = total

	-- Gauche : les robots débloqués.
	local zone = Instance.new("ScrollingFrame")
	zone.Name = "Robots"
	zone.BackgroundColor3 = Style.COULEURS.fondSombre
	zone.BackgroundTransparency = 0.45
	zone.BorderSizePixel = 0
	zone.Position = UDim2.fromOffset(m, m + 40)
	zone.Size = UDim2.new(0.36, -m, 1, -2 * m - 40)
	zone.CanvasSize = UDim2.new()
	zone.AutomaticCanvasSize = Enum.AutomaticSize.Y
	zone.ScrollingDirection = Enum.ScrollingDirection.Y
	zone.ScrollBarThickness = MiseEnPageCombat.BARRE
	zone.ScrollBarImageColor3 = Style.COULEURS.texteDiscret
	local coins = Instance.new("UICorner")
	coins.CornerRadius = UDim.new(0, 8)
	coins.Parent = zone
	local marges = Instance.new("UIPadding")
	marges.PaddingTop, marges.PaddingBottom = UDim.new(0, 4), UDim.new(0, 4)
	marges.PaddingLeft, marges.PaddingRight = UDim.new(0, 4), UDim.new(0, MiseEnPageCombat.BARRE + 2)
	marges.Parent = zone
	local pile = Instance.new("UIListLayout")
	pile.SortOrder = Enum.SortOrder.LayoutOrder
	pile.Padding = UDim.new(0, 4)
	pile.Parent = zone
	for ordre, robot in VueCombat.ordre() do
		local bouton = BoutonComposant.creer(zone, robot, "", Style.COULEURS.fondClair, Vector2.new(88, 52))
		bouton.racine.Size = UDim2.new(1, 0, 0, 56)
		bouton.racine.LayoutOrder = ordre
		bouton.texte.Visible = false
		local vignette = Instance.new("Frame")
		vignette.BackgroundTransparency = 1
		vignette.Position = UDim2.fromScale(0.03, 0.08)
		vignette.Size = UDim2.fromScale(0.22, 0.84)
		vignette.ZIndex = 3
		vignette.Parent = bouton.face
		local apercu = ApercuRobot.creer(vignette, "Robot", robot)
		apercu.ZIndex = 3
		local nom = Style.texte(bouton.face, "Nom", ApercuRobot.nom(robot), {
			gras = true,
			contour = 1.5,
			tailleMin = MiseEnPageCombat.TEXTE_MIN,
			tailleMax = 14,
			alignement = Enum.TextXAlignment.Left,
		})
		nom.Position = UDim2.fromScale(0.28, 0.08)
		nom.Size = UDim2.fromScale(0.7, 0.5)
		nom.ZIndex = 3
		local niveau = Style.texte(bouton.face, "Niveau", "", {
			titre = true,
			contour = 1.5,
			couleur = Style.COULEURS.argent,
			tailleMin = MiseEnPageCombat.TEXTE_MIN,
			tailleMax = 13,
			alignement = Enum.TextXAlignment.Left,
		})
		niveau.Position = UDim2.fromScale(0.28, 0.56)
		niveau.Size = UDim2.fromScale(0.7, 0.36)
		niveau.ZIndex = 3
		table.insert(
			connexions,
			bouton.racine.Activated:Connect(function()
				choisi = robot
				rafraichir()
			end)
		)
		boutonsRobots[robot] = bouton
		niveauxRobots[robot] = niveau
	end
	zone.Parent = contenu

	-- Droite : le robot choisi, puis ses capacités.
	local droite = Instance.new("ScrollingFrame")
	droite.Name = "Detail"
	droite.BackgroundTransparency = 1
	droite.BorderSizePixel = 0
	droite.Position = UDim2.new(0.36, m, 0, m + 40)
	droite.Size = UDim2.new(0.64, -2 * m, 1, -2 * m - 40)
	droite.CanvasSize = UDim2.new()
	droite.AutomaticCanvasSize = Enum.AutomaticSize.Y
	droite.ScrollingDirection = Enum.ScrollingDirection.Y
	droite.ScrollBarThickness = MiseEnPageCombat.BARRE
	droite.ScrollBarImageColor3 = Style.COULEURS.texteDiscret
	local pileDroite = Instance.new("UIListLayout")
	pileDroite.SortOrder = Enum.SortOrder.LayoutOrder
	pileDroite.Padding = UDim.new(0, 6)
	pileDroite.Parent = droite
	local margesDroite = Instance.new("UIPadding")
	margesDroite.PaddingRight = UDim.new(0, MiseEnPageCombat.BARRE + 2)
	margesDroite.Parent = droite

	local fiche = Instance.new("Frame")
	fiche.Name = "Fiche"
	fiche.BackgroundTransparency = 1
	fiche.Size = UDim2.new(1, 0, 0, 92)
	fiche.LayoutOrder = 0
	local cadreImage = Instance.new("Frame")
	cadreImage.Name = "Image"
	cadreImage.BackgroundColor3 = Style.COULEURS.fondSombre
	cadreImage.BackgroundTransparency = 0.4
	cadreImage.Size = UDim2.fromOffset(84, 92)
	local coinsImage = Instance.new("UICorner")
	coinsImage.CornerRadius = UDim.new(0, 8)
	coinsImage.Parent = cadreImage
	local grille = Instance.new("UIListLayout")
	grille.SortOrder = Enum.SortOrder.LayoutOrder
	grille.HorizontalAlignment = Enum.HorizontalAlignment.Center
	grille.Parent = cadreImage
	cadreImage.Parent = fiche
	image = cadreImage
	local infos = Instance.new("Frame")
	infos.BackgroundTransparency = 1
	infos.Position = UDim2.fromOffset(92, 0)
	infos.Size = UDim2.new(1, -92, 1, 0)
	infos.Parent = fiche
	nomRobot = texte(infos, "Nom", {
		titre = true,
		contour = 2,
		tailleMin = 14,
		tailleMax = 22,
		alignement = Enum.TextXAlignment.Left,
	}, 0, 0, 0.72, 0.3)
	niveauRobot = texte(infos, "Niveau", {
		titre = true,
		contour = 2,
		couleur = Style.COULEURS.argent,
		tailleMin = 12,
		tailleMax = 20,
		alignement = Enum.TextXAlignment.Right,
	}, 0.72, 0, 0.28, 0.3)
	local barre = Instance.new("Frame")
	barre.Name = "Xp"
	barre.BackgroundColor3 = Style.COULEURS.fondSombre
	barre.Position = UDim2.fromScale(0, 0.36)
	barre.Size = UDim2.fromScale(1, 0.26)
	local coinsBarre = Instance.new("UICorner")
	coinsBarre.CornerRadius = UDim.new(0, 6)
	coinsBarre.Parent = barre
	Style.contour(barre, 2, Style.COULEURS.info)
	local remplissage = Instance.new("Frame")
	remplissage.Name = "Remplissage"
	remplissage.BackgroundColor3 = Style.COULEURS.info
	remplissage.BorderSizePixel = 0
	local coinsRemplissage = Instance.new("UICorner")
	coinsRemplissage.CornerRadius = UDim.new(0, 6)
	coinsRemplissage.Parent = remplissage
	Style.degrade(remplissage, 170)
	remplissage.Parent = barre
	local valeurXp = Style.texte(barre, "Texte", "", { titre = true, contour = 1.5, tailleMin = 10, tailleMax = 14 })
	valeurXp.ZIndex = 2
	barre.Parent = infos
	remplissageXp, texteXp = remplissage, valeurXp
	stats = texte(infos, "Stats", {
		gras = true,
		couleur = Style.COULEURS.texteDiscret,
		tailleMin = MiseEnPageCombat.TEXTE_MIN,
		tailleMax = 14,
		alignement = Enum.TextXAlignment.Left,
	}, 0, 0.68, 1, 0.3)
	fiche.Parent = droite
	for ordre, capacite in CAPACITES do
		lignes[capacite] = creerLigne(droite, capacite, ordre)
	end
	droite.Parent = contenu

	desabonner = Etat.surEtat(function()
		rafraichir()
	end)
	task.spawn(function()
		local ok, trouve = pcall(function()
			return Remotes.obtenir("AmeliorerCapacite")
		end)
		if ok then
			remote = trouve
		else
			warn(`[AmeliorationRobots] remote AmeliorerCapacite introuvable : {trouve}`)
		end
	end)
end

--- Ouvre l'écran ; `apres` est appelé à sa fermeture (retour au choix de l'équipe).
function AmeliorationRobots.afficher(apres: (() -> ())?)
	local f = fenetre
	if not f or f.ouvert then
		return
	end
	suite = apres
	enAttente = false
	Fenetre.ouvrir(f, choisi and boutonsRobots[choisi] and boutonsRobots[choisi].racine or nil)
	rafraichir()
end

function AmeliorationRobots.cacher()
	suite = nil
	if fenetre then
		Fenetre.cacher(fenetre)
	end
end

function AmeliorationRobots.estOuvert(): boolean
	return fenetre ~= nil and fenetre.ouvert
end

function AmeliorationRobots.detruire()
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
	fenetre, pieces, nomRobot, niveauRobot, remplissageXp, texteXp, stats, image =
		nil, nil, nil, nil, nil, nil, nil, nil
	table.clear(boutonsRobots)
	table.clear(niveauxRobots)
	table.clear(lignes)
	remote, suite, choisi = nil, nil, nil
end

return AmeliorationRobots
