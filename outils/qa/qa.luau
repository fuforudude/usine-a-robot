-- Prépare un état de jeu dans Studio pour la QA : lire et régler le profil d'un joueur, poser une parcelle dans un état
-- nommé, simuler une ancienne sauvegarde, tout remettre comme avant. Jamais publié : hors de src/ et de default.project.json.
-- À lancer par execute_luau, en mode Play (test en jeu), contexte serveur, après l'arrivée du joueur. Mode d'emploi :
-- outils/qa/LISEZMOI.md. Coller tout ce fichier en remplaçant seulement la ligne COMMANDE ci-dessous.
local COMMANDE = { action = "lire" }

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Reglages = require(ReplicatedStorage.Partage.Reglages)
local Regles = require(ReplicatedStorage.Partage.Regles)
local Combats = require(ServerScriptService.Serveur.Combats)
local Donnees = require(ServerScriptService.Serveur.Donnees)
local Parcelles = require(ServerScriptService.Serveur.Parcelles)
local Usine = require(ServerScriptService.Serveur.Usine)
local ProfileStore = require(ServerScriptService.ServerPackages.ProfileStore)

-- Les sauvegardes d'essai vont dans ProfileStore.Mock (en mémoire, perdues à l'arrêt du test) : le vrai DataStore n'est
-- jamais écrit. Donnees range son magasin dans une variable privée : on change ProfileStore.New le temps de rappeler
-- Donnees.demarrer(), et on garde ici l'état du basculement (ProfileStore est partagé par tous les scripts du serveur).
-- ProfileStore.QaOriginal : le vrai New, présent seulement pendant la simulation ; ProfileStore.QaMagasin : le magasin simulé.

local function echouer(message)
	error(`[qa] {message}`, 0)
end

local function cleDe(joueur)
	return `Joueur_{joueur.UserId}` -- la clé de Donnees.charger
end

local function joueurVise()
	if COMMANDE.joueur then
		return Players:FindFirstChild(COMMANDE.joueur) or echouer(`joueur introuvable : {COMMANDE.joueur}`)
	end
	return Players:GetPlayers()[1] or echouer("aucun joueur : lancer le test en jeu et attendre son arrivée")
end

local function profilDe(joueur)
	return Donnees.obtenir(joueur) or echouer(`profil de {joueur.Name} pas chargé (ou module Donnees non partagé)`)
end

local function nombre(valeur, nom, entier)
	if typeof(valeur) ~= "number" or valeur ~= valeur or valeur < 0 or valeur == math.huge then
		echouer(`{nom} : nombre positif ou nul attendu`)
	end
	if entier and valeur % 1 ~= 0 then
		echouer(`{nom} : entier attendu`)
	end
	return valeur
end

-- Basculement vers le stockage simulé -------------------------------------------------------------------------------

local function passerSurMock()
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
local function attendreLiberation(cle)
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
local function fermerPartie(joueur)
	Combats.fermer(joueur)
	Usine.fermer(joueur)
	local scores = joueur:FindFirstChild("leaderstats")
	if scores then
		scores:Destroy()
	end
	Donnees.decharger(joueur)
end

local function ouvrirPartie(joueur)
	local profil = Donnees.charger(joueur)
	if not profil then
		echouer(`chargement refusé pour {joueur.Name} (le joueur est renvoyé : voir la console)`)
	end
	Usine.ouvrir(joueur)
	return profil
end

-- Repart du stockage simulé, vide ; `ecrire(cle)` y dépose d'abord une sauvegarde, que Donnees.charger lit ensuite.
local function recharger(joueur, ecrire)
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
local function assurerSimule(joueur)
	if not (ProfileStore.QaOriginal and joueur:GetAttribute("QaMock")) then
		recharger(joueur)
	end
	return profilDe(joueur)
end

local function actualiser(joueur, profil)
	Parcelles.afficher(joueur, profil.achats, profil.etages)
	Usine.envoyerEtat(joueur)
end

-- Lecture -----------------------------------------------------------------------------------------------------------

local function lire(joueur)
	local profil = profilDe(joueur)
	local achats = {}
	for _, achat in Reglages.CATALOGUE do
		if profil.achats[achat.id] then
			table.insert(achats, achat.id)
		end
	end
	local ameliorations = {}
	for type, niveau in profil.combat.ameliorations do
		table.insert(ameliorations, `{type}={niveau}`)
	end
	table.sort(ameliorations)
	local stockage = if joueur:GetAttribute("QaMock") then "SIMULE (Mock)" else "REEL"
	local combat = profil.combat
	local lignes = {
		`joueur {joueur.Name} (UserId {joueur.UserId}), parcelle {Parcelles.numero(joueur) or "aucune"}, stockage {stockage}`,
		`version {profil.version} | argent {profil.argent} | collecteur {profil.collecteur} | etages {profil.etages}/{#Reglages.ETAGES}`,
		`achats ({#achats}/{#Reglages.CATALOGUE}) : {table.concat(achats, ", ")}`,
		`combat : niveauMax {combat.niveauMax}/{#Reglages.COMBAT.niveaux}, trophees {combat.trophees}, pieces {combat.pieces}, ameliorations {table.concat(
			ameliorations,
			", "
		)}`,
	}
	return table.concat(lignes, "\n")
