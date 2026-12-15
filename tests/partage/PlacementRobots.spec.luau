-- Placement visuel des robots : décalage des naissances, attente quand la place est prise, place sur le tapis.
return function()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local Disposition = require(ReplicatedStorage.Partage.Disposition)
	local PlacementRobots = require(ReplicatedStorage.Partage.PlacementRobots)
	local Reglages = require(ReplicatedStorage.Partage.Reglages)

	local VITESSE = Reglages.TAPIS.vitesse
	local ESPACE = PlacementRobots.ESPACE

	local function generateurs()
		local ordre, distances = {}, {}
		for _, achat in Reglages.ACHATS do
			if achat.effet.genre == "generateur" then
				table.insert(ordre, achat.id)
				distances[achat.id] = Disposition.BATIMENTS[achat.id].distanceTapis
			end
		end
		return ordre, distances
	end

	describe("decalages", function()
		it(
			"ne bouge pas un générateur seul à sa distance et décale le second d'un générateur face à face",
			function()
				local d = PlacementRobots.decalages({ "a", "b", "c" }, { a = 54, b = 42, c = 54 }, 3)
				expect(d.a).to.equal(0)
				expect(d.b).to.equal(0)
				expect(d.c).to.equal(3)
			end
		)

		it("décale le troisième deux fois plus loin", function()
			local d = PlacementRobots.decalages({ "a", "b", "c" }, { a = 6, b = 6, c = 6 }, 3)
			expect(d.a).to.equal(0)
			expect(d.b).to.equal(3)
			expect(d.c).to.equal(6)
		end)

		it(
			"sépare les 10 générateurs réels d'au moins un espace de robot, sans en pousser un dans une porte",
			function()
				local ordre, distances = generateurs()
				local d = PlacementRobots.decalages(ordre, distances, ESPACE)
				local finales: { number } = {}
				local decales = 0
				for _, id in ordre do
					table.insert(finales, distances[id] + d[id])
					if d[id] > 0 then
						decales += 1
					end
				end
				expect(#finales).to.equal(10)
				expect(decales).to.equal(5) -- cinq paires face à face (54, 42, 30, 18, 6)
				table.sort(finales)
				for i = 2, #finales do
					expect(finales[i] - finales[i - 1] >= ESPACE - 1e-6).to.equal(true)
				end
				-- Le dernier point de naissance reste avant la première porte (aucune marque sautée).
				expect(finales[#finales] < 64).to.equal(true)
			end
		)
	end)

	describe("attente", function()
		it("est nulle quand personne n'est près", function()
			expect(PlacementRobots.attente(54, 100, {}, VITESSE)).to.equal(0)
			expect(PlacementRobots.attente(54, 100, { { distance = 6, depart = 99.9 } }, VITESSE)).to.equal(0) -- 50 studs plus loin
			expect(PlacementRobots.attente(54, 100, { { distance = 54 + ESPACE, depart = 100 } }, VITESSE)).to.equal(0) -- à un espace
		end)

		it(
			"fait attendre un robot qui naîtrait sur un autre né au même instant, jusqu'à un espace d'écart",
			function()
				local autre = { distance = 30, depart = 100 }
				local attente = PlacementRobots.attente(30, 100, { autre }, VITESSE)
				expect(attente > 0).to.equal(true)
				expect(math.abs(attente - ESPACE / VITESSE) < 1e-9).to.equal(true)
				-- Après l'attente, l'autre a avancé de l'espace : plus de conflit.
				expect(PlacementRobots.attente(30, 100 + attente, { autre }, VITESSE)).to.equal(0)
			end
		)

		it(
			"fait attendre un robot qui naîtrait devant ou derrière un autre en passage, jamais au-delà du maximum",
			function()
				local derriere = { distance = 29 - VITESSE, depart = 99 } -- à 29 studs à t = 100
				local attente = PlacementRobots.attente(30, 100, { derriere }, VITESSE)
				-- Il doit passer, puis avoir un espace d'avance : (30 + 3 - 29) / 10 = 0,4 s
				expect(math.abs(attente - 0.4) < 1e-9).to.equal(true)
				local devant = { distance = 31 - VITESSE, depart = 99 } -- à 31 studs à t = 100
				expect(math.abs(PlacementRobots.attente(30, 100, { devant }, VITESSE) - 0.2) < 1e-9).to.equal(true)
				-- Trois robots en file serrée : l'attente est plafonnée.
				local file = {}
				for rang = 0, 4 do
					table.insert(file, { distance = 30, depart = 100 - rang * 0.1 })
				end
				expect(PlacementRobots.attente(30, 100, file, VITESSE) <= PlacementRobots.ATTENTE_MAX).to.equal(true)
			end
		)

		it("compte un voisin pas encore parti à sa distance de naissance", function()
			local futur = { distance = 30, depart = 100.2 } -- attend lui-même jusqu'à 100,2
			local attente = PlacementRobots.attente(30, 100, { futur }, VITESSE)
			-- Il reste à 30 jusqu'à 100,2 puis avance : espace libre à 100,2 + 0,3.
			expect(math.abs(attente - 0.5) < 1e-9).to.equal(true)
		end)

		it(
			"ne laisse jamais deux robots à moins d'un espace après l'attente, tant que le maximum n'est pas atteint",
			function()
				local voisins = {}
				for rang = 1, 6 do
					table.insert(voisins, { distance = 30 + (rang % 3) * 1.2, depart = 100 + rang * 0.05 })
				end
				local attente = PlacementRobots.attente(30, 100, voisins, VITESSE)
				if attente < PlacementRobots.ATTENTE_MAX then
					for _, voisin in voisins do
						local place = voisin.distance + VITESSE * math.max(0, 100 + attente - voisin.depart)
						expect(math.abs(place - 30) >= ESPACE - 1e-6).to.equal(true)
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
				local distances =
					{ -5, 0, 1, 6, 30, 54, 63.9, 64, 64.1, 70, 104, 104.1, 120, longueur - 0.1, longueur, longueur + 7 }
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

		it("garde le sens du dernier tronçon au bout du tapis", function()
			local repere = PlacementRobots.repere(Disposition.PARCELLES[1].position, Disposition.PARCELLES[1].lacet)
			local _, _, avantX, avantZ = PlacementRobots.sur(piste, repere, Disposition.longueurTapis() - 1)
			local _, _, boutX, boutZ = PlacementRobots.sur(piste, repere, Disposition.longueurTapis() + 5)
			expect(math.abs(avantX - boutX) < 1e-9).to.equal(true)
			expect(math.abs(avantZ - boutZ) < 1e-9).to.equal(true)
		end)
	end)
end
