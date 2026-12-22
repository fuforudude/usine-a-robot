-- Une tranche des simulations d'équilibrage du tower defense, lancée par outils/equilibrage/tower-defense.mjs (qui en
-- lance plusieurs à la fois et additionne). Écrit une ligne « cle<TAB>somme<TAB>nombre<TAB>somme des carrés » par mesure.
--   lune run outils/equilibrage/tower-defense.luau <mesure> <tranche>
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")

-- `game` et `require` minimaux : chaque module est représenté par son chemin.
local function dossier(chemin)
	return setmetatable({}, {
		__index = function(_, nom)
			return chemin .. nom .. ".luau"
		end,
	})
end
local jeu = {
	GetService = function()
		return { Partage = dossier("src/partage/"), Serveur = dossier("src/serveur/") }
	end,
}
local cache = {}
local function charger(chemin)
	if cache[chemin] == nil then
		local env = setmetatable({ game = jeu, require = charger }, { __index = _G })
		cache[chemin] = luau.load(fs.readFile(chemin), { debugName = chemin, environment = env })()
	end
	return cache[chemin]
end

local Reglages = charger("src/partage/Reglages.luau")
local Joueur = charger("outils/equilibrage/JoueurTowerDefense.luau")
local ROBOTS = Reglages.COMBAT.robots

local mesure, tranche = process.args[1], tonumber(process.args[2])
local totaux = {}
local function noter(cle, valeur)
	local t = totaux[cle] or { 0, 0, 0 }
	t[1] += valeur
	t[2] += 1
	t[3] += valeur ^ 2
	totaux[cle] = t
end

local graine = tranche * 7919 + 17
local hasard = Joueur.hasard(graine)
local tous = Joueur.robots()

if mesure == "reussite" then
	-- Taux de réussite, vagues et durée par carte et par niveau, rangs 0 puis rangs 3.
	for carte = 1, 3 do
		for _, niveau in { 1, 2, 3, 4, 5, 6, 7, 8, 10 } do
			for essai = 1, 3 do
				local equipe = Joueur.equipe(hasard, tous, 5, true)
				local r = Joueur.jouer({
					carte = carte,
					equipes = { equipe },
					niveau = niveau,
					rangs = niveau // 2,
					graine = graine + essai * 101 + niveau,
				})
				local cle = `carte{carte} niv{niveau < 10 and "0" or ""}{niveau}`
				noter(`{cle} reussite`, if r.finie == "victoire" then 1 else 0)
				noter(`{cle} vagues`, r.vagues)
				if r.finie == "victoire" then
					noter(`{cle} duree`, r.duree)
				end
			end
		end
	end
elseif mesure == "robots" then
	-- Vagues tenues en infini par des équipes tirées au sort : moyenne de chaque robot et selon les rôles présents.
	for essai = 1, 10 do
		local equipe = Joueur.equipe(hasard, tous, 5, false)
		local r = Joueur.jouer({ carte = 1, infini = true, equipes = { equipe }, niveau = 5, graine = graine + essai })
		noter("robots tous", r.vagues)
		local roles = {}
		for _, robot in equipe do
			noter(`robots {ROBOTS[robot].role} {robot}`, r.vagues)
			roles[ROBOTS[robot].role] = true
		end
		for role in Reglages.TOWER_DEFENSE.roles do
			noter(`roles {role} {roles[role] and "avec" or "sans"}`, r.vagues)
		end
	end
elseif mesure == "poids" then
	-- Une équipe d'un robot par rôle : vagues tenues en infini selon la part donnée à un rôle, les autres inchangés.
	for role in Reglages.TOWER_DEFENSE.roles do
		for _, part in { 0, 1, 2, 4 } do
			local poids = { attaquant = 5, tank = 2, soutien = 2, soigneur = 1 }
			poids[role] = part
			for essai = 1, 2 do
				local r = Joueur.jouer({
					carte = 1,
					infini = true,
					equipes = { Joueur.equipe(hasard, tous, 4, true) },
					niveau = 5,
					rangs = 2,
					graine = graine + essai,
					poids = poids,
				})
				noter(`poids {role} {part}`, r.vagues)
			end
		end
	end
