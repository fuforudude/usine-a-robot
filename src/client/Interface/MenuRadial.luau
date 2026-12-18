--!strict
-- Menu radial du combat tour par tour (spec 2026-12-18-v3-combat-tour-par-tour) : au tour d'un robot du joueur, ses trois
-- capacités en arc au-dessus de lui (base, spéciale avec sa recharge, passive grisée), et sous l'écran le nom et la
-- description de la capacité survolée ou sélectionnée. Une capacité qui vise un ennemi ou un allié fait ensuite
-- apparaître un anneau sur chaque cible possible (VueCombat.cibles) : on touche la cible. Souris, toucher et manette
-- (sélection GuiService, B pour revenir) ; au clavier, 1 et 2 choisissent la base et la spéciale.
-- Rien n'est décidé ici : le choix part au serveur (ChoisirCapacite), qui l'ignore s'il est invalide.
local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Reglages = require(ReplicatedStorage.Partage.Reglages)
local VueCombat = require(ReplicatedStorage.Partage.VueCombat)
local LectureTour = require(script.Parent.Parent.LectureTour)
local BoutonComposant = require(script.Parent.Composants.Bouton)
local Cadre = require(script.Parent.Composants.Cadre)
local Style = require(script.Parent.Style)
local Textes = require(script.Parent.Textes)

export type Choix = "base" | "speciale"
export type Envoi = (capacite: Choix, cible: string?) -> ()

local TAILLE = 68 -- px : côté d'un bouton de capacité (au moins 48 au toucher)
local RAYON = 96 -- px : distance du robot aux boutons
local ANNEAU = 84 -- px : côté de l'anneau d'une cible
local ACTION_BASE = "TourCapaciteBase"
local ACTION_SPECIALE = "TourCapaciteSpeciale"
local ACTION_RETOUR = "TourCapaciteRetour"

local MenuRadial = {}

local ecran: ScreenGui? = nil
local info: Frame? = nil
local infoTitre: TextLabel? = nil
local infoTexte: TextLabel? = nil
local elements: { Instance } = {} -- boutons et anneaux du menu ouvert
local connexions: { RBXScriptConnection } = {}
local ouvert = false

local function manette(): boolean
	return string.sub(UserInputService:GetLastInputType().Name, 1, 7) == "Gamepad"
end

local function decrire(titre: string, texte: string)
	if infoTitre and infoTexte then
		infoTitre.Text = titre
		infoTexte.Text = texte
	end
end

local function vider()
	for _, connexion in connexions do
		connexion:Disconnect()
	end
	table.clear(connexions)
	for _, element in elements do
		element:Destroy()
	end
	table.clear(elements)
	ContextActionService:UnbindAction(ACTION_BASE)
	ContextActionService:UnbindAction(ACTION_SPECIALE)
	ContextActionService:UnbindAction(ACTION_RETOUR)
	LectureTour.marquerCibles(nil)
end

local function zone(): Vector2
	local camera = Workspace.CurrentCamera
	return if camera then camera.ViewportSize else Vector2.new(1280, 720)
end

--- Point d'ancrage du menu : le robot à l'écran, sinon le bas du centre.
local function ancre(acteur: string): Vector2
	local taille = zone()
	return LectureTour.ecran(acteur) or Vector2.new(taille.X / 2, taille.Y * 0.7)
end

local function placer(objet: GuiObject, x: number, y: number, taille: number)
	local z = zone()
	local p = VueCombat.dansEcran(x, y, taille, z.X, z.Y, 8)
	objet.AnchorPoint = Vector2.new(0.5, 0.5)
	objet.Position = UDim2.fromOffset(p.x, p.y)
end

local function rond(bouton: BoutonComposant.Bouton)
	for _, coins in { bouton.racine:FindFirstChildOfClass("UICorner"), bouton.face:FindFirstChildOfClass("UICorner") } do
		if coins then
			coins.CornerRadius = UDim.new(0.5, 0)
		end
	end
end

