--!strict
-- Caméra de la lecture d'un combat : plongée sur le ring entier, depuis l'axe de la tribune, cadrée selon le format de
-- l'écran. Fonctions pures, sans Roblox : le cadrage se calcule et se teste ici, LectureTour l'applique (caméra Scriptable).
-- Les points sont relatifs à l'origine de l'arène (centre du dessus du sol, voir Disposition.ARENES) ; l'appelant ajoute
-- Disposition.ARENES[parcelle]. La ligne de visée est celle de Disposition.ARENE.camera (depuis la tribune, côté -Z, vers
-- +Z) : la caméra recule le long de cette ligne quand l'écran est étroit, du Galaxy A06 en paysage (705 x 338) au téléphone
-- en portrait. Les robots y sont à Disposition.ARENE.echelle, le boss au double.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Disposition = require(ReplicatedStorage.Partage.Disposition)

export type Point = Disposition.Point
export type Cadrage = { position: Point, cible: Point, champ: number }

local CameraCombat = {}

CameraCombat.CHAMP = 50 -- degrés : champ vertical de la caméra
CameraCombat.PLONGEE_ETROIT = 46 -- degrés sous l'horizon : assez haut pour passer au-dessus de l'auvent quand la vue recule
CameraCombat.OCCUPATION = 0.9 -- part de l'écran (de son centre à son bord) que le cadre ne dépasse pas
CameraCombat.BARRE = 2.4 -- studs : la barre de vie au-dessus du plus grand robot
CameraCombat.AUVENT_MARGE = 1 -- studs : la vue passe au moins à cette hauteur au-dessus de l'auvent
local PAS = 0.5 -- studs : pas de la recherche de la distance
local DISTANCE_MAX = 200

local CASE = 2.4 -- studs : côté d'un robot à l'échelle 1 (contrat World)

--- La boîte à voir : tous les emplacements des robots avec leur demi-côté (échelle de l'arène, le double pour le boss du
--- premier emplacement ennemi), plus 1 stud de marge, et la hauteur du boss avec sa barre de vie. Huit coins.
function CameraCombat.boite(): { Point }
	local arene = Disposition.ARENE
	local xMax, zMin, zMax = 0, math.huge, -math.huge
	local function ranger(liste: { Point }, boss: boolean)
		for k, p in liste do
			local demi = CASE / 2 * arene.echelle * (if boss and k == 1 then 2 else 1)
			xMax = math.max(xMax, math.abs(p.x) + demi)
			zMin = math.min(zMin, p.z - demi)
			zMax = math.max(zMax, p.z + demi)
		end
	end
	ranger(arene.joueurs, false)
	ranger(arene.ennemis, true)
	xMax, zMin, zMax = xMax + 1, zMin - 1, zMax + 1
	local haut = CASE * arene.echelle * 2 + CameraCombat.BARRE
	local coins: { Point } = {}
	for _, x in { -xMax, xMax } do
		for _, y in { 0, haut } do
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

--- Vrai si aucun coin de la boîte à voir n'est caché par l'auvent de la tribune. Géométrie de outils/monde/Arenes.luau :
--- auvent à pont + 10,3 (0,6 d'épaisseur), pont = tribune.position.y - 3, sur largeur + 4 et profondeur + 2 autour d'elle.
function CameraCombat.degage(cadrage: Cadrage): boolean
	local tr = Disposition.ARENE.tribune
	local dessus = tr.position.y - 3 + 10.3 + 0.3 + CameraCombat.AUVENT_MARGE
	local demiX, demiZ = tr.taille.x / 2 + 2, tr.taille.z / 2 + 1
	local p = cadrage.position
	for _, coin in CameraCombat.boite() do
		for k = 0, 40 do
			local t = k / 40
			local x, y, z = p.x + (coin.x - p.x) * t, p.y + (coin.y - p.y) * t, p.z + (coin.z - p.z) * t
			if math.abs(x - tr.position.x) <= demiX and math.abs(z - tr.position.z) <= demiZ and y < dessus then
				return false
			end
		end
	end
	return true
end

-- Recule le long de la direction (ux, uy, uz) (de la cible vers la caméra) jusqu'à ce que la boîte tienne à l'écran.
local function reculer(a: number, cible: Point, ux: number, uy: number, uz: number): Cadrage
	local coins = CameraCombat.boite()
	local cadrage: Cadrage = { position = cible, cible = cible, champ = CameraCombat.CHAMP }
	local distance = 10
	while distance <= DISTANCE_MAX do
		cadrage = {
			position = { x = cible.x + ux * distance, y = cible.y + uy * distance, z = cible.z + uz * distance },
			cible = cible,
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

--- Cadrage du ring entier pour un écran de ce rapport largeur / hauteur : la caméra recule le long de la ligne de visée
--- de Disposition.ARENE.camera (de sa cible vers sa position) jusqu'à ce que la boîte à voir tienne dans OCCUPATION de
--- l'écran. Si l'auvent de la tribune gêne alors la vue (écran étroit), elle recule plus haut (PLONGEE_ETROIT).
function CameraCombat.cadrer(aspect: number): Cadrage
	local a = if aspect == aspect then math.clamp(aspect, 0.3, 4) else 16 / 9
	local vue = Disposition.ARENE.camera
	local cible = vue.cible
	local ux, uy, uz = normaliser(vue.position.x - cible.x, vue.position.y - cible.y, vue.position.z - cible.z)
	local cadrage = reculer(a, cible, ux, uy, uz)
	if not CameraCombat.degage(cadrage) then
		local plongee = math.rad(CameraCombat.PLONGEE_ETROIT)
		cadrage = reculer(a, cible, 0, math.sin(plongee), -math.cos(plongee))
	end
	return cadrage
end

return CameraCombat
