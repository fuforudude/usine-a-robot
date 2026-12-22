--!strict
-- Actions de QA, exécutées dans la VM du jeu (spec 2026-12-16-armes-course-portail, « Après la QA ») : lire et régler le
-- profil d'un joueur, poser une parcelle dans un état nommé, simuler une ancienne sauvegarde, tout remettre comme avant.
-- Le jeu ne les atteint que par le pont de Qa.demarrer() : une BindableFunction « PontQa » dans ServerStorage (jamais vue
-- des clients), créée seulement si RunService:IsStudio() ; en production le module ne fait rien. Pourquoi un pont : un
-- script d'execute_luau reçoit ses propres copies des modules (Parcelles.numero, Donnees.obtenir vides, leaderstats détruit
-- pour de bon). Mode d'emploi : outils/qa/LISEZMOI.md. Les annotations « any » : des outils de test, pas du jeu.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")

local Reglages = require(ReplicatedStorage.Partage.Reglages)
local Regles = require(ReplicatedStorage.Partage.Regles)
local Combats = require(script.Parent.Combats)
local Donnees = require(script.Parent.Donnees)
local Parcelles = require(script.Parent.Parcelles)
local TowerDefense = require(script.Parent.TowerDefense)
local Usine = require(script.Parent.Usine)
local ProfileStore = require(ServerScriptService.ServerPackages.ProfileStore) :: any

-- Les sauvegardes d'essai vont dans ProfileStore.Mock (en mémoire, perdues à l'arrêt du test) : le vrai DataStore n'est
-- jamais écrit. Donnees range son magasin dans une variable privée : on change ProfileStore.New le temps de rappeler
-- Donnees.demarrer(), et on garde ici l'état du basculement (ProfileStore est partagé par tous les scripts du serveur).
-- ProfileStore.QaOriginal : le vrai New, présent seulement pendant la simulation ; ProfileStore.QaMagasin : le magasin simulé.

local NOM_PONT = "PontQa"

local function echouer(message: string): never
	error(`[qa] {message}`, 0)
end

local function cleDe(joueur: any): string
	return `Joueur_{joueur.UserId}` -- la clé de Donnees.charger
end

local function joueurVise(commande: any): any
	if commande.joueur then
		return Players:FindFirstChild(commande.joueur) or echouer(`joueur introuvable : {commande.joueur}`)
	end
	return Players:GetPlayers()[1] or echouer("aucun joueur : lancer le test en jeu et attendre son arrivée")
end

local function profilDe(joueur: any): any
	return Donnees.obtenir(joueur) or echouer(`profil de {joueur.Name} pas chargé (ou module Donnees non partagé)`)
end

local function nombre(valeur: any, nom: string, entier: boolean?): number
	if typeof(valeur) ~= "number" or valeur ~= valeur or valeur < 0 or valeur == math.huge then
		echouer(`{nom} : nombre positif ou nul attendu`)
	end
	if entier and valeur % 1 ~= 0 then
		echouer(`{nom} : entier attendu`)
	end
	return valeur
end

-- Basculement vers le stockage simulé -------------------------------------------------------------------------------

local function passerSurMock(): ()
	if ProfileStore.QaOriginal then
		return
	end
	local original = ProfileStore.New
	ProfileStore.QaOriginal = original
	ProfileStore.New = function(nom, modele)
		ProfileStore.QaMagasin = original(nom, modele).Mock
		return ProfileStore.QaMagasin
	end
	Donnees.demarrer()
end

local function revenirAuReel()
	if ProfileStore.QaOriginal then
		ProfileStore.New = ProfileStore.QaOriginal
		ProfileStore.QaOriginal, ProfileStore.QaMagasin = nil, nil
		Donnees.demarrer()
	end
end

-- Attend la fin de la dernière écriture de cette clé dans le magasin simulé.
local function attendreLiberation(cle: string)
	for _ = 1, 100 do
		local profil = ProfileStore.QaMagasin:GetAsync(cle)
		if profil == nil or profil.Session == nil then
			return
		end
		task.wait(0.1)
	end
	echouer(`la session de {cle} ne se libère pas`)
end

-- Ferme la partie du joueur comme Joueurs.partir, mais garde sa parcelle.
local function fermerPartie(joueur: any)
	TowerDefense.partir(joueur)
	Combats.fermer(joueur)
	Usine.fermer(joueur)
	local scores = joueur:FindFirstChild("leaderstats")
	if scores then
		scores:Destroy()
	end
	Donnees.decharger(joueur)
end

local function ouvrirPartie(joueur: any): any
	local profil = Donnees.charger(joueur)
	if not profil then
		echouer(`chargement refusé pour {joueur.Name} (le joueur est renvoyé : voir la console)`)
	end
	Usine.ouvrir(joueur)
	return profil
end

