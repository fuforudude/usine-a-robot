-- Logique de l'interface des combats tour par tour : équipe, étapes, résultats appliqués, cibles, menu radial.
return function()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local Reglages = require(ReplicatedStorage.Partage.Reglages)
	local VueCombat = require(ReplicatedStorage.Partage.VueCombat)

	local function combattant(id, camp, vie, statuts)
		return {
			id = id,
			camp = camp,
			robot = "presse_boulons",
			role = "attaquant",
			niveau = 1,
			boss = false,
			emplacement = 1,
			vie = vie,
			vieMax = 100,
			bouclier = 0,
			attaque = 10,
			vitesse = 100,
			recharge = 0,
			statuts = statuts or {},
		}
	end

	describe("équipe", function()
		it("ordonne les robots comme le catalogue, un par robot de combat", function()
			local ordre = VueCombat.ordre()
			local nombre = 0
			for _ in Reglages.COMBAT.robots do
				nombre += 1
			end
			expect(#ordre).to.equal(nombre)
			expect(ordre[1]).to.equal("presse_boulons")
		end)

		it("bascule un robot : ajouté s'il reste une place, retiré s'il y est", function()
			local equipe = VueCombat.basculer({}, "a")
			equipe = VueCombat.basculer(equipe, "b")
			equipe = VueCombat.basculer(equipe, "c")
			expect(#equipe).to.equal(3)
			expect(#VueCombat.basculer(equipe, "d")).to.equal(3)
			local sans = VueCombat.basculer(equipe, "b")
			expect(#sans).to.equal(2)
			expect(sans[2]).to.equal("c")
			expect(#equipe).to.equal(3) -- la liste donnée n'est pas modifiée
		end)

		it("propose la précédente équipe encore débloquée, sinon les derniers robots débloqués", function()
			local achats =
				{ presse_boulons = true, presse_engrenages = true, atelier_cables = true, atelier_moteurs = true }
			local garde = VueCombat.equipeDepart({ "atelier_cables", "inconnu" }, achats)
			expect(#garde).to.equal(1)
			expect(garde[1]).to.equal("atelier_cables")
			local neuve = VueCombat.equipeDepart({}, achats)
			expect(#neuve).to.equal(3)
			expect(neuve[1]).to.equal("atelier_moteurs")
			expect(VueCombat.equipeComplete(neuve, achats)).to.equal(true)
		end)

		it("refuse une équipe incomplète, en double ou verrouillée", function()
			local achats = { presse_boulons = true, presse_engrenages = true, atelier_cables = true }
			expect(VueCombat.equipeComplete({ "presse_boulons", "presse_engrenages" }, achats)).to.equal(false)
			expect(VueCombat.equipeComplete({ "presse_boulons", "presse_boulons", "atelier_cables" }, achats)).to.equal(
				false
			)
			expect(VueCombat.equipeComplete({ "presse_boulons", "presse_engrenages", "atelier_moteurs" }, achats)).to.equal(
				false
			)
		end)
	end)

	describe("étapes", function()
		it("range 10 étapes par chapitre, boss à la dernière", function()
			expect(VueCombat.chapitres()).to.equal(3)
			for chapitre = 1, 3 do
				local liste = VueCombat.etapesDuChapitre(chapitre)
				expect(#liste).to.equal(10)
				expect(Reglages.COMBAT.etapes[liste[10]].ennemis[1].boss).to.equal(true)
			end
		end)

		it("dit gagnée, jouable ou fermée", function()
			expect(VueCombat.etatEtape(3, 4, true)).to.equal("gagnee")
			expect(VueCombat.etatEtape(5, 4, true)).to.equal("jouable")
			expect(VueCombat.etatEtape(11, 10, false)).to.equal("fermee")
			expect(VueCombat.etatEtape(7, 4, true)).to.equal("fermee")
		end)

		it("sélectionne la jouable, sinon la dernière gagnée du chapitre", function()
			expect(VueCombat.etapeParDefaut(1, 4, true)).to.equal(5)
			expect(VueCombat.etapeParDefaut(1, 12, true)).to.equal(10)
			expect(VueCombat.etapeParDefaut(2, 10, false)).to.equal(11)
		end)
	end)

	describe("combattants", function()
		it("applique vie, bouclier, statuts et destruction sans toucher à l'événement", function()
			local source = { combattant("J1", "joueur", 100), combattant("E1", "ennemi", 100) }
			local etat = VueCombat.copier(source)
			VueCombat.appliquer(etat, {
				{ cible = "E1", genre = "degats", valeur = 30, vie = 70, bouclier = 0, par = "J1", origine = "base" },
				{
					cible = "E1",
					genre = "statut",
					valeur = 1,
					vie = 70,
					bouclier = 0,
					statut = "brulure",
					tours = 2,
					par = "J1",
					origine = "base",
				},
				{
					cible = "J1",
					genre = "bouclier",
					valeur = 20,
					vie = 100,
					bouclier = 20,
					par = "J1",
					origine = "base",
				},
			})
			expect(etat.E1.vie).to.equal(70)
			expect(etat.E1.statuts.brulure).to.equal(2)
			expect(etat.J1.bouclier).to.equal(20)
			expect(source[2].vie).to.equal(100)
			expect(source[2].statuts.brulure).to.equal(nil)
			VueCombat.appliquer(etat, {
				{ cible = "E1", genre = "detruit", valeur = 0, vie = 0, bouclier = 0, par = "J1", origine = "base" },
			})
			expect(etat.E1.vie).to.equal(0)
			expect(etat.E1.statuts.brulure).to.equal(nil)
		end)

		it("un décompte met à jour les tours restants d'un statut", function()
			local etat = VueCombat.copier({ combattant("E1", "ennemi", 100, { brulure = 3 }) })
			VueCombat.appliquer(etat, {
				{
					cible = "E1",
					genre = "decompte",
					valeur = 0,
					vie = 100,
					bouclier = 0,
					statut = "brulure",
					tours = 2,
					par = "E1",
					origine = "statut",
				},
			})
			expect(etat.E1.statuts.brulure).to.equal(2)
		end)

		it("propose les ennemis vivants, seulement ceux qui provoquent s'il y en a", function()
			local etat = VueCombat.copier({
				combattant("J1", "joueur", 50),
				combattant("J2", "joueur", 0),
				combattant("E1", "ennemi", 10),
				combattant("E2", "ennemi", 0),
				combattant("E3", "ennemi", 40),
			})
			local ennemis = VueCombat.cibles(etat, "J1", "ennemi")
			expect(#ennemis).to.equal(2)
			expect(ennemis[1]).to.equal("E1")
			expect(ennemis[2]).to.equal("E3")
			etat.E3.statuts.provocation = 1
			local provoque = VueCombat.cibles(etat, "J1", "ennemi")
			expect(#provoque).to.equal(1)
			expect(provoque[1]).to.equal("E3")
			local allies = VueCombat.cibles(etat, "J1", "allie")
			expect(#allies).to.equal(1)
			expect(allies[1]).to.equal("J1")
			expect(#VueCombat.cibles(etat, "J1", "ennemis")).to.equal(0)
		end)

		it("borne la part de vie", function()
			expect(VueCombat.fraction(50, 100)).to.equal(0.5)
			expect(VueCombat.fraction(-5, 100)).to.equal(0)
			expect(VueCombat.fraction(5, 0)).to.equal(0)
		end)
	end)

	describe("amélioration", function()
		it("grise le bouton au rang max ou sans assez de pièces", function()
			expect(VueCombat.etatAmelioration(5, 5, 999, 0)).to.equal("max")
			expect(VueCombat.etatAmelioration(1, 5, 32, 32)).to.equal("possible")
			expect(VueCombat.etatAmelioration(1, 5, 31, 32)).to.equal("trop_cher")
		end)
	end)

	describe("menu radial", function()
		it("pose les boutons en arc au-dessus, de gauche à droite", function()
			local places = VueCombat.arc(3, 100)
			expect(places[1].x < 0).to.equal(true)
			expect(math.abs(places[2].x) < 1e-6).to.equal(true)
			expect(math.abs(places[2].y + 100) < 1e-6).to.equal(true)
			expect(places[3].x > 0).to.equal(true)
			for _, p in places do
				expect(p.y < 0).to.equal(true) -- au-dessus du robot
			end
			expect(math.abs(VueCombat.arc(1, 50)[1].y + 50) < 1e-6).to.equal(true)
		end)

		it("garde un bouton dans l'écran", function()
			local p = VueCombat.dansEcran(-20, 900, 60, 800, 600, 4)
			expect(p.x).to.equal(34)
			expect(p.y).to.equal(566)
		end)
	end)
end
