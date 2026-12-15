--!strict
-- Lecture d'un combat à l'écran : le déroulé calculé par le serveur (ReglesCombat.Deroule) est joué dans le temps par le
-- client (src/client/LectureCombat). Fonctions pures, sans Roblox : validation de ce que le réseau apporte, calendrier des
-- coups, place des robots dans l'arène, courbe de l'élan d'un coup, état de la vie. Rien ici ne décide du résultat.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Disposition = require(ReplicatedStorage.Partage.Disposition)
local Reglages = require(ReplicatedStorage.Partage.Reglages)
local ReglesCombat = require(ReplicatedStorage.Partage.ReglesCombat)

local COMBAT = Reglages.COMBAT

-- Une lecture en cours : le déroulé, ses combattants par identifiant, et le rang du prochain coup à jouer.
export type Lecture = {
	deroule: ReglesCombat.Deroule,
	combattants: { [string]: ReglesCombat.Combattant },
	suivant: number,
}
export type Point = Disposition.Point
export type EtatVie = "haute" | "moyenne" | "basse"

local DeroulCombat = {}

DeroulCombat.ECHELLE_BOSS = 2 -- un boss est le modèle du robot, deux fois plus grand
DeroulCombat.DUREE_ELAN = 0.26 -- s : le robot s'avance vers sa cible et revient
DeroulCombat.AVANCE_ELAN = 2.5 -- studs : jusqu'où il s'avance
DeroulCombat.DUREE_DISPARITION = 0.3 -- s : un robot détruit rétrécit puis disparaît
DeroulCombat.DELAI_FIN = 0.8 -- s après le dernier coup avant l'écran de fin (la disparition du dernier robot se voit)
DeroulCombat.MAX_COMBATTANTS = 12 -- plus qu'une équipe (3) et que les ennemis (5) : au-delà, le message est refusé
DeroulCombat.MAX_COUPS = 2000 -- au plus quelques centaines aujourd'hui (60 s, 8 robots à 2 coups/s au plus)

local function fini(valeur: unknown): boolean
	return typeof(valeur) == "number" and valeur == valeur and valeur ~= math.huge and valeur ~= -math.huge
end

--- Le message reçu du réseau a-t-il la forme d'un déroulé jouable ? Une forme fausse (serveur d'une autre version, message
--- forgé) ne doit pas faire planter la lecture : on l'ignore.
function DeroulCombat.valide(brut: unknown): boolean
	if typeof(brut) ~= "table" then
		return false
	end
	local d = brut :: { [string]: unknown }
	if
		not (fini(d.niveau) and fini(d.duree) and typeof(d.victoire) == "boolean" and typeof(d.premiere) == "boolean")
	then
		return false
	end
	if typeof(d.gains) ~= "table" then
		return false
	end
	local g = d.gains :: { [string]: unknown }
	if not (fini(g.argent) and fini(g.trophees) and fini(g.pieces)) then
		return false
	end
	if typeof(d.combattants) ~= "table" or typeof(d.coups) ~= "table" then
		return false
	end
	local ids: { [string]: boolean } = {}
	local nombre = 0
	for _, brutC in d.combattants :: { unknown } do
		nombre += 1
		if nombre > DeroulCombat.MAX_COMBATTANTS or typeof(brutC) ~= "table" then
			return false
		end
		local c = brutC :: { [string]: unknown }
		local emplacements = if c.camp == "joueur"
			then Disposition.ARENE.joueurs
			elseif c.camp == "ennemi" then Disposition.ARENE.ennemis
			else nil
		if
			not (
				emplacements
				and typeof(c.id) == "string"
				and typeof(c.type) == "string"
				and typeof(c.boss) == "boolean"
				and fini(c.emplacement)
				and fini(c.vie)
				and fini(c.attaque)
				and fini(c.cadence)
			)
		then
			return false
		end
		local rang = c.emplacement :: number
		if ids[c.id :: string] or rang % 1 ~= 0 or emplacements[rang] == nil or (c.vie :: number) <= 0 then
			return false
		end
		ids[c.id :: string] = true
	end
	if nombre == 0 then
		return false
	end
	local avant = 0
	local total = 0
	for _, brutK in d.coups :: { unknown } do
		total += 1
		if total > DeroulCombat.MAX_COUPS or typeof(brutK) ~= "table" then
			return false
		end
		local k = brutK :: { [string]: unknown }
		if not (fini(k.t) and fini(k.degats) and fini(k.vie)) then
			return false
		end
		if not (typeof(k.de) == "string" and typeof(k.vers) == "string" and ids[k.de] and ids[k.vers]) then
			return false
		end
		if (k.t :: number) < avant or (k.vie :: number) < 0 then
			return false
		end
		avant = k.t :: number
	end
	return true
end

--- Prépare la lecture d'un déroulé (déjà validé).
function DeroulCombat.nouvelle(deroule: ReglesCombat.Deroule): Lecture
	local parId: { [string]: ReglesCombat.Combattant } = {}
	for _, c in deroule.combattants do
		parId[c.id] = c
	end
	return { deroule = deroule, combattants = parId, suivant = 1 }
end

