--!strict
-- Point d'entrée du client : démarre les contrôleurs (un ModuleScript par contrôleur) et l'interface (Interface/).
-- Chaque démarrage est protégé : une erreur dans l'un n'empêche pas l'autre.
local Players = game:GetService("Players")

-- Tout ce que le jeu livre au départ (dont ReplicatedStorage.Partage) est là avant le premier require.
if not game:IsLoaded() then
	game.Loaded:Wait()
end

local AnimationPieces = require(script.AnimationPieces)
local Attaque = require(script.Attaque)
local CameraCabine = require(script.CameraCabine)
local Course = require(script.Course)
local Interface = require(script.Interface)
local RetourClic = require(script.RetourClic)

xpcall(AnimationPieces.demarrer, function(erreur: unknown)
	warn(`[Client] animation des pièces : {erreur}`)
end)
xpcall(Course.demarrer, function(erreur: unknown)
	warn(`[Client] course : {erreur}`)
end)
xpcall(Attaque.demarrer, function(erreur: unknown)
	warn(`[Client] attaque : {erreur}`)
end)
xpcall(RetourClic.demarrer, function(erreur: unknown)
	warn(`[Client] retour au clic : {erreur}`)
end)
xpcall(CameraCabine.demarrer, function(erreur: unknown)
	warn(`[Client] caméra de la cabine : {erreur}`)
end)
xpcall(Interface.demarrer, function(erreur: unknown)
	warn(`[Client] interface : {erreur}`)
end)

-- Si le script est retiré (arrêt, rechargement), tout est nettoyé : connexions, écrans, pièces.
script.Destroying:Connect(function()
	AnimationPieces.arreter()
	Course.arreter()
	Attaque.arreter()
	RetourClic.arreter()
	CameraCabine.arreter()
	Interface.detruire()
end)

print(`[Client] prêt pour {Players.LocalPlayer.Name}`)
