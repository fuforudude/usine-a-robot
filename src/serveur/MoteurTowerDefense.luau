--!strict
-- Moteur du tower defense (spec 2026-12-22-tower-defense), pur et déterministe : ni instance, ni horloge, ni hasard. Le
-- service (TowerDefense) l'avance pas à pas (avancer = Reglages.TOWER_DEFENSE.pas de temps de partie), lui passe les
-- demandes des joueurs et envoie les événements qu'il produit (vider). Les simulations d'équilibrage l'utilisent tel quel.
--
-- Rôles posés (chacun agit toutes les `periode` s, seulement avec un ennemi à portée ou quelque chose à réparer) :
--   attaquant : tire sur l'ennemi le plus avancé ; tank : bloque des ennemis `blocage.duree` s (puis chacun est libre
--   `blocage.immunite` s), ralentit les autres à portée, prend les coups de ceux qu'il bloque ; soigneur : tire un peu, et
--   répare le tank le plus blessé à portée et, un peu, la base ; soutien : tire un peu, renforce les robots et affaiblit les
--   ennemis à portée (les mêmes effets de deux soutiens ne s'ajoutent pas : le plus fort compte).
-- La spéciale (palier 3) traduit les effets de la capacité de combat du robot : voir jouerSpeciale.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ProgressionCombat = require(ReplicatedStorage.Partage.ProgressionCombat)
local Reglages = require(ReplicatedStorage.Partage.Reglages)
local Regles = require(ReplicatedStorage.Partage.Regles)
local ReglesTowerDefense = require(ReplicatedStorage.Partage.ReglesTowerDefense)

local TD, COMBAT = Reglages.TOWER_DEFENSE, Reglages.COMBAT
local VAGUES = 15 -- par carte (spec), et par cycle de l'infini
local CIBLES_MAX = 4 -- cibles d'une action envoyées aux clients, qui les animent toutes

type Evenement = ReglesTowerDefense.EvenementTD
type Cible = ReglesTowerDefense.CibleTD
type Effet = { valeur: number, jusqua: number, annonce: number } -- annonce : dernier `jusqua` envoyé (ajouterEffet)

export type Ennemi = {
	id: number,
	robot: string,
	boss: boolean,
	vague: number,
	vie: number,
	vieMax: number,
	vitesse: number, -- sans effet
	degats: number,
	energie: number,
	attaque: number,
	mouvement: ReglesTowerDefense.Mouvement,
	distance: number, -- à p.temps
	x: number,
	z: number,
	ralenti: Effet,
	affaibli: Effet,
	bloqueJusqua: number,
	bloquePar: Robot?,
	libreJusqua: number, -- ne peut pas être bloqué de nouveau avant
	prochainCoup: number, -- sur le tank qui le bloque
}

export type Robot = {
	id: number,
	robot: string,
	role: Reglages.Role,
	proprietaire: number,
	colonne: number,
	rangee: number,
	x: number,
	z: number,
	palier: number,
	depense: number,
	attaque: number, -- niveau compris
	puissance: number, -- part de l'attaque (rôle, palier, rang de base)
	portee: number,
	periode: number,
	rangs: Regles.Rangs,
	vieDeBase: number, -- au palier 0
	vie: number,
	vieMax: number,
	prochaine: number, -- temps de la prochaine action
	speciale: number, -- temps de la prochaine spéciale (palier 3)
	panneJusqua: number?,
	renforce: Effet,
	touche: boolean, -- a pris des coups pendant ce pas
}

export type Joueur = {
	id: number, -- UserId
	equipe: { string },
	combat: Regles.Combat,
	energie: number,
	annoncee: number, -- dernière énergie envoyée (entière)
	appel: boolean,
}
export type EntreeJoueur = { id: number, equipe: { string }, combat: Regles.Combat }

export type Partie = {
	carte: number,
	infini: boolean,
	pas: number, -- nombre de pas joués
	temps: number, -- de partie
	finie: ("victoire" | "defaite")?,
	joueurs: { [number]: Joueur }, -- présents, par UserId
	presents: number,
	vieBase: number,
	robots: { Robot },
	ennemis: { Ennemi },
	occupees: { [number]: boolean },
	prochainRobot: number,
	prochainEnnemi: number,
	vague: number, -- dernière vague lancée, 0 avant la première
	vagueFinie: number, -- vagues réussies d'affilée depuis la première
	sorties: { { quand: number, robot: string, boss: boolean } }, -- ennemis de la vague pas encore sortis, dans l'ordre
	restants: { [number]: number }, -- par vague : ennemis pas encore détruits ni arrivés
	prochaine: number?, -- départ de la vague suivante ; nil pendant qu'une vague sort, et après la dernière
	evenements: { Evenement },
}

export type Refus = ReglesTowerDefense.RefusPose | "partie_finie" | "palier_max"

local Moteur = {}

local function annoncer(p: Partie, e: Evenement)
	table.insert(p.evenements, e)
end

-- Vagues ---------------------------------------------------------------------------------------------------------------

--- Les groupes de cette vague (au-delà de la 15e, en infini : ceux de la carte, plus nombreux à chaque cycle).
function Moteur.groupes(carte: number, vague: number): { Reglages.GroupeTD }
	local cycle = (vague - 1) // VAGUES
	local groupes: { Reglages.GroupeTD } = {}
	for _, g in TD.cartes[carte].vagues[(vague - 1) % VAGUES + 1].groupes do
		local copie = table.clone(g)
		if not g.boss then
			local facteur = 1 + TD.infini.nombreParCycle * cycle
			copie.nombre = math.floor(g.nombre * facteur)
			copie.ecart = g.ecart / facteur -- la vague ne dure pas plus longtemps
		end
		table.insert(groupes, copie)
	end
	return groupes
end

--- Fait sortir un ennemi de la vague en cours à l'entrée du chemin.
function Moteur.ajouterEnnemi(p: Partie, robot: string, boss: boolean): Ennemi
	local carte = TD.cartes[p.carte]
	local role: Reglages.Role = COMBAT.robots[robot].role
	local fiche = TD.ennemis[role]
	local vie = fiche.vie
		* carte.facteurVie
		* carte.vieParVague ^ math.max(0, p.vague - 1)
		* TD.coop.vie[math.max(1, p.presents)]
	local vitesse, degats, energie, attaque = fiche.vitesse, fiche.degats, fiche.energie, fiche.attaque
	attaque *= carte.facteurAttaque
	if boss then
		vie *= TD.boss.vie
		vitesse *= TD.boss.vitesse
		degats *= TD.boss.degats
		energie *= TD.boss.energie
		attaque *= TD.boss.attaque
	end
	vie = math.floor(vie + 0.5)
	p.prochainEnnemi += 1
	local depart = ReglesTowerDefense.pointChemin(p.carte, 0)
	local e: Ennemi = {
		id = p.prochainEnnemi,
		robot = robot,
		boss = boss,
		vague = p.vague,
		vie = vie,
		vieMax = vie,
		vitesse = vitesse,
		degats = degats,
		energie = energie,
		attaque = attaque,
		mouvement = { temps = p.temps, distance = 0, vitesse = vitesse },
		distance = 0,
		x = depart.x,
		z = depart.z,
		ralenti = { valeur = 0, jusqua = 0, annonce = 0 },
		affaibli = { valeur = 0, jusqua = 0, annonce = 0 },
		bloqueJusqua = 0,
		bloquePar = nil,
		libreJusqua = 0,
		prochainCoup = 0,
	}
	table.insert(p.ennemis, e)
	annoncer(
		p,
		{ genre = "ennemi", id = e.id, robot = robot, boss = boss, vie = vie, mouvement = table.clone(e.mouvement) }
	)
	return e
end

local function lancerVague(p: Partie)
	p.vague += 1
	p.prochaine = nil
	local nombre, boss = 0, false
	for _, g in Moteur.groupes(p.carte, p.vague) do
		for rang = 0, g.nombre - 1 do
			table.insert(p.sorties, { quand = p.temps + g.delai + rang * g.ecart, robot = g.robot, boss = g.boss })
		end
		nombre += g.nombre
		boss = boss or g.boss
	end
	table.sort(p.sorties, function(a, b)
		if a.quand ~= b.quand then
			return a.quand < b.quand
		end
		return a.robot < b.robot -- ordre fixe : la partie est déterministe
	end)
	p.restants[p.vague] = nombre
	for _, j in p.joueurs do
		j.appel = false
	end
	annoncer(p, { genre = "vague", numero = p.vague, boss = boss })
end

local function sortir(p: Partie)
	if #p.sorties == 0 then
		return
	end
	while p.sorties[1] and p.sorties[1].quand <= p.temps + 1e-6 do
		local s = table.remove(p.sorties, 1) :: any
		Moteur.ajouterEnnemi(p, s.robot, s.boss)
	end
	if #p.sorties == 0 and (p.infini or p.vague < VAGUES) then
		p.prochaine = p.temps + TD.entreVagues
		annoncer(p, { genre = "pause", numero = p.vague + 1, depart = p.prochaine :: number })
	end
end

-- Un ennemi a quitté le terrain (détruit ou arrivé) : sa vague est peut-être réussie, la carte peut-être finie.
local function retirer(p: Partie, e: Ennemi, detruit: boolean)
	annoncer(p, { genre = "ennemiRetire", id = e.id, detruit = detruit })
	local reste = p.restants[e.vague]
	if reste then
		p.restants[e.vague] = reste - 1
	end
	if detruit then
		local part = TD.coop.energie[math.max(1, p.presents)]
		for _, j in p.joueurs do
			j.energie += e.energie * part
		end
	end
end

local function compterVagues(p: Partie)
	while p.restants[p.vagueFinie + 1] == 0 and (p.vagueFinie + 1 < p.vague or #p.sorties == 0) do
		p.vagueFinie += 1
		p.restants[p.vagueFinie] = nil
	end
	if not p.infini and p.vagueFinie >= VAGUES then
		p.finie = "victoire"
	end
end

-- Ennemis --------------------------------------------------------------------------------------------------------------

local function blesserRobot(p: Partie, r: Robot, degats: number)
	r.vie = math.max(0, r.vie - degats)
	r.touche = true
	if r.vie == 0 then
		r.panneJusqua = p.temps + TD.dureePanne
		for _, e in p.ennemis do
			if e.bloquePar == r then
				e.bloquePar, e.bloqueJusqua = nil, p.temps
			end
		end
	end
end

-- Avance les ennemis jusqu'à p.temps ; ceux qui arrivent blessent la base.
local function deplacer(p: Partie)
	local longueur = ReglesTowerDefense.longueurChemin(p.carte)
	local gardes: { Ennemi } = {}
	for _, e in p.ennemis do
		local m = e.mouvement
		e.distance = math.min(m.distance + m.vitesse * math.max(0, p.temps - m.temps), longueur)
		if e.vie <= 0 then
			retirer(p, e, true)
		elseif e.distance >= longueur then
			p.vieBase = math.max(0, p.vieBase - e.degats)
			annoncer(p, { genre = "base", vie = p.vieBase })
			retirer(p, e, false)
			if p.vieBase == 0 then
				p.finie = "defaite"
			end
		else
			table.insert(gardes, e)
		end
	end
	p.ennemis = gardes
	for _, e in gardes do
		local point = ReglesTowerDefense.pointChemin(p.carte, e.distance)
		e.x, e.z = point.x, point.z
		local tank = e.bloquePar
		if tank then
			if e.bloqueJusqua <= p.temps + 1e-6 then
				e.bloquePar = nil
			elseif p.temps + 1e-6 >= e.prochainCoup then
				e.prochainCoup += 1
				blesserRobot(p, tank, e.attaque)
			end
		end
	end
	for _, r in p.robots do
		if r.touche then
			r.touche = false
			annoncer(p, { genre = "vieRobot", id = r.id, vie = r.vie, panne = r.panneJusqua ~= nil })
		end
	end
end

-- Nouvelle vitesse de chaque ennemi d'après ses effets ; annoncée seulement si elle change.
local function regulerVitesses(p: Partie)
	for _, e in p.ennemis do
		local vitesse = e.vitesse
		if e.bloqueJusqua > p.temps + 1e-6 then
			vitesse = 0
		elseif e.ralenti.jusqua > p.temps + 1e-6 then
			vitesse *= 1 - e.ralenti.valeur
		end
		if vitesse ~= e.mouvement.vitesse then
			e.mouvement = { temps = p.temps, distance = e.distance, vitesse = vitesse }
			annoncer(p, { genre = "mouvement", id = e.id, mouvement = table.clone(e.mouvement) })
		end
	end
end

-- Robots ---------------------------------------------------------------------------------------------------------------

local function palierDe(r: Robot): Reglages.PalierTD?
	return if r.palier > 0 then TD.paliers[r.palier] else nil
end

-- Statistiques d'après le palier et les rangs ; la vie gagnée par un palier s'ajoute à la vie restante (sauf en panne).
local function calculer(r: Robot)
	local fiche, palier = TD.roles[r.role], palierDe(r)
	local facteur = if palier then palier.puissance else 1
	r.puissance = fiche.puissance * facteur * (1 + COMBAT.amelioration.bonus * r.rangs.base)
	r.periode = fiche.periode / (1 + TD.cadenceParRang * r.rangs.passive)
	r.portee = ReglesTowerDefense.portee(r.robot, r.palier)
	local vieMax = math.floor(r.vieDeBase * facteur + 0.5)
	if not r.panneJusqua then
		r.vie += vieMax - r.vieMax
	end
	r.vieMax = vieMax
end

local function aPortee(r: Robot, x: number, z: number): boolean
	return (r.x - x) ^ 2 + (r.z - z) ^ 2 <= r.portee ^ 2
end

-- Ennemis vivants à portée, le plus avancé d'abord.
local function visibles(p: Partie, r: Robot): { Ennemi }
	local liste: { Ennemi } = {}
	for _, e in p.ennemis do
		if e.vie > 0 and aPortee(r, e.x, e.z) then
			table.insert(liste, e)
		end
	end
	table.sort(liste, function(a, b)
		if a.distance ~= b.distance then
			return a.distance > b.distance
		end
		return a.id < b.id
	end)
	return liste
end

local function force(p: Partie, r: Robot): number
	return r.attaque * (if r.renforce.jusqua > p.temps then 1 + r.renforce.valeur else 1)
end

local function cibleEnnemi(e: Ennemi, effet: ReglesTowerDefense.EffetTD?, jusqua: number?): Cible
	return { genre = "ennemi", id = e.id, vie = e.vie, effet = effet, jusqua = jusqua }
end

local function blesser(p: Partie, e: Ennemi, degats: number)
	local facteur = if e.affaibli.jusqua > p.temps then 1 + e.affaibli.valeur else 1
	e.vie = math.max(0, e.vie - math.max(1, math.floor(degats * facteur + 0.5)))
end

-- Pose un effet : le plus fort des deux compte tant qu'il dure ; rend true s'il est nouveau ou prolongé.
local function poserEffet(p: Partie, effet: Effet, valeur: number, duree: number): boolean
	if effet.jusqua > p.temps and effet.valeur > valeur then
		return false
	end
	effet.valeur, effet.jusqua = valeur, p.temps + duree
	return true
end

-- Débit : ajoute la cible d'un effet en cours si le client ne le montre pas, ou cesserait de le montrer avant la prochaine
-- action de ce robot, et s'il y a moins de `max` cibles ; sinon une action suivante l'enverra.
local function ajouterEffet(p: Partie, r: Robot, cibles: { Cible }, max: number, effet: Effet, cible: Cible)
	if #cibles < max and effet.annonce - p.temps < r.periode then
		effet.annonce = effet.jusqua
		cible.jusqua = effet.jusqua
		table.insert(cibles, cible)
	end
end

-- Bloque un ennemi (un boss : moitié moins longtemps). par : le tank qui prendra ses coups.
local function bloquer(p: Partie, e: Ennemi, duree: number, par: Robot?): boolean
	if e.vie <= 0 or e.libreJusqua > p.temps + 1e-6 then
		return false
	end
	local d = if e.boss then duree / 2 else duree
	e.bloqueJusqua = p.temps + d
	e.libreJusqua = e.bloqueJusqua + TD.immunite
	e.bloquePar, e.prochainCoup = par, p.temps + 0.5
	return true
end

local function cibleBase(p: Partie): Cible
	return { genre = "base", id = 0, vie = p.vieBase }
end

local function reparerBase(p: Partie, soin: number): boolean
	if p.vieBase >= TD.vieBase then
		return false
	end
	p.vieBase = math.min(TD.vieBase, p.vieBase + soin)
	annoncer(p, { genre = "base", vie = p.vieBase })
	return true
end

local function reparerRobot(r: Robot, soin: number)
	r.vie = math.min(r.vieMax, r.vie + math.floor(soin + 0.5))
end

-- Le tank blessé (pas en panne) à portée qui a la plus petite part de vie.
local function plusBlesse(p: Partie, r: Robot): Robot?
	local choisi: Robot? = nil
	for _, autre in p.robots do
		if
			autre.role == "tank"
			and not autre.panneJusqua
			and autre.vie < autre.vieMax
			and aPortee(r, autre.x, autre.z)
		then
			if not choisi or autre.vie / autre.vieMax < choisi.vie / choisi.vieMax then
				choisi = autre
			end
		end
	end
	return choisi
end

-- L'action de base de chaque rôle ; rend les cibles à envoyer, au plus CIBLES_MAX, celles dont la vie change d'abord
-- (vide : rien à faire, le robot attend).
local function agir(p: Partie, r: Robot): { Cible }
	local fiche: Reglages.RoleTD, vus = TD.roles[r.role], visibles(p, r)
	local cibles: { Cible } = {}
	local palier = palierDe(r)
	local effet = if palier then palier.effet else 1
	local premier = vus[1]
	local frappe = force(p, r) * r.puissance
	if r.role == "attaquant" then
		if premier then
			blesser(p, premier, frappe)
			table.insert(cibles, cibleEnnemi(premier))
		end
	elseif r.role == "tank" then
		local blocage = fiche.blocage :: any
		local tenus, bloques = 0, if palier then palier.bloques else 0
		for _, e in vus do
			tenus += if e.bloquePar == r then 1 else 0
		end
		for rang, e in vus do
			if rang == 1 then
				blesser(p, e, frappe)
			end
			if tenus < blocage.nombre + bloques and bloquer(p, e, blocage.duree, r) then
				tenus += 1
				if #cibles < CIBLES_MAX then
					table.insert(cibles, cibleEnnemi(e, "bloque", e.bloqueJusqua))
				end
			elseif poserEffet(p, e.ralenti, blocage.ralenti * effet, TD.dureeEffet) then
				ajouterEffet(p, r, cibles, CIBLES_MAX, e.ralenti, cibleEnnemi(e, "ralenti"))
			end
			if rang == 1 and #cibles == 0 then
				table.insert(cibles, cibleEnnemi(e))
			end
		end
	elseif r.role == "soigneur" then
		if premier then
			blesser(p, premier, frappe * (fiche.tir :: any))
			table.insert(cibles, cibleEnnemi(premier))
		end
		local tank = plusBlesse(p, r)
		if tank then
			reparerRobot(tank, frappe)
			table.insert(cibles, { genre = "robot", id = tank.id, vie = tank.vie })
		end
		if reparerBase(p, (fiche.soinBase :: any) * r.puissance / fiche.puissance) then
			table.insert(cibles, cibleBase(p))
		end
	else
		if not premier then
			return cibles -- un soutien ne travaille qu'avec des ennemis en vue
		end
		blesser(p, premier, frappe)
		for _, e in vus do
			poserEffet(p, e.affaibli, (fiche.affaiblissement :: any) * effet, TD.dureeEffet)
		end
		table.insert(cibles, cibleEnnemi(premier, "affaibli", premier.affaibli.jusqua))
		premier.affaibli.annonce = premier.affaibli.jusqua
		-- Les places restantes : la moitié aux robots d'abord, pour que leur renfort se voie même face à une foule.
		local function ajouterEnnemis(max: number)
			for _, e in vus do
				ajouterEffet(p, r, cibles, max, e.affaibli, cibleEnnemi(e, "affaibli"))
			end
		end
		ajouterEnnemis(CIBLES_MAX // 2)
		for _, autre in p.robots do
			if
				autre ~= r
				and aPortee(r, autre.x, autre.z)
				and poserEffet(p, autre.renforce, (fiche.renfort :: any) * effet, TD.dureeEffet)
			then
				local cible: Cible = { genre = "robot", id = autre.id, vie = autre.vie, effet = "renforce" }
				ajouterEffet(p, r, cibles, CIBLES_MAX, autre.renforce, cible)
			end
		end
		ajouterEnnemis(CIBLES_MAX)
	end
	return cibles
end

-- La spéciale de combat du robot, traduite pour le terrain. « ennemi » : le plus avancé à portée ; « ennemis » : tous
-- ceux à portée ; « allie » : le robot voisin le plus renforcé (attaquant d'abord) ; « allies », « soi » : les robots à
-- portée. Un tour de combat vaut secondesParTour s. Effets :
--   degats, brulure (tout de suite), detonation : dégâts ; etourdi, provocation : bloque ; vulnerable, affaibli : affaiblit ;
--   renforce : renforce ; soin, bouclier, protege, regeneration : répare les tanks à portée et la base ; relever : sort de
--   panne les tanks à portée ; purifier : rien.
--- Rend false (rien n'est joué) s'il n'y a aucun ennemi à portée.
function Moteur.jouerSpeciale(p: Partie, r: Robot): boolean
	local vus = visibles(p, r)
	if #vus == 0 then
		return false
	end
	local fiche = COMBAT.robots[r.robot].speciale
	local coefficient = (TD.speciales[r.robot] or 1) * (1 + COMBAT.amelioration.bonus * r.rangs.speciale)
	local frappe = force(p, r) * TD.paliers[3].puissance * TD.puissanceSpeciale * coefficient
	local ennemis: { Ennemi } = if fiche.cible == "ennemi" then { vus[1] } else vus

	local allies: { Robot } = {}
	for _, autre in p.robots do
		if aPortee(r, autre.x, autre.z) then
			table.insert(allies, autre)
		end
	end
	if fiche.cible == "allie" then
		table.sort(allies, function(a, b)
			local ra = (if a.role == "attaquant" then 10 else 0) + a.palier - (if a == r then 20 else 0)
			local rb = (if b.role == "attaquant" then 10 else 0) + b.palier - (if b == r then 20 else 0)
			if ra ~= rb then
				return ra > rb
			end
			return a.id < b.id
		end)
		allies = { allies[1] }
	end

	local blesses: { [number]: boolean } = {}
	local parEnnemi: { [number]: Cible } = {}
	local parRobot: { [number]: Cible } = {}
	local soin = 0
	for _, effet in fiche.effets do
		local puissance = effet.puissance or 0
		if effet.genre == "degats" or effet.genre == "detonation" or effet.statut == "brulure" then
			local part = if effet.genre == "degats"
				then puissance
				elseif effet.genre == "detonation" then puissance * TD.partDetonation
				else (effet.valeur or 0) * (effet.tours or 0)
			for _, e in ennemis do
				local bonus = effet.bonus
				local facteur = 1
				if
					bonus
					and (
						(bonus.sousVie and e.vie < e.vieMax * bonus.sousVie)
						or (bonus.statut and e.affaibli.jusqua > p.temps)
					)
				then
					facteur += bonus.valeur
				end
				blesser(p, e, frappe * part * facteur)
				blesses[e.id] = true
				parEnnemi[e.id] = parEnnemi[e.id] or cibleEnnemi(e)
			end
		elseif effet.statut == "etourdi" or effet.statut == "provocation" then
			local vises: { Ennemi } = if effet.statut == "etourdi" then ennemis else vus
			for _, e in vises do
				if bloquer(p, e, TD.blocageSpeciale * coefficient, if r.role == "tank" then r else nil) then
					parEnnemi[e.id] = cibleEnnemi(e, "bloque", e.bloqueJusqua)
				end
			end
		elseif effet.statut == "vulnerable" or effet.statut == "affaibli" then
			for _, e in ennemis do
				if
					poserEffet(
						p,
						e.affaibli,
						(effet.valeur or 0) * coefficient,
						(effet.tours or 1) * TD.secondesParTour
					)
				then
					parEnnemi[e.id] = cibleEnnemi(e, "affaibli", e.affaibli.jusqua)
				end
			end
		elseif effet.statut == "renforce" then
			for _, a in allies do
				if
					poserEffet(
						p,
						a.renforce,
						(effet.valeur or 0) * coefficient,
						(effet.tours or 1) * TD.secondesParTour
					)
				then
					parRobot[a.id] =
						{ genre = "robot", id = a.id, vie = a.vie, effet = "renforce", jusqua = a.renforce.jusqua }
				end
			end
		elseif effet.genre == "relever" then
			for _, a in allies do
				if a.panneJusqua then
					a.panneJusqua = nil
					a.vie = math.floor(a.vieMax * puissance + 0.5)
					annoncer(p, { genre = "vieRobot", id = a.id, vie = a.vie, panne = false })
					parRobot[a.id] = { genre = "robot", id = a.id, vie = a.vie }
				end
			end
		elseif effet.genre ~= "purifier" then -- soin, bouclier, protege, regeneration
			soin += if effet.genre == "statut" then (effet.valeur or 0) * (effet.tours or 1) else puissance
		end
	end

	local cibles: { Cible } = {}
	local vies: { number } = {}
	for _, e in vus do
		local c = parEnnemi[e.id]
		if c and #cibles < CIBLES_MAX then
			c.vie = e.vie
			table.insert(cibles, c)
			if c.effet == "affaibli" then
				e.affaibli.annonce = e.affaibli.jusqua
			end
		elseif blesses[e.id] then
			table.insert(vies, e.id)
			table.insert(vies, e.vie)
		end
	end
	for _, a in allies do
		local repare = soin > 0 and a.role == "tank" and not a.panneJusqua and a.vie < a.vieMax
		if repare then
			reparerRobot(a, frappe * soin)
			parRobot[a.id] = parRobot[a.id] or { genre = "robot", id = a.id, vie = a.vie }
		end
		local c = parRobot[a.id]
		if c and #cibles < CIBLES_MAX then
			c.vie = a.vie
			table.insert(cibles, c)
			if c.effet == "renforce" then
				a.renforce.annonce = a.renforce.jusqua
			end
		elseif repare then
			annoncer(p, { genre = "vieRobot", id = a.id, vie = a.vie, panne = false })
		end
	end
	if soin > 0 and reparerBase(p, soin * TD.soinBaseSpeciale * coefficient) and #cibles < CIBLES_MAX then
		table.insert(cibles, cibleBase(p)) -- sinon sa vie est déjà partie avec « base »
	end
	annoncer(p, {
		genre = "action",
		robot = r.id,
		capacite = "speciale",
		cibles = cibles,
		vies = if #vies > 0 then vies else nil,
	})
	return true
end

local function jouerRobots(p: Partie)
	for _, r in p.robots do
		local panne = r.panneJusqua
		if panne then
			if p.temps + 1e-6 < panne then
				continue
			end
			r.panneJusqua = nil
			r.vie = math.floor(r.vieMax / 2)
			annoncer(p, { genre = "vieRobot", id = r.id, vie = r.vie, panne = false })
		end
		local palier = palierDe(r)
		if palier and palier.speciale and p.temps + 1e-6 >= r.speciale and Moteur.jouerSpeciale(p, r) then
			r.speciale = p.temps + (COMBAT.robots[r.robot].speciale.recharge or 1) * TD.secondesParTour
		end
		if p.temps + 1e-6 >= r.prochaine then
			local cibles = agir(p, r)
			if #cibles > 0 then
				r.prochaine = p.temps + r.periode
				annoncer(p, { genre = "action", robot = r.id, capacite = "base", cibles = cibles })
			end
		end
	end
end

-- Partie ---------------------------------------------------------------------------------------------------------------

--- Une partie neuve. joueurs : demandes déjà validées (ReglesTowerDefense.refusEntree).
function Moteur.creer(carte: number, infini: boolean, joueurs: { EntreeJoueur }): Partie
	local p: Partie = {
		carte = carte,
		infini = infini,
		pas = 0,
		temps = 0,
		finie = nil,
		joueurs = {},
		presents = #joueurs,
		vieBase = TD.vieBase,
		robots = {},
		ennemis = {},
		occupees = {},
		prochainRobot = 0,
		prochainEnnemi = 0,
		vague = 0,
		vagueFinie = 0,
		sorties = {},
		restants = {},
		prochaine = TD.delaiPremiereVague,
		evenements = {},
	}
	for _, j in joueurs do
		p.joueurs[j.id] = {
			id = j.id,
			equipe = j.equipe,
			combat = j.combat,
			energie = TD.energieDepart,
			annoncee = TD.energieDepart,
			appel = false,
		}
	end
	return p
end

--- Avance d'un pas (Reglages.TOWER_DEFENSE.pas). Sans effet sur une partie finie.
function Moteur.avancer(p: Partie)
	if p.finie then
		return
	end
	p.pas += 1
	p.temps = p.pas * TD.pas
	if p.prochaine and p.temps + 1e-6 >= p.prochaine then
		lancerVague(p)
	end
	deplacer(p)
	sortir(p)
	if p.finie then
		return
	end
	compterVagues(p)
	if p.finie then
		return
	end
	jouerRobots(p)
	-- Ceux que ce pas vient de détruire partent tout de suite.
	local gardes: { Ennemi } = {}
	for _, e in p.ennemis do
		if e.vie <= 0 then
			retirer(p, e, true)
		else
			table.insert(gardes, e)
		end
	end
	p.ennemis = gardes
	compterVagues(p)
	regulerVitesses(p)
end

--- Les événements produits depuis le dernier appel, dans l'ordre (sans l'énergie : energieChangee).
function Moteur.vider(p: Partie): { Evenement }
	local evenements = p.evenements
	p.evenements = {}
	return evenements
end

--- L'énergie de ce joueur (arrondie vers le bas) si elle a changé depuis le dernier appel, sinon nil.
function Moteur.energieChangee(p: Partie, id: number): number?
	local j = p.joueurs[id]
	if not j then
		return nil
	end
	local energie = math.floor(j.energie + 1e-6)
	if energie == j.annoncee then
		return nil
	end
	j.annoncee = energie
	return energie
end

--- Pose un robot ; rend la raison du refus, ou nil. Accepte n'importe quoi.
function Moteur.poser(p: Partie, id: number, robot: unknown, colonne: unknown, rangee: unknown): Refus?
	local j = p.joueurs[id]
	if p.finie or not j then
		return "partie_finie"
	end
	local refus: Refus? = ReglesTowerDefense.refusPose(
		{ carte = p.carte, equipe = j.equipe, energie = j.energie, occupees = p.occupees },
		robot,
		colonne,
		rangee
	)
	if refus then
		return refus
	end
	local nom, c, l = robot :: string, colonne :: number, rangee :: number
	local cout, centre = ReglesTowerDefense.coutPose(nom), ReglesTowerDefense.centreCase(c, l)
	local progression = ProgressionCombat.progression(j.combat, nom)
	local stats = ProgressionCombat.statistiques(nom, progression.niveau)
	j.energie -= cout
	p.occupees[ReglesTowerDefense.cleCase(c, l)] = true
	p.prochainRobot += 1
	local r: Robot = {
		id = p.prochainRobot,
		robot = nom,
		role = COMBAT.robots[nom].role,
		proprietaire = id,
		colonne = c,
		rangee = l,
		x = centre.x,
		z = centre.z,
		palier = 0,
		depense = cout,
		attaque = stats.attaque,
		puissance = 0,
		portee = 0,
		periode = 1,
		rangs = progression.rangs,
		vieDeBase = stats.vie,
		vie = 0,
		vieMax = 0,
		prochaine = 0,
		speciale = 0,
		panneJusqua = nil,
		renforce = { valeur = 0, jusqua = 0, annonce = 0 },
		touche = false,
	}
	calculer(r)
	table.insert(p.robots, r)
	annoncer(p, {
		genre = "robot",
		id = r.id,
		robot = nom,
		proprietaire = id,
		colonne = c,
		rangee = l,
		vie = r.vie,
	})
	return nil
end

local function robotDe(p: Partie, id: number, numero: unknown): (Robot?, number)
	for rang, r in p.robots do
		if r.id == numero and r.proprietaire == id then
			return r, rang
		end
	end
	return nil, 0
end

--- Passe un robot au palier suivant ; rend la raison du refus, ou nil.
function Moteur.renforcer(p: Partie, id: number, numero: unknown): Refus?
	local j = p.joueurs[id]
	if p.finie or not j then
		return "partie_finie"
	end
	local r = robotDe(p, id, numero)
	if not r then
		return "robot_invalide"
	end
	local cout = ReglesTowerDefense.coutRenfort(r.robot, r.palier)
	if not cout then
		return "palier_max"
	elseif not (j.energie >= cout) then
		return "energie"
	end
	j.energie -= cout
	r.depense += cout
	r.palier += 1
	calculer(r)
	if TD.paliers[r.palier].speciale then
		r.speciale = p.temps + TD.secondesParTour
	end
	annoncer(p, { genre = "palier", id = r.id, palier = r.palier, vie = r.vie, vieMax = r.vieMax })
	if r.role == "tank" then
		annoncer(p, { genre = "vieRobot", id = r.id, vie = r.vie, panne = r.panneJusqua ~= nil })
	end
	return nil
end

--- Vend un robot ; rend la raison du refus, ou nil.
function Moteur.vendre(p: Partie, id: number, numero: unknown): Refus?
	local j = p.joueurs[id]
	if p.finie or not j then
		return "partie_finie"
	end
	local r, rang = robotDe(p, id, numero)
	if not r then
		return "robot_invalide"
	end
	table.remove(p.robots, rang)
	p.occupees[ReglesTowerDefense.cleCase(r.colonne, r.rangee)] = nil
	j.energie += ReglesTowerDefense.revente(r.depense)
	for _, e in p.ennemis do
		if e.bloquePar == r then
			e.bloquePar, e.bloqueJusqua = nil, p.temps
		end
	end
	annoncer(p, { genre = "robotRetire", id = r.id })
	return nil
end

-- Voix pour la vague suivante : elle part au prochain pas quand plus de la moitié des présents l'ont demandée.
local function compterVoix(p: Partie)
	if not p.prochaine then
		return
	end
	local voix, requis = 0, p.presents // 2 + 1
	for _, j in p.joueurs do
		voix += if j.appel then 1 else 0
	end
	if voix == 0 then
		return
	end
	annoncer(p, { genre = "appels", appels = voix, requis = requis })
	if voix >= requis then
		p.prochaine = p.temps
	end
end

--- Un joueur demande la vague suivante ; false si ce n'est pas le moment ou s'il l'a déjà fait.
function Moteur.appeler(p: Partie, id: number): boolean
	local j = p.joueurs[id]
	if p.finie or not j or not p.prochaine or j.appel then
		return false
	end
	j.appel = true
	compterVoix(p)
	return true
end

--- Un joueur quitte la partie : ses robots restent. Sans effet s'il n'y est pas.
function Moteur.partir(p: Partie, id: number)
	if not p.joueurs[id] then
		return
	end
	p.joueurs[id] = nil
	p.presents -= 1
	if p.presents > 0 then
		annoncer(p, { genre = "depart", userId = id })
		compterVoix(p)
	end
end

return Moteur