--- Les coups dont la date est atteinte (t <= ecoule) et pas encore rendus, dans l'ordre. Chaque coup n'est rendu qu'une fois :
--- un appel après une longue pause en rend plusieurs d'un coup, aucun n'est perdu.
function DeroulCombat.avancer(lecture: Lecture, ecoule: number): { ReglesCombat.Coup }
	local coups: { ReglesCombat.Coup } = {}
	local liste = lecture.deroule.coups
	while lecture.suivant <= #liste and liste[lecture.suivant].t <= ecoule do
		table.insert(coups, liste[lecture.suivant])
		lecture.suivant += 1
	end
	return coups
end

--- Instant (secondes depuis le début) où l'écran de fin s'ouvre : le dernier coup, plus un court délai.
function DeroulCombat.instantFin(deroule: ReglesCombat.Deroule): number
	return deroule.duree + DeroulCombat.DELAI_FIN
end

--- Le combat est-il fini à l'écran à cet instant ?
function DeroulCombat.terminee(lecture: Lecture, ecoule: number): boolean
	return ecoule >= DeroulCombat.instantFin(lecture.deroule)
end

--- Échelle du modèle du robot : 1, ou 2 pour un boss.
function DeroulCombat.echelle(combattant: ReglesCombat.Combattant): number
	return if combattant.boss then DeroulCombat.ECHELLE_BOSS else 1
end

--- Où un combattant se tient dans le monde : l'origine de l'arène de la parcelle plus son emplacement (axes du monde, y = sous
--- les pieds). nil si la parcelle ou l'emplacement n'existent pas.
function DeroulCombat.position(combattant: ReglesCombat.Combattant, parcelle: number): Point?
	local origine = Disposition.ARENES[parcelle]
	local emplacements = if combattant.camp == "joueur" then Disposition.ARENE.joueurs else Disposition.ARENE.ennemis
	local place = emplacements[combattant.emplacement]
	if not (origine and place) then
		return nil
	end
	return { x = origine.x + place.x, y = origine.y + place.y, z = origine.z + place.z }
end

--- Angle (radians, autour de Y) pour poser un robot du modèle (avant = -Z) face à l'adversaire : les robots du joueur
--- regardent +Z, les ennemis -Z.
function DeroulCombat.lacet(camp: ReglesCombat.Camp): number
	return if camp == "joueur" then math.pi else 0
end

--- Direction horizontale unitaire de `de` vers `vers` (dx, dz) ; (0, 1) si les deux points se confondent.
function DeroulCombat.direction(de: Point, vers: Point): (number, number)
	local dx, dz = vers.x - de.x, vers.z - de.z
	local longueur = math.sqrt(dx * dx + dz * dz)
	if longueur < 1e-6 then
		return 0, 1
	end
	return dx / longueur, dz / longueur
end

--- Part de l'élan (0 à 1 à mi-course, 0 hors de la durée) à `ecoule` secondes après le début du coup : le robot s'avance puis revient.
function DeroulCombat.elan(ecoule: number): number
	if ecoule <= 0 or ecoule >= DeroulCombat.DUREE_ELAN then
		return 0
	end
	return math.sin(math.pi * ecoule / DeroulCombat.DUREE_ELAN)
end

--- Part de la taille d'un robot détruit (1 à sa destruction, 0 une fois disparu) `ecoule` secondes après sa destruction.
function DeroulCombat.disparition(ecoule: number): number
	return 1 - math.clamp(ecoule / DeroulCombat.DUREE_DISPARITION, 0, 1)
end

--- Vie restante, entre 0 et 1, d'un combattant dont la vie courante est `vie`.
function DeroulCombat.fractionVie(combattant: ReglesCombat.Combattant, vie: number): number
	return math.clamp(vie / combattant.vie, 0, 1)
end

--- Teinte de la barre de vie : pleine, entamée (moins de 60 %), critique (moins de 30 %).
function DeroulCombat.etatVie(fraction: number): EtatVie
	if fraction < 0.3 then
		return "basse"
	elseif fraction < 0.6 then
		return "moyenne"
	end
	return "haute"
end

--- Combattants encore debout dans chaque camp après les coups déjà joués : { joueur = n, ennemi = n }.
--- Argent que le compteur montre pendant un combat : le serveur a déjà crédité les gains au lancement, l'écran ne les
--- annonce qu'à la fin. On retire donc `retenu` de l'argent reçu, sans jamais descendre sous 0 ni dépasser l'argent réel.
function DeroulCombat.argentAffiche(argent: number, retenu: number): number
	local reel = math.max(argent, 0)
	if not (retenu > 0) then -- vrai aussi pour NaN
		return reel
	end
	return math.max(reel - retenu, 0)
end

function DeroulCombat.restants(lecture: Lecture): { joueur: number, ennemi: number }
	local morts: { [string]: boolean } = {}
	for rang = 1, lecture.suivant - 1 do
		local coup = lecture.deroule.coups[rang]
		if coup.vie <= 0 then
			morts[coup.vers] = true
		end
	end
	local compte = { joueur = 0, ennemi = 0 }
	for id, c in lecture.combattants do
		if not morts[id] then
			compte[c.camp] += 1
		end
	end
	return compte
end

--- Retour sur la parcelle : instant, en secondes depuis le début, où le serveur ramène le joueur (fin du combat + COMBAT.retour).
function DeroulCombat.instantRetour(deroule: ReglesCombat.Deroule): number
	return deroule.duree + COMBAT.retour
end

return DeroulCombat
