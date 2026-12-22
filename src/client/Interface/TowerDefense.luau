--!strict
-- Tower defense côté client (spec 2026-12-22-tower-defense) : le lien entre le serveur, les écrans et la lecture 3D.
--   L'invite de la porte (tag EntreeTD) ouvre EntreeTD : Solo envoie LancerTD, Coop RejoindreSalleTD, et SallesTD montre
--   la salle (SalleTD). Les EvenementTD sont appliqués à l'état (VueTowerDefense), puis montrés (LectureTD, BarreTD) ;
--   « fin » ouvre FinTD. Pendant la partie, le HUD de l'usine et l'inventaire sont cachés, rendus à chaque sortie.
--   Terrain : la souris pose d'un clic ; au toucher on place le fantôme puis « Poser » ; à la manette le viseur, A / B,
--   L1 / R1 (robot), X (robot visé), Y (vague suivante). Clavier : 1 à 5 (robot), Q (annuler), E (poser), V (vague).
-- Rien n'est décidé ici : le serveur valide, l'interface montre et envoie des intentions.
local CollectionService = game:GetService("CollectionService")
local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Disposition = require(ReplicatedStorage.Partage.Disposition)
local Remotes = require(ReplicatedStorage.Partage.Remotes)
local ReglesTowerDefense = require(ReplicatedStorage.Partage.ReglesTowerDefense)
local VueTowerDefense = require(ReplicatedStorage.Partage.VueTowerDefense)
local LectureTD = require(script.Parent.Parent.LectureTD)
local BarreTD = require(script.Parent.BarreTD)
local CombatTour = require(script.Parent.CombatTour)
local EntreeTD = require(script.Parent.EntreeTD)
local FinTD = require(script.Parent.FinTD)
local PanneauTD = require(script.Parent.PanneauTD)
local PoseTD = require(script.Parent.PoseTD)
local Ressources = require(script.Parent.Ressources)
local SalleTD = require(script.Parent.SalleTD)

local ACTION = "TowerDefense"
local RAYON_TOUCHER = 48 -- px : autour d'un robot à l'écran, pour ouvrir son panneau
local CHIFFRES = {
	[Enum.KeyCode.One] = 1,
	[Enum.KeyCode.Two] = 2,
	[Enum.KeyCode.Three] = 3,
	[Enum.KeyCode.Four] = 4,
	[Enum.KeyCode.Five] = 5,
}

local TowerDefense = {}

local actif = false
local connexions: { RBXScriptConnection } = {}
local connexionsPartie: { RBXScriptConnection } = {}
local remotes: { [string]: RemoteEvent } = {}
local fil: thread? = nil
local partie: VueTowerDefense.Partie? = nil
local masque = false -- ressources de l'usine cachées
local selection: number? = nil -- robot dont le panneau est ouvert
local equipeQuittee: { string }? = nil -- partie quittée, dont la « fin » (gains) n'est pas encore arrivée

local function envoyer(nom: Remotes.Nom, ...: any)
	local remote = remotes[nom]
	if remote then
		remote:FireServer(...)
	end
end

local function rafraichir()
	local p = partie
	if not p or #connexionsPartie == 0 then
		return
	end
	local robot = if selection then p.robots[selection] else nil
	if not robot then
		selection = nil
	end
	BarreTD.actualiser(p, PoseTD.robot(), selection)
	if not PoseTD.robot() then
		if robot and selection then
			PoseTD.montrerPortee(LectureTD.position(selection), ReglesTowerDefense.portee(robot.robot, robot.palier))
		else
			PoseTD.montrerPortee(nil)
		end
	end
end

local function fermerPanneau()
	selection = nil
	GuiService.SelectedObject = nil
	rafraichir()
end

local function annuler()
	PoseTD.arreter()
	rafraichir()
end

local function choisir(robot: string)
	local p = partie
	if not p then
		return
	end
	selection = nil
	GuiService.SelectedObject = nil
	if PoseTD.robot() == robot then
		annuler()
		return
	end
	PoseTD.commencer(p, robot)
	rafraichir()
end

local function poser()
	local robot = PoseTD.robot()
	local colonne, rangee = PoseTD.case()
	if not (robot and colonne) then
		return -- fantôme rouge : on reste en mode pose
	end
	envoyer("PoserTD", robot, colonne, rangee)
	annuler()
end

--- Le robot à soi le plus proche de ce point de la fenêtre.
local function robotVise(ou: Vector2): number?
	local p, camera = partie, Workspace.CurrentCamera
	if not (p and camera) then
		return nil
	end
	local points: { VueTowerDefense.PointEcran } = {}
	for id, robot in p.robots do
		local position = if robot.proprietaire == p.moi then LectureTD.position(id) else nil
		if position then
			local ecran, visible = camera:WorldToViewportPoint(position)
			if visible then
				table.insert(points, { id = id, x = ecran.X, y = ecran.Y })
			end
		end
	end
	return VueTowerDefense.plusProche(points, ou.X, ou.Y, RAYON_TOUCHER)
