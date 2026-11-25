--!strict
-- Apparence commune de l'interface : couleurs, police et petites fabriques d'éléments. Changer le style = changer ce fichier.
local Players = game:GetService("Players")

export type Genre = "info" | "succes" | "erreur"
export type OptionsTexte = {
	gras: boolean?,
	couleur: Color3?,
	tailleMin: number?,
	tailleMax: number?,
	alignement: Enum.TextXAlignment?,
}

local Style = {}

-- Contraste fort : texte clair sur fonds sombres. Valeurs par défaut en attendant le choix du Game Director.
Style.COULEURS = {
	fond = Color3.fromRGB(18, 22, 30),
	fondClair = Color3.fromRGB(34, 41, 56),
	trait = Color3.fromRGB(120, 132, 156),
	texte = Color3.fromRGB(245, 247, 250),
	texteDiscret = Color3.fromRGB(190, 198, 212),
	argent = Color3.fromRGB(255, 205, 70),
	accent = Color3.fromRGB(70, 200, 120),
	danger = Color3.fromRGB(255, 110, 100),
	info = Color3.fromRGB(110, 170, 255),
}

-- Gotham : lisible à petite taille sur mobile. Une seule famille, deux graisses.
local FAMILLE = "rbxasset://fonts/families/GothamSSm.json"
Style.POLICE = Font.new(FAMILLE, Enum.FontWeight.Medium)
Style.POLICE_GRASSE = Font.new(FAMILLE, Enum.FontWeight.Bold)

Style.DUREE_ANIMATION = 0.2 -- s : toute animation d'interface, jamais bloquante

--- Couleur et mot d'un genre de message.
function Style.couleurGenre(genre: Genre): Color3
	if genre == "succes" then
		return Style.COULEURS.accent
	elseif genre == "erreur" then
		return Style.COULEURS.danger
	end
	return Style.COULEURS.info
end

--- ScreenGui qui garde les zones réservées de Roblox (menu en haut à gauche, encoches) et survit à la mort du personnage.
function Style.creerEcran(nom: string, ordre: number): ScreenGui
	local ecran = Instance.new("ScreenGui")
	ecran.Name = nom
	ecran.ResetOnSpawn = false
	ecran.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	-- ScreenInsets reste à sa valeur par défaut, CoreUISafe : rien sous la barre Roblox (menu, chat) ni sous les encoches.
	ecran.DisplayOrder = ordre
	ecran.Enabled = false
	return ecran
end

--- Le PlayerGui du joueur local (attend sa création).
function Style.interfaceJoueur(): PlayerGui
	return Players.LocalPlayer:WaitForChild("PlayerGui") :: PlayerGui
end

--- Texte qui s'adapte à son cadre, borné pour rester lisible : sans fond, centré par défaut.
function Style.texte(parent: Instance, nom: string, texte: string, options: OptionsTexte?): TextLabel
	local reglages: OptionsTexte = options or {}
	local etiquette = Instance.new("TextLabel")
	etiquette.Name = nom
	etiquette.BackgroundTransparency = 1
	etiquette.Size = UDim2.fromScale(1, 1)
	etiquette.FontFace = if reglages.gras then Style.POLICE_GRASSE else Style.POLICE
	etiquette.Text = texte
	etiquette.TextColor3 = reglages.couleur or Style.COULEURS.texte
	etiquette.TextScaled = true
	etiquette.TextWrapped = true
	etiquette.TextXAlignment = reglages.alignement or Enum.TextXAlignment.Center
	etiquette.TextYAlignment = Enum.TextYAlignment.Center
	local contrainte = Instance.new("UITextSizeConstraint")
	contrainte.MinTextSize = reglages.tailleMin or 12
	contrainte.MaxTextSize = reglages.tailleMax or 28
	contrainte.Parent = etiquette
	etiquette.Parent = parent
	return etiquette
end

--- Panneau sombre aux coins arrondis, avec un liseré.
function Style.panneau(parent: Instance, nom: string): Frame
	local cadre = Instance.new("Frame")
	cadre.Name = nom
	cadre.BackgroundColor3 = Style.COULEURS.fond
	cadre.BackgroundTransparency = 0.1
	cadre.BorderSizePixel = 0
	local coins = Instance.new("UICorner")
	coins.CornerRadius = UDim.new(0, 10)
	coins.Parent = cadre
	local trait = Instance.new("UIStroke")
	trait.Color = Style.COULEURS.trait
	trait.Thickness = 1.5
	trait.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	trait.Parent = cadre
	cadre.Parent = parent
	return cadre
end

--- Bouton d'au moins 44 x 44 pixels, sélectionnable à la manette. La taille (Scale) est à donner par l'appelant.
function Style.bouton(parent: Instance, nom: string, texte: string, couleur: Color3, tailleMin: Vector2?): TextButton
	local bouton = Instance.new("TextButton")
	bouton.Name = nom
	bouton.AutoButtonColor = true
	bouton.BackgroundColor3 = couleur
	bouton.BorderSizePixel = 0
	bouton.Selectable = true
	bouton.Text = ""
	local coins = Instance.new("UICorner")
	coins.CornerRadius = UDim.new(0, 8)
	coins.Parent = bouton
	local minimum = Instance.new("UISizeConstraint")
	minimum.MinSize = tailleMin or Vector2.new(88, 44)
	minimum.Parent = bouton
	local marge = Instance.new("UIPadding")
	marge.PaddingLeft = UDim.new(0.06, 0)
	marge.PaddingRight = UDim.new(0.06, 0)
	marge.PaddingTop = UDim.new(0.14, 0)
	marge.PaddingBottom = UDim.new(0.14, 0)
	marge.Parent = bouton
	local etiquette =
		Style.texte(bouton, "Texte", texte, { gras = true, couleur = Color3.new(0, 0, 0), tailleMax = 24 })
	etiquette.ZIndex = 2
	bouton.Parent = parent
	return bouton
end

return Style
