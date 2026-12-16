--!strict
-- Arrivées et départs : parcelle, puis données, puis partie ; tout est défait au départ.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Reglages = require(ReplicatedStorage.Partage.Reglages)
local Armes = require(script.Parent.Armes)
local Combats = require(script.Parent.Combats)
local Depart = require(script.Parent.Depart)
local Donnees = require(script.Parent.Donnees)
local Parcelles = require(script.Parent.Parcelles)
local Usine = require(script.Parent.Usine)

local COMPLET = `Ce serveur est complet ({Reglages.PARCELLES} joueurs). Rejoins-en un autre.`

local presents: { [Player]: boolean } = {}

local function arriver(joueur: Player)
	if presents[joueur] then
		return -- vu à la fois par PlayerAdded et par GetPlayers
	end
	presents[joueur] = true
	-- Renvoyé avant tout chargement : sa sauvegarde n'est pas touchée.
	if not Parcelles.attribuer(joueur) then
		joueur:Kick(COMPLET)
		return
	end
	if Donnees.charger(joueur) then
		Usine.ouvrir(joueur)
	end
end

-- Les données d'abord : fermer l'usine ou la parcelle ne peut alors plus rien perdre ni rien créditer. Avant elles, le
-- vol d'un joueur qui fuit un combat (Armes.partir), pour que sa sauvegarde finale le compte.
local function partir(joueur: Player)
	presents[joueur] = nil
	Depart.proteger("armes", function() -- une erreur ici ne doit jamais empêcher la sauvegarde qui suit
		Armes.partir(joueur)
	end)
	Donnees.decharger(joueur)
	Combats.fermer(joueur)
	Usine.fermer(joueur)
	Parcelles.liberer(joueur)
end

local Joueurs = {}

function Joueurs.demarrer()
	Players.PlayerRemoving:Connect(partir)
	Players.PlayerAdded:Connect(arriver)
	for _, joueur in Players:GetPlayers() do
		task.spawn(arriver, joueur)
	end
end

return Joueurs
