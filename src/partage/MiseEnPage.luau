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
		return { largeur = 0.3, hauteur = 0.09, minLargeur = 236, minHauteur = 41 }
	end
	return { largeur = 0.4, hauteur = 0.09, minLargeur = 200, minHauteur = 44 }
end

-- Proportions du HUD (src/client/Interface/Hud) : l'interface les lit ici, les tests calculent avec les mêmes.
MiseEnPage.HUD = {
	epaisseur = 5, -- px : bande d'ombre sous la face du cadre (Composants/Cadre)
	margeX = 0.02, -- UIPadding du contenu du cadre, en part de sa largeur
	margeY = 0.04, -- idem, en haut et en bas, en part de sa hauteur
	ecartColonnes = 0.015, -- espace entre deux alvéoles
	alveoleGauche = 0.03, -- UIPadding de l'alvéole
	alveoleDroite = 0.02,
	alveoleY = 0.04,
	icone = 0.7, -- hauteur de l'icône, en part de la hauteur utile de l'alvéole
	ecartIcone = 0.02, -- espace entre l'icône et les textes, en part de la largeur utile de l'alvéole
	textes = 0.66, -- largeur des textes, en part de la largeur utile de l'alvéole
	legende = 0.4, -- hauteur de la légende, en part de celle des textes ; la valeur prend le reste
	colonnes = { argent = 0.33, revenu = 0.35, etages = 0.28 } :: { [string]: number }, -- largeur des alvéoles
}
MiseEnPage.LEGENDE_MIN = 10 -- px : plus petit texte de légende admis (en dessous, un libellé court ou plus de place)
MiseEnPage.LEGENDE_MAX = 15 -- px
MiseEnPage.VALEUR_MIN = 10 -- px : plus petite valeur du HUD admise (des formats courts, jamais une police plus petite)
MiseEnPage.VALEUR_MAX = 22 -- px
local LIGNE = 1.2 -- hauteur d'une ligne de texte, en part de sa taille
local LARGEUR_CARACTERE = 0.6 -- largeur moyenne d'un caractère gras, en part de la taille (estimation prudente)

MiseEnPage.HUD_MAX = { largeur = 373, hauteur = 67 } -- px : les deux tiers de l'ancien 560 x 100

--- Taille en pixels du cadre du HUD sur cet écran (mêmes bornes que Hud : minimum selon MiseEnPage.hud, maximum HUD_MAX).
function MiseEnPage.hudPixels(largeur: number, hauteur: number): (number, number)
	local hud = MiseEnPage.hud(hauteur)
	return math.clamp(hud.largeur * largeur, hud.minLargeur, MiseEnPage.HUD_MAX.largeur),
		math.clamp(hud.hauteur * hauteur, hud.minHauteur, MiseEnPage.HUD_MAX.hauteur)
end

-- Pastille du collecteur (src/client/Interface/Hud) : une bande sous le HUD, au lieu d'une quatrième colonne qui ferait
-- tomber icônes et textes sous 16 px et 10 px sur téléphone. Mêmes lois que le HUD : proportions ici, pixels calculés ici.
MiseEnPage.PASTILLE = {
	largeur = 0.62, -- part de la largeur du HUD
	minLargeur = 150, -- px
	hauteur = 0.6, -- part de la hauteur du HUD
	minHauteur = 26, -- px
	maxHauteur = 36, -- px
	ecart = 2, -- px entre le bas du HUD et la pastille
	margeX = 0.04, -- UIPadding, en part de la largeur
	margeY = 0.08, -- idem, en haut et en bas, en part de la hauteur
	icone = 0.72, -- hauteur de l'icône, en part de la hauteur utile
	legende = 0.46, -- largeur du libellé, en part de la largeur utile
	valeur = 0.34, -- largeur du montant ; l'icône prend le reste, moins deux écarts
	ecartInterne = 0.02, -- espace entre l'icône, le libellé et le montant, en part de la largeur utile
}
-- Les messages (Notifications) commencent à 17 % de la hauteur, plus ce décalage : sous la pastille de tout écran.
MiseEnPage.NOTIFICATIONS = { y = 0.17, decalage = 30 } -- Scale, px

export type Pastille = {
	largeur: number, -- px
	hauteur: number,
	haut: number, -- px sous le haut du HUD
	icone: number, -- px : côté de l'icône carrée
	legende: number, -- px : largeur du libellé
	valeur: number, -- px : largeur du montant
	texte: number, -- px : hauteur d'une ligne de texte
}

