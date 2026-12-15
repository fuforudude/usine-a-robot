--!strict
-- Textes posés dans le monde, côté client : nom et prix au-dessus de chaque bouton d'achat (BillboardGui), nom du
-- propriétaire sur l'enseigne de chaque parcelle (SurfaceGui). Les boutons apparaissent et disparaissent (Gameplay les
-- retire du Workspace) : on suit le tag « Bouton » par CollectionService, et on détruit l'étiquette avec son bouton.
-- Prix et noms viennent de Reglages : le client n'invente aucune valeur.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Disposition = require(ReplicatedStorage.Partage.Disposition)
local MiseEnPage = require(ReplicatedStorage.Partage.MiseEnPage)
local Nombres = require(ReplicatedStorage.Partage.Nombres)
local Reglages = require(ReplicatedStorage.Partage.Reglages)
local Icones = require(script.Parent.Composants.Icones)
local Etat = require(script.Parent.Etat)
local Style = require(script.Parent.Style)
local Textes = require(script.Parent.Textes)

local HAUTEUR_DEFAUT, CHAMP_DEFAUT = 720, 70 -- sans caméra (démarrage) : écran moyen, champ de vision par défaut

local RAYON_PLAQUE = 10 -- px : coins de la plaque d'une étiquette de bouton

-- Ce qu'une étiquette dit d'un bouton : un achat du catalogue, ou l'achat d'un étage (Reglages.ETAGES).
type Fiche = { nom: string, prix: number, genre: string }

type EtiquetteBouton = {
	bouton: BasePart,
	fiche: Fiche,
	parcelle: number,
	gui: BillboardGui,
	prix: TextLabel,
	manque: TextLabel,
	niveau: number, -- 0 ou 1 : hauteur de l'étiquette (voisins à des hauteurs différentes, voir MiseEnPage)
	reduite: boolean, -- trop près d'une voisine de même hauteur : plus petite
}

type EtiquetteEnseigne = {
	surface: SurfaceGui?,
	nom: TextLabel?,
	numero: TextLabel?,
	connexion: RBXScriptConnection?, -- changement du nom du propriétaire
	arrivee: RBXScriptConnection?, -- arrivée tardive de l'enseigne
}

local EtiquettesMonde = {}

local boutons: { [Instance]: EtiquetteBouton } = {}
local enseignes: { [Instance]: EtiquetteEnseigne } = {}
local connexions: { RBXScriptConnection } = {}
local connexionsCamera: { RBXScriptConnection } = {}
local niveaux: { [string]: number } = {} -- par identifiant d'achat, calculé au montage depuis Disposition
local reduites: { [string]: boolean } = {}
local desabonner: (() -> ())? = nil
local actif = false

--- Taille en pixels, distance d'affichage et hauteur des étiquettes, selon l'écran et la caméra (voir
--- MiseEnPage.etiquette et MiseEnPage.pasEtiquette).
local function appliquerTaille(gui: BillboardGui, niveau: number, reduite: boolean)
	local camera = workspace.CurrentCamera
	local hauteurEcran = if camera then camera.ViewportSize.Y else HAUTEUR_DEFAUT
	local champ = if camera then camera.FieldOfView else CHAMP_DEFAUT
	local mesure = MiseEnPage.etiquette(hauteurEcran, champ)
	local echelle = if reduite then MiseEnPage.ECHELLE_REDUITE else 1
	gui.Size = UDim2.fromOffset(mesure.largeur * echelle, mesure.hauteur * echelle)
	gui.MaxDistance = mesure.distanceMax
	gui.StudsOffsetWorldSpace = Vector3.new(0, MiseEnPage.hauteurEtiquette(niveau, hauteurEcran, champ), 0)
end

