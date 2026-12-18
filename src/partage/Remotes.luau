--!strict
-- Seul endroit du jeu où l'on crée les RemoteEvent. Côté serveur, le premier appel à obtenir les crée tous, dans
-- ReplicatedStorage.Remotes : le faire au démarrage, avant l'arrivée des joueurs. Côté client, obtenir les attend.
--
-- SERVEUR VERS CLIENT
-- - EtatJoueur(etat: EtatJoueur), au propriétaire seul (FireClient). L'état complet, à chaque fois : au chargement, puis
--   à chaque changement (les ventes regroupées selon Reglages.ETAT.delaiEnvoi). Le client remplace tout son état.
-- - NaissancePiece(parcelle: number, trajet: string, depart: number), à tous (FireAllClients).
--     parcelle : 1 à 6 ; trajet : identifiant du générateur, la pièce part de Disposition.departTapis(trajet) et va à la
--     bouche de la vente de son étage (Disposition.distanceVente(etage), etage = Reglages.ETAGE_DE[trajet]) ; depart :
--     workspace:GetServerTimeNow() à la naissance. Durée : Regles.dureeTrajet(trajet) : le serveur crédite le collecteur
--     du propriétaire à depart + durée, et le robot disparaît à cet instant. Purement visuel : la vente est calculée par
--     le serveur ; chaque robot fabriqué est affiché (dans la limite du client), quitte à en chevaucher un autre.
--     Tapis d'un étage : Disposition.chaine(etage).tapis ; pointTapis / longueurTapis prennent l'étage en second argument.
--     Quand le bâtiment d'un générateur disparaît (départ du joueur : signal de retrait du tag
--     Disposition.TAGS.batiment), le client efface ses pièces encore en route.
-- - Coup(auteur: Player, arme: string, numero: number, depart: Vector3, fin: Vector3), à tous (spec
--     2026-12-17-armes-etages) : un coup accepté par le serveur, de l'arme `arme` (id d'achat) de `auteur`. numero : celui
--     que le client de l'auteur a joint à Attaquer (0 s'il était illisible). Corps à corps : depart = fin = sa racine, le
--     client joue le geste. Rayon instantané : de depart (racine de l'auteur) à fin (le joueur touché, le premier obstacle
--     ou la portée), dégâts déjà donnés. Projectile : il part de depart vers fin (fin = depart + portée dans le sens du
--     vol) à projectile.vitesse ; le serveur le simule et dira où il s'arrête (Impact). Le client de l'auteur l'ignore :
--     il a déjà affiché son coup.
-- - Impact(auteur: Player, numero: number, position: Vector3), à tous : le projectile `numero` de `auteur` s'arrête là
--     (joueur touché, obstacle ou bout de sa portée) ; explosion à montrer si son arme a projectile.explosion. Dégâts
--     déjà donnés.
-- - Message(texte: string, genre: GenreMessage), au joueur seul : texte français prêt à afficher, quelques secondes.
-- - EvenementCombat(evenement: MoteurCombat.Evenement), au joueur seul (spec 2026-12-18-v3-combat-tour-par-tour). Un
--     combat tour par tour, dans l'ordre : « debut », puis pour chaque tour un « tour » (et une « action » sauf s'il
--     passe), jusqu'à « fin ». Types détaillés dans partage/MoteurCombat (Evenement, CombattantVu, Resultat, Gains). Le
--     serveur attend `duree` (secondes, déjà divisées par la vitesse) entre une action et le tour suivant : le client y
--     cale ses animations (Reglages.COMBAT.dureeAction, ~1 s). Au tour d'un robot du joueur (tour.choix), le serveur
--     attend ChoisirCapacite sans limite de temps. À « fin », les gains sont déjà crédités : l'EtatJoueur qui suit les
--     contient. Pas de téléportation à la fin : le joueur reste sur la tribune ; « Combat suivant » = LancerEtape,
--     « Retour à l'usine » = QuitterCombat.
--     Au lancement (LancerEtape accepté), le serveur pose le personnage sur la tribune de l'arène de sa parcelle
--     (Disposition.ARENES[parcelle] + ARENE.tribune) s'il n'y est pas déjà, puis envoie « debut ».
--
-- CLIENT VERS SERVEUR. Toute demande d'un joueur pas encore chargé, malformée ou trop rapprochée (moins de
-- Reglages.COMBAT.delaiDemande s depuis la précédente du même genre) est ignorée sans réponse.
-- Combats tour par tour (spec 2026-12-18-v3-combat-tour-par-tour) : chaque remote a son propre délai
--     (Reglages.COMBAT.delaiDemande) ; une demande invalide est ignorée sans réponse, sauf mention d'un Message.
-- - LancerEtape(equipe: { string }, etape: number) : lance une étape (aussi « Combat suivant » à l'écran de fin).
--     equipe : exactement Reglages.COMBAT.equipe identifiants d'usine, tous différents et débloqués (usine achetée) ;
--     etape : entier de 1 à ProgressionCombat.etapeJouable (étape gagnée + 1) dont le chapitre est ouvert. Refusé
--     pendant un combat en cours et sans parcelle. Succès : EvenementCombat « debut ». Refus d'une demande bien formée
--     (robot verrouillé, étape ou chapitre fermés, combat en cours) : un Message « erreur ».
-- - ChoisirCapacite(capacite: "base" | "speciale", cible: string?) : le choix du joueur pour le robot dont c'est le
--     tour (tour.choix). cible : id d'un combattant (« E2 », « J1 ») si la capacité vise « ennemi » ou « allie »,
--     ignorée sinon. Ignoré : pas de combat, pas le tour d'un robot du joueur (ou déjà choisi), capacité inconnue,
--     spéciale en recharge, cible absente, détruite, du mauvais camp, ou pas celle qui provoque (MoteurCombat.refusChoix).
--     Succès : EvenementCombat « action », puis la suite du combat.
-- - VitesseCombat(rapide: boolean) : vitesse x2 (true) ou normale. Retenue pour les combats suivants de la session.
--     Succès : EvenementCombat « vitesse » si un combat est en cours.
-- - QuitterCombat() : « Retour à l'usine ». Un combat en cours est abandonné (défaite, aucun gain, « fin » avec
--     abandon) ; le personnage est ramené sur sa parcelle s'il est encore près de l'arène. Sans argument. Jamais refusé pour cause de délai.
-- - AmeliorerCapacite(robot: string, capacite: "base" | "speciale" | "passive") : +1 rang (au plus
--     Reglages.COMBAT.amelioration.rangMax) pour ProgressionCombat.coutAmelioration(rang actuel) pièces de combat.
--     robot débloqué. Possible pendant un combat (prend effet au suivant). Succès : EtatJoueur ; robot verrouillé,
--     rang max ou pièces insuffisantes : un Message « erreur ».
-- - Attaquer(visee: Vector3, numero: number?) (spec 2026-12-16-armes-course-portail) : un coup de l'arme tenue en main
--     (Tool équipé, attribut Arme = id d'achat d'effet « arme »), vers ce point visé du monde. numero : compteur des
--     coups du client, renvoyé dans Coup et Impact pour relier l'affichage (ReglesArmes.numero : entier sinon 0). Le
--     serveur choisit seul la cible (ReglesArmes.cible : vivante, sans ForceField, pas soi, à portée, dans l'angle de
--     visée, en vue : exigé pour toutes les armes ; au corps à corps, angle à plat et le regard vaut visée) et les dégâts
--     (Reglages, fois l'attribut MultiplicateurDegats du joueur : ReglesPotions.degats). Tir à projectile (spec 2026-12-17-armes-etages) : il part vers
--     la cible choisie (sinon vers la visée), le serveur le simule et blesse seulement ce qu'il touche (ReglesArmes.impact,
--     souffle). Ignoré sans réponse : visée pas un Vector3 fini, pas d'arme en main, personnage mort, coup plus
--     rapproché que 1 / cadence. Accepté : Coup à tous. Frapper retire sa propre protection d'apparition. Un coup mortel
--     fait passer 25 % de l'argent de la victime (Reglages.JOUEURS.partVol) au tueur : EtatJoueur et Message aux deux.
-- - ArgentTest() (spec 2026-12-17-argent-de-test) : le bouton d'argent de test. Sans argument. Le serveur décide seul du
--     droit (Studio, place de test ou compte de Reglages.TEST.comptes : ArgentTest.droit) et du montant (ArgentTest.montant) ;
--     il verse la somme qui manque pour tout acheter dans le collecteur du joueur. Sans droit, joueur pas chargé ou appui
--     plus rapproché que Reglages.TEST.delaiAppui : ignoré sans réponse. Succès : EtatJoueur (le client n'affiche le
--     bouton que si EtatJoueur.testeur).
-- - ChoisirNiveau(niveau: number) (spec 2026-12-17-ressenti-ascenseur) : l'étage choisi dans le popup de la cabine
--     (ouvert par l'invite « Utiliser » de la cabine, Disposition.NOMS.inviteCabine). niveau : entier de 0
--     (rez-de-chaussée) à n, n <= EtatJoueur.etages (niveau desservi : étage acheté) ; le client n'envoie que ce nombre.
--     Le serveur, à la cabine la plus proche, ignore sans réponse : niveau pas un entier fini dans la plage (NaN, texte,
--     table...), niveau pas encore acheté, joueur hors de la cabine (ReglesCabine.dansLaCabine : sur le palier, par
--     exemple) ou mort, demande moins de Reglages.ASCENSEUR.delaiDemande s après sa précédente (celle d'un palier
--     comprise). Succès : la cabine part (ou met le niveau en file) ; rien n'est renvoyé, le client suit l'attribut
--     EnTrajet de la Cabine et son attribut Niveau.
-- Prendre une arme : aucun RemoteEvent, le serveur écoute le ProximityPrompt de chaque porte-arme (Disposition).
-- Les achats (machines, portes, décors et étages) ne passent par aucun RemoteEvent : le serveur écoute Touched sur
-- les boutons. De même pour vider le collecteur : le serveur écoute Touched sur la plaque (tag PlaqueCollecteur).
--
-- TABLEAU DES SCORES : Player.leaderstats (Folder, posé par Gameplay au chargement) : IntValue « Étages » et
-- « Étape » (combat.etapeMax), tenues à jour à chaque EtatJoueur.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Regles = require(ReplicatedStorage.Partage.Regles)

export type EtatJoueur = {
	argent: number, -- à afficher arrondi vers le bas ; seul l'argent sert aux achats
	collecteur: number, -- ventes de robots à ramasser sur la plaque du collecteur ; à afficher arrondi vers le bas. Un
	-- vidage envoie aussitôt un état où collecteur vaut 0 et où l'argent a gagné exactement le montant vidé.
	revenu: number, -- revenu théorique par seconde, tous étages additionnés
	etages: number, -- étages achetés ; bouton de l'étage suivant visible si Regles.boutonVisible(id, achats, etages)
	achats: { [string]: boolean }, -- robots débloqués : ProgressionCombat.debloque(robot, achats)
	testeur: boolean, -- le joueur a droit au bouton d'argent de test (ArgentTest() ci-dessus) ; sinon ne pas l'afficher
	-- etapeMax (plus haute étape gagnée), pieces (pièces de combat), robots ({ [robot]: { niveau, xp, rangs = { base,
	-- speciale, passive } } }, absent = niveau 1, 0 XP, rangs 0). Seuils et coûts : ProgressionCombat (xpPourNiveau,
	-- coutAmelioration, etapeJouable, chapitreOuvert, statistiques).
	combat: Regles.Combat,
}

export type GenreMessage = "info" | "succes" | "erreur"

export type Nom =
	"EtatJoueur"
	| "NaissancePiece"
	| "Message"
	| "EvenementCombat"
	| "LancerEtape"
	| "ChoisirCapacite"
	| "VitesseCombat"
	| "QuitterCombat"
	| "AmeliorerCapacite"
	| "Attaquer"
	| "Coup"
	| "Impact"
	| "ArgentTest"
	| "ChoisirNiveau"

local NOMS: { Nom } = {
	"EtatJoueur",
	"NaissancePiece",
	"Message",
	"EvenementCombat",
	"LancerEtape",
	"ChoisirCapacite",
	"VitesseCombat",
	"QuitterCombat",
	"AmeliorerCapacite",
	"Attaquer",
	"Coup",
	"Impact",
	"ArgentTest",
	"ChoisirNiveau",
}
local DELAI = 30 -- s d'attente côté client

local Remotes = {}

--- Le RemoteEvent de ce nom (serveur : le crée au besoin ; client : l'attend, erreur s'il n'arrive jamais).
function Remotes.obtenir(nom: Nom): RemoteEvent
	local dossier: Instance?
	if RunService:IsServer() then
		dossier = ReplicatedStorage:FindFirstChild("Remotes")
		if not dossier then
			local neuf = Instance.new("Folder")
			neuf.Name = "Remotes"
			for _, nomRemote in NOMS do
				local remote = Instance.new("RemoteEvent")
				remote.Name = nomRemote
				remote.Parent = neuf
			end
			neuf.Parent = ReplicatedStorage
			dossier = neuf
		end
	else
		dossier = ReplicatedStorage:WaitForChild("Remotes", DELAI)
	end
	assert(dossier, "ReplicatedStorage.Remotes absent : le serveur ne l'a pas créé")
	local remote = dossier:WaitForChild(nom, DELAI)
	assert(remote and remote:IsA("RemoteEvent"), `RemoteEvent {nom} absent`)
	return remote
end

return Remotes
