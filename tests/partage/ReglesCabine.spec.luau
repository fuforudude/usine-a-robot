-- Popup des étages et caméra fixe de la cabine (spec 2026-12-17-ressenti-ascenseur) : quels niveaux on liste, la taille du popup
-- sur tous les écrans, et une caméra qui reste à l'intérieur de la cabine.
return function()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local Disposition = require(ReplicatedStorage.Partage.Disposition)
	local MiseEnPageCombat = require(ReplicatedStorage.Partage.MiseEnPageCombat)
	local ReglesCabine = require(ReplicatedStorage.Partage.ReglesCabine)

	local ECRANS = { { 705, 280 }, { 705, 338 }, { 960, 490 }, { 1365, 768 }, { 1920, 1080 } }

	describe("niveaux listés", function()
		it("liste le rez-de-chaussée puis chaque étage acheté, sans dépasser les arrêts de la cabine", function()
			expect(table.concat(ReglesCabine.niveaux(0), ",")).to.equal("0")
			expect(table.concat(ReglesCabine.niveaux(1), ",")).to.equal("0,1")
			expect(table.concat(ReglesCabine.niveaux(2), ",")).to.equal("0,1,2")
			expect(#ReglesCabine.niveaux(50)).to.equal(#Disposition.ASCENSEUR.arrets)
			expect(#ReglesCabine.niveaux(-3)).to.equal(1)
		end)

		it("donne à un visiteur le plus haut étage montré de la parcelle", function()
			expect(ReglesCabine.etagesMontres({})).to.equal(0)
			expect(ReglesCabine.etagesMontres({ 1 })).to.equal(1)
			expect(ReglesCabine.etagesMontres({ 2, 1 })).to.equal(2)
		end)
	end)

	describe("caméra de la cabine", function()
		it("est dans la cabine, loin des parois, et regarde vers l'intérieur", function()
			local c = Disposition.ASCENSEUR.cabine
			local position, cible = ReglesCabine.camera()
			expect(math.abs(position.x) < c.x / 2 and math.abs(position.z) < c.z / 2).to.equal(true)
			expect(position.y > 0 and position.y < c.y).to.equal(true)
			expect(ReglesCabine.dedans(position)).to.equal(true)
			local distance = math.sqrt((cible.x - position.x) ^ 2 + (cible.z - position.z) ^ 2)
			expect(distance > 2).to.equal(true) -- pas collée au joueur
			expect(cible.y < position.y).to.equal(true) -- en plongée douce sur le joueur
		end)

		it("reconnaît un joueur dedans (debout au milieu) et dehors (palier, puits)", function()
			expect(ReglesCabine.dedans({ x = 0, y = 3.25, z = 0 })).to.equal(true)
			expect(ReglesCabine.dedans({ x = -5, y = 3.25, z = 0 })).to.equal(false) -- sur le palier
			expect(ReglesCabine.dedans({ x = 0, y = -4, z = 0 })).to.equal(false) -- sous la cabine
			expect(ReglesCabine.dedans({ x = 0, y = 14, z = 0 })).to.equal(false) -- sur le toit
		end)

		it("juge un joueur dans le monde par la même règle (serveur, popup et caméra)", function()
			local plancher = CFrame.new(100, 20, 50) * CFrame.Angles(0, math.pi / 2, 0) -- cabine tournée
			local function dedans(p)
				return ReglesCabine.dansLaCabine(plancher, p)
			end
			expect(dedans(plancher.Position + Vector3.new(0, 3.25, 0))).to.equal(true)
			expect(dedans(plancher:PointToWorldSpace(Vector3.new(-5, 3.25, 0)))).to.equal(false) -- sur le palier
			expect(dedans(plancher:PointToWorldSpace(Vector3.new(0, 3.25, 5)))).to.equal(false) -- à côté de la cage
			expect(dedans(Vector3.new(0 / 0, 0, 0))).to.equal(false) -- valeur absurde : jamais dedans
		end)
	end)

	describe("popup", function()
		it("tient sur tous les écrans et reste touchable du doigt", function()
			for _, e in ECRANS do
				for _, n in { 1, 3, 10, 25 } do
					local l, h = ReglesCabine.panneau(e[1], e[2], n)
					expect(l <= e[1] and h <= e[2]).to.equal(true)
					expect(l >= 200 and h >= 120).to.equal(true)
				end
			end
			expect(ReglesCabine.LIGNE >= MiseEnPageCombat.BOUTON_MIN).to.equal(true)
		end)

		it("grandit avec le nombre de niveaux puis cède la place au défilement", function()
			local _, h1 = ReglesCabine.panneau(1920, 1080, 1)
			local _, h3 = ReglesCabine.panneau(1920, 1080, 3)
			local _, h10 = ReglesCabine.panneau(1920, 1080, 10)
			local _, h30 = ReglesCabine.panneau(1920, 1080, 30)
			expect(h1 < h3 and h3 < h10).to.equal(true)
			expect(h30).to.equal(h10) -- plafonné : la liste défile
			expect(h10 <= ReglesCabine.HAUTEUR_MAX).to.equal(true)
		end)

		it("montre les trois niveaux sans défiler, même sur le plus petit écran", function()
			local _, h = ReglesCabine.panneau(705, 280, 3)
			local ul, uh = MiseEnPageCombat.interieur(340, h)
			expect(ul > 0).to.equal(true)
			local besoin = 3 * ReglesCabine.LIGNE + 2 * MiseEnPageCombat.ECART
			expect(uh >= besoin).to.equal(true)
		end)
	end)
end
