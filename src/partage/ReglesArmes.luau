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

--- Un coup est-il permis à `maintenant`, le précédent (retenu, compté par joueur) ayant eu lieu à `dernier` (nil :
--- aucun) ? `tolerance` (1 par défaut) : la fraction de l'intervalle 1 / cadence exigée ; le serveur passe
--- Reglages.JOUEURS.toleranceCadence, car le réseau rapproche deux coups que le client a espacés.
function ReglesArmes.coupPermis(dernier: number?, maintenant: number, arme: Reglages.Arme, tolerance: number?): boolean
	return dernier == nil or maintenant - dernier >= (tolerance or 1) / arme.cadence
end

-- L'angle (radians) entre deux directions, compté à plat (hauteur ignorée) au corps à corps : un coup au contact se
-- donne de haut en bas, une visée qui tombe aux pieds de la cible ou sur soi ne doit pas le faire rater. Direction nulle
-- (visée droit dessus ou dessous) : math.huge.
local function angleEntre(a: Vector3, b: Vector3, aPlat: boolean): number
	if aPlat then
		a, b = Vector3.new(a.X, 0, a.Z), Vector3.new(b.X, 0, b.Z)
	end
	if a.Magnitude < 1e-3 or b.Magnitude < 1e-3 then
		return math.huge
	end
	return math.acos(math.clamp(a.Unit:Dot(b.Unit), -1, 1))
end

