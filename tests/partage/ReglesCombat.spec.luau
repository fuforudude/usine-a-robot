-- Combats (spec 2026-12-15-combats) : statistiques, améliorations, validation des demandes, simulation déterministe,
-- récompenses, et progression de niveau en niveau.
return function()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local Reglages = require(ReplicatedStorage.Partage.Reglages)
	local Regles = require(ReplicatedStorage.Partage.Regles)
	local ReglesCombat = require(ReplicatedStorage.Partage.ReglesCombat)

	local COMBAT = Reglages.COMBAT
	local EQUIPE = { "presse_boulons", "presse_engrenages", "atelier_cables" }

	-- Les types de robots, dans l'ordre du catalogue (donc des prix).
	local TYPES = {}
	for _, achat in Reglages.CATALOGUE do
		if achat.effet.genre == "generateur" then
			table.insert(TYPES, achat.id)
		end
	end

	local function profil()
		local p = Regles.profilNeuf()
		for _, type in EQUIPE do
			p.achats[type] = true
		end
		return p
	end

	local function combattant(id, camp, emplacement, vie, attaque, cadence)
		return {
			id = id,
			camp = camp,
			type = "presse_boulons",
			boss = false,
			emplacement = emplacement,
			vie = vie,
			attaque = attaque,
			cadence = cadence,
		}
	end

	describe("Statistiques", function()
		it("chacun des 20 types de robots en a : vie, attaque, cadence", function()
			expect(#TYPES).to.equal(20)
			for _, type in TYPES do
				local stats = ReglesCombat.statistiques(type, 0)
				expect(stats.vie > 0 and stats.attaque > 0 and stats.cadence > 0).to.equal(true)
			end
			expect(ReglesCombat.statistiques("portail", 0)).never.to.be.ok()
		end)

		it("plus la machine est chère, plus le robot est fort (vie et dégâts par seconde)", function()
			for rang = 2, #TYPES do
				local a, b = ReglesCombat.statistiques(TYPES[rang - 1], 0), ReglesCombat.statistiques(TYPES[rang], 0)
				expect(b.vie > a.vie).to.equal(true)
				expect(b.attaque * b.cadence > a.attaque * a.cadence).to.equal(true)
			end
		end)

		it("chaque niveau d'amélioration donne +10 % de vie et d'attaque, cadence inchangée", function()
			local base, trois =
				ReglesCombat.statistiques("presse_boulons", 0), ReglesCombat.statistiques("presse_boulons", 3)
			expect(math.abs(trois.vie - base.vie * 1.3) < 1e-9).to.equal(true)
			expect(math.abs(trois.attaque - base.attaque * 1.3) < 1e-9).to.equal(true)
			expect(trois.cadence).to.equal(base.cadence)
		end)

		it("le coût d'une amélioration croît à chaque niveau", function()
			expect(ReglesCombat.coutAmelioration(0)).to.equal(COMBAT.amelioration.coutBase)
			for niveau = 1, 20 do
				expect(ReglesCombat.coutAmelioration(niveau) > ReglesCombat.coutAmelioration(niveau - 1)).to.equal(true)
			end
		end)
	end)

	describe("Niveaux", function()
		it("10 niveaux, un boss aux niveaux 5 et 10 seulement", function()
			expect(#COMBAT.niveaux).to.equal(10)
			for numero, niveau in COMBAT.niveaux do
				local boss = 0
				for rang, ennemi in niveau.ennemis do
					expect(COMBAT.robots[ennemi.type]).to.be.ok()
					if ennemi.boss then
						boss += 1
						expect(rang).to.equal(1) -- emplacement central
					end
				end
				expect(boss).to.equal(if numero == 5 or numero == 10 then 1 else 0)
			end
		end)

		it("le niveau jouable est le prochain à gagner, borné au dernier", function()
			local combat = Regles.profilNeuf().combat
			expect(ReglesCombat.niveauJouable(combat)).to.equal(1)
			combat.niveauMax = 4
			expect(ReglesCombat.niveauJouable(combat)).to.equal(5)
			combat.niveauMax = 10
			expect(ReglesCombat.niveauJouable(combat)).to.equal(10)
		end)
	end)

	describe("Demande de combat", function()
		local p = profil()

		it("accepte 3 types débloqués et un niveau jouable", function()
			expect(ReglesCombat.refusLancement(EQUIPE, 1, p.achats, p.combat)).never.to.be.ok()
		end)

		it("accepte plusieurs fois le même type : un nouveau joueur combat avec sa seule machine", function()
			local neuf = Regles.profilNeuf()
			local trois = { "presse_boulons", "presse_boulons", "presse_boulons" }
			expect(ReglesCombat.refusLancement(trois, 1, neuf.achats, neuf.combat)).never.to.be.ok()
			local deux = { "presse_boulons", "atelier_cables", "presse_boulons" }
			expect(ReglesCombat.refusLancement(deux, 1, p.achats, p.combat)).never.to.be.ok()
		end)

		it("refuse un type non débloqué, même répété (triche)", function()
			local triche = { "chaine_robots", "chaine_robots", "chaine_robots" }
			expect(ReglesCombat.refusLancement(triche, 1, p.achats, p.combat)).to.equal("robot_verrouille")
			local melange = { "presse_boulons", "forge_colosses", "presse_boulons" }
			expect(ReglesCombat.refusLancement(melange, 1, p.achats, p.combat)).to.equal("robot_verrouille")
		end)

		it("refuse un robot dont la machine n'a jamais été achetée", function()
			local equipe = { "presse_boulons", "presse_engrenages", "chaine_robots" }
			expect(ReglesCombat.refusLancement(equipe, 1, p.achats, p.combat)).to.equal("robot_verrouille")
		end)

		it("refuse un niveau verrouillé", function()
			expect(ReglesCombat.refusLancement(EQUIPE, 2, p.achats, p.combat)).to.equal("niveau_verrouille")
		end)

		it("refuse une équipe mal formée : mauvais type, trop ou pas assez de robots", function()
			for _, equipe in
				{
					"presse_boulons",
					12,
					{},
					{ "presse_boulons", "presse_engrenages" },
					{ "presse_boulons", "presse_engrenages", "atelier_cables", "atelier_moteurs" },
					{ "presse_boulons", "presse_boulons" },
					{ "presse_boulons", "presse_engrenages", "portail" },
					{ "presse_boulons", "presse_engrenages", 3 },
					{ a = "presse_boulons", b = "presse_engrenages", c = "atelier_cables" },
					{ [2] = "presse_boulons", [3] = "presse_engrenages", [4] = "atelier_cables" },
				}
			do
				expect(ReglesCombat.refusLancement(equipe, 1, p.achats, p.combat)).to.equal("equipe_invalide")
			end
		end)

		it("refuse un niveau absurde", function()
			for _, niveau in { "1", 0, -1, 1.5, 0 / 0, math.huge, 11, nil, {} } do
				expect(ReglesCombat.refusLancement(EQUIPE, niveau, p.achats, p.combat)).to.equal("niveau_invalide")
			end
		end)
	end)

	describe("Simulation", function()
		it("est déterministe : deux fois le même combat donnent les mêmes coups", function()
			local a1, d1, c1 = ReglesCombat.simuler(ReglesCombat.preparer(EQUIPE, 3, {}))
			local a2, d2, c2 = ReglesCombat.simuler(ReglesCombat.preparer(EQUIPE, 3, {}))
			expect(a1).to.equal(a2)
			expect(d1).to.equal(d2)
			expect(#c1).to.equal(#c2)
			for i, coup in c1 do
				expect(coup.t).to.equal(c2[i].t)
				expect(coup.vers).to.equal(c2[i].vers)
				expect(coup.vie).to.equal(c2[i].vie)
			end
		end)

		it("chaque robot frappe l'ennemi vivant le plus proche", function()
			-- J1 en face de E2 (x = -8), J3 en face de E3 (x = 8) ; E1 au centre.
			local combattants = {
				combattant("J1", "joueur", 1, 100, 10, 1),
				combattant("J3", "joueur", 3, 100, 10, 1),
				combattant("E1", "ennemi", 1, 100, 1, 1),
				combattant("E2", "ennemi", 2, 15, 1, 1),
				combattant("E3", "ennemi", 3, 100, 1, 1),
			}
			local _, _, coups = ReglesCombat.simuler(combattants)
			local cibles = {}
			for _, coup in coups do
				if coup.de == "J1" then
					table.insert(cibles, coup.vers)
				end
			end
			expect(cibles[1]).to.equal("E2")
			expect(cibles[2]).to.equal("E2") -- détruit au second coup
			expect(cibles[3]).to.equal("E1") -- puis le plus proche des vivants
			expect(coups[1].t).to.equal(1)
		end)

		it("s'arrête quand une équipe est détruite : victoire ou défaite", function()
			local victoire, duree, coups = ReglesCombat.simuler({
				combattant("J1", "joueur", 1, 100, 50, 1),
				combattant("E1", "ennemi", 1, 100, 1, 1),
			})
			expect(victoire).to.equal(true)
			expect(duree).to.equal(2)
			expect(coups[#coups].vie).to.equal(0)
			local defaite = ReglesCombat.simuler({
				combattant("J1", "joueur", 1, 10, 1, 1),
				combattant("E1", "ennemi", 1, 100, 50, 2),
			})
			expect(defaite).to.equal(false)
		end)

		it("au bout de 60 s sans vainqueur, c'est une défaite", function()
			local victoire, duree, coups = ReglesCombat.simuler({
				combattant("J1", "joueur", 1, 1e9, 1, 1),
				combattant("E1", "ennemi", 1, 1e9, 1, 1),
			})
			expect(victoire).to.equal(false)
			expect(duree).to.equal(COMBAT.dureeMax)
			expect(coups[#coups].t <= COMBAT.dureeMax).to.equal(true)
		end)

		it("rend les boss bien plus solides que le même robot", function()
			local combattants = ReglesCombat.preparer(EQUIPE, 5, {})
			local boss = combattants[4]
			expect(boss.boss).to.equal(true)
			local base = COMBAT.robots[boss.type]
			expect(boss.vie).to.equal(base.vie * COMBAT.niveaux[5].ennemis[1].force * COMBAT.boss.vie)
		end)
	end)

	describe("Lancer et récompenses", function()
		it(
			"une première victoire donne argent (selon l'usine), trophées et pièces, et débloque le niveau suivant",
			function()
				local p = profil()
				p.argent = 10
				local revenu = Regles.revenuParSeconde(p.achats)
				local deroule = ReglesCombat.lancer(p, EQUIPE, 1)
				expect(deroule.victoire).to.equal(true)
				expect(deroule.premiere).to.equal(true)
				expect(deroule.gains.argent).to.equal(revenu * COMBAT.niveaux[1].secondes)
				expect(p.argent).to.equal(10 + deroule.gains.argent)
				expect(p.combat.trophees).to.equal(COMBAT.niveaux[1].trophees)
				expect(p.combat.pieces).to.equal(COMBAT.niveaux[1].pieces)
				expect(p.combat.niveauMax).to.equal(1)
				expect(ReglesCombat.refusLancement(EQUIPE, 2, p.achats, p.combat)).never.to.be.ok()
			end
		)

		it("rejouer un niveau gagné ne donne que des pièces, réduites (1 au moins)", function()
			local p = profil()
			p.combat.niveauMax = 1
			local deroule = ReglesCombat.lancer(p, EQUIPE, 1)
			expect(deroule.premiere).to.equal(false)
			expect(p.argent).to.equal(0)
			expect(p.combat.trophees).to.equal(0)
			expect(p.combat.pieces).to.equal(math.max(1, math.floor(COMBAT.niveaux[1].pieces * COMBAT.partRejouer)))
		end)

		it("une défaite ne coûte rien et ne donne rien", function()
			local p = profil()
			p.combat.niveauMax = 9
			p.argent = 5
			local deroule = ReglesCombat.lancer(p, EQUIPE, 10)
			expect(deroule.victoire).to.equal(false)
			expect(p.argent).to.equal(5)
			expect(p.combat.niveauMax).to.equal(9)
			expect(p.combat.pieces).to.equal(0)
		end)

		it("un refus ne modifie pas le profil", function()
			local p = profil()
			local deroule, refus = ReglesCombat.lancer(p, EQUIPE, 2)
			expect(deroule).never.to.be.ok()
			expect(refus).to.equal("niveau_verrouille")
			expect(p.combat.niveauMax).to.equal(0)
		end)
	end)

	describe("Amélioration", function()
		it("débite le coût en pièces et monte le niveau, effet visible au combat suivant", function()
			local p = profil()
			p.combat.pieces = 30
			expect(ReglesCombat.ameliorer(p, "presse_boulons")).never.to.be.ok()
			expect(p.combat.pieces).to.equal(30 - ReglesCombat.coutAmelioration(0))
			expect(p.combat.ameliorations.presse_boulons).to.equal(1)
			local j1 = ReglesCombat.preparer(EQUIPE, 1, p.combat.ameliorations)[1]
			expect(j1.vie).to.equal(COMBAT.robots.presse_boulons.vie * 1.1)
		end)

		it("refuse sans pièces, un robot verrouillé ou un type absurde, sans rien débiter", function()
			local p = profil()
			p.combat.pieces = ReglesCombat.coutAmelioration(0) - 1
			expect(ReglesCombat.ameliorer(p, "presse_boulons")).to.equal("trop_pauvre")
			p.combat.pieces = 1e6
			expect(ReglesCombat.ameliorer(p, "chaine_robots")).to.equal("robot_verrouille")
			for _, type in { 12, nil, "portail", "inconnu", {} } do
				expect(ReglesCombat.ameliorer(p, type)).to.equal("type_invalide")
			end
			expect(p.combat.pieces).to.equal(1e6)
			expect(next(p.combat.ameliorations)).never.to.be.ok()
		end)
	end)

	describe("Équilibrage des combats", function()
		-- Pour chaque niveau : rang (dans TYPES) du plus fort robot débloqué à partir duquel la meilleure équipe gagne
		-- (doublons permis : souvent trois fois le meilleur robot), et améliorations sur chaque robot. Le niveau 10 demande
		-- l'étage 1 complet et des améliorations.
		local PROGRESSION = {
			{ 1, 0 },
			{ 2, 0 },
			{ 5, 0 },
			{ 7, 0 },
			{ 8, 0 },
			{ 9, 0 },
			{ 10, 0 },
			{ 11, 0 },
			{ 13, 0 },
			{ 15, 2 },
		}

		-- Une équipe gagnante parmi les robots de rang <= rang (toutes les équipes à 3, doublons compris), ou nil.
		local function victoirePossible(niveau, rang, ameliorations)
			for i = 1, rang do
				for j = i, rang do
					for k = j, rang do
						local equipe = { TYPES[i], TYPES[j], TYPES[k] }
						local niveaux = {}
						for _, type in equipe do
							niveaux[type] = ameliorations
						end
						if ReglesCombat.simuler(ReglesCombat.preparer(equipe, niveau, niveaux)) then
							return equipe
						end
					end
				end
			end
			return nil
		end

		for niveau, attendu in PROGRESSION do
			local rang, ameliorations = attendu[1], attendu[2]
			it(
				`le niveau {niveau} se gagne à partir du rang {rang} ({ameliorations} amélioration(s)), pas avant`,
				function()
					local equipe = { TYPES[rang], TYPES[rang], TYPES[rang] }
					local niveaux = { [TYPES[rang]] = ameliorations }
					local victoire, duree = ReglesCombat.simuler(ReglesCombat.preparer(equipe, niveau, niveaux))
					print(
						string.format(
							"[Équilibrage] combat niveau %d : 3 x rang %d, %d amélioration(s), %.0f s",
							niveau,
							rang,
							ameliorations,
							duree
						)
					)
					expect(victoire).to.equal(true)
					expect(duree >= 15 and duree <= 50).to.equal(true)
					if rang > 1 then
						expect(victoirePossible(niveau, rang - 1, ameliorations)).never.to.be.ok()
					end
				end
			)
		end

		-- Les robots de l'étage 2, plus forts, le battent sans amélioration : pas de nouveau niveau avec l'étage 2.
		it("le boss du niveau 10 résiste aux robots de l'étage 1 sans amélioration", function()
			expect(victoirePossible(10, 15, 0)).never.to.be.ok()
		end)
	end)
end
