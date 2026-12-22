--!strict
-- Tower defense (spec 2026-12-22-tower-defense) : types échangés entre le serveur et le client, et règles pures communes
-- aux deux. Le serveur décide avec ; le client s'en sert pour le fantôme de pose, les coûts affichés et la position des
-- ennemis, et trouve donc la même chose que lui.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Disposition = require(ReplicatedStorage.Partage.Disposition)
local Reglages = require(ReplicatedStorage.Partage.Reglages)

local TD, PLAN = Reglages.TOWER_DEFENSE, Disposition.TOWER_DEFENSE
local CASES = PLAN.cases

-- Progression du joueur, et ce qu'EtatJoueur en montre -----------------------------------------------------------------

export type ProgressionTD = {
	cartesFinies: number, -- 0 à 3 : les cartes se finissent dans l'ordre
	records: { [string]: number }, -- id de carte -> meilleure vague réussie en mode infini (absent : aucune)
	aClasser: { [string]: boolean }?, -- ids de carte dont le record n'est pas encore écrit au classement
}
export type CarteVue = {
	ouverte: boolean, -- jouable
	infini: boolean, -- son mode infini est ouvert
	record: number, -- meilleure vague du mode infini, 0 = aucune
}

-- Salles d'attente (SallesTD) ------------------------------------------------------------------------------------------

-- Une salle par carte et par mode, créée par le premier qui entre, supprimée vide ou au départ.
export type SalleTD = {
	carte: number,
	infini: boolean,
	joueurs: { { userId: number, nom: string, pret: boolean } }, -- 1 à 4, dans l'ordre d'arrivée
	-- GetServerTimeNow() de la fin du décompte (salle.delai après la création) ; nil quand `seul`.
	depart: number?,
	-- Le décompte a fini avec un seul joueur : lui proposer d'attendre encore (ne rien envoyer) ou de passer en solo
	-- (LancerTD). Repasse à false, avec un nouveau décompte, dès qu'un autre joueur entre.
	seul: boolean,
}

-- Classement (ClassementTD) --------------------------------------------------------------------------------------------

export type LigneClassement = { userId: number, nom: string, vague: number }
-- Une liste par carte, mêmes numéros qu'EtatJoueur.towerDefense, du premier au dernier ; toutes les cartes sont là, une
-- liste vide si personne n'y a encore de record.
export type ClassementTD = { { LigneClassement } }

-- La partie (EvenementTD) ----------------------------------------------------------------------------------------------

-- TEMPS DE PARTIE : secondes jouées depuis « debut », deux fois plus rapides en x2 (tempsPartie). Tous les `temps` et
-- `jusqua` des événements sont en temps de partie : changer de vitesse n'envoie donc qu'une horloge.
export type Horloge = {
	temps: number, -- temps de partie à l'instant `serveur`
	serveur: number, -- workspace:GetServerTimeNow()
	rythme: number, -- 1 ou Reglages.TOWER_DEFENSE.rythmeRapide
}

-- Depuis `temps`, l'ennemi est parti de `distance` (studs sur le chemin) et avance à `vitesse` studs/s (0 : bloqué).
-- Valable jusqu'au mouvement suivant : le client en déduit sa position à chaque image (distanceEnnemi, pointChemin).
export type Mouvement = { temps: number, distance: number, vitesse: number }

-- Effet visible : ralenti et bloque (tank), affaibli (soutien, ennemi), renforce (soutien, robot voisin), jusqu'à
-- `jusqua`. Pas d'événement de fin.
export type EffetTD = "ralenti" | "bloque" | "affaibli" | "renforce"

-- Ce qu'une action fait à une cible. genre « ennemi » ou « robot » : id est le sien ; « base » : id = 0. vie : sa vie
-- APRÈS l'action. effet et jusqua : posés ensemble, ou absents.
export type CibleTD = {
	genre: "ennemi" | "robot" | "base",
	id: number,
	vie: number,
	effet: EffetTD?,
	jusqua: number?,
}

