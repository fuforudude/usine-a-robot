--!strict
-- Plan du monde : où se trouve chaque chose. World pose la carte d'après ce plan, Gameplay et UI le lisent.
--
-- DONNÉES PURES : ce module ne dépend de rien (ni game, ni Vector3, ni require). Il se charge donc aussi dans Lune :
--   local luau, fs = require("@lune/luau"), require("@lune/fs")
--   local Disposition = luau.load(fs.readFile("src/partage/Disposition.luau"))()
-- (de même pour Reglages.luau), et dans Studio par require(ReplicatedStorage.Partage.Disposition).
--
-- REPÈRES (studs)
-- - Monde : le dessus du sol est à y = 0, la place centrale est centrée sur l'origine.
-- - Parcelle : origine au centre, sur le dessus de sa dalle (y local = 0). L'entrée est du côté -Z, tournée vers la
--   place ; le fond est côté +Z ; -X est à gauche et +X à droite sur le plan, entrée en bas.
--   La dalle fait TAILLE_PARCELLE.x x 0,5 x TAILLE_PARCELLE.z et descend de y local = 0 à -0,5 (donc posée sur le sol).
-- - Du local au monde : CFrame.new(p.x, p.y, p.z) * CFrame.Angles(0, math.rad(lacet), 0), avec p et lacet pris dans
--   PARCELLES[n]. Sans CFrame : Disposition.versMonde(n, point).
-- - Position : centre de la base (y local = 0 : au sol), sauf APPARITION et les points du tapis (y réel).
-- - Taille : encombrement maximal le long des axes X, Y, Z DE LA PARCELLE, donc déjà tourné ; rien ne doit en dépasser.
--   Seule exception : le bec d'un générateur peut s'avancer au-dessus du tapis, jusqu'à son axe, à y local >= 4.
-- - Lacet : degrés autour de Y dans le repère de la parcelle ; l'avant d'un bâtiment est son -Z local. L'avant d'un
--   générateur regarde le tapis, celui d'un améliorateur et de la vente suit le sens du tapis.
-- - Un améliorateur est un portique qui enjambe le tapis : libre au moins de y = 1 à y = 7 sur la largeur du tapis
--   (pièces d'au plus 2 studs de haut, et un joueur passe dessous).
--
-- INSTANCES, ATTRIBUTS ET TAGS : posés par World, sauf mention contraire. Chaînes exactes dans NOMS, ATTRIBUTS, TAGS.
--   Workspace.Monde.Carte (monde/Carte.rbxm) : Model du sol (TERRAIN) et de la place (PLACE)
--     Apparition : SpawnLocation au centre, seule de la carte (Neutral, Duration 0)
--   Workspace.Monde.Parcelles (monde/Parcelles.rbxm) : Model
--     Parcelle1 … Parcelle6 : Model, tag « Parcelle », attributs :
--         Parcelle : number (1 à 6)
--         ProprietaireId : number, UserId du propriétaire ou 0 (libre). World pose 0, Gameplay l'écrit.
--         ProprietaireNom : string, DisplayName ou "". World pose "", Gameplay l'écrit.
--       Dalle : Part
--       Tapis : Model, trois tronçons droits qui se rejoignent aux TAPIS.points. Leurs bandes (dessus à TAPIS.dessus)
--         emportent le joueur à Reglages.TAPIS.vitesse par leur Velocity, sans script ; flèches en Beam qui défilent.
--       Vente : Model à VENTE, où finit le tapis ; toujours visible
--       Enseigne : Part à ENSEIGNE, toujours visible ; UI y affiche ProprietaireNom (SurfaceGui côté client, face avant)
--       Boutons : Folder
--         <id d'achat> : Part (une seule), tag « Bouton », attributs AchatId : string et Parcelle : number.
--             Anchored, CanCollide = false, CanTouch = true. Gameplay écoute son Touched ; UI y accroche le
--             BillboardGui du nom et du prix (lus dans Reglages.PAR_ID). World n'y écrit aucun texte.
--       Batiments : Folder
--         <id d'achat> : Model, tag « Batiment », attributs AchatId : string et Parcelle : number.
--             Toutes ses parts Anchored et CanTouch = false. Il contient tout ce qui doit disparaître avec lui.
--         Murs (spec 2026-12-16-collecteur-rythme, « Décors et murs ») : mur_gauche, mur_droit, mur_fond, mur_avant au
--             rez-de-chaussée, et mur_gauche_etage_n, mur_droit_etage_n, mur_fond_etage_n, mur_avant_etage_n sur le
--             plancher de l'étage n. Leur emprise est celle de BATIMENTS / ETAGES[n].batiments. Le mur avant a une `ouverture` que
--             comble le portail (deux pans de mur) et la porte PORTE, passage libre. Un mur tient dans hauteurUtile(étage).
--       Collecteur : Model près de la vente du rez-de-chaussée (spec 2026-12-16-collecteur-rythme), toujours visible :
--         Plaque : Part, tag « PlaqueCollecteur », Anchored, CanTouch = true. Gameplay écoute son Touched et sonde
--             sa surface (CFrame et Size) : le propriétaire vivant qui la touche ou y reste vide son collecteur dans son argent. Une plaque hors d'une parcelle est
--             ignorée ; un collecteur absent (carte pas encore à jour) n'est pas une erreur.
--         Ecran : Part qui reçoit l'affichage du montant (UI, côté client : EtatJoueur.collecteur).
--     Porte-armes (spec 2026-12-16-armes-course-portail) : Batiments/<id> de chaque achat d'effet « arme » (cuve,
--         antenne, cheminee, panneaux_solaires, entrepot), à l'emplacement de BATIMENTS[id], montré une fois l'arme
--         achetée. Il contient une Part « PorteArme » (NOMS.porteArme), tag « PorteArme », attribut AchatId (l'id de
--         l'arme), Anchored : le présentoir où le joueur prend l'arme. Gameplay y crée le ProximityPrompt (World n'en pose
--         pas). Sans PorteArme (vieille carte), Gameplay prend la première Part du bâtiment.
--     Portail de sécurité : Batiments/portail_securite, emprise CHAMP_FORCE (dans la porte PORTE, ouverture du
--         portail), montré une fois acheté. Il contient une Part « ChampForce » (NOMS.champForce), tag « ChampForce »,
--         qui bouche toute la porte (CHAMP_FORCE), Anchored, CanCollide (Gameplay le force), CanTouch = false,
--         CanQuery = false. Gameplay lui donne son groupe de collision : seul le propriétaire de la parcelle passe.
--         Hors du bouton, rien d'autre de cet achat dans la parcelle.
--     Distributeurs de potions (spec 2026-12-17-armes-etages) : Batiments/<id> de chaque potion (potion_vitesse à
--         l'étage 1, potion_force à l'étage 2), à l'emplacement de ETAGES[n].batiments[id], montré une fois la potion
--         achetée. Il contient une Part « Distributeur » (NOMS.distributeur), tag « Distributeur », attribut AchatId
--         (l'id de la potion), Anchored : là où le joueur prend une potion. Un Model « Distributeur » convient aussi
--         (Gameplay prend sa PrimaryPart, sinon sa première Part). Gameplay y crée le ProximityPrompt « Prendre » (World
--         n'en pose pas). Sans Distributeur (vieille carte), Gameplay prend la première Part du bâtiment. Les porte-armes
--         des étages (tronconneuse, lance_eclairs) suivent le contrat des porte-armes ci-dessus.
--   ServerStorage.Potions (World, hors de Workspace) : un Tool par potion, nommé par son id d'achat, avec sa Part
--     « Handle ». Gameplay le clone dans le Backpack (nom affiché : Reglages.PAR_ID[id].nom) ; s'il manque, Gameplay
--     fabrique un Tool de secours (une petite fiole).
--   ServerStorage.Armes (World, hors de Workspace) : un Tool par arme, nommé par son id d'achat, avec sa Part
--     « Handle » (RequiresHandle). Gameplay le clone dans le Backpack (nom affiché : Reglages.PAR_ID[id].nom) ; s'il
--     manque, Gameplay fabrique un Tool de secours (une simple poignée grise).
--   ReplicatedStorage.Projectiles (World, spec 2026-12-17-armes-etages) : visuels des tirs (Rivet, Plasma,
--     ExplosionPlasma, Laser, Arc), clonés par le client (src/client/Tirs.luau) ; contrat en tête de
--     outils/monde/Projectiles.luau. Chacun facultatif : sans lui, le client dessine un visuel simple.
--   Aucun script dans la carte. Le point d'apparition d'une parcelle n'a pas d'instance : Gameplay place le personnage
--   avec APPARITION. Les pièces n'existent pas côté serveur : chaque client les crée et les anime chez lui.
--   Player (posé par Gameplay) : attribut Parcelle : number (1 à 6), absent tant qu'aucune parcelle n'est attribuée.
--
-- ÉTAGES (spec 2026-12-15-etages) : pour chaque étage n de ETAGES, dans chaque parcelle :
--   Etages : Folder (sous la parcelle)
--     Etage<n> : Model, tag « Etage », attributs Etage : number (n) et Parcelle : number. Plancher (trémie comprise),
--       piliers, escalier, tapis de l'étage (mêmes règles que le tapis du bas, sur ETAGES[n].tapis), vente de l'étage.
--       Montré par Gameplay quand le propriétaire a acheté l'étage (même règle de masquage que les bâtiments).
--   Boutons/<id> et Batiments/<id> pour chaque id de ETAGES[n].boutons et ETAGES[n].batiments, mêmes tags et attributs
--   qu'en bas. ETAGES[n].boutons contient aussi le bouton d'achat de l'étage (id Reglages.ETAGES[n].id, « etage_1 »),
--   posé sur l'étage du dessous. Un étage dont une instance manque est ignoré par le serveur (avertissement) : ni
--   montré ni achetable.
--   Le plancher d'un étage couvre toute l'emprise (pas de vide entre étages), percé seulement par sa trémie et, aux
--   étages 1 et 2, par la cage de l'ascenseur (voir ASCENSEUR, plus bas : cabine, boutons, portes de palier). Ce trou
--   est bouché par une Part « TrappeAscenseur » (NOMS.trappeAscenseur) de l'étage, enfant direct de Etage<n>, à
--   l'emprise exacte de la cage sur l'épaisseur du plancher, CanCollide : Gameplay la masque (Parent = nil) quand
--   l'ascenseur est acheté, la remontre sinon.
--
-- STREAMING (StreamingEnabled, spec 2026-12-17-etage-2-ascenseur) : ModelStreamingMode posé par World.
--   Parcelle<n> : PersistentPerPlayer. Le serveur y ajoute son propriétaire (AddPersistentPlayer) : sa base et ses
--     étages ne quittent jamais son client ; chez les autres, la parcelle arrive et part d'un bloc (Atomic).
--   Carte : Persistent (le sol et la place, sous tout le monde). Arene<n> : Atomic. Decor : par défaut (Nonatomic).
--   Côté client, tout se retrouve par les tags (GetInstanceAddedSignal / RemovedSignal) : un retrait de tag peut venir
--   du streaming, pas seulement du masquage.
--
-- ARÈNES (spec 2026-12-15-combats) : Workspace.Monde.Arenes (Folder), Arene1 … Arene6 : Model, une par parcelle, posée
--   à ARENES[n] (hors de la carte), décor seulement (sol, murs, tribune). Le serveur n'y lit rien : il y place le
--   personnage (ARENE.tribune) et calcule le combat sur les emplacements ARENE.joueurs et ARENE.ennemis ; le client y
--   pose les robots (voir Remotes : EvenementCombat ; emplacements J1..J3 et E1..E3, échelle et caméra : ARENE). Robots ennemis : ReplicatedStorage.RobotsCorrompus.<type>, même repère que
--   ReplicatedStorage.Robots ; un boss est le même modèle mis à l'échelle 2 par le client.
--   Bâtiment arène sur la place centrale (World, sans script) : une part taguée « EntreeArene » avec un ProximityPrompt ;
--   son déclenchement, côté client, ouvre l'écran des combats (le serveur ne vérifie pas la distance : un combat lancé
--   d'ailleurs ne rapporte rien de plus).
--
-- TOWER DEFENSE (spec 2026-12-22-tower-defense) : plan et dimensions dans TOWER_DEFENSE, tout en bas.
--   ServerStorage.TerrainsTD (World, monde/TerrainsTD.rbxm, hors de Workspace donc hors du budget de la carte) : Folder d'un
--     Model par carte, nommé par son id (Reglages.TOWER_DEFENSE.cartes[n].id : decharge, ville, noyau). Origine du repère
--     local au centre du dessus du sol, axes du monde ; WorldPivot = CFrame identité (Gameplay le place par PivotTo).
--     Toutes ses parts Anchored, aucun script, ModelStreamingMode = PersistentPerPlayer, aucun tag ni attribut.
--       Sol : Part ou Model, dessus plat à y = 0 sur toute la zone de jeu TOWER_DEFENSE.zone, CanCollide. Le chemin s'y
--         voit (largeur largeurChemin, de chemin[1] à la base) ; rien d'autre de solide ni de plus haut que 0,2 dans la
--         zone, hors de la base : le joueur va à pied sur toute case et traverse le chemin.
--       Base : Model à plan.base, avec sa PrimaryPart (l'UI y accroche la barre de vie, les effets la visent).
--       Portail : Model d'où sortent les ennemis, hors de la zone, contre chemin[1].
--       Le reste (décor, enceinte d'au moins 10 studs qui empêche de sortir de la zone) : libre, dans emprise.
--   Workspace.Monde.TerrainsTD (Folder créé par Gameplay au démarrage) : TerrainTD1 … TerrainTD6, un Model par partie en
--     cours, cloné par Gameplay à TOWER_DEFENSE.emplacements[n], détruit quand son dernier joueur l'a quitté. Gameplay y
--     pose le tag « TerrainTD » et les attributs EmplacementTD : number (1 à 12) et CarteTD : string (l'id de la carte).
--   Robots posés et ennemis : aucune instance côté serveur ; le client les crée d'après EvenementTD (Remotes) avec les
--     modèles ReplicatedStorage.Robots et RobotsCorrompus à l'échelle TOWER_DEFENSE.echelle, sans collision.
--   Sur la place centrale (World, sans script, dans Carte) :
--     EntreeTD : Part taguée « EntreeTD » (la porte du bâtiment TOWER_DEFENSE.entree), avec un ProximityPrompt actif, comme
--       EntreeArene : son déclenchement, côté client, ouvre l'écran d'entrée.
--     PanneauClassement : Part taguée « PanneauClassement », face Front vers +X, dans TOWER_DEFENSE.panneau : l'UI y pose le
--       SurfaceGui des 10 meilleurs de chaque carte (ClassementTD). World n'y écrit aucun texte.
--
-- MASQUER ET MONTRER : World livre TOUS les boutons et bâtiments visibles et à leur place, dans les six parcelles.
--   Au démarrage, Gameplay garde une référence à chacun puis met son Parent à nil : c'est l'état masqué (ni vu, ni
--   touché, absent chez les clients). Montrer = remettre le Parent à Boutons ou Batiments de sa parcelle. Jamais de
--   transparence ni de destruction.
--   - Parcelle libre : aucun bouton, aucun bâtiment.
--   - Bâtiment montré : son achat est fait (dont l'achat offert, qui n'a pas de bouton).
--   - Bouton montré : Regles.boutonVisible (prérequis faits, achat pas encore fait), même si l'argent manque.
--   Côté client (UI), un bouton ou un bâtiment apparaît et disparaît donc par
--   CollectionService:GetInstanceAddedSignal(tag) / GetInstanceRemovedSignal(tag), plus GetTagged(tag) au démarrage.

export type Point = { x: number, y: number, z: number }
export type Parcelle = { position: Point, lacet: number }
export type Emplacement = { position: Point, taille: Point, lacet: number }
export type Batiment = {
	position: Point,
	taille: Point,
	lacet: number,
	-- Distance depuis le début du tapis : où la pièce d'un générateur y tombe, ou l'axe d'un améliorateur. Décor : nil.
	distanceTapis: number?,
	-- Générateur face à face : la pièce naît ce nombre de studs plus loin que distanceTapis (voir departTapis). Sinon nil.
	decalage: number?,
	-- Mur percé : la zone traversée de part en part où il n'y a pas de mur (le mur avant, que le portail comble). Sinon nil.
	ouverture: Emplacement?,
}

export type Tapis = {
	points: { Point }, -- axe du tapis, sur le dessus de la bande (y = dessus), du début à la vente
	largeur: number, -- bords compris ; le tapis dépasse d'une demi-largeur à chaque bout et aux angles
	dessus: number,
}
-- Une chaîne de production : celle du rez-de-chaussée ou celle d'un étage.
export type Chaine = {
	tapis: Tapis,
	vente: Emplacement,
	boutons: { [string]: Emplacement },
	batiments: { [string]: Batiment },
}
export type PlanEtage = Chaine & {
	hauteur: number, -- y local du dessus du plancher de l'étage
	plancher: Emplacement, -- dalle de l'étage, d'un stud d'épaisseur (position : centre de sa base)
	tremie: Emplacement, -- ouverture du plancher au-dessus de l'escalier : rien n'y est posé
	escalier: Emplacement, -- part du sol de l'étage du dessous et monte vers +X jusqu'à hauteur (palier : 5 studs au-delà de la trémie)
}

local Disposition = {}

Disposition.NOMS = {
	monde = "Monde",
	carte = "Carte",
	apparition = "Apparition",
	parcelles = "Parcelles",
	prefixeParcelle = "Parcelle", -- suivi du numéro
	dalle = "Dalle",
	tapis = "Tapis",
	vente = "Vente",
	enseigne = "Enseigne",
	boutons = "Boutons",
	batiments = "Batiments",
	etages = "Etages",
	prefixeEtage = "Etage", -- suivi du numéro de l'étage
	arenes = "Arenes",
	prefixeArene = "Arene", -- suivi du numéro de la parcelle
	robotsCorrompus = "RobotsCorrompus", -- ReplicatedStorage : version ennemie de chaque robot, mêmes noms
	collecteur = "Collecteur",
	plaque = "Plaque",
	ecran = "Ecran",
	porteArme = "PorteArme", -- Part d'un porte-arme, dans son bâtiment
	champForce = "ChampForce", -- Part du portail de sécurité, dans la porte
	armes = "Armes", -- ServerStorage : un Tool par arme, nommé par son id d'achat
	projectiles = "Projectiles", -- ReplicatedStorage : visuels des tirs (outils/monde/Projectiles.luau)
	cabine = "Cabine", -- Model de la cabine, dans Batiments/ascenseur
	plancherCabine = "Plancher", -- PrimaryPart de la cabine
	boutonNiveau = "BoutonNiveau", -- OBSOLÈTE (spec 2026-12-17-ressenti-ascenseur) : plus lu par le serveur, World retire ces Parts
	inviteCabine = "Utiliser", -- ProximityPrompt unique de la cabine (sur le Plancher, posé par Gameplay) : ouvre le popup des étages
	portePalier = "PortePalier", -- suivi du niveau (0 à 2) : Part de la porte de la cage à ce niveau
	trappeAscenseur = "TrappeAscenseur", -- Part d'un étage qui bouche le trou de la cage tant que l'ascenseur manque
	distributeur = "Distributeur", -- Part (ou Model) d'un distributeur de potions, dans son bâtiment
	potions = "Potions", -- ServerStorage : un Tool par potion, nommé par son id d'achat
	terrainsTD = "TerrainsTD", -- ServerStorage : un Model par carte du tower defense ; Workspace.Monde : les parties en cours
	prefixeTerrainTD = "TerrainTD", -- suivi du numéro d'emplacement (1 à 12)
	baseTD = "Base", -- Model de la base à défendre, dans un terrain
	portailTD = "Portail", -- Model d'où sortent les ennemis, dans un terrain
}

Disposition.ATTRIBUTS = {
	parcelle = "Parcelle",
	proprietaireId = "ProprietaireId",
	proprietaireNom = "ProprietaireNom",
	achatId = "AchatId",
	etage = "Etage",
	arme = "Arme", -- sur le Tool d'une arme (posé par Gameplay) : son id d'achat
	niveau = "Niveau", -- sur la Cabine (posé par Gameplay) : dernier arrêt atteint, 0 à 2
	enTrajet = "EnTrajet", -- sur la Cabine (posé par Gameplay), boolean : vrai du départ jusqu'au calage (portes fermées)
	potion = "Potion", -- sur le Tool d'une potion (posé par Gameplay) : son id d'achat
	multiplicateurVitesse = "MultiplicateurVitesse", -- sur le Player (Gameplay), number : potion de vitesse en cours
	multiplicateurDegats = "MultiplicateurDegats", -- sur le Player (Gameplay), number : potion de force en cours
	emplacementTD = "EmplacementTD", -- sur un terrain en jeu (Gameplay), number : 1 à 12
	carteTD = "CarteTD", -- sur un terrain en jeu (Gameplay), string : id de la carte
}

Disposition.TAGS = {
	parcelle = "Parcelle",
	bouton = "Bouton",
	batiment = "Batiment",
	etage = "Etage",
	entreeArene = "EntreeArene", -- part du bâtiment arène (place centrale) avec un ProximityPrompt : ouvre l'écran des combats
	plaqueCollecteur = "PlaqueCollecteur", -- plaque du collecteur d'une parcelle : la toucher le vide (serveur)
	porteArme = "PorteArme", -- présentoir d'un porte-arme : son ProximityPrompt met l'arme dans le Backpack (serveur)
	champForce = "ChampForce", -- champ de force du portail de sécurité, dans la porte
	distributeur = "Distributeur", -- distributeur de potions : son ProximityPrompt « Prendre » donne une potion (serveur)
	terrainTD = "TerrainTD", -- terrain d'une partie de tower defense en cours (posé par Gameplay)
	entreeTD = "EntreeTD", -- porte du tower defense (place centrale) avec un ProximityPrompt : ouvre l'écran d'entrée
	panneauClassement = "PanneauClassement", -- Part du panneau des 10 meilleurs (place centrale)
}

local function point(x: number, y: number, z: number): Point
	return { x = x, y = y, z = z }
end

-- Le monde -----------------------------------------------------------------------------------------------------------

Disposition.TERRAIN = point(340, 4, 310) -- sol, centré en x et z, dessus à y = 0
Disposition.PLACE = point(304, 0, 60) -- place centrale, centrée sur l'origine, entre les deux rangées
Disposition.TAILLE_PARCELLE = point(88, 0, 104)

-- Deux rangées de trois, entrées face à la place ; 20 studs entre deux voisines.
local PARCELLES: { Parcelle } = {
	{ position = point(-108, 0.5, 82), lacet = 0 },
	{ position = point(0, 0.5, 82), lacet = 0 },
	{ position = point(108, 0.5, 82), lacet = 0 },
	{ position = point(-108, 0.5, -82), lacet = 180 },
	{ position = point(0, 0.5, -82), lacet = 180 },
	{ position = point(108, 0.5, -82), lacet = 180 },
}
Disposition.PARCELLES = PARCELLES

--- Point du monde d'un point local de la parcelle (même rotation que CFrame.Angles(0, math.rad(lacet), 0)).
function Disposition.versMonde(parcelle: number, p: Point): Point
	local repere = PARCELLES[parcelle]
	local angle = math.rad(repere.lacet)
	local cos, sin = math.cos(angle), math.sin(angle)
	return point(
		repere.position.x + p.x * cos + p.z * sin,
		repere.position.y + p.y,
		repere.position.z - p.x * sin + p.z * cos
	)
end

-- Une parcelle : le tapis --------------------------------------------------------------------------------------------

-- Tapis en U : les générateurs bordent la première branche, les améliorateurs enjambent la base et la seconde branche.
-- Dessus visible de la bande : le joueur y est porté, les pièces y roulent (pointTapis), Parcelles.luau y pose la bande.
local DESSUS = 1.2
local POINTS: { Point } =
	{ point(-20, DESSUS, 40), point(-20, DESSUS, -24), point(20, DESSUS, -24), point(20, DESSUS, 40) }
local TAPIS: Tapis = { points = POINTS, largeur = 4, dessus = DESSUS }
Disposition.TAPIS = TAPIS

local ETAGES: { PlanEtage } = {} -- rempli plus bas (Les étages)

local function tapisDe(etage: number): Tapis
	if etage == 0 then
		return TAPIS
	end
	return assert(ETAGES[etage], `étage {etage} sans plan dans Disposition.ETAGES`).tapis
end

local function longueurTroncon(a: Point, b: Point): number
	return math.sqrt((b.x - a.x) ^ 2 + (b.z - a.z) ^ 2)
end

--- Longueur, à plat, d'une ligne brisée (axe d'un tapis ou d'un chemin).
function Disposition.longueurLigne(points: { Point }): number
	local longueur = 0
	for i = 1, #points - 1 do
		longueur += longueurTroncon(points[i], points[i + 1])
	end
	return longueur
end

--- Point d'une ligne brisée à cette distance de son début (bornée aux bouts), et le rang du tronçon où il est.
function Disposition.pointLigne(points: { Point }, distance: number): (Point, number)
	local reste = math.max(0, distance)
	for i = 1, #points - 1 do
		local a, b = points[i], points[i + 1]
		local longueur = longueurTroncon(a, b)
		if reste <= longueur then
			local part = reste / longueur
			return point(a.x + (b.x - a.x) * part, a.y, a.z + (b.z - a.z) * part), i
		end
		reste -= longueur
	end
	local fin = points[#points]
	return point(fin.x, fin.y, fin.z), #points - 1
end

--- Longueur du tapis de cet étage (0 ou absent : rez-de-chaussée).
function Disposition.longueurTapis(etage: number?): number
	return Disposition.longueurLigne(tapisDe(etage or 0).points)
end

--- Point local du dessus du tapis de cet étage (0 ou absent : rez-de-chaussée) à cette distance du début (bornée aux
--- bouts). Position d'une pièce à l'instant t :
--- pointTapis(batiment(generateur).distanceTapis + Reglages.TAPIS.vitesse * (t - depart), Reglages.ETAGE_DE[generateur]).
function Disposition.pointTapis(distance: number, etage: number?): Point
	local p = Disposition.pointLigne(tapisDe(etage or 0).points, distance)
	return p
end

-- Une parcelle : ce qui est toujours là ------------------------------------------------------------------------------

Disposition.VENTE = { position = point(20, 0, 45), taille = point(10, 8, 6), lacet = 180 } :: Emplacement

-- Le point de vente : le robot disparaît, et son argent est compté, quand son avant touche la bouche jaune de la vente
-- (pièce « Bouche » de Parcelles.luau : sa face côté tapis est à BOUCHE studs de VENTE.position.z). Une seule source :
-- Regles.dureeTrajet (le serveur crédite à cet instant) et l'animation des robots (le client les retire à cette distance).
-- Le dernier tronçon du tapis va en +Z et vise la bouche, au même x que VENTE. De même à chaque étage, avec sa vente.
-- Fonctions distanceVente et departTapis : après les étages, plus bas.
local BOUCHE = 0.2 -- studs
local DEMI_ROBOT = 1.2 -- studs : un robot tient dans 2,4 studs (contrat World)

-- Dans l'ouverture du mur avant, au-dessus du portail (dont le haut est à y = 14) et dans l'axe de l'entrée : elle ferme
-- l'ouverture jusque sous le plancher de l'étage (hauteurUtile(0), 19), face à la place.
Disposition.ENSEIGNE = { position = point(0, 14, -51), taille = point(20, 5, 2), lacet = 0 } :: Emplacement

-- Le propriétaire y apparaît, tourné vers son usine. y est la hauteur du HumanoidRootPart ; taille : zone laissée libre.
Disposition.APPARITION = { position = point(0, 3, -42), taille = point(6, 0, 6), lacet = 180 } :: Emplacement

-- Collecteur (spec 2026-12-16-collecteur-rythme) : Model « Collecteur » de la parcelle, à gauche de la vente, dans le U
-- du tapis, toujours visible. Il contient une Part « Plaque » au sol, devant (côté -Z), tag « PlaqueCollecteur »,
-- CanCollide et CanTouch : Gameplay écoute son Touched. Et une Part « Ecran », debout au-dessus du coffre : UI y affiche
-- le montant (SurfaceGui côté client, face avant : Front, tournée vers -Z, l'entrée de la parcelle).
Disposition.COLLECTEUR = { position = point(11.3, 0, 41.5), taille = point(6.6, 10, 9), lacet = 0 } :: Emplacement

-- Une parcelle : boutons et bâtiments, par identifiant d'achat -------------------------------------------------------
-- La porte d'entrée : le passage libre dans le portail et le mur avant (au sol, x = -6 à 6, y = 0 à 9), assez large pour
-- passer à pied (12 studs pour un personnage de 2). Dans l'axe de la place et de l'apparition ; le chemin d'entrée réel,
-- de l'apparition à la plaque du collecteur (sa mesure : 5,2 s à pied), prolongé en arrière coupe le mur à x = -1,2.
-- Rien n'y est posé : ni bouton, ni décor.
Disposition.PORTE = { position = point(0, 0, -51), taille = point(12, 9, 2), lacet = 0 } :: Emplacement

local BOUTONS: { [string]: Emplacement } = {}
local BATIMENTS: { [string]: Batiment } = {}

local function bouton(id: string, x: number, z: number)
	BOUTONS[id] = { position = point(x, 0, z), taille = point(4, 0.5, 4), lacet = 0 }
end

-- Générateurs : cinq de chaque côté de la première branche, face au tapis. Le premier est l'achat offert.
for rang, id in
	{
		"presse_boulons",
		"presse_engrenages",
		"atelier_cables",
		"atelier_moteurs",
		"atelier_batteries",
		"atelier_capteurs",
		"atelier_bras",
		"atelier_chassis",
		"atelier_cerveaux",
		"chaine_robots",
	}
do
	local cote = if rang <= 5 then 1 else -1 -- 1 : vers l'intérieur de la parcelle ; -1 : côté mur gauche
	local z = -14 + 12 * ((rang - 1) % 5)
	BATIMENTS[id] = {
		position = point(-20 + 8 * cote, 0, z),
		taille = point(8, 10, 8),
		lacet = 90 * cote,
		distanceTapis = POINTS[1].z - z,
		decalage = if cote == 1 then nil else 3, -- face à face : un robot de 2,4 studs et un peu d'air (PlacementRobots.ESPACE)
	}
	if rang > 1 then
		bouton(id, if cote == 1 then -5 else -36, z)
	end
end

-- Améliorateurs, dans l'ordre du tapis : trois sur la base du U, sept sur la seconde branche.
for rang, id in { "polissage", "peinture", "soudure" } do
	local x = -20 + 10 * rang
	BATIMENTS[id] = {
		position = point(x, 0, -24),
		taille = point(4, 9, 10),
		lacet = -90,
		distanceTapis = 64 + (x + 20),
	}
	bouton(id, x, -33)
end
for rang, id in { "vernis", "calibrage", "programmation", "chromage", "blindage", "emballage", "certification" } do
	local z = -22 + 8 * rang
	BATIMENTS[id] = {
		position = point(20, 0, z),
		taille = point(10, 9, 4),
		lacet = 180,
		distanceTapis = 104 + (z + 24),
	}
	bouton(id, 12, z)
end

local function decor(id: string, x: number, z: number, taille: Point, xBouton: number, zBouton: number)
	BATIMENTS[id] = { position = point(x, 0, z), taille = taille, lacet = 0 }
	bouton(id, xBouton, zBouton)
end

-- Le portail laisse passer les joueurs : libre de x = -6 à 6 et de y = 0 à 9. Son bouton et celui du mur avant sont à
-- 4 studs du couloir de la porte (x = -6 à 6) : un joueur qui entre par le bord de la porte ne les foule pas.
decor("portail", 0, -51, point(20, 14, 2), 12, -44)
-- Les murs du bas montent jusque sous le plancher de l'étage 1 (y = 19, hauteurUtile(0)) : l'immeuble est un bloc.
decor("mur_gauche", -43, 0, point(2, 19, 100), -36, -26)
decor("mur_droit", 43, 0, point(2, 19, 100), 28, -36)
decor("mur_fond", 0, 51, point(84, 19, 2), 3, 48) -- bouton entre la cage de l'ascenseur et le mur
-- Mur avant : ferme l'entrée comme le mur du fond ferme l'autre bout, le portail dans son ouverture (x = -10 à 10, la
-- largeur du portail, sur toute la hauteur) : il y a donc deux pans de mur, de x = -42 à -10 et de 10 à 42. Le portail
-- la comble jusqu'à y = 14, l'enseigne au-dessus. Le bouton est du côté gauche du passage, face à celui du portail ; le
-- chemin de l'apparition reste libre.
decor("mur_avant", 0, -51, point(84, 19, 2), -12, -44)
BATIMENTS.mur_avant.ouverture = {
	position = point(0, 0, -51),
	taille = point(20, 19, 2),
	lacet = 0,
}
-- Le portail a lui aussi une ouverture : la porte. Le portail de sécurité la comble (CHAMP_FORCE) ; son bouton est à
-- droite de celui du portail, hors du couloir de la porte.
BATIMENTS.portail.ouverture = Disposition.PORTE
Disposition.CHAMP_FORCE = Disposition.PORTE
decor("portail_securite", 0, -51, point(12, 9, 2), 20, -44)
decor("bureau", -32, -41, point(12, 14, 10), -22, -41)
decor("cuve", 36, -12, point(8, 12, 8), 28, -12)
decor("antenne", 36, -26, point(6, 19, 6), 28, -26)
decor("cheminee", 36, 20, point(8, 19, 8), 28, 20)
decor("panneaux_solaires", 36, 4, point(10, 8, 12), 28, 4)
decor("entrepot", 36, 38, point(10, 14, 16), 28, 38)
decor("statue_robot", 3, 32, point(8, 18, 8), 3, 22)
-- Décorations discrètes (spec 2026-12-17-progression-parallele) : petites, contre un mur ou dans un coin, hors des
-- chaînes, des escaliers et de la cage. Avec le bureau et la statue (la grande), les quatre décorations du rez.
decor("extincteur", 40, -33, point(2, 4, 2), 35.5, -33) -- contre le mur droit, devant la masse (antenne)
decor("plante_verte", -30, -31, point(3, 4, 3), -27, -26) -- entre le bureau et les machines côté mur gauche

Disposition.BOUTONS = BOUTONS

-- L'intérieur de la base, rez-de-chaussée et étages : entre les faces intérieures des murs du bas, jusqu'au-dessus des
-- murs du dernier étage. Une base fermée par son portail de sécurité n'accepte aucun autre joueur à l'intérieur : le
-- serveur y renvoie un intrus (qui serait passé à travers un mur) à EXPULSION, devant la porte, dehors.
Disposition.INTERIEUR = { position = point(0, -1, 0), taille = point(84, 56, 100), lacet = 0 } :: Emplacement
Disposition.EXPULSION = { position = point(0, 3, -57), taille = point(6, 0, 6), lacet = 180 } :: Emplacement
Disposition.BATIMENTS = BATIMENTS

-- Les étages ---------------------------------------------------------------------------------------------------------
-- Chaque étage a la même emprise que le bas (entre les faces intérieures de ses murs, x = -42 à 42, z = -50 à 50) et la
-- même chaîne : tapis en U plus petit que celui du bas, cinq machines le long de la première branche, deux portes sur la
-- base, trois sur la seconde branche. Planchers tous les PAS_ETAGE studs : étage n à y = 20 n. Tout étage tient sous le
-- plancher du suivant (hauteurUtile), murs compris : l'immeuble est un bloc.
-- Étage 1 : escalier contre le mur du fond, à gauche (il part du coin x = -42 au sol et monte vers +x).
-- Étage 2 (spec 2026-12-17-etage-2-ascenseur) : son escalier prolonge celui de l'étage 1, contre le mur du fond (il part
-- du palier de l'étage 1, x = -5, et monte vers +x jusqu'à x = 27) : du collecteur à l'étage 2, le plus court chemin à
-- pied. La cage de l'ascenseur (ASCENSEUR, plus bas), entre le collecteur et ces escaliers, traverse les planchers.

local PAS_ETAGE = 20

-- La chaîne d'un étage posé à y = h : machines (9) et portes (10) dans l'ordre du catalogue. Le même plan à chaque étage
-- (spec 2026-12-17-armes-etages, posée par Gameplay, retenue par World : controler.luau la valide) : les cinq premières
-- machines du côté intérieur de la première branche, les quatre suivantes face à elles, côté mur gauche (décalées comme
-- au rez-de-chaussée) ; les portes sur la base du U (cinq) et sur la seconde branche (cinq).
local MACHINES_ETAGE = {
	{ x = -16, z = -20 },
	{ x = -16, z = -8 },
	{ x = -16, z = 4 },
	{ x = -16, z = 16 },
	{ x = -16, z = 28 },
	{ x = -32, z = -20 },
	{ x = -32, z = -8 },
	{ x = -32, z = 4 },
	{ x = -32, z = 28 }, -- z = 16 : la grande décoration
}
local PORTES_BASE = { -12, 4, -20, -4, 12 } -- x des portes de la base du U, par rang 1, 2, 6, 7, 8 (8 studs d'écart)
local PORTES_BRANCHE = { -14, 2, 18, -6, 10 } -- z des portes de la seconde branche, par rang 3, 4, 5, 9, 10
local function chaineEtage(h: number, machines: { string }, portes: { string }): PlanEtage
	local dessus = h + DESSUS
	local boutons: { [string]: Emplacement } = {}
	local batiments: { [string]: Batiment } = {}
	local function b(id: string, x: number, z: number)
		boutons[id] = { position = point(x, h, z), taille = point(4, 0.5, 4), lacet = 0 }
	end
	for rang, id in machines do
		local place = MACHINES_ETAGE[rang]
		local interieur = place.x > -24 -- le tapis est en x = -24
		batiments[id] = {
			position = point(place.x, h, place.z),
			taille = point(8, 10, 8),
			lacet = if interieur then 90 else -90,
			distanceTapis = 36 - place.z,
			decalage = if interieur then nil else 3, -- face à face : comme au rez-de-chaussée
		}
		b(id, if interieur then -9 else -38.5, place.z)
	end
	for rang, id in portes do
		local base = if rang <= 2 then rang elseif rang >= 6 and rang <= 8 then rang - 3 else nil
		if base then
			local x = PORTES_BASE[base]
			batiments[id] =
				{ position = point(x, h, -30), taille = point(4, 9, 10), lacet = -90, distanceTapis = 66 + (x + 24) }
			b(id, x, -39)
		else
			local z = PORTES_BRANCHE[if rang <= 5 then rang - 2 else rang - 5]
			batiments[id] =
				{ position = point(16, h, z), taille = point(10, 9, 4), lacet = 180, distanceTapis = 106 + (z + 30) }
			b(id, 8, z)
		end
	end
	return {
		hauteur = h,
		plancher = { position = point(0, h - 1, 0), taille = point(84, 1, 100), lacet = 0 },
		tremie = { position = point(0, 0, 0), taille = point(0, 0, 0), lacet = 0 }, -- posée par l'étage
		escalier = { position = point(0, 0, 0), taille = point(0, 0, 0), lacet = 0 }, -- posé par l'étage
		tapis = {
			points = { point(-24, dessus, 36), point(-24, dessus, -30), point(16, dessus, -30), point(16, dessus, 36) },
			largeur = 4,
			dessus = dessus,
		},
		vente = { position = point(16, h, 41), taille = point(10, 8, 6), lacet = 180 },
		boutons = boutons,
		batiments = batiments,
	}
end

-- L'arme et la potion d'un étage (spec 2026-12-17-armes-etages) : le porte-arme et le distributeur, contre le mur droit,
-- entre la seconde branche et le mur, hors des chaînes, de la vente et des boutons des murs. Bouton côté tapis.
local function utilitairesEtage(plan: PlanEtage, arme: string, potion: string)
	local h = plan.hauteur
	plan.batiments[arme] = { position = point(34, h, 22), taille = point(6, 12, 6), lacet = 0 }
	plan.boutons[arme] = { position = point(26, h, 22), taille = point(4, 0.5, 4), lacet = 0 }
	plan.batiments[potion] = { position = point(34, h, 34), taille = point(4, 7, 4), lacet = 0 }
	plan.boutons[potion] = { position = point(26, h, 34), taille = point(4, 0.5, 4), lacet = 0 }
end

-- Murs d'un étage (spec 2026-12-16-collecteur-rythme) : 1 stud d'épaisseur, posés sur le bord du plancher (x = -42 à 42,
-- z = -50 à 50), jamais au-dessus d'une trémie ni du palier d'arrivée. Les pans se suivent sans se recouvrir. Pas de
-- porte : l'étage n'a pas d'autre sortie que ses escaliers (et l'ascenseur). Bouton de chaque mur : sur le plancher, à son
-- pied. Hauteur : jusque sous le plancher de l'étage du dessus (hauteurUtile), 12 au dernier étage.
local function murEtage(
	plan: PlanEtage,
	id: string,
	x: number,
	z: number,
	largeur: number,
	profondeur: number,
	hauteur: number,
	xBouton: number,
	zBouton: number
)
	local h = plan.hauteur
	plan.batiments[id] = { position = point(x, h, z), taille = point(largeur, hauteur, profondeur), lacet = 0 }
	plan.boutons[id] = { position = point(xBouton, h, zBouton), taille = point(4, 0.5, 4), lacet = 0 }
end

-- Escalier de l'étage du dessous (sol à h - PAS_ETAGE) jusqu'à cet étage, contre un mur, de x1 à x1 + 32, de z à z + 4,
-- montant vers +x ; la trémie du plancher est juste au-dessus, le palier d'arrivée 5 studs au-delà (x1 + 32 à x1 + 37).
local function escalierEtage(plan: PlanEtage, x1: number, z1: number)
	local h = plan.hauteur
	plan.tremie = { position = point(x1 + 16, h - 1, z1 + 2), taille = point(32, 1, 4), lacet = 0 }
	plan.escalier = { position = point(x1 + 16, h - PAS_ETAGE, z1 + 2), taille = point(32, PAS_ETAGE, 4), lacet = -90 }
end

-- Les quatre décorations d'un étage (spec 2026-12-17-progression-parallele), aux mêmes places à chaque étage : trois
-- discrètes (au plus 4 x 6 x 4), dans les coins avant et contre le mur droit, et la 4e, grande, bien visible le long du mur
-- gauche. Toutes hors des chaînes, de la trémie, de son palier, de l'escalier de l'étage du dessus et de la cage.
local function decorationsEtage(plan: PlanEtage, ids: { string })
	local h = plan.hauteur
	local places = {
		{ x = -37, z = -40, taille = point(4, 4, 4), xBouton = -31, zBouton = -40 }, -- coin avant gauche
		{ x = 38, z = -40, taille = point(3, 5, 3), xBouton = 32, zBouton = -40 }, -- coin avant droit
		{ x = 38, z = -14, taille = point(3, 6, 4), xBouton = 32, zBouton = -14 }, -- contre le mur droit, au milieu
		{ x = -34, z = 20, taille = point(8, 16, 8), xBouton = -34, zBouton = 12 }, -- la grande, le long du mur gauche
	}
	for rang, id in ids do
		local place = places[rang]
		plan.batiments[id] = { position = point(place.x, h, place.z), taille = place.taille, lacet = 0 }
		plan.boutons[id] = { position = point(place.xBouton, h, place.zBouton), taille = point(4, 0.5, 4), lacet = 0 }
	end
end

local function etage1(): PlanEtage
	local plan = chaineEtage(PAS_ETAGE, {
		"atelier_drones",
		"atelier_androides",
		"atelier_mechas",
		"atelier_titans",
		"forge_colosses",
		"atelier_automates",
		"atelier_exosquelettes",
		"atelier_golems",
		"forge_goliaths",
	}, {
		"circuits_dores",
		"bouclier_plasma",
		"turbo",
		"hologramme",
		"noyau_quantique",
		"refroidissement_azote",
		"gyroscopes",
		"gravure_laser",
		"alliage_titane",
		"ia_embarquee",
	})
	plan.boutons.etage_1 = { position = point(-38, 0, 42), taille = point(4, 0.5, 4), lacet = 0 } -- au pied de l'escalier
	escalierEtage(plan, -42, 45)
	-- Murs jusque sous le plancher de l'étage 2 (19 studs). La gauche s'arrête avant la trémie (x = -42 à -10, z = 45 à 49).
	local hauteur = PAS_ETAGE - 1
	murEtage(plan, "mur_gauche_etage_1", -41.5, -2.5, 1, 95, hauteur, -37, -30)
	murEtage(plan, "mur_droit_etage_1", 41.5, 0, 1, 100, hauteur, 36, 4)
	murEtage(plan, "mur_fond_etage_1", -0.5, 49.5, 83, 1, hauteur, 35, 46) -- bouton hors de l'escalier de l'étage 2
	murEtage(plan, "mur_avant_etage_1", 0, -49.5, 82, 1, hauteur, -25, -46)
	decorationsEtage(plan, { "caisses", "fontaine", "etagere", "maquette_fusee" })
	utilitairesEtage(plan, "tronconneuse", "potion_vitesse")
	return plan
end

local function etage2(): PlanEtage
	local plan = chaineEtage(2 * PAS_ETAGE, {
		"atelier_cyborgs",
		"atelier_sentinelles",
		"atelier_gardiens",
		"fonderie_geants",
		"forge_leviathans",
		"atelier_mastodontes",
		"atelier_behemoths",
		"atelier_hydres",
		"forge_dragons",
	}, {
		"aimants_supra",
		"reacteur_fusion",
		"nanites",
		"matrice_neurale",
		"singularite",
		"cristaux_energie",
		"coeur_antimatiere",
		"distorsion_temporelle",
		"conscience_artificielle",
		"etoile_naine",
	})
	-- Sur le plancher de l'étage 1, à l'arrivée de son escalier, à côté du pied de celui de l'étage 2.
	plan.boutons.etage_2 = { position = point(-13, PAS_ETAGE, 41), taille = point(4, 0.5, 4), lacet = 0 }
	escalierEtage(plan, -5, 45)
	-- Dernier étage : murs de 12 studs, hors de la trémie (x = -5 à 27, z = 45 à 49) et de son palier.
	murEtage(plan, "mur_gauche_etage_2", -41.5, 0, 1, 100, 12, -37, -30)
	murEtage(plan, "mur_droit_etage_2", 41.5, 0, 1, 100, 12, 36, 4)
	murEtage(plan, "mur_fond_etage_2", 0, 49.5, 82, 1, 12, 35, 46)
	murEtage(plan, "mur_avant_etage_2", 0, -49.5, 82, 1, 12, -25, -46)
	decorationsEtage(plan, { "chariot", "ventilateur", "tableau_plans", "globe_holographique" })
	utilitairesEtage(plan, "lance_eclairs", "potion_force")
	return plan
end

table.insert(ETAGES, etage1())
table.insert(ETAGES, etage2())
Disposition.ETAGES = ETAGES

-- L'ascenseur (spec 2026-12-17-etage-2-ascenseur) ---------------------------------------------------------------------
-- Un achat de l'étage 2 (id « ascenseur », bouton sur le plancher de l'étage 2), mais sa cage va du sol au-dessus du
-- dernier étage, à gauche du collecteur (le trajet collecteur - étage 2 le plus court) : hors des chaînes, des
-- escaliers, des trémies et des paliers, à tous les niveaux. Elle traverse les planchers des étages 1 et 2 (World y
-- laisse un trou à son emprise). Porte côté -X, vers l'intérieur de l'usine.
-- Contrat des instances (Batiments/ascenseur, montré quand l'ascenseur est acheté) :
--   Cabine : Model, PrimaryPart « Plancher » (NOMS.plancherCabine), posée par World à l'arrêt du rez-de-chaussée (dessous
--     de la cabine à y = ARRETS[1]), toutes ses parts Anchored dans la carte : le serveur les soude au plancher, les
--     désancre et la fait glisser (PrismaticConstraint) ; il pose l'attribut Niveau (dernier arrêt atteint, 0 à 2).
--     Encombrement ASCENSEUR.cabine (plancher, parois sur trois côtés, toit) ; côté -X ouvert. Plus de bouton par niveau
--     (spec 2026-12-17-ressenti-ascenseur : les Parts BoutonNiveau<n> sont retirées) : le serveur pose une seule invite
--     « Utiliser » (NOMS.inviteCabine) sur le Plancher ; l'interface l'écoute et ouvre le popup des étages, le client
--     envoie alors le remote ChoisirNiveau(niveau). Attribut EnTrajet (boolean, ATTRIBUTS.enTrajet) : vrai du départ
--     jusqu'au calage à l'arrivée ; l'interface y règle la caméra (vue fixe intérieure).
--   PortePalier0 à PortePalier2 (NOMS.portePalier .. n) : Part qui bouche l'ouverture de la cage à chaque niveau (côté
--     -X, 4 x 8 studs, au ras du palier). Le serveur l'ouvre (CanCollide = false, Transparency = 1) quand la cabine est
--     arrêtée à ce niveau, la referme sinon, et y met le ProximityPrompt d'appel.
--   Le reste (cage, rails, éclairage) est du décor ancré. Rien de solide dans le puits (intérieur de la cage, du sol au
--   toit) hors de la cabine ; 0,5 stud au moins entre la cabine et la cage. Aucun script.

local ARRETS = { 0, ETAGES[1].hauteur, ETAGES[2].hauteur } -- y local du dessous de la cabine à chaque niveau
local CAGE: Emplacement = { position = point(3, 0, 41), taille = point(8, 52, 8), lacet = 0 }
ETAGES[2].batiments.ascenseur = { position = CAGE.position, taille = CAGE.taille, lacet = 0 }
ETAGES[2].boutons.ascenseur = { position = point(2, ETAGES[2].hauteur, 30), taille = point(4, 0.5, 4), lacet = 0 }

local PALIERS: { Emplacement } = {} -- devant la porte, à chaque niveau : rien n'y est posé (6 x 8 studs, 7 de haut)
for _, y in ARRETS do
	table.insert(PALIERS, { position = point(-4, y, 41), taille = point(6, 7, 8), lacet = 0 })
end

Disposition.ASCENSEUR = {
	id = "ascenseur",
	cage = CAGE,
	cabine = point(6, 10, 6), -- encombrement de la cabine, centrée dans la cage
	epaisseurPlancher = 0.5, -- dessus du plancher de la cabine : 0,5 stud au-dessus du palier (une petite marche)
	arrets = ARRETS,
	paliers = PALIERS,
	porte = { largeur = 4, hauteur = 8 }, -- ouverture de la cage à chaque niveau, côté -X, centrée sur la cage en z
}

local REZ: Chaine = { tapis = TAPIS, vente = Disposition.VENTE, boutons = BOUTONS, batiments = BATIMENTS }

--- La chaîne de production d'un étage (0 : rez-de-chaussée). Erreur pour un étage sans plan.
function Disposition.chaine(etage: number): Chaine
	if etage == 0 then
		return REZ
	end
	return assert(ETAGES[etage], `étage {etage} sans plan dans Disposition.ETAGES`)
end

--- Hauteur utile de cet étage (0 : rez-de-chaussée) : du sol de l'étage jusque sous le plancher de l'étage du dessus. Un
--- décor de l'étage tient dedans, et un mur ne la dépasse pas. Le dernier étage n'a rien au-dessus : même hauteur que
--- l'étage du dessous (un étage de plus, posé plus haut, aurait ce pas-là). Erreur pour un étage sans plan, et pour le
--- rez-de-chaussée quand ETAGES est vide (rien n'y fixe de plafond).
function Disposition.hauteurUtile(etage: number): number
	-- Sans cette garde, un étage sans plan (ou le bas sans étage au-dessus) redescendrait sans fin.
	local connu = if etage == 0 then ETAGES[1] elseif etage > 0 then ETAGES[etage] else nil
	if not connu then
		error(`hauteur utile inconnue : étage {etage} sans plan dans Disposition.ETAGES`)
	end
	local dessus = ETAGES[etage + 1]
	if dessus then
		return dessus.plancher.position.y - (if etage == 0 then 0 else ETAGES[etage].hauteur)
	end
	return Disposition.hauteurUtile(etage - 1)
end

--- Le bâtiment de cet achat, à n'importe quel étage, ou nil.
function Disposition.batiment(id: string): Batiment?
	if BATIMENTS[id] then
		return BATIMENTS[id]
	end
	for _, plan in ETAGES do
		if plan.batiments[id] then
			return plan.batiments[id]
		end
	end
	return nil
end

--- Le bouton de cet achat (ou de cet achat d'étage), à n'importe quel étage, ou nil.
function Disposition.bouton(id: string): Emplacement?
	if BOUTONS[id] then
		return BOUTONS[id]
	end
	for _, plan in ETAGES do
		if plan.boutons[id] then
			return plan.boutons[id]
		end
	end
	return nil
end

--- Distance sur le tapis de cet étage (0 ou absent : rez-de-chaussée) où le robot passe la bouche de la vente de
--- l'étage (au-delà du bout du tapis : il continue tout droit).
function Disposition.distanceVente(etage: number?): number
	local plan = Disposition.chaine(etage or 0)
	local fin = plan.tapis.points[#plan.tapis.points]
	return Disposition.longueurTapis(etage) + (plan.vente.position.z - BOUCHE - fin.z) - DEMI_ROBOT
end

--- Distance du tapis de son étage où naît la pièce d'un générateur : distanceTapis, plus le décalage des générateurs
--- face à face (deux robots nés au même instant au même point se chevaucheraient). Sert à la durée du trajet et à
--- l'animation.
function Disposition.departTapis(generateurId: string): number
	local batiment = assert(Disposition.batiment(generateurId), `bâtiment inconnu : {generateurId}`)
	return (batiment.distanceTapis or 0) + (batiment.decalage or 0)
end

-- Les arènes de combat -----------------------------------------------------------------------------------------------
-- Une par parcelle, au-dessus du vide derrière la rangée nord, loin de tout. Repère d'une arène : origine au centre du
-- dessus de son sol, sans rotation (axes du monde). Les robots du joueur regardent +Z, les ennemis -Z.

-- Combat tour par tour 3 contre 3 (spec 2026-12-18-v3-combat-tour-par-tour) : joueurs[k] est l'emplacement du combattant
-- « J<k> », ennemis[k] celui de « E<k> » (MoteurCombat.CombattantVu.emplacement) : J1 au centre, J2 à gauche, J3 à
-- droite vus de la caméra ; de même E1 (le boss, s'il y en a un) au centre, E2 et E3 en face de J2 et J3. Chaque
-- emplacement a son disque au sol (construction Arenes, « Emplacement » bleu ou rouge). Un robot y est posé à l'échelle
-- `echelle` (Model:ScaleTo), un boss à 2 x echelle ; caméra : vue par défaut de tout le ring, derrière l'équipe du joueur.
export type Arene = {
	taille: Point, -- sol de l'arène, centré sur l'origine ; World peut l'entourer de murs au-delà
	tribune: Emplacement, -- le joueur y regarde le combat ; y de position : hauteur du HumanoidRootPart
	joueurs: { Point }, -- J1..J3 : emplacements des robots du joueur, dans l'ordre de l'équipe (y = 0 : sous les pieds)
	ennemis: { Point }, -- E1..E3 : emplacements des ennemis, dans l'ordre de l'étape ; le premier (central) reçoit le boss
	echelle: number, -- facteur d'échelle d'un robot en combat (modèle de 2,4 studs) ; boss : le double
	camera: { position: Point, cible: Point }, -- point de vue par défaut (repère de l'arène), regard vers cible
}

local ARENES: { Point } = {}
for numero = 1, 6 do
	ARENES[numero] = point(-250 + 100 * (numero - 1), 200, 400)
end
Disposition.ARENES = ARENES -- origine de l'arène de chaque parcelle, dans le monde

Disposition.ARENE = {
	taille = point(60, 0, 70),
	tribune = { position = point(0, 9, -30), taille = point(40, 6, 8), lacet = 180 },
	joueurs = { point(0, 0, -10), point(10, 0, -10), point(-10, 0, -10) }, -- +X : à gauche vu de la caméra (elle regarde +Z)
	ennemis = { point(0, 0, 10), point(10, 0, 10), point(-10, 0, 10) },
	echelle = 2,
	camera = { position = point(0, 20, -24), cible = point(0, 1, 3) }, -- devant l'auvent de la tribune, J1..J3 en bas de l'image
} :: Arene

-- Les terrains du tower defense (spec 2026-12-22-tower-defense) ---------------------------------------------------------
-- Repère d'un terrain : origine au centre du dessus de son sol, sans rotation (axes du monde), comme une arène.
-- ÉCHELLE : cases de 4 studs, robots et ennemis à l'échelle 1,5 (3,6 studs, un peu moins qu'un personnage), un boss au
-- double (7,2 studs) ; le chemin fait 8 studs, deux cases : un boss y tient, et ses bords suivent ceux des cases.
-- Case (colonne, rangee) : colonne 1 à 24 vers +X, rangée 1 à 18 vers +Z (ReglesTowerDefense.centreCase, caseProche). Est
-- posable toute case que ni le chemin ni la base ne touchent (casePosable) ; les robots n'ont pas de collision : on marche
-- entre et à travers eux.
export type PlanTD = {
	chemin: { Point }, -- axe du chemin, tronçons parallèles aux axes ; du bord de la zone (entrée des ennemis) à la base
	base: Emplacement,
	apparitions: { Point }, -- un par joueur ; y : hauteur du HumanoidRootPart
	lacet: number, -- regard des joueurs à l'apparition
}

local CARTES_TD: { [string]: PlanTD } = {
	-- La décharge : un long S (260 studs), la base au coin du fond.
	decharge = {
		chemin = {
			point(-48, 0, -24),
			point(32, 0, -24),
			point(32, 0, 0),
			point(-32, 0, 0),
			point(-32, 0, 24),
			point(36, 0, 24),
		},
		base = { position = point(42, 0, 24), taille = point(12, 14, 16), lacet = 90 },
		apparitions = { point(42, 3, 10), point(42, 3, 4), point(42, 3, -2), point(42, 3, -8) },
		lacet = 90,
	},
	-- La ville : trois avenues qui se suivent (228 studs), la base au bout de la dernière.
	ville = {
		chemin = {
			point(-48, 0, 24),
			point(-24, 0, 24),
			point(-24, 0, -24),
			point(0, 0, -24),
			point(0, 0, 24),
			point(24, 0, 24),
			point(24, 0, -24),
			point(36, 0, -24),
		},
		base = { position = point(42, 0, -24), taille = point(12, 14, 16), lacet = 90 },
		apparitions = { point(42, 3, -10), point(42, 3, -4), point(42, 3, 2), point(42, 3, 8) },
		lacet = 90,
	},
	-- Le noyau : une spirale (248 studs) vers la base, au centre.
	noyau = {
		chemin = {
			point(-48, 0, -28),
			point(36, 0, -28),
			point(36, 0, 24),
			point(-20, 0, 24),
			point(-20, 0, -4),
			point(8, 0, -4),
		},
		base = { position = point(14, 0, -4), taille = point(12, 14, 16), lacet = 90 },
		apparitions = { point(4, 3, 12), point(10, 3, 12), point(16, 3, 12), point(22, 3, 12) },
		lacet = 180,
	},
}

-- Emplacements des terrains : six parties possibles en même temps (une par joueur au plus), et autant de places pour les
-- terrains que leurs joueurs sont en train de quitter pour un autre. Loin au sud et en hauteur, chacun à plus
-- que le rayon de streaming des autres, de l'usine et des arènes. Le n-ième sert à la partie d'emplacement n.
local EMPLACEMENTS_TD: { Point } = {}
for numero = 1, 12 do
	EMPLACEMENTS_TD[numero] = point(-500 + 500 * ((numero - 1) % 3), 500, -1000 - 500 * ((numero - 1) // 3))
end

Disposition.TOWER_DEFENSE = {
	cases = { taille = 4, colonnes = 24, rangees = 18 }, -- le quadrillage couvre exactement la zone
	zone = point(96, 0, 72), -- zone de jeu, plate, centrée sur l'origine : tout s'y joue et le joueur y reste
	emprise = point(160, 90, 136), -- tout le modèle du terrain, décor compris, centré en x et z ; de y = -20 à 70
	largeurChemin = 8,
	echelle = 1.5, -- facteur d'échelle d'un robot posé ou d'un ennemi (modèle de 2,4 studs)
	echelleBoss = 2, -- un boss : echelle x ceci
	cartes = CARTES_TD, -- par id de Reglages.TOWER_DEFENSE.cartes
	emplacements = EMPLACEMENTS_TD,
	-- Sur la place centrale, repère du monde. Le bâtiment d'entrée au bout ouest, en face de l'arène, sa porte (EntreeTD)
	-- tournée vers la place (+X) ; le panneau du classement à côté, face à la place aussi. Les emprises comprennent perron
	-- et socle ; elles s'arrêtent avant les lampadaires et l'allée des parcelles 1 et 4.
	entree = { position = point(-143, 0, 0), taille = point(36, 30, 26), lacet = -90 } :: Emplacement,
	panneau = { position = point(-123, 0, 19.75), taille = point(2, 18, 19.5), lacet = -90 } :: Emplacement, -- 3 colonnes lisibles
}

return Disposition
