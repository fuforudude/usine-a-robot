--!strict
-- Retour au clic (spec 2026-12-17-ressenti-ascenseur) : quand le joueur actionne quelque chose (invite ProximityPrompt :
-- prendre une arme, appeler ou utiliser l'ascenseur, entrer dans l'arène ; ou achat d'un bouton), l'objet s'enfonce et
-- s'éclaire un instant, un clic sonne et quelques étincelles partent. Purement visuel et local : rien n'est envoyé au
-- serveur, rien ne change ce qu'il valide. Réutilisable : RetourClic.sur(objet), .achat(id), .etincelles(position), .son().
-- Valeurs : Reglages.RESSENTI ; identifiants des sons : Reglages.SONS (vides tant que World n'en a pas posé).
-- Une pièce qui bouge physiquement (le plancher de la cabine) ne s'enfonce pas : elle s'éclaire seulement.
local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Disposition = require(ReplicatedStorage.Partage.Disposition)
local Reglages = require(ReplicatedStorage.Partage.Reglages)
local Remotes = require(ReplicatedStorage.Partage.Remotes)
local Ressenti = require(ReplicatedStorage.Partage.Ressenti)

local ATTRIBUTS, TAGS = Disposition.ATTRIBUTS, Disposition.TAGS
local R, SONS = Reglages.RESSENTI, Reglages.SONS
local MAX_FANTOMES = 4 -- boutons « achetés » animés par état reçu (tout acheter d'un coup ne noie pas l'écran)

type Trace = { cframe: CFrame, taille: Vector3, couleur: Color3 }
export type NomSon = "clic" | "coup" | "tir"

local traces: { [string]: Trace } = {} -- le dernier bouton vu de chaque achat, par « parcelle/id » : il disparaît à l'achat
local enfonces: { [BasePart]: boolean } = setmetatable({}, { __mode = "k" }) :: any
local precedent: Ressenti.Achats? = nil -- dernier état reçu
local connexions: { RBXScriptConnection } = {}

local RetourClic = {}

--- Joue un son de Reglages.SONS depuis cet objet (nul si son identifiant est vide).
function RetourClic.son(nom: NomSon, parent: Instance)
	local id = SONS[nom]
	if id == "" then
		return
	end
	local son = Instance.new("Sound")
	son.SoundId = id
	son.Volume = R.volume
	son.RollOffMaxDistance = 80
	son.Parent = parent
	son.Ended:Once(function()
		son:Destroy()
	end)
	son:Play()
	Debris:AddItem(son, 5) -- filet : un son qui ne finit jamais
end

--- Quelques étincelles qui partent de ce point du monde.
function RetourClic.etincelles(position: Vector3, nombre: number?)
	local point = Instance.new("Part")
	point.Name = "Etincelles"
	point.Anchored, point.CanCollide, point.CanTouch, point.CanQuery = true, false, false, false
	point.Transparency = 1
	point.Size = Vector3.one * 0.2
	point.Position = position
	local emetteur = Instance.new("ParticleEmitter")
	emetteur.Rate = 0
	emetteur.Lifetime = NumberRange.new(0.15, 0.35)
	emetteur.Speed = NumberRange.new(10, 22)
	emetteur.SpreadAngle = Vector2.new(180, 180)
	emetteur.Acceleration = Vector3.new(0, -40, 0)
	emetteur.LightEmission = 1
	emetteur.Color = ColorSequence.new(Color3.fromRGB(255, 205, 90))
	emetteur.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.3), NumberSequenceKeypoint.new(1, 0) })
	emetteur.Parent = point
	point.Parent = Workspace
	emetteur:Emit(nombre or R.etincelles)
	Debris:AddItem(point, 1)
end

