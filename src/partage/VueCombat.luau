--!strict
-- Logique pure de l'interface des combats tour par tour (spec 2026-12-18-v3-combat-tour-par-tour) : équipe, étapes,
-- état des combattants à l'écran, cibles à toucher, place des boutons du menu radial. Rien n'est décidé ici : le serveur
-- valide chaque demande ; ces fonctions disent seulement quoi montrer. Testé par tests/partage/VueCombat.spec.luau.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local MoteurCombat = require(ReplicatedStorage.Partage.MoteurCombat)
local Reglages = require(ReplicatedStorage.Partage.Reglages)

export type Combattants = { [string]: MoteurCombat.CombattantVu }
export type EtatEtape = "gagnee" | "jouable" | "fermee"
export type Point = { x: number, y: number }
export type EtatAmelioration = "max" | "possible" | "trop_cher"

local COMBAT = Reglages.COMBAT

local VueCombat = {}

--- Les robots de combat, dans l'ordre du catalogue (du rez-de-chaussée au dernier étage).
function VueCombat.ordre(): { string }
	local ordre: { string } = {}
	for _, achat in Reglages.CATALOGUE do
		if COMBAT.robots[achat.id] then
			table.insert(ordre, achat.id)
		end
	end
	return ordre
end

--- Les robots débloqués (usine achetée), dans l'ordre du catalogue.
function VueCombat.debloques(achats: { [string]: boolean }): { string }
	local liste: { string } = {}
	for _, id in VueCombat.ordre() do
		if achats[id] then
			table.insert(liste, id)
		end
	end
	return liste
end

--- L'équipe après une touche sur `robot` : retiré s'il y est, ajouté à la fin s'il reste une place. Liste neuve.
function VueCombat.basculer(equipe: { string }, robot: string): { string }
	local neuve = table.clone(equipe)
	local rang = table.find(neuve, robot)
	if rang then
		table.remove(neuve, rang)
	elseif #neuve < COMBAT.equipe then
		table.insert(neuve, robot)
	end
	return neuve
end

--- L'équipe proposée à l'ouverture : la précédente sans les robots qui ne sont plus débloqués ; vide au départ, les
--- derniers robots débloqués (les plus récents) jusqu'à remplir l'équipe.
function VueCombat.equipeDepart(precedente: { string }, achats: { [string]: boolean }): { string }
	local equipe: { string } = {}
	for _, robot in precedente do
		if achats[robot] and COMBAT.robots[robot] and not table.find(equipe, robot) and #equipe < COMBAT.equipe then
			table.insert(equipe, robot)
		end
	end
	if #equipe > 0 then
		return equipe
	end
	local liste = VueCombat.debloques(achats)
	for rang = #liste, math.max(1, #liste - COMBAT.equipe + 1), -1 do
		table.insert(equipe, liste[rang])
	end
	return equipe
end

--- L'équipe peut-elle partir : exactement COMBAT.equipe robots, tous différents et débloqués.
function VueCombat.equipeComplete(equipe: { string }, achats: { [string]: boolean }): boolean
	if #equipe ~= COMBAT.equipe then
		return false
	end
	for rang, robot in equipe do
		if not (achats[robot] and COMBAT.robots[robot]) or table.find(equipe, robot) ~= rang then
			return false
		end
	end
	return true
end

--- Les numéros des étapes d'un chapitre, dans l'ordre.
function VueCombat.etapesDuChapitre(chapitre: number): { number }
	local liste: { number } = {}
	for numero, etape in COMBAT.etapes do
		if etape.chapitre == chapitre then
			table.insert(liste, numero)
		end
	end
	return liste
end

--- Le nombre de chapitres.
function VueCombat.chapitres(): number
	local dernier = 0
	for _, etape in COMBAT.etapes do
		dernier = math.max(dernier, etape.chapitre)
	end
	return dernier
end

--- Une étape à l'écran : gagnée (rejouable), jouable (la suivante, chapitre ouvert), fermée.
function VueCombat.etatEtape(numero: number, etapeMax: number, chapitreOuvert: boolean): EtatEtape
	if numero <= etapeMax then
		return "gagnee"
	elseif numero == etapeMax + 1 and chapitreOuvert then
		return "jouable"
	end
	return "fermee"
end