export type GainsTD = {
	xp: number, -- reçue par chaque robot de l'équipe
	pieces: number,
	niveaux: { [string]: { avant: number, apres: number } }, -- robots qui ont changé de niveau
}

-- Identifiants (id) : entiers uniques dans la partie, un compteur pour les robots posés, un pour les ennemis.
export type EvenementTD =
	-- Première chose reçue ; aussi après « Rejouer ». Le personnage est déjà sur le terrain, préchargé. Rien n'est posé.
	{
		genre: "debut",
		emplacement: number, -- terrain Workspace.Monde.TerrainsTD.TerrainTD<n>, à Disposition.TOWER_DEFENSE.emplacements[n]
		carte: number,
		infini: boolean,
		coop: boolean, -- false : la vitesse x2 est permise
		equipe: { string }, -- les robots du destinataire, 1 à 5
		joueurs: { { userId: number, nom: string } },
		vieBase: number, -- pleine
		energie: number, -- du destinataire
		premiereVague: number, -- temps de partie où elle part
		horloge: Horloge,
	}
	| { genre: "horloge", horloge: Horloge } -- vitesse changée
	-- La vague `numero` commence (les ennemis suivent, un « ennemi » chacun).
	| { genre: "vague", numero: number, boss: boolean }
	-- Tous les ennemis de la vague en cours sont sortis : la suivante (numero) partira à `depart`, ou plus tôt si
	-- VagueSuivanteTD est demandé. Le bouton « vague suivante » est utile d'ici là, et avant la première vague.
	| { genre: "pause", numero: number, depart: number }
	| { genre: "appels", appels: number, requis: number } -- demandes de vague suivante reçues ; à `requis`, elle part
	| {
		genre: "ennemi",
		id: number,
		robot: string, -- ReplicatedStorage.RobotsCorrompus[robot]
		boss: boolean, -- modèle x Disposition.TOWER_DEFENSE.echelleBoss
		vie: number, -- pleine
		mouvement: Mouvement,
	}
	| { genre: "mouvement", id: number, mouvement: Mouvement } -- un ennemi change de vitesse
	-- Un ennemi disparaît : détruit, ou arrivé à la base (sa vie : « base »).
	| { genre: "ennemiRetire", id: number, detruit: boolean }
	| { genre: "base", vie: number }
	-- Un robot est posé, par n'importe quel joueur de la partie.
	| {
		genre: "robot",
		id: number,
		robot: string, -- ReplicatedStorage.Robots[robot]
		proprietaire: number, -- UserId : lui seul peut le renforcer ou le vendre
		colonne: number,
		rangee: number,
		vie: number, -- pleine ; seuls les tanks en perdent
	}
	-- Renforcé : palier 1 à 3 (0 à la pose), et sa vie d'après : vieMax remplace celle de la pose, vie est la vie restante.
	| { genre: "palier", id: number, palier: number, vie: number, vieMax: number }
	| { genre: "robotRetire", id: number } -- vendu
	-- Vie d'un robot hors d'une action (coups reçus par un tank, retour de panne). panne : à terre, il n'agit plus.
	| { genre: "vieRobot", id: number, vie: number, panne: boolean }
	-- Le robot posé `robot` joue sa capacité (animation : Reglages.COMBAT.robots[type][capacite].animation, par
	-- AnimationsRobots). Résultats déjà calculés : les montrer à l'impact. Un ennemi détruit a vie = 0, puis ennemiRetire.
	-- cibles : 4 au plus, à animer. Un effet n'y est que s'il est nouveau ou presque fini ; ceux qui n'ont pas eu de place
	-- viennent avec une action suivante. vies : les autres ennemis blessés par une spéciale, sans animation, à plat
	-- { id, vie, id, vie, ... } : mettre leur vie à jour à l'impact.
	| { genre: "action", robot: number, capacite: "base" | "speciale", cibles: { CibleTD }, vies: { number }? }
	| { genre: "energie", energie: number } -- celle du destinataire, à chaque changement
	| { genre: "depart", userId: number } -- coop : un joueur est parti, ses robots restent et continuent
	-- La partie est finie pour le destinataire, gains déjà crédités (l'EtatJoueur qui suit les contient). Il reste sur le
	-- terrain jusqu'à RejouerTD ou QuitterTD, sauf raison « depart » (il a quitté : il est ramené à l'usine).
	| {
		genre: "fin",
		raison: "victoire" | "defaite" | "depart",
		vagues: number, -- réussies
		gains: GainsTD,
		carteOuverte: number?, -- carte que cette victoire vient d'ouvrir
		record: boolean, -- mode infini : meilleure vague battue
	}

