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

--- Place du bouton Renaissance. Au toucher, le bas droite est pris par le bouton de saut et les commandes de Roblox :
--- le bouton passe en haut à droite (le menu Roblox est en haut à gauche, le HUD au centre). Sinon : milieu droit.
function MiseEnPage.renaissance(tactile: boolean): Ancrage
	if tactile then
		return { ancreX = 1, ancreY = 0, x = 0.99, y = 0.012 }
	end
	return { ancreX = 1, ancreY = 0.5, x = 0.99, y = 0.5 }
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

return MiseEnPage
