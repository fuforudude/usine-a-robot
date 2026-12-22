--!strict
-- Ce qui est de l'usine et se cache pendant un combat ou une partie de tower defense, puis se rend : le HUD, l'argent de
-- test et la barre d'outils de Roblox (armes, potions). Désactivée, ses touches et gâchettes n'équipent plus rien : sans
-- outil en main, aucun clic ne frappe ni ne tire (Attaque n'écoute que Tool.Activated). L'état survit à la réapparition.
local Players = game:GetService("Players")
local StarterGui = game:GetService("StarterGui")

local ArgentTest = require(script.Parent.ArgentTest)
local Hud = require(script.Parent.Hud)

local Ressources = {}

function Ressources.masquer()
	Hud.cacher()
	ArgentTest.cacher()
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false)
	local personnage = Players.LocalPlayer.Character
	local humanoide = if personnage then personnage:FindFirstChildOfClass("Humanoid") else nil
	if humanoide then
		humanoide:UnequipTools()
	end
end

function Ressources.rendreInventaire()
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, true)
end

function Ressources.rendre()
	Ressources.rendreInventaire()
	Hud.afficher()
	ArgentTest.afficher()
end

return Ressources
