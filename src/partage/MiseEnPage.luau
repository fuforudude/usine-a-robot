--!strict
-- Mise en page selon l'écran : fonctions pures (aucun accès à Roblox), pour que les choix de taille et de place se
-- testent sans lancer le jeu. L'interface (src/client/Interface) lit ces valeurs et les applique.
local MiseEnPage = {}

MiseEnPage.PETIT_ECRAN = 500 -- px de haut en dessous desquels l'écran est « petit » (téléphone en paysage)

export type Hud = { largeur: number, hauteur: number, minLargeur: number, minHauteur: number } -- Scale, Scale, px, px
export type Ancrage = { ancreX: number, ancreY: number, x: number, y: number } -- Scale partout
export type Etiquette = { largeur: number, hauteur: number, distanceMax: number } -- px, px, studs

--- Cadre du HUD : plus étroit et plus bas sur un petit écran, pour laisser la vue libre.
function MiseEnPage.hud(hauteurEcran: number): Hud
	if hauteurEcran < MiseEnPage.PETIT_ECRAN then
		return { largeur = 0.42, hauteur = 0.13, minLargeur = 240, minHauteur = 48 }
	end
	return { largeur = 0.6, hauteur = 0.13, minLargeur = 280, minHauteur = 64 }
end

--- Disposition tactile ? Selon la dernière vraie entrée du joueur (nom d'un Enum.UserInputType) : toucher, souris,
--- clavier ou manette. Un téléphone avec un clavier branché repasse en disposition souris dès qu'on tape une touche.
--- Les autres types (Focus, None, TextInput, capteurs de mouvement…) ne sont pas une entrée du joueur : on garde `avant`.
function MiseEnPage.tactile(typeEntree: string, avant: boolean): boolean
	if typeEntree == "Touch" then
		return true
	end
	if
		string.sub(typeEntree, 1, 5) == "Mouse"
		or typeEntree == "Keyboard"
		or string.sub(typeEntree, 1, 7) == "Gamepad"
	then
		return false
	end
	return avant
end

export type Zone = { x0: number, y0: number, x1: number, y1: number } -- px, coin haut gauche et bas droite

-- Taille du bouton Renaissance : Scale de l'écran, bornée en pixels (Composants/Bouton applique les bornes).
MiseEnPage.RENAISSANCE = { echelleX = 0.17, echelleY = 0.2, minX = 120, minY = 64, maxX = 190, maxY = 100 }

-- Échelles des boutons (Composants/Bouton) : survol à la souris ou à la manette, « pop » d'attention. Ils grandissent
-- depuis l'ancre du bouton, donc vers l'intérieur de l'écran pour le bouton Renaissance.
MiseEnPage.ECHELLE_BOUTON = { survol = 1.05, pop = 1.12 }
MiseEnPage.CONTOUR_BOUTON = 2.5 -- px : épaisseur du contour sombre, dessiné autour du bouton

--- Échelle maximale que prend le bouton Renaissance. Au toucher, il n'y a ni survol ni « pop » : le bas droit est trop
--- serré (saut), le bouton reste à sa taille.
function MiseEnPage.echelleMaxRenaissance(tactile: boolean): number
	return if tactile then 1 else MiseEnPage.ECHELLE_BOUTON.pop
end

MiseEnPage.DELAI_ANNONCE = 1 -- s : au plus une annonce de gains cumulés (« +total ») du compteur d'argent par seconde

--- Temps à attendre avant d'annoncer les gains cumulés : 0 si la dernière annonce date de plus de `delai` secondes (ou
--- n'a jamais eu lieu), sinon le temps qu'il reste. Les gains arrivés entre-temps s'ajoutent, aucun n'est perdu.
function MiseEnPage.attenteAnnonce(derniere: number?, maintenant: number, delai: number): number
	if not derniere then
		return 0
	end
	return math.max(0, derniere + delai - maintenant)
end

local LISTE_BAS = 0.42 -- part de la hauteur réservée sous le haut droit : la liste des joueurs de Roblox (6 joueurs au plus)
local SAUT = 230 -- px : largeur du bouton de saut (bas droite) et du joystick (bas gauche)

--- Zones que l'interface ne doit pas recouvrir, en pixels. Celles de Roblox (CoreGui) sont inaccessibles : on les
--- réserve à l'estime. Liste des joueurs : 173 x 64 px pour un joueur sur une tablette de 819 px de haut, soit ~ 36 px par
--- joueur ; six joueurs tiennent dans 30 % de la hauteur, on en réserve 42 %. Saut et joystick : le plus grand de 130 px
--- et de 30 % de la hauteur, depuis le bas.
function MiseEnPage.zonesReservees(largeur: number, hauteur: number): { [string]: Zone }
	local hud = MiseEnPage.hud(hauteur)
	local hudL = math.clamp(hud.largeur * largeur, hud.minLargeur, 560)
	local hudH = math.clamp(hud.hauteur * hauteur, hud.minHauteur, 100)
	local hudY = 0.012 * hauteur
	local hautSaut = hauteur - math.max(130, 0.3 * hauteur)
	return {
		barreRoblox = { x0 = 0, y0 = 0, x1 = 240, y1 = 64 },
		listeJoueurs = { x0 = largeur - math.max(190, 0.2 * largeur), y0 = 0, x1 = largeur, y1 = LISTE_BAS * hauteur },
		hud = { x0 = (largeur - hudL) / 2, y0 = hudY, x1 = (largeur + hudL) / 2, y1 = hudY + hudH },
		saut = { x0 = largeur - SAUT, y0 = hautSaut, x1 = largeur, y1 = hauteur },
		joystick = { x0 = 0, y0 = hautSaut, x1 = SAUT, y1 = hauteur },
	}
end

--- Place du bouton Renaissance. Au toucher, le bas est pris par le saut et le joystick, le haut droit par la liste des
--- joueurs, le haut gauche par le menu Roblox et le haut centre par le HUD : le bouton se met à droite, juste sous la
--- zone réservée à la liste. Sinon : milieu droit.
function MiseEnPage.renaissance(tactile: boolean): Ancrage
	if tactile then
		return { ancreX = 1, ancreY = 0, x = 0.99, y = LISTE_BAS + 0.01 }
	end
	return { ancreX = 1, ancreY = 0.5, x = 0.99, y = 0.5 }
end

--- Rectangle en pixels que peut occuper le bouton Renaissance sur un écran de cette taille : à son échelle maximale
--- (échelle depuis l'ancre) et avec son contour.
function MiseEnPage.rectRenaissance(tactile: boolean, largeur: number, hauteur: number): Zone
	local t, place = MiseEnPage.RENAISSANCE, MiseEnPage.renaissance(tactile)
	local echelle = MiseEnPage.echelleMaxRenaissance(tactile)
	local l = math.clamp(t.echelleX * largeur, t.minX, t.maxX) * echelle
	local h = math.clamp(t.echelleY * hauteur, t.minY, t.maxY) * echelle
	local x0 = place.x * largeur - place.ancreX * l
	local y0 = place.y * hauteur - place.ancreY * h
	local c = MiseEnPage.CONTOUR_BOUTON
	return { x0 = x0 - c, y0 = y0 - c, x1 = x0 + l + c, y1 = y0 + h + c }
end

MiseEnPage.ECART_BOUTONS = 8 -- studs : plus petit écart entre deux boutons voisins de la parcelle (Disposition)
MiseEnPage.DISTANCE_MIN, MiseEnPage.DISTANCE_MAX = 45, 80 -- studs

--- Étiquette d'un bouton d'achat : taille fixe en pixels (donc lisible de près comme de loin, jamais géante), bornée
--- selon la hauteur de l'écran. Au-delà de distanceMax elle disparaît. distanceMax est la distance où deux étiquettes
--- voisines (écart de ECART_BOUTONS studs, soit focale * ECART / distance pixels à l'écran) se touchent, bornée par
--- DISTANCE_MIN et DISTANCE_MAX. Compromis voulu : le plancher de 45 studs garde les prix visibles à distance, au prix
--- d'un léger chevauchement des étiquettes voisines entre la distance de contact et 45 studs, sur les petits écrans et
--- les grands champs de vision. Le plafond évite d'afficher tout le monde.
function MiseEnPage.etiquette(hauteurEcran: number, champVertical: number): Etiquette
	-- Largeur non arrondie : une valeur entière ferait osciller distanceMax d'un pixel à l'autre de hauteur d'écran.
	local largeur = math.clamp(hauteurEcran * 0.32, 150, 220)
	local focale = (hauteurEcran / 2) / math.tan(math.rad(champVertical) / 2) -- pixels
	local distance = focale * MiseEnPage.ECART_BOUTONS / largeur
	return {
		largeur = largeur,
		hauteur = largeur * 0.5,
		distanceMax = math.clamp(distance, MiseEnPage.DISTANCE_MIN, MiseEnPage.DISTANCE_MAX),
	}
end

--- Étiquettes de boutons voisins à des hauteurs différentes, pour qu'elles ne se recouvrent pas de près. `positions` :
--- place (x, z) de chaque bouton sur la parcelle (Disposition). Deux boutons plus proches que `seuil` studs reçoivent des
--- niveaux différents (0, 1, 2…) : coloriage glouton dans l'ordre x, z, identifiant, donc le même résultat à chaque fois.
function MiseEnPage.niveauxEtiquettes(
	positions: { [string]: { x: number, z: number } },
	seuil: number
): { [string]: number }
	local ids = {}
	for id in positions do
		table.insert(ids, id)
	end
	table.sort(ids, function(a, b)
		local pa, pb = positions[a], positions[b]
		if pa.x ~= pb.x then
			return pa.x < pb.x
		end
		if pa.z ~= pb.z then
			return pa.z < pb.z
		end
		return a < b
	end)
	local niveaux: { [string]: number } = {}
	for rang, id in ids do
		local pris: { [number]: boolean } = {}
		for avant = 1, rang - 1 do
			local autre = ids[avant]
			local dx, dz = positions[id].x - positions[autre].x, positions[id].z - positions[autre].z
			if math.sqrt(dx * dx + dz * dz) < seuil then
				pris[niveaux[autre]] = true
			end
		end
		local niveau = 0
		while pris[niveau] do
			niveau += 1
		end
		niveaux[id] = niveau
	end
	return niveaux
end

MiseEnPage.SEUIL_VOISINS = 14 -- studs : en dessous, deux boutons ont des étiquettes à des hauteurs différentes
MiseEnPage.HAUTEUR_BASE = 4 -- studs au-dessus du bouton, pour le niveau 0
MiseEnPage.DISTANCE_PRIX = 30 -- studs : haut de la plage où l'on lit les prix de près (12 à 30)

--- Écart de hauteur, en studs, entre deux niveaux : la hauteur d'une étiquette (pixels fixes) à DISTANCE_PRIX studs, plus
--- 15 % parce que la caméra regarde un peu vers le bas (cos 30° ~ 0,87). Deux étiquettes d'un niveau d'écart ne se
--- recouvrent donc pas verticalement à toute distance jusqu'à DISTANCE_PRIX.
function MiseEnPage.pasEtiquette(hauteurEcran: number, champVertical: number): number
	local focale = (hauteurEcran / 2) / math.tan(math.rad(champVertical) / 2) -- pixels
	return MiseEnPage.etiquette(hauteurEcran, champVertical).hauteur * MiseEnPage.DISTANCE_PRIX / focale * 1.15
end

return MiseEnPage
