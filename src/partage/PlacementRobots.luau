--!strict
-- Règles pures du placement visuel des robots (src/client/AnimationPieces) : où naît chaque robot, à quelle vitesse il
-- roule pour arriver à l'heure, et où il se trouve sur le tapis. Aucun accès à Roblox : se teste dans Lune.
-- L'heure d'arrivée ne bouge jamais : c'est celle de la vente côté serveur (départ + Regles.dureeTrajet). Un robot qui
-- naîtrait sur un autre est décalé de quelques studs le long du tapis, et sa vitesse s'ajuste (un peu plus vite s'il naît
-- en arrière, un peu moins vite s'il naît en avant) pour qu'il passe la bouche de la vente à la date du crédit.
local PlacementRobots = {}

-- Un robot tient dans 2,4 studs (budget du contrat World) : 3 studs entre deux robots leur laissent un peu d'air.
PlacementRobots.ESPACE = 3 -- studs : distance minimale, le long du tapis, entre deux robots
PlacementRobots.DEPLACEMENT_MAX = 4.5 -- studs : de combien un robot s'écarte au plus de son point de naissance (le bec du générateur)
local PAS_RECHERCHE = 0.5 -- studs

-- Robot en route : distance où il a paru, date où il a paru (s), vitesse (studs/s), date d'arrivée à la vente (s).
export type Voisin = { distance: number, depart: number, vitesse: number, arrivee: number }

--- Distance d'un robot à cette date. Avant sa naissance (date future), il reste où il paraîtra.
function PlacementRobots.place(voisin: Voisin, date: number): number
	return voisin.distance + voisin.vitesse * math.max(0, date - voisin.depart)
end

--- Vitesse qui mène un robot de `distance` (à la date `depart`) à `fin` (la bouche de la vente) à la date `arrivee`.
function PlacementRobots.vitesse(distance: number, depart: number, arrivee: number, fin: number): number
	return (fin - distance) / math.max(arrivee - depart, 1e-6)
end

-- Place libre : chaque voisin proche est à un espace au moins, et dans le bon ordre (devant lui s'il arrive avant lui,
-- derrière s'il arrive après), sans quoi le robot passerait à travers un autre en rattrapant son heure.
local function libre(distance: number, depart: number, arrivee: number, voisins: { Voisin }): boolean
	local espace = PlacementRobots.ESPACE
	for _, voisin in voisins do
		local ecart = PlacementRobots.place(voisin, depart) - distance
		if math.abs(ecart) < espace - 1e-6 then
			return false
		elseif math.abs(ecart) < espace + PlacementRobots.DEPLACEMENT_MAX then
			if (ecart > 0) ~= (voisin.arrivee <= arrivee) then
				return false
			end
		end
	end
	return true
end

--- Distance où faire paraître un robot né à `depart` (arrivée prévue à `arrivee`) pour qu'il ne touche aucun des `voisins`
--- (déjà en route, de la même parcelle) : `distance` si la place est libre, sinon la plus proche libre à au plus
--- DEPLACEMENT_MAX studs, dans les bornes du tapis [0, fin). Aucune place libre (tapis saturé) : `distance`.
function PlacementRobots.naissance(
	distance: number,
	depart: number,
	arrivee: number,
	voisins: { Voisin },
	fin: number
): number
	for rang = 0, math.floor(PlacementRobots.DEPLACEMENT_MAX / PAS_RECHERCHE) do
		local ecart = rang * PAS_RECHERCHE
		for _, signe in { 1, -1 } do
			local candidate = distance + signe * ecart
			if candidate >= 0 and candidate < fin and libre(candidate, depart, arrivee, voisins) then
				return candidate
			end
			if rang == 0 then
				break
			end
		end
	end
	return distance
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
