-- Robots animés : portes franchies, cumul des marques, plafond de pièces. Données réelles de Reglages et Disposition.
return function()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local Disposition = require(ReplicatedStorage.Partage.Disposition)
	local MarquesRobots = require(ReplicatedStorage.Partage.MarquesRobots)
	local Reglages = require(ReplicatedStorage.Partage.Reglages)

	local function portesReelles()
		local ordre, ameliorateurs, distances = {}, {}, {}
		for _, achat in Reglages.ACHATS do
			table.insert(ordre, achat.id)
			ameliorateurs[achat.id] = achat.effet.genre == "ameliorateur"
			distances[achat.id] = Disposition.BATIMENTS[achat.id].distanceTapis
		end
		return MarquesRobots.portes(ordre, ameliorateurs, distances)
	end
	local function toutes()
		return true
	end

	describe("portes", function()
		it("sont les 10 améliorateurs, dans l'ordre de Reglages.ACHATS et du tapis", function()
			local portes = portesReelles()
			local attendu = {}
			for _, achat in Reglages.ACHATS do
				if achat.effet.genre == "ameliorateur" then
					table.insert(attendu, achat.id)
				end
			end
			expect(#portes).to.equal(10)
			for rang, porte in portes do
				expect(porte.id).to.equal(attendu[rang])
				if rang > 1 then
					expect(porte.distance > portes[rang - 1].distance).to.equal(true)
				end
			end
		end)

		it("sont toutes après le début du tapis de chaque générateur", function()
			local premiere = portesReelles()[1].distance
			for _, achat in Reglages.ACHATS do
				if achat.effet.genre == "generateur" then
					expect(Disposition.BATIMENTS[achat.id].distanceTapis < premiere).to.equal(true)
				end
			end
		end)

		it("départagent deux portes à la même distance par l'ordre de la liste", function()
			local portes = MarquesRobots.portes({ "b", "a" }, { a = true, b = true }, { a = 5, b = 5 })
			expect(portes[1].id).to.equal("b")
			expect(portes[2].id).to.equal("a")
		end)
	end)

	describe("franchies", function()
		it("ne rend rien avant la première porte, puis chaque porte une seule fois", function()
			local portes = portesReelles()
			local suivante, ids = MarquesRobots.franchies(portes, 1, portes[1].distance - 0.1, toutes)
			expect(suivante).to.equal(1)
			expect(#ids).to.equal(0)
			suivante, ids = MarquesRobots.franchies(portes, suivante, portes[1].distance, toutes)
			expect(suivante).to.equal(2)
			expect(#ids).to.equal(1)
			expect(ids[1]).to.equal(portes[1].id)
			suivante, ids = MarquesRobots.franchies(portes, suivante, portes[1].distance + 0.5, toutes)
			expect(suivante).to.equal(2)
			expect(#ids).to.equal(0)
		end)

		it("rend dans l'ordre du tapis toutes les portes dépassées d'un coup (robot né après elles)", function()
			local portes = portesReelles()
			local suivante, ids = MarquesRobots.franchies(portes, 1, portes[4].distance, toutes)
			expect(suivante).to.equal(5)
			for rang = 1, 4 do
				expect(ids[rang]).to.equal(portes[rang].id)
			end
		end)

		it("dépasse sans marque une porte dont le bâtiment n'est pas visible", function()
			local portes = portesReelles()
			local absente = portes[2].id
			local suivante, ids = MarquesRobots.franchies(portes, 1, portes[3].distance, function(id)
				return id ~= absente
			end)
			expect(suivante).to.equal(4)
			expect(#ids).to.equal(2)
			expect(ids[1]).to.equal(portes[1].id)
			expect(ids[2]).to.equal(portes[3].id)
		end)

		it("rend les 10 portes au bout du tapis", function()
			local portes = portesReelles()
			local suivante, ids = MarquesRobots.franchies(portes, 1, Disposition.longueurTapis(), toutes)
			expect(suivante).to.equal(11)
			expect(#ids).to.equal(10)
		end)
	end)

	describe("parserCibles", function()
		it("sépare par les virgules, ignore espaces et vides", function()
			local cibles = MarquesRobots.parserCibles("Corps, Tete ,,Bras")
			expect(#cibles).to.equal(3)
			expect(cibles[1]).to.equal("Corps")
			expect(cibles[2]).to.equal("Tete")
			expect(cibles[3]).to.equal("Bras")
			expect(#MarquesRobots.parserCibles("")).to.equal(0)
		end)
	end)

	describe("cumuler", function()
		local ROUGE, GRIS = "rouge", "gris" -- stand-ins de Color3 : la logique ne les lit pas

		it("la dernière marque franchie l'emporte sur la même pièce", function()
			local etat = {}
			MarquesRobots.cumuler(etat, { couleur = ROUGE :: any, cibles = { "Corps" } })
			MarquesRobots.cumuler(etat, { couleur = GRIS :: any, cibles = { "Corps" } })
			expect(etat.Corps.couleur).to.equal(GRIS)
		end)

		it(
			"garde la peinture du corps quand une marque suivante vise d'autres pièces (peinture puis chromage)",
			function()
				local etat = {}
				MarquesRobots.cumuler(etat, { couleur = ROUGE :: any, cibles = { "Corps" } })
				MarquesRobots.cumuler(etat, { couleur = GRIS :: any, matiere = "Foil", cibles = { "Tete", "Bras" } })
				expect(etat.Corps.couleur).to.equal(ROUGE)
				expect(etat.Corps.matiere).to.equal(nil)
				expect(etat.Tete.couleur).to.equal(GRIS)
				expect(etat.Bras.matiere).to.equal("Foil")
			end
		)

		it("couleur et matière se cumulent indépendamment sur une même pièce", function()
			local etat = {}
			MarquesRobots.cumuler(etat, { couleur = ROUGE :: any, cibles = { "Corps" } })
			MarquesRobots.cumuler(etat, { matiere = "Glass", cibles = { "Corps" } })
			expect(etat.Corps.couleur).to.equal(ROUGE)
			expect(etat.Corps.matiere).to.equal("Glass")
		end)

		it("rend les pièces touchées", function()
			local touchees = MarquesRobots.cumuler({}, { matiere = "Glass", cibles = { "Corps", "Tete" } })
			expect(#touchees).to.equal(2)
		end)
	end)

	describe("decider (plafond de pièces par image)", function()
		it("accepte tant que le total reste sous le plafond, plafond compris", function()
			expect(MarquesRobots.decider(90, 10, 100, false)).to.equal("accepter")
			expect(MarquesRobots.decider(0, 8, 100, false)).to.equal("accepter")
		end)

		it("refuse une autre parcelle au plafond, fait de la place pour celle du joueur local", function()
			expect(MarquesRobots.decider(95, 6, 100, false)).to.equal("refuser")
			expect(MarquesRobots.decider(95, 6, 100, true)).to.equal("evincer")
		end)

		it("compte en pièces : un robot chargé de marques pèse plus qu'un robot neuf", function()
			-- Au plafond de 100 : un robot neuf de 7 pièces tient à 93, pas avec ses 14 pièces de marques.
			expect(MarquesRobots.decider(93, 7, 100, false)).to.equal("accepter")
			expect(MarquesRobots.decider(93, 7 + 14, 100, false)).to.equal("refuser")
		end)
	end)

	describe("victime (partage du plafond entre parcelles)", function()
		it("prend à la parcelle la plus chargée pour la parcelle du joueur local, jamais à elle-même", function()
			local couts = { [1] = 200, [2] = 500, [3] = 100 }
			expect(MarquesRobots.victime(couts, 1, 8, 1)).to.equal(2)
			expect(MarquesRobots.victime({ [1] = 200 }, 1, 8, 1)).to.equal(nil)
		end)

		it("ne prend jamais à la parcelle du joueur local pour une autre parcelle", function()
			expect(MarquesRobots.victime({ [1] = 900, [2] = 10 }, 2, 8, 1)).to.equal(nil)
		end)

		it("ne prend à une autre parcelle que si elle est plus chargée, de plus d'un robot", function()
			expect(MarquesRobots.victime({ [2] = 100, [3] = 100 }, 2, 8, 1)).to.equal(nil)
			expect(MarquesRobots.victime({ [2] = 100, [3] = 108 }, 2, 8, 1)).to.equal(nil)
			expect(MarquesRobots.victime({ [2] = 100, [3] = 109 }, 2, 8, 1)).to.equal(3)
		end)

		it("départage deux parcelles à égalité par leur numéro, toujours de la même façon", function()
			expect(MarquesRobots.victime({ [2] = 10, [4] = 300, [5] = 300 }, 2, 8, nil)).to.equal(4)
		end)

		it("partage le plafond à parts égales entre les parcelles non locales, la locale restant servie", function()
			-- Six parcelles qui naissent chacune à leur tour, la sixième en dernier : au plafond, elles se retrouvent à parts
			-- égales (avant : 20 robots pour la dernière contre 37 aux autres). La locale, qui ne dépasse jamais 1650 pièces
			-- (usine complète), garde sa place et laisse le reste.
			local plafond, cout, locale, maxLocale = 2500, 8, 1, 1650
			local couts: { [number]: number } = {}
			local total = 0
			for _ = 1, 3000 do
				for parcelle = 1, 6 do
					while total + cout > plafond and (parcelle ~= locale or (couts[locale] or 0) + cout <= maxLocale) do
						local victime = MarquesRobots.victime(couts, parcelle, cout, locale)
						if not victime then
							break
						end
						couts[victime] -= cout
						total -= cout
					end
					if total + cout <= plafond and (parcelle ~= locale or (couts[locale] or 0) + cout <= maxLocale) then
						couts[parcelle] = (couts[parcelle] or 0) + cout
						total += cout
					end
				end
			end
			expect(total > plafond - cout).to.equal(true)
			local plus, moins = 0, math.huge
			for parcelle = 2, 6 do
				plus, moins = math.max(plus, couts[parcelle]), math.min(moins, couts[parcelle])
			end
			expect(plus - moins <= 2 * cout).to.equal(true)
			expect(moins > 0).to.equal(true)
			expect(couts[1] > 1600).to.equal(true) -- la locale a gardé presque tout ce qu'elle demande
			expect(moins > 150).to.equal(true) -- les autres : chacune a près de 850 / 5
		end)
	end)

	describe("portesImmeuble", function()
		local function parEtage()
			local catalogues, batiments = {}, {}
			for _, etage in { 0, 1 } do
				catalogues[etage] = Reglages.catalogue(etage)
				batiments[etage] = Disposition.chaine(etage).batiments
			end
			return MarquesRobots.portesImmeuble(catalogues, batiments)
		end

		it("garde pour le rez-de-chaussée les 10 mêmes portes qu'avant", function()
			local avant = portesReelles()
			local portes = parEtage()[0]
			expect(#portes).to.equal(#avant)
			for rang, porte in avant do
				expect(portes[rang].id).to.equal(porte.id)
				expect(portes[rang].distance).to.equal(porte.distance)
			end
		end)

		it(
			"donne à l'étage 1 ses 10 portes, dans l'ordre de son tapis (refroidissement à l'azote à noyau quantique)",
			function()
				local portes = parEtage()[1]
				local attendu = {
					"refroidissement_azote",
					"circuits_dores",
					"gyroscopes",
					"bouclier_plasma",
					"gravure_laser",
					"turbo",
					"alliage_titane",
					"hologramme",
					"ia_embarquee",
					"noyau_quantique",
				}
				expect(#portes).to.equal(#attendu)
				for rang, id in attendu do
					expect(portes[rang].id).to.equal(id)
					expect(portes[rang].distance).to.equal(Disposition.batiment(id).distanceTapis)
					if rang > 1 then
						expect(portes[rang].distance > portes[rang - 1].distance).to.equal(true)
					end
				end
			end
		)

		it("ne mélange pas les étages : aucune porte du bas sur l'étage, ni l'inverse", function()
			local etages = parEtage()
			for etage, portes in etages do
				for _, porte in portes do
					expect(Reglages.ETAGE_DE[porte.id]).to.equal(etage)
				end
			end
		end)

		it("toutes les portes de l'étage sont avant la vente de l'étage", function()
			for etage, portes in parEtage() do
				for _, porte in portes do
					expect(porte.distance < Disposition.distanceVente(etage)).to.equal(true)
				end
			end
		end)
	end)
end
