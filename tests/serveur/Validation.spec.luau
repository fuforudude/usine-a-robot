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

	describe("Fréquence", function()
		it("accepte la première demande, puis une par délai", function()
			expect(Validation.delaiRespecte(nil, 100, 2)).to.equal(true)
			expect(Validation.delaiRespecte(100, 101.9, 2)).to.equal(false)
			expect(Validation.delaiRespecte(100, 100, 2)).to.equal(false)
			expect(Validation.delaiRespecte(100, 102, 2)).to.equal(true)
		end)
	end)
end
