--!strict
-- Fenêtre modale commune aux écrans de combat : voile, panneau (Composants/Cadre) à bandeau de titre, bouton de fermeture
-- de 48 px dans le bandeau, fermeture à la manette (B) et au clavier (Retour arrière), focus manette sur un bouton à
-- l'ouverture. La taille du panneau vient d'une fonction pure (MiseEnPageCombat) et suit la zone de l'écran ; le contenu se
-- place dans `contenu` (en pixels) quand `surTaille` est appelée.
local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local MiseEnPageCombat = require(ReplicatedStorage.Partage.MiseEnPageCombat)
local BoutonComposant = require(script.Parent.Bouton)
local Cadre = require(script.Parent.Cadre)
local Icones = require(script.Parent.Icones)
local Style = require(script.Parent.Parent.Style)

export type Options = {
	nom: string, -- nom des ScreenGui ; sert aussi d'identifiant de l'action de fermeture
	ordre: number, -- DisplayOrder de la fenêtre (le voile est un cran dessous)
	titre: string,
	couleur: Color3, -- bandeau
	taille: (number, number) -> (number, number), -- zone (px) -> largeur, hauteur du panneau
	surTaille: ((number, number) -> ())?, -- panneau (px) : le contenu se replace
	surFermer: (() -> ())?, -- après la fermeture, par le bouton, B ou Retour arrière
}

export type Fenetre = {
	options: Options,
	modale: Style.Modale,
	panneau: Frame,
	contenu: Frame,
	bandeau: Frame,
	echelle: UIScale,
	fermer: BoutonComposant.Bouton,
	ouvert: boolean,
	focus: GuiObject?, -- bouton sélectionné à la manette à l'ouverture
	selectionAvant: GuiObject?,
	connexions: { RBXScriptConnection },
}

local Fenetre = {}

local function appliquerTaille(f: Fenetre)
	local zone = Style.zoneSure(f.modale.ecrans[2])
	local l, h = f.options.taille(zone.X, zone.Y)
	f.panneau.Size = UDim2.fromOffset(l, h)
	local bandeau = MiseEnPageCombat.bandeau(h)
	f.bandeau.Size = UDim2.new(1, 0, 0, bandeau)
	f.contenu.Position = UDim2.fromOffset(0, bandeau)
	f.contenu.Size = UDim2.new(1, 0, 1, -bandeau)
	if f.options.surTaille then
		f.options.surTaille(l, h)
	end
end

--- Crée la fenêtre, cachée (ScreenGui désactivés) jusqu'à Fenetre.ouvrir.
function Fenetre.creer(options: Options): Fenetre
	local modale = Style.creerModale(options.nom, options.ordre)
	local cadre = Cadre.panneau(modale.cadre, "Panneau", { titre = options.titre, couleurBandeau = options.couleur })
	local panneau = cadre.racine
	panneau.AnchorPoint = Vector2.new(0.5, 0.5)
	panneau.Position = UDim2.fromScale(0.5, 0.5)
	local echelle = Instance.new("UIScale")
	echelle.Parent = panneau
	local face = panneau:FindFirstChild("Face") :: Frame
	local bandeau = face:FindFirstChild("Bandeau") :: Frame

	local fermer = BoutonComposant.creer(
		bandeau,
		"Fermer",
		"",
		Style.COULEURS.danger,
		Vector2.new(MiseEnPageCombat.FERMER, MiseEnPageCombat.FERMER)
	)
	fermer.texte.Visible = false
	fermer.racine.AnchorPoint = Vector2.new(1, 0.5)
	fermer.racine.Position = UDim2.new(1, -8, 0.5, -1)
	fermer.racine.Size = UDim2.fromOffset(MiseEnPageCombat.FERMER, MiseEnPageCombat.FERMER)
	fermer.racine.ZIndex = 5
	fermer.face.ZIndex = 5
	local croix = Icones.croix(fermer.face, "Croix")
	croix.AnchorPoint = Vector2.new(0.5, 0.5)
	croix.Position = UDim2.fromScale(0.5, 0.5)
	croix.Size = UDim2.fromScale(0.6, 0.6)
	croix.ZIndex = 6
	for _, enfant in croix:GetDescendants() do
		if enfant:IsA("GuiObject") then
			enfant.ZIndex = 6
		end
	end

	local f: Fenetre = {
		options = options,
		modale = modale,
		panneau = panneau,
		contenu = cadre.contenu,
		bandeau = bandeau,
		echelle = echelle,
		fermer = fermer,
		ouvert = false,
		focus = nil,
		selectionAvant = nil,
		connexions = {},
	}
	table.insert(
		f.connexions,
		fermer.racine.Activated:Connect(function()
			Fenetre.fermer(f)
		end)
	)
	table.insert(
		f.connexions,
		modale.ecrans[2]:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
			if f.ouvert then
				appliquerTaille(f)
			end
		end)
	)
	Style.parenterModale(modale)
	appliquerTaille(f)
	return f
