-- Contrôle les fichiers de monde/ (ce que Rojo met vraiment dans le jeu) contre Disposition et Reglages : noms, classes,
-- tags, attributs, nombre, positions, encombrements, passages libres, et fichiers à jour avec leur construction.
-- Usage (depuis la racine) : lune run outils/monde/controler.luau [dossier du monde, par défaut « monde »]
-- Code de sortie : 0 si tout est conforme, 1 sinon.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local R = require("./R") -- les constructeurs que generer.luau donne aux constructions
local serde = require("@lune/serde")

local DOSSIER = process.args[1] or "monde"
local TOLERANCE = 0.01
-- Pièces au plus dans le monde entier (carte, parcelles, décor de la bibliothèque). Passe de détail : environ 3 450
-- mesurées (dont ~230 MeshPart), 41 000 à 90 000 triangles et 56 à 82 appels de dessin selon la vue.
local BUDGET = 4500
-- Peinture au sol : plaques plates dont le dessus est à y <= 0,4 (couches du sol de Parcelles.luau, jusqu'à 0,36).
local SOL_PEINT = 0.4

local function donnees(nom)
	return luau.load(fs.readFile(`src/partage/{nom}.luau`), { debugName = nom })()
end
local Disposition, Reglages = donnees("Disposition"), donnees("Reglages")
local NOMS, ATTRIBUTS, TAGS = Disposition.NOMS, Disposition.ATTRIBUTS, Disposition.TAGS

local controles, defauts = 0, {}
local function verifier(condition, message)
	controles += 1
	if not condition then
		table.insert(defauts, message)
	end
	return condition
end

local function presque(a, b)
	return math.abs(a - b) <= TOLERANCE
end

local function repereDe(emplacement)
	local p = emplacement.position
	return roblox.CFrame.new(p.x, p.y, p.z) * roblox.CFrame.Angles(0, math.rad(emplacement.lacet), 0)
end

-- Enfant direct unique de ce nom et de cette classe.
local function enfant(parent, nom, classe, ou)
	local trouves = {}
	for _, e in parent:GetChildren() do
		if e.Name == nom then
			table.insert(trouves, e)
		end
	end
	if verifier(#trouves == 1, `{ou} : {#trouves} « {nom} » au lieu d'un`) then
		verifier(trouves[1].ClassName == classe, `{ou}.{nom} : {trouves[1].ClassName} au lieu de {classe}`)
		return trouves[1]
	end
	return nil
end

-- Exactement ces attributs et ces tags.
local function etiquettes(instance, ou, attributs, tag)
	local nombre, attendu = 0, 0
	for nom, valeur in instance:GetAttributes() do
		nombre += 1
		verifier(attributs[nom] == valeur, `{ou} : attribut {nom} = {valeur}, attendu {attributs[nom]}`)
	end
	for _ in attributs do
		attendu += 1
	end
	verifier(nombre == attendu, `{ou} : {nombre} attributs au lieu de {attendu}`)
	local tags = instance:GetTags()
	verifier(#tags == 1 and tags[1] == tag, `{ou} : tags {table.concat(tags, ", ")}, attendu {tag}`)
end

-- Boîte d'une pièce selon les axes d'un repère (un cylindre ou une boule y est compté comme son bloc).
local function boitePiece(piece, repere)
	local cf, t = repere:Inverse() * piece.CFrame, piece.Size / 2
	local dx, dy, dz = cf.RightVector, cf.UpVector, cf.LookVector
	local c = cf.Position
	local function demi(axe)
		return math.abs(dx[axe]) * t.X + math.abs(dy[axe]) * t.Y + math.abs(dz[axe]) * t.Z
	end
	local x, y, z = demi("X"), demi("Y"), demi("Z")
	return { x1 = c.X - x, x2 = c.X + x, y1 = c.Y - y, y2 = c.Y + y, z1 = c.Z - z, z2 = c.Z + z }
end

local function boiteDe(emplacement)
	local p, t = emplacement.position, emplacement.taille
	return {
		x1 = p.x - t.x / 2,
		x2 = p.x + t.x / 2,
		y1 = p.y,
		y2 = p.y + t.y,
		z1 = p.z - t.z / 2,
		z2 = p.z + t.z / 2,
	}
end

local AXES = { { "x1", "x2" }, { "y1", "y2" }, { "z1", "z2" } }

local function contient(grande, petite)
	for _, axe in AXES do
		if petite[axe[1]] < grande[axe[1]] - TOLERANCE or petite[axe[2]] > grande[axe[2]] + TOLERANCE then
			return false
		end
	end
	return true
end

local function seTouchent(a, b)
	for _, axe in AXES do
		if a[axe[1]] >= b[axe[2]] - TOLERANCE or b[axe[1]] >= a[axe[2]] - TOLERANCE then
			return false
		end
	end
	return true
end

local function estPiece(instance)
	return instance:IsA("BasePart")
end

-- Une pièce seule occupe exactement son emplacement, et son avant le bon côté.
local function exacte(piece, repere, emplacement, ou)
	local b = boitePiece(piece, repere)
	local attendue = boiteDe(emplacement)
	verifier(contient(attendue, b) and contient(b, attendue), `{ou} : position ou taille différente du plan`)
	local avant = (repere * repereDe(emplacement)).LookVector
	verifier(piece.CFrame.LookVector:Dot(avant) > 0.999, `{ou} : avant mal orienté`)
end

-- Un modèle tient dans son encombrement, en remplit l'essentiel et repose au sol. exception(boite) : pièce admise dehors.
local function encombrement(modele, repere, emplacement, ou, exception)
	local attendue = boiteDe(emplacement)
	local total
	for _, piece in modele:GetDescendants() do
		if not estPiece(piece) then
			continue
		end
		local b = boitePiece(piece, repere)
		if exception and exception(b) then
			continue
		end
		verifier(contient(attendue, b), `{ou} : {piece.Name} dépasse de l'encombrement`)
		if total then
			for _, axe in AXES do
				total[axe[1]] = math.min(total[axe[1]], b[axe[1]])
				total[axe[2]] = math.max(total[axe[2]], b[axe[2]])
			end
		else
			total = b
		end
	end
	if not verifier(total ~= nil, `{ou} : aucune pièce`) then
		return
	end
	verifier(presque(total.y1, attendue.y1), `{ou} : ne repose pas au sol`)
	for _, axe in AXES do
		local part = (total[axe[2]] - total[axe[1]]) / (attendue[axe[2]] - attendue[axe[1]])
		verifier(part >= 0.75, `{ou} : ne remplit que {math.round(part * 100)} % de son encombrement en {axe[1]}`)
	end
end

local function zoneLibre(modele, repere, zone, ou)
	for _, piece in modele:GetDescendants() do
		if estPiece(piece) then
			verifier(not seTouchent(zone, boitePiece(piece, repere)), `{ou} : {piece.Name} bouche le passage`)
		end
	end
end

local function charger(nom)
	local racines = roblox.deserializeModel(fs.readFile(`{DOSSIER}/{nom}.rbxm`))
	verifier(#racines == 1 and racines[1].Name == nom, `{nom}.rbxm : une seule racine « {nom} » attendue`)
	verifier(racines[1].ClassName == "Model", `{nom} : {racines[1].ClassName} au lieu de Model`)
	return racines[1]
end

-- MeshPart : objets de la bibliothèque (Decor) ; PointLight : lumières des lampadaires.
local CLASSES = {
	Model = true,
	Folder = true,
	Part = true,
	WedgePart = true,
	SpawnLocation = true,
	MeshPart = true,
	PointLight = true,
	SurfaceAppearance = true, -- teinte de l'Arbre (Decor.luau)
	Bone = true, -- bouts des flèches du tapis (os imbriqués, voir Beam dans communs)
	Beam = true, -- flèches qui défilent sur le tapis, sans script
}

-- Le décor d'une parcelle (dossier Decor, construction Decor) ne gêne rien de ce que le plan réserve : bâtiments (au-dessus
-- du sol peint), boutons, tapis et trajet des pièces, vente, enseigne, apparition, passage du portail. Une pièce plate
-- (dessus à y <= SOL_PEINT : peinture au sol) peut passer dessous.
local function zonesReservees()
	local zones = {}
	local function ajouter(boite, nom)
		table.insert(zones, { boite = boite, nom = nom })
	end
	for id, emplacement in Disposition.BATIMENTS do
		local b = boiteDe(emplacement)
		b.y1 = SOL_PEINT
		ajouter(b, `bâtiment {id}`)
	end
	for id, emplacement in Disposition.BOUTONS do
		local b = boiteDe(emplacement)
		b.y2 = 6 -- le joueur doit pouvoir marcher dessus
		ajouter(b, `bouton {id}`)
	end
	local points, demi = Disposition.TAPIS.points, Disposition.TAPIS.largeur / 2
	for i = 1, #points - 1 do
		local a, b = points[i], points[i + 1]
		ajouter({
			x1 = math.min(a.x, b.x) - demi,
			x2 = math.max(a.x, b.x) + demi,
			y1 = SOL_PEINT,
			y2 = 3,
			z1 = math.min(a.z, b.z) - demi,
			z2 = math.max(a.z, b.z) + demi,
		}, `tapis {i}`)
	end
	ajouter(boiteDe(Disposition.VENTE), "vente")
	ajouter(boiteDe(Disposition.ENSEIGNE), "enseigne")
	local a = Disposition.APPARITION
	ajouter({
		x1 = a.position.x - a.taille.x / 2,
		x2 = a.position.x + a.taille.x / 2,
		y1 = 0,
		y2 = 7,
		z1 = a.position.z - a.taille.z / 2,
		z2 = a.position.z + a.taille.z / 2,
	}, "apparition")
	ajouter({ x1 = -6, x2 = 6, y1 = 0, y2 = 9, z1 = -52, z2 = -44 }, "passage du portail")
	return zones
end
local ZONES = zonesReservees()

local function decorLibre(racine, repere, ou)
	for _, piece in racine:GetDescendants() do
		if not estPiece(piece) then
			continue
		end
		local b = boitePiece(piece, repere)
		if b.y2 <= SOL_PEINT + TOLERANCE then
			continue
		end
		for _, zone in ZONES do
			verifier(not seTouchent(zone.boite, b), `{ou} : {piece.Name} empiète sur {zone.nom}`)
		end
	end
end

-- Règles communes : ni script ni texte, tout ancré, rien ne reçoit Touched hors boutons. Rend le nombre de pièces.
local function communs(racine)
	local pieces = 0
	for _, instance in racine:GetDescendants() do
		local ou = instance:GetFullName()
		verifier(CLASSES[instance.ClassName], `{ou} : classe {instance.ClassName} non prévue`)
		if instance:IsA("Beam") then
			-- Ses deux bouts, relus du .rbxm, et ancêtres du Beam : rojo serve crée alors le Beam avec ou après eux (un bout
			-- frère, créé après lui, resterait à nil dans Studio).
			for _, cle in { "Attachment0", "Attachment1" } do
				local b = instance[cle]
				verifier(b ~= nil and instance:IsDescendantOf(b), `{ou} : {cle} absent ou pas ancêtre du Beam`)
			end
		end
		if estPiece(instance) then
			pieces += 1
			local bouton = instance:HasTag(TAGS.bouton)
			verifier(instance.Anchored, `{ou} : non ancré`)
			verifier(instance.CanTouch == bouton, `{ou} : CanTouch = {instance.CanTouch}`)
			verifier(instance.Transparency < 1, `{ou} : invisible`)
			verifier(instance.CanQuery or not instance.CanCollide, `{ou} : CanQuery sans effet si CanCollide est vrai`)
			-- Sans CFrame ni Size enregistrés, la pièce se retrouverait à l'origine ou sans taille.
			verifier(instance.Size.X > 0 and instance.Size.Y > 0 and instance.Size.Z > 0, `{ou} : taille nulle`)
			if instance:IsA("MeshPart") then
				-- Sans InitialSize (taille d'origine du maillage), Roblox ne sait pas à quelle échelle l'afficher.
				local initiale = instance.InitialSize
				verifier(
					instance.MeshId ~= "" and initiale.X > 0 and initiale.Y > 0 and initiale.Z > 0,
					`{ou} : maillage incomplet`
				)
			end
		end
	end
	return pieces
end

-- Dessus des pièces posées à plat : bloc dont un axe est vertical, ou cylindre debout. Ni boule, ni biseau, ni maillage,
-- ni pièce inclinée. Empreinte : rectangle englobant dans le plan XZ. Les dessous ne servent pas : on ne les voit que
-- d'en dessous, toujours posés sur ou sous un autre solide.
local ECART_COUCHES = 0.05 -- deux dessus visibles à moins de 0,05 stud l'un de l'autre scintillent (z-fighting)

local function dessus(piece)
	if piece.ClassName ~= "Part" and piece.ClassName ~= "SpawnLocation" then
		return nil
	end
	local forme = piece.Shape.Name
	local cf, t = piece.CFrame, piece.Size
	local axes, tailles = { cf.RightVector, cf.UpVector, cf.LookVector }, { t.X, t.Y, t.Z }
	local i = 0
	for j, axe in axes do
		if math.abs(axe.Y) > 0.999 then
			i = j
		end
	end
	if forme == "Ball" or i == 0 or (forme == "Cylinder" and i ~= 1) then
		return nil
	end
	local x, z = 0, 0
	for j, axe in axes do
		if j ~= i then
			x += math.abs(axe.X) * tailles[j] / 2
			z += math.abs(axe.Z) * tailles[j] / 2
		end
	end
	if forme == "Cylinder" then
		x, z = t.Y / 2, t.Y / 2
	end
	local c = cf.Position
	return { y = c.Y + tailles[i] / 2, x1 = c.X - x, x2 = c.X + x, z1 = c.Z - z, z2 = c.Z + z, piece = piece }
end

local function memeAspect(a, b)
	return a.Color == b.Color
		and a.Material == b.Material
		and a.Transparency == b.Transparency
		and a.Reflectance == b.Reflectance
end

-- Deux dessus à moins de ECART_COUCHES de hauteur qui se recouvrent scintillent, sauf deux pièces de même aspect (couleur,
-- matière, transparence, reflet : mêmes pixels, rien à voir). Se corrige en étageant les couches (épaisseurs et hauteurs
-- explicites), pas en retouchant une pièce au cas par cas.
local function couchesDistinctes(racine, ou)
	local faces = {}
	for _, piece in racine:GetDescendants() do
		local face = if piece:IsA("BasePart") and piece.Transparency < 1 then dessus(piece) else nil
		if face then
			table.insert(faces, face)
		end
	end
	table.sort(faces, function(a, b)
		return a.y < b.y
	end)
	for i, a in faces do
		for j = i + 1, #faces do
			local b = faces[j]
			if b.y - a.y >= ECART_COUCHES - 0.001 then
				break
			end
			local recouvre = math.min(a.x2, b.x2) - math.max(a.x1, b.x1) > 0.01
				and math.min(a.z2, b.z2) - math.max(a.z1, b.z1) > 0.01
			if recouvre and not memeAspect(a.piece, b.piece) then
				local ecart = math.round((b.y - a.y) * 1000) / 1000
				verifier(false, `{ou} : dessus de {a.piece:GetFullName()} et de {b.piece:GetFullName()} à {ecart}`)
			end
		end
	end
end

-- La carte --------------------------------------------------------------------------------------------------------------

local carte = charger(NOMS.carte)
local piecesCarte = communs(carte)
couchesDistinctes(carte, NOMS.carte)
local MONDE = roblox.CFrame.new(0, 0, 0)

local apparitions = 0
for _, instance in carte:GetDescendants() do
	apparitions += if instance:IsA("SpawnLocation") then 1 else 0
end
verifier(apparitions == 1, `{apparitions} SpawnLocation au lieu d'un`)
local apparition = enfant(carte, NOMS.apparition, "SpawnLocation", NOMS.carte)
if apparition then
	local c = apparition.CFrame.Position
	verifier(presque(c.X, 0) and presque(c.Z, 0), "Apparition : pas au centre")
	verifier(presque(c.Y, apparition.Size.Y / 2), "Apparition : ne repose pas au sol")
	verifier(apparition.Neutral and apparition.Duration == 0, "Apparition : Neutral ou Duration")
	verifier(apparition.CanCollide and apparition.Enabled, "Apparition : doit porter le joueur et être active")
end

local sol = enfant(carte, "Sol", "Folder", NOMS.carte)
local surface = 0
for _, piece in sol and sol:GetChildren() or {} do
	local b = boitePiece(piece, MONDE)
	local t = Disposition.TERRAIN
	verifier(
		math.max(-b.x1, b.x2) <= t.x / 2 + TOLERANCE and math.max(-b.z1, b.z2) <= t.z / 2 + TOLERANCE,
		`{piece.Name} : dépasse du terrain`
	)
	if piece.Name == "Place" or piece.Name == "Herbe" then
		surface += (b.x2 - b.x1) * (b.z2 - b.z1)
		verifier(presque(b.y2, 0) and presque(b.y1, -t.y), `{piece.Name} : dessus ou épaisseur du sol`)
		verifier(piece.CanCollide, `{piece.Name} : ne porte pas le joueur`)
	end
	if piece.Name == "Place" then
		local p = Disposition.PLACE
		verifier(presque(b.x2, p.x / 2) and presque(b.x1, -p.x / 2), "Place : largeur")
		verifier(presque(b.z2, p.z / 2) and presque(b.z1, -p.z / 2), "Place : profondeur")
	end
end
verifier(presque(surface, Disposition.TERRAIN.x * Disposition.TERRAIN.z), "Sol : trou ou recouvrement")

-- Rien de la carte n'entre dans une parcelle ni dans l'axe de son entrée.
for numero, plan in Disposition.PARCELLES do
	local t = Disposition.TAILLE_PARCELLE
	local volume = { x1 = -t.x / 2, x2 = t.x / 2, y1 = -0.4, y2 = 60, z1 = -t.z / 2, z2 = t.z / 2 }
	local entree = { x1 = -6, x2 = 6, y1 = -0.2, y2 = 9, z1 = -t.z / 2 - 20, z2 = -t.z / 2 }
	zoneLibre(carte, repereDe(plan), volume, `Carte dans la parcelle {numero}`)
	zoneLibre(carte, repereDe(plan), entree, `Carte devant l'entrée {numero}`)
end

-- Les parcelles ---------------------------------------------------------------------------------------------------------

local parcelles = charger(NOMS.parcelles)
local piecesParcelles = communs(parcelles)
couchesDistinctes(parcelles, NOMS.parcelles)
verifier(#parcelles:GetChildren() == Reglages.PARCELLES, `{#parcelles:GetChildren()} parcelles`)

local nombreBoutons, nombreBatiments = 0, 0
for _ in Disposition.BOUTONS do
	nombreBoutons += 1
end
for _ in Disposition.BATIMENTS do
	nombreBatiments += 1
end

for numero, plan in Disposition.PARCELLES do
	local nom = NOMS.prefixeParcelle .. numero
	local parcelle = enfant(parcelles, nom, "Model", NOMS.parcelles)
	if not parcelle then
		continue
	end
	local repere = repereDe(plan)
	etiquettes(parcelle, nom, {
		[ATTRIBUTS.parcelle] = numero,
		[ATTRIBUTS.proprietaireId] = 0,
		[ATTRIBUTS.proprietaireNom] = "",
	}, TAGS.parcelle)
	verifier(#parcelle:GetChildren() == 7, `{nom} : {#parcelle:GetChildren()} enfants au lieu de 7`)

	local decor = enfant(parcelle, "Decor", "Folder", nom)
	if decor then
		decorLibre(decor, repere, `{nom}.Decor`)
		for _, d in decor:GetDescendants() do
			verifier(#d:GetTags() == 0 and next(d:GetAttributes()) == nil, `{nom}.Decor.{d.Name} : tag ou attribut`)
		end
	end

	local dalle = enfant(parcelle, NOMS.dalle, "Part", nom)
	if dalle then
		local t = Disposition.TAILLE_PARCELLE
		local attendu = { position = { x = 0, y = -0.5, z = 0 }, taille = { x = t.x, y = 0.5, z = t.z }, lacet = 0 }
		exacte(dalle, repere, attendu, `{nom}.Dalle`)
		verifier(dalle.CanCollide, `{nom}.Dalle : ne porte pas le joueur`)
	end

	local enseigne = enfant(parcelle, NOMS.enseigne, "Part", nom)
	if enseigne then
		exacte(enseigne, repere, Disposition.ENSEIGNE, `{nom}.Enseigne`)
	end

	local vente = enfant(parcelle, NOMS.vente, "Model", nom)
	if vente then
		encombrement(vente, repere, Disposition.VENTE, `{nom}.Vente`)
	end

	-- Tapis : un tronçon (châssis) par segment ; sa surface totale est celle du U, sans recouvrement. Sa bande a son dessus
	-- à TAPIS.dessus et emporte le joueur dans le sens du tronçon à Reglages.TAPIS.vitesse (Velocity) ; chaque angle a une
	-- bande qui pousse en diagonale, vers l'intérieur du U.
	local tapis = enfant(parcelle, NOMS.tapis, "Model", nom)
	if tapis then
		local points, largeur, haut = Disposition.TAPIS.points, Disposition.TAPIS.largeur, Disposition.TAPIS.dessus
		local vitesse, angles = Reglages.TAPIS.vitesse, 0
		local function sensMonde(a, b) -- sens de a vers b, dans le monde
			local d = roblox.Vector3.new(b.x - a.x, 0, b.z - a.z).Unit
			return repere:VectorToWorldSpace(d)
		end
		local function porte(bande, attendue, ou)
			local b = boitePiece(bande, repere)
			verifier(presque(b.y2, haut), `{ou} : dessus à {b.y2} au lieu de TAPIS.dessus`)
			verifier(bande.CanCollide and bande.Anchored, `{ou} : doit porter le joueur`)
			verifier(
				(bande.Velocity - attendue).Magnitude < TOLERANCE,
				`{ou} : vitesse {bande.Velocity} au lieu de {attendue}`
			)
		end
		verifier(#tapis:GetChildren() == #points - 1, `{nom}.Tapis : {#tapis:GetChildren()} tronçons`)
		local aire = 0
		for i = 1, #points - 1 do
			local troncon = enfant(tapis, `Troncon{i}`, "Part", `{nom}.Tapis`)
			if not troncon then
				continue
			end
			local a, b, t = points[i], points[i + 1], boitePiece(troncon, repere)
			local demi = largeur / 2
			local attendue = {
				x1 = math.min(a.x, b.x) - demi,
				x2 = math.max(a.x, b.x) + demi,
				y1 = 0,
				y2 = a.y,
				z1 = math.min(a.z, b.z) - demi,
				z2 = math.max(a.z, b.z) + demi,
			}
			aire += (t.x2 - t.x1) * (t.z2 - t.z1)
			verifier(contient(attendue, t), `{nom}.Tapis : tronçon {i} hors de son tracé`)
			verifier(t.y1 >= -TOLERANCE and t.y2 < haut, `{nom}.Tapis : hauteur du tronçon {i}`)
			local bande = enfant(troncon, "Bande", "Part", `{nom}.Tapis.Troncon{i}`)
			if bande then
				porte(bande, sensMonde(a, b) * vitesse, `{nom}.Tapis.Troncon{i}.Bande`)
			end
			for _, angle in troncon:GetChildren() do
				if angle.Name == "Angle" then
					angles += 1
					local c = repere:PointToObjectSpace(angle.CFrame.Position)
					local k = if presque(c.X, points[i].x) and presque(c.Z, points[i].z) then i else i + 1
					local diagonale = (sensMonde(points[k - 1], points[k]) + sensMonde(points[k], points[k + 1])).Unit
					porte(angle, diagonale * vitesse, `{nom}.Tapis.Troncon{i}.Angle`)
				end
			end
		end
		verifier(angles == #points - 2, `{nom}.Tapis : {angles} angles au lieu de {#points - 2}`)
		verifier(presque(aire, (Disposition.longueurTapis() + largeur) * largeur), `{nom}.Tapis : trou ou recouvrement`)
	end

	local boutons = enfant(parcelle, NOMS.boutons, "Folder", nom)
	if boutons then
		verifier(#boutons:GetChildren() == nombreBoutons, `{nom} : {#boutons:GetChildren()} boutons`)
		for id, emplacement in Disposition.BOUTONS do
			local ou = `{nom}.Boutons.{id}`
			local bouton = enfant(boutons, id, "Part", `{nom}.Boutons`)
			if bouton then
				etiquettes(bouton, ou, { [ATTRIBUTS.achatId] = id, [ATTRIBUTS.parcelle] = numero }, TAGS.bouton)
				exacte(bouton, repere, emplacement, ou)
				verifier(not bouton.CanCollide and bouton.CanTouch, `{ou} : CanCollide ou CanTouch`)
				verifier(#bouton:GetChildren() == 0, `{ou} : une seule Part attendue`)
			end
		end
	end

	local batiments = enfant(parcelle, NOMS.batiments, "Folder", nom)
	if batiments then
		verifier(#batiments:GetChildren() == nombreBatiments, `{nom} : {#batiments:GetChildren()} bâtiments`)
		for id, emplacement in Disposition.BATIMENTS do
			local ou = `{nom}.Batiments.{id}`
			local batiment = enfant(batiments, id, "Model", `{nom}.Batiments`)
			if not batiment then
				continue
			end
			etiquettes(batiment, ou, { [ATTRIBUTS.achatId] = id, [ATTRIBUTS.parcelle] = numero }, TAGS.batiment)
			local genre = Reglages.PAR_ID[id].effet.genre
			local p, exception = emplacement.position, nil
			if genre == "generateur" then
				-- Le bec : au-dessus de y = 4, sans dépasser l'axe du tapis. Il doit exister et regarder le tapis.
				local axe = Disposition.pointTapis(emplacement.distanceTapis)
				local couloir = boiteDe(emplacement)
				couloir.x1, couloir.x2 = math.min(couloir.x1, axe.x), math.max(couloir.x2, axe.x)
				local becs = 0
				function exception(b)
					local dehors = math.min(math.abs(b.x1 - axe.x), math.abs(b.x2 - axe.x)) < 2
					if dehors then
						becs += 1
						verifier(b.y1 >= 4 - TOLERANCE and contient(couloir, b), `{ou} : bec trop bas ou trop long`)
					end
					return dehors
				end
				encombrement(batiment, repere, emplacement, ou, exception)
				verifier(becs == 1, `{ou} : {becs} becs au-dessus du tapis`)
			else
				encombrement(batiment, repere, emplacement, ou)
			end
			if genre == "ameliorateur" then
				local demi = Disposition.TAPIS.largeur / 2
				local enX = emplacement.taille.x > emplacement.taille.z -- largeur du portique selon X
				local dx = if enX then demi else emplacement.taille.x / 2
				local dz = if enX then emplacement.taille.z / 2 else demi
				local zone = { x1 = p.x - dx, x2 = p.x + dx, y1 = 1, y2 = 7, z1 = p.z - dz, z2 = p.z + dz }
				zoneLibre(batiment, repere, zone, ou)
			elseif id == "portail" then
				zoneLibre(batiment, repere, { x1 = -6, x2 = 6, y1 = 0, y2 = 9, z1 = -52, z2 = -50 }, ou)
			end
		end
	end
end

-- Le décor des objets de la bibliothèque (construction Decor), s'il a déjà été généré : mêmes règles communes, rien
-- dans ce que le plan réserve, dans aucune parcelle.
local racines, piecesDecor = { carte, parcelles }, 0
if fs.isFile(`{DOSSIER}/Decor.rbxm`) then
	local decor = charger("Decor")
	piecesDecor = communs(decor)
	couchesDistinctes(decor, "Decor")
	for numero, plan in Disposition.PARCELLES do
		decorLibre(decor, repereDe(plan), `Decor dans la parcelle {numero}`)
	end
	table.insert(racines, decor)
end

-- Les robots (construction Robots, ReplicatedStorage.Robots, spec 2026-12-13-robots-v2) : un Model par générateur,
-- PrimaryPart Corps sans rotation, au plus 8 pièces visibles ; un dossier de marque par améliorateur, au plus 3 pièces,
-- invisibles, attributs Couleur / Matiere / Cible valides ; ni script ni MeshPart, rien ne collisionne ni ne reçoit de
-- requête ; tout tient dans 2,4 studs de côté, dessous à y = 0. Rend le nombre de pièces visibles de tous les robots neufs.
local function controlerRobots()
	local COTE, VISIBLES, PAR_MARQUE = 2.4, 8, 3
	local CLASSES_ROBOT = { Model = true, Folder = true, Part = true }
	local racines = roblox.deserializeModel(fs.readFile(`{DOSSIER}/Robots.rbxm`))
	local racine = racines[1]
	if
		not verifier(
			#racines == 1 and racine.Name == "Robots" and racine.ClassName == "Folder",
			"Robots.rbxm : une seule racine, le dossier « Robots »"
		)
	then
		return 0
	end
	local generateurs, ameliorateurs = {}, {}
	for _, achat in Reglages.ACHATS do
		local liste = if achat.effet.genre == "generateur"
			then generateurs
			elseif achat.effet.genre == "ameliorateur" then ameliorateurs
			else nil
		if liste then
			table.insert(liste, achat.id)
		end
	end
	verifier(#racine:GetChildren() == #generateurs, `Robots : {#racine:GetChildren()} robots au lieu de {#generateurs}`)
	local total = 0
	for _, id in generateurs do
		local robot = enfant(racine, id, "Model", "Robots")
		if not robot then
			continue
		end
		local ou = `Robots.{id}`
		local corps = robot.PrimaryPart
		if
			verifier(
				corps and corps.Name == "Corps" and corps.Parent == robot,
				`{ou} : PrimaryPart doit être son enfant « Corps »`
			)
		then
			local r = corps.CFrame
			verifier(
				r.RightVector:Dot(roblox.Vector3.new(1, 0, 0)) > 0.9999 and r.UpVector.Y > 0.9999,
				`{ou}.Corps : tourné (le repère du robot est celui de Corps)`
			)
			verifier(presque(r.Position.X, 0) and presque(r.Position.Z, 0), `{ou}.Corps : pas centré en X et Z`)
		end
		local boite
		for _, instance in robot:GetDescendants() do
			local chemin = instance:GetFullName()
			verifier(CLASSES_ROBOT[instance.ClassName], `{chemin} : classe {instance.ClassName} non prévue`)
			verifier(#instance:GetTags() == 0, `{chemin} : tag`)
			if instance:IsA("BasePart") then
				verifier(instance.Anchored, `{chemin} : non ancré`)
				verifier(
					not instance.CanCollide and not instance.CanQuery and not instance.CanTouch,
					`{chemin} : CanCollide, CanQuery ou CanTouch`
				)
				verifier(instance.Size.X > 0 and instance.Size.Y > 0 and instance.Size.Z > 0, `{chemin} : taille nulle`)
				local b = boitePiece(instance, MONDE)
				if boite then
					for _, axe in AXES do
						boite[axe[1]] = math.min(boite[axe[1]], b[axe[1]])
						boite[axe[2]] = math.max(boite[axe[2]], b[axe[2]])
					end
				else
					boite = b
				end
			end
		end
		if boite then
			verifier(presque(boite.y1, 0), `{ou} : le dessous n'est pas à y = 0`)
			verifier(boite.y2 <= COTE + TOLERANCE, `{ou} : plus haut que {COTE}`)
			for _, axe in { "x", "z" } do
				local a, b = boite[axe .. "1"], boite[axe .. "2"]
				verifier(a >= -COTE / 2 - TOLERANCE and b <= COTE / 2 + TOLERANCE, `{ou} : dépasse {COTE} en {axe}`)
			end
		end
		-- Robot neuf : ses enfants directs sont ses pièces, toutes visibles, et le dossier Marques.
		local pieces, noms = 0, {}
		for _, e in robot:GetChildren() do
			if e:IsA("BasePart") then
				pieces += 1
				noms[e.Name] = true
				verifier(e.Transparency < 1, `{ou}.{e.Name} : invisible sur le robot neuf`)
			else
				verifier(e.Name == "Marques" and e.ClassName == "Folder", `{ou}.{e.Name} : enfant inattendu`)
			end
		end
		verifier(pieces <= VISIBLES, `{ou} : {pieces} pièces visibles au lieu de {VISIBLES} au plus`)
		total += pieces
		local marques = enfant(robot, "Marques", "Folder", ou)
		if not marques then
			continue
		end
		verifier(
			#marques:GetChildren() == #ameliorateurs,
			`{ou}.Marques : {#marques:GetChildren()} marques au lieu de {#ameliorateurs}`
		)
		for _, marque in ameliorateurs do
			local dossier = enfant(marques, marque, "Folder", `{ou}.Marques`)
			if not dossier then
				continue
			end
			local lieu = `{ou}.Marques.{marque}`
			local nombre = #dossier:GetChildren()
			verifier(nombre <= PAR_MARQUE, `{lieu} : {nombre} pièces au lieu de {PAR_MARQUE} au plus`)
			for _, p in dossier:GetDescendants() do
				verifier(
					p:IsA("BasePart") and p.Parent == dossier and p.Transparency == 1,
					`{lieu}.{p.Name} : pas une pièce invisible`
				)
				verifier(not noms[p.Name], `{lieu}.{p.Name} : même nom qu'une pièce du robot (Cible ambiguë)`)
			end
			local attributs = dossier:GetAttributes()
			for nom, valeur in attributs do
				verifier(nom == "Couleur" or nom == "Matiere" or nom == "Cible", `{lieu} : attribut {nom} inattendu`)
				if nom == "Couleur" then
					verifier(typeof(valeur) == "Color3", `{lieu} : Couleur n'est pas une Color3`)
				elseif nom == "Matiere" then
					verifier(typeof(valeur) == "string" and pcall(function()
						return roblox.Enum.Material[valeur]
					end), `{lieu} : Matiere {valeur} n'est pas un Enum.Material`)
				end
			end
			local change = attributs.Couleur ~= nil or attributs.Matiere ~= nil
			verifier(change == (attributs.Cible ~= nil), `{lieu} : Cible va avec Couleur ou Matiere`)
			verifier(change or nombre > 0, `{lieu} : marque vide`)
			if typeof(attributs.Cible) == "string" then
				for cible in string.gmatch(attributs.Cible, "[^,]+") do
					verifier(noms[cible], `{lieu} : cible {cible} absente du robot`)
				end
			end
		end
	end
	return total
end
local piecesRobots = controlerRobots()

-- Aucun tag en trop, nulle part.
local tags = {}
for _, racine in racines do
	for _, instance in racine:GetDescendants() do
		for _, tag in instance:GetTags() do
			tags[tag] = (tags[tag] or 0) + 1
		end
	end
end
for tag, attendu in
	{
		[TAGS.parcelle] = Reglages.PARCELLES,
		[TAGS.bouton] = Reglages.PARCELLES * nombreBoutons,
		[TAGS.batiment] = Reglages.PARCELLES * nombreBatiments,
	}
do
	verifier(tags[tag] == attendu, `tag {tag} : {tags[tag] or 0} au lieu de {attendu}`)
end

-- Le .rbxm est à jour avec sa construction (sauf ceux que l'utilisateur a retouchés). Une construction qui attend un
-- objet pas encore ajouté à bibliotheque/objets.json n'est pas un défaut tant que son .rbxm n'existe pas : elle est signalée.
local enAttente = {}
for nom, entree in serde.decode("json", fs.readFile("outils/monde/monde.json")) do
	if entree.auteur ~= "utilisateur" then
		local construire = luau.load(fs.readFile(entree.generateur), { debugName = nom })()
		local ok, modele = pcall(construire, R, Disposition, Reglages)
		local fichier = `{DOSSIER}/{nom}.rbxm`
		if not ok and string.find(tostring(modele), R.MANQUANT, 1, true) then
			verifier(not fs.isFile(fichier), `{nom}.rbxm : impossible de vérifier qu'il est à jour ({modele})`)
			table.insert(enAttente, `{nom} ({modele})`)
		elseif verifier(ok, `{nom} : la construction échoue ({modele})`) then
			local octets = roblox.serializeModel({ modele })
			verifier(octets == fs.readFile(fichier), `{nom}.rbxm : pas à jour, relancer generer.luau`)
		end
	end
end

local total = piecesCarte + piecesParcelles + piecesDecor
verifier(total <= BUDGET, "budget de pièces dépassé")
print(`Pièces : {piecesCarte} (carte) + {piecesParcelles} (parcelles) + {piecesDecor} (décor) = {total}`)
print(`Robots : {piecesRobots} pièces visibles pour les robots neufs (hors marques)`)
for _, attente in enAttente do
	print(`En attente de la bibliothèque, non généré : {attente}`)
end
print(`{controles} contrôles, {#defauts} défauts`)
for i, defaut in defauts do
	if i > 40 then
		print("  …")
		break
	end
	print("  ✗ " .. defaut)
end
process.exit(if #defauts == 0 then 0 else 1)
