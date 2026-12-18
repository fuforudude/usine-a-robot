-- Lance dans Lune, sans Roblox, les specs de tests/partage et tests/serveur (règles pures) et celles de
-- outils/tests/services (services du serveur, sur BancServeur ; demande « wally install »). Un mini TestEZ (describe /
-- it / expect) et un faux `game` fournissent ce que les specs attendent.
-- Usage (depuis la racine) : lune run outils/tests/lancer-specs.luau [motif] ; motif : ne lance que les specs dont le
-- chemin le contient (ex. EquilibrageCombat).
-- Code de sortie : 0 si tout passe, 1 au moindre échec ou si aucun test n'a tourné.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local roblox = require("@lune/roblox") -- Vector3 et CFrame pour les specs qui en ont besoin
local BancServeur = require("./BancServeur")

local jeu -- le faux `game`, défini plus bas

-- `require` des specs : charge un module Luau par son chemin, une seule fois.
local cache = {}
local function charger(chemin: string)
	if cache[chemin] == nil then
		-- Un module de partage peut lui aussi appeler `game:GetService("ReplicatedStorage")` et `require`.
		local env = { game = jeu, require = charger, Vector3 = roblox.Vector3, CFrame = roblox.CFrame }
		cache[chemin] =
			luau.load(fs.readFile(chemin), { debugName = chemin, environment = setmetatable(env, { __index = _G }) })()
	end
	return cache[chemin]
end

-- Faux ReplicatedStorage.Partage et ServerScriptService.Serveur : chaque module est représenté par son chemin dans
-- src/, que le `require` ci-dessus sait charger.
local function dossier(chemin: string)
	return setmetatable({}, {
		__index = function(_, nom)
			return chemin .. nom .. ".luau"
		end,
	})
end
local partage, serveur = dossier("src/partage/"), dossier("src/serveur/")
-- Textes de l'interface (module pur) : les specs lisent les vrais libellés au lieu de les recopier.
local starterPlayer = { StarterPlayerScripts = { Client = { Interface = dossier("src/client/Interface/") } } }
local faux = {
	GetService = function(_, nom)
		if nom == "RunService" then
			-- partage/Remotes distingue le serveur du client pour créer ou retrouver les RemoteEvent. Hors Roblox on
			-- n'est ni l'un ni l'autre : il se charge, mais `obtenir` ne s'y teste pas.
			return {
				IsServer = function()
					return false
				end,
				IsClient = function()
					return false
				end,
			}
		end
		if nom == "StarterPlayer" then
			return starterPlayer
		end
		if nom == "ServerScriptService" then
			return { Serveur = serveur }
		end
		assert(nom == "ReplicatedStorage", nom)
		return { Partage = partage }
	end,
}

jeu = faux

-- Résultats, et pile des `describe` en cours (pour nommer les échecs).
local reussis, echecs = 0, {}
local pile = {}

-- Sous-ensemble de l'API expect de TestEZ : to.equal, to.be.ok, never.to.be.ok.
local function expect(valeur)
	local function equal(attendu)
		if valeur ~= attendu then
			error(`attendu {tostring(attendu)}, obtenu {tostring(valeur)}`, 3)
		end
	end
	local function ok()
		if valeur == nil then
			error("valeur attendue, obtenu nil", 3)
		end
	end
	local function nonOk()
		if valeur ~= nil then
			error(`nil attendu, obtenu {tostring(valeur)}`, 3)
		end
	end
	return { to = { equal = equal, be = { ok = ok } }, never = { to = { be = { ok = nonOk } } } }
end

local function describe(nom, corps)
	table.insert(pile, nom)
	corps()
	table.remove(pile)
end

-- Un `it` qui lève une erreur est un échec ; les autres continuent.
local function it(nom, corps)
	local complet = table.concat(pile, " > ") .. " > " .. nom
	local ok, err = pcall(corps)
	if ok then
		reussis += 1
	else
		table.insert(echecs, complet .. " : " .. tostring(err))
	end
end

-- Chaque spec est chargée avec son propre environnement, puis exécutée.
local fichiers = {}
for _, dossierSpecs in { "tests/partage", "tests/serveur", "outils/tests/services" } do
	for _, fichier in fs.readDir(dossierSpecs) do
		local motif = process.args[1]
		if string.match(fichier, "%.spec%.luau$") and (motif == nil or string.find(fichier, motif, 1, true)) then
			table.insert(fichiers, dossierSpecs .. "/" .. fichier)
		end
	end
end
table.sort(fichiers)

for _, chemin in fichiers do
	local env = setmetatable({
		game = faux,
		banc = BancServeur,
		require = charger,
		Vector3 = roblox.Vector3,
		CFrame = roblox.CFrame,
		describe = describe,
		it = it,
		expect = expect,
	}, { __index = _G })
	local spec = luau.load(fs.readFile(chemin), { debugName = chemin, environment = env })()
	table.insert(pile, chemin)
	spec()
	table.remove(pile)
end

if reussis + #echecs == 0 then
	print("Aucun test n'a tourné")
	process.exit(1)
end

print(`{reussis} réussis, {#echecs} échecs`)
for _, e in echecs do
	print("  ✗ " .. e)
end
process.exit(if #echecs == 0 then 0 else 1)
