--!strict
-- Combats tour par tour (spec 2026-12-18-v3-combat-tour-par-tour) : le serveur fait avancer le combat de chaque joueur
-- (MoteurCombat), joue l'IA des ennemis, attend le choix du joueur à son tour, crédite la victoire (ProgressionCombat) et
-- envoie chaque événement au client (remote EvenementCombat). Contrat : Remotes.luau.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Disposition = require(ReplicatedStorage.Partage.Disposition)
local MoteurCombat = require(ReplicatedStorage.Partage.MoteurCombat)
local ProgressionCombat = require(ReplicatedStorage.Partage.ProgressionCombat)
local Reglages = require(ReplicatedStorage.Partage.Reglages)
local Remotes = require(ReplicatedStorage.Partage.Remotes)
local Donnees = require(script.Parent.Donnees)
local Parcelles = require(script.Parent.Parcelles)
local Usine = require(script.Parent.Usine)
local Validation = require(script.Parent.Validation)

local COMBAT = Reglages.COMBAT

type Combat = {
	etat: MoteurCombat.Etat,
	etape: number,
	equipe: { string },
	choix: boolean, -- le serveur attend ChoisirCapacite
}

type Session = {
	derniers: { [string]: number }, -- os.clock() de la dernière demande retenue, par remote
	vitesse: number, -- 1 ou 2
	combat: Combat?,
}

-- Refus d'une demande bien formée : le joueur est prévenu. Les autres (malformées) sont ignorées sans réponse.
local MESSAGES: { [string]: string } = {
	combat_en_cours = "Un combat est déjà en cours.",
	partie_en_cours = "Termine d'abord ta partie de tower defense.",
	robot_verrouille = "Ce robot n'est pas encore débloqué : achète d'abord son usine.",
	etape_verrouillee = "Gagne d'abord l'étape précédente.",
	chapitre_ferme = "Débloque d'abord un robot de cet étage.",
	trop_pauvre = "Pas assez de pièces de combat.",
	rang_max = "Cette capacité est déjà au maximum.",
}

-- Le retour à l'usine ne téléporte qu'un personnage encore à moins de cette distance (studs) de sa tribune.
local PRES_TRIBUNE = 60

local sessions: { [Player]: Session } = {}

local Combats = {}

-- La session d'un joueur chargé et pourvu d'une parcelle, créée au besoin ; nil sinon (pas encore chargé, ou parti).
local function sessionDe(joueur: Player): Session?
	if not Donnees.obtenir(joueur) or not Parcelles.numero(joueur) then
		return nil
	end
	local session = sessions[joueur]
	if not session then
		session = { derniers = {}, vitesse = 1, combat = nil }
		sessions[joueur] = session
	end
	return session
end

-- La demande `nom` respecte-t-elle le délai depuis la précédente du même genre ? La retient si oui.
local function retenir(session: Session, nom: string): boolean
	local maintenant = os.clock()
	if not Validation.delaiRespecte(session.derniers[nom], maintenant, COMBAT.delaiDemande) then
		return false
	end
	session.derniers[nom] = maintenant
	return true
end

local function prevenir(joueur: Player, refus: string?)
	local texte = if refus then MESSAGES[refus] else nil
	if texte then
		Remotes.obtenir("Message"):FireClient(joueur, texte, "erreur")
	end
end

local function envoyer(joueur: Player, evenement: MoteurCombat.Evenement)
	Remotes.obtenir("EvenementCombat"):FireClient(joueur, evenement)
end

--- Place du personnage sur la tribune de l'arène de cette parcelle.
function Combats.tribune(numero: number): CFrame
	local origine, tribune = Disposition.ARENES[numero], Disposition.ARENE.tribune
	local p = tribune.position
	return CFrame.new(origine.x + p.x, origine.y + p.y, origine.z + p.z) * CFrame.Angles(0, math.rad(tribune.lacet), 0)
end

local function presDe(joueur: Player, lieu: CFrame): boolean
	local personnage = joueur.Character
	local racine = if personnage then personnage:FindFirstChild("HumanoidRootPart") else nil
	return racine ~= nil and racine:IsA("BasePart") and (racine.Position - lieu.Position).Magnitude < PRES_TRIBUNE
