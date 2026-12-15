-- Catalogue : identifiants, prix et graphe des prérequis.
return function()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local Reglages = require(ReplicatedStorage.Partage.Reglages)

	describe("Catalogue", function()
		it("compte 30 achats payants et un seul offert, en premier", function()
			expect(#Reglages.ACHATS).to.equal(31)
			for rang, achat in Reglages.ACHATS do
				expect(achat.prix == 0).to.equal(rang == 1)
			end
		end)

		it("a des identifiants uniques dans tout l'immeuble, en minuscules sans accent", function()
			local vus = {}
			for _, achat in Reglages.CATALOGUE do
				expect(string.match(achat.id, "^[a-z_]+$")).to.be.ok()
				expect(vus[achat.id]).never.to.be.ok()
				vus[achat.id] = true
				expect(Reglages.PAR_ID[achat.id]).to.equal(achat)
			end
			for numero, etage in Reglages.ETAGES do
				expect(string.match(etage.id, "^[a-z_0-9]+$")).to.be.ok()
				expect(vus[etage.id]).never.to.be.ok()
				vus[etage.id] = true
				expect(Reglages.ETAGE_PAR_ID[etage.id]).to.equal(numero)
			end
		end)

		it("a des prix entiers et croissants dans l'ordre prévu", function()
			local precedent = -1
			for _, achat in Reglages.ACHATS do
				expect(achat.prix % 1).to.equal(0)
				expect(achat.prix > precedent).to.equal(true)
				precedent = achat.prix
			end
		end)

		it("a un effet valable par achat", function()
			for _, achat in Reglages.CATALOGUE do
				local effet = achat.effet
				if effet.genre == "generateur" then
					expect(effet.valeur > 0 and effet.periode > 0).to.equal(true)
				elseif effet.genre == "ameliorateur" then
					expect(effet.multiplicateur > 1).to.equal(true)
				else
					expect(effet.genre).to.equal("decor")
				end
			end
		end)
	end)

	describe("Graphe des prérequis", function()
		it("ne cite que des achats existants, sans doublon", function()
			for _, achat in Reglages.CATALOGUE do
				local vus = {}
				for _, prerequis in achat.prerequis do
					expect(Reglages.PAR_ID[prerequis]).to.be.ok()
					expect(vus[prerequis]).never.to.be.ok()
					vus[prerequis] = true
				end
			end
		end)

		it("n'a pas de cycle", function()
			local etat = {}
			local function visiter(id)
				assert(etat[id] ~= "en cours", `cycle passant par {id}`)
				if etat[id] == nil then
					etat[id] = "en cours"
					for _, prerequis in Reglages.PAR_ID[id].prerequis do
						visiter(prerequis)
					end
					etat[id] = "fait"
				end
			end
			for _, achat in Reglages.ACHATS do
				visiter(achat.id)
			end
			expect(etat.statue_robot).to.equal("fait")
		end)

		it("ne montre un décor qu'après toutes les machines moins chères que lui", function()
			for rang, achat in Reglages.ACHATS do
				if achat.effet.genre == "decor" then
					local acquis = {}
					local function ajouter(id)
						for _, prerequis in Reglages.PAR_ID[id].prerequis do
							acquis[prerequis] = true
							ajouter(prerequis)
						end
					end
					ajouter(achat.id)
					for i = 1, rang - 1 do
						local machine = Reglages.ACHATS[i]
						assert(
							machine.effet.genre == "decor" or acquis[machine.id],
							`{achat.id} visible avant {machine.id}`
						)
					end
				end
			end
		end)

		it("est respecté par l'ordre du catalogue, depuis le générateur offert", function()
			local faits = {}
			for rang, achat in Reglages.ACHATS do
				expect(#achat.prerequis == 0).to.equal(rang == 1)
				for _, prerequis in achat.prerequis do
					expect(faits[prerequis]).to.equal(true)
				end
				faits[achat.id] = true
			end
		end)
	end)

	describe("Étages", function()
		it(
			"l'étage 1 a 5 machines et 5 portes, payantes, à prix entiers croissants, dans l'ordre de leurs prérequis",
			function()
				local etage = Reglages.ETAGES[1]
				local genres = { generateur = 0, ameliorateur = 0 }
				local precedent, faits = 0, {}
				for rang, achat in etage.achats do
					genres[achat.effet.genre] += 1
					expect(Reglages.ETAGE_DE[achat.id]).to.equal(1)
					expect(achat.prix % 1).to.equal(0)
					expect(achat.prix > precedent).to.equal(true)
					precedent = achat.prix
					expect(#achat.prerequis == 0).to.equal(rang == 1)
					for _, prerequis in achat.prerequis do
						expect(faits[prerequis]).to.equal(true)
					end
					faits[achat.id] = true
				end
				expect(genres.generateur).to.equal(5)
				expect(genres.ameliorateur).to.equal(5)
			end
		)

		it("range le rez-de-chaussée à l'étage 0, et chaque catalogue à sa place", function()
			expect(Reglages.catalogue(0)).to.equal(Reglages.ACHATS)
			expect(Reglages.catalogue(1)).to.equal(Reglages.ETAGES[1].achats)
			expect(#Reglages.catalogue(99)).to.equal(0)
			expect(#Reglages.CATALOGUE).to.equal(#Reglages.ACHATS + #Reglages.ETAGES[1].achats)
			expect(Reglages.ETAGE_DE.presse_boulons).to.equal(0)
		end)
	end)

	it("porte les valeurs décidées dans la spec", function()
		expect(Reglages.PARCELLES).to.equal(6)
		expect(Reglages.RENAISSANCE).never.to.be.ok()
		expect(Reglages.DONNEES.version).to.equal(2)
		expect(Reglages.HORS_LIGNE.part).to.equal(0.25)
		expect(Reglages.HORS_LIGNE.plafond).to.equal(14400)
	end)
end
