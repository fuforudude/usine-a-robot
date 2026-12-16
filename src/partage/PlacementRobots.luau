--!strict
-- Règles pures du placement visuel des robots (src/client/AnimationPieces) : où se trouve un robot sur le tapis, et sa
-- chute à la naissance. Aucun accès à Roblox : se teste dans Lune.
-- Tout robot suit sa trajectoire exacte (départ du générateur + vitesse du tapis x temps) et disparaît à la date du crédit
-- du serveur (Regles.dureeTrajet) : rien n'est retardé ni accéléré. Chaque robot fabriqué est affiché, à sa place de
-- naissance, même s'il en chevauche un autre (spec 2026-12-16-collecteur-rythme).
local PlacementRobots = {}

-- Chute à la naissance : le robot paraît à la sortie de sa machine, `hauteur` studs au-dessus du tapis, tombe en `duree`
-- secondes, rebondit de `rebond` studs en `dureeRebond` secondes, puis reste posé. Le tapis l'emporte dès sa naissance :
-- la chute n'est qu'un écart en hauteur, la distance parcourue (donc l'instant de la vente) ne change pas.
PlacementRobots.CHUTE = {
	hauteur = 2.5, -- studs au-dessus du tapis à la naissance
	duree = 0.35, -- s jusqu'au tapis (accélérée, comme sous la gravité)
	rebond = 0.35, -- studs : hauteur du rebond
	dureeRebond = 0.2, -- s
}

--- Distance le long du tapis et hauteur au-dessus du tapis d'un robot né à la distance `depart`, `age` secondes après sa
--- naissance. Avant sa naissance (âge négatif : horloge en avance), il attend en haut, à sa place de naissance.
function PlacementRobots.position(depart: number, age: number, vitesse: number): (number, number)
	local chute = PlacementRobots.CHUTE
	local t = math.max(age, 0)
	local hauteur = 0
	if t < chute.duree then
		hauteur = chute.hauteur * (1 - (t / chute.duree) ^ 2)
	elseif t < chute.duree + chute.dureeRebond then
		local u = (t - chute.duree) / chute.dureeRebond
		hauteur = 4 * chute.rebond * u * (1 - u)
	end
	return depart + vitesse * t, hauteur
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
