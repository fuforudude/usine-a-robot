--!strict
-- Logique pure de l'interface du tower defense (spec 2026-12-22-tower-defense) : équipe, lancement, état de la partie
-- tenu à jour par les EvenementTD, actions sur un robot posé, visée au sol, salle d'attente. Rien n'est décidé ici : le
-- serveur valide tout ; ces fonctions disent seulement quoi montrer. Testé par tests/partage/VueTowerDefense.spec.luau.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Reglages = require(ReplicatedStorage.Partage.Reglages)
local ReglesTowerDefense = require(ReplicatedStorage.Partage.ReglesTowerDefense)
local VueCombat = require(ReplicatedStorage.Partage.VueCombat)

local TD = Reglages.TOWER_DEFENSE

export type Effets = { [string]: number } -- effet -> temps de partie où il cesse
export type Ennemi = {
	robot: string,
	boss: boolean,
	vie: number,
	vieMax: number,
	mouvement: ReglesTowerDefense.Mouvement,
	effets: Effets,
}
export type RobotPose = {
	robot: string,
	proprietaire: number,
	colonne: number,
	rangee: number,
	palier: number,
	vie: number,
	vieMax: number,
	panne: boolean,
	effets: Effets,
}
export type Partie = {
	moi: number, -- UserId du joueur local
	emplacement: number,
	carte: number,
	infini: boolean,
	coop: boolean,
	equipe: { string },
	presents: { [number]: boolean },
	vieBase: number,
	vieBaseMax: number,
	energie: number,
	vague: number, -- 0 avant la première
	boss: boolean,
	pause: boolean, -- la vague suivante peut être demandée
	aAppele: boolean,
	appels: number,
	requis: number,
	horloge: ReglesTowerDefense.Horloge,
	ennemis: { [number]: Ennemi },
	robots: { [number]: RobotPose },
	occupees: { [number]: boolean },
}
export type Actions = { cout: number?, possible: boolean, vente: number }
export type PointEcran = { id: number, x: number, y: number }
export type Quota = { debut: number, pris: number }

local VueTowerDefense = {}

-- Équipe et lancement --------------------------------------------------------------------------------------------------

--- L'équipe après une touche sur `robot` : retiré s'il y est, ajouté s'il reste une place. Liste neuve.
function VueTowerDefense.basculer(equipe: { string }, robot: string): { string }
	local neuve = table.clone(equipe)
	local rang = table.find(neuve, robot)
	if rang then
		table.remove(neuve, rang)
	elseif #neuve < TD.equipeMax then
		table.insert(neuve, robot)
	end
	return neuve
end

--- L'équipe proposée : la précédente sans les robots perdus ; vide, les derniers robots débloqués.
function VueTowerDefense.equipeDepart(precedente: { string }, achats: { [string]: boolean }): { string }
	local equipe: { string } = {}
	for _, robot in precedente do
		if achats[robot] and #equipe < TD.equipeMax then
			table.insert(equipe, robot)
		end
	end
	if #equipe > 0 then
		return equipe
	end
	local liste = VueCombat.debloques(achats)
	for rang = #liste, math.max(1, #liste - TD.equipeMax + 1), -1 do
		table.insert(equipe, liste[rang])
	end
	return equipe
end

function VueTowerDefense.peutLancer(
	equipe: { string },
	achats: { [string]: boolean },
	carte: ReglesTowerDefense.CarteVue?,
	infini: boolean
): boolean
	if not (carte and carte.ouverte) or (infini and not carte.infini) or #equipe < 1 or #equipe > TD.equipeMax then
		return false
	end
	for rang, robot in equipe do
		if not achats[robot] or table.find(equipe, robot) ~= rang then
			return false
		end
	end
	return true
end

-- Partie ---------------------------------------------------------------------------------------------------------------

local function majorite(presents: { [number]: boolean }): number
	local n = 0
	for _ in presents do
		n += 1
	end
	return n // 2 + 1
end

--- L'état d'une partie à son événement « debut ». moi : UserId du joueur local.
function VueTowerDefense.nouvelle(debut: any, moi: number): Partie
	local presents: { [number]: boolean } = {}
	for _, joueur in debut.joueurs do
		presents[joueur.userId] = true
	end
	return {
		moi = moi,
		emplacement = debut.emplacement,
		carte = debut.carte,
		infini = debut.infini,
		coop = debut.coop,
		equipe = debut.equipe,
		presents = presents,
		vieBase = debut.vieBase,
		vieBaseMax = debut.vieBase,
		energie = debut.energie,
		vague = 0,
		boss = false,
		pause = true,
		aAppele = false,
		appels = 0,
		requis = majorite(presents),
		horloge = debut.horloge,
		ennemis = {},
		robots = {},
		occupees = {},
	}
end

local function poserEffet(effets: Effets, effet: string?, jusqua: number?)
	if effet and jusqua then
		effets[effet] = jusqua
	end
end

