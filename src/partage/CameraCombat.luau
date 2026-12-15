--!strict
-- Caméra de la lecture d'un combat : plongée sur le ring entier, depuis l'axe de la tribune, cadrée selon le format de
-- l'écran. Fonctions pures, sans Roblox : le cadrage se calcule et se teste ici, LectureCombat l'applique (caméra Scriptable).
-- Les points sont relatifs à l'origine de l'arène (centre du dessus du sol, voir Disposition.ARENES) ; l'appelant ajoute
-- Disposition.ARENES[parcelle]. La caméra regarde vers +Z (le ring depuis la tribune, côté -Z), de plus en plus haut et loin
-- quand l'écran est étroit : du Galaxy A06 en paysage (705 x 338) au téléphone en portrait.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Disposition = require(ReplicatedStorage.Partage.Disposition)

export type Point = Disposition.Point
export type Cadrage = { position: Point, cible: Point, champ: number }

local CameraCombat = {}

CameraCombat.CHAMP = 50 -- degrés : champ vertical de la caméra
CameraCombat.PLONGEE = 46 -- degrés sous l'horizon : assez haut pour passer au-dessus de l'auvent de la tribune
CameraCombat.OCCUPATION = 0.9 -- part de l'écran (de son centre à son bord) que le cadre ne dépasse pas
CameraCombat.HAUTEUR = 12 -- studs : le boss (deux fois plus grand) et sa barre de vie
CameraCombat.AUVENT_MARGE = 1 -- studs : la vue passe au moins à cette hauteur au-dessus de l'auvent
local PAS = 0.5 -- studs : pas de la recherche de la distance
local DISTANCE_MAX = 200

local CIBLE: Point = { x = 0, y = 1.5, z = 0 }

--- Les huit coins de la boîte à voir : tous les emplacements des robots (équipe et ennemis), plus 3 studs de marge, et la
--- hauteur du boss.
function CameraCombat.boite(): { Point }
	local arene = Disposition.ARENE
	local xMax, zMin, zMax = 0, math.huge, -math.huge
	for _, liste in { arene.joueurs, arene.ennemis } do
		for _, p in liste do
			xMax = math.max(xMax, math.abs(p.x))
			zMin = math.min(zMin, p.z)
			zMax = math.max(zMax, p.z)
		end
	end
	xMax, zMin, zMax = xMax + 3, zMin - 3, zMax + 3
	local coins: { Point } = {}
	for _, x in { -xMax, xMax } do
		for _, y in { 0, CameraCombat.HAUTEUR } do
			for _, z in { zMin, zMax } do
				table.insert(coins, { x = x, y = y, z = z })
			end
		end
	end
	return coins
end

local function normaliser(x: number, y: number, z: number): (number, number, number)
	local n = math.sqrt(x * x + y * y + z * z)
	return x / n, y / n, z / n
end

--- Où un point tombe à l'écran : x et y de -1 (bord gauche, bas) à 1 (bord droit, haut), ou nil s'il est derrière la caméra.
function CameraCombat.ecran(cadrage: Cadrage, aspect: number, p: Point): (number?, number?)
	local fx, fy, fz = normaliser(
		cadrage.cible.x - cadrage.position.x,
		cadrage.cible.y - cadrage.position.y,
		cadrage.cible.z - cadrage.position.z
	)
	-- droite = avant x haut du monde, haut = droite x avant (même repère que CFrame.lookAt)
	local rx, ry, rz = normaliser(-fz, 0, fx)
	local ux, uy, uz = ry * fz - rz * fy, rz * fx - rx * fz, rx * fy - ry * fx
	local qx, qy, qz = p.x - cadrage.position.x, p.y - cadrage.position.y, p.z - cadrage.position.z
	local profondeur = qx * fx + qy * fy + qz * fz
	if profondeur <= 0.01 then
		return nil, nil
	end
	local pente = math.tan(math.rad(cadrage.champ / 2))
	local x = (qx * rx + qy * ry + qz * rz) / (profondeur * pente * aspect)
	local y = (qx * ux + qy * uy + qz * uz) / (profondeur * pente)
	return x, y
end

--- Cadrage du ring entier pour un écran de ce rapport largeur / hauteur : la caméra recule le long d'une même ligne de
--- visée (vers le centre du ring) jusqu'à ce que la boîte à voir tienne dans OCCUPATION de l'écran.
function CameraCombat.cadrer(aspect: number): Cadrage
	local a = if aspect == aspect then math.clamp(aspect, 0.3, 4) else 16 / 9
	local plongee = math.rad(CameraCombat.PLONGEE)
	local coins = CameraCombat.boite()
	local cadrage: Cadrage = { position = CIBLE, cible = CIBLE, champ = CameraCombat.CHAMP }
	local distance = 10
	while distance <= DISTANCE_MAX do
		cadrage = {
			position = {
				x = CIBLE.x,
				y = CIBLE.y + math.sin(plongee) * distance,
				z = CIBLE.z - math.cos(plongee) * distance,
			},
			cible = CIBLE,
			champ = CameraCombat.CHAMP,
		}
		local tient = true
		for _, coin in coins do
			local x, y = CameraCombat.ecran(cadrage, a, coin)
			if not (x and y and math.abs(x) <= CameraCombat.OCCUPATION and math.abs(y) <= CameraCombat.OCCUPATION) then
				tient = false
				break
			end
		end
		if tient then
			break
		end
		distance += PAS
	end
	return cadrage
end

return CameraCombat