-- Repart du stockage simulé, vide ; `ecrire(cle)` y dépose d'abord une sauvegarde, que Donnees.charger lit ensuite.
local function recharger(joueur: any, ecrire: ((string) -> ())?): any
	local cle = cleDe(joueur)
	passerSurMock()
	fermerPartie(joueur)
	attendreLiberation(cle)
	ProfileStore.QaMagasin:RemoveAsync(cle)
	if ecrire then
		ecrire(cle)
	end
	joueur:SetAttribute("QaMock", true)
	return ouvrirPartie(joueur)
end

-- Sans effet sur un joueur déjà passé en stockage simulé : son état est gardé.
local function assurerSimule(joueur: any): any
	if not (ProfileStore.QaOriginal and joueur:GetAttribute("QaMock")) then
		recharger(joueur)
	end
	return profilDe(joueur)
end

local function actualiser(joueur: any, profil: any)
	Parcelles.afficher(joueur, profil.achats, profil.etages)
	Usine.envoyerEtat(joueur)
end

-- Lecture -----------------------------------------------------------------------------------------------------------

local function lire(joueur: any): string
	local profil = profilDe(joueur)
	local achats = {}
	for _, achat in Reglages.CATALOGUE do
		if profil.achats[achat.id] then
			table.insert(achats, achat.id)
		end
	end
	local robots = {}
	for robot, p in profil.combat.robots do
		table.insert(robots, `{robot}=niv{p.niveau}+{p.xp}xp[{p.rangs.base}/{p.rangs.speciale}/{p.rangs.passive}]`)
	end
	table.sort(robots)
	local stockage = if joueur:GetAttribute("QaMock") then "SIMULE (Mock)" else "REEL"
	local combat, records = profil.combat, {}
	for carte, vague in profil.towerDefense.records do
		table.insert(records, `{carte}={vague}`)
	end
	table.sort(records)
	local lignes = {
		`joueur {joueur.Name} (UserId {joueur.UserId}), parcelle {Parcelles.numero(joueur) or "aucune"}, stockage {stockage}`,
		`version {profil.version} | argent {profil.argent} | collecteur {profil.collecteur} | etages {profil.etages}/{#Reglages.ETAGES}`,
		`achats ({#achats}/{#Reglages.CATALOGUE}) : {table.concat(achats, ", ")}`,
		`combat : etapeMax {combat.etapeMax}/{#Reglages.COMBAT.etapes}, pieces {combat.pieces}, robots {table.concat(
			robots,
			", "
		)}`,
		`tower defense : cartesFinies {profil.towerDefense.cartesFinies}/{#Reglages.TOWER_DEFENSE.cartes}, records {table.concat(
			records,
			", "
		)}`,
	}
	return table.concat(lignes, "\n")
end

-- Réglage direct des champs (l'état de départ : aucune règle d'achat n'est appliquée) -------------------------------

local function regler(joueur: any, champs: any)
	-- Tout est vérifié avant le moindre changement : un réglage refusé ne touche à rien.
	local reglages: { (any) -> () } = {}
	local function regle(f: (any) -> ())
		table.insert(reglages, f)
	end
	if champs.argent ~= nil then
		local argent = nombre(champs.argent, "argent")
		regle(function(profil)
			profil.argent = argent
		end)
	end
	if champs.collecteur ~= nil then
		local collecteur = nombre(champs.collecteur, "collecteur")
		regle(function(profil)
			profil.collecteur = collecteur
		end)
	end
	if champs.etages ~= nil then
		if nombre(champs.etages, "etages", true) > #Reglages.ETAGES then
			echouer(`etages : au plus {#Reglages.ETAGES}`)
		end
		regle(function(profil)
			profil.etages = champs.etages
		end)
	end
	if champs.cartesFinies ~= nil then -- tower defense : ouvre la carte suivante et l'infini des cartes finies
		if nombre(champs.cartesFinies, "cartesFinies", true) > #Reglages.TOWER_DEFENSE.cartes then
			echouer(`cartesFinies : au plus {#Reglages.TOWER_DEFENSE.cartes}`)
		end
		regle(function(profil)
			profil.towerDefense.cartesFinies = champs.cartesFinies
		end)
	end
	if champs.achats ~= nil then -- liste d'identifiants : remplace tous les achats (l'offert reste)
		local achats = Regles.achatsDeDepart()
		for _, id in champs.achats do
			if not Reglages.PAR_ID[id] then
				echouer(`achat inconnu : {tostring(id)}`)
			end
			achats[id] = true
		end
		regle(function(profil)
			profil.achats = achats
		end)
	end
	for cle, valeur in champs.combat or {} do
		if cle == "robots" then -- { [robot] = { niveau = 1 à 10, xp = n?, rangs = { base, speciale, passive }? } }
			local COMBAT = Reglages.COMBAT
			local lus = {}
			for robot, p in valeur do
				if not COMBAT.robots[robot] then
					echouer(`robot inconnu : {tostring(robot)}`)
				end
				local niveau = nombre(p.niveau or 1, `robots.{robot}.niveau`, true)
				if niveau < 1 or niveau > COMBAT.niveauMax then
					echouer(`robots.{robot}.niveau : de 1 à {COMBAT.niveauMax}`)
				end
				local rangs = { base = 0, speciale = 0, passive = 0 }
				for quoi, rang in p.rangs or {} do
					if
						rangs[quoi] == nil
						or nombre(rang, `robots.{robot}.rangs.{quoi}`, true) > COMBAT.amelioration.rangMax
					then
						echouer(
							`robots.{robot}.rangs.{tostring(quoi)} : base, speciale ou passive, de 0 à {COMBAT.amelioration.rangMax}`
						)
					end
					rangs[quoi] = rang
				end
				lus[robot] = { niveau = niveau, xp = nombre(p.xp or 0, `robots.{robot}.xp`), rangs = rangs }
			end
			regle(function(profil)
				for robot, p in lus do
					profil.combat.robots[robot] = p
				end
			end)
		elseif cle == "etapeMax" or cle == "pieces" then
			nombre(valeur, `combat.{cle}`, cle == "etapeMax")
			if cle == "etapeMax" and valeur > #Reglages.COMBAT.etapes then
				echouer(`combat.etapeMax : au plus {#Reglages.COMBAT.etapes}`)
			end
			regle(function(profil)
				profil.combat[cle] = valeur
			end)
		else
			echouer(`champ de combat inconnu : {tostring(cle)}`)
		end
	end
	local profil = assurerSimule(joueur)
	for _, f in reglages do
		f(profil)
	end
	actualiser(joueur, profil)
