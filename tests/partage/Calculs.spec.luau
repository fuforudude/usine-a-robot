-- Exemple de test TestEZ : il vérifie un module de src/partage. À remplacer par les vrais tests du jeu.
return function()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local Calculs = require(ReplicatedStorage.Partage.Calculs)

	describe("Calculs.degats", function()
		it("retire l'armure des dégâts bruts", function()
			expect(Calculs.degats(30, 10)).to.equal(20)
		end)

		it("ne rend jamais de dégâts négatifs", function()
			expect(Calculs.degats(5, 50)).to.equal(0)
		end)
	end)
end
