--!strict
-- Toutes les valeurs d'équilibrage du jeu, en lecture seule : c'est ici qu'on ajuste les prix et les gains.
-- Ce module ne dépend de rien : il se charge aussi dans Lune (voir l'en-tête de Disposition.luau).

export type Effet =
	{ genre: "generateur", valeur: number, periode: number } -- une pièce de `valeur` toutes les `periode` secondes
	| { genre: "ameliorateur", multiplicateur: number } -- multiplie une fois chaque pièce qui passe dessous
	| { genre: "decor" } -- aucun effet sur le revenu, mais nécessaire à la renaissance

export type Achat = {
	id: string, -- stable : il est dans les sauvegardes, ne jamais le renommer ni le réutiliser
	nom: string, -- affiché au joueur
	prix: number, -- 0 = offert dès le départ, sans bouton
	prerequis: { string }, -- identifiants à posséder avant que le bouton apparaisse
	effet: Effet,
}

local Reglages = {}

Reglages.PARCELLES = 6 -- parcelles par serveur, donc joueurs au plus

Reglages.RENAISSANCE = {
	bonus = 0.5, -- multiplicateur de revenu = 1 + bonus x renaissances
	delaiDemande = 2, -- s au moins entre deux demandes d'un même joueur ; les autres sont ignorées
}

Reglages.HORS_LIGNE = {
	part = 0.25, -- part du revenu théorique versée pendant l'absence
	plafond = 4 * 3600, -- s d'absence comptées au plus
}

Reglages.TAPIS = {
	vitesse = 10, -- studs/s : fixe à la fois la date de vente (serveur) et l'animation (client)
}

Reglages.ETAT = {
	delaiEnvoi = 0.1, -- s au moins entre deux EtatJoueur dus aux ventes (au plus 10 par s et par joueur, ventes groupées) ; un achat ou une renaissance part tout de suite
}

Reglages.DONNEES = {
	version = 1, -- version du profil sauvegardé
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

-- Le même catalogue, par identifiant.
local PAR_ID: { [string]: Achat } = {}
for _, achat in ACHATS do
	PAR_ID[achat.id] = achat
end
Reglages.PAR_ID = PAR_ID

return Reglages
