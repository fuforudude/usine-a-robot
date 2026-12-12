-- Services du serveur sur le faux Roblox (BancServeur) : hors de tests/, car TestEZ, dans Roblox, ne peut pas remplacer
-- Players, le DataStore et l'horloge.
return function()
	local Banc = banc -- fourni par lancer-specs
	local Reglages = require("src/partage/Reglages.luau")

	-- Un test sur un banc neuf, qui échoue aussi à la moindre erreur non rattrapée du serveur.
	local function essai(nom, corps, options)
		it(nom, function()
			local b = Banc.nouveau(options)
			corps(b)
			expect(b.erreurs[1]).never.to.be.ok()
		end)
	end

	local function sauvegarde(champ, valeur)
		local s = {
			version = 1,
			argent = 100,
			achats = { presse_boulons = true, presse_engrenages = true },
			renaissances = 2,
			dernierDepart = 0,
			revenu = 6,
		}
		if champ then
			s[champ] = valeur
		end
		return s
	end

	local function profil(b, joueur)
		return b.module("Donnees").obtenir(joueur)
	end

	-- Joueur 1 arrivé et chargé.
	local function arrive(b, id)
		local joueur = b.rejoindre(id or 1)
		b.avancer(0.2)
		return joueur
	end

	local function toutAcheter(b, joueur)
		for _, achat in Reglages.ACHATS do
			profil(b, joueur).achats[achat.id] = true
		end
	end

	describe("Parcelle", function()
		essai("est attribuée à l'arrivée, avec le générateur offert", function(b)
			local joueur = b.rejoindre(1)
			expect(joueur.attributs.Parcelle).to.equal(1)
			expect(b.parcelles[1].attributs.ProprietaireId).to.equal(1)
			expect(b.parcelles[1].attributs.ProprietaireNom).to.equal("Nom1")
			expect(b.batiments[1].presse_boulons.Parent).never.to.be.ok() -- pas avant le chargement
			b.avancer(0.2)
			expect(b.batiments[1].presse_boulons.Parent).to.be.ok()
			expect(b.boutons[1].presse_engrenages.Parent).to.be.ok()
			expect(b.boutons[1].portail.Parent).never.to.be.ok()
			expect(b.batiments[2].presse_boulons.Parent).never.to.be.ok()
			expect(#b.recus("EtatJoueur", joueur)).to.equal(1)
		end)

		essai("est vidée au départ, puis réattribuée", function(b)
			local joueur = arrive(b)
			b.partir(joueur)
			b.avancer(0)
			expect(b.parcelles[1].attributs.ProprietaireId).to.equal(0)
			expect(b.parcelles[1].attributs.ProprietaireNom).to.equal("")
			expect(b.batiments[1].presse_boulons.Parent).never.to.be.ok()
			expect(b.boutons[1].presse_engrenages.Parent).never.to.be.ok()
			expect(b.rejoindre(2).attributs.Parcelle).to.equal(1)
		end)

		essai("une pièce en vol au départ ne crédite pas le joueur suivant", function(b)
			local ancien = arrive(b)
			b.avancer(3)
			expect(#b.recus("NaissancePiece", "tous") > 0).to.equal(true)
			b.partir(ancien)
			b.avancer(0)
			local suivant = arrive(b, 2)
			-- Première vente du suivant au plus tôt : une période, puis le trajet.
			b.avancer(1 + b.charger("src/partage/Regles.luau").dureeTrajet("presse_boulons") - 0.5)
			expect(profil(b, suivant).argent).to.equal(0)
			b.avancer(1)
			expect(profil(b, suivant).argent).to.equal(1)
		end)

		essai("un 7e joueur est renvoyé sans chargement, les six autres restent", function(b)
			local joueurs = {}
			for id = 1, 6 do
				joueurs[id] = arrive(b, id)
			end
			local septieme = arrive(b, 7)
			expect(septieme.renvoi).to.be.ok()
			expect(b.base.Joueur_7).never.to.be.ok()
			for id, joueur in joueurs do
				expect(joueur.renvoi).never.to.be.ok()
				expect(joueur.attributs.Parcelle).to.equal(id)
			end
			b.partir(joueurs[3])
			b.avancer(0)
			expect(arrive(b, 8).attributs.Parcelle).to.equal(3)
		end)

		essai("le personnage y apparaît, à chaque fois", function(b)
			local joueur = arrive(b)
			for _ = 1, 2 do
				local racine = b.apparaitre(joueur, b.boutons[6].portail.Position)
				expect((racine.Position - Vector3.new(-108, 3.5, 40)).Magnitude < 0.01).to.equal(true)
			end
		end)

		it("sans la carte, une erreur claire et aucun joueur chargé", function()
			local b = Banc.nouveau({ sansCarte = true })
			local joueur = arrive(b)
			expect(#b.erreurs).to.equal(1)
			expect(string.find(b.erreurs[1], "Monde.Parcelles est absent", 1, true)).to.be.ok()
			expect(profil(b, joueur)).never.to.be.ok()
			expect(next(b.base)).never.to.be.ok()
		end)
	end)

	describe("Chargement", function()
		essai("en échec : le joueur est renvoyé et rien n'est écrit", function(b)
			b.pannes = math.huge
			local joueur = arrive(b)
			b.avancer(120)
			expect(joueur.renvoi).to.be.ok()
			expect(b.base.Joueur_1.Data.argent).to.equal(100)
			expect(b.base.Joueur_1.MetaData.SessionLoadCount).to.equal(1)
			expect(b.parcelles[1].attributs.ProprietaireId).to.equal(0)
		end, { base = { Joueur_1 = sauvegarde() } })

		for nom, donnees in
			{
				["illisible"] = sauvegarde("argent", "abc"),
				["d'une version plus récente"] = sauvegarde("version", 9),
			}
		do
			essai(`d'une sauvegarde {nom} : renvoi, sauvegarde intacte, session rendue`, function(b)
				local joueur = arrive(b)
				b.avancer(1)
				local apres = b.base.Joueur_1
				expect(joueur.renvoi).to.be.ok()
				expect(profil(b, joueur)).never.to.be.ok()
				expect(apres.MetaData.SessionLoadCount).to.equal(2) -- la session a bien été prise
				expect(apres.MetaData.ActiveSession).never.to.be.ok()
				for champ, valeur in donnees do
					if typeof(valeur) ~= "table" then
						expect(apres.Data[champ]).to.equal(valeur)
					end
				end
			end, { base = { Joueur_1 = donnees } })
		end

		essai("dont la lecture plante : renvoi, sauvegarde intacte, session rendue", function(b)
			b.module("Profils").lire = function()
				error("migration cassée")
			end
			local joueur = arrive(b)
			b.avancer(1)
			expect(joueur.renvoi).to.be.ok()
			expect(b.base.Joueur_1.Data.argent).to.equal(100)
			expect(b.base.Joueur_1.Data.dernierDepart).to.equal(0)
			expect(b.base.Joueur_1.MetaData.ActiveSession).never.to.be.ok()
			expect(string.find(b.avertissements[1], "migration cassée", 1, true)).to.be.ok()
		end, { base = { Joueur_1 = sauvegarde() } })

		essai("interrompu par le départ : session rendue, parcelle libre", function(b)
			local joueur = b.rejoindre(1)
			b.partir(joueur)
			b.avancer(1)
			expect(profil(b, joueur)).never.to.be.ok()
			expect(b.base.Joueur_1.MetaData.ActiveSession).never.to.be.ok()
			expect(b.parcelles[1].attributs.ProprietaireId).to.equal(0)
		end, { base = { Joueur_1 = sauvegarde() } })
	end)

	describe("Sauvegarde", function()
		essai("retrouve la progression après un départ", function(b)
			local joueur = arrive(b)
			b.avancer(100)
			profil(b, joueur).argent = 777
			b.partir(joueur)
			b.avancer(1)
			expect(profil(b, joueur)).never.to.be.ok()
			expect(b.base.Joueur_1.Data.dernierDepart >= b.maintenant() - 2).to.equal(true)
			expect(profil(b, arrive(b)).argent >= 777).to.equal(true)
		end)

		essai("retour rapide pendant que la dernière écriture échoue : rien n'est perdu", function(b)
			local joueur = arrive(b)
			profil(b, joueur).argent = 777
			b.pannes = 1
			b.partir(joueur)
			b.avancer(0.1)
			local retour = arrive(b) -- la dernière écriture n'est réessayée que dans une seconde
			expect(profil(b, retour)).never.to.be.ok()
			b.avancer(3)
			expect(retour.renvoi).never.to.be.ok()
			expect(profil(b, retour).argent >= 777).to.equal(true)
		end)

		essai("n'est plus modifiée après le départ", function(b)
			local joueur = arrive(b)
			b.avancer(20)
			b.partir(joueur)
			b.avancer(1)
			local argent = b.base.Joueur_1.Data.argent
			b.avancer(60)
			expect(b.base.Joueur_1.Data.argent).to.equal(argent)
		end)

		essai("périodique : datée, pour qu'un crash ne fasse pas repayer l'absence", function(b)
			local joueur = arrive(b)
			b.avancer(400)
			b.Heartbeat:Fire() -- la boucle de ProfileStore
			b.avancer(1)
			expect(profil(b, joueur)).to.be.ok()
			expect(b.base.Joueur_1.Data.argent > 0).to.equal(true)
			expect(b.base.Joueur_1.Data.dernierDepart >= b.maintenant() - 2).to.equal(true)
		end)

		essai("à la fermeture du serveur, tout est rendu et daté", function(b)
			local joueur = arrive(b)
			b.avancer(100)
			b.fermer()
			expect(joueur.renvoi).to.be.ok()
			expect(profil(b, joueur)).never.to.be.ok()
			expect(b.base.Joueur_1.MetaData.ActiveSession).never.to.be.ok()
			expect(b.base.Joueur_1.Data.dernierDepart >= b.maintenant() - 6).to.equal(true)
		end)

		essai("une session prise par un autre serveur n'est pas écrasée", function(b)
			arrive(b)
			b.ecrire("Joueur_1", sauvegarde("argent", 5000), { 1, "serveur-B" })
			b.fermer()
			expect(b.base.Joueur_1.Data.argent).to.equal(5000)
			expect(b.base.Joueur_1.MetaData.ActiveSession[2]).to.equal("serveur-B")
		end)
	end)

	describe("Sauvegarde d'avant les nouveaux prérequis des décors", function()
		local avant = sauvegarde("achats", {
			presse_boulons = true,
			presse_engrenages = true,
			portail = true, -- sans polissage, demandé depuis
			mur_gauche = true, -- sans peinture ni atelier_moteurs, demandés depuis
		})

		essai("garde ses décors, et peut tout finir jusqu'à renaître", function(b)
			local joueur = arrive(b)
			expect(joueur.renvoi).never.to.be.ok()
			for _, id in { "portail", "mur_gauche" } do
				expect(profil(b, joueur).achats[id]).to.equal(true)
				expect(b.batiments[1][id].Parent).to.be.ok()
				expect(b.boutons[1][id].Parent).never.to.be.ok()
			end
			expect(b.boutons[1].polissage.Parent).to.be.ok()
			expect(b.boutons[1].mur_droit.Parent).never.to.be.ok()
			-- Tout ce qui reste s'achète bouton par bouton, dans l'ordre où ils se montrent.
			local racine = b.apparaitre(joueur, Vector3.new(0, 3, 0))
			profil(b, joueur).argent = 1e9
			for _, achat in Reglages.ACHATS do
				if not profil(b, joueur).achats[achat.id] then
					expect(b.boutons[1][achat.id].Parent).to.be.ok()
					b.toucher(racine, b.boutons[1][achat.id])
					b.avancer(0)
					expect(profil(b, joueur).achats[achat.id]).to.equal(true)
				end
			end
			b.demanderRenaissance(joueur)
			expect(profil(b, joueur).renaissances).to.equal(3)
		end, { base = { Joueur_1 = avant } })
	end)

	describe("Gain d'absence", function()
		essai("est versé une seule fois, et annoncé après l'état", function(b)
			b.base.Joueur_1.Data.dernierDepart = b.maintenant() - 3600
			local joueur = arrive(b)
			local panneaux = b.recus("GainHorsLigne", joueur)
			expect(#panneaux).to.equal(1)
			expect(panneaux[1][3]).to.equal(6 * 0.25 * panneaux[1][4])
			expect(profil(b, joueur).argent).to.equal(100 + panneaux[1][3])
			expect(b.recus("EtatJoueur", joueur)[1][3].argent).to.equal(100 + panneaux[1][3])
			b.partir(joueur)
			b.avancer(0.1)
			local retour = arrive(b)
			expect(#b.recus("GainHorsLigne", retour) <= 1).to.equal(true)
			expect(profil(b, retour).argent < 100 + panneaux[1][3] + 5).to.equal(true)
		end, { base = { Joueur_1 = sauvegarde() } })

		essai("de moins de 1 : crédité, sans panneau", function(b)
			b.base.Joueur_1.Data.dernierDepart = b.maintenant() - 1
			b.base.Joueur_1.Data.revenu = 1
			local joueur = arrive(b)
			expect(profil(b, joueur).argent > 100).to.equal(true)
			expect(profil(b, joueur).argent < 101).to.equal(true)
			expect(#b.recus("GainHorsLigne", joueur)).to.equal(0)
		end, { base = { Joueur_1 = sauvegarde() } })
	end)

	describe("Bouton", function()
		local PRIX = Reglages.PAR_ID.presse_engrenages.prix

		essai("deux contacts simultanés ne débitent qu'une fois", function(b)
			local joueur = arrive(b)
			local racine = b.apparaitre(joueur, Vector3.new(0, 3, 0))
			profil(b, joueur).argent = PRIX * 3
			b.toucher(racine, b.boutons[1].presse_engrenages)
			b.toucher(racine, b.boutons[1].presse_engrenages)
			b.avancer(0)
			expect(profil(b, joueur).argent).to.equal(PRIX * 2)
			expect(b.batiments[1].presse_engrenages.Parent).to.be.ok()
			expect(b.boutons[1].presse_engrenages.Parent).never.to.be.ok()
			expect(#b.recus("EtatJoueur", joueur)).to.equal(2) -- l'arrivée et l'achat, tout de suite
		end)

		essai("refuse un contact de loin, d'un mort, d'un objet, ou d'un autre joueur", function(b)
			local joueur, voisin = arrive(b), arrive(b, 2)
			local racine = b.apparaitre(joueur, Vector3.new(0, 3, 0))
			local racineVoisin = b.apparaitre(voisin, Vector3.new(0, 3, 0))
			profil(b, joueur).argent, profil(b, voisin).argent = 1e6, 1e6
			local bouton = b.boutons[1].presse_engrenages
			racine.Position = bouton.Position + Vector3.new(30, 0, 0)
			bouton.Touched:Fire(racine)
			b.toucher(racineVoisin, bouton)
			bouton.Touched:Fire(b.instance("Part", "caillou", b.Workspace))
			b.avancer(0)
			joueur.Character.Humanoid.Health = 0
			b.toucher(racine, bouton)
			b.avancer(0)
			expect(profil(b, joueur).argent).to.equal(1e6)
			expect(profil(b, voisin).argent).to.equal(1e6)
			expect(profil(b, joueur).achats.presse_engrenages).never.to.be.ok()
		end)
	end)

	describe("Achat automatique", function()
		local PRIX = Reglages.PAR_ID.presse_engrenages.prix

		-- Joueur trop pauvre, debout sur le bouton de la presse à engrenages.
		local function attendre(b)
			local joueur = arrive(b)
			local racine = b.apparaitre(joueur, Vector3.new(0, 3, 0))
			b.toucher(racine, b.boutons[1].presse_engrenages)
			b.avancer(0)
			expect(profil(b, joueur).achats.presse_engrenages).never.to.be.ok()
			return joueur, racine
		end

		essai("rester sur le bouton achète dès que c'est payable, une seule fois", function(b)
			local joueur = attendre(b)
			for _ = 1, 600 do
				b.avancer(0.1)
				if profil(b, joueur).achats.presse_engrenages then
					break
				end
				expect(profil(b, joueur).argent < PRIX).to.equal(true)
			end
			expect(profil(b, joueur).achats.presse_engrenages).to.equal(true)
			expect(profil(b, joueur).argent).to.equal(0) -- des pièces de 1, prix exact
			expect(b.batiments[1].presse_engrenages.Parent).to.be.ok()
			b.avancer(5)
			expect(profil(b, joueur).argent > 0).to.equal(true) -- pas de second débit
		end)

		essai("parti du bouton : pas d'achat, puis achat s'il y revient", function(b)
			local joueur, racine = attendre(b)
			racine.Position = b.boutons[1].presse_engrenages.Position + Vector3.new(6, 3, 0)
			b.avancer(60)
			expect(profil(b, joueur).argent > PRIX).to.equal(true)
			expect(profil(b, joueur).achats.presse_engrenages).never.to.be.ok()
			b.toucher(racine, b.boutons[1].presse_engrenages)
			b.avancer(0)
			expect(profil(b, joueur).achats.presse_engrenages).to.equal(true)
		end)

		essai("mort sur le bouton, ou sans personnage : pas d'achat", function(b)
			local joueur = attendre(b)
			joueur.Character.Humanoid.Health = 0
			b.avancer(60)
			joueur.Character = nil
			b.avancer(5)
			expect(profil(b, joueur).argent > PRIX).to.equal(true)
			expect(profil(b, joueur).achats.presse_engrenages).never.to.be.ok()
		end)

		essai("parti du jeu : pas d'achat", function(b)
			local joueur = attendre(b)
			b.avancer(5)
			b.partir(joueur)
			b.avancer(60)
			expect(b.base.Joueur_1.Data.achats.presse_engrenages).never.to.be.ok()
		end)

		essai("sur le bouton d'un autre : pas d'achat, pour personne", function(b)
			local joueur, voisin = arrive(b), arrive(b, 2)
			local racine = b.apparaitre(voisin, Vector3.new(0, 3, 0))
			b.toucher(racine, b.boutons[1].presse_engrenages)
			b.avancer(60)
			expect(profil(b, joueur).achats.presse_engrenages).never.to.be.ok()
			expect(profil(b, voisin).achats.presse_engrenages).never.to.be.ok()
		end)

		essai("parcelle réattribuée pendant l'attente : ni le suivant ni l'ancien n'achète", function(b)
			local ancien = attendre(b)
			b.partir(ancien)
			b.avancer(1)
			local suivant = arrive(b, 2)
			expect(suivant.attributs.Parcelle).to.equal(1)
			local retour = arrive(b, 1)
			expect(retour.attributs.Parcelle).to.equal(2)
			local racine = b.apparaitre(retour, Vector3.new(0, 3, 0))
			racine.Position = b.boutons[1].presse_engrenages.Position + Vector3.new(0, 3, 0) -- son ancien bouton
			b.avancer(60)
			for _, joueur in { suivant, retour } do
				expect(profil(b, joueur).argent > PRIX).to.equal(true)
				expect(profil(b, joueur).achats.presse_engrenages).never.to.be.ok()
			end
		end)

		essai("une renaissance oublie le bouton où le joueur attendait", function(b)
			local joueur, racine = attendre(b)
			toutAcheter(b, joueur)
			b.demanderRenaissance(joueur)
			racine.Position = b.boutons[1].presse_engrenages.Position + Vector3.new(0, 3, 0)
			b.avancer(60)
			expect(profil(b, joueur).achats.presse_engrenages).never.to.be.ok()
		end)
	end)

	describe("Production", function()
		essai("annonce la pièce à tous, et crédite à la fin du trajet", function(b)
			local joueur = arrive(b)
			b.avancer(1.2)
			local naissance = b.recus("NaissancePiece", "tous")[1]
			expect(naissance[3]).to.equal(1)
			expect(naissance[4]).to.equal("presse_boulons")
			expect(math.abs(naissance[5] - b.Workspace.GetServerTimeNow()) < 0.5).to.equal(true)
			local trajet = b.charger("src/partage/Regles.luau").dureeTrajet("presse_boulons")
			b.avancer(trajet - 0.7)
			expect(profil(b, joueur).argent).to.equal(0)
			b.avancer(0.8)
			expect(profil(b, joueur).argent).to.equal(1)
		end)

		essai("regroupe les états dus aux ventes", function(b)
			local joueur = arrive(b)
			toutAcheter(b, joueur)
			b.avancer(30)
			local avant = #b.recus("EtatJoueur", joueur)
			b.avancer(10)
			expect(#b.recus("EtatJoueur", joueur) - avant <= 10 / Reglages.ETAT.delaiEnvoi).to.equal(true)
		end)

		essai("une erreur chez un joueur n'arrête pas les autres, et n'est signalée qu'une fois", function(b)
			local joueur, voisin = b.rejoindre(1), b.rejoindre(2) -- au même instant
			b.avancer(0.3)
			local achats = profil(b, joueur).achats
			profil(b, joueur).achats = nil
			b.avancer(20)
			expect(profil(b, voisin).argent > 0).to.equal(true)
			expect(#b.avertissements).to.equal(1)
			profil(b, joueur).achats = achats
			b.avancer(60) -- la production reprend d'elle-même et rattrape : ni perte, ni double paiement
			expect(profil(b, joueur).argent).to.equal(profil(b, voisin).argent)
			expect(#b.avertissements).to.equal(1)
		end)
	end)

	describe("Renaissance", function()
		essai("ignore tout argument, et remet argent et achats à zéro", function(b)
			local joueur = arrive(b)
			toutAcheter(b, joueur)
			profil(b, joueur).argent = 500
			b.demanderRenaissance(joueur, 1e9, "triche", { renaissances = 50 })
			expect(profil(b, joueur).renaissances).to.equal(1)
			expect(profil(b, joueur).argent).to.equal(0)
			expect(profil(b, joueur).achats.portail).never.to.be.ok()
			local etats = b.recus("EtatJoueur", joueur)
			expect(etats[#etats][3].renaissances).to.equal(1)
			expect(b.batiments[1].presse_boulons.Parent).never.to.be.ok() -- tout masqué d'abord
			b.avancer(0.3)
			expect(b.batiments[1].presse_boulons.Parent).to.be.ok()
			expect(b.batiments[1].portail.Parent).never.to.be.ok()
		end)

		essai("refusée : un message, et une seule réponse par délai", function(b)
			local joueur = arrive(b)
			b.demanderRenaissance(joueur)
			b.demanderRenaissance(joueur)
			expect(#b.recus("Message", joueur)).to.equal(1)
			expect(b.recus("Message", joueur)[1][4]).to.equal("erreur")
			toutAcheter(b, joueur)
			b.demanderRenaissance(joueur)
			expect(profil(b, joueur).renaissances).to.equal(0)
			b.avancer(Reglages.RENAISSANCE.delaiDemande)
			b.demanderRenaissance(joueur)
			expect(profil(b, joueur).renaissances).to.equal(1)
		end)

		essai("les pièces en vol sont perdues", function(b)
			local joueur = arrive(b)
			toutAcheter(b, joueur)
			b.avancer(5)
			b.demanderRenaissance(joueur)
			b.avancer(b.charger("src/partage/Regles.luau").dureeTrajet("presse_boulons"))
			expect(profil(b, joueur).argent).to.equal(0)
		end)

		essai("ignorée tant que le profil n'est pas chargé", function(b)
			local joueur = b.rejoindre(1)
			b.demanderRenaissance(joueur)
			expect(#b.recus("Message", joueur)).to.equal(0)
		end)
	end)
end