--- Le candidat touché par un coup de cette arme tiré de `origine` vers `visee`, ou nil : vivant, non protégé, pas
--- l'attaquant, à portée, dans l'angle de visée (corps à corps ou tir) et en vue, quelle que soit l'arme
--- (`visible(position)` : rien de solide entre l'origine et lui). Le plus proche de l'axe de visée l'emporte.
--- Corps à corps (spec 2026-12-17-armes-etages) : angles comptés à plat, et `devant` (le regard de l'attaquant) vaut
--- aussi visée : la souris tombe souvent sur son propre corps quand la cible est collée à soi. Pour un tir à distance,
--- c'est l'aide à la visée : le projectile ou le rayon part vers ce candidat.
function ReglesArmes.cible(
	attaquant: any,
	origine: Vector3,
	visee: Vector3,
	arme: Reglages.Arme,
	candidats: { Candidat },
	visible: (Vector3) -> boolean,
	devant: Vector3?
): Candidat?
	local axe = visee - origine
	if axe.Magnitude < 1e-3 and not (devant and not arme.distance) then
		return nil
	end
	local aPlat = not arme.distance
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
		local angle = angleEntre(axe, vers, aPlat)
		if devant and aPlat then
			angle = math.min(angle, angleEntre(devant, vers, true))
		end
		if angle <= angleMax and angle < meilleur and visible(candidat.position) then
			choisi, meilleur = candidat, angle
		end
	end
	return choisi
end

-- Le trajet d'un coup : la cible touchée (nil : aucune), la direction du tir (unitaire) et son bout, envoyé dans Coup.
export type Trajet = { cible: Candidat?, direction: Vector3, fin: Vector3 }

--- Le trajet d'un coup de cette arme tiré de `origine` (la racine du tireur) vers `visee`, le même pour le serveur qui le
--- joue et pour le client du tireur qui le montre aussitôt (spec 2026-12-17-armes-etages : ce qu'on voit toucher touche).
--- Cible : ReglesArmes.cible. Direction : vers la cible (aide à la visée), sinon la visée, sinon `devant`. Bout : au corps
--- à corps l'origine ; un projectile, le bout de sa portée (seul ce qu'il touchera en vol sera blessé) ; un rayon, la
--- cible, sinon le premier obstacle (`obstacle(origine, axe)` : point touché ou nil), sinon le bout de sa portée.
function ReglesArmes.trajet(
	attaquant: any,
	origine: Vector3,
	visee: Vector3,
	arme: Reglages.Arme,
	candidats: { Candidat },
	visible: (Vector3) -> boolean,
	devant: Vector3,
	obstacle: (Vector3, Vector3) -> Vector3?
): Trajet
	local cible = ReglesArmes.cible(attaquant, origine, visee, arme, candidats, visible, devant)
	local axe = (if cible then cible.position else visee) - origine
	local direction = if axe.Magnitude > 1e-3 then axe.Unit else devant
	local fin = origine
	if arme.projectile then
		fin = origine + direction * arme.portee
	elseif arme.distance then
		fin = if cible
			then cible.position
			else obstacle(origine, direction * arme.portee) or origine + direction * arme.portee
	end
	return { cible = cible, direction = direction, fin = fin }
end

local function bornee(x: number): number
	return math.clamp(x, 0, 1)
end

-- Distance entre les segments [p1, q1] et [p2, q2], et la fraction (0 à 1) du premier où elle est atteinte (méthode
-- d'Ericson, « Real-Time Collision Detection », 5.1.9).
local function entreSegments(p1: Vector3, q1: Vector3, p2: Vector3, q2: Vector3): (number, number)
	local d1, d2, r = q1 - p1, q2 - p2, p1 - p2
	local a, e, f = d1:Dot(d1), d2:Dot(d2), d2:Dot(r)
	local s, t = 0, 0
	if a <= 1e-9 and e <= 1e-9 then
		return r.Magnitude, 0
	elseif a <= 1e-9 then
		t = bornee(f / e)
	else
		local c = d1:Dot(r)
		if e <= 1e-9 then
			s = bornee(-c / a)
		else
			local b = d1:Dot(d2)
			local denominateur = a * e - b * b
			s = if denominateur > 1e-9 then bornee((b * f - c * e) / denominateur) else 0
			t = (b * s + f) / e
			if t < 0 then
				t, s = 0, bornee(-c / a)
			elseif t > 1 then
				t, s = 1, bornee((b - c) / a)
			end
		end
	end
	return ((p1 + d1 * s) - (p2 + d2 * t)).Magnitude, s
end

--- Le premier candidat touché par un projectile de `rayon` studs qui va de `depart` à `fin` pendant un pas de la
--- simulation, et la fraction du pas (0 à 1) où il le touche ; nil s'il passe à côté de tous. Corps d'un candidat :
--- Reglages.JOUEURS.corps autour de sa racine. Le tireur, les morts et les protégés sont traversés.
function ReglesArmes.impact(
	depart: Vector3,
	fin: Vector3,
	rayon: number,
	attaquant: any,
	candidats: { Candidat }
): (Candidat?, number)
	local corps = Reglages.JOUEURS.corps
	local choisi, premier = nil, math.huge
	for _, candidat in candidats do
		if candidat.joueur == attaquant or not candidat.vivant or candidat.protege then
			continue
		end
		local bas = candidat.position - Vector3.new(0, corps.bas, 0)
		local haut = candidat.position + Vector3.new(0, corps.haut, 0)
		local distance, fraction = entreSegments(depart, fin, bas, haut)
		if distance <= corps.rayon + rayon and fraction < premier then
			choisi, premier = candidat, fraction
		end
	end
	return choisi, if choisi then premier else 1
end

--- Les candidats blessés par une explosion de `rayon` studs en `centre` : racine dans le rayon, vivants, non protégés,
--- jamais le tireur, et en vue du centre (`visible(position)` : rien de solide entre eux, le souffle ne passe pas un mur).
function ReglesArmes.souffle(
	centre: Vector3,
	rayon: number,
	attaquant: any,
	candidats: { Candidat },
	visible: (Vector3) -> boolean
): { Candidat }
	local touches = {}
	for _, candidat in candidats do
		if
			candidat.joueur ~= attaquant
			and candidat.vivant
			and not candidat.protege
			and (candidat.position - centre).Magnitude <= rayon
			and visible(candidat.position)
		then
			table.insert(touches, candidat)
		end
	end
	return touches
end

--- Le numéro de tir envoyé par un client (il ne sert qu'à relier l'impact à son tir affiché) : un entier de 0 à 2^31,
--- sinon 0.
function ReglesArmes.numero(n: unknown): number
	if typeof(n) == "number" and n >= 0 and n <= 2 ^ 31 and n == math.floor(n) then
		return n
	end
	return 0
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
