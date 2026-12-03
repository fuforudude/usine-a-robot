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

--- Place du bouton Renaissance. Au toucher, le bas droite est pris par le bouton de saut et les commandes de Roblox :
--- le bouton passe en haut à droite (le menu Roblox est en haut à gauche, le HUD au centre). Sinon : milieu droit.
function MiseEnPage.renaissance(tactile: boolean): Ancrage
	if tactile then
		return { ancreX = 1, ancreY = 0, x = 0.99, y = 0.012 }
	end
	return { ancreX = 1, ancreY = 0.5, x = 0.99, y = 0.5 }
end

local ECART_BOUTONS = 10 -- studs : écart typique entre deux boutons voisins de la parcelle
local DISTANCE_MIN, DISTANCE_MAX = 30, 80 -- studs

--- Étiquette d'un bouton d'achat : taille fixe en pixels (donc lisible de près comme de loin, jamais géante), bornée
--- selon la hauteur de l'écran. Au-delà de distanceMax elle disparaît : plus loin, deux étiquettes voisines (écart de
--- ECART_BOUTONS studs, soit focale * ECART / distance pixels à l'écran) se recouvriraient.
function MiseEnPage.etiquette(hauteurEcran: number, champVertical: number): Etiquette
	local largeur = math.clamp(math.floor(hauteurEcran * 0.32 + 0.5), 150, 220)
	local focale = (hauteurEcran / 2) / math.tan(math.rad(champVertical) / 2) -- pixels
	local distance = math.clamp(focale * ECART_BOUTONS / largeur, DISTANCE_MIN, DISTANCE_MAX)
	return { largeur = largeur, hauteur = largeur * 0.5, distanceMax = distance }
end

return MiseEnPage
