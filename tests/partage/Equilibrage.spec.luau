-- Simulation d'une partie, avec la production du serveur (Chaine) : l'ordre d'achat prévu (celui du catalogue), puis de
-- mauvais ordres, qui doivent rester bornés.
return function()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local ServerScriptService = game:GetService("ServerScriptService")
	local Reglages = require(ReplicatedStorage.Partage.Reglages)
	local Regles = require(ReplicatedStorage.Partage.Regles)
	local Chaine = require(ServerScriptService.Serveur.Chaine)

	local PAS = 0.1 -- s simulées par itération
	local MARCHE = 4 -- s au moins entre deux achats, le temps d'aller au bouton suivant
	local LIMITE_MAUVAIS_ORDRE = 2 * 3600 -- s

	-- Le joueur choisit un bouton visible par `choisir(visibles, achats)` (visibles : dans l'ordre du catalogue) et épargne
	-- jusqu'à le payer. Rend la durée en secondes jusqu'au dernier achat, la plus longue attente et les achats faits.
	local function simuler(renaissances, choisir)
		local argent, temps, dernierAchat, pireAttente = 0, 0, 0, 0
		local achats = Regles.achatsDeDepart()
		local chaine = Chaine.neuve()
		local iteration, cible = 0, nil
		while not Regles.renaissancePossible(achats) do
			iteration += 1
			temps = iteration * PAS
			assert(temps < 12 * 3600, "la simulation ne finit pas en 12 h")
			local gain = Chaine.avancer(chaine, achats, renaissances, temps)
			argent += gain
			if not cible then
				local visibles = {}
				for _, achat in Reglages.ACHATS do
					if Regles.boutonVisible(achat.id, achats) then
						table.insert(visibles, achat)
					end
				end
				cible = choisir(visibles, achats)
			end
			if temps - dernierAchat >= MARCHE and Regles.refusAchat(cible.id, argent, achats, 1, 1) == nil then
				argent -= cible.prix
				achats[cible.id] = true
				pireAttente = math.max(pireAttente, temps - dernierAchat)
				dernierAchat = temps
				cible = nil
			end
		end
		return temps, pireAttente, achats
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
		return table.find(Reglages.ACHATS, achat)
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
		it("finit l'ordre d'achat prévu entre 35 et 55 minutes, prêt à renaître", function()
			local duree, pireAttente, achats = simuler(0, ordrePrevu)
			afficher("ordre prévu", duree, pireAttente)
			expect(Regles.renaissancePossible(achats)).to.equal(true)
			expect(duree >= 35 * 60 and duree <= 55 * 60).to.equal(true)
		end)

		it("va plus vite après une renaissance", function()
			local premiere = simuler(0, ordrePrevu)
			local seconde, pireAttente = simuler(1, ordrePrevu)
			afficher("après une renaissance", seconde, pireAttente)
			expect(seconde < premiere).to.equal(true)
		end)

		for nom, choisir in MAUVAIS_ORDRES do
			it(`reste borné à 2 h dans un mauvais ordre : {nom}`, function()
				local duree, pireAttente = simuler(0, choisir)
				afficher(nom, duree, pireAttente)
				expect(duree <= LIMITE_MAUVAIS_ORDRE).to.equal(true)
			end)
		end
	end)
end
