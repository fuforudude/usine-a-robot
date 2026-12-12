-- Contrôles des demandes des clients : distance et fréquence.
return function()
	local ServerScriptService = game:GetService("ServerScriptService")
	local Validation = require(ServerScriptService.Serveur.Validation)

	describe("Distance", function()
		it("accepte jusqu'à la portée, refuse au-delà", function()
			expect(Validation.aPortee(Vector3.new(0, 3, 0), Vector3.new(0, 0, 0), 10)).to.equal(true)
			expect(Validation.aPortee(Vector3.new(10, 0, 0), Vector3.new(0, 0, 0), 10)).to.equal(true)
			expect(Validation.aPortee(Vector3.new(11, 0, 0), Vector3.new(0, 0, 0), 10)).to.equal(false)
		end)

		it("refuse une position invalide (NaN)", function()
			expect(Validation.aPortee(Vector3.new(0 / 0, 0, 0), Vector3.new(0, 0, 0), 10)).to.equal(false)
		end)
	end)

	describe("Présence sur un bouton", function()
		local CENTRE, TAILLE = Vector3.new(50, 0.75, 20), { x = 4, y = 0.5, z = 4 }
		local function sur(x, y, z)
			return Validation.surBouton(CENTRE + Vector3.new(x, y, z), CENTRE, TAILLE)
		end

		it("accepte un personnage debout dessus, même au bord", function()
			expect(sur(0, 3, 0)).to.equal(true)
			expect(sur(2.5, 3, -2.5)).to.equal(true)
		end)

		it("refuse à côté, loin au-dessus, en dessous, ou une position invalide", function()
			expect(sur(4, 3, 0)).to.equal(false)
			expect(sur(0, 3, -4)).to.equal(false)
			expect(sur(0, 12, 0)).to.equal(false)
			expect(sur(0, -3, 0)).to.equal(false)
			expect(sur(0 / 0, 3, 0)).to.equal(false)
			expect(sur(0, 0 / 0, 0)).to.equal(false)
		end)
	end)

	describe("Fréquence", function()
		it("accepte la première demande, puis une par délai", function()
			expect(Validation.delaiRespecte(nil, 100, 2)).to.equal(true)
			expect(Validation.delaiRespecte(100, 101.9, 2)).to.equal(false)
			expect(Validation.delaiRespecte(100, 100, 2)).to.equal(false)
			expect(Validation.delaiRespecte(100, 102, 2)).to.equal(true)
		end)
	end)
end
