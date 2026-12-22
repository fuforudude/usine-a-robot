--!strict
-- Tower defense (spec 2026-12-22-tower-defense) : salles d'attente, terrains clonés à la demande, parties solo et coop
-- jouées par MoteurTowerDefense, gains crédités une seule fois par joueur et par partie (ProgressionTowerDefense), quelle
-- que soit la façon d'en sortir. Contrat : en-tête de Remotes.luau.
--
-- Un joueur est « ailleurs » (Parcelles.fixerAilleurs) du moment où il part vers un terrain jusqu'à son retour : pas de
-- combat tour par tour, pas d'arme, pas de potion, et il réapparaît sur le terrain. Un terrain vit tant qu'un joueur y est
-- (membres), même partie finie (écran de fin, « Rejouer »).
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local Disposition = require(ReplicatedStorage.Partage.Disposition)
local Reglages = require(ReplicatedStorage.Partage.Reglages)
local ReglesTowerDefense = require(ReplicatedStorage.Partage.ReglesTowerDefense)
local Remotes = require(ReplicatedStorage.Partage.Remotes)
local ClassementTD = require(script.Parent.ClassementTD)
local Combats = require(script.Parent.Combats)
local Donnees = require(script.Parent.Donnees)
local Moteur = require(script.Parent.MoteurTowerDefense)
local Parcelles = require(script.Parent.Parcelles)
local ProgressionTowerDefense = require(script.Parent.ProgressionTowerDefense)
local Usine = require(script.Parent.Usine)
local Validation = require(script.Parent.Validation)

local TD, PLAN = Reglages.TOWER_DEFENSE, Disposition.TOWER_DEFENSE
local NOMS, TAGS, ATTRIBUTS = Disposition.NOMS, Disposition.TAGS, Disposition.ATTRIBUTS

type Evenement = ReglesTowerDefense.EvenementTD
type Raison = "victoire" | "defaite" | "depart"

type Membre = {
	equipe: { string },
	apparition: CFrame,
	joue: boolean, -- dans la partie en cours, donc gains pas encore crédités
}
type Partie = {
	emplacement: number,
	modele: Model,
	carte: number,
	infini: boolean,
	coop: boolean,
	membres: { [Player]: Membre }, -- présents sur le terrain
	moteur: Moteur.Partie?, -- nil pendant l'arrivée des joueurs, et une fois la partie finie
	horloge: ReglesTowerDefense.Horloge,
}
type Place = { joueur: Player, equipe: { string }, pret: boolean }
type Salle = {
	carte: number,
	infini: boolean,
	places: { Place },
	depart: number?, -- GetServerTimeNow() de la fin du décompte
	seul: boolean,
}
type Session = {
	derniers: { [string]: number }, -- os.clock() de la dernière demande retenue, par remote
	partie: Partie?, -- le terrain où il est (ou vers lequel il part)
	salle: Salle?,
	trajet: number, -- change à chaque départ vers un terrain ou vers l'usine : un trajet dépassé ne pose plus personne
	retour: boolean, -- en route vers l'usine
}

-- Refus d'une demande bien formée : le joueur est prévenu. Les demandes malformées sont ignorées sans réponse.
local MESSAGES: { [string]: string } = {
	combat_en_cours = "Termine d'abord ton combat.",
	partie_en_cours = "Une partie est déjà en cours.",
	robot_verrouille = "Ce robot n'est pas encore débloqué : achète d'abord son usine.",
	carte_fermee = "Finis d'abord la carte précédente.",
	infini_ferme = "Finis d'abord cette carte pour ouvrir son mode infini.",
	salle_pleine = `Cette salle est pleine ({TD.joueurs.max} joueurs).`,
}

local sessions: { [Player]: Session } = {}
local salles: { Salle } = {} -- dans l'ordre de création
local parties: { [number]: Partie } = {} -- par emplacement
local dossierTerrains: Instance

local TowerDefense = {}

