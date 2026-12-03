--!strict
-- Renaissance : bouton avec la progression des achats (toujours visible, à droite ; sous la liste des joueurs au toucher), et fenêtre de confirmation qui dit ce
-- qui est perdu et gagné. Le bouton n'envoie que DemandeRenaissance, sans argument : le serveur revérifie tout.
-- Entrées : souris et toucher (boutons), clavier R et manette Y (ouvrir), manette B et retour arrière (fermer).
local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Nombres = require(ReplicatedStorage.Partage.Nombres)
local MiseEnPage = require(ReplicatedStorage.Partage.MiseEnPage)
local Regles = require(ReplicatedStorage.Partage.Regles)
local Reglages = require(ReplicatedStorage.Partage.Reglages)
local Remotes = require(ReplicatedStorage.Partage.Remotes)
local Etat = require(script.Parent.Etat)
local Notifications = require(script.Parent.Notifications)
local Style = require(script.Parent.Style)
local Textes = require(script.Parent.Textes)

local ACTION_OUVRIR = "UsineRenaissanceOuvrir"
local ACTION_FERMER = "UsineRenaissanceFermer"

local Renaissance = {}

local ecran: ScreenGui? = nil
local bouton: TextButton? = nil
local titre: TextLabel? = nil
local progression: TextLabel? = nil
local remplissage: Frame? = nil
local modale: Style.Modale? = nil -- confirmation : voile plein écran + fenêtre dans les zones sûres
local echelleFenetre: UIScale? = nil
local corps: { TextLabel } = {}
local boutonAnnuler: TextButton? = nil
local boutonConfirmer: TextButton? = nil
local demande: RemoteEvent? = nil
local connexions: { RBXScriptConnection } = {}
local desabonner: (() -> ())? = nil
local filRemote: thread? = nil
local filAttente: thread? = nil
local derniereRenaissances: number? = nil
local selectionAvant: GuiObject? = nil
local ouverte = false
local enAttente = false
local dispositionTactile: boolean? = nil -- disposition appliquée au bouton (nil : pas encore posée)

--- Achats faits et nombre d'achats du catalogue (un identifiant inconnu d'une ancienne sauvegarde ne compte pas).
local function compter(achats: { [string]: boolean }): (number, number)
	local fait = 0
	for _, achat in Reglages.ACHATS do
		if achats[achat.id] then
			fait += 1
		end
	end
	return fait, #Reglages.ACHATS
end

local function dernierPeripheriqueEstManette(): boolean
	return string.sub(UserInputService:GetLastInputType().Name, 1, 7) == "Gamepad"
end

local function fermerConfirmation()
	if not ouverte then
		return
	end
	ouverte = false
	ContextActionService:UnbindAction(ACTION_FERMER)
	if modale then
		Style.montrerModale(modale, false)
	end
	if GuiService.SelectedObject == boutonAnnuler or GuiService.SelectedObject == boutonConfirmer then
		GuiService.SelectedObject = selectionAvant
	end
	selectionAvant = nil
end