end

-- Achats par les vraies règles : Regles.refusAchat dit pourquoi, Usine.contact débite et marque l'achat ---------------

local function acheter(joueur: any, id: any, payer: boolean)
	local profil = profilDe(joueur)
	local prix = Regles.prix(id) or echouer(`achat inconnu : {tostring(id)}`)
	if payer and profil.argent < prix then
		profil.argent = prix -- seul contournement : l'argent, jamais les prérequis
	end
	local refus = Regles.refusAchat(id, profil.argent, profil.achats, profil.etages, joueur.UserId, joueur.UserId)
	if refus then
		echouer(`achat {id} refusé : {refus}`)
	end
	Usine.contact(joueur, id, joueur.UserId)
end

-- Identifiants à acheter, dans l'ordre du catalogue, jusqu'à cet étage compris (0 : rez-de-chaussée).
local function idsJusqua(etage: number): { string }
	local ids = {}
	for numero = 0, etage do
		if numero > 0 then
			table.insert(ids, Reglages.ETAGES[numero].id)
		end
		for _, achat in Reglages.catalogue(numero) do
			table.insert(ids, achat.id)
		end
	end
	return ids
end

-- Nom d'état -> nombre d'étages complets (-1 : parcelle neuve) et progression du combat.
local function lireEtat(nom: any): (number, number?)
	if nom == "neuf" then
		return -1
	elseif nom == "rez_complet" then
		return 0
	elseif nom == "tout_debloque" then
		return #Reglages.ETAGES, #Reglages.COMBAT.etapes
	end
	local numero = tonumber(string.match(tostring(nom), "^etage(%d+)_complet$"))
	if numero and numero >= 1 and numero <= #Reglages.ETAGES then
		return numero
	end
	return echouer(`état inconnu : {tostring(nom)} (neuf, rez_complet, etage1_complet, tout_debloque)`)
end

local function etat(joueur: any, nom: any, argent: any)
	local etages, etapeMax = lireEtat(nom)
	local profil = recharger(joueur)
	if etages >= 0 then
		for _, id in idsJusqua(etages) do
			if not (profil.achats[id] or (Reglages.ETAGE_PAR_ID[id] or math.huge) <= profil.etages) then -- l'offert est déjà là
				acheter(joueur, id, true)
			end
		end
		profil = profilDe(joueur)
		if etapeMax then
			profil.combat.etapeMax = etapeMax
		end
	end
	profil.argent = nombre(argent or 0, "argent")
	actualiser(joueur, profil)
end

-- Anciennes sauvegardes : la forme exacte de chaque version, lue ensuite par Donnees.charger (migration comprise) ------

