--!strict
-- Plan du monde : où se trouve chaque chose. World pose la carte d'après ce plan, Gameplay et UI le lisent.
--
-- DONNÉES PURES : ce module ne dépend de rien (ni game, ni Vector3, ni require). Il se charge donc aussi dans Lune :
--   local luau, fs = require("@lune/luau"), require("@lune/fs")
--   local Disposition = luau.load(fs.readFile("src/partage/Disposition.luau"))()
-- (de même pour Reglages.luau), et dans Studio par require(ReplicatedStorage.Partage.Disposition).
--
-- REPÈRES (studs)
-- - Monde : le dessus du sol est à y = 0, la place centrale est centrée sur l'origine.
-- - Parcelle : origine au centre, sur le dessus de sa dalle (y local = 0). L'entrée est du côté -Z, tournée vers la
--   place ; le fond est côté +Z ; -X est à gauche et +X à droite sur le plan, entrée en bas.
--   La dalle fait TAILLE_PARCELLE.x x 0,5 x TAILLE_PARCELLE.z et descend de y local = 0 à -0,5 (donc posée sur le sol).
-- - Du local au monde : CFrame.new(p.x, p.y, p.z) * CFrame.Angles(0, math.rad(lacet), 0), avec p et lacet pris dans
--   PARCELLES[n]. Sans CFrame : Disposition.versMonde(n, point).
-- - Position : centre de la base (y local = 0 : au sol), sauf APPARITION et les points du tapis (y réel).
-- - Taille : encombrement maximal le long des axes X, Y, Z DE LA PARCELLE, donc déjà tourné ; rien ne doit en dépasser.
--   Seule exception : le bec d'un générateur peut s'avancer au-dessus du tapis, jusqu'à son axe, à y local >= 4.
-- - Lacet : degrés autour de Y dans le repère de la parcelle ; l'avant d'un bâtiment est son -Z local. L'avant d'un
--   générateur regarde le tapis, celui d'un améliorateur et de la vente suit le sens du tapis.
-- - Un améliorateur est un portique qui enjambe le tapis : libre au moins de y = 1 à y = 7 sur la largeur du tapis
--   (pièces d'au plus 2 studs de haut, et un joueur passe dessous).
--
-- INSTANCES, ATTRIBUTS ET TAGS : posés par World, sauf mention contraire. Chaînes exactes dans NOMS, ATTRIBUTS, TAGS.
--   Workspace.Monde.Carte (monde/Carte.rbxm) : Model du sol (TERRAIN) et de la place (PLACE)
--     Apparition : SpawnLocation au centre, seule de la carte (Neutral, Duration 0)
--   Workspace.Monde.Parcelles (monde/Parcelles.rbxm) : Model
--     Parcelle1 … Parcelle6 : Model, tag « Parcelle », attributs :
--         Parcelle : number (1 à 6)
--         ProprietaireId : number, UserId du propriétaire ou 0 (libre). World pose 0, Gameplay l'écrit.
--         ProprietaireNom : string, DisplayName ou "". World pose "", Gameplay l'écrit.
--       Dalle : Part
--       Tapis : Model, trois tronçons droits qui se rejoignent aux TAPIS.points. Leurs bandes (dessus à TAPIS.dessus)
--         emportent le joueur à Reglages.TAPIS.vitesse par leur Velocity, sans script ; flèches en Beam qui défilent.
--       Vente : Model à VENTE, où finit le tapis ; toujours visible
--       Enseigne : Part à ENSEIGNE, toujours visible ; UI y affiche ProprietaireNom (SurfaceGui côté client, face avant)
--       Boutons : Folder
--         <id d'achat> : Part (une seule), tag « Bouton », attributs AchatId : string et Parcelle : number.
--             Anchored, CanCollide = false, CanTouch = true. Gameplay écoute son Touched ; UI y accroche le
--             BillboardGui du nom et du prix (lus dans Reglages.PAR_ID). World n'y écrit aucun texte.
--       Batiments : Folder
--         <id d'achat> : Model, tag « Batiment », attributs AchatId : string et Parcelle : number.
--             Toutes ses parts Anchored et CanTouch = false. Il contient tout ce qui doit disparaître avec lui.
--   Aucun script dans la carte. Le point d'apparition d'une parcelle n'a pas d'instance : Gameplay place le personnage
--   avec APPARITION. Les pièces n'existent pas côté serveur : chaque client les crée et les anime chez lui.
--   Player (posé par Gameplay) : attribut Parcelle : number (1 à 6), absent tant qu'aucune parcelle n'est attribuée.
--
-- MASQUER ET MONTRER : World livre TOUS les boutons et bâtiments visibles et à leur place, dans les six parcelles.
--   Au démarrage, Gameplay garde une référence à chacun puis met son Parent à nil : c'est l'état masqué (ni vu, ni
--   touché, absent chez les clients). Montrer = remettre le Parent à Boutons ou Batiments de sa parcelle. Jamais de
--   transparence ni de destruction.
--   - Parcelle libre : aucun bouton, aucun bâtiment.
--   - Bâtiment montré : son achat est fait (dont l'achat offert, qui n'a pas de bouton).
--   - Bouton montré : Regles.boutonVisible (prérequis faits, achat pas encore fait), même si l'argent manque.
--   Côté client (UI), un bouton ou un bâtiment apparaît et disparaît donc par
--   CollectionService:GetInstanceAddedSignal(tag) / GetInstanceRemovedSignal(tag), plus GetTagged(tag) au démarrage.

export type Point = { x: number, y: number, z: number }
export type Parcelle = { position: Point, lacet: number }
export type Emplacement = { position: Point, taille: Point, lacet: number }
export type Batiment = {
	position: Point,
	taille: Point,
	lacet: number,
	-- Distance depuis le début du tapis : où la pièce d'un générateur y tombe, ou l'axe d'un améliorateur. Décor : nil.
	distanceTapis: number?,
	-- Générateur face à face : la pièce naît ce nombre de studs plus loin que distanceTapis (voir departTapis). Sinon nil.
	decalage: number?,
}

local Disposition = {}

Disposition.NOMS = {
	monde = "Monde",
	carte = "Carte",
	apparition = "Apparition",
	parcelles = "Parcelles",
	prefixeParcelle = "Parcelle", -- suivi du numéro
	dalle = "Dalle",
	tapis = "Tapis",
	vente = "Vente",
	enseigne = "Enseigne",
	boutons = "Boutons",
	batiments = "Batiments",
}

Disposition.ATTRIBUTS = {
	parcelle = "Parcelle",
	proprietaireId = "ProprietaireId",
	proprietaireNom = "ProprietaireNom",
	achatId = "AchatId",
}

Disposition.TAGS = {
	parcelle = "Parcelle",
	bouton = "Bouton",
	batiment = "Batiment",
}

local function point(x: number, y: number, z: number): Point
	return { x = x, y = y, z = z }
end

-- Le monde -----------------------------------------------------------------------------------------------------------

Disposition.TERRAIN = point(340, 4, 310) -- sol, centré en x et z, dessus à y = 0
Disposition.PLACE = point(304, 0, 60) -- place centrale, centrée sur l'origine, entre les deux rangées
Disposition.TAILLE_PARCELLE = point(88, 0, 104)

-- Deux rangées de trois, entrées face à la place ; 20 studs entre deux voisines.
local PARCELLES: { Parcelle } = {
	{ position = point(-108, 0.5, 82), lacet = 0 },
	{ position = point(0, 0.5, 82), lacet = 0 },
	{ position = point(108, 0.5, 82), lacet = 0 },
	{ position = point(-108, 0.5, -82), lacet = 180 },
	{ position = point(0, 0.5, -82), lacet = 180 },
	{ position = point(108, 0.5, -82), lacet = 180 },
}
Disposition.PARCELLES = PARCELLES

--- Point du monde d'un point local de la parcelle (même rotation que CFrame.Angles(0, math.rad(lacet), 0)).
function Disposition.versMonde(parcelle: number, p: Point): Point
	local repere = PARCELLES[parcelle]
	local angle = math.rad(repere.lacet)
	local cos, sin = math.cos(angle), math.sin(angle)
	return point(
		repere.position.x + p.x * cos + p.z * sin,
		repere.position.y + p.y,
		repere.position.z - p.x * sin + p.z * cos
	)
end

-- Une parcelle : le tapis --------------------------------------------------------------------------------------------

-- Tapis en U : les générateurs bordent la première branche, les améliorateurs enjambent la base et la seconde branche.
-- Dessus visible de la bande : le joueur y est porté, les pièces y roulent (pointTapis), Parcelles.luau y pose la bande.
local DESSUS = 1.2
local POINTS: { Point } =
	{ point(-20, DESSUS, 40), point(-20, DESSUS, -24), point(20, DESSUS, -24), point(20, DESSUS, 40) }
Disposition.TAPIS = {
	points = POINTS, -- axe du tapis, sur le dessus de la bande (y = dessus), du début à la vente
	largeur = 4, -- bords compris ; le tapis dépasse d'une demi-largeur à chaque bout et aux angles
	dessus = DESSUS,
}

local function longueurTroncon(a: Point, b: Point): number
	return math.sqrt((b.x - a.x) ^ 2 + (b.z - a.z) ^ 2)
end

function Disposition.longueurTapis(): number
	local longueur = 0
	for i = 1, #POINTS - 1 do
		longueur += longueurTroncon(POINTS[i], POINTS[i + 1])
	end
	return longueur
end

--- Point local du dessus du tapis à cette distance du début (bornée aux bouts). Position d'une pièce à l'instant t :
--- pointTapis(BATIMENTS[generateur].distanceTapis + Reglages.TAPIS.vitesse * (t - depart)).
function Disposition.pointTapis(distance: number): Point
	local reste = math.max(0, distance)
	for i = 1, #POINTS - 1 do
		local a, b = POINTS[i], POINTS[i + 1]
		local longueur = longueurTroncon(a, b)
		if reste <= longueur then
			local part = reste / longueur
			return point(a.x + (b.x - a.x) * part, a.y, a.z + (b.z - a.z) * part)
		end
		reste -= longueur
	end
	local fin = POINTS[#POINTS]
	return point(fin.x, fin.y, fin.z)
end

-- Une parcelle : ce qui est toujours là ------------------------------------------------------------------------------

Disposition.VENTE = { position = point(20, 0, 45), taille = point(10, 8, 6), lacet = 180 } :: Emplacement

-- Le point de vente : le robot disparaît, et son argent est compté, quand son avant touche la bouche jaune de la vente
-- (pièce « Bouche » de Parcelles.luau : sa face côté tapis est à BOUCHE studs de VENTE.position.z). Une seule source :
-- Regles.dureeTrajet (le serveur crédite à cet instant) et l'animation des robots (le client les retire à cette distance).
-- Le dernier tronçon du tapis va en +Z et vise la bouche, au même x que VENTE.
local BOUCHE = 0.2 -- studs
local DEMI_ROBOT = 1.2 -- studs : un robot tient dans 2,4 studs (contrat World)

--- Distance sur le tapis où le robot passe la bouche de la vente (au-delà du bout du tapis : il continue tout droit).
function Disposition.distanceVente(): number
	local fin = POINTS[#POINTS]
	return Disposition.longueurTapis() + (Disposition.VENTE.position.z - BOUCHE - fin.z) - DEMI_ROBOT
end

--- Distance du tapis où naît la pièce d'un générateur : distanceTapis, plus le décalage des générateurs face à face (deux
--- robots nés au même instant au même point se chevaucheraient). Sert à la durée du trajet et à l'animation.
function Disposition.departTapis(generateurId: string): number
	local batiment = Disposition.BATIMENTS[generateurId]
	return (batiment.distanceTapis or 0) + (batiment.decalage or 0)
end
Disposition.ENSEIGNE = { position = point(-20, 0, -50), taille = point(12, 8, 2), lacet = 0 } :: Emplacement

-- Le propriétaire y apparaît, tourné vers son usine. y est la hauteur du HumanoidRootPart ; taille : zone laissée libre.
Disposition.APPARITION = { position = point(0, 3, -42), taille = point(6, 0, 6), lacet = 180 } :: Emplacement

-- Une parcelle : boutons et bâtiments, par identifiant d'achat -------------------------------------------------------

local BOUTONS: { [string]: Emplacement } = {}
local BATIMENTS: { [string]: Batiment } = {}

local function bouton(id: string, x: number, z: number)
	BOUTONS[id] = { position = point(x, 0, z), taille = point(4, 0.5, 4), lacet = 0 }
end

-- Générateurs : cinq de chaque côté de la première branche, face au tapis. Le premier est l'achat offert.
for rang, id in
	{
		"presse_boulons",
		"presse_engrenages",
		"atelier_cables",
		"atelier_moteurs",
		"atelier_batteries",
		"atelier_capteurs",
		"atelier_bras",
		"atelier_chassis",
		"atelier_cerveaux",
		"chaine_robots",
	}
do
	local cote = if rang <= 5 then 1 else -1 -- 1 : vers l'intérieur de la parcelle ; -1 : côté mur gauche
	local z = -14 + 12 * ((rang - 1) % 5)
	BATIMENTS[id] = {
		position = point(-20 + 8 * cote, 0, z),
		taille = point(8, 10, 8),
		lacet = 90 * cote,
		distanceTapis = POINTS[1].z - z,
		decalage = if cote == 1 then nil else 3, -- face à face : un robot de 2,4 studs et un peu d'air (PlacementRobots.ESPACE)
	}
	if rang > 1 then
		bouton(id, if cote == 1 then -5 else -36, z)
	end
end

-- Améliorateurs, dans l'ordre du tapis : trois sur la base du U, sept sur la seconde branche.
for rang, id in { "polissage", "peinture", "soudure" } do
	local x = -20 + 10 * rang
	BATIMENTS[id] = {
		position = point(x, 0, -24),
		taille = point(4, 9, 10),
		lacet = -90,
		distanceTapis = 64 + (x + 20),
	}
	bouton(id, x, -33)
end
for rang, id in { "vernis", "calibrage", "programmation", "chromage", "blindage", "emballage", "certification" } do
	local z = -22 + 8 * rang
	BATIMENTS[id] = {
		position = point(20, 0, z),
		taille = point(10, 9, 4),
		lacet = 180,
		distanceTapis = 104 + (z + 24),
	}
	bouton(id, 12, z)
end

local function decor(id: string, x: number, z: number, taille: Point, xBouton: number, zBouton: number)
	BATIMENTS[id] = { position = point(x, 0, z), taille = taille, lacet = 0 }
	bouton(id, xBouton, zBouton)
end

-- Le portail laisse passer les joueurs : libre de x = -6 à 6 et de y = 0 à 9.
decor("portail", 0, -51, point(20, 14, 2), 8, -44)
decor("mur_gauche", -43, 0, point(2, 12, 100), -36, -26)
decor("mur_droit", 43, 0, point(2, 12, 100), 28, -36)
decor("mur_fond", 0, 51, point(84, 12, 2), 3, 44)
decor("bureau", -32, -41, point(12, 14, 10), -22, -41)
decor("cuve", 36, -12, point(8, 12, 8), 28, -12)
decor("antenne", 36, -26, point(6, 30, 6), 28, -26)
decor("cheminee", 36, 20, point(8, 28, 8), 28, 20)
decor("panneaux_solaires", 36, 4, point(10, 8, 12), 28, 4)
decor("entrepot", 36, 38, point(10, 14, 16), 28, 38)
decor("statue_robot", 3, 32, point(8, 18, 8), 3, 22)

Disposition.BOUTONS = BOUTONS
Disposition.BATIMENTS = BATIMENTS

return Disposition
