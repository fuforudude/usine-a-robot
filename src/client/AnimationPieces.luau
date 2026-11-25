--!strict
-- Animation des pièces sur les tapis. Le serveur ne crée aucune pièce : il annonce NaissancePiece(parcelle, trajet, départ)
-- et calcule seul la vente. Ici, chaque client fait voyager une pièce purement visuelle :
--   position = Disposition.pointTapis(distanceTapis du générateur + vitesse x (GetServerTimeNow - départ)), puis versMonde.
-- Les pièces sont recyclées (réserve), déplacées toutes ensemble par UNE boucle (BulkMoveTo) qui ne tourne que s'il y en a,
-- et leur nombre est plafonné (le serveur crédite quand même ce qui n'est pas animé).
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

ReplicatedStorage:WaitForChild("Partage") -- le serveur peut le répliquer après le démarrage du script
local Disposition = require(ReplicatedStorage.Partage.Disposition)
local Regles = require(ReplicatedStorage.Partage.Regles)
local Reglages = require(ReplicatedStorage.Partage.Reglages)
local Remotes = require(ReplicatedStorage.Partage.Remotes)

-- Une usine complète a 75 pièces en vol, six en ont 448 : 500 couvre la pleine charge. Au-delà, la parcelle du joueur local
-- est servie d'abord (on retire une pièce d'une autre parcelle), les autres naissances sont ignorées.
local PLAFOND_PIECES = 500
local TAILLE = Vector3.new(0.3, 1.4, 1.4) -- pièce plate : l'axe du cylindre est X
local ORIENTATION = CFrame.Angles(0, 0, math.pi / 2) -- X vers le haut : la pièce est couchée sur le tapis
local HAUTEUR_CENTRE = 0.2 -- studs au-dessus du dessus du tapis (demi-épaisseur + jeu)
local COULEUR = Color3.fromRGB(255, 205, 70)

type Piece = {
	part: Part,
	parcelle: number,
	trajet: string,
	depart: number, -- GetServerTimeNow() à la naissance
	distance: number, -- distance du tapis où la pièce naît
	duree: number, -- secondes jusqu'à la vente
}

local AnimationPieces = {}

local dossier: Folder? = nil
local actives: { Piece } = {}
local reserve: { Part } = {}
local liste: { BasePart } = {} -- réutilisées à chaque image pour BulkMoveTo
local positions: { CFrame } = {}
local boucle: RBXScriptConnection? = nil
local connexions: { RBXScriptConnection } = {}
local connexionsParcelles: { [Instance]: RBXScriptConnection } = {}
local fil: thread? = nil

local function nombreFini(valeur: unknown): boolean
	return typeof(valeur) == "number" and valeur == valeur and valeur ~= math.huge and valeur ~= -math.huge
end

local function creerPart(): Part
	local part = Instance.new("Part")
	part.Name = "Piece"
	part.Shape = Enum.PartType.Cylinder
	part.Size = TAILLE
	part.Color = COULEUR
	part.Material = Enum.Material.SmoothPlastic
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = false
	return part
end

local function arreterBoucle()
	if boucle then
		boucle:Disconnect()
		boucle = nil
	end
end

local function liberer(piece: Piece)
	piece.part.Parent = nil
	table.insert(reserve, piece.part)
end

