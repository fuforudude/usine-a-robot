-- Simulation d'une partie, avec la production du serveur (Chaine) et le collecteur (spec 2026-12-16-collecteur-rythme) :
-- l'ordre d'achat prévu (celui du catalogue, puis chaque étage), puis de mauvais ordres, qui doivent rester bornés.
return function()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local ServerScriptService = game:GetService("ServerScriptService")
	local Reglages = require(ReplicatedStorage.Partage.Reglages)
	local Regles = require(ReplicatedStorage.Partage.Regles)
	local Chaine = require(ServerScriptService.Serveur.Chaine)

	local PAS = 0.1 -- s simulées par itération
	local MARCHE = 4 -- s au moins entre deux achats, le temps d'aller d'un bouton au suivant
	local TRAJET_PLAQUE = 6 -- s de marche entre la plaque du collecteur et un bouton du rez-de-chaussée
	local TRAJET_ETAGE = 4 -- s de plus par étage à monter (escaliers)
	local ATTENTE_MAX = 30 -- s au plus entre deux achats en jouant activement (spec, critère 4)
	local LIMITE_MAUVAIS_ORDRE = 2 * 3600 -- s

	-- Étage où se trouve le bouton : celui de l'achat, ou celui du dessous pour un bouton d'étage.
	local function etageDuBouton(id)
		local numero = Reglages.ETAGE_PAR_ID[id]
		return if numero then numero - 1 else Reglages.ETAGE_DE[id]
	end

	-- Le joueur choisit un bouton visible par `choisir(visibles, achats)` (visibles : dans l'ordre du catalogue, puis le
	-- bouton d'étage, de la forme { id, prix }) jusqu'à finir l'étage `dernier` (0 : rez-de-chaussée). Il joue
	-- activement : si son argent suffit, il va droit au bouton (MARCHE) ; sinon il va à la plaque du collecteur, la vide
	-- dès que argent + collecteur paient l'achat, puis va au bouton. Les ventes vont au collecteur, jamais à l'argent.
	-- Rend la durée en secondes jusqu'au dernier achat, la plus longue attente entre deux achats (la première comptée
	-- depuis le début de la partie), les achats faits, l'instant de l'achat de chaque étage et la liste des attentes.
	local function simuler(choisir, dernier)
		local argent, collecteur, temps, dernierAchat, pireAttente = 0, 0, 0, 0, 0
		local achats, etages = Regles.achatsDeDepart(), 0
		local chaine = Chaine.neuve()
		local iteration, cible, achatsEtages, attentes = 0, nil, {}, {}
		local arriveePlaque, achatPrevu = nil, nil
		while etages < (dernier or 0) or not Regles.etageComplet(dernier or 0, achats) do
			iteration += 1
			temps = iteration * PAS
			assert(temps < 12 * 3600, "la simulation ne finit pas en 12 h")
			collecteur += Chaine.avancer(chaine, achats, temps)
			if not cible then
				local visibles = {}
				for _, achat in Reglages.CATALOGUE do
					if Regles.boutonVisible(achat.id, achats, etages) then
						table.insert(visibles, achat)
					end
				end
				for _, etage in Reglages.ETAGES do
					if Regles.boutonVisible(etage.id, achats, etages) and dernier and dernier > 0 then
						table.insert(visibles, etage)
					end
				end
				cible = choisir(visibles, achats)
				if argent >= cible.prix then
					achatPrevu = dernierAchat + MARCHE
				else
					arriveePlaque = dernierAchat + TRAJET_PLAQUE + TRAJET_ETAGE * etageDuBouton(cible.id)
				end
			end
			if not achatPrevu and temps >= arriveePlaque and argent + collecteur >= cible.prix then
				argent, collecteur = argent + collecteur, 0
				achatPrevu = temps + TRAJET_PLAQUE + TRAJET_ETAGE * etageDuBouton(cible.id)
			end
			if achatPrevu and temps >= achatPrevu then
				assert(Regles.refusAchat(cible.id, argent, achats, etages, 1, 1) == nil, cible.id)
				argent -= cible.prix
				local numero = Reglages.ETAGE_PAR_ID[cible.id]
				if numero then
					etages = numero
					achatsEtages[numero] = temps
				else
					achats[cible.id] = true
				end
				table.insert(attentes, { id = cible.id, attente = temps - dernierAchat })
				pireAttente = math.max(pireAttente, temps - dernierAchat)
				dernierAchat = temps
				cible, arriveePlaque, achatPrevu = nil, nil, nil
			end
		end
		return temps, pireAttente, achats, achatsEtages, attentes
	end

	-- Le visible de plus petite note (le premier du catalogue en cas d'égalité).
	local function parNote(noter)
		return function(visibles, achats)
			local choisi, meilleure = nil, math.huge
			for _, achat in visibles do
				local note = noter(achat, achats)
				if note < meilleure then
					choisi, meilleure = achat, note
				end
			end
			return choisi
		end
	end

	local ordrePrevu = parNote(function(achat)
		return table.find(Reglages.CATALOGUE, achat) or 0 -- le bouton d'étage n'est visible que seul
	end)

	-- Les décors avant les machines, puis par prix croissant (signe 1) ou décroissant (signe -1).
	local function decorsDabord(signe)
		return parNote(function(achat)
			return (if achat.effet.genre == "decor" then -1e12 else 0) + signe * achat.prix
		end)
	end

	local MAUVAIS_ORDRES = {
		["décors d'abord, le moins cher"] = decorsDabord(1),
		["décors d'abord, le plus cher"] = decorsDabord(-1),
		["le plus cher d'abord"] = parNote(function(achat)
			return -achat.prix
		end),
		["le moins rentable d'abord"] = parNote(function(achat, achats)
			local apres = table.clone(achats)
			apres[achat.id] = true
			return (Regles.revenuParSeconde(apres, 0) - Regles.revenuParSeconde(achats, 0)) / achat.prix
		end),
	}

	local function afficher(nom, duree, pireAttente)
		print(string.format("[Équilibrage] %s : %.1f min, plus longue attente %.0f s", nom, duree / 60, pireAttente))
	end

	describe("Équilibrage", function()
		it(
			`en jouant activement, jamais plus de {ATTENTE_MAX} s entre deux achats, du premier bouton au dernier du dernier étage`,
			function()
				local dernier = #Reglages.ETAGES
				local duree, pireAttente, achats, achatsEtages, attentes = simuler(ordrePrevu, dernier)
				afficher(`ordre prévu, jusqu'à l'étage {dernier} complet`, duree, pireAttente)
				for numero, instant in achatsEtages do
					print(string.format("[Équilibrage] étage %d acheté à %.1f min", numero, instant / 60))
				end
				print(string.format("[Équilibrage] revenu final %.0f /s", Regles.revenuParSeconde(achats)))
				for _, a in attentes do
					if a.attente > ATTENTE_MAX then
						error(`{a.id} : {a.attente} s d'attente`)
					end
				end
				expect(pireAttente <= ATTENTE_MAX).to.equal(true)
				expect(#attentes).to.equal(#Reglages.CATALOGUE - 1 + #Reglages.ETAGES) -- tout, sauf l'achat offert
			end
		)

		it("finit le rez-de-chaussée dans l'ordre prévu, prêt pour l'étage 1", function()
			local duree, pireAttente, achats = simuler(ordrePrevu)
			afficher("ordre prévu, rez-de-chaussée", duree, pireAttente)
			expect(Regles.boutonVisible("etage_1", achats, 0)).to.equal(true)
		end)

		for nom, choisir in MAUVAIS_ORDRES do
			it(`reste borné à 2 h dans un mauvais ordre : {nom}`, function()
				local duree, pireAttente = simuler(choisir)
				afficher(nom, duree, pireAttente)
				expect(duree <= LIMITE_MAUVAIS_ORDRE).to.equal(true)
			end)
		end
	end)

	describe("Étage 1", function()
		local tousBas = {}
		for _, achat in Reglages.ACHATS do
			tousBas[achat.id] = true
		end

		-- Production d'une machine de l'étage 1 quand toutes les portes de l'étage sont achetées.
		local function production(id)
			local achats = { [id] = true }
			for _, achat in Reglages.ETAGES[1].achats do
				if achat.effet.genre == "ameliorateur" then
					achats[achat.id] = true
				end
			end
			return Regles.revenuParSeconde(achats)
		end

		local chaineRobots = Regles.revenuParSeconde(tousBas)
			- Regles.revenuParSeconde((function()
				local sans = table.clone(tousBas)
				sans.chaine_robots = nil
				return sans
			end)())

		it(
			"sa première machine produit plus que la chaîne de robots du bas, sa dernière environ 20 fois plus",
			function()
				local premiere, derniere = production("atelier_drones"), production("forge_colosses")
				print(
					string.format(
						"[Équilibrage] chaîne de robots %.0f /s ; étage 1 complet : 1re machine %.0f /s (x%.2f), dernière %.0f /s (x%.1f)",
						chaineRobots,
						premiere,
						premiere / chaineRobots,
						derniere,
						derniere / chaineRobots
					)
				)
				expect(premiere > chaineRobots).to.equal(true)
				expect(derniere / chaineRobots >= 18 and derniere / chaineRobots <= 22).to.equal(true)
			end
		)
	end)
end