--- L'étape à sélectionner à l'ouverture d'un chapitre : la jouable si elle y est, sinon sa dernière gagnée, sinon sa
--- première.
function VueCombat.etapeParDefaut(chapitre: number, etapeMax: number, chapitreOuvert: boolean): number
	local liste = VueCombat.etapesDuChapitre(chapitre)
	local choix = liste[1]
	for _, numero in liste do
		local etat = VueCombat.etatEtape(numero, etapeMax, chapitreOuvert)
		if etat == "jouable" then
			return numero
		elseif etat == "gagnee" then
			choix = numero
		end
	end
	return choix
end

--- Copie l'état des combattants (le client y applique les résultats sans toucher à l'événement reçu).
function VueCombat.copier(liste: { MoteurCombat.CombattantVu }): Combattants
	local copie: Combattants = {}
	for _, c in liste do
		local neuf = table.clone(c)
		neuf.statuts = table.clone(c.statuts)
		copie[c.id] = neuf
	end
	return copie
end

--- Applique les résultats d'un tour ou d'une action, dans l'ordre (vie et bouclier : ceux d'après, donnés par le serveur).
function VueCombat.appliquer(combattants: Combattants, resultats: { MoteurCombat.Resultat })
	for _, r in resultats do
		local c = combattants[r.cible]
		if c then
			c.vie = r.vie
			c.bouclier = r.bouclier
			if (r.genre == "statut" or r.genre == "decompte") and r.statut then
				c.statuts[r.statut] = r.tours or 1
			elseif r.genre == "fin_statut" and r.statut then
				c.statuts[r.statut] = nil
			elseif r.genre == "detruit" then
				c.vie = 0
				table.clear(c.statuts)
			end
		end
	end
end

--- Ce que le joueur peut toucher pour une capacité de `acteur`, triés par id : ennemis vivants (seulement ceux qui
--- provoquent, s'il y en a) ou alliés vivants (soi compris). Vide pour une capacité sans cible à toucher.
function VueCombat.cibles(combattants: Combattants, acteur: string, cible: Reglages.CibleCapacite): { string }
	local lui = combattants[acteur]
	if not lui or not (cible == "ennemi" or cible == "allie") then
		return {}
	end
	local liste: { string } = {}
	local provocateurs: { string } = {}
	for id, c in combattants do
		local memeCamp = c.camp == lui.camp
		if c.vie > 0 and memeCamp == (cible == "allie") then
			table.insert(liste, id)
			if cible == "ennemi" and (c.statuts.provocation or 0) > 0 then
				table.insert(provocateurs, id)
			end
		end
	end
	local retenus = if #provocateurs > 0 then provocateurs else liste
	table.sort(retenus)
	return retenus
end

--- Le bouton d'amélioration d'une capacité au rang `rang` : rang max atteint, possible, ou pièces insuffisantes pour
--- `cout` (le serveur revérifie tout).
function VueCombat.etatAmelioration(rang: number, rangMax: number, pieces: number, cout: number): EtatAmelioration
	if rang >= rangMax then
		return "max"
	end
	return if pieces >= cout then "possible" else "trop_cher"
end

--- La capacité doit-elle attendre une cible touchée par le joueur ?
function VueCombat.aCible(cible: Reglages.CibleCapacite): boolean
	return cible == "ennemi" or cible == "allie"
end

--- Part de vie (0 à 1) ; 0 si la vie max est nulle.
function VueCombat.fraction(vie: number, vieMax: number): number
	if vieMax <= 0 then
		return 0
	end
	return math.clamp(vie / vieMax, 0, 1)
end

--- Places de `n` boutons en arc au-dessus d'un point de l'écran (y vers le bas), à `rayon` px : de gauche à droite, de
--- 200° à 340° (le haut de l'écran est à 270°). Un seul bouton : juste au-dessus.
function VueCombat.arc(n: number, rayon: number): { Point }
	local places: { Point } = {}
	for rang = 1, n do
		local angle = if n == 1 then 270 else 200 + 140 * (rang - 1) / (n - 1)
		local a = math.rad(angle)
		table.insert(places, { x = rayon * math.cos(a), y = rayon * math.sin(a) })
	end
	return places
end

--- Garde un bouton de `taille` px centré en (x, y) dans l'écran de `largeur` x `hauteur` px, à `marge` px des bords.
function VueCombat.dansEcran(
	x: number,
	y: number,
	taille: number,
	largeur: number,
	hauteur: number,
	marge: number
): Point
	local demi = taille / 2 + marge
	return {
		x = math.clamp(x, demi, math.max(demi, largeur - demi)),
		y = math.clamp(y, demi, math.max(demi, hauteur - demi)),
	}
end

return VueCombat
