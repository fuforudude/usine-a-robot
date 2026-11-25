-- Construction de la carte : le sol et le point d'apparition (exemple à remplacer par la vraie carte).
--
-- Ce fichier renvoie une fonction qui reçoit R, les constructeurs Roblox (Instance, Vector3, Color3, CFrame, Enum…),
-- et rend le modèle construit. Il tourne donc à deux endroits sans changement :
-- - dans Lune, par outils/monde/generer.luau, qui écrit monde/Carte.rbxm (le fichier que Rojo met dans le jeu) ;
-- - dans Studio, collé dans un execute_luau du MCP, pour un aperçu immédiat (agent World).
return function(R)
	local carte = R.Instance.new("Model")
	carte.Name = "Carte"

	local sol = R.Instance.new("Part")
	sol.Name = "Sol"
	sol.Anchored = true
	sol.Size = R.Vector3.new(256, 4, 256)
	sol.CFrame = R.CFrame.new(0, -2, 0)
	sol.Material = R.Enum.Material.Grass
	sol.Color = R.Color3.fromRGB(86, 140, 72)
	sol.Parent = carte

	local apparition = R.Instance.new("SpawnLocation")
	apparition.Name = "Apparition"
	apparition.Anchored = true
	apparition.Size = R.Vector3.new(8, 1, 8)
	apparition.CFrame = R.CFrame.new(0, 0.5, 0)
	apparition.Parent = carte

	return carte
end