--- Nom, prix et genre du bouton d'un achat, ou d'un étage (genre « etage ») ; nil pour un identifiant inconnu.
local function fiche(id: string): Fiche?
	local achat = Reglages.PAR_ID[id]
	if achat then
		local genre: string = achat.effet.genre
		return { nom = achat.nom, prix = achat.prix, genre = genre }
	end
	local etage = Reglages.ETAGES[Reglages.ETAGE_PAR_ID[id]]
	if etage then
		return { nom = etage.nom, prix = etage.prix, genre = "etage" }
	end
	return nil
end

local function parcelleDuJoueur(): number?
	local valeur = Players.LocalPlayer:GetAttribute(Disposition.ATTRIBUTS.parcelle)
	return if typeof(valeur) == "number" then valeur else nil
end

--- Prix en vert si le joueur peut payer (sur sa parcelle), en rouge avec ce qu'il manque sinon ; neutre ailleurs.
local function rafraichirBouton(etiquette: EtiquetteBouton)
	local etat = Etat.courant()
	local prix = etiquette.fiche.prix
	etiquette.prix.Text = string.format(Textes.prix, Nombres.abreger(prix))
	if not etat or parcelleDuJoueur() ~= etiquette.parcelle then
		etiquette.prix.TextColor3 = Style.COULEURS.texteDiscret
		etiquette.manque.Visible = false
		return
	end
	local argent = math.floor(etat.argent)
	local assez = argent >= prix
	etiquette.prix.TextColor3 = if assez then Style.COULEURS.accent else Style.COULEURS.danger
	etiquette.manque.Visible = not assez
	if not assez then
		etiquette.manque.Text = string.format(Textes.manque, Nombres.abreger(prix - argent))
	end
end

