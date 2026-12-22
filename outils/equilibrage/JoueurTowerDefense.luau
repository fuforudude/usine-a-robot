-- Joueur simulé du tower defense, pour l'équilibrage (EquilibrageTowerDefense.spec et outils/equilibrage) : il joue le
-- vrai moteur, une décision par seconde. Raisonnable, pas parfait : il mélange les rôles de son équipe, place au bord du
-- chemin en tirant au sort parmi les bonnes cases, étend sa ligne au fil des vagues et renforce entre-temps. Il
-- n'appelle jamais les vagues en avance, ne vend rien et ne passe pas en x2.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local Disposition = require(ReplicatedStorage.Partage.Disposition)
local Reglages = require(ReplicatedStorage.Partage.Reglages)
local ReglesTD = require(ReplicatedStorage.Partage.ReglesTowerDefense)
local Moteur = require(ServerScriptService.Serveur.MoteurTowerDefense)

local TD, ROBOTS = Reglages.TOWER_DEFENSE, Reglages.COMBAT.robots
local CASES = Disposition.TOWER_DEFENSE.cases
-- Part de chaque rôle dans sa ligne, parmi ceux de son équipe (options.poids pour en essayer d'autres).
local POIDS = { attaquant = 5, tank = 2, soutien = 2, soigneur = 1 }

local Joueur = {}

--- Hasard déterministe (Park-Miller) : rend une fonction hasard(n) -> 1 à n.
function Joueur.hasard(graine)
	return function(n)
		graine = (graine * 16807) % 2147483647
		return graine % n + 1
	end
end

-- Par carte et par rôle : les cases posables de la meilleure à la moins bonne (longueur de chemin à portée).
local cases = {}
local function casesDe(carte, role)
	local cle = `{carte}{role}`
	if cases[cle] then
		return cases[cle]
	end
	local points = {}
	for d = 0, ReglesTD.longueurChemin(carte), 2 do
		table.insert(points, (ReglesTD.pointChemin(carte, d)))
	end
	local portee = TD.roles[role].portee
	local liste = {}
	for colonne = 1, CASES.colonnes do
		for rangee = 1, CASES.rangees do
			if ReglesTD.casePosable(carte, colonne, rangee) then
				local c, vus = ReglesTD.centreCase(colonne, rangee), 0
				for _, p in points do
					vus += if (p.x - c.x) ^ 2 + (p.z - c.z) ^ 2 <= portee ^ 2 then 1 else 0
				end
				table.insert(liste, { colonne = colonne, rangee = rangee, x = c.x, z = c.z, vus = vus })
			end
		end
	end
	table.sort(liste, function(a, b)
		if a.vus ~= b.vus then
			return a.vus > b.vus
		end
		return a.colonne * 100 + a.rangee < b.colonne * 100 + b.rangee
	end)
	cases[cle] = liste
	return liste
end

-- La case libre pour ce rôle : parmi des bonnes tirées au sort, celle qui a le plus de voisins utiles (un soutien et un
-- soigneur près des autres).
local function choisirCase(p, role, hasard)
	local liste, choix, meilleure = {}, nil, -1
	for _, c in casesDe(p.carte, role) do
		if not p.occupees[ReglesTD.cleCase(c.colonne, c.rangee)] then
			table.insert(liste, c)
			if #liste == 24 then
				break
			end
		end
	end
	if #liste == 0 then
		return nil
	end
	for _ = 1, 8 do
		local c = liste[hasard(#liste)]
		do
			local note = c.vus
			if role == "soutien" or role == "soigneur" then
				for _, r in p.robots do
					if (r.x - c.x) ^ 2 + (r.z - c.z) ^ 2 <= TD.roles[role].portee ^ 2 then
						note += if (r.role == "tank") == (role == "soigneur") then 6 else 2
					end
				end
			end
			if note > meilleure then
				choix, meilleure = c, note
			end
		end
	end
	return choix
end

local function decider(p, id, equipe, hasard, poids)
	local miens, parRole, parRobot = 0, {}, {}
	local faible = nil
	for _, r in p.robots do
		if r.proprietaire == id then
			miens += 1
			parRole[r.role] = (parRole[r.role] or 0) + 1
			parRobot[r.robot] = (parRobot[r.robot] or 0) + 1
			if r.palier < 3 then
				local note = r.palier * 10 + (if r.role == "attaquant" then 0 elseif r.role == "soigneur" then 6 else 3)
				if not faible or note < faible.note then
					faible = { robot = r, note = note }
				end
			end
		end
	end
	-- Étendre la ligne au fil des vagues, renforcer entre-temps.
	if faible and miens >= math.min(24, 4 + p.vague * 0.9) then
		Moteur.renforcer(p, id, faible.robot.id)
		return
	end
	local role, note = nil, math.huge
	for _, robot in equipe do
		local r = ROBOTS[robot].role
		local n = ((parRole[r] or 0) + 0.5) / poids[r]
		if n < note then
			role, note = r, n
		end
	end
	local robot, nombre = nil, math.huge
	for _, id_ in equipe do
		if ROBOTS[id_].role == role and (parRobot[id_] or 0) < nombre then
			robot, nombre = id_, parRobot[id_] or 0
		end
	end
	if p.joueurs[id].energie >= ReglesTD.coutPose(robot) then
		local c = choisirCase(p, role, hasard)
		if c then
			Moteur.poser(p, id, robot, c.colonne, c.rangee)
		end
	end
end

--- Joue une partie. options : carte, infini, equipes { { robot } } (une par joueur), niveau, rangs (0 à 5), graine,
--- poids, vaguesMax (infini), surPas (fonction(partie, evenements), à chaque pas). Rend { finie, vagues, duree, vieBase, partie }.
function Joueur.jouer(options)
	local hasard = Joueur.hasard(options.graine)
	local joueurs = {}
	for id, equipe in options.equipes do
		local robots = {}
		for _, robot in equipe do
			local rang = options.rangs or 0
			robots[robot] =
				{ niveau = options.niveau, xp = 0, rangs = { base = rang, speciale = rang, passive = rang } }
		end
		table.insert(joueurs, { id = id, equipe = equipe, combat = { etapeMax = 0, pieces = 0, robots = robots } })
	end
	local p = Moteur.creer(options.carte, options.infini or false, joueurs)
	local vaguesMax = options.vaguesMax or 60
	while not p.finie and p.vagueFinie < vaguesMax do
		if p.pas % 10 == 0 then
			for id, equipe in options.equipes do
				decider(p, id, equipe, hasard, options.poids or POIDS)
			end
		end
		Moteur.avancer(p)
		local evenements = Moteur.vider(p)
		if options.surPas then
			options.surPas(p, evenements)
		end
	end
	return { finie = p.finie, vagues = p.vagueFinie, duree = p.temps, vieBase = p.vieBase, partie = p }
end

--- Tous les robots du jeu, dans l'ordre du catalogue.
function Joueur.robots()
	local liste = {}
	for _, achat in Reglages.CATALOGUE do
		if ROBOTS[achat.id] then
			table.insert(liste, achat.id)
		end
	end
	return liste
end

--- Une équipe de `nombre` robots différents tirés de `parmi` ; avecChaqueRole : au moins un par rôle.
function Joueur.equipe(hasard, parmi, nombre, avecChaqueRole)
	while true do
		local equipe, vus, roles, nbRoles = {}, {}, {}, 0
		while #equipe < math.min(nombre, #parmi) do
			local robot = parmi[hasard(#parmi)]
			if not vus[robot] then
				vus[robot] = true
				table.insert(equipe, robot)
				local role = ROBOTS[robot].role
				nbRoles += if roles[role] then 0 else 1
				roles[role] = true
			end
		end
		if not avecChaqueRole or nbRoles == 4 then
			return equipe
		end
	end
end

return Joueur
