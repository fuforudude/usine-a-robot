-- Équilibrage des combats tour par tour (spec 2026-12-18-v3-combat-tour-par-tour) : à niveau égal, aucun robot ni aucun
-- rôle ne domine ; un combat dure environ 2 min ; les 30 étapes se gagnent dans l'ordre sans mur, en environ 50 combats
-- avec la même équipe (A) et nettement plus si l'on change d'équipe à chaque chapitre (B). Simulations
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

	-- Un joueur dépense ses pièces dès qu'il peut (la capacité la moins chère d'abord). Deux façons de jouer :
	--  A. il garde la même équipe (tank, attaquant, soigneur du rez-de-chaussée) pendant les 30 étapes et rejoue l'étape
	--     d'avant quand il perd (le cas le plus favorable : ses robots gardent leur avance de niveau) ;
	--  B. il change d'équipe à chaque chapitre : un tank, un attaquant et un soigneur de l'étage, niveau 1, et quand il
	--     perd il rejoue la plus haute étape non boss à sa portée (ennemis pas plus forts que son robot le plus faible)
	--     jusqu'à gagner un niveau (un rang une fois au niveau max), puis retente (au plus RETENTES_MAX rejouées d'affilée).
	describe("Les 30 étapes", function()
		local EQUIPE_REZ = { "presse_engrenages", "presse_boulons", "atelier_cables" }
		local RETENTES_MAX = 12
		local ECHECS_AVANT_CHANGEMENT = 8

		-- Un tank, un attaquant, un soigneur de l'étage de ce chapitre ; `variante` (1, 2, 3…) change le robot pris dans
		-- chaque rôle, pour que le résultat ne dépende pas d'un trio tombé juste ou pas de chance.
		local function equipeDuChapitre(chapitre, variante)
			if chapitre == 1 then
				return EQUIPE_REZ
			end
			local parRole = { tank = {}, attaquant = {}, soigneur = {} }
			for _, achat in Reglages.catalogue(chapitre - 1) do
				if achat.effet.genre == "generateur" then
					local liste = parRole[COMBAT.robots[achat.id].role]
					if liste then
						table.insert(liste, achat.id)
					end
				end
			end
			local function prendre(liste: { string }, decalage: number)
				return liste[(variante + decalage - 1) % #liste + 1]
			end
			return { prendre(parRole.tank, 0), prendre(parRole.attaquant, 1), prendre(parRole.soigneur, 2) }
		end

		local function plusFort(etape)
			local niveau = 0
			for _, e in COMBAT.etapes[etape].ennemis do
				niveau = math.max(niveau, e.niveau)
			end
			return niveau
		end

		local function aUnBoss(etape)
			for _, e in COMBAT.etapes[etape].ennemis do
				if e.boss then
					return true
				end
			end
			return false
		end

		local function parcourir(changerEquipe, variante)
			local profil = Regles.profilNeuf()
			for _, achat in Reglages.CATALOGUE do
				profil.achats[achat.id] = true
			end
			local equipe, chapitre = EQUIPE_REZ, 1
			-- Améliorations : la moins chère d'abord, tant que les pièces suffisent.
			local function acheter()
				while true do
					local meilleur, cout = nil, math.huge
					for _, robot in equipe do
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
			-- Niveaux de l'équipe, leur somme (plus les rangs une fois l'équipe au niveau max : plus rien d'autre à gagner)
			-- et le plus bas.
			local function niveaux()
				local liste, somme, rangs, plusBas = {}, 0, 0, COMBAT.niveauMax
				for _, robot in equipe do
					local p = ProgressionCombat.progression(profil.combat, robot)
					table.insert(liste, p.niveau)
					somme += p.niveau
					rangs += p.rangs.base + p.rangs.speciale + p.rangs.passive
					plusBas = math.min(plusBas, p.niveau)
				end
				return liste, if plusBas >= COMBAT.niveauMax then somme + rangs else somme, plusBas
			end
			local function rangsTotal()
				local n = 0
				for _, robot in equipe do
					local r = ProgressionCombat.progression(profil.combat, robot).rangs
					n += r.base + r.speciale + r.passive
				end
				return n
			end
			local function jouer(etape)
				local j, e = ProgressionCombat.entrees(equipe, etape, profil.combat)
				if MoteurCombat.simuler(MoteurCombat.creer(j, e)) == "victoire" then
					ProgressionCombat.recompenser(profil, equipe, etape)
					acheter()
					return true
				end
				return false
			end
			local lignes, total = {}, 0
			for etape = 1, #COMBAT.etapes do
				if changerEquipe and COMBAT.etapes[etape].chapitre ~= chapitre then
					chapitre = COMBAT.etapes[etape].chapitre
					equipe = equipeDuChapitre(chapitre, variante)
					acheter() -- les pièces gardées vont aux nouveaux robots
				end
				local essais, rejoues = 0, 0
				while true do
					essais += 1
					total += 1
					if essais > 40 then -- mur : noté, la suite n'a plus de sens
						break
					end
					if jouer(etape) then
						break
					end
					if etape > 1 then
						if not changerEquipe then
							total += 1 -- rejoue l'étape précédente pour progresser
							rejoues += 1
							jouer(etape - 1)
						else
							-- (la simulation est déterministe : une étape perdue le serait à chaque fois, on descend d'une)
							local _, avant, plusBas = niveaux()
							local cible = 1
							for k = etape - 1, 1, -1 do
								if plusFort(k) <= plusBas and not aUnBoss(k) then
									cible = k
									break
								end
							end
							local fois = 0
							while fois < RETENTES_MAX do
								fois += 1
								total += 1
								rejoues += 1
								if not jouer(cible) then
									repeat
										cible -= 1
									until cible < 1 or not aUnBoss(cible)
									if cible < 1 then
										break
									end
								end
								local _, apres = niveaux()
								if apres > avant then
									break
								end
							end
							-- Huit échecs d'affilée sur la même étape : le joueur change de composition (robots de l'étage
							-- encore au niveau 1, les pièces gardées leur vont).
							if essais % ECHECS_AVANT_CHANGEMENT == 0 then
								variante += 1
								equipe = equipeDuChapitre(chapitre, variante)
								acheter()
							end
						end
					end
				end
				lignes[etape] = {
					essais = essais,
					rejoues = rejoues,
					niveaux = table.concat((niveaux()), "/") .. ` (rangs {rangsTotal()})`,
					ennemi = plusFort(etape),
					pieces = profil.combat.pieces,
				}
			end
			return lignes, total
		end

		local function afficher(titre, lignes, total)
			local pire = 0
			for etape, l in lignes do
				print(
					string.format(
						"[Combat] %s étape %2d (ennemis niv. %2d) : %d essai(s), %2d rejouée(s), équipe niv. %s",
						titre,
						etape,
						l.ennemi,
						l.essais,
						l.rejoues,
						l.niveaux
					)
				)
				pire = math.max(pire, l.essais)
			end
			local parChapitre = { 0, 0, 0 }
			for etape, l in lignes do
				parChapitre[COMBAT.etapes[etape].chapitre] += l.essais + l.rejoues
			end
			print(
				`[Combat] {titre} : {total} combats pour finir les 30 étapes (chapitres : {table.concat(
					parChapitre,
					" / "
				)}), pire étape {pire} essai(s)`
			)
			return pire
		end

		it(
			"A, même équipe : chaque étape se gagne en peu d'essais, sans mur, mais il faut améliorer ses robots",
			function()
				local lignes, total = parcourir(false)
				local pire = afficher("A", lignes, total)
				expect(pire <= 10).to.equal(true)
				expect(total >= 45 and total <= 60).to.equal(true)
			end
		)

		it(
			"B, équipe neuve à chaque chapitre : les chapitres 2 et 3 restent jouables (médiane de 6 trios)",
			function()
				local totaux, pires = {}, {}
				for variante = 1, 6 do
					local lignes, total = parcourir(true, variante)
					table.insert(pires, afficher(`B{variante}`, lignes, total))
					table.insert(totaux, total)
				end
				table.sort(totaux)
				table.sort(pires)
				print(
					`[Combat] B, médiane : {(totaux[3] + totaux[4]) / 2} combats, pire étape {(pires[3] + pires[4]) / 2} essai(s)`
				)
				expect((totaux[3] + totaux[4]) / 2 <= 140).to.equal(true)
				expect((pires[3] + pires[4]) / 2 <= 8).to.equal(true)
			end
		)
	end)
end