-- La session d'un joueur chargé et pourvu d'une parcelle, créée au besoin ; nil sinon.
local function sessionDe(joueur: Player): Session?
	if not Donnees.obtenir(joueur) or not Parcelles.numero(joueur) then
		return nil
	end
	local session = sessions[joueur]
	if not session then
		session = { derniers = {}, partie = nil, salle = nil, trajet = 0, retour = false }
		sessions[joueur] = session
	end
	return session
end

-- La demande `nom` respecte-t-elle le délai depuis la précédente du même genre ? La retient si oui.
local function retenir(session: Session, nom: string, delai: number): boolean
	local maintenant = os.clock()
	if not Validation.delaiRespecte(session.derniers[nom], maintenant, delai) then
		return false
	end
	session.derniers[nom] = maintenant
	return true
end

local function prevenir(joueur: Player, refus: string)
	local texte = MESSAGES[refus]
	if texte then
		Remotes.obtenir("Message"):FireClient(joueur, texte, "erreur")
	end
end

-- Est-il dans une partie en cours, ou en train d'y arriver ? (Pas sur l'écran de fin.)
local function joueEnCours(joueur: Player, session: Session): boolean
	local partie = session.partie
	local membre = if partie then partie.membres[joueur] else nil
	return membre ~= nil and membre.joue
end

-- Salles d'attente -------------------------------------------------------------------------------------------------------

local function sallesVues(): { ReglesTowerDefense.SalleTD }
	local vues: { ReglesTowerDefense.SalleTD } = {}
	for _, salle in salles do
		local joueurs = {}
		for _, place in salle.places do
			table.insert(joueurs, { userId = place.joueur.UserId, nom = place.joueur.DisplayName, pret = place.pret })
		end
		table.insert(vues, {
			carte = salle.carte,
			infini = salle.infini,
			joueurs = joueurs,
			depart = salle.depart,
			seul = salle.seul,
		})
	end
	return vues
end

local function diffuserSalles()
	Remotes.obtenir("SallesTD"):FireAllClients(sallesVues())
end

local function placeDe(salle: Salle, joueur: Player): (Place?, number)
	for rang, place in salle.places do
		if place.joueur == joueur then
			return place, rang
		end
	end
	return nil, 0
end

local function supprimerSalle(salle: Salle)
	local rang = table.find(salles, salle)
	if rang then
		table.remove(salles, rang)
	end
	salle.depart = nil -- le décompte en cours devient sans objet
end

local function oterDeSalle(joueur: Player, session: Session)
	local salle = session.salle
	if not salle then
		return
	end
	session.salle = nil
	local _, rang = placeDe(salle, joueur)
	table.remove(salle.places, rang)
	if #salle.places == 0 then
		supprimerSalle(salle)
	end
end

-- Terrains ---------------------------------------------------------------------------------------------------------------

-- Terrain de secours si World n'a pas livré celui de cette carte : un sol, pour que la partie reste jouable.
local function terrainSecours(): Model
	local modele = Instance.new("Model")
	local sol = Instance.new("Part")
	sol.Name = "Sol"
	sol.Anchored = true
	sol.Size = Vector3.new(PLAN.zone.x, 1, PLAN.zone.z)
	sol.CFrame = CFrame.new(0, -0.5, 0)
	sol.Parent = modele
	return modele
end

local function creerTerrain(emplacement: number, carte: number): Model
	local id = TD.cartes[carte].id
	local dossier = ServerStorage:FindFirstChild(NOMS.terrainsTD)
	local original = if dossier then dossier:FindFirstChild(id) else nil
	local modele: Model
	if original and original:IsA("Model") then
		modele = original:Clone()
	else
		warn(`[TowerDefense] ServerStorage.{NOMS.terrainsTD}.{id} absent : terrain de secours`)
		modele = terrainSecours()
		modele.WorldPivot = CFrame.new()
	end
	modele.Name = `{NOMS.prefixeTerrainTD}{emplacement}`
	modele.ModelStreamingMode = Enum.ModelStreamingMode.PersistentPerPlayer
	modele:SetAttribute(ATTRIBUTS.emplacementTD, emplacement)
	modele:SetAttribute(ATTRIBUTS.carteTD, id)
	local p = PLAN.emplacements[emplacement]
	modele:PivotTo(CFrame.new(p.x, p.y, p.z))
	CollectionService:AddTag(modele, TAGS.terrainTD)
	modele.Parent = dossierTerrains
	return modele
