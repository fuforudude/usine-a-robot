--!strict
-- Règles pures du placement visuel des robots (src/client/AnimationPieces) : où naît chaque robot, combien de temps il
-- attend si la place est prise, et où il se trouve sur le tapis. Aucun accès à Roblox : se teste dans Lune. Tout cela est
-- purement visuel : le serveur, les gains et le temps de trajet ne changent pas.
local PlacementRobots = {}

-- Un robot tient dans 2,4 studs (budget du contrat World) : 3 studs entre deux robots leur laissent un peu d'air.
PlacementRobots.ESPACE = 3 -- studs : distance minimale, le long du tapis, entre deux robots
PlacementRobots.ATTENTE_MAX = 1 -- s : un robot n'attend jamais plus (au-delà, il naît quand même, au risque de toucher l'autre)

export type Voisin = { distance: number, depart: number } -- robot en route : distance de naissance (studs) et date (s)

--- Décalage de naissance de chaque générateur, le long du tapis : deux générateurs à la même `distanceTapis` (face à face)
--- déposeraient leurs robots au même point. Dans l'ordre de `ordre`, le premier ne bouge pas, le suivant naît `espace`
--- studs plus loin, le troisième deux fois plus loin, etc.
function PlacementRobots.decalages(
	ordre: { string },
	distances: { [string]: number },
	espace: number
): { [string]: number }
	local vus: { [number]: number } = {}
	local decalages: { [string]: number } = {}
	for _, id in ordre do
		local distance = distances[id]
		if distance then
			local deja = vus[distance] or 0
			vus[distance] = deja + 1
			decalages[id] = deja * espace
		end
	end
	return decalages
end

--- Secondes que doit attendre un robot qui naît à `distance` à la date `depart` pour ne pas toucher les `voisins` (déjà en
--- route, de la même parcelle, mêmes vitesse). Un voisin qui n'est pas encore parti (sa date est future) reste à sa
--- distance de naissance. Rend 0 si la place est libre ; au plus ATTENTE_MAX.
function PlacementRobots.attente(distance: number, depart: number, voisins: { Voisin }, vitesse: number): number
	local espace = PlacementRobots.ESPACE
	local attente = 0
	for _ = 1, #voisins + 1 do
		local date = depart + attente
		local suite = 0
		for _, voisin in voisins do
			local place = voisin.distance + vitesse * math.max(0, date - voisin.depart)
			if math.abs(place - distance) < espace - 1e-6 then
				-- Il faut que le voisin soit `espace` studs devant le nouveau robot (même s'il le dépasse pour l'instant).
				suite = math.max(suite, (distance + espace - place) / vitesse)
			end
		end
		if suite <= 0 then
			return attente
		end
		attente += suite
		if attente >= PlacementRobots.ATTENTE_MAX then
			return PlacementRobots.ATTENTE_MAX
		end
	end
	return attente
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

--- Place sur le tapis, dans le monde, à cette distance du début (bornée aux bouts) : x, z, et direction de marche (unitaire,
--- dans le plan) wx, wz. Bout du tapis : le sens du dernier tronçon. Aucune table créée.
function PlacementRobots.sur(piste: Piste, repere: Repere, distance: number): (number, number, number, number)
	local troncons = piste.troncons
	local reste = math.clamp(distance, 0, piste.fin)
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