end

local function viser(ou: Vector2)
	selection = robotVise(ou)
	rafraichir()
	if UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then
		GuiService.SelectedObject = BarreTD.focusPanneau()
	end
end

-- Entrées pendant la partie ---------------------------------------------------------------------------------------------

local function suivant(pas: number)
	local p = partie
	if not p then
		return
	end
	local rang = table.find(p.equipe, PoseTD.robot() or "") or (if pas > 0 then 0 else 1)
	choisir(p.equipe[(rang - 1 + pas) % #p.equipe + 1])
end

local function touche(_nom: string, etat: Enum.UserInputState, entree: InputObject): Enum.ContextActionResult
	local p, code = partie, entree.KeyCode
	if not p or etat ~= Enum.UserInputState.Begin then
		return Enum.ContextActionResult.Pass
	end
	local rang = CHIFFRES[code]
	if rang and p.equipe[rang] then
		choisir(p.equipe[rang])
	elseif code == Enum.KeyCode.ButtonL1 or code == Enum.KeyCode.ButtonR1 then
		suivant(if code == Enum.KeyCode.ButtonR1 then 1 else -1)
	elseif code == Enum.KeyCode.ButtonY or code == Enum.KeyCode.V then
		envoyer("VagueSuivanteTD")
		p.aAppele = true
		rafraichir()
	elseif code == Enum.KeyCode.ButtonX then
		local camera = Workspace.CurrentCamera
		if camera then
			viser(camera.ViewportSize / 2)
		end
	elseif GuiService.SelectedObject == nil and (code == Enum.KeyCode.ButtonA or code == Enum.KeyCode.E) then
		if not PoseTD.robot() then
			return Enum.ContextActionResult.Pass -- A fait sauter, comme d'habitude
		end
		poser()
	elseif code == Enum.KeyCode.ButtonB or code == Enum.KeyCode.Q then
		if PoseTD.robot() then
			annuler()
		elseif selection then
			fermerPanneau()
		else
			return Enum.ContextActionResult.Pass
		end
	else
		return Enum.ContextActionResult.Pass
	end
	return Enum.ContextActionResult.Sink
end

local function ecouterPartie()
	ContextActionService:BindActionAtPriority(
		ACTION,
		touche,
		false,
		Enum.ContextActionPriority.High.Value,
		Enum.KeyCode.One,
		Enum.KeyCode.Two,
		Enum.KeyCode.Three,
		Enum.KeyCode.Four,
		Enum.KeyCode.Five,
		Enum.KeyCode.E,
		Enum.KeyCode.Q,
		Enum.KeyCode.V,
		Enum.KeyCode.ButtonA,
		Enum.KeyCode.ButtonB,
		Enum.KeyCode.ButtonX,
		Enum.KeyCode.ButtonY,
		Enum.KeyCode.ButtonL1,
		Enum.KeyCode.ButtonR1
	)
	table.insert(
		connexionsPartie,
		UserInputService.InputBegan:Connect(function(entree: InputObject, traite: boolean)
			if traite or entree.UserInputType ~= Enum.UserInputType.MouseButton1 then
				return
			end
			local ou = UserInputService:GetMouseLocation()
			if BarreTD.couvre(ou) then
				return
			end
			if PoseTD.robot() then
				poser()
			else
				viser(ou)
			end
		end)
	)
	table.insert(
		connexionsPartie,
		UserInputService.TouchTapInWorld:Connect(function(ou: Vector2, traite: boolean)
			if traite or BarreTD.couvre(ou) then
				return
			end
			if PoseTD.robot() then
				PoseTD.toucher(ou) -- on ajuste ; « Poser » confirme
			else
				viser(ou)
			end
		end)
	)
	table.insert(
		connexionsPartie,
		UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(function()
			PoseTD.montrerViseur(true)
			rafraichir()
		end)
	)
	PoseTD.montrerViseur(true)
end

local function arreterEcoute()
	ContextActionService:UnbindAction(ACTION)
	for _, connexion in connexionsPartie do
		connexion:Disconnect()
	end
	table.clear(connexionsPartie)
	PoseTD.arreter()
	PoseTD.montrerViseur(false)
	selection = nil
	GuiService.SelectedObject = nil
end

-- Partie ----------------------------------------------------------------------------------------------------------------

--- Tout revient à l'usine : barre, terrain affiché, entrées, ressources.
local function retourUsine()
	arreterEcoute()
	partie = nil
	BarreTD.cacher()
	LectureTD.nettoyer()
	FinTD.cacher()
	SalleTD.cacher()
	if masque then
		masque = false
		Ressources.rendre()
	end
end

local function quitter()
	if partie and #connexionsPartie > 0 then
		equipeQuittee = partie.equipe
	end
	envoyer("QuitterTD")
	retourUsine()
end

local function commencer(debut: any)
	arreterEcoute()
	equipeQuittee = nil
	CombatTour.ceder() -- avant de prendre le terrain : l'arène rend la caméra
	EntreeTD.cacher()
	SalleTD.cacher()
	FinTD.cacher()
	masque = true
	Ressources.masquer()
	local p = VueTowerDefense.nouvelle(debut, Players.LocalPlayer.UserId)
	partie = p
	LectureTD.debut(p)
	BarreTD.debut(p)
	ecouterPartie()
end

local function recevoirEvenements(recu: unknown)
	if typeof(recu) ~= "table" then
		return
	end
	for _, ev in recu :: { any } do
		if ev.genre == "debut" then
			commencer(ev)
		elseif ev.genre == "fin" then
			-- `quittee` : le joueur a quitté, même si la partie s'est finie au même moment (victoire ou défaite).
			local p, quittee = partie, equipeQuittee
			equipeQuittee = nil
			if quittee or ev.raison == "depart" then
				local equipe = quittee or (if p then p.equipe else nil)
				retourUsine() -- déjà fait s'il a appuyé sur « Quitter » : il ne reste qu'à montrer ses gains
				if equipe then
					FinTD.afficher(ev, equipe, true)
				end
			elseif p then
				arreterEcoute()
				LectureTD.figer()
				BarreTD.cacher()
				FinTD.afficher(ev, p.equipe, false)
			end
		elseif partie then
			VueTowerDefense.appliquer(partie, ev)
			LectureTD.evenement(ev)
		end
	end
	rafraichir()
end

local function recevoirSalles(recu: unknown)
	if typeof(recu) ~= "table" then
		return
	end
	local salle = VueTowerDefense.maSalle(recu :: any, Players.LocalPlayer.UserId)
	if salle then
		CombatTour.cacher()
		EntreeTD.cacher()
		FinTD.cacher()
		SalleTD.montrer(salle)
	else
		SalleTD.cacher()
	end
end

local function ouvrirEntree(prompt: ProximityPrompt)
	if (partie and #connexionsPartie > 0) or SalleTD.estOuvert() then
		return
	end
	local objet: Instance? = prompt
	while objet do
		if CollectionService:HasTag(objet, Disposition.TAGS.entreeTD) then
			EntreeTD.afficher()
			return
		end
		objet = objet.Parent
	end
end

-- API ----------------------------------------------------------------------------------------------------------------

function TowerDefense.monter()
	if actif then
		return
	end
	actif = true
	EntreeTD.monter(function(carte: number, infini: boolean, equipe: { string }, coop: boolean)
		-- L'écran reste ouvert jusqu'à la réponse : en cas de refus (Message), le joueur peut encore choisir.
		envoyer(if coop then "RejoindreSalleTD" else "LancerTD", carte, infini, equipe)
	end)
	SalleTD.monter({
		pret = function(pret: boolean)
			envoyer("PretTD", pret)
		end,
		solo = function(salle)
			envoyer("LancerTD", salle.carte, salle.infini, EntreeTD.equipe())
		end,
		quitter = quitter,
	})
	BarreTD.monter({
		choisir = choisir,
		poser = poser,
		annuler = annuler,
		renforcer = function()
			if selection then
				envoyer("RenforcerTD", selection)
			end
		end,
		vendre = function()
			if selection then
				envoyer("VendreTD", selection)
				fermerPanneau()
			end
		end,
		fermer = fermerPanneau,
		suivante = function()
			if partie then
				envoyer("VagueSuivanteTD")
				partie.aAppele = true
				rafraichir()
			end
		end,
		vitesse = function()
			if partie then
				envoyer("VitesseTD", partie.horloge.rythme == 1)
			end
		end,
		quitter = quitter,
	})
	FinTD.monter(function()
		envoyer("RejouerTD")
	end, quitter)
	PanneauTD.monter()
	table.insert(connexions, ProximityPromptService.PromptTriggered:Connect(ouvrirEntree))
	fil = task.spawn(function()
		local ok, erreur = pcall(function()
			for _, nom: Remotes.Nom in
				{
					"LancerTD",
					"RejoindreSalleTD",
					"PretTD",
					"PoserTD",
					"RenforcerTD",
					"VendreTD",
					"VagueSuivanteTD",
					"VitesseTD",
					"RejouerTD",
					"QuitterTD",
				} :: { Remotes.Nom }
			do
				remotes[nom] = Remotes.obtenir(nom)
			end
			table.insert(connexions, Remotes.obtenir("EvenementTD").OnClientEvent:Connect(recevoirEvenements))
			table.insert(connexions, Remotes.obtenir("SallesTD").OnClientEvent:Connect(recevoirSalles))
		end)
		if not ok then
			warn(`[TowerDefense] remotes introuvables : {erreur}`)
		end
	end)
end

function TowerDefense.detruire()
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
	retourUsine()
	PanneauTD.detruire()
	FinTD.detruire()
	BarreTD.detruire()
	SalleTD.detruire()
	EntreeTD.detruire()
	table.clear(remotes)
end

return TowerDefense
