--!strict
-- Le coup d'un tireur tel que le serveur le joue (serveur/Armes) et que le client du tireur le prédit (client/Attaque) :
-- mêmes candidats, même ligne de vue, même règle (ReglesArmes.trajet). Ce qu'on voit toucher est ce qui touche (spec
-- 2026-12-17-armes-etages). Lit le jeu sans rien y changer ; seul le serveur décide des dégâts.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Reglages = require(ReplicatedStorage.Partage.Reglages)
local ReglesArmes = require(ReplicatedStorage.Partage.ReglesArmes)

local Visee = {}

--- La racine (HumanoidRootPart) d'un personnage vivant, sinon nil.
function Visee.racine(personnage: Model?): BasePart?
	local humanoide = if personnage then personnage:FindFirstChildOfClass("Humanoid") else nil
	local racine = if personnage then personnage:FindFirstChild("HumanoidRootPart") else nil
	if humanoide and humanoide.Health > 0 and racine and racine:IsA("BasePart") then
		return racine
	end
	return nil
end

--- Les personnages vivants des joueurs (candidats d'un coup) et les paramètres d'un rayon de ligne de vue ou de décor :
--- il traverse tous les personnages, les `exclus` (champs de force des portails, spec) et ce qui n'est pas solide
--- (boutons, vitres décoratives).
function Visee.combattants(exclus: { Instance }): ({ ReglesArmes.Candidat }, RaycastParams)
	local candidats: { ReglesArmes.Candidat } = {}
	local traverses: { Instance } = table.clone(exclus)
	for _, joueur in Players:GetPlayers() do
		local personnage = joueur.Character
		if personnage then
			table.insert(traverses, personnage)
			local racine = Visee.racine(personnage)
			if racine then
				local protege = personnage:FindFirstChildOfClass("ForceField") ~= nil
				table.insert(
					candidats,
					{ joueur = joueur, position = racine.Position, vivant = true, protege = protege }
				)
			end
		end
	end
	local parametres = RaycastParams.new()
	parametres.FilterType = Enum.RaycastFilterType.Exclude
	parametres.FilterDescendantsInstances = traverses
	parametres.RespectCanCollide = true
	return candidats, parametres
end

--- Le trajet (ReglesArmes.trajet) du coup de `joueur`, de sa racine `racine` vers `visee` avec cette arme, vu d'ici.
function Visee.trajet(
	joueur: Player,
	racine: BasePart,
	visee: Vector3,
	arme: Reglages.Arme,
	exclus: { Instance }
): ReglesArmes.Trajet
	local candidats, parametres = Visee.combattants(exclus)
	local origine = racine.Position
	return ReglesArmes.trajet(
		joueur,
		origine,
		visee,
		arme,
		candidats,
		function(position)
			return Workspace:Raycast(origine, position - origine, parametres) == nil
		end,
		racine.CFrame.LookVector,
		function(depart, axe)
			local touche = Workspace:Raycast(depart, axe, parametres)
			return if touche then touche.Position else nil
		end
	)
end

return Visee
