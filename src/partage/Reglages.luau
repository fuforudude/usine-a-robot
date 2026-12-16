--!strict
-- Toutes les valeurs d'équilibrage du jeu, en lecture seule : c'est ici qu'on ajuste les prix et les gains.
-- Ce module ne dépend de rien : il se charge aussi dans Lune (voir l'en-tête de Disposition.luau).

export type Effet =
	{ genre: "generateur", valeur: number, periode: number } -- une pièce de `valeur` toutes les `periode` secondes
	| { genre: "ameliorateur", multiplicateur: number } -- multiplie une fois chaque pièce qui passe dessous
	| { genre: "decor" } -- aucun effet sur le revenu, mais nécessaire pour finir l'étage (et acheter le suivant)

export type Achat = {
	id: string, -- stable : il est dans les sauvegardes, ne jamais le renommer ni le réutiliser
	nom: string, -- affiché au joueur
	prix: number, -- 0 = offert dès le départ, sans bouton
	prerequis: { string }, -- identifiants à posséder avant que le bouton apparaisse
	effet: Effet,
}

local Reglages = {}

Reglages.PARCELLES = 6 -- parcelles par serveur, donc joueurs au plus

Reglages.HORS_LIGNE = {
	part = 0.25, -- part du revenu théorique versée pendant l'absence
	plafond = 4 * 3600, -- s d'absence comptées au plus
}

Reglages.TAPIS = {
	vitesse = 10, -- studs/s : fixe à la fois la date de vente (serveur) et l'animation (client)
}

Reglages.ETAT = {
	delaiEnvoi = 0.1, -- s au moins entre deux EtatJoueur dus aux ventes (au plus 10 par s et par joueur, ventes groupées) ; un achat ou un combat part tout de suite
}

Reglages.DONNEES = {
	version = 3, -- version du profil sauvegardé (2 : étages et combats, renaissance retirée ; 3 : collecteur)
}

Reglages.COLLECTEUR = {
	antiRebond = 1, -- s au moins entre deux vidages du collecteur par un même joueur (la plaque touche plusieurs fois)
	portee = 12, -- studs au plus entre le personnage et le centre de la plaque : un faux contact à distance est ignoré
}

local function generateur(
	id: string,
	nom: string,
	prix: number,
	valeur: number,
	periode: number,
	prerequis: { string }
): Achat
	local effet: Effet = { genre = "generateur", valeur = valeur, periode = periode }
	return { id = id, nom = nom, prix = prix, prerequis = prerequis, effet = effet }
end

local function ameliorateur(id: string, nom: string, prix: number, multiplicateur: number, prerequis: { string }): Achat
	local effet: Effet = { genre = "ameliorateur", multiplicateur = multiplicateur }
	return { id = id, nom = nom, prix = prix, prerequis = prerequis, effet = effet }
end

local function decor(id: string, nom: string, prix: number, prerequis: { string }): Achat
	local effet: Effet = { genre = "decor" }
	return { id = id, nom = nom, prix = prix, prerequis = prerequis, effet = effet }
end

-- Le catalogue, dans l'ordre d'achat prévu (celui que simule tests/partage/Equilibrage.spec.luau).
local ACHATS: { Achat } = {
	generateur("presse_boulons", "Presse à boulons", 0, 1, 1, {}),
	generateur("presse_engrenages", "Presse à engrenages", 10, 4, 2, { "presse_boulons" }),
	ameliorateur("polissage", "Polissage", 46, 1.25, { "presse_engrenages" }),
	decor("portail", "Portail", 78, { "polissage" }),
	generateur("atelier_cables", "Atelier de câbles", 98, 12, 2, { "presse_engrenages", "polissage" }),
	ameliorateur("peinture", "Cabine de peinture", 350, 1.5, { "polissage" }),
	generateur("atelier_moteurs", "Atelier de moteurs", 620, 30, 2, { "atelier_cables" }),
	decor("mur_gauche", "Mur gauche", 1900, { "portail", "peinture", "atelier_moteurs" }),
	ameliorateur("soudure", "Soudure", 2100, 1.25, { "peinture", "atelier_moteurs" }),
	generateur("atelier_batteries", "Atelier de batteries", 3000, 70, 2, { "atelier_moteurs" }),
	decor("mur_droit", "Mur droit", 8000, { "mur_gauche", "soudure", "atelier_batteries" }),
	ameliorateur("vernis", "Vernis", 8800, 1.5, { "soudure" }),
	generateur("atelier_capteurs", "Atelier de capteurs", 14000, 150, 2, { "atelier_batteries" }),
	ameliorateur("calibrage", "Banc de calibrage", 35000, 1.25, { "vernis", "atelier_capteurs" }),
	decor("bureau", "Bureau", 47000, { "mur_droit", "calibrage" }),
	generateur("atelier_bras", "Atelier de bras", 50000, 330, 2, { "atelier_capteurs" }),
	ameliorateur("programmation", "Programmation", 120000, 1.5, { "calibrage", "bureau" }),
	decor("mur_fond", "Mur du fond", 190000, { "mur_droit", "programmation", "atelier_bras" }),
	decor("cuve", "Cuve d'huile", 200000, { "programmation", "atelier_bras" }),
	generateur("atelier_chassis", "Atelier de châssis", 210000, 750, 2, { "atelier_bras" }),
	ameliorateur("chromage", "Chromage", 500000, 1.25, { "programmation", "atelier_chassis" }),
	decor("antenne", "Antenne", 650000, { "bureau", "chromage" }),
	generateur("atelier_cerveaux", "Atelier de cerveaux", 680000, 1700, 2, { "atelier_chassis" }),
	ameliorateur("blindage", "Blindage", 1600000, 1.5, { "chromage", "atelier_cerveaux" }),
	decor("cheminee", "Cheminée", 2500000, { "cuve", "blindage" }),
	ameliorateur("emballage", "Emballage", 2600000, 1.25, { "blindage" }),
	generateur("chaine_robots", "Chaîne de robots", 3400000, 4000, 2, { "atelier_cerveaux" }),
	decor("panneaux_solaires", "Panneaux solaires", 8100000, { "antenne", "emballage", "chaine_robots" }),
	ameliorateur("certification", "Certification", 8400000, 1.5, { "emballage", "chaine_robots" }),
	decor("entrepot", "Entrepôt", 13000000, { "mur_fond", "certification" }),
	decor("statue_robot", "Statue du robot", 14000000, { "entrepot", "certification" }),
}
Reglages.ACHATS = ACHATS

-- Les étages, du premier au dernier. Ajouter un étage = une entrée ici (son prix et ses achats, identifiants nouveaux),
-- son plan dans Disposition.ETAGES, et sa construction par World : rien d'autre à changer.
-- Prix de l'étage 1 : environ 10 min du revenu d'un rez-de-chaussée complet (81 666 /s). Ses machines, à étage
-- complet (5 portes) : la première produit plus que la chaîne de robots du bas (46 349 /s), la dernière environ 20 fois
-- plus. Valeurs simulées par tests/partage/Equilibrage.spec.luau.
export type Etage = {
	id: string, -- identifiant du bouton d'achat de l'étage, stable (comme un achat)
	nom: string, -- affiché au joueur
	prix: number,
	achats: { Achat }, -- dans l'ordre d'achat prévu ; le premier n'a pour prérequis que l'étage lui-même
}

local ETAGES: { Etage } = {
	{
		id = "etage_1",
		nom = "Étage 1",
		prix = 49000000,
		achats = {
			generateur("atelier_drones", "Atelier de drones", 7300000, 25000, 2, {}),
			ameliorateur("circuits_dores", "Circuits dorés", 11000000, 1.25, { "atelier_drones" }),
			generateur("atelier_androides", "Atelier d'androïdes", 15000000, 51000, 2, { "circuits_dores" }),
			ameliorateur("bouclier_plasma", "Bouclier plasma", 23000000, 1.5, { "atelier_androides" }),
			generateur("atelier_mechas", "Atelier de mechas", 32000000, 103000, 2, { "bouclier_plasma" }),
			ameliorateur("turbo", "Turbo", 60000000, 1.25, { "atelier_mechas" }),
			generateur("atelier_titans", "Atelier de titans", 79000000, 210000, 2, { "turbo" }),
			ameliorateur("hologramme", "Hologramme", 160000000, 1.5, { "atelier_titans" }),
			generateur("forge_colosses", "Forge de colosses", 250000000, 420000, 2, { "hologramme" }),
			ameliorateur("noyau_quantique", "Noyau quantique", 540000000, 1.25, { "forge_colosses" }),
		},
	},
}
Reglages.ETAGES = ETAGES

-- Tous les achats de l'immeuble : le rez-de-chaussée (ACHATS) puis chaque étage, dans l'ordre.
local CATALOGUE: { Achat } = table.clone(ACHATS)
-- Étage de chaque achat (0 = rez-de-chaussée) et numéro de chaque bouton d'étage.
local ETAGE_DE: { [string]: number } = {}
local ETAGE_PAR_ID: { [string]: number } = {}
for _, achat in ACHATS do
	ETAGE_DE[achat.id] = 0
end
for numero, etage in ETAGES do
	ETAGE_PAR_ID[etage.id] = numero
	for _, achat in etage.achats do
		ETAGE_DE[achat.id] = numero
		table.insert(CATALOGUE, achat)
	end
end
Reglages.CATALOGUE = CATALOGUE
Reglages.ETAGE_DE = ETAGE_DE
Reglages.ETAGE_PAR_ID = ETAGE_PAR_ID

-- Tout le catalogue, par identifiant (rez-de-chaussée et étages ; pas les boutons d'étage : ETAGE_PAR_ID).
local PAR_ID: { [string]: Achat } = {}
for _, achat in CATALOGUE do
	PAR_ID[achat.id] = achat
end
Reglages.PAR_ID = PAR_ID

--- Les achats d'un étage (0 = rez-de-chaussée), dans l'ordre prévu ; table vide pour un étage inconnu.
function Reglages.catalogue(etage: number): { Achat }
	if etage == 0 then
		return ACHATS
	end
	local plan = ETAGES[etage]
	return if plan then plan.achats else {}
end

-- Combats ------------------------------------------------------------------------------------------------------------

export type Statistiques = {
	vie: number, -- points de vie
	attaque: number, -- dégâts d'un coup
	cadence: number, -- coups par seconde
}

-- Un ennemi : un type de robot (modèle « corrompu »), sa force (multiplie vie et attaque du type), boss ou non.
export type Ennemi = { type: string, force: number, boss: boolean }

export type NiveauCombat = {
	ennemis: { Ennemi }, -- au plus #Disposition.ARENE.ennemis ; le boss se met en premier (emplacement central)
	secondes: number, -- 1re victoire : argent = revenu par seconde de l'usine x secondes
	trophees: number, -- 1re victoire seulement
	pieces: number, -- pièces de combat de la 1re victoire ; rejouer en donne une part (COMBAT.partRejouer)
}

local function ennemi(type: string, force: number): Ennemi
	return { type = type, force = force, boss = false }
end

local function boss(type: string, force: number): Ennemi
	return { type = type, force = force, boss = true }
end

local function niveau(ennemis: { Ennemi }, secondes: number, trophees: number, pieces: number): NiveauCombat
	return { ennemis = ennemis, secondes = secondes, trophees = trophees, pieces = pieces }
end

-- Les niveaux, de plus en plus durs ; un boss aux niveaux 5 et 10. En ajouter = une entrée de plus.
local NIVEAUX: { NiveauCombat } = {
	niveau(
		{ ennemi("presse_boulons", 0.6), ennemi("presse_boulons", 0.6), ennemi("presse_boulons", 0.6) },
		120,
		10,
		10
	),
	niveau({ ennemi("presse_engrenages", 1), ennemi("presse_boulons", 1), ennemi("atelier_cables", 1) }, 120, 15, 15),
	niveau(
		{ ennemi("atelier_moteurs", 1.25), ennemi("atelier_cables", 1.25), ennemi("atelier_moteurs", 1.25) },
		150,
		20,
		20
	),
	niveau(
		{ ennemi("atelier_batteries", 1.25), ennemi("atelier_capteurs", 1.25), ennemi("atelier_batteries", 1.25) },
		150,
		25,
		25
	),
	niveau({ boss("atelier_capteurs", 1.25) }, 240, 50, 50),
	niveau(
		{ ennemi("atelier_chassis", 1.25), ennemi("atelier_bras", 1.25), ennemi("atelier_chassis", 1.25) },
		180,
		30,
		35
	),
	niveau(
		{ ennemi("atelier_cerveaux", 1.25), ennemi("atelier_chassis", 1.25), ennemi("atelier_cerveaux", 1.25) },
		180,
		35,
		40
	),
	niveau(
		{ ennemi("chaine_robots", 1.25), ennemi("atelier_cerveaux", 1.25), ennemi("chaine_robots", 1.25) },
		210,
		40,
		45
	),
	niveau(
		{ ennemi("atelier_drones", 1.25), ennemi("atelier_androides", 1.25), ennemi("atelier_drones", 1.25) },
		210,
		45,
		50
	),
	niveau({ boss("atelier_mechas", 1), ennemi("atelier_titans", 1), ennemi("atelier_titans", 1) }, 300, 100, 100),
}

Reglages.COMBAT = {
	equipe = 3, -- robots par équipe ; un même type peut revenir plusieurs fois
	dureeMax = 60, -- s : au-delà, défaite
	partRejouer = 0.25, -- part des pièces d'un niveau déjà gagné (arrondie vers le bas, 1 au moins)
	delaiDemande = 1, -- s au moins entre deux demandes d'un même joueur (lancer, améliorer) ; les autres sont ignorées
	retour = 3, -- s après la fin du combat avant de ramener le joueur sur sa parcelle
	amelioration = {
		bonus = 0.1, -- +10 % de vie et d'attaque de base par niveau d'amélioration
		coutBase = 10, -- pièces de combat pour passer du niveau 0 au niveau 1
		croissance = 1.5, -- le coût de chaque niveau suivant est multiplié par ceci (arrondi vers le bas)
	},
	boss = {
		vie = 5, -- multiplicateurs appliqués en plus de la force
		attaque = 1.5,
	},
	-- Statistiques de base de chaque type de robot : plus sa machine est chère, plus il est fort (vie et dégâts par
	-- seconde x1,25 par rang). Trois profils tournent : normal (1 coup/s), rapide (2 coups/s, coups deux fois plus
	-- faibles), lourd (0,5 coup/s, coups deux fois plus forts).
	robots = {
		presse_boulons = { vie = 300, attaque = 10, cadence = 1 },
		presse_engrenages = { vie = 375, attaque = 6, cadence = 2 },
		atelier_cables = { vie = 468, attaque = 31, cadence = 0.5 },
		atelier_moteurs = { vie = 585, attaque = 20, cadence = 1 },
		atelier_batteries = { vie = 732, attaque = 12, cadence = 2 },
		atelier_capteurs = { vie = 915, attaque = 61, cadence = 0.5 },
		atelier_bras = { vie = 1143, attaque = 38, cadence = 1 },
		atelier_chassis = { vie = 1431, attaque = 24, cadence = 2 },
		atelier_cerveaux = { vie = 1788, attaque = 119, cadence = 0.5 },
		chaine_robots = { vie = 2235, attaque = 75, cadence = 1 },
		atelier_drones = { vie = 2793, attaque = 47, cadence = 2 },
		atelier_androides = { vie = 3492, attaque = 233, cadence = 0.5 },
		atelier_mechas = { vie = 4365, attaque = 146, cadence = 1 },
		atelier_titans = { vie = 5457, attaque = 91, cadence = 2 },
		forge_colosses = { vie = 6822, attaque = 455, cadence = 0.5 },
	} :: { [string]: Statistiques },
	niveaux = NIVEAUX,
}

return Reglages
