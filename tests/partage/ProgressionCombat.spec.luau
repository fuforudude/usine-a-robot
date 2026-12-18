-- Progression des combats tour par tour (spec 2026-12-18-v3-combat-tour-par-tour) : catalogue des robots, 30 étapes,
-- validation d'un lancement, XP et niveaux, récompenses, améliorations des capacités.
return function()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local ProgressionCombat = require(ReplicatedStorage.Partage.ProgressionCombat)
	local Reglages = require(ReplicatedStorage.Partage.Reglages)
	local Regles = require(ReplicatedStorage.Partage.Regles)

	local COMBAT = Reglages.COMBAT
	local EQUIPE = { "presse_boulons", "presse_engrenages", "atelier_cables" }

	local function profil()
		local p = Regles.profilNeuf()
		for _, r in EQUIPE do
			p.achats[r] = true
		end
		return p
	end

	describe("Catalogue", function()
		it("chaque usine a son robot de combat, avec un rôle et 3 capacités distinctes", function()
			local roles = { tank = true, attaquant = true, soigneur = true, soutien = true }
			local animations = { coup = true, tir = true, soin = true, bouclier = true, special = true }
			local nombre = 0
			for _, achat in Reglages.CATALOGUE do
				if achat.effet.genre == "generateur" then
					nombre += 1
					local r = COMBAT.robots[achat.id]
					expect(r).to.be.ok()
					expect(roles[r.role]).to.equal(true)
					expect(r.base.nom ~= r.speciale.nom and r.speciale.nom ~= r.passive.nom).to.equal(true)
					expect(r.base.recharge).never.to.be.ok()
					expect((r.speciale.recharge or 0) >= 2).to.equal(true)
					expect(animations[r.base.animation] and animations[r.speciale.animation]).to.equal(true)
					expect(animations[r.passive.animation]).to.equal(true)
				end
			end
			local robots = 0
			for _ in COMBAT.robots do
				robots += 1
			end
			expect(robots).to.equal(nombre)
		end)

		it("à niveau égal, deux robots du même rôle ont les mêmes statistiques", function()
			local a = ProgressionCombat.statistiques("presse_boulons", 4)
			local b = ProgressionCombat.statistiques("forge_dragons", 4)
			expect(a.vie).to.equal(b.vie)
			expect(a.attaque).to.equal(b.attaque)
			expect(a.vitesse).to.equal(b.vitesse)
		end)

		it("chaque étage apporte au moins trois rôles", function()
			for etage = 0, 2 do
				local roles, n = {}, 0
				for _, achat in Reglages.catalogue(etage) do
					if achat.effet.genre == "generateur" and not roles[COMBAT.robots[achat.id].role] then
						roles[COMBAT.robots[achat.id].role] = true
						n += 1
					end
				end
				expect(n >= 3).to.equal(true)
			end
		end)
	end)

	describe("Étapes", function()
		it("30 étapes, 3 chapitres de 10, un boss à la 10e de chacun", function()
			expect(#COMBAT.etapes).to.equal(30)
			for numero, etape in COMBAT.etapes do
				expect(etape.chapitre).to.equal(math.ceil(numero / 10))
				local boss = false
				for _, e in etape.ennemis do
					boss = boss or e.boss
					expect(COMBAT.robots[e.robot]).to.be.ok()
				end
				expect(boss).to.equal(numero % 10 == 0)
				expect(etape.ennemis[1].boss or not boss).to.equal(true) -- le boss en premier
			end
		end)

		it("les ennemis montent en niveau, de 1 à 10, et viennent de l'étage de leur chapitre", function()
			local precedent = 0
			for _, etape in COMBAT.etapes do
				local plus = 0
				for _, e in etape.ennemis do
					plus = math.max(plus, e.niveau)
					expect(e.niveau >= 1 and e.niveau <= COMBAT.niveauMax).to.equal(true)
					expect(Reglages.ETAGE_DE[e.robot]).to.equal(etape.chapitre - 1)
				end
				expect(plus >= precedent).to.equal(true)
				precedent = plus
			end
			expect(precedent).to.equal(10)
		end)

		it("un chapitre ne s'ouvre qu'avec un robot de son étage", function()
			local p = profil()
			expect(ProgressionCombat.chapitreOuvert(1, p.achats)).to.equal(true)
			expect(ProgressionCombat.chapitreOuvert(2, p.achats)).to.equal(false)
			p.achats.atelier_drones = true
			expect(ProgressionCombat.chapitreOuvert(2, p.achats)).to.equal(true)
			p.combat.etapeMax = 10
			p.achats.atelier_drones = nil
			expect(ProgressionCombat.etapeJouable(p.combat, p.achats)).to.equal(10)
			p.achats.atelier_drones = true
			expect(ProgressionCombat.etapeJouable(p.combat, p.achats)).to.equal(11)
		end)
	end)

	describe("Lancer une étape", function()
		it("accepte 3 robots différents débloqués et l'étape suivante", function()
			local p = profil()
			expect(ProgressionCombat.refusLancement(EQUIPE, 1, p.achats, p.combat)).never.to.be.ok()
		end)

		it("refuse une équipe malformée (type, taille, doublon, inconnu)", function()
			local p = profil()
			for _, equipe in
				{
					"presse_boulons",
					{},
					{ "presse_boulons", "presse_engrenages" },
					{ "presse_boulons", "presse_engrenages", "atelier_cables", "atelier_moteurs" },
					{ "presse_boulons", "presse_boulons", "atelier_cables" },
					{ "presse_boulons", "presse_engrenages", "inconnu" },
					{ "presse_boulons", "presse_engrenages", 3 },
					{ a = "presse_boulons", b = "presse_engrenages", c = "atelier_cables" },
				}
			do
				expect(ProgressionCombat.refusLancement(equipe, 1, p.achats, p.combat)).to.equal("equipe_invalide")
			end
		end)

		it("refuse un robot dont l'usine n'est pas achetée", function()
			local p = profil()
			local equipe = { "presse_boulons", "presse_engrenages", "atelier_moteurs" }
			expect(ProgressionCombat.refusLancement(equipe, 1, p.achats, p.combat)).to.equal("robot_verrouille")
		end)

		it("refuse une étape malformée, verrouillée, ou d'un chapitre fermé", function()
			local p = profil()
			for _, etape in { 0, 31, 1.5, 0 / 0, "1", math.huge } do
				expect(ProgressionCombat.refusLancement(EQUIPE, etape, p.achats, p.combat)).to.equal("etape_invalide")
			end
			expect(ProgressionCombat.refusLancement(EQUIPE, 2, p.achats, p.combat)).to.equal("etape_verrouillee")
			p.combat.etapeMax = 10
			expect(ProgressionCombat.refusLancement(EQUIPE, 11, p.achats, p.combat)).to.equal("chapitre_ferme")
			expect(ProgressionCombat.refusLancement(EQUIPE, 5, p.achats, p.combat)).never.to.be.ok() -- rejouer
		end)
	end)

	describe("XP, récompenses", function()
		it("l'XP fait monter de niveau, jusqu'au niveau 10 seulement", function()
			local p = { niveau = 1, xp = 0, rangs = { base = 0, speciale = 0, passive = 0 } }
			ProgressionCombat.gagnerXp(p, ProgressionCombat.xpPourNiveau(1) :: number + 1)
			expect(p.niveau).to.equal(2)
			expect(p.xp).to.equal(1)
			ProgressionCombat.gagnerXp(p, 1e9)
			expect(p.niveau).to.equal(COMBAT.niveauMax)
			expect(p.xp).to.equal(0)
			expect(ProgressionCombat.xpPourNiveau(COMBAT.niveauMax)).never.to.be.ok()
		end)

		it("une victoire donne XP aux robots engagés, pièces, un peu d'argent, et ouvre l'étape suivante", function()
			local p = profil()
			p.achats.presse_engrenages = true
			local gains = ProgressionCombat.recompenser(p, EQUIPE, 1)
			expect(gains.premiere).to.equal(true)
			expect(gains.pieces).to.equal(ProgressionCombat.piecesEtape(1, true))
			expect(gains.argent).to.equal(Regles.revenuParSeconde(p.achats) * COMBAT.recompenses.secondes)
			expect(p.argent).to.equal(gains.argent)
			expect(p.combat.pieces).to.equal(gains.pieces)
			expect(p.combat.etapeMax).to.equal(1)
			for _, r in EQUIPE do
				expect(p.combat.robots[r].xp + 0 >= 0).to.equal(true)
				expect(p.combat.robots[r].niveau >= 1).to.equal(true)
			end
			expect(p.combat.robots.atelier_moteurs).never.to.be.ok()
		end)

		it("rejouer une étape gagnée : toute l'XP, une part des pièces, pas d'argent", function()
			local p = profil()
			ProgressionCombat.recompenser(p, EQUIPE, 1)
			local argent = p.argent
			local gains = ProgressionCombat.recompenser(p, EQUIPE, 1)
			expect(gains.premiere).to.equal(false)
			expect(gains.argent).to.equal(0)
			expect(p.argent).to.equal(argent)
			expect(gains.xp).to.equal(ProgressionCombat.xpEtape(1))
			expect(gains.pieces < ProgressionCombat.piecesEtape(1, true)).to.equal(true)
		end)

		it("un boss rapporte plus", function()
			expect(ProgressionCombat.piecesEtape(10, true) > ProgressionCombat.piecesEtape(11, true)).to.equal(true)
		end)

		it("« Combat suivant » : l'étape d'après une victoire, la même après une défaite", function()
			local p = profil()
			p.combat.etapeMax = 3
			expect(ProgressionCombat.etapeSuivante(3, true, p.combat, p.achats)).to.equal(4)
			expect(ProgressionCombat.etapeSuivante(3, false, p.combat, p.achats)).to.equal(3)
			p.combat.etapeMax = 10
			expect(ProgressionCombat.etapeSuivante(10, true, p.combat, p.achats)).never.to.be.ok() -- chapitre 2 fermé
		end)
	end)

	describe("Améliorer une capacité", function()
		it("débite les pièces et monte le rang", function()
			local p = profil()
			p.combat.pieces = 100
			expect(ProgressionCombat.ameliorer(p, "presse_boulons", "speciale")).never.to.be.ok()
			expect(p.combat.pieces).to.equal(100 - ProgressionCombat.coutAmelioration(0))
			expect(p.combat.robots.presse_boulons.rangs.speciale).to.equal(1)
		end)

		it("refuse : pas les moyens, rang max, robot verrouillé, demande malformée", function()
			local p = profil()
			expect(ProgressionCombat.ameliorer(p, "presse_boulons", "base")).to.equal("trop_pauvre")
			p.combat.pieces = 1e9
			p.combat.robots.presse_boulons =
				{ niveau = 1, xp = 0, rangs = { base = COMBAT.amelioration.rangMax, speciale = 0, passive = 0 } }
			expect(ProgressionCombat.ameliorer(p, "presse_boulons", "base")).to.equal("rang_max")
			expect(ProgressionCombat.ameliorer(p, "atelier_moteurs", "base")).to.equal("robot_verrouille")
			for _, demande in
				{ { 1, "base" }, { "presse_boulons", "autre" }, { "presse_boulons", nil }, { "x", "base" } }
			do
				expect(ProgressionCombat.ameliorer(p, demande[1], demande[2])).to.equal("demande_invalide")
			end
			expect(p.combat.pieces).to.equal(1e9)
		end)

		it("un rang renforce la capacité", function()
			local MoteurCombat = require(ReplicatedStorage.Partage.MoteurCombat)
			local function degats(rang)
				local etat = MoteurCombat.creer({
					{
						robot = "presse_boulons",
						niveau = 1,
						rangs = { base = rang, speciale = 0, passive = 0 },
						boss = false,
					},
				}, {
					{
						robot = "presse_engrenages",
						niveau = 1,
						rangs = { base = 0, speciale = 0, passive = 0 },
						boss = false,
					},
				})
				MoteurCombat.debuterTour(etat)
				return MoteurCombat.jouer(etat, "base", "E1")[1].valeur
			end
			expect(degats(5) > degats(0)).to.equal(true)
		end)
	end)
end
