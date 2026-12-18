-- Moteur du combat tour par tour (spec 2026-12-18-v3-combat-tour-par-tour) : ordre des tours, capacités, recharges,
-- statuts, passives, fin du combat, IA, et refus des choix invalides du joueur.
return function()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local MoteurCombat = require(ReplicatedStorage.Partage.MoteurCombat)
	local Reglages = require(ReplicatedStorage.Partage.Reglages)

	local COMBAT = Reglages.COMBAT

	local function entree(robot, niveau)
		return { robot = robot, niveau = niveau or 1, rangs = { base = 0, speciale = 0, passive = 0 }, boss = false }
	end

	local function combat(joueurs, ennemis)
		local j, e = {}, {}
		for _, r in joueurs do
			table.insert(j, entree(r))
		end
		for _, r in ennemis do
			table.insert(e, entree(r))
		end
		return MoteurCombat.creer(j, e)
	end

	local function unite(etat, id)
		for _, u in MoteurCombat.vu(etat) do
			if u.id == id then
				return u
			end
		end
		error(id)
	end

	-- Avance jusqu'au tour de `id` en faisant jouer l'IA pour les autres.
	local function jusquA(etat, id)
		for _ = 1, 50 do
			local acteur, _, passe = MoteurCombat.debuterTour(etat)
			assert(acteur, "combat fini")
			if acteur.id == id and not passe then
				return acteur
			end
			if not passe then
				MoteurCombat.jouer(etat, MoteurCombat.choixIA(etat))
			end
		end
		error(`jamais le tour de {id}`)
	end

	describe("Ordre des tours", function()
		it("la vitesse décide de l'ordre ; à égalité le joueur d'abord, puis l'emplacement", function()
			-- attaquant 110 > soutien 100 > soigneur 95 > tank 80
			local etat = combat({ "presse_engrenages", "atelier_cables" }, { "atelier_batteries", "presse_boulons" })
			local ordre = {}
			for _ = 1, 4 do
				local acteur = MoteurCombat.debuterTour(etat)
				table.insert(ordre, acteur.id)
				MoteurCombat.jouer(etat, "base", unite(etat, "E1").vie > 0 and "E1" or "E2")
			end
			expect(table.concat(ordre, ",")).to.equal("E2,E1,J2,J1")
		end)

		it("vitesse égale : le robot du joueur joue avant l'ennemi", function()
			local etat = combat({ "presse_boulons" }, { "presse_boulons" })
			expect(MoteurCombat.debuterTour(etat).id).to.equal("J1")
		end)

		it("une passive de vitesse d'équipe fait passer toute l'équipe devant", function()
			local etat = combat({ "presse_engrenages", "atelier_moteurs" }, { "presse_engrenages" })
			expect(unite(etat, "J1").vitesse).to.equal(COMBAT.roles.tank.vitesse + 15)
			expect(unite(etat, "E1").vitesse).to.equal(COMBAT.roles.tank.vitesse)
		end)
	end)

	describe("Choix du joueur refusés", function()
		local function aSonTour()
			local etat = combat({ "presse_boulons", "atelier_cables" }, { "presse_engrenages", "presse_engrenages" })
			jusquA(etat, "J1")
			return etat
		end

		it("pas son tour : un ennemi joue", function()
			local etat = combat({ "presse_engrenages" }, { "presse_boulons" })
			MoteurCombat.debuterTour(etat) -- E1, plus rapide
			expect(MoteurCombat.refusChoix(etat, "joueur", "base", "E1")).to.equal("pas_son_tour")
		end)

		it("pas son tour : déjà joué", function()
			local etat = aSonTour()
			MoteurCombat.jouer(etat, "base", "E1")
			expect(MoteurCombat.refusChoix(etat, "joueur", "base", "E1")).to.equal("pas_son_tour")
		end)

		it("capacité inconnue ou de mauvais type (la passive ne se choisit pas)", function()
			local etat = aSonTour()
			for _, valeur in { "passive", 5, {}, nil, "BASE" } do
				expect(MoteurCombat.refusChoix(etat, "joueur", valeur, "E1")).to.equal("capacite_invalide")
			end
		end)

		it("spéciale en recharge", function()
			local etat = aSonTour()
			MoteurCombat.jouer(etat, "speciale", "E1")
			jusquA(etat, "J1")
			expect(MoteurCombat.refusChoix(etat, "joueur", "speciale", "E1")).to.equal("recharge")
			expect(MoteurCombat.refusChoix(etat, "joueur", "base", "E1")).never.to.be.ok()
		end)

		it("cible absente, inconnue, de mauvais type ou du mauvais camp", function()
			local etat = aSonTour()
			for _, cible in { nil, "E9", 1, {}, "J2" } do
				expect(MoteurCombat.refusChoix(etat, "joueur", "base", cible)).to.equal("cible_invalide")
			end
		end)

		it("cible détruite", function()
			local etat = aSonTour()
			etat.parId.E1.vie = 0
			expect(MoteurCombat.refusChoix(etat, "joueur", "base", "E1")).to.equal("cible_invalide")
			expect(MoteurCombat.refusChoix(etat, "joueur", "base", "E2")).never.to.be.ok()
		end)

		it("un ennemi provoque : lui seul peut être visé", function()
			local etat = aSonTour()
			etat.parId.E2.statuts.provocation = 2
			expect(MoteurCombat.refusChoix(etat, "joueur", "base", "E1")).to.equal("cible_invalide")
			expect(MoteurCombat.refusChoix(etat, "joueur", "base", "E2")).never.to.be.ok()
		end)

		it("une capacité sans cible à toucher ignore la cible envoyée", function()
			local etat = combat({ "atelier_moteurs" }, { "presse_engrenages" })
			jusquA(etat, "J1")
			expect(MoteurCombat.refusChoix(etat, "joueur", "speciale", "n'importe quoi")).never.to.be.ok()
		end)
	end)

	describe("Capacités", function()
		it("la base frappe : dégâts = puissance x attaque x facteur", function()
			local etat = combat({ "presse_boulons" }, { "atelier_cables" })
			jusquA(etat, "J1")
			local res = MoteurCombat.jouer(etat, "base", "E1")
			local attendu = math.floor(COMBAT.roles.attaquant.attaque * COMBAT.facteurDegats + 0.5)
			expect(res[1].genre).to.equal("degats")
			expect(res[1].valeur).to.equal(attendu)
			expect(unite(etat, "E1").vie).to.equal(COMBAT.roles.soigneur.vie - attendu)
		end)

		it("la spéciale se recharge et redevient jouable après `recharge` tours", function()
			local etat = combat({ "presse_boulons" }, { "presse_engrenages" })
			etat.parId.E1.vie, etat.parId.E1.vieMax = 1e6, 1e6
			jusquA(etat, "J1")
			MoteurCombat.jouer(etat, "speciale", "E1")
			local recharge = COMBAT.robots.presse_boulons.speciale.recharge
			expect(unite(etat, "J1").recharge).to.equal(recharge)
			for _ = 1, recharge - 1 do
				jusquA(etat, "J1")
				expect(MoteurCombat.refusChoix(etat, "joueur", "speciale", "E1")).to.equal("recharge")
				MoteurCombat.jouer(etat, "base", "E1")
			end
			jusquA(etat, "J1")
			expect(MoteurCombat.refusChoix(etat, "joueur", "speciale", "E1")).never.to.be.ok()
		end)

		it("le bouclier absorbe les dégâts avant la vie", function()
			local etat = combat({ "presse_engrenages" }, { "presse_boulons" })
			jusquA(etat, "J1")
			MoteurCombat.jouer(etat, "speciale", nil) -- provocation + bouclier
			local j = unite(etat, "J1")
			expect(j.bouclier > 0).to.equal(true)
			expect(j.statuts.provocation).to.equal(2)
			MoteurCombat.debuterTour(etat) -- E1, spéciale en recharge
			MoteurCombat.jouer(etat, "base", "J1")
			expect(unite(etat, "J1").vie).to.equal(j.vie)
			expect(unite(etat, "J1").bouclier < j.bouclier).to.equal(true)
		end)

		it("le soin ne dépasse pas la vie max", function()
			local etat = combat({ "atelier_cables", "presse_engrenages" }, { "presse_engrenages" })
			etat.parId.J2.vie = etat.parId.J2.vieMax - 1
			jusquA(etat, "J1")
			MoteurCombat.jouer(etat, "speciale", "J2")
			expect(unite(etat, "J2").vie).to.equal(unite(etat, "J2").vieMax)
		end)

		it("la détonation fait exploser la brûlure restante d'un coup et l'éteint", function()
			local etat = combat({ "atelier_titans" }, { "presse_engrenages" })
			jusquA(etat, "J1")
			local e = etat.parId.E1
			e.vie, e.vieMax = 1000, 1000
			e.statuts.brulure, e.valeurs.brulure = 3, 10
			local res = MoteurCombat.jouer(etat, "speciale", "E1")
			expect(e.statuts.brulure).never.to.be.ok()
			local explosion = 0
			for _, r in res do
				if r.genre == "degats" then
					explosion = r.valeur -- la dernière : l'explosion
				end
			end
			expect(explosion).to.equal(math.floor(10 * 3 * 1.5 + 0.5))
		end)

		it("la réanimation relève un allié détruit", function()
			local etat = combat({ "atelier_cyborgs", "presse_boulons" }, { "presse_engrenages" })
			jusquA(etat, "J1")
			etat.parId.J2.vie = 0
			MoteurCombat.jouer(etat, "speciale", nil)
			expect(unite(etat, "J2").vie > 0).to.equal(true)
		end)
	end)

	describe("Statuts et passives (sans action)", function()
		it("la brûlure blesse au début du tour puis expire", function()
			local etat = combat({ "presse_boulons" }, { "presse_engrenages" })
			etat.parId.J1.statuts.brulure, etat.parId.J1.valeurs.brulure = 1, 7
			local _, res = MoteurCombat.debuterTour(etat)
			expect(res[1].genre).to.equal("degats")
			expect(res[1].valeur).to.equal(7)
			MoteurCombat.jouer(etat, "base", "E1")
			expect(unite(etat, "J1").statuts.brulure).never.to.be.ok()
		end)

		it("un statut qui perd un tour le dit : « decompte » avec les tours restants", function()
			local etat = combat({ "presse_boulons" }, { "presse_engrenages" })
			etat.parId.J1.statuts.brulure, etat.parId.J1.valeurs.brulure = 3, 7
			MoteurCombat.debuterTour(etat)
			local res = MoteurCombat.jouer(etat, "base", "E1")
			local decompte
			for _, r in res do
				if r.genre == "decompte" and r.statut == "brulure" then
					decompte = r
				end
			end
			expect(decompte ~= nil).to.equal(true)
			expect(decompte.cible).to.equal("J1")
			expect(decompte.tours).to.equal(2)
			expect(unite(etat, "J1").statuts.brulure).to.equal(2)
		end)

		it("un robot étourdi passe son tour", function()
			local etat = combat({ "presse_boulons" }, { "presse_engrenages" })
			etat.parId.J1.statuts.etourdi, etat.parId.J1.valeurs.etourdi = 1, 1
			local acteur, res, passe = MoteurCombat.debuterTour(etat)
			expect(acteur.id).to.equal("J1")
			expect(passe).to.equal(true)
			expect(res[1].genre).to.equal("passe")
			expect(MoteurCombat.refusChoix(etat, "joueur", "base", "E1")).to.equal("pas_son_tour")
		end)

		it("un statut posé sur soi n'est pas décompté le tour où on le pose", function()
			local etat = combat({ "atelier_bras" }, { "presse_boulons" })
			jusquA(etat, "J1")
			MoteurCombat.jouer(etat, "speciale", nil)
			expect(unite(etat, "J1").statuts.provocation).to.equal(2)
		end)

		it("bouclier initial : le robot commence le combat protégé", function()
			local etat = combat({ "atelier_chassis" }, { "presse_boulons" })
			expect(unite(etat, "J1").bouclier > 0).to.equal(true)
		end)

		it("régénération : regagne de la vie au début de son tour", function()
			local etat = combat({ "atelier_golems" }, { "presse_engrenages" })
			etat.parId.J1.vie = 10
			local acteur, res = MoteurCombat.debuterTour(etat)
			expect(acteur.id).to.equal("J1")
			expect(res[1].genre).to.equal("soin")
			expect(unite(etat, "J1").vie > 10).to.equal(true)
		end)

		it("épines : renvoie des dégâts à l'attaquant", function()
			local etat = combat({ "presse_boulons" }, { "atelier_bras" })
			jusquA(etat, "J1")
			MoteurCombat.jouer(etat, "base", "E1")
			expect(unite(etat, "J1").vie < unite(etat, "J1").vieMax).to.equal(true)
		end)

		it("dernier rempart : survit une fois à un coup fatal", function()
			local etat = combat({ "presse_boulons" }, { "atelier_gardiens" })
			jusquA(etat, "J1")
			etat.parId.E1.vie = 1
			MoteurCombat.jouer(etat, "base", "E1")
			expect(unite(etat, "E1").vie > 0).to.equal(true)
			jusquA(etat, "J1")
			etat.parId.E1.vie, etat.parId.E1.bouclier = 1, 0
			MoteurCombat.jouer(etat, "base", "E1")
			expect(unite(etat, "E1").vie).to.equal(0)
		end)
	end)

	describe("IA", function()
		it("vise l'ennemi le plus blessé", function()
			local etat = combat({ "presse_engrenages", "presse_engrenages" }, { "presse_boulons" })
			etat.parId.J2.vie = 20
			MoteurCombat.debuterTour(etat)
			etat.parId.E1.recharge = 5 -- pas de spéciale
			local choix, cible = MoteurCombat.choixIA(etat)
			expect(choix).to.equal("base")
			expect(cible).to.equal("J2")
		end)

		it("vise l'ennemi qui provoque", function()
			local etat = combat({ "presse_engrenages", "atelier_bras" }, { "presse_boulons" })
			etat.parId.J2.vie = 5
			etat.parId.J1.statuts.provocation = 2
			MoteurCombat.debuterTour(etat)
			local _, cible = MoteurCombat.choixIA(etat)
			expect(cible).to.equal("J1")
		end)

		it("utilise sa spéciale dès qu'elle est prête", function()
			local etat = combat({ "presse_engrenages" }, { "presse_boulons" })
			MoteurCombat.debuterTour(etat)
			expect((MoteurCombat.choixIA(etat))).to.equal("speciale")
		end)

		it("soigne un allié blessé, garde son soin sinon", function()
			local etat = combat({ "presse_engrenages" }, { "atelier_cables", "presse_boulons" })
			etat.parId.E2.vie = 10
			jusquA(etat, "E1")
			local choix, cible = MoteurCombat.choixIA(etat)
			expect(choix).to.equal("speciale")
			expect(cible).to.equal("E2")
			local calme = combat({ "presse_engrenages" }, { "atelier_cables", "presse_boulons" })
			jusquA(calme, "E1")
			expect((MoteurCombat.choixIA(calme))).to.equal("base")
		end)
	end)

	describe("Fin du combat", function()
		it("victoire quand tous les ennemis sont détruits, défaite quand toute l'équipe l'est", function()
			local etat = combat({ "presse_boulons" }, { "presse_boulons" })
			expect(MoteurCombat.issue(etat)).never.to.be.ok()
			etat.parId.E1.vie = 0
			expect(MoteurCombat.issue(etat)).to.equal("victoire")
			etat.parId.J1.vie = 0
			expect(MoteurCombat.issue(etat)).to.equal("defaite")
		end)

		it("au-delà de la manche maximale, le combat est perdu", function()
			local etat = combat({ "presse_boulons" }, { "presse_boulons" })
			etat.manche = COMBAT.mancheMax + 1
			expect(MoteurCombat.issue(etat)).to.equal("defaite")
		end)

		it("debuterTour ne rend plus d'acteur une fois le combat fini ; une simulation finit toujours", function()
			local etat = combat({ "presse_boulons", "atelier_cables", "presse_engrenages" }, { "presse_boulons" })
			local issue, manches = MoteurCombat.simuler(etat)
			expect(issue).to.equal("victoire")
			expect(manches <= COMBAT.mancheMax).to.equal(true)
			expect((MoteurCombat.debuterTour(etat))).never.to.be.ok()
		end)
	end)
end
