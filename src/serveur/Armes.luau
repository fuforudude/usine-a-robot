--!strict
-- Armes et combat entre joueurs (spec 2026-12-16-armes-course-portail) : porte-armes (ProximityPrompt, l'arme va dans
-- le Backpack), coups validés (remote Attaquer), projectiles simulés ici et rayons (spec 2026-12-17-armes-etages, remotes
-- Coup et Impact), mort ou départ moins de delaiVol après un coup (une part de l'argent passe à
-- son auteur, Armes.partir appelé par Joueurs avant la sauvegarde), apparition protégée (ForceField),
-- portail de sécurité (groupes de collision, et renvoi des intrus par le serveur). Règles : partage/ReglesArmes.
-- L'inventaire se vide à la mort sans code : Roblox recrée le Backpack à chaque apparition.
-- Combats d'arène : inchangés ; un joueur sur sa tribune reste attaquable, mais aucune arme n'atteint une autre arène.
local CollectionService = game:GetService("CollectionService")
local PhysicsService = game:GetService("PhysicsService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local ArgentTest = require(ReplicatedStorage.Partage.ArgentTest)
local Disposition = require(ReplicatedStorage.Partage.Disposition)
local Nombres = require(ReplicatedStorage.Partage.Nombres)
local Reglages = require(ReplicatedStorage.Partage.Reglages)
local ReglesArmes = require(ReplicatedStorage.Partage.ReglesArmes)
local ReglesPotions = require(ReplicatedStorage.Partage.ReglesPotions)
local Remotes = require(ReplicatedStorage.Partage.Remotes)
local Donnees = require(script.Parent.Donnees)
local Usine = require(script.Parent.Usine)
local Validation = require(script.Parent.Validation)

local JOUEURS = Reglages.JOUEURS
local NOMS, TAGS, ATTRIBUTS = Disposition.NOMS, Disposition.TAGS, Disposition.ATTRIBUTS
local PORTAIL = "portail_securite"
local MARGE_PRISE = 4 -- studs de plus que le ProximityPrompt : le personnage a pu bouger pendant l'aller-retour réseau

local derniersCoups: { [Player]: number } = {}
local marques: { [Player]: ReglesArmes.Marque } = {} -- dernier coup reçu, par victime
local champs: { Instance } = {} -- champs de force des portails : traversables par les coups (spec)
local equipes: { [Instance]: boolean } = {} -- bâtiments (porte-armes, portail) déjà branchés

-- Un projectile en vol, simulé par le serveur (spec 2026-12-17-armes-etages).
type Tir = {
	auteur: Player,
	numero: number, -- celui du client de l'auteur, pour relier l'affichage
	projectile: Reglages.Projectile,
	portee: number,
	degats: number, -- fixés au tir (bonus de force compris)
	position: Vector3,
	direction: Vector3, -- unitaire
	parcouru: number, -- studs
}
local tirs: { Tir } = {}

local Armes = {}

local function groupeChamp(numero: number): string
	return `ChampForce{numero}`
end

local function groupeProprietaire(numero: number): string
	return `Proprietaire{numero}`
end

local function repereParcelle(numero: number): CFrame
	local p = Disposition.PARCELLES[numero]
	return CFrame.new(p.position.x, p.position.y, p.position.z) * CFrame.Angles(0, math.rad(p.lacet), 0)
end

-- L'humanoïde et la racine d'un personnage vivant, sinon nil.
local function vivant(personnage: Model?): (Humanoid?, BasePart?)
	local humanoide = if personnage then personnage:FindFirstChildOfClass("Humanoid") else nil
	local racine = if personnage then personnage:FindFirstChild("HumanoidRootPart") else nil
	if humanoide and humanoide.Health > 0 and racine and racine:IsA("BasePart") then
		return humanoide, racine
	end
	return nil, nil
end

local function message(joueur: Player, texte: string, genre: Remotes.GenreMessage)
	Remotes.obtenir("Message"):FireClient(joueur, texte, genre)
end

-- Porte-armes ----------------------------------------------------------------------------------------------------------

-- Le Tool de cette arme : le modèle de World (ServerStorage.Armes.<id>), sinon une poignée de secours.
local function fabriquer(id: string): Tool
	local dossier = ServerStorage:FindFirstChild(NOMS.armes)
	local modele = if dossier then dossier:FindFirstChild(id) else nil
	local outil: Tool
	if modele and modele:IsA("Tool") and modele:FindFirstChild("Handle") then
		outil = modele:Clone()
	else
		outil = Instance.new("Tool")
		local poignee = Instance.new("Part")
		poignee.Name = "Handle"
		poignee.Size = Vector3.new(0.5, 0.5, 3)
		poignee.Color = Color3.fromRGB(90, 95, 105)
		poignee.CanCollide = false
		poignee.Massless = true
		poignee.Parent = outil
	end
	outil.Name = Reglages.PAR_ID[id].nom
	outil.CanBeDropped = false
	outil:SetAttribute(ATTRIBUTS.arme, id)
	return outil
end

local function possede(joueur: Player, id: string): boolean
	local conteneurs: { Instance } = {}
	local sac, personnage = joueur:FindFirstChildOfClass("Backpack"), joueur.Character
	if sac then
		table.insert(conteneurs, sac)
	end
	if personnage then
		table.insert(conteneurs, personnage)
	end
	for _, conteneur in conteneurs do
		for _, outil in conteneur:GetChildren() do
			if outil:IsA("Tool") and outil:GetAttribute(ATTRIBUTS.arme) == id then
				return true
			end
		end
	end
	return false
end

-- N'importe quel joueur vivant et proche prend l'arme, une seule de chaque sorte à la fois.
local function prendre(joueur: Player, id: string, presentoir: BasePart)
	local _, racine = vivant(joueur.Character)
	local sac = joueur:FindFirstChildOfClass("Backpack")
	if
		not racine
		or not sac
		or not Validation.aPortee(racine.Position, presentoir.Position, JOUEURS.porteePrise + MARGE_PRISE)
		or possede(joueur, id)
	then
		return
	end
	fabriquer(id).Parent = sac
end

local function brancherPorteArme(batiment: Instance, id: string)
	local trouve = batiment:FindFirstChild(NOMS.porteArme, true) or batiment:FindFirstChildWhichIsA("BasePart", true)
	if not trouve or not trouve:IsA("BasePart") then
		warn(`[Armes] porte-arme sans Part : {batiment:GetFullName()}`)
		return
	end
	local presentoir = trouve
	equipes[batiment] = true
	local invite = Instance.new("ProximityPrompt")
	invite.ActionText = "Prendre"
	invite.ObjectText = Reglages.PAR_ID[id].nom
	invite.MaxActivationDistance = JOUEURS.porteePrise
	invite.RequiresLineOfSight = false
	invite.Triggered:Connect(function(joueur)
		prendre(joueur, id, presentoir)
	end)
	invite.Parent = presentoir
end

-- Portail de sécurité : le champ de force n'arrête pas le propriétaire de sa parcelle (groupes de collision).
local function brancherPortail(batiment: Instance)
	local champ = batiment:FindFirstChild(NOMS.champForce, true)
	local numero = batiment:GetAttribute(ATTRIBUTS.parcelle)
	if not champ or not champ:IsA("BasePart") or typeof(numero) ~= "number" or not Disposition.PARCELLES[numero] then
		warn(`[Armes] portail de sécurité sans ChampForce ou sans parcelle : {batiment:GetFullName()}`)
		return
	end
	equipes[batiment] = true
	champ.CanCollide = true -- solide, donc touché par un rayon malgré CanQuery = false : exclu des coups (champs)
	champ.CollisionGroup = groupeChamp(numero)
	table.insert(champs, champ)
	champ.Destroying:Once(function() -- portail disparu : plus rien à exclure des coups
		local i = table.find(champs, champ)
		if i then
			table.remove(champs, i)
		end
	end)
end

local function brancher(batiment: Instance)
	local id = batiment:GetAttribute(ATTRIBUTS.achatId)
	if equipes[batiment] or typeof(id) ~= "string" then
		return
	end
	if ReglesArmes.arme(id) then
		brancherPorteArme(batiment, id)
	elseif id == PORTAIL then
		brancherPortail(batiment)
	end
	if equipes[batiment] then
		batiment.Destroying:Once(function()
			equipes[batiment] = nil
		end)
	end
end

-- Combat --------------------------------------------------------------------------------------------------------------

-- La victime meurt (coup, Reset, chute) ou part : son argent va à l'auteur de son dernier coup s'il est récent. Une
-- seule fois par mort ou départ : la marque est effacée.
local function solder(victime: Player, depart: boolean)
	local marque = marques[victime]
	marques[victime] = nil
	local tueur: Player? = ReglesArmes.beneficiaire(victime, marque, os.clock())
	local profilTueur = if tueur then Donnees.obtenir(tueur) else nil
	local profilVictime = Donnees.obtenir(victime)
	if not tueur or not profilTueur or not profilVictime then
		return
	end
	-- Aucune attente entre la lecture et les deux écritures.
	local montant = ReglesArmes.butin(tueur, victime, profilVictime.argent)
	-- Un testeur en production n'est pas volé (spec argent de test, « Après la relecture »).
	if ArgentTest.protegeDuVol(RunService:IsStudio(), game.PlaceId, victime.UserId) then
		montant = 0
	end
	if montant == 0 then
		return
	end
	profilVictime.argent -= montant
	profilTueur.argent += montant
	Usine.envoyerEtat(tueur)
	local somme = Nombres.abreger(montant)
	if depart then
		message(tueur, `{victime.DisplayName} a fui le combat : tu prends une part de son argent, +{somme}.`, "succes")
		return
	end
	Usine.envoyerEtat(victime)
	message(tueur, `Tu as vaincu {victime.DisplayName} et pris une part de son argent : +{somme}.`, "succes")
	message(
		victime,
		`{tueur.DisplayName} t'a vaincu et a pris une part de ton argent : -{somme}. Ton collecteur est intact.`,
		"erreur"
	)
end

-- Les personnages vivants des joueurs (candidats d'un coup) et les paramètres d'un rayon de ligne de vue ou de décor :
-- il traverse tous les personnages et les champs de force des portails (spec), et ce qui n'est pas solide (boutons,
-- vitres décoratives).
local function combattants(): ({ ReglesArmes.Candidat }, RaycastParams)
	local candidats: { ReglesArmes.Candidat } = {}
	local exclus: { Instance } = table.clone(champs)
	for _, autre in Players:GetPlayers() do
		local sien = autre.Character
		if sien then
			table.insert(exclus, sien)
			local _, racineAutre = vivant(sien)
			if racineAutre then
				local protege = sien:FindFirstChildOfClass("ForceField") ~= nil
				table.insert(
					candidats,
					{ joueur = autre, position = racineAutre.Position, vivant = true, protege = protege }
				)
			end
		end
	end
	local parametres = RaycastParams.new()
	parametres.FilterType = Enum.RaycastFilterType.Exclude
	parametres.FilterDescendantsInstances = exclus
	parametres.RespectCanCollide = true
	return candidats, parametres
end

-- Un coup qui touche : marque (pour le vol à la mort) et dégâts ; une mort passe par Died (solder), comme un Reset.
local function blesser(auteur: Player, victime: Player, degats: number)
	local humanoide = vivant(victime.Character)
	if humanoide then
		marques[victime] = { attaquant = auteur, quand = os.clock() }
		humanoide:TakeDamage(degats)
	end
end

-- Un projectile s'arrête en `point` : tous les clients le voient, il blesse `victime` (touchée de plein fouet) et, s'il
-- explose, tous ceux du souffle.
local function arreter(tir: Tir, point: Vector3, victime: ReglesArmes.Candidat?, candidats: { ReglesArmes.Candidat })
	Remotes.obtenir("Impact"):FireAllClients(tir.auteur, tir.numero, point)
	local touches: { ReglesArmes.Candidat } = if victime then { victime } else {}
	local explosion = tir.projectile.explosion
	if explosion then
		for _, candidat in ReglesArmes.souffle(point, explosion, tir.auteur, candidats) do
			if candidat ~= victime then
				table.insert(touches, candidat)
			end
		end
	end
	for _, candidat in touches do
		blesser(tir.auteur, candidat.joueur, tir.degats)
	end
end

-- Un pas de la simulation des projectiles en vol (Heartbeat) : chacun avance en ligne droite et s'arrête sur le premier
-- joueur touché, le premier obstacle solide ou au bout de sa portée.
local function avancerTirs(dt: number)
	if #tirs == 0 then
		return
	end
	local candidats, parametres = combattants()
	for i = #tirs, 1, -1 do
		local tir = tirs[i]
		local pas = math.min(tir.projectile.vitesse * dt, tir.portee - tir.parcouru)
		local depart = tir.position
		local fin = depart + tir.direction * pas
		local obstacle = Workspace:Raycast(depart, fin - depart, parametres)
		local limite = if obstacle then (obstacle.Position - depart).Magnitude / math.max(pas, 1e-6) else 1
		local victime, fraction = ReglesArmes.impact(depart, fin, tir.projectile.rayon, tir.auteur, candidats)
		if victime and fraction <= limite then
			table.remove(tirs, i)
			arreter(tir, depart + (fin - depart) * fraction, victime, candidats)
		elseif obstacle then
			table.remove(tirs, i)
			arreter(tir, obstacle.Position, nil, candidats)
		elseif tir.parcouru + pas >= tir.portee - 1e-6 then
			table.remove(tirs, i)
			arreter(tir, fin, nil, candidats)
		else
			tir.position, tir.parcouru = fin, tir.parcouru + pas
		end
	end
end

local function attaquer(joueur: Player, visee: unknown, numero: unknown)
	if not ReglesArmes.viseeValable(visee) then
		return
	end
	local personnage = joueur.Character
	local _, racine = vivant(personnage)
	local outil = if personnage then personnage:FindFirstChildOfClass("Tool") else nil
	local id = if outil then outil:GetAttribute(ATTRIBUTS.arme) else nil
	local arme = ReglesArmes.arme(id)
	local maintenant = os.clock()
	if
		not personnage
		or not racine
		or not arme
		or typeof(id) ~= "string"
		or not ReglesArmes.coupPermis(derniersCoups[joueur], maintenant, arme)
	then
		return
	end
	derniersCoups[joueur] = maintenant
	local protection = personnage:FindFirstChildOfClass("ForceField")
	if protection then
		protection:Destroy() -- frapper met fin à sa propre protection d'apparition
	end

	local candidats, parametres = combattants()
	local origine, point = racine.Position, visee :: Vector3
	local cible = ReglesArmes.cible(joueur, origine, point, arme, candidats, function(position)
		return Workspace:Raycast(origine, position - origine, parametres) == nil
	end, racine.CFrame.LookVector)
	local degats = ReglesPotions.degats(arme.degats, joueur:GetAttribute(ATTRIBUTS.multiplicateurDegats))
	local n = ReglesArmes.numero(numero)
	local axe = (if cible then cible.position else point) - origine
	local direction = if axe.Magnitude > 1e-3 then axe.Unit else racine.CFrame.LookVector

	local fin = origine
	if arme.projectile then
		-- Il part vers la cible choisie (aide à la visée) ou la visée ; seul ce qu'il touchera en vol sera blessé.
		fin = origine + direction * arme.portee
		table.insert(tirs, {
			auteur = joueur,
			numero = n,
			projectile = arme.projectile,
			portee = arme.portee,
			degats = degats,
			position = origine,
			direction = direction,
			parcouru = 0,
		})
	elseif arme.distance then
		local obstacle = if cible then nil else Workspace:Raycast(origine, direction * arme.portee, parametres)
		fin = if cible then cible.position elseif obstacle then obstacle.Position else origine + direction * arme.portee
	end
	Remotes.obtenir("Coup"):FireAllClients(joueur, id, n, origine, fin)
	if cible and not arme.projectile then
		blesser(joueur, cible.joueur, degats)
	end
end

-- Apparition et portail -----------------------------------------------------------------------------------------------

-- Le groupe de collision d'une partie du personnage : celui du propriétaire de sa parcelle actuelle (il passe son champ
-- de force), Default sans parcelle.
local function regler(joueur: Player, partie: Instance)
	if partie:IsA("BasePart") then
		local numero = joueur:GetAttribute(ATTRIBUTS.parcelle)
		partie.CollisionGroup = if typeof(numero) == "number" then groupeProprietaire(numero) else "Default"
	end
