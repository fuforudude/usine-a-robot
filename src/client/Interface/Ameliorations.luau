--!strict
-- Écran d'amélioration des robots : en haut les pièces de combat du joueur, puis une ligne par type débloqué (du plus fort au
-- plus faible) avec son niveau, ses statistiques avant et après, et le bouton qui paie l'amélioration. Le bouton envoie
-- l'intention (AmeliorerRobot : le type) ; le serveur débite et répond par un nouvel EtatJoueur, qui met l'écran à jour. Un
-- niveau qui monte fait « pop » sur sa ligne. Les tailles viennent de MiseEnPageCombat.amelioration.
local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local EquipeCombat = require(ReplicatedStorage.Partage.EquipeCombat)
local MiseEnPageCombat = require(ReplicatedStorage.Partage.MiseEnPageCombat)
local Nombres = require(ReplicatedStorage.Partage.Nombres)
local Remotes = require(ReplicatedStorage.Partage.Remotes)
local BoutonComposant = require(script.Parent.Composants.Bouton)
local CarteRobot = require(script.Parent.Composants.CarteRobot)
local Fenetre = require(script.Parent.Composants.Fenetre)
local Icones = require(script.Parent.Composants.Icones)
local Etat = require(script.Parent.Etat)
local Style = require(script.Parent.Style)
local Textes = require(script.Parent.Textes)

local DELAI_ATTENTE = 1.5 -- s : le serveur accepte une demande par seconde, un second clic trop rapide serait ignoré sans message

type Ligne = {
	racine: Frame,
	icone: Frame,
	nom: TextLabel,
	niveau: TextLabel,
	vie: TextLabel,
	attaque: TextLabel,
	bouton: BoutonComposant.Bouton,
	echelle: UIScale,
	dernier: number?, -- niveau d'amélioration à l'image précédente (pour le « pop »)
}

local Ameliorations = {}

local fenetre: Fenetre.Fenetre? = nil
local mesure: MiseEnPageCombat.Amelioration = MiseEnPageCombat.amelioration(705, 280)
local enTete: Frame? = nil
local textePieces: TextLabel? = nil
local echellePieces: UIScale? = nil
local liste: ScrollingFrame? = nil
local lignes: { [string]: Ligne } = {}
local remote: RemoteEvent? = nil
local enAttente = false
local retour: (() -> ())? = nil
local desabonner: (() -> ())? = nil
local connexions: { RBXScriptConnection } = {}
local piecesAvant: number? = nil

local function rafraichir()
	local etat = Etat.courant()
	if not (etat and textePieces and echellePieces and fenetre and fenetre.ouvert) then
		return
	end
	local combat = EquipeCombat.combatDe(etat.combat)
	textePieces.Text = Nombres.abreger(combat.pieces)
	if piecesAvant and combat.pieces ~= piecesAvant then
		Style.pop(echellePieces, 0.15)
	end
	piecesAvant = combat.pieces
	local debloques = EquipeCombat.debloques(etat.achats)
	for type, ligne in lignes do
		local actuelle = EquipeCombat.ligneAmelioration(type, combat)
		local visible = actuelle ~= nil and table.find(debloques, type) ~= nil
		ligne.racine.Visible = visible
		if visible and actuelle then
			ligne.niveau.Text = string.format(Textes.amelioNiveau, actuelle.niveau)
			ligne.vie.Text = string.format(
				Textes.amelioVie,
				Nombres.abreger(actuelle.avant.vie, 1),
				Nombres.abreger(actuelle.apres.vie, 1)
			)
			ligne.attaque.Text = string.format(
				Textes.amelioAttaque,
				Nombres.abreger(actuelle.avant.attaque, 1),
				Nombres.abreger(actuelle.apres.attaque, 1)
			)
			ligne.bouton.texte.Text = Textes.amelioBouton .. "\n" .. string.format(Textes.amelioCout, actuelle.cout)
			BoutonComposant.activer(ligne.bouton, actuelle.assez and not enAttente)
			if ligne.dernier and actuelle.niveau > ligne.dernier then
				Style.pop(ligne.echelle, 0.04)
			end
			ligne.dernier = actuelle.niveau
		end
	end
end

local function ameliorer(type: string)
	if enAttente then
		return
	end
	local etat = Etat.courant()
	if not etat then
		return
	end
	local ligne = EquipeCombat.ligneAmelioration(type, EquipeCombat.combatDe(etat.combat))
	if not (ligne and ligne.assez) then
		return
	end
	enAttente = true
	if remote then
		remote:FireServer(type)
	end
	rafraichir()
	task.delay(DELAI_ATTENTE, function()
		enAttente = false
		rafraichir()
	end)
end

