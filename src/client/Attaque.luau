--!strict
-- Attaque (spec 2026-12-16-armes-course-portail) : utiliser une arme en main (clic, gâchette droite, toucher l'écran)
-- envoie au serveur le point visé (remote Attaquer). Le serveur choisit seul la cible et les dégâts.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Disposition = require(ReplicatedStorage.Partage.Disposition)
local Remotes = require(ReplicatedStorage.Partage.Remotes)

local branches: { [Instance]: boolean } = setmetatable({}, { __mode = "k" }) :: any -- outils déjà écoutés
local connexions: { RBXScriptConnection } = {}

local Attaque = {}

function Attaque.demarrer()
	local joueur = Players.LocalPlayer
	local souris = joueur:GetMouse() -- suit aussi le toucher sur mobile : le point tapé est la visée
	local remote = Remotes.obtenir("Attaquer")

	local function surOutil(outil: Instance)
		if outil:IsA("Tool") and outil:GetAttribute(Disposition.ATTRIBUTS.arme) ~= nil and not branches[outil] then
			branches[outil] = true
			-- Déconnectée avec l'outil, détruit à la mort.
			outil.Activated:Connect(function()
				remote:FireServer(souris.Hit.Position)
			end)
		end
	end
	local function surPersonnage(personnage: Model)
		for _, enfant in personnage:GetChildren() do
			surOutil(enfant)
		end
		personnage.ChildAdded:Connect(surOutil) -- un outil équipé entre dans le personnage ; déconnectée à sa destruction
	end
	table.insert(connexions, joueur.CharacterAdded:Connect(surPersonnage))
	if joueur.Character then
		surPersonnage(joueur.Character)
	end
end

function Attaque.arreter()
	for _, connexion in connexions do
		connexion:Disconnect()
	end
	table.clear(connexions)
end

return Attaque
