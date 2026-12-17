-- Potions (spec 2026-12-17-armes-etages) : catalogue, cadence des distributeurs, effets sur la vitesse et les dégâts.
return function()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local Reglages = require(ReplicatedStorage.Partage.Reglages)
	local ReglesPotions = require(ReplicatedStorage.Partage.ReglesPotions)

	local POTIONS = Reglages.POTIONS

	describe("Catalogue", function()
		it(
			"vend la potion de vitesse à l'étage 1 et la potion de force à l'étage 2, comme des utilitaires",
			function()
				for id, etage in { potion_vitesse = 1, potion_force = 2 } do
					local achat = Reglages.PAR_ID[id]
					expect(achat.categorie).to.equal("utilitaire")
					expect(Reglages.ETAGE_DE[id]).to.equal(etage)
					expect(ReglesPotions.potion(id)).to.be.ok()
				end
			end
		)

		it("donne +50 % de vitesse ou +50 % de dégâts, pendant 30 s, une nouvelle potion 60 s plus tard", function()
			expect(POTIONS.duree).to.equal(30)
			expect(POTIONS.delai).to.equal(60)
			local vitesse, force = ReglesPotions.potion("potion_vitesse"), ReglesPotions.potion("potion_force")
			expect(vitesse and vitesse.effet).to.equal("vitesse")
			expect(vitesse and vitesse.multiplicateur).to.equal(1.5)
			expect(force and force.effet).to.equal("degats")
			expect(force and force.multiplicateur).to.equal(1.5)
		end)

		it("ne reconnaît pas comme potion un autre achat, un inconnu ou une valeur qui n'est pas un texte", function()
			for _, id in { "cuve", "mur_gauche_etage_1", "inconnu", 12, nil, {} } do
				expect(ReglesPotions.potion(id)).never.to.be.ok()
			end
		end)
	end)

	describe("Distributeur", function()
		it("donne une potion à la première prise", function()
			expect(ReglesPotions.prisePermise(nil, 1000)).to.equal(true)
		end)

		it("refuse une nouvelle prise moins de 60 s après la précédente, l'accepte ensuite", function()
			expect(ReglesPotions.prisePermise(1000, 1000 + POTIONS.delai - 0.1)).to.equal(false)
			expect(ReglesPotions.prisePermise(1000, 1000 + POTIONS.delai)).to.equal(true)
		end)
	end)

	describe("Effets", function()
		it("multiplie la marche et la course par 1,5 sous l'effet de la potion de vitesse", function()
			expect(ReglesPotions.vitesse(Reglages.JOUEURS.vitesseMarche, 1.5)).to.equal(24)
			expect(ReglesPotions.vitesse(Reglages.JOUEURS.vitesseCourse, 1.5)).to.equal(39)
		end)

		it("multiplie les dégâts d'une arme par 1,5 sous l'effet de la potion de force", function()
			expect(ReglesPotions.degats(30, 1.5)).to.equal(45)
		end)

		it("ne change rien sans effet, et ignore un multiplicateur absurde (mauvais type, NaN, hors bornes)", function()
			for _, m in { nil, "1.5", 0 / 0, math.huge, -2, 0.5, 100 } do
				expect(ReglesPotions.vitesse(16, m)).to.equal(16)
				expect(ReglesPotions.degats(30, m)).to.equal(30)
			end
		end)
	end)
end
