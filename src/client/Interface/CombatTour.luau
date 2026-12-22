--!strict
-- Combats tour par tour côté client (spec 2026-12-18-v3-combat-tour-par-tour) : le lien entre le serveur, les écrans et
-- la lecture 3D.
--   L'invite de l'arène (part taguée Disposition.TAGS.entreeArene, point d'entrée V2 réutilisé) ouvre ChoixEquipe, qui
--   envoie LancerEtape. Le serveur répond par des EvenementCombat, joués ici un par un, dans l'ordre d'arrivée :
--   « debut » pose l'arène (LectureTour), masque les ressources de l'usine (Hud) et l'inventaire de Roblox ; « tour » met l'acteur en avant et,
--   au tour d'un robot du joueur (choix), ouvre le MenuRadial, qui envoie ChoisirCapacite ; « action » joue la
--   capacité ; « fin » ouvre FinTour (Combat suivant = LancerEtape, Retour à l'usine = QuitterCombat) ; « vitesse »
--   met à jour le bouton x2 de la barre du combat (VitesseCombat).
-- Rien n'est décidé ici : le serveur valide, l'interface montre et envoie des intentions.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui = game:GetService("StarterGui")

local Disposition = require(ReplicatedStorage.Partage.Disposition)
local FileLecture = require(ReplicatedStorage.Partage.FileLecture)
local MoteurCombat = require(ReplicatedStorage.Partage.MoteurCombat)
local Remotes = require(ReplicatedStorage.Partage.Remotes)
local LectureTour = require(script.Parent.Parent.LectureTour)
local AmeliorationRobots = require(script.Parent.AmeliorationRobots)
local ArgentTest = require(script.Parent.ArgentTest)
local BoutonComposant = require(script.Parent.Composants.Bouton)
local Cadre = require(script.Parent.Composants.Cadre)
local ChoixEquipe = require(script.Parent.ChoixEquipe)
local FinTour = require(script.Parent.FinTour)
local Hud = require(script.Parent.Hud)
local MenuRadial = require(script.Parent.MenuRadial)
local Style = require(script.Parent.Style)
local Textes = require(script.Parent.Textes)

type Evenement = MoteurCombat.Evenement

local RELANCE_CHOIX = 3 -- s : sans « action » du serveur après un choix (refusé), le menu se rouvre

local CombatTour = {}

local actif = false
local connexions: { RBXScriptConnection } = {}
local suivis: { [Instance]: { RBXScriptConnection } } = {}
local fil: thread? = nil
local remotes: { [string]: RemoteEvent } = {}

local jouer: (ev: Evenement) -> () -- défini plus bas : la file en a besoin avant
local lecture = FileLecture.nouvelle(
	function(ev: Evenement)
		jouer(ev)
	end,
	nil,
	function(erreur: unknown, ev: Evenement)
		warn(`[CombatTour] événement {ev.genre} : {erreur}`)
	end
)
local enCombat = false -- l'arène est montrée (du « debut » au retour à l'usine)
local equipe: { string } = {} -- robots du joueur dans le combat en cours (J1, J2, J3)
local etapeCourante = 0
local rapide = false
local choixEnvoye = 0 -- numéro du dernier choix envoyé (relance du menu)

-- Barre du combat (haut de l'écran) : étape et manche, vitesse x2, abandon.
local barre: ScreenGui? = nil
local titreBarre: TextLabel? = nil
local boutonVitesse: BoutonComposant.Bouton? = nil

local function envoyer(nom: Remotes.Nom, ...: any)
	local remote = remotes[nom]
	if remote then
		remote:FireServer(...)
	end
end

local function montrerBarre(visible: boolean)
	if barre then
		barre.Enabled = visible
	end
end

local function colorerVitesse()
	if boutonVitesse then
		BoutonComposant.colorer(boutonVitesse, if rapide then Style.COULEURS.accent else Style.COULEURS.fondClair)
	end
end

-- La barre d'outils de Roblox (armes, potions). Désactivée, ses touches et gâchettes n'équipent plus rien : sans outil en
-- main, aucun clic ne frappe ni ne tire (Attaque n'écoute que Tool.Activated). L'état survit à la réapparition.
local function montrerInventaire(visible: boolean)
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, visible)
end

local function rangerArme()
	local personnage = Players.LocalPlayer.Character
	local humanoide = if personnage then personnage:FindFirstChildOfClass("Humanoid") else nil
	if humanoide then
		humanoide:UnequipTools()
	end
end

--- L'arène se vide et l'usine revient : caméra, ressources, inventaire, barre.
local function retourUsine()
	enCombat = false
	choixEnvoye += 1
	lecture.vider()
	MenuRadial.fermer()
	FinTour.cacher()
	LectureTour.nettoyer()
	montrerBarre(false)
	montrerInventaire(true)
	Hud.afficher()
	ArgentTest.afficher()
end

local function quitter()
	envoyer("QuitterCombat")
	retourUsine()
end

local function ouvrirChoix()
	if enCombat or AmeliorationRobots.estOuvert() then
		return
	end
	ChoixEquipe.afficher()
end

-- Événements --------------------------------------------------------------------------------------------------------

local function ouvrirMenu(acteur: string, recharge: number)
	local c = LectureTour.etat()[acteur]
	if not c then
		return
	end
	MenuRadial.ouvrir(acteur, c.robot, recharge, function(capacite, cible)
		envoyer("ChoisirCapacite", capacite, cible)
		choixEnvoye += 1
		local numero = choixEnvoye
		task.delay(RELANCE_CHOIX, function()
			-- Toujours le même tour, rien n'est venu : le serveur a ignoré le choix (cible morte entre-temps...).
			if enCombat and choixEnvoye == numero and not MenuRadial.estOuvert() then
				ouvrirMenu(acteur, recharge)
			end
		end)
	end)
end

function jouer(ev: Evenement)
	if ev.genre == "debut" then
		ChoixEquipe.cacher()
		AmeliorationRobots.cacher()
		FinTour.cacher()
		MenuRadial.fermer()
		enCombat = true
		etapeCourante = ev.etape
		rapide = ev.vitesse >= 2
		colorerVitesse()
		table.clear(equipe)
		local joueurs: { MoteurCombat.CombattantVu } = {}
		for _, c in ev.combattants do
			if c.camp == "joueur" then
				table.insert(joueurs, c)
			end
		end
		table.sort(joueurs, function(a, b)
			return a.id < b.id
		end)
		for _, c in joueurs do
			table.insert(equipe, c.robot)
		end
		Hud.cacher()
		ArgentTest.cacher()
		montrerInventaire(false)
		rangerArme()
		if titreBarre then
			titreBarre.Text = string.format(Textes.tourBandeau, ev.etape, 1)
		end
		montrerBarre(true)
		LectureTour.debut(ev)
	elseif not enCombat then
		return -- un événement d'un combat quitté
	elseif ev.genre == "tour" then
		MenuRadial.fermer()
		if titreBarre then
			titreBarre.Text = string.format(Textes.tourBandeau, etapeCourante, ev.manche)
		end
		LectureTour.tour(ev)
		if ev.choix then
			choixEnvoye += 1
			ouvrirMenu(ev.acteur, ev.recharge)
		end
	elseif ev.genre == "action" then
		choixEnvoye += 1
		MenuRadial.fermer()
		LectureTour.action(ev)
	elseif ev.genre == "fin" then
		MenuRadial.fermer()
		LectureTour.marquerCibles(nil)
		if ev.abandon then
			retourUsine()
		else
			FinTour.afficher(ev, table.clone(equipe))
		end
	elseif ev.genre == "vitesse" then
		rapide = ev.vitesse >= 2
		colorerVitesse()
	end
end

local function recevoir(brut: unknown)
	if typeof(brut) ~= "table" or typeof((brut :: { [string]: unknown }).genre) ~= "string" then
		return
	end
	local ev = brut :: Evenement
	if ev.genre == "vitesse" then
		jouer(ev) -- tout de suite : ce n'est pas une étape du combat
		return
	end
	lecture.recevoir(ev) -- joué dans l'ordre : chaque événement attend la fin du précédent (animations)
end

-- Barre du combat ----------------------------------------------------------------------------------------------------

local function monterBarre()
	local ecran = Style.creerEcran("BarreCombat", 15)
	local cadre = Cadre.panneau(ecran, "Etape", { rivets = false })
	local racine = cadre.racine
	racine.AnchorPoint = Vector2.new(0.5, 0)
	racine.Position = UDim2.new(0.5, 0, 0, 6)
	racine.Size = UDim2.new(0.3, 0, 0, 44)
	local limite = Instance.new("UISizeConstraint")
	limite.MinSize = Vector2.new(170, 40)
	limite.MaxSize = Vector2.new(320, 50)
	limite.Parent = racine
	titreBarre =
		Style.texte(cadre.contenu, "Titre", "", { titre = true, contour = 1.5, tailleMin = 12, tailleMax = 22 })

	local actions = Instance.new("Frame")
	actions.Name = "Actions"
	actions.AnchorPoint = Vector2.new(1, 0)
	actions.BackgroundTransparency = 1
	actions.Position = UDim2.new(1, -6, 0, 6)
	actions.Size = UDim2.fromOffset(240, 52)
	local liste = Instance.new("UIListLayout")
	liste.FillDirection = Enum.FillDirection.Horizontal
	liste.HorizontalAlignment = Enum.HorizontalAlignment.Right
	liste.Padding = UDim.new(0, 8)
	liste.SortOrder = Enum.SortOrder.LayoutOrder
	liste.Parent = actions
	local vitesse =
		BoutonComposant.creer(actions, "Vitesse", Textes.tourVitesse, Style.COULEURS.fondClair, Vector2.new(56, 48))
	vitesse.racine.Size = UDim2.fromOffset(64, 50)
	vitesse.racine.LayoutOrder = 1
	local abandon =
		BoutonComposant.creer(actions, "Abandon", Textes.tourQuitter, Style.COULEURS.danger, Vector2.new(120, 48))
	abandon.racine.Size = UDim2.fromOffset(140, 50)
	abandon.racine.LayoutOrder = 2
	actions.Parent = ecran
	boutonVitesse = vitesse
	table.insert(
		connexions,
		vitesse.racine.Activated:Connect(function()
			envoyer("VitesseCombat", not rapide)
		end)
	)
	table.insert(connexions, abandon.racine.Activated:Connect(quitter))
	ecran.Parent = Style.interfaceJoueur()
	barre = ecran
end

-- Entrée de l'arène (reprise de l'écran V2) ---------------------------------------------------------------------------

local function suivreEntree(instance: Instance)
	if suivis[instance] then
		return
	end
	local liste: { RBXScriptConnection } = {}
	suivis[instance] = liste
	local branche: { [Instance]: boolean } = {}
	local function brancher(candidat: Instance)
		if candidat:IsA("ProximityPrompt") and not branche[candidat] then
			branche[candidat] = true
			table.insert(liste, (candidat :: ProximityPrompt).Triggered:Connect(ouvrirChoix))
		end
	end
	brancher(instance)
	for _, enfant in instance:GetDescendants() do
		brancher(enfant)
	end
	table.insert(liste, instance.DescendantAdded:Connect(brancher))
end

local function oublierEntree(instance: Instance)
	local liste = suivis[instance]
	if liste then
		for _, connexion in liste do
			connexion:Disconnect()
		end
		suivis[instance] = nil
	end
end

-- API ----------------------------------------------------------------------------------------------------------------

function CombatTour.monter()
	if actif then
		return
	end
	actif = true
	MenuRadial.monter()
	ChoixEquipe.monter()
	AmeliorationRobots.monter()
	FinTour.monter()
	monterBarre()
	ChoixEquipe.surAmeliorer(function()
		ChoixEquipe.cacher()
		AmeliorationRobots.afficher(ChoixEquipe.afficher)
	end)
	FinTour.brancher(function(etape: number)
		-- L'écran reste ouvert jusqu'au « debut » : si le serveur refuse (Message), le joueur peut encore choisir.
		envoyer("LancerEtape", table.clone(equipe), etape)
	end, quitter)

	local tag = Disposition.TAGS.entreeArene
	table.insert(connexions, CollectionService:GetInstanceAddedSignal(tag):Connect(suivreEntree))
	table.insert(connexions, CollectionService:GetInstanceRemovedSignal(tag):Connect(oublierEntree))
	for _, instance in CollectionService:GetTagged(tag) do
		suivreEntree(instance)
	end
	fil = task.spawn(function()
		local ok, erreur = pcall(function()
			remotes.LancerEtape = Remotes.obtenir("LancerEtape")
			remotes.ChoisirCapacite = Remotes.obtenir("ChoisirCapacite")
			remotes.VitesseCombat = Remotes.obtenir("VitesseCombat")
			remotes.QuitterCombat = Remotes.obtenir("QuitterCombat")
			table.insert(connexions, Remotes.obtenir("EvenementCombat").OnClientEvent:Connect(recevoir))
		end)
		if not ok then
			warn(`[CombatTour] remotes du combat introuvables : {erreur}`)
		end
	end)
end

--- Rien à afficher d'office : les écrans s'ouvrent à l'invite de l'arène.
function CombatTour.afficher() end

function CombatTour.cacher()
	ChoixEquipe.cacher()
	AmeliorationRobots.cacher()
end

function CombatTour.detruire()
	if not actif then
		return
	end
	actif = false
	if fil and coroutine.status(fil) == "suspended" then
		task.cancel(fil)
	end
	fil = nil
	for _, connexion in connexions do
		connexion:Disconnect()
	end
	table.clear(connexions)
	for instance in suivis do
		oublierEntree(instance)
	end
	lecture.vider()
	enCombat = false
	montrerInventaire(true)
	LectureTour.nettoyer()
	if barre then
		barre:Destroy()
		barre, titreBarre, boutonVitesse = nil, nil, nil
	end
	FinTour.detruire()
	AmeliorationRobots.detruire()
	ChoixEquipe.detruire()
	MenuRadial.detruire()
	table.clear(remotes)
end

return CombatTour
