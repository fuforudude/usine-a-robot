-- Sons (spec 2026-12-17-ressenti-ascenseur) : un clic, et un son pour chaque arme du catalogue.
return function()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local Reglages = require(ReplicatedStorage.Partage.Reglages)
	local Sons = require(ReplicatedStorage.Partage.Sons)

	local function asset(id)
		return type(id) == "string" and string.match(id, "^rbxassetid://%d+$") ~= nil
	end

	it("a un clic", function()
		expect(asset(Sons.CLIC)).to.equal(true)
	end)

	it("a un son pour chaque arme du catalogue", function()
		for _, achat in Reglages.ACHATS do
			if achat.effet.genre == "arme" then
				expect(asset(Sons.ARMES[achat.id])).to.equal(true)
			end
		end
	end)
end