--- Applique un événement à l'état (tous sauf « debut » et « fin »).
function VueTowerDefense.appliquer(partie: Partie, ev: any)
	local genre = ev.genre
	if genre == "horloge" then
		partie.horloge = ev.horloge
	elseif genre == "vague" then
		partie.vague, partie.boss = ev.numero, ev.boss
		partie.pause, partie.aAppele, partie.appels = false, false, 0
	elseif genre == "pause" then
		partie.pause, partie.aAppele, partie.appels = true, false, 0
	elseif genre == "appels" then
		partie.appels, partie.requis = ev.appels, ev.requis
	elseif genre == "depart" then
		partie.presents[ev.userId] = nil
		partie.requis = majorite(partie.presents)
	elseif genre == "ennemi" then
		partie.ennemis[ev.id] = {
			robot = ev.robot,
			boss = ev.boss,
			vie = ev.vie,
			vieMax = ev.vie,
			mouvement = ev.mouvement,
			effets = {},
		}
	elseif genre == "mouvement" then
		local ennemi = partie.ennemis[ev.id]
		if ennemi then
			ennemi.mouvement = ev.mouvement
		end
	elseif genre == "ennemiRetire" then
		partie.ennemis[ev.id] = nil
	elseif genre == "base" then
		partie.vieBase = ev.vie
	elseif genre == "robot" then
		partie.robots[ev.id] = {
			robot = ev.robot,
			proprietaire = ev.proprietaire,
			colonne = ev.colonne,
			rangee = ev.rangee,
			palier = 0,
			vie = ev.vie,
			vieMax = ev.vie,
			panne = false,
			effets = {},
		}
		partie.occupees[ReglesTowerDefense.cleCase(ev.colonne, ev.rangee)] = true
	elseif genre == "palier" then
		local robot = partie.robots[ev.id]
		if robot then
			robot.palier, robot.vie, robot.vieMax = ev.palier, ev.vie, ev.vieMax
		end
	elseif genre == "robotRetire" then
		local robot = partie.robots[ev.id]
		if robot then
			partie.occupees[ReglesTowerDefense.cleCase(robot.colonne, robot.rangee)] = nil
			partie.robots[ev.id] = nil
		end
	elseif genre == "vieRobot" then
		local robot = partie.robots[ev.id]
		if robot then
			robot.vie, robot.panne = ev.vie, ev.panne
		end
	elseif genre == "action" then
		for _, cible in ev.cibles do
			if cible.genre == "base" then
				partie.vieBase = cible.vie
			else
				local objet: any = if cible.genre == "ennemi" then partie.ennemis[cible.id] else partie.robots[cible.id]
				if objet then
					objet.vie = cible.vie
					poserEffet(objet.effets, cible.effet, cible.jusqua)
				end
			end
		end
		local vies = ev.vies or {} -- autres ennemis blessés par une spéciale : { id, vie, id, vie, ... }
		for i = 1, #vies - 1, 2 do
			local ennemi = partie.ennemis[vies[i]]
			if ennemi then
				ennemi.vie = vies[i + 1]
			end
		end
	elseif genre == "energie" then
		partie.energie = ev.energie
	end
end

function VueTowerDefense.peutAppeler(partie: Partie): boolean
	return partie.pause and not partie.aAppele
end

-- Un seul effet se montre à la fois (un anneau) : le plus gênant d'abord.
local ORDRE_EFFETS = { "bloque", "ralenti", "affaibli", "renforce" }

function VueTowerDefense.effet(effets: Effets, temps: number): string?
	for _, nom in ORDRE_EFFETS do
		if (effets[nom] or 0) > temps then
			return nom
		end
	end
	return nil
end

-- Robot posé -----------------------------------------------------------------------------------------------------------

--- Ce que propose le panneau d'un robot à soi : coût du palier suivant (nil au dernier), possible ou non, et la vente.
function VueTowerDefense.actions(robot: string, palier: number, energie: number): Actions
	local depense = ReglesTowerDefense.coutPose(robot)
	for p = 0, palier - 1 do
		depense += ReglesTowerDefense.coutRenfort(robot, p) or 0
	end
	local cout = ReglesTowerDefense.coutRenfort(robot, palier)
	return { cout = cout, possible = cout ~= nil and energie >= cout, vente = ReglesTowerDefense.revente(depense) }
end

-- Visée ----------------------------------------------------------------------------------------------------------------

--- Point (x, z) où le rayon (origine o, direction d) coupe le sol à la hauteur `sol` ; nil s'il ne descend pas vers lui.
function VueTowerDefense.pointSol(
	ox: number,
	oy: number,
	oz: number,
	dx: number,
	dy: number,
	dz: number,
	sol: number
): (number?, number?)
	if math.abs(dy) < 1e-6 then
		return nil, nil
	end
	local t = (sol - oy) / dy
	if t <= 0 then
		return nil, nil
	end
	return ox + dx * t, oz + dz * t
end

--- L'id du point le plus proche de (x, y), à `rayon` px au plus.
function VueTowerDefense.plusProche(points: { PointEcran }, x: number, y: number, rayon: number): number?
	local choix: number?, meilleure = nil, rayon
	for _, p in points do
		local distance = math.sqrt((p.x - x) ^ 2 + (p.y - y) ^ 2)
		if distance <= meilleure then
			choix, meilleure = p.id, distance
		end
	end
	return choix
end

-- Effets ---------------------------------------------------------------------------------------------------------------

--- Combien d'effets montrer sur `voulu`, avec `parSeconde` au plus par tranche d'une seconde (quota tenu à jour).
function VueTowerDefense.quota(q: Quota, maintenant: number, voulu: number, parSeconde: number): number
	if maintenant - q.debut >= 1 then
		q.debut, q.pris = maintenant, 0
	end
	local accorde = math.clamp(voulu, 0, parSeconde - q.pris)
	q.pris += accorde
	return accorde
end

-- Salle d'attente ------------------------------------------------------------------------------------------------------

function VueTowerDefense.maSalle(salles: { ReglesTowerDefense.SalleTD }, userId: number): ReglesTowerDefense.SalleTD?
	for _, salle in salles do
		for _, joueur in salle.joueurs do
			if joueur.userId == userId then
				return salle
			end
		end
	end
	return nil
end

--- Secondes entières restantes avant `depart`, jamais négatives.
function VueTowerDefense.secondes(depart: number, maintenant: number): number
	return math.max(0, math.ceil(depart - maintenant))
end

return VueTowerDefense