end

-- Réglage direct des champs (l'état de départ : aucune règle d'achat n'est appliquée) -------------------------------

local function regler(joueur, champs)
	-- Tout est vérifié avant le moindre changement : un réglage refusé ne touche à rien.
	local reglages = {}
	local function regle(f)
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
		if cle == "ameliorations" then
			for type, niveau in valeur do
				if not Reglages.COMBAT.robots[type] then
					echouer(`type de robot inconnu : {tostring(type)}`)
				end
				nombre(niveau, `ameliorations.{type}`, true)
			end
			regle(function(profil)
				for type, niveau in valeur do
					profil.combat.ameliorations[type] = niveau
				end
			end)
		elseif cle == "niveauMax" or cle == "trophees" or cle == "pieces" then
			nombre(valeur, `combat.{cle}`, cle == "niveauMax")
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

local function acheter(joueur, id, payer)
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
local function idsJusqua(etage)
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
local function lireEtat(nom)
	if nom == "neuf" then
		return -1
	elseif nom == "rez_complet" then
		return 0
	elseif nom == "tout_debloque" then
		return #Reglages.ETAGES, #Reglages.COMBAT.niveaux
	end
	local numero = tonumber(string.match(tostring(nom), "^etage(%d+)_complet$"))
	if numero and numero >= 1 and numero <= #Reglages.ETAGES then
		return numero
	end
	return echouer(`état inconnu : {tostring(nom)} (neuf, rez_complet, etage1_complet, tout_debloque)`)
end

local function etat(joueur, nom, argent)
	local etages, niveauMax = lireEtat(nom)
	local profil = recharger(joueur)
	if etages >= 0 then
		for _, id in idsJusqua(etages) do
			if not (profil.achats[id] or (Reglages.ETAGE_PAR_ID[id] or math.huge) <= profil.etages) then -- l'offert est déjà là
				acheter(joueur, id, true)
			end
		end
		profil = profilDe(joueur)
		if niveauMax then
			profil.combat.niveauMax = niveauMax
		end
	end
	profil.argent = nombre(argent or 0, "argent")
	actualiser(joueur, profil)
end

-- Anciennes sauvegardes : la forme exacte de chaque version, lue ensuite par Donnees.charger (migration comprise) ------

local function sauvegardeDe(version, nomEtat, argent)
	local etages = lireEtat(nomEtat)
	if version < 2 then
		etages = math.min(etages, 0) -- pas d'étages avant la version 2
	end
	local achats = {}
	for _, id in if etages >= 0 then idsJusqua(etages) else {} do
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
	sauvegarde.combat = { niveauMax = 0, trophees = 0, pieces = 0, ameliorations = {} }
	if version >= 3 then
		sauvegarde.collecteur = 0
	end
	return sauvegarde
end

local function ancienne(joueur, version, nomEtat, argent)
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

local function restaurer()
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

local ACTIONS = {
	lire = function(joueur)
		return lire(joueur)
	end,
	regler = function(joueur)
		regler(joueur, COMMANDE)
		return "réglé\n" .. lire(joueur)
	end,
	acheter = function(joueur)
		assurerSimule(joueur)
		for _, id in COMMANDE.ids or {} do
			acheter(joueur, id, COMMANDE.payer == true)
		end
		return "acheté\n" .. lire(joueur)
	end,
	etat = function(joueur)
		etat(joueur, COMMANDE.nom, COMMANDE.argent)
		return `état {COMMANDE.nom}\n` .. lire(joueur)
	end,
	ancienne = function(joueur)
		ancienne(joueur, COMMANDE.version, COMMANDE.nom, COMMANDE.argent)
		return `ancienne sauvegarde version {COMMANDE.version}, relue par Donnees.charger\n` .. lire(joueur)
	end,
	restaurer = function(joueur)
		local message = restaurer()
		return message .. "\n" .. lire(joueur)
	end,
}

local action = ACTIONS[COMMANDE.action]
if not action then
	local noms = {}
	for nom in ACTIONS do
		table.insert(noms, nom)
	end
	table.sort(noms)
	echouer(`action inconnue : {tostring(COMMANDE.action)} ({table.concat(noms, ", ")})`)
end
return action(joueurVise())
