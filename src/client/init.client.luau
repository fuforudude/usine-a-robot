--!strict
-- Point d'entrée du client : démarre les contrôleurs (un ModuleScript par contrôleur) et l'interface (Interface/).
-- Chaque démarrage est protégé : une erreur dans l'un n'empêche pas l'autre.
local Players = game:GetService("Players")

local AnimationPieces = require(script:WaitForChild("AnimationPieces") :: ModuleScript)
local Interface = require(script:WaitForChild("Interface") :: ModuleScript)

local ok, erreur = pcall(AnimationPieces.demarrer)
if not ok then
	warn(`[Client] animation des pièces : {erreur}`)
end
ok, erreur = pcall(Interface.demarrer)
if not ok then
	warn(`[Client] interface : {erreur}`)
end

-- Si le script est retiré (arrêt, rechargement), tout est nettoyé : connexions, écrans, pièces.
script.Destroying:Connect(function()
	AnimationPieces.arreter()
	Interface.detruire()
end)

print(`[Client] prêt pour {Players.LocalPlayer.Name}`)
