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
--   tours, valeur) ; decompte : le statut perd un tour à la fin du tour de son porteur (statut, tours = tours restants) ;
--   fin_statut : expiré ou retiré (statut) ; detruit : la cible tombe à 0 ; releve : la cible revient ;
--   rempart : la passive « dernier rempart » la sauve ; passe : la cible, étourdie, passe son tour.
-- par : qui la cause (l'acteur, ou le porteur d'une passive : épines, vampirisme...) ; origine : ce qui la cause.
export type Resultat = {
	cible: string,
	genre: "degats"
		| "soin"
		| "bouclier"
		| "statut"
		| "decompte"
		| "fin_statut"
		| "detruit"
		| "releve"
		| "rempart"
		| "passe",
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

-- Ce qui entre dans un combat, pour chaque robot : son identifiant d'usine, son niveau, ses rangs d'amélioration.
export type Entree = {
	robot: string,
	niveau: number,
	rangs: { base: number, speciale: number, passive: number },
	boss: boolean,
}

export type RefusChoix = "pas_son_tour" | "capacite_invalide" | "recharge" | "cible_invalide"
export type Issue = "victoire" | "defaite"

type Unite = CombattantVu & {
	fiche: Reglages.RobotCombat,
	rangs: { base: number, speciale: number, passive: number },
	valeurs: { [string]: number }, -- statut -> valeur (brûlure et régénération : points par tour)
	rempart: boolean, -- dernier rempart déjà utilisé
	vitesseBase: number,
}

export type Etat = {
	unites: { Unite },
	parId: { [string]: Unite },
	manche: number,
	ordre: { Unite },
	rang: number, -- rang de l'acteur dans ordre
	acteur: Unite?, -- celui dont c'est le tour
	attente: boolean, -- l'acteur doit encore jouer (jouer est permis)
	nouveaux: { [string]: boolean }, -- statuts posés sur l'acteur pendant son action : pas décomptés ce tour-ci
}

local COMBAT = Reglages.COMBAT
local NEGATIFS = { brulure = true, etourdi = true, affaibli = true, vulnerable = true }

local MoteurCombat = {}

local function arrondi(x: number): number
	return math.floor(x + 0.5)
end

local function vivant(u: Unite): boolean
	return u.vie > 0
end

local function facteurRang(rang: number): number
	return 1 + COMBAT.amelioration.bonus * rang
end

local function valeurPassive(u: Unite): number
	return u.fiche.passive.valeur * facteurRang(u.rangs.passive)
end

-- Somme des valeurs des passives `genre` des vivants du camp `camp`.
local function aura(etat: Etat, camp: Camp, genre: Reglages.GenrePassive): number
	local total = 0
	for _, u in etat.unites do
		if u.camp == camp and vivant(u) and u.fiche.passive.genre == genre then
			total += valeurPassive(u)
		end
	end
	return total
end

local function adverse(camp: Camp): Camp
	return if camp == "joueur" then "ennemi" else "joueur"
end

local function aStatut(u: Unite, statut: string): boolean
	return (u.statuts[statut] or 0) > 0
end

local function remplit(u: Unite, sousVie: number?, statut: string?): boolean
	if sousVie and u.vie < u.vieMax * sousVie then
		return true
	end
	return statut ~= nil and aStatut(u, statut)
end

--- Les statistiques d'un robot à ce niveau (sans les passives).
function MoteurCombat.statistiques(robot: string, niveau: number, boss: boolean): Reglages.StatsRole
	local role = COMBAT.roles[COMBAT.robots[robot].role]
	local f = 1 + COMBAT.parNiveau * (niveau - 1)
	local fv, fa = f, f
	if boss then
		fv *= COMBAT.boss.vie
		fa *= COMBAT.boss.attaque
	end
	return { vie = arrondi(role.vie * fv), attaque = arrondi(role.attaque * fa), vitesse = role.vitesse }
end

local function unite(id: string, camp: Camp, emplacement: number, entree: Entree): Unite
	local fiche = COMBAT.robots[entree.robot]
	local stats = MoteurCombat.statistiques(entree.robot, entree.niveau, entree.boss)
	return {
		id = id,
		camp = camp,
		robot = entree.robot,
		role = fiche.role,
		niveau = entree.niveau,
		boss = entree.boss,
		emplacement = emplacement,
		vie = stats.vie,
		vieMax = stats.vie,
		bouclier = 0,
		attaque = stats.attaque,
		vitesse = stats.vitesse,
		vitesseBase = stats.vitesse,
		recharge = 0,
		statuts = {},
		fiche = fiche,
		rangs = entree.rangs,
		valeurs = {},
		rempart = false,
	}
end

--- Un combat neuf : l'équipe du joueur (J1...) contre les ennemis (E1...), entrées déjà validées.
function MoteurCombat.creer(joueurs: { Entree }, ennemis: { Entree }): Etat
	local etat: Etat =
		{ unites = {}, parId = {}, manche = 0, ordre = {}, rang = 0, acteur = nil, attente = false, nouveaux = {} }
	for rang, entree in joueurs do
		table.insert(etat.unites, unite(`J{rang}`, "joueur", rang, entree))
	end
	for rang, entree in ennemis do
		table.insert(etat.unites, unite(`E{rang}`, "ennemi", rang, entree))
	end
	for _, u in etat.unites do
		etat.parId[u.id] = u
		if u.fiche.passive.genre == "bouclier_initial" then
			u.bouclier = arrondi(u.vieMax * valeurPassive(u))
		end
	end
	for _, u in etat.unites do
		u.vitesse = u.vitesseBase + aura(etat, u.camp, "vitesse_equipe")
	end
	return etat
end

--- Copie de ce que voit le client.
function MoteurCombat.vu(etat: Etat): { CombattantVu }
	local liste: { CombattantVu } = {}
	for _, u in etat.unites do
		table.insert(liste, {
			id = u.id,
			camp = u.camp,
			robot = u.robot,
			role = u.role,
			niveau = u.niveau,
			boss = u.boss,
			emplacement = u.emplacement,
			vie = u.vie,
			vieMax = u.vieMax,
			bouclier = u.bouclier,
			attaque = u.attaque,
			vitesse = u.vitesse,
			recharge = u.recharge,
			statuts = table.clone(u.statuts),
		})
	end
	return liste
end

--- Victoire (tous les ennemis détruits), défaite (toute l'équipe détruite, ou manche au-delà de COMBAT.mancheMax), ou
--- nil tant que le combat continue.
function MoteurCombat.issue(etat: Etat): Issue?
	local restants = { joueur = 0, ennemi = 0 }
	for _, u in etat.unites do
		if vivant(u) then
			restants[u.camp] += 1
		end
	end
	if restants.joueur == 0 then
		return "defaite"
	elseif restants.ennemi == 0 then
		return "victoire"
	elseif etat.manche > COMBAT.mancheMax then
		return "defaite"
	end
	return nil
end

local function noter(
	res: { Resultat },
	cible: Unite,
	genre: any,
	valeur: number,
	par: Unite,
	origine: any,
	statut: string?,
	tours: number?
)
	table.insert(res, {
		cible = cible.id,
		genre = genre,
		valeur = valeur,
		vie = cible.vie,
		bouclier = cible.bouclier,
		statut = statut,
		tours = tours,
		par = par.id,
		origine = origine,
	})
end

local function soigner(res: { Resultat }, cible: Unite, montant: number, par: Unite, origine: any)
	if not vivant(cible) then
		return
	end
	local gagne = math.min(cible.vieMax - cible.vie, math.max(0, arrondi(montant)))
	cible.vie += gagne
	noter(res, cible, "soin", gagne, par, origine)
end

-- Retire `montant` (déjà calculé) au bouclier puis à la vie ; gère la destruction et le dernier rempart. Rend ce qui a
-- été retiré.
local function blesser(res: { Resultat }, cible: Unite, montant: number, par: Unite, origine: any): number
	if not vivant(cible) or montant <= 0 then
		return 0
	end
	local absorbe = math.min(cible.bouclier, montant)
	cible.bouclier -= absorbe
	local reste = montant - absorbe
	local vieAvant = cible.vie
	cible.vie = math.max(0, cible.vie - reste)
	noter(res, cible, "degats", absorbe + (vieAvant - cible.vie), par, origine)
	if cible.vie == 0 then
		if cible.fiche.passive.genre == "dernier_rempart" and not cible.rempart then
			cible.rempart = true
			cible.vie = math.max(1, arrondi(cible.vieMax * valeurPassive(cible)))
			noter(res, cible, "rempart", cible.vie, cible, "passive")
		else
			cible.statuts, cible.valeurs, cible.bouclier = {}, {}, 0
			noter(res, cible, "detruit", 0, par, origine)
		end
	end
	return absorbe + (vieAvant - cible.vie)
end

-- Multiplicateur des dégâts de `source` sur `cible` (statuts, passives, auras), bonus de l'effet compris.
local function multiplicateur(etat: Etat, source: Unite, cible: Unite, bonus: Reglages.Bonus?, rang: number): number
	local m = 1 + (source.valeurs.renforce or 0) - (source.valeurs.affaibli or 0)
	m += aura(etat, source.camp, "aura_attaque") - aura(etat, cible.camp, "intimidation")
	local passive = source.fiche.passive
	if passive.genre == "rage" and source.vie < source.vieMax / 2 then
		m += valeurPassive(source)
	end
	for _, u in etat.unites do
		local p = u.fiche.passive
		if
			u.camp == source.camp
			and vivant(u)
			and p.genre == "contre"
			and (u == source or p.equipe)
			and remplit(cible, p.sousVie, p.statut)
		then
			m += valeurPassive(u)
		end
	end
	if bonus and remplit(cible, bonus.sousVie, bonus.statut) then
		m += bonus.valeur * facteurRang(rang)
	end
	local recu = 1
		+ (cible.valeurs.vulnerable or 0)
		- (cible.valeurs.protege or 0)
		- aura(etat, cible.camp, "aura_defense")
	if cible.fiche.passive.genre == "reduction" then
		recu -= valeurPassive(cible)
	end
	return math.max(0.2, m) * math.max(0.2, recu)
end

-- Facteur commun à tous les dégâts des capacités : COMBAT.facteurDegats, plus la surchauffe des longues manches.
local function facteurDegats(etat: Etat): number
	local s = COMBAT.surchauffe
	return COMBAT.facteurDegats * (1 + s.parManche * math.max(0, etat.manche - s.debut + 1))
end

local function frapper(
	etat: Etat,
	res: { Resultat },
	source: Unite,
	cible: Unite,
	puissance: number,
	bonus: Reglages.Bonus?,
	rang: number,
	origine: any
)
	if not vivant(cible) then
		return
	end
	local montant = math.max(
		1,
		arrondi(puissance * facteurDegats(etat) * source.attaque * multiplicateur(etat, source, cible, bonus, rang))
	)
	local retire = blesser(res, cible, montant, source, origine)
	local p = cible.fiche.passive
	if p.genre == "epines" and retire > 0 and vivant(source) then
		blesser(res, source, arrondi(retire * valeurPassive(cible)), cible, "passive")
	end
	if source.fiche.passive.genre == "vampirisme" and retire > 0 then
		soigner(res, source, retire * valeurPassive(source), source, "passive")
	end
end

local function poserStatut(
	etat: Etat,
	res: { Resultat },
	cible: Unite,
	statut: string,
	valeur: number,
	tours: number,
	par: Unite,
	origine: any
)
	if not vivant(cible) then
		return
	end
	cible.statuts[statut] = math.max(cible.statuts[statut] or 0, tours)
	cible.valeurs[statut] = math.max(cible.valeurs[statut] or 0, valeur)
	if cible == etat.acteur then
		etat.nouveaux[statut] = true
	end
	noter(res, cible, "statut", valeur, par, origine, statut, cible.statuts[statut])
end

local function retirerStatut(res: { Resultat }, cible: Unite, statut: string, par: Unite, origine: any)
	cible.statuts[statut], cible.valeurs[statut] = nil, nil
	noter(res, cible, "fin_statut", 0, par, origine, statut)
end

local function plusBlesse(etat: Etat, camp: Camp): Unite?
	local choisi: Unite? = nil
	for _, u in etat.unites do
		if u.camp == camp and vivant(u) and (choisi == nil or u.vie / u.vieMax < choisi.vie / choisi.vieMax) then
			choisi = u
		end
	end
	return choisi
end

local function vivantsDe(etat: Etat, camp: Camp): { Unite }
	local liste = {}
	for _, u in etat.unites do
		if u.camp == camp and vivant(u) then
			table.insert(liste, u)
		end
	end
	return liste
end

local function provocateurs(etat: Etat, camp: Camp): { Unite }
	local liste = {}
	for _, u in vivantsDe(etat, camp) do
		if aStatut(u, "provocation") then
			table.insert(liste, u)
		end
	end
	return liste
end

-- Les unités sur lesquelles un effet s'applique.
local function cibles(
	etat: Etat,
	acteur: Unite,
	capacite: Reglages.Capacite,
	sur: Reglages.Sur?,
	cible: Unite?
): { Unite }
	local quoi = sur or "cible"
	if quoi == "cible" then
		if capacite.cible == "ennemis" then
			return vivantsDe(etat, adverse(acteur.camp))
		elseif capacite.cible == "allies" then
			return vivantsDe(etat, acteur.camp)
		elseif capacite.cible == "soi" then
			return { acteur }
		end
		return if cible then { cible } else {}
	elseif quoi == "soi" then
		return { acteur }
	elseif quoi == "plusBlesse" then
		local u = plusBlesse(etat, acteur.camp)
		return if u then { u } else {}
	elseif quoi == "allies" then
		return vivantsDe(etat, acteur.camp)
	elseif quoi == "ennemis" then
		return vivantsDe(etat, adverse(acteur.camp))
	end
	-- detruit : le premier allié détruit
	for _, u in etat.unites do
		if u.camp == acteur.camp and not vivant(u) then
			return { u }
		end
	end
	return {}
end

local function appliquer(
	etat: Etat,
	res: { Resultat },
	acteur: Unite,
	capacite: Reglages.Capacite,
	rang: number,
	origine: any,
	cible: Unite?
)
	local f = facteurRang(rang)
	for _, effet in capacite.effets do
		for _, u in cibles(etat, acteur, capacite, effet.sur, cible) do
			local g = effet.genre
			if g == "degats" then
				frapper(etat, res, acteur, u, (effet.puissance or 0) * f, effet.bonus, rang, origine)
			elseif g == "soin" then
				local bonus = if acteur.fiche.passive.genre == "bonus_soins" then valeurPassive(acteur) else 0
				soigner(res, u, (effet.puissance or 0) * f * acteur.attaque * (1 + bonus), acteur, origine)
			elseif g == "bouclier" and vivant(u) then
				local bonus = if acteur.fiche.passive.genre == "bonus_boucliers" then valeurPassive(acteur) else 0
				local avant = u.bouclier
				u.bouclier =
					math.min(u.vieMax, u.bouclier + arrondi((effet.puissance or 0) * f * acteur.attaque * (1 + bonus)))
				noter(res, u, "bouclier", u.bouclier - avant, acteur, origine)
			elseif g == "statut" then
				local statut = effet.statut :: Reglages.StatutId
				local valeur = (effet.valeur or 0) * f
				if statut == "brulure" or statut == "regeneration" then
					valeur = arrondi(valeur * acteur.attaque) -- points par tour
				end
				poserStatut(etat, res, u, statut, valeur, effet.tours or 1, acteur, origine)
			elseif g == "detonation" and vivant(u) and aStatut(u, "brulure") then
				local montant = arrondi((u.valeurs.brulure or 0) * u.statuts.brulure * (effet.puissance or 0) * f)
				retirerStatut(res, u, "brulure", acteur, origine)
				blesser(res, u, montant, acteur, origine)
			elseif g == "purifier" and vivant(u) then
				for statut in table.clone(u.statuts) do
					if NEGATIFS[statut] then
						retirerStatut(res, u, statut, acteur, origine)
					end
				end
			elseif g == "relever" and not vivant(u) then
				u.vie = math.max(1, arrondi(u.vieMax * (effet.puissance or 0) * f))
				noter(res, u, "releve", u.vie, acteur, origine)
			end
		end
	end
	-- Passive « statut sur coup » : la base pose aussi son statut à chaque ennemi frappé.
	local p = acteur.fiche.passive
	if origine == "base" and p.genre == "statut_sur_coup" then
		local frappes: { [string]: boolean } = {}
		for _, r in table.clone(res) do
			if r.genre == "degats" and r.par == acteur.id and not frappes[r.cible] then
				frappes[r.cible] = true
				local u = etat.parId[r.cible]
				if u.camp ~= acteur.camp then
					poserStatut(
						etat,
						res,
						u,
						p.statut :: Reglages.StatutId,
						(p.valeurStatut or 0) * facteurRang(acteur.rangs.passive),
						p.tours or 1,
						acteur,
						"passive"
					)
				end
			end
		end
	end
end

local function ordreManche(etat: Etat): { Unite }
	local ordre = vivantsDe(etat, "joueur")
	for _, u in vivantsDe(etat, "ennemi") do
		table.insert(ordre, u)
	end
	table.sort(ordre, function(a, b)
		if a.vitesse ~= b.vitesse then
			return a.vitesse > b.vitesse
		elseif a.camp ~= b.camp then
			return a.camp == "joueur"
		end
		return a.emplacement < b.emplacement
	end)
	return ordre
end

-- Décompte les statuts de l'acteur à la fin de son tour (sauf ceux posés pendant son action).
local function finirTour(etat: Etat, res: { Resultat })
	local acteur = etat.acteur
	if acteur and vivant(acteur) then
		for statut, tours in table.clone(acteur.statuts) do
			if not etat.nouveaux[statut] and statut ~= "etourdi" then
				if tours <= 1 then
					retirerStatut(res, acteur, statut, acteur, "statut")
				else
					acteur.statuts[statut] = tours - 1
					noter(res, acteur, "decompte", 0, acteur, "statut", statut, tours - 1)
				end
			end
		end
	end
	etat.attente = false
	etat.nouveaux = {}
end

--- Passe au tour suivant (nouvelle manche au besoin) et applique les effets de début de tour : recharge -1,
--- passives (régénération, soin continu), brûlure et régénération, étourdissement (le tour est alors passé et fini).
--- Rend l'acteur (nil : combat fini), ses résultats, et s'il passe. Sinon l'acteur doit jouer (`jouer`).
function MoteurCombat.debuterTour(etat: Etat): (CombattantVu?, { Resultat }, boolean)
	local res: { Resultat } = {}
	if MoteurCombat.issue(etat) then
		return nil, res, false
	end
	local acteur: Unite? = nil
	while acteur == nil do
		etat.rang += 1
		if etat.rang > #etat.ordre then
			etat.manche += 1
			if MoteurCombat.issue(etat) then
				return nil, res, false
			end
			etat.ordre, etat.rang = ordreManche(etat), 1
		end
		local u = etat.ordre[etat.rang]
		if vivant(u) then
			acteur = u
		end
	end
	local a = acteur :: Unite
	etat.acteur, etat.nouveaux = a, {}
	a.recharge = math.max(0, a.recharge - 1)
	local p = a.fiche.passive
	if p.genre == "regeneration" then
		soigner(res, a, a.vieMax * valeurPassive(a), a, "passive")
	elseif p.genre == "regeneration_equipe" then
		for _, u in vivantsDe(etat, a.camp) do
			soigner(res, u, u.vieMax * valeurPassive(a), a, "passive")
		end
	elseif p.genre == "soin_continu" then
		local u = plusBlesse(etat, a.camp)
		if u then
			soigner(res, u, a.attaque * valeurPassive(a), a, "passive")
		end
	end
	if aStatut(a, "regeneration") then
		soigner(res, a, a.valeurs.regeneration or 0, a, "statut")
	end
	if aStatut(a, "brulure") then
		blesser(res, a, a.valeurs.brulure or 0, a, "statut")
	end
	if not vivant(a) then
		finirTour(etat, res)
		return a :: any, res, true
	end
	if aStatut(a, "etourdi") then
		noter(res, a, "passe", 0, a, "statut")
		retirerStatut(res, a, "etourdi", a, "statut")
		finirTour(etat, res)
		return a :: any, res, true
	end
	etat.attente = true
	return a :: any, res, false
end

local function capaciteDe(u: Unite, choix: Choix): Reglages.Capacite
	return if choix == "base" then u.fiche.base else u.fiche.speciale
end

--- Raison du refus d'un choix du joueur (pour l'acteur courant), ou nil. Toute valeur venue du client est acceptée.
function MoteurCombat.refusChoix(etat: Etat, camp: Camp, capacite: unknown, cible: unknown): RefusChoix?
	local acteur = etat.acteur
	if not acteur or not etat.attente or acteur.camp ~= camp then
		return "pas_son_tour"
	end
	if capacite ~= "base" and capacite ~= "speciale" then
		return "capacite_invalide"
	end
	if capacite == "speciale" and acteur.recharge > 0 then
		return "recharge"
	end
	local genre = capaciteDe(acteur, capacite :: Choix).cible
	if genre == "ennemi" or genre == "allie" then
		local u = if typeof(cible) == "string" then etat.parId[cible] else nil
		if not u or not vivant(u) then
			return "cible_invalide"
		end
		local campVise = if genre == "ennemi" then adverse(acteur.camp) else acteur.camp
		if u.camp ~= campVise then
			return "cible_invalide"
		end
		if genre == "ennemi" then
			local prov = provocateurs(etat, campVise)
			if #prov > 0 and not table.find(prov, u) then
				return "cible_invalide"
			end
		end
	end
	return nil
end

--- Joue le choix (déjà validé par refusChoix) de l'acteur courant et finit son tour. Rend les résultats.
function MoteurCombat.jouer(etat: Etat, capacite: Choix, cible: string?): { Resultat }
	local acteur = etat.acteur :: Unite
	local fiche = capaciteDe(acteur, capacite)
	local res: { Resultat } = {}
	local u = if cible and (fiche.cible == "ennemi" or fiche.cible == "allie") then etat.parId[cible] else nil
	appliquer(
		etat,
		res,
		acteur,
		fiche,
		if capacite == "base" then acteur.rangs.base else acteur.rangs.speciale,
		capacite,
		u
	)
	if capacite == "speciale" then
		acteur.recharge = fiche.recharge or 0
	end
	finirTour(etat, res)
	return res
end

-- Faut-il soigner ? Un allié sous `seuil` de sa vie, ou un allié détruit si la capacité relève.
local function besoinSoin(etat: Etat, acteur: Unite, capacite: Reglages.Capacite): boolean
	for _, effet in capacite.effets do
		if effet.genre == "relever" then
			for _, u in etat.unites do
				if u.camp == acteur.camp and not vivant(u) then
					return true
				end
			end
		end
	end
	local u = plusBlesse(etat, acteur.camp)
	return u ~= nil and u.vie < u.vieMax * 0.6
end

local function soigne(capacite: Reglages.Capacite): boolean
	for _, effet in capacite.effets do
		if effet.genre == "soin" or effet.genre == "relever" then
			return true
		end
	end
	return false
end

--- Choix de l'IA pour l'acteur courant : sa spéciale dès qu'elle est prête (une spéciale de soin seulement s'il y a un
--- blessé ou un détruit), sinon sa base ; vise l'ennemi qui provoque, sinon le plus faible (vie + bouclier) ; soigne
--- ou protège l'allié le plus blessé ; renforce l'allié qui a la plus forte attaque.
function MoteurCombat.choixIA(etat: Etat): (Choix, string?)
	local acteur = etat.acteur :: Unite
	local choix: Choix = "base"
	if acteur.recharge == 0 then
		local sp = acteur.fiche.speciale
		if not soigne(sp) or besoinSoin(etat, acteur, sp) then
			choix = "speciale"
		end
	end
	local capacite = capaciteDe(acteur, choix)
	if capacite.cible == "ennemi" then
		local candidats = provocateurs(etat, adverse(acteur.camp))
		if #candidats == 0 then
			candidats = vivantsDe(etat, adverse(acteur.camp))
		end
		local choisi = candidats[1]
		for _, u in candidats do
			if u.vie + u.bouclier < choisi.vie + choisi.bouclier then
				choisi = u
			end
		end
		return choix, choisi.id
	elseif capacite.cible == "allie" then
		local protege = false
		for _, effet in capacite.effets do
			protege = protege or effet.genre == "soin" or effet.genre == "bouclier"
		end
		if protege then
			return choix, (plusBlesse(etat, acteur.camp) :: Unite).id
		end
		local choisi = acteur
		for _, u in vivantsDe(etat, acteur.camp) do
			if
				u.attaque > choisi.attaque
				or (u.attaque == choisi.attaque and u.role == "attaquant" and choisi.role ~= "attaquant")
			then
				choisi = u
			end
		end
		return choix, choisi.id
	end
	return choix, nil
end

--- Le camp de l'acteur courant (nil hors d'un tour).
function MoteurCombat.campActeur(etat: Etat): Camp?
	return if etat.acteur then etat.acteur.camp else nil
end

--- Joue tout le combat avec l'IA des deux côtés (simulation d'équilibrage). Rend l'issue, le nombre de manches et le
--- nombre d'actions jouées par camp.
function MoteurCombat.simuler(etat: Etat): (Issue, number, { joueur: number, ennemi: number })
	local actions = { joueur = 0, ennemi = 0 }
	while true do
		local acteur, _, passe = MoteurCombat.debuterTour(etat)
		if not acteur then
			break
		end
		if not passe then
			local choix, cible = MoteurCombat.choixIA(etat)
			MoteurCombat.jouer(etat, choix :: Choix, cible)
			actions[acteur.camp] += 1
		end
	end
	return MoteurCombat.issue(etat) :: Issue, math.min(etat.manche, COMBAT.mancheMax), actions
end

return MoteurCombat