end

local function reglerPersonnage(joueur: Player, personnage: Model?)
	if personnage then
		for _, partie in personnage:GetDescendants() do
			regler(joueur, partie)
		end
	end
end

local function apparaitre(joueur: Player, personnage: Model)
	local protection = Instance.new("ForceField")
	protection.Parent = personnage
	task.delay(JOUEURS.invulnerabilite, function()
		if protection.Parent then
			protection:Destroy()
		end
	end)
	reglerPersonnage(joueur, personnage)
	personnage.DescendantAdded:Connect(function(partie) -- déconnecté à la destruction du personnage
		regler(joueur, partie)
	end)
	local humanoide = personnage:WaitForChild("Humanoid", 10)
	if humanoide and humanoide:IsA("Humanoid") then
		humanoide.MaxHealth = JOUEURS.vie
		humanoide.Health = JOUEURS.vie
		humanoide.Died:Connect(function()
			solder(joueur, false)
		end)
	end
end

local function arriver(joueur: Player)
	joueur.CharacterAdded:Connect(function(personnage)
		apparaitre(joueur, personnage)
	end)
	-- Parcelle attribuée (ou changée) après l'apparition, personnage déjà là au démarrage.
	joueur:GetAttributeChangedSignal(ATTRIBUTS.parcelle):Connect(function()
		reglerPersonnage(joueur, joueur.Character)
	end)
	if joueur.Character then
		task.spawn(apparaitre, joueur, joueur.Character)
	end
