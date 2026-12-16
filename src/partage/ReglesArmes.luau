--!strict
-- Combat entre joueurs (spec 2026-12-16-armes-course-portail), en fonctions pures : le serveur décide avec
-- (src/serveur/Armes.luau), rien ici ne touche au jeu.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Disposition = require(ReplicatedStorage.Partage.Disposition)
local Reglages = require(ReplicatedStorage.Partage.Reglages)

-- Un personnage visé possible. `joueur` : de quoi le reconnaître (le Player côté serveur).
export type Candidat = { joueur: any, position: Vector3, vivant: boolean, protege: boolean }
-- Le dernier coup reçu par une victime : son auteur et l'instant (horloge du serveur).
export type Marque = { attaquant: any, quand: number }

local ReglesArmes = {}

--- Les caractéristiques de l'arme de cet identifiant d'achat, nil si ce n'en est pas une (ou pas une chaîne).
function ReglesArmes.arme(id: unknown): Reglages.Arme?
	local achat = if typeof(id) == "string" then Reglages.PAR_ID[id] else nil
	local effet = if achat then achat.effet else nil
	return if effet and effet.genre == "arme" then effet.arme else nil
end

local function fini(x: number): boolean
	return x == x and x > -math.huge and x < math.huge
end

--- Une visée envoyée par un client : un Vector3 aux composantes finies.
function ReglesArmes.viseeValable(visee: unknown): boolean
	return typeof(visee) == "Vector3" and fini(visee.X) and fini(visee.Y) and fini(visee.Z)
end

--- Un coup est-il permis à `maintenant`, le précédent (retenu) ayant eu lieu à `dernier` (nil : aucun) ?
function ReglesArmes.coupPermis(dernier: number?, maintenant: number, arme: Reglages.Arme): boolean
	return dernier == nil or maintenant - dernier >= 1 / arme.cadence
end

--- Le candidat touché par un coup de cette arme tiré de `origine` vers `visee`, ou nil : vivant, non protégé, pas
--- l'attaquant, à portée, dans l'angle de visée (corps à corps ou tir) et en vue, quelle que soit l'arme
--- (`visible(position)` : rien de solide entre l'origine et lui). Le plus proche de l'axe de visée l'emporte.
function ReglesArmes.cible(
	attaquant: any,
	origine: Vector3,
	visee: Vector3,
	arme: Reglages.Arme,
	candidats: { Candidat },
	visible: (Vector3) -> boolean
): Candidat?
	local axe = visee - origine
	if axe.Magnitude < 1e-3 then
		return nil
	end
	axe = axe.Unit
	local angleMax = math.rad(if arme.distance then Reglages.JOUEURS.angleTir else Reglages.JOUEURS.angleCorpsACorps)
	local choisi, meilleur = nil, math.huge
	for _, candidat in candidats do
		local vers = candidat.position - origine
		local distance = vers.Magnitude
		if
			candidat.joueur == attaquant
			or not candidat.vivant
			or candidat.protege
			or not (distance <= arme.portee) -- forme négative : une position NaN est refusée
			or distance < 1e-3
		then
			continue
		end
		local angle = math.acos(math.clamp(axe:Dot(vers / distance), -1, 1))
		if angle <= angleMax and angle < meilleur and visible(candidat.position) then
			choisi, meilleur = candidat, angle
		end
	end
	return choisi
end

--- Argent pris par le tueur à sa victime : Reglages.JOUEURS.partVol de son compte, arrondi vers le bas (le collecteur
--- n'est pas concerné) ; rien si on s'est tué soi-même, si le montant est illisible ou si la part arrondie vaut 0.
function ReglesArmes.butin(tueur: any, victime: any, argent: number): number
	if tueur == victime or not (argent > 0 and argent < math.huge) then
		return 0
	end
	return math.max(0, math.floor(argent * Reglages.JOUEURS.partVol))
end

--- À qui va l'argent d'une victime qui meurt (de toute cause) ou quitte le serveur à `maintenant` : à l'auteur de son
--- dernier coup (`marque`) si ce coup date de Reglages.JOUEURS.delaiVol secondes au plus, jamais à elle-même.
function ReglesArmes.beneficiaire(victime: any, marque: Marque?, maintenant: number): any?
	if not marque or marque.attaquant == victime or not (maintenant - marque.quand <= Reglages.JOUEURS.delaiVol) then
		return nil
	end
	return marque.attaquant
end

--- Un point (repère de la parcelle) est-il à l'intérieur de la base (Disposition.INTERIEUR) ?
function ReglesArmes.dansLaBase(x: number, y: number, z: number): boolean
	local e = Disposition.INTERIEUR
	local p, t = e.position, e.taille
	return math.abs(x - p.x) < t.x / 2 and math.abs(z - p.z) < t.z / 2 and y >= p.y and y <= p.y + t.y
end

--- Le joueur `joueurId` doit-il être renvoyé hors d'une base fermée ? Oui s'il est dedans, que la base a son portail de
--- sécurité et qu'il n'en est pas le propriétaire.
function ReglesArmes.intrus(joueurId: number, proprietaireId: number, portail: boolean, dedans: boolean): boolean
	return portail and dedans and joueurId ~= proprietaireId
end

return ReglesArmes
