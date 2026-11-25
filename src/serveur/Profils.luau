--!strict
-- Règles du profil sauvegardé, en fonctions pures : lecture, migration, gain d'absence, achat.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Reglages = require(ReplicatedStorage.Partage.Reglages)
local Regles = require(ReplicatedStorage.Partage.Regles)

type Profil = Regles.Profil
export type RefusLecture = "illisible" | "plus_recent"
export type Migrations = { [number]: (any) -> any } -- [version] : passe de cette version à la suivante, sur une copie

local MIGRATIONS: Migrations = {}

local Profils = {}

local function nombreValable(valeur: any): boolean
	return typeof(valeur) == "number" and valeur >= 0 and valeur < math.huge -- NaN échoue aux deux comparaisons
end

local function copier(valeur: any): any
	if typeof(valeur) ~= "table" then
		return valeur
	end
	local copie = {}
	for cle, element in valeur do
		copie[cle] = copier(element)
	end
	return copie
end

--- Amène les données jusqu'à la version `cible` ; nil s'il manque une étape. Reçoit et rend une copie de travail.
function Profils.migrer(donnees: any, cible: number, migrations: Migrations): any
	for version = donnees.version, cible - 1 do
		local etape = migrations[version]
		if not etape then
			return nil
		end
		donnees = etape(donnees)
	end
	return donnees
end

--- Profil propre tiré d'une sauvegarde (laissée intacte), ou nil et la raison. Un champ essentiel abîmé est un refus :
--- le remplacer par zéro effacerait la progression à la sauvegarde suivante.
function Profils.lire(brut: any): (Profil?, RefusLecture?)
	if typeof(brut) ~= "table" then
		return nil, "illisible"
	end
	local version = brut.version
	if not nombreValable(version) or version % 1 ~= 0 or version < 1 then
		return nil, "illisible"
	elseif version > Reglages.DONNEES.version then
		return nil, "plus_recent"
	end
	local donnees = Profils.migrer(copier(brut), Reglages.DONNEES.version, MIGRATIONS)
	if
		not donnees
		or not nombreValable(donnees.argent)
		or not nombreValable(donnees.renaissances)
		or typeof(donnees.achats) ~= "table"
	then
		return nil, "illisible"
	end

	local achats = Regles.achatsDeDepart()
	for id, fait in donnees.achats do
		if typeof(id) == "string" and fait == true then
			achats[id] = true
		end
	end
	local renaissances = math.floor(donnees.renaissances)
	return {
		version = Reglages.DONNEES.version,
		argent = donnees.argent,
		achats = achats,
		renaissances = renaissances,
		dernierDepart = if nombreValable(donnees.dernierDepart) then donnees.dernierDepart else 0,
		revenu = if nombreValable(donnees.revenu)
			then donnees.revenu
			else Regles.revenuParSeconde(achats, renaissances),
	}
end

--- À appeler juste avant chaque sauvegarde, pas seulement au départ : si le serveur tombe, le profil relu est daté de sa
--- dernière sauvegarde et le gain d'absence déjà versé n'est pas repayé.
function Profils.dater(profil: Profil, maintenant: number)
	profil.dernierDepart = maintenant
	profil.revenu = Regles.revenuParSeconde(profil.achats, profil.renaissances)
end

--- Verse le gain d'absence et date le profil du même coup, sans attente entre les deux : les deux sont sauvegardés
--- ensemble ou pas du tout. Rend le gain et la durée d'absence réelle.
function Profils.arriver(profil: Profil, maintenant: number): (number, number)
	local duree = if profil.dernierDepart > 0 then math.max(0, maintenant - profil.dernierDepart) else 0
	local gain = Regles.gainHorsLigne(profil.revenu, profil.dernierDepart, maintenant)
	profil.argent += gain
	Profils.dater(profil, maintenant)
	return gain, duree
end

--- Vérifie, débite et marque l'achat sans aucune attente entre les trois ; rend la raison du refus, ou nil.
function Profils.acheter(profil: Profil, id: string, acheteur: number, proprietaire: number): Regles.RefusAchat?
	local refus: Regles.RefusAchat? = Regles.refusAchat(id, profil.argent, profil.achats, acheteur, proprietaire)
	if refus then
		return refus
	end
	profil.argent -= Reglages.PAR_ID[id].prix
	profil.achats[id] = true
	return nil
end

return Profils
