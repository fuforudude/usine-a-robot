--!strict
-- Popup des étages de l'ascenseur (spec 2026-12-17-ressenti-ascenseur) : l'invite « Utiliser » de la cabine l'ouvre (le
-- client l'entend par ProximityPromptService.PromptTriggered, sans connaître l'invite à l'avance), il liste les niveaux
-- desservis, le plus haut en haut comme un tableau de cabine, et un clic sur un niveau envoie l'intention ChoisirNiveau puis
-- ferme le popup. Le serveur décide (joueur dans la cabine, niveau desservi, cadence) ; ici on n'affiche que.
-- Quels niveaux : le propriétaire de la parcelle lit EtatJoueur.etages (son état, à jour) ; un visiteur n'a pas cet état, il
-- lit les étages que la parcelle montre (le serveur masque ceux qui ne sont pas achetés). La liste défile : 10 étages et plus.
-- Se ferme aussi quand le joueur s'éloigne de la cabine, qu'elle part (EnTrajet) ou disparaît ; B et Retour arrière ferment (Fenetre).
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Disposition = require(ReplicatedStorage.Partage.Disposition)
local MiseEnPageCombat = require(ReplicatedStorage.Partage.MiseEnPageCombat)
local ReglesCabine = require(ReplicatedStorage.Partage.ReglesCabine)
local Remotes = require(ReplicatedStorage.Partage.Remotes)
local BoutonComposant = require(script.Parent.Composants.Bouton)
local Fenetre = require(script.Parent.Composants.Fenetre)
local Etat = require(script.Parent.Etat)
local Style = require(script.Parent.Style)
local Textes = require(script.Parent.Textes)

local NOMS, ATTRIBUTS = Disposition.NOMS, Disposition.ATTRIBUTS
local ACTION_UTILISER = "Utiliser" -- ActionText de l'invite de la cabine (contrat avec Gameplay)
local ATTRIBUT_TRAJET = "EnTrajet" -- sur la Cabine, posé par le serveur
local SONDAGE = 0.2 -- s entre deux vérifications de la distance
local MARGE_DISTANCE = 2 -- studs au-delà de la portée de l'invite avant de fermer
-- Couleur par niveau (celle des voyants de la cage : vert, orange, violet), reprise en boucle au-delà.
local COULEURS = { Style.COULEURS.accent, Style.COULEURS.orange, Style.COULEURS.violet, Style.COULEURS.info }

local Etages = {}

local fenetre: Fenetre.Fenetre? = nil
local liste: ScrollingFrame? = nil
local boutons: { [number]: BoutonComposant.Bouton } = {}
local remote: RemoteEvent? = nil
local nombre = 1 -- niveaux listés : la taille du panneau en dépend
local cabine: Model? = nil -- celle dont le popup est ouvert
local invite: ProximityPrompt? = nil
local session = 0 -- change à chaque ouverture et fermeture : arrête la surveillance de la précédente
local connexionNiveau: RBXScriptConnection? = nil
local connexions: { RBXScriptConnection } = {}
local fil: thread? = nil

local function nomNiveau(niveau: number): string
	return if niveau == 0 then Textes.niveauRez else string.format(Textes.niveauEtage, niveau)
end

--- Nombre d'étages que le joueur peut rejoindre dans la parcelle de cette cabine (voir l'en-tête : propriétaire ou visiteur).
local function etagesDe(c: Model): number
	local parcelle: Instance? = c.Parent
	while parcelle and parcelle:GetAttribute(ATTRIBUTS.proprietaireId) == nil do
		parcelle = parcelle.Parent
	end
	if not parcelle then
		return 0
	end
	if parcelle:GetAttribute(ATTRIBUTS.proprietaireId) == Players.LocalPlayer.UserId then
		local etat = Etat.courant()
		return if etat then etat.etages else 0
	end
	local numeros: { number } = {}
	local dossier = parcelle:FindFirstChild(NOMS.etages)
	if dossier then
		for _, etage in dossier:GetChildren() do
			local numero = etage:GetAttribute(ATTRIBUTS.etage)
			if typeof(numero) == "number" then
				table.insert(numeros, numero)
			end
		end
	end
	return ReglesCabine.etagesMontres(numeros)
