-- Les robots ennemis des combats (spec 2026-12-15-combats, contrat World) : ReplicatedStorage.RobotsCorrompus, la version
-- « corrompue » de chaque robot de ReplicatedStorage.Robots, construite à partir d'eux (Robots.luau) : mêmes noms, mêmes
-- pièces, même repère (Corps en PrimaryPart, sans rotation), donc même budget. Teinte sombre tirée vers le violet, yeux
-- (phares, ou le cerveau du robot sans yeux) rouges et lumineux, sans marques : un ennemi ne passe pas sous les portes. Un boss est ce même modèle que
-- le client met à l'échelle 2.
return function(R, Disposition, Reglages)
	local robots = R.construction("Robots")(R, Disposition, Reglages)
	robots.Name = Disposition.NOMS.robotsCorrompus
	local YEUX = { Oeil = true, Phare = true, Cerveau = true }
	local ROUGE = R.Color3.fromRGB(255, 40, 40)
	for _, robot in robots:GetChildren() do
		robot:FindFirstChild("Marques"):Destroy()
		for _, p in robot:GetChildren() do
			if YEUX[p.Name] then
				p.Color = ROUGE
				p.Material = R.Enum.Material.Neon
				p.Transparency = 0
			else
				local c = p.Color
				p.Color = R.Color3.new(c.R * 0.35 + 0.1, c.G * 0.25 + 0.04, c.B * 0.35 + 0.1)
			end
		end
	end
	return robots
end
