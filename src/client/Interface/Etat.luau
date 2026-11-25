--!strict
-- État du jeu côté client : reçoit EtatJoueur, GainHorsLigne et Message du serveur, les garde et les redistribue aux écrans.
-- L'interface affiche ce que dit le serveur, elle ne calcule ni n'invente rien.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Partage = ReplicatedStorage:WaitForChild("Partage")
local Remotes = require(Partage:WaitForChild("Remotes") :: ModuleScript)
local Style = require(script.Parent.Style)

export type EtatJoueur = Remotes.EtatJoueur
export type Genre = Style.Genre

local GENRES: { [string]: boolean } = { info = true, succes = true, erreur = true }

local Etat = {}

local courant: EtatJoueur? = nil
local gainEnAttente: { montant: number, duree: number }? = nil
local auditeursEtat: { (EtatJoueur, boolean) -> () } = {}
local auditeursGain: { (number, number) -> () } = {}
local auditeursMessage: { (string, Genre) -> () } = {}
local connexions: { RBXScriptConnection } = {}
local fil: thread? = nil

local function nombreFini(valeur: unknown): boolean
	return typeof(valeur) == "number" and valeur == valeur and valeur ~= math.huge and valeur ~= -math.huge
end

local function ajouter<T>(liste: { T }, fonction: T): () -> ()
	table.insert(liste, fonction)
	return function()
		local rang = table.find(liste, fonction)
		if rang then
			table.remove(liste, rang)
		end
	end
end

local function recevoirEtat(recu: unknown)
	-- Le serveur est de confiance, mais une forme inattendue ne doit pas casser tout l'écran.
	if typeof(recu) ~= "table" then
		return
	end
	local brut = recu :: { [string]: unknown }
	if
		not (nombreFini(brut.argent) and nombreFini(brut.revenu) and nombreFini(brut.renaissances))
		or typeof(brut.achats) ~= "table"
	then
		return
	end
	local etat = recu :: EtatJoueur
	local premier = courant == nil
	courant = etat
	for _, fonction in table.clone(auditeursEtat) do
		fonction(etat, premier)
	end
	-- Le gain hors ligne n'est montré qu'après le premier état (les deux remotes ne sont pas ordonnés entre eux).
	if premier and gainEnAttente then
		local gain = gainEnAttente
		gainEnAttente = nil
		for _, fonction in table.clone(auditeursGain) do
			fonction(gain.montant, gain.duree)
		end
	end
end

local function recevoirGain(montant: unknown, duree: unknown)
	if not (nombreFini(montant) and nombreFini(duree)) or (montant :: number) <= 0 then
		return
	end
	if courant == nil then
		gainEnAttente = { montant = montant :: number, duree = duree :: number }
		return
	end
	for _, fonction in table.clone(auditeursGain) do
		fonction(montant :: number, duree :: number)
	end
end

local function recevoirMessage(texte: unknown, genre: unknown)
	if typeof(texte) ~= "string" or texte == "" then
		return
	end
	local genreSur: Genre = if typeof(genre) == "string" and GENRES[genre] then genre :: Genre else "info"
	for _, fonction in table.clone(auditeursMessage) do
		fonction(texte, genreSur)
	end
end

--- Dernier état reçu, nil tant que le premier n'est pas arrivé (écran de chargement).
function Etat.courant(): EtatJoueur?
	return courant
end

--- Appelé à chaque EtatJoueur (le deuxième argument vaut true pour le premier). Rend la fonction qui se désabonne.
function Etat.surEtat(fonction: (EtatJoueur, boolean) -> ()): () -> ()
	return ajouter(auditeursEtat, fonction)
end

function Etat.surGain(fonction: (number, number) -> ()): () -> ()
	return ajouter(auditeursGain, fonction)
end

function Etat.surMessage(fonction: (string, Genre) -> ()): () -> ()
	return ajouter(auditeursMessage, fonction)
end

--- Connecte les trois remotes dès que le serveur les a créés. `surEchec(raison)` si le serveur ne répond jamais.
function Etat.demarrer(surEchec: (string) -> ())
	if fil then
		return
	end
	fil = task.spawn(function()
		local ok, erreur = pcall(function()
			table.insert(connexions, Remotes.obtenir("EtatJoueur").OnClientEvent:Connect(recevoirEtat))
			table.insert(connexions, Remotes.obtenir("GainHorsLigne").OnClientEvent:Connect(recevoirGain))
			table.insert(connexions, Remotes.obtenir("Message").OnClientEvent:Connect(recevoirMessage))
		end)
		if not ok then
			surEchec(tostring(erreur))
		end
	end)
end

--- Déconnecte tout et oublie l'état.
function Etat.arreter()
	if fil and coroutine.status(fil) == "suspended" then
		task.cancel(fil)
	end
	fil = nil
	for _, connexion in connexions do
		connexion:Disconnect()
	end
	table.clear(connexions)
	table.clear(auditeursEtat)
	table.clear(auditeursGain)
	table.clear(auditeursMessage)
	courant = nil
	gainEnAttente = nil
end

return Etat
