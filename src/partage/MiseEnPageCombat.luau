--!strict
-- Mise en page en pixels des écrans de combat (choix de l'équipe, amélioration, fin), selon la zone du ScreenGui : fonctions
-- pures, pour que « tout tient et se touche du doigt » se teste sans Roblox. L'interface (src/client/Interface) applique ces
-- tailles ; elle les recalcule quand l'écran change. La zone est celle du ScreenGui (menu Roblox déjà déduit) : 705 x 280
-- sur le Galaxy A06 (fenêtre 705 x 338), le plus petit écran visé.
local MiseEnPageCombat = {}

MiseEnPageCombat.MARGE_ECRAN = 4 -- px : au moins, entre une fenêtre et le bord de la zone
MiseEnPageCombat.EPAISSEUR = 5 -- px : bande d'ombre sous la face d'un cadre (Composants/Cadre)
MiseEnPageCombat.MARGE = 6 -- px : entre le bord du contenu et ce qu'il porte
MiseEnPageCombat.ECART = 4 -- px : entre deux éléments voisins
MiseEnPageCombat.BOUTON_MIN = 48 -- px : plus petite taille d'un bouton, dans les deux sens
MiseEnPageCombat.PLACE_MIN = 52 -- px : plus petit côté d'une place de l'équipe
MiseEnPageCombat.CARTE_MIN = 72 -- px : plus petite largeur de la carte d'un robot
MiseEnPageCombat.BARRE = 8 -- px : épaisseur de la barre de défilement
MiseEnPageCombat.FERMER = 48 -- px : côté du bouton de fermeture, dans le bandeau de chaque fenêtre
MiseEnPageCombat.TEXTE_MIN = 10 -- px : plus petit texte lisible (nom et statistiques d'une carte), au Galaxy A06 compris
MiseEnPageCombat.CARTE_RATIO = 1.4 -- hauteur d'une carte / sa largeur
-- Cadres d'une carte de robot (parts de sa hauteur) : l'image, le nom sur deux lignes, trois lignes de statistiques ; et la
-- part de sa largeur qu'occupe le texte.
MiseEnPageCombat.CARTE = {
	image = { y = 0.06, h = 0.4 },
	nom = { y = 0.47, h = 0.22 },
	stats = { y = 0.7, h = 0.28 },
	texte = 0.92,
}
local LARGEUR_LETTRE = 0.6 -- largeur moyenne d'une lettre, en parts de la taille du texte (estimation prudente)

export type Bloc = { min: number, max: number, poids: number } -- hauteurs en px
export type Rect = { x: number, y: number, l: number, h: number }

--- Hauteur du bandeau de titre (px) d'une fenêtre de hauteur `hauteur` : jamais sous 52 px (le bouton de fermeture de 48 px y
--- tient), proportionnel sur grand écran.
function MiseEnPageCombat.bandeau(hauteur: number): number
	return math.clamp(0.14 * (hauteur - MiseEnPageCombat.EPAISSEUR), 52, 72)
end

--- Taille de la fenêtre dans une zone : presque toute la zone, bornée par `maxL` x `maxH`.
function MiseEnPageCombat.panneau(zoneL: number, zoneH: number, maxL: number, maxH: number): (number, number)
	local m = 2 * MiseEnPageCombat.MARGE_ECRAN
	return math.min(maxL, zoneL - m), math.min(maxH, zoneH - m)
end

--- Zone utile sous le bandeau, marges déduites (px) : largeur, hauteur.
function MiseEnPageCombat.interieur(largeur: number, hauteur: number): (number, number)
	local m = 2 * MiseEnPageCombat.MARGE
	return largeur - m, hauteur - MiseEnPageCombat.EPAISSEUR - MiseEnPageCombat.bandeau(hauteur) - m
end

--- Nombre de lignes d'un texte à la taille `taille` (px) dans `largeur` px : retour à la ligne entre les mots, une lettre
--- valant LARGEUR_LETTRE x taille. Un mot plus large que la ligne compte pour plusieurs lignes (il serait coupé).
function MiseEnPageCombat.lignes(texte: string, largeur: number, taille: number): number
	local capacite = math.max(1, math.floor(largeur / (LARGEUR_LETTRE * taille)))
	local lignes, courante = 1, 0
	for mot in string.gmatch(texte, "%S+") do
		local n = utf8.len(mot) or #mot
		if courante == 0 then
			courante = n
		elseif courante + 1 + n <= capacite then
			courante += 1 + n
		else
			lignes += 1
			courante = n
		end
		if courante > capacite then
			lignes += math.ceil(courante / capacite) - 1
			courante = capacite
		end
	end
	return lignes
end

--- Hauteurs d'une pile de blocs dans `total` px, séparés par `ecart` : chacun a au moins son minimum, le reste se partage selon
--- les poids sans dépasser les maximums. Le second résultat dit si les minimums tiennent (sinon, ils sont rendus tels quels
--- et la pile déborde).
function MiseEnPageCombat.repartir(total: number, blocs: { Bloc }, ecart: number): ({ number }, boolean)
	local hauteurs: { number } = {}
	local utilise = ecart * math.max(0, #blocs - 1)
	for rang, bloc in blocs do
		hauteurs[rang] = bloc.min
		utilise += bloc.min
	end
	local reste = total - utilise
	if reste < 0 then
		return hauteurs, false
	end
	for _ = 1, #blocs do
		local poids = 0
		for rang, bloc in blocs do
			if hauteurs[rang] < bloc.max then
				poids += bloc.poids
			end
		end
		if poids <= 0 or reste < 1e-9 then
			break
		end
		local donne = 0
		for rang, bloc in blocs do
			if hauteurs[rang] < bloc.max then
				local part = math.min(reste * bloc.poids / poids, bloc.max - hauteurs[rang])
				hauteurs[rang] += part
				donne += part
			end
		end
		reste -= donne
	end
	for rang, hauteur in hauteurs do
		hauteurs[rang] = math.floor(hauteur)
	end
	return hauteurs, true
end

export type Choix = {
	panneau: { l: number, h: number },
	bandeau: number,
	gauche: Rect, -- la liste des robots (relative au contenu)
	droite: Rect, -- l'équipe, le niveau et les boutons
	colonnes: number, -- cartes par rangée
	carte: { l: number, h: number, hauteurNom: number, largeurNom: number }, -- px ; le nom tient sur deux lignes
	slot: number, -- côté d'une place de l'équipe
	hauteurSlots: number,
	hauteurNiveau: number,
	hauteurDetail: number,
	hauteurActions: number,
	fleche: number, -- côté (largeur) des boutons < et >
	ameliorer: number, -- largeur du bouton Améliorer
	lancer: number, -- largeur du bouton Lancer
	ok: boolean, -- tout tient aux tailles minimales
}

--- Écran de choix : à gauche les robots (grille défilante), à droite l'équipe (3 places), le niveau, ce qu'il rapporte, et les
--- boutons Améliorer et Lancer.
function MiseEnPageCombat.choix(zoneL: number, zoneH: number): Choix
	local m, ecart = MiseEnPageCombat.MARGE, MiseEnPageCombat.ECART
	local l, h = MiseEnPageCombat.panneau(zoneL, zoneH, 860, 540)
	local ul, uh = MiseEnPageCombat.interieur(l, h)
	local gl = math.floor(ul * 0.55)
	local dl = ul - gl - 2 * ecart
	local colonnes =
		math.max(2, math.floor((gl - MiseEnPageCombat.BARRE + ecart) / (MiseEnPageCombat.CARTE_MIN + ecart)))
	local carteL = math.floor((gl - MiseEnPageCombat.BARRE - ecart * (colonnes - 1)) / colonnes)
	local hauteurs, tient = MiseEnPageCombat.repartir(uh, {
		{ min = MiseEnPageCombat.PLACE_MIN, max = 96, poids = 3 },
		{ min = MiseEnPageCombat.BOUTON_MIN, max = 60, poids = 1 },
		{ min = 34, max = 72, poids = 2 },
		{ min = 50, max = 64, poids = 1 },
	}, ecart)
	local slot = math.min(hauteurs[1], math.floor((dl - 2 * ecart) / 3))
	local ameliorer = math.floor((dl - ecart) * 0.4)
	return {
		panneau = { l = l, h = h },
		bandeau = MiseEnPageCombat.bandeau(h),
		gauche = { x = m, y = m, l = gl, h = uh },
		droite = { x = m + gl + 2 * ecart, y = m, l = dl, h = uh },
		colonnes = colonnes,
		carte = {
			l = carteL,
			h = math.floor(carteL * MiseEnPageCombat.CARTE_RATIO),
			hauteurNom = math.floor(carteL * MiseEnPageCombat.CARTE_RATIO * MiseEnPageCombat.CARTE.nom.h),
			largeurNom = math.floor(carteL * MiseEnPageCombat.CARTE.texte),
		},
		slot = slot,
		hauteurSlots = hauteurs[1],
		hauteurNiveau = hauteurs[2],
		hauteurDetail = hauteurs[3],
		hauteurActions = hauteurs[4],
		fleche = MiseEnPageCombat.BOUTON_MIN,
		ameliorer = ameliorer,
		lancer = dl - ecart - ameliorer,
		ok = tient and slot >= MiseEnPageCombat.PLACE_MIN and carteL >= MiseEnPageCombat.CARTE_MIN,
	}
end

export type Amelioration = {
	panneau: { l: number, h: number },
	bandeau: number,
	interieur: { l: number, h: number },
	hauteurEntete: number, -- pièces disponibles
	ligne: number, -- hauteur d'une ligne de robot
	icone: number, -- côté de l'aperçu du robot
	bouton: { l: number, h: number },
	ok: boolean,
}

--- Écran d'amélioration : en-tête (pièces de combat), puis une liste défilante, une ligne par robot débloqué.
function MiseEnPageCombat.amelioration(zoneL: number, zoneH: number): Amelioration
	local l, h = MiseEnPageCombat.panneau(zoneL, zoneH, 700, 500)
	local ul, uh = MiseEnPageCombat.interieur(l, h)
	local entete = math.clamp(0.18 * uh, 40, 56)
	local ligne = math.clamp(math.floor(uh * 0.3), 66, 88)
	local bouton =
		{ l = math.clamp(math.floor(ul * 0.3), 120, 200), h = math.max(MiseEnPageCombat.BOUTON_MIN, ligne - 16) }
	return {
		panneau = { l = l, h = h },
		bandeau = MiseEnPageCombat.bandeau(h),
		interieur = { l = ul, h = uh },
		hauteurEntete = entete,
		ligne = ligne,
		icone = ligne - 12,
		bouton = bouton,
		ok = uh >= entete + MiseEnPageCombat.ECART + ligne * 0.9 and ul >= bouton.l + ligne + 120,
	}
end

export type Fin = {
	panneau: { l: number, h: number },
	bandeau: number,
	interieur: { l: number, h: number },
	gains: boolean, -- les trois cases de gains sont montrées (victoire)
	hauteurMessage: number,
	hauteurGains: number, -- 0 sans gains
	hauteurInfo: number,
	hauteurActions: number,
	bouton: { l: number, h: number },
	ok: boolean,
}

--- Écran de fin. Victoire : le message, trois cases de gains, une ligne d'information, les boutons. Défaite : pas de gains à
--- montrer, donc pas de cases vides : fenêtre plus basse, le message (« Aucun gain : améliore tes robots ») y prend la place.
function MiseEnPageCombat.fin(zoneL: number, zoneH: number, victoire: boolean?): Fin
	local gagne = victoire ~= false
	local l, h = MiseEnPageCombat.panneau(zoneL, zoneH, 580, if gagne then 420 else 300)
	local ul, uh = MiseEnPageCombat.interieur(l, h)
	local blocs: { Bloc } = {
		{ min = 34, max = if gagne then 70 else 110, poids = 1 },
		{ min = 56, max = 100, poids = 2 },
		{ min = 22, max = 40, poids = 1 },
		{ min = 52, max = 64, poids = 1 },
	}
	if not gagne then
		table.remove(blocs, 2)
	end
	local hauteurs, tient = MiseEnPageCombat.repartir(uh, blocs, MiseEnPageCombat.ECART + 2)
	return {
		panneau = { l = l, h = h },
		bandeau = MiseEnPageCombat.bandeau(h),
		interieur = { l = ul, h = uh },
		gains = gagne,
		hauteurMessage = hauteurs[1],
		hauteurGains = if gagne then hauteurs[2] else 0,
		hauteurInfo = hauteurs[if gagne then 3 else 2],
		hauteurActions = hauteurs[if gagne then 4 else 3],
		bouton = { l = math.clamp(math.floor(ul * 0.4), 130, 220), h = hauteurs[if gagne then 4 else 3] },
		ok = tient and ul >= 2 * 130 + MiseEnPageCombat.ECART,
	}
end

return MiseEnPageCombat
