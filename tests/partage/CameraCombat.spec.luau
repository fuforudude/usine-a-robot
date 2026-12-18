-- Caméra de la lecture d'un combat : le ring entier tient à l'écran, aux formats de téléphone, de tablette et d'ordinateur, et la
-- vue passe au-dessus de l'auvent de la tribune (qui cachait le ring avec la caméra par défaut).
return function()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local CameraCombat = require(ReplicatedStorage.Partage.CameraCombat)
	local Disposition = require(ReplicatedStorage.Partage.Disposition)

	-- Fenêtres : Galaxy A06 en paysage (705 x 338), autres téléphones, tablette, ordinateur, téléphone en portrait.
	local FORMATS = {
		{ 705, 338 },
		{ 705, 280 },
		{ 874, 402 },
		{ 1024, 768 },
		{ 1366, 768 },
		{ 1920, 1080 },
		{ 2560, 1080 },
		{ 338, 705 },
	}

	describe("cadrage du ring", function()
		it("fait tenir tous les coins de la boîte à voir à l'écran, sur tous les formats", function()
			for _, f in FORMATS do
				local aspect = f[1] / f[2]
				local cadrage = CameraCombat.cadrer(aspect)
				for _, coin in CameraCombat.boite() do
					local x, y = CameraCombat.ecran(cadrage, aspect, coin)
					expect(x ~= nil and y ~= nil).to.equal(true)
					expect(math.abs(x :: number) <= CameraCombat.OCCUPATION + 1e-9).to.equal(true)
					expect(math.abs(y :: number) <= CameraCombat.OCCUPATION + 1e-9).to.equal(true)
				end
			end
		end)

		it("remplit bien l'écran en paysage (le ring n'est pas un petit point)", function()
			for _, f in { { 705, 338 }, { 1920, 1080 } } do
				local aspect = f[1] / f[2]
				local cadrage = CameraCombat.cadrer(aspect)
				local plusGrand = 0
				for _, coin in CameraCombat.boite() do
					local x, y = CameraCombat.ecran(cadrage, aspect, coin)
					plusGrand = math.max(plusGrand, math.abs(x :: number), math.abs(y :: number))
				end
				expect(plusGrand >= 0.75).to.equal(true) -- la boîte occupe au moins les trois quarts de la demi-largeur ou hauteur
			end
		end)

		it("recule quand l'écran est plus étroit, sans jamais s'arrêter au bord de la recherche", function()
			local large = CameraCombat.cadrer(2.1)
			local etroit = CameraCombat.cadrer(0.48)
			expect(math.abs(etroit.position.z) > math.abs(large.position.z)).to.equal(true)
			expect(etroit.position.y > large.position.y).to.equal(true)
			expect(math.abs(etroit.position.z) < 200).to.equal(true)
		end)

		it("regarde le ring depuis la tribune, le long de la ligne de visée de ARENE.camera", function()
			local vue = Disposition.ARENE.camera
			local c = CameraCombat.cadrer(705 / 338)
			expect(c.position.x).to.equal(0)
			expect(c.position.z < Disposition.ARENE.joueurs[1].z).to.equal(true)
			expect(c.position.y > c.cible.y).to.equal(true)
			expect(c.cible.x == vue.cible.x and c.cible.y == vue.cible.y and c.cible.z == vue.cible.z).to.equal(true)
			-- même direction que la caméra de World (produit en croix nul dans le plan YZ)
			local d1 = { y = c.position.y - c.cible.y, z = c.position.z - c.cible.z }
			local d2 = { y = vue.position.y - vue.cible.y, z = vue.position.z - vue.cible.z }
			expect(math.abs(d1.y * d2.z - d1.z * d2.y) < 1e-6).to.equal(true)
		end)

		it("couvre les robots à l'échelle de l'arène, le boss au double, et leur barre de vie", function()
			local arene = Disposition.ARENE
			local plusHaut, zMax, xMax = 0, -math.huge, 0
			for _, coin in CameraCombat.boite() do
				plusHaut, zMax, xMax = math.max(plusHaut, coin.y), math.max(zMax, coin.z), math.max(xMax, coin.x)
			end
			expect(plusHaut >= 2.4 * arene.echelle * 2 + 1).to.equal(true)
			expect(zMax >= arene.ennemis[1].z + 2.4 * arene.echelle).to.equal(true) -- l'arrière du boss
			expect(xMax >= arene.ennemis[2].x + 1.2 * arene.echelle).to.equal(true)
		end)

		it("supporte un rapport absurde sans planter", function()
			for _, a in { 0, -3, 1e9, 0 / 0 } do
				local c = CameraCombat.cadrer(a)
				expect(c.position.y == c.position.y and c.position.z == c.position.z).to.equal(true)
			end
		end)
	end)

	describe("auvent de la tribune", function()
		-- Géométrie de outils/monde/Arenes.luau : auvent à pont + 10,3 (0,6 d'épaisseur), pont = tribune.position.y - 3,
		-- sur largeur + 4 et profondeur + 2 autour de la tribune. Si World la change, ce test le dit.
		it("n'est jamais entre la caméra et un coin du ring", function()
			local tr = Disposition.ARENE.tribune
			local dessus = tr.position.y - 3 + 10.3 + 0.3 + CameraCombat.AUVENT_MARGE
			local demiX, demiZ = tr.taille.x / 2 + 2, tr.taille.z / 2 + 1
			for _, f in FORMATS do
				-- Le portrait n'est pas un format du jeu (paysage imposé) : le bas du ring y reste sous l'auvent.
				local cadrage = CameraCombat.cadrer(f[1] / f[2])
				for _, coin in if f[1] >= f[2] then CameraCombat.boite() else {} do
					for k = 0, 40 do
						local t = k / 40
						local x = cadrage.position.x + (coin.x - cadrage.position.x) * t
						local y = cadrage.position.y + (coin.y - cadrage.position.y) * t
						local z = cadrage.position.z + (coin.z - cadrage.position.z) * t
						local sous = math.abs(x - tr.position.x) <= demiX and math.abs(z - tr.position.z) <= demiZ
						if sous then
							expect(y >= dessus).to.equal(true)
						end
					end
				end
			end
		end)
	end)
end
