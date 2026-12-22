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
-- Pièces au plus dans le monde entier (carte, parcelles, décor de la bibliothèque, arènes). Passe de détail : environ
-- 3 450 mesurées (dont ~230 MeshPart), 41 000 à 90 000 triangles et 56 à 82 appels de dessin selon la vue. Étage 1 et
-- combats (2026-12-15) : 6 796 comptées (+2 274 pour les six étages, +456 pour les six arènes, +39 pour le bâtiment de
-- l'arène), non mesurées en jeu ; un étage n'est montré qu'une fois acheté (Gameplay le masque sinon).
-- Collecteur (2026-12-16) : 6 898 comptées (+102, 17 par parcelle).
-- Murs (2026-12-16) : 6 946 comptées (+306 pour les 5 murs et la cage d'escalier ; -258 : joints peints du sol retirés,
-- choix de l'utilisateur pour tenir le budget).
-- Retouches des murs (2026-12-16) : 6 982 comptées (+36 : garde-corps prolongé derrière le palier et l'escalier, parabole
-- de l'antenne en cône évasé).
-- Étage à pleine largeur (2026-12-16) : 6 988 comptées (+6 : murs du bas jusqu'au plancher et plancher de l'étage sur
-- toute l'emprise, en agrandissant les pièces ; piliers des pans tous les 30 à 45 studs).
-- Armes (2026-12-16) : 6 988 comptées (cinq porte-armes de 7 pièces et le champ de force du portail, 36 par parcelle, à
-- la place des cinq décors de la rangée de droite, 37 par parcelle). Les Tools (ServerStorage.Armes) ne comptent pas.
-- Étage 2 et ascenseur (2026-12-17) : plafond relevé à 12 000 (décision de l'utilisateur, avec StreamingEnabled).
-- Armes et étages (2026-12-17) : 11 956 comptées (+8 usines et +10 portes par parcelle, porte-armes et distributeurs des
-- étages ; -6 par parcelle : réservoirs de l'étage 2 retirés, machines et portiques nouveaux réduits au plus juste).
-- Combat V3 (2026-12-18) : 11 980 comptées (+4 par arène : six disques d'emplacement J1..J3 et E1..E3 au lieu des deux
-- bandes de camp). Les robots (ReplicatedStorage) ne comptent pas.
-- Tower defense (2026-12-22) : 11 994 comptées (+50 : entrée et panneau du classement ; -36 : dessous des arènes, jamais
-- vu, et un poteau en double par parcelle).
local BUDGET = 12000
-- Un terrain du tower defense, à part (ServerStorage, hors de la carte) : cloné à chaque partie, six au plus à la fois. Un
-- client n'en reçoit qu'un (PersistentPerPlayer) : 700 pièces, 40 % d'une parcelle avec ses étages, que les mêmes
-- téléphones affichent déjà ; le serveur en tient au plus 6 x 700 = 4 200. Les lumières (sans ombre) et les particules
-- coûtent plus cher que les pièces sur mobile : plafonnées aussi. rythme : particules par seconde, tout le terrain.
local BUDGET_TERRAIN = { pieces = 700, lumieres = 16, emetteurs = 10, rythme = 80 }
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

local function charger(nom, classe)
	classe = classe or "Model"
	local racines = roblox.deserializeModel(fs.readFile(`{DOSSIER}/{nom}.rbxm`))
	verifier(#racines == 1 and racines[1].Name == nom, `{nom}.rbxm : une seule racine « {nom} » attendue`)
	verifier(racines[1].ClassName == classe, `{nom} : {racines[1].ClassName} au lieu de {classe}`)
	return racines[1]
end

-- MeshPart : objets de la bibliothèque (Decor) ; PointLight : lumières des lampadaires et des réglettes sous les étages ;
-- SpotLight : projecteurs de l'arène et des arènes ; ProximityPrompt : entrées de l'arène et du tower defense.
local CLASSES = {
	Model = true,
	Folder = true,
	Part = true,
	WedgePart = true,
	SpawnLocation = true,
	MeshPart = true,
	PointLight = true,
	SpotLight = true,
	ProximityPrompt = true,
	SurfaceAppearance = true, -- teinte de l'Arbre (Decor.luau)
	Bone = true, -- bouts des flèches du tapis (os imbriqués, voir Beam dans communs)
	Beam = true, -- flèches qui défilent sur le tapis, sans script
	SelectionBox = true, -- cadre lumineux du champ de force (portail de sécurité)
	PathfindingModifier = true, -- le pathfinding traverse le champ de force (propriétaire, clic pour marcher)
}

-- Le décor d'une parcelle (dossier Decor, construction Decor) ne gêne rien de ce que le plan réserve, au rez-de-chaussée
-- comme à chaque étage : bâtiments (au-dessus du sol peint), boutons, tapis et trajet des pièces, vente, enseigne,
-- apparition, passage du portail, escalier et palier d'arrivée d'un étage. Une pièce plate (dessus à SOL_PEINT au plus
-- au-dessus du sol de la zone : peinture au sol) peut passer dessous. Chaque zone : boite, nom, sol (y de son sol).
local function zonesReservees()
	local zones = {}
	local function ajouter(boite, nom, sol)
		table.insert(zones, { boite = boite, nom = nom, sol = sol or 0 })
	end
	for n = 0, #Disposition.ETAGES do
		local chaine, sol = Disposition.chaine(n), if n == 0 then 0 else Disposition.ETAGES[n].hauteur
		local etage = if n == 0 then "" else ` (étage {n})`
		for id, emplacement in chaine.batiments do
			local b = boiteDe(emplacement)
			local base = emplacement.position.y -- son sol : celui de l'étage, ou le sol du bas pour la cage de l'ascenseur
			b.y1 = base + SOL_PEINT
			ajouter(b, `bâtiment {id}`, base)
		end
		for id, emplacement in chaine.boutons do
			local b = boiteDe(emplacement)
			b.y2 = b.y1 + 6 -- le joueur doit pouvoir marcher dessus
			ajouter(b, `bouton {id}`, b.y1)
		end
		local points, demi = chaine.tapis.points, chaine.tapis.largeur / 2
		for i = 1, #points - 1 do
			local a, b = points[i], points[i + 1]
			ajouter({
				x1 = math.min(a.x, b.x) - demi,
				x2 = math.max(a.x, b.x) + demi,
				y1 = sol + SOL_PEINT,
				y2 = sol + 3,
				z1 = math.min(a.z, b.z) - demi,
				z2 = math.max(a.z, b.z) + demi,
			}, `tapis {i}{etage}`, sol)
		end
		ajouter(boiteDe(chaine.vente), `vente{etage}`, sol)
		if n > 0 then
			local plan = Disposition.ETAGES[n]
			ajouter(boiteDe(plan.escalier), `escalier{etage}`, plan.escalier.position.y)
			-- Palier : là où l'escalier débouche sur le plancher (bout avant de la trémie, vers +X ici), 5 studs libres.
			local t = boiteDe(plan.tremie)
			ajouter(
				{ x1 = t.x2, x2 = t.x2 + 5, y1 = sol + SOL_PEINT, y2 = sol + 7, z1 = t.z1, z2 = t.z2 },
				`palier{etage}`,
				sol
			)
		end
	end
	-- Devant la porte de l'ascenseur, à chaque niveau (spec 2026-12-17-etage-2-ascenseur).
	for n, palier in Disposition.ASCENSEUR.paliers do
		local b = boiteDe(palier)
		b.y1 = palier.position.y + SOL_PEINT
		ajouter(b, `palier de l'ascenseur ({n - 1})`, palier.position.y)
	end
	ajouter(boiteDe(Disposition.ENSEIGNE), "enseigne")
	ajouter(boiteDe(Disposition.COLLECTEUR), "collecteur")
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

-- exclues : noms de zones où ces pièces ont le droit d'être (la main courante de l'escalier, dans l'escalier).
local function decorLibre(racine, repere, ou, exclues)
	for _, piece in racine:GetDescendants() do
		if not estPiece(piece) then
			continue
		end
		local b = boitePiece(piece, repere)
		for _, zone in ZONES do
			if b.y2 > zone.sol + SOL_PEINT + TOLERANCE and not (exclues and exclues[zone.nom]) then
				verifier(not seTouchent(zone.boite, b), `{ou} : {piece.Name} empiète sur {zone.nom}`)
			end
		end
	end
end

-- Plaque du collecteur (spec 2026-12-16-collecteur-rythme) : seule pièce touchable avec les boutons.
local TAG_PLAQUE = TAGS.plaqueCollecteur

-- Règles communes : ni script ni texte, tout ancré, rien ne reçoit Touched hors boutons et plaque. Rend le nombre de
-- pièces.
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
			local bouton = instance:HasTag(TAGS.bouton) or instance:HasTag(TAG_PLAQUE)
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

-- Toutes les chaînes de production : le rez-de-chaussée (0) puis chaque étage. Leurs boutons et bâtiments sont rangés
-- ensemble dans Boutons et Batiments de la parcelle.
local CHAINES = {}
for n = 0, #Disposition.ETAGES do
	table.insert(CHAINES, { etage = n, chaine = Disposition.chaine(n) })
end
local nombreBoutons, nombreBatiments, nombreArmes = 0, 0, 0
for _, achat in Reglages.CATALOGUE do
	if achat.effet.genre == "arme" then
		nombreArmes += 1
	end
end
for _, c in CHAINES do
	for _ in c.chaine.boutons do
		nombreBoutons += 1
	end
	for _ in c.chaine.batiments do
		nombreBatiments += 1
	end
end

-- Tapis : un tronçon (châssis) par segment, posé sur le sol (y = sol) ; sa surface totale est celle du U, sans
-- recouvrement. Sa bande a son dessus à plan.dessus et emporte le joueur dans le sens du tronçon à Reglages.TAPIS.vitesse
-- (Velocity) ; chaque angle a une bande qui pousse en diagonale, vers l'intérieur du U.
local function controlerTapis(tapis, plan, repere, ou, sol)
	local points, largeur, haut = plan.points, plan.largeur, plan.dessus
	local vitesse, angles, longueur = Reglages.TAPIS.vitesse, 0, 0
	local function sensMonde(a, b) -- sens de a vers b, dans le monde
		local d = roblox.Vector3.new(b.x - a.x, 0, b.z - a.z).Unit
		return repere:VectorToWorldSpace(d)
	end
	local function porte(bande, attendue, lieu)
		local b = boitePiece(bande, repere)
		verifier(presque(b.y2, haut), `{lieu} : dessus à {b.y2} au lieu du dessus du tapis`)
		verifier(bande.CanCollide and bande.Anchored, `{lieu} : doit porter le joueur`)
		verifier(
			(bande.Velocity - attendue).Magnitude < TOLERANCE,
			`{lieu} : vitesse {bande.Velocity} au lieu de {attendue}`
		)
	end
	verifier(#tapis:GetChildren() == #points - 1, `{ou} : {#tapis:GetChildren()} tronçons`)
	local aire = 0
	for i = 1, #points - 1 do
		local a, b = points[i], points[i + 1]
		longueur += math.sqrt((b.x - a.x) ^ 2 + (b.z - a.z) ^ 2)
		local troncon = enfant(tapis, `Troncon{i}`, "Part", ou)
		if not troncon then
			continue
		end
		local t = boitePiece(troncon, repere)
		local demi = largeur / 2
		local attendue = {
			x1 = math.min(a.x, b.x) - demi,
			x2 = math.max(a.x, b.x) + demi,
			y1 = sol,
			y2 = a.y,
			z1 = math.min(a.z, b.z) - demi,
			z2 = math.max(a.z, b.z) + demi,
		}
		aire += (t.x2 - t.x1) * (t.z2 - t.z1)
		verifier(contient(attendue, t), `{ou} : tronçon {i} hors de son tracé`)
		verifier(t.y1 >= sol - TOLERANCE and t.y2 < haut, `{ou} : hauteur du tronçon {i}`)
		local bande = enfant(troncon, "Bande", "Part", `{ou}.Troncon{i}`)
		if bande then
			porte(bande, sensMonde(a, b) * vitesse, `{ou}.Troncon{i}.Bande`)
		end
		for _, angle in troncon:GetChildren() do
			if angle.Name == "Angle" then
				angles += 1
				local c = repere:PointToObjectSpace(angle.CFrame.Position)
				local k = if presque(c.X, points[i].x) and presque(c.Z, points[i].z) then i else i + 1
				local diagonale = (sensMonde(points[k - 1], points[k]) + sensMonde(points[k], points[k + 1])).Unit
				porte(angle, diagonale * vitesse, `{ou}.Troncon{i}.Angle`)
			end
		end
	end
	verifier(angles == #points - 2, `{ou} : {angles} angles au lieu de {#points - 2}`)
	verifier(presque(aire, (longueur + largeur) * largeur), `{ou} : trou ou recouvrement`)
end

-- Un étage (Disposition.ETAGES[n]) : Model tagué, plancher qui couvre la dalle du plan moins la trémie, escalier dans son
-- emplacement aux marches d'un stud au plus jusqu'au plancher, tapis et vente de l'étage, rien dans ce que le plan
-- réserve (bas compris). Rend les boîtes de ses pièces qui descendent sous le plancher (piliers, escalier…), que le décor
-- du bas ne doit pas toucher.
local function controlerEtage(etages, n, numero, repere, nom)
	local plan, ou = Disposition.ETAGES[n], `{nom}.{NOMS.etages}.{NOMS.prefixeEtage}{n}`
	local etage = enfant(etages, `{NOMS.prefixeEtage}{n}`, "Model", `{nom}.{NOMS.etages}`)
	if not etage then
		return {}
	end
	etiquettes(etage, ou, { [ATTRIBUTS.etage] = n, [ATTRIBUTS.parcelle] = numero }, TAGS.etage)
	local h, sous = plan.hauteur, {}
	local tremie, dalle = boiteDe(plan.tremie), boiteDe(plan.plancher)
	local cage = boiteDe(Disposition.ASCENSEUR.cage) -- la cage traverse le plancher de chaque étage

	local plancher = enfant(etage, "Plancher", "Folder", ou)
	if plancher then
		local aire = 0
		for _, p in plancher:GetChildren() do
			local b = boitePiece(p, repere)
			aire += (b.x2 - b.x1) * (b.z2 - b.z1)
			verifier(
				contient(dalle, b) and presque(b.y1, dalle.y1) and presque(b.y2, h),
				`{ou}.Plancher.{p.Name} : hors de la dalle`
			)
			verifier(p.CanCollide, `{ou}.Plancher.{p.Name} : ne porte pas le joueur`)
		end
		local attendue = (dalle.x2 - dalle.x1) * (dalle.z2 - dalle.z1)
			- (tremie.x2 - tremie.x1) * (tremie.z2 - tremie.z1)
			- (cage.x2 - cage.x1) * (cage.z2 - cage.z1) -- bouché par la trappe, plus bas
		verifier(presque(aire, attendue), `{ou}.Plancher : trou ou recouvrement ({aire} au lieu de {attendue})`)
		for _, p in plancher:GetChildren() do
			local b = boitePiece(p, repere)
			b.y1, b.y2 = cage.y1, cage.y2
			verifier(not seTouchent(cage, b), `{ou}.Plancher.{p.Name} : sur le trou de la cage de l'ascenseur`)
		end
	end
	-- Trappe sur le trou de la cage de l'ascenseur (masquée par le serveur une fois l'ascenseur acheté).
	local trappe = enfant(etage, NOMS.trappeAscenseur, "Part", ou)
	if trappe then
		local b, attendu = boitePiece(trappe, repere), table.clone(cage)
		attendu.y1, attendu.y2 = dalle.y1, h
		verifier(
			presque(b.x1, attendu.x1)
				and presque(b.x2, attendu.x2)
				and presque(b.z1, attendu.z1)
				and presque(b.z2, attendu.z2)
				and presque(b.y1, attendu.y1)
				and presque(b.y2, attendu.y2),
			`{ou}.{NOMS.trappeAscenseur} : pas exactement sur le trou de la cage`
		)
		verifier(trappe.CanCollide, `{ou}.{NOMS.trappeAscenseur} : ne porte pas le joueur`)
	end
	-- Rien de posé dans la trémie, sauf l'escalier et sa main courante qui la traversent, et la cage d'escalier qui la
	-- borde au bout (sous le plancher, au-dessus du vide ; l'escalier reste libre : voir escalierLibre).
	local BORDS = { Escalier = true, GardeCorps = true, CageEscalier = true }
	for _, dossier in etage:GetChildren() do
		if not BORDS[dossier.Name] then
			zoneLibre(dossier, repere, tremie, `{ou}.{dossier.Name} (trémie)`)
		end
	end

	local escalier = enfant(etage, "Escalier", "Model", ou)
	if escalier then
		local zone, hauts = boiteDe(plan.escalier), {}
		for _, p in escalier:GetDescendants() do
			if estPiece(p) then
				verifier(contient(zone, boitePiece(p, repere)), `{ou}.Escalier.{p.Name} : hors de son emplacement`)
				if p.Name == "Marche" then
					verifier(p.CanCollide, `{ou}.Escalier.Marche : ne porte pas le joueur`)
					table.insert(hauts, boitePiece(p, repere).y2)
				end
			end
		end
		table.sort(hauts)
		local avant = zone.y1
		for _, y in hauts do
			verifier(y - avant <= 1 + TOLERANCE, `{ou}.Escalier : marche de {y - avant} studs (1 au plus)`)
			avant = y
		end
		verifier(presque(avant, h), `{ou}.Escalier : la dernière marche n'arrive pas au plancher`)
	end

	local tapis = enfant(etage, NOMS.tapis, "Model", ou)
	if tapis then
		controlerTapis(tapis, plan.tapis, repere, `{ou}.Tapis`, h)
	end
	local vente = enfant(etage, NOMS.vente, "Model", ou)
	if vente then
		encombrement(vente, repere, plan.vente, `{ou}.Vente`)
	end

	-- Le reste de l'étage (plancher, structure, éclairage, garde-corps, sol, accessoires) n'empiète sur rien, au bas comme
	-- à l'étage ; la main courante de l'escalier y a sa place, et le garde-corps dans les murs de l'étage, qui le doublent
	-- une fois achetés (derrière le palier, il n'a pas d'autre place).
	local dansLesMurs = { [`escalier (étage {n})`] = true }
	for id in plan.batiments do
		if string.match(id, "^mur_") then
			dansLesMurs[`bâtiment {id}`] = true
		end
	end
	for _, dossier in etage:GetChildren() do
		if dossier.Name ~= NOMS.tapis and dossier.Name ~= NOMS.vente and dossier.Name ~= "Escalier" then
			local exclues = if dossier.Name == "GardeCorps"
				then dansLesMurs
				elseif dossier.Name == "CageEscalier" then { [`escalier (étage {n})`] = true }
				else nil
			decorLibre(dossier, repere, `{ou}.{dossier.Name}`, exclues)
		end
	end
	for _, p in etage:GetDescendants() do
		if estPiece(p) then
			local b = boitePiece(p, repere)
			if b.y1 < dalle.y1 - TOLERANCE then
				table.insert(sous, b)
			end
		end
	end
	return sous
end

-- Le décor d'une parcelle ne touche pas ce que les étages descendent dans le bas (piliers, escalier, réglettes).
local function horsEtages(racine, repere, sous, ou)
	for _, piece in racine:GetDescendants() do
		if estPiece(piece) then
			local b = boitePiece(piece, repere)
			if b.y2 > SOL_PEINT + TOLERANCE then
				for _, s in sous do
					verifier(not seTouchent(s, b), `{ou} : {piece.Name} touche l'étage`)
				end
			end
		end
	end
end
local SOUS_ETAGES = {} -- par parcelle : boîtes (repère de la parcelle) de ce que les étages descendent dans le bas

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
	verifier(#parcelle:GetChildren() == 9, `{nom} : {#parcelle:GetChildren()} enfants au lieu de 9`)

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

	-- Collecteur : dans son encombrement, hors de tout ce que le plan réserve (vente, tapis, boutons, bâtiments, étages) ;
	-- une Plaque au sol qu'on foule (taguée, touchable, porteuse, marche basse, assez grande) et un Ecran tourné vers -Z.
	local collecteur = enfant(parcelle, NOMS.collecteur, "Model", nom)
	if collecteur then
		local ou = `{nom}.{NOMS.collecteur}`
		encombrement(collecteur, repere, Disposition.COLLECTEUR, ou)
		decorLibre(collecteur, repere, ou, { collecteur = true })
		for _, d in collecteur:GetDescendants() do
			verifier(#d:GetTags() == 0 or d.Name == NOMS.plaque, `{ou}.{d.Name} : tag`)
		end
		local plaque = enfant(collecteur, NOMS.plaque, "Part", ou)
		if plaque then
			local b = boitePiece(plaque, repere)
			verifier(plaque:HasTag(TAG_PLAQUE) and #plaque:GetTags() == 1, `{ou}.Plaque : tag {TAG_PLAQUE}`)
			verifier(plaque.CanTouch and plaque.CanCollide, `{ou}.Plaque : CanTouch ou CanCollide`)
			verifier(presque(b.y1, 0) and b.y2 <= 1, `{ou}.Plaque : pas au sol ou marche trop haute`)
			verifier(b.x2 - b.x1 >= 4 and b.z2 - b.z1 >= 4, `{ou}.Plaque : moins de 4 x 4 studs`)
		end
		local ecran = enfant(collecteur, NOMS.ecran, "Part", ou)
		if ecran then
			verifier(ecran.CFrame.LookVector:Dot(repere.LookVector) > 0.999, `{ou}.Ecran : face avant pas vers -Z`)
		end
	end

	local tapis = enfant(parcelle, NOMS.tapis, "Model", nom)
	if tapis then
		controlerTapis(tapis, Disposition.TAPIS, repere, `{nom}.Tapis`, 0)
	end

	local sous = {}
	local etages = enfant(parcelle, NOMS.etages, "Folder", nom)
	if etages then
		verifier(#etages:GetChildren() == #Disposition.ETAGES, `{nom}.{NOMS.etages} : {#etages:GetChildren()} étages`)
		for n in Disposition.ETAGES do
			for _, b in controlerEtage(etages, n, numero, repere, nom) do
				table.insert(sous, b)
			end
		end
	end
	SOUS_ETAGES[numero] = sous
	if collecteur then
		horsEtages(collecteur, repere, sous, `{nom}.{NOMS.collecteur}`)
	end

	local decor = enfant(parcelle, "Decor", "Folder", nom)
	if decor then
		decorLibre(decor, repere, `{nom}.Decor`)
		horsEtages(decor, repere, sous, `{nom}.Decor`)
		for _, d in decor:GetDescendants() do
			verifier(#d:GetTags() == 0 and next(d:GetAttributes()) == nil, `{nom}.Decor.{d.Name} : tag ou attribut`)
		end
	end

	local boutons = enfant(parcelle, NOMS.boutons, "Folder", nom)
	if boutons then
		verifier(#boutons:GetChildren() == nombreBoutons, `{nom} : {#boutons:GetChildren()} boutons`)
		for _, c in CHAINES do
			for id, emplacement in c.chaine.boutons do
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
	end

	local batiments = enfant(parcelle, NOMS.batiments, "Folder", nom)
	if batiments then
		verifier(#batiments:GetChildren() == nombreBatiments, `{nom} : {#batiments:GetChildren()} bâtiments`)
		for _, c in CHAINES do
			for id, emplacement in c.chaine.batiments do
				local ou = `{nom}.Batiments.{id}`
				local batiment = enfant(batiments, id, "Model", `{nom}.Batiments`)
				if not batiment then
					continue
				end
				etiquettes(batiment, ou, { [ATTRIBUTS.achatId] = id, [ATTRIBUTS.parcelle] = numero }, TAGS.batiment)
				local genre = Reglages.PAR_ID[id].effet.genre
				local p, exception = emplacement.position, nil
				if genre == "generateur" then
					-- Le bec : au-dessus de y = 4 (depuis le sol du bâtiment), sans dépasser l'axe du tapis de son étage. Il
					-- doit exister et regarder le tapis.
					local axe = Disposition.pointTapis(emplacement.distanceTapis, c.etage)
					local couloir = boiteDe(emplacement)
					couloir.x1, couloir.x2 = math.min(couloir.x1, axe.x), math.max(couloir.x2, axe.x)
					local becs = 0
					function exception(b)
						local dehors = math.min(math.abs(b.x1 - axe.x), math.abs(b.x2 - axe.x)) < 2
						if dehors then
							becs += 1
							verifier(
								b.y1 >= p.y + 4 - TOLERANCE and contient(couloir, b),
								`{ou} : bec trop bas ou trop long`
							)
						end
						return dehors
					end
					encombrement(batiment, repere, emplacement, ou, exception)
					verifier(becs == 1, `{ou} : {becs} becs au-dessus du tapis`)
				else
					encombrement(batiment, repere, emplacement, ou)
				end
				if genre == "ameliorateur" then
					local demi = c.chaine.tapis.largeur / 2
					local enX = emplacement.taille.x > emplacement.taille.z -- largeur du portique selon X
					local dx = if enX then demi else emplacement.taille.x / 2
					local dz = if enX then emplacement.taille.z / 2 else demi
					local zone =
						{ x1 = p.x - dx, x2 = p.x + dx, y1 = p.y + 1, y2 = p.y + 7, z1 = p.z - dz, z2 = p.z + dz }
					zoneLibre(batiment, repere, zone, ou)
				elseif id == "portail" then
					zoneLibre(batiment, repere, { x1 = -6, x2 = 6, y1 = 0, y2 = 9, z1 = -52, z2 = -50 }, ou)
				elseif genre == "arme" then
					-- Porte-arme : son présentoir, où Gameplay crée le ProximityPrompt.
					local presentoir = enfant(batiment, NOMS.porteArme, "Part", ou)
					if presentoir then
						etiquettes(presentoir, `{ou}.{NOMS.porteArme}`, { [ATTRIBUTS.achatId] = id }, TAGS.porteArme)
					end
				elseif id == "portail_securite" then
					-- Le champ de force bouche toute la porte (CHAMP_FORCE) ; Gameplay le rend solide.
					local champ = enfant(batiment, NOMS.champForce, "Part", ou)
					if champ then
						etiquettes(champ, `{ou}.{NOMS.champForce}`, {}, TAGS.champForce)
						exacte(champ, repere, Disposition.CHAMP_FORCE, `{ou}.{NOMS.champForce}`)
						verifier(
							not champ.CanQuery and champ.Transparency > 0,
							`{ou}.{NOMS.champForce} : CanQuery ou opaque`
						)
					end
				elseif Reglages.PAR_ID[id].categorie == "decoration" then
					-- Décoration (spec 2026-12-17-progression-parallele), quatre par niveau : présente (sinon `enfant` l'a
					-- signalée) et visible, pas un modèle vide ni transparent ; son emprise est contrôlée plus haut.
					local visibles = 0
					for _, d in batiment:GetDescendants() do
						if estPiece(d) and d.Transparency < 1 then
							visibles += 1
						end
					end
					verifier(visibles > 0, `{ou} : décoration sans pièce visible`)
				end
			end
		end
	end
end

-- Murs et hauteur d'étage (spec 2026-12-16-collecteur-rythme, « Décors et murs ») ---------------------------------------

-- Pièces d'un dossier (ou la pièce elle-même), avec leur boîte dans le repère de la parcelle, hors peinture au sol (dessus
-- à SOL_PEINT au plus au-dessus de `sol`).
local function relief(racine, repere, sol)
	local liste, pieces = {}, racine:GetDescendants()
	table.insert(pieces, racine)
	for _, piece in pieces do
		if estPiece(piece) then
			local b = boitePiece(piece, repere)
			if b.y2 > sol + SOL_PEINT + TOLERANCE then
				table.insert(liste, { piece = piece, boite = b })
			end
		end
	end
	return liste
end

-- L'intérieur des murs d'une chaîne : entre les faces intérieures de ses bâtiments « mur_… » (gauche, droite, avant,
-- fond selon leur position), sur toute la hauteur.
local function interieur(chaine)
	local i = { x1 = -math.huge, x2 = math.huge, y1 = -math.huge, y2 = math.huge, z1 = -math.huge, z2 = math.huge }
	for id, mur in chaine.batiments do
		if string.match(id, "^mur_") then
			local b = boiteDe(mur)
			if mur.taille.x < mur.taille.z then
				if mur.position.x < 0 then
					i.x1 = math.max(i.x1, b.x2)
				else
					i.x2 = math.min(i.x2, b.x1)
				end
			elseif mur.position.z < 0 then
				i.z1 = math.max(i.z1, b.z2)
			else
				i.z2 = math.min(i.z2, b.z1)
			end
		end
	end
	return i
end

-- Un bâtiment du mur : un mur, ou ce qui comble l'ouverture d'un mur (le portail).
local function dansLeMur(chaine, id)
	if string.match(id, "^mur_") then
		return true
	end
	local b = boiteDe(chaine.batiments[id])
	for _, mur in chaine.batiments do
		if mur.ouverture and contient(boiteDe(mur.ouverture), b) then
			return true
		end
	end
	return false
end

-- Une parcelle : chaque bâtiment et le décor tiennent dans la hauteur utile de leur étage et entre ses murs (le
-- garde-corps d'un étage, que les murs doublent une fois achetés, sur le plancher) ; toute pièce posée directement sous
-- la parcelle (l'enseigne, une Part hors des dossiers) tient dans la hauteur utile du bas ; la porte d'entrée, l'escalier
-- (marches et 6 studs au-dessus de chacune, jusqu'à la sortie de la trémie) et son palier d'arrivée restent libres de
-- toute pièce de la parcelle.
local DEGAGEMENT = 6 -- studs au-dessus d'une marche : un personnage y passe la tête
local function controlerMursEtHauteur(parcelle, repere, nom)
	local batiments = parcelle:FindFirstChild(NOMS.batiments)
	local etages = parcelle:FindFirstChild(NOMS.etages)
	for _, c in CHAINES do
		local n, chaine = c.etage, c.chaine
		local sol = if n == 0 then 0 else Disposition.ETAGES[n].hauteur
		local plafond, dedans = sol + Disposition.hauteurUtile(n), interieur(chaine)
		local etage = if n > 0 and etages then etages:FindFirstChild(`{NOMS.prefixeEtage}{n}`) else nil
		-- limites : la boîte où la pièce doit tenir en plan (nil : la hauteur seule).
		local function tenir(racine, ou, limites)
			for _, r in relief(racine, repere, sol) do
				verifier(
					r.boite.y2 <= plafond + TOLERANCE,
					`{ou} : {r.piece.Name} dépasse la hauteur utile ({plafond})`
				)
				if limites then
					verifier(contient(limites, r.boite), `{ou} : {r.piece.Name} dépasse les murs`)
				end
			end
		end
		for id, emplacement in chaine.batiments do
			verifier(
				emplacement.taille.y <= Disposition.hauteurUtile(n) or id == Disposition.ASCENSEUR.id, -- la cage traverse tout
				`Disposition : {id} plus haut que la hauteur utile`
			)
			local batiment = batiments and batiments:FindFirstChild(id)
			if batiment then
				tenir(batiment, `{nom}.Batiments.{id}`, if dansLeMur(chaine, id) then nil else dedans)
			end
		end
		-- Ce qui est toujours là : décor, collecteur et vente du bas ; vente, accessoires et garde-corps d'un étage.
		local dossiers = if n == 0
			then { "Decor", NOMS.collecteur, NOMS.vente }
			else { NOMS.vente, "Accessoires", "GardeCorps" }
		local plancher = if n > 0 then boiteDe(Disposition.ETAGES[n].plancher) else nil
		if plancher then
			plancher.y1, plancher.y2 = -math.huge, math.huge
		end
		for _, d in dossiers do
			local racine = if n == 0 then parcelle:FindFirstChild(d) else etage and etage:FindFirstChild(d)
			if racine then
				local limites = if d == "GardeCorps" then plancher else dedans
				tenir(racine, `{nom}.{d}{if n == 0 then "" else ` (étage {n})`}`, limites)
			end
		end
		if n == 0 then
			for _, enfant in parcelle:GetChildren() do
				if estPiece(enfant) then
					tenir(enfant, `{nom}.{enfant.Name}`, nil)
				end
			end
		end
	end

	-- Zones libres, contre toutes les pièces de la parcelle sauf l'escalier lui-même.
	local zones = { { nom = "la porte", boite = boiteDe(Disposition.PORTE) } }
	for n, plan in Disposition.ETAGES do
		local etage = etages and etages:FindFirstChild(`{NOMS.prefixeEtage}{n}`)
		local escalier = etage and etage:FindFirstChild("Escalier")
		local marches = 0
		for _, p in escalier and escalier:GetDescendants() or {} do
			if estPiece(p) and p.Name == "Marche" then
				marches += 1
				local b = boitePiece(p, repere)
				b.y1, b.y2 = b.y2, b.y2 + DEGAGEMENT
				table.insert(zones, { nom = `l'escalier (étage {n})`, boite = b })
			end
		end
		verifier(marches > 0, `{nom} : escalier de l'étage {n} sans marches`)
		local t = boiteDe(plan.tremie)
		local palier =
			{ x1 = t.x2, x2 = t.x2 + 5, y1 = plan.hauteur + SOL_PEINT, y2 = plan.hauteur + 7, z1 = t.z1, z2 = t.z2 }
		table.insert(zones, { nom = `le palier (étage {n})`, boite = palier })
	end
	for _, piece in parcelle:GetDescendants() do
		if not estPiece(piece) or piece:FindFirstAncestor("Escalier") then
			continue
		end
		local b = boitePiece(piece, repere)
		for i, zone in zones do
			-- Porte libre, sauf le champ de force du portail de sécurité, fait pour la boucher (zones[1] : la porte).
			if i == 1 and piece.Name == NOMS.champForce and piece:HasTag(TAGS.champForce) then
				continue
			end
			if b.y2 > zone.boite.y1 + SOL_PEINT + TOLERANCE then
				verifier(not seTouchent(zone.boite, b), `{nom} : {piece:GetFullName()} bouche {zone.nom}`)
			end
		end
	end
end
for numero, plan in Disposition.PARCELLES do
	local parcelle = parcelles:FindFirstChild(NOMS.prefixeParcelle .. numero)
	if parcelle then
		controlerMursEtHauteur(parcelle, repereDe(plan), parcelle.Name)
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
		horsEtages(decor, repereDe(plan), SOUS_ETAGES[numero] or {}, `Decor dans la parcelle {numero}`)
	end
	table.insert(racines, decor)
end

-- Les robots (construction Robots, ReplicatedStorage.Robots, spec 2026-12-13-robots-v2) : un Model par générateur de
-- tout l'immeuble (Reglages.CATALOGUE), PrimaryPart Corps sans rotation, au plus 10 pièces visibles (V3 : rôle lisible) ;
-- un dossier de marque par améliorateur de son étage, au plus 3 pièces, invisibles, attributs Couleur / Matiere / Cible
-- valides ; ni script ni MeshPart, rien ne collisionne ni ne reçoit de requête ; attaches PivotArme et PointTir dans
-- Corps (contrat des animations) ; tout tient dans 2,4 studs de côté, dessous à y = 0.
-- Version corrompue (RobotsCorrompus, spec 2026-12-15-combats) : les mêmes robots, sans marques, yeux rouges lumineux,
-- lumière et particules de corruption permises dans Corps.
-- Rend le nombre de pièces visibles de tous les robots neufs.
local YEUX = { Oeil = true, Phare = true, Cerveau = true } -- ce qui rougit chez un robot corrompu
local function controlerRobots(nomRacine, corrompus)
	local COTE, VISIBLES, PAR_MARQUE = 2.4, 10, 3
	local CLASSES_ROBOT = { Model = true, Folder = true, Part = true, Attachment = true }
	if corrompus then -- effets de la corruption, dans Corps
		CLASSES_ROBOT.PointLight, CLASSES_ROBOT.ParticleEmitter = true, true
	end
	local racines = roblox.deserializeModel(fs.readFile(`{DOSSIER}/{nomRacine}.rbxm`))
	local racine = racines[1]
	if
		not verifier(
			#racines == 1 and racine.Name == nomRacine and racine.ClassName == "Folder",
			`{nomRacine}.rbxm : une seule racine, le dossier « {nomRacine} »`
		)
	then
		return 0
	end
	local generateurs = {}
	for _, achat in Reglages.CATALOGUE do
		if achat.effet.genre == "generateur" then
			table.insert(generateurs, achat.id)
		end
	end
	verifier(
		#racine:GetChildren() == #generateurs,
		`{nomRacine} : {#racine:GetChildren()} robots au lieu de {#generateurs}`
	)
	local total = 0
	for _, id in generateurs do
		local robot = enfant(racine, id, "Model", nomRacine)
		if not robot then
			continue
		end
		local ameliorateurs = {}
		for _, achat in Reglages.catalogue(Reglages.ETAGE_DE[id]) do
			if achat.effet.genre == "ameliorateur" then
				table.insert(ameliorateurs, achat.id)
			end
		end
		local ou = `{nomRacine}.{id}`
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
			-- Contrat des animations (en-tête de Robots.luau) : les deux attaches de Corps, dans la boîte du robot.
			for _, nom in { "PivotArme", "PointTir" } do
				local attache = enfant(corps, nom, "Attachment", ou)
				if attache then
					local p = r * attache.CFrame
					verifier(
						math.abs(p.X) <= 1.2 + TOLERANCE
							and math.abs(p.Z) <= 1.2 + TOLERANCE
							and p.Y >= 0
							and p.Y <= 2.4 + TOLERANCE,
						`{ou}.Corps.{nom} : hors du robot`
					)
				end
			end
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
				if corrompus and YEUX[e.Name] then
					verifier(
						e.Material == roblox.Enum.Material.Neon and e.Color.R > 0.9 and e.Color.G < 0.3,
						`{ou}.{e.Name} : un œil corrompu est rouge et lumineux`
					)
				end
			else
				verifier(
					not corrompus and e.Name == "Marques" and e.ClassName == "Folder",
					`{ou}.{e.Name} : enfant inattendu`
				)
			end
		end
		verifier(pieces <= VISIBLES, `{ou} : {pieces} pièces visibles au lieu de {VISIBLES} au plus`)
		verifier(noms.Oeil or noms.Phare or noms.Cerveau, `{ou} : ni Oeil, ni Phare, ni Cerveau (ses yeux)`)
		total += pieces
		if corrompus then
			continue
		end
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
local piecesRobots = controlerRobots("Robots", false)
local piecesCorrompus = controlerRobots(NOMS.robotsCorrompus, true)

-- Les armes (construction Armes, ServerStorage.Armes, spec 2026-12-16-armes-course-portail) : un Tool par arme, nommé
-- par son id, avec sa Part « Handle » ; toute autre pièce est rangée sous le Handle et soudée à lui (Weld dans la pièce,
-- C0 = sa place dans le repère du Handle : une WeldConstraint écrite par Lune la ramenait au centre du Handle). Ni script ni pièce ancrée, rien ne collisionne, ne reçoit Touched ni de requête ; au plus 5 pièces (copiées
-- sur les porte-armes).
do
	local CLASSES_ARME = { Folder = true, Tool = true, Part = true, Weld = true }
	local racines = roblox.deserializeModel(fs.readFile(`{DOSSIER}/{NOMS.armes}.rbxm`))
	local racine = racines[1]
	if
		verifier(
			#racines == 1 and racine.Name == NOMS.armes and racine.ClassName == "Folder",
			`{NOMS.armes}.rbxm : une seule racine, le dossier « {NOMS.armes} »`
		)
	then
		verifier(#racine:GetChildren() == nombreArmes, `{NOMS.armes} : {#racine:GetChildren()} armes`)
		for _, achat in Reglages.CATALOGUE do
			local outil = if achat.effet.genre == "arme" then enfant(racine, achat.id, "Tool", NOMS.armes) else nil
			local handle = outil and enfant(outil, "Handle", "Part", `{NOMS.armes}.{achat.id}`)
			if not handle then
				continue
			end
			verifier(
				outil.RequiresHandle and #outil:GetChildren() == 1,
				`{NOMS.armes}.{achat.id} : Handle seul attendu`
			)
			local pieces = 0
			for _, d in outil:GetDescendants() do
				local ou = d:GetFullName()
				verifier(CLASSES_ARME[d.ClassName], `{ou} : classe {d.ClassName} non prévue`)
				if d:IsA("BasePart") then
					pieces += 1
					verifier(
						not d.Anchored and not d.CanCollide and not d.CanTouch and not d.CanQuery,
						`{ou} : ancré ou solide`
					)
					verifier(d.Massless, `{ou} : alourdit le personnage`)
					if d ~= handle then
						local soudure = d:FindFirstChildOfClass("Weld")
						local ecart = if soudure
							then (handle.CFrame * soudure.C0 * soudure.C1:Inverse()).Position - d.CFrame.Position
							else nil
						verifier(
							d.Parent == handle
								and soudure
								and soudure.Part0 == handle
								and soudure.Part1 == d
								and ecart
								and ecart.Magnitude < 1e-3,
							`{ou} : pas soudée au Handle à sa place`
						)
					end
				end
			end
			verifier(pieces <= 5, `{NOMS.armes}.{achat.id} : {pieces} pièces`)
		end
	end
end

-- La carte : l'arène (spec 2026-12-15-combats) et le tower defense (spec 2026-12-22-tower-defense) ont chacun une seule
-- entrée, une part sur la place, taguée, avec un ProximityPrompt actif.
local function tagues(tag)
	local liste = {}
	for _, d in carte:GetDescendants() do
		if d:HasTag(tag) then
			table.insert(liste, d)
		end
	end
	return liste
end
for _, tag in { TAGS.entreeArene, TAGS.entreeTD } do
	local entrees = tagues(tag)
	if verifier(#entrees == 1, `Carte : {#entrees} {tag} au lieu d'une`) then
		local entree = entrees[1]
		if verifier(entree:IsA("BasePart"), `{tag} : pas une part`) then
			local c, p = entree.CFrame.Position, Disposition.PLACE
			verifier(math.abs(c.X) <= p.x / 2 and math.abs(c.Z) <= p.z / 2, `{tag} : hors de la place centrale`)
			local invites = 0
			for _, e in entree:GetChildren() do
				if e.ClassName == "ProximityPrompt" then
					invites += 1
					verifier(
						e.Enabled and e.MaxActivationDistance >= 8,
						`{tag} : ProximityPrompt inactif ou trop court`
					)
				end
			end
			verifier(invites == 1, `{tag} : {invites} ProximityPrompt au lieu d'un`)
		end
	end
end

-- Le bâtiment du tower defense et le panneau du classement tiennent dans leurs emprises ; devant la porte, le joueur a la
-- place de se tenir ; le panneau regarde la place, est assez grand pour trois colonnes, et reste vide (UI l'écrit).
local TD = Disposition.TOWER_DEFENSE
local fort, tableau =
	enfant(carte, "TowerDefense", "Folder", NOMS.carte), enfant(carte, "Classement", "Folder", NOMS.carte)
if fort then
	encombrement(fort, MONDE, TD.entree, "Carte.TowerDefense")
	local porte = tagues(TAGS.entreeTD)[1]
	verifier(porte and porte:IsDescendantOf(fort), "EntreeTD : hors du bâtiment du tower defense")
	local x = TD.entree.position.x + TD.entree.taille.x / 2
	zoneLibre(
		carte,
		MONDE,
		{ x1 = x, x2 = x + 10, y1 = 0.6, y2 = 8, z1 = -4, z2 = 4 },
		"Devant la porte du tower defense"
	)
end
if tableau then
	encombrement(tableau, MONDE, TD.panneau, "Carte.Classement")
	local ecrans = tagues(TAGS.panneauClassement)
	if verifier(#ecrans == 1, `Carte : {#ecrans} PanneauClassement au lieu d'un`) then
		local ecran = ecrans[1]
		verifier(
			ecran.ClassName == "Part" and ecran:IsDescendantOf(tableau),
			"PanneauClassement : pas une Part du panneau"
		)
		verifier(ecran.CFrame.LookVector.X > 0.999, "PanneauClassement : face avant pas vers la place (+X)")
		verifier(ecran.Size.X >= 18 and ecran.Size.Y >= 12, "PanneauClassement : trop petit pour trois colonnes")
		verifier(#ecran:GetChildren() == 0, "PanneauClassement : World n'y met rien")
	end
end

-- Les arènes (construction Arenes, Workspace.Monde.Arenes, spec 2026-12-15-combats) : un Model par parcelle, origine à
-- Disposition.ARENES[n], loin du terrain et des autres arènes ; un sol porte toute ARENE.taille (dessus à y = 0), un
-- plancher porte le joueur à la tribune (HumanoidRootPart 3 studs au-dessus), les emplacements des robots sont libres
-- (2,4 studs de côté x ARENE.echelle, le double pour le boss du premier emplacement ennemi), une enceinte ferme le sol.
local arenes = charger(NOMS.arenes, "Folder")
local piecesArenes = communs(arenes)
couchesDistinctes(arenes, NOMS.arenes)
table.insert(racines, arenes)
verifier(#arenes:GetChildren() == Reglages.PARCELLES, `Arenes : {#arenes:GetChildren()} arènes`)
local ARENE, boitesArenes = Disposition.ARENE, {}
for numero, o in Disposition.ARENES do
	local ou = `Arenes.{NOMS.prefixeArene}{numero}`
	local arene = enfant(arenes, `{NOMS.prefixeArene}{numero}`, "Model", "Arenes")
	if not arene then
		continue
	end
	verifier(#arene:GetTags() == 0 and next(arene:GetAttributes()) == nil, `{ou} : tag ou attribut`)
	local repere = roblox.CFrame.new(o.x, o.y, o.z)
	local demiX, demiZ = ARENE.taille.x / 2, ARENE.taille.z / 2
	local sol, tribune, total = false, false, nil
	local tr = ARENE.tribune.position
	for _, piece in arene:GetDescendants() do
		if not estPiece(piece) then
			continue
		end
		local b = boitePiece(piece, repere)
		if piece.CanCollide then
			sol = sol
				or (
					presque(b.y2, 0)
					and b.x1 <= -demiX + TOLERANCE
					and b.x2 >= demiX - TOLERANCE
					and b.z1 <= -demiZ + TOLERANCE
					and b.z2 >= demiZ - TOLERANCE
				)
			tribune = tribune
				or (
					math.abs(b.y2 - (tr.y - 3)) < 0.2
					and b.x1 <= tr.x
					and b.x2 >= tr.x
					and b.z1 <= tr.z
					and b.z2 >= tr.z
				)
		end
		if b.y2 > SOL_PEINT then
			for k, e in ARENE.joueurs do
				local d = 1.2 * ARENE.echelle
				local zone = { x1 = e.x - d, x2 = e.x + d, y1 = e.y, y2 = e.y + 2 * d, z1 = e.z - d, z2 = e.z + d }
				verifier(not seTouchent(zone, b), `{ou} : {piece.Name} sur l'emplacement du robot {k} du joueur`)
			end
			for k, e in ARENE.ennemis do
				local d = (if k == 1 then 2.4 else 1.2) * ARENE.echelle -- le boss, deux fois plus grand, au premier emplacement
				local zone = { x1 = e.x - d, x2 = e.x + d, y1 = e.y, y2 = e.y + 2 * d, z1 = e.z - d, z2 = e.z + d }
				verifier(not seTouchent(zone, b), `{ou} : {piece.Name} sur l'emplacement de l'ennemi {k}`)
			end
		end
		if total then
			for _, axe in AXES do
				total[axe[1]] = math.min(total[axe[1]], b[axe[1]])
				total[axe[2]] = math.max(total[axe[2]], b[axe[2]])
			end
		else
			total = b
		end
	end
	verifier(sol, `{ou} : aucun sol ne porte toute la taille de l'arène`)
	verifier(tribune, `{ou} : aucun plancher sous le joueur à la tribune`)
	if total then
		verifier(
			total.x1 < -demiX and total.x2 > demiX and total.z1 < -demiZ and total.z2 > demiZ,
			`{ou} : pas d'enceinte`
		)
		-- Dans le monde : hors du terrain (au-delà de la haie et de l'horizon proche) et loin des autres arènes.
		local monde = {
			x1 = total.x1 + o.x,
			x2 = total.x2 + o.x,
			y1 = total.y1 + o.y,
			y2 = total.y2 + o.y,
			z1 = total.z1 + o.z,
			z2 = total.z2 + o.z,
		}
		verifier(monde.z1 > Disposition.TERRAIN.z / 2 + 100 or monde.y1 > 100, `{ou} : trop près de la carte`)
		for k, autre in boitesArenes do
			verifier(not seTouchent(autre, monde), `{ou} : touche l'arène {k}`)
		end
		table.insert(boitesArenes, monde)
	end
end

-- Les terrains du tower defense (construction TerrainsTD, ServerStorage.TerrainsTD, contrat en tête de Disposition) : un
-- Model par carte de Reglages, pivot à l'origine, dans l'emprise et le budget ; une zone de jeu plate et vide hors de la
-- base, le chemin visible sur tout son tracé, un portail ouvert au bout, une enceinte fermée. Rend un résumé.
local function controlerTerrain(terrain, id)
	local ou, plan = `{NOMS.terrainsTD}.{id}`, TD.cartes[id]
	local CLASSES_TERRAIN = {
		Model = true,
		Folder = true,
		Part = true,
		WedgePart = true,
		MeshPart = true,
		SurfaceAppearance = true,
		PointLight = true,
		ParticleEmitter = true,
		Attachment = true,
	}
	local pivot = terrain.WorldPivotData
	verifier(
		terrain.PrimaryPart == nil and pivot ~= nil and pivot == roblox.CFrame.new(0, 0, 0),
		`{ou} : pivot ailleurs qu'à l'origine`
	)
	verifier(terrain.ModelStreamingMode.Name == "PersistentPerPlayer", `{ou} : ModelStreamingMode`)
	verifier(#terrain:GetTags() == 0 and next(terrain:GetAttributes()) == nil, `{ou} : tag ou attribut`)
	local zx, zz = TD.zone.x / 2, TD.zone.z / 2
	local emprise = boiteDe({ position = { x = 0, y = -20, z = 0 }, taille = TD.emprise })
	local zone = { x1 = -zx, x2 = zx, y1 = 0.2, y2 = emprise.y2 - 2, z1 = -zz, z2 = zz } -- le ciel est au-dessus
	local sol = terrain:FindFirstChild("Sol")
	verifier(sol and (sol.ClassName == "Model" or sol:IsA("BasePart")), `{ou} : Sol absent`)
	local base = enfant(terrain, NOMS.baseTD, "Model", ou)
	local portail = enfant(terrain, NOMS.portailTD, "Model", ou)

	local pieces, lumieres, emetteurs, rythme = 0, 0, 0, 0
	local porteur, chaussee, murs = false, {}, {}
	for _, d in terrain:GetDescendants() do
		local chemin = d:GetFullName()
		verifier(CLASSES_TERRAIN[d.ClassName], `{chemin} : classe {d.ClassName} non prévue`)
		verifier(#d:GetTags() == 0 and next(d:GetAttributes()) == nil, `{chemin} : tag ou attribut`)
		if d.ClassName == "PointLight" then
			lumieres += 1
			verifier(not d.Shadows and d.Range <= 60, `{chemin} : lumière à ombres ou de trop grande portée`)
		elseif d.ClassName == "ParticleEmitter" then
			emetteurs += 1
			rythme += d.Rate
		elseif estPiece(d) then
			pieces += 1
			local b = boitePiece(d, MONDE)
			verifier(d.Anchored and not d.CanTouch, `{chemin} : non ancré ou CanTouch`)
			verifier(contient(emprise, b), `{chemin} : hors de l'emprise`)
			verifier(d.Transparency < 1 or d.Name == "Enceinte", `{chemin} : invisible`)
			if d.CanCollide and b.y2 > 0.2 and not seTouchent(zone, b) then
				table.insert(murs, b)
			end
			if not (base and d:IsDescendantOf(base)) then
				verifier(not seTouchent(zone, b), `{chemin} : dans la zone de jeu`)
			end
			if sol and (d == sol or d:IsDescendantOf(sol)) then
				porteur = porteur
					or d.CanCollide
						and presque(b.y2, 0)
						and b.x1 <= -zx + TOLERANCE
						and b.x2 >= zx - TOLERANCE
						and b.z1 <= -zz + TOLERANCE
						and b.z2 >= zz - TOLERANCE
				if d.Name == "Bord" then
					table.insert(chaussee, b)
				end
			end
		end
	end
	verifier(porteur, `{ou}.Sol : aucun sol plat à y = 0 ne porte toute la zone`)
	verifier(pieces <= BUDGET_TERRAIN.pieces, `{ou} : {pieces} pièces ({BUDGET_TERRAIN.pieces} au plus)`)
	verifier(lumieres <= BUDGET_TERRAIN.lumieres, `{ou} : {lumieres} lumières ({BUDGET_TERRAIN.lumieres} au plus)`)
	verifier(
		emetteurs <= BUDGET_TERRAIN.emetteurs,
		`{ou} : {emetteurs} émetteurs ({BUDGET_TERRAIN.emetteurs} au plus)`
	)
	verifier(rythme <= BUDGET_TERRAIN.rythme, `{ou} : {rythme} particules par seconde`)

	-- Le chemin peint : sur les deux bords et l'axe du tracé, et nulle part au-delà de sa largeur.
	local demi, aire = TD.largeurChemin / 2, 0
	local longueur = Disposition.longueurLigne(plan.chemin)
	for d = 0.5, longueur - 0.5, 1 do
		local p, i = Disposition.pointLigne(plan.chemin, d)
		local enX = plan.chemin[i].x ~= plan.chemin[i + 1].x
		for _, cote in { -demi + 0.1, 0, demi - 0.1 } do
			local x, z = p.x + (if enX then 0 else cote), p.z + (if enX then cote else 0)
			local peint = false
			for _, b in chaussee do
				peint = peint or x >= b.x1 and x <= b.x2 and z >= b.z1 and z <= b.z2
			end
			verifier(peint, `{ou} : chemin non peint à {d} studs du départ`)
		end
	end
	for _, b in chaussee do
		aire += (b.x2 - b.x1) * (b.z2 - b.z1)
	end
	verifier(
		math.abs(aire - longueur * TD.largeurChemin) < 1,
		`{ou} : chemin peint de {aire} studs², pas la largeur du plan`
	)

	if base then
		encombrement(base, MONDE, plan.base, `{ou}.Base`)
		verifier(base.PrimaryPart ~= nil, `{ou}.Base : sans PrimaryPart`)
		for k, a in plan.apparitions do
			local joueur = { x1 = a.x - 1.5, x2 = a.x + 1.5, y1 = 0.3, y2 = 6, z1 = a.z - 1.5, z2 = a.z + 1.5 }
			zoneLibre(base, MONDE, joueur, `{ou} : apparition {k}`)
		end
	end
	if portail then
		-- Contre le début du chemin (côté -X du terrain), son ouverture libre sur la largeur d'un boss.
		local a, proche = plan.chemin[1], false
		for _, p in portail:GetDescendants() do
			if estPiece(p) then
				local b = boitePiece(p, MONDE)
				proche = proche or b.x2 >= a.x - 1 and b.z1 <= a.z and b.z2 >= a.z
			end
		end
		verifier(proche, `{ou}.Portail : pas contre le début du chemin`)
		local passage = { x1 = a.x - 2.5, x2 = a.x, y1 = 0.4, y2 = 8, z1 = a.z - 3.6, z2 = a.z + 3.6 }
		zoneLibre(portail, MONDE, passage, `{ou}.Portail`)
	end
	-- Enceinte : sur chaque côté, un mur solide du sol à 10 studs au moins, à un stud de la zone au plus, sur toute sa longueur.
	for _, cote in { { "x", 1 }, { "x", -1 }, { "z", 1 }, { "z", -1 } } do
		local axe, s = cote[1], cote[2]
		local bord, autre, long =
			if axe == "x" then zx else zz, if axe == "x" then "z" else "x", if axe == "x" then zz else zx
		local ferme = false
		for _, b in murs do
			local face = if s > 0 then b[axe .. "1"] else -b[axe .. "2"]
			ferme = ferme
				or face >= bord - TOLERANCE
					and face <= bord + 1
					and b.y1 <= 0.2
					and b.y2 >= 10
					and b[autre .. "1"] <= -long + TOLERANCE
					and b[autre .. "2"] >= long - TOLERANCE
		end
		verifier(ferme, `{ou} : enceinte ouverte côté {if s > 0 then "+" else "-"}{axe}`)
	end
	return `{id} {pieces} pièces, {lumieres} lumières, {emetteurs} émetteurs ({rythme}/s)`
end
local terrains, resumeTerrains = charger(NOMS.terrainsTD, "Folder"), {}
verifier(
	#terrains:GetChildren() == #Reglages.TOWER_DEFENSE.cartes,
	`{NOMS.terrainsTD} : {#terrains:GetChildren()} terrains au lieu de {#Reglages.TOWER_DEFENSE.cartes}`
)
for _, c in Reglages.TOWER_DEFENSE.cartes do
	local terrain = enfant(terrains, c.id, "Model", NOMS.terrainsTD)
	if terrain then
		couchesDistinctes(terrain, `{NOMS.terrainsTD}.{c.id}`)
		table.insert(resumeTerrains, controlerTerrain(terrain, c.id))
	end
end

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
		[TAGS.etage] = Reglages.PARCELLES * #Disposition.ETAGES,
		[TAGS.entreeArene] = 1,
		[TAGS.entreeTD] = 1,
		[TAGS.panneauClassement] = 1,
		[TAGS.porteArme] = Reglages.PARCELLES * nombreArmes,
		[TAGS.champForce] = Reglages.PARCELLES,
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

local total = piecesCarte + piecesParcelles + piecesDecor + piecesArenes
verifier(total <= BUDGET, "budget de pièces dépassé")
print(
	`Pièces : {piecesCarte} (carte) + {piecesParcelles} (parcelles) + {piecesDecor} (décor) + {piecesArenes} (arènes) = {total}`
)
print(
	`Robots : {piecesRobots} pièces visibles pour les robots neufs (hors marques), {piecesCorrompus} pour les corrompus`
)
print(`Terrains du tower defense : {table.concat(resumeTerrains, " ; ")}`)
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
