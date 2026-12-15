-- Simulation d'une partie, avec la production du serveur (Chaine) : l'ordre d'achat prévu (celui du catalogue), puis de
-- mauvais ordres, qui doivent rester bornés ; puis l'étage 1 (spec 2026-12-15-etages).
return function()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local ServerScriptService = game:GetService("ServerScriptService")
	local Reglages = require(ReplicatedStorage.Partage.Reglages)
	local Regles = require(ReplicatedStorage.Partage.Regles)
	local Chaine = require(ServerScriptService.Serveur.Chaine)

	local PAS = 0.1 -- s simulées par itération
	local MARCHE = 4 -- s au moins entre deux achats, le temps d'aller au bouton suivant
	local LIMITE_MAUVAIS_ORDRE = 2 * 3600 -- s

	-- Le joueur choisit un bouton visible par `choisir(visibles, achats)` (visibles : dans l'ordre du catalogue, puis le
	-- bouton d'étage, de la forme { id, prix }) et épargne jusqu'à le payer, jusqu'à finir l'étage `dernier` (0 :
	-- rez-de-chaussée). Rend la durée en secondes jusqu'au dernier achat, la plus longue attente, les achats faits et
	-- l'instant de l'achat de l'étage 1 (nil s'il n'a pas eu lieu).
	local function simuler(choisir, dernier)
		local argent, temps, dernierAchat, pireAttente = 0, 0, 0, 0
		local achats, etages = Regles.achatsDeDepart(), 0
		local chaine = Chaine.neuve()
		local iteration, cible, achatEtage = 0, nil, nil
		while etages < (dernier or 0) or not Regles.etageComplet(dernier or 0, achats) do
			iteration += 1
			temps = iteration * PAS
			assert(temps < 12 * 3600, "la simulation ne finit pas en 12 h")
			local gain = Chaine.avancer(chaine, achats, temps)
			argent += gain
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
			end
			local refus = Regles.refusAchat(cible.id, argent, achats, etages, 1, 1)
			if temps - dernierAchat >= MARCHE and refus == nil then
				argent -= cible.prix
				if Reglages.ETAGE_PAR_ID[cible.id] then
					etages = Reglages.ETAGE_PAR_ID[cible.id]
					achatEtage = achatEtage or temps
				else
					achats[cible.id] = true
				end
				pireAttente = math.max(pireAttente, temps - dernierAchat)
				dernierAchat = temps
				cible = nil
			end
		end
		return temps, pireAttente, achats, achatEtage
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
		it("finit le rez-de-chaussée dans l'ordre prévu entre 35 et 55 minutes, prêt pour l'étage 1", function()
			local duree, pireAttente, achats = simuler(ordrePrevu)
			afficher("ordre prévu", duree, pireAttente)
			expect(Regles.boutonVisible("etage_1", achats, 0)).to.equal(true)
			expect(duree >= 35 * 60 and duree <= 55 * 60).to.equal(true)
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
		local revenuBas = Regles.revenuParSeconde(tousBas)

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

		it("coûte environ 10 minutes du revenu d'un rez-de-chaussée complet (entre 9 et 11)", function()
			local minutes = Reglages.ETAGES[1].prix / revenuBas / 60
			print(
				string.format(
					"[Équilibrage] étage 1 : %.1f min de revenu du bas complet (%.0f /s)",
					minutes,
					revenuBas
				)
			)
			expect(minutes >= 9 and minutes <= 11).to.equal(true)
		end)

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

		it("se finit, dans l'ordre prévu, entre 30 et 50 minutes après son achat", function()
			local duree, pireAttente, achats, achatEtage = simuler(ordrePrevu, 1)
			afficher("étage 1, depuis son achat", duree - achatEtage, pireAttente)
			print(
				string.format(
					"[Équilibrage] étage 1 acheté à %.1f min, revenu final %.0f /s",
					achatEtage / 60,
					Regles.revenuParSeconde(achats)
				)
			)
			expect(Regles.etageComplet(1, achats)).to.equal(true)
			expect(duree - achatEtage >= 30 * 60 and duree - achatEtage <= 50 * 60).to.equal(true)
		end)
	end)
end
