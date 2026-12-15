--!strict
-- Règles des combats en fonctions pures (spec 2026-12-15-combats) : statistiques, améliorations, validation des
-- demandes, simulation déterministe et récompenses. Le serveur décide avec ; le client ne s'en sert que pour afficher
-- (statistiques, coût d'une amélioration, niveaux jouables).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Disposition = require(ReplicatedStorage.Partage.Disposition)
local Reglages = require(ReplicatedStorage.Partage.Reglages)
local Regles = require(ReplicatedStorage.Partage.Regles)

local COMBAT = Reglages.COMBAT

export type Camp = "joueur" | "ennemi"

-- Un robot au début du combat. id : « J1 » à « J3 » (équipe du joueur, dans l'ordre choisi), « E1 »… (ennemis, dans
-- l'ordre du niveau) ; emplacement : rang dans Disposition.ARENE.joueurs ou .ennemis.
export type Combattant = {
	id: string,
	camp: Camp,
	type: string, -- identifiant du générateur du robot (modèle ReplicatedStorage.Robots[type])
	boss: boolean,
	emplacement: number,
	vie: number, -- vie de départ (et maximale)
	attaque: number,
	cadence: number,
}

-- Un coup, dans l'ordre du temps. t : secondes depuis le début du combat ; vie : vie de la cible après le coup (0 :
-- détruite).
export type Coup = { t: number, de: string, vers: string, degats: number, vie: number }

export type Gains = { argent: number, trophees: number, pieces: number }

-- Le combat entier, calculé d'un coup au lancement.
export type Deroule = {
	niveau: number,
	victoire: boolean,
	duree: number, -- s : instant du dernier coup, ou Reglages.COMBAT.dureeMax (temps écoulé : défaite)
	combattants: { Combattant },
	coups: { Coup },
	gains: Gains, -- déjà crédités ; tout à 0 pour une défaite
	premiere: boolean, -- première victoire de ce niveau
}

export type RefusLancement = "equipe_invalide" | "robot_verrouille" | "niveau_invalide" | "niveau_verrouille"
export type RefusAmelioration = "type_invalide" | "robot_verrouille" | "trop_pauvre"

local ReglesCombat = {}

--- Statistiques d'un type de robot à ce niveau d'amélioration : +bonus de vie et d'attaque de base par niveau, cadence
--- inchangée. nil pour un type sans statistiques.
function ReglesCombat.statistiques(type: string, amelioration: number): Reglages.Statistiques?
	local base = COMBAT.robots[type]
	if not base then
		return nil
	end
	local facteur = 1 + COMBAT.amelioration.bonus * amelioration
	return { vie = base.vie * facteur, attaque = base.attaque * facteur, cadence = base.cadence }
end

--- Pièces de combat pour passer du niveau `actuel` au suivant.
function ReglesCombat.coutAmelioration(actuel: number): number
	local regle = COMBAT.amelioration
	return math.floor(regle.coutBase * regle.croissance ^ actuel)
end

--- Un type de robot combat dès que sa machine a été achetée une fois.
function ReglesCombat.debloque(type: unknown, achats: Regles.Achats): boolean
	return typeof(type) == "string" and COMBAT.robots[type] ~= nil and achats[type] == true
end

--- Niveau le plus haut que le joueur peut lancer (le prochain à gagner, borné au dernier niveau).
function ReglesCombat.niveauJouable(combat: Regles.Combat): number
	return math.min(combat.niveauMax + 1, #COMBAT.niveaux)
end

--- Raison du refus d'une demande de combat, ou nil. equipe : exactement COMBAT.equipe types différents, débloqués ;
--- niveau : entier de 1 au niveau jouable.
function ReglesCombat.refusLancement(
	equipe: unknown,
	niveau: unknown,
	achats: Regles.Achats,
	combat: Regles.Combat
): RefusLancement?
	if typeof(equipe) ~= "table" then
		return "equipe_invalide"
	end
	local liste = equipe :: { [unknown]: unknown }
	local nombre = 0
	for _ in liste do
		nombre += 1
		if nombre > COMBAT.equipe then
			return "equipe_invalide" -- s'arrête tôt sur une table énorme
		end
	end
	if nombre ~= COMBAT.equipe then
		return "equipe_invalide"
	end
	local vus: { [string]: boolean } = {}
	for rang = 1, COMBAT.equipe do
		local type = liste[rang]
		if typeof(type) ~= "string" or COMBAT.robots[type] == nil or vus[type] then
			return "equipe_invalide"
		end
		vus[type] = true
	end
	for rang = 1, COMBAT.equipe do
		if not ReglesCombat.debloque(liste[rang], achats) then
			return "robot_verrouille"
		end
	end
	if typeof(niveau) ~= "number" or niveau % 1 ~= 0 or niveau < 1 or niveau > #COMBAT.niveaux then
		return "niveau_invalide" -- NaN échoue à « niveau % 1 ~= 0 »
	end
	if niveau > ReglesCombat.niveauJouable(combat) then
		return "niveau_verrouille"
	end
	return nil
end

--- Raison du refus d'une amélioration, ou nil.
function ReglesCombat.refusAmelioration(type: unknown, achats: Regles.Achats, combat: Regles.Combat): RefusAmelioration?
	if typeof(type) ~= "string" or COMBAT.robots[type] == nil then
		return "type_invalide"
	elseif not ReglesCombat.debloque(type, achats) then
		return "robot_verrouille"
	elseif not (combat.pieces >= ReglesCombat.coutAmelioration(combat.ameliorations[type] or 0)) then
		return "trop_pauvre"
	end
	return nil
end

--- Débite et monte le niveau d'amélioration, sans attente ; rend la raison du refus, ou nil.
function ReglesCombat.ameliorer(profil: Regles.Profil, type: unknown): RefusAmelioration?
	local refus: RefusAmelioration? = ReglesCombat.refusAmelioration(type, profil.achats, profil.combat)
	if refus then
		return refus
	end
	local id = type :: string
	local actuel = profil.combat.ameliorations[id] or 0
	profil.combat.pieces -= ReglesCombat.coutAmelioration(actuel)
	profil.combat.ameliorations[id] = actuel + 1
	return nil
end

--- Les combattants d'un combat : l'équipe (déjà validée) avec ses améliorations, puis les ennemis du niveau.
function ReglesCombat.preparer(equipe: { string }, niveau: number, ameliorations: { [string]: number }): { Combattant }
	local combattants: { Combattant } = {}
	for rang, type in equipe do
		local stats = ReglesCombat.statistiques(type, ameliorations[type] or 0) :: Reglages.Statistiques
		table.insert(combattants, {
			id = `J{rang}`,
			camp = "joueur",
			type = type,
			boss = false,
			emplacement = rang,
			vie = stats.vie,
			attaque = stats.attaque,
			cadence = stats.cadence,
		})
	end
	for rang, ennemi in COMBAT.niveaux[niveau].ennemis do
		local base = COMBAT.robots[ennemi.type]
		local vie, attaque = base.vie * ennemi.force, base.attaque * ennemi.force
		if ennemi.boss then
			vie *= COMBAT.boss.vie
			attaque *= COMBAT.boss.attaque
		end
		table.insert(combattants, {
			id = `E{rang}`,
			camp = "ennemi",
			type = ennemi.type,
			boss = ennemi.boss,
			emplacement = rang,
			vie = vie,
			attaque = attaque,
			cadence = base.cadence,
		})
	end
	return combattants
end

local function position(c: Combattant): Disposition.Point
	local emplacements = if c.camp == "joueur" then Disposition.ARENE.joueurs else Disposition.ARENE.ennemis
	return emplacements[c.emplacement]
end

--- Simule le combat, de façon déterministe : chaque robot frappe à sa cadence (premier coup après 1 / cadence s)
--- l'ennemi vivant le plus proche (à égalité, le premier de la liste) ; à instant égal, l'ordre de la liste (le joueur
--- d'abord). Fin quand un camp est détruit, ou à COMBAT.dureeMax (défaite). Rend victoire, durée et coups.
function ReglesCombat.simuler(combattants: { Combattant }): (boolean, number, { Coup })
	local vies: { number } = {}
	local prochains: { number } = {}
	local restants: { [string]: number } = { joueur = 0, ennemi = 0 }
	for i, c in combattants do
		vies[i] = c.vie
		prochains[i] = 1 / c.cadence
		restants[c.camp] += 1
	end
	local coups: { Coup } = {}
	while restants.joueur > 0 and restants.ennemi > 0 do
		local rang: number? = nil
		for i in combattants do
			if vies[i] > 0 and (rang == nil or prochains[i] < prochains[rang]) then
				rang = i
			end
		end
		local i = rang :: number
		local t = prochains[i]
		if t > COMBAT.dureeMax then
			return false, COMBAT.dureeMax, coups
		end
		local attaquant = combattants[i]
		local ici = position(attaquant)
		local cible: number? = nil
		local meilleure = math.huge
		for j, c in combattants do
			if c.camp ~= attaquant.camp and vies[j] > 0 then
				local la = position(c)
				local distance = (la.x - ici.x) ^ 2 + (la.z - ici.z) ^ 2
				if distance < meilleure then
					cible, meilleure = j, distance
				end
			end
		end
		local j = cible :: number
		vies[j] = math.max(0, vies[j] - attaquant.attaque)
		table.insert(
			coups,
			{ t = t, de = attaquant.id, vers = combattants[j].id, degats = attaquant.attaque, vie = vies[j] }
		)
		if vies[j] == 0 then
			restants[combattants[j].camp] -= 1
		end
		prochains[i] = t + 1 / attaquant.cadence
	end
	local victoire = restants.ennemi == 0
	return victoire, coups[#coups].t, coups
end

--- Gains d'une victoire : la première d'un niveau donne argent (revenu de l'usine x secondes), trophées et pièces ;
--- rejouer un niveau gagné ne donne qu'une part des pièces (arrondie vers le bas, 1 au moins).
function ReglesCombat.gains(niveau: number, premiere: boolean, revenu: number): Gains
	local regle = COMBAT.niveaux[niveau]
	if premiere then
		return { argent = math.max(0, revenu) * regle.secondes, trophees = regle.trophees, pieces = regle.pieces }
	end
	return { argent = 0, trophees = 0, pieces = math.max(1, math.floor(regle.pieces * COMBAT.partRejouer)) }
end

--- Valide, simule et crédite un combat, sans attente : rend le déroulé, ou nil et la raison du refus. Le profil n'est
--- modifié que pour une victoire (gains, niveau gagné).
function ReglesCombat.lancer(profil: Regles.Profil, equipe: unknown, niveau: unknown): (Deroule?, RefusLancement?)
	local refus: RefusLancement? = ReglesCombat.refusLancement(equipe, niveau, profil.achats, profil.combat)
	if refus then
		return nil, refus
	end
	local n = niveau :: number
	local combattants = ReglesCombat.preparer(equipe :: { string }, n, profil.combat.ameliorations)
	local victoire, duree, coups = ReglesCombat.simuler(combattants)
	local premiere = victoire and n > profil.combat.niveauMax
	local gains: Gains = { argent = 0, trophees = 0, pieces = 0 }
	if victoire then
		gains = ReglesCombat.gains(n, premiere, Regles.revenuParSeconde(profil.achats))
		profil.argent += gains.argent
		profil.combat.trophees += gains.trophees
		profil.combat.pieces += gains.pieces
		profil.combat.niveauMax = math.max(profil.combat.niveauMax, n)
	end
	return {
		niveau = n,
		victoire = victoire,
		duree = duree,
		combattants = combattants,
		coups = coups,
		gains = gains,
		premiere = premiere,
	},
		nil
end

return ReglesCombat