--- Place les éléments en pixels d'après la mesure.
local function placer()
	if not (enTete and liste) then
		return
	end
	local m = mesure
	local marge, ecart = MiseEnPageCombat.MARGE, MiseEnPageCombat.ECART
	enTete.Position = UDim2.fromOffset(marge, marge)
	enTete.Size = UDim2.fromOffset(m.interieur.l, m.hauteurEntete)
	liste.Position = UDim2.fromOffset(marge, marge + m.hauteurEntete + ecart)
	liste.Size = UDim2.fromOffset(m.interieur.l, m.interieur.h - m.hauteurEntete - ecart)
	liste.ScrollBarThickness = MiseEnPageCombat.BARRE
	local largeur = m.interieur.l - MiseEnPageCombat.BARRE - 2
	for _, ligne in lignes do
		ligne.racine.Size = UDim2.fromOffset(largeur, m.ligne)
		ligne.icone.Size = UDim2.fromOffset(m.icone, m.icone)
		ligne.bouton.racine.Size = UDim2.fromOffset(m.bouton.l, m.bouton.h)
		local x = 6 + m.icone + 10
		local texte = largeur - x - m.bouton.l - 16
		local haut = math.floor(m.ligne * 0.46)
		ligne.nom.Position = UDim2.fromOffset(x, 4)
		ligne.nom.Size = UDim2.fromOffset(math.floor(texte * 0.68), haut)
		ligne.niveau.Position = UDim2.fromOffset(x + math.floor(texte * 0.68), 4)
		ligne.niveau.Size = UDim2.fromOffset(math.floor(texte * 0.32), haut)
		ligne.vie.Position = UDim2.fromOffset(x, haut + 6)
		ligne.vie.Size = UDim2.fromOffset(math.floor(texte * 0.5), m.ligne - haut - 12)
		ligne.attaque.Position = UDim2.fromOffset(x + math.floor(texte * 0.5), haut + 6)
		ligne.attaque.Size = UDim2.fromOffset(math.floor(texte * 0.5), m.ligne - haut - 12)
	end
end

local function creerLigne(parent: Instance, type: string, rang: number): Ligne
	local racine = Instance.new("Frame")
	racine.Name = type
	racine.BackgroundColor3 = Style.COULEURS.fondSombre
	racine.BackgroundTransparency = 0.35
	racine.BorderSizePixel = 0
	racine.LayoutOrder = -rang -- du plus fort au plus faible
	local coins = Instance.new("UICorner")
	coins.CornerRadius = UDim.new(0, 10)
	coins.Parent = racine
	Style.contour(racine, 1.5, Style.assombrir(Style.COULEURS.orange, 0.5))
	local echelle = Instance.new("UIScale")
	echelle.Parent = racine

	local cadreIcone = Instance.new("Frame")
	cadreIcone.Name = "Icone"
	cadreIcone.AnchorPoint = Vector2.new(0, 0.5)
	cadreIcone.Position = UDim2.new(0, 6, 0.5, 0)
	cadreIcone.BackgroundColor3 = Style.COULEURS.fond
	cadreIcone.BorderSizePixel = 0
	local coinsIcone = Instance.new("UICorner")
	coinsIcone.CornerRadius = UDim.new(0, 8)
	coinsIcone.Parent = cadreIcone
	cadreIcone.Parent = racine
	CarteRobot.apercu(cadreIcone, "Robot", type).Size = UDim2.fromScale(1, 1)

	local nom = Style.texte(racine, "Nom", CarteRobot.nom(type), {
		titre = true,
		contour = 1.5,
		alignement = Enum.TextXAlignment.Left,
		tailleMin = 11,
		tailleMax = 20,
	})
	local niveau = Style.texte(racine, "Niveau", "", {
		gras = true,
		couleur = Style.COULEURS.argent,
		alignement = Enum.TextXAlignment.Right,
		tailleMin = 10,
		tailleMax = 16,
	})
	local vie = Style.texte(racine, "Vie", "", {
		gras = true,
		couleur = Style.COULEURS.texteDiscret,
		alignement = Enum.TextXAlignment.Left,
		tailleMin = 10,
		tailleMax = 15,
	})
	local attaque = Style.texte(racine, "Attaque", "", {
		gras = true,
		couleur = Style.COULEURS.texteDiscret,
		alignement = Enum.TextXAlignment.Left,
		tailleMin = 10,
		tailleMax = 15,
	})
	local bouton = BoutonComposant.creer(racine, "Ameliorer", "", Style.COULEURS.orange, Vector2.new(120, 48))
	bouton.racine.AnchorPoint = Vector2.new(1, 0.5)
	bouton.racine.Position = UDim2.new(1, -8, 0.5, 0)
	racine.Parent = parent
	table.insert(
		connexions,
		bouton.racine.Activated:Connect(function()
			ameliorer(type)
		end)
	)
	return {
		racine = racine,
		icone = cadreIcone,
		nom = nom,
		niveau = niveau,
		vie = vie,
		attaque = attaque,
		bouton = bouton,
		echelle = echelle,
		dernier = nil,
	}
end

