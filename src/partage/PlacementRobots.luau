--!strict
-- Règles pures du placement visuel des robots (src/client/AnimationPieces) : quels robots sont affichés, lesquels sont
-- regroupés en lot, et où se trouve un robot sur le tapis. Aucun accès à Roblox : se teste dans Lune.
-- Tout robot suit sa trajectoire exacte (départ du générateur + vitesse du tapis x temps) et disparaît à la date du crédit
-- du serveur (Regles.dureeTrajet) : rien n'est retardé ni accéléré. À pleine production le tapis n'a pas la place (5,5
-- robots/s sur 10 studs/s) : un robot qui naîtrait trop près d'un robot affiché de sa parcelle n'est pas affiché, il entre
-- dans le lot de ce robot (badge « ×N »). Les robots affichés roulent à la même vitesse : ils ne se rapprochent jamais.
local PlacementRobots = {}

-- Un robot tient dans 2,4 studs (budget du contrat World) : 3 studs entre deux robots leur laissent un peu d'air.
PlacementRobots.ESPACE = 3 -- studs : distance minimale, le long du tapis, entre deux robots affichés

-- Robot affiché : distance du tapis où il a paru et date (s) où il a paru.
export type Affiche = { distance: number, depart: number }

--- Distance d'un robot à cette date. Avant sa naissance (date future), il reste où il paraîtra.
function PlacementRobots.place(robot: Affiche, date: number, vitesse: number): number
	return robot.distance + vitesse * math.max(0, date - robot.depart)
end

--- Rang, dans `affiches` (robots affichés de la même parcelle), du plus proche qui est à moins d'un espace d'un robot né à
--- `distance` à la date `depart` ; nil si la place est libre (le robot sera affiché lui-même).
function PlacementRobots.lot(distance: number, depart: number, affiches: { Affiche }, vitesse: number): number?
	local meilleur, ecartMin = nil, PlacementRobots.ESPACE - 1e-6
	for rang, robot in affiches do
		local ecart = math.abs(PlacementRobots.place(robot, depart, vitesse) - distance)
		if ecart < ecartMin then
			meilleur, ecartMin = rang, ecart
		end
	end
	return meilleur
end

--- Robots du lot pas encore vendus à cette date (`arrivees` : dates de vente de chacun, celui qui est affiché compris).
function PlacementRobots.restants(arrivees: { number }, date: number): number
	local n = 0
	for _, arrivee in arrivees do
		if arrivee > date then
			n += 1
		end
	end
	return n
end

export type Point = { x: number, y: number, z: number }
export type Troncon = { debut: number, longueur: number, x: number, z: number, dx: number, dz: number } -- départ local et direction unitaire
export type Piste = { troncons: { Troncon }, y: number, fin: number } -- hauteur du dessus, longueur totale
export type Repere = { x: number, y: number, z: number, cos: number, sin: number }

--- Tronçons du tapis, calculés une fois : `points` (Disposition.TAPIS.points) donnent les angles, `pointTapis`
--- (Disposition.pointTapis) la place exacte du début du tronçon (dont sa hauteur).
function PlacementRobots.tracer(points: { Point }, pointTapis: (number) -> Point): Piste
	local troncons: { Troncon } = {}
	local debut = 0
	for i = 1, #points - 1 do
		local a, b = points[i], points[i + 1]
		local longueur = math.sqrt((b.x - a.x) ^ 2 + (b.z - a.z) ^ 2)
		if longueur > 0 then
			local origine = pointTapis(debut)
			table.insert(troncons, {
				debut = debut,
				longueur = longueur,
				x = origine.x,
				z = origine.z,
				dx = (b.x - a.x) / longueur,
				dz = (b.z - a.z) / longueur,
			})
			debut += longueur
		end
	end
	return { troncons = troncons, y = pointTapis(0).y, fin = debut }
end

--- Repère d'une parcelle (position du monde et lacet en degrés), avec cosinus et sinus calculés une fois : même rotation
--- que Disposition.versMonde.
function PlacementRobots.repere(position: Point, lacet: number): Repere
	local angle = math.rad(lacet)
	return { x = position.x, y = position.y, z = position.z, cos = math.cos(angle), sin = math.sin(angle) }
end

--- Place sur le tapis, dans le monde, à cette distance du début (avant le début : le début) : x, z, et direction de marche
--- (unitaire, dans le plan) wx, wz. Au-delà du bout, le robot continue tout droit (vers la bouche de la vente) dans le sens
--- du dernier tronçon. Aucune table créée.
function PlacementRobots.sur(piste: Piste, repere: Repere, distance: number): (number, number, number, number)
	local troncons = piste.troncons
	local reste = math.max(distance, 0)
	local t = troncons[#troncons]
	for i = 1, #troncons - 1 do
		if reste <= troncons[i].debut + troncons[i].longueur then
			t = troncons[i]
			break
		end
	end
	local s = reste - t.debut
	local x, z = t.x + t.dx * s, t.z + t.dz * s
	local cos, sin = repere.cos, repere.sin
	return repere.x + x * cos + z * sin, repere.z - x * sin + z * cos, t.dx * cos + t.dz * sin, -t.dx * sin + t.dz * cos
end

return PlacementRobots