--- Un éclat de lumière et des étincelles, bref : le flash à la bouche d'une arme à distance.
function RetourClic.flash(position: Vector3)
	local lampe = Instance.new("Part")
	lampe.Name = "Flash"
	lampe.Anchored, lampe.CanCollide, lampe.CanTouch, lampe.CanQuery = true, false, false, false
	lampe.Transparency = 1
	lampe.Size = Vector3.one * 0.2
	lampe.Position = position
	local lumiere = Instance.new("PointLight")
	lumiere.Color = Color3.fromRGB(255, 220, 120)
	lumiere.Range = 12
	lumiere.Brightness = 4
	lumiere.Shadows = false
	lumiere.Parent = lampe
	lampe.Parent = Workspace
	Debris:AddItem(lampe, 0.07)
	RetourClic.etincelles(position, math.max(1, R.etincelles // 2))
end

-- Un blanc franc qui retombe en R.dureeClic.
local function eclairer(partie: BasePart)
	local lueur = Instance.new("Highlight")
	lueur.Adornee = partie
	lueur.FillColor = Color3.new(1, 1, 1)
	lueur.FillTransparency = 0.3
	lueur.OutlineTransparency = 1
	lueur.DepthMode = Enum.HighlightDepthMode.Occluded
	lueur.Parent = partie
	local tween = TweenService:Create(lueur, TweenInfo.new(R.dureeClic), { FillTransparency = 1 })
	tween.Completed:Once(function()
		lueur:Destroy()
	end)
	tween:Play()
	Debris:AddItem(lueur, R.dureeClic + 1)
end

-- S'enfonce de R.enfoncement (jamais plus de la moitié de son épaisseur), à l'opposé du joueur, et revient. Seulement une
-- pièce ancrée : déplacer une pièce physique (cabine) la déroberait au serveur.
local function enfoncer(partie: BasePart, depuis: Vector3)
	if not partie.Anchored or enfonces[partie] then
		return
	end
	enfonces[partie] = true
	local origine = partie.CFrame
	local vers = partie.Position - depuis
	local sens = if vers.Magnitude > 1e-3 then vers.Unit else origine.LookVector
	local profondeur = math.min(R.enfoncement, math.min(partie.Size.X, partie.Size.Y, partie.Size.Z) * 0.5)
	local entree = TweenService:Create(
		partie,
		TweenInfo.new(R.dureeClic * 0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ CFrame = origine + sens * profondeur }
	)
	local retour = TweenService:Create(
		partie,
		TweenInfo.new(R.dureeClic * 0.7, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut),
		{ CFrame = origine }
	)
	entree.Completed:Once(function()
		retour:Play()
	end)
	retour.Completed:Once(function()
		partie.CFrame = origine
		enfonces[partie] = nil
	end)
	entree:Play()
end

local function partieDe(objet: Instance?): BasePart?
	if not objet then
		return nil
	elseif objet:IsA("BasePart") then
		return objet
	elseif objet:IsA("Attachment") and objet.Parent and objet.Parent:IsA("BasePart") then
		return objet.Parent
	end
	return objet:FindFirstChildWhichIsA("BasePart", true)
end

--- Retour au clic sur cet objet (une pièce, un modèle, ou l'attache d'une invite) : s'enfonce, s'éclaire, clic, étincelles.
function RetourClic.sur(objet: Instance?)
	local partie = partieDe(objet)
	if not partie then
		return
	end
	local personnage = Players.LocalPlayer.Character
	local racine = if personnage then personnage:FindFirstChild("HumanoidRootPart") else nil
	local depuis = if racine and racine:IsA("BasePart")
		then racine.Position
		else partie.Position + partie.CFrame.LookVector * 5
	-- Le point de la pièce le plus proche du joueur : là partent les étincelles.
	local relatif = partie.CFrame:PointToObjectSpace(depuis)
	local demi = partie.Size / 2
	local surface = partie.CFrame:PointToWorldSpace(
		Vector3.new(
			math.clamp(relatif.X, -demi.X, demi.X),
			math.clamp(relatif.Y, -demi.Y, demi.Y),
			math.clamp(relatif.Z, -demi.Z, demi.Z)
		)
	)
	eclairer(partie)
	enfoncer(partie, depuis)
	RetourClic.son("clic", partie)
	RetourClic.etincelles(surface)
end

--- Retour au clic d'un bouton d'achat qui vient d'être acheté (il a disparu de la carte : un fantôme à sa place).
function RetourClic.achat(id: string)
	local trace = traces[`{tostring(Players.LocalPlayer:GetAttribute(ATTRIBUTS.parcelle))}/{id}`]
	if not trace then
		return
	end
	local fantome = Instance.new("Part")
	fantome.Name = "BoutonAchete"
	fantome.Anchored, fantome.CanCollide, fantome.CanTouch, fantome.CanQuery = true, false, false, false
	fantome.Material = Enum.Material.Neon
	fantome.Color = trace.couleur
	fantome.Size = trace.taille
	fantome.CFrame = trace.cframe
	fantome.Transparency = 0.2
	fantome.Parent = Workspace
	local profondeur = math.min(R.enfoncement, trace.taille.Y * 0.5)
	TweenService:Create(
		fantome,
		TweenInfo.new(R.dureeClic * 2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Transparency = 1, CFrame = trace.cframe - Vector3.new(0, profondeur, 0) }
	):Play()
	Debris:AddItem(fantome, R.dureeClic * 2 + 1)
	RetourClic.son("clic", fantome)
	RetourClic.etincelles(trace.cframe.Position + Vector3.new(0, trace.taille.Y / 2, 0))
end

-- Retient l'allure du bouton d'un achat tant qu'il est là : à l'achat il quitte la carte avant que le client le sache.
local function noter(objet: Instance)
	if not objet:IsA("BasePart") then
		return
	end
	local id, numero = objet:GetAttribute(ATTRIBUTS.achatId), objet:GetAttribute(ATTRIBUTS.parcelle)
	if typeof(id) == "string" then
		traces[`{tostring(numero)}/{id}`] = { cframe = objet.CFrame, taille = objet.Size, couleur = objet.Color }
	end
end

local function surEtat(recu: unknown)
	if typeof(recu) ~= "table" then
		return
	end
	local brut = recu :: { [string]: unknown }
	if typeof(brut.achats) ~= "table" or typeof(brut.etages) ~= "number" then
		return
	end
	local etat: Ressenti.Achats = { achats = table.clone(brut.achats :: any), etages = brut.etages :: number }
	local nouveaux = Ressenti.achatsNouveaux(precedent, etat)
	precedent = etat
	for rang, id in nouveaux do
		if rang > MAX_FANTOMES then
			break
		end
		RetourClic.achat(id)
	end
end

function RetourClic.demarrer()
	local joueur = Players.LocalPlayer
	table.insert(
		connexions,
		ProximityPromptService.PromptTriggered:Connect(function(invite, qui)
			if qui == joueur then
				RetourClic.sur(invite.Parent)
			end
		end)
	)
	table.insert(connexions, CollectionService:GetInstanceAddedSignal(TAGS.bouton):Connect(noter))
	for _, bouton in CollectionService:GetTagged(TAGS.bouton) do
		noter(bouton)
	end
	table.insert(connexions, Remotes.obtenir("EtatJoueur").OnClientEvent:Connect(surEtat))
end

function RetourClic.arreter()
	for _, connexion in connexions do
		connexion:Disconnect()
	end
	table.clear(connexions)
	table.clear(traces)
	precedent = nil
end

return RetourClic
