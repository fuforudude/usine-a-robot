--!strict
-- Apparence commune de l'interface : couleurs, police et petites fabriques d'éléments. Changer le style = changer ce fichier.
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

export type Genre = "info" | "succes" | "erreur"
export type Modale = {
	ecrans: { ScreenGui }, -- voile puis fenêtre : à parenter, activer et détruire ensemble
	voile: Frame,
	cadre: Frame, -- zone sûre de la fenêtre, transparente : y poser le panneau
}
export type OptionsTexte = {
	gras: boolean?,
	titre: boolean?, -- police ronde des titres et des chiffres
	contour: number?, -- épaisseur (px) d'un contour sombre autour des lettres
	couleur: Color3?,
	tailleMin: number?,
	tailleMax: number?,
	alignement: Enum.TextXAlignment?,
}

local Style = {}

-- Plan visuel : « cartoon coloré, métal peint ». Fonds bleu nuit saturés (contraste fort avec le texte blanc), un jaune
-- pièce pour l'argent, et les trois couleurs de famille des boutons du monde (vert générateur, jaune améliorateur,
-- cyan décor) reprises par les étiquettes.
Style.COULEURS = {
	fond = Color3.fromRGB(38, 54, 108),
	fondClair = Color3.fromRGB(86, 104, 160), -- bouton neutre, pas encore actif
	fondSombre = Color3.fromRGB(14, 20, 46), -- contours, alvéoles, texte sur fond clair
	trait = Color3.fromRGB(14, 20, 46),
	texte = Color3.fromRGB(255, 255, 255),
	texteDiscret = Color3.fromRGB(205, 217, 245),
	argent = Color3.fromRGB(255, 208, 56),
	accent = Color3.fromRGB(84, 205, 98),
	danger = Color3.fromRGB(255, 110, 100),
	info = Color3.fromRGB(110, 170, 255),
	violet = Color3.fromRGB(160, 110, 235),
	orange = Color3.fromRGB(245, 140, 50),
	inactif = Color3.fromRGB(128, 136, 158), -- bouton désactivé
}

-- Même code couleur que les boutons du monde (outils/monde/Parcelles.luau).
Style.COULEURS_ACHAT = {
	generateur = Color3.fromRGB(88, 190, 98),
	ameliorateur = Color3.fromRGB(250, 200, 60),
	decor = Color3.fromRGB(80, 210, 230),
	etage = Color3.fromRGB(176, 128, 240), -- bouton d'achat d'un étage
} :: { [string]: Color3 }

-- Polices rondes fournies par Roblox : Fredoka One pour les titres et les chiffres, Builder Sans pour le texte courant.
Style.POLICE = Font.fromEnum(Enum.Font.BuilderSansMedium)
Style.POLICE_GRASSE = Font.fromEnum(Enum.Font.BuilderSansBold)
Style.POLICE_TITRE = Font.fromEnum(Enum.Font.FredokaOne)

-- Son de clic des boutons (fichier livré avec Roblox). Chaîne vide : pas de son.
Style.SON_CLIC = "rbxasset://sounds/volume_slider.ogg"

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

--- Mélange vers le noir (0 = inchangé, 1 = noir).
function Style.assombrir(couleur: Color3, part: number): Color3
	return couleur:Lerp(Color3.new(0, 0, 0), part)
end

--- Mélange vers le blanc (0 = inchangé, 1 = blanc).
function Style.eclaircir(couleur: Color3, part: number): Color3
	return couleur:Lerp(Color3.new(1, 1, 1), part)
end

--- Petit « pop » : l'échelle monte puis revient (moins de 0,3 s, ne bloque rien).
function Style.pop(echelle: UIScale, force: number)
	local montee = TweenService:Create(echelle, TweenInfo.new(0.1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Scale = 1 + force,
	})
	montee.Completed:Once(function(etat: Enum.PlaybackState)
		if etat == Enum.PlaybackState.Completed then
			TweenService
				:Create(echelle, TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Scale = 1 })
				:Play()
		end
	end)
	montee:Play()
end

