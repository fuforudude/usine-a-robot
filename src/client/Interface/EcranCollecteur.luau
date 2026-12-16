--!strict
-- Écran du collecteur de MA parcelle, côté client : un SurfaceGui sur la pièce « Ecran » du modèle « Collecteur » que
-- World construit dans la parcelle (docs/specs/2026-12-16-collecteur-rythme.md, contrats). Il montre le montant du
-- collecteur (EtatJoueur.collecteur, absent = 0). Le modèle peut arriver après la parcelle, ou ne jamais exister dans
-- une carte plus ancienne : on l'attend sans erreur ni délai, et on ne fait rien tant qu'il n'est pas là.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CollecteurAffichage = require(ReplicatedStorage.Partage.CollecteurAffichage)
local Disposition = require(ReplicatedStorage.Partage.Disposition)
local Nombres = require(ReplicatedStorage.Partage.Nombres)
local Etat = require(script.Parent.Etat)
local Style = require(script.Parent.Style)
local Textes = require(script.Parent.Textes)

-- Noms du contrat avec World (Disposition.NOMS) : Parcelle > Collecteur > Ecran.
local NOM_COLLECTEUR, NOM_ECRAN = Disposition.NOMS.collecteur, Disposition.NOMS.ecran
local FACE = Enum.NormalId.Front -- face de l'écran tournée vers le joueur (World le confirmera)

local EcranCollecteur = {}

local actif = false
local suivie: Instance? = nil -- ma parcelle
local surface: SurfaceGui? = nil
local valeur: TextLabel? = nil
local astuce: TextLabel? = nil
local montant = 0
local connexions: { RBXScriptConnection } = {} -- tags et attribut de parcelle : de monter() à detruire()
local connexionsParcelle: { RBXScriptConnection } = {} -- ajout et retrait de l'écran dans ma parcelle
local desabonner: (() -> ())? = nil

local function rafraichir()
	if valeur and astuce then
		valeur.Text = Nombres.abreger(montant)
		astuce.Visible = montant >= 1
	end
end

local function retirerSurface()
	if surface then
		surface:Destroy()
	end
	surface, valeur, astuce = nil, nil, nil
end

--- Plaque bleu nuit à contour orange : « Collecteur » en petit, le montant en grand, une invite quand il y a à vider.
local function poser(ecranPiece: BasePart)
	retirerSurface()
	local neuve = Instance.new("SurfaceGui")
	neuve.Name = "Montant"
	neuve.Face = FACE
	neuve.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	neuve.PixelsPerStud = 40
	neuve.LightInfluence = 0
	neuve.ResetOnSpawn = false
	local fond = Instance.new("Frame")
	fond.Name = "Fond"
	fond.BackgroundColor3 = Style.COULEURS.fond
	fond.BorderSizePixel = 0
	fond.Size = UDim2.fromScale(1, 1)
	local coins = Instance.new("UICorner")
	coins.CornerRadius = UDim.new(0.14, 0)
	coins.Parent = fond
	Style.degrade(fond)
	Style.contour(fond, 8, Style.COULEURS.orange)
	local marge = Instance.new("UIPadding")
	marge.PaddingLeft = UDim.new(0.06, 0)
	marge.PaddingRight = UDim.new(0.06, 0)
	marge.PaddingTop = UDim.new(0.08, 0)
	marge.PaddingBottom = UDim.new(0.08, 0)
	marge.Parent = fond
	local titre = Style.texte(
		fond,
		"Titre",
		Textes.collecteur,
		{ gras = true, couleur = Style.COULEURS.texteDiscret, tailleMin = 1, tailleMax = 400 }
	)
	titre.Size = UDim2.fromScale(1, 0.26)
	local chiffre = Style.texte(
		fond,
		"Montant",
		"0",
		{ titre = true, contour = 5, couleur = Style.COULEURS.orange, tailleMin = 1, tailleMax = 400 }
	)
	chiffre.Position = UDim2.fromScale(0, 0.26)
	chiffre.Size = UDim2.fromScale(1, 0.5)
	local invite = Style.texte(
		fond,
		"Astuce",
		Textes.collecteurAstuce,
		{ gras = true, couleur = Style.COULEURS.accent, tailleMin = 1, tailleMax = 400 }
	)
	invite.Position = UDim2.fromScale(0, 0.78)
	invite.Size = UDim2.fromScale(1, 0.22)
	fond.Parent = neuve
	neuve.Adornee = ecranPiece
	neuve.Parent = ecranPiece
	surface, valeur, astuce = neuve, chiffre, invite
	rafraichir()