end

local function apparition(emplacement: number, carte: number, rang: number): CFrame
	local origine, plan = PLAN.emplacements[emplacement], PLAN.cartes[TD.cartes[carte].id]
	local p = plan.apparitions[rang]
	return CFrame.new(origine.x + p.x, origine.y + p.y, origine.z + p.z) * CFrame.Angles(0, math.rad(plan.lacet), 0)
end

-- Le joueur n'est plus sur ce terrain ; le dernier parti, le terrain disparaît. Sans effet s'il n'y est pas.
local function oterDuTerrain(joueur: Player, partie: Partie)
	if not partie.membres[joueur] then
		return
	end
	partie.membres[joueur] = nil
	local session = sessions[joueur]
	if session and session.partie == partie then
		session.partie = nil
	end
	if next(partie.membres) == nil then
		partie.moteur = nil
		if parties[partie.emplacement] == partie then
			parties[partie.emplacement] = nil
		end
		partie.modele:Destroy()
	else
		pcall(partie.modele.RemovePersistentPlayer, partie.modele, joueur)
	end
end

local function emplacementLibre(): number?
	for numero = 1, #PLAN.emplacements do
		if not parties[numero] then
			return numero
		end
	end
	return nil
end

-- Parties ----------------------------------------------------------------------------------------------------------------

local function envoyer(joueur: Player, evenements: { Evenement })
	Remotes.obtenir("EvenementTD"):FireClient(joueur, evenements)
end

-- Écrit au classement les records de ce joueur qui n'y sont pas encore (towerDefense.aClasser, sauvegardé : un échec ou un
-- départ en cours d'écriture est repris à son arrivée suivante).
local function classer(joueur: Player)
	local profil = Donnees.obtenir(joueur)
	if not profil then
		return
	end
	for id in profil.towerDefense.aClasser or {} :: { [string]: boolean } do
		local vague = profil.towerDefense.records[id]
		ClassementTD.enregistrer(joueur.UserId, id, vague, function()
			local actuel = Donnees.obtenir(joueur)
			local td = if actuel then actuel.towerDefense else nil
			if td and td.aClasser and td.records[id] == vague then
				td.aClasser[id] = nil
			end
		end)
	end
end

-- La partie est finie pour ce joueur : crédite ses vagues réussies, puis envoie `avant`, « fin » et l'état. Une seule fois
-- (membre.joue), sans attente. À son départ, les autres continuent.
local function clore(joueur: Player, partie: Partie, raison: Raison, avant: { Evenement })
	local membre, moteur = partie.membres[joueur], partie.moteur
	if not membre or not membre.joue then
		return
	end
	membre.joue = false
	local profil = Donnees.obtenir(joueur)
	if moteur and profil then
		local resultat = ProgressionTowerDefense.crediter(profil, membre.equipe, {
			carte = partie.carte,
			infini = partie.infini,
			coop = partie.coop,
			vagues = moteur.vagueFinie,
			victoire = raison == "victoire",
		})
		table.insert(avant, {
			genre = "fin",
			raison = raison,
			vagues = moteur.vagueFinie,
			gains = resultat.gains,
			carteOuverte = resultat.carteOuverte,
			record = resultat.record,
		})
		envoyer(joueur, avant)
		Usine.envoyerEtat(joueur)
		if resultat.record then
			classer(joueur)
		end
	end
	if moteur and raison == "depart" then
		Moteur.partir(moteur, joueur.UserId)
		if moteur.presents == 0 then
			partie.moteur = nil
		end
	end
end

-- Envoie à chacun ce que le moteur a produit depuis la dernière fois ; à la fin de la partie, la clôt pour tous.
local function diffuser(partie: Partie, moteur: Moteur.Partie)
	local evenements = Moteur.vider(moteur)
	local membres = table.clone(partie.membres)
	for joueur, membre in membres do
		if not membre.joue then
			continue
		end
		local siens = table.clone(evenements)
		local energie = Moteur.energieChangee(moteur, joueur.UserId)
		if energie then
			table.insert(siens, { genre = "energie", energie = energie })
		end
		if moteur.finie then
			clore(joueur, partie, moteur.finie, siens)
		elseif #siens > 0 then
			envoyer(joueur, siens)
		end
	end
	if moteur.finie then
		partie.moteur = nil
	end
