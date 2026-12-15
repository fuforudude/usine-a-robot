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

	local function piste(etage: number)
		return PlacementRobots.tracer(Disposition.chaine(etage).tapis.points, function(distance: number)
			return Disposition.pointTapis(distance, etage)
		end)
	end

	-- Plus petite distance réelle entre deux robots séparés de `ecart` le long du tapis, où qu'ils soient sur ce tapis.
	local function cordeMin(p: PlacementRobots.Piste, ecart: number): number
		local pire = math.huge
		local a = 0
		while a <= p.fin + 5 do
			pire = math.min(pire, PlacementRobots.corde(p, a, a + ecart))
			a += 0.05
		end
		return pire
	end

	describe("espace (distance réelle aux angles)", function()
		it("montre que 3 studs le long du tapis ne suffisent pas aux angles du U", function()
			for _, etage in { 0, 1 } do
				expect(cordeMin(piste(etage), ESPACE) < PlacementRobots.ROBOT).to.equal(true)
			end
		end)

		it(
			"agrandit l'écart de chaque tapis (étages compris) jusqu'à des boîtes qui ne se touchent plus",
			function()
				for _, etage in { 0, 1 } do
					local p = piste(etage)
					local espace = PlacementRobots.espace(p)
					expect(espace > ESPACE).to.equal(true)
					expect(espace < ESPACE + 1).to.equal(true)
					for _, plus in { 0, 0.1, 1, 5 } do
						expect(cordeMin(p, espace + plus) >= PlacementRobots.ROBOT - 1e-6).to.equal(true)
					end
				end
			end
		)

		it("laisse 3 studs à un tapis droit", function()
			local droit = PlacementRobots.tracer(
				{ { x = 0, y = 0, z = 0 }, { x = 0, y = 0, z = 50 } },
				function(d: number)
					return { x = 0, y = 0, z = d }
				end
			)
			expect(PlacementRobots.espace(droit)).to.equal(ESPACE)
		end)
	end)

	describe("accueillir", function()
		local ESPACE_U = PlacementRobots.espace(piste(0))
		local P0 = piste(0)

		it("laisse un robot paraître à sa naissance quand la place est libre", function()
			local d, hote = PlacementRobots.accueillir(54, 100, {}, VITESSE, ESPACE_U)
			expect(d).to.equal(54)
			expect(hote).to.equal(nil)
			local loin = { distance = 54 + ESPACE_U, depart = 100 }
			expect(PlacementRobots.accueillir(54, 100, { loin }, VITESSE, ESPACE_U)).to.equal(54)
		end)

		it("glisse le robot juste derrière un robot qui passe sur son point de naissance", function()
			local passe = { distance = 30, depart = 99 } -- à 40 studs à t = 100
			local d, hote = PlacementRobots.accueillir(40, 100, { passe }, VITESSE, ESPACE_U)
			expect(hote).to.equal(nil)
			expect(math.abs((d :: number) - (40 - ESPACE_U)) < 1e-9).to.equal(true)
			local d2 = PlacementRobots.accueillir(41, 100, { passe }, VITESSE, ESPACE_U) -- né devant lui : passe devant
			expect(math.abs((d2 :: number) - (40 + ESPACE_U)) < 1e-9).to.equal(true)
		end)

		it("glisse le robot devant un robot d'amont qui arrive derrière son point de naissance", function()
			local arrive = { distance = 30, depart = 100 } -- à 30 studs à t = 100 : 1 stud derrière la naissance
			local d, hote = PlacementRobots.accueillir(31, 100, { arrive }, VITESSE, ESPACE_U)
			expect(hote).to.equal(nil)
			expect(math.abs((d :: number) - (30 + ESPACE_U)) < 1e-9).to.equal(true)
		end)

		it("ne décale jamais de plus d'un écart", function()
			for decalage = -3, 3, 0.5 do
				local passe = { distance = 40 + decalage, depart = 100 }
				local d = PlacementRobots.accueillir(40, 100, { passe }, VITESSE, ESPACE_U)
				expect(d ~= nil and math.abs(d - 40) <= ESPACE_U + 1e-9).to.equal(true)
			end
		end)

		it("met le robot dans le lot du plus proche quand le tapis est plein autour de sa naissance", function()
			local affiches =
				{ { distance = 36, depart = 100 }, { distance = 40.5, depart = 100 }, { distance = 44, depart = 100 } }
			local d, hote = PlacementRobots.accueillir(40, 100, affiches, VITESSE, ESPACE_U)
			expect(d).to.equal(nil)
			expect(hote).to.equal(2)
		end)

		it("garde 3 robots de trois machines (un tapis à 2 robots par seconde) sans aucun badge", function()
			-- Les trois premières machines, toutes lancées à la même date : la production d'une première partie. Chaque
			-- phase de départ de la deuxième et de la troisième est essayée (leur période est de 2 s).
			local ids = { "presse_boulons", "presse_engrenages", "atelier_cables" }
			for _, phase in { 0, 0.25, 0.5, 0.75, 1, 1.25, 1.5, 1.75 } do
				local naissances = {}
				for rang, id in ids do
					local achat = Reglages.PAR_ID[id]
					local periode = achat.effet.periode
					local decalage = if rang == 1 then 0 else phase
					for k = 1, 40 do
						table.insert(naissances, { id = id, depart = 100 + decalage + k * periode })
					end
				end
				table.sort(naissances, function(a, b)
					return a.depart < b.depart
				end)
				local affiches = {}
				for _, n in naissances do
					local d, hote =
						PlacementRobots.accueillir(Disposition.departTapis(n.id), n.depart, affiches, VITESSE, ESPACE_U)
					if hote or not d then
						error(`badge à la phase {phase} : {n.id} né à {n.depart}`)
					end
					table.insert(affiches, { distance = d, depart = n.depart })
				end
				expect(#affiches).to.equal(#naissances)
			end
		end)

		it(
			"ne laisse jamais deux robots à moins de 2,4 studs en distance réelle, angles compris, à pleine production",
			function()
				-- Les 10 générateurs réels produisent plus vite que le tapis ne peut les loger : 3 robots par seconde et par
				-- générateur, 30 secondes. Les robots affichés roulent à la même vitesse : on suit chaque paire proche sur tout le
				-- tapis, y compris à l'instant où elle tourne un angle.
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
					local d =
						PlacementRobots.accueillir(Disposition.departTapis(n.id), n.depart, affiches, VITESSE, ESPACE_U)
					if d then
						table.insert(affiches, { distance = d, depart = n.depart })
					else
						lots += 1
					end
				end
				if not (lots > 0 and #affiches > 60) then
					error(`lots {lots}, affichés {#affiches} sur {#naissances}`)
				end
				expect(lots > 0).to.equal(true) -- le tapis est plein : des lots, il ne peut pas tout loger
				expect(#affiches > 60).to.equal(true) -- mais le tapis est rempli : environ 3 robots par seconde
				local tard = 100 + 30
				local verifiees = 0
				for i = 1, #affiches do
					for j = i + 1, #affiches do
						local a, b = affiches[i], affiches[j]
						local dateMax = math.max(a.depart, b.depart)
						local arc = math.abs(
							PlacementRobots.place(a, dateMax, VITESSE) - PlacementRobots.place(b, dateMax, VITESSE)
						)
						if arc < ESPACE_U - 1e-6 then
							error(`robots {i} et {j} à {arc} studs le long du tapis`)
						end
						if arc < 8 then
							verifiees += 1
							local t = dateMax
							while t <= tard + (P0.fin + 5) / VITESSE do
								local corde = PlacementRobots.corde(
									P0,
									PlacementRobots.place(a, t, VITESSE),
									PlacementRobots.place(b, t, VITESSE)
								)
								if corde < PlacementRobots.ROBOT - 1e-6 then
									error(`robots {i} et {j} à {corde} studs à t = {t}`)
								end
								t += 0.1
							end
						end
					end
				end
				expect(verifiees > 100).to.equal(true)
			end
		)

		it("garde séparés les robots des générateurs de l'étage 1 à pleine production", function()
			local etage = 1
			local p = piste(etage)
			local espace = PlacementRobots.espace(p)
			local naissances = {}
			for _, achat in Reglages.catalogue(etage) do
				if achat.effet.genre == "generateur" then
					for k = 0, 59 do
						table.insert(naissances, { id = achat.id, depart = 100 + k / 3 + #naissances * 1e-4 })
					end
				end
			end
			table.sort(naissances, function(x, y)
				return x.depart < y.depart
			end)
			local affiches = {}
			for _, n in naissances do
				local d = PlacementRobots.accueillir(Disposition.departTapis(n.id), n.depart, affiches, VITESSE, espace)
				if d then
					table.insert(affiches, { distance = d, depart = n.depart })
				end
			end
			expect(#affiches > 20).to.equal(true)
			for i = 1, #affiches do
				for j = i + 1, #affiches do
					local a, b = affiches[i], affiches[j]
					local dateMax = math.max(a.depart, b.depart)
					local pa, pb =
						PlacementRobots.place(a, dateMax, VITESSE), PlacementRobots.place(b, dateMax, VITESSE)
					if math.abs(pa - pb) < 8 then
						local t = dateMax
						while t <= 160 + (p.fin + 5) / VITESSE do
							local corde = PlacementRobots.corde(
								p,
								PlacementRobots.place(a, t, VITESSE),
								PlacementRobots.place(b, t, VITESSE)
							)
							if corde < PlacementRobots.ROBOT - 1e-6 then
								error(`robots {i} et {j} à {corde} studs, t = {t}, arc {pa - pb}`)
							end
							t += 0.1
						end
					end
				end
			end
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