--- Un bouton de capacité, rond, avec son nom dessous et, en recharge, le nombre de tours par-dessus.
local function boutonCapacite(
	parent: Instance,
	nom: string,
	symbole: string,
	titre: string,
	couleur: Color3,
	actif: boolean,
	recharge: number
): BoutonComposant.Bouton
	local bouton = BoutonComposant.creer(parent, nom, symbole, couleur, Vector2.new(48, 48))
	bouton.racine.Size = UDim2.fromOffset(TAILLE, TAILLE)
	rond(bouton)
	bouton.texte.Size = UDim2.fromScale(0.7, 0.6)
	local legende = Instance.new("Frame")
	legende.Name = "Legende"
	legende.AnchorPoint = Vector2.new(0.5, 0)
	legende.Position = UDim2.new(0.5, 0, 1, 4)
	legende.Size = UDim2.fromOffset(120, 22)
	legende.BackgroundColor3 = Style.COULEURS.fondSombre
	legende.BackgroundTransparency = 0.2
	legende.BorderSizePixel = 0
	local coins = Instance.new("UICorner")
	coins.CornerRadius = UDim.new(0.5, 0)
	coins.Parent = legende
	Style.contour(legende, 1.5, Style.assombrir(couleur, 0.3))
	local texte = Style.texte(legende, "Texte", titre, { gras = true, tailleMin = 10, tailleMax = 14 })
	texte.Size = UDim2.fromScale(0.92, 1)
	texte.Position = UDim2.fromScale(0.04, 0)
	legende.Parent = bouton.racine
	if recharge > 0 then
		local voile = Style.texte(bouton.face, "Recharge", string.format(Textes.tourRecharge, recharge), {
			titre = true,
			contour = 2,
			couleur = Style.COULEURS.argent,
			tailleMax = 34,
		})
		voile.ZIndex = 3
		bouton.texte.Visible = false
	end
	BoutonComposant.activer(bouton, actif)
	-- Grisé mais survolable et sélectionnable : sa description s'affiche quand même (le clic ne fait rien).
	bouton.racine.Interactable = true
	return bouton
end

--- L'anneau d'une cible possible, centré sur le robot, avec son nom.
local function anneau(parent: Instance, id: string, nom: string, couleur: Color3, surChoix: () -> ()): TextButton
	local bouton = Instance.new("TextButton")
	bouton.Name = id
	bouton.Text = ""
	bouton.AutoButtonColor = false
	bouton.Size = UDim2.fromOffset(ANNEAU, ANNEAU)
	bouton.BackgroundColor3 = couleur
	bouton.BackgroundTransparency = 0.8
	bouton.Selectable = true
	local coins = Instance.new("UICorner")
	coins.CornerRadius = UDim.new(0.5, 0)
	coins.Parent = bouton
	local trait = Style.contour(bouton, 4, couleur)
	local echelle = Instance.new("UIScale")
	echelle.Parent = bouton
	local selection = Instance.new("Frame")
	selection.BackgroundTransparency = 1
	selection.Size = UDim2.fromScale(1, 1)
	local coinsSelection = Instance.new("UICorner")
	coinsSelection.CornerRadius = UDim.new(0.5, 0)
	coinsSelection.Parent = selection
	Style.contour(selection, 3, Color3.new(1, 1, 1))
	bouton.SelectionImageObject = selection
	local etiquette = Style.texte(bouton, "Nom", nom, { gras = true, contour = 1.5, tailleMin = 10, tailleMax = 14 })
	etiquette.AnchorPoint = Vector2.new(0.5, 0)
	etiquette.Position = UDim2.new(0.5, 0, 1, 2)
	etiquette.Size = UDim2.fromOffset(130, 20)
	local function survol(actif: boolean)
		TweenService:Create(echelle, TweenInfo.new(0.12), { Scale = if actif then 1.08 else 1 }):Play()
		TweenService:Create(bouton, TweenInfo.new(0.12), { BackgroundTransparency = if actif then 0.55 else 0.8 })
			:Play()
		trait.Thickness = if actif then 5 else 4
	end
	table.insert(
		connexions,
		bouton.MouseEnter:Connect(function()
			survol(true)
		end)
	)
	table.insert(
		connexions,
		bouton.MouseLeave:Connect(function()
			survol(false)
		end)
	)
	table.insert(
		connexions,
		bouton.SelectionGained:Connect(function()
			survol(true)
		end)
	)
	table.insert(
		connexions,
		bouton.SelectionLost:Connect(function()
			survol(false)
		end)
	)
	local son = Instance.new("Sound")
	son.SoundId = Style.SON_CLIC
	son.Volume = 0.5
	son.Parent = bouton
	table.insert(
		connexions,
		bouton.Activated:Connect(function()
			SoundService:PlayLocalSound(son)
			surChoix()
		end)
	)
	-- Pulsation douce (une seule fois, 0,25 s) pour attirer l'œil.
	echelle.Scale = 0.8
	TweenService:Create(echelle, TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 })
		:Play()
	bouton.Parent = parent
	return bouton
end

local function nomRobot(robot: string): string
	local achat = Reglages.PAR_ID[robot]
	return if achat then achat.nom else robot
end

