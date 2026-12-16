-- Profil sauvegardé : lecture défensive, migration, gain d'absence versé une fois, achat débité une fois.
return function()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local ServerScriptService = game:GetService("ServerScriptService")
	local Reglages = require(ReplicatedStorage.Partage.Reglages)
	local Regles = require(ReplicatedStorage.Partage.Regles)
	local Profils = require(ServerScriptService.Serveur.Profils)

	local JOUEUR, AUTRE = 11, 22

	local function copie(t)
		local c = {}
		for cle, valeur in t do
			c[cle] = if typeof(valeur) == "table" then copie(valeur) else valeur
		end
		return c
	end

	-- Une sauvegarde valable de la version 1 (avant les étages), avec un champ remplacé.
	local function sauvegarde(champ, valeur)
		local s = {
			version = 1,
			argent = 12.5,
			achats = { presse_boulons = true, presse_engrenages = true },
			renaissances = 2,
			dernierDepart = 5000,
			revenu = 6,
		}
		if champ then
			s[champ] = valeur
		end
		return s
	end

	-- Une sauvegarde valable de la version 2, avec un champ remplacé.
	local function sauvegarde2(champ, valeur)
		local s = {
			version = 2,
			argent = 40,
			achats = { presse_boulons = true, atelier_drones = true },
			etages = 1,
			combat = { niveauMax = 3, trophees = 45, pieces = 12, ameliorations = { presse_boulons = 2 } },
			dernierDepart = 5000,
			revenu = 6,
		}
		if champ then
			s[champ] = valeur
		end
		return s
	end

	local function refus(brut)
		local profil, raison = Profils.lire(brut)
		expect(profil).never.to.be.ok()
		return raison
	end

	describe("Lecture", function()
		it("retrouve argent, achats, départ et revenu", function()
			local profil = Profils.lire(sauvegarde2())
			expect(profil.argent).to.equal(40)
			expect(profil.achats.atelier_drones).to.equal(true)
			expect(profil.dernierDepart).to.equal(5000)
			expect(profil.revenu).to.equal(6)
			expect(profil.version).to.equal(Reglages.DONNEES.version)
		end)

		it("accepte le profil d'un nouveau joueur", function()
			expect((Profils.lire(Regles.profilNeuf()))).to.be.ok()
		end)

		it("ne modifie jamais la sauvegarde lue", function()
			local brut = sauvegarde("achats", { presse_engrenages = true })
			Profils.lire(brut)
			expect(brut.achats.presse_boulons).never.to.be.ok()
		end)

		it("refuse, au lieu de repartir de zéro, une sauvegarde illisible", function()
			for _, brut in { 12, "texte", {} } do
				expect(refus(brut)).to.equal("illisible")
			end
			expect(refus(nil)).to.equal("illisible")
			for _, champ in { "argent", "achats", "version" } do
				local brut = sauvegarde()
				brut[champ] = nil
				expect(refus(brut)).to.equal("illisible")
				expect(refus(sauvegarde(champ, "abc"))).to.equal("illisible")
			end
			for _, champ in { "argent", "version" } do
				for _, valeur in { -1, 0 / 0, math.huge, -math.huge } do
					expect(refus(sauvegarde(champ, valeur))).to.equal("illisible")
				end
			end
			expect(refus(sauvegarde("version", 0))).to.equal("illisible")
			expect(refus(sauvegarde("version", 0.5))).to.equal("illisible")
		end)

		it("refuse une sauvegarde d'une version plus récente du jeu", function()
			expect(refus(sauvegarde("version", Reglages.DONNEES.version + 1))).to.equal("plus_recent")
		end)

		it("corrige départ et revenu invalides, sans gain inventé", function()
			for _, valeur in { "abc", -5, 0 / 0, math.huge } do
				expect(Profils.lire(sauvegarde("dernierDepart", valeur)).dernierDepart).to.equal(0)
				local revenu = Profils.lire(sauvegarde2("revenu", valeur)).revenu -- v2 : la migration v1 l'oublie déjà
				expect(revenu).to.equal(Regles.revenuParSeconde(sauvegarde2().achats))
			end
		end)

		it("rend toujours l'achat offert, et ne garde que des achats vrais", function()
			local profil = Profils.lire(sauvegarde("achats", { presse_engrenages = true, portail = "oui", [3] = true }))
			expect(profil.achats.presse_boulons).to.equal(true)
			expect(profil.achats.presse_engrenages).to.equal(true)
			expect(profil.achats.portail).never.to.be.ok()
			expect(profil.achats[3]).never.to.be.ok()
		end)

		it("garde un achat retiré du catalogue (il peut y revenir)", function()
			expect(Profils.lire(sauvegarde("achats", { disparu = true })).achats.disparu).to.equal(true)
		end)
	end)

	describe("Version 2 : étages et combats", function()
		it(
			"migre la version 1 : aucun étage, combats à zéro, revenu recalculé sans renaissance, renaissances laissées",
			function()
				local brut = sauvegarde()
				local profil = Profils.lire(brut)
				expect(profil.version).to.equal(Reglages.DONNEES.version)
				expect(profil.argent).to.equal(12.5)
				expect(profil.achats.presse_engrenages).to.equal(true)
				expect(profil.dernierDepart).to.equal(5000)
				-- Le revenu v1 comptait le multiplicateur de renaissance : il est recalculé depuis les achats.
				expect(profil.revenu).to.equal(Regles.revenuParSeconde(brut.achats))
				expect(profil.revenu ~= 6).to.equal(true)
				expect(profil.etages).to.equal(0)
				expect(profil.combat.niveauMax).to.equal(0)
				expect(profil.combat.trophees).to.equal(0)
				expect(profil.combat.pieces).to.equal(0)
				expect(next(profil.combat.ameliorations)).never.to.be.ok()
				expect(profil.renaissances).to.equal(2) -- laissé, jamais lu
				expect(brut.version).to.equal(1) -- la sauvegarde lue est intacte
				expect(brut.etages).never.to.be.ok()
			end
		)

		it("migre aussi une version 1 sans champ renaissances", function()
			local brut = sauvegarde()
			brut.renaissances = nil
			expect(Profils.lire(brut).etages).to.equal(0)
		end)

		it("retrouve étages, achats d'étage et progression des combats", function()
			local profil = Profils.lire(sauvegarde2())
			expect(profil.etages).to.equal(1)
			expect(profil.achats.atelier_drones).to.equal(true)
			expect(profil.combat.niveauMax).to.equal(3)
			expect(profil.combat.trophees).to.equal(45)
			expect(profil.combat.pieces).to.equal(12)
			expect(profil.combat.ameliorations.presse_boulons).to.equal(2)
			expect(profil.renaissances).never.to.be.ok()
		end)

		it("refuse une version 2 dont étages ou combats sont abîmés", function()
			for _, valeur in { "abc", -1, 0.5, 0 / 0, math.huge } do
				expect(refus(sauvegarde2("etages", valeur))).to.equal("illisible")
			end
			expect(refus(sauvegarde2("etages", nil))).to.equal("illisible")
			expect(refus(sauvegarde2("combat", nil))).to.equal("illisible")
			expect(refus(sauvegarde2("combat", "abc"))).to.equal("illisible")
			for _, champ in { "niveauMax", "trophees", "pieces", "ameliorations" } do
				local brut = sauvegarde2()
				brut.combat[champ] = nil
				expect(refus(brut)).to.equal("illisible")
				brut.combat[champ] = -3
				expect(refus(brut)).to.equal("illisible")
			end
		end)

		it("oublie seule une amélioration illisible", function()
			local brut = sauvegarde2()
			brut.combat.ameliorations = { presse_boulons = 2, presse_engrenages = "x", atelier_cables = -1, [4] = 1 }
			local ameliorations = Profils.lire(brut).combat.ameliorations
			expect(ameliorations.presse_boulons).to.equal(2)
			expect(ameliorations.presse_engrenages).never.to.be.ok()
			expect(ameliorations.atelier_cables).never.to.be.ok()
			expect(ameliorations[4]).never.to.be.ok()
		end)

		it("garde un étage au-delà de ceux du jeu (il peut y revenir)", function()
			expect(Profils.lire(sauvegarde2("etages", 7)).etages).to.equal(7)
		end)
	end)

	describe("Version 3 : collecteur", function()
		it("migre les versions 1 et 2 avec un collecteur vide, sans toucher à l'argent", function()
			for _, brut in { sauvegarde(), sauvegarde2() } do
				local profil = Profils.lire(brut)
				expect(profil.version).to.equal(3)
				expect(profil.collecteur).to.equal(0)
				expect(profil.argent).to.equal(brut.argent)
				expect(brut.collecteur).never.to.be.ok() -- la sauvegarde lue est intacte
			end
		end)

		it("donne un collecteur vide à un nouveau joueur", function()
			expect(Regles.profilNeuf().collecteur).to.equal(0)
		end)

		it("retrouve le montant du collecteur au retour", function()
			local brut = sauvegarde2()
			brut.version, brut.collecteur = 3, 1234.5
			expect(Profils.lire(brut).collecteur).to.equal(1234.5)
		end)

		it("refuse une version 3 dont le collecteur est abîmé", function()
			for _, valeur in { "abc", -1, 0 / 0, math.huge } do
				local brut = sauvegarde2()
				brut.version, brut.collecteur = 3, valeur
				expect(refus(brut)).to.equal("illisible")
			end
			local sans = sauvegarde2()
			sans.version = 3
			expect(refus(sans)).to.equal("illisible")
		end)
	end)

	describe("Vidage du collecteur", function()
		it("fait passer tout le collecteur dans l'argent et rend le montant", function()
			local profil = Regles.profilNeuf()
			profil.argent, profil.collecteur = 10, 32.5
			expect(Profils.vider(profil)).to.equal(32.5)
			expect(profil.argent).to.equal(42.5)
			expect(profil.collecteur).to.equal(0)
		end)

		it("ne fait rien d'un collecteur vide", function()
			local profil = Regles.profilNeuf()
			profil.argent = 10
			expect(Profils.vider(profil)).to.equal(0)
			expect(profil.argent).to.equal(10)
		end)

		it("ne laisse pas acheter avec l'argent du collecteur", function()
			local profil = Regles.profilNeuf()
			profil.collecteur = 1e9
			expect(Profils.acheter(profil, "presse_engrenages", JOUEUR, JOUEUR)).to.equal("trop_pauvre")
			expect(profil.collecteur).to.equal(1e9)
		end)
	end)

	describe("Migration", function()
		local migrations = {
			[1] = function(t)
				t.pieces = t.argent
				return t
			end,
			[2] = function(t)
				t.pieces += 1
				return t
			end,
		}

		it("enchaîne les versions dans l'ordre", function()
			expect(Profils.migrer({ version = 1, argent = 5 }, 3, migrations).pieces).to.equal(6)
		end)

		it("refuse s'il manque une étape", function()
			expect(Profils.migrer({ version = 1, argent = 5 }, 4, migrations)).never.to.be.ok()
		end)
	end)

	describe("Gain d'absence", function()
		it("est crédité à l'arrivée : 36 000 pour 10/s et 6 h", function()
			local profil = Profils.lire(sauvegarde2("revenu", 10))
			local gain, duree = Profils.arriver(profil, 5000 + 6 * 3600)
			expect(gain).to.equal(36000)
			expect(duree).to.equal(6 * 3600) -- durée réelle, avant plafond
			expect(profil.argent).to.equal(40 + 36000)
		end)

		it("n'est versé qu'une fois, même si le joueur revient tout de suite", function()
			local profil = Profils.lire(sauvegarde())
			Profils.arriver(profil, 10000)
			expect((Profils.arriver(profil, 10000))).to.equal(0)
			Profils.dater(profil, 10050)
			local argent = profil.argent
			expect((Profils.arriver(profil, 10050))).to.equal(0)
			expect(profil.argent).to.equal(argent)
		end)

		it("n'est pas repayé après un crash : la sauvegarde périodique est déjà datée", function()
			local profil = Profils.lire(sauvegarde())
			Profils.arriver(profil, 10000)
			Profils.dater(profil, 10300) -- sauvegarde périodique, puis crash sans départ
			local relu = Profils.lire(copie(profil))
			local _, duree = Profils.arriver(relu, 10400)
			expect(duree).to.equal(100)
		end)

		it("est rejoué à l'identique si le serveur tombe avant toute sauvegarde", function()
			local brut = sauvegarde()
			local premier = Profils.arriver(Profils.lire(copie(brut)), 10000)
			local second = Profils.arriver(Profils.lire(copie(brut)), 10000)
			expect(premier > 0).to.equal(true)
			expect(second).to.equal(premier)
		end)

		it("vaut 0 au premier passage, ou si l'horloge recule", function()
			local gain, duree = Profils.arriver(Regles.profilNeuf(), 10000)
			expect(gain).to.equal(0)
			expect(duree).to.equal(0)
			gain, duree = Profils.arriver(Profils.lire(sauvegarde()), 4000)
			expect(gain).to.equal(0)
			expect(duree).to.equal(0)
		end)

		it("se calcule au départ avec le revenu du moment", function()
			local profil = Regles.profilNeuf()
			profil.achats.presse_engrenages = true
			Profils.dater(profil, 777)
			expect(profil.dernierDepart).to.equal(777)
			expect(profil.revenu).to.equal(3)
		end)
	end)

	describe("Achat", function()
		local PRIX = Reglages.PAR_ID.presse_engrenages.prix

		local function riche(argent)
			local profil = Regles.profilNeuf()
			profil.argent = argent
			return profil
		end

		it("débite le prix exact et marque l'achat", function()
			local profil = riche(PRIX + 3)
			expect(Profils.acheter(profil, "presse_engrenages", JOUEUR, JOUEUR)).never.to.be.ok()
			expect(profil.argent).to.equal(3)
			expect(profil.achats.presse_engrenages).to.equal(true)
		end)

		it("ne débite qu'une fois pour deux contacts simultanés", function()
			local profil = riche(PRIX * 3)
			Profils.acheter(profil, "presse_engrenages", JOUEUR, JOUEUR)
			expect(Profils.acheter(profil, "presse_engrenages", JOUEUR, JOUEUR)).to.equal("deja_achete")
			expect(profil.argent).to.equal(PRIX * 2)
		end)

		it("ne débite rien à chaque refus", function()
			local function essai(argent, id, proprietaire, attendu)
				local profil = riche(argent)
				expect(Profils.acheter(profil, id, JOUEUR, proprietaire)).to.equal(attendu)
				expect(profil.argent).to.equal(argent)
				expect(profil.achats[id]).never.to.be.ok()
			end
			essai(PRIX - 1, "presse_engrenages", JOUEUR, "trop_pauvre")
			essai(1e9, "presse_engrenages", AUTRE, "parcelle_etrangere")
			essai(1e9, "presse_engrenages", 0, "parcelle_etrangere")
			essai(1e9, "atelier_cables", JOUEUR, "prerequis_manquant")
			essai(1e9, "inconnu", JOUEUR, "inconnu")
		end)

		it("achète l'étage : prix débité, étages + 1, achats inchangés", function()
			local profil = riche(Reglages.ETAGES[1].prix + 5)
			for _, achat in Reglages.ACHATS do
				profil.achats[achat.id] = true
			end
			expect(Profils.acheter(profil, "etage_1", JOUEUR, JOUEUR)).never.to.be.ok()
			expect(profil.argent).to.equal(5)
			expect(profil.etages).to.equal(1)
			expect(profil.achats.etage_1).never.to.be.ok()
			expect(Profils.acheter(profil, "etage_1", JOUEUR, JOUEUR)).to.equal("deja_achete")
			expect(profil.argent).to.equal(5)
		end)
	end)
end
