-- Choix de l'équipe et du niveau, lignes d'amélioration (logique de l'interface des combats).
return function()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local EquipeCombat = require(ReplicatedStorage.Partage.EquipeCombat)
	local Regles = require(ReplicatedStorage.Partage.Regles)
	local ReglesCombat = require(ReplicatedStorage.Partage.ReglesCombat)
	local Reglages = require(ReplicatedStorage.Partage.Reglages)

	local function achats(...)
		local a = { presse_boulons = true } -- l'achat offert
		for _, id in { ... } do
			a[id] = true
		end
		return a
	end
	local function combat(niveauMax, pieces, ameliorations)
		return { niveauMax = niveauMax or 0, trophees = 0, pieces = pieces or 0, ameliorations = ameliorations or {} }
	end

	describe("types débloqués", function()
		it("sont les 28 types de robots, dans l'ordre d'achat", function()
			local ordre = EquipeCombat.ordre()
			expect(#ordre).to.equal(28)
			expect(ordre[1]).to.equal("presse_boulons")
			expect(ordre[10]).to.equal("chaine_robots")
			expect(ordre[11]).to.equal("atelier_drones")
			expect(ordre[15]).to.equal("forge_colosses")
			expect(ordre[19]).to.equal("forge_goliaths")
			expect(ordre[20]).to.equal("atelier_cyborgs")
			expect(ordre[28]).to.equal("forge_dragons")
		end)

		it("se déduisent des achats : un robot dont la machine n'est pas achetée n'est pas proposé", function()
			local liste = EquipeCombat.debloques(achats("presse_engrenages", "polissage", "atelier_drones"))
			expect(table.concat(liste, ",")).to.equal("presse_boulons,presse_engrenages,atelier_drones")
		end)
	end)

	describe("équipe", function()
		it("commence vide, première place active, 3 places", function()
			local e = EquipeCombat.vide()
			expect(#e.types).to.equal(Reglages.COMBAT.equipe)
			expect(e.actif).to.equal(1)
			expect(EquipeCombat.complete(e)).to.equal(false)
		end)

		it("est proposée avec le robot le plus fort débloqué à chaque place (doublons permis)", function()
			local e = EquipeCombat.meilleure(achats("presse_engrenages", "atelier_cables"))
			expect(table.concat(e.types, ",")).to.equal("atelier_cables,atelier_cables,atelier_cables")
			expect(EquipeCombat.complete(e)).to.equal(true)
			expect(EquipeCombat.compter(e, "atelier_cables")).to.equal(3)
			expect(EquipeCombat.meilleure({}).types[1]).to.equal("") -- rien de débloqué : vide
		end)

		it("remplit les places l'une après l'autre, le même robot pouvant revenir", function()
			local e = EquipeCombat.vide()
			e = EquipeCombat.choisir(e, "presse_boulons")
			expect(e.actif).to.equal(2)
			e = EquipeCombat.choisir(e, "presse_boulons")
			e = EquipeCombat.choisir(e, "presse_engrenages")
			expect(table.concat(e.types, ",")).to.equal("presse_boulons,presse_boulons,presse_engrenages")
			expect(EquipeCombat.complete(e)).to.equal(true)
			expect(EquipeCombat.compter(e, "presse_boulons")).to.equal(2)
		end)

		it("remplace la place active quand l'équipe est pleine, sans changer les autres", function()
			local e = EquipeCombat.meilleure(achats("presse_engrenages"))
			e = EquipeCombat.toucherPlace(e, 2) -- pleine mais pas active : le devient
			expect(e.actif == 2 and e.types[2] == "presse_engrenages").to.equal(true)
			e = EquipeCombat.toucherPlace(e, 2) -- active et pleine : se vide
			expect(e.types[2]).to.equal("")
			e = EquipeCombat.choisir(e, "presse_boulons")
			expect(table.concat(e.types, ",")).to.equal("presse_engrenages,presse_boulons,presse_engrenages")
			expect(e.actif).to.equal(3) -- la place vidée est remplie, la suivante devient active
			e = EquipeCombat.toucherPlace(e, 1) -- pas active : le devient, sans se vider
			expect(e.actif).to.equal(1)
			expect(e.types[1]).to.equal("presse_engrenages")
			e = EquipeCombat.choisir(e, "presse_boulons")
			expect(e.types[1]).to.equal("presse_boulons")
			expect(e.actif).to.equal(2) -- pleine : la place suivante, en boucle
		end)

		it("remplit les trois places en trois clics sur le même robot", function()
			local e = EquipeCombat.vide()
			for _ = 1, 3 do
				e = EquipeCombat.choisir(e, "presse_boulons")
			end
			expect(table.concat(e.types, ",")).to.equal("presse_boulons,presse_boulons,presse_boulons")
			expect(EquipeCombat.compter(e, "presse_boulons")).to.equal(3)
		end)

		it("équipe pleine : chaque clic remplace la place active puis passe à la suivante, en boucle", function()
			local e = EquipeCombat.meilleure(achats("presse_engrenages")) -- 3 x presse_engrenages, place 1 active
			local suite = { "presse_boulons", "presse_boulons", "presse_boulons", "presse_boulons" }
			local actifs = {}
			for _, type in suite do
				e = EquipeCombat.choisir(e, type)
				table.insert(actifs, e.actif)
			end
			expect(table.concat(actifs, ",")).to.equal("2,3,1,2")
			expect(table.concat(e.types, ",")).to.equal("presse_boulons,presse_boulons,presse_boulons")
		end)

		it("ne modifie jamais l'équipe reçue", function()
			local e = EquipeCombat.vide()
			local e2 = EquipeCombat.choisir(e, "presse_boulons")
			expect(e.types[1]).to.equal("")
			expect(e2.types[1]).to.equal("presse_boulons")
			expect(EquipeCombat.toucherPlace(e, 0)).to.equal(e) -- place inexistante : inchangée
			expect(EquipeCombat.toucherPlace(e, 4)).to.equal(e)
		end)

		it("perd les robots qui ne sont plus débloqués à la réouverture", function()
			local e = EquipeCombat.meilleure(achats("presse_engrenages"))
			local v = EquipeCombat.valider(e, achats()) -- seule la presse à boulons reste
			expect(table.concat(v.types, ",")).to.equal(",,")
			expect(v.actif).to.equal(1)
			local intacte = EquipeCombat.valider(e, achats("presse_engrenages"))
			expect(EquipeCombat.complete(intacte)).to.equal(true)
		end)
	end)

	describe("niveaux", function()
		it(
			"proposent du niveau 1 au prochain à gagner, les gagnés signalés, les boss aux niveaux 5 et 10",
			function()
				local n = EquipeCombat.niveaux(combat(0))
				expect(#n).to.equal(1)
				expect(n[1].gagne).to.equal(false)
				local n5 = EquipeCombat.niveaux(combat(4))
				expect(#n5).to.equal(5)
				expect(n5[4].gagne and not n5[5].gagne).to.equal(true)
				expect(n5[5].boss).to.equal(true)
				expect(n5[3].boss).to.equal(false)
				expect(EquipeCombat.estBoss(10)).to.equal(true)
				expect(EquipeCombat.estBoss(11)).to.equal(false)
			end
		)

		it("s'arrêtent au dernier niveau, même tous gagnés", function()
			local n = EquipeCombat.niveaux(combat(10))
			expect(#n).to.equal(#Reglages.COMBAT.niveaux)
			expect(n[10].gagne).to.equal(true)
			expect(EquipeCombat.niveauParDefaut(combat(10))).to.equal(10)
			expect(EquipeCombat.niveauParDefaut(combat(2))).to.equal(3)
		end)

		it("se parcourent d'un niveau à l'autre sans sortir des bornes", function()
			local c = combat(3)
			expect(EquipeCombat.deplacerNiveau(4, -1, c)).to.equal(3)
			expect(EquipeCombat.deplacerNiveau(4, 1, c)).to.equal(4)
			expect(EquipeCombat.deplacerNiveau(1, -1, c)).to.equal(1)
			expect(EquipeCombat.deplacerNiveau(9, 0, c)).to.equal(4)
		end)

		it("annoncent leurs ennemis, regroupés, et le boss à part", function()
			local un = EquipeCombat.ennemis(1)
			expect(#un).to.equal(1)
			expect(un[1].type == "presse_boulons" and un[1].nombre == 3 and not un[1].boss).to.equal(true)
			local dix = EquipeCombat.ennemis(10)
			expect(#dix).to.equal(2)
			expect(dix[1].boss and dix[1].type == "atelier_mechas" and dix[1].nombre == 1).to.equal(true)
			expect(dix[2].type == "atelier_titans" and dix[2].nombre == 2).to.equal(true)
			expect(#EquipeCombat.ennemis(99)).to.equal(0)
		end)

		it(
			"annoncent la première victoire (argent, trophées, pièces) ou seulement des pièces en rejouant",
			function()
				local premiere = EquipeCombat.apercu(3, combat(2), 1000)
				expect(premiere.premiere).to.equal(true)
				expect(premiere.gains.argent).to.equal(1000 * Reglages.COMBAT.niveaux[3].secondes)
				expect(premiere.gains.trophees).to.equal(Reglages.COMBAT.niveaux[3].trophees)
				local rejoue = EquipeCombat.apercu(3, combat(5), 1000)
				expect(rejoue.premiere).to.equal(false)
				expect(rejoue.gains.argent == 0 and rejoue.gains.trophees == 0 and rejoue.gains.pieces >= 1).to.equal(
					true
				)
			end
		)
	end)

	describe("lancement", function()
		it("n'est possible qu'avec une équipe pleine de robots débloqués et un niveau jouable", function()
			local a, c = achats("presse_engrenages"), combat(0)
			local e = EquipeCombat.meilleure(a)
			expect(EquipeCombat.peutLancer(e, 1, a, c)).to.equal(true)
			expect(EquipeCombat.peutLancer(e, 2, a, c)).to.equal(false) -- niveau verrouillé
			expect(EquipeCombat.peutLancer(EquipeCombat.vide(), 1, a, c)).to.equal(false)
			local triche = EquipeCombat.choisir(EquipeCombat.vide(), "forge_colosses")
			expect(EquipeCombat.peutLancer(triche, 1, a, c)).to.equal(false)
		end)

		it("est d'accord avec le serveur (ReglesCombat.refusLancement) sur les cas du jeu", function()
			local a = achats("presse_engrenages", "atelier_cables")
			for niveau = 1, 4 do
				for _, c in { combat(0), combat(1), combat(3) } do
					local e = EquipeCombat.meilleure(a)
					local serveur = ReglesCombat.refusLancement(e.types, niveau, a, c) == nil
					expect(EquipeCombat.peutLancer(e, niveau, a, c)).to.equal(serveur)
				end
			end
		end)
	end)

	describe("améliorations", function()
		it("donnent niveau, coût, pièces suffisantes et statistiques avant et après", function()
			local ligne = EquipeCombat.ligneAmelioration("presse_boulons", combat(0, 10, { presse_boulons = 2 }))
			expect(ligne.niveau).to.equal(2)
			expect(ligne.cout).to.equal(ReglesCombat.coutAmelioration(2))
			expect(ligne.assez).to.equal(false) -- 10 pièces, le niveau 2 -> 3 en coûte 22
			expect(ligne.avant.vie).to.equal(Reglages.COMBAT.robots.presse_boulons.vie * 1.2)
			expect(math.abs(ligne.apres.vie - Reglages.COMBAT.robots.presse_boulons.vie * 1.3) < 1e-9).to.equal(true)
			expect(ligne.apres.cadence).to.equal(ligne.avant.cadence)
			expect(EquipeCombat.ligneAmelioration("presse_boulons", combat(0, 10)).assez).to.equal(true)
			expect(EquipeCombat.ligneAmelioration("portail", combat(0))).never.to.be.ok()
		end)

		it("listent les types débloqués, du plus fort au plus faible", function()
			local lignes = EquipeCombat.lignesAmelioration(achats("presse_engrenages", "atelier_cables"), combat(0))
			expect(#lignes).to.equal(3)
			expect(lignes[1].type).to.equal("atelier_cables")
			expect(lignes[3].type).to.equal("presse_boulons")
		end)

		it("sont d'accord avec le serveur sur ce qui est abordable", function()
			local profil = Regles.profilNeuf()
			for pieces = 0, 40, 5 do
				profil.combat.pieces = pieces
				local ligne = EquipeCombat.ligneAmelioration("presse_boulons", profil.combat)
				local serveur = ReglesCombat.refusAmelioration("presse_boulons", profil.achats, profil.combat) == nil
				expect(ligne.assez).to.equal(serveur)
			end
		end)
	end)

	describe("état reçu", function()
		it("remplace ce qui manque ou est faux par des zéros, sans planter", function()
			expect(EquipeCombat.combatDe(nil).niveauMax).to.equal(0)
			expect(EquipeCombat.combatDe("x").pieces).to.equal(0)
			local c = EquipeCombat.combatDe({
				niveauMax = 3,
				pieces = 0 / 0,
				ameliorations = { presse_boulons = 2, [1] = 5, a = "b" },
			})
			expect(c.niveauMax).to.equal(3)
			expect(c.pieces).to.equal(0)
			expect(c.ameliorations.presse_boulons).to.equal(2)
			expect(c.ameliorations.a).never.to.be.ok()
		end)
	end)
end
