--!strict
-- Les six parcelles : attribution, propriétaire affiché, apparition du personnage, boutons, bâtiments et étages montrés
-- ou masqués, plaques des collecteurs (contrat en tête de Disposition.luau). Ne connaît ni argent ni sauvegarde.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Disposition = require(ReplicatedStorage.Partage.Disposition)
local Reglages = require(ReplicatedStorage.Partage.Reglages)
local Regles = require(ReplicatedStorage.Partage.Regles)
local Validation = require(script.Parent.Validation)

type Parcelle = {
	numero: number,
	modele: Instance,
	apparition: CFrame,
	dossierBoutons: Instance,
	dossierBatiments: Instance,
	boutons: { [string]: BasePart }, -- étages compris (ceux que la carte contient)
	batiments: { [string]: Instance },
	etages: { [number]: Instance }, -- structure de chaque étage que la carte contient
	trappes: { [BasePart]: Instance }, -- trappe de chaque étage sur le trou de la cage d'ascenseur -> son parent
	proprietaire: Player?,
	plaque: BasePart?, -- plaque du collecteur, si la carte en a une
	suiviPersonnage: RBXScriptConnection?,
}

--- Contact validé d'un personnage vivant et proche. proprietaire : UserId, 0 si la parcelle est libre.
export type SurContact = (joueur: Player, id: string, proprietaire: number) -> ()
--- Contact validé du propriétaire, vivant et proche, avec la plaque du collecteur de sa parcelle.
export type SurPlaque = (joueur: Player) -> ()

local DELAI_CARTE = 30 -- s d'attente, au total, des instances de la carte
local DELAI_PERSONNAGE = 10 -- s
local DELAI_STREAMING = 3 -- s au plus d'attente du streaming avant de téléporter ; au-delà, le client finit d'attendre seul
local PORTEE_BOUTON = 10 -- studs entre le personnage et le bouton : un faux contact à distance est ignoré
local MARGE_PLAQUE = 1 -- studs autour de l'emprise de la plaque où le sondage compte encore le propriétaire dessus
local HAUTEUR_PLAQUE = 8 -- studs au plus, au-dessus ou au-dessous de la plaque, de la racine du personnage

local NOMS, ATTRIBUTS = Disposition.NOMS, Disposition.ATTRIBUTS
-- shortcut: achats que la carte peut ne pas encore avoir (World les construit après Gameplay) ; ignorés s'ils manquent,
-- au lieu d'arrêter le serveur. Retirer l'entrée une fois la carte livrée.
local RECENTS: { [string]: boolean } = { portail_securite = true }

local parcelles: { Parcelle } = {}
local parJoueur: { [Player]: Parcelle } = {}
local ailleurs: { [Player]: CFrame? } = {} -- joueurs en tower defense : où leur personnage apparaît
local etagesAbsents: { [number]: boolean } = {} -- déjà signalés
local plaques: { [Instance]: RBXScriptConnection } = {} -- plaques de collecteur écoutées

local Parcelles = {}

local function enCFrame(p: Disposition.Point, lacet: number): CFrame
	return CFrame.new(p.x, p.y, p.z) * CFrame.Angles(0, math.rad(lacet), 0)
end

-- Attend une instance de la carte jusqu'à `limite`, puis échoue en disant laquelle manque.
local function attendre(parent: Instance, nom: string, limite: number): Instance
	local enfant = parent:FindFirstChild(nom) or parent:WaitForChild(nom, math.max(0.1, limite - os.clock()))
	if not enfant then
		error(`[Parcelles] carte incomplète : {parent:GetFullName()}.{nom} est absent (monde/Parcelles.rbxm)`, 0)
	end
	return enfant
end

-- La racine du personnage s'il est vivant, sinon nil.
local function racineVivante(personnage: Model): BasePart?
	local humanoide = personnage:FindFirstChildOfClass("Humanoid")
	local racine = personnage:FindFirstChild("HumanoidRootPart")
	if not humanoide or humanoide.Health <= 0 or not racine or not racine:IsA("BasePart") then
		return nil
	end
	return racine
end

-- Le personnage est-il vivant et à `portee` de la cible ?
local function corpsProche(personnage: Model, cible: BasePart, portee: number): boolean
	local racine = racineVivante(personnage)
	return racine ~= nil and Validation.aPortee(racine.Position, cible.Position, portee)
end

-- Le personnage est-il vivant et debout sur la plaque (son emprise, à MARGE_PLAQUE près) ?
local function surLaPlaque(personnage: Model, plaque: BasePart): boolean
	local racine = racineVivante(personnage)
	if not racine then
		return false
	end
	local relatif = plaque.CFrame:PointToObjectSpace(racine.Position)
	local demi = plaque.Size / 2
	return math.abs(relatif.X) <= demi.X + MARGE_PLAQUE
		and math.abs(relatif.Z) <= demi.Z + MARGE_PLAQUE
		and math.abs(relatif.Y) <= HAUTEUR_PLAQUE
