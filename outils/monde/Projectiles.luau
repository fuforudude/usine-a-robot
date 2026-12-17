-- Les visuels des tirs (spec 2026-12-17-armes-etages) : ReplicatedStorage.Projectiles, une Part par visuel. Le client les
-- clone et les déplace (CFrame, Anchored) ; le serveur décide seul du touché. Aucune ne collisionne, ne reçoit Touched ni
-- de requête (un rayon lancé par le jeu les traverse).
-- Repère commun : le centre de la Part, son avant (-Z, LookVector) dans le sens du tir.
--   Rivet : pistolet à rivets, projectile lent ; une traînée dorée (Trail entre ses deux Attachment) le suit.
--   Plasma : canon à plasma, grosse boule lente et lumineuse, avec sa traînée.
--   ExplosionPlasma : l'impact de la boule ; le client la pose au point touché, la fait grandir (Size) et s'effacer
--     (Transparency, lumière) puis la détruit.
--   Laser : fusil laser, rayon instantané ; le client étire Size.Z à la longueur du rayon et la centre au milieu.
--   Arc : lance-éclairs, un segment d'arc électrique, comme le laser ; le client en met plusieurs bout à bout, décalés au
--     hasard de part et d'autre de l'axe, pour un zigzag qui change à chaque tir.
return function(R)
	local function rgb(r, v, b)
		return R.Color3.fromRGB(r, v, b)
	end
	local OR, ROSE, CYAN, ELECTRIQUE = rgb(255, 190, 40), rgb(240, 90, 220), rgb(80, 210, 230), rgb(150, 200, 255)

	local dossier = R.Instance.new("Folder")
	dossier.Name = "Projectiles"

	local function visuel(nom, taille, couleur, options)
		local p = R.Instance.new("Part")
		p.Name = nom
		p.Size = taille
		p.Color = couleur
		p.Material = options.materiau or R.Enum.Material.Neon
		p.Shape = options.forme or R.Enum.PartType.Block
		p.Transparency = options.transparence or 0
		p.CFrame = R.CFrame.new()
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.TopSurface = R.Enum.SurfaceType.Smooth
		p.BottomSurface = R.Enum.SurfaceType.Smooth
		if options.lumiere then
			local lumiere = R.Instance.new("PointLight")
			lumiere.Color, lumiere.Brightness, lumiere.Range = couleur, options.lumiere[1], options.lumiere[2]
			lumiere.Parent = p
		end
		if options.trainee then
			-- Deux points de part et d'autre du centre, la traînée entre eux : sa largeur est leur écart. Des Bone imbriqués,
			-- la Trail dans le second : ses deux bouts sont ses ancêtres, rojo serve les crée avant elle (piège des Ref,
			-- CLAUDE.md).
			local demi = options.trainee / 2
			local a, b = R.Instance.new("Bone"), R.Instance.new("Bone")
			a.Name, b.Name = "TraineeHaut", "TraineeBas"
			a.CFrame, b.CFrame = R.CFrame.new(0, demi, 0), R.CFrame.new(0, -2 * demi, 0)
			a.Parent, b.Parent = p, a
			local trainee = R.Instance.new("Trail")
			trainee.Attachment0, trainee.Attachment1 = a, b
			trainee.Color = R.ColorSequence.new(couleur)
			trainee.Transparency = R.NumberSequence.new(0.2, 1)
			trainee.Lifetime = 0.25
			trainee.LightEmission = 1
			trainee.FaceCamera = true
			trainee.Parent = b
		end
		p.Parent = dossier
		return p
	end

	visuel("Rivet", R.Vector3.new(0.25, 0.25, 0.6), OR, {
		materiau = R.Enum.Material.Metal,
		trainee = 0.2,
	})
	visuel("Plasma", R.Vector3.new(1.4, 1.4, 1.4), ROSE, {
		forme = R.Enum.PartType.Ball,
		lumiere = { 3, 12 },
		trainee = 1,
	})
	visuel("ExplosionPlasma", R.Vector3.new(1.5, 1.5, 1.5), ROSE, {
		forme = R.Enum.PartType.Ball,
		transparence = 0.3,
		lumiere = { 5, 16 },
	})
	visuel("Laser", R.Vector3.new(0.15, 0.15, 1), CYAN, { lumiere = { 1, 6 } })
	visuel("Arc", R.Vector3.new(0.12, 0.12, 1), ELECTRIQUE, {})
	return dossier
end
