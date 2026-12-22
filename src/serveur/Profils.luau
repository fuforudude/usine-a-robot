--!strict
-- Règles du profil sauvegardé, en fonctions pures : lecture, migration, achat (machines et étages).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Reglages = require(ReplicatedStorage.Partage.Reglages)
local Regles = require(ReplicatedStorage.Partage.Regles)
local ReglesTowerDefense = require(ReplicatedStorage.Partage.ReglesTowerDefense)

type Profil = Regles.Profil
export type RefusLecture = "illisible" | "plus_recent"
export type Migrations = { [number]: (any) -> any } -- [version] : passe de cette version à la suivante, sur une copie

local MIGRATIONS: Migrations = {
	-- 1 -> 2 : étages et combats. La renaissance est retirée : son champ reste tel quel et n'est plus lu. Le revenu v1
	-- comptait son multiplicateur : il est oublié (plus jamais lu depuis la suppression des gains hors ligne).
	[1] = function(donnees)
		donnees.revenu = nil
		donnees.etages = 0
		donnees.combat = { niveauMax = 0, trophees = 0, pieces = 0, ameliorations = {} }
		return donnees
	end,
	-- 2 -> 3 : les ventes de robots passent par le collecteur, vide au départ.
	[2] = function(donnees)
		donnees.collecteur = 0
		return donnees
	end,
	-- 3 -> 4 : combats tour par tour (spec 2026-12-18-v3-combat-tour-par-tour). La progression de combat V2 (niveaux,
	-- trophées, pièces, améliorations) repart à zéro (jeu pas encore public) ; l'usine n'est pas touchée.
	[3] = function(donnees)
		donnees.combat = { etapeMax = 0, pieces = 0, robots = {} }
		return donnees
	end,
	-- 4 -> 5 : tower defense (spec 2026-12-22-tower-defense), aucune carte finie. Rien d'autre ne change.
	[4] = function(donnees)
		donnees.towerDefense = { cartesFinies = 0, records = {} }
		return donnees
	end,
}

local Profils = {}

local function nombreValable(valeur: any): boolean
	return typeof(valeur) == "number" and valeur >= 0 and valeur < math.huge -- NaN échoue aux deux comparaisons
end

local function entierValable(valeur: any): boolean
	return nombreValable(valeur) and valeur % 1 == 0
end