--- Dégradé vertical léger : blanc en haut, un peu plus sombre en bas (multiplie la couleur du fond).
function Style.degrade(parent: Instance, bas: number?): UIGradient
	local niveau = bas or 205
	local degrade = Instance.new("UIGradient")
	degrade.Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(niveau, niveau, niveau + 12))
	degrade.Rotation = 90
	degrade.Parent = parent
	return degrade
end

--- Contour sombre arrondi, pour les cadres et les boutons.
function Style.contour(parent: Instance, epaisseur: number, couleur: Color3?): UIStroke
	local trait = Instance.new("UIStroke")
	trait.Color = couleur or Style.COULEURS.trait
	trait.Thickness = epaisseur
	trait.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	trait.Parent = parent
	return trait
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

--- Taille de la zone qu'occupe un ScreenGui (ScreenInsets par défaut), celle où les tailles Scale et MiseEnPage se
--- calculent. Si l'écran donné est mis en page (AbsoluteSize non nulle), c'est sa taille réelle (encoches latérales
--- comprises) ; sinon, la fenêtre de la caméra moins GetGuiInset (barre du haut seulement), qui existe même écran caché.
function Style.zoneSure(ecran: ScreenGui?): Vector2
	if ecran and ecran.AbsoluteSize.X > 0 and ecran.AbsoluteSize.Y > 0 then
		return ecran.AbsoluteSize
	end
	local camera = workspace.CurrentCamera
	local fenetre = if camera then camera.ViewportSize else Vector2.new(1280, 720)
	local hautGauche, basDroite = GuiService:GetGuiInset()
	return Vector2.new(
		math.max(1, fenetre.X - hautGauche.X - basDroite.X),
		math.max(1, fenetre.Y - hautGauche.Y - basDroite.Y)
	)
end

--- Fenêtre modale en deux ScreenGui : le voile sombre couvre tout l'écran (ScreenInsets = None : zones sûres, encoches et
--- barre du haut comprises), la fenêtre reste dans les zones sûres, au-dessus du voile. Cachée jusqu'à montrerModale.
function Style.creerModale(nom: string, ordre: number): Modale
	local ecranVoile = Style.creerEcran(nom .. "Voile", ordre - 1)
	ecranVoile.ScreenInsets = Enum.ScreenInsets.None
	local voile = Instance.new("Frame")
	voile.Name = "Voile"
	voile.BackgroundColor3 = Color3.fromRGB(6, 10, 28)
	voile.BackgroundTransparency = 0.45
	voile.BorderSizePixel = 0
	voile.Size = UDim2.fromScale(1, 1)
	voile.Active = true -- avale les clics et touchers : rien ne se passe derrière la fenêtre
	voile.Visible = false
	voile.Parent = ecranVoile
	local ecranFenetre = Style.creerEcran(nom, ordre)
	local cadre = Instance.new("Frame")
	cadre.Name = "Fenetre"
	cadre.BackgroundTransparency = 1
	cadre.BorderSizePixel = 0
	cadre.Size = UDim2.fromScale(1, 1)
	cadre.Visible = false
	cadre.Parent = ecranFenetre
	return { ecrans = { ecranVoile, ecranFenetre }, voile = voile, cadre = cadre }
end

function Style.montrerModale(modale: Modale, visible: boolean)
	modale.voile.Visible = visible
	modale.cadre.Visible = visible
end

function Style.activerModale(modale: Modale, actif: boolean)
	for _, ecran in modale.ecrans do
		ecran.Enabled = actif
	end
end

function Style.parenterModale(modale: Modale)
	for _, ecran in modale.ecrans do
		ecran.Parent = Style.interfaceJoueur()
	end
end

function Style.detruireModale(modale: Modale)
	for _, ecran in modale.ecrans do
		ecran:Destroy()
	end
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
	etiquette.FontFace = if reglages.titre
		then Style.POLICE_TITRE
		elseif reglages.gras then Style.POLICE_GRASSE
		else Style.POLICE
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
	if reglages.contour then
		local trait = Instance.new("UIStroke")
		trait.Color = Style.COULEURS.fondSombre
		trait.Thickness = reglages.contour
		trait.LineJoinMode = Enum.LineJoinMode.Round
		trait.Parent = etiquette
	end
	etiquette.Parent = parent
	return etiquette
end

return Style