end

-- Contrôle serveur du portail : un autre joueur à l'intérieur d'une base fermée (passé à travers un mur, ou déjà là à
-- l'achat du portail) est renvoyé devant la porte. Au plus 6 x 6 tests de position par passage.
local function controlerPortails(versSortie: CFrame)
	local joueurs = Players:GetPlayers()
	for _, proprietaire in joueurs do
		local numero, profil = proprietaire:GetAttribute(ATTRIBUTS.parcelle), Donnees.obtenir(proprietaire)
		local achats = if profil then profil.achats else nil
		if typeof(numero) ~= "number" or not Disposition.PARCELLES[numero] or typeof(achats) ~= "table" then
			continue
		end
		local portail = achats[PORTAIL] == true
		local repere = repereParcelle(numero)
		for _, autre in joueurs do
			local _, racine = vivant(autre.Character)
			if racine then
				local p = repere:PointToObjectSpace(racine.Position)
				local dedans = ReglesArmes.dansLaBase(p.X, p.Y, p.Z)
				if ReglesArmes.intrus(autre.UserId, proprietaire.UserId, portail, dedans) then
					(autre.Character :: Model):PivotTo(repere * versSortie)
				end
			end
		end
	end
end

local function surveillerPortails()
	local sortie = Disposition.EXPULSION
	local versSortie = CFrame.new(sortie.position.x, sortie.position.y, sortie.position.z)
		* CFrame.Angles(0, math.rad(sortie.lacet), 0)
	local signale = false
	while true do
		task.wait(JOUEURS.sondagePortail)
		-- Une erreur n'arrête pas la surveillance ; signalée une fois.
		xpcall(controlerPortails, function(erreur: unknown)
			if not signale then
				signale = true
				warn(`[Armes] contrôle du portail de sécurité : {erreur}`)
			end
		end, versSortie)
	end
end

function Armes.demarrer()
	Players.RespawnTime = JOUEURS.reapparition
	for numero in Disposition.PARCELLES do
		PhysicsService:RegisterCollisionGroup(groupeChamp(numero))
		PhysicsService:RegisterCollisionGroup(groupeProprietaire(numero))
		PhysicsService:CollisionGroupSetCollidable(groupeChamp(numero), groupeProprietaire(numero), false)
	end
	CollectionService:GetInstanceAddedSignal(TAGS.batiment):Connect(brancher)
	for _, batiment in CollectionService:GetTagged(TAGS.batiment) do
		brancher(batiment)
	end
	Remotes.obtenir("Attaquer").OnServerEvent:Connect(attaquer)
	RunService.Heartbeat:Connect(avancerTirs)
	Players.PlayerAdded:Connect(arriver)
	for _, joueur in Players:GetPlayers() do
		arriver(joueur)
	end
	task.spawn(surveillerPortails)
end

--- Départ d'un joueur, appelé par Joueurs AVANT la libération de son profil : son argent va à l'auteur d'un coup récent,
--- et ses propres coups ne rapportent plus rien.
function Armes.partir(joueur: Player)
	solder(joueur, true)
	derniersCoups[joueur] = nil
	for i = #tirs, 1, -1 do -- ses projectiles encore en vol disparaissent avec lui
		if tirs[i].auteur == joueur then
			table.remove(tirs, i)
		end
	end
	for victime, marque in marques do
		if marque.attaquant == joueur then
			marques[victime] = nil
		end
	end
end

return Armes