end

-- Le joueur à qui appartient cette part, si son personnage est vivant et à `portee` de la cible touchée.
local function joueurEnContact(partie: BasePart, cible: BasePart, portee: number): Player?
	local personnage = partie:FindFirstAncestorOfClass("Model")
	local joueur = if personnage then Players:GetPlayerFromCharacter(personnage) else nil
	return if joueur and personnage and corpsProche(personnage, cible, portee) then joueur else nil
end

local function idProprietaire(parcelle: Parcelle): number
	return if parcelle.proprietaire then parcelle.proprietaire.UserId else 0
end

-- Un étage n'est retenu que si la carte le contient en entier ; sinon il n'est ni montré ni achetable (World ne l'a pas
-- encore construit), et c'est signalé une fois.
local function chargerEtage(parcelle: Parcelle, numero: number, plan: Disposition.PlanEtage)
	local dossier = parcelle.modele:FindFirstChild(NOMS.etages)
	local structure = if dossier then dossier:FindFirstChild(`{NOMS.prefixeEtage}{numero}`) else nil
	local boutons: { [string]: BasePart } = {}
	local batiments: { [string]: Instance } = {}
	local complet = structure ~= nil
	for id in plan.boutons do
		local bouton = parcelle.dossierBoutons:FindFirstChild(id)
		if bouton and bouton:IsA("BasePart") then
			boutons[id] = bouton
		else
			complet = false
		end
	end
	for id in plan.batiments do
		local batiment = parcelle.dossierBatiments:FindFirstChild(id)
		if batiment then
			batiments[id] = batiment
		else
			complet = false
		end
	end
	if not complet or not structure then
		if not etagesAbsents[numero] then
			etagesAbsents[numero] = true
			warn(`[Parcelles] étage {numero} absent ou incomplet dans la carte : ni montré ni achetable`)
		end
		return
	end
	parcelle.etages[numero] = structure
	local trappe = structure:FindFirstChild(NOMS.trappeAscenseur)
	if trappe and trappe:IsA("BasePart") then
		parcelle.trappes[trappe] = structure
	end
	for id, bouton in boutons do
		parcelle.boutons[id] = bouton
	end
	for id, batiment in batiments do
		parcelle.batiments[id] = batiment
	end
end

local function charger(numero: number, modele: Instance, limite: number): Parcelle
	local repere = Disposition.PARCELLES[numero]
	local apparition = Disposition.APPARITION
	local parcelle: Parcelle = {
		numero = numero,
		modele = modele,
		apparition = enCFrame(repere.position, repere.lacet) * enCFrame(apparition.position, apparition.lacet),
		dossierBoutons = attendre(modele, NOMS.boutons, limite),
		dossierBatiments = attendre(modele, NOMS.batiments, limite),
		boutons = {},
		batiments = {},
		etages = {},
		trappes = {},
		proprietaire = nil,
		plaque = nil,
		suiviPersonnage = nil,
	}
	for id in Disposition.BATIMENTS do
		if not RECENTS[id] then
			parcelle.batiments[id] = attendre(parcelle.dossierBatiments, id, limite)
		end
	end
	for id in Disposition.BOUTONS do
		if not RECENTS[id] then
			local bouton = attendre(parcelle.dossierBoutons, id, limite)
			assert(bouton:IsA("BasePart"), `[Parcelles] {bouton:GetFullName()} n'est pas une part`)
			parcelle.boutons[id] = bouton
		end
	end
	for id in RECENTS do
		local bouton = parcelle.dossierBoutons:FindFirstChild(id)
		local batiment = parcelle.dossierBatiments:FindFirstChild(id)
		if bouton and bouton:IsA("BasePart") and batiment then
			parcelle.boutons[id], parcelle.batiments[id] = bouton, batiment
		elseif numero == 1 then
			warn(`[Parcelles] {id} absent de la carte : ni montré ni achetable (l'étage suivant reste fermé)`)
		end
	end
	for etage, plan in Disposition.ETAGES do
		chargerEtage(parcelle, etage, plan)
	end
	return parcelle
end

local function masquer(parcelle: Parcelle)
	for _, bouton in parcelle.boutons do
		bouton.Parent = nil
	end
	for _, batiment in parcelle.batiments do
		batiment.Parent = nil
	end
	for _, structure in parcelle.etages do
		structure.Parent = nil
	end
end

