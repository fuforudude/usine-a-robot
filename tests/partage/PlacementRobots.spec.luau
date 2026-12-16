-- Placement visuel des robots : chute à la naissance, place sur le tapis.
return function()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local Disposition = require(ReplicatedStorage.Partage.Disposition)
	local PlacementRobots = require(ReplicatedStorage.Partage.PlacementRobots)
	local Regles = require(ReplicatedStorage.Partage.Regles)
	local Reglages = require(ReplicatedStorage.Partage.Reglages)

	local VITESSE = Reglages.TAPIS.vitesse
	local CHUTE = PlacementRobots.CHUTE

	local function piste(etage: number)
		return PlacementRobots.tracer(Disposition.chaine(etage).tapis.points, function(distance: number)
			return Disposition.pointTapis(distance, etage)
		end)
	end

	describe("chute à la naissance", function()
		it("apparaît à la sortie de sa machine, au-dessus du tapis", function()
			for _, achat in Reglages.CATALOGUE do
				if achat.effet.genre == "generateur" then
					local depart = Disposition.departTapis(achat.id)
					local distance, hauteur = PlacementRobots.position(depart, 0, VITESSE)
					expect(distance).to.equal(depart)
					expect(hauteur).to.equal(CHUTE.hauteur)
				end
			end
			expect(CHUTE.hauteur > 0).to.equal(true)
		end)

		it("tombe jusqu'au tapis, fait un petit rebond, puis reste posé", function()
			local precedente = math.huge
			for age = 0, CHUTE.duree, 0.01 do
				local _, hauteur = PlacementRobots.position(10, age, VITESSE)
				expect(hauteur <= precedente).to.equal(true) -- tombe sans remonter
				precedente = hauteur
			end
			expect(select(2, PlacementRobots.position(10, CHUTE.duree, VITESSE))).to.equal(0)
			local haut = 0
			for age = CHUTE.duree, CHUTE.duree + CHUTE.dureeRebond, 0.01 do
				local _, hauteur = PlacementRobots.position(10, age, VITESSE)
				expect(hauteur >= 0 and hauteur <= CHUTE.rebond + 1e-9).to.equal(true)
				haut = math.max(haut, hauteur)
			end
			expect(haut > CHUTE.rebond / 2).to.equal(true) -- le rebond se voit
			expect(CHUTE.rebond < CHUTE.hauteur).to.equal(true) -- et reste petit
			for _, age in { CHUTE.duree + CHUTE.dureeRebond, 2, 30 } do
				expect(select(2, PlacementRobots.position(10, age, VITESSE))).to.equal(0)
			end
		end)

		it("suit le tapis à sa vitesse pendant et après la chute ; avant sa naissance, attend en haut", function()
			for _, age in { 0.1, CHUTE.duree / 2, CHUTE.duree, 1, 7.5 } do
				expect(math.abs(PlacementRobots.position(10, age, VITESSE) - (10 + VITESSE * age)) < 1e-9).to.equal(
					true
				)
			end
			local distance, hauteur = PlacementRobots.position(10, -0.2, VITESSE) -- horloge en avance sur la naissance
			expect(distance).to.equal(10)
			expect(hauteur).to.equal(CHUTE.hauteur)
		end)

		it(
			"ne décale pas la vente : à l'instant du crédit, chaque robot est posé à la bouche de son étage",
			function()
				for _, achat in Reglages.CATALOGUE do
					if achat.effet.genre == "generateur" then
						local etage = Reglages.ETAGE_DE[achat.id]
						local trajet = Regles.dureeTrajet(achat.id)
						expect(trajet > CHUTE.duree + CHUTE.dureeRebond).to.equal(true) -- posé bien avant la vente
						local distance, hauteur =
							PlacementRobots.position(Disposition.departTapis(achat.id), trajet, VITESSE)
						expect(math.abs(distance - Disposition.distanceVente(etage)) < 1e-9).to.equal(true)
						expect(hauteur).to.equal(0)
					end
				end
			end
		)
	end)

	describe("tracé du tapis", function()
		local piste = PlacementRobots.tracer(Disposition.TAPIS.points, Disposition.pointTapis)

		it("a la longueur du tapis et sa hauteur", function()
			expect(math.abs(piste.fin - Disposition.longueurTapis()) < 1e-9).to.equal(true)
			expect(piste.y).to.equal(Disposition.pointTapis(0).y)
			expect(#piste.troncons).to.equal(#Disposition.TAPIS.points - 1)
		end)

		it(
			"donne la même place que Disposition.pointTapis puis versMonde, sur chaque parcelle, aux angles et aux bouts",
			function()
				local longueur = Disposition.longueurTapis()
				local distances = { -5, 0, 1, 6, 30, 54, 63.9, 64, 64.1, 70, 104, 104.1, 120, longueur - 0.1, longueur }
				for numero, parcelle in Disposition.PARCELLES do
					local repere = PlacementRobots.repere(parcelle.position, parcelle.lacet)
					for _, distance in distances do
						local x, z = PlacementRobots.sur(piste, repere, distance)
						local attendu = Disposition.versMonde(numero, Disposition.pointTapis(distance))
						expect(math.abs(x - attendu.x) < 1e-9).to.equal(true)
						expect(math.abs(z - attendu.z) < 1e-9).to.equal(true)
					end
				end
			end
		)

		it("donne un sens de marche unitaire qui suit le tapis (différence entre deux points voisins)", function()
			local longueur = Disposition.longueurTapis()
			for numero, parcelle in Disposition.PARCELLES do
				local repere = PlacementRobots.repere(parcelle.position, parcelle.lacet)
				for _, distance in { 0.5, 10, 63, 70, 100, 110, 150, longueur - 0.5 } do
					local _, _, wx, wz = PlacementRobots.sur(piste, repere, distance)
					expect(math.abs(wx * wx + wz * wz - 1) < 1e-9).to.equal(true)
					local a = Disposition.versMonde(numero, Disposition.pointTapis(distance - 0.2))
					local b = Disposition.versMonde(numero, Disposition.pointTapis(distance + 0.2))
					expect(math.abs(wx - (b.x - a.x) / 0.4) < 1e-6).to.equal(true)
					expect(math.abs(wz - (b.z - a.z) / 0.4) < 1e-6).to.equal(true)
				end
			end
		end)

		it("continue tout droit au-delà du bout, jusqu'à la bouche de la vente", function()
			for numero, parcelle in Disposition.PARCELLES do
				local repere = PlacementRobots.repere(parcelle.position, parcelle.lacet)
				local longueur = Disposition.longueurTapis()
				local bout = Disposition.versMonde(numero, Disposition.pointTapis(longueur))
				local _, _, wx, wz = PlacementRobots.sur(piste, repere, longueur - 1)
				local x, z, bx, bz = PlacementRobots.sur(piste, repere, Disposition.distanceVente())
				expect(math.abs(wx - bx) < 1e-9 and math.abs(wz - bz) < 1e-9).to.equal(true)
				local avance = Disposition.distanceVente() - longueur
				expect(avance > 0).to.equal(true)
				expect(math.abs(x - (bout.x + wx * avance)) < 1e-9).to.equal(true)
				expect(math.abs(z - (bout.z + wz * avance)) < 1e-9).to.equal(true)
				-- et arrive devant la vente : au même x qu'elle, dans son axe, côté tapis
				local vente = Disposition.versMonde(numero, Disposition.VENTE.position)
				expect(math.abs(x - vente.x) < 1e-9).to.equal(true)
				local versVente = (vente.z - z) * wz
				expect(versVente > 0 and versVente < 3).to.equal(true)
			end
		end)
	end)

	describe("pistes des étages", function()
		local origine = PlacementRobots.repere({ x = 0, y = 0, z = 0 }, 0)

		it("suit la longueur et la hauteur du tapis de chaque étage", function()
			for _, etage in { 0, 1 } do
				local p = piste(etage)
				expect(math.abs(p.fin - Disposition.longueurTapis(etage)) < 1e-9).to.equal(true)
				expect(p.y).to.equal(Disposition.chaine(etage).tapis.dessus)
			end
			expect(piste(1).y > piste(0).y + 15).to.equal(true) -- l'étage est bien au-dessus
		end)

		it("amène chaque robot, à distanceVente(étage), devant la bouche jaune de la vente de son étage", function()
			for _, etage in { 0, 1 } do
				local chaine = Disposition.chaine(etage)
				local x, z, _, wz = PlacementRobots.sur(piste(etage), origine, Disposition.distanceVente(etage))
				expect(math.abs(x - chaine.vente.position.x) < 1e-9).to.equal(true)
				expect(wz).to.equal(1) -- dernier tronçon vers +Z, vers la vente
				-- Le centre du robot est à une demi-longueur (1,2) de la face de la bouche : elle est à 0,2 stud de la vente.
				expect(math.abs(chaine.vente.position.z - 0.2 - 1.2 - z) < 1e-9).to.equal(true)
			end
		end)

		it("fait naître chaque générateur de l'étage sur son tapis, avant la vente", function()
			for _, achat in Reglages.catalogue(1) do
				if achat.effet.genre == "generateur" then
					local depart = Disposition.departTapis(achat.id)
					expect(depart >= 0 and depart < Disposition.distanceVente(1)).to.equal(true)
					expect(Regles.dureeTrajet(achat.id)).to.equal((Disposition.distanceVente(1) - depart) / VITESSE)
				end
			end
		end)
	end)
end
