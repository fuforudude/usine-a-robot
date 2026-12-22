--!strict
-- Panneau du classement du mode infini (part taguée PanneauClassement, place centrale) : une colonne par carte, les
-- meilleurs en solo. les listes arrivent triées du serveur.
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Disposition = require(ReplicatedStorage.Partage.Disposition)
local Reglages = require(ReplicatedStorage.Partage.Reglages)
local Remotes = require(ReplicatedStorage.Partage.Remotes)
local ReglesTowerDefense = require(ReplicatedStorage.Partage.ReglesTowerDefense)
local Style = require(script.Parent.Style)
local Textes = require(script.Parent.Textes)

local TD = Reglages.TOWER_DEFENSE

local PanneauTD = {}

local panneaux: { [Instance]: SurfaceGui } = {}
local classement: ReglesTowerDefense.ClassementTD = {}
local connexions: { RBXScriptConnection } = {}
local fil: thread? = nil

local function remplir(gui: SurfaceGui)
	local colonnes = gui:FindFirstChild("Colonnes", true)
	if not colonnes then
		return
	end
	for numero in TD.cartes do
		local colonne = colonnes:FindFirstChild(tostring(numero))
		if not colonne then
			continue
		end
		local lignes = classement[numero] or {}
		for rang = 1, TD.classement.places do
			local ligne = colonne:FindFirstChild(`Ligne{rang}`) :: Frame
			local nom = ligne:FindFirstChild("Nom") :: TextLabel
			local vague = ligne:FindFirstChild("Vague") :: TextLabel
			local entree = lignes[rang]
			nom.Text = if entree
				then string.format(Textes.tdClassementLigne, rang, entree.nom)
				elseif rang == 1 then Textes.tdClassementVide
				else ""
			vague.Text = if entree then string.format(Textes.tdClassementVague, entree.vague) else ""
		end
	end
end

local function construire(part: BasePart): SurfaceGui
	local gui = Instance.new("SurfaceGui")
	gui.Name = "ClassementTD"
	gui.Adornee = part
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	gui.CanvasSize = Vector2.new(900, 900)
	gui.LightInfluence = 0
	gui.ResetOnSpawn = false
	local fond = Instance.new("Frame")
	fond.Size = UDim2.fromScale(1, 1)
	fond.BackgroundColor3 = Style.COULEURS.fond
	fond.BorderSizePixel = 0
	Style.degrade(fond)
	fond.Parent = gui
	local titre = Style.texte(fond, "Titre", Textes.tdClassementTitre, {
		titre = true,
		contour = 3,
		couleur = Style.COULEURS.argent,
		tailleMax = 60,
	})
	titre.Size = UDim2.new(1, -20, 0, 90)
	titre.Position = UDim2.fromOffset(10, 10)
	local colonnes = Instance.new("Frame")
	colonnes.Name = "Colonnes"
	colonnes.BackgroundTransparency = 1
	colonnes.Position = UDim2.fromOffset(12, 110)
	colonnes.Size = UDim2.new(1, -24, 1, -122)
	colonnes.Parent = fond
	local n = #TD.cartes
	for numero, carte in TD.cartes do
		local colonne = Instance.new("Frame")
		colonne.Name = tostring(numero)
		colonne.Position = UDim2.new((numero - 1) / n, 5, 0, 0)
		colonne.Size = UDim2.new(1 / n, -10, 1, 0)
		colonne.BackgroundColor3 = Style.COULEURS.fondSombre
		colonne.BackgroundTransparency = 0.4
		colonne.BorderSizePixel = 0
		local coins = Instance.new("UICorner")
		coins.CornerRadius = UDim.new(0, 14)
		coins.Parent = colonne
		local nom = Style.texte(colonne, "Carte", carte.nom, { titre = true, contour = 2, tailleMax = 34 })
		nom.Size = UDim2.new(1, -10, 0, 70)
		nom.Position = UDim2.fromOffset(5, 4)
		for rang = 1, TD.classement.places do
			local ligne = Instance.new("Frame")
			ligne.Name = `Ligne{rang}`
			ligne.BackgroundTransparency = 1
			ligne.Position = UDim2.fromOffset(8, 80 + (rang - 1) * 68)
			ligne.Size = UDim2.new(1, -16, 0, 60)
			local joueur = Style.texte(ligne, "Nom", "", {
				gras = true,
				tailleMax = 28,
				alignement = Enum.TextXAlignment.Left,
			})
			joueur.Size = UDim2.fromScale(0.74, 1)
			local vague = Style.texte(ligne, "Vague", "", {
				titre = true,
				couleur = Style.COULEURS.argent,
				tailleMax = 28,
				alignement = Enum.TextXAlignment.Right,
			})
			vague.Size = UDim2.fromScale(0.25, 1)
			vague.Position = UDim2.fromScale(0.75, 0)
			ligne.Parent = colonne
		end
		colonne.Parent = colonnes
	end
	gui.Parent = Style.interfaceJoueur()
	return gui
end

local function suivre(instance: Instance)
	if instance:IsA("BasePart") and not panneaux[instance] then
		local gui = construire(instance)
		panneaux[instance] = gui
		remplir(gui)
	end
end

local function oublier(instance: Instance)
	local gui = panneaux[instance]
	if gui then
		gui:Destroy()
		panneaux[instance] = nil
	end
end

function PanneauTD.monter()
	if fil then
		return
	end
	local tag = Disposition.TAGS.panneauClassement
	table.insert(connexions, CollectionService:GetInstanceAddedSignal(tag):Connect(suivre))
	table.insert(connexions, CollectionService:GetInstanceRemovedSignal(tag):Connect(oublier))
	for _, instance in CollectionService:GetTagged(tag) do
		suivre(instance)
	end
	fil = task.spawn(function()
		local ok, erreur = pcall(function()
			table.insert(
				connexions,
				Remotes.obtenir("ClassementTD").OnClientEvent:Connect(function(recu: unknown)
					if typeof(recu) ~= "table" then
						return
					end
					classement = recu :: any
					for _, gui in panneaux do
						remplir(gui)
					end
				end)
			)
		end)
		if not ok then
			warn(`[PanneauTD] ClassementTD introuvable : {erreur}`)
		end
	end)
end

function PanneauTD.detruire()
	if fil and coroutine.status(fil) == "suspended" then
		task.cancel(fil)
	end
	fil = nil
	for _, connexion in connexions do
		connexion:Disconnect()
	end
	table.clear(connexions)
	for instance in panneaux do
		oublier(instance)
	end
	table.clear(classement)
end

return PanneauTD