--- Pastille du collecteur, en pixels, pour une zone de ScreenGui de cette taille.
function MiseEnPage.pastille(largeur: number, hauteur: number): Pastille
	local p = MiseEnPage.PASTILLE
	local hudL, hudH = MiseEnPage.hudPixels(largeur, hauteur)
	local l = math.max(p.largeur * hudL, p.minLargeur)
	local h = math.clamp(p.hauteur * hudH, p.minHauteur, p.maxHauteur)
	local utileL = l * (1 - 2 * p.margeX)
	local utileH = h * (1 - 2 * p.margeY)
	return {
		largeur = l,
		hauteur = h,
		haut = hudH + p.ecart,
		icone = math.min(p.icone * utileH, utileL * (1 - p.legende - p.valeur - 2 * p.ecartInterne)),
		legende = utileL * p.legende,
		valeur = utileL * p.valeur,
		texte = utileH,
	}
end

-- Clé d'une colonne du HUD : un type fermé, pour que l'analyse de types refuse un nom affiché (« Argent »).
export type CleColonne = "argent" | "revenu" | "etages"

export type ColonneHud = {
	largeur: number, -- px utiles de l'alvéole (sans ses marges)
	hauteur: number,
	icone: number, -- px : côté de l'icône carrée
	textes: number, -- px : largeur du bloc de textes
	legende: number, -- px : hauteur de la légende
	valeur: number, -- px : hauteur de la valeur
}

--- Dimensions en pixels d'une colonne du HUD, désignée par sa CLÉ de MiseEnPage.HUD.colonnes (« argent », « revenu »,
--- « etages »), jamais par son nom affiché.
function MiseEnPage.hudColonne(largeur: number, hauteur: number, colonne: CleColonne): ColonneHud
	local h = MiseEnPage.HUD
	local part = h.colonnes[colonne]
	if part == nil then
		error(`colonne de HUD inconnue : "{colonne}" (clés admises : argent, revenu, etages)`, 2)
	end
	local cadreL, cadreH = MiseEnPage.hudPixels(largeur, hauteur)
	local contenuL = cadreL * (1 - 2 * h.margeX)
	local contenuH = (cadreH - h.epaisseur) * (1 - 2 * h.margeY)
	local utileL = contenuL * part * (1 - h.alveoleGauche - h.alveoleDroite)
	local utileH = contenuH * (1 - 2 * h.alveoleY)
	return {
		largeur = utileL,
		hauteur = utileH,
		icone = MiseEnPage.coteIcone(utileL, utileH, MiseEnPage.tailleIcone(h.icone, 1 - h.textes - h.ecartIcone)),
		textes = utileL * h.textes,
		legende = utileH * h.legende,
		valeur = utileH * (1 - h.legende),
	}
end

--- Taille de texte (px) qu'une étiquette TextScaled de cette boîte donne à ce texte : limitée par la hauteur de la ligne
--- et par la largeur du texte sur une ligne. Estimation : la police n'est pas mesurable hors de Roblox.
function MiseEnPage.tailleTexte(texte: string, largeur: number, hauteur: number, maximum: number): number
	local lettres = math.max(1, utf8.len(texte) or #texte)
	return math.min(maximum, hauteur / LIGNE, largeur / (lettres * LARGEUR_CARACTERE))
end

--- Libellé de la légende : le long s'il se lit à LEGENDE_MIN px au moins dans la boîte de la colonne, sinon le court.
function MiseEnPage.legendeHud(
	longue: string,
	courte: string?,
	largeur: number,
	hauteur: number,
	colonne: CleColonne
): string
	local c = MiseEnPage.hudColonne(largeur, hauteur, colonne)
	if
		courte
		and MiseEnPage.tailleTexte(longue, c.textes, c.legende, MiseEnPage.LEGENDE_MAX) < MiseEnPage.LEGENDE_MIN
	then
		return courte
	end
	return longue
end

--- Taille (Scale) d'une icône de `hauteur` part de son parent : la largeur est pleine par défaut (ou `largeur`, pour que
--- l'icône laisse la place des textes à côté d'elle), c'est la hauteur qui borne, et UIAspectRatioConstraint
--- (FitWithinMaxSize) ramène le cadre à un carré. Une largeur nulle donnerait un carré nul.
function MiseEnPage.tailleIcone(hauteur: number, largeur: number?): { x: number, y: number }
	return { x = largeur or 1, y = hauteur }
end

--- Côté en pixels du carré qu'UIAspectRatioConstraint (FitWithinMaxSize) laisse à une icône de cette taille Scale.
function MiseEnPage.coteIcone(largeurParent: number, hauteurParent: number, taille: { x: number, y: number }): number
	return math.min(taille.x * largeurParent, taille.y * hauteurParent)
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

-- Échelles des boutons (Composants/Bouton) : survol à la souris ou à la manette, « pop » d'attention. Ils grandissent
-- depuis l'ancre du bouton.
MiseEnPage.ECHELLE_BOUTON = { survol = 1.05, pop = 1.12 }
MiseEnPage.CONTOUR_BOUTON = 2.5 -- px : épaisseur du contour sombre, dessiné autour du bouton

