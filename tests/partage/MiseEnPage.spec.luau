-- Mise en page selon l'écran : HUD compact, place du bouton Renaissance, taille des étiquettes.
return function()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local MiseEnPage = require(ReplicatedStorage.Partage.MiseEnPage)

	describe("hud", function()
		it("est plus compact sur un petit écran (téléphone en paysage)", function()
			local petit, grand = MiseEnPage.hud(360), MiseEnPage.hud(1080)
			expect(petit.largeur < grand.largeur).to.equal(true)
			expect(petit.minHauteur < grand.minHauteur).to.equal(true)
			expect(MiseEnPage.hud(MiseEnPage.PETIT_ECRAN).largeur).to.equal(grand.largeur)
		end)
	end)

	describe("renaissance", function()
		it("reste au milieu à droite avec une souris", function()
			local a = MiseEnPage.renaissance(false)
			expect(a.ancreY).to.equal(0.5)
			expect(a.y).to.equal(0.5)
		end)

		it("passe en haut à droite au toucher, hors de la zone du saut (bas droite)", function()
			local a = MiseEnPage.renaissance(true)
			expect(a.ancreY).to.equal(0)
			expect(a.y < 0.1).to.equal(true)
			expect(a.x > 0.9).to.equal(true)
		end)
	end)

	describe("etiquette", function()
		it("a une taille en pixels bornée, quel que soit l'écran", function()
			for _, hauteur in { 240, 360, 720, 1080, 2160 } do
				local e = MiseEnPage.etiquette(hauteur, 70)
				expect(e.largeur >= 150 and e.largeur <= 220).to.equal(true)
				expect(e.hauteur).to.equal(e.largeur / 2)
			end
		end)

		it("borne la distance où l'étiquette disparaît", function()
			for _, hauteur in { 240, 360, 720, 1080, 2160 } do
				local e = MiseEnPage.etiquette(hauteur, 70)
				expect(e.distanceMax >= 30 and e.distanceMax <= 80).to.equal(true)
			end
		end)

		it(
			"ne laisse pas deux étiquettes voisines se recouvrir tant qu'elles sont affichées (hors plancher)",
			function()
				-- Écran de 2160 px : à distanceMax, deux boutons à 10 studs sont séparés d'au moins la largeur de l'étiquette.
				local hauteur, champ = 2160, 70
				local e = MiseEnPage.etiquette(hauteur, champ)
				local focale = (hauteur / 2) / math.tan(math.rad(champ) / 2)
				expect(focale * 10 / e.distanceMax >= e.largeur - 0.001).to.equal(true)
			end
		)
	end)
end
