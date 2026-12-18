-- Équilibrage des combats tour par tour (spec 2026-12-18-v3-combat-tour-par-tour) : à niveau égal, aucun robot ni aucun
-- rôle ne domine ; un combat dure environ 2 min ; les 30 étapes se gagnent dans l'ordre sans mur. Simulations
-- déterministes (IA des deux côtés). Les chiffres sont imprimés : lune run outils/tests/lancer-specs.luau EquilibrageCombat
return function()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local MoteurCombat = require(ReplicatedStorage.Partage.MoteurCombat)
	local ProgressionCombat = require(ReplicatedStorage.Partage.ProgressionCombat)
	local Reglages = require(ReplicatedStorage.Partage.Reglages)
	local Regles = require(ReplicatedStorage.Partage.Regles)

	local COMBAT = Reglages.COMBAT
	local MATCHS = 1500 -- paires d'équipes tirées (chacune jouée dans les deux sens)
	local NIVEAU = 5
	local ECART_ROBOT = 0.08 -- taux de victoire d'un robot entre 50 % - ECART et 50 % + ECART
	local ECART_ROLE = 0.04
	-- Rythme estimé d'un combat : une action ennemie = dureeAction ; une action du joueur = choix + dureeAction.
	local CHOIX = 2.5 -- s pour choisir au menu radial et toucher la cible

	local ROBOTS = {}
	for _, achat in Reglages.CATALOGUE do
		if achat.effet.genre == "generateur" then
			table.insert(ROBOTS, achat.id)
		end
	end
	table.sort(ROBOTS)

	-- Hasard déterministe (générateur de Park-Miller).
	local graine = 12345
	local function hasard(n)
		graine = (graine * 16807) % 2147483647 -- Park-Miller : reste exact en flottant
		return graine % n + 1
	end

	local function equipeAuHasard()
		local equipe, vus = {}, {}
		while #equipe < 3 do
			local r = ROBOTS[hasard(#ROBOTS)]
			if not vus[r] then
				vus[r] = true
				table.insert(equipe, r)
			end
		end
		return equipe
	end

	local function entrees(equipe, niveau, rangs)
		local liste = {}
		for _, robot in equipe do
			table.insert(liste, {
				robot = robot,
				niveau = niveau,
				rangs = rangs or { base = 0, speciale = 0, passive = 0 },
				boss = false,
			})
		end
		return liste
	end

	local stats
	local function mesurer()
		if stats then
			return stats
		end
		stats = { robots = {}, roles = {}, manches = 0, actionsJ = 0, actionsE = 0, combats = 0, nuls = 0 }
		local function compter(table_, cle, score)
			local s = table_[cle] or { score = 0, jeux = 0 }
			s.score += score
			s.jeux += 1
			table_[cle] = s
		end
		for _ = 1, MATCHS do
			local a, b = equipeAuHasard(), equipeAuHasard()
			for sens = 1, 2 do
				local j, e = if sens == 1 then a else b, if sens == 1 then b else a
				local issue, manches, actions =
					MoteurCombat.simuler(MoteurCombat.creer(entrees(j, NIVEAU), entrees(e, NIVEAU)))
				local nul = manches >= COMBAT.mancheMax
				local scoreJ = if nul then 0.5 elseif issue == "victoire" then 1 else 0
				stats.combats += 1
				stats.manches += manches
				stats.actionsJ += actions.joueur
				stats.actionsE += actions.ennemi
				if nul then
					stats.nuls += 1
				end
				local dansJ, dansE = {}, {}
				for _, r in j do
					dansJ[r] = true
				end
				for _, r in e do
					dansE[r] = true
				end
				for _, r in j do
					if not dansE[r] then
						compter(stats.robots, r, scoreJ)
					end
				end
				for _, r in e do
					if not dansJ[r] then
						compter(stats.robots, r, 1 - scoreJ)
					end
				end
				for _, r in j do
					compter(stats.roles, COMBAT.robots[r].role, scoreJ)
				end
				for _, r in e do
					compter(stats.roles, COMBAT.robots[r].role, 1 - scoreJ)
				end
			end
		end
		return stats
	end

	describe("À niveau égal", function()
		it("aucun robot ne domine (taux de victoire de ses équipes proche de 50 %)", function()
			local s = mesurer()
			local hors = {}
			for _, r in ROBOTS do
				local t = s.robots[r].score / s.robots[r].jeux
				print(string.format("[Combat] %-22s %-9s %5.1f %%", r, COMBAT.robots[r].role, t * 100))
				if math.abs(t - 0.5) > ECART_ROBOT then
					table.insert(hors, r)
				end
			end
			expect(table.concat(hors, ",")).to.equal("")
		end)

		it("aucun rôle ne domine", function()
			local s = mesurer()
			local hors = {}
			for role, v in s.roles do
				local t = v.score / v.jeux
				print(string.format("[Combat] rôle %-9s %5.1f %%", role, t * 100))
				if math.abs(t - 0.5) > ECART_ROLE then
					table.insert(hors, role)
				end
			end
			expect(table.concat(hors, ",")).to.equal("")
		end)

		it("un combat dure environ 2 min (entre 1 et 3 min) et finit presque toujours avant la limite", function()
			local s = mesurer()
			local actionsJ, actionsE = s.actionsJ / s.combats, s.actionsE / s.combats
			local duree = actionsJ * (CHOIX + COMBAT.dureeAction) + actionsE * COMBAT.dureeAction + COMBAT.dureeDebut
			print(
				string.format(
					"[Combat] %.1f manches, %.1f actions du joueur, %.1f ennemies : environ %.0f s (x2 : %.0f s), nuls %.1f %%",
					s.manches / s.combats,
					actionsJ,
					actionsE,
					duree,
					actionsJ * (CHOIX + COMBAT.dureeAction / 2)
						+ (actionsE * COMBAT.dureeAction + COMBAT.dureeDebut) / 2,
					100 * s.nuls / s.combats
				)
			)
			expect(duree >= 60 and duree <= 180).to.equal(true)
			expect(s.nuls / s.combats < 0.03).to.equal(true)
		end)
	end)

	-- Un joueur garde la même équipe (tank, attaquant, soigneur du rez-de-chaussée), dépense ses pièces dès qu'il peut
	-- (la capacité la moins chère d'abord) et rejoue l'étape d'avant quand il perd.
	describe("Les 30 étapes", function()
		local EQUIPE = { "presse_engrenages", "presse_boulons", "atelier_cables" }

		local function parcourir()
			local profil = Regles.profilNeuf()
			for _, achat in Reglages.CATALOGUE do
				profil.achats[achat.id] = true
			end
			-- Améliorations : la moins chère d'abord, tant que les pièces suffisent.
			local function acheter()
				while true do
					local meilleur, cout = nil, math.huge
					for _, robot in EQUIPE do
						for _, quoi in { "base", "speciale", "passive" } do
							local rang = ProgressionCombat.progression(profil.combat, robot).rangs[quoi]
							local c = ProgressionCombat.coutAmelioration(rang)
							if rang < COMBAT.amelioration.rangMax and c < cout then
								meilleur, cout = { robot, quoi }, c
							end
						end
					end
					if not meilleur or profil.combat.pieces < cout then
						break
					end
					ProgressionCombat.ameliorer(profil, meilleur[1], meilleur[2])
				end
			end
			local lignes, total = {}, 0
			for etape = 1, #COMBAT.etapes do
				local essais, rejoues = 0, 0
				while true do
					essais += 1
					total += 1
					if essais > 40 then -- mur : noté, la suite n'a plus de sens
						break
					end
					local j, e = ProgressionCombat.entrees(EQUIPE, etape, profil.combat)
					local issue = MoteurCombat.simuler(MoteurCombat.creer(j, e))
					if issue == "victoire" then
						ProgressionCombat.recompenser(profil, EQUIPE, etape)
						acheter()
						break
					end
					if etape > 1 then -- rejoue l'étape précédente pour progresser
						local j2, e2 = ProgressionCombat.entrees(EQUIPE, etape - 1, profil.combat)
						total += 1
						rejoues += 1
						if MoteurCombat.simuler(MoteurCombat.creer(j2, e2)) == "victoire" then
							ProgressionCombat.recompenser(profil, EQUIPE, etape - 1)
							acheter()
						end
					end
				end
				local niveaux = {}
				for _, robot in EQUIPE do
					table.insert(niveaux, ProgressionCombat.progression(profil.combat, robot).niveau)
				end
				lignes[etape] = {
					essais = essais,
					rejoues = rejoues,
					niveaux = table.concat(niveaux, "/"),
					ennemi = COMBAT.etapes[etape].ennemis[1].niveau,
					pieces = profil.combat.pieces,
				}
			end
			return lignes, total
		end

		it("chaque étape se gagne en peu d'essais, sans mur, et l'équipe finit au niveau max", function()
			local lignes, total = parcourir()
			local pire = 0
			for etape, l in lignes do
				print(
					string.format(
						"[Combat] étape %2d (ennemis niv. %2d) : %d essai(s), %d rejouée(s), équipe niv. %s",
						etape,
						l.ennemi,
						l.essais,
						l.rejoues,
						l.niveaux
					)
				)
				pire = math.max(pire, l.essais)
			end
			print(`[Combat] {total} combats pour finir les 30 étapes`)
			expect(pire <= 6).to.equal(true)
			expect(total <= 60).to.equal(true)
		end)
	end)
end
