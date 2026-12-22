-- Logique de l'interface du tower defense : équipe, lancement, état de la partie tenu par les événements, actions sur un
-- robot posé, visée, salle d'attente.
return function()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local Reglages = require(ReplicatedStorage.Partage.Reglages)
	local ReglesTowerDefense = require(ReplicatedStorage.Partage.ReglesTowerDefense)
	local Vue = require(ReplicatedStorage.Partage.VueTowerDefense)

	local TD = Reglages.TOWER_DEFENSE
	local ROBOTS = {
		"presse_boulons",
		"atelier_moteurs",
		"presse_engrenages",
		"atelier_bras",
		"atelier_cables",
		"atelier_batteries",
	}
	local achats = {}
	for _, robot in ROBOTS do
		achats[robot] = true
	end

	local function debut(coop, joueurs)
		local liste = {}
		for i = 1, joueurs do
			table.insert(liste, { userId = i, nom = `J{i}` })
		end
		return {
			genre = "debut",
			emplacement = 1,
			carte = 1,
			infini = false,
			coop = coop,
			equipe = { "presse_boulons" },
			joueurs = liste,
			vieBase = 100,
			energie = 200,
			premiereVague = 15,
			horloge = { temps = 0, serveur = 0, rythme = 1 },
		}
	end

	describe("équipe et lancement", function()
		it("ajoute jusqu'à 5 types, retire celui qu'on retouche", function()
			local equipe = {}
			for _, robot in ROBOTS do
				equipe = Vue.basculer(equipe, robot)
			end
			expect(#equipe).to.equal(TD.equipeMax)
			equipe = Vue.basculer(equipe, ROBOTS[1])
			expect(#equipe).to.equal(TD.equipeMax - 1)
		end)

		it("propose la précédente, sinon les derniers débloqués, moins s'il y en a moins", function()
			expect(#Vue.equipeDepart({}, achats)).to.equal(5)
			expect(#Vue.equipeDepart({}, { presse_boulons = true })).to.equal(1)
			expect(#Vue.equipeDepart({ ROBOTS[2] }, achats)).to.equal(1)
		end)

		it("refuse de lancer : équipe vide, carte fermée, infini fermé, robot verrouillé", function()
			local ouverte = { ouverte = true, infini = false, record = 0 }
			expect(Vue.peutLancer({ ROBOTS[1] }, achats, ouverte, false)).to.equal(true)
			expect(Vue.peutLancer({}, achats, ouverte, false)).to.equal(false)
			expect(Vue.peutLancer({ ROBOTS[1] }, achats, ouverte, true)).to.equal(false)
			expect(Vue.peutLancer({ ROBOTS[1] }, {}, ouverte, false)).to.equal(false)
			local fermee = { ouverte = false, infini = false, record = 0 }
			expect(Vue.peutLancer({ ROBOTS[1] }, achats, fermee, false)).to.equal(false)
		end)
	end)

	describe("partie", function()
		it("suit les vagues et le bouton « vague suivante »", function()
			local partie = Vue.nouvelle(debut(false, 1), 1)
			expect(Vue.peutAppeler(partie)).to.equal(true)
			Vue.appliquer(partie, { genre = "vague", numero = 1, boss = false })
			expect(partie.vague).to.equal(1)
			expect(Vue.peutAppeler(partie)).to.equal(false)
			Vue.appliquer(partie, { genre = "pause", numero = 2, depart = 30 })
			expect(Vue.peutAppeler(partie)).to.equal(true)
			partie.aAppele = true
			expect(Vue.peutAppeler(partie)).to.equal(false)
		end)

		it("en coop, demande plus de la moitié des présents", function()
			local partie = Vue.nouvelle(debut(true, 4), 1)
			expect(partie.requis).to.equal(3)
			Vue.appliquer(partie, { genre = "depart", userId = 2 })
			expect(partie.requis).to.equal(2)
			Vue.appliquer(partie, { genre = "appels", appels = 1, requis = 2 })
			expect(partie.appels).to.equal(1)
		end)

		it("occupe puis libère la case d'un robot, suit palier et panne", function()
			local partie = Vue.nouvelle(debut(false, 1), 1)
			local cle = ReglesTowerDefense.cleCase(3, 4)
			Vue.appliquer(partie, {
				genre = "robot",
				id = 7,
				robot = "presse_boulons",
				proprietaire = 1,
				colonne = 3,
				rangee = 4,
				vie = 50,
			})
			expect(partie.occupees[cle]).to.equal(true)
			Vue.appliquer(partie, { genre = "palier", id = 7, palier = 2, vie = 50, vieMax = 50 })
			expect(partie.robots[7].palier).to.equal(2)
			Vue.appliquer(partie, { genre = "vieRobot", id = 7, vie = 0, panne = true })
			expect(partie.robots[7].panne).to.equal(true)
			Vue.appliquer(partie, { genre = "robotRetire", id = 7 })
			expect(partie.occupees[cle]).never.to.be.ok()
			expect(partie.robots[7]).never.to.be.ok()
		end)

		it("suit la vie d'un tank renforcé, en panne puis revenu à mi-vie", function()
			local partie = Vue.nouvelle(debut(false, 1), 1)
			Vue.appliquer(partie, {
				genre = "robot",
				id = 1,
				robot = "presse_engrenages",
				proprietaire = 1,
				colonne = 1,
				rangee = 1,
				vie = 150,
			})
			Vue.appliquer(partie, { genre = "palier", id = 1, palier = 3, vie = 450, vieMax = 450 })
			local tank = partie.robots[1]
			expect(tank.vie).to.equal(450)
			expect(tank.vieMax).to.equal(450)
			Vue.appliquer(partie, { genre = "vieRobot", id = 1, vie = 0, panne = true })
			Vue.appliquer(partie, { genre = "vieRobot", id = 1, vie = 225, panne = false })
			expect(tank.panne).to.equal(false)
			expect(tank.vie / tank.vieMax).to.equal(0.5)
		end)

		it("met à jour les vies d'une spéciale et ignore les ennemis inconnus", function()
			local partie = Vue.nouvelle(debut(false, 1), 1)
			Vue.appliquer(partie, {
				genre = "ennemi",
				id = 4,
				robot = "presse_boulons",
				boss = false,
				vie = 60,
				mouvement = { distance = 0, temps = 0, vitesse = 8 },
			})
			Vue.appliquer(
				partie,
				{ genre = "action", robot = 1, capacite = "speciale", cibles = {}, vies = { 99, 5, 4, 12 } }
			)
			expect(partie.ennemis[4].vie).to.equal(12)
			expect(partie.ennemis[99]).to.equal(nil)
		end)

		it("tient la vie des ennemis, de la base et leurs effets", function()
			local partie = Vue.nouvelle(debut(false, 1), 1)
			Vue.appliquer(partie, {
				genre = "ennemi",
				id = 1,
				robot = "presse_boulons",
				boss = false,
				vie = 60,
				mouvement = { temps = 0, distance = 0, vitesse = 8 },
			})
			Vue.appliquer(partie, {
				genre = "action",
				robot = 9,
				capacite = "base",
				cibles = {
					{ genre = "ennemi", id = 1, vie = 40, effet = "ralenti", jusqua = 5 },
					{ genre = "base", id = 0, vie = 90 },
				},
			})
			expect(partie.ennemis[1].vie).to.equal(40)
			expect(partie.ennemis[1].vieMax).to.equal(60)
			expect(Vue.effet(partie.ennemis[1].effets, 4)).to.equal("ralenti")
			expect(Vue.effet(partie.ennemis[1].effets, 6)).never.to.be.ok()
			expect(partie.vieBase).to.equal(90)
			Vue.appliquer(partie, { genre = "ennemiRetire", id = 1, detruit = true })
			expect(partie.ennemis[1]).never.to.be.ok()
		end)
	end)

	describe("robot posé", function()
		it("compte la dépense, la revente et le renfort possible", function()
			local cout = ReglesTowerDefense.coutPose("presse_boulons")
			local renfort = ReglesTowerDefense.coutRenfort("presse_boulons", 0)
			local avant = Vue.actions("presse_boulons", 0, renfort - 1)
			expect(avant.cout).to.equal(renfort)
			expect(avant.possible).to.equal(false)
			expect(avant.vente).to.equal(ReglesTowerDefense.revente(cout))
			local apres = Vue.actions("presse_boulons", 1, renfort)
			expect(apres.vente).to.equal(ReglesTowerDefense.revente(cout + renfort))
			local dernier = Vue.actions("presse_boulons", #TD.paliers, 10000)
			expect(dernier.cout).never.to.be.ok()
			expect(dernier.possible).to.equal(false)
		end)
	end)

	describe("visée", function()
		it("coupe le rayon avec le sol, jamais derrière la caméra", function()
			local x, z = Vue.pointSol(0, 10, 0, 1, -1, 0, 0)
			expect(x).to.equal(10)
			expect(z).to.equal(0)
			expect(Vue.pointSol(0, 10, 0, 0, 1, 0, 0)).never.to.be.ok()
		end)

		it("choisit le point le plus proche dans le rayon", function()
			local points = { { id = 1, x = 0, y = 0 }, { id = 2, x = 30, y = 0 } }
			expect(Vue.plusProche(points, 25, 0, 40)).to.equal(2)
			expect(Vue.plusProche(points, 200, 0, 40)).never.to.be.ok()
		end)
	end)

	describe("effets", function()
		it("plafonne par seconde, puis repart à la seconde suivante", function()
			local q = { debut = 0, pris = 0 }
			expect(Vue.quota(q, 10, 3, 5)).to.equal(3)
			expect(Vue.quota(q, 10.5, 3, 5)).to.equal(2)
			expect(Vue.quota(q, 10.9, 3, 5)).to.equal(0)
			expect(Vue.quota(q, 11, 3, 5)).to.equal(3)
		end)
	end)

	describe("salle d'attente", function()
		it("retrouve la salle du joueur et le temps restant", function()
			local salles = {
				{ carte = 1, infini = false, seul = false, joueurs = { { userId = 5, nom = "A", pret = true } } },
			}
			expect(Vue.maSalle(salles, 5).carte).to.equal(1)
			expect(Vue.maSalle(salles, 6)).never.to.be.ok()
			expect(Vue.secondes(12.2, 10)).to.equal(3)
			expect(Vue.secondes(5, 10)).to.equal(0)
		end)
	end)
end
