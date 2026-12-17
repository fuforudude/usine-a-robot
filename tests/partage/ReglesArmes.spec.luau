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

	describe("Corps à corps au contact (spec 2026-12-17-armes-etages)", function()
		local SOI = Vector3.new(0, 0, -1) -- l'attaquant regarde droit devant (-Z)

		it("touche un joueur au contact même quand la visée tombe à ses pieds", function()
			local lui = candidat(LUI, 0, -2.5)
			local auxPieds = Vector3.new(0, 0, -1.5) -- 63° sous l'horizontale : refusé quand l'angle comptait la hauteur
			expect(ReglesArmes.cible(MOI, ORIGINE, auxPieds, corps, { lui }, toujours, SOI)).to.equal(lui)
		end)

		it("touche le joueur devant soi quand la souris tombe sur son propre corps", function()
			local lui = candidat(LUI, 0, -3)
			local surSoi = ORIGINE + Vector3.new(0.2, 1, 0.4) -- la tête ou le dos de l'attaquant
			expect(ReglesArmes.cible(MOI, ORIGINE, surSoi, corps, { lui }, toujours, SOI)).to.equal(lui)
		end)

		it("refuse toujours une cible derrière soi, et à travers un mur", function()
			local derriere = candidat(LUI, 0, 3)
			expect(ReglesArmes.cible(MOI, ORIGINE, DEVANT, corps, { derriere }, toujours, SOI)).never.to.be.ok()
			local devant = candidat(LUI, 0, -3)
			expect(ReglesArmes.cible(MOI, ORIGINE, DEVANT, corps, { devant }, jamais, SOI)).never.to.be.ok()
		end)

		it("fait de la tronçonneuse un corps à corps plus fort que la masse", function()
			local scie = Reglages.ARMES_ETAGES.tronconneuse
			local masse = assert(ReglesArmes.arme("antenne"))
			expect(scie.distance).to.equal(false)
			expect(scie.degats * scie.cadence > masse.degats * masse.cadence).to.equal(true)
		end)
	end)

	describe("Tirs à distance (spec 2026-12-17-armes-etages)", function()
		local rivet = assert(ReglesArmes.arme("cheminee"))
		local plasma = assert(ReglesArmes.arme("entrepot"))
		local laser = assert(ReglesArmes.arme("panneaux_solaires"))
		local eclairs = Reglages.ARMES_ETAGES.lance_eclairs
		local A, B = Vector3.new(0, 3, 0), Vector3.new(0, 3, -10)

		it("fait du pistolet un rivet lent, du canon une grosse boule lente qui explose un peu", function()
			local p = assert(rivet.projectile)
			expect(rivet.portee / p.vitesse >= 1).to.equal(true) -- au moins 1 s de vol à pleine portée : esquivable
			local b = assert(plasma.projectile)
			expect(b.vitesse <= p.vitesse and b.rayon > p.rayon).to.equal(true)
			expect(b.explosion and b.explosion > 0 and b.explosion <= 8).to.equal(true)
		end)

		it(
			"fait du fusil et du lance-éclairs des rayons instantanés, le lance-éclairs plus fort que le canon",
			function()
				expect(laser.projectile).never.to.be.ok()
				expect(eclairs.projectile).never.to.be.ok()
				expect(eclairs.distance and eclairs.eclair).to.equal(true)
				expect(eclairs.degats * eclairs.cadence > plasma.degats * plasma.cadence).to.equal(true)
				expect(eclairs.portee < 100).to.equal(true)
			end
		)

		it("touche un joueur sur la trajectoire, au bon endroit", function()
			local lui = candidat(LUI, 0, -5)
			local touche, fraction = ReglesArmes.impact(A, B, 0.4, MOI, { lui })
			expect(touche).to.equal(lui)
			expect(math.abs(fraction - 0.5) < 1e-6).to.equal(true)
		end)

		it("ne touche pas un joueur qui s'est écarté (esquive), ni au-dessus de sa tête", function()
			expect(ReglesArmes.impact(A, B, 0.4, MOI, { candidat(LUI, 3, -5) })).never.to.be.ok()
			local enBas = { joueur = LUI, position = Vector3.new(0, -2, -5), vivant = true, protege = false }
			expect(ReglesArmes.impact(A, B, 0.4, MOI, { enBas })).never.to.be.ok()
		end)

		it("touche un joueur frôlé, selon l'épaisseur du projectile", function()
			local frole = candidat(LUI, 1.3, -5) -- 1,3 studs de l'axe : corps 1 + rivet 0,4
			expect(ReglesArmes.impact(A, B, 0.4, MOI, { frole })).to.equal(frole)
			expect(ReglesArmes.impact(A, B, 0.2, MOI, { frole })).never.to.be.ok()
		end)

		it("touche le premier joueur sur le trajet", function()
			local loin, pres = candidat(AUTRE, 0, -8), candidat(LUI, 0, -4)
			expect(ReglesArmes.impact(A, B, 0.4, MOI, { loin, pres })).to.equal(pres)
		end)

		it("traverse le tireur, un mort et un joueur protégé", function()
			local soi = candidat(MOI, 0, -2)
			local mort = candidat(LUI, 0, -4, { vivant = false })
			local protege = candidat(AUTRE, 0, -6, { protege = true })
			expect(ReglesArmes.impact(A, B, 0.4, MOI, { soi, mort, protege })).never.to.be.ok()
		end)

		it("blesse par l'explosion tous les joueurs dans son rayon, sauf le tireur", function()
			local pres, loin = candidat(LUI, 3, 0), candidat(AUTRE, 10, 0)
			local soi, protege = candidat(MOI, 1, 0), candidat("p", 0, 2, { protege = true })
			local touches = ReglesArmes.souffle(Vector3.new(0, 3, 0), 6, MOI, { pres, loin, soi, protege }, toujours)
			expect(#touches).to.equal(1)
			expect(touches[1]).to.equal(pres)
		end)

		it("n'atteint pas par son souffle un joueur derrière un mur", function()
			local cache = candidat(LUI, 3, 0)
			expect(#ReglesArmes.souffle(Vector3.new(0, 3, 0), 6, MOI, { cache }, jamais)).to.equal(0)
		end)
	end)

	-- Le serveur joue ce trajet (Armes.attaquer) et le client du tireur le prédit avec la même règle (Visee.trajet) :
	-- le tir montré part là où le serveur l'envoie (aide à la visée comprise).
	describe("Trajet d'un coup, le même pour le serveur et le tir montré au tireur", function()
		local rivet = assert(ReglesArmes.arme("cheminee"))
		local laser = assert(ReglesArmes.arme("panneaux_solaires"))
		local eclairs = Reglages.ARMES_ETAGES.lance_eclairs
		local NORD = Vector3.new(0, 0, -1)
		local function aucun(): Vector3?
			return nil
		end
		-- La cible est à 5 degrés de la visée : l'aide à la visée la choisit.
		local lui = candidat(LUI, -20 * math.tan(math.rad(5)), -20)

		it("envoie le projectile vers la cible choisie par l'aide à la visée, pas vers la souris", function()
			local t = ReglesArmes.trajet(MOI, ORIGINE, DEVANT, rivet, { lui }, toujours, NORD, aucun)
			expect(t.cible).to.equal(lui)
			expect((t.direction - (lui.position - ORIGINE).Unit).Magnitude < 1e-6).to.equal(true)
			expect((t.fin - (ORIGINE + t.direction * rivet.portee)).Magnitude < 1e-6).to.equal(true)
		end)

		it("arrête le laser et l'éclair sur la cible choisie", function()
			for _, arme in { laser, eclairs } do
				local t = ReglesArmes.trajet(MOI, ORIGINE, DEVANT, arme, { lui }, toujours, NORD, aucun)
				expect(t.cible).to.equal(lui)
				expect(t.fin).to.equal(lui.position)
			end
		end)

		it("sans cible, arrête un rayon sur le premier obstacle, sinon au bout de sa portée", function()
			local mur = Vector3.new(0, 3, -12)
			local t = ReglesArmes.trajet(MOI, ORIGINE, DEVANT, laser, {}, toujours, NORD, function()
				return mur
			end)
			expect(t.cible).never.to.be.ok()
			expect(t.fin).to.equal(mur)
			local libre = ReglesArmes.trajet(MOI, ORIGINE, DEVANT, laser, {}, toujours, NORD, aucun)
			expect((libre.fin - (ORIGINE + NORD * laser.portee)).Magnitude < 1e-6).to.equal(true)
		end)

		it("tire droit devant quand la visée tombe sur l'origine", function()
			local t = ReglesArmes.trajet(MOI, ORIGINE, ORIGINE, rivet, { lui }, toujours, NORD, aucun)
			expect((t.direction - NORD).Magnitude < 1e-6).to.equal(true)
		end)

		it("ne tire rien au corps à corps : le coup reste sur le tireur", function()
			local contact = candidat(LUI, 0, -3)
			local t = ReglesArmes.trajet(MOI, ORIGINE, DEVANT, corps, { contact }, toujours, NORD, aucun)
			expect(t.cible).to.equal(contact)
			expect(t.fin).to.equal(ORIGINE)
		end)
	end)

	describe("Numéro de tir envoyé par le client (affichage seulement)", function()
		it("garde un entier positif raisonnable, sinon 0", function()
			expect(ReglesArmes.numero(12)).to.equal(12)
			for _, n in { nil, -1, 1.5, 0 / 0, math.huge, "3", 2 ^ 40 } do
				expect(ReglesArmes.numero(n)).to.equal(0)
			end
		end)
	end)

	describe("Cadence", function()
		it("refuse un coup trop rapproché du précédent", function()
			expect(ReglesArmes.coupPermis(nil, 10, corps)).to.equal(true)
			expect(ReglesArmes.coupPermis(0, 0.9 / corps.cadence, corps)).to.equal(false)
			expect(ReglesArmes.coupPermis(0, 1 / corps.cadence, corps)).to.equal(true)
		end)

		it("laisse au serveur une petite marge pour la gigue du réseau, jamais au client", function()
			local marge = Reglages.JOUEURS.toleranceCadence
			expect(marge >= 0.7 and marge < 1).to.equal(true)
			local proche = (marge + 0.05) / corps.cadence -- deux clics rapprochés par le réseau
			expect(ReglesArmes.coupPermis(0, proche, corps, marge)).to.equal(true)
			expect(ReglesArmes.coupPermis(0, proche, corps)).to.equal(false)
			expect(ReglesArmes.coupPermis(0, (marge - 0.05) / corps.cadence, corps, marge)).to.equal(false)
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
