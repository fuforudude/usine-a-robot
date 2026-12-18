--!strict
-- Progression des combats tour par tour (spec 2026-12-18-v3-combat-tour-par-tour), en fonctions pures : robots
-- débloqués, XP et niveaux, pièces de combat, améliorations des capacités, étapes et chapitres, validation d'un
-- lancement, récompenses. Le serveur décide avec ; le client ne s'en sert que pour afficher.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local MoteurCombat = require(ReplicatedStorage.Partage.MoteurCombat)
local Reglages = require(ReplicatedStorage.Partage.Reglages)
local Regles = require(ReplicatedStorage.Partage.Regles)

local COMBAT = Reglages.COMBAT

export type Capacite = "base" | "speciale" | "passive"
export type RefusLancement =
	"equipe_invalide"
	| "robot_verrouille"
	| "etape_invalide"
	| "etape_verrouillee"
	| "chapitre_ferme"
export type RefusAmelioration = "demande_invalide" | "robot_verrouille" | "rang_max" | "trop_pauvre"

local ProgressionCombat = {}

--- Un robot combat dès que son usine a été achetée (la presse à boulons, offerte, dès le départ).
function ProgressionCombat.debloque(robot: unknown, achats: Regles.Achats): boolean
	return typeof(robot) == "string" and COMBAT.robots[robot] ~= nil and achats[robot] == true
end

--- La progression d'un robot (valeurs de départ s'il n'a jamais combattu). Table neuve.
function ProgressionCombat.progression(combat: Regles.Combat, robot: string): Regles.ProgressionRobot
	local p = combat.robots[robot]
	if not p then
		return { niveau = 1, xp = 0, rangs = { base = 0, speciale = 0, passive = 0 } }
	end
	return { niveau = p.niveau, xp = p.xp, rangs = table.clone(p.rangs) }
end

--- XP pour passer du niveau `niveau` au suivant ; nil au niveau max.
function ProgressionCombat.xpPourNiveau(niveau: number): number?
	if niveau >= COMBAT.niveauMax then
		return nil
	end
	return math.floor(COMBAT.xpBase * COMBAT.xpCroissance ^ (niveau - 1))
end

--- Pièces de combat pour passer une capacité du rang `rang` au suivant.
function ProgressionCombat.coutAmelioration(rang: number): number
	local regle = COMBAT.amelioration
	return math.floor(regle.coutBase * regle.croissance ^ rang)
end

--- Statistiques d'un robot à ce niveau (vie, attaque, vitesse ; sans les passives).
function ProgressionCombat.statistiques(robot: string, niveau: number): Reglages.StatsRole
	return MoteurCombat.statistiques(robot, niveau, false)
end

--- Chapitre d'une étape (1 à 3).
function ProgressionCombat.chapitre(etape: number): number
	return COMBAT.etapes[etape].chapitre
end

--- Un chapitre est ouvert quand au moins un robot de son étage (chapitre 1 : rez-de-chaussée) est débloqué.
function ProgressionCombat.chapitreOuvert(chapitre: number, achats: Regles.Achats): boolean
	for _, achat in Reglages.catalogue(chapitre - 1) do
		if achat.effet.genre == "generateur" and ProgressionCombat.debloque(achat.id, achats) then
			return true
		end
	end
	return false
end