local LISTE_BAS = 0.42 -- part de la hauteur réservée sous le haut droit : la liste des joueurs de Roblox (6 joueurs au plus)
local SAUT = 230 -- px : largeur du bouton de saut (bas droite) et du joystick (bas gauche)

--- Zones que l'interface ne doit pas recouvrir, en pixels. Celles de Roblox (CoreGui) sont inaccessibles : on les
--- réserve à l'estime. Liste des joueurs : 173 x 64 px pour un joueur sur une tablette de 819 px de haut, soit ~ 36 px par
--- joueur ; six joueurs tiennent dans 30 % de la hauteur, on en réserve 42 %. Saut et joystick : le plus grand de 130 px
--- et de 30 % de la hauteur, depuis le bas.
function MiseEnPage.zonesReservees(largeur: number, hauteur: number): { [string]: Zone }
	local hudL, hudH = MiseEnPage.hudPixels(largeur, hauteur)
	local hudY = 0.012 * hauteur
	local pastille = MiseEnPage.pastille(largeur, hauteur)
	local hautSaut = hauteur - math.max(130, 0.3 * hauteur)
	return {
		barreRoblox = { x0 = 0, y0 = 0, x1 = 240, y1 = 64 },
		listeJoueurs = { x0 = largeur - math.max(190, 0.2 * largeur), y0 = 0, x1 = largeur, y1 = LISTE_BAS * hauteur },
		hud = { x0 = (largeur - hudL) / 2, y0 = hudY, x1 = (largeur + hudL) / 2, y1 = hudY + hudH },
		collecteur = {
			x0 = (largeur - pastille.largeur) / 2,
			y0 = hudY + pastille.haut,
			x1 = (largeur + pastille.largeur) / 2,
			y1 = hudY + pastille.haut + pastille.hauteur,
		},
		saut = { x0 = largeur - SAUT, y0 = hautSaut, x1 = largeur, y1 = hauteur },
		joystick = { x0 = 0, y0 = hautSaut, x1 = SAUT, y1 = hauteur },
	}
end

MiseEnPage.ECART_BOUTONS = 8 -- studs : plus petit écart entre deux boutons voisins de la parcelle (Disposition)
MiseEnPage.DISTANCE_MIN, MiseEnPage.DISTANCE_MAX = 45, 80 -- studs