end

local function horlogeNeuve(): ReglesTowerDefense.Horloge
	return { temps = 0, serveur = Workspace:GetServerTimeNow(), rythme = 1 }
end

-- Lance le moteur avec les membres présents et le fait avancer jusqu'à la fin de la partie.
local function jouer(partie: Partie)
	local entrees: { Moteur.EntreeJoueur } = {}
	local vus = {}
	for joueur, membre in partie.membres do
		local profil = Donnees.obtenir(joueur)
		if profil and membre.joue then
			table.insert(entrees, { id = joueur.UserId, equipe = membre.equipe, combat = profil.combat })
			table.insert(vus, { userId = joueur.UserId, nom = joueur.DisplayName })
		end
	end
	if #entrees == 0 then
		return
	end
	local moteur = Moteur.creer(partie.carte, partie.infini, entrees)
	partie.moteur, partie.horloge = moteur, horlogeNeuve()
	for joueur, membre in partie.membres do
		if membre.joue then
			envoyer(joueur, {
				{
					genre = "debut",
					emplacement = partie.emplacement,
					carte = partie.carte,
					infini = partie.infini,
					coop = partie.coop,
					equipe = membre.equipe,
					joueurs = vus,
					vieBase = TD.vieBase,
					energie = TD.energieDepart,
					premiereVague = TD.delaiPremiereVague,
					horloge = partie.horloge,
				},
			})
		end
	end
	task.spawn(function()
		while partie.moteur == moteur do
			task.wait(TD.pas / partie.horloge.rythme)
			if partie.moteur ~= moteur then
				return
			end
			-- Rattrape l'horloge que suivent les clients, même après un ralentissement du serveur.
			local cible = ReglesTowerDefense.tempsPartie(partie.horloge, Workspace:GetServerTimeNow())
			while not moteur.finie and moteur.temps + TD.pas <= cible + 1e-6 do
				Moteur.avancer(moteur)
			end
			diffuser(partie, moteur)
		end
	end)
end