end

local function positionInvite(p: ProximityPrompt): Vector3?
	local parent = p.Parent
	if parent and parent:IsA("BasePart") then
		return parent.Position
	elseif parent and parent:IsA("Attachment") then
		return parent.WorldPosition
	end
	return nil
end

--- Le niveau où la cabine est arrêtée n'est pas un choix : son bouton est grisé et le dit.
local function marquerIci()
	local c = cabine
	local ici = if c then c:GetAttribute(ATTRIBUTS.niveau) else nil
	for niveau, bouton in boutons do
		local actuel = niveau == ici
		bouton.texte.Text = if actuel then string.format(Textes.niveauIci, nomNiveau(niveau)) else nomNiveau(niveau)
		BoutonComposant.activer(bouton, not actuel)
	end
end

local function vider()
	for _, bouton in boutons do
		bouton.racine:Destroy()
	end
	table.clear(boutons)
end

--- Arrête la surveillance de la cabine ouverte (fermeture par le joueur, par le code ou par distance).
local function oublier()
	session += 1
	if connexionNiveau then
		connexionNiveau:Disconnect()
		connexionNiveau = nil
	end
	cabine, invite = nil, nil
end

local function fermer()
	if fenetre then
		Fenetre.cacher(fenetre)
	end
	oublier()
end

local function choisir(niveau: number)
	if remote then
		remote:FireServer(niveau)
	end
	fermer()
end

--- Le joueur est-il encore à portée de l'invite (vivant, pas plus loin que sa portée + une marge) ?
local function proche(p: ProximityPrompt): boolean
	local personnage = Players.LocalPlayer.Character
	local racine = if personnage then personnage:FindFirstChild("HumanoidRootPart") else nil
	local depart = positionInvite(p)
	if not (racine and racine:IsA("BasePart") and depart) then
		return false
	end
	return (racine.Position - depart).Magnitude <= p.MaxActivationDistance + MARGE_DISTANCE
end

