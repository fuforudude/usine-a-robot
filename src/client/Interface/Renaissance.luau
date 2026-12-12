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
local BoutonComposant = require(script.Parent.Composants.Bouton)
local Cadre = require(script.Parent.Composants.Cadre)
local Icones = require(script.Parent.Composants.Icones)
local Etat = require(script.Parent.Etat)
local Notifications = require(script.Parent.Notifications)
local Style = require(script.Parent.Style)
local Textes = require(script.Parent.Textes)

local ACTION_OUVRIR = "UsineRenaissanceOuvrir"
local ACTION_FERMER = "UsineRenaissanceFermer"

local Renaissance = {}

local ecran: ScreenGui? = nil
local bouton: BoutonComposant.Bouton? = nil
local titre: TextLabel? = nil
local progression: TextLabel? = nil
local remplissage: Frame? = nil
local modale: Style.Modale? = nil -- confirmation : voile plein écran + fenêtre dans les zones sûres
local echelleFenetre: UIScale? = nil
local corps: { TextLabel } = {}
local boutonAnnuler: BoutonComposant.Bouton? = nil
local boutonConfirmer: BoutonComposant.Bouton? = nil
local demande: RemoteEvent? = nil
local connexions: { RBXScriptConnection } = {}
local desabonner: (() -> ())? = nil
local filRemote: thread? = nil
local filAttente: thread? = nil
local derniereRenaissances: number? = nil
local dernierePrete: boolean? = nil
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
	local selection = GuiService.SelectedObject
	if
		(boutonAnnuler and selection == boutonAnnuler.racine)
		or (boutonConfirmer and selection == boutonConfirmer.racine)
	then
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
		GuiService.SelectedObject = boutonAnnuler.racine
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
	-- Prête : bouton vert ; sinon bleu-gris (toujours cliquable : il dit ce qu'il reste à acheter). La couleur ne change
	-- que si l'état change, et le « pop » vient après : le tween de couleur ne l'annule pas (même échelle). Pas de « pop »
	-- au toucher : le bouton n'a pas de place pour grandir (MiseEnPage.echelleMaxRenaissance).
	if prete ~= dernierePrete then
		BoutonComposant.colorer(bouton, if prete then Style.COULEURS.accent else Style.COULEURS.fondClair)
		if prete and dernierePrete ~= nil and dispositionTactile ~= true then
			BoutonComposant.pulser(bouton)
		end
		dernierePrete = prete
	end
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
	local principal = BoutonComposant.creer(
		parent,
		"Bouton",
		Textes.renaissanceTitre,
		Style.COULEURS.fondClair,
		Vector2.new(taille.minX, taille.minY)
	)
	principal.racine.Size = UDim2.fromScale(taille.echelleX, taille.echelleY)
	local limite = principal.racine:FindFirstChildOfClass("UISizeConstraint")
	if limite then
		limite.MaxSize = Vector2.new(taille.maxX, taille.maxY)
	end

	principal.texte.Position = UDim2.fromScale(0.5, 0.25)
	principal.texte.Size = UDim2.fromScale(0.92, 0.38)
	titre = principal.texte
	local petit = Style.texte(principal.face, "Progression", "", { gras = true, contour = 1.5, tailleMax = 16 })
	petit.AnchorPoint = Vector2.new(0.5, 0.5)
	petit.Position = UDim2.fromScale(0.5, 0.56)
	petit.Size = UDim2.fromScale(0.92, 0.26)
	petit.ZIndex = 2
	progression = petit
	local piste = Instance.new("Frame")
	piste.Name = "Piste"
	piste.AnchorPoint = Vector2.new(0.5, 0)
	piste.BackgroundColor3 = Style.COULEURS.fondSombre
	piste.BackgroundTransparency = 0.2
	piste.BorderSizePixel = 0
	piste.Position = UDim2.fromScale(0.5, 0.74)
	piste.Size = UDim2.fromScale(0.86, 0.17)
	piste.ZIndex = 2
	local coinsPiste = Instance.new("UICorner")
	coinsPiste.CornerRadius = UDim.new(1, 0)
	coinsPiste.Parent = piste
	local rempli = Instance.new("Frame")
	rempli.Name = "Remplissage"
	rempli.BackgroundColor3 = Style.COULEURS.argent
	rempli.BorderSizePixel = 0
	rempli.Size = UDim2.fromScale(0, 1)
	rempli.ZIndex = 3
	local coinsRempli = Instance.new("UICorner")
	coinsRempli.CornerRadius = UDim.new(1, 0)
	coinsRempli.Parent = rempli
	Style.degrade(rempli, 190)
	rempli.Parent = piste
	piste.Parent = principal.face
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
	bouton.racine.AnchorPoint = Vector2.new(place.ancreX, place.ancreY)
	bouton.racine.Position = UDim2.fromScale(place.x, place.y)
end

--- Pose la fenêtre dans la zone du ScreenGui (inset compris) : centrée, mais sous le HUD et au-dessus du bas quand la zone
--- est basse (MiseEnPage.fenetreRenaissance), puis dimensionne ses blocs (MiseEnPage.disposeFenetre).
local function placerFenetre(neuve: Style.Modale, panneau: Frame, lignes: { Frame }, rangee: Frame)
	local zone = neuve.cadre.AbsoluteSize
	if zone.X < 1 or zone.Y < 1 then
		return -- pas encore mise en page : le signal AbsoluteSize repasse ici
	end
	local rect = MiseEnPage.fenetreRenaissance(zone.X, zone.Y)
	panneau.AnchorPoint = Vector2.new(0.5, 0)
	panneau.Position = UDim2.fromScale(0.5, rect.y0 / zone.Y)
	panneau.Size = UDim2.fromScale((rect.x1 - rect.x0) / zone.X, (rect.y1 - rect.y0) / zone.Y)
	local dispo = MiseEnPage.disposeFenetre(rect.y1 - rect.y0)
	for _, ligne in lignes do
		ligne.Size = UDim2.fromScale(1, dispo.ligne)
	end
	rangee.Size = UDim2.fromScale(1, dispo.boutons)
end

local function creerFenetre(neuve: Style.Modale)
	local cadre = Cadre.panneau(neuve.cadre, "Panneau", {
		titre = Textes.confirmationTitre,
		couleurBandeau = Style.COULEURS.orange,
		rivets = true,
	})
	local panneau = cadre.racine
	local f = MiseEnPage.FENETRE
	local limite = Instance.new("UISizeConstraint")
	limite.MinSize = Vector2.new(f.minX, f.minY)
	limite.MaxSize = Vector2.new(f.maxX, f.maxY)
	limite.Parent = panneau
	local echelle = Instance.new("UIScale")
	echelle.Parent = panneau
	echelleFenetre = echelle
	local marge = Instance.new("UIPadding")
	marge.PaddingLeft = UDim.new(0.05, 0)
	marge.PaddingRight = UDim.new(0.05, 0)
	marge.PaddingTop = UDim.new(f.margeY, 0)
	marge.PaddingBottom = UDim.new(f.margeY, 0)
	marge.Parent = cadre.contenu
	local colonne = Instance.new("UIListLayout")
	colonne.FillDirection = Enum.FillDirection.Vertical
	colonne.SortOrder = Enum.SortOrder.LayoutOrder
	colonne.Padding = UDim.new(f.ecart, 0)
	colonne.Parent = cadre.contenu

	-- Trois lignes : perdu (rouge, « - »), gardé (violet, « = »), gagné (vert, « + »). Pastille et texte portent la
	-- même couleur, et le texte dit aussi « Tu perds / gardes / gagnes ».
	local pastilles = { Style.COULEURS.danger, Style.COULEURS.violet, Style.COULEURS.accent }
	local symboles = { "-", "=", "+" }
	local lignes: { Frame } = {}
	for rang = 1, 3 do
		local ligne = Instance.new("Frame")
		ligne.Name = "Ligne" .. rang
		ligne.BackgroundTransparency = 1
		ligne.LayoutOrder = rang
		table.insert(lignes, ligne) -- taille donnée par placerFenetre
		local rangeeLigne = Instance.new("UIListLayout")
		rangeeLigne.FillDirection = Enum.FillDirection.Horizontal
		rangeeLigne.VerticalAlignment = Enum.VerticalAlignment.Center
		rangeeLigne.SortOrder = Enum.SortOrder.LayoutOrder
		rangeeLigne.Padding = UDim.new(0.03, 0)
		rangeeLigne.Parent = ligne
		local pastille = Icones.pastille(ligne, "Pastille", pastilles[rang], symboles[rang])
		pastille.LayoutOrder = 1
		Icones.dimensionner(pastille, 0.72)
		local texte = Style.texte(ligne, "Texte", "", {
			gras = true,
			couleur = if rang == 2 then Style.COULEURS.texte else Style.eclaircir(pastilles[rang], 0.2),
			tailleMax = 22,
			alignement = Enum.TextXAlignment.Left,
		})
		texte.LayoutOrder = 2
		texte.Size = UDim2.fromScale(0.86, 1)
		ligne.Parent = cadre.contenu
		corps[rang] = texte
	end

	local rangee = Instance.new("Frame")
	rangee.Name = "Boutons"
	rangee.BackgroundTransparency = 1
	rangee.LayoutOrder = 5
	local cote = Instance.new("UIListLayout")
	cote.FillDirection = Enum.FillDirection.Horizontal
	cote.HorizontalAlignment = Enum.HorizontalAlignment.Center
	cote.SortOrder = Enum.SortOrder.LayoutOrder
	cote.Padding = UDim.new(0.04, 0)
	cote.Parent = rangee
	rangee.Parent = cadre.contenu

	local annuler =
		BoutonComposant.creer(rangee, "Annuler", Textes.annuler, Style.COULEURS.fondClair, Vector2.new(110, 48))
	annuler.racine.LayoutOrder = 1
	annuler.racine.Size = UDim2.fromScale(0.48, 1)
	local valider =
		BoutonComposant.creer(rangee, "Confirmer", Textes.confirmer, Style.COULEURS.accent, Vector2.new(110, 48))
	valider.racine.LayoutOrder = 2
	valider.racine.Size = UDim2.fromScale(0.48, 1)
	-- Navigation à la manette : gauche et droite passent d'un bouton à l'autre, haut et bas restent sur place : la
	-- sélection ne sort jamais de la fenêtre vers les éléments sous le voile.
	annuler.racine.NextSelectionRight = valider.racine
	annuler.racine.NextSelectionLeft = valider.racine
	annuler.racine.NextSelectionUp = annuler.racine
	annuler.racine.NextSelectionDown = annuler.racine
	valider.racine.NextSelectionLeft = annuler.racine
	valider.racine.NextSelectionRight = annuler.racine
	valider.racine.NextSelectionUp = valider.racine
	valider.racine.NextSelectionDown = valider.racine
	boutonAnnuler, boutonConfirmer = annuler, valider

	placerFenetre(neuve, panneau, lignes, rangee)
	table.insert(
		connexions,
		neuve.cadre:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
			placerFenetre(neuve, panneau, lignes, rangee)
		end)
	)
	table.insert(connexions, annuler.racine.Activated:Connect(fermerConfirmation))
	table.insert(connexions, valider.racine.Activated:Connect(confirmer))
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
		table.insert(connexions, bouton.racine.Activated:Connect(demander))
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
	derniereRenaissances, dernierePrete, enAttente, ouverte, dispositionTactile = nil, nil, false, false, nil
end

return Renaissance