--- Retire les pièces en route d'une parcelle (et d'un seul générateur si `trajet` est donné).
local function effacer(parcelle: number, trajet: string?)
	for rang = #actives, 1, -1 do
		local piece = actives[rang]
		if piece.parcelle == parcelle and (trajet == nil or piece.trajet == trajet) then
			liberer(piece)
			actives[rang] = actives[#actives]
			actives[#actives] = nil
		end
	end
	if #actives == 0 then
		arreterBoucle()
	end
end

--- Une image : retire les pièces arrivées, place les autres. Seule boucle de tout le module.
local function avancer()
	local maintenant = Workspace:GetServerTimeNow()
	for rang = #actives, 1, -1 do
		if maintenant - actives[rang].depart >= actives[rang].duree then
			liberer(actives[rang])
			actives[rang] = actives[#actives]
			actives[#actives] = nil
		end
	end
	table.clear(liste)
	table.clear(positions)
	local n = 0
	for _, piece in actives do
		-- Une horloge en avance sur la naissance donnerait un temps négatif : la pièce attend au début du tapis.
		local ecoule = math.max(0, maintenant - piece.depart)
		local local3 = Disposition.pointTapis(piece.distance + Reglages.TAPIS.vitesse * ecoule)
		local monde = Disposition.versMonde(piece.parcelle, local3)
		n += 1
		liste[n] = piece.part
		positions[n] = CFrame.new(monde.x, monde.y + HAUTEUR_CENTRE, monde.z) * ORIENTATION
	end
	if n > 0 then
		Workspace:BulkMoveTo(liste, positions, Enum.BulkMoveMode.FireCFrameChanged)
	else
		arreterBoucle()
	end
end

--- Plafond atteint : libère une pièce d'une autre parcelle pour la parcelle du joueur local. Faux si ce n'est pas elle
--- (ses pièces ne sont jamais refusées) ou si elle seule remplit tout le plafond.
local function faireDePlace(parcelle: number): boolean
	if Players.LocalPlayer:GetAttribute(Disposition.ATTRIBUTS.parcelle) ~= parcelle then
		return false
	end
	for rang, piece in actives do
		if piece.parcelle ~= parcelle then
			liberer(piece)
			actives[rang] = actives[#actives]
			actives[#actives] = nil
			return true
		end
	end
	return false
end

local function naissance(parcelle: unknown, trajet: unknown, depart: unknown)
	-- Reçu du réseau : on vérifie la forme, un message faux ne doit ni planter ni créer de pièce hors du tapis.
	if not (nombreFini(parcelle) and nombreFini(depart) and typeof(trajet) == "string") then
		return
	end
	local numero = parcelle :: number
	local id = trajet :: string
	local batiment = Disposition.BATIMENTS[id]
	local achat = Reglages.PAR_ID[id]
	if numero % 1 ~= 0 or numero < 1 or numero > Reglages.PARCELLES then
		return
	end
	if not (batiment and achat and achat.effet.genre == "generateur") then
		return
	end
	local distance = batiment.distanceTapis
	if not (distance and dossier) then
		return
	end
	local duree = Regles.dureeTrajet(id)
	if Workspace:GetServerTimeNow() - (depart :: number) >= duree then
		return -- déjà vendue (message arrivé en retard)
	end
	if #actives >= PLAFOND_PIECES and not faireDePlace(numero) then
		return
	end
	local part = table.remove(reserve) or creerPart()
	part.Parent = dossier
	table.insert(actives, {
		part = part,
		parcelle = numero,
		trajet = id,
		depart = depart :: number,
		distance = distance,
		duree = duree,
	})
	if not boucle then
		boucle = RunService.Heartbeat:Connect(avancer)
	end
end

local function surBatimentRetire(instance: Instance)
	-- Le bâtiment d'un générateur disparaît (départ du joueur, renaissance) : ses pièces en route n'existent plus.
	local id = instance:GetAttribute(Disposition.ATTRIBUTS.achatId)
	local parcelle = instance:GetAttribute(Disposition.ATTRIBUTS.parcelle)
	if typeof(id) == "string" and typeof(parcelle) == "number" then
		effacer(parcelle, id)
	end
end

local function suivreParcelle(instance: Instance)
	if connexionsParcelles[instance] then
		return
	end
	-- Nouveau propriétaire, ou parcelle libérée : plus aucune pièce de l'ancien ne doit rester sur ses tapis.
	connexionsParcelles[instance] = instance
		:GetAttributeChangedSignal(Disposition.ATTRIBUTS.proprietaireId)
		:Connect(function()
			local numero = instance:GetAttribute(Disposition.ATTRIBUTS.parcelle)
			if typeof(numero) == "number" then
				effacer(numero, nil)
			end
		end)
end

local function oublierParcelle(instance: Instance)
	local connexion = connexionsParcelles[instance]
	if connexion then
		connexion:Disconnect()
		connexionsParcelles[instance] = nil
	end
end

--- Commence à écouter NaissancePiece (dès que le serveur a créé les remotes) et les retraits de bâtiments.
function AnimationPieces.demarrer()
	if dossier then
		return
	end
	local neuf = Instance.new("Folder")
	neuf.Name = "PiecesVisuelles" -- n'existe que chez ce client
	neuf.Parent = Workspace
	dossier = neuf

	local tagBatiment, tagParcelle = Disposition.TAGS.batiment, Disposition.TAGS.parcelle
	table.insert(connexions, CollectionService:GetInstanceRemovedSignal(tagBatiment):Connect(surBatimentRetire))
	table.insert(connexions, CollectionService:GetInstanceAddedSignal(tagParcelle):Connect(suivreParcelle))
	table.insert(connexions, CollectionService:GetInstanceRemovedSignal(tagParcelle):Connect(oublierParcelle))
	for _, instance in CollectionService:GetTagged(tagParcelle) do
		suivreParcelle(instance)
	end

	fil = task.spawn(function()
		local nom: Remotes.Nom = "NaissancePiece"
		local ok, remote = pcall(Remotes.obtenir, nom)
		if ok then
			table.insert(connexions, remote.OnClientEvent:Connect(naissance))
		end
	end)
end

--- Arrête tout : connexions, boucle, pièces.
function AnimationPieces.arreter()
	arreterBoucle()
	if fil and coroutine.status(fil) == "suspended" then
		task.cancel(fil)
	end
	fil = nil
	for _, connexion in connexions do
		connexion:Disconnect()
	end
	table.clear(connexions)
	for _, connexion in connexionsParcelles do
		connexion:Disconnect()
	end
	table.clear(connexionsParcelles)
	table.clear(actives)
	for _, part in reserve do
		part:Destroy()
	end
	table.clear(reserve)
	if dossier then
		dossier:Destroy()
		dossier = nil
	end
end

return AnimationPieces
