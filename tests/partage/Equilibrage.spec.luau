-- Simulation de l'ordre d'achat prévu (celui du catalogue), avec le vrai modèle de production : chaque pièce naît à sa
-- période, vaut ce que valent les améliorateurs achetés à sa naissance, et n'est payée qu'au bout du tapis.
return function()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local Reglages = require(ReplicatedStorage.Partage.Reglages)
	local Regles = require(ReplicatedStorage.Partage.Regles)

	local PAS = 0.1 -- s simulées par itération
	local MARCHE = 4 -- s au moins entre deux achats, le temps d'aller au bouton suivant

	-- Durée en secondes jusqu'au dernier achat, plus longue attente entre deux achats, achats faits.
	local function simuler(renaissances)
		local argent, temps, dernierAchat, pireAttente = 0, 0, 0, 0
		local achats = Regles.achatsDeDepart()
		local prochaine = {} -- par générateur : instant de la prochaine pièce
		local arrivees = {} -- par itération : valeur totale des pièces vendues
		local iteration, rang = 0, 2
		while rang <= #Reglages.ACHATS do
			iteration += 1
			temps = iteration * PAS
			assert(temps < 4 * 3600, "la simulation ne finit pas")
			for _, achat in Reglages.ACHATS do
				local effet = achat.effet
				if effet.genre == "generateur" and achats[achat.id] then
					local naissance = prochaine[achat.id] or temps + effet.periode
					if temps >= naissance then
						naissance += effet.periode
						local arrivee = iteration + math.ceil(Regles.dureeTrajet(achat.id) / PAS)
						local traverses = Regles.ameliorateursTraverses(achat.id, achats)
						local valeur = Regles.valeurPiece(achat.id, traverses, renaissances)
						arrivees[arrivee] = (arrivees[arrivee] or 0) + valeur
					end
					prochaine[achat.id] = naissance
				end
			end
			argent += arrivees[iteration] or 0
			arrivees[iteration] = nil
			local suivant = Reglages.ACHATS[rang]
			if temps - dernierAchat >= MARCHE and Regles.refusAchat(suivant.id, argent, achats, 1, 1) == nil then
				argent -= suivant.prix
				achats[suivant.id] = true
				pireAttente = math.max(pireAttente, temps - dernierAchat)
				dernierAchat = temps
				rang += 1
			end
		end
		return temps, pireAttente, achats
	end

	describe("Équilibrage", function()
		it("finit l'ordre d'achat prévu entre 35 et 55 minutes, prêt à renaître", function()
			local duree, pireAttente, achats = simuler(0)
			print(string.format("[Équilibrage] %.1f min, plus longue attente %.0f s", duree / 60, pireAttente))
			expect(Regles.renaissancePossible(achats)).to.equal(true)
			expect(duree >= 35 * 60 and duree <= 55 * 60).to.equal(true)
		end)

		it("va plus vite après une renaissance", function()
			local premiere, seconde = simuler(0), simuler(1)
			print(string.format("[Équilibrage] après une renaissance : %.1f min", seconde / 60))
			expect(seconde < premiere).to.equal(true)
		end)
	end)
end
