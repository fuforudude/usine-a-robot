-- Progression du tower defense (spec 2026-12-22-tower-defense) : entrée validée, gains, cartes ouvertes, records.
return function()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local ServerScriptService = game:GetService("ServerScriptService")
	local Reglages = require(ReplicatedStorage.Partage.Reglages)
	local Regles = require(ReplicatedStorage.Partage.Regles)
	local Progression = require(ServerScriptService.Serveur.ProgressionTowerDefense)

	local TD = Reglages.TOWER_DEFENSE

	local function profil(cartesFinies)
		local p = Regles.profilNeuf()
		for _, achat in Reglages.CATALOGUE do
			p.achats[achat.id] = true
		end
		p.towerDefense.cartesFinies = cartesFinies or 0
		return p
	end
	local function partie(champs)
		local p = { carte = 1, infini = false, coop = false, vagues = 15, victoire = true }
		for cle, valeur in champs or {} do
			p[cle] = valeur
		end
		return p
	end

	describe("Entrée", function()
		it("accepte de 1 à 5 robots débloqués sur une carte ouverte", function()
			local refus = Progression.refusEntree
			expect(refus(1, false, { "presse_boulons" }, Regles.profilNeuf())).never.to.be.ok()
			local cinq =
				{ "presse_boulons", "presse_engrenages", "atelier_cables", "atelier_batteries", "atelier_moteurs" }
			expect(refus(1, false, cinq, profil())).never.to.be.ok()
			expect(refus(2, false, cinq, profil(1))).never.to.be.ok()
			expect(refus(1, true, cinq, profil(1))).never.to.be.ok()
		end)

		it("refuse un robot verrouillé, une carte fermée, un infini fermé", function()
			local refus = Progression.refusEntree
			expect(refus(1, false, { "forge_dragons" }, Regles.profilNeuf())).to.equal("robot_verrouille")
			expect(refus(2, false, { "presse_boulons" }, profil())).to.equal("carte_fermee")
			expect(refus(3, true, { "presse_boulons" }, profil(1))).to.equal("carte_fermee")
			expect(refus(1, true, { "presse_boulons" }, profil())).to.equal("infini_ferme")
			expect(refus(2, true, { "presse_boulons" }, profil(1))).to.equal("infini_ferme")
		end)

		it("ignore toute demande malformée", function()
			local refus, bonne = Progression.refusEntree, { "presse_boulons" }
			for _, carte in { 0, 4, 1.5, -1, 0 / 0, math.huge, "1", {}, true } do
				expect(refus(carte, false, bonne, profil(3))).to.equal("invalide")
			end
			expect(refus(nil, false, bonne, profil(3))).to.equal("invalide")
			for _, infini in { 0, "true", {} } do
				expect(refus(1, infini, bonne, profil(3))).to.equal("invalide")
			end
			local geante = {}
			for i = 1, 1e5 do
				geante[i] = "presse_boulons"
			end
			for _, equipe in
				{
					{},
					"presse_boulons",
					12,
					{ "presse_boulons", "presse_boulons" },
					{ "inconnu" },
					{ 1 },
					{ {} },
					{ [2] = "presse_boulons" },
					{ robot = "presse_boulons" },
					{
						"presse_boulons",
						"presse_engrenages",
						"atelier_cables",
						"atelier_bras",
						"atelier_moteurs",
						"atelier_drones",
					},
					geante,
				}
			do
				expect(refus(1, false, equipe, profil(3))).to.equal("invalide")
			end
		end)
	end)

	describe("Gains", function()
		it("comptent chaque vague réussie, plus un gros bonus de victoire, et montent avec la carte", function()
			local xp0, pieces0 = Progression.gains(1, 0, false)
			expect(xp0).to.equal(0)
			expect(pieces0).to.equal(0)
			local perdue = Progression.gains(1, 15, false)
			expect(Progression.gains(1, 15, true) >= perdue * 1.5).to.equal(true)
			expect(Progression.gains(1, 7, false) > 0 and Progression.gains(1, 7, false) < perdue).to.equal(true)
			for carte = 2, #TD.cartes do
				local xp, pieces = Progression.gains(carte, 10, false)
				local xpAvant, piecesAvant = Progression.gains(carte - 1, 10, false)
				expect(xp > xpAvant and pieces > piecesAvant).to.equal(true)
			end
		end)

		it("créditent l'XP entière à chaque robot de l'équipe, et disent les niveaux gagnés", function()
			local p = profil()
			local r = Progression.crediter(p, { "presse_boulons", "atelier_cables" }, partie())
			local xp, pieces = Progression.gains(1, 15, true)
			expect(r.gains.xp).to.equal(xp)
			expect(p.combat.pieces).to.equal(pieces)
			expect(r.gains.niveaux.presse_boulons.avant).to.equal(1)
			expect(p.combat.robots.presse_boulons.niveau).to.equal(r.gains.niveaux.presse_boulons.apres)
			expect(p.combat.robots.atelier_cables.niveau).to.equal(p.combat.robots.presse_boulons.niveau)
			expect(p.combat.robots.presse_engrenages).never.to.be.ok()
		end)

		it("aucune vague : rien n'est écrit", function()
			local p = profil()
			Progression.crediter(p, { "presse_boulons" }, partie({ vagues = 0, victoire = false }))
			expect(next(p.combat.robots)).never.to.be.ok()
			expect(p.combat.pieces).to.equal(0)
			expect(p.towerDefense.cartesFinies).to.equal(0)
		end)
	end)

	describe("Cartes et records", function()
		it("une victoire ouvre la carte suivante, une seule fois ; la dernière n'en ouvre pas", function()
			local p = profil()
			expect(Progression.crediter(p, { "presse_boulons" }, partie()).carteOuverte).to.equal(2)
			expect(p.towerDefense.cartesFinies).to.equal(1)
			expect(Progression.crediter(p, { "presse_boulons" }, partie()).carteOuverte).never.to.be.ok()
			p.towerDefense.cartesFinies = 2
			expect(Progression.crediter(p, { "presse_boulons" }, partie({ carte = 3 })).carteOuverte).never.to.be.ok()
			expect(p.towerDefense.cartesFinies).to.equal(3)
			Progression.crediter(p, { "presse_boulons" }, partie())
			expect(p.towerDefense.cartesFinies).to.equal(3) -- rejouer la carte 1 ne fait rien perdre
		end)

		it("le record ne suit que l'infini en solo, et ne baisse jamais", function()
			local p = profil(1)
			local records, equipe = p.towerDefense.records, { "presse_boulons" }
			local function jouer(vagues, champs)
				local options = partie({ vagues = vagues, victoire = false, infini = true })
				for cle, valeur in champs or {} do
					options[cle] = valeur
				end
				return Progression.crediter(p, equipe, options).record
			end
			expect(jouer(20)).to.equal(true)
			expect(records.decharge).to.equal(20)
			expect(jouer(20)).to.equal(false)
			expect(jouer(12)).to.equal(false)
			expect(jouer(40, { coop = true })).to.equal(false)
			expect(jouer(15, { infini = false })).to.equal(false)
			expect(records.decharge).to.equal(20)
			expect(jouer(0, { carte = 2 })).to.equal(false)
			expect(records.ville).never.to.be.ok()
		end)
	end)
end
