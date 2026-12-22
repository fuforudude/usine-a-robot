-- Service du tower defense (spec 2026-12-22-tower-defense) sur le faux Roblox (BancServeur) : entrée, salles d'attente,
-- terrains, parties solo et coop, refus, gains crédités une seule fois quelle que soit la sortie, classement.
return function()
	local Banc = banc -- fourni par lancer-specs
	local Reglages = require("src/partage/Reglages.luau")
	local Disposition = require("src/partage/Disposition.luau")
	local ReglesTD = require("src/partage/ReglesTowerDefense.luau")
	local Progression = require("src/serveur/ProgressionTowerDefense.luau")

	local TD, PLAN = Reglages.TOWER_DEFENSE, Disposition.TOWER_DEFENSE
	local EQUIPE = { "presse_boulons", "presse_engrenages" }
	local COMBAT = { "presse_boulons", "presse_engrenages", "atelier_cables" }
	local PARCELLE_1 = Vector3.new(-108, 3.5, 40)

	local function essai(nom, corps, options)
		it(nom, function()
			local b = Banc.nouveau(options)
			corps(b)
			expect(b.erreurs[1]).never.to.be.ok()
		end)
	end

	local function profil(b, joueur)
		return b.module("Donnees").obtenir(joueur)
	end

	-- Joueur arrivé, chargé, toutes les usines du rez-de-chaussée achetées, avec un personnage.
	local function arrive(b, id, niveau)
		local joueur = b.rejoindre(id or 1)
		b.avancer(0.2)
		local p = profil(b, joueur)
		for _, achat in Reglages.ACHATS do
			p.achats[achat.id] = true
		end
		for _, robot in if niveau then EQUIPE else {} do
			p.combat.robots[robot] = { niveau = niveau, xp = 0, rangs = { base = 5, speciale = 5, passive = 5 } }
		end
		local racine = b.apparaitre(joueur, Vector3.new(0, 3, 0))
		return joueur, racine
	end

	-- Tous les événements de tower defense reçus par ce joueur, dans l'ordre.
	local function evenements(b, joueur, genre)
		local liste = {}
		for _, envoi in b.recus("EvenementTD", joueur) do
			for _, e in envoi[3] do
				if genre == nil or e.genre == genre then
					table.insert(liste, e)
				end
			end
		end
		return liste
	end
	local function dernier(b, joueur, genre)
		local liste = evenements(b, joueur, genre)
		return liste[#liste]
	end
	local function salles(b)
		local recus = b.recus("SallesTD", "tous")
		return if recus[#recus] then recus[#recus][3] else {}
	end
	local function terrains(b)
		return b.Workspace.Monde.TerrainsTD:GetChildren()
	end
	local function messages(b, joueur)
		return #b.recus("Message", joueur)
	end
	local function apparition(emplacement, rang)
		local o, p = PLAN.emplacements[emplacement], PLAN.cartes.decharge.apparitions[rang or 1]
		return Vector3.new(o.x + p.x, o.y + 3, o.z + p.z) -- racine du personnage à 3 studs du sol, qui est à o.y
	end
	local function pres(racine, position)
		return (racine.Position - position).Magnitude < 0.01
	end

	-- Avance jusqu'à la « fin » de ce joueur (au plus `limite` s), en faisant `agir` toutes les 0,5 s.
	local function jusquaFin(b, joueur, limite, agir)
		local avant = #evenements(b, joueur, "fin")
		for _ = 1, limite * 2 do
			b.avancer(0.5)
			if #evenements(b, joueur, "fin") > avant then
				return dernier(b, joueur, "fin")
			end
			if agir then
				agir()
			end
		end
		error("la partie ne finit pas")
	end

	-- Des robots posés au bord du chemin de la carte 1, puis renforcés, au rythme de l'énergie.
	local function defendre(b, joueur)
		local colonne, tour = 3, 0
		return function()
			tour += 1
			if tour % 2 == 0 then
				b.envoyer(joueur, "PoserTD", "presse_boulons", colonne, 2)
				colonne = if colonne >= 18 then 3 else colonne + 1
			else
				for _, r in evenements(b, joueur, "robot") do
					b.envoyer(joueur, "RenforcerTD", r.id)
					b.avancer(TD.delaiAction)
				end
			end
		end
	end

	describe("Partie solo", function()
		essai("clone le terrain, y pose le joueur, puis envoie « debut »", function(b)
			local modele = b.instance("Model", "decharge", b.instance("Folder", "TerrainsTD", b.ServerStorage))
			b.instance("Part", "Sol", modele)
			local joueur, racine = arrive(b)
			b.envoyer(joueur, "LancerTD", 1, false, EQUIPE)
			expect(#terrains(b)).to.equal(1)
			local terrain = terrains(b)[1]
			expect(terrain.Name).to.equal("TerrainTD1")
			expect(terrain.Sol).to.be.ok()
			expect(terrain.attributs.EmplacementTD).to.equal(1)
			expect(terrain.attributs.CarteTD).to.equal("decharge")
			expect(terrain.persistants[joueur]).to.equal(true)
			expect(terrain.pivot.Position.Y).to.equal(PLAN.emplacements[1].y)
			expect(modele.Parent).to.be.ok() -- l'original reste
			expect(pres(racine, apparition(1))).to.equal(true)
			local debut = evenements(b, joueur)[1]
			expect(debut.genre).to.equal("debut")
			expect(debut.coop).to.equal(false)
			expect(#debut.equipe).to.equal(2)
			expect(debut.joueurs[1].userId).to.equal(1)
			expect(debut.energie).to.equal(TD.energieDepart)
			expect(#b.avertissements).to.equal(0)
		end)

		essai("reste jouable sur un terrain de secours si World n'a pas livré la carte", function(b)
			local joueur = arrive(b)
			b.envoyer(joueur, "LancerTD", 1, false, EQUIPE)
			expect(terrains(b)[1].Sol).to.be.ok()
			expect(dernier(b, joueur, "debut")).to.be.ok()
		end)

		essai("les robots posés, renforcés et vendus sont annoncés, avec l'énergie", function(b)
			local joueur = arrive(b)
			b.envoyer(joueur, "LancerTD", 1, false, EQUIPE)
			b.envoyer(joueur, "PoserTD", "presse_boulons", 6, 2)
			b.avancer(0.2)
			local robot = dernier(b, joueur, "robot")
			expect(robot.proprietaire).to.equal(1)
			local cout = ReglesTD.coutPose("presse_boulons")
			expect(dernier(b, joueur, "energie").energie).to.equal(TD.energieDepart - cout)
			b.envoyer(joueur, "RenforcerTD", robot.id)
			b.avancer(0.2)
			expect(dernier(b, joueur, "palier").palier).to.equal(1)
			local depense = cout + ReglesTD.coutRenfort("presse_boulons", 0)
			b.envoyer(joueur, "VendreTD", robot.id)
			b.avancer(0.2)
			expect(dernier(b, joueur, "robotRetire").id).to.equal(robot.id)
			expect(dernier(b, joueur, "energie").energie).to.equal(
				TD.energieDepart - depense + ReglesTD.revente(depense)
			)
		end)

		essai("ne dépasse pas un envoi par pas, et n'envoie rien quand rien ne se passe", function(b)
			local joueur = arrive(b)
			b.envoyer(joueur, "LancerTD", 1, false, EQUIPE)
			b.avancer(TD.delaiPremiereVague - 1)
			expect(#b.recus("EvenementTD", joueur)).to.equal(1)
			b.avancer(30)
			expect(#b.recus("EvenementTD", joueur) <= 30 / TD.pas + 1).to.equal(true)
		end)

		essai("x2 : une horloge, et la vague arrive deux fois plus vite", function(b)
			local joueur = arrive(b)
			b.envoyer(joueur, "LancerTD", 1, false, EQUIPE)
			b.envoyer(joueur, "VitesseTD", true)
			expect(dernier(b, joueur, "horloge").horloge.rythme).to.equal(TD.rythmeRapide)
			b.avancer(TD.delaiPremiereVague / TD.rythmeRapide - 0.5)
			expect(dernier(b, joueur, "vague")).never.to.be.ok()
			b.avancer(0.7)
			expect(dernier(b, joueur, "vague").numero).to.equal(1)
		end)

		essai("« vague suivante » la lance tout de suite", function(b)
			local joueur = arrive(b)
			b.envoyer(joueur, "LancerTD", 1, false, EQUIPE)
			b.envoyer(joueur, "VagueSuivanteTD")
			b.avancer(0.3)
			expect(dernier(b, joueur, "vague").numero).to.equal(1)
		end)

		essai("l'usine continue de produire pendant la partie", function(b)
			local joueur = arrive(b)
			b.envoyer(joueur, "LancerTD", 1, false, EQUIPE)
			local avant = profil(b, joueur).collecteur
			b.avancer(60)
			expect(profil(b, joueur).collecteur > avant).to.equal(true)
		end)

		essai("un personnage mort réapparaît sur le terrain, puis sur sa parcelle une fois rentré", function(b)
			local joueur = arrive(b)
			b.envoyer(joueur, "LancerTD", 1, false, EQUIPE)
			expect(pres(b.apparaitre(joueur, Vector3.new(0, 3, 0)), apparition(1))).to.equal(true)
			b.envoyer(joueur, "QuitterTD")
			expect(pres(b.apparaitre(joueur, Vector3.new(0, 3, 0)), PARCELLE_1)).to.equal(true)
		end)
	end)

	describe("Fin et gains", function()
		essai("victoire : gains crédités une fois, carte 2 et infini ouverts ; on reste, puis on rentre", function(b)
			local joueur, racine = arrive(b, 1, 10)
			b.envoyer(joueur, "LancerTD", 1, false, EQUIPE)
			b.envoyer(joueur, "VitesseTD", true)
			local fin = jusquaFin(b, joueur, 600, defendre(b, joueur))
			expect(fin.raison).to.equal("victoire")
			expect(fin.vagues).to.equal(15)
			expect(fin.carteOuverte).to.equal(2)
			local _, pieces = Progression.gains(1, 15, true)
			expect(fin.gains.pieces).to.equal(pieces)
			expect(profil(b, joueur).combat.pieces).to.equal(pieces)
			local etats = b.recus("EtatJoueur", joueur)
			local vues = etats[#etats][3].towerDefense
			expect(vues[2].ouverte).to.equal(true)
			expect(vues[1].infini).to.equal(true)
			b.avancer(5)
			expect(pres(racine, apparition(1))).to.equal(true) -- aucune téléportation forcée
			b.envoyer(joueur, "QuitterTD")
			b.avancer(1)
			expect(pres(racine, PARCELLE_1)).to.equal(true)
			expect(#terrains(b)).to.equal(0)
			expect(#evenements(b, joueur, "fin")).to.equal(1)
			expect(profil(b, joueur).combat.pieces).to.equal(pieces)
		end)

		essai("défaite sans robot : les vagues passées comptent ; Rejouer relance sur le même terrain", function(b)
			local joueur, racine = arrive(b)
			b.envoyer(joueur, "LancerTD", 1, false, EQUIPE)
			local fin = jusquaFin(b, joueur, 300)
			expect(fin.raison).to.equal("defaite")
			expect(fin.vagues >= 1).to.equal(true)
			local _, pieces = Progression.gains(1, fin.vagues, false)
			expect(profil(b, joueur).combat.pieces).to.equal(pieces)
			expect(profil(b, joueur).towerDefense.cartesFinies).to.equal(0)
			local envois = #b.recus("EvenementTD", joueur)
			b.avancer(10)
			expect(#b.recus("EvenementTD", joueur)).to.equal(envois) -- la simulation est arrêtée
			racine.Position += Vector3.new(5, 0, 0)
			local place = racine.Position
			b.envoyer(joueur, "RejouerTD")
			expect(#evenements(b, joueur, "debut")).to.equal(2)
			expect(dernier(b, joueur, "debut").emplacement).to.equal(1)
			expect(#terrains(b)).to.equal(1)
			expect(pres(racine, place)).to.equal(true)
			b.avancer(TD.delaiPremiereVague + 1)
			expect(dernier(b, joueur, "vague").numero).to.equal(1)
		end)

		essai("Rejouer est ignoré pendant la partie", function(b)
			local joueur = arrive(b)
			b.envoyer(joueur, "RejouerTD")
			b.envoyer(joueur, "LancerTD", 1, false, EQUIPE)
			b.avancer(1)
			b.envoyer(joueur, "RejouerTD")
			expect(#evenements(b, joueur, "debut")).to.equal(1)
		end)

		essai("Quitter en cours, même en rafale : une seule « fin » avec les gains, puis la parcelle", function(b)
			local joueur, racine = arrive(b)
			b.envoyer(joueur, "LancerTD", 1, false, EQUIPE)
			b.avancer(60) -- deux vagues passées, base encore debout
			for _ = 1, 5 do
				b.envoyer(joueur, "QuitterTD")
			end
			b.avancer(1)
			local fins = evenements(b, joueur, "fin")
			expect(#fins).to.equal(1)
			expect(fins[1].raison).to.equal("depart")
			expect(fins[1].vagues >= 1).to.equal(true)
			local xp, pieces = Progression.gains(1, fins[1].vagues, false)
			expect(fins[1].gains.xp).to.equal(xp)
			expect(fins[1].gains.pieces).to.equal(pieces)
			expect(typeof(fins[1].gains.niveaux)).to.equal("table")
			expect(profil(b, joueur).combat.pieces).to.equal(pieces)
			expect(profil(b, joueur).combat.robots.presse_boulons.xp).to.equal(xp)
			expect(pres(racine, PARCELLE_1)).to.equal(true)
			expect(#terrains(b)).to.equal(0)
		end)

		essai("déconnexion : les gains sont dans la sauvegarde, le terrain disparaît", function(b)
			local joueur = arrive(b)
			b.envoyer(joueur, "LancerTD", 1, false, EQUIPE)
			b.avancer(60)
			b.partir(joueur)
			b.avancer(2)
			expect(b.base.Joueur_1.Data.combat.pieces > 0).to.equal(true)
			expect(b.base.Joueur_1.Data.version).to.equal(5)
			expect(#terrains(b)).to.equal(0)
		end)

		essai("fermeture du serveur : les gains sont dans la sauvegarde, une seule fois", function(b)
			local joueur = arrive(b)
			b.envoyer(joueur, "LancerTD", 1, false, EQUIPE)
			b.avancer(60)
			b.fermer()
			local fin = dernier(b, joueur, "fin")
			expect(fin.gains.pieces > 0).to.equal(true)
			expect(b.base.Joueur_1.Data.combat.pieces).to.equal(fin.gains.pieces)
			expect(#evenements(b, joueur, "fin")).to.equal(1)
		end)

		essai("fermeture après la fin : rien de plus n'est crédité", function(b)
			local joueur = arrive(b)
			b.envoyer(joueur, "LancerTD", 1, false, EQUIPE)
			local fin = jusquaFin(b, joueur, 300)
			b.fermer()
			expect(b.base.Joueur_1.Data.combat.pieces).to.equal(fin.gains.pieces)
		end)
	end)

	describe("Salles d'attente et coop", function()
		essai("tous prêts à deux : départ immédiat, sur le même terrain, chacun à sa place", function(b)
			local un, racine1 = arrive(b, 1)
			local deux, racine2 = arrive(b, 2)
			b.envoyer(un, "RejoindreSalleTD", 1, false, EQUIPE)
			expect(#salles(b)).to.equal(1)
			expect(salles(b)[1].depart).to.be.ok()
			b.envoyer(un, "PretTD", true)
			expect(salles(b)[1].joueurs[1].pret).to.equal(true) -- seul prêt : on attend
			b.envoyer(deux, "RejoindreSalleTD", 1, false, EQUIPE)
			expect(#salles(b)[1].joueurs).to.equal(2)
			b.envoyer(deux, "PretTD", true)
			expect(#salles(b)).to.equal(0)
			expect(#terrains(b)).to.equal(1)
			for _, joueur in { un, deux } do
				local debut = dernier(b, joueur, "debut")
				expect(debut.coop).to.equal(true)
				expect(#debut.joueurs).to.equal(2)
			end
			expect(pres(racine1, apparition(1, 1))).to.equal(true)
			expect(pres(racine2, apparition(1, 2))).to.equal(true)
			b.envoyer(un, "VitesseTD", true) -- solo seulement
			expect(dernier(b, un, "horloge")).never.to.be.ok()
		end)

		essai("à deux sans « prêt » : départ au bout de 30 s", function(b)
			local un, deux = arrive(b, 1), arrive(b, 2)
			b.envoyer(un, "RejoindreSalleTD", 1, false, EQUIPE)
			b.avancer(10)
			b.envoyer(deux, "RejoindreSalleTD", 1, false, EQUIPE)
			b.avancer(TD.salle.delai - 11)
			expect(dernier(b, un, "debut")).never.to.be.ok()
			b.avancer(2)
			expect(dernier(b, un, "debut")).to.be.ok()
			expect(dernier(b, deux, "debut")).to.be.ok()
		end)

		essai("seul au bout de 30 s : peut attendre, repart au deuxième, ou passer en solo", function(b)
			local un, deux = arrive(b, 1), arrive(b, 2)
			b.envoyer(un, "RejoindreSalleTD", 1, false, EQUIPE)
			b.avancer(TD.salle.delai + 1)
			expect(salles(b)[1].seul).to.equal(true)
			expect(salles(b)[1].depart).never.to.be.ok()
			b.envoyer(deux, "RejoindreSalleTD", 1, false, EQUIPE)
			expect(salles(b)[1].seul).to.equal(false)
			expect(salles(b)[1].depart).to.be.ok()
			b.envoyer(deux, "QuitterTD")
			expect(#salles(b)[1].joueurs).to.equal(1)
			b.envoyer(un, "LancerTD", 1, false, EQUIPE)
			expect(#salles(b)).to.equal(0)
			expect(dernier(b, un, "debut").coop).to.equal(false)
			b.avancer(TD.salle.delai + 1)
			expect(#evenements(b, un, "debut")).to.equal(1) -- le décompte de la salle est mort avec elle
		end)

		essai(
			"celui qu'on attendait part en solo ou change de salle : les autres, prêts, partent aussitôt",
			function(b)
				local joueurs = {}
				for id = 1, 3 do
					joueurs[id] = arrive(b, id)
					profil(b, joueurs[id]).towerDefense.cartesFinies = 1
					b.envoyer(joueurs[id], "RejoindreSalleTD", 1, false, EQUIPE)
					b.envoyer(joueurs[id], "PretTD", id < 3)
				end
				b.envoyer(joueurs[3], "LancerTD", 1, false, EQUIPE)
				for id = 1, 3 do
					expect(dernier(b, joueurs[id], "debut").coop).to.equal(id < 3)
				end
				for id = 1, 3 do
					b.envoyer(joueurs[id], "QuitterTD")
				end
				b.avancer(1)
				for id = 1, 3 do
					b.envoyer(joueurs[id], "RejoindreSalleTD", 1, false, EQUIPE)
					b.envoyer(joueurs[id], "PretTD", id < 3)
				end
				b.avancer(1)
				b.envoyer(joueurs[3], "RejoindreSalleTD", 1, true, EQUIPE)
				expect(#evenements(b, joueurs[1], "debut")).to.equal(2)
				expect(#evenements(b, joueurs[3], "debut")).to.equal(1)
				expect(#salles(b)).to.equal(1)
				expect(salles(b)[1].infini).to.equal(true)
			end
		)

		essai("une salle par carte et par mode, quatre joueurs au plus, un déconnecté en sort", function(b)
			local joueurs = {}
			for id = 1, 5 do
				joueurs[id] = arrive(b, id)
				b.envoyer(joueurs[id], "RejoindreSalleTD", 1, false, EQUIPE)
			end
			expect(#salles(b)).to.equal(1)
			expect(#salles(b)[1].joueurs).to.equal(TD.joueurs.max)
			expect(messages(b, joueurs[5])).to.equal(1) -- salle pleine
			b.partir(joueurs[2])
			b.avancer(0)
			expect(#salles(b)[1].joueurs).to.equal(3)
			profil(b, joueurs[5]).towerDefense.cartesFinies = 1
			b.avancer(1)
			b.envoyer(joueurs[5], "RejoindreSalleTD", 1, true, EQUIPE)
			expect(#salles(b)).to.equal(2)
			b.avancer(1)
			b.envoyer(joueurs[5], "RejoindreSalleTD", 1, false, EQUIPE)
			expect(#salles(b)).to.equal(1) -- sorti de l'autre, qui était vide
		end)

		-- Deux joueurs dans la même partie coop de la carte 1.
		local function duo(b)
			local un, racine1 = arrive(b, 1)
			local deux, racine2 = arrive(b, 2)
			for _, joueur in { un, deux } do
				b.envoyer(joueur, "RejoindreSalleTD", 1, false, EQUIPE)
				b.envoyer(joueur, "PretTD", true)
			end
			return un, deux, racine1, racine2
		end

		essai("on ne renforce ni ne vend le robot d'un autre ; l'énergie est à chacun", function(b)
			local un, deux = duo(b)
			b.envoyer(un, "PoserTD", "presse_boulons", 6, 2)
			b.avancer(0.2)
			local robot = dernier(b, deux, "robot")
			expect(robot.proprietaire).to.equal(1)
			expect(dernier(b, deux, "energie")).never.to.be.ok()
			b.envoyer(deux, "RenforcerTD", robot.id)
			b.envoyer(deux, "VendreTD", robot.id)
			b.avancer(0.2)
			expect(dernier(b, un, "palier")).never.to.be.ok()
			expect(dernier(b, un, "robotRetire")).never.to.be.ok()
		end)

		essai("un joueur quitte : lui seul reçoit « fin », ses robots restent, l'autre continue", function(b)
			local un, deux, racine1 = duo(b)
			b.envoyer(un, "PoserTD", "presse_boulons", 6, 2)
			b.avancer(50)
			b.envoyer(un, "QuitterTD")
			b.envoyer(un, "QuitterTD")
			b.avancer(1)
			expect(#evenements(b, un, "fin")).to.equal(1)
			expect(dernier(b, un, "fin").raison).to.equal("depart")
			expect(dernier(b, deux, "fin")).never.to.be.ok()
			expect(dernier(b, deux, "depart").userId).to.equal(1)
			expect(dernier(b, deux, "robotRetire")).never.to.be.ok()
			expect(pres(racine1, PARCELLE_1)).to.equal(true)
			expect(#terrains(b)).to.equal(1)
			expect(terrains(b)[1].persistants[un]).never.to.be.ok()
			local envois = #b.recus("EvenementTD", un)
			b.avancer(20)
			expect(#b.recus("EvenementTD", un)).to.equal(envois)
			local fin = jusquaFin(b, deux, 300)
			expect(fin.raison).to.equal("defaite")
			expect(#evenements(b, un, "fin")).to.equal(1)
		end)

		essai("vague suivante à la majorité : à deux il faut les deux, sauf si l'un part", function(b)
			local un, deux = duo(b)
			b.envoyer(un, "VagueSuivanteTD")
			b.avancer(1)
			expect(dernier(b, un, "appels").requis).to.equal(2)
			expect(dernier(b, un, "vague")).never.to.be.ok()
			b.partir(deux)
			b.avancer(1)
			expect(dernier(b, un, "vague").numero).to.equal(1)
		end)

		essai("Rejouer en coop : la salle d'attente en restant sur place, puis le même terrain", function(b)
			local un, deux, racine1 = duo(b)
			jusquaFin(b, un, 300)
			expect(dernier(b, deux, "fin").raison).to.equal("defaite")
			local place = racine1.Position
			b.envoyer(un, "RejouerTD")
			expect(#salles(b)[1].joueurs).to.equal(1)
			expect(pres(racine1, place)).to.equal(true)
			b.envoyer(deux, "RejouerTD")
			b.envoyer(un, "PretTD", true)
			b.envoyer(deux, "PretTD", true)
			expect(#evenements(b, un, "debut")).to.equal(2)
			expect(#evenements(b, deux, "debut")).to.equal(2)
			expect(#terrains(b)).to.equal(1)
		end)

		essai("Rejouer en coop avec quelqu'un d'autre : nouveau terrain, l'ancien disparaît vide", function(b)
			local un, deux = duo(b)
			local trois = arrive(b, 3)
			jusquaFin(b, un, 300)
			b.envoyer(un, "RejouerTD")
			b.envoyer(trois, "RejoindreSalleTD", 1, false, EQUIPE)
			b.envoyer(un, "PretTD", true)
			b.envoyer(trois, "PretTD", true)
			b.avancer(1)
			expect(#terrains(b)).to.equal(2) -- le deuxième joueur lit encore son écran de fin sur l'ancien
			b.envoyer(deux, "QuitterTD")
			b.avancer(1)
			expect(#terrains(b)).to.equal(1)
			expect(terrains(b)[1].attributs.EmplacementTD).to.equal(2)
		end)
	end)

	describe("Six parties à la fois", function()
		essai("ne se gênent pas, et ne laissent aucune pièce", function(b)
			local joueurs = {}
			for id = 1, 6 do
				joueurs[id] = arrive(b, id)
				b.envoyer(joueurs[id], "LancerTD", 1, false, EQUIPE)
				expect(dernier(b, joueurs[id], "debut").emplacement).to.equal(id)
			end
			expect(#terrains(b)).to.equal(6)
			b.envoyer(joueurs[3], "PoserTD", "presse_boulons", 6, 2)
			b.avancer(1)
			expect(dernier(b, joueurs[3], "robot")).to.be.ok()
			expect(dernier(b, joueurs[4], "robot")).never.to.be.ok()
			for _, joueur in joueurs do
				b.envoyer(joueur, "QuitterTD")
			end
			b.avancer(1)
			expect(#terrains(b)).to.equal(0)
		end)

		essai("six terrains sur l'écran de fin : deux joueurs peuvent encore repartir ensemble", function(b)
			local joueurs = {}
			for id = 1, 6 do
				joueurs[id] = arrive(b, id)
				b.envoyer(joueurs[id], "LancerTD", 1, false, EQUIPE)
			end
			for id = 1, 6 do
				if not dernier(b, joueurs[id], "fin") then
					jusquaFin(b, joueurs[id], 300)
				end
			end
			for id = 1, 2 do
				b.envoyer(joueurs[id], "RejoindreSalleTD", 1, false, EQUIPE)
				b.envoyer(joueurs[id], "PretTD", true)
			end
			b.avancer(1)
			expect(dernier(b, joueurs[1], "debut").coop).to.equal(true)
			expect(#terrains(b)).to.equal(5)
		end)
	end)

	describe("Pendant le chargement du terrain", function()
		-- Joueur arrivé, dont le terrain met `delai` s à charger.
		local function lent(b, id, delai)
			local joueur, racine = arrive(b, id)
			joueur.RequestStreamAroundAsync = function()
				b.task.wait(delai) -- horloge du banc
			end
			return joueur, racine
		end

		essai("quitter annule tout : ni partie, ni gains, ni terrain", function(b)
			local joueur, racine = lent(b, 1, 3)
			b.envoyer(joueur, "LancerTD", 1, false, EQUIPE)
			b.avancer(1)
			b.envoyer(joueur, "QuitterTD")
			b.avancer(5)
			expect(#evenements(b, joueur)).to.equal(0)
			expect(#terrains(b)).to.equal(0)
			expect(pres(racine, PARCELLE_1)).to.equal(true)
		end)

		essai("coop : la partie attend tout le monde, et commence sans celui qui s'est déconnecté", function(b)
			local un, deux, trois = lent(b, 1, 1), lent(b, 2, 4), lent(b, 3, 4)
			for _, joueur in { un, deux, trois } do
				b.envoyer(joueur, "RejoindreSalleTD", 1, false, EQUIPE)
			end
			b.avancer(TD.salle.delai + 2)
			expect(#evenements(b, un)).to.equal(0)
			b.partir(trois)
			b.avancer(3)
			expect(#dernier(b, un, "debut").joueurs).to.equal(2)
			expect(dernier(b, deux, "debut")).to.be.ok()
		end)

		essai("relancer pendant le retour à l'usine emmène au nouveau terrain", function(b)
			local joueur, racine = lent(b, 1, 2)
			b.envoyer(joueur, "LancerTD", 1, false, EQUIPE)
			b.avancer(3)
			b.envoyer(joueur, "QuitterTD")
			b.avancer(1)
			b.envoyer(joueur, "LancerTD", 1, false, EQUIPE)
			b.avancer(4)
			expect(#evenements(b, joueur, "debut")).to.equal(2)
			expect(#terrains(b)).to.equal(1)
			expect(pres(racine, apparition(terrains(b)[1].attributs.EmplacementTD))).to.equal(true)
		end)

		essai("un joueur entre deux terrains n'empêche pas le sixième de partir", function(b)
			local joueurs = {}
			for id = 1, 6 do
				joueurs[id] = lent(b, id, if id == 1 then 3 else 0)
				profil(b, joueurs[id]).towerDefense.cartesFinies = 1
				if id < 6 then
					b.envoyer(joueurs[id], "LancerTD", 1, false, EQUIPE)
				end
			end
			b.avancer(3)
			jusquaFin(b, joueurs[1], 300)
			b.envoyer(joueurs[1], "LancerTD", 2, false, EQUIPE)
			b.envoyer(joueurs[6], "LancerTD", 1, false, EQUIPE)
			b.avancer(1)
			expect(#terrains(b)).to.equal(7) -- l'ancien reste sous ses pieds jusqu'à sa téléportation
			expect(dernier(b, joueurs[6], "debut")).to.be.ok()
			b.avancer(3)
			expect(#evenements(b, joueurs[1], "debut")).to.equal(2)
			expect(dernier(b, joueurs[6], "debut")).to.be.ok()
			expect(#terrains(b)).to.equal(6)
		end)
	end)

	describe("Va-et-vient", function()
		essai("partir et revenir sans arrêt pendant les chargements ne bloque personne", function(b)
			local joueur, autre = arrive(b, 1), arrive(b, 2)
			joueur.RequestStreamAroundAsync = function()
				b.task.wait(20)
			end
			for _ = 1, 2 * #PLAN.emplacements do
				b.envoyer(joueur, "LancerTD", 1, false, EQUIPE)
				b.envoyer(joueur, "QuitterTD")
				b.avancer(TD.delaiDemande)
			end
			b.envoyer(autre, "LancerTD", 1, false, EQUIPE)
			expect(dernier(b, autre, "debut")).to.be.ok()
			b.avancer(60)
			expect(#terrains(b)).to.equal(1)
			expect(#evenements(b, joueur, "debut")).to.equal(0)
		end)
	end)

	describe("Refus", function()
		essai("ignore en silence toute entrée malformée, et une rafale", function(b)
			local joueur = arrive(b)
			local geante = {}
			for i = 1, 1e5 do
				geante[i] = "presse_boulons"
			end
			for _, demande in
				{
					{},
					{ 0, false, EQUIPE },
					{ 0 / 0, false, EQUIPE },
					{ math.huge, false, EQUIPE },
					{ "1", false, EQUIPE },
					{ 1, 1, EQUIPE },
					{ 1, false, {} },
					{ 1, false, "presse_boulons" },
					{ 1, false, { "presse_boulons", "presse_boulons" } },
					{ 1, false, { "inconnu" } },
					{ 1, false, geante },
				}
			do
				b.avancer(TD.delaiDemande)
				b.envoyer(joueur, "LancerTD", table.unpack(demande, 1, 3))
				b.envoyer(joueur, "RejoindreSalleTD", table.unpack(demande, 1, 3))
			end
			expect(#terrains(b)).to.equal(0)
			expect(#salles(b)).to.equal(0)
			expect(messages(b, joueur)).to.equal(0)
			-- Rafale : la deuxième demande est ignorée sans message.
			b.avancer(1)
			b.envoyer(joueur, "RejoindreSalleTD", 1, false, EQUIPE)
			local envois = #b.recus("SallesTD", "tous")
			b.envoyer(joueur, "RejoindreSalleTD", 1, false, { "presse_boulons" })
			expect(#b.recus("SallesTD", "tous")).to.equal(envois)
		end)

		essai("prévient d'un robot verrouillé, d'une carte ou d'un infini fermés, d'une partie en cours", function(b)
			local joueur = arrive(b)
			local function refuse(...)
				b.avancer(TD.delaiDemande)
				local avant = messages(b, joueur)
				b.envoyer(joueur, "LancerTD", ...)
				expect(messages(b, joueur)).to.equal(avant + 1)
			end
			refuse(1, false, { "forge_dragons" })
			refuse(2, false, EQUIPE)
			refuse(1, true, EQUIPE)
			expect(#terrains(b)).to.equal(0)
			b.avancer(TD.delaiDemande)
			b.envoyer(joueur, "LancerTD", 1, false, EQUIPE)
			refuse(1, false, EQUIPE)
			b.envoyer(joueur, "RejoindreSalleTD", 1, false, EQUIPE)
			expect(#salles(b)).to.equal(0)
			expect(#terrains(b)).to.equal(1)
		end)

		essai("ignore une pose, un renfort ou une vente invalides, sans rien débiter", function(b)
			local joueur = arrive(b)
			b.envoyer(joueur, "PoserTD", "presse_boulons", 6, 2) -- hors partie
			b.envoyer(joueur, "LancerTD", 1, false, EQUIPE)
			for _, demande in
				{
					{ "atelier_cables", 6, 2 }, -- débloqué, mais pas dans l'équipe
					{ {}, 6, 2 },
					{ "presse_boulons", 6, 4 }, -- le chemin
					{ "presse_boulons", 0, 2 },
					{ "presse_boulons", 0 / 0, 2 },
					{ "presse_boulons", math.huge, 2 },
					{ "presse_boulons", 6.5, 2 },
					{ "presse_boulons", "6", {} },
					{},
				}
			do
				b.avancer(TD.delaiAction)
				b.envoyer(joueur, "PoserTD", table.unpack(demande, 1, 3))
			end
			for _, id in { 1, 0 / 0, math.huge, "1", {}, false } do
				b.avancer(TD.delaiAction)
				b.envoyer(joueur, "RenforcerTD", id)
				b.envoyer(joueur, "VendreTD", id)
			end
			b.envoyer(joueur, "VitesseTD", 2)
			b.envoyer(joueur, "VagueSuivanteTD", {})
			b.avancer(0.5)
			expect(dernier(b, joueur, "robot")).never.to.be.ok()
			expect(dernier(b, joueur, "energie")).never.to.be.ok()
			expect(dernier(b, joueur, "horloge")).never.to.be.ok()
			-- Rafale : une pose par delaiAction.
			for colonne = 3, 8 do
				b.envoyer(joueur, "PoserTD", "presse_boulons", colonne, 2)
			end
			b.avancer(0.2)
			expect(#evenements(b, joueur, "robot")).to.equal(1)
		end)

		essai("un joueur pas chargé est ignoré", function(b)
			local joueur = b.rejoindre(1)
			b.envoyer(joueur, "LancerTD", 1, false, EQUIPE)
			b.envoyer(joueur, "QuitterTD")
			expect(#terrains(b)).to.equal(0)
		end)
	end)

	describe("Un seul mode à la fois", function()
		essai("pas de tower defense pendant un combat tour par tour, ni l'inverse", function(b)
			local joueur = arrive(b)
			b.envoyer(joueur, "LancerEtape", COMBAT, 1)
			b.envoyer(joueur, "LancerTD", 1, false, EQUIPE)
			expect(#terrains(b)).to.equal(0)
			expect(messages(b, joueur)).to.equal(1)
			b.envoyer(joueur, "QuitterCombat")
			b.avancer(1)
			b.envoyer(joueur, "LancerTD", 1, false, EQUIPE)
			expect(#terrains(b)).to.equal(1)
			local combats = #b.recus("EvenementCombat", joueur)
			b.envoyer(joueur, "LancerEtape", COMBAT, 1)
			expect(#b.recus("EvenementCombat", joueur)).to.equal(combats)
			expect(messages(b, joueur)).to.equal(2)
			b.envoyer(joueur, "QuitterTD")
			b.avancer(1)
			b.envoyer(joueur, "LancerEtape", COMBAT, 1)
			expect(#b.recus("EvenementCombat", joueur) > combats).to.equal(true)
		end)

		essai("un joueur entré en combat est sorti de sa salle au départ", function(b)
			local un, deux = arrive(b, 1), arrive(b, 2)
			b.envoyer(un, "RejoindreSalleTD", 1, false, EQUIPE)
			b.envoyer(deux, "RejoindreSalleTD", 1, false, EQUIPE)
			b.envoyer(un, "LancerEtape", COMBAT, 1)
			b.avancer(TD.salle.delai + 1)
			expect(dernier(b, un, "debut")).never.to.be.ok()
			expect(dernier(b, deux, "debut")).never.to.be.ok()
			expect(#salles(b)[1].joueurs).to.equal(1)
			expect(salles(b)[1].seul).to.equal(true)
		end)

		essai("aucune arme ne part pendant une partie", function(b)
			local joueur, racine = arrive(b)
			local outil = b.instance("Tool", "Arme", racine.Parent)
			outil:SetAttribute(Disposition.ATTRIBUTS.arme, "cuve")
			b.envoyer(joueur, "Attaquer", Vector3.new(0, 0, 10), 1)
			expect(#b.recus("Coup", "tous")).to.equal(1)
			b.avancer(5)
			b.envoyer(joueur, "LancerTD", 1, false, EQUIPE)
			b.envoyer(joueur, "Attaquer", Vector3.new(0, 0, 10), 2)
			expect(#b.recus("Coup", "tous")).to.equal(1)
		end)
	end)

	describe("Infini et classement", function()
		essai("en solo, un record est sauvegardé, puis écrit une fois au classement et diffusé", function(b)
			local joueur = arrive(b)
			profil(b, joueur).towerDefense.cartesFinies = 1
			b.envoyer(joueur, "LancerTD", 1, true, EQUIPE)
			local fin = jusquaFin(b, joueur, 300)
			expect(fin.record).to.equal(true)
			expect(profil(b, joueur).towerDefense.records.decharge).to.equal(fin.vagues)
			b.avancer(1)
			expect(b.ordonnes.ClassementTD_decharge["1"]).to.equal(fin.vagues)
			expect(b.ecrituresOrdonnees).to.equal(1)
			b.avancer(TD.classement.delai + 1)
			local recus = b.recus("ClassementTD", "tous")
			local classement = recus[#recus][3]
			expect(#classement).to.equal(#TD.cartes)
			expect(classement[1][1].userId).to.equal(1)
			expect(classement[1][1].vague).to.equal(fin.vagues)
			expect(#classement[2]).to.equal(0)
			-- Même score : pas de nouveau record, donc aucune écriture ; classement inchangé, donc aucun envoi.
			b.envoyer(joueur, "RejouerTD")
			expect(jusquaFin(b, joueur, 300).record).to.equal(false)
			b.avancer(TD.classement.delai + 1)
			expect(b.ecrituresOrdonnees).to.equal(1)
			expect(#b.recus("ClassementTD", "tous")).to.equal(#recus)
			-- Un nouvel arrivant le reçoit.
			local autre = arrive(b, 2)
			expect(#b.recus("ClassementTD", autre)).to.equal(1)
		end)

		essai("en coop, ni record ni classement, mais des gains", function(b)
			local un, deux = arrive(b, 1), arrive(b, 2)
			for _, joueur in { un, deux } do
				profil(b, joueur).towerDefense.cartesFinies = 1
				b.envoyer(joueur, "RejoindreSalleTD", 1, true, EQUIPE)
				b.envoyer(joueur, "PretTD", true)
			end
			local fin = jusquaFin(b, un, 300)
			expect(fin.record).to.equal(false)
			expect(fin.gains.pieces > 0).to.equal(true)
			expect(profil(b, un).towerDefense.records.decharge).never.to.be.ok()
			b.avancer(5)
			expect(b.ecrituresOrdonnees).to.equal(0)
		end)

		essai("une panne du classement ne coûte rien : l'écriture est reprise", function(b)
			b.pannesOrdonnees = 3 -- la première lecture échoue pour les trois cartes
			local joueur = arrive(b)
			profil(b, joueur).towerDefense.cartesFinies = 1
			b.avancer(1)
			expect(#b.recus("ClassementTD", "tous")).to.equal(0)
			b.envoyer(joueur, "LancerTD", 1, true, EQUIPE)
			b.avancer(65)
			b.pannesOrdonnees = 2
			b.envoyer(joueur, "QuitterTD")
			local fin = dernier(b, joueur, "fin")
			expect(fin.record).to.equal(true)
			b.avancer(40)
			expect(b.ordonnes.ClassementTD_decharge["1"]).to.equal(fin.vagues)
			expect(profil(b, joueur).towerDefense.records.decharge).to.equal(fin.vagues)
		end)

		essai("un record jamais écrit est renvoyé à l'arrivée suivante du joueur, puis plus jamais", function(b)
			local joueur = arrive(b)
			profil(b, joueur).towerDefense.cartesFinies = 1
			b.envoyer(joueur, "LancerTD", 1, true, EQUIPE)
			b.avancer(65)
			b.pannesOrdonnees = 1000
			b.envoyer(joueur, "QuitterTD")
			local vagues = dernier(b, joueur, "fin").vagues
			b.avancer(120) -- toutes les reprises échouent
			expect(b.ordonnes.ClassementTD_decharge["1"]).never.to.be.ok()
			b.partir(joueur)
			b.avancer(2)
			b.pannesOrdonnees = 0
			joueur = b.rejoindre(1)
			b.avancer(2)
			expect(b.ordonnes.ClassementTD_decharge["1"]).to.equal(vagues)
			expect(profil(b, joueur).towerDefense.aClasser.decharge).never.to.be.ok()
			local ecritures = b.ecrituresOrdonnees
			b.partir(joueur)
			b.avancer(2)
			b.rejoindre(1)
			b.avancer(2)
			expect(b.ecrituresOrdonnees).to.equal(ecritures)
		end)

		essai("Studio ne touche pas au vrai classement", function(b)
			local joueur = arrive(b)
			profil(b, joueur).towerDefense.cartesFinies = 1
			b.envoyer(joueur, "LancerTD", 1, true, EQUIPE)
			b.avancer(60)
			b.envoyer(joueur, "QuitterTD")
			b.avancer(5)
			expect(dernier(b, joueur, "fin").record).to.equal(true)
			expect(b.ecrituresOrdonnees).to.equal(0)
		end, { studio = true })
	end)
end
