-- Catalogue : identifiants, prix, catégories et chaînes de déblocage (spec 2026-12-17-progression-parallele).
return function()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local Reglages = require(ReplicatedStorage.Partage.Reglages)

	-- Les chaînes attendues de chaque niveau (0 : rez-de-chaussée), dans l'ordre de déblocage.
	local CHAINES = {
		[0] = {
			usine = {
				"presse_boulons",
				"presse_engrenages",
				"atelier_cables",
				"atelier_moteurs",
				"atelier_batteries",
				"atelier_capteurs",
				"atelier_bras",
				"atelier_chassis",
				"atelier_cerveaux",
				"chaine_robots",
			},
			buffer = {
				"polissage",
				"peinture",
				"soudure",
				"vernis",
				"calibrage",
				"programmation",
				"chromage",
				"blindage",
				"emballage",
				"certification",
			},
			utilitaire = { "portail", "mur_gauche", "mur_droit", "mur_fond", "mur_avant", "portail_securite" },
			arme = { "cuve", "antenne", "cheminee", "panneaux_solaires", "entrepot" },
		},
		-- Étages 1 et 2 (spec 2026-12-17-armes-etages) : 9 usines et 10 buffers comme au rez (les cinq premiers de chaque
		-- chaîne existaient avant), la potion en tête des utilitaires (après l'ascenseur à l'étage 2) et une arme.
		[1] = {
			usine = {
				"atelier_drones",
				"atelier_androides",
				"atelier_mechas",
				"atelier_titans",
				"forge_colosses",
				"atelier_automates",
				"atelier_exosquelettes",
				"atelier_golems",
				"forge_goliaths",
			},
			buffer = {
				"circuits_dores",
				"bouclier_plasma",
				"turbo",
				"hologramme",
				"noyau_quantique",
				"refroidissement_azote",
				"gyroscopes",
				"gravure_laser",
				"alliage_titane",
				"ia_embarquee",
			},
			utilitaire = {
				"potion_vitesse",
				"mur_gauche_etage_1",
				"mur_droit_etage_1",
				"mur_fond_etage_1",
				"mur_avant_etage_1",
			},
			arme = { "tronconneuse" },
		},
		[2] = {
			usine = {
				"atelier_cyborgs",
				"atelier_sentinelles",
				"atelier_gardiens",
				"fonderie_geants",
				"forge_leviathans",
				"atelier_mastodontes",
				"atelier_behemoths",
				"atelier_hydres",
				"forge_dragons",
			},
			buffer = {
				"aimants_supra",
				"reacteur_fusion",
				"nanites",
				"matrice_neurale",
				"singularite",
				"cristaux_energie",
				"coeur_antimatiere",
				"distorsion_temporelle",
				"conscience_artificielle",
				"etoile_naine",
			},
			arme = { "lance_eclairs" },
			utilitaire = {
				"ascenseur",
				"potion_force",
				"mur_gauche_etage_2",
				"mur_droit_etage_2",
				"mur_fond_etage_2",
				"mur_avant_etage_2",
			},
		},
	}

	-- Les quatre murs d'un niveau, dans l'ordre de leur chaîne : les jalons des décorations.
	local function murs(niveau)
		if niveau == 0 then
			return { "mur_gauche", "mur_droit", "mur_fond", "mur_avant" }
		end
		local liste = {}
		for _, cote in { "gauche", "droit", "fond", "avant" } do
			table.insert(liste, `mur_{cote}_etage_{niveau}`)
		end
		return liste
	end

	-- Les achats d'une catégorie à ce niveau, dans l'ordre du catalogue.
	local function deCategorie(niveau, categorie)
		local liste = {}
		for _, achat in Reglages.catalogue(niveau) do
			if achat.categorie == categorie then
				table.insert(liste, achat)
			end
		end
		return liste
	end

	describe("Catalogue", function()
		it("compte 34 achats payants au rez-de-chaussée et un seul offert, en premier", function()
			expect(#Reglages.ACHATS).to.equal(35)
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

		it("garde tous les identifiants déjà sauvegardés (aucun renommé ni retiré)", function()
			local anciens = {}
			for niveau = 0, 2 do
				for _, chaine in CHAINES[niveau] do
					for _, id in chaine do
						table.insert(anciens, id)
					end
				end
			end
			for _, id in { "bureau", "statue_robot" } do
				table.insert(anciens, id)
			end
			for _, id in anciens do
				if not Reglages.PAR_ID[id] then
					error(`{id} a disparu du catalogue`)
				end
			end
		end)

		it("a des prix entiers et positifs, sauf l'achat offert", function()
			for _, achat in Reglages.CATALOGUE do
				expect(achat.prix % 1).to.equal(0)
				expect(achat.prix > 0).to.equal(achat.id ~= "presse_boulons")
			end
			for _, etage in Reglages.ETAGES do
				expect(etage.prix % 1 == 0 and etage.prix > 0).to.equal(true)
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

	-- Critère : une catégorie par achat (usines, buffers, utilitaires, armes, décorations) et le bouton d'étage.
	describe("Catégories", function()
		local GENRE =
			{ usine = "generateur", buffer = "ameliorateur", arme = "arme", utilitaire = "decor", decoration = "decor" }

		it("donne à chaque achat une catégorie qui va avec son effet", function()
			for _, achat in Reglages.CATALOGUE do
				local genre = GENRE[achat.categorie]
				if genre ~= achat.effet.genre then
					error(`{achat.id} : catégorie {tostring(achat.categorie)}, effet {achat.effet.genre}`)
				end
			end
		end)

		it("range chaque bouton d'étage dans la catégorie « etage »", function()
			for _, etage in Reglages.ETAGES do
				expect(etage.categorie).to.equal("etage")
			end
		end)

		it(
			"a une arme par étage, la tronçonneuse (corps à corps) à l'étage 1 et le lance-éclairs (tir) au 2",
			function()
				for niveau = 1, #Reglages.ETAGES do
					expect(#deCategorie(niveau, "arme")).to.equal(1)
				end
				expect(Reglages.PAR_ID.tronconneuse.effet.arme.distance).to.equal(false)
				expect(Reglages.PAR_ID.lance_eclairs.effet.arme.distance).to.equal(true)
			end
		)
	end)

	-- Critère 2 : acheter un élément d'une chaîne débloque le suivant de cette chaîne, sans rien exiger des autres.
	describe("Chaînes", function()
		for niveau = 0, 2 do
			for categorie, attendue in CHAINES[niveau] do
				it(
					`niveau {niveau}, {categorie} : {table.concat(attendue, " -> ")}, chacun après le précédent seul`,
					function()
						local chaine = deCategorie(niveau, categorie)
						expect(#chaine).to.equal(#attendue)
						for rang, achat in chaine do
							expect(achat.id).to.equal(attendue[rang])
							expect(Reglages.ETAGE_DE[achat.id]).to.equal(niveau)
							if rang == 1 then
								expect(#achat.prerequis).to.equal(0) -- le premier n'attend que son niveau
							else
								expect(#achat.prerequis).to.equal(1)
								expect(achat.prerequis[1]).to.equal(attendue[rang - 1])
							end
						end
					end
				)
			end
		end

		it("a des prix croissants le long de chaque chaîne", function()
			for niveau = 0, 2 do
				for categorie in CHAINES[niveau] do
					local precedent = -1
					for _, achat in deCategorie(niveau, categorie) do
						if achat.prix <= precedent then
							error(`{achat.id} coûte moins que son prédécesseur`)
						end
						precedent = achat.prix
					end
				end
			end
		end)

		it("n'a pas de cycle, et l'ordre du catalogue respecte les prérequis", function()
			for niveau = 0, 2 do
				local faits = {}
				for _, achat in Reglages.catalogue(niveau) do
					for _, prerequis in achat.prerequis do
						expect(faits[prerequis]).to.equal(true)
						expect(Reglages.ETAGE_DE[prerequis]).to.equal(niveau)
					end
					faits[achat.id] = true
				end
			end
		end)
	end)

	-- Critère 3 : 4 décorations par niveau ; la k-ième au k-ième mur du niveau ; la 4e est la grande.
	describe("Décorations", function()
		for niveau = 0, 2 do
			it(`niveau {niveau} : 4 décorations, la k-ième débloquée par le k-ième mur seul`, function()
				local decorations = deCategorie(niveau, "decoration")
				expect(#decorations).to.equal(4)
				for rang, achat in decorations do
					expect(#achat.prerequis).to.equal(1)
					expect(achat.prerequis[1]).to.equal(murs(niveau)[rang])
				end
			end)
		end

		it("au rez-de-chaussée, compte le bureau et la statue (la 4e, la grande) parmi les quatre", function()
			local decorations = deCategorie(0, "decoration")
			local ids = {}
			for _, achat in decorations do
				ids[achat.id] = true
			end
			expect(ids.bureau).to.equal(true)
			expect(decorations[4].id).to.equal("statue_robot")
		end)
	end)

	describe("Étages", function()
		it("sont deux, l'étage 1 puis l'étage 2", function()
			expect(#Reglages.ETAGES).to.equal(2)
			expect(Reglages.ETAGES[1].id).to.equal("etage_1")
			expect(Reglages.ETAGES[2].id).to.equal("etage_2")
			expect(Reglages.ETAGE_PAR_ID.etage_2).to.equal(2)
		end)

		for numero, utilitaires in { 5, 6 } do
			it(
				`l'étage {numero} a 9 usines, 10 buffers, {utilitaires} utilitaires (potion, murs, ascenseur), 1 arme et 4 décorations`,
				function()
					local compte = {}
					for _, achat in Reglages.ETAGES[numero].achats do
						compte[achat.categorie] = (compte[achat.categorie] or 0) + 1
						expect(Reglages.ETAGE_DE[achat.id]).to.equal(numero)
					end
					expect(compte.usine).to.equal(9)
					expect(compte.buffer).to.equal(10)
					expect(compte.utilitaire).to.equal(utilitaires)
					expect(compte.arme).to.equal(1)
					expect(compte.decoration).to.equal(4)
				end
			)
		end

		it(
			"vend l'ascenseur à l'étage 2, comme un utilitaire sans revenu, premier de sa chaîne, avant les murs",
			function()
				local ascenseur = Reglages.PAR_ID.ascenseur
				expect(ascenseur).to.be.ok()
				expect(Reglages.ETAGE_DE.ascenseur).to.equal(2)
				expect(ascenseur.effet.genre).to.equal("decor")
				expect(ascenseur.categorie).to.equal("utilitaire")
				expect(#ascenseur.prerequis).to.equal(0)
				expect(Reglages.PAR_ID.potion_force.prerequis[1]).to.equal("ascenseur")
				expect(Reglages.PAR_ID.mur_gauche_etage_2.prerequis[1]).to.equal("potion_force")
				expect(ascenseur.prix > 0).to.equal(true)
			end
		)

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

	-- Décision de l'utilisateur (2026-12-17) : plus on monte, plus les étages sont chers, à tous les niveaux.
	describe("Plus on monte, plus c'est cher", function()
		it(
			"le bouton de l'étage 1 coûte au moins 1,9 M, celui de chaque étage suivant au moins 2 fois plus",
			function()
				expect(Reglages.ETAGES[1].prix >= 1900000).to.equal(true)
				for numero = 2, #Reglages.ETAGES do
					expect(Reglages.ETAGES[numero].prix >= 2 * Reglages.ETAGES[numero - 1].prix).to.equal(true)
				end
			end
		)

		it(
			"dans chaque catégorie, le moins cher d'un étage coûte au moins 2 fois le plus cher du dessous",
			function()
				for niveau = 1, #Reglages.ETAGES do
					for _, categorie in { "usine", "buffer", "utilitaire", "arme", "decoration" } do
						local plusCherDessous = 0
						for _, achat in deCategorie(niveau - 1, categorie) do
							plusCherDessous = math.max(plusCherDessous, achat.prix)
						end
						for _, achat in deCategorie(niveau, categorie) do
							if achat.prix < 2 * plusCherDessous then
								error(
									`{achat.id} ({achat.prix}) : moins de 2 fois {plusCherDessous}, le plus cher du dessous`
								)
							end
						end
					end
				end
			end
		)
	end)

	it("porte les valeurs décidées dans la spec", function()
		expect(Reglages.PARCELLES).to.equal(6)
		expect(Reglages.RENAISSANCE).never.to.be.ok()
		expect(Reglages.DONNEES.version).to.equal(5) -- 4 : combats tour par tour, 5 : tower defense ; les identifiants d'achat n'ont pas changé
		expect(Reglages.HORS_LIGNE).never.to.be.ok()
	end)
end
