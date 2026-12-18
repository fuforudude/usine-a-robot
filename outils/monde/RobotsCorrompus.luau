-- Les robots ennemis des combats (spec 2026-12-15-combats, V3 2026-12-18-v3-combat-tour-par-tour, contrat World) :
-- ReplicatedStorage.RobotsCorrompus, la version « corrompue » de chaque robot de ReplicatedStorage.Robots, construite à
-- partir d'eux (Robots.luau) : mêmes noms, mêmes pièces, mêmes attaches (PivotArme, PointTir : même contrat des
-- animations), même repère (Corps en PrimaryPart, sans rotation), donc même silhouette et même rôle lisible. Sans
-- marques (un ennemi ne passe pas sous les portes). Corruption :
-- - teinte sombre tirée vers le violet, métal rouillé (CorrodedMetal) ;
-- - yeux (phares, ou le cerveau du robot sans yeux) rouges et lumineux ; autres néons (croix, antennes, armes) violets ;
-- - dans Corps : une lueur rouge (PointLight « Lueur ») et une fumée violette qui grésille (ParticleEmitter « Corruption »).
-- Un boss est ce même modèle que le client met à l'échelle (x2).
return function(R, Disposition, Reglages)
	local robots = R.construction("Robots")(R, Disposition, Reglages)
	robots.Name = Disposition.NOMS.robotsCorrompus
	local YEUX = { Oeil = true, Phare = true, Cerveau = true }
	local ROUGE, VIOLET = R.Color3.fromRGB(255, 40, 40), R.Color3.fromRGB(190, 50, 255)
	local MATERIAU = R.Enum.Material
	for _, robot in robots:GetChildren() do
		robot:FindFirstChild("Marques"):Destroy()
		for _, p in robot:GetChildren() do
			if YEUX[p.Name] then
				p.Color = ROUGE
				p.Material = MATERIAU.Neon
				p.Transparency = 0
			elseif p.Material == MATERIAU.Neon then
				p.Color = VIOLET
			else
				local c = p.Color
				p.Color = R.Color3.new(c.R * 0.35 + 0.1, c.G * 0.25 + 0.04, c.B * 0.35 + 0.1)
				if p.Material == MATERIAU.Metal then
					p.Material = MATERIAU.CorrodedMetal
				end
			end
		end
		local corps = robot.PrimaryPart
		local lueur = R.Instance.new("PointLight")
		lueur.Name = "Lueur"
		lueur.Color = ROUGE
		lueur.Range = 5
		lueur.Brightness = 1.5
		lueur.Shadows = false
		lueur.Parent = corps
		local fumee = R.Instance.new("ParticleEmitter")
		fumee.Name = "Corruption"
		fumee.Color = R.ColorSequence.new(VIOLET, R.Color3.fromRGB(20, 0, 30))
		fumee.LightEmission = 0.5
		fumee.Size = R.NumberSequence.new(0.35, 0)
		fumee.Transparency = R.NumberSequence.new(0.2, 1)
		fumee.Lifetime = R.NumberRange.new(0.6, 1.2)
		fumee.Rate = 10
		fumee.Speed = R.NumberRange.new(0.6, 1.4)
		fumee.SpreadAngle = R.Vector2.new(180, 180)
		fumee.Acceleration = R.Vector3.new(0, 1.5, 0)
		fumee.Parent = corps
	end
	return robots
end
