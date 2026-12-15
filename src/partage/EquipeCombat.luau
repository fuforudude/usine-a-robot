--!strict
-- Choix d'une équipe et d'un niveau avant un combat, et lignes de l'écran d'amélioration : fonctions pures (aucun accès à
-- Roblox), que l'interface (src/client/Interface/ChoixCombat, Ameliorations) affiche. Le serveur revalide tout
-- (ReglesCombat.refusLancement) : ici on ne fait que guider le joueur vers une demande acceptée.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Reglages = require(ReplicatedStorage.Partage.Reglages)
local Regles = require(ReplicatedStorage.Partage.Regles)
local ReglesCombat = require(ReplicatedStorage.Partage.ReglesCombat)

local COMBAT = Reglages.COMBAT

-- Les places de l'équipe, dans l'ordre (J1, J2, J3). "" = place vide. `actif` : la place que le prochain robot touché
-- remplit. Une équipe n'est jamais modifiée : chaque fonction en rend une nouvelle.
export type Equipe = { types: { string }, actif: number }
export type Niveau = { niveau: number, gagne: boolean, boss: boolean }
export type Ennemis = { type: string, nombre: number, boss: boolean }
export type Apercu = { premiere: boolean, gains: ReglesCombat.Gains }
export type LigneAmelioration = {
	type: string,
	niveau: number, -- niveau d'amélioration actuel
	cout: number, -- pièces de combat pour le niveau suivant
	assez: boolean, -- le joueur a au moins `cout` pièces
	avant: Reglages.Statistiques,
	apres: Reglages.Statistiques,
}

local VIDE = ""

local EquipeCombat = {}

--- Les types de robots qui combattent, du plus faible au plus fort (ordre d'achat du catalogue de l'immeuble).
function EquipeCombat.ordre(): { string }
	local ordre: { string } = {}
	for _, achat in Reglages.CATALOGUE do
		if COMBAT.robots[achat.id] then
			table.insert(ordre, achat.id)
		end
	end
	return ordre
end

--- Les types débloqués (machine achetée), du plus faible au plus fort.
function EquipeCombat.debloques(achats: Regles.Achats): { string }
	local liste: { string } = {}
	for _, id in EquipeCombat.ordre() do
		if ReglesCombat.debloque(id, achats) then
			table.insert(liste, id)
		end
	end
	return liste
end

--- Équipe sans robot, première place active.
function EquipeCombat.vide(): Equipe
	local types: { string } = {}
	for rang = 1, COMBAT.equipe do
		types[rang] = VIDE
	end
	return { types = types, actif = 1 }
end

