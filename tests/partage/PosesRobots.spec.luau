-- Poses des animations de combat des robots (spec 2026-12-18-v3-combat-tour-par-tour, tâche World) : règles pures. Le
-- rendu (pièces déplacées, effets) est côté client (AnimationsRobots) et n'est pas testé ici.
return function()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local PosesRobots = require(ReplicatedStorage.Partage.PosesRobots)

	local ANIMATIONS = { "coup", "tir", "soin", "bouclier", "special" }

	local function auRepos(p)
		return math.abs(p.avance) < 1e-9
			and math.abs(p.hauteur) < 1e-9
			and math.abs(p.recul) < 1e-9
			and math.abs(p.inclinaison) < 1e-9
			and math.abs(p.geste) < 1e-9
			and math.abs(math.cos(p.tour) - 1) < 1e-9
	end

	it("chaque animation part du repos et y revient, de face", function()
		for _, nom in ANIMATIONS do
			expect(auRepos(PosesRobots.pose(nom, 0))).to.equal(true)
			expect(auRepos(PosesRobots.pose(nom, 1))).to.equal(true)
			expect(auRepos(PosesRobots.pose(nom, 0.5))).to.equal(false)
		end
	end)

	it("borne le temps et ignore une animation inconnue ou un temps invalide", function()
		expect(auRepos(PosesRobots.pose("coup", -1))).to.equal(true)
		expect(auRepos(PosesRobots.pose("coup", 3))).to.equal(true)
		expect(auRepos(PosesRobots.pose("danse", 0.5))).to.equal(true)
		expect(auRepos(PosesRobots.pose("coup", 0 / 0))).to.equal(true)
	end)

	it("reste continue : pas de saut d'une image à l'autre (60 images sur la durée)", function()
		for _, nom in ANIMATIONS do
			local avant = PosesRobots.pose(nom, 0)
			for k = 1, 60 do
				local p = PosesRobots.pose(nom, k / 60)
				for champ, valeur in p do
					expect(math.abs(valeur - avant[champ]) < 0.5).to.equal(true)
				end
				avant = p
			end
		end
	end)

	it("touche la cible pendant l'animation : le coup est au contact, le tir est parti", function()
		for _, nom in ANIMATIONS do
			local impact = PosesRobots.IMPACT[nom]
			expect(impact > 0 and impact < 1).to.equal(true)
		end
		expect(PosesRobots.pose("coup", PosesRobots.IMPACT.coup).avance >= 0.8).to.equal(true)
		expect(PosesRobots.DEPART_TIR < PosesRobots.IMPACT.tir).to.equal(true)
		-- Seul le coup quitte sa place : les autres restent sur leur emplacement.
		for _, nom in { "tir", "soin", "bouclier", "special" } do
			for k = 0, 20 do
				expect(PosesRobots.pose(nom, k / 20).avance).to.equal(0)
			end
		end
	end)
end