end

local function estEcran(instance: Instance): boolean
	local parent = instance.Parent
	return instance.Name == NOM_ECRAN and instance:IsA("BasePart") and parent ~= nil and parent.Name == NOM_COLLECTEUR
end

local function lacher()
	for _, connexion in connexionsParcelle do
		connexion:Disconnect()
	end
	table.clear(connexionsParcelle)
	retirerSurface()
	suivie = nil
end

--- Suit cette parcelle (nil : aucune pour l'instant) : pose l'écran s'il existe, puis dès qu'il arrive.
local function suivre(parcelle: Instance?)
	if parcelle == suivie then
		return
	end
	lacher()
	suivie = parcelle
	if not parcelle then
		return
	end
	local modele = parcelle:FindFirstChild(NOM_COLLECTEUR)
	local deja = if modele then modele:FindFirstChild(NOM_ECRAN) else nil
	if deja and deja:IsA("BasePart") then
		poser(deja)
	end
	table.insert(
		connexionsParcelle,
		parcelle.DescendantAdded:Connect(function(instance: Instance)
			if estEcran(instance) then
				poser(instance :: BasePart)
			end
		end)
	)
	table.insert(
		connexionsParcelle,
		parcelle.DescendantRemoving:Connect(function(instance: Instance)
			if surface and surface.Adornee == instance then
				retirerSurface()
			end
		end)
	)
end

--- Ma parcelle : celle dont le numéro est l'attribut « Parcelle » du joueur (posé par le serveur à l'attribution).
local function chercher()
	local numero = Players.LocalPlayer:GetAttribute(Disposition.ATTRIBUTS.parcelle)
	local trouvee: Instance? = nil
	if typeof(numero) == "number" then
		for _, parcelle in CollectionService:GetTagged(Disposition.TAGS.parcelle) do
			if parcelle:GetAttribute(Disposition.ATTRIBUTS.parcelle) == numero then
				trouvee = parcelle
				break
			end
		end
	end
	suivre(trouvee)
end

local function surEtat(etat: Etat.EtatJoueur)
	montant = CollecteurAffichage.lire(etat)
	rafraichir()
end

--- Suit ma parcelle (déjà là ou à venir) et le montant du collecteur. Sans effet tant que le modèle n'existe pas.
function EcranCollecteur.monter()
	if actif then
		return
	end
	actif = true
	local tag = Disposition.TAGS.parcelle
	table.insert(connexions, CollectionService:GetInstanceAddedSignal(tag):Connect(chercher))
	table.insert(connexions, CollectionService:GetInstanceRemovedSignal(tag):Connect(chercher))
	table.insert(
		connexions,
		Players.LocalPlayer:GetAttributeChangedSignal(Disposition.ATTRIBUTS.parcelle):Connect(chercher)
	)
	desabonner = Etat.surEtat(surEtat)
	local deja = Etat.courant()
	if deja then
		surEtat(deja)
	end
	chercher()
end

function EcranCollecteur.detruire()
	actif = false
	if desabonner then
		desabonner()
		desabonner = nil
	end
	for _, connexion in connexions do
		connexion:Disconnect()
	end
	table.clear(connexions)
	lacher()
	montant = 0
end

return EcranCollecteur