-- Emmène ce groupe sur un terrain et y lance une partie. Attend (streaming) : chacun est revérifié avant d'être posé.
local function partirEnPartie(groupe: { Place }, carte: number, infini: boolean, coop: boolean)
	-- Tout le groupe est déjà sur le même terrain fini, de la même carte (« Rejouer ») : on y reste.
	local premiere = sessions[groupe[1].joueur].partie
	local garder = premiere ~= nil and premiere.carte == carte
	local nombre = 0
	if premiere then
		for _ in premiere.membres do
			nombre += 1
		end
	end
	for _, place in groupe do
		local session = sessions[place.joueur]
		garder = garder and session.partie == premiere and not session.retour
	end
	if premiere and garder and nombre == #groupe then
		premiere.infini, premiere.coop = infini, coop
		for _, place in groupe do
			local membre = premiere.membres[place.joueur]
			membre.equipe, membre.joue = place.equipe, true
		end
		jouer(premiere)
		return
	end

	local emplacement = emplacementLibre()
	if not emplacement then
		-- Deux places par joueur suffisent (celle qu'il quitte et celle où il va) : il n'en manque que si quelqu'un part et
		-- revient sans arrêt pendant des chargements. Libère alors les terrains que leurs joueurs quittent.
		-- shortcut: le sol peut disparaître sous l'un d'eux avant son arrivée, à revoir si cela se voit en jeu.
		for _, place in groupe do
			local ancienne = sessions[place.joueur].partie
			if ancienne then
				oterDuTerrain(place.joueur, ancienne)
			end
		end
		for _, occupee in table.clone(parties) do
			for joueur in table.clone(occupee.membres) do
				local session = sessions[joueur]
				if not session or session.partie ~= occupee or session.retour then
					oterDuTerrain(joueur, occupee)
				end
			end
		end
		emplacement = emplacementLibre()
	end
	local libre = assert(emplacement, "aucun terrain libre : plus de joueurs que d'emplacements")
	local partie: Partie = {
		emplacement = libre,
		modele = creerTerrain(libre, carte),
		carte = carte,
		infini = infini,
		coop = coop,
		membres = {},
		moteur = nil,
		horloge = horlogeNeuve(),
	}
	parties[libre] = partie

	local enRoute = #groupe
	for rang, place in groupe do
		local joueur, session = place.joueur, sessions[place.joueur]
		local ancienne, cible = session.partie, apparition(libre, carte, rang)
		partie.membres[joueur] = { equipe = place.equipe, apparition = cible, joue = true }
		session.partie, session.retour = partie, false
		session.trajet += 1
		local trajet = session.trajet
		Parcelles.fixerAilleurs(joueur, cible)
		pcall(partie.modele.AddPersistentPlayer, partie.modele, joueur)
		task.spawn(function()
			Parcelles.precharger(joueur, cible)
			-- Parti, ou revenu à l'usine entre-temps : il a déjà été ôté du terrain.
			if sessions[joueur] == session and session.trajet == trajet then
				Parcelles.poser(joueur, cible)
			end
			if ancienne then
				oterDuTerrain(joueur, ancienne)
			end
			enRoute -= 1
			if enRoute == 0 then
				jouer(partie)
			end
		end)
	end
end

-- Ramène le joueur sur sa parcelle, puis l'ôte de son terrain. Attend (streaming).
local function ramener(joueur: Player, session: Session, partie: Partie)
	session.retour = true
	session.trajet += 1
	local trajet = session.trajet
	Parcelles.fixerAilleurs(joueur, nil)
	Parcelles.precharger(joueur, nil)
	if sessions[joueur] == session and session.trajet == trajet then
		if not Combats.enCombat(joueur) then
			Parcelles.poser(joueur, nil)
		end
		session.retour = false
	end
	oterDuTerrain(joueur, partie)
end

-- Départ d'une salle : ses joueurs libres partent ensemble ; un joueur entré dans un combat tour par tour en sort.
local function partirDeSalle(salle: Salle)
	for rang = #salle.places, 1, -1 do
		local joueur = salle.places[rang].joueur
		if Combats.enCombat(joueur) then
			prevenir(joueur, "combat_en_cours")
			oterDeSalle(joueur, sessions[joueur])
		end
	end
	if #salle.places < TD.joueurs.min then
		salle.depart = nil
		salle.seul = #salle.places == 1
		return
	end
	supprimerSalle(salle)
	for _, place in salle.places do
		sessions[place.joueur].salle = nil
	end
	partirEnPartie(salle.places, salle.carte, salle.infini, true)
end

-- Tous prêts, à deux au moins : la salle part tout de suite.
local function verifierPrets(salle: Salle)
	if #salle.places < TD.joueurs.min then
		return
	end
	for _, place in salle.places do
		if not place.pret then
			return
		end
	end
	partirDeSalle(salle)
end

-- Le joueur quitte sa salle, s'il en a une ; ceux qui restent partent s'ils n'attendaient que lui.
local function quitterSalle(joueur: Player, session: Session)
	local salle = session.salle
	if salle then
		oterDeSalle(joueur, session)
		verifierPrets(salle)
		diffuserSalles()
	end
end

local function lancerDecompte(salle: Salle)
	local depart = Workspace:GetServerTimeNow() + TD.salle.delai
	salle.depart, salle.seul = depart, false
	task.delay(TD.salle.delai, function()
		if salle.depart == depart then
			partirDeSalle(salle)
			diffuserSalles()
		end
	end)
end

local function entrerEnSalle(joueur: Player, session: Session, carte: number, infini: boolean, equipe: { string })
	local salle: Salle? = nil
	for _, candidate in salles do
		if candidate.carte == carte and candidate.infini == infini then
			salle = candidate
		end
	end
	if salle and session.salle == salle then
		local place = placeDe(salle, joueur)
		if place then
			place.equipe, place.pret = equipe, false
		end
	else
		if salle and #salle.places >= TD.joueurs.max then
			prevenir(joueur, "salle_pleine")
			return
		end
		quitterSalle(joueur, session)
		local entree: Salle = salle or { carte = carte, infini = infini, places = {}, depart = nil, seul = false }
		table.insert(entree.places, { joueur = joueur, equipe = equipe, pret = false })
		session.salle = entree
		if not salle then
			table.insert(salles, entree)
		end
		if not entree.depart then
			lancerDecompte(entree)
		end
	end
	diffuserSalles()
end

-- Demandes des clients ---------------------------------------------------------------------------------------------------

-- Contrôles communs à LancerTD et RejoindreSalleTD ; rend la session si le joueur peut entrer.
local function entrer(joueur: Player, nom: string, carte: unknown, infini: unknown, equipe: unknown): Session?
	local session, profil = sessionDe(joueur), Donnees.obtenir(joueur)
	if not session or not profil or not retenir(session, nom, TD.delaiDemande) then
		return nil
	end
	local refus: string? = ProgressionTowerDefense.refusEntree(carte, infini, equipe, profil)
	if refus ~= "invalide" then
		if joueEnCours(joueur, session) then
			refus = "partie_en_cours"
		elseif Combats.enCombat(joueur) then
			refus = "combat_en_cours"
		end
	end
	if refus then
		prevenir(joueur, refus)
		return nil
	end
	return session
end

local function lancer(joueur: Player, carte: unknown, infini: unknown, equipe: unknown)
	local session = entrer(joueur, "LancerTD", carte, infini, equipe)
	if not session then
		return
	end
	quitterSalle(joueur, session)
	local place = { joueur = joueur, equipe = table.clone(equipe :: { string }), pret = true }
	partirEnPartie({ place }, carte :: number, infini :: boolean, false)
end

local function rejoindre(joueur: Player, carte: unknown, infini: unknown, equipe: unknown)
	local session = entrer(joueur, "RejoindreSalleTD", carte, infini, equipe)
	if session then
		entrerEnSalle(joueur, session, carte :: number, infini :: boolean, table.clone(equipe :: { string }))
	end
end

local function annoncerPret(joueur: Player, pret: unknown)
	local session = sessionDe(joueur)
	local salle = if session then session.salle else nil
	if not session or not salle or typeof(pret) ~= "boolean" or not retenir(session, "PretTD", TD.delaiDemande) then
		return
	end
	local place = placeDe(salle, joueur)
	if place then
		place.pret = pret
	end
	verifierPrets(salle)
	diffuserSalles()
end

-- Le moteur où ce joueur joue en ce moment, si sa demande `nom` n'est pas trop rapprochée.
local function moteurDe(joueur: Player, nom: string, delai: number): (Moteur.Partie?, Partie?)
	local session = sessionDe(joueur)
	local partie = if session then session.partie else nil
	if not session or not partie or not partie.moteur or not joueEnCours(joueur, session) then
		return nil, nil
	elseif not retenir(session, nom, delai) then
		return nil, nil
	end
	return partie.moteur, partie
end

-- Le moteur valide tout et n'accepte que les robots du joueur ; un refus ne change rien et reste sans réponse. Les
-- événements partent au pas suivant.
local function poser(joueur: Player, robot: unknown, colonne: unknown, rangee: unknown)
	local moteur = moteurDe(joueur, "PoserTD", TD.delaiAction)
	if moteur then
		Moteur.poser(moteur, joueur.UserId, robot, colonne, rangee)
	end
end

local function renforcer(joueur: Player, id: unknown)
	local moteur = moteurDe(joueur, "RenforcerTD", TD.delaiAction)
	if moteur then
		Moteur.renforcer(moteur, joueur.UserId, id)
	end
end

local function vendre(joueur: Player, id: unknown)
	local moteur = moteurDe(joueur, "VendreTD", TD.delaiAction)
	if moteur then
		Moteur.vendre(moteur, joueur.UserId, id)
	end
end

local function appelerVague(joueur: Player)
	local moteur = moteurDe(joueur, "VagueSuivanteTD", TD.delaiDemande)
	if moteur then
		Moteur.appeler(moteur, joueur.UserId)
	end
end

local function changerVitesse(joueur: Player, rapide: unknown)
	if typeof(rapide) ~= "boolean" then
		return
	end
	local moteur, partie = moteurDe(joueur, "VitesseTD", TD.delaiDemande)
	if not moteur or not partie or partie.coop then
		return
	end
	local maintenant = Workspace:GetServerTimeNow()
	partie.horloge = {
		temps = ReglesTowerDefense.tempsPartie(partie.horloge, maintenant),
		serveur = maintenant,
		rythme = if rapide then TD.rythmeRapide else 1,
	}
	envoyer(joueur, { { genre = "horloge", horloge = partie.horloge } })
end

local function rejouer(joueur: Player)
	local session = sessionDe(joueur)
	local partie = if session then session.partie else nil
	local membre = if partie then partie.membres[joueur] else nil
	if not session or not partie or not membre or membre.joue or session.retour or session.salle then
		return
	elseif not retenir(session, "RejouerTD", TD.delaiDemande) then
		return
	end
	if partie.coop then
		entrerEnSalle(joueur, session, partie.carte, partie.infini, membre.equipe)
	else
		partirEnPartie({ { joueur = joueur, equipe = membre.equipe, pret = true } }, partie.carte, partie.infini, false)
	end
end

local function quitter(joueur: Player)
	local session = sessionDe(joueur)
	if not session then
		return
	end
	quitterSalle(joueur, session)
	-- Pas de délai ici : une demande refusée laisserait le joueur dans une partie qu'il croit avoir quittée. Une rafale ne
	-- crédite et ne ramène qu'une fois (membre.joue, session.retour).
	local partie = session.partie
	if partie and not session.retour then
		clore(joueur, partie, "depart", {})
		ramener(joueur, session, partie)
	end
end

-- Arrivée, départ --------------------------------------------------------------------------------------------------------

--- Joueur chargé : les salles d'attente et le classement du moment ; ses records pas encore classés y sont écrits.
function TowerDefense.arriver(joueur: Player)
	Remotes.obtenir("SallesTD"):FireClient(joueur, sallesVues())
	ClassementTD.arriver(joueur)
	classer(joueur)
end

--- Départ du joueur ou fin de sa session (serveur qui ferme), AVANT la libération de son profil : sa partie est créditée
--- comme s'il l'avait quittée. Sans attente ; sans effet s'il n'a rien en cours.
function TowerDefense.partir(joueur: Player)
	local session = sessions[joueur]
	if not session then
		return
	end
	local partie = session.partie
	if partie then
		clore(joueur, partie, "depart", {})
	end
	sessions[joueur] = nil
	Parcelles.fixerAilleurs(joueur, nil)
	if partie then
		oterDuTerrain(joueur, partie)
	end
	quitterSalle(joueur, session)
end

function TowerDefense.demarrer()
	local dossier = Instance.new("Folder")
	dossier.Name = NOMS.terrainsTD
	dossier.Parent = Workspace:WaitForChild(NOMS.monde)
	dossierTerrains = dossier
	Donnees.surFin(TowerDefense.partir)
	ClassementTD.demarrer()
	Remotes.obtenir("LancerTD").OnServerEvent:Connect(lancer)
	Remotes.obtenir("RejoindreSalleTD").OnServerEvent:Connect(rejoindre)
	Remotes.obtenir("PretTD").OnServerEvent:Connect(annoncerPret)
	Remotes.obtenir("PoserTD").OnServerEvent:Connect(poser)
	Remotes.obtenir("RenforcerTD").OnServerEvent:Connect(renforcer)
	Remotes.obtenir("VendreTD").OnServerEvent:Connect(vendre)
	Remotes.obtenir("VagueSuivanteTD").OnServerEvent:Connect(appelerVague)
	Remotes.obtenir("VitesseTD").OnServerEvent:Connect(changerVitesse)
	Remotes.obtenir("RejouerTD").OnServerEvent:Connect(rejouer)
	Remotes.obtenir("QuitterTD").OnServerEvent:Connect(quitter)
end

return TowerDefense