end

-- Ce combat est-il toujours celui du joueur (pas fini, pas abandonné, joueur pas parti) ?
local function actif(joueur: Player, session: Session, c: Combat): boolean
	return sessions[joueur] == session and session.combat == c
end

-- Fin du combat : crédite une victoire, envoie « fin » puis l'état (qui contient les gains). Aucune attente.
local function finir(joueur: Player, session: Session, c: Combat, abandon: boolean)
	session.combat = nil
	local profil = Donnees.obtenir(joueur)
	if not profil then
		return
	end
	local victoire = not abandon and MoteurCombat.issue(c.etat) == "victoire"
	local gains = if victoire
		then ProgressionCombat.recompenser(profil, c.equipe, c.etape)
		else ProgressionCombat.aucunGain()
	envoyer(joueur, {
		genre = "fin",
		etape = c.etape,
		victoire = victoire,
		abandon = abandon,
		gains = gains,
		etapeSuivante = if abandon
			then nil
			else ProgressionCombat.etapeSuivante(c.etape, victoire, profil.combat, profil.achats),
	})
	Usine.envoyerEtat(joueur)
end

local avancer: (Player, Session, Combat) -> ()

-- Après une action : le tour suivant, une fois l'animation jouée.
local function apres(joueur: Player, session: Session, c: Combat, duree: number)
	task.delay(duree, function()
		if actif(joueur, session, c) then
			avancer(joueur, session, c)
		end
	end)
end

local function jouer(joueur: Player, session: Session, c: Combat, capacite: MoteurCombat.Choix, cible: string?)
	local acteur = assert(c.etat.acteur, "pas d'acteur")
	local fiche = if capacite == "base" then acteur.fiche.base else acteur.fiche.speciale
	local garde = if fiche.cible == "ennemi" or fiche.cible == "allie" then cible else nil
	local resultats = MoteurCombat.jouer(c.etat, capacite, garde)
	local duree = COMBAT.dureeAction / session.vitesse
	envoyer(joueur, {
		genre = "action",
		acteur = acteur.id,
		capacite = capacite,
		nom = fiche.nom,
		animation = fiche.animation,
		cible = garde,
		resultats = resultats,
		recharge = acteur.recharge,
		duree = duree,
	})
	apres(joueur, session, c, duree)
end

function avancer(joueur: Player, session: Session, c: Combat)
	local acteur, resultats, passe = MoteurCombat.debuterTour(c.etat)
	if not acteur then
		finir(joueur, session, c, false)
		return
	end
	local choix = not passe and acteur.camp == "joueur"
	local duree = if choix then 0 elseif passe or #resultats > 0 then COMBAT.dureeTour / session.vitesse else 0
	envoyer(joueur, {
		genre = "tour",
		acteur = acteur.id,
		manche = c.etat.manche,
		choix = choix,
		recharge = acteur.recharge,
		resultats = resultats,
		duree = duree,
	})
	if choix then
		c.choix = true
	elseif passe then
		apres(joueur, session, c, duree)
	else
		task.delay(duree, function()
			if actif(joueur, session, c) then
				local capacite, cible = MoteurCombat.choixIA(c.etat)
				jouer(joueur, session, c, capacite :: MoteurCombat.Choix, cible)
			end
		end)
	end
end

