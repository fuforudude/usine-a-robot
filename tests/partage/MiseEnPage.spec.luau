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

	describe("tactile", function()
		it("suit la dernière vraie entrée : toucher oui, souris, clavier et manette non", function()
			for _, avant in { true, false } do
				expect(MiseEnPage.tactile("Touch", avant)).to.equal(true)
				for _, autre in { "MouseMovement", "MouseButton1", "MouseWheel", "Keyboard", "Gamepad1", "Gamepad4" } do
					expect(MiseEnPage.tactile(autre, avant)).to.equal(false)
				end
			end
		end)

		it("garde la valeur précédente pour une entrée qui n'en est pas une (Focus, None…)", function()
			for _, autre in { "Focus", "None", "TextInput", "Accelerometer", "InputMethod" } do
				expect(MiseEnPage.tactile(autre, true)).to.equal(true)
				expect(MiseEnPage.tactile(autre, false)).to.equal(false)
			end
		end)
	end)

	describe("etiquette", function()
		local HAUTEURS = { 240, 360, 480, 600, 720, 900, 1080, 1440, 2160 }
		local CHAMPS = { 20, 30, 40, 55, 70, 90 }

		it("a une taille en pixels bornée, quel que soit l'écran", function()
			for _, hauteur in HAUTEURS do
				local e = MiseEnPage.etiquette(hauteur, 70)
				expect(e.largeur >= 150 and e.largeur <= 220).to.equal(true)
				expect(e.hauteur).to.equal(e.largeur / 2)
			end
		end)

		it("borne la distance où l'étiquette disparaît, au moins 45 studs", function()
			expect(MiseEnPage.DISTANCE_MIN).to.equal(45)
			for _, hauteur in HAUTEURS do
				for _, champ in CHAMPS do
					local d = MiseEnPage.etiquette(hauteur, champ).distanceMax
					expect(d >= MiseEnPage.DISTANCE_MIN and d <= MiseEnPage.DISTANCE_MAX).to.equal(true)
				end
			end
		end)

		it("ne baisse pas la distance quand l'écran grandit", function()
			for _, champ in CHAMPS do
				local avant = 0
				for hauteur = 200, 2400, 10 do
					local d = MiseEnPage.etiquette(hauteur, champ).distanceMax
					expect(d >= avant - 1e-9).to.equal(true)
					avant = d
				end
			end
		end)

		it("augmente la distance quand le champ de vision se resserre", function()
			for _, hauteur in HAUTEURS do
				local avant = 0
				for champ = 90, 20, -5 do
					local d = MiseEnPage.etiquette(hauteur, champ).distanceMax
					expect(d >= avant - 1e-9).to.equal(true)
					avant = d
				end
			end
			-- La monotonie ne doit pas être celle d'une valeur constante.
			expect(MiseEnPage.etiquette(1080, 20).distanceMax > MiseEnPage.etiquette(1080, 90).distanceMax).to.equal(
				true
			)
			expect(MiseEnPage.etiquette(2160, 70).distanceMax > MiseEnPage.etiquette(240, 70).distanceMax).to.equal(
				true
			)
		end)

		it("ne laisse pas deux étiquettes voisines se recouvrir quand les bornes ne jouent pas", function()
			local actifs, plancher = 0, 0
			for _, hauteur in HAUTEURS do
				for _, champ in CHAMPS do
					local e = MiseEnPage.etiquette(hauteur, champ)
					local focale = (hauteur / 2) / math.tan(math.rad(champ) / 2)
					local ecartPixels = focale * MiseEnPage.ECART_BOUTONS / e.distanceMax
					if e.distanceMax > MiseEnPage.DISTANCE_MIN and e.distanceMax < MiseEnPage.DISTANCE_MAX then
						actifs += 1
						expect(ecartPixels >= e.largeur - 1e-6).to.equal(true)
					elseif e.distanceMax == MiseEnPage.DISTANCE_MIN then
						plancher += 1 -- compromis accepté : léger chevauchement possible avant 45 studs
					end
				end
			end
			-- Garde-fou : le test doit réellement exercer les cas où la distance vient du calcul.
			expect(actifs > 0).to.equal(true)
			expect(plancher > 0).to.equal(true)
		end)

		it("suppose un écart entre boutons que la parcelle respecte", function()
			local Disposition = require(ReplicatedStorage.Partage.Disposition)
			local plusPetit = math.huge
			for idA, a in Disposition.BOUTONS do
				for idB, b in Disposition.BOUTONS do
					if idA < idB then
						local dx, dz = a.position.x - b.position.x, a.position.z - b.position.z
						plusPetit = math.min(plusPetit, math.sqrt(dx * dx + dz * dz))
					end
				end
			end
			expect(MiseEnPage.ECART_BOUTONS <= plusPetit + 1e-6).to.equal(true)
		end)
	end)
end
