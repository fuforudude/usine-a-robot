-- Placement visuel des robots : lots à pleine production, place sur le tapis.
return function()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local Disposition = require(ReplicatedStorage.Partage.Disposition)
	local PlacementRobots = require(ReplicatedStorage.Partage.PlacementRobots)
	local Regles = require(ReplicatedStorage.Partage.Regles)
	local Reglages = require(ReplicatedStorage.Partage.Reglages)

	local VITESSE = Reglages.TAPIS.vitesse
	local ESPACE = PlacementRobots.ESPACE

	local function generateurs(): { string }
		local ids = {}
		for _, achat in Reglages.ACHATS do
			if achat.effet.genre == "generateur" then
				table.insert(ids, achat.id)
			end
		end
		return ids
	end

	describe("lot", function()
		it("laisse un robot paraître seul quand personne n'est à moins d'un espace", function()
			expect(PlacementRobots.lot(54, 100, {}, VITESSE)).to.equal(nil)
			expect(PlacementRobots.lot(54, 100, { { distance = 6, depart = 99.9 } }, VITESSE)).to.equal(nil)
			expect(PlacementRobots.lot(54, 100, { { distance = 54 + ESPACE, depart = 100 } }, VITESSE)).to.equal(nil)
			expect(PlacementRobots.lot(54, 100, { { distance = 54 - ESPACE, depart = 100 } }, VITESSE)).to.equal(nil)
		end)

		it("met un robot dans le lot du robot affiché à moins d'un espace, devant ou derrière", function()
			expect(PlacementRobots.lot(54, 100, { { distance = 55, depart = 100 } }, VITESSE)).to.equal(1)
			expect(PlacementRobots.lot(54, 100, { { distance = 52.5, depart = 100 } }, VITESSE)).to.equal(1)
			expect(PlacementRobots.lot(54, 100, { { distance = 54, depart = 100 } }, VITESSE)).to.equal(1)
		end)

		it("compte un robot affiché à sa place au moment de la naissance (il avance depuis sa date)", function()
			local passe = { distance = 30, depart = 99 } -- à 40 studs à t = 100
			expect(PlacementRobots.lot(41, 100, { passe }, VITESSE)).to.equal(1)
			expect(PlacementRobots.lot(30, 100, { passe }, VITESSE)).to.equal(nil)
			local futur = { distance = 30, depart = 100.2 } -- pas encore parti : reste à 30
			expect(PlacementRobots.lot(31, 100, { futur }, VITESSE)).to.equal(1)
		end)

		it("choisit le plus proche quand plusieurs robots sont à moins d'un espace", function()
			local affiches = { { distance = 52, depart = 100 }, { distance = 55.5, depart = 100 } }
			expect(PlacementRobots.lot(54.2, 100, affiches, VITESSE)).to.equal(2)
			expect(PlacementRobots.lot(53, 100, affiches, VITESSE)).to.equal(1)
		end)

		it("ne laisse jamais deux robots affichés à moins d'un espace, à toute cadence", function()
			-- Les 10 générateurs réels produisent, plus vite que le tapis ne peut les loger : 3 robots par seconde et par
			-- générateur, 30 secondes. Les robots affichés roulent à la même vitesse : leurs écarts ne changent jamais.
			local ids = generateurs()
			local naissances = {}
			for _, id in ids do
				for k = 0, 89 do
					table.insert(naissances, { id = id, depart = 100 + k / 3 + #naissances * 1e-4 })
				end
			end
			table.sort(naissances, function(a, b)
				return a.depart < b.depart
			end)
			local affiches = {}
			local lots = 0
			for _, n in naissances do
				local distance = Disposition.departTapis(n.id)
				if PlacementRobots.lot(distance, n.depart, affiches, VITESSE) then
					lots += 1
				else
					table.insert(affiches, { distance = distance, depart = n.depart })
				end
			end
			expect(lots > 0).to.equal(true)
			expect(#affiches < #naissances).to.equal(true)
			for i = 1, #affiches do
				for j = i + 1, #affiches do
					local dateMax = math.max(affiches[i].depart, affiches[j].depart)
					local ecart = math.abs(
						PlacementRobots.place(affiches[i], dateMax, VITESSE)
							- PlacementRobots.place(affiches[j], dateMax, VITESSE)
					)
					if ecart < ESPACE - 1e-6 then
						error(`robots {i} et {j} à {ecart} studs`)
					end
				end
			end
		end)

		it("garde séparés les deux robots de générateurs face à face nés au même instant", function()
			local affiches = {}
			for _, id in generateurs() do
				local distance = Disposition.departTapis(id)
				expect(PlacementRobots.lot(distance, 100, affiches, VITESSE)).to.equal(nil)
				table.insert(affiches, { distance = distance, depart = 100 })
			end
			expect(#affiches).to.equal(10)
		end)
	end)

	describe("restants", function()
		it("compte les robots du lot pas encore vendus", function()
			local arrivees = { 110, 110.2, 110.5 }
			expect(PlacementRobots.restants(arrivees, 100)).to.equal(3)
			expect(PlacementRobots.restants(arrivees, 110.1)).to.equal(2)
			expect(PlacementRobots.restants(arrivees, 110.5)).to.equal(0) -- vendu à sa date exacte
			expect(PlacementRobots.restants({}, 100)).to.equal(0)
		end)

		it("suit la date de vente du serveur pour chaque robot du lot", function()
			-- Un robot né à t = 100 en `id` est vendu à t + dureeTrajet : même instant que dans PlacementRobots.restants.
			local id = "presse_boulons"
			local arrivee = 100 + Regles.dureeTrajet(id)
			expect(PlacementRobots.restants({ arrivee }, arrivee - 0.01)).to.equal(1)
			expect(PlacementRobots.restants({ arrivee }, arrivee)).to.equal(0)
		end)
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
		local function piste(etage: number)
			return PlacementRobots.tracer(Disposition.chaine(etage).tapis.points, function(distance: number)
				return Disposition.pointTapis(distance, etage)
			end)
		end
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
