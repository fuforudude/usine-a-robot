-- Les scripts d'outils/qa, lancés comme execute_luau le ferait, sur le faux Roblox : vrais services, vrai ProfileStore.
return function()
	local Banc = banc -- fourni par lancer-specs
	local Reglages = require("src/partage/Reglages.luau")
	local Regles = require("src/partage/Regles.luau")

	local function sauvegardeReelle()
		local donnees = Regles.profilNeuf()
		donnees.argent = 777
		return donnees
	end

	-- Joueur 1 chargé, avec une vraie sauvegarde à 777 d'argent.
	local function essai(nom, corps)
		it(nom, function()
			local b = Banc.nouveau({ studio = true, base = { Joueur_1 = sauvegardeReelle() } })
			local joueur = b.rejoindre(1)
			b.avancer(0.5)
			corps(b, joueur, b.module("Donnees"))
			expect(b.erreurs[1]).never.to.be.ok()
		end)
	end

	-- Lance une commande, laisse passer le temps, rend la sortie { fini, resultat, erreur }.
	local function qa(b, commande)
		local sortie = b.outil("outils/qa/qa.luau", commande)
		b.avancer(10)
		expect(sortie.fini).to.equal(true)
		return sortie
	end

	local function ok(b, commande)
		local sortie = qa(b, commande)
		if sortie.erreur then
			error(sortie.erreur, 2)
		end
		return sortie.resultat
	end

	local function contient(texte, extrait)
		expect(string.find(texte, extrait, 1, true) ~= nil).to.equal(true)
	end

	describe("pont de QA", function()
		it("hors de Studio (serveur publié) : aucun pont, donc aucune action de QA joignable", function()
			local b = Banc.nouveau({ base = { Joueur_1 = sauvegardeReelle() } })
			b.rejoindre(1)
			b.avancer(0.5)
			expect(b.ServerStorage:FindFirstChild("PontQa")).never.to.be.ok()
			local sortie = b.outil("outils/qa/qa.luau", '{ action = "restaurer" }')
			b.avancer(1)
			expect(sortie.fini).to.equal(true)
			expect(string.find(sortie.erreur or "", "pont absent", 1, true) ~= nil).to.equal(true)
			expect(b.erreurs[1]).never.to.be.ok()
		end)

		it("dans Studio : un pont dans ServerStorage, jamais dans ReplicatedStorage", function()
			local b = Banc.nouveau({ studio = true })
			b.avancer(0.5)
			expect(b.ServerStorage:FindFirstChild("PontQa")).to.be.ok()
			expect(b.ReplicatedStorage:FindFirstChild("PontQa")).never.to.be.ok()
		end)
	end)

	describe("outils/qa", function()
		essai("lire : rend le profil sans rien changer ni passer en simulé", function(b, joueur, Donnees)
			local texte = ok(b, '{ action = "lire" }')
			contient(texte, "stockage REEL")
			contient(texte, "argent 777")
			expect(Donnees.obtenir(joueur).argent).to.equal(777)
			expect(joueur.attributs.QaMock).never.to.be.ok()
		end)

		essai(
			"regler : argent, collecteur, étages, achats et combat, sans toucher au vrai DataStore",
			function(b, joueur, Donnees)
				ok(
					b,
					'{ action = "regler", argent = 50, collecteur = 12, achats = { "presse_engrenages" }, '
						.. "combat = { etapeMax = 3, pieces = 40, robots = { presse_boulons = { niveau = 4, rangs = { base = 2 } } } } }"
				)
				local profil = Donnees.obtenir(joueur)
				expect(profil.argent).to.equal(50) -- la parcelle est passée sur une sauvegarde neuve simulée
				expect(profil.collecteur).to.equal(12)
				expect(profil.achats.presse_engrenages).to.equal(true)
				expect(profil.achats.presse_boulons).to.equal(true) -- l'achat offert reste
				expect(profil.combat.etapeMax).to.equal(3)
				expect(profil.combat.robots.presse_boulons.niveau).to.equal(4)
				expect(profil.combat.robots.presse_boulons.rangs.base).to.equal(2)
				expect(joueur.attributs.QaMock).to.equal(true)
				expect(b.batiments[1].presse_engrenages.Parent).to.be.ok()
				expect(b.base.Joueur_1.Data.argent).to.equal(777)
			end
		)

		essai("regler : une valeur absurde est refusée sans rien changer", function(b, joueur, Donnees)
			for _, commande in
				{
					'{ action = "regler", argent = -1 }',
					'{ action = "regler", etages = 99 }',
					'{ action = "regler", achats = { "inconnu" } }',
					'{ action = "regler", combat = { etapeMax = 1.5 } }',
				}
			do
				expect(qa(b, commande).erreur ~= nil).to.equal(true)
			end
			expect(Donnees.obtenir(joueur).argent).to.equal(777)
			expect(joueur.attributs.QaMock).never.to.be.ok() -- pas même passé en simulé
		end)

		essai(
			"etat rez_complet : tous les achats du rez-de-chaussée, par les vraies règles",
			function(b, joueur, Donnees)
				ok(b, '{ action = "etat", nom = "rez_complet" }')
				local profil = Donnees.obtenir(joueur)
				expect(Regles.etageComplet(0, profil.achats)).to.equal(true)
				expect(profil.etages).to.equal(0)
				expect(profil.argent).to.equal(0)
				expect(b.batiments[1].atelier_bras.Parent).to.be.ok()
				expect(b.boutons[1].etage_1.Parent).to.be.ok() -- le bouton de l'étage 1 est proposé
			end
		)

		essai("etat etage1_complet : rez-de-chaussée et étage 1, avec l'argent demandé", function(b, joueur, Donnees)
			ok(b, '{ action = "etat", nom = "etage1_complet", argent = 5 }')
			local profil = Donnees.obtenir(joueur)
			expect(profil.etages).to.equal(1)
			expect(Regles.etageComplet(1, profil.achats)).to.equal(true)
			expect(profil.argent).to.equal(5)
			expect(b.etages[1][1].Parent).to.be.ok()
			expect(profil.combat.etapeMax).to.equal(0)
		end)

		essai("etat tout_debloque : tous les étages et toutes les étapes de combat", function(b, joueur, Donnees)
			ok(b, '{ action = "etat", nom = "tout_debloque" }')
			local profil = Donnees.obtenir(joueur)
			expect(profil.etages).to.equal(#Reglages.ETAGES)
			expect(profil.combat.etapeMax).to.equal(#Reglages.COMBAT.etapes)
			for _, achat in Reglages.CATALOGUE do
				expect(profil.achats[achat.id]).to.equal(true)
			end
		end)

		essai("etat neuf : repart d'une parcelle vide, même après un état complet", function(b, joueur, Donnees)
			ok(b, '{ action = "etat", nom = "tout_debloque" }')
			ok(b, '{ action = "etat", nom = "neuf" }')
			local profil = Donnees.obtenir(joueur)
			expect(profil.etages).to.equal(0)
			expect(profil.achats.presse_engrenages).never.to.be.ok()
			expect(profil.argent).to.equal(0)
			expect(b.batiments[1].presse_engrenages.Parent).never.to.be.ok()
		end)

		essai("etat : un nom inconnu est refusé", function(b)
			local sortie = qa(b, '{ action = "etat", nom = "etage9_complet" }')
			contient(sortie.erreur, "état inconnu")
		end)

		essai("acheter : refuse sans les moyens, puis achète avec payer", function(b, joueur, Donnees)
			ok(b, '{ action = "etat", nom = "neuf" }')
			contient(qa(b, '{ action = "acheter", ids = { "presse_engrenages" } }').erreur, "trop_pauvre")
			ok(b, '{ action = "acheter", ids = { "presse_engrenages" }, payer = true }')
			expect(Donnees.obtenir(joueur).achats.presse_engrenages).to.equal(true)
			expect(Donnees.obtenir(joueur).argent).to.equal(0)
		end)

		essai("acheter : un prérequis manquant n'est jamais contourné, même avec payer", function(b, joueur, Donnees)
			ok(b, '{ action = "etat", nom = "neuf" }')
			contient(qa(b, '{ action = "acheter", ids = { "mur_gauche" }, payer = true }').erreur, "prerequis_manquant")
			expect(Donnees.obtenir(joueur).achats.mur_gauche).never.to.be.ok()
		end)

		for version = 1, Reglages.DONNEES.version do
			essai(
				`ancienne : une sauvegarde version {version} est migrée par Donnees.charger`,
				function(b, joueur, Donnees)
					ok(b, `\{ action = "ancienne", version = {version}, nom = "rez_complet", argent = 321 \}`)
					local profil = Donnees.obtenir(joueur)
					expect(profil.version).to.equal(Reglages.DONNEES.version)
					expect(profil.argent).to.equal(321)
					expect(Regles.etageComplet(0, profil.achats)).to.equal(true)
					expect(profil.collecteur).to.equal(0)
					expect(profil.etages).to.equal(0)
					expect(profil.combat.etapeMax).to.equal(0)
					expect(joueur.renvoi).never.to.be.ok()
					expect(#b.avertissements).to.equal(0)
				end
			)
		end

		essai("ancienne : version 2 avec l'étage 1 garde ses étages", function(b, joueur, Donnees)
			ok(b, '{ action = "ancienne", version = 2, nom = "etage1_complet" }')
			expect(Donnees.obtenir(joueur).etages).to.equal(1)
			expect(Regles.etageComplet(1, Donnees.obtenir(joueur).achats)).to.equal(true)
		end)

		essai(
			"ancienne : une version inexistante ou plus récente est refusée (elle renverrait le joueur)",
			function(b, joueur)
				for _, version in { 0, 1.5, Reglages.DONNEES.version + 1 } do
					expect(qa(b, `\{ action = "ancienne", version = {version} \}`).erreur ~= nil).to.equal(true)
				end
				expect(joueur.renvoi).never.to.be.ok()
			end
		)

		essai(
			"restaurer : la vraie sauvegarde revient, le vrai DataStore n'a jamais changé",
			function(b, joueur, Donnees)
				ok(b, '{ action = "etat", nom = "tout_debloque", argent = 5 }')
				local texte = ok(b, '{ action = "restaurer" }')
				contient(texte, "stockage REEL")
				local profil = Donnees.obtenir(joueur)
				expect(profil.argent).to.equal(777)
				expect(profil.etages).to.equal(0)
				expect(joueur.attributs.QaMock).never.to.be.ok()
				expect(b.batiments[1].presse_engrenages.Parent).never.to.be.ok()
				expect(b.base.Joueur_1.Data.argent).to.equal(777)
				expect(b.base.Joueur_1.Data.etages).to.equal(0)
			end
		)

		essai(
			"restaurer : sans simulation, ne fait rien ; l'état simulé ne survit pas à une restauration",
			function(b, joueur, Donnees)
				contient(ok(b, '{ action = "restaurer" }'), "rien à remettre")
				ok(b, '{ action = "regler", argent = 1 }')
				ok(b, '{ action = "restaurer" }')
				ok(b, '{ action = "regler", argent = 2 }') -- repart d'une sauvegarde neuve simulée, pas de l'ancien état
				expect(Donnees.obtenir(joueur).achats.presse_engrenages).never.to.be.ok()
			end
		)

		essai("action inconnue : erreur qui liste les actions", function(b)
			contient(qa(b, '{ action = "danser" }').erreur, "action inconnue")
		end)

		essai("l'usine continue de produire après un état posé", function(b, joueur, Donnees)
			ok(b, '{ action = "etat", nom = "rez_complet" }')
			b.avancer(30)
			expect(Donnees.obtenir(joueur).collecteur > 0).to.equal(true)
		end)
	end)
end