-- Progression des combats propre, ou nil si un champ essentiel est abîmé. Un robot illisible est oublié seul (il
-- repart du niveau 1), un rang illisible vaut 0 ; niveaux et rangs sont bornés.
local function lireCombat(brut: any): Regles.Combat?
	if
		typeof(brut) ~= "table"
		or not entierValable(brut.etapeMax)
		or not nombreValable(brut.pieces)
		or typeof(brut.robots) ~= "table"
	then
		return nil
	end
	local COMBAT = Reglages.COMBAT
	local function rang(valeur: any): number
		return if entierValable(valeur) then math.min(valeur, COMBAT.amelioration.rangMax) else 0
	end
	local robots: { [string]: Regles.ProgressionRobot } = {}
	for robot, p in brut.robots do
		if
			typeof(robot) == "string"
			and typeof(p) == "table"
			and entierValable(p.niveau)
			and p.niveau >= 1
			and nombreValable(p.xp)
		then
			local rangs = if typeof(p.rangs) == "table" then p.rangs else {}
			robots[robot] = {
				niveau = math.min(p.niveau, COMBAT.niveauMax),
				xp = p.xp,
				rangs = { base = rang(rangs.base), speciale = rang(rangs.speciale), passive = rang(rangs.passive) },
			}
		end
	end
	return {
		etapeMax = math.min(brut.etapeMax, #COMBAT.etapes),
		pieces = brut.pieces,
		robots = robots,
	}
end

-- Progression du tower defense propre, ou nil si un champ essentiel est abîmé. Un record illisible est oublié seul.
local function lireTowerDefense(brut: any): ReglesTowerDefense.ProgressionTD?
	if typeof(brut) ~= "table" or not entierValable(brut.cartesFinies) or typeof(brut.records) ~= "table" then
		return nil
	end
	local records: { [string]: number } = {}
	for id, vague in brut.records do
		if typeof(id) == "string" and entierValable(vague) then
			records[id] = vague
		end
	end
	local aClasser: { [string]: boolean } = {}
	for id in if typeof(brut.aClasser) == "table" then brut.aClasser else {} do
		if records[id] then
			aClasser[id] = true
		end
	end
	return {
		cartesFinies = math.min(brut.cartesFinies, #Reglages.TOWER_DEFENSE.cartes),
		records = records,
		aClasser = aClasser,
	}
end

local function copier(valeur: any): any
	if typeof(valeur) ~= "table" then
		return valeur
	end
	local copie = {}
	for cle, element in valeur do
		copie[cle] = copier(element)
	end
	return copie
end

--- Amène les données jusqu'à la version `cible` ; nil s'il manque une étape. Reçoit et rend une copie de travail.
function Profils.migrer(donnees: any, cible: number, migrations: Migrations): any
	for version = donnees.version, cible - 1 do
		local etape = migrations[version]
		if not etape then
			return nil
		end
		donnees = etape(donnees)
	end
	return donnees
end

--- Profil propre tiré d'une sauvegarde (laissée intacte), ou nil et la raison. Un champ essentiel abîmé est un refus :
--- le remplacer par zéro effacerait la progression à la sauvegarde suivante.
function Profils.lire(brut: any): (Profil?, RefusLecture?)
	if typeof(brut) ~= "table" then
		return nil, "illisible"
	end
	local version = brut.version
	if not nombreValable(version) or version % 1 ~= 0 or version < 1 then
		return nil, "illisible"
	elseif version > Reglages.DONNEES.version then
		return nil, "plus_recent"
	end
	local donnees = Profils.migrer(copier(brut), Reglages.DONNEES.version, MIGRATIONS)
	local combat = if donnees then lireCombat(donnees.combat) else nil
	local towerDefense = if donnees then lireTowerDefense(donnees.towerDefense) else nil
	if
		not donnees
		or not combat
		or not towerDefense
		or not nombreValable(donnees.argent)
		or not nombreValable(donnees.collecteur)
		or not entierValable(donnees.etages)
		or typeof(donnees.achats) ~= "table"
	then
		return nil, "illisible"
	end

	local achats = Regles.achatsDeDepart()
	for id, fait in donnees.achats do
		if typeof(id) == "string" and fait == true then
			achats[id] = true
		end
	end
	return {
		version = Reglages.DONNEES.version,
		argent = donnees.argent,
		collecteur = donnees.collecteur,
		achats = achats,
		etages = donnees.etages,
		combat = combat,
		towerDefense = towerDefense,
		dernierDepart = if nombreValable(donnees.dernierDepart) then donnees.dernierDepart else 0, -- ancien champ, jamais lu
		renaissances = if typeof(donnees.renaissances) == "number" then donnees.renaissances else nil,
	}
end

--- Fait passer tout le collecteur dans l'argent, sans attente ; rend le montant versé (0 si le collecteur était vide).
function Profils.vider(profil: Profil): number
	local montant = profil.collecteur
	profil.argent += montant
	profil.collecteur = 0
	return montant
end

--- Vérifie, débite et marque l'achat (ou l'étage) sans aucune attente entre les trois ; rend la raison du refus, ou nil.
function Profils.acheter(profil: Profil, id: string, acheteur: number, proprietaire: number): Regles.RefusAchat?
	local refus: Regles.RefusAchat? =
		Regles.refusAchat(id, profil.argent, profil.achats, profil.etages, acheteur, proprietaire)
	if refus then
		return refus
	end
	profil.argent -= Regles.prix(id) :: number
	local numero = Reglages.ETAGE_PAR_ID[id]
	if numero then
		profil.etages = numero
	else
		profil.achats[id] = true
	end
	return nil
end

return Profils