local ReglesTowerDefense = {}

local function plan(carte: number): Disposition.PlanTD
	return PLAN.cartes[TD.cartes[carte].id]
end

-- Cases ----------------------------------------------------------------------------------------------------------------

--- Centre d'une case, au sol, dans le repère du terrain.
function ReglesTowerDefense.centreCase(colonne: number, rangee: number): Disposition.Point
	return {
		x = (colonne - 0.5) * CASES.taille - PLAN.zone.x / 2,
		y = 0,
		z = (rangee - 0.5) * CASES.taille - PLAN.zone.z / 2,
	}
end

--- Colonne et rangée de la case la plus proche de ce point du sol (repère du terrain), même s'il est hors de la zone.
function ReglesTowerDefense.caseProche(x: number, z: number): (number, number)
	return math.clamp((x + PLAN.zone.x / 2) // CASES.taille + 1, 1, CASES.colonnes),
		math.clamp((z + PLAN.zone.z / 2) // CASES.taille + 1, 1, CASES.rangees)
end

--- Clé d'une case, unique, pour la table des cases occupées.
function ReglesTowerDefense.cleCase(colonne: number, rangee: number): number
	return (rangee - 1) * CASES.colonnes + colonne
end

local function rang(valeur: unknown, max: number): boolean
	return typeof(valeur) == "number" and valeur % 1 == 0 and valeur >= 1 and valeur <= max -- NaN et infini échouent
end

--- Cette case existe-t-elle, hors du chemin et de la base ? (Occupée ou non : refusPose.) Accepte n'importe quoi.
function ReglesTowerDefense.casePosable(carte: number, colonne: unknown, rangee: unknown): boolean
	if not (rang(colonne, CASES.colonnes) and rang(rangee, CASES.rangees)) then
		return false
	end
	local p, demi = ReglesTowerDefense.centreCase(colonne :: number, rangee :: number), CASES.taille / 2
	local function touche(x1: number, x2: number, z1: number, z2: number): boolean
		return p.x - demi < x2 and p.x + demi > x1 and p.z - demi < z2 and p.z + demi > z1
	end
	local terrain = plan(carte)
	local base, taille = terrain.base.position, terrain.base.taille
	if touche(base.x - taille.x / 2, base.x + taille.x / 2, base.z - taille.z / 2, base.z + taille.z / 2) then
		return false
	end
	local bord = PLAN.largeurChemin / 2
	for i = 1, #terrain.chemin - 1 do
		local a, b = terrain.chemin[i], terrain.chemin[i + 1]
		if
			touche(
				math.min(a.x, b.x) - bord,
				math.max(a.x, b.x) + bord,
				math.min(a.z, b.z) - bord,
				math.max(a.z, b.z) + bord
			)
		then
			return false
		end
	end
	return true
end

-- Pose, renfort, revente -----------------------------------------------------------------------------------------------

local function role(robot: string): Reglages.RoleTD
	return TD.roles[Reglages.COMBAT.robots[robot].role]
end

--- Énergie pour poser ce robot.
function ReglesTowerDefense.coutPose(robot: string): number
	return role(robot).cout
end

--- Énergie pour passer ce robot du palier `palier` (0 à la pose) au suivant ; nil au dernier palier.
function ReglesTowerDefense.coutRenfort(robot: string, palier: number): number?
	local suivant = TD.paliers[palier + 1]
	return if suivant then math.floor(role(robot).cout * suivant.cout) else nil
end

--- Énergie rendue par la vente d'un robot pour lequel on a dépensé `depense` (pose et renforts).
function ReglesTowerDefense.revente(depense: number): number
	return math.floor(depense * TD.revente + 1e-6) -- 1e-6 : 0,7 x 10 ne doit pas donner 6
end

--- Portée (studs, à plat, depuis le centre de sa case) d'un robot à ce palier.
function ReglesTowerDefense.portee(robot: string, palier: number): number
	return role(robot).portee * (if palier > 0 then TD.paliers[palier].portee else 1)
end

export type RefusPose = "robot_invalide" | "case_invalide" | "case_occupee" | "energie"

--- Raison du refus d'une pose, ou nil (fantôme vert). partie : la carte, l'équipe et l'énergie DU JOUEUR qui pose, les
--- cases occupées par tous (cleCase -> true). robot, colonne et rangee peuvent être n'importe quoi.
function ReglesTowerDefense.refusPose(
	partie: {
		carte: number,
		equipe: { string },
		energie: number,
		occupees: { [number]: boolean },
	},
	robot: unknown,
	colonne: unknown,
	rangee: unknown
): RefusPose?
	if typeof(robot) ~= "string" or not table.find(partie.equipe, robot) then
		return "robot_invalide"
	elseif not ReglesTowerDefense.casePosable(partie.carte, colonne, rangee) then
		return "case_invalide"
	elseif partie.occupees[ReglesTowerDefense.cleCase(colonne :: number, rangee :: number)] then
		return "case_occupee"
	elseif not (partie.energie >= ReglesTowerDefense.coutPose(robot)) then -- forme négative : NaN est refusé aussi
		return "energie"
	end
	return nil
end

-- Ennemis sur le chemin ------------------------------------------------------------------------------------------------

--- Longueur du chemin de cette carte, de l'entrée à la base.
function ReglesTowerDefense.longueurChemin(carte: number): number
	return Disposition.longueurLigne(plan(carte).chemin)
end

--- Point du chemin (au sol, repère du terrain) à cette distance de l'entrée, bornée aux bouts, et lacet en degrés d'un
--- ennemi qui y marche (son avant, -Z, dans le sens de la marche).
function ReglesTowerDefense.pointChemin(carte: number, distance: number): (Disposition.Point, number)
	local chemin = plan(carte).chemin
	local p, i = Disposition.pointLigne(chemin, distance)
	local a, b = chemin[i], chemin[i + 1]
	return p, math.deg(math.atan2(a.x - b.x, a.z - b.z))
end

--- Temps de partie à cet instant (workspace:GetServerTimeNow()).
function ReglesTowerDefense.tempsPartie(horloge: Horloge, maintenant: number): number
	return horloge.temps + (maintenant - horloge.serveur) * horloge.rythme
end

--- Distance d'un ennemi sur le chemin à ce temps de partie, d'après son dernier mouvement.
function ReglesTowerDefense.distanceEnnemi(carte: number, mouvement: Mouvement, temps: number): number
	local parcouru = mouvement.vitesse * math.max(0, temps - mouvement.temps)
	return math.min(mouvement.distance + parcouru, ReglesTowerDefense.longueurChemin(carte))
end

-- Cartes ouvertes ------------------------------------------------------------------------------------------------------

--- Les cartes comme l'écran d'entrée les montre (EtatJoueur.towerDefense), dans l'ordre de Reglages.TOWER_DEFENSE.cartes.
function ReglesTowerDefense.etatCartes(progression: ProgressionTD): { CarteVue }
	local cartes: { CarteVue } = {}
	for numero, carte in TD.cartes do
		table.insert(cartes, {
			ouverte = numero <= progression.cartesFinies + 1,
			infini = numero <= progression.cartesFinies,
			record = progression.records[carte.id] or 0,
		})
	end
	return cartes
end

return ReglesTowerDefense
