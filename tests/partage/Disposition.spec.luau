-- Plan des parcelles : rien ne se chevauche, tout tient dans la parcelle, tout achat a sa place.
return function()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local Disposition = require(ReplicatedStorage.Partage.Disposition)
	local Reglages = require(ReplicatedStorage.Partage.Reglages)

	local function presque(a, b)
		return math.abs(a - b) < 1e-6
	end

	-- Rectangle au sol d'un emplacement (la taille est déjà donnée selon les axes de la parcelle).
	local function rectangle(nom, position, taille)
		return {
			nom = nom,
			x1 = position.x - taille.x / 2,
			x2 = position.x + taille.x / 2,
			z1 = position.z - taille.z / 2,
			z2 = position.z + taille.z / 2,
		}
	end

	local function seTouchent(a, b)
		return a.x1 < b.x2 and b.x1 < a.x2 and a.z1 < b.z2 and b.z1 < a.z2
	end

	local function verifierSansChevauchement(rectangles)
		for i, a in rectangles do
			for j = i + 1, #rectangles do
				if seTouchent(a, rectangles[j]) then
					error(`{a.nom} chevauche {rectangles[j].nom}`)
				end
			end
		end
	end

	local function emprises()
		local liste = {
			rectangle("vente", Disposition.VENTE.position, Disposition.VENTE.taille),
			rectangle("enseigne", Disposition.ENSEIGNE.position, Disposition.ENSEIGNE.taille),
			rectangle("apparition", Disposition.APPARITION.position, Disposition.APPARITION.taille),
		}
		for id, batiment in Disposition.BATIMENTS do
			table.insert(liste, rectangle(`bâtiment {id}`, batiment.position, batiment.taille))
		end
		for id, bouton in Disposition.BOUTONS do
			table.insert(liste, rectangle(`bouton {id}`, bouton.position, bouton.taille))
		end
		return liste
	end

	local function rectanglesTapis()
		local liste = {}
		local points, largeur = Disposition.TAPIS.points, Disposition.TAPIS.largeur
		for i = 1, #points - 1 do
			local a, b = points[i], points[i + 1]
			table.insert(liste, {
				nom = `tapis {i}`,
				x1 = math.min(a.x, b.x) - largeur / 2,
				x2 = math.max(a.x, b.x) + largeur / 2,
				z1 = math.min(a.z, b.z) - largeur / 2,
				z2 = math.max(a.z, b.z) + largeur / 2,
			})
		end
		return liste
	end

	describe("Catalogue et plan", function()
		it("donnent un bâtiment à chaque achat, et rien de plus", function()
			for _, achat in Reglages.ACHATS do
				expect(Disposition.BATIMENTS[achat.id]).to.be.ok()
			end
			for id in Disposition.BATIMENTS do
				expect(Reglages.PAR_ID[id]).to.be.ok()
			end
		end)

		it("donnent un bouton à chaque achat payant, et pas à l'achat offert", function()
			for _, achat in Reglages.ACHATS do
				expect(Disposition.BOUTONS[achat.id] ~= nil).to.equal(achat.prix > 0)
			end
			for id in Disposition.BOUTONS do
				expect(Reglages.PAR_ID[id]).to.be.ok()
			end
		end)

		it("ne placent sur le tapis que générateurs et améliorateurs", function()
			for _, achat in Reglages.ACHATS do
				local distance = Disposition.BATIMENTS[achat.id].distanceTapis
				expect(distance ~= nil).to.equal(achat.effet.genre ~= "decor")
			end
		end)
	end)

	describe("Une parcelle", function()
		it("n'a aucun chevauchement entre bâtiments, boutons, vente, enseigne et apparition", function()
			verifierSansChevauchement(emprises())
		end)

		it("ne laisse que les améliorateurs enjamber le tapis", function()
			for _, emprise in emprises() do
				local id = string.match(emprise.nom, "^bâtiment (.+)$")
				local enjambe = id ~= nil and Reglages.PAR_ID[id].effet.genre == "ameliorateur"
				local touche = false
				for _, troncon in rectanglesTapis() do
					touche = touche or seTouchent(emprise, troncon)
				end
				if touche ~= enjambe then
					error(`{emprise.nom} : touche le tapis = {touche}, attendu = {enjambe}`)
				end
			end
		end)

		it("contient tout", function()
			local liste = emprises()
			for _, troncon in rectanglesTapis() do
				table.insert(liste, troncon)
			end
			local demiX, demiZ = Disposition.TAILLE_PARCELLE.x / 2, Disposition.TAILLE_PARCELLE.z / 2
			for _, r in liste do
				if r.x1 < -demiX or r.x2 > demiX or r.z1 < -demiZ or r.z2 > demiZ then
					error(`{r.nom} sort de la parcelle`)
				end
			end
		end)
	end)

	describe("Le tapis", function()
		local points = Disposition.TAPIS.points

		it("commence et finit aux bons points", function()
			local debut = Disposition.pointTapis(0)
			local fin = Disposition.pointTapis(Disposition.longueurTapis())
			expect(presque(debut.x, points[1].x) and presque(debut.z, points[1].z)).to.equal(true)
			expect(presque(fin.x, points[#points].x) and presque(fin.z, points[#points].z)).to.equal(true)
			expect(Disposition.longueurTapis()).to.equal(168)
		end)

		it("pose les pièces sur le dessus de la bande", function()
			for _, distance in { -5, 0, 50, 64, 100, 168, 1e6 } do
				expect(Disposition.pointTapis(distance).y).to.equal(Disposition.TAPIS.dessus)
			end
		end)

		it("ne sort pas de ses bouts", function()
			expect(presque(Disposition.pointTapis(-5).z, points[1].z)).to.equal(true)
			expect(presque(Disposition.pointTapis(1e6).z, points[#points].z)).to.equal(true)
		end)

		it("passe sous chaque améliorateur, à sa distance", function()
			for _, achat in Reglages.ACHATS do
				if achat.effet.genre == "ameliorateur" then
					local batiment = Disposition.BATIMENTS[achat.id]
					local point = Disposition.pointTapis(batiment.distanceTapis)
					expect(presque(point.x, batiment.position.x)).to.equal(true)
					expect(presque(point.z, batiment.position.z)).to.equal(true)
					-- l'avant de l'améliorateur (-Z local) suit le sens du tapis
					local suite = Disposition.pointTapis(batiment.distanceTapis + 1)
					local angle = math.rad(batiment.lacet)
					expect(presque(suite.x - point.x, -math.sin(angle))).to.equal(true)
					expect(presque(suite.z - point.z, -math.cos(angle))).to.equal(true)
				end
			end
		end)

		it("reçoit la pièce de chaque générateur en face de lui", function()
			for _, achat in Reglages.ACHATS do
				if achat.effet.genre == "generateur" then
					local batiment = Disposition.BATIMENTS[achat.id]
					local point = Disposition.pointTapis(batiment.distanceTapis)
					expect(presque(point.z, batiment.position.z)).to.equal(true)
					expect(math.abs(point.x - batiment.position.x)).to.equal(8)
					-- l'avant du générateur (-Z local) regarde le tapis
					local avantX = -math.sin(math.rad(batiment.lacet))
					expect(avantX * (point.x - batiment.position.x) > 0).to.equal(true)
				end
			end
		end)

		it("vend à la bouche de la vente, dans son axe, après le bout du tapis", function()
			local longueur = Disposition.longueurTapis()
			local vente = Disposition.distanceVente()
			expect(vente > longueur).to.equal(true)
			expect(vente - longueur < Disposition.VENTE.taille.z).to.equal(true)
			-- Le dernier tronçon va en +Z, au même x que la vente : l'avant du robot touche la bouche à ce point.
			local fin = Disposition.pointTapis(longueur)
			expect(presque(fin.x, Disposition.VENTE.position.x)).to.equal(true)
			local avantRobot = fin.z + (vente - longueur) + 1.2
			expect(avantRobot < Disposition.VENTE.position.z and avantRobot > Disposition.VENTE.position.z - 0.5).to.equal(
				true
			)
		end)

		it("décale d'au moins un robot les générateurs face à face, sans franchir une porte", function()
			local depots: { number } = {}
			local premierAmeliorateur = math.huge
			for _, achat in Reglages.ACHATS do
				local batiment = Disposition.BATIMENTS[achat.id]
				if achat.effet.genre == "generateur" then
					table.insert(depots, Disposition.departTapis(achat.id))
					expect(Disposition.departTapis(achat.id) >= batiment.distanceTapis).to.equal(true)
				elseif achat.effet.genre == "ameliorateur" then
					premierAmeliorateur = math.min(premierAmeliorateur, batiment.distanceTapis)
				end
			end
			table.sort(depots)
			for i = 2, #depots do
				expect(depots[i] - depots[i - 1] >= 3 - 1e-9).to.equal(true)
			end
			expect(depots[#depots] < premierAmeliorateur).to.equal(true)
		end)

		it("fait passer toute pièce avant tous les améliorateurs", function()
			local dernierDepot, premierAmeliorateur = 0, math.huge
			for _, achat in Reglages.ACHATS do
				local distance = Disposition.BATIMENTS[achat.id].distanceTapis
				if achat.effet.genre == "generateur" then
					dernierDepot = math.max(dernierDepot, distance)
				elseif achat.effet.genre == "ameliorateur" then
					premierAmeliorateur = math.min(premierAmeliorateur, distance)
				end
			end
			expect(dernierDepot < premierAmeliorateur).to.equal(true)
		end)
	end)

	describe("Tous les étages", function()
		it(
			"donne un plan à chaque étage des réglages, un bâtiment et un bouton à chaque achat, un bouton à l'étage",
			function()
				expect(#Reglages.ETAGES > 0).to.equal(true)
				for n, etage in Reglages.ETAGES do
					local plan = Disposition.ETAGES[n]
					expect(plan).to.be.ok()
					expect(Disposition.bouton(etage.id)).to.be.ok()
					for _, achat in etage.achats do
						expect(plan.batiments[achat.id]).to.be.ok()
						expect(plan.boutons[achat.id]).to.be.ok()
					end
				end
			end
		)
	end)

	describe("L'étage 1", function()
		local plan = Disposition.ETAGES[1]
		local h = plan.hauteur

		local function emprisesEtage()
			local liste = { rectangle("vente de l'étage", plan.vente.position, plan.vente.taille) }
			for id, batiment in plan.batiments do
				table.insert(liste, rectangle(`bâtiment {id}`, batiment.position, batiment.taille))
			end
			for id, bouton in plan.boutons do
				if bouton.position.y == h then
					table.insert(liste, rectangle(`bouton {id}`, bouton.position, bouton.taille))
				end
			end
			return liste
		end

		local function tapisEtage()
			local liste = {}
			local points, largeur = plan.tapis.points, plan.tapis.largeur
			for i = 1, #points - 1 do
				local a, b = points[i], points[i + 1]
				table.insert(liste, {
					nom = `tapis {i}`,
					x1 = math.min(a.x, b.x) - largeur / 2,
					x2 = math.max(a.x, b.x) + largeur / 2,
					z1 = math.min(a.z, b.z) - largeur / 2,
					z2 = math.max(a.z, b.z) + largeur / 2,
				})
			end
			return liste
		end

		it("donne un bâtiment et un bouton à chaque achat de l'étage, et un bouton à l'étage lui-même", function()
			for _, achat in Reglages.ETAGES[1].achats do
				expect(plan.batiments[achat.id]).to.be.ok()
				expect(plan.boutons[achat.id]).to.be.ok()
				expect(Disposition.batiment(achat.id)).to.equal(plan.batiments[achat.id])
				expect(Disposition.bouton(achat.id)).to.equal(plan.boutons[achat.id])
			end
			expect(Disposition.bouton("etage_1").position.y).to.equal(0) -- au rez-de-chaussée
			expect(Disposition.bouton("presse_engrenages")).to.equal(Disposition.BOUTONS.presse_engrenages)
			expect(Disposition.batiment("inconnu")).never.to.be.ok()
		end)

		it("n'a aucun chevauchement sur son plancher, et rien dans la trémie de l'escalier", function()
			local liste = emprisesEtage()
			table.insert(liste, rectangle("trémie", plan.tremie.position, plan.tremie.taille))
			verifierSansChevauchement(liste)
			for _, troncon in tapisEtage() do
				expect(seTouchent(troncon, rectangle("trémie", plan.tremie.position, plan.tremie.taille))).to.equal(
					false
				)
			end
		end)

		it("ne laisse que les portes enjamber le tapis de l'étage, et tient sur le plancher", function()
			local plancher = rectangle("plancher", plan.plancher.position, plan.plancher.taille)
			local liste = emprisesEtage()
			for _, emprise in liste do
				local id = string.match(emprise.nom, "^bâtiment (.+)$")
				local enjambe = id ~= nil and Reglages.PAR_ID[id].effet.genre == "ameliorateur"
				local touche = false
				for _, troncon in tapisEtage() do
					touche = touche or seTouchent(emprise, troncon)
				end
				if touche ~= enjambe then
					error(`{emprise.nom} : touche le tapis = {touche}, attendu = {enjambe}`)
				end
			end
			for _, troncon in tapisEtage() do
				table.insert(liste, troncon)
			end
			for _, r in liste do
				if r.x1 < plancher.x1 or r.x2 > plancher.x2 or r.z1 < plancher.z1 or r.z2 > plancher.z2 then
					error(`{r.nom} sort du plancher`)
				end
			end
		end)

		it("pose son plancher au-dessus de tout le bas qu'il couvre, et tient dans la parcelle", function()
			local plancher = rectangle("plancher", plan.plancher.position, plan.plancher.taille)
			expect(plan.plancher.position.y + plan.plancher.taille.y).to.equal(h)
			for id, batiment in Disposition.BATIMENTS do
				if seTouchent(plancher, rectangle(id, batiment.position, batiment.taille)) then
					if batiment.taille.y > plan.plancher.position.y then
						error(`{id} traverse le plancher de l'étage`)
					end
				end
			end
			local demiX, demiZ = Disposition.TAILLE_PARCELLE.x / 2, Disposition.TAILLE_PARCELLE.z / 2
			expect(plancher.x1 >= -demiX and plancher.x2 <= demiX and plancher.z1 >= -demiZ and plancher.z2 <= demiZ).to.equal(
				true
			)
		end)

		it("a un escalier qui monte du sol à l'étage, sous la trémie, sans rien toucher en bas", function()
			local escalier = plan.escalier
			expect(escalier.position.y).to.equal(0)
			expect(escalier.taille.y).to.equal(h)
			local r = rectangle("escalier", escalier.position, escalier.taille)
			local t = rectangle("trémie", plan.tremie.position, plan.tremie.taille)
			expect(presque(r.x1, t.x1) and presque(r.x2, t.x2) and presque(r.z1, t.z1) and presque(r.z2, t.z2)).to.equal(
				true
			)
			local liste = emprises()
			for _, troncon in rectanglesTapis() do
				table.insert(liste, troncon)
			end
			table.insert(liste, rectangle("bouton etage_1", plan.boutons.etage_1.position, plan.boutons.etage_1.taille))
			for _, emprise in liste do
				if seTouchent(r, emprise) then
					error(`l'escalier chevauche {emprise.nom}`)
				end
			end
		end)

		it(
			"a un tapis comme celui du bas : générateurs en face, portes dessus, toute pièce avant toute porte",
			function()
				local dernierDepot, premiere = 0, math.huge
				expect(Disposition.pointTapis(0, 1).y).to.equal(plan.tapis.dessus)
				expect(plan.tapis.dessus).to.equal(h + Disposition.TAPIS.dessus)
				for _, achat in Reglages.ETAGES[1].achats do
					local batiment = plan.batiments[achat.id]
					local point = Disposition.pointTapis(batiment.distanceTapis, 1)
					if achat.effet.genre == "generateur" then
						expect(presque(point.z, batiment.position.z)).to.equal(true)
						expect(math.abs(point.x - batiment.position.x)).to.equal(8)
						expect(-math.sin(math.rad(batiment.lacet)) * (point.x - batiment.position.x) > 0).to.equal(true)
						dernierDepot = math.max(dernierDepot, batiment.distanceTapis)
					else
						expect(presque(point.x, batiment.position.x) and presque(point.z, batiment.position.z)).to.equal(
							true
						)
						local suite = Disposition.pointTapis(batiment.distanceTapis + 1, 1)
						local angle = math.rad(batiment.lacet)
						expect(presque(suite.x - point.x, -math.sin(angle))).to.equal(true)
						expect(presque(suite.z - point.z, -math.cos(angle))).to.equal(true)
						premiere = math.min(premiere, batiment.distanceTapis)
					end
				end
				expect(dernierDepot < premiere).to.equal(true)
				local fin = Disposition.pointTapis(Disposition.longueurTapis(1), 1)
				expect(presque(fin.z + 5, plan.vente.position.z)).to.equal(true)
			end
		)
	end)

	describe("Les arènes", function()
		it("une par parcelle, hors du terrain, sans se chevaucher", function()
			expect(#Disposition.ARENES).to.equal(Reglages.PARCELLES)
			local taille = Disposition.ARENE.taille
			local liste = {}
			for numero, origine in Disposition.ARENES do
				expect(math.abs(origine.z) - taille.z / 2 > Disposition.TERRAIN.z / 2).to.equal(true)
				table.insert(liste, rectangle(`arène {numero}`, origine, taille))
			end
			verifierSansChevauchement(liste)
		end)

		it(
			"a la place de chaque robot et de la tribune dans l'arène, assez d'emplacements pour chaque niveau",
			function()
				local arene = Disposition.ARENE
				expect(#arene.joueurs).to.equal(Reglages.COMBAT.equipe)
				for _, niveau in Reglages.COMBAT.niveaux do
					expect(#niveau.ennemis <= #arene.ennemis).to.equal(true)
				end
				for _, liste in { arene.joueurs, arene.ennemis } do
					for _, p in liste do
						expect(math.abs(p.x) <= arene.taille.x / 2 and math.abs(p.z) <= arene.taille.z / 2).to.equal(
							true
						)
					end
				end
			end
		)
	end)

	describe("Le plan du monde", function()
		local function rectangleMonde(numero)
			local demi = { x = Disposition.TAILLE_PARCELLE.x / 2, y = 0, z = Disposition.TAILLE_PARCELLE.z / 2 }
			local a = Disposition.versMonde(numero, demi)
			local b = Disposition.versMonde(numero, { x = -demi.x, y = 0, z = -demi.z })
			return {
				nom = `parcelle {numero}`,
				x1 = math.min(a.x, b.x),
				x2 = math.max(a.x, b.x),
				z1 = math.min(a.z, b.z),
				z2 = math.max(a.z, b.z),
			}
		end

		it("a autant de parcelles que le réglage", function()
			expect(#Disposition.PARCELLES).to.equal(Reglages.PARCELLES)
		end)

		it("n'a aucun chevauchement entre parcelles et place centrale, et tient sur le terrain", function()
			local liste = { rectangle("place", { x = 0, z = 0 }, Disposition.PLACE) }
			for numero in Disposition.PARCELLES do
				table.insert(liste, rectangleMonde(numero))
			end
			verifierSansChevauchement(liste)
			local terrain = Disposition.TERRAIN
			for _, r in liste do
				expect(math.max(-r.x1, r.x2) <= terrain.x / 2 and math.max(-r.z1, r.z2) <= terrain.z / 2).to.equal(true)
			end
		end)

		it("tourne l'entrée de chaque parcelle vers la place", function()
			for numero, parcelle in Disposition.PARCELLES do
				local entree = Disposition.versMonde(numero, { x = 0, y = 0, z = -Disposition.TAILLE_PARCELLE.z / 2 })
				expect(math.abs(entree.z) < math.abs(parcelle.position.z)).to.equal(true)
			end
		end)

		it("tourne comme CFrame.Angles(0, lacet, 0)", function()
			-- parcelle 1 : lacet 0 ; parcelle 4 : lacet 180
			local p1, p4 = Disposition.PARCELLES[1], Disposition.PARCELLES[4]
			local m1 = Disposition.versMonde(1, { x = 3, y = 2, z = 5 })
			expect(presque(m1.x, p1.position.x + 3)).to.equal(true)
			expect(presque(m1.y, p1.position.y + 2)).to.equal(true)
			expect(presque(m1.z, p1.position.z + 5)).to.equal(true)
			local m4 = Disposition.versMonde(4, { x = 3, y = 2, z = 5 })
			expect(presque(m4.x, p4.position.x - 3)).to.equal(true)
			expect(presque(m4.z, p4.position.z - 5)).to.equal(true)
		end)
	end)
end