elseif mesure == "roles" then
	-- Ce que coûte de se priver d'un rôle : vagues tenues en infini avec les quatre moins sans lui, même équipe et même
	-- tirage, dans une ligne raisonnable (4 attaquants pour 2 de chaque autre). Carte 1 au niveau 5, carte 2 au niveau 4.
	for carte, niveau in { 5, 4 } do
		for essai = 1, 2 do
			local equipe = Joueur.equipe(hasard, tous, 4, true)
			local function tenir(prive)
				local poids = { attaquant = 4, tank = 2, soutien = 2, soigneur = 2 }
				if prive then
					poids[prive] = 0
				end
				return Joueur.jouer({
					carte = carte,
					infini = true,
					equipes = { equipe },
					niveau = niveau,
					rangs = niveau // 2,
					graine = graine + essai,
					poids = poids,
				}).vagues
			end
			local complet = tenir(nil)
			noter(`roles carte{carte} complet`, complet)
			for role in Reglages.TOWER_DEFENSE.roles do
				noter(`roles carte{carte} cout sans {role}`, complet - tenir(role))
			end
		end
	end
elseif mesure == "debutant" then
	-- Carte 1 au niveau 1 avec les seuls premiers robots du jeu.
	for nombre = 1, 5 do
		for essai = 1, 4 do
			local equipe = table.move(tous, 1, nombre, 1, {})
			local r = Joueur.jouer({ carte = 1, equipes = { equipe }, niveau = 1, graine = graine + essai })
			noter(`debutant {nombre} robot(s) reussite`, if r.finie == "victoire" then 1 else 0)
			noter(`debutant {nombre} robot(s) vagues`, r.vagues)
		end
	end
elseif mesure == "coop" then
	for joueurs = 1, 4 do
		for _, niveau in { 2, 3, 4, 5 } do
			for essai = 1, 3 do
				local equipes = {}
				for _ = 1, joueurs do
					table.insert(equipes, Joueur.equipe(hasard, tous, 5, true))
				end
				local r = Joueur.jouer({
					carte = 2,
					equipes = equipes,
					niveau = niveau,
					rangs = niveau // 2,
					graine = graine + essai,
				})
				noter(`coop{joueurs} niv{niveau} reussite`, if r.finie == "victoire" then 1 else 0)
				noter(`coop{joueurs} niv{niveau} vagues`, r.vagues)
			end
		end
	end
elseif mesure == "debit" then
	-- Ko/s d'EvenementTD par joueur (estimation : clés et textes en toutes lettres, 9 octets par nombre), en infini sur la
	-- carte 1 avec des robots au maximum. Pic : la pire tranche de 10 s. Empreinte : change si la simulation change.
	local function taille(v)
		if typeof(v) == "table" then
			local octets = 2
			for cle, valeur in v do
				octets += (if typeof(cle) == "string" then 2 + #cle else 0) + taille(valeur)
			end
			return octets
		end
		return if typeof(v) == "string" then 2 + #v elseif typeof(v) == "number" then 9 else 1
	end
	for _, joueurs in { 1, 4 } do
		local equipes = {}
		for _ = 1, joueurs do
			table.insert(equipes, Joueur.equipe(hasard, tous, 5, true))
		end
		local tranches, genres, total, cibles, empreinte = {}, {}, 0, 0, 0
		local r = Joueur.jouer({
			carte = 1,
			infini = true,
			equipes = equipes,
			niveau = 10,
			rangs = 5,
			graine = graine,
			vaguesMax = 40,
			surPas = function(p, evenements)
				for _, e in evenements do
					local octets, rang = taille(e), p.temps // 10
					total += octets
					tranches[rang] = (tranches[rang] or 0) + octets
					genres[e.genre] = (genres[e.genre] or 0) + octets
					cibles = math.max(cibles, if e.genre == "action" then #e.cibles else 0)
				end
				empreinte += p.vieBase
				for _, e in p.ennemis do
					empreinte = (empreinte * 31 + e.vie + e.distance * 7) % 1000003
				end
			end,
		})
		local pic = 0
		for _, octets in tranches do
			pic = math.max(pic, octets / 10 / 1024)
		end
		noter(`debit {joueurs} joueur(s) moyen Ko/s`, total / 1024 / r.duree)
		noter(`debit {joueurs} joueur(s) pic Ko/s`, pic)
		noter(`debit {joueurs} joueur(s) vagues`, r.vagues)
		noter(`debit {joueurs} joueur(s) cibles d'une action, max`, cibles)
		noter(`debit {joueurs} joueur(s) empreinte`, empreinte)
		for genre, octets in genres do
			noter(`debit {joueurs} joueur(s) part {genre} %`, octets / total * 100)
		end
	end
else
	error(`mesure inconnue : {mesure}`)
end

for cle, t in totaux do
	print(`{cle}\t{t[1]}\t{t[2]}\t{t[3]}`)
end