local function ajouterBouton(instance: Instance)
	if boutons[instance] or not instance:IsA("BasePart") then
		return
	end
	local idBrut = instance:GetAttribute(Disposition.ATTRIBUTS.achatId)
	local parcelle = instance:GetAttribute(Disposition.ATTRIBUTS.parcelle)
	local achat = if typeof(idBrut) == "string" then fiche(idBrut) else nil
	if not achat or typeof(parcelle) ~= "number" then
		return
	end

	-- Taille en pixels (Offset) : même lisibilité de près et de loin, sans étiquettes géantes qui se chevauchent.
	-- Plaque bleu nuit à contour et bandeau de la couleur de famille du bouton (vert générateur, jaune améliorateur,
	-- cyan décor), comme les boutons du monde.
	local niveau = niveaux[idBrut :: string] or 0
	local reduite = reduites[idBrut :: string] == true
	local famille = Style.COULEURS_ACHAT[achat.genre] or Style.COULEURS.info
	local gui = Instance.new("BillboardGui")
	gui.Name = "Etiquette"
	gui.Adornee = instance
	appliquerTaille(gui, niveau, reduite)
	gui.LightInfluence = 0
	gui.ResetOnSpawn = false
	local fond = Instance.new("Frame")
	fond.Name = "Fond"
	fond.BackgroundColor3 = Style.COULEURS.fond
	fond.BorderSizePixel = 0
	fond.Size = UDim2.fromScale(1, 1)
	local coins = Instance.new("UICorner")
	coins.CornerRadius = UDim.new(0, RAYON_PLAQUE)
	coins.Parent = fond
	Style.degrade(fond)
	Style.contour(fond, 2.5, Style.assombrir(famille, 0.55))
	local bandeau = Instance.new("Frame")
	bandeau.Name = "Bandeau"
	bandeau.BackgroundColor3 = famille
	bandeau.BorderSizePixel = 0
	bandeau.Size = UDim2.fromScale(1, 0.44)
	-- ClipsDescendants ignore UICorner : le bandeau a les mêmes coins que la plaque, et une bande droite sur sa moitié
	-- basse redresse ses coins du bas.
	local coinsBandeau = Instance.new("UICorner")
	coinsBandeau.CornerRadius = UDim.new(0, RAYON_PLAQUE)
	coinsBandeau.Parent = bandeau
	local bande = Instance.new("Frame")
	bande.Name = "Bande"
	bande.AnchorPoint = Vector2.new(0, 1)
	bande.Position = UDim2.fromScale(0, 1)
	bande.Size = UDim2.fromScale(1, 0.5)
	bande.BackgroundColor3 = famille
	bande.BorderSizePixel = 0
	bande.Parent = bandeau
	bandeau.Parent = fond
	local contenu = Instance.new("Frame")
	contenu.Name = "Contenu"
	contenu.BackgroundTransparency = 1
	contenu.Size = UDim2.fromScale(1, 1)
	contenu.ZIndex = 2
	local marge = Instance.new("UIPadding")
	marge.PaddingLeft = UDim.new(0.05, 0)
	marge.PaddingRight = UDim.new(0.05, 0)
	marge.PaddingTop = UDim.new(0.05, 0)
	marge.PaddingBottom = UDim.new(0.05, 0)
	marge.Parent = contenu
	local colonne = Instance.new("UIListLayout")
	colonne.SortOrder = Enum.SortOrder.LayoutOrder
	colonne.Parent = contenu

	-- Le cadre a une taille fixe en pixels : le texte suit son cadre, borné pour rester lisible.
	local nom = Style.texte(contenu, "Nom", achat.nom, { titre = true, contour = 2, tailleMin = 10, tailleMax = 22 })
	nom.LayoutOrder = 1
	nom.Size = UDim2.fromScale(1, 0.42)
	local ligne = Instance.new("Frame")
	ligne.Name = "LignePrix"
	ligne.BackgroundTransparency = 1
	ligne.LayoutOrder = 2
	ligne.Size = UDim2.fromScale(1, 0.32)
	local rangee = Instance.new("UIListLayout")
	rangee.FillDirection = Enum.FillDirection.Horizontal
	rangee.HorizontalAlignment = Enum.HorizontalAlignment.Center
	rangee.VerticalAlignment = Enum.VerticalAlignment.Center
	rangee.SortOrder = Enum.SortOrder.LayoutOrder
	rangee.Padding = UDim.new(0.03, 0)
	rangee.Parent = ligne
	local piece = Icones.piece(ligne, "Piece")
	piece.LayoutOrder = 1
	Icones.dimensionner(piece, 0.9)
	local prix = Style.texte(ligne, "Prix", "", { titre = true, contour = 1.5, tailleMin = 10, tailleMax = 20 })
	prix.LayoutOrder = 2
	prix.Size = UDim2.fromScale(0.78, 1)
	ligne.Parent = contenu
	local manque = Style.texte(
		contenu,
		"Manque",
		"",
		{ gras = true, couleur = Style.COULEURS.texteDiscret, tailleMin = 10, tailleMax = 15 }
	)
	manque.LayoutOrder = 3
	manque.Size = UDim2.fromScale(1, 0.26)
	manque.Visible = false
	contenu.Parent = fond
	fond.Parent = gui
	gui.Parent = instance

	local etiquette: EtiquetteBouton = {
		bouton = instance,
		fiche = achat,
		parcelle = parcelle,
		gui = gui,
		prix = prix,
		manque = manque,
		niveau = niveau,
		reduite = reduite,
	}
	boutons[instance] = etiquette
	rafraichirBouton(etiquette)
end

local function retirerBouton(instance: Instance)
	local etiquette = boutons[instance]
	if etiquette then
		boutons[instance] = nil
		etiquette.gui:Destroy()
	end
end

local function rafraichirEnseigne(parcelle: Instance, etiquette: EtiquetteEnseigne)
	if not (etiquette.nom and etiquette.numero) then
		return
	end
	local proprietaire = parcelle:GetAttribute(Disposition.ATTRIBUTS.proprietaireNom)
	local numero = parcelle:GetAttribute(Disposition.ATTRIBUTS.parcelle)
	local occupee = typeof(proprietaire) == "string" and proprietaire ~= ""
	etiquette.nom.Text = if occupee then proprietaire :: string else Textes.parcelleLibre
	etiquette.nom.TextColor3 = if occupee then Style.COULEURS.texte else Style.COULEURS.texteDiscret
	etiquette.numero.Visible = occupee and typeof(numero) == "number"
	if typeof(numero) == "number" then
		etiquette.numero.Text = string.format(Textes.parcelleNumero, numero)
	end