--- Équipe suggérée : le robot débloqué le plus fort, à toutes les places (c'est presque toujours la meilleure, les doublons
--- étant permis). Vide si rien n'est débloqué.
function EquipeCombat.meilleure(achats: Regles.Achats): Equipe
	local equipe = EquipeCombat.vide()
	local liste = EquipeCombat.debloques(achats)
	local fort = liste[#liste]
	if fort then
		for rang = 1, COMBAT.equipe do
			equipe.types[rang] = fort
		end
	end
	return equipe
end

local function copie(equipe: Equipe): Equipe
	return { types = table.clone(equipe.types), actif = equipe.actif }
end

local function premiereVide(equipe: Equipe): number?
	for rang = 1, COMBAT.equipe do
		if equipe.types[rang] == VIDE then
			return rang
		end
	end
	return nil
end

--- Toucher une place : si elle est déjà la place active et pleine, elle se vide ; sinon elle devient la place active.
function EquipeCombat.toucherPlace(equipe: Equipe, rang: number): Equipe
	if rang < 1 or rang > COMBAT.equipe or rang % 1 ~= 0 then
		return equipe
	end
	local neuve = copie(equipe)
	if neuve.actif == rang and neuve.types[rang] ~= VIDE then
		neuve.types[rang] = VIDE
	end
	neuve.actif = rang
	return neuve
end

--- Toucher un robot : il prend la place active, puis la place active passe à la première place vide ou, l'équipe étant
--- pleine, à la place suivante (en boucle : trois clics sur un robot remplissent ou remplacent les trois places). Le même
--- robot peut occuper plusieurs places.
function EquipeCombat.choisir(equipe: Equipe, type: string): Equipe
	local neuve = copie(equipe)
	neuve.types[neuve.actif] = type
	neuve.actif = premiereVide(neuve) or (neuve.actif % COMBAT.equipe) + 1
	return neuve
end

--- Toutes les places sont remplies ?
function EquipeCombat.complete(equipe: Equipe): boolean
	return premiereVide(equipe) == nil
end

--- Vide toute place dont le robot n'est pas (ou plus) débloqué : l'état du serveur a pu changer entre deux ouvertures.
function EquipeCombat.valider(equipe: Equipe, achats: Regles.Achats): Equipe
	local neuve = copie(equipe)
	for rang = 1, COMBAT.equipe do
		if neuve.types[rang] ~= VIDE and not ReglesCombat.debloque(neuve.types[rang], achats) then
			neuve.types[rang] = VIDE
		end
	end
	neuve.actif = premiereVide(neuve) or math.clamp(neuve.actif, 1, COMBAT.equipe)
	return neuve
end

--- Combien de places portent ce type ? (pastille « ×2 » sur la carte du robot)
function EquipeCombat.compter(equipe: Equipe, type: string): number
	local n = 0
	for _, t in equipe.types do
		if t == type then
			n += 1
		end
	end
	return n
end

--- Niveaux que le joueur peut lancer : de 1 au prochain à gagner (ReglesCombat.niveauJouable), chacun gagné ou non, boss signalé.
function EquipeCombat.niveaux(combat: Regles.Combat): { Niveau }
	local liste: { Niveau } = {}
	for niveau = 1, ReglesCombat.niveauJouable(combat) do
		table.insert(
			liste,
			{ niveau = niveau, gagne = niveau <= combat.niveauMax, boss = EquipeCombat.estBoss(niveau) }
		)
	end
	return liste
end

--- Le niveau a-t-il un boss (les niveaux 5 et 10 aujourd'hui, selon Reglages.COMBAT.niveaux) ?
function EquipeCombat.estBoss(niveau: number): boolean
	local regle = COMBAT.niveaux[niveau]
	if not regle then
		return false
	end
	for _, ennemi in regle.ennemis do
		if ennemi.boss then
			return true
		end
	end
	return false
end

--- Niveau proposé à l'ouverture : le prochain à gagner.
function EquipeCombat.niveauParDefaut(combat: Regles.Combat): number
	return ReglesCombat.niveauJouable(combat)
end

--- Niveau voisin (delta = -1 ou 1), borné entre 1 et le niveau jouable ; un niveau hors bornes est ramené dedans.
function EquipeCombat.deplacerNiveau(niveau: number, delta: number, combat: Regles.Combat): number
	return math.clamp(niveau + delta, 1, math.max(1, ReglesCombat.niveauJouable(combat)))
end

--- Ennemis d'un niveau, regroupés par type et par boss (« 3 presses à boulons »), dans l'ordre du niveau.
function EquipeCombat.ennemis(niveau: number): { Ennemis }
	local groupes: { Ennemis } = {}
	local regle = COMBAT.niveaux[niveau]
	if not regle then
		return groupes
	end
	for _, ennemi in regle.ennemis do
		local trouve: Ennemis? = nil
		for _, groupe in groupes do
			if groupe.type == ennemi.type and groupe.boss == ennemi.boss then
				trouve = groupe
			end
		end
		if trouve then
			trouve.nombre += 1
		else
			table.insert(groupes, { type = ennemi.type, nombre = 1, boss = ennemi.boss })
		end
	end
	return groupes
end

--- Ce que rapporterait une victoire à ce niveau : première victoire (argent, trophées, pièces) ou seulement des pièces.
function EquipeCombat.apercu(niveau: number, combat: Regles.Combat, revenu: number): Apercu
	local premiere = niveau > combat.niveauMax
	return { premiere = premiere, gains = ReglesCombat.gains(niveau, premiere, revenu) }
end

--- La demande serait-elle acceptée par le serveur ? (équipe pleine, robots débloqués, niveau jouable)
function EquipeCombat.peutLancer(equipe: Equipe, niveau: number, achats: Regles.Achats, combat: Regles.Combat): boolean
	if not EquipeCombat.complete(equipe) then
		return false
	end
	return ReglesCombat.refusLancement(equipe.types, niveau, achats, combat) == nil
end

--- Statistiques d'un type avec ses améliorations (nil pour un type sans statistiques).
function EquipeCombat.statistiques(type: string, combat: Regles.Combat): Reglages.Statistiques?
	return ReglesCombat.statistiques(type, combat.ameliorations[type] or 0)
end

--- Ligne de l'écran d'amélioration : niveau, coût du suivant, statistiques avant et après. nil pour un type inconnu.
function EquipeCombat.ligneAmelioration(type: string, combat: Regles.Combat): LigneAmelioration?
	local niveau = combat.ameliorations[type] or 0
	local avant = ReglesCombat.statistiques(type, niveau)
	local apres = ReglesCombat.statistiques(type, niveau + 1)
	if not (avant and apres) then
		return nil
	end
	local cout = ReglesCombat.coutAmelioration(niveau)
	return { type = type, niveau = niveau, cout = cout, assez = combat.pieces >= cout, avant = avant, apres = apres }
end

--- Lignes de l'écran d'amélioration : un type débloqué par ligne, du plus fort au plus faible.
function EquipeCombat.lignesAmelioration(achats: Regles.Achats, combat: Regles.Combat): { LigneAmelioration }
	local lignes: { LigneAmelioration } = {}
	local liste = EquipeCombat.debloques(achats)
	for rang = #liste, 1, -1 do
		local ligne = EquipeCombat.ligneAmelioration(liste[rang], combat)
		if ligne then
			table.insert(lignes, ligne)
		end
	end
	return lignes
end

--- Combat par défaut d'un état sans la partie combat (ne devrait pas arriver : le contrat l'envoie toujours).
function EquipeCombat.combatDe(brut: unknown): Regles.Combat
	local vide: Regles.Combat = { niveauMax = 0, trophees = 0, pieces = 0, ameliorations = {} }
	if typeof(brut) ~= "table" then
		return vide
	end
	local c = brut :: { [string]: unknown }
	local function nombre(valeur: unknown): number
		return if typeof(valeur) == "number" and valeur == valeur then valeur else 0
	end
	local ameliorations: { [string]: number } = {}
	if typeof(c.ameliorations) == "table" then
		for type, niveau in c.ameliorations :: { [unknown]: unknown } do
			if typeof(type) == "string" and typeof(niveau) == "number" then
				ameliorations[type] = niveau
			end
		end
	end
	return {
		niveauMax = nombre(c.niveauMax),
		trophees = nombre(c.trophees),
		pieces = nombre(c.pieces),
		ameliorations = ameliorations,
	}
end

return EquipeCombat