--- Étiquette d'un bouton d'achat : taille fixe en pixels (donc lisible de près comme de loin, jamais géante), bornée
--- selon la hauteur de l'écran (120 à 188 px de large, au lieu de 150 à 220 avant la v2). Au-delà de distanceMax elle disparaît.
--- distanceMax est la distance où deux étiquettes
--- voisines (écart de ECART_BOUTONS studs, soit focale * ECART / distance pixels à l'écran) se touchent, bornée par
--- DISTANCE_MIN et DISTANCE_MAX. Compromis voulu : le plancher de 45 studs garde les prix visibles à distance, au prix
--- d'un léger chevauchement des étiquettes voisines entre la distance de contact et 45 studs, sur les petits écrans et
--- les grands champs de vision. Le plafond évite d'afficher tout le monde.
function MiseEnPage.etiquette(hauteurEcran: number, champVertical: number): Etiquette
	-- Largeur non arrondie : une valeur entière ferait osciller distanceMax d'un pixel à l'autre de hauteur d'écran.
	local largeur = math.clamp(hauteurEcran * 0.27, 120, 188)
	local focale = (hauteurEcran / 2) / math.tan(math.rad(champVertical) / 2) -- pixels
	local distance = focale * MiseEnPage.ECART_BOUTONS / largeur
	return {
		largeur = largeur,
		hauteur = largeur * 0.5,
		distanceMax = math.clamp(distance, MiseEnPage.DISTANCE_MIN, MiseEnPage.DISTANCE_MAX),
	}
end

MiseEnPage.NIVEAUX = 2 -- hauteurs d'étiquette (0 et 1) : une troisième sortirait de l'écran sur un petit téléphone
MiseEnPage.ECHELLE_REDUITE = 0.7 -- taille d'une étiquette trop proche d'une voisine de même hauteur, en part de la normale

local function distanceEntre(a: { x: number, z: number }, b: { x: number, z: number }): number
	return math.sqrt((a.x - b.x) ^ 2 + (a.z - b.z) ^ 2)
end

--- Étiquettes de boutons voisins à des hauteurs différentes, pour qu'elles ne se recouvrent pas de près. `positions` :
--- place (x, z) de chaque bouton sur la parcelle (Disposition). Deux boutons plus proches que `seuil` studs reçoivent des
--- niveaux différents quand c'est possible (0 ou 1) : coloriage glouton dans l'ordre x, z, identifiant, donc le même
--- résultat à chaque fois. Quand un bouton a des voisins proches aux deux niveaux, il prend celui dont le plus proche est le
--- plus loin ; MiseEnPage.etiquettesReduites dit alors lesquelles se réduisent.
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
		local plusProche = table.create(MiseEnPage.NIVEAUX, math.huge) -- par niveau : distance du voisin le plus proche
		for avant = 1, rang - 1 do
			local autre = ids[avant]
			local niveau = niveaux[autre] + 1
			plusProche[niveau] = math.min(plusProche[niveau], distanceEntre(positions[id], positions[autre]))
		end
		local choisi = 1
		for niveau = 2, MiseEnPage.NIVEAUX do
			if plusProche[niveau] > plusProche[choisi] and plusProche[choisi] < seuil then
				choisi = niveau
			end
		end
		niveaux[id] = choisi - 1
	end
	return niveaux
end

--- Boutons dont l'étiquette se réduit : ceux qui ont, à la même hauteur, une voisine plus proche que `seuil` studs.
function MiseEnPage.etiquettesReduites(
	positions: { [string]: { x: number, z: number } },
	niveaux: { [string]: number },
	seuil: number
): { [string]: boolean }
	local reduites: { [string]: boolean } = {}
	for a, pa in positions do
		for b, pb in positions do
			if a < b and niveaux[a] == niveaux[b] and distanceEntre(pa, pb) < seuil then
				reduites[a], reduites[b] = true, true
			end
		end
	end
	return reduites
end

export type Position = { x: number, y: number, z: number }

--- Niveaux et étiquettes réduites de tous les boutons de l'immeuble. Deux boutons ne se gênent que sur le même sol : on
--- regroupe par hauteur (y), un étage à la fois, et chaque groupe est traité comme la parcelle seule (niveauxEtiquettes,
--- etiquettesReduites). Un étage a donc, lui aussi, ses deux hauteurs, ses réductions, et la hauteur des yeux de son sol.
function MiseEnPage.niveauxParHauteur(
	positions: { [string]: Position },
	seuil: number
): ({ [string]: number }, { [string]: boolean })
	local groupes: { [number]: { [string]: { x: number, z: number } } } = {}
	for id, p in positions do
		local groupe = groupes[p.y]
		if not groupe then
			groupe = {}
			groupes[p.y] = groupe
		end
		groupe[id] = { x = p.x, z = p.z }
	end
	local niveaux: { [string]: number } = {}
	local reduites: { [string]: boolean } = {}
	for _, groupe in groupes do
		local n = MiseEnPage.niveauxEtiquettes(groupe, seuil)
		for id, niveau in n do
			niveaux[id] = niveau
		end
		for id in MiseEnPage.etiquettesReduites(groupe, n, seuil) do
			reduites[id] = true
		end
	end
	return niveaux, reduites
end

MiseEnPage.SEUIL_VOISINS = 14 -- studs : en dessous, deux boutons ont des étiquettes à des hauteurs différentes
MiseEnPage.HAUTEUR_YEUX = 4.5 -- studs au-dessus du sol : les yeux d'un joueur R15 debout, où la caméra par défaut se place
MiseEnPage.HAUTEUR_BASE = 3 -- studs au-dessus du centre du bouton, pour le niveau 0 : juste sous la hauteur des yeux
MiseEnPage.DISTANCE_PRIX = 20 -- studs : haut de la plage où l'on lit les prix de près (12 à 20, caméra par défaut)

--- Écart de hauteur, en studs, entre deux niveaux : la hauteur d'une étiquette (pixels fixes) à DISTANCE_PRIX studs, plus
--- 15 % parce que la caméra regarde un peu vers le bas (cos 30° ~ 0,87). Deux étiquettes d'un niveau d'écart ne se
--- recouvrent donc pas verticalement à toute distance jusqu'à DISTANCE_PRIX.
function MiseEnPage.pasEtiquette(hauteurEcran: number, champVertical: number): number
	local focale = (hauteurEcran / 2) / math.tan(math.rad(champVertical) / 2) -- pixels
	return MiseEnPage.etiquette(hauteurEcran, champVertical).hauteur * MiseEnPage.DISTANCE_PRIX / focale * 1.15
end

--- Hauteur, en studs au-dessus du centre du bouton, du centre de l'étiquette de ce niveau (0 : la plus basse).
function MiseEnPage.hauteurEtiquette(niveau: number, hauteurEcran: number, champVertical: number): number
	return MiseEnPage.HAUTEUR_BASE + niveau * MiseEnPage.pasEtiquette(hauteurEcran, champVertical)
end

return MiseEnPage
