-- Tower defense (spec 2026-12-22-tower-defense), contrats : plan des terrains, réglages, règles communes au fantôme de
-- pose du client et au serveur.
return function()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local Disposition = require(ReplicatedStorage.Partage.Disposition)
	local Reglages = require(ReplicatedStorage.Partage.Reglages)
	local ReglesTD = require(ReplicatedStorage.Partage.ReglesTowerDefense)

	local TD, PLAN = Reglages.TOWER_DEFENSE, Disposition.TOWER_DEFENSE
	local CASES = PLAN.cases

	local function presque(a, b)
		return math.abs(a - b) < 1e-6
	end

	local function rectangle(p, taille)
		return {
			x1 = p.x - taille.x / 2,
			x2 = p.x + taille.x / 2,
			z1 = p.z - taille.z / 2,
			z2 = p.z + taille.z / 2,
		}
	end
	local function seTouchent(a, b)
		return a.x1 < b.x2 and b.x1 < a.x2 and a.z1 < b.z2 and b.z1 < a.z2
	end
	local function dedans(a, b)
		return a.x1 >= b.x1 and a.x2 <= b.x2 and a.z1 >= b.z1 and a.z2 <= b.z2
	end
	local function troncons(chemin)
		local liste, demi = {}, PLAN.largeurChemin / 2
		for i = 1, #chemin - 1 do
			local a, b = chemin[i], chemin[i + 1]
			table.insert(liste, {
				x1 = math.min(a.x, b.x) - demi,
				x2 = math.max(a.x, b.x) + demi,
				z1 = math.min(a.z, b.z) - demi,
				z2 = math.max(a.z, b.z) + demi,
			})
		end
		return liste
	end

	-- Une case posable et une case sur le chemin de la carte 1 (chemin : z = -24, de x = -48 à 32).
	local LIBRE, CHEMIN = { 5, 1 }, { 5, 4 }

	local function partie()
		return { carte = 1, equipe = { "presse_boulons", "presse_engrenages" }, occupees = {}, energie = 1000 }
	end

	describe("Plan des terrains", function()
		it("a un plan pour chaque carte des réglages, et rien de plus", function()
			local nombre = 0
			for _ in PLAN.cartes do
				nombre += 1
			end
			expect(nombre).to.equal(#TD.cartes)
			for _, carte in TD.cartes do
				expect(PLAN.cartes[carte.id]).to.be.ok()
			end
		end)

		it("garde un chemin droit par tronçons, aligné sur les cases, qui ne se recoupe pas", function()
			for id, plan in PLAN.cartes do
				for i = 1, #plan.chemin - 1 do
					local a, b = plan.chemin[i], plan.chemin[i + 1]
					assert((a.x == b.x) ~= (a.z == b.z), `{id} : tronçon {i} de travers ou vide`)
				end
				for i, p in plan.chemin do
					assert(
						p.x % CASES.taille == 0 and p.z % CASES.taille == 0,
						`{id} : point {i} hors des bords de cases`
					)
				end
				local bandes = troncons(plan.chemin)
				for i = 1, #bandes do
					for j = i + 2, #bandes do
						assert(not seTouchent(bandes[i], bandes[j]), `{id} : les tronçons {i} et {j} se touchent`)
					end
				end
			end
		end)

		it("fait entrer les ennemis par le bord de la zone de jeu et les mène à la base", function()
			for id, plan in PLAN.cartes do
				local fin = plan.chemin[#plan.chemin]
				assert(plan.chemin[1].x == -PLAN.zone.x / 2, `{id} : le chemin ne part pas du bord`)
				local b = rectangle(plan.base.position, plan.base.taille)
				local touche = (fin.x == b.x1 or fin.x == b.x2) and fin.z > b.z1 and fin.z < b.z2
				assert(touche, `{id} : le chemin ne finit pas contre la base`)
			end
		end)

		it("tient dans la zone de jeu : base, apparitions des joueurs hors du chemin et de la base", function()
			local zone = rectangle({ x = 0, z = 0 }, PLAN.zone)
			for id, plan in PLAN.cartes do
				local base = rectangle(plan.base.position, plan.base.taille)
				assert(dedans(base, zone), `{id} : base hors de la zone`)
				expect(#plan.apparitions).to.equal(TD.joueurs.max)
				for rang, p in plan.apparitions do
					local place = rectangle(p, { x = 4, z = 4 })
					assert(dedans(place, zone) and not seTouchent(place, base), `{id} : apparition {rang}`)
					for _, bande in troncons(plan.chemin) do
						assert(not seTouchent(place, bande), `{id} : apparition {rang} sur le chemin`)
					end
				end
			end
		end)

		it("laisse passer un boss dans la largeur du chemin, et un robot dans une case", function()
			local robot = 2.4 * PLAN.echelle
			expect(robot <= CASES.taille).to.equal(true)
			expect(robot * PLAN.echelleBoss <= PLAN.largeurChemin).to.equal(true)
		end)

		it(
			"sépare les terrains (deux par joueur) entre eux, de l'usine et des arènes, au-delà du rayon de streaming",
			function()
				local RAYON = 192 -- StreamingTargetRadius de default.project.json
				expect(#PLAN.emplacements).to.equal(2 * Reglages.PARCELLES)
				local boites = { rectangle({ x = 0, z = 0 }, Disposition.TERRAIN) }
				for _, o in Disposition.ARENES do
					table.insert(boites, rectangle(o, Disposition.ARENE.taille))
				end
				for _, o in PLAN.emplacements do
					local large = { x = PLAN.emprise.x + 2 * RAYON, z = PLAN.emprise.z + 2 * RAYON }
					for _, autre in boites do
						expect(seTouchent(rectangle(o, large), autre)).to.equal(false)
					end
					table.insert(boites, rectangle(o, PLAN.emprise))
				end
			end
		)

		it("pose l'entrée et le panneau sur la place centrale, hors des allées des parcelles", function()
			local place = rectangle({ x = 0, z = 0 }, Disposition.PLACE)
			local entree = rectangle(PLAN.entree.position, PLAN.entree.taille)
			local panneau = rectangle(PLAN.panneau.position, PLAN.panneau.taille)
			expect(panneau.x1 >= place.x1 and panneau.z1 >= place.z1 and panneau.z2 <= place.z2).to.equal(true)
			expect(entree.x2 > place.x1 and entree.z1 >= place.z1 and entree.z2 <= place.z2).to.equal(true)
			expect(seTouchent(entree, panneau)).to.equal(false)
			for _, parcelle in Disposition.PARCELLES do
				local allee = rectangle({ x = parcelle.position.x, z = 0 }, { x = 12, z = Disposition.PLACE.z })
				expect(seTouchent(entree, allee) or seTouchent(panneau, allee)).to.equal(false)
			end
		end)
	end)

	describe("Cases", function()
		it("rend pour chaque centre de case cette même case", function()
			for colonne = 1, CASES.colonnes do
				for rangee = 1, CASES.rangees do
					local p = ReglesTD.centreCase(colonne, rangee)
					local c, r = ReglesTD.caseProche(p.x, p.z)
					assert(c == colonne and r == rangee, `case {colonne}, {rangee}`)
				end
			end
		end)

		it("cale un point quelconque sur la case la plus proche, même hors du terrain", function()
			local c, r = ReglesTD.caseProche(-48 + 4 + 0.5, -36 + 3.9)
			expect(c).to.equal(2)
			expect(r).to.equal(1)
			c, r = ReglesTD.caseProche(-500, 500)
			expect(c).to.equal(1)
			expect(r).to.equal(CASES.rangees)
			c, r = ReglesTD.caseProche(48, 36) -- le bord exact
			expect(c).to.equal(CASES.colonnes)
			expect(r).to.equal(CASES.rangees)
		end)

		it("donne une clé différente à chaque case", function()
			local vues = {}
			for colonne = 1, CASES.colonnes do
				for rangee = 1, CASES.rangees do
					local cle = ReglesTD.cleCase(colonne, rangee)
					expect(vues[cle]).never.to.be.ok()
					vues[cle] = true
				end
			end
		end)

		it("refuse exactement les cases que touchent le chemin ou la base", function()
			for numero, carte in TD.cartes do
				local plan, posables = PLAN.cartes[carte.id], 0
				local obstacles = troncons(plan.chemin)
				table.insert(obstacles, rectangle(plan.base.position, plan.base.taille))
				for colonne = 1, CASES.colonnes do
					for rangee = 1, CASES.rangees do
						local carre =
							rectangle(ReglesTD.centreCase(colonne, rangee), { x = CASES.taille, z = CASES.taille })
						local libre = true
						for _, o in obstacles do
							libre = libre and not seTouchent(carre, o)
						end
						assert(
							ReglesTD.casePosable(numero, colonne, rangee) == libre,
							`{carte.id} : case {colonne}, {rangee}`
						)
						posables += if libre then 1 else 0
					end
				end
				assert(posables >= 200, `{carte.id} : {posables} cases posables`)
			end
		end)
	end)

	describe("Pose", function()
		it("accepte une case libre avec assez d'énergie", function()
			expect(ReglesTD.refusPose(partie(), "presse_boulons", LIBRE[1], LIBRE[2])).never.to.be.ok()
		end)

		it("accepte l'énergie exacte, refuse un point de moins ou NaN", function()
			local p = partie()
			p.energie = ReglesTD.coutPose("presse_boulons")
			expect(ReglesTD.refusPose(p, "presse_boulons", LIBRE[1], LIBRE[2])).never.to.be.ok()
			p.energie -= 1
			expect(ReglesTD.refusPose(p, "presse_boulons", LIBRE[1], LIBRE[2])).to.equal("energie")
			p.energie = 0 / 0
			expect(ReglesTD.refusPose(p, "presse_boulons", LIBRE[1], LIBRE[2])).to.equal("energie")
		end)

		it("refuse le chemin et une case occupée", function()
			local p = partie()
			expect(ReglesTD.refusPose(p, "presse_boulons", CHEMIN[1], CHEMIN[2])).to.equal("case_invalide")
			p.occupees[ReglesTD.cleCase(LIBRE[1], LIBRE[2])] = true
			expect(ReglesTD.refusPose(p, "presse_boulons", LIBRE[1], LIBRE[2])).to.equal("case_occupee")
		end)

		it("refuse un robot hors de l'équipe, inconnu ou d'un mauvais type", function()
			for _, robot in { "atelier_cables", "nimporte", 12, {}, true } do
				expect(ReglesTD.refusPose(partie(), robot, LIBRE[1], LIBRE[2])).to.equal("robot_invalide")
			end
			expect(ReglesTD.refusPose(partie(), nil, LIBRE[1], LIBRE[2])).to.equal("robot_invalide")
		end)

		it("refuse une case hors terrain, pas entière, NaN, infinie ou d'un mauvais type", function()
			for _, valeur in { 0, -1, 1.5, 1000, 0 / 0, math.huge, -math.huge, "5", {}, false } do
				expect(ReglesTD.refusPose(partie(), "presse_boulons", valeur, 1)).to.equal("case_invalide")
				expect(ReglesTD.refusPose(partie(), "presse_boulons", 5, valeur)).to.equal("case_invalide")
			end
			expect(ReglesTD.refusPose(partie(), "presse_boulons", nil, nil)).to.equal("case_invalide")
		end)
	end)

	describe("Énergie, renfort et revente", function()
		it("fait payer chaque palier jusqu'au dernier, puis plus rien", function()
			for palier = 0, #TD.paliers - 1 do
				expect((ReglesTD.coutRenfort("presse_boulons", palier) :: number) > 0).to.equal(true)
			end
			expect(#TD.paliers).to.equal(3)
			expect(ReglesTD.coutRenfort("presse_boulons", 3)).never.to.be.ok()
		end)

		it("rend 70 % de l'énergie dépensée, arrondie vers le bas", function()
			expect(ReglesTD.revente(100)).to.equal(70)
			expect(ReglesTD.revente(55)).to.equal(38)
			expect(ReglesTD.revente(0)).to.equal(0)
		end)

		it("ne raccourcit jamais la portée en renforçant, et tout robot collé au chemin en atteint l'axe", function()
			for robot in Reglages.COMBAT.robots do
				local avant = ReglesTD.portee(robot, 0)
				expect(avant >= (PLAN.largeurChemin + CASES.taille) / 2).to.equal(true)
				for palier = 1, #TD.paliers do
					local apres = ReglesTD.portee(robot, palier)
					expect(apres >= avant).to.equal(true)
					avant = apres
				end
			end
		end)
	end)

	describe("Ennemis sur le chemin", function()
		it("part de l'entrée, finit à la base et borne la distance", function()
			for numero, carte in TD.cartes do
				local chemin = PLAN.cartes[carte.id].chemin
				local longueur = ReglesTD.longueurChemin(numero)
				for distance, attendu in { [-5] = chemin[1], [0] = chemin[1], [longueur + 9] = chemin[#chemin] } do
					local p = ReglesTD.pointChemin(numero, distance)
					expect(presque(p.x, attendu.x) and presque(p.z, attendu.z)).to.equal(true)
				end
			end
		end)

		it("avance de la distance demandée et regarde dans le sens de la marche", function()
			-- Carte 1 : 80 studs vers +X à z = -24, puis 24 vers +Z, puis 64 vers -X à z = 0.
			local p, lacet = ReglesTD.pointChemin(1, 10)
			expect(presque(p.x, -38) and presque(p.z, -24)).to.equal(true)
			expect(presque(lacet % 360, 270)).to.equal(true) -- l'avant (-Z local) vers +X
			p, lacet = ReglesTD.pointChemin(1, 90)
			expect(presque(p.x, 32) and presque(p.z, -14)).to.equal(true)
			expect(presque(lacet % 360, 180)).to.equal(true) -- vers +Z
			p, lacet = ReglesTD.pointChemin(1, 110)
			expect(presque(p.x, 26) and presque(p.z, 0)).to.equal(true)
			expect(presque(lacet % 360, 90)).to.equal(true) -- vers -X
		end)

		it("déduit la distance d'un ennemi de son dernier mouvement, sans dépasser le bout", function()
			local mouvement = { temps = 10, distance = 20, vitesse = 6 }
			expect(ReglesTD.distanceEnnemi(1, mouvement, 10)).to.equal(20)
			expect(ReglesTD.distanceEnnemi(1, mouvement, 15)).to.equal(50)
			expect(ReglesTD.distanceEnnemi(1, mouvement, 9)).to.equal(20) -- jamais en arrière
			expect(ReglesTD.distanceEnnemi(1, mouvement, 1e6)).to.equal(ReglesTD.longueurChemin(1))
			expect(ReglesTD.distanceEnnemi(1, { temps = 0, distance = 7, vitesse = 0 }, 99)).to.equal(7) -- bloqué
		end)

		it("fait passer le temps de partie deux fois plus vite en x2, sans saut au changement", function()
			local normal = { temps = 0, serveur = 1000, rythme = 1 }
			expect(ReglesTD.tempsPartie(normal, 1030)).to.equal(30)
			local rapide = { temps = 30, serveur = 1030, rythme = TD.rythmeRapide }
			expect(ReglesTD.tempsPartie(rapide, 1030)).to.equal(30)
			expect(ReglesTD.tempsPartie(rapide, 1040)).to.equal(50)
		end)
	end)

	describe("Cartes ouvertes (EtatJoueur)", function()
		it("n'ouvre au départ que la première carte, sans infini ni record", function()
			local cartes = ReglesTD.etatCartes({ cartesFinies = 0, records = {} })
			expect(#cartes).to.equal(#TD.cartes)
			for numero, carte in cartes do
				expect(carte.ouverte).to.equal(numero == 1)
				expect(carte.infini).to.equal(false)
				expect(carte.record).to.equal(0)
			end
		end)

		it("ouvre la carte 2 et l'infini de la carte 1 quand la carte 1 est finie", function()
			local cartes = ReglesTD.etatCartes({ cartesFinies = 1, records = { [TD.cartes[1].id] = 23 } })
			expect(cartes[1].infini).to.equal(true)
			expect(cartes[1].record).to.equal(23)
			expect(cartes[2].ouverte).to.equal(true)
			expect(cartes[2].infini).to.equal(false)
			expect(cartes[3].ouverte).to.equal(false)
		end)
	end)

	describe("Réglages", function()
		it("suit la spec : 5 types, 2 à 4 joueurs, 30 s d'attente, revente à 70 %, 3 cartes de 15 vagues", function()
			expect(TD.equipeMax).to.equal(5)
			expect(TD.joueurs.min).to.equal(2)
			expect(TD.joueurs.max).to.equal(4)
			expect(TD.salle.delai).to.equal(30)
			expect(TD.revente).to.equal(0.7)
			expect(#TD.cartes).to.equal(3)
			for _, carte in TD.cartes do
				expect(#carte.vagues).to.equal(15)
			end
		end)

		it("met un boss à la 15e vague de chaque carte et là seulement, et des robots connus partout", function()
			for _, carte in TD.cartes do
				for numero, vague in carte.vagues do
					local boss = 0
					for _, groupe in vague.groupes do
						assert(Reglages.COMBAT.robots[groupe.robot], `{carte.id} : robot {groupe.robot} inconnu`)
						assert(
							groupe.nombre >= 1 and groupe.ecart > 0 and groupe.delai >= 0,
							`{carte.id}, vague {numero}`
						)
						boss += if groupe.boss then groupe.nombre else 0
					end
					expect(boss).to.equal(if numero == 15 then 1 else 0)
				end
			end
		end)

		it("décrit chaque rôle posé et chaque rôle ennemi, et un facteur par nombre de joueurs", function()
			for role in Reglages.COMBAT.roles do
				expect(TD.roles[role]).to.be.ok()
				expect(TD.ennemis[role]).to.be.ok()
			end
			expect(#TD.coop.vie).to.equal(TD.joueurs.max)
			expect(#TD.coop.energie).to.equal(TD.joueurs.max)
		end)

		it("laisse assez d'énergie au départ pour poser deux robots de n'importe quel rôle", function()
			for _, role in TD.roles do
				expect(TD.energieDepart >= 2 * role.cout).to.equal(true)
			end
		end)

		it(
			"donne des cartes de 7 à 9 min sans appeler les vagues en avance (sorties, pauses, trajet du boss)",
			function()
				for numero, carte in TD.cartes do
					local duree = TD.delaiPremiereVague + TD.entreVagues * (#carte.vagues - 1)
					for _, vague in carte.vagues do
						local sortie = 0
						for _, groupe in vague.groupes do
							sortie = math.max(sortie, groupe.delai + (groupe.nombre - 1) * groupe.ecart)
							if groupe.boss then
								local vitesse = TD.ennemis[Reglages.COMBAT.robots[groupe.robot].role].vitesse
									* TD.boss.vitesse
								duree += ReglesTD.longueurChemin(numero) / vitesse
							end
						end
						duree += sortie
					end
					assert(duree >= 7 * 60 and duree <= 9 * 60, `{carte.id} : {math.floor(duree)} s`)
				end
			end
		)
	end)
end