-- StreamingEnabled : la parcelle (ModelStreamingMode PersistentPerPlayer, posé par World) ne quitte jamais le client de
-- son propriétaire ; chez les autres, elle arrive et part d'un bloc. Sans effet sur une carte qui n'a pas ce mode.
local function persistance(parcelle: Parcelle, joueur: Player, garder: boolean)
	local modele = parcelle.modele
	if modele:IsA("Model") then
		local methode = if garder then modele.AddPersistentPlayer else modele.RemovePersistentPlayer
		pcall(methode, modele, joueur)
	end
end

-- Envoie au client ce qui entoure ce point avant d'y poser le personnage : attend, DELAI_STREAMING s au plus. Passé ce
-- délai, le client attend la suite sans tomber (Workspace.StreamingIntegrityMode). Sans StreamingEnabled : immédiat.
local function precharger(joueur: Player, cible: CFrame)
	pcall(joueur.RequestStreamAroundAsync, joueur, cible.Position, DELAI_STREAMING)
end

-- Pose le personnage sur sa parcelle une fois que Roblox l'a placé à l'apparition de la carte (après CharacterAdded).
local function placer(joueur: Player, personnage: Model)
	local limite = os.clock() + DELAI_PERSONNAGE
	while not personnage:IsDescendantOf(Workspace) do
		if os.clock() > limite then
			return
		end
		task.wait()
	end
	task.wait()
	local parcelle = parJoueur[joueur]
	if parcelle then
		precharger(joueur, ailleurs[joueur] or parcelle.apparition)
	end
	if parcelle and parJoueur[joueur] == parcelle and joueur.Character == personnage then
		personnage:PivotTo(ailleurs[joueur] or parcelle.apparition)
	end
end

--- Le joueur part en tower defense : ses prochaines apparitions se font à cet endroit ; nil : de nouveau sur sa parcelle.
function Parcelles.fixerAilleurs(joueur: Player, cible: CFrame?)
	ailleurs[joueur] = if parJoueur[joueur] then cible else nil
end

--- Est-il en tower defense (ou en train d'y entrer) ? Ni combat tour par tour, ni arme, ni potion pendant ce temps.
function Parcelles.estAilleurs(joueur: Player): boolean
	return if ailleurs[joueur] then true else false
end

--- Réserve la première parcelle libre au joueur, sans attente ; false s'il n'y en a plus.
function Parcelles.attribuer(joueur: Player): boolean
	for _, parcelle in parcelles do
		if not parcelle.proprietaire then
			parcelle.proprietaire = joueur
			parJoueur[joueur] = parcelle
			parcelle.modele:SetAttribute(ATTRIBUTS.proprietaireId, joueur.UserId)
			parcelle.modele:SetAttribute(ATTRIBUTS.proprietaireNom, joueur.DisplayName)
			joueur:SetAttribute(ATTRIBUTS.parcelle, parcelle.numero)
			persistance(parcelle, joueur, true)
			parcelle.suiviPersonnage = joueur.CharacterAdded:Connect(function(personnage)
				placer(joueur, personnage)
			end)
			if joueur.Character then
				task.spawn(placer, joueur, joueur.Character)
			end
			return true
		end
	end
	return false
end

--- Vide la parcelle du joueur et la rend libre.
function Parcelles.liberer(joueur: Player)
	local parcelle = parJoueur[joueur]
	if not parcelle then
		return
	end
	parJoueur[joueur] = nil
	ailleurs[joueur] = nil
	if parcelle.suiviPersonnage then
		parcelle.suiviPersonnage:Disconnect()
		parcelle.suiviPersonnage = nil
	end
	masquer(parcelle)
	persistance(parcelle, joueur, false)
	parcelle.modele:SetAttribute(ATTRIBUTS.proprietaireId, 0)
	parcelle.modele:SetAttribute(ATTRIBUTS.proprietaireNom, "")
	joueur:SetAttribute(ATTRIBUTS.parcelle, nil)
	parcelle.proprietaire = nil
end

--- Numéro de la parcelle du joueur, nil s'il n'en a pas.
function Parcelles.numero(joueur: Player): number?
	local parcelle = parJoueur[joueur]
	return if parcelle then parcelle.numero else nil
end

--- Montre les bâtiments achetés, les boutons proposés et les étages achetés, masque le reste.
function Parcelles.afficher(joueur: Player, achats: Regles.Achats, etages: number)
	local parcelle = parJoueur[joueur]
	if not parcelle then
		return
	end
	for id, batiment in parcelle.batiments do
		batiment.Parent = if achats[id] then parcelle.dossierBatiments else nil
	end
	for id, bouton in parcelle.boutons do
		bouton.Parent = if Regles.boutonVisible(id, achats, etages) then parcelle.dossierBoutons else nil
	end
	local dossier = parcelle.modele:FindFirstChild(NOMS.etages)
	for numero, structure in parcelle.etages do
		structure.Parent = if numero <= etages then dossier else nil
	end
	-- La cage de l'ascenseur remplace la trappe qui bouche son trou dans chaque plancher.
	for trappe, parent in parcelle.trappes do
		trappe.Parent = if achats[Disposition.ASCENSEUR.id] then nil else parent
	end
end

--- Envoie au client du joueur ce qui entoure cet endroit, ou l'apparition de sa parcelle (nil), avant Parcelles.poser.
--- Attend (DELAI_STREAMING s au plus) : tout est à revérifier après. Sans effet sans parcelle.
function Parcelles.precharger(joueur: Player, cible: CFrame?)
	local parcelle = parJoueur[joueur]
	if parcelle then
		precharger(joueur, cible or parcelle.apparition)
	end
end

--- Pose le personnage du joueur à cet endroit, ou à l'apparition de sa parcelle (nil), sans attente (Parcelles.precharger
--- avant). Sans effet sans parcelle ou sans personnage.
function Parcelles.poser(joueur: Player, cible: CFrame?)
	local parcelle, personnage = parJoueur[joueur], joueur.Character
	if parcelle and personnage and personnage.Parent then
		personnage:PivotTo(cible or parcelle.apparition)
	end
