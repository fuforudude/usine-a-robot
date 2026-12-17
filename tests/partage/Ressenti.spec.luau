-- Ressenti des actions (spec 2026-12-17-ressenti-ascenseur, critères 2 et 3) : règles pures du retour au clic et des
-- effets d'arme. Le rendu (tweens, sons, étincelles) est côté client et n'est pas testé ici.
return function()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local Reglages = require(ReplicatedStorage.Partage.Reglages)
	local Ressenti = require(ReplicatedStorage.Partage.Ressenti)

	local ORIGINE = Vector3.new(0, 3, 0)

	describe("Le point d'impact d'un coup", function()
		it("reste au point visé quand il est à portée", function()
			local p = Ressenti.pointImpact(ORIGINE, Vector3.new(0, 3, -5), 7)
			expect((p - Vector3.new(0, 3, -5)).Magnitude < 1e-6).to.equal(true)
		end)

		it("est ramené à la portée de l'arme quand la visée est plus loin", function()
			local p = Ressenti.pointImpact(ORIGINE, Vector3.new(0, 3, -100), 7)
			expect((p - Vector3.new(0, 3, -7)).Magnitude < 1e-6).to.equal(true)
		end)

		it("ne produit jamais de point absurde (visée NaN ou infinie, visée sur soi)", function()
			for _, visee in { Vector3.new(0 / 0, 0, 0), Vector3.new(math.huge, 0, 0), ORIGINE } do
				local p = Ressenti.pointImpact(ORIGINE, visee, 7)
				expect(p.X == p.X and p.Y == p.Y and p.Z == p.Z and p.Magnitude < math.huge).to.equal(true)
				expect((p - ORIGINE).Magnitude <= 7 + 1e-6).to.equal(true)
			end
		end)
	end)

	local function etat(achats, etages)
		return { achats = achats, etages = etages or 0 }
	end

	describe("Les achats nouveaux d'un état", function()
		it("ne signale rien au premier état reçu (chargement du jeu)", function()
			expect(#Ressenti.achatsNouveaux(nil, etat({ a = true, b = true }, 2))).to.equal(0)
		end)

		it("signale les achats ajoutés, jamais ceux déjà là", function()
			local nouveaux = Ressenti.achatsNouveaux(etat({ a = true }), etat({ a = true, b = true, c = true }))
			table.sort(nouveaux)
			expect(table.concat(nouveaux, ",")).to.equal("b,c")
			expect(#Ressenti.achatsNouveaux(etat({ a = true }), etat({ a = true }))).to.equal(0)
		end)

		it("ne signale rien quand des achats disparaissent", function()
			expect(#Ressenti.achatsNouveaux(etat({ a = true, b = true }), etat({ a = true }))).to.equal(0)
		end)

		it("signale l'achat d'un étage par l'identifiant de son bouton", function()
			local nouveaux = Ressenti.achatsNouveaux(etat({}, 0), etat({}, 1))
			expect(table.concat(nouveaux, ",")).to.equal(Reglages.ETAGES[1].id)
			expect(#Ressenti.achatsNouveaux(etat({}, 1), etat({}, 1))).to.equal(0)
		end)
	end)

	describe("Le son d'une arme", function()
		it("distingue le coup au corps à corps du tir", function()
			expect(Ressenti.sonArme({ distance = false, degats = 1, cadence = 1, portee = 1 })).to.equal("coup")
			expect(Ressenti.sonArme({ distance = true, degats = 1, cadence = 1, portee = 1 })).to.equal("tir")
		end)

		it(
			"existe pour chaque arme du catalogue dans Reglages.SONS (vide tant que World n'a pas posé l'identifiant)",
			function()
				for _, achat in Reglages.ACHATS do
					if achat.effet.genre == "arme" then
						expect(typeof(Reglages.SONS[Ressenti.sonArme(achat.effet.arme)])).to.equal("string")
					end
				end
				expect(typeof(Reglages.SONS.clic)).to.equal("string")
			end
		)
	end)

	describe("Les réglages du ressenti", function()
		it("sont bornés : un clic bref, des étincelles peu nombreuses, un recul discret", function()
			local R = Reglages.RESSENTI
			expect(R.dureeClic > 0 and R.dureeClic <= 0.5).to.equal(true)
			expect(R.etincelles >= 1 and R.etincelles <= 20).to.equal(true)
			expect(R.enfoncement > 0 and R.enfoncement <= 0.5).to.equal(true)
			expect(R.recul > 0 and R.recul <= 1).to.equal(true)
			expect(R.dureeCoup > 0 and R.dureeCoup <= 0.5).to.equal(true)
			expect(R.volume > 0 and R.volume <= 1).to.equal(true)
		end)
	end)
end
