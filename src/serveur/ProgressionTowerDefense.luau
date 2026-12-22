--!strict
-- Progression du tower defense (spec 2026-12-22-tower-defense), en fonctions pures : validation d'une demande d'entrée,
-- gains d'une partie (XP et pièces partagées avec les combats tour par tour), cartes ouvertes et records.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ProgressionCombat = require(ReplicatedStorage.Partage.ProgressionCombat)
local Reglages = require(ReplicatedStorage.Partage.Reglages)
local Regles = require(ReplicatedStorage.Partage.Regles)
local ReglesTowerDefense = require(ReplicatedStorage.Partage.ReglesTowerDefense)

local TD, COMBAT = Reglages.TOWER_DEFENSE, Reglages.COMBAT

-- « invalide » : demande malformée, à ignorer sans réponse ; les autres se disent au joueur.
export type RefusEntree = "invalide" | "robot_verrouille" | "carte_fermee" | "infini_ferme"
export type Resultat = { gains: ReglesTowerDefense.GainsTD, carteOuverte: number?, record: boolean }

local ProgressionTowerDefense = {}

--- Raison du refus d'une entrée (solo ou salle d'attente), ou nil. Les trois premiers arguments peuvent être n'importe quoi.
function ProgressionTowerDefense.refusEntree(
	carte: unknown,
	infini: unknown,
	equipe: unknown,
	profil: Regles.Profil
): RefusEntree?
	if typeof(carte) ~= "number" or carte % 1 ~= 0 or carte < 1 or carte > #TD.cartes then
		return "invalide" -- NaN échoue à « carte % 1 ~= 0 »
	elseif typeof(infini) ~= "boolean" or typeof(equipe) ~= "table" then
		return "invalide"
	end
	local liste = equipe :: { [unknown]: unknown }
	local nombre = 0
	for _ in liste do
		nombre += 1
		if nombre > TD.equipeMax then
			return "invalide" -- s'arrête tôt sur une table énorme
		end
	end
	if nombre == 0 then
		return "invalide"
	end
	local vus: { [string]: boolean } = {}
	for rang = 1, nombre do
		local robot = liste[rang]
		if typeof(robot) ~= "string" or COMBAT.robots[robot] == nil or vus[robot] then
			return "invalide"
		end
		vus[robot] = true
	end
	for robot in vus do
		if not ProgressionCombat.debloque(robot, profil.achats) then
			return "robot_verrouille"
		end
	end
	local vue = ReglesTowerDefense.etatCartes(profil.towerDefense)[carte]
	if not vue.ouverte then
		return "carte_fermee"
	elseif infini and not vue.infini then
		return "infini_ferme"
	end
	return nil
end

--- XP (par robot de l'équipe) et pièces pour `vagues` vagues réussies de cette carte, bonus de victoire compris.
function ProgressionTowerDefense.gains(carte: number, vagues: number, victoire: boolean): (number, number)
	local g = TD.gains
	local comptees = vagues + (if victoire then g.victoire else 0)
	return math.floor(comptees * (g.xp.base + g.xp.parCarte * carte)),
		math.floor(comptees * (g.pieces.base + g.pieces.parCarte * carte))
end

--- Crédite la partie d'un joueur, sans attente : XP à chaque robot de son équipe, pièces de combat, carte finie, record du
--- mode infini (solo seulement : décision du 22/12). À n'appeler qu'une fois par joueur et par partie.
function ProgressionTowerDefense.crediter(
	profil: Regles.Profil,
	equipe: { string },
	partie: {
		carte: number,
		infini: boolean,
		coop: boolean,
		vagues: number,
		victoire: boolean,
	}
): Resultat
	local xp, pieces = ProgressionTowerDefense.gains(partie.carte, partie.vagues, partie.victoire)
	local resultat: Resultat =
		{ gains = { xp = xp, pieces = pieces, niveaux = {} }, carteOuverte = nil, record = false }
	if xp > 0 then
		for _, robot in equipe do
			local p = ProgressionCombat.progression(profil.combat, robot)
			local avant = p.niveau
			ProgressionCombat.gagnerXp(p, xp)
			profil.combat.robots[robot] = p
			if p.niveau > avant then
				resultat.gains.niveaux[robot] = { avant = avant, apres = p.niveau }
			end
		end
	end
	profil.combat.pieces += pieces
	local td = profil.towerDefense
	if partie.victoire and not partie.infini and partie.carte > td.cartesFinies then
		td.cartesFinies = partie.carte
		resultat.carteOuverte = if partie.carte < #TD.cartes then partie.carte + 1 else nil
	end
	if partie.infini and not partie.coop then
		local id = TD.cartes[partie.carte].id
		if partie.vagues > (td.records[id] or 0) then
			td.records[id] = partie.vagues
			local aClasser: { [string]: boolean } = td.aClasser or {}
			aClasser[id] = true
			td.aClasser = aClasser
			resultat.record = true
		end
	end
	return resultat
end

return ProgressionTowerDefense
