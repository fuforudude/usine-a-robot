--!strict
-- Règles du jeu en fonctions pures. Le serveur décide avec ; le client ne s'en sert que pour afficher.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Disposition = require(ReplicatedStorage.Partage.Disposition)
local Reglages = require(ReplicatedStorage.Partage.Reglages)

export type Achats = { [string]: boolean } -- identifiant d'achat -> true

-- Le profil sauvegardé, version Reglages.DONNEES.version.
export type Profil = {
	version: number,
	argent: number, -- jamais arrondi : seul l'affichage arrondit (vers le bas)
	achats: Achats, -- contient toujours l'achat offert
	renaissances: number,
	dernierDepart: number, -- os.time() du serveur au dernier départ, 0 = jamais parti
	revenu: number, -- revenuParSeconde au dernier départ, base du gain hors ligne
}

export type RefusAchat = "inconnu" | "parcelle_etrangere" | "deja_achete" | "prerequis_manquant" | "trop_pauvre"

local Regles = {}

--- Achats d'une parcelle neuve (ou après renaissance) : ceux qui sont offerts. Table neuve à chaque appel.
function Regles.achatsDeDepart(): Achats
	local achats: Achats = {}
	for _, achat in Reglages.ACHATS do
		if achat.prix == 0 then
			achats[achat.id] = true
		end
	end
	return achats
end

--- Multiplicateur de revenu : 1 + 0,5 par renaissance, sans limite.
function Regles.multiplicateur(renaissances: number): number
	return 1 + Reglages.RENAISSANCE.bonus * renaissances
end

--- Améliorateurs achetés que croise une pièce de ce générateur, dans l'ordre du tapis. À calculer à la naissance de la
--- pièce : un améliorateur acheté pendant son trajet ne compte pas pour elle.
function Regles.ameliorateursTraverses(generateurId: string, achats: Achats): { string }
	local depart = Disposition.BATIMENTS[generateurId].distanceTapis or 0
	local distances: { [string]: number } = {}
	local traverses: { string } = {}
	for _, achat in Reglages.ACHATS do
		local distance = Disposition.BATIMENTS[achat.id].distanceTapis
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
function Regles.valeurPiece(generateurId: string, ameliorateurs: { string }, renaissances: number): number
	local generateur = Reglages.PAR_ID[generateurId].effet
	if generateur.genre ~= "generateur" then
		return 0
	end
	local valeur = generateur.valeur * Regles.multiplicateur(renaissances)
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

--- Secondes entre la naissance d'une pièce et sa vente (le robot passe la bouche jaune : Disposition.distanceVente).
function Regles.dureeTrajet(generateurId: string): number
	return (Disposition.distanceVente() - Disposition.departTapis(generateurId)) / Reglages.TAPIS.vitesse
end

--- Revenu théorique par seconde. Un achat inconnu (ancienne sauvegarde) est ignoré.
function Regles.revenuParSeconde(achats: Achats, renaissances: number): number
	local revenu = 0
	for _, achat in Reglages.ACHATS do
		local effet = achat.effet
		if effet.genre == "generateur" and achats[achat.id] then
			local traverses = Regles.ameliorateursTraverses(achat.id, achats)
			revenu += Regles.valeurPiece(achat.id, traverses, renaissances) / effet.periode
		end
	end
	return revenu
end

local function prerequisFaits(id: string, achats: Achats): boolean
	for _, prerequis in Reglages.PAR_ID[id].prerequis do
		if not achats[prerequis] then
			return false
		end
	end
	return true
end

--- Raison du refus, ou nil si l'achat est permis. proprietaire : UserId de la parcelle du bouton, 0 si elle est libre.
--- Vérifier, débiter et marquer l'achat sans aucune attente (yield) entre les trois : un second contact simultané est
--- alors refusé (« deja_achete »).
function Regles.refusAchat(
	id: unknown,
	argent: number,
	achats: Achats,
	acheteur: number,
	proprietaire: number
): RefusAchat?
	if typeof(id) ~= "string" or Reglages.PAR_ID[id] == nil then
		return "inconnu"
	elseif proprietaire == 0 or acheteur ~= proprietaire then
		return "parcelle_etrangere"
	elseif achats[id] then
		return "deja_achete"
	elseif not prerequisFaits(id, achats) then
		return "prerequis_manquant"
	elseif not (argent >= Reglages.PAR_ID[id].prix) then -- forme négative : un argent NaN est refusé aussi
		return "trop_pauvre"
	end
	return nil
end

--- Le bouton de cet achat est-il montré sur une parcelle occupée ? (L'achat offert n'a pas de bouton.)
function Regles.boutonVisible(id: string, achats: Achats): boolean
	return Disposition.BOUTONS[id] ~= nil and not achats[id] and prerequisFaits(id, achats)
end

--- La renaissance demande tous les achats du catalogue.
function Regles.renaissancePossible(achats: Achats): boolean
	for _, achat in Reglages.ACHATS do
		if not achats[achat.id] then
			return false
		end
	end
	return true
end

--- Profil d'un nouveau joueur. Table neuve à chaque appel.
function Regles.profilNeuf(): Profil
	local achats = Regles.achatsDeDepart()
	return {
		version = Reglages.DONNEES.version,
		argent = 0,
		achats = achats,
		renaissances = 0,
		dernierDepart = 0,
		revenu = Regles.revenuParSeconde(achats, 0),
	}
end

--- Profil après renaissance (nouvelle table, le profil reçu est intact), ou nil si elle n'est pas permise.
--- Les pièces encore sur le tapis sont perdues : elles ne doivent rien créditer ensuite.
function Regles.renaitre(profil: Profil): Profil?
	if not Regles.renaissancePossible(profil.achats) then
		return nil
	end
	local neuf = Regles.profilNeuf()
	neuf.version = profil.version
	neuf.renaissances = profil.renaissances + 1
	neuf.dernierDepart = profil.dernierDepart
	neuf.revenu = Regles.revenuParSeconde(neuf.achats, neuf.renaissances)
	return neuf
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
