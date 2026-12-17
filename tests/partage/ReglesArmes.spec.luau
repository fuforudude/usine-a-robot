-- Combat entre joueurs (spec 2026-12-16-armes-course-portail) : catalogue des armes, choix de la cible, cadence,
-- argent pris à la mort, portail de sécurité.
return function()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local Reglages = require(ReplicatedStorage.Partage.Reglages)
	local ReglesArmes = require(ReplicatedStorage.Partage.ReglesArmes)

	local ARMES = { "cuve", "antenne", "cheminee", "panneaux_solaires", "entrepot" }
	local MOI, LUI, AUTRE = "moi", "lui", "autre"
	local ORIGINE = Vector3.new(0, 3, 0)
	local DEVANT = Vector3.new(0, 3, -100) -- visée droit devant (-Z)

	local function toujours()
		return true
	end
	local function jamais()
		return false
	end

	local function candidat(joueur, x, z, options)
		options = options or {}
		return {
			joueur = joueur,
			position = Vector3.new(x, 3, z),
			vivant = options.vivant ~= false,
			protege = options.protege == true,
		}
	end

	local corps = assert(ReglesArmes.arme("cuve"))
	local fusil = assert(ReglesArmes.arme("entrepot"))

	describe("Catalogue", function()
		it(
			"change les 5 décors de la rangée de droite en armes, aux mêmes identifiants, et garde bureau et statue",
			function()
				for _, id in ARMES do
					expect(Reglages.PAR_ID[id].effet.genre).to.equal("arme")
				end
				expect(Reglages.PAR_ID.bureau.effet.genre).to.equal("decor")
				expect(Reglages.PAR_ID.statue_robot.effet.genre).to.equal("decor")
			end
		)

		it("fait frapper au corps à corps les premières et tirer à distance les plus chères", function()
			local precedente = nil
			for rang, id in ARMES do
				local arme = assert(ReglesArmes.arme(id))
				expect(arme.distance).to.equal(rang > 2)
				expect(arme.degats > 0 and arme.cadence > 0 and arme.portee > 0).to.equal(true)
				if precedente then
					expect(Reglages.PAR_ID[id].prix > precedente).to.equal(true)
				end
				precedente = Reglages.PAR_ID[id].prix
			end
		end)

		it("ajoute le portail de sécurité après le mur avant, au bout de la chaîne des utilitaires", function()
			local rangMur, rangPortail
			for rang, achat in Reglages.ACHATS do
				rangMur = if achat.id == "mur_avant" then rang else rangMur
				rangPortail = if achat.id == "portail_securite" then rang else rangPortail
			end
			expect(rangPortail > rangMur).to.equal(true)
			expect(Reglages.PAR_ID.portail_securite.prerequis[1]).to.equal("mur_avant")
		end)

		it("ne prend pour arme qu'un identifiant d'arme", function()
			expect(ReglesArmes.arme("bureau")).never.to.be.ok()
			expect(ReglesArmes.arme("inconnu")).never.to.be.ok()
			expect(ReglesArmes.arme(12)).never.to.be.ok()
			expect(ReglesArmes.arme(nil)).never.to.be.ok()
		end)

		it("n'atteint jamais d'une arène à l'autre (100 studs entre deux tribunes)", function()
			for _, id in ARMES do
				expect(assert(ReglesArmes.arme(id)).portee < 100).to.equal(true)
			end
		end)
	end)

	describe("Visée envoyée par le client", function()
		it("refuse un mauvais type ou une valeur non finie", function()
			expect(ReglesArmes.viseeValable(Vector3.new(1, 2, 3))).to.equal(true)
			expect(ReglesArmes.viseeValable("devant")).to.equal(false)
			expect(ReglesArmes.viseeValable(nil)).to.equal(false)
			expect(ReglesArmes.viseeValable({ X = 1, Y = 2, Z = 3 })).to.equal(false)
			expect(ReglesArmes.viseeValable(Vector3.new(0 / 0, 0, 0))).to.equal(false)
			expect(ReglesArmes.viseeValable(Vector3.new(math.huge, 0, 0))).to.equal(false)
		end)
	end)

	describe("Cible d'un coup", function()
		it("touche un joueur vivant devant, à portée", function()
			local lui = candidat(LUI, 0, -5)
			expect(ReglesArmes.cible(MOI, ORIGINE, DEVANT, corps, { lui }, toujours)).to.equal(lui)
		end)

		it("refuse une cible trop loin", function()
			local lui = candidat(LUI, 0, -(corps.portee + 0.5))
			expect(ReglesArmes.cible(MOI, ORIGINE, DEVANT, corps, { lui }, toujours)).never.to.be.ok()
		end)

		it("refuse une cible morte ou protégée (invulnérable)", function()
			local morte = candidat(LUI, 0, -3, { vivant = false })
			local protegee = candidat(AUTRE, 0, -4, { protege = true })
			expect(ReglesArmes.cible(MOI, ORIGINE, DEVANT, corps, { morte, protegee }, toujours)).never.to.be.ok()
		end)

		it("ne touche jamais l'attaquant lui-même", function()
			expect(ReglesArmes.cible(MOI, ORIGINE, DEVANT, corps, { candidat(MOI, 0, -2) }, toujours)).never.to.be.ok()
		end)

		it("refuse une cible hors de l'angle de visée", function()
			local derriere = candidat(LUI, 0, 4)
			expect(ReglesArmes.cible(MOI, ORIGINE, DEVANT, corps, { derriere }, toujours)).never.to.be.ok()
			local cote = candidat(LUI, 20, -40) -- à portée du fusil, mais à 27° de la visée
			expect(ReglesArmes.cible(MOI, ORIGINE, DEVANT, fusil, { cote }, toujours)).never.to.be.ok()
		end)

		it("exige la ligne de vue pour un tir à distance", function()
			local loin = candidat(LUI, 0, -50)
			expect(ReglesArmes.cible(MOI, ORIGINE, DEVANT, fusil, { loin }, toujours)).to.equal(loin)
			expect(ReglesArmes.cible(MOI, ORIGINE, DEVANT, fusil, { loin }, jamais)).never.to.be.ok()
		end)

		it("exige la ligne de vue au corps à corps (pas de coup à travers un mur)", function()
			local pres = candidat(LUI, 0, -3)
			expect(ReglesArmes.cible(MOI, ORIGINE, DEVANT, corps, { pres }, jamais)).never.to.be.ok()
		end)

		it("choisit la cible la plus proche de l'axe de visée", function()
			local axe, decale = candidat(LUI, 0, -6), candidat(AUTRE, 2, -3)
			expect(ReglesArmes.cible(MOI, ORIGINE, DEVANT, corps, { decale, axe }, toujours)).to.equal(axe)
		end)

		it("refuse une visée sur l'origine elle-même ou une position NaN", function()
			local lui = candidat(LUI, 0, -3)
			expect(ReglesArmes.cible(MOI, ORIGINE, ORIGINE, corps, { lui }, toujours)).never.to.be.ok()
			local nan = { joueur = LUI, position = Vector3.new(0 / 0, 3, -3), vivant = true, protege = false }
			expect(ReglesArmes.cible(MOI, ORIGINE, DEVANT, corps, { nan }, toujours)).never.to.be.ok()
		end)
	end)

	describe("Cadence", function()
		it("refuse un coup trop rapproché du précédent", function()
			expect(ReglesArmes.coupPermis(nil, 10, corps)).to.equal(true)
			expect(ReglesArmes.coupPermis(0, 0.9 / corps.cadence, corps)).to.equal(false)
			expect(ReglesArmes.coupPermis(0, 1 / corps.cadence, corps)).to.equal(true)
		end)
	end)

	describe("Mort", function()
		it("donne au tueur la part de l'argent de la victime, arrondie vers le bas", function()
			expect(Reglages.JOUEURS.partVol).to.equal(0.25)
			expect(ReglesArmes.butin(MOI, LUI, 1000)).to.equal(250)
			expect(ReglesArmes.butin(MOI, LUI, 1234.5)).to.equal(308)
			expect(ReglesArmes.butin(MOI, LUI, 7)).to.equal(1)
		end)

		it("ne rapporte rien quand la part arrondie vaut 0", function()
			expect(ReglesArmes.butin(MOI, LUI, 3)).to.equal(0)
			expect(ReglesArmes.butin(MOI, LUI, 0.9)).to.equal(0)
		end)

		it("ne rapporte rien si on se tue soi-même", function()
			expect(ReglesArmes.butin(MOI, MOI, 1000)).to.equal(0)
		end)

		it("ne rapporte rien d'un argent nul ou illisible", function()
			expect(ReglesArmes.butin(MOI, LUI, 0)).to.equal(0)
			expect(ReglesArmes.butin(MOI, LUI, 0 / 0)).to.equal(0)
			expect(ReglesArmes.butin(MOI, LUI, -500)).to.equal(0)
			expect(ReglesArmes.butin(MOI, LUI, math.huge)).to.equal(0)
		end)
	end)

	describe("Fuite (mort de toute cause ou départ après un coup)", function()
		local DELAI = Reglages.JOUEURS.delaiVol

		it("l'argent va au dernier attaquant si son coup date de moins du délai", function()
			expect(ReglesArmes.beneficiaire(LUI, { attaquant = MOI, quand = 100 }, 100)).to.equal(MOI)
			expect(ReglesArmes.beneficiaire(LUI, { attaquant = MOI, quand = 100 }, 100 + DELAI)).to.equal(MOI)
		end)

		it("délai dépassé ou aucun coup reçu : personne", function()
			expect(ReglesArmes.beneficiaire(LUI, { attaquant = MOI, quand = 100 }, 100 + DELAI + 0.01)).never.to.be.ok()
			expect(ReglesArmes.beneficiaire(LUI, nil, 100)).never.to.be.ok()
			expect(ReglesArmes.beneficiaire(LUI, { attaquant = MOI, quand = 0 / 0 }, 100)).never.to.be.ok()
		end)

		it("jamais à soi-même", function()
			expect(ReglesArmes.beneficiaire(MOI, { attaquant = MOI, quand = 100 }, 101)).never.to.be.ok()
		end)
	end)

	describe("Portail de sécurité", function()
		it("repère l'intérieur de la base, et non la rue devant la porte", function()
			expect(ReglesArmes.dansLaBase(0, 3, 0)).to.equal(true)
			expect(ReglesArmes.dansLaBase(-40, 3, 48)).to.equal(true)
			expect(ReglesArmes.dansLaBase(0, 24, 10)).to.equal(true) -- à l'étage
			expect(ReglesArmes.dansLaBase(0, 3, -57)).to.equal(false) -- devant la porte
			expect(ReglesArmes.dansLaBase(50, 3, 0)).to.equal(false)
			expect(ReglesArmes.dansLaBase(0, 60, 0)).to.equal(false)
		end)

		it("renvoie un autre joueur entré dans une base fermée, jamais le propriétaire", function()
			expect(ReglesArmes.intrus(2, 1, true, true)).to.equal(true)
			expect(ReglesArmes.intrus(1, 1, true, true)).to.equal(false)
		end)

		it("ne renvoie personne sans portail de sécurité, ni hors de la base", function()
			expect(ReglesArmes.intrus(2, 1, false, true)).to.equal(false)
			expect(ReglesArmes.intrus(2, 1, true, false)).to.equal(false)
		end)

		it("place le point d'expulsion hors de la base", function()
			local Disposition = require(ReplicatedStorage.Partage.Disposition)
			local p = Disposition.EXPULSION.position
			expect(ReglesArmes.dansLaBase(p.x, p.y, p.z)).to.equal(false)
		end)
	end)
end
