--!strict
-- Classement mondial du mode infini en solo (spec 2026-12-22-tower-defense) : un OrderedDataStore par carte (clé :
-- UserId, valeur : meilleure vague), à côté du profil. Le record qui fait foi est celui du profil : un échec ici est
-- signalé et ne coûte jamais rien au joueur. Studio n'y écrit pas : les essais ne polluent pas le vrai classement.
local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Reglages = require(ReplicatedStorage.Partage.Reglages)
local ReglesTowerDefense = require(ReplicatedStorage.Partage.ReglesTowerDefense)
local Remotes = require(ReplicatedStorage.Partage.Remotes)

local TD = Reglages.TOWER_DEFENSE
local PREFIXE = "ClassementTD_" -- suivi de l'id de la carte ; ne jamais renommer : les classements y sont
local REPRISES = { 5, 20, 60 } -- s avant de retenter une écriture en échec

local classement: ReglesTowerDefense.ClassementTD? = nil -- nil avant la première lecture réussie
local noms: { [number]: string } = {}
local signale = false

local ClassementTD = {}

local function magasin(id: string): OrderedDataStore
	return DataStoreService:GetOrderedDataStore(PREFIXE .. id)
end

local function nomDe(userId: number): string
	if not noms[userId] then
		local present = Players:GetPlayerByUserId(userId)
		if present then
			noms[userId] = present.Name
		else
			local ok, nom = pcall(function()
				return Players:GetNameFromUserIdAsync(userId)
			end)
			if not ok then
				return "Joueur" -- compte supprimé ou service en panne : redemandé à la lecture suivante
			end
			noms[userId] = nom
		end
	end
	return noms[userId]
end

local function lireCarte(id: string): { ReglesTowerDefense.LigneClassement }
	local lignes: { ReglesTowerDefense.LigneClassement } = {}
	for _, entree in magasin(id):GetSortedAsync(false, TD.classement.places):GetCurrentPage() do
		local userId = tonumber(entree.key)
		if userId and typeof(entree.value) == "number" then
			table.insert(lignes, { userId = userId, nom = nomDe(userId), vague = entree.value })
		end
	end
	return lignes
end

local function pareil(a: ReglesTowerDefense.ClassementTD, b: ReglesTowerDefense.ClassementTD): boolean
	for carte, lignes in a do
		if #lignes ~= #b[carte] then
			return false
		end
		for rang, ligne in lignes do
			local autre = b[carte][rang]
			if ligne.userId ~= autre.userId or ligne.vague ~= autre.vague or ligne.nom ~= autre.nom then
				return false
			end
		end
	end
	return true
end

-- Relit toutes les cartes ; une carte illisible garde sa liste précédente.
local function lire()
	local neuf: ReglesTowerDefense.ClassementTD = {}
	local lues = 0
	for numero, carte in TD.cartes do
		local ok, lignes = pcall(lireCarte, carte.id)
		if ok then
			lues += 1
			neuf[numero] = lignes
		else
			neuf[numero] = if classement then classement[numero] else {}
			if not signale then
				signale = true
				warn(`[ClassementTD] lecture en échec : {lignes}`)
			end
		end
	end
	if lues > 0 and not (classement and pareil(classement, neuf)) then
		classement = neuf
		Remotes.obtenir("ClassementTD"):FireAllClients(neuf)
	end
end

--- Écrit un record en arrière-plan (jamais plus bas que ce qui y est), avec quelques reprises. reussi : appelé quand il n'y
--- a plus rien à écrire ; pas appelé en cas d'abandon (TowerDefense le renvoie à l'arrivée suivante du joueur).
function ClassementTD.enregistrer(userId: number, carte: string, vague: number, reussi: () -> ())
	if RunService:IsStudio() then
		reussi()
		return
	end
	task.spawn(function()
		for essai = 1, #REPRISES + 1 do
			local ok, erreur = pcall(function()
				magasin(carte):UpdateAsync(tostring(userId), function(avant: any): any
					return if typeof(avant) == "number" and avant >= vague then nil else vague
				end)
			end)
			if ok then
				reussi()
				return
			end
			local reprise = REPRISES[essai]
			if not reprise then
				warn(`[ClassementTD] écriture de {userId} ({carte}) abandonnée : {erreur}`)
				return
			end
			task.wait(reprise)
		end
	end)
end

--- Envoie le classement à un joueur qui arrive, s'il a déjà été lu.
function ClassementTD.arriver(joueur: Player)
	if classement then
		Remotes.obtenir("ClassementTD"):FireClient(joueur, classement)
	end
end

function ClassementTD.demarrer()
	task.spawn(function()
		while true do -- aucun signal ne prévient d'un record battu sur un autre serveur
			lire()
			task.wait(TD.classement.delai)
		end
	end)
end

return ClassementTD