local ouvrirCapacites: (acteur: string, robot: string, recharge: number, envoyer: Envoi) -> ()

--- Deuxième temps : les anneaux des cibles possibles ; Retour (bouton, B, Retour arrière) revient aux capacités.
local function choisirCible(
	acteur: string,
	robot: string,
	recharge: number,
	capacite: "base" | "speciale",
	definition: Reglages.Capacite,
	envoyer: Envoi
)
	local parent = ecran
	if not parent then
		return
	end
	vider()
	local etat = LectureTour.etat()
	local ids = VueCombat.cibles(etat, acteur, definition.cible)
	local couleur = if definition.cible == "allie" then Style.COULEURS.accent else Style.COULEURS.danger
	LectureTour.marquerCibles(ids, couleur)
	decrire(string.format(Textes.tourChoisirCible, definition.nom), definition.description)
	local anneaux: { TextButton } = {}
	for _, id in ids do
		local c = etat[id]
		local bouton = anneau(parent, id, if c then nomRobot(c.robot) else id, couleur, function()
			vider()
			MenuRadial.fermer()
			envoyer(capacite, id)
		end)
		local p = LectureTour.ecran(id) or ancre(acteur)
		placer(bouton, p.X, p.Y, ANNEAU)
		table.insert(elements, bouton)
		table.insert(anneaux, bouton)
	end
	table.sort(anneaux, function(a, b)
		return a.Position.X.Offset < b.Position.X.Offset
	end)
	local function retour()
		ouvrirCapacites(acteur, robot, recharge, envoyer)
	end
	local base = ancre(acteur)
	local boutonRetour = BoutonComposant.creer(parent, "Retour", Textes.tourRetour, Style.COULEURS.fondClair)
	boutonRetour.racine.Size = UDim2.fromOffset(110, 48)
	placer(boutonRetour.racine, base.X, base.Y + 70, 110)
	table.insert(elements, boutonRetour.racine)
	table.insert(connexions, boutonRetour.racine.Activated:Connect(retour))
	ContextActionService:BindActionAtPriority(ACTION_RETOUR, function(_nom, etatEntree)
		if etatEntree == Enum.UserInputState.Begin then
			retour()
		end
		return Enum.ContextActionResult.Sink
	end, false, Enum.ContextActionPriority.High.Value, Enum.KeyCode.ButtonB, Enum.KeyCode.Backspace)
	if manette() then
		GuiService.SelectedObject = anneaux[1] or boutonRetour.racine
	end
end

--- Premier temps : les trois capacités en arc au-dessus du robot.
ouvrirCapacites = function(acteur: string, robot: string, recharge: number, envoyer: Envoi)
	local parent = ecran
	local robotCombat = Reglages.COMBAT.robots[robot]
	if not (parent and robotCombat) then
		return
	end
	vider()
	local function choisir(capacite: "base" | "speciale")
		local definition = if capacite == "base" then robotCombat.base else robotCombat.speciale
		if capacite == "speciale" and recharge > 0 then
			return
		end
		if VueCombat.aCible(definition.cible) then
			choisirCible(acteur, robot, recharge, capacite, definition, envoyer)
		else
			vider()
			MenuRadial.fermer()
			envoyer(capacite, nil)
		end
	end
	local centre = ancre(acteur)
	local places = VueCombat.arc(3, RAYON)
	local capacites: {
		{
			nom: string,
			symbole: string,
			couleur: Color3,
			actif: boolean,
			recharge: number,
			titre: string,
			description: string,
			choix: ("base" | "speciale")?,
		}
	} =
		{
			{
				nom = "Base",
				symbole = "1",
				couleur = Style.COULEURS.info,
				actif = true,
				recharge = 0,
				titre = robotCombat.base.nom,
				description = robotCombat.base.description,
				choix = "base" :: Choix,
			},
			{
				nom = "Speciale",
				symbole = "2",
				couleur = Style.COULEURS.violet,
				actif = recharge <= 0,
				recharge = recharge,
				titre = robotCombat.speciale.nom,
				description = robotCombat.speciale.description,
				choix = "speciale" :: Choix,
			},
			{
				nom = "Passive",
				symbole = Textes.tourPassive,
				couleur = Style.COULEURS.inactif,
				actif = false,
				recharge = 0,
				titre = robotCombat.passive.nom,
				description = robotCombat.passive.description,
				choix = nil,
			},
		}
	local premier: GuiObject? = nil
	for rang, capacite in capacites do
		local bouton = boutonCapacite(
			parent,
			capacite.nom,
			capacite.symbole,
			capacite.titre,
			capacite.couleur,
			capacite.actif,
			capacite.recharge
		)
		local p = places[rang]
		placer(bouton.racine, centre.X + p.x, centre.Y + p.y, TAILLE + 40)
		table.insert(elements, bouton.racine)
		local function montrer()
			decrire(capacite.titre, capacite.description)
		end
		table.insert(connexions, bouton.racine.MouseEnter:Connect(montrer))
		table.insert(connexions, bouton.racine.SelectionGained:Connect(montrer))
		local choix = capacite.choix
		if choix then
			table.insert(
				connexions,
				bouton.racine.Activated:Connect(function()
					choisir(choix :: Choix)
				end)
			)
			if capacite.actif and not premier then
				premier = bouton.racine
			end
		end
		bouton.echelle.Scale = 0.6
		TweenService:Create(bouton.echelle, TweenInfo.new(0.18, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
			Scale = 1,
		}):Play()
	end
	decrire(string.format(Textes.tourAuJoueur, nomRobot(robot)), robotCombat.base.description)
	ContextActionService:BindActionAtPriority(ACTION_BASE, function(_nom, etatEntree)
		if etatEntree == Enum.UserInputState.Begin then
			choisir("base")
		end
		return Enum.ContextActionResult.Sink
	end, false, Enum.ContextActionPriority.High.Value, Enum.KeyCode.One, Enum.KeyCode.KeypadOne)
	ContextActionService:BindActionAtPriority(ACTION_SPECIALE, function(_nom, etatEntree)
		if etatEntree == Enum.UserInputState.Begin then
			choisir("speciale")
		end
		return Enum.ContextActionResult.Sink
	end, false, Enum.ContextActionPriority.High.Value, Enum.KeyCode.Two, Enum.KeyCode.KeypadTwo)
	if manette() then
		GuiService.SelectedObject = premier
	end
