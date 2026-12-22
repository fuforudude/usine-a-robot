--!strict
-- Toutes les valeurs d'équilibrage du jeu, en lecture seule : c'est ici qu'on ajuste les prix et les gains.
-- Ce module ne dépend de rien : il se charge aussi dans Lune (voir l'en-tête de Disposition.luau).

export type Effet =
	{ genre: "generateur", valeur: number, periode: number } -- une pièce de `valeur` toutes les `periode` secondes
	| { genre: "ameliorateur", multiplicateur: number } -- multiplie une fois chaque pièce qui passe dessous
	| { genre: "decor" } -- aucun effet sur le revenu, mais nécessaire pour finir l'étage (et acheter le suivant)
	| { genre: "arme", arme: Arme } -- un porte-arme où tout joueur prend cette arme ; comme un décor pour l'économie

-- Une arme (spec 2026-12-16-armes-course-portail). Les dégâts sont décidés par le serveur (Armes.luau, ReglesArmes).
-- Tir à distance (spec 2026-12-17-armes-etages) : un projectile qui vole (simulé par le serveur, esquivable) ou, sans
-- `projectile`, un rayon instantané ; dans les deux cas, dégât seulement si le tir touche.
export type Arme = {
	distance: boolean, -- false : corps à corps ; true : tir à distance (ligne de vue exigée)
	degats: number, -- points de vie retirés par coup
	cadence: number, -- coups par seconde au plus (le serveur ignore les coups plus rapprochés)
	portee: number, -- studs au plus entre les deux personnages (distance de vol au plus d'un projectile)
	projectile: Projectile?, -- à distance : un tir qui vole ; nil : un rayon instantané
	eclair: boolean?, -- rayon instantané dessiné en arc électrique (visuel seulement)
}

-- Un projectile : avance en ligne droite à `vitesse`, touche un joueur dont le corps passe à moins de `rayon` de sa
-- trajectoire, s'arrête sur le premier obstacle solide ; `explosion` : à l'impact, blesse aussi tous les joueurs dans ce
-- rayon (sans rien casser).
export type Projectile = { vitesse: number, rayon: number, explosion: number? }

-- Catégorie d'un achat (spec 2026-12-17-progression-parallele). Chaque catégorie d'un niveau est une chaîne : son
-- premier achat est proposé dès que le niveau est là, chacun des suivants dès que le précédent est acheté, quoi qu'il en
-- soit des autres chaînes (seul le prix freine). Usines : générateurs ; buffers : améliorateurs (portes) ; utilitaires :
-- portails, murs, ascenseur (à l'étage 2, avant les murs) ; armes : porte-armes (rez-de-chaussée) ; décorations : sans effet, chacune débloquée par un
-- mur du niveau (la k-ième au k-ième mur). « etage » : le bouton d'achat d'un étage (Etage), proposé quand tout le
-- niveau du dessous est acheté.
export type Categorie = "usine" | "buffer" | "utilitaire" | "arme" | "decoration" | "etage"

export type Achat = {
	id: string, -- stable : il est dans les sauvegardes, ne jamais le renommer ni le réutiliser
	nom: string, -- affiché au joueur
	prix: number, -- 0 = offert dès le départ, sans bouton
	prerequis: { string }, -- identifiants à posséder avant que le bouton apparaisse : le précédent de sa chaîne
	effet: Effet,
	categorie: Categorie,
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
	version = 5, -- version du profil sauvegardé (2 : étages et combats, renaissance retirée ; 3 : collecteur ; 4 : combats tour par tour ; 5 : tower defense)
}

-- Ascenseur (spec 2026-12-17-etage-2-ascenseur) : une cabine pilotée par le serveur entre les trois niveaux.
Reglages.ASCENSEUR = {
	vitesse = 15, -- studs/s au plus, au milieu du trajet ; départ et arrivée en douceur (rez -> étage 2 : environ 4,3 s)
	attente = 2, -- s portes ouvertes à chaque arrêt avant de partir vers l'arrêt demandé suivant
	portee = 8, -- studs : distance d'activation des boutons (cabine et appel), le serveur tolère 4 de plus
	delaiDemande = 0.5, -- s au moins entre deux demandes d'un même joueur ; les autres sont ignorées
	sondage = 0.5, -- s entre deux recherches de joueurs coincés dans le puits (hors de la cabine), ramenés dedans
}

-- Sons du jeu (spec 2026-12-17-ressenti-ascenseur) : identifiants Roblox du type "rbxassetid://123456". Une chaîne vide =
-- pas de son (le jeu marche très bien sans). World dépose ici les identifiants trouvés ; le client ne lit que ceci.
-- Creator Store, bibliothèque Pro Sound Effects de Roblox (gratuite, utilisable partout) ; chacun joué dans Studio.
Reglages.SONS = {
	-- un clic mécanique court : invite déclenchée (prendre une arme, appeler, utiliser) ou bouton d'achat acheté
	clic = "rbxassetid://9119717523", -- Switch Click On Or Off Toggle Button 2 (0,23 s)
	coup = "rbxassetid://9125672726", -- une arme au corps à corps frappe : Sledge Hammer Hits On I-Beam (1,3 s)
	tir = "rbxassetid://9116227010", -- une arme à distance tire : Laser Blasts Transporter Elements 4 (0,8 s)
}

-- Ressenti des actions (spec 2026-12-17-ressenti-ascenseur) : purement visuel et sonore, côté client ; rien ici ne
-- change ce que le serveur valide ou accorde.
Reglages.RESSENTI = {
	enfoncement = 0.2, -- studs dont un bouton ou un présentoir s'enfonce quand on l'actionne
	dureeClic = 0.25, -- s : durée du retour au clic (enfoncement et éclat, puis retour)
	etincelles = 8, -- étincelles lancées par un clic ou un impact
	-- Geste d'une arme au corps à corps (tenue tête en haut) : élan (bras levé, tête de l'arme en arrière), puis frappe
	-- de haut en bas (tête de l'arme vers l'avant), puis retour.
	elan = 35, -- degrés : l'arme bascule en arrière à l'élan
	angleCoup = 95, -- degrés : l'arme bascule vers l'avant à la frappe
	bras = 70, -- degrés : le bras se lève à l'élan, puis redescend d'autant sous sa position à la frappe (la moitié)
	dureeGeste = 0.45, -- s : durée du geste de corps à corps (élan, frappe, retour)
	dureeCoup = 0.22, -- s : durée du recul d'un tir
	dureeRayon = 0.15, -- s : un rayon instantané (laser, éclair) reste visible ce temps, en s'effaçant
	recul = 0.45, -- studs : recul d'une arme à distance au tir (la poignée recule dans la main)
	cabrage = 12, -- degrés : de combien la bouche d'une arme à distance se relève au tir
	volume = 0.6, -- volume des sons de ressenti (0 à 1)
}

-- Bouton d'argent de test (spec 2026-12-17-argent-de-test) : remplit le collecteur de tout ce qu'il faut pour tout acheter.
-- Droit : Studio, ou la place de test, ou un compte de la liste (le serveur décide, le client n'affiche que).
Reglages.TEST = {
	placeId = 131433330214094, -- la place de test : tout joueur y a le bouton
	comptes = { 648492337 }, -- UserId qui ont le bouton partout, production comprise (fuforudude)
	delaiAppui = 1, -- s au moins entre deux appuis d'un même joueur ; un appui trop rapproché est ignoré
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
	return { id = id, nom = nom, prix = prix, prerequis = prerequis, effet = effet, categorie = "usine" }
end

local function ameliorateur(id: string, nom: string, prix: number, multiplicateur: number, prerequis: { string }): Achat
	local effet: Effet = { genre = "ameliorateur", multiplicateur = multiplicateur }
	return { id = id, nom = nom, prix = prix, prerequis = prerequis, effet = effet, categorie = "buffer" }
end

local function utilitaire(id: string, nom: string, prix: number, prerequis: { string }): Achat
	local effet: Effet = { genre = "decor" }
	return { id = id, nom = nom, prix = prix, prerequis = prerequis, effet = effet, categorie = "utilitaire" }
end

local function decoration(id: string, nom: string, prix: number, prerequis: { string }): Achat
	local effet: Effet = { genre = "decor" }
	return { id = id, nom = nom, prix = prix, prerequis = prerequis, effet = effet, categorie = "decoration" }
end

local function arme(id: string, nom: string, prix: number, prerequis: { string }, stats: Arme): Achat
	local effet: Effet = { genre = "arme", arme = stats }
	return { id = id, nom = nom, prix = prix, prerequis = prerequis, effet = effet, categorie = "arme" }
end

-- Le catalogue du rez-de-chaussée, dans l'ordre d'achat prévu (celui que simule tests/partage/Equilibrage.spec.luau :
-- les chaînes y sont entrelacées). Les prérequis forment les chaînes (spec 2026-12-17-progression-parallele) :
--   usines : presse à boulons (offerte) -> presse à engrenages -> ... -> chaîne de robots ;
--   buffers : polissage -> peinture -> ... -> certification ;
--   utilitaires : portail -> mur gauche -> mur droit -> mur du fond -> mur avant -> portail de sécurité ;
--   armes : clé à molette (cuve) -> masse (antenne) -> pistolet (cheminee) -> fusil (panneaux_solaires) -> canon (entrepot) ;
--   décorations : extincteur au mur gauche, bureau au mur droit, plante au mur du fond, statue (la grande) au mur avant.
-- Prix : en jouant activement (vider le collecteur dès qu'on peut payer, acheter dès qu'on a l'argent), environ 26 s
-- d'attente avant chaque achat, 30 s au plus ; la simulation le vérifie. Changer un revenu ou un prix : relancer les
-- tests, une attente au-delà de 30 s les fait échouer.
local ACHATS: { Achat } = {
	generateur("presse_boulons", "Presse à boulons", 0, 1, 1, {}),
	generateur("presse_engrenages", "Presse à engrenages", 11, 4, 2, { "presse_boulons" }),
	ameliorateur("polissage", "Polissage", 40, 1.25, {}),
	utilitaire("portail", "Portail", 79, {}),
	generateur("atelier_cables", "Atelier de câbles", 110, 12, 2, { "presse_engrenages" }),
	ameliorateur("peinture", "Cabine de peinture", 130, 1.5, { "polissage" }),
	-- Les cinq armes occupent les emplacements des anciens décors de la rangée de droite : mêmes identifiants (déjà
	-- dans les sauvegardes), leur bâtiment est un porte-arme. Les deux premières frappent au corps à corps, les trois
	-- plus chères tirent à distance.
	arme("cuve", "Clé à molette", 370, {}, { distance = false, degats = 15, cadence = 1.5, portee = 7 }),
	generateur("atelier_moteurs", "Atelier de moteurs", 450, 30, 2, { "atelier_cables" }),
	utilitaire("mur_gauche", "Mur gauche", 500, { "portail" }),
	ameliorateur("soudure", "Soudure", 1100, 1.25, { "peinture" }),
	decoration("extincteur", "Extincteur", 1300, { "mur_gauche" }),
	generateur("atelier_batteries", "Atelier de batteries", 1700, 70, 2, { "atelier_moteurs" }),
	utilitaire("mur_droit", "Mur droit", 1500, { "mur_gauche" }),
	ameliorateur("vernis", "Vernis", 3700, 1.5, { "soudure" }),
	generateur("atelier_capteurs", "Atelier de capteurs", 4000, 150, 2, { "atelier_batteries" }),
	ameliorateur("calibrage", "Banc de calibrage", 8400, 1.25, { "vernis" }),
	decoration("bureau", "Bureau", 11000, { "mur_droit" }),
	arme("antenne", "Masse hydraulique", 16000, { "cuve" }, { distance = false, degats = 30, cadence = 1, portee = 8 }),
	generateur("atelier_bras", "Atelier de bras", 16000, 330, 2, { "atelier_capteurs" }),
	ameliorateur("programmation", "Programmation", 23000, 1.5, { "calibrage" }),
	utilitaire("mur_fond", "Mur du fond", 45000, { "mur_droit" }),
	decoration("plante_verte", "Plante verte", 44000, { "mur_fond" }),
	generateur("atelier_chassis", "Atelier de châssis", 52000, 750, 2, { "atelier_bras" }),
	ameliorateur("chromage", "Chromage", 79000, 1.25, { "programmation" }),
	arme(
		"cheminee",
		"Pistolet à rivets",
		120000,
		{ "antenne" },
		-- rivet lent : 1,5 s pour sa portée, de quoi l'esquiver de loin
		{ distance = true, degats = 15, cadence = 2, portee = 60, projectile = { vitesse = 40, rayon = 0.4 } }
	),
	utilitaire("mur_avant", "Mur avant", 130000, { "mur_fond" }), -- ferme l'entrée, avec une porte (Disposition.PORTE)
	generateur("atelier_cerveaux", "Atelier de cerveaux", 150000, 1700, 2, { "atelier_chassis" }),
	ameliorateur("blindage", "Blindage", 210000, 1.5, { "chromage" }),
	-- Champ de force dans la porte : seul le propriétaire passe (Disposition.CHAMP_FORCE).
	utilitaire("portail_securite", "Portail de sécurité", 320000, { "mur_avant" }),
	ameliorateur("emballage", "Emballage", 570000, 1.25, { "blindage" }),
	arme(
		"panneaux_solaires",
		"Fusil laser",
		520000,
		{ "cheminee" },
		{ distance = true, degats = 35, cadence = 1, portee = 75 }
	),
	generateur("chaine_robots", "Chaîne de robots", 580000, 4000, 2, { "atelier_cerveaux" }),
	ameliorateur("certification", "Certification", 910000, 1.5, { "emballage" }),
	arme(
		"entrepot",
		"Canon à plasma",
		1600000,
		{ "panneaux_solaires" },
		-- grosse boule lente ; petite explosion (6 studs) qui ne casse rien
		{
			distance = true,
			degats = 55,
			cadence = 0.8,
			portee = 90,
			projectile = { vitesse = 30, rayon = 1, explosion = 6 },
		}
	),
	decoration("statue_robot", "Statue du robot", 2200000, { "mur_avant" }),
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
	-- Part de l'intervalle entre deux coups (1 / cadence) exigée par le serveur : le réseau rapproche parfois deux coups
	-- que le client a bien espacés. Le client, lui, exige l'intervalle entier (il ne montre que des coups acceptés).
	toleranceCadence = 0.85,
	porteePrise = 10, -- studs au plus entre le personnage et le porte-arme pour prendre une arme
	-- s : une victime qui meurt (coup, Reset, chute dans le vide) ou quitte le serveur moins de delaiVol après le dernier
	-- coup reçu donne une part de son argent à l'auteur de ce coup (spec, « Après la relecture »)
	delaiVol = 10,
	partVol = 0.25, -- part de l'argent du compte de la victime prise par le tueur (arrondie vers le bas ; le collecteur est sûr)
	sondagePortail = 0.5, -- s entre deux contrôles serveur des intrus dans une base fermée par son portail de sécurité
	-- Corps d'un personnage pour les projectiles : un segment vertical de la racine (HumanoidRootPart) - bas à racine +
	-- haut, épais de `rayon` (studs) : des pieds au sommet de la tête d'un avatar R15.
	corps = { rayon = 1, bas = 2, haut = 1.5 },
}

-- Stats des armes des étages (spec 2026-12-17-armes-etages), passées à arme(...) dans le catalogue des étages.
local ARMES_ETAGES: { [string]: Arme } = {
	-- étage 1 : corps à corps plus fort que la masse (50 dégâts/s contre 30)
	tronconneuse = { distance = false, degats = 20, cadence = 2.5, portee = 7 },
	-- étage 2 : arc électrique instantané, plus fort que le canon à plasma (54 dégâts/s contre 44)
	lance_eclairs = { distance = true, degats = 45, cadence = 1.2, portee = 80, eclair = true },
}
Reglages.ARMES_ETAGES = ARMES_ETAGES

-- Potions (spec 2026-12-17-armes-etages) : l'achat pose un distributeur (Disposition, « Distributeur ») où tout joueur,
-- même d'une autre base, prend une potion (un Tool) ; il la boit en l'activant. Effet : un attribut posé par le serveur
-- sur le Player pendant `duree` secondes, effacé à la mort (la potion pas encore bue est perdue aussi) :
--   MultiplicateurVitesse (Disposition.ATTRIBUTS.multiplicateurVitesse) : lu par le client (Course), marche et course ;
--   MultiplicateurDegats (Disposition.ATTRIBUTS.multiplicateurDegats) : lu par le serveur de combat (Armes), qui
--     multiplie les dégâts d'un coup avec ReglesPotions.degats(arme.degats, attaquant:GetAttribute(...)).
-- Attribut absent = pas d'effet. Une potion bue pendant l'effet le prolonge (de `duree` à partir de là), sans cumuler.
export type Potion = {
	effet: "vitesse" | "degats",
	multiplicateur: number, -- 1,5 : +50 %
}
Reglages.POTIONS = {
	duree = 30, -- s d'effet après avoir bu
	delai = 60, -- s au moins entre deux prises d'un même joueur au même distributeur ; une prise plus rapprochée est ignorée
	porteePrise = 10, -- studs : distance de l'invite « Prendre » (le serveur tolère 4 de plus)
	potions = {
		potion_vitesse = { effet = "vitesse", multiplicateur = 1.5 }, -- étage 1
		potion_force = { effet = "degats", multiplicateur = 1.5 }, -- étage 2
	} :: { [string]: Potion },
}

-- Les étages, du premier au dernier. Ajouter un étage = une entrée ici (son prix et ses achats, identifiants nouveaux),
-- son plan dans Disposition.ETAGES, et sa construction par World : rien d'autre à changer.
-- Prix de l'étage et de ses achats : même règle des 30 s que le rez-de-chaussée, vérifiée jusqu'au dernier étage
-- (tests/partage/Equilibrage.spec.luau, qui imprime aussi les chiffres). Plus on monte, plus c'est cher (décision de
-- l'utilisateur, 2026-12-17) : dans chaque catégorie, le moins cher d'un étage coûte au moins 2 fois le plus cher de
-- l'étage du dessous ; le bouton de l'étage 1 coûte au moins 1,9 M, celui de chaque étage suivant au moins 2 fois plus.
-- Machines (spec 2026-12-17-armes-etages) : chaque étage a 9 usines et 10 buffers, comme le rez. Les cinq premières
-- usines et buffers de chaque étage existaient avant : leurs valeurs n'ont pas baissé (un joueur qui les possède ne
-- perd aucun revenu). Les nouvelles usines suivent (environ x1,45 chacune), et la 1re usine de l'étage 2 produit plus
-- que la dernière de l'étage 1, étage complet. Les buffers alternent x1,25 et x1,5, comme au rez-de-chaussée.
export type Etage = {
	id: string, -- identifiant du bouton d'achat de l'étage, stable (comme un achat)
	nom: string, -- affiché au joueur
	prix: number,
	categorie: Categorie, -- toujours « etage »
	achats: { Achat }, -- dans l'ordre d'achat prévu ; le premier de chaque chaîne n'a pour prérequis que l'étage lui-même
}

-- Chaque étage a les mêmes chaînes que le rez-de-chaussée : usines, buffers, utilitaires (la potion de l'étage, puis les
-- quatre murs ; à l'étage 2, l'ascenseur d'abord), une arme et quatre décorations (trois discrètes, la 4e bien
-- visible), aux jalons des murs.
local ETAGES: { Etage } = {
	{
		id = "etage_1",
		nom = "Étage 1",
		prix = 1900000,
		categorie = "etage",
		achats = {
			generateur("atelier_drones", "Atelier de drones", 1200000, 25000, 2, {}),
			ameliorateur("circuits_dores", "Circuits dorés", 1900000, 1.25, {}),
			-- Potion de vitesse (Reglages.POTIONS) : un distributeur où tout joueur prend une potion.
			utilitaire("potion_vitesse", "Potion de vitesse", 2100000, {}),
			generateur("atelier_androides", "Atelier d'androïdes", 1600000, 51000, 2, { "atelier_drones" }),
			ameliorateur("bouclier_plasma", "Bouclier plasma", 2000000, 1.5, { "circuits_dores" }),
			utilitaire("mur_gauche_etage_1", "Mur gauche (étage 1)", 2800000, { "potion_vitesse" }),
			generateur("atelier_mechas", "Atelier de mechas", 3300000, 103000, 2, { "atelier_androides" }),
			ameliorateur("turbo", "Turbo", 2600000, 1.25, { "bouclier_plasma" }),
			decoration("caisses", "Pile de caisses", 4400000, { "mur_gauche_etage_1" }),
			arme("tronconneuse", "Tronçonneuse", 6300000, {}, ARMES_ETAGES.tronconneuse),
			generateur("atelier_titans", "Atelier de titans", 4900000, 210000, 2, { "atelier_mechas" }),
			ameliorateur("hologramme", "Hologramme", 4600000, 1.5, { "turbo" }),
			utilitaire("mur_droit_etage_1", "Mur droit (étage 1)", 7100000, { "mur_gauche_etage_1" }),
			generateur("forge_colosses", "Forge de colosses", 13000000, 420000, 2, { "atelier_titans" }),
			ameliorateur("noyau_quantique", "Noyau quantique", 11000000, 1.25, { "hologramme" }),
			decoration("fontaine", "Fontaine à eau", 15000000, { "mur_droit_etage_1" }),
			generateur("atelier_automates", "Atelier d'automates", 41000000, 610000, 2, { "forge_colosses" }),
			ameliorateur("refroidissement_azote", "Refroidissement à l'azote", 40000000, 1.5, { "noyau_quantique" }),
			utilitaire("mur_fond_etage_1", "Mur du fond (étage 1)", 67000000, { "mur_droit_etage_1" }),
			generateur("atelier_exosquelettes", "Exosquelettes", 78000000, 880000, 2, { "atelier_automates" }),
			ameliorateur("gyroscopes", "Gyroscopes", 90000000, 1.25, { "refroidissement_azote" }),
			decoration("etagere", "Étagère à pièces", 150000000, { "mur_fond_etage_1" }),
			generateur("atelier_golems", "Atelier de golems", 200000000, 1280000, 2, { "atelier_exosquelettes" }),
			ameliorateur("gravure_laser", "Gravure laser", 170000000, 1.5, { "gyroscopes" }),
			utilitaire("mur_avant_etage_1", "Mur avant (étage 1)", 300000000, { "mur_fond_etage_1" }),
			ameliorateur("alliage_titane", "Alliage de titane", 500000000, 1.25, { "gravure_laser" }),
			generateur("forge_goliaths", "Forge de goliaths", 410000000, 1860000, 2, { "atelier_golems" }),
			decoration("maquette_fusee", "Maquette de fusée", 420000000, { "mur_avant_etage_1" }),
			ameliorateur("ia_embarquee", "IA embarquée", 580000000, 1.5, { "alliage_titane" }),
		},
	},
	-- Étage 2 (spec 2026-12-17-etage-2-ascenseur) : comme l'étage 1, plus l'ascenseur, un utilitaire (sans revenu) qui
	-- dessert les trois niveaux, premier de la chaîne : il sert pendant toute la construction de l'étage (la potion et
	-- les murs viennent après lui).
	{
		id = "etage_2",
		nom = "Étage 2",
		prix = 690000000,
		categorie = "etage",
		achats = {
			generateur("atelier_cyborgs", "Atelier de cyborgs", 820000000, 2700000, 2, {}),
			ameliorateur("aimants_supra", "Aimants supraconducteurs", 1200000000, 1.25, {}),
			utilitaire("ascenseur", "Ascenseur", 1100000000, {}),
			generateur("atelier_sentinelles", "Atelier de sentinelles", 1200000000, 3900000, 2, { "atelier_cyborgs" }),
			ameliorateur("reacteur_fusion", "Réacteur à fusion", 1300000000, 1.5, { "aimants_supra" }),
			-- Potion de force (Reglages.POTIONS) : un distributeur où tout joueur prend une potion.
			utilitaire("potion_force", "Potion de force", 1200000000, { "ascenseur" }),
			generateur("atelier_gardiens", "Atelier de gardiens", 1300000000, 5700000, 2, { "atelier_sentinelles" }),
			ameliorateur("nanites", "Nanites", 1400000000, 1.25, { "reacteur_fusion" }),
			utilitaire("mur_gauche_etage_2", "Mur gauche (étage 2)", 1500000000, { "potion_force" }),
			decoration("chariot", "Chariot à outils", 1900000000, { "mur_gauche_etage_2" }),
			arme("lance_eclairs", "Lance-éclairs", 1900000000, {}, ARMES_ETAGES.lance_eclairs),
			generateur("fonderie_geants", "Fonderie de géants", 1400000000, 8200000, 2, { "atelier_gardiens" }),
			ameliorateur("matrice_neurale", "Matrice neurale", 1500000000, 1.5, { "nanites" }),
			utilitaire("mur_droit_etage_2", "Mur droit (étage 2)", 1600000000, { "mur_gauche_etage_2" }),
			generateur("forge_leviathans", "Forge de léviathans", 1600000000, 12000000, 2, { "fonderie_geants" }),
			ameliorateur("singularite", "Singularité", 1600000000, 1.25, { "matrice_neurale" }),
			decoration("ventilateur", "Ventilateur", 1700000000, { "mur_droit_etage_2" }),
			generateur(
				"atelier_mastodontes",
				"Atelier de mastodontes",
				2600000000,
				17000000,
				2,
				{ "forge_leviathans" }
			),
			ameliorateur("cristaux_energie", "Cristaux d'énergie", 2700000000, 1.5, { "singularite" }),
			utilitaire("mur_fond_etage_2", "Mur du fond (étage 2)", 2100000000, { "mur_droit_etage_2" }),
			generateur(
				"atelier_behemoths",
				"Atelier de béhémoths",
				3100000000,
				25000000,
				2,
				{ "atelier_mastodontes" }
			),
			ameliorateur("coeur_antimatiere", "Cœur d'antimatière", 3100000000, 1.25, { "cristaux_energie" }),
			decoration("tableau_plans", "Tableau des plans", 3700000000, { "mur_fond_etage_2" }),
			generateur("atelier_hydres", "Atelier d'hydres", 3700000000, 36000000, 2, { "atelier_behemoths" }),
			ameliorateur("distorsion_temporelle", "Distorsion temporelle", 5500000000, 1.5, { "coeur_antimatiere" }),
			utilitaire("mur_avant_etage_2", "Mur avant (étage 2)", 5600000000, { "mur_fond_etage_2" }),
			ameliorateur(
				"conscience_artificielle",
				"Conscience artificielle",
				8500000000,
				1.25,
				{ "distorsion_temporelle" }
			),
			generateur("forge_dragons", "Forge de dragons", 8500000000, 52000000, 2, { "atelier_hydres" }),
			decoration("globe_holographique", "Globe holographique", 10000000000, { "mur_avant_etage_2" }),
			ameliorateur("etoile_naine", "Étoile naine", 11000000000, 1.5, { "conscience_artificielle" }),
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

-- Combats tour par tour (spec 2026-12-18-v3-combat-tour-par-tour) ------------------------------------------------------
-- Moteur : partage/MoteurCombat (pur) ; progression (XP, pièces, améliorations, étapes, récompenses) :
-- partage/ProgressionCombat ; service : serveur/Combats ; remotes : partage/Remotes (LancerEtape, ChoisirCapacite,
-- VitesseCombat, QuitterCombat, AmeliorerCapacite, EvenementCombat).
--
-- Chaque robot (un par usine, débloqué par l'achat de son usine) a un rôle et trois capacités :
--   base : jouable à chaque tour ; speciale : jouable quand sa recharge est à 0, puis rechargée `recharge` de ses
--   tours ; passive : jamais choisie, agit seule. Les statistiques viennent du rôle seul (ROLES) : à niveau égal, deux
--   robots du même rôle ont exactement la même vie, la même attaque et la même vitesse ; ils diffèrent par leurs
--   capacités. Équilibrage vérifié par tests/partage/EquilibrageCombat.spec.luau (chiffres : outils/equilibrage-combat.luau).

-- tank : encaisse et protège ; attaquant : gros dégâts ; soigneur : soigne en frappant ; soutien : renforce, affaiblit.
export type Role = "tank" | "attaquant" | "soigneur" | "soutien"

-- Animation ou pose jouée par World/le client pour une capacité (environ 1 s) : coup (corps à corps), tir (à distance),
-- soin, bouclier (protection, provocation), special (spéciale offensive ou de renfort).
export type Animation = "coup" | "tir" | "soin" | "bouclier" | "special"

-- Ce que le joueur touche après avoir choisi la capacité :
--   ennemi : un ennemi vivant (un ennemi qui provoque, s'il y en a, et lui seulement) ; allie : un allié vivant (soi
--   compris) ; soi, ennemis, allies : rien à toucher (la capacité vise soi, tous les ennemis, tous les alliés).
export type CibleCapacite = "ennemi" | "allie" | "soi" | "ennemis" | "allies"

-- Sur qui un effet s'applique : cible (celle de la capacité : la cible touchée, ou chacun pour ennemis/allies), soi,
-- plusBlesse (l'allié vivant à la plus faible part de vie, soi compris), allies, ennemis, detruit (le premier allié
-- détruit, par emplacement ; aucun : l'effet ne fait rien).
export type Sur = "cible" | "soi" | "plusBlesse" | "allies" | "ennemis" | "detruit"

-- Statuts, chacun pour `tours` tours de celui qui le porte (décomptés à la fin de chacun de ses tours) :
--   brulure : perd `valeur` x l'attaque du lanceur au début de chacun de ses tours ; etourdi : passe son prochain tour ;
--   provocation : les ennemis ne peuvent viser que lui (capacités à cible « ennemi ») ; renforce / affaibli : +/- valeur
--   aux dégâts qu'il inflige ; vulnerable / protege : +/- valeur aux dégâts qu'il reçoit ; regeneration : regagne
--   `valeur` x l'attaque du lanceur au début de chacun de ses tours. Négatifs (retirés par « purifier ») : brulure,
--   etourdi, affaibli, vulnerable. Le même statut reposé remplace l'ancien (valeur et tours les plus grands gardés).
export type StatutId =
	"brulure"
	| "etourdi"
	| "provocation"
	| "renforce"
	| "affaibli"
	| "vulnerable"
	| "protege"
	| "regeneration"

-- Bonus de dégâts : +valeur contre une cible sous `sousVie` de sa vie max, ou qui porte `statut`.
export type Bonus = { valeur: number, sousVie: number?, statut: StatutId? }

-- Un effet d'une capacité, appliqué dans l'ordre :
--   degats : puissance x attaque (+ bonus) ; soin, bouclier : puissance x attaque (un bouclier absorbe les dégâts avant
--   la vie, plafonné à la vie max) ; statut : `statut` de `valeur` pendant `tours` ; detonation : inflige d'un coup
--   puissance x tout ce qui reste à la brûlure de la cible, puis l'éteint ; purifier : retire les statuts négatifs ;
--   relever : relève l'allié détruit avec puissance x sa vie max.
export type EffetCapacite = {
	genre: "degats" | "soin" | "bouclier" | "statut" | "detonation" | "purifier" | "relever",
	puissance: number?,
	sur: Sur?, -- nil : « cible »
	statut: StatutId?,
	valeur: number?,
	tours: number?,
	bonus: Bonus?,
}

export type Capacite = {
	nom: string, -- affiché au joueur
	description: string, -- une ligne, affichée au joueur
	cible: CibleCapacite,
	animation: Animation,
	effets: { EffetCapacite },
	recharge: number?, -- spéciale : tours avant de la rejouer (nil pour la base)
}

-- Passives (valeur : part, 0,2 = 20 %) :
--   reduction : -valeur aux dégâts reçus ; epines : renvoie valeur x les dégâts reçus d'une capacité à son auteur ;
--   vampirisme : regagne valeur x les dégâts qu'il inflige ; regeneration : regagne valeur x sa vie max au début de son
--   tour ; regeneration_equipe : chaque allié vivant regagne valeur x sa vie max au début de son tour ; soin_continu :
--   au début de son tour, soigne le plus blessé de valeur x son attaque ; rage : +valeur aux dégâts sous la moitié de
--   sa vie ; aura_attaque : alliés (soi compris) +valeur aux dégâts ; aura_defense : alliés -valeur aux dégâts reçus ;
--   intimidation : ennemis -valeur aux dégâts ; vitesse_equipe : alliés +valeur en vitesse ; bouclier_initial :
--   commence avec un bouclier de valeur x sa vie max ; bonus_soins, bonus_boucliers : ses soins, ses boucliers
--   +valeur ; contre : ses dégâts (equipe : ceux de tous ses alliés) +valeur contre une cible sous `sousVie` ou qui
--   porte `statut` ; statut_sur_coup : sa capacité de base pose aussi `statut` (valeur, tours) à sa cible ;
--   dernier_rempart : une fois par combat, un coup fatal le laisse à valeur x sa vie max.
export type GenrePassive =
	"reduction"
	| "epines"
	| "vampirisme"
	| "regeneration"
	| "regeneration_equipe"
	| "soin_continu"
	| "rage"
	| "aura_attaque"
	| "aura_defense"
	| "intimidation"
	| "vitesse_equipe"
	| "bouclier_initial"
	| "bonus_soins"
	| "bonus_boucliers"
	| "contre"
	| "statut_sur_coup"
	| "dernier_rempart"

export type Passive = {
	nom: string,
	description: string,
	genre: GenrePassive,
	valeur: number,
	animation: Animation, -- jouée quand elle se déclenche visiblement (riposte, rempart, soin de début de tour)
	sousVie: number?, -- contre
	statut: StatutId?, -- contre, statut_sur_coup
	tours: number?, -- statut_sur_coup
	valeurStatut: number?, -- statut_sur_coup
	equipe: boolean?, -- contre
}

export type RobotCombat = { role: Role, base: Capacite, speciale: Capacite, passive: Passive }

-- Statistiques au niveau 1, par rôle ; chaque niveau au-dessus ajoute COMBAT.parNiveau (vie et attaque).
export type StatsRole = { vie: number, attaque: number, vitesse: number }

-- Un ennemi d'une étape : la version corrompue d'un robot, à ce niveau ; boss : COMBAT.boss en plus, modèle x2.
export type EnnemiEtape = { robot: string, niveau: number, boss: boolean }
export type Etape = { chapitre: number, ennemis: { EnnemiEtape } }

local function degats(puissance: number, sur: Sur?, bonus: Bonus?): EffetCapacite
	return { genre = "degats", puissance = puissance, sur = sur, bonus = bonus }
end
local function soin(puissance: number, sur: Sur?): EffetCapacite
	return { genre = "soin", puissance = puissance, sur = sur }
end
local function bouclier(puissance: number, sur: Sur?): EffetCapacite
	return { genre = "bouclier", puissance = puissance, sur = sur }
end
local function statut(id: StatutId, valeur: number, tours: number, sur: Sur?): EffetCapacite
	return { genre = "statut", statut = id, valeur = valeur, tours = tours, sur = sur }
end
local function base(
	nom: string,
	description: string,
	cible: CibleCapacite,
	animation: Animation,
	effets: { EffetCapacite }
): Capacite
	return { nom = nom, description = description, cible = cible, animation = animation, effets = effets }
end
local function speciale(
	nom: string,
	description: string,
	cible: CibleCapacite,
	animation: Animation,
	recharge: number,
	effets: { EffetCapacite }
): Capacite
	return {
		nom = nom,
		description = description,
		cible = cible,
		animation = animation,
		effets = effets,
		recharge = recharge,
	}
end
local function passive(
	nom: string,
	description: string,
	genre: GenrePassive,
	valeur: number,
	animation: Animation?
): Passive
	return { nom = nom, description = description, genre = genre, valeur = valeur, animation = animation or "special" }
end
local function contre(
	nom: string,
	description: string,
	valeur: number,
	sousVie: number?,
	id: StatutId?,
	equipe: boolean?
): Passive
	return {
		nom = nom,
		description = description,
		genre = "contre",
		valeur = valeur,
		animation = "special",
		sousVie = sousVie,
		statut = id,
		equipe = equipe,
	}
end
local function surCoup(nom: string, description: string, id: StatutId, valeur: number, tours: number): Passive
	return {
		nom = nom,
		description = description,
		genre = "statut_sur_coup",
		valeur = 0,
		animation = "special",
		statut = id,
		valeurStatut = valeur,
		tours = tours,
	}
end

-- Les robots de combat, par identifiant d'usine. Chaque étage apporte des rôles et des combos nouveaux :
--   rez-de-chaussée : les bases (dégâts, soins, boucliers, provocation, renfort, brûlure, étourdissement) ;
--   étage 1 : vulnérabilité, affaiblissement, régénération, purification, détonation des brûlures (combo avec les
--   robots qui brûlent), exécution des blessés ;
--   étage 2 : réanimation, dernier rempart, étourdissement combiné à la vulnérabilité, embrasement de zone.
local ROBOTS: { [string]: RobotCombat } = {
	-- Rez-de-chaussée ----------------------------------------------------------------------------------------------
	presse_boulons = {
		role = "attaquant",
		base = base("Coup de presse", "Frappe un ennemi.", "ennemi", "coup", { degats(1) }),
		speciale = speciale("Pilonnage", "Frappe très fort un ennemi.", "ennemi", "special", 3, { degats(1.7) }),
		passive = contre(
			"Acharnement",
			"Plus de dégâts contre un ennemi à moins de la moitié de sa vie.",
			0.15,
			0.5
		),
	},
	presse_engrenages = {
		role = "tank",
		base = base("Engrenage lourd", "Frappe un ennemi et se protège d'un bouclier.", "ennemi", "coup", {
			degats(0.8),
			bouclier(0.5, "soi"),
		}),
		speciale = speciale(
			"Rempart d'acier",
			"Provoque les ennemis et gagne un gros bouclier.",
			"soi",
			"bouclier",
			4,
			{
				statut("provocation", 1, 2, "soi"),
				bouclier(2.2, "soi"),
			}
		),
		passive = passive("Blindage", "Reçoit moins de dégâts.", "reduction", 0.15, "bouclier"),
	},
	atelier_cables = {
		role = "soigneur",
		base = base("Décharge", "Frappe un ennemi et soigne l'allié le plus blessé.", "ennemi", "tir", {
			degats(0.7),
			soin(0.6, "plusBlesse"),
		}),
		speciale = speciale("Rebranchement", "Soigne beaucoup un allié.", "allie", "soin", 3, { soin(2.6) }),
		passive = passive(
			"Courant continu",
			"Soigne l'allié le plus blessé au début de son tour.",
			"soin_continu",
			0.35,
			"soin"
		),
	},
	atelier_moteurs = {
		role = "attaquant",
		base = base("Piston", "Frappe un ennemi.", "ennemi", "coup", { degats(1) }),
		speciale = speciale("Surrégime", "Frappe tous les ennemis.", "ennemis", "special", 3, { degats(0.85) }),
		passive = passive("Turbo", "Toute l'équipe agit plus tôt.", "vitesse_equipe", 15),
	},
	atelier_batteries = {
		role = "soutien",
		base = base("Arc électrique", "Frappe un ennemi.", "ennemi", "tir", { degats(1) }),
		speciale = speciale(
			"Surcharge",
			"Un allié inflige beaucoup plus de dégâts pendant 2 tours.",
			"allie",
			"special",
			3,
			{
				statut("renforce", 1, 2),
			}
		),
		passive = passive(
			"Réserve d'énergie",
			"Toute l'équipe inflige un peu plus de dégâts.",
			"aura_attaque",
			0.15
		),
	},
	atelier_capteurs = {
		role = "soutien",
		base = base("Impulsion", "Frappe un ennemi.", "ennemi", "tir", { degats(0.9) }),
		speciale = speciale(
			"Brouillage",
			"Étourdit un ennemi : il passe son prochain tour.",
			"ennemi",
			"special",
			3,
			{
				degats(1),
				statut("etourdi", 1, 1),
			}
		),
		passive = contre(
			"Œil de lynx",
			"Toute l'équipe frappe plus fort les ennemis étourdis.",
			0.5,
			nil,
			"etourdi",
			true
		),
	},
	atelier_bras = {
		role = "tank",
		base = base("Poing hydraulique", "Frappe un ennemi.", "ennemi", "coup", { degats(1) }),
		speciale = speciale(
			"Défi",
			"Provoque les ennemis et réduit les dégâts qu'il reçoit.",
			"soi",
			"bouclier",
			4,
			{
				statut("provocation", 1, 2, "soi"),
				statut("protege", 0.5, 2, "soi"),
			}
		),
		passive = passive("Riposte", "Renvoie une partie des dégâts reçus.", "epines", 0.2, "coup"),
	},
	atelier_chassis = {
		role = "tank",
		base = base("Coup de châssis", "Frappe un ennemi et se protège d'un bouclier.", "ennemi", "coup", {
			degats(0.8),
			bouclier(0.6, "soi"),
		}),
		speciale = speciale("Carapace collective", "Un bouclier pour chaque allié.", "allies", "bouclier", 3, {
			bouclier(3),
		}),
		passive = passive(
			"Structure renforcée",
			"Commence le combat avec un bouclier.",
			"bouclier_initial",
			0.35,
			"bouclier"
		),
	},
	atelier_cerveaux = {
		role = "soigneur",
		base = base("Onde mentale", "Frappe un ennemi et soigne l'allié le plus blessé.", "ennemi", "tir", {
			degats(0.7),
			soin(0.9, "plusBlesse"),
		}),
		speciale = speciale("Réparation générale", "Soigne tous les alliés.", "allies", "soin", 4, { soin(2) }),
		passive = passive("Diagnostic", "Ses soins sont plus forts.", "bonus_soins", 0.2, "soin"),
	},
	chaine_robots = {
		role = "attaquant",
		base = base("Rivetage", "Frappe un ennemi.", "ennemi", "coup", { degats(1) }),
		speciale = speciale("Chalumeau", "Brûle tous les ennemis pendant 3 tours.", "ennemis", "special", 4, {
			degats(0.4),
			statut("brulure", 0.35, 3),
		}),
		passive = contre("Métal en fusion", "Plus de dégâts contre les ennemis brûlés.", 0.15, nil, "brulure"),
	},

	-- Étage 1 ------------------------------------------------------------------------------------------------------
	atelier_drones = {
		role = "attaquant",
		base = base("Essaim", "Frappe tous les ennemis, un peu.", "ennemis", "tir", { degats(0.45) }),
		speciale = speciale("Bombardement", "Frappe fort tous les ennemis.", "ennemis", "special", 4, { degats(1.2) }),
		passive = surCoup("Marquage", "Son essaim rend les ennemis vulnérables.", "vulnerable", 0.15, 1),
	},
	atelier_androides = {
		role = "soigneur",
		base = base(
			"Nanosoin",
			"Frappe un ennemi ; l'allié le plus blessé se régénère 2 tours.",
			"ennemi",
			"tir",
			{
				degats(0.7),
				statut("regeneration", 0.8, 2, "plusBlesse"),
			}
		),
		speciale = speciale("Purification", "Soigne tous les alliés et retire leurs malus.", "allies", "soin", 4, {
			soin(1.4),
			{ genre = "purifier" },
		}),
		passive = passive(
			"Protocole de maintenance",
			"Toute l'équipe regagne un peu de vie à chacun de ses tours.",
			"regeneration_equipe",
			0.03,
			"soin"
		),
	},
	atelier_mechas = {
		role = "tank",
		base = base("Écrasement", "Frappe un ennemi et l'affaiblit pour 1 tour.", "ennemi", "coup", {
			degats(0.9),
			statut("affaibli", 0.2, 1),
		}),
		speciale = speciale("Forteresse", "Provoque les ennemis et gagne un gros bouclier.", "soi", "bouclier", 4, {
			statut("provocation", 1, 2, "soi"),
			bouclier(1.8, "soi"),
		}),
		passive = passive("Intimidation", "Les ennemis infligent moins de dégâts.", "intimidation", 0.07),
	},
	atelier_titans = {
		role = "attaquant",
		base = base("Marteau titan", "Frappe un ennemi.", "ennemi", "coup", { degats(1) }),
		speciale = speciale(
			"Détonation",
			"Frappe un ennemi et fait exploser d'un coup toute sa brûlure.",
			"ennemi",
			"special",
			3,
			{
				degats(1.6),
				{ genre = "detonation", puissance = 1.5 },
			}
		),
		passive = passive("Colère du titan", "Plus de dégâts sous la moitié de sa vie.", "rage", 0.35),
	},
	forge_colosses = {
		role = "tank",
		base = base("Fournaise", "Frappe un ennemi et le brûle 2 tours.", "ennemi", "coup", {
			degats(0.75),
			statut("brulure", 0.3, 2),
		}),
		speciale = speciale(
			"Mur de flammes",
			"Provoque les ennemis et réduit les dégâts qu'il reçoit.",
			"soi",
			"bouclier",
			4,
			{
				statut("provocation", 1, 2, "soi"),
				statut("protege", 0.4, 2, "soi"),
			}
		),
		passive = passive("Corps brûlant", "Renvoie une partie des dégâts reçus.", "epines", 0.2, "coup"),
	},
	atelier_automates = {
		role = "soutien",
		base = base("Clé de réglage", "Frappe un ennemi et le rend vulnérable 2 tours.", "ennemi", "coup", {
			degats(0.8),
			statut("vulnerable", 0.3, 2),
		}),
		speciale = speciale(
			"Calibrage",
			"Tous les alliés infligent plus de dégâts pendant 2 tours.",
			"allies",
			"special",
			4,
			{
				statut("renforce", 0.4, 2),
			}
		),
		passive = passive("Synchronisation", "Toute l'équipe agit plus tôt.", "vitesse_equipe", 15),
	},
	atelier_exosquelettes = {
		role = "soutien",
		base = base("Servo-frappe", "Frappe un ennemi.", "ennemi", "coup", { degats(1) }),
		speciale = speciale(
			"Armure assistée",
			"Un allié gagne un bouclier et frappe plus fort 2 tours.",
			"allie",
			"bouclier",
			3,
			{
				bouclier(1.8),
				statut("renforce", 0.35, 2),
			}
		),
		passive = passive("Renfort", "Ses boucliers sont plus solides.", "bonus_boucliers", 0.25, "bouclier"),
	},
	atelier_golems = {
		role = "tank",
		base = base("Poing de pierre", "Frappe un ennemi et se protège d'un bouclier.", "ennemi", "coup", {
			degats(0.9),
			bouclier(0.9, "soi"),
		}),
		speciale = speciale("Séisme", "Frappe tous les ennemis et les affaiblit 2 tours.", "ennemis", "special", 4, {
			degats(0.9),
			statut("affaibli", 0.3, 2),
		}),
		passive = passive(
			"Régénération minérale",
			"Regagne de la vie au début de son tour.",
			"regeneration",
			0.1,
			"soin"
		),
	},
	forge_goliaths = {
		role = "attaquant",
		base = base("Lame de forge", "Frappe un ennemi.", "ennemi", "coup", { degats(0.95) }),
		speciale = speciale(
			"Exécution",
			"Frappe très fort, encore plus un ennemi à moins de la moitié de sa vie.",
			"ennemi",
			"special",
			3,
			{
				degats(1.5, nil, { valeur = 0.4, sousVie = 0.5 }),
			}
		),
		passive = passive(
			"Soif de métal",
			"Regagne une partie des dégâts qu'il inflige.",
			"vampirisme",
			0.1,
			"soin"
		),
	},

	-- Étage 2 ------------------------------------------------------------------------------------------------------
	atelier_cyborgs = {
		role = "soigneur",
		base = base("Injection", "Frappe un ennemi et soigne l'allié le plus blessé.", "ennemi", "tir", {
			degats(0.7),
			soin(0.7, "plusBlesse"),
		}),
		speciale = speciale(
			"Réanimation",
			"Relève un allié détruit, et soigne l'allié le plus blessé.",
			"allies",
			"soin",
			4,
			{
				{ genre = "relever", puissance = 0.4, sur = "detruit" },
				soin(2, "plusBlesse"),
			}
		),
		passive = passive("Biomécanique", "Ses soins sont plus forts.", "bonus_soins", 0.2, "soin"),
	},
	atelier_sentinelles = {
		role = "soutien",
		base = base("Tir de garde", "Frappe un ennemi.", "ennemi", "tir", { degats(1) }),
		speciale = speciale(
			"Verrouillage",
			"Étourdit un ennemi et le rend vulnérable 2 tours.",
			"ennemi",
			"special",
			4,
			{
				statut("etourdi", 1, 1),
				statut("vulnerable", 0.3, 2),
			}
		),
		passive = passive("Vigilance", "Toute l'équipe reçoit moins de dégâts.", "aura_defense", 0.1, "bouclier"),
	},
	atelier_gardiens = {
		role = "tank",
		base = base("Bouclier frappeur", "Frappe un ennemi et protège l'allié le plus blessé.", "ennemi", "coup", {
			degats(0.75),
			bouclier(0.5, "plusBlesse"),
		}),
		speciale = speciale(
			"Garde absolue",
			"Provoque les ennemis et réduit beaucoup les dégâts qu'il reçoit.",
			"soi",
			"bouclier",
			4,
			{
				statut("provocation", 1, 2, "soi"),
				statut("protege", 0.4, 2, "soi"),
			}
		),
		passive = passive(
			"Dernier rempart",
			"Une fois par combat, survit à un coup fatal.",
			"dernier_rempart",
			0.1,
			"bouclier"
		),
	},
	fonderie_geants = {
		role = "tank",
		base = base("Coulée", "Frappe un ennemi et le brûle 2 tours.", "ennemi", "coup", {
			degats(0.75),
			statut("brulure", 0.3, 2),
		}),
		speciale = speciale(
			"Bain de métal",
			"Un bouclier pour chaque allié.",
			"allies",
			"bouclier",
			3,
			{ bouclier(2.6) }
		),
		passive = passive("Peau de fonte", "Reçoit moins de dégâts.", "reduction", 0.2, "bouclier"),
	},
	forge_leviathans = {
		role = "attaquant",
		base = base("Morsure", "Frappe un ennemi.", "ennemi", "coup", { degats(1.05) }),
		speciale = speciale(
			"Raz-de-marée",
			"Frappe tous les ennemis et les affaiblit 2 tours.",
			"ennemis",
			"special",
			4,
			{
				degats(0.85),
				statut("affaibli", 0.2, 2),
			}
		),
		passive = passive("Fureur des profondeurs", "Plus de dégâts sous la moitié de sa vie.", "rage", 0.25),
	},
	atelier_mastodontes = {
		role = "soutien",
		base = base("Charge", "Frappe un ennemi.", "ennemi", "coup", { degats(1.1) }),
		speciale = speciale(
			"Barrissement",
			"Tous les ennemis infligent beaucoup moins de dégâts 2 tours.",
			"ennemis",
			"special",
			4,
			{
				statut("affaibli", 0.5, 2),
			}
		),
		passive = passive("Troupeau", "Toute l'équipe inflige un peu plus de dégâts.", "aura_attaque", 0.1),
	},
	atelier_behemoths = {
		role = "attaquant",
		base = base("Corne", "Frappe un ennemi.", "ennemi", "coup", { degats(1.15) }),
		speciale = speciale(
			"Ravage",
			"Frappe tous les ennemis, plus fort les vulnérables.",
			"ennemis",
			"special",
			3,
			{
				degats(1, nil, { valeur = 0.5, statut = "vulnerable" }),
			}
		),
		passive = contre("Écrasant", "Plus de dégâts contre les ennemis étourdis.", 0.5, nil, "etourdi"),
	},
	atelier_hydres = {
		role = "soigneur",
		base = base(
			"Venin régénérant",
			"Brûle un ennemi 2 tours et soigne l'allié le plus blessé.",
			"ennemi",
			"tir",
			{
				degats(0.5),
				statut("brulure", 0.35, 2),
				soin(0.9, "plusBlesse"),
			}
		),
		speciale = speciale(
			"Têtes multiples",
			"Soigne tous les alliés et les régénère 2 tours.",
			"allies",
			"soin",
			4,
			{
				soin(1.2),
				statut("regeneration", 0.3, 2),
			}
		),
		passive = passive("Repousse", "Regagne de la vie au début de son tour.", "regeneration", 0.05, "soin"),
	},
	forge_dragons = {
		role = "attaquant",
		base = base("Souffle", "Brûle tous les ennemis 2 tours.", "ennemis", "tir", {
			degats(0.55),
			statut("brulure", 0.15, 2),
		}),
		speciale = speciale(
			"Embrasement",
			"Frappe tous les ennemis et fait exploser leurs brûlures.",
			"ennemis",
			"special",
			4,
			{
				degats(0.7),
				{ genre = "detonation", puissance = 2 },
			}
		),
		passive = contre("Cœur de forge", "Plus de dégâts contre les ennemis brûlés.", 0.3, nil, "brulure"),
	},
}

local function e(robot: string, niveau: number): EnnemiEtape
	return { robot = robot, niveau = niveau, boss = false }
end
local function b(robot: string, niveau: number): EnnemiEtape
	return { robot = robot, niveau = niveau, boss = true }
end

-- Les 30 étapes, 10 par chapitre (chapitre 1 : robots du rez-de-chaussée ; 2 : étage 1 ; 3 : étage 2), boss à la 10e
-- de chaque chapitre. Les ennemis montent en niveau (1 à 10), pas en statistiques : ce sont les mêmes règles que les
-- robots du joueur. Équilibrage « plus dur » : à partir du chapitre 2 les ennemis ont 1 niveau de plus (10 au plus), le
-- dernier boss est plus fort que ses deux alliés (niveau 9) ; il faut améliorer les capacités et changer d'équipe
-- (simulation : tests/partage/EquilibrageCombat.spec.luau, environ 50 combats avec la même équipe). Un chapitre s'ouvre quand le joueur a débloqué au moins un robot de son étage
-- (ProgressionCombat.refusLancement). Le boss se met en premier (emplacement central).
local ETAPES: { Etape } = {
	-- Chapitre 1 : le rez-de-chaussée
	{ chapitre = 1, ennemis = { e("presse_boulons", 1), e("presse_engrenages", 1) } }, -- deux ennemis pour commencer
	{ chapitre = 1, ennemis = { e("atelier_cables", 1), e("atelier_moteurs", 1) } },
	{ chapitre = 1, ennemis = { e("atelier_moteurs", 2), e("atelier_batteries", 1), e("presse_engrenages", 2) } },
	{ chapitre = 1, ennemis = { e("atelier_bras", 2), e("atelier_capteurs", 2), e("atelier_moteurs", 2) } },
	{ chapitre = 1, ennemis = { e("atelier_chassis", 2), e("atelier_cables", 2), e("presse_boulons", 3) } },
	{ chapitre = 1, ennemis = { e("atelier_bras", 3), e("atelier_batteries", 3), e("chaine_robots", 3) } },
	{ chapitre = 1, ennemis = { e("atelier_chassis", 3), e("atelier_cerveaux", 3), e("atelier_moteurs", 3) } },
	{ chapitre = 1, ennemis = { e("presse_engrenages", 3), e("atelier_capteurs", 4), e("chaine_robots", 4) } },
	{ chapitre = 1, ennemis = { e("atelier_bras", 4), e("atelier_cerveaux", 4), e("presse_boulons", 4) } },
	{ chapitre = 1, ennemis = { b("chaine_robots", 4), e("atelier_chassis", 4), e("atelier_cables", 4) } },
	-- Chapitre 2 : l'étage 1
	{ chapitre = 2, ennemis = { e("atelier_mechas", 5), e("atelier_drones", 5), e("atelier_titans", 5) } },
	{ chapitre = 2, ennemis = { e("forge_colosses", 5), e("atelier_androides", 5), e("atelier_drones", 6) } },
	{ chapitre = 2, ennemis = { e("atelier_golems", 6), e("atelier_automates", 6), e("forge_goliaths", 6) } },
	{ chapitre = 2, ennemis = { e("atelier_mechas", 6), e("atelier_exosquelettes", 6), e("atelier_titans", 6) } },
	{ chapitre = 2, ennemis = { e("forge_colosses", 6), e("atelier_androides", 7), e("forge_goliaths", 7) } },
	{ chapitre = 2, ennemis = { e("atelier_golems", 7), e("atelier_automates", 7), e("atelier_drones", 7) } },
	{ chapitre = 2, ennemis = { e("atelier_mechas", 7), e("atelier_androides", 7), e("atelier_titans", 7) } },
	{ chapitre = 2, ennemis = { e("forge_colosses", 7), e("atelier_exosquelettes", 8), e("forge_goliaths", 8) } },
	{ chapitre = 2, ennemis = { e("atelier_golems", 8), e("atelier_androides", 8), e("atelier_drones", 8) } },
	{ chapitre = 2, ennemis = { b("forge_goliaths", 8), e("atelier_mechas", 8), e("atelier_androides", 8) } },
	-- Chapitre 3 : l'étage 2
	{ chapitre = 3, ennemis = { e("atelier_gardiens", 8), e("forge_leviathans", 8), e("atelier_cyborgs", 8) } },
	{ chapitre = 3, ennemis = { e("fonderie_geants", 8), e("atelier_sentinelles", 8), e("atelier_behemoths", 9) } },
	{ chapitre = 3, ennemis = { e("atelier_gardiens", 9), e("atelier_mastodontes", 9), e("forge_dragons", 9) } },
	{ chapitre = 3, ennemis = { e("fonderie_geants", 9), e("atelier_hydres", 9), e("forge_leviathans", 9) } },
	{ chapitre = 3, ennemis = { e("atelier_gardiens", 9), e("atelier_sentinelles", 10), e("atelier_behemoths", 10) } },
	{ chapitre = 3, ennemis = { e("fonderie_geants", 10), e("atelier_cyborgs", 10), e("forge_dragons", 10) } },
	{ chapitre = 3, ennemis = { e("atelier_gardiens", 10), e("atelier_mastodontes", 10), e("forge_leviathans", 10) } },
	{ chapitre = 3, ennemis = { e("fonderie_geants", 10), e("atelier_hydres", 10), e("atelier_behemoths", 10) } },
	{ chapitre = 3, ennemis = { e("atelier_gardiens", 10), e("atelier_cyborgs", 10), e("forge_dragons", 10) } },
	{ chapitre = 3, ennemis = { b("forge_dragons", 10), e("fonderie_geants", 9), e("atelier_hydres", 8) } },
}

Reglages.COMBAT = {
	equipe = 3, -- robots par équipe, tous différents
	niveauMax = 10, -- niveau des robots, de 1 à 10
	mancheMax = 30, -- au-delà de cette manche (tour de tous les vivants), le combat est perdu
	delaiDemande = 0.5, -- s au moins entre deux demandes d'un même joueur (chaque remote compté à part) ; les autres ignorées
	-- Rythme (côté serveur : il attend ce temps avant le tour suivant ; le client y cale ses animations), divisé par 2 en
	-- vitesse x2.
	dureeAction = 1.2, -- s : une capacité jouée (animation d'environ 1 s)
	dureeTour = 0.6, -- s : un tour passé (étourdi) ou des effets de début de tour (brûlure, régénération)
	dureeDebut = 2, -- s : présentation des combattants avant le premier tour
	-- Statistiques au niveau 1, par rôle ; vie et attaque x(1 + parNiveau x (niveau - 1)). Vitesse : ordre des tours dans
	-- une manche (la plus grande d'abord ; à égalité, le joueur, puis l'emplacement).
	roles = {
		tank = { vie = 150, attaque = 14, vitesse = 80 },
		attaquant = { vie = 100, attaque = 19, vitesse = 110 },
		soigneur = { vie = 110, attaque = 15, vitesse = 95 },
		soutien = { vie = 120, attaque = 17, vitesse = 100 },
	} :: { [Role]: StatsRole },
	parNiveau = 0.15,
	facteurDegats = 1.3, -- multiplie tous les dégâts des capacités (pas les soins ni les boucliers) : raccourcit les combats
	-- Surchauffe : à partir de la manche `debut`, tous les dégâts gagnent +parManche par manche (empêche les combats
	-- sans fin entre équipes qui se soignent et se protègent).
	surchauffe = { debut = 10, parManche = 0.15 },
	boss = { vie = 2.5, attaque = 1.3 }, -- multiplicateurs d'un boss
	-- Améliorations des capacités, payées en pièces de combat : rang 0 à rangMax par capacité ; chaque rang ajoute
	-- `bonus` à la puissance de ses effets (dégâts, soins, boucliers, valeurs des statuts ; valeur de la passive).
	amelioration = {
		rangMax = 5,
		bonus = 0.1,
		coutBase = 20, -- pièces pour passer du rang 0 au rang 1
		croissance = 1.6, -- coût du rang suivant multiplié par ceci (arrondi vers le bas)
	},
	-- XP pour passer du niveau n au suivant : floor(xpBase x xpCroissance ^ (n - 1)).
	xpBase = 90,
	xpCroissance = 1.5,
	-- Gains d'une victoire à l'étape e (chaque robot engagé reçoit toute l'XP ; le boss : x recompenses.boss) :
	recompenses = {
		xp = { base = 30, parEtape = 8 }, -- XP = base + parEtape x e, première victoire comme rejouée
		pieces = { base = 14, parEtape = 4 }, -- pièces de combat, première victoire ; rejouée : x partRejouer
		partRejouer = 0.35, -- arrondie vers le bas, 1 au moins
		boss = 2, -- l'étape d'un boss : XP et pièces x2
		secondes = 5, -- argent d'usine de la première victoire : revenu par seconde x ceci ; rejouer n'en donne pas
	},
	robots = ROBOTS,
	etapes = ETAPES,
}

-- Tower defense (spec 2026-12-22-tower-defense) ------------------------------------------------------------------------
-- VALEURS RÉGLÉES PAR SIMULATION, à faire valider en jeu par l'utilisateur : tout chiffre de cette section qui n'est pas
-- marqué « spec ». Après un changement : EquilibrageTowerDefense.spec, puis « lourd node outils/equilibrage/tower-defense.mjs ».
-- Plan des terrains : Disposition.TOWER_DEFENSE ; règles : partage/ReglesTowerDefense ; remotes : partage/Remotes.
--
-- Un robot posé garde sa progression des combats : ses dégâts et ses soins sont une part (puissance) de l'attaque de
-- ProgressionCombat.statistiques(robot, niveau), sa vie est la vie de ces statistiques. Son nom, ses animations et sa
-- spéciale viennent de COMBAT.robots. Toutes les durées sont en secondes de temps de partie (deux fois plus courtes en x2).

-- Un rôle posé sur le terrain. cout : énergie de la pose ; portee : studs, à plat, du centre de sa case ; periode : s
-- entre deux actions ; puissance : part de son attaque (dégâts, ou soin d'un tank pour le soigneur).
export type RoleTD = {
	cout: number,
	portee: number,
	periode: number,
	puissance: number,
	-- tank : arrête un ennemi `duree` s, au plus `nombre` à la fois (+ PalierTD.bloques) ; ralentit les autres à portée
	-- (part de vitesse retirée)
	blocage: { duree: number, nombre: number, ralenti: number }?,
	soinBase: number?, -- soigneur : vie rendue à la base par action (en plus du tank le plus blessé à portée)
	tir: number?, -- soigneur : ses dégâts, en part de son soin
	renfort: number?, -- soutien : part de dégâts en plus pour les robots à portée
	affaiblissement: number?, -- soutien : part de dégâts en plus reçue par les ennemis à portée
}
-- Un palier de renfort (1 à 3) : cout (part du coût de pose), puis multiplicateurs totaux depuis la pose (non cumulés
-- d'un palier à l'autre) ; speciale : la capacité spéciale se déclenche seule.
-- effet : ralentissement, renfort et affaiblissement ; bloques : ennemis bloqués en plus par un tank.
export type PalierTD = {
	cout: number,
	puissance: number,
	portee: number,
	effet: number,
	bloques: number,
	speciale: boolean,
}
-- Un rôle d'ennemi (robots corrompus) : vie à la vague 1, vitesse (studs/s), degats (vie retirée à la base s'il y
-- arrive), energie (donnée quand il est détruit), attaque (vie retirée par s au tank qui le bloque).
export type EnnemiTD = { vie: number, vitesse: number, degats: number, energie: number, attaque: number }
-- `nombre` ennemis du même robot, un toutes les `ecart` s, le premier `delai` s après le début de la vague. Les groupes
-- d'une vague sortent en parallèle.
export type GroupeTD = { robot: string, nombre: number, ecart: number, delai: number, boss: boolean }
export type VagueTD = { groupes: { GroupeTD } }
export type CarteTD = {
	id: string, -- stable : il est dans les sauvegardes (records) et nomme le plan et le modèle du terrain
	nom: string, -- affiché au joueur
	facteurVie: number, -- vie des ennemis de cette carte à sa 1re vague
	vieParVague: number, -- puis x ceci à chaque vague, celles de l'infini comprises
	facteurAttaque: number, -- attaque de ses ennemis (sur les tanks qui les bloquent)
	vagues: { VagueTD },
}

-- Les 15 vagues d'une carte à partir de ses robots corrompus par rôle : attaquants dès la 1re, tanks dès la
-- 3e, soigneurs dès la 5e, soutiens dès la 7e, boss à la 15e (spec).
local function vagues(attaquants: { string }, tanks: { string }, soigneur: string, soutien: string, boss: string)
	local liste: { VagueTD } = {}
	for numero = 1, 15 do
		local groupes: { GroupeTD } = {}
		local function groupe(robot: string, nombre: number, ecart: number, delai: number)
			if nombre >= 1 then
				table.insert(groupes, { robot = robot, nombre = nombre, ecart = ecart, delai = delai, boss = false })
			end
		end
		groupe(attaquants[(numero - 1) % #attaquants + 1], 5 + numero, 1.2, 0)
		groupe(tanks[(numero - 1) % #tanks + 1], numero // 3, 2.5, 4)
		groupe(soigneur, numero // 5, 4, 6)
		groupe(soutien, numero // 7, 4, 8)
		if numero == 15 then
			table.insert(groupes, { robot = boss, nombre = 1, ecart = 1, delai = 10, boss = true })
		end
		table.insert(liste, { groupes = groupes })
	end
	return liste
end

local CARTES_TD: { CarteTD } = {
	{
		id = "decharge",
		nom = "La décharge",
		facteurVie = 1.25,
		vieParVague = 1.13,
		facteurAttaque = 1,
		vagues = vagues(
			{ "presse_boulons", "atelier_moteurs" },
			{ "presse_engrenages", "atelier_bras" },
			"atelier_cables",
			"atelier_batteries",
			"chaine_robots"
		),
	},
	{
		id = "ville",
		nom = "La ville en ruine",
		facteurVie = 1.8,
		vieParVague = 1.15,
		facteurAttaque = 1.2,
		vagues = vagues(
			{ "atelier_drones", "atelier_titans" },
			{ "atelier_mechas", "atelier_golems" },
			"atelier_androides",
			"atelier_automates",
			"forge_goliaths"
		),
	},
	{
		id = "noyau",
		nom = "Le noyau corrompu",
		facteurVie = 2.25,
		vieParVague = 1.18,
		facteurAttaque = 1.8,
		vagues = vagues(
			{ "forge_leviathans", "atelier_behemoths" },
			{ "atelier_gardiens", "fonderie_geants" },
			"atelier_cyborgs",
			"atelier_sentinelles",
			"forge_dragons"
		),
	},
}

Reglages.TOWER_DEFENSE = {
	equipeMax = 5, -- types de robots emportés, tous différents, 1 au moins (spec)
	joueurs = { min = 2, max = 4 }, -- d'une partie coop (spec)
	salle = { delai = 30 }, -- s d'attente avant le départ sans attendre les « prêt », à 2 joueurs au moins (spec)
	delaiDemande = 0.5, -- s au moins entre deux demandes de menu d'un joueur (chaque remote compté à part)
	delaiAction = 0.1, -- s au moins entre deux poses, deux renforts ou deux ventes d'un joueur ; de même
	pas = 0.1, -- s entre deux pas de la simulation, donc au plus 10 envois d'EvenementTD par s et par joueur
	rythmeRapide = 2, -- vitesse x2, en solo seulement (spec)

	vieBase = 100, -- vie de la base, commune à l'équipe
	energieDepart = 200, -- par joueur
	revente = 0.7, -- part de l'énergie dépensée (pose et renforts), arrondie vers le bas (spec)
	delaiPremiereVague = 15, -- s pour poser ses premiers robots
	entreVagues = 14, -- s entre la sortie du dernier ennemi d'une vague et la vague suivante (« vague suivante » les saute)

	roles = {
		attaquant = { cout = 65, portee = 18, periode = 1, puissance = 1.15 },
		tank = {
			cout = 70,
			portee = 11,
			periode = 1.1,
			puissance = 2.3,
			blocage = { duree = 3, nombre = 2, ralenti = 0.4 },
		},
		soigneur = { cout = 70, portee = 16, periode = 1.5, puissance = 1, soinBase = 0.2, tir = 1.7 },
		soutien = { cout = 75, portee = 14, periode = 1.2, puissance = 0.5, renfort = 0.18, affaiblissement = 0.18 },
	} :: { [Role]: RoleTD },
	paliers = {
		{ cout = 0.8, puissance = 1.5, portee = 1.1, effet = 1.2, bloques = 1, speciale = false },
		{ cout = 1.4, puissance = 2.2, portee = 1.2, effet = 1.4, bloques = 2, speciale = false },
		{ cout = 2.2, puissance = 3, portee = 1.3, effet = 1.6, bloques = 3, speciale = true },
	} :: { PalierTD },
	secondesParTour = 4, -- la spéciale d'un palier 3 part toutes les `recharge` tours x ceci (COMBAT.robots[id].speciale)
	-- Dégâts et soins d'une spéciale : puissance de l'effet en combat x ceci x l'attaque x la puissance du palier 3.
	puissanceSpeciale = 1.5,
	partDetonation = 0.5, -- part de la puissance d'une détonation (il n'y a pas de brûlure à consommer sur le terrain)
	blocageSpeciale = 3, -- s : ennemis bloqués par une spéciale qui étourdit ou qui provoque
	soinBaseSpeciale = 2, -- vie rendue à la base par point de puissance d'une spéciale qui soigne ou protège
	-- Équilibrage d'une spéciale en particulier (dégâts, soins, durées et effets x ceci) ; 1 pour les absentes.
	speciales = {} :: { [string]: number },
	cadenceParRang = 0.03, -- chaque rang de la passive (améliorée en combat) : le robot agit plus vite de cette part
	immunite = 3, -- s pendant lesquelles un ennemi qui vient d'être bloqué ne peut plus l'être
	dureeEffet = 2.5, -- s : ralentissement, renfort et affaiblissement, reposés à chaque action
	dureePanne = 10, -- s : un tank à bout de vie est en panne, puis revient à la moitié de sa vie (décision du 22/12)

	ennemis = {
		attaquant = { vie = 60, vitesse = 8, degats = 5, energie = 6, attaque = 4 },
		tank = { vie = 180, vitesse = 5, degats = 10, energie = 14, attaque = 6 },
		soigneur = { vie = 90, vitesse = 7, degats = 5, energie = 10, attaque = 2 },
		soutien = { vie = 100, vitesse = 7, degats = 5, energie = 10, attaque = 3 },
	} :: { [Role]: EnnemiTD },
	boss = { vie = 15, vitesse = 0.7, degats = 10, energie = 10, attaque = 3 }, -- multiplicateurs de son rôle
	-- Mode infini : ses vagues 1 à 15 sont celles de la carte ; ensuite elles recommencent, plus nombreuses.
	infini = { nombreParCycle = 0.5 }, -- part d'ennemis en plus à chaque cycle de 15 vagues
	-- Coop, par nombre de joueurs au départ (1 à 4) : vie des ennemis, part de l'énergie d'un ennemi reçue par CHACUN.
	-- Jamais plus dur que seul à niveau égal (décision du 22/12).
	coop = { vie = { 1, 1.9, 2.65, 3.4 }, energie = { 1, 0.85, 0.75, 0.7 } },

	-- Gains, crédités une fois à la fin : par vague réussie v de la carte c, puis le bonus de victoire. L'XP va en entier
	-- à chaque robot de l'équipe, comme en combat.
	gains = {
		xp = { base = 4, parCarte = 6 }, -- par vague : base + parCarte x c
		pieces = { base = 1, parCarte = 1.5 },
		victoire = 10, -- finir la carte rapporte autant que ce nombre de vagues en plus
	},
	classement = { places = 10, delai = 60 }, -- joueurs affichés (spec) ; s entre deux lectures du classement
	cartes = CARTES_TD,
}

return Reglages
