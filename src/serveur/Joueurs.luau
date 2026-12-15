--!strict
-- Arrivées et départs : parcelle, puis données, puis partie ; tout est défait au départ.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Reglages = require(ReplicatedStorage.Partage.Reglages)
local Combats = require(script.Parent.Combats)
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
	-- Renvoyé avant tout chargement : sa sauvegarde et son gain d'absence ne sont pas touchés.
	if not Parcelles.attribuer(joueur) then
		joueur:Kick(COMPLET)
		return
	end
	local profil = Donnees.charger(joueur)
	if profil then
		Usine.ouvrir(joueur, profil)
	end
end

-- Les données d'abord : fermer l'usine ou la parcelle ne peut alors plus rien perdre ni rien créditer.
local function partir(joueur: Player)
	presents[joueur] = nil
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
