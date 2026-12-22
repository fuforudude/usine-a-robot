-- Profil sauvegardé : lecture défensive, migration, achat débité une fois.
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
		it("retrouve argent, achats et départ (ancien champ gardé)", function()
			local profil = Profils.lire(sauvegarde2())
			expect(profil.argent).to.equal(40)
			expect(profil.achats.atelier_drones).to.equal(true)
			expect(profil.dernierDepart).to.equal(5000)
			expect(profil.revenu).never.to.be.ok() -- plus gardé : se recalcule depuis les achats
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

		it("corrige un départ invalide, sans gain inventé", function()
			for _, valeur in { "abc", -5, 0 / 0, math.huge } do
				expect(Profils.lire(sauvegarde("dernierDepart", valeur)).dernierDepart).to.equal(0)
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
		it("migre la version 1 : aucun étage, combats à zéro, renaissances laissées", function()
			local brut = sauvegarde()
			local profil = Profils.lire(brut)
			expect(profil.version).to.equal(Reglages.DONNEES.version)
			expect(profil.argent).to.equal(12.5)
			expect(profil.achats.presse_engrenages).to.equal(true)
			expect(profil.dernierDepart).to.equal(5000)
			expect(profil.etages).to.equal(0)
			expect(profil.combat.etapeMax).to.equal(0)
			expect(profil.combat.pieces).to.equal(0)
			expect(next(profil.combat.robots)).never.to.be.ok()
			expect(profil.renaissances).to.equal(2) -- laissé, jamais lu
			expect(brut.version).to.equal(1) -- la sauvegarde lue est intacte
			expect(brut.etages).never.to.be.ok()
		end)

		it("migre aussi une version 1 sans champ renaissances", function()
			local brut = sauvegarde()
			brut.renaissances = nil
			expect(Profils.lire(brut).etages).to.equal(0)
		end)

		it("retrouve étages et achats d'étage", function()
			local profil = Profils.lire(sauvegarde2())
			expect(profil.etages).to.equal(1)
			expect(profil.achats.atelier_drones).to.equal(true)
			expect(profil.renaissances).never.to.be.ok()
		end)

		it("refuse une version 2 dont les étages sont abîmés", function()
			for _, valeur in { "abc", -1, 0.5, 0 / 0, math.huge } do
				expect(refus(sauvegarde2("etages", valeur))).to.equal("illisible")
			end
			expect(refus(sauvegarde2("etages", nil))).to.equal("illisible")
		end)

		it("garde un étage au-delà de ceux du jeu (il peut y revenir)", function()
			expect(Profils.lire(sauvegarde2("etages", 7)).etages).to.equal(7)
		end)
	end)

	-- Spec 2026-12-18-v3-combat-tour-par-tour, critère 9 : la progression de combat V2 repart à zéro, l'usine est intacte.
	describe("Version 4 : combats tour par tour", function()
		local function ancienne()
			return {
				version = 3,
				argent = 1234.5,
				collecteur = 77,
				achats = { presse_boulons = true, presse_engrenages = true, atelier_drones = true, cuve = true },
				etages = 1,
				combat = { niveauMax = 7, trophees = 210, pieces = 95, ameliorations = { presse_boulons = 3 } },
				dernierDepart = 42,
			}
		end

		it("migre une ancienne sauvegarde : combats V2 remis à zéro, usine intacte", function()
			local brut = ancienne()
			local profil = assert(Profils.lire(brut))
			expect(profil.version).to.equal(Reglages.DONNEES.version)
			expect(profil.combat.etapeMax).to.equal(0)
			expect(profil.combat.pieces).to.equal(0)
			expect(next(profil.combat.robots)).never.to.be.ok()
			expect((profil.combat :: any).trophees).never.to.be.ok()
			expect(profil.argent).to.equal(1234.5)
			expect(profil.collecteur).to.equal(77)
			expect(profil.etages).to.equal(1)
			expect(profil.achats.atelier_drones).to.equal(true)
			expect(profil.achats.cuve).to.equal(true)
			expect(profil.dernierDepart).to.equal(42)
			expect(brut.combat.niveauMax).to.equal(7) -- la sauvegarde lue est intacte
		end)

		it("migre aussi une ancienne sauvegarde dont le combat V2 est abîmé (il est remplacé)", function()
			local brut = ancienne()
			brut.combat = "abc"
			expect(assert(Profils.lire(brut)).combat.etapeMax).to.equal(0)
		end)

		it("relit une progression V4 sauvegardée, telle quelle", function()
			local profil = assert(Profils.lire(ancienne()))
			profil.combat.etapeMax, profil.combat.pieces = 12, 30
			profil.combat.robots.presse_boulons =
				{ niveau = 4, xp = 17, rangs = { base = 2, speciale = 1, passive = 0 } }
			local relu = assert(Profils.lire(copie(profil)))
			expect(relu.combat.etapeMax).to.equal(12)
			expect(relu.combat.pieces).to.equal(30)
			local p = relu.combat.robots.presse_boulons
			expect(p.niveau).to.equal(4)
			expect(p.xp).to.equal(17)
			expect(p.rangs.base).to.equal(2)
			expect(p.rangs.speciale).to.equal(1)
		end)

		it("refuse une progression V4 dont un champ essentiel est abîmé", function()
			for _, champ in { "etapeMax", "pieces", "robots" } do
				for _, valeur in { "x", -1, 0 / 0 } do
					local brut = copie(assert(Profils.lire(ancienne())))
					brut.combat[champ] = valeur
					expect(refus(brut)).to.equal("illisible")
				end
			end
		end)

		it("oublie seul un robot illisible ; un rang illisible vaut 0 ; niveaux et rangs bornés", function()
			local brut = copie(assert(Profils.lire(ancienne())))
			brut.combat.robots = {
				presse_boulons = { niveau = 99, xp = 3, rangs = { base = "x", speciale = 40, passive = 1 } },
				presse_engrenages = { niveau = 0, xp = 0, rangs = {} },
				atelier_cables = "abc",
				[4] = { niveau = 1, xp = 0, rangs = {} },
			}
			local robots = assert(Profils.lire(brut)).combat.robots
			expect(robots.presse_boulons.niveau).to.equal(Reglages.COMBAT.niveauMax)
			expect(robots.presse_boulons.rangs.base).to.equal(0)
			expect(robots.presse_boulons.rangs.speciale).to.equal(Reglages.COMBAT.amelioration.rangMax)
			expect(robots.presse_boulons.rangs.passive).to.equal(1)
			expect(robots.presse_engrenages).never.to.be.ok()
			expect(robots.atelier_cables).never.to.be.ok()
			expect(robots[4]).never.to.be.ok()
		end)
	end)

	-- Spec 2026-12-22-tower-defense : « Un profil V3 actuel se charge sans rien perdre. »
	describe("Version 5 : tower defense", function()
		local function v4()
			return {
				version = 4,
				argent = 987.25,
				collecteur = 12,
				achats = { presse_boulons = true, presse_engrenages = true, cuve = true },
				etages = 1,
				combat = {
					etapeMax = 9,
					pieces = 55,
					robots = {
						presse_boulons = { niveau = 6, xp = 41, rangs = { base = 3, speciale = 2, passive = 1 } },
					},
				},
				dernierDepart = 42,
			}
		end

		it("migre une sauvegarde V4 sans rien perdre : combats, usine et argent intacts", function()
			local brut = v4()
			local profil = assert(Profils.lire(brut))
			expect(profil.version).to.equal(5)
			expect(profil.towerDefense.cartesFinies).to.equal(0)
			expect(next(profil.towerDefense.records)).never.to.be.ok()
			expect(profil.argent).to.equal(987.25)
			expect(profil.collecteur).to.equal(12)
			expect(profil.etages).to.equal(1)
			expect(profil.achats.cuve).to.equal(true)
			expect(profil.combat.etapeMax).to.equal(9)
			expect(profil.combat.pieces).to.equal(55)
			local robot = profil.combat.robots.presse_boulons
			expect(robot.niveau).to.equal(6)
			expect(robot.xp).to.equal(41)
			expect(robot.rangs.base).to.equal(3)
			expect(robot.rangs.speciale).to.equal(2)
			expect(robot.rangs.passive).to.equal(1)
			expect(profil.dernierDepart).to.equal(42)
			expect((brut :: any).towerDefense).never.to.be.ok() -- la sauvegarde lue est intacte
		end)

		it("relit cartes finies et records tels quels, oublie seul un record illisible", function()
			local profil = assert(Profils.lire(v4()))
			profil.towerDefense = {
				cartesFinies = 2,
				records = { decharge = 31, ville = 0 / 0 },
				aClasser = { decharge = true, ville = true },
			}
			local relu = assert(Profils.lire(copie(profil))).towerDefense
			expect(relu.cartesFinies).to.equal(2)
			expect(relu.records.decharge).to.equal(31)
			expect(relu.records.ville).never.to.be.ok()
			expect(relu.aClasser.decharge).to.equal(true) -- encore à écrire au classement
			expect(relu.aClasser.ville).never.to.be.ok()
		end)

		it("refuse une progression de tower defense abîmée, sans la remplacer par zéro", function()
			for _, abime in { "x", {}, { cartesFinies = -1, records = {} }, { cartesFinies = 1 } } do
				local brut = copie(assert(Profils.lire(v4())))
				brut.towerDefense = abime
				expect(refus(brut)).to.equal("illisible")
			end
		end)
	end)

	describe("Version 3 : collecteur", function()
		it("migre les versions 1 et 2 avec un collecteur vide, sans toucher à l'argent", function()
			for _, brut in { sauvegarde(), sauvegarde2() } do
				local profil = Profils.lire(brut)
				expect(profil.version).to.equal(Reglages.DONNEES.version)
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

	describe("Départ", function()
		it("garde l'ancien champ dernierDepart tel quel, sans le lire ni le modifier", function()
			local profil = Profils.lire(sauvegarde2())
			expect(profil.dernierDepart).to.equal(5000)
			expect(Profils.dater).never.to.be.ok()
			expect(Profils.arriver).never.to.be.ok()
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

	-- Spec 2026-12-16-armes-course-portail : les 5 décors devenus armes gardent leurs identifiants, sans migration.
	describe("Armes et portail de sécurité", function()
		it("garde les anciens décors achetés : ils deviennent des porte-armes, sans perte ni migration", function()
			local anciens = { "cuve", "antenne", "cheminee", "panneaux_solaires", "entrepot", "bureau", "statue_robot" }
			local brut = {
				version = 3,
				argent = 10,
				collecteur = 0,
				achats = { presse_boulons = true },
				etages = 0,
				combat = { niveauMax = 0, trophees = 0, pieces = 0, ameliorations = {} },
				dernierDepart = 0,
			}
			for _, id in anciens do
				brut.achats[id] = true
			end
			local profil = assert(Profils.lire(brut))
			for _, id in anciens do
				expect(profil.achats[id]).to.equal(true)
			end
			expect(Reglages.PAR_ID.cuve.effet.genre).to.equal("arme")
		end)

		it("sauvegarde le portail de sécurité et les armes comme les autres achats", function()
			local profil = Regles.profilNeuf()
			profil.argent = 1e9
			for _, achat in Reglages.ACHATS do
				if achat.id ~= "portail_securite" then
					profil.achats[achat.id] = true
				end
			end
			expect(Profils.acheter(profil, "portail_securite", JOUEUR, JOUEUR)).never.to.be.ok()
			expect(profil.achats.portail_securite).to.equal(true)
			expect(Profils.lire(copie(profil)).achats.portail_securite).to.equal(true)
		end)
	end)

	-- Étage 2 (spec 2026-12-17-etage-2-ascenseur, critère 7) : aucun changement de forme, donc pas de migration.
	describe("Étage 2 et ascenseur", function()
		local function tout(etages)
			local achats = {}
			for n = 0, etages do
				for _, achat in Reglages.catalogue(n) do
					achats[achat.id] = true
				end
			end
			return achats
		end

		it("garde la version du profil : une sauvegarde d'avant l'étage 2 se lit telle quelle", function()
			local avant = {
				version = 3,
				argent = 1e8,
				collecteur = 5,
				achats = tout(1),
				etages = 1,
				combat = {
					niveauMax = 0,
					trophees = 0,
					pieces = 0,
					ameliorations = {},
				},
				dernierDepart = 0,
			}
			local profil = assert(Profils.lire(copie(avant)))
			expect(profil.etages).to.equal(1)
			expect(profil.argent).to.equal(1e8)
			expect(profil.achats.mur_avant_etage_1).to.equal(true)
			expect(Regles.boutonVisible("etage_2", profil.achats, profil.etages)).to.equal(true)
		end)

		it("sauvegarde l'étage 2 et l'ascenseur comme les autres achats", function()
			local profil = assert(Profils.lire({
				version = 3,
				argent = 1e15,
				collecteur = 0,
				achats = tout(1),
				etages = 1,
				combat = {
					niveauMax = 0,
					trophees = 0,
					pieces = 0,
					ameliorations = {},
				},
				dernierDepart = 0,
			}))
			expect(Profils.acheter(profil, "etage_2", JOUEUR, JOUEUR)).never.to.be.ok()
			for _, achat in Reglages.ETAGES[2].achats do
				expect(Profils.acheter(profil, achat.id, JOUEUR, JOUEUR)).never.to.be.ok()
			end
			local relu = assert(Profils.lire(copie(profil)))
			expect(relu.etages).to.equal(2)
			expect(relu.achats.ascenseur).to.equal(true)
			expect(Regles.etageComplet(2, relu.achats)).to.equal(true)
		end)
	end)

	-- Progression en chaînes (spec 2026-12-17-progression-parallele, critère 7) : mêmes identifiants, même forme, donc
	-- aucune migration ; un achat fait avec les anciens prérequis (« hors ordre ») est gardé et ne bloque rien.
	describe("Chaînes parallèles", function()
		local function ancienne(achats, etages)
			return {
				version = 3,
				argent = 1e18,
				collecteur = 0,
				achats = achats,
				etages = etages,
				combat = { niveauMax = 0, trophees = 0, pieces = 0, ameliorations = {} },
				dernierDepart = 0,
			}
		end

		it("lit une sauvegarde « hors ordre » sans migration, avec tous ses achats", function()
			local achats = {
				presse_boulons = true,
				antenne = true, -- arme 2 sans l'arme 1 (l'ancien graphe le permettait)
				statue_robot = true, -- avant que le mur avant existe
				ascenseur = true, -- puis un mur : l ordre de la chaîne de l étage 2 a changé
				mur_gauche_etage_2 = true,
			}
			local profil = assert(Profils.lire(ancienne(copie(achats), 2)))
			expect(profil.version).to.equal(Reglages.DONNEES.version)
			for id in achats do
				expect(profil.achats[id]).to.equal(true)
			end
		end)

		it("laisse acheter ce qui manque avant un achat « hors ordre », et le sauvegarde", function()
			local profil = assert(Profils.lire(ancienne({ presse_boulons = true, antenne = true }, 0)))
			expect(Regles.boutonVisible("cuve", profil.achats, 0)).to.equal(true)
			expect(Profils.acheter(profil, "cuve", JOUEUR, JOUEUR)).never.to.be.ok()
			expect(Profils.acheter(profil, "antenne", JOUEUR, JOUEUR)).to.equal("deja_achete")
			expect(Regles.boutonVisible("cheminee", profil.achats, 0)).to.equal(true)
			local relu = assert(Profils.lire(copie(profil)))
			expect(relu.achats.cuve and relu.achats.antenne).to.equal(true)
		end)
	end)
end
