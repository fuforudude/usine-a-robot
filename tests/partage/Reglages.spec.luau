-- Catalogue : identifiants, prix et graphe des prérequis.
return function()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local Reglages = require(ReplicatedStorage.Partage.Reglages)

	describe("Catalogue", function()
		it("compte 32 achats payants et un seul offert, en premier", function()
			expect(#Reglages.ACHATS).to.equal(33)
			for rang, achat in Reglages.ACHATS do
				expect(achat.prix == 0).to.equal(rang == 1)
			end
		end)

		it("a des identifiants uniques dans tout l'immeuble, en minuscules sans accent", function()
			local vus = {}
			for _, achat in Reglages.CATALOGUE do
				expect(string.match(achat.id, "^[a-z_0-9]+$")).to.be.ok()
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
				elseif effet.genre == "arme" then
					local arme = effet.arme
					expect(arme.degats > 0 and arme.cadence > 0 and arme.portee > 0).to.equal(true)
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

		it("ne montre un décor (ou une arme) qu'après toutes les machines moins chères que lui", function()
			local function sansRevenu(genre)
				return genre == "decor" or genre == "arme"
			end
			for rang, achat in Reglages.ACHATS do
				if sansRevenu(achat.effet.genre) then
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
							sansRevenu(machine.effet.genre) or acquis[machine.id],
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
		it("sont deux, l'étage 1 puis l'étage 2", function()
			expect(#Reglages.ETAGES).to.equal(2)
			expect(Reglages.ETAGES[1].id).to.equal("etage_1")
			expect(Reglages.ETAGES[2].id).to.equal("etage_2")
			expect(Reglages.ETAGE_PAR_ID.etage_2).to.equal(2)
		end)

		for numero, decors in { 4, 5 } do
			it(
				`l'étage {numero} a 5 machines, 5 portes et {decors} décors (murs, ascenseur), payants, à prix entiers croissants, dans l'ordre de leurs prérequis`,
				function()
					local etage = Reglages.ETAGES[numero]
					local genres = { generateur = 0, ameliorateur = 0, decor = 0 }
					local precedent, faits = 0, {}
					for rang, achat in etage.achats do
						genres[achat.effet.genre] += 1
						expect(Reglages.ETAGE_DE[achat.id]).to.equal(numero)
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
					expect(genres.decor).to.equal(decors)
				end
			)
		end

		it("vend l'ascenseur à l'étage 2, comme un décor sans revenu, avant les derniers murs", function()
			local ascenseur = Reglages.PAR_ID.ascenseur
			expect(ascenseur).to.be.ok()
			expect(Reglages.ETAGE_DE.ascenseur).to.equal(2)
			expect(ascenseur.effet.genre).to.equal("decor")
			expect(ascenseur.prix > 0).to.equal(true)
		end)

		it("donne à l'étage 2 des machines plus rentables que celles de l'étage 1", function()
			local function valeur(id)
				local effet = Reglages.PAR_ID[id].effet
				return if effet.genre == "generateur" then effet.valeur / effet.periode else 0
			end
			expect(valeur("atelier_cyborgs") > valeur("forge_colosses")).to.equal(true)
			expect(Reglages.ETAGES[2].prix > Reglages.ETAGES[1].prix).to.equal(true)
		end)

		it("range le rez-de-chaussée à l'étage 0, et chaque catalogue à sa place", function()
			expect(Reglages.catalogue(0)).to.equal(Reglages.ACHATS)
			expect(Reglages.catalogue(1)).to.equal(Reglages.ETAGES[1].achats)
			expect(#Reglages.catalogue(99)).to.equal(0)
			expect(Reglages.catalogue(2)).to.equal(Reglages.ETAGES[2].achats)
			expect(#Reglages.CATALOGUE).to.equal(
				#Reglages.ACHATS + #Reglages.ETAGES[1].achats + #Reglages.ETAGES[2].achats
			)
			expect(Reglages.ETAGE_DE.presse_boulons).to.equal(0)
		end)
	end)

	-- Les murs ajoutés (spec 2026-12-16-collecteur-rythme, « Décors et murs ») : l'ordre de déblocage.
	describe("Les murs", function()
		local function rang(liste, id)
			for i, achat in liste do
				if achat.id == id then
					return i
				end
			end
			return nil
		end

		it("ajoute le mur avant au rez-de-chaussée, après le mur du fond, comme un décor sans effet", function()
			local achat = Reglages.PAR_ID.mur_avant
			expect(achat).to.be.ok()
			expect(Reglages.ETAGE_DE.mur_avant).to.equal(0)
			expect(achat.effet.genre).to.equal("decor")
			expect(achat.prerequis[1]).to.equal("mur_fond")
			expect(rang(Reglages.ACHATS, "mur_avant")).to.equal(rang(Reglages.ACHATS, "mur_fond") + 1)
		end)

		for numero = 1, 2 do
			it(
				`ajoute les quatre murs de l'étage {numero}, gauche puis droite puis fond puis avant, après leurs prérequis`,
				function()
					local etage = Reglages.ETAGES[numero].achats
					local ordre = {}
					for _, cote in { "gauche", "droit", "fond", "avant" } do
						table.insert(ordre, `mur_{cote}_etage_{numero}`)
					end
					local precedent = 0
					for _, id in ordre do
						local achat = Reglages.PAR_ID[id]
						expect(achat).to.be.ok()
						expect(Reglages.ETAGE_DE[id]).to.equal(numero)
						expect(achat.effet.genre).to.equal("decor")
						expect(#achat.prerequis >= 1).to.equal(true)
						expect(rang(etage, id) > precedent).to.equal(true)
						precedent = rang(etage, id)
					end
					-- chaque mur suit le précédent (l'ascenseur s'intercale à l'étage 2) : on enchaîne les quatre côtés, le
					-- dernier clôt l'étage
					for i = 2, #ordre do
						local prerequis = Reglages.PAR_ID[ordre[i]].prerequis
						local suit = table.find(prerequis, ordre[i - 1])
							or (
								table.find(prerequis, "ascenseur")
								and table.find(Reglages.PAR_ID.ascenseur.prerequis, ordre[i - 1])
							)
						expect(suit).to.be.ok()
					end
					expect(etage[#etage].id).to.equal(ordre[4])
				end
			)
		end

		it("garde les achats d'étage 1 existants tels quels, avec leurs identifiants", function()
			for _, id in
				{
					"atelier_drones",
					"circuits_dores",
					"atelier_androides",
					"bouclier_plasma",
					"atelier_mechas",
					"turbo",
					"atelier_titans",
					"hologramme",
					"forge_colosses",
					"noyau_quantique",
				}
			do
				expect(Reglages.ETAGE_DE[id]).to.equal(1)
			end
		end)
	end)

	it("porte les valeurs décidées dans la spec", function()
		expect(Reglages.PARCELLES).to.equal(6)
		expect(Reglages.RENAISSANCE).never.to.be.ok()
		expect(Reglages.DONNEES.version).to.equal(3)
		expect(Reglages.HORS_LIGNE).never.to.be.ok()
	end)
end
