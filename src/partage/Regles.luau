--!strict
-- Règles du jeu en fonctions pures. Le serveur décide avec ; le client ne s'en sert que pour afficher.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Disposition = require(ReplicatedStorage.Partage.Disposition)
local Reglages = require(ReplicatedStorage.Partage.Reglages)

export type Achats = { [string]: boolean } -- identifiant d'achat -> true

-- Progression des combats (spec 2026-12-15-combats). Les types débloqués se déduisent des achats.
export type Combat = {
	niveauMax: number, -- plus haut niveau gagné, 0 = aucun
	trophees: number,
	pieces: number, -- pièces de combat
	ameliorations: { [string]: number }, -- type de robot -> niveau d'amélioration (absent = 0)
}

-- Le profil sauvegardé, version Reglages.DONNEES.version.
export type Profil = {
	version: number,
	argent: number, -- jamais arrondi : seul l'affichage arrondit (vers le bas)
	collecteur: number, -- ventes de robots pas encore ramassées (plaque du collecteur) ; sans limite
	achats: Achats, -- contient toujours l'achat offert ; achats des étages compris
	etages: number, -- nombre d'étages achetés
	combat: Combat,
	dernierDepart: number, -- os.time() du serveur au dernier départ, 0 = jamais parti
	revenu: number, -- revenuParSeconde au dernier départ, base du gain hors ligne
	renaissances: number?, -- ancien champ (version 1) : gardé tel quel, jamais lu
}

export type RefusAchat = "inconnu" | "parcelle_etrangere" | "deja_achete" | "prerequis_manquant" | "trop_pauvre"

local Regles = {}

--- Achats d'une parcelle neuve : ceux qui sont offerts. Table neuve à chaque appel.
function Regles.achatsDeDepart(): Achats
	local achats: Achats = {}
	for _, achat in Reglages.ACHATS do
		if achat.prix == 0 then
			achats[achat.id] = true
		end
	end
	return achats
end

local function etageDe(id: string): number
	return Reglages.ETAGE_DE[id] or 0
end

--- Améliorateurs achetés que croise une pièce de ce générateur, dans l'ordre de son tapis (celui de son étage). À
--- calculer à la naissance de la pièce : un améliorateur acheté pendant son trajet ne compte pas pour elle.
function Regles.ameliorateursTraverses(generateurId: string, achats: Achats): { string }
	local etage = etageDe(generateurId)
	local batiments = Disposition.chaine(etage).batiments
	local depart = batiments[generateurId].distanceTapis or 0
	local distances: { [string]: number } = {}
	local traverses: { string } = {}
	for _, achat in Reglages.catalogue(etage) do
		local distance = batiments[achat.id].distanceTapis
		if achat.effet.genre == "ameliorateur" and achats[achat.id] and distance and distance > depart then
			distances[achat.id] = distance
			table.insert(traverses, achat.id)
		end
	end
	table.sort(traverses, function(a, b)
		return distances[a] < distances[b]
	end)
	return traverses
end

--- Valeur d'une pièce à la vente. Chaque améliorateur compte une seule fois, même cité plusieurs fois.
function Regles.valeurPiece(generateurId: string, ameliorateurs: { string }): number
	local generateur = Reglages.PAR_ID[generateurId].effet
	if generateur.genre ~= "generateur" then
		return 0
	end
	local valeur = generateur.valeur
	local appliques: Achats = {}
	for _, id in ameliorateurs do
		local effet = Reglages.PAR_ID[id].effet
		if effet.genre == "ameliorateur" and not appliques[id] then
			appliques[id] = true
			valeur *= effet.multiplicateur
		end
	end
	return valeur
end

--- Secondes entre la naissance d'une pièce et sa vente : le robot passe la bouche jaune de la vente de son étage
--- (Disposition.distanceVente). Même source pour le crédit du serveur et la disparition du robot chez le client.
function Regles.dureeTrajet(generateurId: string): number
	local etage = etageDe(generateurId)
	return (Disposition.distanceVente(etage) - Disposition.departTapis(generateurId)) / Reglages.TAPIS.vitesse
end

