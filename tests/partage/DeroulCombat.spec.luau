-- Lecture d'un combat à l'écran : validation du déroulé reçu, calendrier des coups, places dans l'arène, élan, vie.
return function()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local Disposition = require(ReplicatedStorage.Partage.Disposition)
	local DeroulCombat = require(ReplicatedStorage.Partage.DeroulCombat)
	local Regles = require(ReplicatedStorage.Partage.Regles)
	local ReglesCombat = require(ReplicatedStorage.Partage.ReglesCombat)

	-- Un vrai combat du jeu : le niveau 1, trois fois la presse à boulons.
	local function deroule(niveau)
		local profil = Regles.profilNeuf()
		profil.combat.niveauMax = (niveau or 1) - 1
		for _, id in { "presse_boulons", "presse_engrenages", "atelier_cables" } do
			profil.achats[id] = true
		end
		local d = ReglesCombat.lancer(profil, { "presse_boulons", "presse_boulons", "presse_boulons" }, niveau or 1)
		return d
	end

	describe("validation", function()
		it("accepte un vrai déroulé du serveur, boss compris", function()
			expect(DeroulCombat.valide(deroule(1))).to.equal(true)
			local profil = Regles.profilNeuf()
			profil.combat.niveauMax = 4
			profil.achats.atelier_capteurs = true
			local d = ReglesCombat.lancer(profil, { "atelier_capteurs", "atelier_capteurs", "atelier_capteurs" }, 5)
			expect(d).to.be.ok()
			expect(DeroulCombat.valide(d)).to.equal(true)
		end)

		it("refuse ce qui n'est pas un déroulé", function()
			for _, mauvais in { 1, "x", true, {}, { niveau = 1 } } do
				expect(DeroulCombat.valide(mauvais)).to.equal(false)
			end
			expect(DeroulCombat.valide(nil)).to.equal(false)
		end)

		it("refuse chaque champ faux ou manquant sans planter", function()
			local function avec(changer)
				local d = deroule(1)
				changer(d)
				return DeroulCombat.valide(d)
			end
			expect(avec(function(d)
				d.duree = 0 / 0
			end)).to.equal(false)
			expect(avec(function(d)
				d.victoire = "oui"
			end)).to.equal(false)
			expect(avec(function(d)
				d.gains = nil
			end)).to.equal(false)
			expect(avec(function(d)
				d.gains.argent = math.huge
			end)).to.equal(false)
			expect(avec(function(d)
				d.combattants = {}
			end)).to.equal(false)
			expect(avec(function(d)
				d.combattants[1].camp = "neutre"
			end)).to.equal(false)
			expect(avec(function(d)
				d.combattants[1].emplacement = 9
			end)).to.equal(false)
			expect(avec(function(d)
				d.combattants[1].emplacement = 1.5
			end)).to.equal(false)
			expect(avec(function(d)
				d.combattants[2].id = d.combattants[1].id
			end)).to.equal(false)
			expect(avec(function(d)
				d.combattants[1].vie = 0
			end)).to.equal(false)
			expect(avec(function(d)
				d.coups[1].vers = "Z9"
			end)).to.equal(false)
			expect(avec(function(d)
				d.coups[2].t = d.coups[1].t - 1
			end)).to.equal(false)
			expect(avec(function(d)
				d.coups[1].vie = -5
			end)).to.equal(false)
			expect(avec(function(d)
				d.coups[1] = "coup"
			end)).to.equal(false)
		end)

		it("refuse un déroulé énorme (trop de robots ou de coups)", function()
			local d = deroule(1)
			for i = 1, DeroulCombat.MAX_COMBATTANTS do
				table.insert(d.combattants, {
					id = `X{i}`,
					camp = "ennemi",
					type = "presse_boulons",
					boss = false,
					emplacement = 1,
					vie = 1,
					attaque = 1,
					cadence = 1,
				})
			end
			expect(DeroulCombat.valide(d)).to.equal(false)
			local e = deroule(1)
			for _ = 1, DeroulCombat.MAX_COUPS do
				table.insert(e.coups, e.coups[#e.coups])
			end
			expect(DeroulCombat.valide(e)).to.equal(false)
		end)
	end)

	describe("calendrier", function()
		it("rend chaque coup une fois, dans l'ordre, quand son instant est atteint", function()
			local d = deroule(1)
			local lecture = DeroulCombat.nouvelle(d)
			expect(#DeroulCombat.avancer(lecture, 0)).to.equal(0)
			local vus = 0
			local avant = -1
			for t = 0, math.ceil(d.duree) + 1, 0.05 do
				for _, coup in DeroulCombat.avancer(lecture, t) do
					vus += 1
					expect(coup.t <= t + 1e-9).to.equal(true)
					expect(coup.t >= avant).to.equal(true)
					avant = coup.t
				end
			end
			expect(vus).to.equal(#d.coups)
			expect(#DeroulCombat.avancer(lecture, 1000)).to.equal(0)
		end)

		it("ne perd aucun coup après une longue pause (image qui saute)", function()
			local d = deroule(1)
			local lecture = DeroulCombat.nouvelle(d)
			expect(#DeroulCombat.avancer(lecture, d.duree)).to.equal(#d.coups)
		end)

		it("ouvre l'écran de fin après le dernier coup, jamais avant", function()
			local d = deroule(1)
			local lecture = DeroulCombat.nouvelle(d)
			expect(DeroulCombat.terminee(lecture, d.duree - 0.01)).to.equal(false)
			expect(DeroulCombat.terminee(lecture, d.duree)).to.equal(false) -- le dernier robot disparaît encore
			expect(DeroulCombat.terminee(lecture, DeroulCombat.instantFin(d))).to.equal(true)
			expect(DeroulCombat.instantFin(d) - d.duree <= 1).to.equal(true)
		end)

		it("compte les robots debout dans chaque camp au fil du combat", function()
			local d = deroule(1)
			local lecture = DeroulCombat.nouvelle(d)
			local compte = DeroulCombat.restants(lecture)
			expect(compte.joueur == 3 and compte.ennemi == 3).to.equal(true)
			DeroulCombat.avancer(lecture, d.duree)
			compte = DeroulCombat.restants(lecture)
			expect(compte.ennemi).to.equal(0) -- le niveau 1 se gagne
			expect(compte.joueur >= 1).to.equal(true)
		end)

		it("fixe le retour sur la parcelle après la fin de l'écran de fin", function()
			local d = deroule(1)
			expect(DeroulCombat.instantRetour(d) > DeroulCombat.instantFin(d)).to.equal(true)
		end)
	end)

	describe("places dans l'arène", function()
		it("pose chaque combattant à l'emplacement de l'arène de sa parcelle", function()
			local d = deroule(1)
			for parcelle = 1, 6 do
				for _, c in d.combattants do
					local p = DeroulCombat.position(c, parcelle)
					local origine = Disposition.ARENES[parcelle]
					local liste = if c.camp == "joueur" then Disposition.ARENE.joueurs else Disposition.ARENE.ennemis
					expect(p.x).to.equal(origine.x + liste[c.emplacement].x)
					expect(p.z).to.equal(origine.z + liste[c.emplacement].z)
					expect(p.y).to.equal(origine.y)
				end
			end
		end)

		it("sépare les deux camps : l'équipe d'un côté, les ennemis de l'autre, face à face", function()
			local d = deroule(1)
			local joueur, ennemi = nil, nil
			for _, c in d.combattants do
				if c.camp == "joueur" and not joueur then
					joueur = DeroulCombat.position(c, 1)
				elseif c.camp == "ennemi" and not ennemi then
					ennemi = DeroulCombat.position(c, 1)
				end
			end
			expect(joueur.z < ennemi.z).to.equal(true)
			expect(DeroulCombat.lacet("joueur")).to.equal(math.pi)
			expect(DeroulCombat.lacet("ennemi")).to.equal(0)
			local dx, dz = DeroulCombat.direction(joueur, ennemi)
			expect(math.abs(dx * dx + dz * dz - 1) < 1e-9).to.equal(true)
			expect(dz > 0).to.equal(true)
		end)

		it(
			"rend nil pour une parcelle ou un emplacement inconnus, et une direction par défaut si les points se confondent",
			function()
				local c = deroule(1).combattants[1]
				expect(DeroulCombat.position(c, 0)).never.to.be.ok()
				expect(DeroulCombat.position(c, 7)).never.to.be.ok()
				c = {
					id = "J1",
					camp = "joueur",
					type = "presse_boulons",
					boss = false,
					emplacement = 9,
					vie = 1,
					attaque = 1,
					cadence = 1,
				}
				expect(DeroulCombat.position(c, 1)).never.to.be.ok()
				local dx, dz = DeroulCombat.direction({ x = 1, y = 0, z = 1 }, { x = 1, y = 0, z = 1 })
				expect(dx == 0 and dz == 1).to.equal(true)
			end
		)

		it("met le boss à l'échelle 2", function()
			local profil = Regles.profilNeuf()
			profil.combat.niveauMax = 4
			profil.achats.atelier_capteurs = true
			local d = ReglesCombat.lancer(profil, { "atelier_capteurs", "atelier_capteurs", "atelier_capteurs" }, 5)
			local boss = 0
			for _, c in d.combattants do
				expect(DeroulCombat.echelle(c)).to.equal(if c.boss then 2 else 1)
				if c.boss then
					boss += 1
				end
			end
			expect(boss).to.equal(1)
		end)
	end)

	describe("animations", function()
		it("fait avancer le robot puis revenir : 0 hors de la durée, 1 à mi-course", function()
			expect(DeroulCombat.elan(-1)).to.equal(0)
			expect(DeroulCombat.elan(0)).to.equal(0)
			expect(math.abs(DeroulCombat.elan(DeroulCombat.DUREE_ELAN / 2) - 1) < 1e-9).to.equal(true)
			expect(DeroulCombat.elan(DeroulCombat.DUREE_ELAN)).to.equal(0)
			expect(DeroulCombat.elan(5)).to.equal(0)
			for _, e in { 0.05, 0.1, 0.2 } do
				expect(DeroulCombat.elan(e) > 0 and DeroulCombat.elan(e) <= 1).to.equal(true)
			end
		end)

		it("reste sous 0,3 s, comme toute animation de l'interface", function()
			expect(DeroulCombat.DUREE_ELAN < 0.3).to.equal(true)
			expect(DeroulCombat.DUREE_DISPARITION <= 0.3).to.equal(true)
		end)

		it("fait disparaître un robot détruit de 1 à 0", function()
			expect(DeroulCombat.disparition(0)).to.equal(1)
			expect(DeroulCombat.disparition(DeroulCombat.DUREE_DISPARITION)).to.equal(0)
			expect(DeroulCombat.disparition(10)).to.equal(0)
			expect(DeroulCombat.disparition(-1)).to.equal(1)
		end)

		it("donne la vie restante entre 0 et 1 et sa teinte (pleine, entamée, critique)", function()
			local c = {
				id = "J1",
				camp = "joueur",
				type = "presse_boulons",
				boss = false,
				emplacement = 1,
				vie = 200,
				attaque = 1,
				cadence = 1,
			}
			expect(DeroulCombat.fractionVie(c, 200)).to.equal(1)
			expect(DeroulCombat.fractionVie(c, 50)).to.equal(0.25)
			expect(DeroulCombat.fractionVie(c, 0)).to.equal(0)
			expect(DeroulCombat.fractionVie(c, -10)).to.equal(0)
			expect(DeroulCombat.fractionVie(c, 999)).to.equal(1)
			expect(DeroulCombat.etatVie(1)).to.equal("haute")
			expect(DeroulCombat.etatVie(0.59)).to.equal("moyenne")
			expect(DeroulCombat.etatVie(0.29)).to.equal("basse")
			expect(DeroulCombat.etatVie(0)).to.equal("basse")
		end)
	end)

	describe("argentAffiche (gains annoncés à la fin)", function()
		it("retire du compteur les gains déjà crédités par le serveur", function()
			expect(DeroulCombat.argentAffiche(1500, 500)).to.equal(1000)
			expect(DeroulCombat.argentAffiche(1500, 0)).to.equal(1500)
		end)

		it("ne descend jamais sous 0, même si les gains dépassent l'argent reçu", function()
			expect(DeroulCombat.argentAffiche(300, 500)).to.equal(0)
			expect(DeroulCombat.argentAffiche(-20, 0)).to.equal(0)
		end)

		it("ignore une retenue négative ou invalide : jamais plus que l'argent réel", function()
			expect(DeroulCombat.argentAffiche(800, -50)).to.equal(800)
			expect(DeroulCombat.argentAffiche(800, 0 / 0)).to.equal(800)
		end)

		it("rend tout l'argent à la fin : la valeur du serveur", function()
			local reel = deroule(1) -- le niveau 1 : première victoire, de l'argent à gagner
			local avant = 1000
			local apres = avant + reel.gains.argent -- crédité au lancement
			expect(DeroulCombat.argentAffiche(apres, reel.gains.argent)).to.equal(avant)
			expect(DeroulCombat.argentAffiche(apres, 0)).to.equal(apres)
		end)
	end)
end
