--!strict
-- État du jeu côté client : reçoit EtatJoueur et Message du serveur, les garde et les redistribue aux écrans.
-- L'interface affiche ce que dit le serveur, elle ne calcule ni n'invente rien.
-- Chaque auditeur est appelé dans son propre fil (task.spawn) : une erreur chez l'un ne coupe pas les suivants, en
-- particulier la fin de l'écran de chargement.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local DeroulCombat = require(ReplicatedStorage.Partage.DeroulCombat)
local Remotes = require(ReplicatedStorage.Partage.Remotes)
local Style = require(script.Parent.Style)

export type EtatJoueur = Remotes.EtatJoueur
export type Genre = Style.Genre

local GENRES: { [string]: boolean } = { info = true, succes = true, erreur = true }

local Etat = {}

local courant: EtatJoueur? = nil
local auditeursEtat: { (EtatJoueur, boolean) -> () } = {}
local auditeursMessage: { (string, Genre) -> () } = {}
local connexions: { RBXScriptConnection } = {}
local fil: thread? = nil
local retenu = 0 -- argent déjà crédité par le serveur mais pas encore annoncé (gains d'un combat en cours)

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
		not (nombreFini(brut.argent) and nombreFini(brut.revenu) and nombreFini(brut.etages))
		or typeof(brut.achats) ~= "table"
	then
		return
	end
	local etat = recu :: EtatJoueur
	local premier = courant == nil
	courant = etat
	for _, fonction in table.clone(auditeursEtat) do
		task.spawn(fonction, etat, premier)
	end
end

local function recevoirMessage(texte: unknown, genre: unknown)
	if typeof(texte) ~= "string" or texte == "" then
		return
	end
	local genreSur: Genre = if typeof(genre) == "string" and GENRES[genre] then genre :: Genre else "info"
	for _, fonction in table.clone(auditeursMessage) do
		task.spawn(fonction, texte, genreSur)
	end
end

--- Dernier état reçu, nil tant que le premier n'est pas arrivé (écran de chargement).
function Etat.courant(): EtatJoueur?
	return courant
end

--- Argent à montrer au joueur : l'argent du serveur moins ce qu'un combat en cours n'a pas encore annoncé.
function Etat.argentAffiche(etat: EtatJoueur): number
	return DeroulCombat.argentAffiche(etat.argent, retenu)
end

local function renvoyer()
	local etat = courant
	if etat then
		for _, fonction in table.clone(auditeursEtat) do
			task.spawn(fonction, etat, false)
		end
	end
end

--- Garde `montant` d'argent hors du compteur jusqu'à Etat.liberer (gains d'un combat, annoncés à l'écran de fin).
function Etat.retenir(montant: number)
	retenu = if nombreFini(montant) and montant > 0 then montant else 0
	renvoyer()
end

--- Montre tout l'argent du serveur (fin du combat, ou combat interrompu).
function Etat.liberer()
	if retenu ~= 0 then
		retenu = 0
		renvoyer()
	end
end

--- Appelé à chaque EtatJoueur (le deuxième argument vaut true pour le premier). Rend la fonction qui se désabonne.
function Etat.surEtat(fonction: (EtatJoueur, boolean) -> ()): () -> ()
	return ajouter(auditeursEtat, fonction)
end

function Etat.surMessage(fonction: (string, Genre) -> ()): () -> ()
	return ajouter(auditeursMessage, fonction)
end

--- Connecte les deux remotes dès que le serveur les a créés. `surEchec(raison)` si le serveur ne répond jamais.
--- À appeler APRÈS le montage des écrans : un message reçu plus tôt n'aurait personne à qui parler.
function Etat.demarrer(surEchec: (string) -> ())
	if fil then
		return
	end
	fil = task.spawn(function()
		local raison = "inconnue"
		local ok = xpcall(function()
			table.insert(connexions, Remotes.obtenir("EtatJoueur").OnClientEvent:Connect(recevoirEtat))
			table.insert(connexions, Remotes.obtenir("Message").OnClientEvent:Connect(recevoirMessage))
		end, function(erreur: unknown)
			raison = tostring(erreur)
		end)
		if not ok then
			surEchec(raison)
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
	table.clear(auditeursMessage)
	courant = nil
	retenu = 0
end

return Etat
