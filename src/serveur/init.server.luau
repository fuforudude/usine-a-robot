--!strict
-- Point d'entrée du serveur : démarre les services du jeu (un ModuleScript par service dans ce dossier).
local Players = game:GetService("Players")

Players.PlayerAdded:Connect(function(joueur)
	print(`[Serveur] {joueur.Name} a rejoint la partie`)
end)
