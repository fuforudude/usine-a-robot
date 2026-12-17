--!strict
-- Toutes les valeurs d'équilibrage du jeu, en lecture seule : c'est ici qu'on ajuste les prix et les gains.
-- Ce module ne dépend de rien : il se charge aussi dans Lune (voir l'en-tête de Disposition.luau).

export type Effet =
	{ genre: "generateur", valeur: number, periode: number } -- une pièce de `valeur` toutes les `periode` secondes
	| { genre: "ameliorateur", multiplicateur: number } -- multiplie une fois chaque pièce qui passe dessous
	| { genre: "decor" } -- aucun effet sur le revenu, mais nécessaire pour finir l'étage (et acheter le suivant)
	| { genre: "arme", arme: Arme } -- un porte-arme où tout joueur prend cette arme ; comme un décor pour l'économie

-- Une arme (spec 2026-12-16-armes-course-portail). Les dégâts sont décidés par le serveur (Armes.luau, ReglesArmes).
export type Arme = {
	distance: boolean, -- false : corps à corps ; true : tir à distance (ligne de vue exigée)
	degats: number, -- points de vie retirés par coup
	cadence: number, -- coups par seconde au plus (le serveur ignore les coups plus rapprochés)
	portee: number, -- studs au plus entre les deux personnages
}

export type Achat = {
	id: string, -- stable : il est dans les sauvegardes, ne jamais le renommer ni le réutiliser
	nom: string, -- affiché au joueur
	prix: number, -- 0 = offert dès le départ, sans bouton
	prerequis: { string }, -- identifiants à posséder avant que le bouton apparaisse
	effet: Effet,
}

local Reglages = {}

Reglages.PARCELLES = 6 -- parcelles par serveur, donc joueurs au plus

Reglages.TAPIS = {
	vitesse = 10, -- studs/s : fixe à la fois la date de vente (serveur) et l'animation (client)
}

Reglages.ETAT = {
	delaiEnvoi = 0.1, -- s au moins entre deux EtatJoueur dus aux ventes (au plus 10 par s et par joueur, ventes groupées) ; un achat ou un combat part tout de suite
}

Reglages.DONNEES = {
	version = 3, -- version du profil sauvegardé (2 : étages et combats, renaissance retirée ; 3 : collecteur)
}

-- Ascenseur (spec 2026-12-17-etage-2-ascenseur) : une cabine pilotée par le serveur entre les trois niveaux.
Reglages.ASCENSEUR = {
	vitesse = 10, -- studs/s au plus, au milieu du trajet ; départ et arrivée en douceur (rez -> étage 2 : 6,3 s)
	attente = 3, -- s portes ouvertes à chaque arrêt avant de partir vers l'arrêt demandé suivant
	portee = 8, -- studs : distance d'activation des boutons (cabine et appel), le serveur tolère 4 de plus
	delaiDemande = 0.5, -- s au moins entre deux demandes d'un même joueur ; les autres sont ignorées
	sondage = 0.5, -- s entre deux recherches de joueurs coincés dans le puits (hors de la cabine), ramenés dedans
}

Reglages.COLLECTEUR = {
	antiRebond = 1, -- s au moins entre deux vidages du collecteur par un même joueur (la plaque touche plusieurs fois)
	portee = 12, -- studs au plus entre le personnage et le centre de la plaque : un faux contact à distance est ignoré
	sondage = 0.5, -- s entre deux vérifications de la présence du propriétaire sur sa plaque (Touched ne se répète pas pour qui reste immobile)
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

local function arme(id: string, nom: string, prix: number, prerequis: { string }, stats: Arme): Achat
	local effet: Effet = { genre = "arme", arme = stats }
	return { id = id, nom = nom, prix = prix, prerequis = prerequis, effet = effet }
end

-- Le catalogue, dans l'ordre d'achat prévu (celui que simule tests/partage/Equilibrage.spec.luau). Prix : en jouant
-- activement (vider le collecteur dès qu'on peut payer, acheter dès qu'on a l'argent), environ 26 s d'attente avant
-- chaque achat, 30 s au plus (spec 2026-12-16-collecteur-rythme) ; la simulation le vérifie. Changer un revenu ou un
-- prix : relancer les tests, une attente au-delà de 30 s les fait échouer.
local ACHATS: { Achat } = {
	generateur("presse_boulons", "Presse à boulons", 0, 1, 1, {}),
	generateur("presse_engrenages", "Presse à engrenages", 8, 4, 2, { "presse_boulons" }),
	ameliorateur("polissage", "Polissage", 37, 1.25, { "presse_engrenages" }),
	decor("portail", "Portail", 84, { "polissage" }),
	generateur("atelier_cables", "Atelier de câbles", 97, 12, 2, { "presse_engrenages", "polissage" }),
	ameliorateur("peinture", "Cabine de peinture", 120, 1.5, { "polissage" }),
	generateur("atelier_moteurs", "Atelier de moteurs", 330, 30, 2, { "atelier_cables" }),
	decor("mur_gauche", "Mur gauche", 550, { "portail", "peinture", "atelier_moteurs" }),
	ameliorateur("soudure", "Soudure", 1100, 1.25, { "peinture", "atelier_moteurs" }),
	generateur("atelier_batteries", "Atelier de batteries", 1200, 70, 2, { "atelier_moteurs" }),
	decor("mur_droit", "Mur droit", 1600, { "mur_gauche", "soudure", "atelier_batteries" }),
	ameliorateur("vernis", "Vernis", 3500, 1.5, { "soudure" }),
	generateur("atelier_capteurs", "Atelier de capteurs", 3900, 150, 2, { "atelier_batteries" }),
	ameliorateur("calibrage", "Banc de calibrage", 7500, 1.25, { "vernis", "atelier_capteurs" }),
	decor("bureau", "Bureau", 13000, { "mur_droit", "calibrage" }),
	generateur("atelier_bras", "Atelier de bras", 15000, 330, 2, { "atelier_capteurs" }),
	ameliorateur("programmation", "Programmation", 19000, 1.5, { "calibrage", "bureau" }),
	decor("mur_fond", "Mur du fond", 39000, { "mur_droit", "programmation", "atelier_bras" }),
	decor("mur_avant", "Mur avant", 42000, { "mur_fond" }), -- ferme l'entrée, avec une porte (Disposition.PORTE)
	-- Champ de force dans la porte : seul le propriétaire passe (Disposition.CHAMP_FORCE).
	decor("portail_securite", "Portail de sécurité", 46000, { "mur_avant" }),
	-- Les cinq armes remplacent les cinq décors de la rangée de droite : mêmes identifiants (déjà dans les sauvegardes,
	-- leur bâtiment devient un porte-arme au même emplacement), donc aucune migration. Les deux premières frappent au
	-- corps à corps, les trois plus chères tirent à distance.
	arme(
		"cuve",
		"Clé à molette",
		51000,
		{ "programmation", "atelier_bras" },
		{ distance = false, degats = 15, cadence = 1.5, portee = 7 }
	),
	generateur("atelier_chassis", "Atelier de châssis", 52000, 750, 2, { "atelier_bras" }),
	ameliorateur("chromage", "Chromage", 66000, 1.25, { "programmation", "atelier_chassis" }),
	arme(
		"antenne",
		"Masse hydraulique",
		120000,
		{ "bureau", "chromage" },
		{ distance = false, degats = 30, cadence = 1, portee = 8 }
	),
	generateur("atelier_cerveaux", "Atelier de cerveaux", 140000, 1700, 2, { "atelier_chassis" }),
	ameliorateur("blindage", "Blindage", 170000, 1.5, { "chromage", "atelier_cerveaux" }),
	arme(
		"cheminee",
		"Pistolet à rivets",
		360000,
		{ "cuve", "blindage" },
		{ distance = true, degats = 15, cadence = 2, portee = 60 }
	),
	ameliorateur("emballage", "Emballage", 490000, 1.25, { "blindage" }),
	generateur("chaine_robots", "Chaîne de robots", 530000, 4000, 2, { "atelier_cerveaux" }),
	arme(
		"panneaux_solaires",
		"Fusil laser",
		670000,
		{ "antenne", "emballage", "chaine_robots" },
		{ distance = true, degats = 35, cadence = 1, portee = 75 }
	),
	ameliorateur("certification", "Certification", 1400000, 1.5, { "emballage", "chaine_robots" }),
	arme(
		"entrepot",
		"Canon à plasma",
		1500000,
		{ "mur_fond", "certification" },
		{ distance = true, degats = 55, cadence = 0.8, portee = 90 }
	),
	decor("statue_robot", "Statue du robot", 2100000, { "entrepot", "certification" }),
}
Reglages.ACHATS = ACHATS

-- Combat entre joueurs (spec 2026-12-16-armes-course-portail) ; les armes sont dans ACHATS. Le client ne lit que
-- vitesseMarche et vitesseCourse.
Reglages.JOUEURS = {
	vie = 100, -- points de vie d'un personnage (la régénération de Roblox, 1 % par seconde, est gardée)
	vitesseMarche = 16, -- studs/s : la marche de Roblox
	vitesseCourse = 26, -- studs/s, Maj maintenue (PC) ou gâchette gauche (manette) ; pas de course sur mobile
	reapparition = 3, -- s entre la mort et la réapparition dans sa base (Players.RespawnTime)
	invulnerabilite = 5, -- s de protection (ForceField) à chaque apparition ; frapper l'arrête aussitôt
	angleCorpsACorps = 60, -- degrés au plus entre la visée et la cible, corps à corps
	angleTir = 12, -- degrés au plus entre la visée et la cible, à distance (aide à la visée, utile sur mobile)
	porteePrise = 10, -- studs au plus entre le personnage et le porte-arme pour prendre une arme
	-- s : une victime qui meurt (coup, Reset, chute dans le vide) ou quitte le serveur moins de delaiVol après le dernier
	-- coup reçu donne une part de son argent à l'auteur de ce coup (spec, « Après la relecture »)
	delaiVol = 10,
	partVol = 0.25, -- part de l'argent du compte de la victime prise par le tueur (arrondie vers le bas ; le collecteur est sûr)
	sondagePortail = 0.5, -- s entre deux contrôles serveur des intrus dans une base fermée par son portail de sécurité
}

-- Les étages, du premier au dernier. Ajouter un étage = une entrée ici (son prix et ses achats, identifiants nouveaux),
-- son plan dans Disposition.ETAGES, et sa construction par World : rien d'autre à changer.
-- Prix de l'étage et de ses achats : même règle des 30 s que le rez-de-chaussée, vérifiée jusqu'au dernier étage. Ses
-- machines, à étage complet (5 portes) : la première produit plus que la chaîne de robots du bas (46 349 /s), la
-- dernière environ 20 fois plus. Valeurs simulées par tests/partage/Equilibrage.spec.luau.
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
		prix = 2100000,
		achats = {
			generateur("atelier_drones", "Atelier de drones", 1800000, 25000, 2, {}),
			ameliorateur("circuits_dores", "Circuits dorés", 2200000, 1.25, { "atelier_drones" }),
			generateur("atelier_androides", "Atelier d'androïdes", 2400000, 51000, 2, { "circuits_dores" }),
			decor("mur_gauche_etage_1", "Mur gauche (étage 1)", 2500000, { "atelier_androides" }),
			ameliorateur("bouclier_plasma", "Bouclier plasma", 2600000, 1.5, { "atelier_androides" }),
			generateur("atelier_mechas", "Atelier de mechas", 3500000, 103000, 2, { "bouclier_plasma" }),
			ameliorateur("turbo", "Turbo", 3900000, 1.25, { "atelier_mechas" }),
			decor("mur_droit_etage_1", "Mur droit (étage 1)", 6500000, { "mur_gauche_etage_1", "turbo" }),
			generateur("atelier_titans", "Atelier de titans", 6600000, 210000, 2, { "turbo" }),
			ameliorateur("hologramme", "Hologramme", 7600000, 1.5, { "atelier_titans" }),
			decor("mur_fond_etage_1", "Mur du fond (étage 1)", 13500000, { "mur_droit_etage_1", "hologramme" }),
			generateur("forge_colosses", "Forge de colosses", 14000000, 420000, 2, { "hologramme" }),
			ameliorateur("noyau_quantique", "Noyau quantique", 20000000, 1.25, { "forge_colosses" }),
			decor("mur_avant_etage_1", "Mur avant (étage 1)", 35000000, { "mur_fond_etage_1", "noyau_quantique" }),
		},
	},
	-- Étage 2 (spec 2026-12-17-etage-2-ascenseur) : comme l'étage 1, plus l'ascenseur, un décor (sans revenu) qui dessert
	-- les trois niveaux. Machines : la première produit plus que la forge de colosses à étage 1 complet, la dernière
	-- environ 20 fois plus.
	{
		id = "etage_2",
		nom = "Étage 2",
		prix = 58000000,
		achats = {
			generateur("atelier_cyborgs", "Atelier de cyborgs", 34000000, 500000, 2, {}),
			ameliorateur("aimants_supra", "Aimants supraconducteurs", 35000000, 1.25, { "atelier_cyborgs" }),
			generateur("atelier_sentinelles", "Atelier de sentinelles", 36000000, 1000000, 2, { "aimants_supra" }),
			decor("mur_gauche_etage_2", "Mur gauche (étage 2)", 37000000, { "atelier_sentinelles" }),
			ameliorateur("reacteur_fusion", "Réacteur à fusion", 56000000, 1.5, { "atelier_sentinelles" }),
			decor("ascenseur", "Ascenseur", 84000000, { "mur_gauche_etage_2", "reacteur_fusion" }),
			generateur("atelier_gardiens", "Atelier de gardiens", 86000000, 2000000, 2, { "reacteur_fusion" }),
			ameliorateur("nanites", "Nanites", 88000000, 1.25, { "atelier_gardiens" }),
			decor("mur_droit_etage_2", "Mur droit (étage 2)", 130000000, { "ascenseur", "nanites" }),
			generateur("fonderie_geants", "Fonderie de géants", 150000000, 4100000, 2, { "nanites" }),
			ameliorateur("matrice_neurale", "Matrice neurale", 160000000, 1.5, { "fonderie_geants" }),
			decor("mur_fond_etage_2", "Mur du fond (étage 2)", 300000000, { "mur_droit_etage_2", "matrice_neurale" }),
			generateur("forge_leviathans", "Forge de léviathans", 350000000, 8200000, 2, { "matrice_neurale" }),
			ameliorateur("singularite", "Singularité", 380000000, 1.25, { "forge_leviathans" }),
			decor("mur_avant_etage_2", "Mur avant (étage 2)", 580000000, { "mur_fond_etage_2", "singularite" }),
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
	secondes: number, -- 1re victoire : argent = revenu par seconde de l'usine x secondes (environ un achat)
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
-- `secondes` : la 1re victoire rapporte environ l'achat que le joueur s'apprête à faire quand le niveau devient
-- accessible (calibré par « Gains des combats » dans tests/partage/Equilibrage.spec.luau : si les prix ou le rythme
-- des achats changent, ce test dit lesquelles refaire).
local NIVEAUX: { NiveauCombat } = {
	niveau({ ennemi("presse_boulons", 0.6), ennemi("presse_boulons", 0.6), ennemi("presse_boulons", 0.6) }, 8, 10, 10),
	niveau({ ennemi("presse_engrenages", 1), ennemi("presse_boulons", 1), ennemi("atelier_cables", 1) }, 12, 15, 15),
	niveau(
		{ ennemi("atelier_moteurs", 1.25), ennemi("atelier_cables", 1.25), ennemi("atelier_moteurs", 1.25) },
		12,
		20,
		20
	),
	niveau(
		{ ennemi("atelier_batteries", 1.25), ennemi("atelier_capteurs", 1.25), ennemi("atelier_batteries", 1.25) },
		15,
		25,
		25
	),
	niveau({ boss("atelier_capteurs", 1.25) }, 15, 50, 50),
	niveau(
		{ ennemi("atelier_chassis", 1.25), ennemi("atelier_bras", 1.25), ennemi("atelier_chassis", 1.25) },
		14,
		30,
		35
	),
	niveau(
		{ ennemi("atelier_cerveaux", 1.25), ennemi("atelier_chassis", 1.25), ennemi("atelier_cerveaux", 1.25) },
		12,
		35,
		40
	),
	niveau(
		{ ennemi("chaine_robots", 1.25), ennemi("atelier_cerveaux", 1.25), ennemi("chaine_robots", 1.25) },
		23,
		40,
		45
	),
	niveau(
		{ ennemi("atelier_drones", 1.25), ennemi("atelier_androides", 1.25), ennemi("atelier_drones", 1.25) },
		16,
		45,
		50
	),
	niveau({ boss("atelier_mechas", 1), ennemi("atelier_titans", 1), ennemi("atelier_titans", 1) }, 13, 100, 100),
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
		atelier_cyborgs = { vie = 8527, attaque = 285, cadence = 1 },
		atelier_sentinelles = { vie = 10659, attaque = 178, cadence = 2 },
		atelier_gardiens = { vie = 13324, attaque = 889, cadence = 0.5 },
		fonderie_geants = { vie = 16655, attaque = 557, cadence = 1 },
		forge_leviathans = { vie = 20819, attaque = 348, cadence = 2 },
	} :: { [string]: Statistiques },
	niveaux = NIVEAUX,
}

return Reglages