end

--- Pose le SurfaceGui sur l'enseigne (la remplace si l'enseigne est une nouvelle instance).
local function poserEnseigne(parcelle: Instance, etiquette: EtiquetteEnseigne, enseigne: BasePart)
	if etiquette.surface then
		etiquette.surface:Destroy()
	end
	-- Face avant d'un Part = son -Z local, c'est-à-dire le côté tourné vers la place (voir Disposition).
	local surface = Instance.new("SurfaceGui")
	surface.Name = "Proprietaire"
	surface.Face = Enum.NormalId.Front
	surface.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	surface.PixelsPerStud = 40
	surface.LightInfluence = 0
	surface.ResetOnSpawn = false
	-- Plaque bleu nuit ; le contour reprend la couleur de la parcelle (celle de l'enseigne, donnée par la carte).
	local fond = Instance.new("Frame")
	fond.Name = "Fond"
	fond.BackgroundColor3 = Style.COULEURS.fond
	fond.BorderSizePixel = 0
	fond.Size = UDim2.fromScale(1, 1)
	local coins = Instance.new("UICorner")
	coins.CornerRadius = UDim.new(0.14, 0)
	coins.Parent = fond
	Style.degrade(fond)
	Style.contour(fond, 10, Style.eclaircir(enseigne.Color, 0.15))
	local marge = Instance.new("UIPadding")
	marge.PaddingLeft = UDim.new(0.06, 0)
	marge.PaddingRight = UDim.new(0.06, 0)
	marge.PaddingTop = UDim.new(0.1, 0)
	marge.PaddingBottom = UDim.new(0.1, 0)
	marge.Parent = fond
	local nom = Style.texte(fond, "Nom", "", { titre = true, contour = 5, tailleMin = 1, tailleMax = 400 })
	nom.Size = UDim2.fromScale(1, 0.62)
	local numero = Style.texte(
		fond,
		"Numero",
		"",
		{ gras = true, couleur = Style.COULEURS.texteDiscret, tailleMin = 1, tailleMax = 400 }
	)
	numero.Position = UDim2.fromScale(0, 0.66)
	numero.Size = UDim2.fromScale(1, 0.34)
	fond.Parent = surface
	surface.Adornee = enseigne
	surface.Parent = enseigne
	etiquette.surface, etiquette.nom, etiquette.numero = surface, nom, numero
	if not etiquette.connexion then
		etiquette.connexion = parcelle
			:GetAttributeChangedSignal(Disposition.ATTRIBUTS.proprietaireNom)
			:Connect(function()
				rafraichirEnseigne(parcelle, etiquette)
			end)
	end
	rafraichirEnseigne(parcelle, etiquette)
end

local function ajouterParcelle(parcelle: Instance)
	if enseignes[parcelle] then
		return
	end
	local etiquette: EtiquetteEnseigne = {}
	enseignes[parcelle] = etiquette
	local nomEnseigne = Disposition.NOMS.enseigne
	local deja = parcelle:FindFirstChild(nomEnseigne)
	if deja and deja:IsA("BasePart") then
		poserEnseigne(parcelle, etiquette, deja)
	end
	-- L'enseigne vient avec la carte, peut-être après le tag de la parcelle (ou remplacée plus tard) : on la reprend
	-- dès qu'elle arrive, sans délai d'attente ni abandon.
	etiquette.arrivee = parcelle.ChildAdded:Connect(function(enfant: Instance)
		if enfant.Name == nomEnseigne and enfant:IsA("BasePart") then
			poserEnseigne(parcelle, etiquette, enfant)
		end
	end)
end

local function retirerParcelle(parcelle: Instance)
	local etiquette = enseignes[parcelle]
	if not etiquette then
		return
	end
	enseignes[parcelle] = nil
	if etiquette.arrivee then
		etiquette.arrivee:Disconnect()
	end
	if etiquette.connexion then
		etiquette.connexion:Disconnect()
	end
	if etiquette.surface then
		etiquette.surface:Destroy()
	end
end

local function retaillerEtiquettes()
	for _, etiquette in boutons do
		appliquerTaille(etiquette.gui, etiquette.niveau, etiquette.reduite)
	end
end

--- Écoute la taille de la fenêtre et le champ de vision de la caméra courante (rotation du téléphone, zoom).
local function suivreCamera()
	for _, connexion in connexionsCamera do
		connexion:Disconnect()
	end
	table.clear(connexionsCamera)
	local camera = workspace.CurrentCamera
	if camera then
		table.insert(connexionsCamera, camera:GetPropertyChangedSignal("ViewportSize"):Connect(retaillerEtiquettes))
		table.insert(connexionsCamera, camera:GetPropertyChangedSignal("FieldOfView"):Connect(retaillerEtiquettes))
	end
	retaillerEtiquettes()
end

local function rafraichirTout()
	for _, etiquette in boutons do
		rafraichirBouton(etiquette)
	end
end

--- Suit les boutons et les parcelles (existants et à venir). Sans effet tant que le module n'est pas monté.
function EtiquettesMonde.monter()
	if actif then
		return
	end
	actif = true
	-- Tous les boutons de l'immeuble : le bas, puis chaque étage (le bouton d'un étage est posé sur celui du dessous).
	local positions: { [string]: MiseEnPage.Position } = {}
	for id, place in Disposition.BOUTONS do
		positions[id] = place.position
	end
	for _, plan in Disposition.ETAGES do
		for id, place in plan.boutons do
			positions[id] = place.position
		end
	end
	niveaux, reduites = MiseEnPage.niveauxParHauteur(positions, MiseEnPage.SEUIL_VOISINS)
	local tagBouton, tagParcelle = Disposition.TAGS.bouton, Disposition.TAGS.parcelle
	table.insert(connexions, CollectionService:GetInstanceAddedSignal(tagBouton):Connect(ajouterBouton))
	table.insert(connexions, CollectionService:GetInstanceRemovedSignal(tagBouton):Connect(retirerBouton))
	table.insert(connexions, CollectionService:GetInstanceAddedSignal(tagParcelle):Connect(ajouterParcelle))
	table.insert(connexions, CollectionService:GetInstanceRemovedSignal(tagParcelle):Connect(retirerParcelle))
	-- Ma parcelle arrive après le chargement : les couleurs « assez d'argent » dépendent d'elle.
	table.insert(
		connexions,
		Players.LocalPlayer:GetAttributeChangedSignal(Disposition.ATTRIBUTS.parcelle):Connect(rafraichirTout)
	)
	desabonner = Etat.surEtat(rafraichirTout)
	table.insert(connexions, workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(suivreCamera))
	suivreCamera()
	for _, instance in CollectionService:GetTagged(tagBouton) do
		ajouterBouton(instance)
	end
	for _, instance in CollectionService:GetTagged(tagParcelle) do
		ajouterParcelle(instance)
	end
end

function EtiquettesMonde.detruire()
	actif = false
	if desabonner then
		desabonner()
		desabonner = nil
	end
	for _, connexion in connexions do
		connexion:Disconnect()
	end
	table.clear(connexions)
	for _, connexion in connexionsCamera do
		connexion:Disconnect()
	end
	table.clear(connexionsCamera)
	for instance in boutons do
		retirerBouton(instance)
	end
	for instance in enseignes do
		retirerParcelle(instance)
	end
end

return EtiquettesMonde
