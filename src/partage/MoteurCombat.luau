--!strict
-- Moteur du combat tour par tour (spec 2026-12-18-v3-combat-tour-par-tour), en fonctions pures et déterministes (aucun
-- hasard) : ordre des tours, capacités, statuts, passives, recharges, fin du combat, choix de l'IA. Le serveur
-- (serveur/Combats) le fait avancer et envoie ses événements au client (remote EvenementCombat) ; le client ne s'en sert
-- pas pour décider. Données : Reglages.COMBAT.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Reglages = require(ReplicatedStorage.Partage.Reglages)

export type Camp = "joueur" | "ennemi"
export type Choix = "base" | "speciale" -- ce que le joueur peut choisir (la passive agit seule)

-- Un combattant tel que le client le voit. id : « J1 » à « J3 » (équipe du joueur, dans l'ordre choisi), « E1 » à
-- « E3 » (ennemis, dans l'ordre de l'étape) ; emplacement : rang dans Disposition.ARENE.joueurs ou .ennemis.
export type CombattantVu = {
	id: string,
	camp: Camp,
	robot: string, -- identifiant d'usine : modèle ReplicatedStorage.Robots[robot] (RobotsCorrompus pour un ennemi)
	role: Reglages.Role,
	niveau: number,
	boss: boolean, -- modèle x2
	emplacement: number,
	vie: number,
	vieMax: number,
	bouclier: number, -- absorbe les dégâts avant la vie
	attaque: number,
	vitesse: number,
	recharge: number, -- tours avant de pouvoir rejouer sa spéciale (0 : prête)
	statuts: { [string]: number }, -- statut (Reglages.StatutId) -> tours restants
}

-- Une conséquence, dans l'ordre où elle arrive. vie et bouclier : ceux de la cible juste après.
--   degats : valeur = vie + bouclier retirés ; soin : vie regagnée ; bouclier : bouclier gagné ; statut : posé (statut,
--   tours, valeur) ; fin_statut : expiré ou retiré (statut) ; detruit : la cible tombe à 0 ; releve : la cible revient ;
--   rempart : la passive « dernier rempart » la sauve ; passe : la cible, étourdie, passe son tour.
-- par : qui la cause (l'acteur, ou le porteur d'une passive : épines, vampirisme...) ; origine : ce qui la cause.
export type Resultat = {
	cible: string,
	genre: "degats" | "soin" | "bouclier" | "statut" | "fin_statut" | "detruit" | "releve" | "rempart" | "passe",
	valeur: number,
	vie: number,
	bouclier: number,
	statut: string?,
	tours: number?,
	par: string,
	origine: "base" | "speciale" | "passive" | "statut",
}

-- Gains d'une victoire (déjà crédités quand l'événement « fin » part) ; tout à 0 pour une défaite ou un abandon.
-- niveaux : robot -> niveau avant et après (seulement ceux qui ont monté).
export type Gains = {
	xp: number, -- par robot engagé
	pieces: number,
	argent: number,
	premiere: boolean, -- première victoire de cette étape
	niveaux: { [string]: { avant: number, apres: number } },
}

export type Evenement =
	-- Le combat commence : poser les combattants (barres de vie pleines), présentation pendant COMBAT.dureeDebut.
	{ genre: "debut", etape: number, chapitre: number, vitesse: number, combattants: { CombattantVu } }
	-- Le tour de `acteur` (manche : numéro de la manche) : d'abord ses effets de début de tour (resultats : brûlure,
	-- régénération, statuts expirés ; passe s'il est étourdi). choix : true pour un robot du joueur vivant et pas
	-- étourdi : ouvrir le menu radial (capacités jouables : base toujours, speciale si recharge == 0). duree : s que le
	-- serveur attend avant l'action d'un ennemi ou le tour suivant (0 si choix).
	| {
		genre: "tour",
		acteur: string,
		manche: number,
		choix: boolean,
		recharge: number,
		resultats: { Resultat },
		duree: number,
	}
	-- Une capacité jouée : animation de `acteur` (Reglages.Animation), vers cible (nil : soi, tous les ennemis ou tous
	-- les alliés, selon la capacité), puis ses resultats dans l'ordre. duree : s avant le tour suivant.
	| {
		genre: "action",
		acteur: string,
		capacite: Choix,
		nom: string,
		animation: Reglages.Animation,
		cible: string?,
		resultats: { Resultat },
		recharge: number, -- recharge de la spéciale de l'acteur après l'action
		duree: number,
	}
	-- Fin : écran « Combat suivant » / « Retour à l'usine ». etapeSuivante : la prochaine étape jouable (nil : aucune,
	-- chapitre suivant fermé ou dernière étape gagnée). abandon : le joueur a quitté (QuitterCombat).
	| { genre: "fin", etape: number, victoire: boolean, abandon: boolean, gains: Gains, etapeSuivante: number? }
	-- La vitesse a changé (réponse à VitesseCombat) : 1 ou 2.
	| { genre: "vitesse", vitesse: number }

local MoteurCombat = {}

return MoteurCombat
