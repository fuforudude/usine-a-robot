--!strict
-- Messages courts du serveur (info, succès, erreur), empilés sous le HUD et effacés seuls après quelques secondes.
local TweenService = game:GetService("TweenService")

local Etat = require(script.Parent.Etat)
local Style = require(script.Parent.Style)
local Textes = require(script.Parent.Textes)

local DUREE_AFFICHAGE = 4 -- s
local MAXIMUM = 3 -- messages visibles en même temps

type Message = { groupe: CanvasGroup, fil: thread? }

local Notifications = {}

local ecran: ScreenGui? = nil
local pile: Frame? = nil
local messages: { Message } = {}
local desabonner: (() -> ())? = nil
local compteur = 0

local function genreEnTexte(genre: Style.Genre): string
	if genre == "succes" then
		return Textes.genreSucces
	elseif genre == "erreur" then
		return Textes.genreErreur
	end
	return Textes.genreInfo
end

local function retirer(message: Message)
	local rang = table.find(messages, message)
	if rang then
		table.remove(messages, rang)
	end
	if message.fil and coroutine.status(message.fil) == "suspended" then
		task.cancel(message.fil)
	end
	message.groupe:Destroy()
end

--- Crée l'écran (une seule fois). L'écran reste caché tant qu'on n'appelle pas afficher().
function Notifications.monter()
	if ecran then
		return
	end
	local neuf = Style.creerEcran("Notifications", 30)
	local conteneur = Instance.new("Frame")
	conteneur.Name = "Pile"
	conteneur.BackgroundTransparency = 1
	conteneur.AnchorPoint = Vector2.new(0.5, 0)
	conteneur.Position = UDim2.fromScale(0.5, 0.17)
	conteneur.Size = UDim2.fromScale(0.6, 0.4)
	local limite = Instance.new("UISizeConstraint")
	limite.MaxSize = Vector2.new(560, 400)
	limite.Parent = conteneur
	local liste = Instance.new("UIListLayout")
	liste.FillDirection = Enum.FillDirection.Vertical
	liste.HorizontalAlignment = Enum.HorizontalAlignment.Center
	liste.SortOrder = Enum.SortOrder.LayoutOrder
	liste.Padding = UDim.new(0, 6)
	liste.Parent = conteneur
	conteneur.Parent = neuf
	neuf.Parent = Style.interfaceJoueur()
	ecran, pile = neuf, conteneur
	desabonner = Etat.surMessage(function(texte, genre)
		Notifications.notifier(texte, genre)
	end)
end

function Notifications.afficher()
	if ecran then
		ecran.Enabled = true
	end
end

function Notifications.cacher()
	if ecran then
		ecran.Enabled = false
	end
end

--- Affiche un message quelques secondes. Fonctionne même avant afficher() : il attend simplement que l'écran soit visible.
function Notifications.notifier(texte: string, genre: Style.Genre)
	local conteneur = pile
	if not conteneur then
		return
	end
	-- Au-delà du maximum, le plus ancien part tout de suite.
	while #messages >= MAXIMUM do
		retirer(messages[1])
	end

	compteur += 1
	local couleur = Style.couleurGenre(genre)
	local groupe = Instance.new("CanvasGroup")
	groupe.Name = "Message"
	groupe.LayoutOrder = compteur
	groupe.BackgroundColor3 = Style.COULEURS.fond
	groupe.BackgroundTransparency = 0.05
	groupe.BorderSizePixel = 0
	groupe.GroupTransparency = 1
	groupe.Size = UDim2.fromScale(1, 0.2)
	local coins = Instance.new("UICorner")
	coins.CornerRadius = UDim.new(0, 8)
	coins.Parent = groupe
	local trait = Instance.new("UIStroke")
	trait.Color = couleur
	trait.Thickness = 2
	trait.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	trait.Parent = groupe
	local hauteur = Instance.new("UISizeConstraint")
	hauteur.MinSize = Vector2.new(0, 48)
	hauteur.MaxSize = Vector2.new(math.huge, 72)
	hauteur.Parent = groupe
	local marge = Instance.new("UIPadding")
	marge.PaddingLeft = UDim.new(0.02, 0)
	marge.PaddingRight = UDim.new(0.02, 0)
	marge.PaddingTop = UDim.new(0.1, 0)
	marge.PaddingBottom = UDim.new(0.1, 0)
	marge.Parent = groupe

	-- Le mot du genre double la couleur : le message reste compréhensible sans la distinguer.
	local mot = Style.texte(groupe, "Genre", genreEnTexte(genre), { gras = true, couleur = couleur, tailleMax = 22 })
	mot.Size = UDim2.fromScale(0.2, 1)
	local corps = Style.texte(groupe, "Texte", texte, { tailleMax = 22, alignement = Enum.TextXAlignment.Left })
	corps.Position = UDim2.fromScale(0.22, 0)
	corps.Size = UDim2.fromScale(0.78, 1)
	groupe.Parent = conteneur

	local message: Message = { groupe = groupe, fil = nil }
	table.insert(messages, message)
	local ouverture = TweenInfo.new(Style.DUREE_ANIMATION)
	TweenService:Create(groupe, ouverture, { GroupTransparency = 0 }):Play()
	message.fil = task.delay(DUREE_AFFICHAGE, function()
		TweenService:Create(groupe, ouverture, { GroupTransparency = 1 }):Play()
		task.wait(Style.DUREE_ANIMATION)
		message.fil = nil
		retirer(message)
	end)
end

--- Détruit l'écran et déconnecte tout.
function Notifications.detruire()
	if desabonner then
		desabonner()
		desabonner = nil
	end
	for _, message in table.clone(messages) do
		retirer(message)
	end
	if ecran then
		ecran:Destroy()
	end
	ecran, pile = nil, nil
end

return Notifications
