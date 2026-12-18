--!strict
-- Mise en page en pixels des écrans de combat (fenêtres : bandeau, panneau, intérieur), selon la zone du ScreenGui : fonctions
-- pures, pour que « tout tient et se touche du doigt » se teste sans Roblox. L'interface (src/client/Interface) applique ces
-- tailles ; elle les recalcule quand l'écran change. La zone est celle du ScreenGui (menu Roblox déjà déduit) : 705 x 280
-- sur le Galaxy A06 (fenêtre 705 x 338), le plus petit écran visé.
local MiseEnPageCombat = {}

MiseEnPageCombat.MARGE_ECRAN = 4 -- px : au moins, entre une fenêtre et le bord de la zone
MiseEnPageCombat.EPAISSEUR = 5 -- px : bande d'ombre sous la face d'un cadre (Composants/Cadre)
MiseEnPageCombat.MARGE = 6 -- px : entre le bord du contenu et ce qu'il porte
MiseEnPageCombat.ECART = 4 -- px : entre deux éléments voisins
MiseEnPageCombat.BOUTON_MIN = 48 -- px : plus petite taille d'un bouton, dans les deux sens
MiseEnPageCombat.BARRE = 8 -- px : épaisseur de la barre de défilement
MiseEnPageCombat.FERMER = 48 -- px : côté du bouton de fermeture, dans le bandeau de chaque fenêtre
MiseEnPageCombat.TEXTE_MIN = 10 -- px : plus petit texte lisible (nom et statistiques d'une carte), au Galaxy A06 compris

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

return MiseEnPageCombat