--- Revenu théorique par seconde, tous étages additionnés. Un achat inconnu (ancienne sauvegarde) est ignoré.
function Regles.revenuParSeconde(achats: Achats): number
	local revenu = 0
	for _, achat in Reglages.CATALOGUE do
		local effet = achat.effet
		if effet.genre == "generateur" and achats[achat.id] then
			local traverses = Regles.ameliorateursTraverses(achat.id, achats)
			revenu += Regles.valeurPiece(achat.id, traverses) / effet.periode
		end
	end
	return revenu
end

--- Tous les achats de cet étage (0 : rez-de-chaussée) sont-ils faits ?
function Regles.etageComplet(etage: number, achats: Achats): boolean
	for _, achat in Reglages.catalogue(etage) do
		if not achats[achat.id] then
			return false
		end
	end
	return true
end

--- Prix d'un achat ou d'un étage (identifiant de bouton), nil s'il est inconnu.
function Regles.prix(id: string): number?
	local numero = Reglages.ETAGE_PAR_ID[id]
	if numero then
		return Reglages.ETAGES[numero].prix
	end
	local achat = Reglages.PAR_ID[id]
	return if achat then achat.prix else nil
end

-- Étage de l'achat possédé et prérequis faits.
local function prerequisFaits(id: string, achats: Achats, etages: number): boolean
	if etageDe(id) > etages then
		return false
	end
	for _, prerequis in Reglages.PAR_ID[id].prerequis do
		if not achats[prerequis] then
			return false
		end
	end
	return true
end

-- L'étage `numero` est-il le prochain à acheter, l'étage du dessous étant complet ?
local function etageProposable(numero: number, achats: Achats, etages: number): boolean
	return etages == numero - 1 and Regles.etageComplet(numero - 1, achats)
end

--- Raison du refus, ou nil si l'achat est permis. id : achat ou étage (Reglages.ETAGES[n].id). proprietaire : UserId de
--- la parcelle du bouton, 0 si elle est libre. Vérifier, débiter et marquer l'achat sans aucune attente (yield) entre
--- les trois : un second contact simultané est alors refusé (« deja_achete »).
function Regles.refusAchat(
	id: unknown,
	argent: number,
	achats: Achats,
	etages: number,
	acheteur: number,
	proprietaire: number
): RefusAchat?
	if typeof(id) ~= "string" then
		return "inconnu"
	end
	local prix = Regles.prix(id)
	local numero = Reglages.ETAGE_PAR_ID[id]
	if prix == nil then
		return "inconnu"
	elseif proprietaire == 0 or acheteur ~= proprietaire then
		return "parcelle_etrangere"
	elseif if numero then etages >= numero else achats[id] then
		return "deja_achete"
	elseif not (if numero then etageProposable(numero, achats, etages) else prerequisFaits(id, achats, etages)) then
		return "prerequis_manquant"
	elseif not (argent >= prix) then -- forme négative : un argent NaN est refusé aussi
		return "trop_pauvre"
	end
	return nil
end

--- Le bouton de cet achat ou de cet étage est-il montré sur une parcelle occupée ? (L'achat offert n'a pas de bouton.)
--- Le bouton d'un étage apparaît quand tout l'étage du dessous est acheté.
function Regles.boutonVisible(id: string, achats: Achats, etages: number): boolean
	if Disposition.bouton(id) == nil then
		return false
	end
	local numero = Reglages.ETAGE_PAR_ID[id]
	if numero then
		return etageProposable(numero, achats, etages)
	end
	return Reglages.PAR_ID[id] ~= nil and not achats[id] and prerequisFaits(id, achats, etages)
end

--- Profil d'un nouveau joueur. Table neuve à chaque appel.
function Regles.profilNeuf(): Profil
	local achats = Regles.achatsDeDepart()
	return {
		version = Reglages.DONNEES.version,
		argent = 0,
		collecteur = 0,
		achats = achats,
		etages = 0,
		combat = { niveauMax = 0, trophees = 0, pieces = 0, ameliorations = {} },
		dernierDepart = 0,
		revenu = Regles.revenuParSeconde(achats),
	}
end

--- Gain d'absence, à verser une seule fois. Instants en os.time() du serveur ; jamais parti ou durée négative : 0.
function Regles.gainHorsLigne(revenu: number, dernierDepart: number, maintenant: number): number
	if dernierDepart <= 0 then
		return 0
	end
	local duree = math.clamp(maintenant - dernierDepart, 0, Reglages.HORS_LIGNE.plafond)
	return math.max(0, revenu) * Reglages.HORS_LIGNE.part * duree
end

return Regles