--- Ferme le popup dès que le joueur s'éloigne, que la cabine part ou qu'elle disparaît (pas d'événement pour la distance).
local function surveiller(moi: number)
	task.spawn(function()
		while session == moi do
			local c, p = cabine, invite
			if
				not (c and p)
				or not c:IsDescendantOf(Workspace)
				or c:GetAttribute(ATTRIBUT_TRAJET) == true
				or not proche(p)
			then
				fermer()
				return
			end
			task.wait(SONDAGE)
		end
	end)
end

local function placer(l: number, h: number)
	local defilant = liste
	if not defilant then
		return
	end
	local ul, uh = MiseEnPageCombat.interieur(l, h)
	local marge = MiseEnPageCombat.MARGE
	defilant.Position = UDim2.fromOffset(marge, marge)
	defilant.Size = UDim2.fromOffset(ul, uh)
end

--- Construit une ligne par niveau (le plus haut en haut) et ouvre le popup sur la cabine qui a déclenché l'invite.
local function ouvrir(c: Model, p: ProximityPrompt)
	local f, defilant = fenetre, liste
	if not (f and defilant) or f.ouvert or c:GetAttribute(ATTRIBUT_TRAJET) == true then
		return
	end
	vider()
	local niveaux = ReglesCabine.niveaux(etagesDe(c))
	nombre = #niveaux
	local premier: BoutonComposant.Bouton? = nil
	for _, niveau in niveaux do
		local bouton = BoutonComposant.creer(
			defilant,
			`Niveau{niveau}`,
			nomNiveau(niveau),
			COULEURS[niveau % #COULEURS + 1],
			Vector2.new(88, MiseEnPageCombat.BOUTON_MIN)
		)
		bouton.racine.LayoutOrder = -niveau
		bouton.racine.Size = UDim2.new(1, 0, 0, ReglesCabine.LIGNE)
		bouton.racine.Activated:Connect(function()
			choisir(niveau)
		end)
		boutons[niveau] = bouton
	end
	cabine, invite = c, p
	connexionNiveau = c:GetAttributeChangedSignal(ATTRIBUTS.niveau):Connect(marquerIci)
	marquerIci()
	-- Premier focus manette : le niveau le plus haut qu'on peut choisir.
	for niveau = #niveaux - 1, 0, -1 do
		local b = boutons[niveau]
		if b and b.actif then
			premier = b
			break
		end
	end
	session += 1
	Fenetre.ouvrir(f, if premier then premier.racine else nil)
	surveiller(session)
end

local function surInvite(prompt: ProximityPrompt, joueur: Player)
	if joueur ~= Players.LocalPlayer or prompt.ActionText ~= ACTION_UTILISER then
		return
	end
	local c = prompt:FindFirstAncestor(NOMS.cabine)
	if c and c:IsA("Model") then
		ouvrir(c, prompt)
	end
end

--- Crée le popup (une seule fois), caché jusqu'à l'invite de la cabine, et écoute les invites.
function Etages.monter()
	if fenetre then
		return
	end
	local f = Fenetre.creer({
		nom = "Etages",
		ordre = 62,
		titre = Textes.etagesTitre,
		couleur = Style.COULEURS.violet,
		taille = function(zoneL: number, zoneH: number): (number, number)
			return ReglesCabine.panneau(zoneL, zoneH, nombre)
		end,
		surTaille = placer,
		surFermer = oublier,
	})
	fenetre = f

	local defilant = Instance.new("ScrollingFrame")
	defilant.Name = "Niveaux"
	defilant.BackgroundTransparency = 1
	defilant.BorderSizePixel = 0
	defilant.CanvasSize = UDim2.new()
	defilant.AutomaticCanvasSize = Enum.AutomaticSize.Y
	defilant.ScrollingDirection = Enum.ScrollingDirection.Y
	defilant.VerticalScrollBarInset = Enum.ScrollBarInset.ScrollBar
	defilant.ScrollBarThickness = MiseEnPageCombat.BARRE
	defilant.ScrollBarImageColor3 = Style.COULEURS.texteDiscret
	local pile = Instance.new("UIListLayout")
	pile.SortOrder = Enum.SortOrder.LayoutOrder
	pile.Padding = UDim.new(0, MiseEnPageCombat.ECART)
	pile.Parent = defilant
	-- De l'air autour : un bouton survolé grossit (x 1,05) sans être rogné par le cadre.
	local air = Instance.new("UIPadding")
	air.PaddingLeft, air.PaddingRight = UDim.new(0, 4), UDim.new(0, 4)
	air.PaddingTop, air.PaddingBottom = UDim.new(0, 3), UDim.new(0, 3)
	air.Parent = defilant
	defilant.Parent = f.contenu
	liste = defilant

	fil = task.spawn(function()
		local ok, trouve = pcall(function()
			return Remotes.obtenir("ChoisirNiveau")
		end)
		if ok then
			remote = trouve
		else
			warn(`[Etages] ChoisirNiveau introuvable : {trouve}`)
		end
	end)
	table.insert(connexions, ProximityPromptService.PromptTriggered:Connect(surInvite))
end

--- Rien à afficher d'office : le popup s'ouvre à l'invite. Garde la forme monter / afficher / cacher des autres écrans.
function Etages.afficher() end

function Etages.cacher()
	fermer()
end

function Etages.estOuvert(): boolean
	return fenetre ~= nil and fenetre.ouvert
end

function Etages.detruire()
	fermer()
	if fil and coroutine.status(fil) == "suspended" then
		task.cancel(fil)
	end
	fil = nil
	for _, connexion in connexions do
		connexion:Disconnect()
	end
	table.clear(connexions)
	vider()
	if fenetre then
		Fenetre.detruire(fenetre)
	end
	fenetre, liste, remote = nil, nil, nil
end

return Etages
