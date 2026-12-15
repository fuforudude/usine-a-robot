--!strict
-- Règles pures du placement visuel des robots (src/client/AnimationPieces) : quels robots sont affichés, lesquels sont
-- regroupés en lot, et où se trouve un robot sur le tapis. Aucun accès à Roblox : se teste dans Lune.
-- Tout robot suit sa trajectoire exacte (départ du générateur + vitesse du tapis x temps) et disparaît à la date du crédit
-- du serveur (Regles.dureeTrajet) : rien n'est retardé ni accéléré. Un robot qui naît sur un robot d'amont qui passe se
-- glisse juste derrière lui (ou devant, si c'est lui qui arrive), à un écart au plus de son point de naissance (3,4 studs,
-- soit 0,34 s, sur le tapis en U) : au plus cet écart entre sa disparition et le crédit du serveur, qui ne bouge pas. Seul
-- un tapis plein (aucune place à un écart de la naissance) met le robot dans le lot d'un robot affiché (badge « ×N »). Les robots affichés roulent à la même
-- vitesse : leurs écarts le long du tapis ne changent jamais.
local PlacementRobots = {}

PlacementRobots.ROBOT = 2.4 -- studs : un robot tient dans 2,4 studs (budget du contrat World)
-- Plancher de l'écart, le long du tapis, entre deux robots affichés : leur laisse un peu d'air en ligne droite. Aux angles
-- du tapis la distance réelle est plus courte que la distance le long du tapis : voir PlacementRobots.espace.
PlacementRobots.ESPACE = 3 -- studs

-- Robot affiché : distance du tapis où il a paru et date (s) où il a paru.
export type Affiche = { distance: number, depart: number }

--- Distance d'un robot à cette date. Avant sa naissance (date future), il reste où il paraîtra.
function PlacementRobots.place(robot: Affiche, date: number, vitesse: number): number
	return robot.distance + vitesse * math.max(0, date - robot.depart)
end

--- Rang, dans `affiches` (robots affichés de la même parcelle et du même étage), du plus proche qui est à moins d'un
--- `espace` (ESPACE par défaut) d'un robot né à `distance` à la date `depart` ; nil si la place est libre.
function PlacementRobots.lot(
	distance: number,
	depart: number,
	affiches: { Affiche },
	vitesse: number,
	espace: number?
): number?
	local meilleur, ecartMin = nil, (espace or PlacementRobots.ESPACE) - 1e-6
	for rang, robot in affiches do
		local ecart = math.abs(PlacementRobots.place(robot, depart, vitesse) - distance)
		if ecart < ecartMin then
			meilleur, ecartMin = rang, ecart
		end
	end
	return meilleur
end

--- Où paraît un robot né à `distance` à la date `depart` : (distance affichée, nil) si une place est libre à `espace` de
--- tout robot affiché, au plus à `espace` de la naissance (la naissance même d'abord, puis le plus petit décalage, vers
--- l'amont à égalité ; le décalage est donc de `espace` au plus, et ne dépasse 3 studs que près des angles) ; (nil, rang du robot hôte) si le tapis est plein : le robot entre dans le lot de cet hôte.
function PlacementRobots.accueillir(
	distance: number,
	depart: number,
	affiches: { Affiche },
	vitesse: number,
	espace: number
): (number?, number?)
	local seuil = espace - 1e-6
	local portee = 2 * espace
	local proches: { number } = {}
	for _, robot in affiches do
		local p = PlacementRobots.place(robot, depart, vitesse)
		if math.abs(p - distance) < portee then
			table.insert(proches, p)
		end
	end
	local function libre(d: number): boolean
		for _, p in proches do
			if math.abs(p - d) < seuil then
				return false
			end
		end
		return true
	end
	if libre(distance) then
		return distance, nil
	end
	local meilleur, ecartMin = nil, math.huge
	for _, p in proches do
		for signe = -1, 1, 2 do
			local d = p + signe * espace
			local ecart = math.abs(d - distance)
			if d >= 0 and ecart <= espace + 1e-9 and libre(d) then
				ecart += if d > distance then 1e-9 else 0 -- à égalité, derrière
				if ecart < ecartMin then
					meilleur, ecartMin = d, ecart
				end
			end
		end
	end
	if meilleur then
		return meilleur, nil
	end
	return nil, PlacementRobots.lot(distance, depart, affiches, vitesse, espace)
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

local IDENTITE: Repere = { x = 0, y = 0, z = 0, cos = 1, sin = 0 }

--- Écart minimal, le long de ce tapis, entre deux robots affichés pour que leurs boîtes de ROBOT studs ne se touchent jamais
--- en distance réelle. En ligne droite ESPACE suffit ; de part et d'autre d'un angle, deux robots à égale distance du coin
--- sont plus près que leur écart le long du tapis : en tournant de φ, la corde minimale est écart x cos(φ/2). Vaut pour des
--- tronçons plus longs que la moitié de l'écart (vrai de tous les tapis : leurs tronçons font plus de 20 studs).
function PlacementRobots.espace(piste: Piste): number
	local pire = PlacementRobots.ESPACE
	for i = 2, #piste.troncons do
		local a, b = piste.troncons[i - 1], piste.troncons[i]
		local cosMoitie = math.sqrt(math.max((1 + a.dx * b.dx + a.dz * b.dz) / 2, 0))
		pire = math.max(pire, PlacementRobots.ROBOT / math.max(cosMoitie, 0.2))
	end
	return math.ceil(pire * 100) / 100
end

--- Distance réelle (dans le plan) entre les robots à ces deux distances du tapis.
function PlacementRobots.corde(piste: Piste, a: number, b: number): number
	local ax, az = PlacementRobots.sur(piste, IDENTITE, a)
	local bx, bz = PlacementRobots.sur(piste, IDENTITE, b)
	return math.sqrt((ax - bx) ^ 2 + (az - bz) ^ 2)
end

return PlacementRobots