end

function MenuRadial.monter()
	if ecran then
		return
	end
	local neuf = Style.creerEcran("MenuRadial", 20)
	neuf.ScreenInsets = Enum.ScreenInsets.None -- mêmes coordonnées que WorldToViewportPoint
	-- Description de la capacité, en bas au centre, dans un cadre du jeu.
	local cadre = Cadre.panneau(neuf, "Info", { rivets = false })
	local racine = cadre.racine
	racine.AnchorPoint = Vector2.new(0.5, 1)
	racine.Position = UDim2.new(0.5, 0, 1, -10)
	racine.Size = UDim2.new(0.5, 0, 0, 64)
	local limite = Instance.new("UISizeConstraint")
	limite.MinSize = Vector2.new(260, 56)
	limite.MaxSize = Vector2.new(520, 72)
	limite.Parent = racine
	local titre =
		Style.texte(cadre.contenu, "Titre", "", { titre = true, contour = 1.5, tailleMin = 12, tailleMax = 20 })
	titre.Position = UDim2.fromScale(0.04, 0.04)
	titre.Size = UDim2.fromScale(0.92, 0.44)
	local texte = Style.texte(cadre.contenu, "Description", "", {
		couleur = Style.COULEURS.texteDiscret,
		tailleMin = 11,
		tailleMax = 16,
	})
	texte.Position = UDim2.fromScale(0.04, 0.5)
	texte.Size = UDim2.fromScale(0.92, 0.46)
	info, infoTitre, infoTexte = racine, titre, texte
	racine.Visible = false
	neuf.Parent = Style.interfaceJoueur()
	ecran = neuf
end

--- Ouvre le menu au tour du robot `acteur` (id « J1 »…) de type `robot`, sa spéciale à `recharge` tours.
--- `envoyer(capacite, cible)` est appelé une fois, au choix complet.
function MenuRadial.ouvrir(acteur: string, robot: string, recharge: number, envoyer: Envoi)
	local e = ecran
	if not e then
		return
	end
	ouvert = true
	e.Enabled = true
	if info then
		info.Visible = true
	end
	ouvrirCapacites(acteur, robot, recharge, envoyer)
end

function MenuRadial.fermer()
	vider()
	if ouvert then
		local selection = GuiService.SelectedObject
		if selection and ecran and selection:IsDescendantOf(ecran) then
			GuiService.SelectedObject = nil
		end
	end
	ouvert = false
	if info then
		info.Visible = false
	end
	if ecran then
		ecran.Enabled = false
	end
end

function MenuRadial.estOuvert(): boolean
	return ouvert
end

function MenuRadial.detruire()
	MenuRadial.fermer()
	if ecran then
		ecran:Destroy()
	end
	ecran, info, infoTitre, infoTexte = nil, nil, nil, nil
end

return MenuRadial