end

--- Change le titre et la couleur du bandeau (écran de fin : vert pour une victoire, rouge pour une défaite).
function Fenetre.titrer(f: Fenetre, texte: string, couleur: Color3)
	local titre = f.bandeau:FindFirstChild("Titre")
	if titre and titre:IsA("TextLabel") then
		titre.Text = texte
	end
	f.bandeau.BackgroundColor3 = couleur
	local bande = f.bandeau:FindFirstChild("Bande")
	if bande and bande:IsA("Frame") then
		bande.BackgroundColor3 = couleur
	end
	local filet = f.bandeau:FindFirstChild("Filet")
	if filet and filet:IsA("Frame") then
		filet.BackgroundColor3 = Style.assombrir(couleur, 0.6)
	end
end

--- Ouvre la fenêtre : voile, apparition courte (0,2 s, jamais bloquante), fermeture par B / Retour arrière, focus manette.
function Fenetre.ouvrir(f: Fenetre, focus: GuiObject?)
	f.focus = focus
	if f.ouvert then
		return
	end
	f.ouvert = true
	Style.activerModale(f.modale, true)
	Style.montrerModale(f.modale, true)
	appliquerTaille(f)
	f.echelle.Scale = 0.92
	TweenService:Create(f.echelle, TweenInfo.new(Style.DUREE_ANIMATION), { Scale = 1 }):Play()
	ContextActionService:BindActionAtPriority(f.options.nom .. "Fermer", function(_nom, etat)
		if etat == Enum.UserInputState.Begin then
			Fenetre.fermer(f)
		end
		return Enum.ContextActionResult.Sink
	end, false, Enum.ContextActionPriority.High.Value + 1, Enum.KeyCode.ButtonB, Enum.KeyCode.Backspace)
	if string.sub(UserInputService:GetLastInputType().Name, 1, 7) == "Gamepad" then
		f.selectionAvant = GuiService.SelectedObject
		GuiService.SelectedObject = focus or f.fermer.racine
	end
end

--- Cache la fenêtre sans appeler `surFermer` (fermeture par le code : un autre écran prend la suite).
function Fenetre.cacher(f: Fenetre)
	if not f.ouvert then
		return
	end
	f.ouvert = false
	ContextActionService:UnbindAction(f.options.nom .. "Fermer")
	local selection = GuiService.SelectedObject
	if selection and selection:IsDescendantOf(f.modale.cadre) then
		GuiService.SelectedObject = f.selectionAvant
	end
	f.selectionAvant = nil
	Style.montrerModale(f.modale, false)
	Style.activerModale(f.modale, false)
end

--- Ferme la fenêtre (bouton, B, Retour arrière) puis appelle `surFermer`.
function Fenetre.fermer(f: Fenetre)
	if not f.ouvert then
		return
	end
	Fenetre.cacher(f)
	if f.options.surFermer then
		f.options.surFermer()
	end
end

function Fenetre.detruire(f: Fenetre)
	Fenetre.cacher(f)
	for _, connexion in f.connexions do
		connexion:Disconnect()
	end
	table.clear(f.connexions)
	Style.detruireModale(f.modale)
end

return Fenetre
