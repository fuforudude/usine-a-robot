--!strict
-- Animation des robots sur les tapis du rez-de-chaussée et de chaque étage (une piste, des portes et des lots par étage :
-- Disposition.chaine). Le serveur ne crée aucun robot : il annonce NaissancePiece(parcelle, trajet, départ)
-- et calcule seul la vente. Ici, chaque client fait voyager un robot purement visuel, clone du modèle du générateur
-- (ReplicatedStorage.Robots.<trajet>), debout sur le tapis et tourné dans le sens de la marche :
--   distance = départ du générateur (Disposition.departTapis) + vitesse x (GetServerTimeNow - départ), puis la place du tapis.
-- Le robot disparaît à la bouche jaune de la vente de son étage (Disposition.distanceVente(étage)), à la date exacte où le serveur crédite
-- (départ + Regles.dureeTrajet) : jamais plus tard que l'argent.
-- Quand le robot franchit la porte d'un améliorateur dont le bâtiment est visible dans sa parcelle, la marque de cet
-- améliorateur apparaît (pièces et couleurs : voir MarquesRobots pour les règles pures). Purement visuel : on se fie aux
-- bâtiments visibles, pas à la valeur calculée par le serveur.
-- Un robot qui naîtrait trop près d'un robot de sa parcelle ET de son étage se glisse derrière (ou devant) à un écart (3,4 studs) au plus
-- de son point de naissance, à distance réelle d'au moins un robot, angles compris (PlacementRobots.accueillir). Seulement
-- si le tapis est plein, il n'est pas affiché : il entre dans le lot d'un robot, qui porte un badge « ×N ». Chaque robot du
-- lot est quand même vendu à sa date exacte ; le robot affiché disparaît à la sienne.
-- Les robots sont recyclés (réserve par type), déplacés tous ensemble par UNE boucle (BulkMoveTo) qui ne tourne que s'il y
-- en a. Les pièces des marques cachées n'existent pas dans le Workspace : seules les pièces visibles sont déplacées, et
-- leur nombre par image est plafonné (le serveur crédite quand même ce qui n'est pas animé).
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Disposition = require(ReplicatedStorage.Partage.Disposition)
local MarquesRobots = require(ReplicatedStorage.Partage.MarquesRobots)
local PlacementRobots = require(ReplicatedStorage.Partage.PlacementRobots)
local Regles = require(ReplicatedStorage.Partage.Regles)
local Reglages = require(ReplicatedStorage.Partage.Reglages)
local Remotes = require(ReplicatedStorage.Partage.Remotes)
local Style = require(script.Parent.Interface.Style)
local Textes = require(script.Parent.Interface.Textes)

-- Plafond de PIÈCES déplacées par image (et non de robots : un robot en compte de 4 à 8 neuf, jusqu'à 22 après toutes les
-- portes). Avant : 500 pièces, soit environ un robot par pièce à six usines complètes (448). 2500 : la parcelle du joueur
-- local tient en entier même au pire (75 robots x 22 pièces = 1650) et les autres parcelles se partagent le reste (850).
-- Mesure de la QA : 60 images/s, +1,2 ms CPU par rapport à 1800. Au-delà, la parcelle du joueur local prend à la plus
-- chargée des autres, et les autres se partagent le reste à égalité (MarquesRobots.victime) ; sinon la naissance ou la marque est ignorée. C'est la seule constante à changer.
local PLAFOND_PIECES = 2500

type Gabarit = {
	modele: Model,
	marques: { [string]: MarquesRobots.Marque },
	cout: number, -- pièces visibles d'un robot neuf
}

type MarqueRobot = { dossier: Folder, pieces: { Part }, decalages: { CFrame } }

type Robot = {
	gabarit: Gabarit,
	modele: Model,
	hauteur: number, -- hauteur du Corps au-dessus du tapis
	pieces: { Part }, -- pièces visibles d'un robot neuf, Corps en premier
	decalages: { CFrame }, -- place de chaque pièce par rapport au Corps
	parNom: { [string]: { Part } },
	originaux: { [Part]: { couleur: Color3, matiere: Enum.Material } },
	marques: { [string]: MarqueRobot }, -- hors du modèle tant que la marque est cachée
	dossierMarques: Instance?,
	badge: BillboardGui?, -- « ×N » au-dessus du Corps, créé au premier lot
	texteBadge: TextLabel?,
	revelees: { string },
	effets: { [string]: MarquesRobots.Effet },
	modifiees: { [Part]: boolean },
}

type Piece = {
	robot: Robot,
	parcelle: number,
	etage: number, -- 0 : rez-de-chaussée
	trajet: string,
	depart: number, -- GetServerTimeNow() de la naissance annoncée par le serveur
	distance: number, -- distance du tapis où le robot paraît (départ du générateur, décalée d'un écart au plus si la place est prise)
	arrivee: number, -- GetServerTimeNow() où le robot disparaît : le crédit du serveur, ou la bouche si elle vient avant
	arrivees: { number }, -- dates de vente de tout le lot (ce robot compris, en premier)
	nombre: number, -- robots du lot pas encore vendus (affiché dans le badge si au moins 2)
	courant: number, -- distance atteinte à cette image
	suivante: number, -- première porte pas encore dépassée
	cout: number, -- pièces déplacées à chaque image
	retire: boolean, -- à libérer à la prochaine image
}

local AnimationPieces = {}

local dossier: Folder? = nil
local actives: { Piece } = {}
local reserve: { [string]: { Robot } } = {}
local gabarits: { [string]: Gabarit? } = {}
local presents: { [number]: { [string]: boolean } } = {} -- bâtiments visibles : parcelle -> identifiant -> vrai
local total = 0 -- pièces déplacées par image, retirés exclus
local couts: { [number]: number } = {} -- les mêmes, par parcelle (partage du plafond)
local espaces: { [number]: number } = {} -- par étage : écart minimal entre deux robots (PlacementRobots.espace)
local portes: { [number]: { MarquesRobots.Porte } } = {} -- par étage
local liste: { BasePart } = {} -- réutilisées à chaque image pour BulkMoveTo
local positions: { CFrame } = {}
local voisins: { PlacementRobots.Affiche } = {} -- robots affichés de la parcelle, réutilisée à chaque naissance
local hotes: { Piece } = {} -- les mêmes, dans le même ordre
local pistes: { [number]: PlacementRobots.Piste } = {} -- par étage
local reperes: { PlacementRobots.Repere } = {} -- par parcelle
local boucle: RBXScriptConnection? = nil
local connexions: { RBXScriptConnection } = {}
local connexionsParcelles: { [Instance]: RBXScriptConnection } = {}
local fil: thread? = nil
local avertis: { [string]: boolean } = {}

local function nombreFini(valeur: unknown): boolean
	return typeof(valeur) == "number" and valeur == valeur and valeur ~= math.huge and valeur ~= -math.huge
end

--- Modèle de ReplicatedStorage.Robots pour ce générateur, avec ses marques lues une fois (attributs du dossier).
local function gabarit(id: string): Gabarit?
	local connu = gabarits[id]
	if connu then
		return connu
	end
	local racine = ReplicatedStorage:FindFirstChild("Robots")
	local modele = if racine then racine:FindFirstChild(id) else nil
	if not (modele and modele:IsA("Model") and modele.PrimaryPart) then
		if not avertis[id] then
			avertis[id] = true
			warn(`[AnimationPieces] robot absent de ReplicatedStorage.Robots : {id}`)
		end
		return nil
	end
	local marques: { [string]: MarquesRobots.Marque } = {}
	local cout = 0
	for _, enfant in modele:GetChildren() do
		if enfant:IsA("BasePart") then
			cout += 1
		end
	end
	local dossierMarques = modele:FindFirstChild("Marques")
	if dossierMarques then
		for _, marque in dossierMarques:GetChildren() do
			local couleur = marque:GetAttribute("Couleur")
			local matiere = marque:GetAttribute("Matiere")
			local cible = marque:GetAttribute("Cible")
			local nomMatiere = if typeof(matiere) == "string" and (Enum.Material :: any)[matiere] ~= nil
				then matiere
				else nil
			marques[marque.Name] = {
				couleur = if typeof(couleur) == "Color3" then couleur else nil,
				matiere = nomMatiere,
				cibles = if typeof(cible) == "string" then MarquesRobots.parserCibles(cible) else {},
			}
		end
	end
	local neuf: Gabarit = { modele = modele, marques = marques, cout = cout }
	gabarits[id] = neuf
	return neuf
end

--- Clone un robot : relève la place de chaque pièce par rapport au Corps et met les marques hors du modèle.
local function creerRobot(modele: Gabarit): Robot
	local copie = modele.modele:Clone()
	local corps = copie.PrimaryPart :: Part
	local pieces: { Part } = { corps }
	local decalages: { CFrame } = { CFrame.identity }
	local parNom: { [string]: { Part } } = {}
	local originaux: { [Part]: { couleur: Color3, matiere: Enum.Material } } = {}
	for _, enfant in copie:GetChildren() do
		if enfant:IsA("BasePart") then
			local part = enfant :: Part
			if part ~= corps then
				table.insert(pieces, part)
				table.insert(decalages, corps.CFrame:ToObjectSpace(part.CFrame))
			end
			parNom[part.Name] = parNom[part.Name] or {}
			table.insert(parNom[part.Name], part)
			originaux[part] = { couleur = part.Color, matiere = part.Material }
		end
	end
	local dossierMarques = copie:FindFirstChild("Marques")
	local marques: { [string]: MarqueRobot } = {}
	if dossierMarques then
		for _, enfant in dossierMarques:GetChildren() do
			if enfant:IsA("Folder") then
				local parts: { Part } = {}
				local places: { CFrame } = {}
				for _, descendant in enfant:GetDescendants() do
					if descendant:IsA("BasePart") then
						table.insert(parts, descendant :: Part)
						table.insert(places, corps.CFrame:ToObjectSpace(descendant.CFrame))
					end
				end
				marques[enfant.Name] = { dossier = enfant, pieces = parts, decalages = places }
				enfant.Parent = nil
			end
		end
	end
	return {
		gabarit = modele,
		modele = copie,
		hauteur = corps.Position.Y,
		pieces = pieces,
		decalages = decalages,
		parNom = parNom,
		originaux = originaux,
		marques = marques,
		dossierMarques = dossierMarques,
		badge = nil,
		texteBadge = nil,
		revelees = {},
		effets = {},
		modifiees = {},
	}
end

--- Remise à zéro avant une réutilisation : couleurs et matières d'origine, marques cachées et hors du Workspace.
local function remettre(robot: Robot)
	for part in robot.modifiees do
		local origine = robot.originaux[part]
		part.Color = origine.couleur
		part.Material = origine.matiere
	end
	table.clear(robot.modifiees)
	table.clear(robot.effets)
	if robot.badge then
		robot.badge.Enabled = false
	end
	for _, id in robot.revelees do
		local marque = robot.marques[id]
		for _, part in marque.pieces do
			part.Transparency = 1
		end
		marque.dossier.Parent = nil
	end
	table.clear(robot.revelees)
end

--- Badge « ×N » d'un lot, créé au premier besoin et gardé avec le robot (recyclé avec lui) ; caché sous 2 robots.
local function afficherLot(robot: Robot, nombre: number)
	if nombre < 2 then
		if robot.badge then
			robot.badge.Enabled = false
		end
		return
	end
	if not robot.badge then
		local gui = Instance.new("BillboardGui")
		gui.Name = "Lot"
		gui.Size = UDim2.fromOffset(46, 24)
		gui.StudsOffset = Vector3.new(0, 2.6, 0)
		gui.LightInfluence = 0
		gui.MaxDistance = 150
		local fond = Instance.new("Frame")
		fond.Size = UDim2.fromScale(1, 1)
		fond.BackgroundColor3 = Style.COULEURS.fondSombre
		fond.BackgroundTransparency = 0.15
		fond.BorderSizePixel = 0
		local coins = Instance.new("UICorner")
		coins.CornerRadius = UDim.new(0, 8)
		coins.Parent = fond
		Style.contour(fond, 2, Style.COULEURS.argent)
		robot.texteBadge = Style.texte(
			fond,
			"Nombre",
			"",
			{ titre = true, couleur = Style.COULEURS.argent, tailleMin = 10, tailleMax = 18 }
		)
		fond.Parent = gui
		gui.Parent = robot.modele.PrimaryPart
		robot.badge = gui
	end
	local badge, texte = robot.badge :: BillboardGui, robot.texteBadge :: TextLabel
	texte.Text = string.format(Textes.lot, nombre)
	badge.Enabled = true
end

local function arreterBoucle()
	if boucle then
		boucle:Disconnect()
		boucle = nil
	end
end

--- Compte la pièce comme retirée tout de suite ; elle quitte le tapis à la prochaine image (ou à l'instant, voir liberer).
local function compter(parcelle: number, delta: number)
	total += delta
	couts[parcelle] = (couts[parcelle] or 0) + delta
end

local function retirer(piece: Piece)
	if not piece.retire then
		piece.retire = true
		compter(piece.parcelle, -piece.cout)
	end
end

local function liberer(piece: Piece)
	retirer(piece)
	piece.robot.modele.Parent = nil
	local pile = reserve[piece.trajet]
	if not pile then
		pile = {}
		reserve[piece.trajet] = pile
	end
	table.insert(pile, piece.robot)
end

--- Retire les robots en route d'une parcelle (et d'un seul générateur si `trajet` est donné).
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

--- Place du Corps d'un robot à cette distance du tapis : sur le tapis, avant (-Z) dans le sens de la marche. Rien n'est
--- créé en dehors du CFrame rendu : la rotation (regard horizontal, haut +Y) s'écrit avec les nombres du sens de marche.
local function cadreCorps(parcelle: number, etage: number, distance: number, hauteur: number): CFrame
	local trace, repere = pistes[etage], reperes[parcelle]
	local x, z, wx, wz = PlacementRobots.sur(trace, repere, distance)
	return CFrame.new(x, repere.y + trace.y + hauteur, z, -wz, 0, -wx, 0, 1, 0, wx, 0, -wz)
end

--- Ajoute les pièces visibles du robot (Corps, autres pièces, marques montrées) aux listes de BulkMoveTo.
local function remplir(piece: Piece, cadre: CFrame, n: number): number
	local robot = piece.robot
	for i, part in robot.pieces do
		n += 1
		liste[n] = part
		positions[n] = cadre * robot.decalages[i]
	end
	for _, id in robot.revelees do
		local marque = robot.marques[id]
		for i, part in marque.pieces do
			n += 1
			liste[n] = part
			positions[n] = cadre * marque.decalages[i]
		end
	end
	return n
end

--- Retire la plus ancienne pièce animée de `parcelle` pour faire de la place (elle part à la prochaine image).
local function faireDePlace(parcelle: number): boolean
	for _, piece in actives do
		if piece.parcelle == parcelle and not piece.retire then
			retirer(piece)
			return true
		end
	end
	return false
end

--- Faut-il accepter `cout` pièces de plus pour cette parcelle ? Au plafond, on retire des robots à la parcelle qui cède
--- (MarquesRobots.victime) : la parcelle du joueur local passe d'abord, les autres se partagent le reste à égalité.
local function obtenirPlace(parcelle: number, cout: number): boolean
	local locale = Players.LocalPlayer:GetAttribute(Disposition.ATTRIBUTS.parcelle)
	while MarquesRobots.decider(total, cout, PLAFOND_PIECES, false) ~= "accepter" do
		local victime = MarquesRobots.victime(couts, parcelle, cout, if typeof(locale) == "number" then locale else nil)
		if not (victime and faireDePlace(victime)) then
			return false
		end
	end
	return true
end

local function presente(parcelle: number): (string) -> boolean
	return function(id: string): boolean
		local deja = presents[parcelle]
		return deja ~= nil and deja[id] == true
	end
end

--- Montre la marque d'un améliorateur sur ce robot : ses pièces (si le plafond le permet) et ses couleurs et matières.
local function reveler(piece: Piece, id: string)
	local robot = piece.robot
	local marque, regle = robot.marques[id], robot.gabarit.marques[id]
	if not (marque and regle) then
		return
	end
	local cout = #marque.pieces
	if cout > 0 then
		if not obtenirPlace(piece.parcelle, cout) then
			return
		end
		for _, part in marque.pieces do
			part.Transparency = 0
		end
		marque.dossier.Parent = robot.dossierMarques
		compter(piece.parcelle, cout)
		piece.cout += cout
		table.insert(robot.revelees, id)
	end
	for _, nom in MarquesRobots.cumuler(robot.effets, regle) do
		local effet = robot.effets[nom]
		local pieces: { Part } = robot.parNom[nom] or {}
		for _, part in pieces do
			if effet.couleur then
				part.Color = effet.couleur
			end
			if effet.matiere then
				part.Material = (Enum.Material :: any)[effet.matiere] :: Enum.Material
			end
			robot.modifiees[part] = true
		end
	end
end

--- Une image : montre les marques des portes franchies, retire les robots arrivés, place les autres. Seule boucle du module.
local function avancer()
	local maintenant = Workspace:GetServerTimeNow()
	for _, piece in actives do
		if not piece.retire then
			-- Une horloge en avance sur la naissance donnerait un temps négatif : le robot attend au début du tapis.
			local distance = piece.distance + Reglages.TAPIS.vitesse * math.max(0, maintenant - piece.depart)
			piece.courant = distance
			if piece.nombre > 1 or #piece.arrivees > 1 then
				local restants = PlacementRobots.restants(piece.arrivees, maintenant)
				if restants ~= piece.nombre then
					piece.nombre = restants
					afficherLot(piece.robot, restants)
				end
			end
			local suite = portes[piece.etage]
			local porte = suite[piece.suivante]
			if porte and porte.distance <= distance then
				local ids: { string }
				piece.suivante, ids = MarquesRobots.franchies(suite, piece.suivante, distance, presente(piece.parcelle))
				for _, id in ids do
					reveler(piece, id)
				end
			end
		end
	end
	for rang = #actives, 1, -1 do
		local piece = actives[rang]
		if piece.retire or maintenant >= piece.arrivee then
			liberer(piece)
			actives[rang] = actives[#actives]
			actives[#actives] = nil
		end
	end
	table.clear(liste)
	table.clear(positions)
	local n = 0
	for _, piece in actives do
		n = remplir(piece, cadreCorps(piece.parcelle, piece.etage, piece.courant, piece.robot.hauteur), n)
	end
	if n > 0 then
		Workspace:BulkMoveTo(liste, positions, Enum.BulkMoveMode.FireCFrameChanged)
	elseif #actives == 0 then
		arreterBoucle()
	end
end

local function naissance(parcelle: unknown, trajet: unknown, depart: unknown)
	-- Reçu du réseau : on vérifie la forme, un message faux ne doit ni planter ni créer de robot hors du tapis.
	if not (nombreFini(parcelle) and nombreFini(depart) and typeof(trajet) == "string") then
		return
	end
	local numero = parcelle :: number
	local id = trajet :: string
	local batiment = Disposition.batiment(id)
	local achat = Reglages.PAR_ID[id]
	local etage = Reglages.ETAGE_DE[id]
	if numero % 1 ~= 0 or numero < 1 or numero > Reglages.PARCELLES then
		return
	end
	if not (batiment and achat and etage and pistes[etage] and achat.effet.genre == "generateur") then
		return
	end
	if not dossier then
		return
	end
	local maintenant = Workspace:GetServerTimeNow()
	local arrivee = (depart :: number) + Regles.dureeTrajet(id) -- l'instant du crédit : le robot disparaît à cet instant
	if maintenant >= arrivee then
		return -- déjà vendu (message arrivé en retard)
	end
	-- Le robot paraît sur sa place de naissance, ou à un écart (3,4 studs) au plus s'il y a un robot d'amont : seul un tapis plein le met
	-- dans le lot d'un robot affiché. Rien ne change au serveur : le crédit garde l'heure du passage à la bouche.
	table.clear(voisins)
	table.clear(hotes)
	for _, autre in actives do
		if autre.parcelle == numero and autre.etage == etage and not autre.retire then
			table.insert(voisins, autre)
			table.insert(hotes, autre)
		end
	end
	local distance, rang = PlacementRobots.accueillir(
		Disposition.departTapis(id),
		depart :: number,
		voisins,
		Reglages.TAPIS.vitesse,
		espaces[etage]
	)
	local hote = if rang then hotes[rang] else nil
	table.clear(voisins)
	table.clear(hotes)
	if not distance then
		if not hote then
			return
		end
		table.insert(hote.arrivees, arrivee)
		hote.nombre = PlacementRobots.restants(hote.arrivees, maintenant)
		afficherLot(hote.robot, hote.nombre)
		return
	end
	-- Décalé vers l'amont, il n'atteint pas tout à fait la bouche à l'heure du crédit (un écart, 0,34 s au plus) : il disparaît
	-- à cette heure ; décalé vers l'aval, il atteint la bouche avant et disparaît là.
	local vue =
		math.min(arrivee, (depart :: number) + (Disposition.distanceVente(etage) - distance) / Reglages.TAPIS.vitesse)
	if maintenant >= vue then
		return
	end
	local modele = gabarit(id)
	if not (modele and obtenirPlace(numero, modele.cout)) then
		return
	end
	local pile = reserve[id]
	local robot = if pile and #pile > 0 then table.remove(pile) :: Robot else creerRobot(modele)
	remettre(robot) -- à chaque réutilisation : couleurs d'origine, marques cachées
	local piece: Piece = {
		robot = robot,
		parcelle = numero,
		etage = etage,
		trajet = id,
		depart = depart :: number,
		distance = distance,
		arrivee = vue,
		arrivees = { arrivee },
		nombre = 1,
		courant = distance + Reglages.TAPIS.vitesse * math.max(0, maintenant - (depart :: number)),
		suivante = 1,
		cout = modele.cout,
		retire = false,
	}
	compter(numero, piece.cout)
	table.insert(actives, piece)
	robot.modele.Parent = dossier
	-- Placé tout de suite : sans cela le robot resterait à l'origine jusqu'à la prochaine image.
	table.clear(liste)
	table.clear(positions)
	remplir(piece, cadreCorps(numero, etage, piece.courant, robot.hauteur), 0)
	Workspace:BulkMoveTo(liste, positions, Enum.BulkMoveMode.FireCFrameChanged)
	table.clear(liste)
	table.clear(positions)
	if not boucle then
		boucle = RunService.Heartbeat:Connect(avancer)
	end
end

local function batimentVisible(instance: Instance, visible: boolean)
	local id = instance:GetAttribute(Disposition.ATTRIBUTS.achatId)
	local parcelle = instance:GetAttribute(Disposition.ATTRIBUTS.parcelle)
	if typeof(id) ~= "string" or typeof(parcelle) ~= "number" then
		return
	end
	local deja = presents[parcelle]
	if not deja then
		deja = {}
		presents[parcelle] = deja
	end
	if visible then
		deja[id] = true
	else
		deja[id] = nil
	end
end

local function surBatimentAjoute(instance: Instance)
	batimentVisible(instance, true)
end

local function surBatimentRetire(instance: Instance)
	batimentVisible(instance, false)
	-- Le bâtiment d'un générateur disparaît (départ du joueur, étage masqué) : ses robots en route n'existent plus.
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
	table.insert(connexions, CollectionService:GetInstanceAddedSignal(tagBatiment):Connect(surBatimentAjoute))
	table.insert(connexions, CollectionService:GetInstanceRemovedSignal(tagBatiment):Connect(surBatimentRetire))
	for _, instance in CollectionService:GetTagged(tagBatiment) do
		surBatimentAjoute(instance)
	end
	-- Une chaîne par étage (0 : rez-de-chaussée) : ses portes, et la piste de son tapis.
	local catalogues: { [number]: { Reglages.Achat } } = {}
	local batiments: { [number]: { [string]: Disposition.Batiment } } = {}
	local function preparerEtage(etage: number)
		local chaine = Disposition.chaine(etage)
		catalogues[etage] = Reglages.catalogue(etage)
		batiments[etage] = chaine.batiments
		pistes[etage] = PlacementRobots.tracer(chaine.tapis.points, function(distance: number)
			return Disposition.pointTapis(distance, etage)
		end)
		espaces[etage] = PlacementRobots.espace(pistes[etage])
	end
	preparerEtage(0)
	for etage in Disposition.ETAGES do
		preparerEtage(etage)
	end
	portes = MarquesRobots.portesImmeuble(catalogues, batiments)
	for numero, parcelle in Disposition.PARCELLES do
		reperes[numero] = PlacementRobots.repere(parcelle.position, parcelle.lacet)
	end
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
	for _, pile in reserve do
		for _, robot in pile do
			robot.modele:Destroy()
		end
	end
	table.clear(reserve)
	table.clear(gabarits)
	table.clear(presents)
	table.clear(liste)
	table.clear(positions)
	table.clear(voisins)
	table.clear(hotes)
	table.clear(reperes)
	table.clear(pistes)
	table.clear(portes)
	total = 0
	table.clear(couts)
	table.clear(espaces)
	if dossier then
		dossier:Destroy()
		dossier = nil
	end
end

return AnimationPieces