--- Crée l'écran (une seule fois), caché jusqu'à afficher().
function Ameliorations.monter()
	if fenetre then
		return
	end
	local f = Fenetre.creer({
		nom = "Ameliorations",
		ordre = 61,
		titre = Textes.amelioTitre,
		couleur = Style.COULEURS.orange,
		taille = function(zoneL: number, zoneH: number): (number, number)
			mesure = MiseEnPageCombat.amelioration(zoneL, zoneH)
			return mesure.panneau.l, mesure.panneau.h
		end,
		surTaille = placer,
		surFermer = function()
			local suite = retour
			retour = nil
			if suite then
				suite()
			end
		end,
	})
	fenetre = f

	-- En-tête : pièce violette, légende, grand nombre de pièces.
	local entete = Instance.new("Frame")
	entete.Name = "Pieces"
	entete.BackgroundColor3 = Style.COULEURS.fondSombre
	entete.BackgroundTransparency = 0.35
	entete.BorderSizePixel = 0
	local coins = Instance.new("UICorner")
	coins.CornerRadius = UDim.new(0, 10)
	coins.Parent = entete
	Style.contour(entete, 1.5, Style.assombrir(Style.COULEURS.violet, 0.4))
	local marge = Instance.new("UIPadding")
	marge.PaddingLeft = UDim.new(0, 10)
	marge.PaddingRight = UDim.new(0, 10)
	marge.PaddingTop = UDim.new(0, 4)
	marge.PaddingBottom = UDim.new(0, 4)
	marge.Parent = entete
	local rangee = Instance.new("UIListLayout")
	rangee.FillDirection = Enum.FillDirection.Horizontal
	rangee.VerticalAlignment = Enum.VerticalAlignment.Center
	rangee.SortOrder = Enum.SortOrder.LayoutOrder
	rangee.Padding = UDim.new(0, 10)
	rangee.Parent = entete
	local piece = Icones.piece(entete, "Piece", Style.COULEURS.violet)
	piece.LayoutOrder = 1
	Icones.dimensionner(piece, 1)
	local legende = Style.texte(entete, "Legende", Textes.amelioPieces, {
		gras = true,
		couleur = Style.COULEURS.texteDiscret,
		alignement = Enum.TextXAlignment.Left,
		tailleMin = 10,
		tailleMax = 16,
	})
	legende.LayoutOrder = 2
	legende.Size = UDim2.fromScale(0.5, 1)
	local valeur = Style.texte(entete, "Valeur", "0", {
		titre = true,
		contour = 2,
		couleur = Style.COULEURS.violet,
		alignement = Enum.TextXAlignment.Left,
		tailleMin = 14,
		tailleMax = 30,
	})
	valeur.LayoutOrder = 3
	valeur.Size = UDim2.fromScale(0.3, 1)
	local echelle = Instance.new("UIScale")
	echelle.Parent = valeur
	entete.Parent = f.contenu

	local defilant = Instance.new("ScrollingFrame")
	defilant.Name = "Robots"
	defilant.BackgroundTransparency = 1
	defilant.BorderSizePixel = 0
	defilant.CanvasSize = UDim2.new()
	defilant.AutomaticCanvasSize = Enum.AutomaticSize.Y
	defilant.ScrollingDirection = Enum.ScrollingDirection.Y
	defilant.ScrollBarImageColor3 = Style.COULEURS.texteDiscret
	local pile = Instance.new("UIListLayout")
	pile.SortOrder = Enum.SortOrder.LayoutOrder
	pile.Padding = UDim.new(0, MiseEnPageCombat.ECART)
	pile.Parent = defilant
	for rang, type in EquipeCombat.ordre() do
		lignes[type] = creerLigne(defilant, type, rang)
	end
	defilant.Parent = f.contenu
	enTete, textePieces, echellePieces, liste = entete, valeur, echelle, defilant

	task.spawn(function()
		local ok, trouve = pcall(function()
			return Remotes.obtenir("AmeliorerRobot")
		end)
		if ok then
			remote = trouve
		else
			warn(`[Ameliorations] AmeliorerRobot introuvable : {trouve}`)
		end
	end)
	placer()
	desabonner = Etat.surEtat(function()
		if f.ouvert then
			rafraichir()
		end
	end)
end

--- Ouvre l'écran. `suite` : ce qui se passe quand le joueur le ferme (retour à l'écran de choix, par exemple).
function Ameliorations.afficher(suite: (() -> ())?)
	local f = fenetre
	if not (f and Etat.courant()) or f.ouvert then
		return
	end
	retour = suite
	enAttente = false
	piecesAvant = nil
	for _, ligne in lignes do
		ligne.dernier = nil
	end
	Fenetre.ouvrir(f, nil)
	rafraichir()
	if string.sub(UserInputService:GetLastInputType().Name, 1, 7) == "Gamepad" then
		for _, ligne in lignes do
			if ligne.racine.Visible then
				GuiService.SelectedObject = ligne.bouton.racine
				break
			end
		end
	end
end

function Ameliorations.cacher()
	retour = nil
	if fenetre then
		Fenetre.cacher(fenetre)
	end
end

function Ameliorations.estOuvert(): boolean
	return fenetre ~= nil and fenetre.ouvert
end

function Ameliorations.detruire()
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
	fenetre, enTete, textePieces, echellePieces, liste, remote, retour = nil, nil, nil, nil, nil, nil, nil
	table.clear(lignes)
	enAttente, piecesAvant = false, nil
end

return Ameliorations
