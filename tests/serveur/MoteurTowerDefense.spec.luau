-- Moteur du tower defense (spec 2026-12-22-tower-defense) : vagues, ciblage, effet des rôles, paliers, spéciales, coop,
-- infini, fin de partie. Aucune horloge réelle : chaque avancer() vaut Reglages.TOWER_DEFENSE.pas.
return function()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local ServerScriptService = game:GetService("ServerScriptService")
	local Reglages = require(ReplicatedStorage.Partage.Reglages)
	local ReglesTD = require(ReplicatedStorage.Partage.ReglesTowerDefense)
	local Moteur = require(ServerScriptService.Serveur.MoteurTowerDefense)

	local TD = Reglages.TOWER_DEFENSE
	local EQUIPE = { "presse_boulons", "presse_engrenages", "atelier_cables", "atelier_batteries" }
	local ATTAQUANT, TANK, SOIGNEUR, SOUTIEN = EQUIPE[1], EQUIPE[2], EQUIPE[3], EQUIPE[4]
	-- Carte 1, chemin z = -24 de x = -48 à 32 : la rangée 2 (z = -30) le borde, la colonne 6 est à x = -26.
	local COLONNE, RANGEE = 6, 2

	local function combat(niveau, rangs)
		local robots = {}
		for _, robot in EQUIPE do
			robots[robot] = { niveau = niveau or 1, xp = 0, rangs = rangs or { base = 0, speciale = 0, passive = 0 } }
		end
		return { etapeMax = 0, pieces = 0, robots = robots }
	end

	local function partie(options)
		local o = options or {}
		local joueurs = {}
		for id = 1, o.joueurs or 1 do
			table.insert(joueurs, { id = id, equipe = EQUIPE, combat = combat(o.niveau, o.rangs) })
		end
		return Moteur.creer(o.carte or 1, o.infini or false, joueurs)
	end

	local function riche(p)
		for _, j in p.joueurs do
			j.energie = 1e6
		end
		return p
	end

	-- Avance de `duree` s de temps de partie (ou jusqu'à la fin) ; rend les événements.
	local function avancer(p, duree)
		local evenements = {}
		for _ = 1, math.floor(duree / TD.pas + 0.5) do
			Moteur.avancer(p)
			for _, e in Moteur.vider(p) do
				table.insert(evenements, e)
			end
			if p.finie then
				break
			end
		end
		return evenements
	end

	local function filtrer(evenements, genre)
		local liste = {}
		for _, e in evenements do
			if e.genre == genre then
				table.insert(liste, e)
			end
		end
		return liste
	end

	-- Un seul ennemi, à cette distance, aucune vague en route.
	local function ennemi(p, distance, vie, robot)
		p.prochaine = math.huge
		local e = Moteur.ajouterEnnemi(p, robot or ATTAQUANT, false)
		e.mouvement.distance = distance or 0
		local point = ReglesTD.pointChemin(p.carte, e.mouvement.distance)
		e.distance, e.x, e.z = e.mouvement.distance, point.x, point.z
		e.vie = vie or e.vie
		Moteur.vider(p)
		return e
	end

	describe("Vagues", function()
		it("lance la première après le délai, chaque ennemi à son heure, à l'entrée du chemin", function()
			local p = partie()
			expect(#filtrer(avancer(p, TD.delaiPremiereVague - 0.2), "vague")).to.equal(0)
			local evs = avancer(p, 0.4)
			expect(filtrer(evs, "vague")[1].numero).to.equal(1)
			local premier = filtrer(evs, "ennemi")[1]
			expect(premier.mouvement.distance).to.equal(0)
			expect(premier.vie).to.equal(TD.ennemis.attaquant.vie * TD.cartes[1].facteurVie)
			local groupe = TD.cartes[1].vagues[1].groupes[1]
			evs = avancer(p, groupe.ecart * groupe.nombre)
			expect(#filtrer(evs, "ennemi")).to.equal(groupe.nombre - 1)
		end)

		it("annonce la suivante quand tous sont sortis, et la lance à l'heure dite", function()
			local p = partie()
			p.vieBase = 1e9
			local pause = filtrer(avancer(p, 60), "pause")[1]
			expect(pause.numero).to.equal(2)
			local depart = nil
			p = partie()
			p.vieBase = 1e9
			for _ = 1, 800 do
				Moteur.avancer(p)
				for _, e in Moteur.vider(p) do
					if e.genre == "vague" and e.numero == 2 then
						depart = p.temps
					end
				end
			end
			expect(math.abs(depart - pause.depart) <= TD.pas + 1e-6).to.equal(true)
		end)

		it("durcit les ennemis à chaque vague, et met un boss à la 15e", function()
			local p = partie()
			local avant = Moteur.ajouterEnnemi(p, ATTAQUANT, false).vie
			p.vague = 8
			expect(Moteur.ajouterEnnemi(p, ATTAQUANT, false).vie > avant).to.equal(true)
			local normal, boss = Moteur.ajouterEnnemi(p, ATTAQUANT, false), Moteur.ajouterEnnemi(p, ATTAQUANT, true)
			expect(boss.vie > normal.vie * 5).to.equal(true)
			expect(boss.mouvement.vitesse < normal.mouvement.vitesse).to.equal(true)
			local quinze = Moteur.groupes(1, 15)
			local nombre = 0
			for _, g in quinze do
				nombre += if g.boss then g.nombre else 0
			end
			expect(nombre).to.equal(1)
		end)

		it("continue sans fin en infini : la vague 16 reprend la 1re, plus nombreuse", function()
			local un, seize = Moteur.groupes(2, 1), Moteur.groupes(2, 16)
			expect(seize[1].robot).to.equal(un[1].robot)
			expect(seize[1].nombre > un[1].nombre).to.equal(true)
			local p = partie({ infini = true })
			p.vague, p.vagueFinie = 14, 14
			p.prochaine = p.temps
			p.vieBase = 1e9
			local evs = avancer(p, 80)
			expect(p.finie).never.to.be.ok()
			expect(filtrer(evs, "pause")[1].numero).to.equal(16)
		end)
	end)

	describe("Fin de partie", function()
		it("perd quand la base n'a plus de vie : un ennemi arrivé la blesse et disparaît", function()
			local p = partie()
			local e = ennemi(p, ReglesTD.longueurChemin(1) - 1)
			local evs = avancer(p, 1)
			expect(filtrer(evs, "base")[1].vie).to.equal(TD.vieBase - TD.ennemis.attaquant.degats)
			expect(filtrer(evs, "ennemiRetire")[1].id).to.equal(e.id)
			expect(filtrer(evs, "ennemiRetire")[1].detruit).to.equal(false)
			expect(p.joueurs[1].energie).to.equal(TD.energieDepart) -- rien pour un ennemi passé
			p.vieBase = 1
			ennemi(p, ReglesTD.longueurChemin(1) - 1)
			avancer(p, 1)
			expect(p.finie).to.equal("defaite")
			expect(p.vieBase).to.equal(0)
		end)

		it("gagne quand la vague 15 est détruite, et compte 15 vagues", function()
			local p = partie()
			p.vague, p.vagueFinie = 14, 14
			p.prochaine = p.temps
			for _ = 1, 3000 do
				Moteur.avancer(p)
				for _, e in p.ennemis do
					e.vie = 0
				end
				if p.finie then
					break
				end
			end
			expect(p.finie).to.equal("victoire")
			expect(p.vagueFinie).to.equal(15)
		end)

		it("ne compte une vague réussie qu'une fois tous ses ennemis sortis et partis", function()
			local p = partie()
			avancer(p, TD.delaiPremiereVague + 1)
			expect(p.vagueFinie).to.equal(0)
			for _ = 1, 400 do
				Moteur.avancer(p)
				for _, e in p.ennemis do
					e.vie = 0
				end
				if #p.sorties > 0 then
					expect(p.vagueFinie).to.equal(0)
				end
				if p.vagueFinie > 0 then
					break
				end
			end
			expect(p.vagueFinie).to.equal(1)
		end)

		it("ne fait plus rien une fois finie", function()
			local p = partie()
			p.finie = "defaite"
			avancer(p, 1)
			expect(p.temps).to.equal(0)
			expect(Moteur.poser(p, 1, ATTAQUANT, COLONNE, RANGEE)).to.be.ok()
		end)
	end)

	describe("Pose, renfort, vente", function()
		it("pose contre de l'énergie, une fois par case, et l'annonce", function()
			local p = partie()
			expect(Moteur.poser(p, 1, ATTAQUANT, COLONNE, RANGEE)).never.to.be.ok()
			expect(p.joueurs[1].energie).to.equal(TD.energieDepart - TD.roles.attaquant.cout)
			local e = filtrer(Moteur.vider(p), "robot")[1]
			expect(e.proprietaire).to.equal(1)
			expect(e.colonne).to.equal(COLONNE)
			expect(Moteur.poser(p, 1, ATTAQUANT, COLONNE, RANGEE)).to.equal("case_occupee")
			expect(p.joueurs[1].energie).to.equal(TD.energieDepart - TD.roles.attaquant.cout)
		end)

		it("refuse sans rien débiter : énergie, chemin, robot hors équipe, joueur absent", function()
			local p = partie()
			p.joueurs[1].energie = 10
			expect(Moteur.poser(p, 1, ATTAQUANT, COLONNE, RANGEE)).to.equal("energie")
			expect(Moteur.poser(p, 1, ATTAQUANT, COLONNE, 4)).to.equal("case_invalide")
			expect(Moteur.poser(p, 1, "forge_dragons", COLONNE, RANGEE)).to.equal("robot_invalide")
			expect(Moteur.poser(p, 9, ATTAQUANT, COLONNE, RANGEE)).to.be.ok()
			expect(p.joueurs[1].energie).to.equal(10)
			expect(#p.robots).to.equal(0)
		end)

		it("renforce jusqu'au palier 3, plus fort à chaque fois ; seul le propriétaire", function()
			local p = riche(partie({ joueurs = 2 }))
			Moteur.poser(p, 1, ATTAQUANT, COLONNE, RANGEE)
			local r = p.robots[1]
			expect(Moteur.renforcer(p, 2, r.id)).to.equal("robot_invalide")
			for palier = 1, 3 do
				local avant = p.joueurs[1].energie
				local cout = ReglesTD.coutRenfort(ATTAQUANT, palier - 1)
				expect(Moteur.renforcer(p, 1, r.id)).never.to.be.ok()
				expect(r.palier).to.equal(palier)
				expect(p.joueurs[1].energie).to.equal(avant - cout)
			end
			expect(Moteur.renforcer(p, 1, r.id)).to.equal("palier_max")
			for _, id in { 0, 99, 0 / 0, math.huge, "1", {}, false } do
				expect(Moteur.renforcer(p, 1, id)).to.equal("robot_invalide")
				expect(Moteur.vendre(p, 1, id)).to.equal("robot_invalide")
			end
			p.joueurs[1].energie = 0
			Moteur.poser(p, 2, ATTAQUANT, COLONNE + 1, RANGEE)
			expect(Moteur.renforcer(p, 1, p.robots[2].id)).to.equal("robot_invalide")
		end)

		it("annonce la vie et la vie maximale à chaque palier : celles d'un tank montent", function()
			local p = riche(partie())
			Moteur.poser(p, 1, TANK, COLONNE, RANGEE)
			local r = p.robots[1]
			local depart = Moteur.vider(p)[1].vie
			expect(depart).to.equal(r.vieMax)
			r.vie -= 20
			for palier = 1, 3 do
				Moteur.renforcer(p, 1, r.id)
				local e = filtrer(Moteur.vider(p), "palier")[1]
				expect(e.vieMax).to.equal(math.floor(depart * TD.paliers[palier].puissance + 0.5))
				expect(e.vie).to.equal(e.vieMax - 20)
				expect(r.vie).to.equal(e.vie)
			end
		end)

		it("un tank en panne renforcé reste à terre, sans vie, jusqu'à son retour à mi-vie", function()
			local p = riche(partie())
			Moteur.poser(p, 1, TANK, COLONNE, RANGEE)
			local r = p.robots[1]
			r.vie, r.panneJusqua = 0, TD.dureePanne
			Moteur.vider(p)
			Moteur.renforcer(p, 1, r.id)
			expect(filtrer(Moteur.vider(p), "palier")[1].vie).to.equal(0)
			avancer(p, TD.dureePanne + 0.1)
			expect(r.vie).to.equal(math.floor(r.vieMax / 2))
		end)

		it("rend 70 % de tout ce qui a été dépensé, libère la case, une seule fois", function()
			local p = riche(partie())
			Moteur.poser(p, 1, ATTAQUANT, COLONNE, RANGEE)
			local id = p.robots[1].id
			Moteur.renforcer(p, 1, id)
			local depense = 1e6 - p.joueurs[1].energie
			local avant = p.joueurs[1].energie
			expect(Moteur.vendre(p, 1, id)).never.to.be.ok()
			expect(p.joueurs[1].energie - avant).to.equal(ReglesTD.revente(depense))
			expect(Moteur.vendre(p, 1, id)).to.equal("robot_invalide")
			expect(Moteur.poser(p, 1, TANK, COLONNE, RANGEE)).never.to.be.ok()
		end)
	end)

	describe("Rôles", function()
		-- Un robot de ce type au bord du chemin (la partie est riche), et un ennemi devant lui.
		local function face(robot, options)
			local p = riche(partie(options))
			Moteur.poser(p, 1, robot, COLONNE, RANGEE)
			local x = ReglesTD.centreCase(COLONNE, RANGEE).x
			local e = ennemi(p, x + 48, 1e6)
			return p, e, p.robots[1]
		end

		it("attaquant : tire sur l'ennemi le plus avancé à portée, et lui seul", function()
			local p, devant = face(ATTAQUANT)
			local derriere = ennemi(p, devant.mouvement.distance - 4, 1e6)
			local loin = ennemi(p, 200, 1e6)
			local action = filtrer(avancer(p, 0.2), "action")[1]
			expect(#action.cibles).to.equal(1)
			expect(action.cibles[1].id).to.equal(devant.id)
			expect(action.cibles[1].vie).to.equal(devant.vie)
			expect(derriere.vie).to.equal(1e6)
			expect(loin.vie).to.equal(1e6)
		end)

		it("un ennemi détruit rapporte son énergie et disparaît", function()
			local p, e = face(ATTAQUANT)
			e.vie = 1
			local avant = p.joueurs[1].energie
			local evs = avancer(p, 0.2)
			expect(filtrer(evs, "action")[1].cibles[1].vie).to.equal(0)
			expect(filtrer(evs, "ennemiRetire")[1].detruit).to.equal(true)
			expect(p.joueurs[1].energie).to.equal(avant + TD.ennemis.attaquant.energie)
			expect(#p.ennemis).to.equal(0)
		end)

		it("tank : bloque un ennemi un moment, le relâche, ralentit les autres, et prend des coups", function()
			local p, e, tank = face(TANK)
			for _ = 2, TD.roles.tank.blocage.nombre do
				ennemi(p, e.mouvement.distance - 1, 1e6)
			end
			local autre = ennemi(p, e.mouvement.distance - 3, 1e6) -- un de trop
			local evs = avancer(p, 0.2)
			expect(e.mouvement.vitesse).to.equal(0)
			expect(autre.mouvement.vitesse > 0 and autre.mouvement.vitesse < TD.ennemis.attaquant.vitesse).to.equal(
				true
			)
			local effets = {}
			for _, c in filtrer(evs, "action")[1].cibles do
				effets[c.id] = c.effet
			end
			expect(effets[e.id]).to.equal("bloque")
			expect(effets[autre.id]).to.equal("ralenti")
			avancer(p, TD.roles.tank.blocage.duree + 0.2)
			expect(e.mouvement.vitesse > 0).to.equal(true)
			expect(tank.vie < tank.vieMax).to.equal(true)
		end)

		it("tank à bout de vie : en panne 10 s sans rien bloquer, puis de retour à mi-vie", function()
			local p, e, tank = face(TANK)
			avancer(p, 0.2)
			tank.vie = 1
			local evs = avancer(p, 1.2)
			local panne = filtrer(evs, "vieRobot")
			expect(panne[#panne].panne).to.equal(true)
			expect(panne[#panne].vie).to.equal(0)
			expect(e.mouvement.vitesse > 0).to.equal(true)
			evs = avancer(p, TD.dureePanne - 1.2)
			expect(#filtrer(evs, "action")).to.equal(0)
			local retour = filtrer(avancer(p, 1.5), "vieRobot")[1]
			expect(retour.panne).to.equal(false)
			expect(retour.vie).to.equal(math.floor(tank.vieMax / 2))
		end)

		it("soigneur : répare le tank blessé à portée et la base, jamais au-delà du maximum", function()
			local p = face(SOIGNEUR)
			p.vieBase = TD.vieBase - 0.1
			local evs = avancer(p, 0.2)
			expect(filtrer(evs, "base")[1].vie).to.equal(TD.vieBase)
			Moteur.poser(p, 1, TANK, COLONNE + 1, RANGEE)
			local tank = p.robots[2]
			tank.vie = 1
			p.ennemis = {}
			p.vieBase = 50
			evs = avancer(p, TD.roles.soigneur.periode + 0.1)
			expect(tank.vie > 1).to.equal(true)
			expect(p.vieBase > 50).to.equal(true)
			tank.vie = tank.vieMax - 1
			avancer(p, TD.roles.soigneur.periode)
			expect(tank.vie).to.equal(tank.vieMax)
		end)

		it("soutien : renforce les robots voisins et affaiblit les ennemis à portée", function()
			local function degats(avecSoutien)
				local p, e = face(ATTAQUANT)
				if avecSoutien then
					Moteur.poser(p, 1, SOUTIEN, COLONNE + 1, RANGEE)
					p.robots[2].puissance = 0 -- ses propres dégâts à part
				end
				e.vitesse = 0
				avancer(p, 5)
				return 1e6 - e.vie
			end
			expect(degats(true) > degats(false) * 1.2).to.equal(true)
		end)

		it("le niveau et les rangs des combats comptent, et chaque palier frappe plus fort", function()
			local function degats(options, palier)
				local p, e = face(ATTAQUANT, options)
				for _ = 1, palier or 0 do
					Moteur.renforcer(p, 1, p.robots[1].id)
				end
				e.vitesse = 0
				avancer(p, 3)
				return 1e6 - e.vie
			end
			local un = degats({})
			expect(degats({ niveau = 10 }) > un * 2).to.equal(true)
			expect(degats({ rangs = { base = 5, speciale = 0, passive = 0 } }) > un * 1.3).to.equal(true)
			expect(degats({ rangs = { base = 0, speciale = 0, passive = 5 } }) > un).to.equal(true)
			local avant = un
			for palier = 1, 3 do
				local d = degats({}, palier)
				expect(d > avant).to.equal(true)
				avant = d
			end
		end)

		it("la spéciale part seule au palier 3, pas avant, et attend un ennemi à portée", function()
			local function speciales(palier, avecEnnemi)
				local p, e = face(ATTAQUANT)
				for _ = 1, palier do
					Moteur.renforcer(p, 1, p.robots[1].id)
				end
				if avecEnnemi then
					e.vitesse = 0
				else
					p.ennemis = {}
				end
				local n = 0
				for _, a in filtrer(avancer(p, 40), "action") do
					n += if a.capacite == "speciale" then 1 else 0
				end
				return n
			end
			expect(speciales(2, true)).to.equal(0)
			expect(speciales(3, true) >= 2).to.equal(true)
			expect(speciales(3, false)).to.equal(0)
		end)

		it("la spéciale de chaque robot a un effet", function()
			for robot, fiche in Reglages.COMBAT.robots do
				local joueur = { id = 1, equipe = { robot, TANK }, combat = combat() }
				local p = riche(Moteur.creer(1, false, { joueur }))
				Moteur.poser(p, 1, robot, COLONNE, RANGEE)
				Moteur.poser(p, 1, TANK, COLONNE + 1, RANGEE)
				local e = ennemi(p, ReglesTD.centreCase(COLONNE, RANGEE).x + 48, 1e6)
				p.robots[2].vie, p.vieBase = 10, 20
				Moteur.jouerSpeciale(p, p.robots[1])
				local a = filtrer(Moteur.vider(p), "action")[1]
				assert(a and a.capacite == "speciale" and #a.cibles > 0, `{robot} ({fiche.role}) : aucun effet`)
				expect(e.vie <= 1e6).to.equal(true)
			end
		end)
	end)

	describe("Débit", function()
		-- Une foule immobile à portée d'un robot au bord du chemin ; rend la partie, le robot et ses actions pendant 5 s.
		local function foule(robot, nombre, preparer)
			local p = riche(partie({ niveau = 10 }))
			Moteur.poser(p, 1, robot, COLONNE, RANGEE)
			for rang = 1, nombre do
				ennemi(p, 20 + rang * 0.1, 1e6).vitesse = 0
			end
			if preparer then
				preparer(p, p.robots[1])
			end
			return p, p.robots[1], filtrer(avancer(p, 5), "action")
		end

		for _, robot in { TANK, SOUTIEN } do
			it(`{robot} : au plus 4 cibles par action, et chaque ennemi finit par montrer son effet`, function()
				local _, _, actions = foule(robot, 6)
				local vus, nombre = {}, 0
				for _, a in actions do
					expect(#a.cibles >= 1 and #a.cibles <= 4).to.equal(true)
					for _, c in a.cibles do
						if c.effet and not vus[c.id] then
							vus[c.id] = true
							nombre += 1
						end
					end
				end
				expect(nombre).to.equal(6)
			end)
		end

		it("un effet déjà montré n'est renvoyé que presque fini, avant de s'éteindre", function()
			local _, soutien, actions = foule(SOUTIEN, 2)
			local premier = actions[1].cibles[1].id
			local fin, envois = nil, 0
			for _, a in actions do
				for _, c in a.cibles do
					if c.id ~= premier then -- le premier est envoyé à chaque action : il perd de la vie
						envois += 1
						local maintenant = c.jusqua - TD.dureeEffet
						if fin then
							expect(maintenant <= fin + 1e-6).to.equal(true)
							expect(fin - maintenant < soutien.periode).to.equal(true)
						end
						fin = c.jusqua
					end
				end
			end
			expect(envois >= 2 and envois < #actions).to.equal(true)
		end)

		it(
			"une spéciale qui blesse une foule donne la vie de tous : 4 cibles animées, les autres dans vies",
			function()
				local ids = {}
				for id, fiche in Reglages.COMBAT.robots do
					if fiche.speciale.cible == "ennemis" and fiche.speciale.effets[1].genre == "degats" then
						table.insert(ids, id)
					end
				end
				table.sort(ids)
				local p = foule(ATTAQUANT, 7)
				p.robots[1].robot = ids[1]
				Moteur.vider(p)
				expect(Moteur.jouerSpeciale(p, p.robots[1])).to.equal(true)
				local action = filtrer(Moteur.vider(p), "action")[1]
				expect(#action.cibles).to.equal(4)
				expect(#action.vies).to.equal(3 * 2)
				local vies = {}
				for _, c in action.cibles do
					vies[c.id] = c.vie
				end
				for rang = 1, #action.vies, 2 do
					vies[action.vies[rang]] = action.vies[rang + 1]
				end
				for _, e in p.ennemis do
					expect(vies[e.id]).to.equal(e.vie)
					expect(e.vie < 1e6).to.equal(true)
				end
			end
		)
	end)

	describe("Coop", function()
		it("durcit les ennemis selon le nombre de joueurs, donne de l'énergie à chacun", function()
			local seul, deux = partie(), partie({ joueurs = 2 })
			local a, b = Moteur.ajouterEnnemi(seul, ATTAQUANT, false), Moteur.ajouterEnnemi(deux, ATTAQUANT, false)
			expect(math.abs(b.vie / a.vie - TD.coop.vie[2]) < 0.05).to.equal(true)
			deux.prochaine = math.huge
			b.vie = 0
			avancer(deux, 0.1)
			for id = 1, 2 do
				local attendu = TD.energieDepart + TD.ennemis.attaquant.energie * TD.coop.energie[2]
				expect(math.abs(deux.joueurs[id].energie - attendu) < 1e-6).to.equal(true)
			end
		end)

		it("lance la vague en avance à plus de la moitié des présents, une voix par joueur", function()
			for joueurs, requis in { 1, 2, 2, 3 } do
				local p = partie({ joueurs = joueurs })
				for voix = 1, requis do
					expect(p.vague).to.equal(0)
					expect(Moteur.appeler(p, voix)).to.equal(true)
					expect(Moteur.appeler(p, voix)).to.equal(false) -- déjà demandé
					avancer(p, 0.1)
				end
				expect(p.vague).to.equal(1)
				expect(Moteur.appeler(p, 1)).to.equal(false) -- la vague n'est pas toute sortie
			end
		end)

		it("au départ d'un joueur : ses robots restent et tirent, les voix sont recomptées", function()
			local p = partie({ joueurs = 2 })
			Moteur.poser(p, 2, ATTAQUANT, COLONNE, RANGEE)
			Moteur.appeler(p, 1)
			avancer(p, 0.1)
			expect(p.vague).to.equal(0)
			Moteur.partir(p, 2)
			local evs = Moteur.vider(p)
			expect(filtrer(evs, "depart")[1].userId).to.equal(2)
			expect(filtrer(evs, "appels")[1].requis).to.equal(1)
			avancer(p, 0.1)
			expect(p.vague).to.equal(1)
			expect(#p.robots).to.equal(1)
			expect(Moteur.poser(p, 2, ATTAQUANT, COLONNE + 1, RANGEE)).to.be.ok()
			expect(Moteur.renforcer(p, 1, p.robots[1].id)).to.equal("robot_invalide")
		end)
	end)

	describe("Client et serveur", function()
		it("les mouvements envoyés suffisent à retrouver la position exacte de chaque ennemi", function()
			local p = riche(partie())
			for colonne = 4, 16, 3 do
				Moteur.poser(p, 1, TANK, colonne, RANGEE)
			end
			local vus = {}
			for _ = 1, 600 do
				Moteur.avancer(p)
				for _, e in Moteur.vider(p) do
					if e.genre == "ennemi" or e.genre == "mouvement" then
						vus[e.id] = e.mouvement
					end
				end
				for _, e in p.ennemis do
					local d = ReglesTD.distanceEnnemi(1, vus[e.id], p.temps)
					assert(math.abs(d - e.distance) < 1e-6, `ennemi {e.id} : {d} au lieu de {e.distance}`)
				end
			end
		end)

		it("est déterministe : la même partie donne les mêmes événements", function()
			local function jouer()
				local p = partie()
				Moteur.poser(p, 1, ATTAQUANT, COLONNE, RANGEE)
				Moteur.poser(p, 1, TANK, COLONNE + 2, RANGEE)
				local traces = {}
				for _, e in avancer(p, 120) do
					table.insert(traces, `{e.genre}:{e.id or e.vie or e.numero or ""}`)
				end
				return table.concat(traces, " ")
			end
			expect(jouer()).to.equal(jouer())
		end)
	end)
end