local function sauvegardeDe(version: number, nomEtat: any, argent: number): any
	local etages = lireEtat(nomEtat)
	if version < 2 then
		etages = math.min(etages, 0) -- pas d'étages avant la version 2
	end
	local achats = {}
	local ids: { string } = if etages >= 0 then idsJusqua(etages) else {}
	for _, id in ids do
		if Reglages.PAR_ID[id] then
			achats[id] = true
		end
	end
	etages = math.max(etages, 0)
	local sauvegarde = { version = version, argent = argent, achats = achats, dernierDepart = 0 }
	if version == 1 then
		sauvegarde.revenu = 5 -- champs de la version 1, que la migration oublie
		sauvegarde.renaissances = 2
		return sauvegarde
	end
	sauvegarde.etages = etages
	-- Combats : forme V2 (temps réel) jusqu'à la version 3, tour par tour ensuite.
	sauvegarde.combat = if version >= 4
		then { etapeMax = 0, pieces = 0, robots = {} }
		else { niveauMax = 0, trophees = 0, pieces = 0, ameliorations = {} }
	if version >= 3 then
		sauvegarde.collecteur = 0
	end
	if version >= 5 then
		sauvegarde.towerDefense = { cartesFinies = 0, records = {} }
	end
	return sauvegarde
end

local function ancienne(joueur: any, version: any, nomEtat: any, argent: any)
	if typeof(version) ~= "number" or version % 1 ~= 0 or version < 1 or version > Reglages.DONNEES.version then
		echouer(`version : entier de 1 à {Reglages.DONNEES.version} attendu (plus récente = joueur renvoyé)`)
	end
	local sauvegarde = sauvegardeDe(version, nomEtat or "rez_complet", nombre(argent or 0, "argent"))
	local profil = recharger(joueur, function(cle)
		local session = ProfileStore.QaMagasin:StartSessionAsync(cle) or echouer("écriture de la sauvegarde refusée")
		session.Data = sauvegarde
		session:EndSession()
		attendreLiberation(cle)
	end)
	actualiser(joueur, profil)
end

-- Retour au stockage réel --------------------------------------------------------------------------------------------

local function restaurer(): string
	if not ProfileStore.QaOriginal then
		return "rien à remettre : stockage réel"
	end
	local joueurs = {}
	for _, joueur in Players:GetPlayers() do
		if Donnees.obtenir(joueur) then
			table.insert(joueurs, joueur)
			fermerPartie(joueur)
		end
	end
	for _, joueur in joueurs do
		attendreLiberation(cleDe(joueur))
		ProfileStore.QaMagasin:RemoveAsync(cleDe(joueur))
		joueur:SetAttribute("QaMock", nil)
	end
	revenirAuReel()
	for _, joueur in joueurs do
		ouvrirPartie(joueur)
	end
	return `stockage réel remis ({#joueurs} joueur(s) rechargé(s) depuis leur vraie sauvegarde)`
end

-- Commandes ----------------------------------------------------------------------------------------------------------

local ACTIONS: { [string]: (any, any) -> string } = {
	lire = function(joueur)
		return lire(joueur)
	end,
	regler = function(joueur, commande)
		regler(joueur, commande)
		return "réglé\n" .. lire(joueur)
	end,
	acheter = function(joueur, commande)
		assurerSimule(joueur)
		for _, id in commande.ids or {} do
			acheter(joueur, id, commande.payer == true)
		end
		return "acheté\n" .. lire(joueur)
	end,
	etat = function(joueur, commande)
		etat(joueur, commande.nom, commande.argent)
		return `état {commande.nom}\n` .. lire(joueur)
	end,
	ancienne = function(joueur, commande)
		ancienne(joueur, commande.version, commande.nom, commande.argent)
		return `ancienne sauvegarde version {commande.version}, relue par Donnees.charger\n` .. lire(joueur)
	end,
	restaurer = function(joueur)
		local message = restaurer()
		return message .. "\n" .. lire(joueur)
	end,
}

local Qa = {}

--- Une commande de QA (voir outils/qa/LISEZMOI.md), rend le texte à afficher ; échoue par « [qa] … » si elle est refusée.
function Qa.executer(commande: any): string
	if typeof(commande) ~= "table" then
		echouer('commande : table attendue, par exemple { action = "lire" }')
	end
	local action = ACTIONS[commande.action]
	if not action then
		local noms = {}
		for nom in ACTIONS do
			table.insert(noms, nom)
		end
		table.sort(noms)
		echouer(`action inconnue : {tostring(commande.action)} ({table.concat(noms, ", ")})`)
	end
	return action(joueurVise(commande), commande)
end

--- Crée le pont, seulement dans Studio : ServerStorage.PontQa:Invoke(commande) rend { ok, texte } (jamais d'erreur levée).
--- Hors de Studio (serveur publié) : ne fait rien, aucune action de QA n'est joignable.
function Qa.demarrer()
	if not RunService:IsStudio() then
		return
	end
	local pont = Instance.new("BindableFunction")
	pont.Name = NOM_PONT
	pont.OnInvoke = function(commande: any)
		local ok, texte = pcall(Qa.executer, commande)
		return { ok = ok, texte = tostring(texte) }
	end
	pont.Parent = ServerStorage
end

return Qa
