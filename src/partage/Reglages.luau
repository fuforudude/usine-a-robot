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
	version = 3, -- version du profil sauvegardé (2 : étages et combats, renaissance retirée ; 3 : collecteur)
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
		20,
		40,
		45
	),
	niveau(
		{ ennemi("atelier_drones", 1.25), ennemi("atelier_androides", 1.25), ennemi("atelier_drones", 1.25) },
		11,
		45,
		50
	),
	niveau({ boss("atelier_mechas", 1), ennemi("atelier_titans", 1), ennemi("atelier_titans", 1) }, 7, 100, 100),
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
		atelier_automates = { vie = 8527, attaque = 284, cadence = 1 },
		atelier_exosquelettes = { vie = 10658, attaque = 178, cadence = 2 },
		atelier_golems = { vie = 13323, attaque = 888, cadence = 0.5 },
		forge_goliaths = { vie = 16653, attaque = 555, cadence = 1 },
		atelier_cyborgs = { vie = 20817, attaque = 347, cadence = 2 },
		atelier_sentinelles = { vie = 26021, attaque = 1735, cadence = 0.5 },
		atelier_gardiens = { vie = 32526, attaque = 1084, cadence = 1 },
		fonderie_geants = { vie = 40658, attaque = 678, cadence = 2 },
		forge_leviathans = { vie = 50822, attaque = 3388, cadence = 0.5 },
		atelier_mastodontes = { vie = 63527, attaque = 2118, cadence = 1 },
		atelier_behemoths = { vie = 79409, attaque = 1323, cadence = 2 },
		atelier_hydres = { vie = 99262, attaque = 6617, cadence = 0.5 },
		forge_dragons = { vie = 124077, attaque = 4136, cadence = 1 },
	} :: { [string]: Statistiques },
	niveaux = NIVEAUX,
}

return Reglages
