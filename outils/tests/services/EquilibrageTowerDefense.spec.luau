-- Équilibrage du tower defense (spec 2026-12-22-tower-defense), version rapide : un joueur simulé raisonnable
-- (outils/equilibrage/JoueurTowerDefense) joue le vrai moteur. Bornes larges, peu de parties : les mesures fines viennent
-- de « node outils/equilibrage/tower-defense.mjs ». Chiffres imprimés.
return function()
	local Reglages = require("src/partage/Reglages.luau")
	local ProgressionCombat = require("src/partage/ProgressionCombat.luau")
	local Progression = require("src/serveur/ProgressionTowerDefense.luau")
	local Joueur = require("outils/equilibrage/JoueurTowerDefense.luau")

	local COMBAT = Reglages.COMBAT
	local TOUS = Joueur.robots()
	local MINUTES_COMBAT = 2 -- durée d'un combat tour par tour (EquilibrageCombat.spec)

	-- Joue `nombre` parties ; rend le taux de réussite, les vagues moyennes et la durée moyenne (s) des victoires.
	local function mesurer(nombre, options)
		local hasard = Joueur.hasard(4242)
		local victoires, vagues, duree = 0, 0, 0
		for essai = 1, nombre do
			local equipes = {}
			for _ = 1, options.joueurs or 1 do
				table.insert(equipes, options.equipe or Joueur.equipe(hasard, TOUS, 5, true))
			end
			local r = Joueur.jouer({
				carte = options.carte,
				infini = options.infini,
				equipes = equipes,
				niveau = options.niveau,
				rangs = options.niveau // 2,
				poids = options.poids,
				graine = 1000 + essai * 77,
			})
			vagues += r.vagues / nombre
			if r.finie == "victoire" then
				victoires += 1
				duree += r.duree
			end
		end
		return victoires / nombre, vagues, if victoires > 0 then duree / victoires else 0
	end

	describe("Difficulté et durée", function()
		-- Niveau où la carte est jouable, et niveau où elle est encore hors de portée.
		for carte, niveaux in { { facile = 2 }, { facile = 5, dur = 1 }, { facile = 9, dur = 4 } } do
			it(`carte {carte} : se gagne au niveau {niveaux.facile}, en 7 à 9 min`, function()
				local taux, _, duree = mesurer(3, { carte = carte, niveau = niveaux.facile })
				print(
					`[TowerDefense] carte {carte}, niveau {niveaux.facile} : {math.floor(taux * 100)} % de réussite, {math.floor(
						duree
					)} s`
				)
				expect(taux >= 0.66).to.equal(true)
				expect(duree >= 7 * 60 and duree <= 9 * 60).to.equal(true)
				if niveaux.dur then
					expect(mesurer(2, { carte = carte, niveau = niveaux.dur }) <= 0.5).to.equal(true)
				end
			end)
		end

		it("un débutant avec un seul robot passe déjà des vagues de la carte 1, donc gagne quelque chose", function()
			local _, vagues = mesurer(3, { carte = 1, niveau = 1, equipe = { "presse_boulons" } })
			expect(vagues >= 5).to.equal(true)
		end)

		it("la coop à 4 n'est ni plus facile ni plus dure que le solo de plus d'un niveau environ", function()
			expect(mesurer(1, { carte = 2, niveau = 5, joueurs = 4 }) == 1).to.equal(true)
			expect(mesurer(1, { carte = 2, niveau = 2, joueurs = 4 }) == 0).to.equal(true)
		end)
	end)

	describe("Rôles", function()
		it("se passer d'un rôle ne fait ni tout perdre ni tout gagner", function()
			local _, complet = mesurer(3, { carte = 1, infini = true, niveau = 1 })
			for role in COMBAT.roles do
				local poids = { attaquant = 5, tank = 2, soutien = 2, soigneur = 1 }
				poids[role] = 1e-3
				local _, sans = mesurer(3, { carte = 1, infini = true, niveau = 1, poids = poids })
				print(`[TowerDefense] infini niveau 1 : {math.floor(complet)} vagues, sans {role} {math.floor(sans)}`)
				assert(sans >= complet * 0.8 and sans <= complet * 1.08, `{role} : {sans} vagues contre {complet}`)
			end
		end)
	end)

	describe("Gains comparés aux combats tour par tour", function()
		it("par minute, aucun mode ne rend l'autre inutile", function()
			-- Combat : étape du milieu de chaque chapitre, rejouée. Tower defense : carte finie, en 8 min.
			for carte = 1, 3 do
				local etape = carte * 10 - 5
				local xp, pieces = Progression.gains(carte, 15, true)
				-- XP par minute, tous robots engagés confondus : 5 en tower defense, 3 en combat.
				local xpTD, xpCombat = xp * 5 / 8, ProgressionCombat.xpEtape(etape) * COMBAT.equipe / MINUTES_COMBAT
				local piecesTD = pieces / 8
				local piecesCombat = ProgressionCombat.piecesEtape(etape, false) / MINUTES_COMBAT
				print(
					`[TowerDefense] carte {carte} contre étape {etape}, par min : XP {math.floor(xpTD)} / {math.floor(
						xpCombat
					)}, pièces {math.floor(piecesTD * 10) / 10} / {math.floor(piecesCombat * 10) / 10}`
				)
				for _, rapport in { xpTD / xpCombat, piecesTD / piecesCombat } do
					assert(rapport >= 0.5 and rapport <= 2, `carte {carte} : rapport {rapport}`)
				end
			end
		end)
	end)
end