--- Étape la plus haute jouable : la suivante de la dernière gagnée si son chapitre est ouvert, sinon la dernière gagnée
--- (au moins 1).
function ProgressionCombat.etapeJouable(combat: Regles.Combat, achats: Regles.Achats): number
	local suivante = math.min(combat.etapeMax + 1, #COMBAT.etapes)
	if ProgressionCombat.chapitreOuvert(COMBAT.etapes[suivante].chapitre, achats) then
		return suivante
	end
	return math.max(1, combat.etapeMax)
end

--- Raison du refus d'un lancement, ou nil. equipe : exactement COMBAT.equipe robots différents, tous débloqués ;
--- etape : entier de 1 à etapeJouable.
function ProgressionCombat.refusLancement(
	equipe: unknown,
	etape: unknown,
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
		local robot = liste[rang]
		if typeof(robot) ~= "string" or COMBAT.robots[robot] == nil or vus[robot] then
			return "equipe_invalide"
		end
		vus[robot] = true
	end
	for rang = 1, COMBAT.equipe do
		if not ProgressionCombat.debloque(liste[rang], achats) then
			return "robot_verrouille"
		end
	end
	if typeof(etape) ~= "number" or etape % 1 ~= 0 or etape < 1 or etape > #COMBAT.etapes then
		return "etape_invalide" -- NaN échoue à « etape % 1 ~= 0 »
	end
	if not ProgressionCombat.chapitreOuvert(COMBAT.etapes[etape].chapitre, achats) then
		return "chapitre_ferme"
	end
	if etape > ProgressionCombat.etapeJouable(combat, achats) then
		return "etape_verrouillee"
	end
	return nil
end

--- Les entrées du moteur pour une demande déjà validée : l'équipe avec ses niveaux et rangs, puis les ennemis de l'étape.
function ProgressionCombat.entrees(
	equipe: { string },
	etape: number,
	combat: Regles.Combat
): ({ MoteurCombat.Entree }, { MoteurCombat.Entree })
	local joueurs: { MoteurCombat.Entree } = {}
	for _, robot in equipe do
		local p = ProgressionCombat.progression(combat, robot)
		table.insert(joueurs, { robot = robot, niveau = p.niveau, rangs = p.rangs, boss = false })
	end
	local ennemis: { MoteurCombat.Entree } = {}
	for _, e in COMBAT.etapes[etape].ennemis do
		table.insert(
			ennemis,
			{ robot = e.robot, niveau = e.niveau, rangs = { base = 0, speciale = 0, passive = 0 }, boss = e.boss }
		)
	end
	return joueurs, ennemis
end

local function estBoss(etape: number): boolean
	for _, e in COMBAT.etapes[etape].ennemis do
		if e.boss then
			return true
		end
	end
	return false
end

--- XP d'une victoire à cette étape, pour chaque robot engagé (première victoire comme rejouée).
function ProgressionCombat.xpEtape(etape: number): number
	local r = COMBAT.recompenses
	return math.floor((r.xp.base + r.xp.parEtape * etape) * (if estBoss(etape) then r.boss else 1))
end

--- Pièces de combat d'une victoire à cette étape.
function ProgressionCombat.piecesEtape(etape: number, premiere: boolean): number
	local r = COMBAT.recompenses
	local pieces = math.floor((r.pieces.base + r.pieces.parEtape * etape) * (if estBoss(etape) then r.boss else 1))
	return if premiere then pieces else math.max(1, math.floor(pieces * r.partRejouer))
end

--- Ajoute de l'XP à une progression (modifiée sur place), niveau par niveau jusqu'au niveau max (où l'XP reste à 0).
function ProgressionCombat.gagnerXp(p: Regles.ProgressionRobot, xp: number)
	p.xp += xp
	local seuil = ProgressionCombat.xpPourNiveau(p.niveau)
	while seuil and p.xp >= seuil do
		p.xp -= seuil
		p.niveau += 1
		seuil = ProgressionCombat.xpPourNiveau(p.niveau)
	end
	if not seuil then
		p.xp = 0
	end
end

--- Crédite une victoire, sans attente : XP aux robots engagés, pièces, argent de la première victoire (revenu de
--- l'usine x COMBAT.recompenses.secondes), étape gagnée. Rend les gains.
function ProgressionCombat.recompenser(profil: Regles.Profil, equipe: { string }, etape: number): MoteurCombat.Gains
	local combat = profil.combat
	local premiere = etape > combat.etapeMax
	local xp = ProgressionCombat.xpEtape(etape)
	local gains: MoteurCombat.Gains = {
		xp = xp,
		pieces = ProgressionCombat.piecesEtape(etape, premiere),
		argent = if premiere then Regles.revenuParSeconde(profil.achats) * COMBAT.recompenses.secondes else 0,
		premiere = premiere,
		niveaux = {},
	}
	for _, robot in equipe do
		local p = ProgressionCombat.progression(combat, robot)
		local avant = p.niveau
		ProgressionCombat.gagnerXp(p, xp)
		combat.robots[robot] = p
		if p.niveau > avant then
			gains.niveaux[robot] = { avant = avant, apres = p.niveau }
		end
	end
	combat.pieces += gains.pieces
	combat.etapeMax = math.max(combat.etapeMax, etape)
	profil.argent += gains.argent
	return gains
end

--- Gains d'une défaite ou d'un abandon : rien.
function ProgressionCombat.aucunGain(): MoteurCombat.Gains
	return { xp = 0, pieces = 0, argent = 0, premiere = false, niveaux = {} }
end

--- L'étape que « Combat suivant » lance après cette fin : la suivante après une victoire (nil si elle n'est pas
--- jouable), la même après une défaite.
function ProgressionCombat.etapeSuivante(
	etape: number,
	victoire: boolean,
	combat: Regles.Combat,
	achats: Regles.Achats
): number?
	if not victoire then
		return etape
	end
	if etape >= #COMBAT.etapes or etape + 1 > ProgressionCombat.etapeJouable(combat, achats) then
		return nil
	end
	return etape + 1
end

--- Raison du refus d'une amélioration, ou nil.
function ProgressionCombat.refusAmelioration(
	robot: unknown,
	capacite: unknown,
	achats: Regles.Achats,
	combat: Regles.Combat
): RefusAmelioration?
	if
		typeof(robot) ~= "string"
		or COMBAT.robots[robot] == nil
		or (capacite ~= "base" and capacite ~= "speciale" and capacite ~= "passive")
	then
		return "demande_invalide"
	elseif not ProgressionCombat.debloque(robot, achats) then
		return "robot_verrouille"
	end
	local rang = ProgressionCombat.progression(combat, robot).rangs[capacite :: Capacite]
	if rang >= COMBAT.amelioration.rangMax then
		return "rang_max"
	elseif not (combat.pieces >= ProgressionCombat.coutAmelioration(rang)) then
		return "trop_pauvre"
	end
	return nil
end

--- Débite et monte le rang, sans attente ; rend la raison du refus, ou nil.
function ProgressionCombat.ameliorer(profil: Regles.Profil, robot: unknown, capacite: unknown): RefusAmelioration?
	local refus: RefusAmelioration? = ProgressionCombat.refusAmelioration(robot, capacite, profil.achats, profil.combat)
	if refus then
		return refus
	end
	local id, quoi = robot :: string, capacite :: Capacite
	local p = ProgressionCombat.progression(profil.combat, id)
	profil.combat.pieces -= ProgressionCombat.coutAmelioration(p.rangs[quoi])
	p.rangs[quoi] += 1
	profil.combat.robots[id] = p
	return nil
end

return ProgressionCombat