local function ouvrirConfirmation(etat: Etat.EtatJoueur)
	if ouverte or not modale or not echelleFenetre then
		return
	end
	local fait = compter(etat.achats)
	local renaissances = math.floor(etat.renaissances)
	corps[1].Text = string.format(Textes.confirmationPerdu, Nombres.abreger(math.floor(etat.argent)), fait)
	corps[2].Text = string.format(Textes.confirmationGarde, renaissances)
	corps[3].Text = string.format(
		Textes.confirmationGagne,
		Nombres.abreger(Regles.multiplicateur(renaissances + 1), 1),
		Nombres.abreger(Regles.multiplicateur(renaissances), 1)
	)
	ouverte = true
	Style.montrerModale(modale, true)
	echelleFenetre.Scale = 0.92
	TweenService:Create(echelleFenetre, TweenInfo.new(Style.DUREE_ANIMATION), { Scale = 1 }):Play()
	-- Retour : manette B ou retour arrière, avant tout le reste (le menu Roblox ne s'ouvre pas pour un B de la fenêtre).
	ContextActionService:BindActionAtPriority(ACTION_FERMER, function(_nom, etatEntree)
		if etatEntree == Enum.UserInputState.Begin then
			fermerConfirmation()
		end
		return Enum.ContextActionResult.Sink
	end, false, Enum.ContextActionPriority.High.Value, Enum.KeyCode.ButtonB, Enum.KeyCode.Backspace)
	-- À la manette, la sélection commence sur « Annuler » (le choix sans conséquence). Souris et toucher : pas de cadre.
	if dernierPeripheriqueEstManette() and boutonAnnuler then
		selectionAvant = GuiService.SelectedObject
		GuiService.SelectedObject = boutonAnnuler
	end
end

local function confirmer()
	fermerConfirmation()
	if enAttente then
		return
	end
	local remote = demande
	if not remote then
		Notifications.notifier(Textes.connexionImpossible, "erreur")
		return
	end
	-- Aucun argument : le serveur décide de tout. On ne renvoie pas de demande avant son délai de refus.
	remote:FireServer()
	enAttente = true
	filAttente = task.delay(Reglages.RENAISSANCE.delaiDemande, function()
		enAttente = false
		filAttente = nil
	end)
end

--- Bouton ou raccourci : ouvre la confirmation si la renaissance est possible, sinon dit ce qu'il reste à acheter.
local function demander()
	local etat = Etat.courant()
	if not etat or ouverte then
		return
	end
	if Regles.renaissancePossible(etat.achats) then
		ouvrirConfirmation(etat)
	else
		local fait, total = compter(etat.achats)
		Notifications.notifier(string.format(Textes.renaissancePasPrete, total - fait), "info")
	end
end

local function mettreAJour(etat: Etat.EtatJoueur)
	if not (bouton and titre and progression and remplissage) then
		return
	end
	local fait, total = compter(etat.achats)
	local prete = Regles.renaissancePossible(etat.achats)
	titre.Text = if prete then Textes.renaissancePrete else Textes.renaissanceTitre
	progression.Text = string.format(Textes.renaissanceProgression, fait, total)
	-- Prête : bouton vert à texte noir ; sinon fond sombre à texte clair (contraste fort dans les deux cas).
	local texte = if prete then Color3.new(0, 0, 0) else Style.COULEURS.texte
	bouton.BackgroundColor3 = if prete then Style.COULEURS.accent else Style.COULEURS.fondClair
	titre.TextColor3 = texte
	progression.TextColor3 = texte
	TweenService:Create(remplissage, TweenInfo.new(Style.DUREE_ANIMATION), { Size = UDim2.fromScale(fait / total, 1) })
		:Play()

	if ouverte and not prete then
		fermerConfirmation() -- l'état a changé sous la fenêtre : la demande n'a plus de sens
	end
	local renaissances = math.floor(etat.renaissances)
	if derniereRenaissances and renaissances > derniereRenaissances then
		Notifications.notifier(
			string.format(Textes.renaissanceReussie, Nombres.abreger(Regles.multiplicateur(renaissances), 1)),
			"succes"
		)
	end
	derniereRenaissances = renaissances
end

local function creerBouton(parent: Instance)
	local taille = MiseEnPage.RENAISSANCE -- mêmes valeurs que MiseEnPage.rectRenaissance (zones réservées, testées)
	local principal = Style.bouton(
		parent,
		"Bouton",
		Textes.renaissanceTitre,
		Style.COULEURS.fondClair,
		Vector2.new(taille.minX, taille.minY)
	)
	principal.Size = UDim2.fromScale(taille.echelleX, taille.echelleY)
	local limite = principal:FindFirstChildOfClass("UISizeConstraint")
	if limite then
		limite.MaxSize = Vector2.new(taille.maxX, taille.maxY)
	end
	local trait = Instance.new("UIStroke")
	trait.Color = Style.COULEURS.trait
	trait.Thickness = 1.5
	trait.ApplyStrokeMode = Enum.ApplyStrokeMode.Border -- le texte du bouton ne doit pas être cerné
	trait.Parent = principal

	local etiquetteTitre = principal:FindFirstChild("Texte") :: TextLabel
	etiquetteTitre.Size = UDim2.fromScale(1, 0.42)
	titre = etiquetteTitre
	local petit = Style.texte(principal, "Progression", "", { tailleMax = 16 })
	petit.Position = UDim2.fromScale(0, 0.44)
	petit.Size = UDim2.fromScale(1, 0.3)
	petit.ZIndex = 2
	progression = petit
	local piste = Instance.new("Frame")
	piste.Name = "Piste"
	piste.BackgroundColor3 = Color3.new(0, 0, 0)
	piste.BackgroundTransparency = 0.5
	piste.BorderSizePixel = 0
	piste.Position = UDim2.fromScale(0, 0.8)
	piste.Size = UDim2.fromScale(1, 0.16)
	piste.ZIndex = 2
	local coinsPiste = Instance.new("UICorner")
	coinsPiste.CornerRadius = UDim.new(1, 0)
	coinsPiste.Parent = piste
	local rempli = Instance.new("Frame")
	rempli.Name = "Remplissage"
	rempli.BackgroundColor3 = Color3.new(1, 1, 1)
	rempli.BorderSizePixel = 0
	rempli.Size = UDim2.fromScale(0, 1)
	rempli.ZIndex = 3
	local coinsRempli = Instance.new("UICorner")
	coinsRempli.CornerRadius = UDim.new(1, 0)
	coinsRempli.Parent = rempli
	rempli.Parent = piste
	piste.Parent = principal
	remplissage = rempli
	bouton = principal
end

--- Au toucher (dernière entrée utilisée), hors de la liste des joueurs, du menu Roblox, du HUD et du saut : voir
--- MiseEnPage.renaissance. Ne réécrit rien tant que la disposition ne change pas.
local function placerBouton()
	if not bouton then
		return
	end
	local tactile = MiseEnPage.tactile(UserInputService:GetLastInputType().Name, dispositionTactile == true)
	if tactile == dispositionTactile then
		return
	end
	dispositionTactile = tactile
	local place = MiseEnPage.renaissance(tactile)
	bouton.AnchorPoint = Vector2.new(place.ancreX, place.ancreY)
	bouton.Position = UDim2.fromScale(place.x, place.y)
end

local function creerFenetre(neuve: Style.Modale)
	local panneau = Style.panneau(neuve.cadre, "Panneau")
	panneau.AnchorPoint = Vector2.new(0.5, 0.5)
	panneau.Position = UDim2.fromScale(0.5, 0.5)
	panneau.Size = UDim2.fromScale(0.72, 0.72)
	panneau.ZIndex = 11
	local limite = Instance.new("UISizeConstraint")
	limite.MinSize = Vector2.new(300, 240)
	limite.MaxSize = Vector2.new(520, 440)
	limite.Parent = panneau
	local echelle = Instance.new("UIScale")
	echelle.Parent = panneau
	echelleFenetre = echelle
	local marge = Instance.new("UIPadding")
	marge.PaddingLeft = UDim.new(0.05, 0)
	marge.PaddingRight = UDim.new(0.05, 0)
	marge.PaddingTop = UDim.new(0.05, 0)
	marge.PaddingBottom = UDim.new(0.05, 0)
	marge.Parent = panneau
	local colonne = Instance.new("UIListLayout")
	colonne.FillDirection = Enum.FillDirection.Vertical
	colonne.SortOrder = Enum.SortOrder.LayoutOrder
	colonne.Padding = UDim.new(0.015, 0)
	colonne.Parent = panneau

	local entete = Style.texte(panneau, "Titre", Textes.confirmationTitre, { gras = true, tailleMax = 32 })
	entete.LayoutOrder = 1
	entete.Size = UDim2.fromScale(1, 0.13)
	entete.ZIndex = 12
	local couleurs = { Style.COULEURS.danger, Style.COULEURS.texteDiscret, Style.COULEURS.accent }
	for rang = 1, 3 do
		local ligne = Style.texte(panneau, "Texte" .. rang, "", {
			couleur = if rang == 2 then Style.COULEURS.texte else couleurs[rang],
			tailleMax = 22,
			alignement = Enum.TextXAlignment.Left,
		})
		ligne.LayoutOrder = 1 + rang
		ligne.Size = UDim2.fromScale(1, 0.19)
		ligne.ZIndex = 12
		corps[rang] = ligne
	end

	local rangee = Instance.new("Frame")
	rangee.Name = "Boutons"
	rangee.BackgroundTransparency = 1
	rangee.LayoutOrder = 5
	rangee.Size = UDim2.fromScale(1, 0.2)
	rangee.ZIndex = 12
	local cote = Instance.new("UIListLayout")
	cote.FillDirection = Enum.FillDirection.Horizontal
	cote.HorizontalAlignment = Enum.HorizontalAlignment.Center
	cote.SortOrder = Enum.SortOrder.LayoutOrder
	cote.Padding = UDim.new(0.04, 0)
	cote.Parent = rangee
	rangee.Parent = panneau

	local annuler = Style.bouton(rangee, "Annuler", Textes.annuler, Style.COULEURS.fondClair, Vector2.new(110, 48))
	annuler.LayoutOrder = 1
	annuler.Size = UDim2.fromScale(0.48, 1)
	annuler.ZIndex = 12
	local texteAnnuler = annuler:FindFirstChild("Texte") :: TextLabel
	texteAnnuler.TextColor3 = Style.COULEURS.texte
	texteAnnuler.ZIndex = 13
	local valider = Style.bouton(rangee, "Confirmer", Textes.confirmer, Style.COULEURS.accent, Vector2.new(110, 48))
	valider.LayoutOrder = 2
	valider.Size = UDim2.fromScale(0.48, 1)
	valider.ZIndex = 12
	local texteValider = valider:FindFirstChild("Texte") :: TextLabel
	texteValider.ZIndex = 13
	-- Navigation à la manette : gauche et droite passent d'un bouton à l'autre, haut et bas restent sur place : la
	-- sélection ne sort jamais de la fenêtre vers les éléments sous le voile.
	annuler.NextSelectionRight = valider
	annuler.NextSelectionLeft = valider
	annuler.NextSelectionUp = annuler
	annuler.NextSelectionDown = annuler
	valider.NextSelectionLeft = annuler
	valider.NextSelectionRight = annuler
	valider.NextSelectionUp = valider
	valider.NextSelectionDown = valider
	boutonAnnuler, boutonConfirmer = annuler, valider

	table.insert(connexions, annuler.Activated:Connect(fermerConfirmation))
	table.insert(connexions, valider.Activated:Connect(confirmer))
end

--- Crée l'écran (une seule fois), caché jusqu'à afficher(). Obtient tout de suite le remote de demande.
function Renaissance.monter()
	if ecran then
		return
	end
	local neuf = Style.creerEcran("Renaissance", 40)
	creerBouton(neuf)
	local neuve = Style.creerModale("RenaissanceConfirmation", 42)
	creerFenetre(neuve)
	neuf.Parent = Style.interfaceJoueur()
	Style.parenterModale(neuve)
	ecran, modale = neuf, neuve
	placerBouton()
	-- Le type d'entrée change (toucher, souris, manette) : la place suit.
	table.insert(connexions, UserInputService.LastInputTypeChanged:Connect(placerBouton))

	if bouton then
		table.insert(connexions, bouton.Activated:Connect(demander))
	end
	desabonner = Etat.surEtat(function(etat)
		mettreAJour(etat)
	end)
	local deja = Etat.courant()
	if deja then
		mettreAJour(deja)
	end
	-- Le raccourci ne crée pas de bouton tactile : le bouton à l'écran fait déjà cet office.
	ContextActionService:BindAction(ACTION_OUVRIR, function(_nom, etatEntree)
		if etatEntree == Enum.UserInputState.Begin then
			demander()
		end
		return Enum.ContextActionResult.Pass
	end, false, Enum.KeyCode.R, Enum.KeyCode.ButtonY)
	filRemote = task.spawn(function()
		local nom: Remotes.Nom = "DemandeRenaissance"
		local ok, remote = pcall(Remotes.obtenir, nom)
		if ok then
			demande = remote
		end
	end)
end

function Renaissance.afficher()
	if ecran then
		ecran.Enabled = true
	end
	if modale then
		Style.activerModale(modale, true)
	end
end

function Renaissance.cacher()
	fermerConfirmation()
	if ecran then
		ecran.Enabled = false
	end
	if modale then
		Style.activerModale(modale, false)
	end
end

function Renaissance.detruire()
	fermerConfirmation()
	ContextActionService:UnbindAction(ACTION_OUVRIR)
	if desabonner then
		desabonner()
		desabonner = nil
	end
	for _, connexion in connexions do
		connexion:Disconnect()
	end
	table.clear(connexions)
	if filRemote and coroutine.status(filRemote) == "suspended" then
		task.cancel(filRemote)
	end
	if filAttente and coroutine.status(filAttente) == "suspended" then
		task.cancel(filAttente)
	end
	filRemote, filAttente = nil, nil
	if ecran then
		ecran:Destroy()
	end
	if modale then
		Style.detruireModale(modale)
	end
	ecran, bouton, titre, progression, remplissage = nil, nil, nil, nil, nil
	modale, echelleFenetre, boutonAnnuler, boutonConfirmer, demande = nil, nil, nil, nil, nil
	table.clear(corps)
	derniereRenaissances, enAttente, ouverte, dispositionTactile = nil, false, false, nil
end

return Renaissance
