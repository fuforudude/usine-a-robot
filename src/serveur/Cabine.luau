--!strict
-- L'ascenseur en fonctions pures (spec 2026-12-17-etage-2-ascenseur) : file des arrêts demandés, trajet en douceur,
-- validation d'une demande, joueur coincé dans le puits. Le service Ascenseurs applique (cabine, portes, invites).
-- Hauteurs : décalage de la cabine au-dessus de son arrêt du rez-de-chaussée (Disposition.ASCENSEUR.arrets).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Disposition = require(ReplicatedStorage.Partage.Disposition)
local Reglages = require(ReplicatedStorage.Partage.Reglages)

local ASCENSEUR, REGLAGES = Disposition.ASCENSEUR, Reglages.ASCENSEUR
local MARGE_PUITS = 1 -- studs au-delà du plancher ou du toit de la cabine avant de compter un joueur comme coincé
local MARGE_PORTEE = 4 -- studs de plus que l'invite : le personnage a pu bouger pendant l'aller-retour réseau
local TOLERANCE_CALAGE = 0.1 -- studs entre la cabine et son arrêt pour la dire arrivée (marche de 0,5 au palier)

export type Etat = {
	niveau: number, -- dernier arrêt atteint (0 : rez-de-chaussée) ; pendant un trajet, celui du départ
	arrivee: number?, -- pendant un trajet : le niveau visé ; nil à l'arrêt (portes ouvertes)
	depuis: number, -- instant de l'arrivée à l'arrêt, ou du départ du trajet
	file: { number }, -- niveaux demandés, dans l'ordre des demandes, sans doublon
}
export type Evenement = "depart" | "arrivee"
export type Refus = "niveau" | "trop_loin" | "trop_souvent"

local Cabine = {}

--- Nombre de niveaux desservis (0 à Cabine.niveaux() - 1).
function Cabine.niveaux(): number
	return #ASCENSEUR.arrets
end

--- Décalage de la cabine arrêtée à ce niveau.
function Cabine.decalage(niveau: number): number
	return ASCENSEUR.arrets[niveau + 1] - ASCENSEUR.arrets[1]
end

--- Cabine neuve, arrêtée au rez-de-chaussée, portes ouvertes, prête à partir dès la première demande.
function Cabine.neuve(maintenant: number): Etat
	return { niveau = 0, arrivee = nil, depuis = maintenant - REGLAGES.attente, file = {} }
end

--- Durée d'un trajet : départ et arrivée en douceur, Reglages.ASCENSEUR.vitesse au plus au milieu.
function Cabine.duree(depart: number, arrivee: number): number
	return math.pi / 2 * math.abs(Cabine.decalage(arrivee) - Cabine.decalage(depart)) / REGLAGES.vitesse
end

--- Décalage pendant un trajet, `ecoule` secondes après le départ (borné à l'arrivée) : une demi-sinusoïde, vitesse nulle
--- au départ et à l'arrivée.
function Cabine.hauteur(depart: number, arrivee: number, ecoule: number): number
	local a, b = Cabine.decalage(depart), Cabine.decalage(arrivee)
	local duree = Cabine.duree(depart, arrivee)
	local part = if duree > 0 then math.clamp(ecoule / duree, 0, 1) else 1
	return a + (b - a) * (1 - math.cos(math.pi * part)) / 2
end

--- Ajoute ce niveau aux arrêts demandés. false (rien ne change) si la cabine y est déjà arrêtée, y va, ou s'il est déjà
--- demandé.
function Cabine.demander(etat: Etat, niveau: number): boolean
	if (etat.arrivee == nil and etat.niveau == niveau) or etat.arrivee == niveau or table.find(etat.file, niveau) then
		return false
	end
	table.insert(etat.file, niveau)
	return true
end

--- Fait avancer la cabine jusqu'à `maintenant` : rend son décalage et l'événement survenu (départ vers le premier arrêt
--- demandé, Reglages.ASCENSEUR.attente secondes au moins après l'arrivée ; arrivée au bout de Cabine.duree).
--- peutPartir (appelé seulement au moment de partir) : false retarde le départ, portes ouvertes (seuil occupé).
function Cabine.avancer(etat: Etat, maintenant: number, peutPartir: (() -> boolean)?): (number, Evenement?)
	local arrivee = etat.arrivee
	if arrivee then
		local ecoule = maintenant - etat.depuis
		if ecoule >= Cabine.duree(etat.niveau, arrivee) then
			etat.niveau, etat.arrivee, etat.depuis = arrivee, nil, maintenant
			return Cabine.decalage(arrivee), "arrivee"
		end
		return Cabine.hauteur(etat.niveau, arrivee, ecoule), nil
	end
	if #etat.file > 0 and maintenant - etat.depuis >= REGLAGES.attente and (peutPartir == nil or peutPartir()) then
		etat.arrivee, etat.depuis = table.remove(etat.file, 1), maintenant
		return Cabine.decalage(etat.niveau), "depart"
	end
	return Cabine.decalage(etat.niveau), nil
end

--- La cabine est-elle réellement arrêtée à ce niveau ? position : décalage réel de sa glissière (CurrentPosition), qui
--- suit la consigne avec un retard. La porte d'un palier ne s'ouvre qu'alors.
function Cabine.calee(position: number, niveau: number): boolean
	return math.abs(position - Cabine.decalage(niveau)) <= TOLERANCE_CALAGE
end

--- La cabine revient (bâtiment remontré) : un trajet interrompu est fini d'un coup, les demandes sont oubliées.
function Cabine.reprendre(etat: Etat, maintenant: number)
	etat.niveau = etat.arrivee or etat.niveau
	etat.arrivee = nil
	etat.depuis = maintenant - REGLAGES.attente
	table.clear(etat.file)
end

--- Raison de refuser la demande d'un joueur (bouton de la cabine ou appel d'un palier), ou nil. niveau : celui du bouton
--- (fixé par le serveur, vérifié quand même) ; distance : de la racine du personnage au bouton ; derniere : instant de
--- sa dernière demande retenue (nil : aucune).
function Cabine.refus(niveau: unknown, distance: number, derniere: number?, maintenant: number): Refus?
	if typeof(niveau) ~= "number" or niveau % 1 ~= 0 or niveau < 0 or niveau >= Cabine.niveaux() then
		return "niveau"
	elseif not (distance <= REGLAGES.portee + MARGE_PORTEE) then -- forme négative : une distance NaN est refusée
		return "trop_loin"
	elseif derniere ~= nil and maintenant - derniere < REGLAGES.delaiDemande then
		return "trop_souvent"
	end
	return nil
end

--- Un personnage est-il coincé dans le puits, hors de la cabine ? x, y, z : sa racine dans le repère du dessus du
--- plancher de la cabine (y vers le haut). Dans l'emprise de la cabine mais sous son plancher ou au-dessus de son toit.
function Cabine.coince(x: number, y: number, z: number): boolean
	local taille = ASCENSEUR.cabine
	local dedans = math.abs(x) <= taille.x / 2 + 0.5 and math.abs(z) <= taille.z / 2 + 0.5
	return dedans and (y < -MARGE_PUITS or y > taille.y + MARGE_PUITS)
end

return Cabine
