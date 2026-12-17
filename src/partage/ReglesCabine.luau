--!strict
-- Règles pures de l'interface de la cabine (spec 2026-12-17-ressenti-ascenseur) : quels niveaux le popup liste, la taille de
-- ce popup, et la caméra fixe pendant le trajet. Tout est en tables { x, y, z } (chargeable dans Lune) ; le client en fait des
-- Vector3 dans le repère du Plancher de la cabine (origine au centre du plancher, X vers la paroi vitrée, côté -X ouvert).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Disposition = require(ReplicatedStorage.Partage.Disposition)
local MiseEnPageCombat = require(ReplicatedStorage.Partage.MiseEnPageCombat)

export type Point = { x: number, y: number, z: number }

local ReglesCabine = {}

ReglesCabine.LIGNE = 52 -- px : hauteur d'une ligne du popup (bouton de 48 px au moins)
ReglesCabine.LARGEUR_MAX = 340 -- px
ReglesCabine.HAUTEUR_MAX = 440 -- px
ReglesCabine.TOLERANCE = 0.5 -- studs : marge autour de la cabine pour dire qu'un joueur y est

--- Niveaux que la cabine peut desservir (0 : rez-de-chaussée), dans l'ordre : de 0 à `etages`, sans dépasser ses arrêts.
function ReglesCabine.niveaux(etages: number): { number }
	local dernier = math.clamp(math.floor(etages), 0, #Disposition.ASCENSEUR.arrets - 1)
	local liste = {}
	for niveau = 0, dernier do
		table.insert(liste, niveau)
	end
	return liste
end

--- Nombre d'étages montrés d'une parcelle, d'après les numéros d'étage qu'on y voit (0 : aucun). Sert à un visiteur, qui ne
--- reçoit pas l'état du propriétaire : le serveur masque les étages non achetés, donc ce qu'on voit est desservi.
function ReglesCabine.etagesMontres(numeros: { number }): number
	local plus = 0
	for _, numero in numeros do
		if numero > plus then
			plus = numero
		end
	end
	return plus
end

--- Le point (repère du plancher) est-il dans la cabine, à la tolérance près ?
function ReglesCabine.dedans(p: Point): boolean
	local c, t = Disposition.ASCENSEUR.cabine, ReglesCabine.TOLERANCE
	return math.abs(p.x) <= c.x / 2 + t and math.abs(p.z) <= c.z / 2 + t and p.y >= -t and p.y <= c.y + t
end

--- Un joueur (position de sa racine, dans le monde) est-il dans la cabine dont le plancher a ce CFrame ? La seule règle de
--- « dans la cabine » : le serveur (ChoisirNiveau), le popup des étages (fermeture) et la caméra fixe s'en servent tous.
function ReglesCabine.dansLaCabine(plancher: CFrame, position: Vector3): boolean
	local p = plancher:PointToObjectSpace(position)
	return ReglesCabine.dedans({ x = p.X, y = p.Y, z = p.Z })
end

--- Caméra fixe : position (coin haut +X +Z, côté vitré, à 0,6 stud des parois) et point regardé (le milieu de la cabine, à
--- hauteur de buste, un peu vers la porte pour montrer le palier à travers l'ouverture). Repère du plancher.
function ReglesCabine.camera(): (Point, Point)
	local c = Disposition.ASCENSEUR.cabine
	local recul = 0.6
	local position = { x = c.x / 2 - recul, y = c.y - 1.6, z = c.z / 2 - recul }
	local cible = { x = -0.6, y = 3, z = -0.3 }
	return position, cible
end

--- Taille du popup (px) pour `n` niveaux dans une zone, plus la hauteur d'une ligne : juste de quoi tout montrer, borné par la
--- zone et HAUTEUR_MAX ; au-delà, la liste défile.
function ReglesCabine.panneau(zoneL: number, zoneH: number, n: number): (number, number)
	local ligne, ecart, m = ReglesCabine.LIGNE, MiseEnPageCombat.ECART, MiseEnPageCombat.MARGE
	local contenu = math.max(1, n) * ligne + (math.max(1, n) - 1) * ecart + 2 * m
	local h = MiseEnPageCombat.EPAISSEUR + 52 + contenu
	for _ = 1, 3 do -- le bandeau dépend de la hauteur : trois passes suffisent (pente de 0,14)
		h = MiseEnPageCombat.EPAISSEUR + MiseEnPageCombat.bandeau(h) + contenu
	end
	return MiseEnPageCombat.panneau(
		zoneL,
		zoneH,
		ReglesCabine.LARGEUR_MAX,
		math.min(ReglesCabine.HAUTEUR_MAX, math.ceil(h))
	)
end

return ReglesCabine