end

-- Écoute une plaque de collecteur : seul le propriétaire de la parcelle qui la contient la déclenche.
local function suivrePlaque(instance: Instance, surPlaque: SurPlaque)
	if plaques[instance] or not instance:IsA("BasePart") then
		return
	end
	local plaque = instance :: BasePart
	local parcelle: Parcelle? = nil
	for _, candidate in parcelles do
		if plaque:IsDescendantOf(candidate.modele) then
			parcelle = candidate
		end
	end
	if not parcelle then
		warn(`[Parcelles] plaque de collecteur hors d'une parcelle, ignorée : {plaque:GetFullName()}`)
		return
	end
	local sienne = parcelle
	sienne.plaque = plaque
	plaques[plaque] = plaque.Touched:Connect(function(partie)
		local joueur = joueurEnContact(partie, plaque, Reglages.COLLECTEUR.portee)
		if joueur and sienne.proprietaire == joueur then
			surPlaque(joueur)
		end
	end)
end

local function oublierPlaque(instance: Instance)
	local connexion = plaques[instance]
	if connexion then
		connexion:Disconnect()
		plaques[instance] = nil
		for _, parcelle in parcelles do
			if parcelle.plaque == instance then
				parcelle.plaque = nil
			end
		end
	end
end

-- Touched ne se redéclenche pas pour un joueur qui reste immobile sur la plaque : toutes les Reglages.COLLECTEUR.sondage
-- secondes, le propriétaire de chaque parcelle est testé (6 parcelles au plus, un test de position chacune).
local function sonder(surPlaque: SurPlaque)
	while true do
		task.wait(Reglages.COLLECTEUR.sondage)
		for _, parcelle in parcelles do
			local joueur, plaque = parcelle.proprietaire, parcelle.plaque
			local personnage = if joueur then joueur.Character else nil
			if joueur and plaque and personnage and surLaPlaque(personnage, plaque) then
				task.spawn(surPlaque, joueur) -- une erreur du vidage n'arrête pas le sondage
			end
		end
	end
end

--- Attend la carte (erreur claire si elle est incomplète), masque tout, puis écoute les boutons et les plaques des
--- collecteurs (y compris celles posées plus tard ; aucune n'est exigée).
function Parcelles.demarrer(surContact: SurContact, surPlaque: SurPlaque)
	local limite = os.clock() + DELAI_CARTE
	local dossier = attendre(attendre(Workspace, NOMS.monde, limite), NOMS.parcelles, limite)
	for numero = 1, Reglages.PARCELLES do
		local parcelle = charger(numero, attendre(dossier, `{NOMS.prefixeParcelle}{numero}`, limite), limite)
		masquer(parcelle)
		for id, bouton in parcelle.boutons do
			bouton.Touched:Connect(function(partie)
				local joueur = joueurEnContact(partie, bouton, PORTEE_BOUTON)
				if joueur then
					surContact(joueur, id, idProprietaire(parcelle))
				end
			end)
		end
		table.insert(parcelles, parcelle)
	end
	local tag = Disposition.TAGS.plaqueCollecteur
	CollectionService:GetInstanceAddedSignal(tag):Connect(function(instance)
		suivrePlaque(instance, surPlaque)
	end)
	CollectionService:GetInstanceRemovedSignal(tag):Connect(oublierPlaque)
	for _, instance in CollectionService:GetTagged(tag) do
		suivrePlaque(instance, surPlaque)
	end
	task.spawn(sonder, surPlaque)
end

return Parcelles
