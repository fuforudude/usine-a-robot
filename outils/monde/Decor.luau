-- Construction du décor fait d'objets de la bibliothèque (bibliotheque/objets.json, générés dans Studio, recréés par leurs identifiants) :
-- arbres, sapins, buissons et rochers dans les bandes d'herbe, caisses, barils et cônes en petits groupes dans les
-- coins libres des parcelles et aux bouts de la place. Rien dans ce que Disposition réserve (controler.luau).
--
-- Reçoit R (constructeurs Roblox, plus R.charger et R.placer) et Disposition. Tant qu'un objet manque dans
-- bibliotheque/objets.json, generer.luau saute cette construction : l'aperçu dans Studio la montre quand même.
return function(R, Disposition)
	local TERRAIN, PLACE = Disposition.TERRAIN, Disposition.PLACE
	math.randomseed(20261204)

	local decor = R.Instance.new("Model")
	decor.Name = "Decor"
	local function dossier(nom)
		local d = R.Instance.new("Folder")
		d.Name = nom
		d.Parent = decor
		return d
	end
	local vegetation, props = dossier("Vegetation"), dossier("Props")

	local function hasard(a, b)
		return a + math.random() * (b - a)
	end

	-- Teinte posée par la construction. La texture de l'Arbre est très pâle (feuilles vers 205, 210, 145 contre 110, 175, 105
	-- pour le Sapin). Mesure en jeu : Color d'une MeshPart à TextureID est ignorée (un Sapin à Color rouge reste vert) ;
	-- c'est SurfaceAppearance.Color qui multiplie la texture. Ici et non dans objets.json : lire-objet.luau réécrit l'entrée.
	local TEINTES = { Arbre = R.Color3.fromRGB(140, 195, 120) }

	-- Pose un objet de la bibliothèque, base au sol en `cf`, taille ±15 %, rotation libre, légère inclinaison.
	-- solide : le joueur s'y heurte (rochers, caisses) ; sinon on le traverse (feuillage).
	local function poser(parent, nom, cf, solide, echelle)
		local objet = R.charger(nom)
		if TEINTES[nom] then
			local apparence = objet:FindFirstChildWhichIsA("SurfaceAppearance") or R.Instance.new("SurfaceAppearance")
			if apparence.ColorMap == "" then
				apparence.ColorMap = objet.TextureID
			end
			apparence.Color = TEINTES[nom]
			apparence.Parent = objet
			objet.TextureID = ""
		end
		objet.Size = objet.Size * (echelle or hasard(0.85, 1.15))
		local tourne = R.CFrame.Angles(math.rad(hasard(-3, 3)), math.rad(hasard(0, 360)), math.rad(hasard(-3, 3)))
		R.placer(objet, cf * tourne * R.CFrame.new(0, objet.Size.Y / 2 - 0.1, 0))
		objet.Anchored = true
		objet.CanTouch = false
		objet.CanCollide = solide
		objet.CanQuery = solide
		objet.CastShadow = true
		objet.Parent = parent
		return objet
	end
	local function auSol(x, z)
		return R.CFrame.new(x, 0, z)
	end

	-- Bandes d'herbe du fond, derrière les parcelles : une lisière d'arbres et de sapins mêlés, buissons à leur pied.
	local fondParcelle = Disposition.PARCELLES[1].position.z + Disposition.TAILLE_PARCELLE.z / 2
	local demiX = TERRAIN.x / 2
	for _, sens in { -1, 1 } do
		local x = -demiX + 6
		while x < demiX - 6 do
			local z = sens * hasard(fondParcelle + 8.5, fondParcelle + 12)
			if math.random() < 0.55 then
				poser(vegetation, "Arbre", auSol(x, z + sens * 2.5), false) -- couronne large : loin du mur du fond
			else
				poser(vegetation, "Sapin", auSol(x, z + sens * 1.5), false)
			end
			if math.random() < 0.6 then
				local bx = x + hasard(4, 7)
				poser(vegetation, "Buisson", auSol(bx, sens * hasard(fondParcelle + 4, fondParcelle + 16)), false)
			end
			x += hasard(11, 16)
		end
	end

	-- Bandes entre les parcelles et sur les côtés : buissons en touffes et rochers entre les arbres de la carte.
	local colonnes = {}
	for _, parcelle in Disposition.PARCELLES do
		if not table.find(colonnes, parcelle.position.x) then
			table.insert(colonnes, parcelle.position.x)
		end
	end
	table.sort(colonnes)
	local bandes = {}
	for i = 1, #colonnes - 1 do
		table.insert(bandes, (colonnes[i] + colonnes[i + 1]) / 2)
	end
	table.insert(bandes, -(demiX - 8))
	table.insert(bandes, demiX - 8)
	for _, xb in bandes do
		for _, part in { 0.27, 0.52, 0.77 } do
			for _, sens in { -1, 1 } do
				local z = sens * (PLACE.z / 2 + Disposition.TAILLE_PARCELLE.z * part)
				for _ = 1, math.random(2, 3) do
					poser(vegetation, "Buisson", auSol(xb + hasard(-5, 5), z + hasard(-4, 4)), false)
				end
				if math.random() < 0.5 then
					poser(vegetation, "Rocher", auSol(xb + hasard(-3, 3), z + hasard(-6, 6)), true, hasard(0.6, 1))
				end
			end
		end
	end

	-- Dans chaque parcelle, des groupes de caisses, barils et cônes dans les coins libres (repère de la parcelle).
	local GROUPES = {
		{ "Caisses", 39, -42 },
		{ "Baril", 35.5, -38.6 },
		{ "Baril", 37.9, -37.8 },
		{ "Cone", 31.5, -47.5 },
		-- Au fond, entre le pied de l'escalier de l'étage (x = -10) et le palier de l'ascenseur (z < 45) : deux barils et un
		-- cône, la caisse n'y tient plus.
		{ "Baril", -3.4, 47.6 },
		{ "Baril", -7.4, 47.9 },
		{ "Cone", -0.4, 47.4 },
		{ "Cone", -7.6, -48.3 }, -- devant le portail (z de -52 à -50), sans le toucher
		{ "Cone", -13.4, -48.6 }, -- contre le mur avant, derrière le bouton du mur (z de -46 à -42)
	}
	for _, plan in Disposition.PARCELLES do
		local p = plan.position
		local repere = R.CFrame.new(p.x, p.y, p.z) * R.CFrame.Angles(0, math.rad(plan.lacet), 0)
		for _, g in GROUPES do
			poser(props, g[1], repere * R.CFrame.new(g[2], 0, g[3]), true, hasard(0.9, 1.05))
		end
	end

	-- Aux deux bouts de la place : un chargement en attente, sur le côté du bâtiment qui occupe le bout (Carte.luau), hors
	-- des parcelles : l'arène à l'est (sur l'herbe), l'entrée du tower defense à l'ouest (en face du panneau du classement).
	local CHARGEMENTS = {
		[-1] = { { -141, -21 }, { -138, -17.5 }, { -143.5, -17 }, { -138.5, -25 }, { -143, -26 } },
		[1] = { { 157, -24 }, { 153.5, -21 }, { 155.5, -27.5 }, { 151, -18.5 }, { 149, -21.5 } },
	}
	for _, sens in { -1, 1 } do
		local c = CHARGEMENTS[sens]
		poser(props, "Caisses", auSol(c[1][1], c[1][2]), true)
		poser(props, "Baril", auSol(c[2][1], c[2][2]), true)
		poser(props, "Baril", auSol(c[3][1], c[3][2]), true)
		poser(props, "Cone", auSol(c[4][1], c[4][2]), true)
		poser(props, "Cone", auSol(c[5][1], c[5][2]), true)
	end

	return decor
end