local function lancer(joueur: Player, equipe: unknown, etape: unknown)
	local session, profil, numero = sessionDe(joueur), Donnees.obtenir(joueur), Parcelles.numero(joueur)
	if not session or not profil or not numero or not retenir(session, "LancerEtape") then
		return
	end
	if session.combat then
		prevenir(joueur, "combat_en_cours")
		return
	elseif Parcelles.estAilleurs(joueur) then
		prevenir(joueur, "partie_en_cours")
		return
	end
	local refus = ProgressionCombat.refusLancement(equipe, etape, profil.achats, profil.combat)
	if refus then
		prevenir(joueur, refus)
		return
	end
	-- Sur la tribune s'il n'y est pas déjà (« Combat suivant » : il y est). L'arène arrive chez le client avant
	-- (streaming) : attente, puis tout est revérifié (un autre combat a pu partir, le joueur a pu partir).
	local tribune = Combats.tribune(numero)
	if not presDe(joueur, tribune) then
		Parcelles.precharger(joueur, tribune)
		profil = Donnees.obtenir(joueur)
		if
			not profil
			or sessions[joueur] ~= session
			or Parcelles.numero(joueur) ~= numero
			or session.combat
			or Parcelles.estAilleurs(joueur)
		then
			return
		end
		Parcelles.poser(joueur, tribune)
	end
	local liste, n = equipe :: { string }, etape :: number
	local joueurs, ennemis = ProgressionCombat.entrees(liste, n, profil.combat)
	local c: Combat =
		{ etat = MoteurCombat.creer(joueurs, ennemis), etape = n, equipe = table.clone(liste), choix = false }
	session.combat = c
	envoyer(joueur, {
		genre = "debut",
		etape = n,
		chapitre = ProgressionCombat.chapitre(n),
		vitesse = session.vitesse,
		combattants = MoteurCombat.vu(c.etat),
	})
	apres(joueur, session, c, COMBAT.dureeDebut / session.vitesse)
end

local function choisir(joueur: Player, capacite: unknown, cible: unknown)
	local session = sessions[joueur]
	local c = if session then session.combat else nil
	if not session or not c or not c.choix or not retenir(session, "ChoisirCapacite") then
		return
	end
	if MoteurCombat.refusChoix(c.etat, "joueur", capacite, cible) then
		return
	end
	c.choix = false
	jouer(joueur, session, c, capacite :: MoteurCombat.Choix, if typeof(cible) == "string" then cible else nil)
end

local function changerVitesse(joueur: Player, rapide: unknown)
	local session = sessionDe(joueur)
	if not session or typeof(rapide) ~= "boolean" or not retenir(session, "VitesseCombat") then
		return
	end
	session.vitesse = if rapide then 2 else 1
	if session.combat then
		envoyer(joueur, { genre = "vitesse", vitesse = session.vitesse })
	end
end

local function quitter(joueur: Player)
	local session, numero = sessionDe(joueur), Parcelles.numero(joueur)
	-- Pas de délai ici : le client est déjà revenu à l'usine, une demande refusée laisserait le combat tourner sans lui.
	if not session or not numero then
		return
	end
	local c = session.combat
	if c then
		finir(joueur, session, c, true)
	end
	if presDe(joueur, Combats.tribune(numero)) then
		Parcelles.precharger(joueur, nil)
		if sessions[joueur] == session and not session.combat and not Parcelles.estAilleurs(joueur) then
			Parcelles.poser(joueur, nil)
		end
	end
end

local function ameliorer(joueur: Player, robot: unknown, capacite: unknown)
	local session, profil = sessionDe(joueur), Donnees.obtenir(joueur)
	if not session or not profil or not retenir(session, "AmeliorerCapacite") then
		return
	end
	local refus = ProgressionCombat.ameliorer(profil, robot, capacite)
	if refus then
		prevenir(joueur, refus)
		return
	end
	Usine.envoyerEtat(joueur)
end

--- Un combat tour par tour est-il en cours pour ce joueur ?
function Combats.enCombat(joueur: Player): boolean
	local session = sessions[joueur]
	return session ~= nil and session.combat ~= nil
end

--- Départ : le combat en cours est oublié (rien n'est crédité avant sa fin).
function Combats.fermer(joueur: Player)
	sessions[joueur] = nil
end

function Combats.demarrer()
	Remotes.obtenir("LancerEtape").OnServerEvent:Connect(lancer)
	Remotes.obtenir("ChoisirCapacite").OnServerEvent:Connect(choisir)
	Remotes.obtenir("VitesseCombat").OnServerEvent:Connect(changerVitesse)
	Remotes.obtenir("QuitterCombat").OnServerEvent:Connect(quitter)
	Remotes.obtenir("AmeliorerCapacite").OnServerEvent:Connect(ameliorer)
end

return Combats
