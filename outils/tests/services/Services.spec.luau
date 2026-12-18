-- Services du serveur sur le faux Roblox (BancServeur) : hors de tests/, car TestEZ, dans Roblox, ne peut pas remplacer
-- Players, le DataStore et l'horloge.
return function()
	local Banc = banc -- fourni par lancer-specs
	local Reglages = require("src/partage/Reglages.luau")
	local Regles = require("src/partage/Regles.luau")
	local Disposition = require("src/partage/Disposition.luau")
	local ProgressionCombat = require("src/partage/ProgressionCombat.luau")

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

	local function dernier(b, nom, joueur)
		local recus = b.recus(nom, joueur)
		return recus[#recus]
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
			expect(b.boutons[1].portail.Parent).to.be.ok() -- premier de sa chaîne : visible dès le départ
			expect(b.boutons[1].mur_gauche.Parent).never.to.be.ok()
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
			expect(profil(b, suivant).collecteur).to.equal(0)
			b.avancer(1)
			expect(profil(b, suivant).collecteur).to.equal(1)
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

		essai("périodique : le collecteur est sauvegardé", function(b)
			local joueur = arrive(b)
			b.avancer(400)
			b.Heartbeat:Fire() -- la boucle de ProfileStore
			b.avancer(1)
			expect(profil(b, joueur)).to.be.ok()
			expect(b.base.Joueur_1.Data.collecteur > 0).to.equal(true)
		end)

		essai("à la fermeture du serveur, tout est rendu", function(b)
			local joueur = arrive(b)
			b.avancer(100)
			b.fermer()
			expect(joueur.renvoi).to.be.ok()
			expect(profil(b, joueur)).never.to.be.ok()
			expect(b.base.Joueur_1.MetaData.ActiveSession).never.to.be.ok()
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

		essai("garde ses décors, et peut tout finir jusqu'au bouton de l'étage 1", function(b)
			local joueur = arrive(b)
			expect(joueur.renvoi).never.to.be.ok()
			for _, id in { "portail", "mur_gauche" } do
				expect(profil(b, joueur).achats[id]).to.equal(true)
				expect(b.batiments[1][id].Parent).to.be.ok()
				expect(b.boutons[1][id].Parent).never.to.be.ok()
			end
			expect(b.boutons[1].polissage.Parent).to.be.ok()
			expect(b.boutons[1].mur_droit.Parent).to.be.ok() -- suit le mur gauche, seul
			expect(b.boutons[1].mur_fond.Parent).never.to.be.ok()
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
			b.avancer(0)
			expect(b.boutons[1].etage_1.Parent).to.be.ok()
		end, { base = { Joueur_1 = avant } })
	end)

	describe("Absence", function()
		essai("ne rapporte rien : argent inchangé, ancien champ dernierDepart laissé tel quel", function(b)
			b.base.Joueur_1.Data.dernierDepart = b.maintenant() - 3600
			local ancien = b.base.Joueur_1.Data.dernierDepart
			local joueur = arrive(b)
			expect(profil(b, joueur).argent).to.equal(100)
			b.partir(joueur)
			b.avancer(1)
			expect(b.base.Joueur_1.Data.dernierDepart).to.equal(ancien)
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

	describe("Collecteur", function()
		-- Joueur chargé, debout près de son usine, après une première vente : son collecteur n'est pas vide.
		local function avecVente(b, id)
			local joueur = arrive(b, id)
			local racine = b.apparaitre(joueur, Vector3.new(0, 3, 0))
			b.avancer(15)
			expect(profil(b, joueur).collecteur > 0).to.equal(true)
			return joueur, racine
		end

		essai(
			"le propriétaire sur la plaque vide tout le collecteur dans son compte, état envoyé tout de suite",
			function(b)
				local joueur, racine = avecVente(b)
				local montant = profil(b, joueur).collecteur
				local envois = #b.recus("EtatJoueur", joueur)
				b.toucher(racine, b.plaques[1])
				b.avancer(0)
				expect(profil(b, joueur).argent).to.equal(montant)
				expect(profil(b, joueur).collecteur).to.equal(0)
				expect(#b.recus("EtatJoueur", joueur)).to.equal(envois + 1)
				local etat = dernier(b, "EtatJoueur", joueur)[3]
				expect(etat.argent).to.equal(montant)
				expect(etat.collecteur).to.equal(0)
			end
		)

		essai("un autre joueur sur la plaque ne prend rien et ne vide rien", function(b)
			local joueur = avecVente(b)
			local voisin, racineVoisin = avecVente(b, 2)
			local montant = profil(b, joueur).collecteur
			b.toucher(racineVoisin, b.plaques[1])
			b.avancer(0)
			expect(profil(b, joueur).collecteur >= montant).to.equal(true)
			expect(profil(b, joueur).argent).to.equal(0)
			expect(profil(b, voisin).argent).to.equal(0)
			expect(profil(b, voisin).collecteur > 0).to.equal(true) -- son propre collecteur reste aussi
		end)

		essai("refuse un contact de loin, d'un mort ou d'un objet", function(b)
			local joueur, racine = avecVente(b)
			local plaque = b.plaques[1]
			racine.Position = plaque.Position + Vector3.new(30, 0, 0)
			plaque.Touched:Fire(racine)
			plaque.Touched:Fire(b.instance("Part", "caillou", b.Workspace))
			b.avancer(0)
			joueur.Character.Humanoid.Health = 0
			b.toucher(racine, plaque)
			b.avancer(0)
			expect(profil(b, joueur).argent).to.equal(0)
			expect(profil(b, joueur).collecteur > 0).to.equal(true)
		end)

		essai("anti-rebond : un second contact trop rapproché ne vide rien", function(b)
			local joueur, racine = avecVente(b)
			b.toucher(racine, b.plaques[1])
			b.avancer(0)
			local argent = profil(b, joueur).argent
			profil(b, joueur).collecteur = 50
			b.toucher(racine, b.plaques[1])
			b.avancer(0)
			expect(profil(b, joueur).collecteur).to.equal(50)
			b.avancer(Reglages.COLLECTEUR.antiRebond)
			local collecteur = profil(b, joueur).collecteur
			b.toucher(racine, b.plaques[1])
			b.avancer(0)
			expect(profil(b, joueur).argent).to.equal(argent + collecteur)
			expect(profil(b, joueur).collecteur).to.equal(0)
		end)

		essai("rester immobile sur la plaque vide aussi les ventes suivantes, sans nouveau contact", function(b)
			local joueur, racine = avecVente(b)
			b.toucher(racine, b.plaques[1])
			b.avancer(0)
			local premier = profil(b, joueur).argent
			expect(premier > 0).to.equal(true)
			b.avancer(Reglages.COLLECTEUR.antiRebond) -- laisse l'anti-rebond retomber, le joueur ne bouge pas
			profil(b, joueur).collecteur = 40
			b.avancer(Reglages.COLLECTEUR.sondage * 2)
			expect(profil(b, joueur).collecteur < 40).to.equal(true) -- les 40 sont partis (une vente neuve a pu s'ajouter)
			expect(profil(b, joueur).argent >= premier + 40).to.equal(true)
			local avant = profil(b, joueur).argent
			b.avancer(20) -- les vraies ventes qui arrivent ensuite sont vidées elles aussi
			expect(profil(b, joueur).argent > avant).to.equal(true)
		end)

		essai("loin de la plaque, mort, ou propriétaire d'une autre parcelle : le sondage ne vide rien", function(b)
			local joueur, racine = avecVente(b)
			local voisin, racineVoisin = avecVente(b, 2)
			racine.Position = b.plaques[1].Position + Vector3.new(0, 3, 12) -- hors de la plaque (5,6 x 4,4)
			racineVoisin.Position = b.plaques[1].Position + Vector3.new(0, 3, 0) -- sur la plaque d'un autre
			b.avancer(Reglages.COLLECTEUR.sondage * 3)
			expect(profil(b, joueur).argent).to.equal(0)
			expect(profil(b, voisin).argent).to.equal(0)
			racine.Position = b.plaques[1].Position + Vector3.new(0, 3, 0)
			joueur.Character.Humanoid.Health = 0
			b.avancer(Reglages.COLLECTEUR.sondage * 3)
			expect(profil(b, joueur).argent).to.equal(0)
			expect(profil(b, joueur).collecteur > 0).to.equal(true)
		end)

		essai("un contact arrivé après le départ du joueur ne fait rien", function(b)
			local joueur, racine = avecVente(b)
			b.partir(joueur)
			b.avancer(1)
			b.plaques[1].Touched:Fire(racine)
			b.avancer(Reglages.COLLECTEUR.sondage * 2)
			expect(b.base.Joueur_1.Data.argent).to.equal(0)
			expect(b.base.Joueur_1.Data.collecteur > 0).to.equal(true)
		end)

		essai("un contact tombé en même temps que le départ ne fait rien non plus", function(b)
			local joueur, racine = avecVente(b)
			b.plaques[1].Touched:Fire(racine) -- le contact attend le prochain traitement...
			b.partir(joueur) -- ...le joueur part avant
			b.avancer(1)
			expect(b.base.Joueur_1.Data.argent).to.equal(0)
			expect(b.base.Joueur_1.Data.collecteur > 0).to.equal(true)
		end)

		essai("une plaque taguée hors d'une parcelle est ignorée, avec un avertissement", function(b)
			local joueur, racine = avecVente(b)
			local hors = b.instance("Part", "Plaque", b.Workspace)
			hors.Position = racine.Position - Vector3.new(0, 3, 0)
			b.taguer(hors, Disposition.TAGS.plaqueCollecteur)
			b.avancer(0)
			expect(#b.avertissements).to.equal(1)
			expect(string.find(b.avertissements[1], "hors d'une parcelle", 1, true)).to.be.ok()
			b.toucher(racine, hors)
			b.avancer(Reglages.COLLECTEUR.sondage * 2)
			expect(profil(b, joueur).argent).to.equal(0)
			expect(profil(b, joueur).collecteur > 0).to.equal(true)
		end)

		essai("l'anti-rebond ne s'arme pas sur un collecteur vide", function(b)
			local joueur = arrive(b)
			local racine = b.apparaitre(joueur, Vector3.new(0, 3, 0))
			expect(profil(b, joueur).collecteur).to.equal(0)
			b.toucher(racine, b.plaques[1])
			b.avancer(0)
			profil(b, joueur).collecteur = 50 -- une vente tombe tout de suite après un contact à vide
			b.toucher(racine, b.plaques[1])
			b.avancer(0)
			expect(profil(b, joueur).argent).to.equal(50)
			expect(profil(b, joueur).collecteur).to.equal(0)
		end)

		essai("ne laisse rien acheter avant d'avoir vidé le collecteur", function(b)
			local joueur, racine = avecVente(b)
			profil(b, joueur).collecteur = 1e6
			b.toucher(racine, b.boutons[1].presse_engrenages)
			b.avancer(0)
			expect(profil(b, joueur).achats.presse_engrenages).never.to.be.ok()
			b.toucher(racine, b.plaques[1])
			b.avancer(0)
			b.toucher(racine, b.boutons[1].presse_engrenages)
			b.avancer(0)
			expect(profil(b, joueur).achats.presse_engrenages).to.equal(true)
		end)

		essai("quitter puis revenir rend le collecteur avec le même montant", function(b)
			local joueur = avecVente(b)
			profil(b, joueur).collecteur = 1234.5
			b.partir(joueur)
			b.avancer(1)
			expect(b.base.Joueur_1.Data.collecteur).to.equal(1234.5)
			local retour = arrive(b)
			expect(profil(b, retour).collecteur).to.equal(1234.5)
			expect(b.recus("EtatJoueur", retour)[1][3].collecteur).to.equal(1234.5)
		end)

		it("sans modèle Collecteur : aucune erreur, puis la plaque posée plus tard marche", function()
			local b = Banc.nouveau({ sansCollecteur = true })
			local joueur, racine = avecVente(b)
			expect(#b.avertissements).to.equal(0)
			b.poserCollecteur(1)
			b.avancer(0)
			b.toucher(racine, b.plaques[1])
			b.avancer(0)
			expect(profil(b, joueur).argent > 0).to.equal(true)
			expect(profil(b, joueur).collecteur).to.equal(0)
			expect(b.erreurs[1]).never.to.be.ok()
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
			expect(profil(b, joueur).collecteur).to.equal(0)
			b.avancer(0.8)
			expect(profil(b, joueur).collecteur).to.equal(1)
			expect(profil(b, joueur).argent).to.equal(0) -- la vente va au collecteur, pas au compte
			expect(dernier(b, "EtatJoueur", joueur)[3].collecteur).to.equal(1)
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
			expect(profil(b, voisin).collecteur > 0).to.equal(true)
			expect(#b.avertissements).to.equal(1)
			profil(b, joueur).achats = achats
			b.avancer(60) -- la production reprend d'elle-même et rattrape : ni perte, ni double paiement
			expect(profil(b, joueur).collecteur).to.equal(profil(b, voisin).collecteur)
			expect(#b.avertissements).to.equal(1)
		end)
	end)

	describe("Étages", function()
		-- Joueur chargé, tout le bas acheté, assez riche pour l'étage, debout près de son usine.
		local function pretPourEtage(b)
			local joueur = arrive(b)
			local racine = b.apparaitre(joueur, Vector3.new(0, 3, 0))
			toutAcheter(b, joueur)
			profil(b, joueur).argent = Reglages.ETAGES[1].prix
			return joueur, racine
		end

		essai("le bouton « Étage 1 » n'apparaît qu'une fois tout le bas acheté", function(b)
			local joueur = arrive(b)
			expect(b.boutons[1].etage_1.Parent).never.to.be.ok()
			toutAcheter(b, joueur)
			profil(b, joueur).achats.statue_robot = nil
			local racine = b.apparaitre(joueur, Vector3.new(0, 3, 0))
			profil(b, joueur).argent = Reglages.PAR_ID.statue_robot.prix
			b.toucher(racine, b.boutons[1].statue_robot)
			b.avancer(0)
			expect(b.boutons[1].etage_1.Parent).to.be.ok()
			expect(b.etages[1][1].Parent).never.to.be.ok()
		end)

		essai("l'acheter montre l'étage et sa première machine ; le bas continue de produire", function(b)
			local joueur, racine = pretPourEtage(b)
			b.toucher(racine, b.boutons[1].etage_1)
			b.avancer(0)
			expect(profil(b, joueur).etages).to.equal(1)
			expect(profil(b, joueur).argent < Reglages.ETAGES[1].prix).to.equal(true)
			expect(b.etages[1][1].Parent).to.be.ok()
			expect(b.boutons[1].etage_1.Parent).never.to.be.ok()
			expect(b.boutons[1].atelier_drones.Parent).to.be.ok()
			expect(b.boutons[1].circuits_dores.Parent).to.be.ok() -- premier de sa chaîne, comme la première machine
			expect(b.boutons[1].atelier_androides.Parent).never.to.be.ok()
			expect(b.batiments[1].chaine_robots.Parent).to.be.ok()
			expect(dernier(b, "EtatJoueur", joueur)[3].etages).to.equal(1)
			local collecteur = profil(b, joueur).collecteur
			b.avancer(20) -- plus long qu'un trajet complet
			expect(profil(b, joueur).collecteur > collecteur).to.equal(true)
		end)

		essai("ses machines s'achètent comme en bas, et leurs robots naissent pour tous", function(b)
			local joueur, racine = pretPourEtage(b)
			profil(b, joueur).etages = 1
			profil(b, joueur).argent = 1e12
			b.toucher(racine, b.boutons[1].atelier_drones)
			b.avancer(0)
			expect(profil(b, joueur).achats.atelier_drones).to.equal(true)
			expect(b.batiments[1].atelier_drones.Parent).to.be.ok()
			expect(b.boutons[1].circuits_dores.Parent).to.be.ok()
			b.avancer(3)
			local drones = 0
			for _, naissance in b.recus("NaissancePiece", "tous") do
				if naissance[4] == "atelier_drones" then
					drones += 1
				end
			end
			expect(drones > 0).to.equal(true)
		end)

		essai("étages et achats d'étage sont sauvegardés : revenir rend l'immeuble tel qu'il était", function(b)
			local joueur = arrive(b)
			toutAcheter(b, joueur)
			profil(b, joueur).etages = 1
			profil(b, joueur).achats.atelier_drones = true
			b.partir(joueur)
			b.avancer(1)
			expect(b.base.Joueur_1.Data.etages).to.equal(1)
			expect(b.base.Joueur_1.Data.version).to.equal(Reglages.DONNEES.version)
			local retour = arrive(b)
			expect(profil(b, retour).etages).to.equal(1)
			expect(b.etages[1][1].Parent).to.be.ok()
			expect(b.batiments[1].atelier_drones.Parent).to.be.ok()
			expect(b.boutons[1].circuits_dores.Parent).to.be.ok()
		end)

		essai("la trappe bouche le trou de la cage tant que l'ascenseur n'est pas acheté", function(b)
			local joueur = arrive(b)
			toutAcheter(b, joueur)
			for n = 1, 2 do
				for _, achat in Reglages.ETAGES[n].achats do
					if achat.id ~= "ascenseur" and achat.id ~= "mur_droit_etage_2" then
						profil(b, joueur).achats[achat.id] = true
					end
				end
			end
			profil(b, joueur).etages = 2
			b.partir(joueur)
			b.avancer(1)
			local retour = arrive(b)
			local trappe = b.trappes[1][1]
			expect(trappe.Parent).to.equal(b.etages[1][1])
			expect(b.boutons[1].ascenseur.Parent).to.be.ok()
			profil(b, retour).achats.ascenseur = true
			b.partir(retour)
			b.avancer(1)
			arrive(b)
			expect(trappe.Parent).never.to.be.ok()
			expect(b.trappes[1][2].Parent).never.to.be.ok()
		end)

		essai("le tableau des scores montre étages et étape de combat", function(b)
			local joueur, racine = pretPourEtage(b)
			local scores = joueur.leaderstats
			expect(scores["Étages"].Value).to.equal(0)
			expect(scores["Étape"].Value).to.equal(0)
			b.toucher(racine, b.boutons[1].etage_1)
			b.avancer(0)
			expect(scores["Étages"].Value).to.equal(1)
		end)

		essai("absent de la carte : signalé une fois, ni montré ni achetable, le reste marche", function(b)
			local joueur = arrive(b)
			toutAcheter(b, joueur)
			profil(b, joueur).argent = 1e12
			b.avancer(5)
			expect(#b.avertissements).to.equal(#Disposition.ETAGES) -- un par étage
			expect(string.find(b.avertissements[1], "étage 1", 1, true)).to.be.ok()
			expect(b.boutons[1].etage_1).never.to.be.ok()
			expect(joueur.renvoi).never.to.be.ok()
		end, { sansEtages = true })
	end)

	describe("Combats", function()
		local COMBAT = Reglages.COMBAT
		-- Joueur chargé (presse à boulons, à engrenages et atelier de câbles débloqués), avec son personnage.
		local function combattant(b, niveau)
			local joueur = arrive(b)
			local racine = b.apparaitre(joueur, Vector3.new(0, 3, 0))
			local p = profil(b, joueur)
			p.achats.presse_engrenages, p.achats.atelier_cables = true, true
			if niveau then
				for _, r in { "presse_boulons", "presse_engrenages", "atelier_cables" } do
					p.combat.robots[r] = { niveau = niveau, xp = 0, rangs = { base = 0, speciale = 0, passive = 0 } }
				end
			end
			return joueur, racine
		end
		local EQUIPE = { "presse_boulons", "presse_engrenages", "atelier_cables" }
		local TRIBUNE = Vector3.new(-250, 209, 370)
		local PARCELLE = Vector3.new(-108, 3.5, 40)

		local function evenements(b, joueur)
			local liste = {}
			for _, envoi in b.recus("EvenementCombat", joueur) do
				table.insert(liste, envoi[3])
			end
			return liste
		end

		local function dernierEvenement(b, joueur)
			local liste = evenements(b, joueur)
			return liste[#liste]
		end

		-- Ennemis vivants d'après les événements reçus (ce que voit le client).
		local function ennemisVivants(b, joueur)
			local vie = {}
			for _, ev in evenements(b, joueur) do
				if ev.genre == "debut" then
					for _, c in ev.combattants do
						vie[c.id] = c.vie
					end
				elseif ev.resultats then
					for _, r in ev.resultats do
						vie[r.cible] = r.vie
					end
				end
			end
			local liste = {}
			for _, id in { "E1", "E2", "E3" } do
				if (vie[id] or 0) > 0 then
					table.insert(liste, id)
				end
			end
			return liste
		end

		-- Joue « base » à chaque tour du joueur (sur un ennemi vivant, un autre à chaque essai refusé) jusqu'à la fin.
		local function jouerJusquAuBout(b, joueur)
			local essai = 0
			for _ = 1, 3000 do
				local ev = dernierEvenement(b, joueur)
				if ev.genre == "fin" then
					return ev
				end
				if ev.genre == "tour" and ev.choix then
					local vivants = ennemisVivants(b, joueur)
					essai += 1
					b.envoyer(joueur, "ChoisirCapacite", "base", vivants[essai % #vivants + 1])
				end
				b.avancer(COMBAT.delaiDemande)
			end
			error("le combat ne finit pas")
		end

		essai(
			"une victoire : tribune, tour par tour, gains crédités après « fin », on reste dans l'arène",
			function(b)
				local joueur, racine = combattant(b, 10)
				local argent = profil(b, joueur).argent
				b.envoyer(joueur, "LancerEtape", EQUIPE, 1)
				local debut = dernierEvenement(b, joueur)
				expect(debut.genre).to.equal("debut")
				expect(debut.etape).to.equal(1)
				expect(#debut.combattants).to.equal(3 + #COMBAT.etapes[1].ennemis)
				expect((racine.Position - TRIBUNE).Magnitude < 0.01).to.equal(true)
				local fin = jouerJusquAuBout(b, joueur)
				expect(fin.victoire).to.equal(true)
				expect(fin.abandon).to.equal(false)
				expect(fin.gains.premiere).to.equal(true)
				expect(fin.etapeSuivante).to.equal(2)
				local p = profil(b, joueur)
				expect(p.combat.etapeMax).to.equal(1)
				expect(p.combat.pieces).to.equal(fin.gains.pieces)
				expect(p.argent >= argent + fin.gains.argent).to.equal(true)
				expect(dernier(b, "EtatJoueur", joueur)[3].combat.etapeMax).to.equal(1)
				expect(joueur.leaderstats["Étape"].Value).to.equal(1)
				-- pas de téléportation forcée
				b.avancer(10)
				expect((racine.Position - TRIBUNE).Magnitude < 0.01).to.equal(true)
				-- « Combat suivant » : l'étape 2, sans repasser par la parcelle
				b.envoyer(joueur, "LancerEtape", EQUIPE, 2)
				expect(dernierEvenement(b, joueur).genre).to.equal("debut")
				expect(dernierEvenement(b, joueur).etape).to.equal(2)
			end
		)

		essai("le serveur joue les ennemis et attend le choix du joueur", function(b)
			local joueur = combattant(b)
			b.envoyer(joueur, "LancerEtape", EQUIPE, 1)
			-- Les robots du joueur jouent leur base ; les ennemis jouent seuls entre-temps.
			local choix = 0
			for _ = 1, 100 do
				local ev = dernierEvenement(b, joueur)
				if ev.genre == "tour" and ev.choix then
					choix += 1
					if choix > 3 then
						break
					end
					b.envoyer(joueur, "ChoisirCapacite", "base", ennemisVivants(b, joueur)[1])
				end
				b.avancer(COMBAT.delaiDemande)
			end
			local ev = dernierEvenement(b, joueur)
			expect(ev.genre).to.equal("tour")
			expect(ev.choix).to.equal(true)
			local nombre = #evenements(b, joueur)
			b.avancer(60) -- aucune limite de temps : il attend
			expect(#evenements(b, joueur)).to.equal(nombre)
			local actions = 0
			for _, e in evenements(b, joueur) do
				if e.genre == "action" and string.sub(e.acteur, 1, 1) == "E" then
					actions += 1
				end
			end
			expect(actions > 0).to.equal(true)
		end)

		essai("ignore les choix invalides : pas son tour, mauvais type, cible détruite ou du mauvais camp", function(b)
			local joueur = combattant(b)
			b.envoyer(joueur, "ChoisirCapacite", "base", "E1") -- pas de combat
			b.envoyer(joueur, "LancerEtape", EQUIPE, 1)
			b.envoyer(joueur, "ChoisirCapacite", "base", "E1") -- pas encore son tour (présentation)
			expect(dernierEvenement(b, joueur).genre).to.equal("debut")
			for _ = 1, 40 do
				local ev = dernierEvenement(b, joueur)
				if ev.genre == "tour" and ev.choix then
					break
				end
				b.avancer(0.1)
			end
			local nombre = #evenements(b, joueur)
			for _, demande in
				{
					{ "passive", "E1" },
					{ 12, "E1" },
					{ "base", "J1" },
					{ "base", "E9" },
					{ "base", {} },
					{ "base", nil },
					{ {}, {} },
				}
			do
				b.avancer(COMBAT.delaiDemande)
				b.envoyer(joueur, "ChoisirCapacite", demande[1], demande[2])
			end
			expect(#evenements(b, joueur)).to.equal(nombre)
			b.avancer(COMBAT.delaiDemande)
			b.envoyer(joueur, "ChoisirCapacite", "base", ennemisVivants(b, joueur)[1])
			expect(dernierEvenement(b, joueur).genre).to.equal("action")
			expect(#b.recus("Message", joueur)).to.equal(0)
		end)

		essai("une spéciale en recharge est refusée", function(b)
			local joueur = combattant(b)
			profil(b, joueur).combat.robots.presse_boulons =
				{ niveau = 1, xp = 0, rangs = { base = 0, speciale = 0, passive = 0 } }
			b.envoyer(joueur, "LancerEtape", EQUIPE, 1)
			local function tourDe(id)
				for _ = 1, 400 do
					local ev = dernierEvenement(b, joueur)
					if ev.genre == "tour" and ev.choix and ev.acteur == id then
						return true
					elseif ev.genre == "tour" and ev.choix then
						b.envoyer(joueur, "ChoisirCapacite", "base", ennemisVivants(b, joueur)[1])
					elseif ev.genre == "fin" then
						return false
					end
					b.avancer(COMBAT.delaiDemande)
				end
				return false
			end
			expect(tourDe("J1")).to.equal(true)
			b.envoyer(joueur, "ChoisirCapacite", "speciale", ennemisVivants(b, joueur)[1])
			expect(dernierEvenement(b, joueur).capacite).to.equal("speciale")
			b.avancer(COMBAT.delaiDemande)
			if tourDe("J1") then
				local nombre = #evenements(b, joueur)
				b.envoyer(joueur, "ChoisirCapacite", "speciale", ennemisVivants(b, joueur)[1])
				expect(#evenements(b, joueur)).to.equal(nombre)
			end
		end)

		essai("un seul combat à la fois, et pas plus d'une demande par délai", function(b)
			local joueur = combattant(b, 10)
			b.envoyer(joueur, "LancerEtape", EQUIPE, 1)
			b.envoyer(joueur, "LancerEtape", EQUIPE, 1) -- trop tôt : ignorée
			expect(#b.recus("Message", joueur)).to.equal(0)
			b.avancer(COMBAT.delaiDemande)
			b.envoyer(joueur, "LancerEtape", EQUIPE, 1)
			expect(dernier(b, "Message", joueur)[3]).to.equal("Un combat est déjà en cours.")
			local debuts = 0
			for _, ev in evenements(b, joueur) do
				if ev.genre == "debut" then
					debuts += 1
				end
			end
			expect(debuts).to.equal(1)
		end)

		essai("refuse un robot jamais acheté, une étape verrouillée, un chapitre fermé : un message", function(b)
			local joueur = combattant(b)
			b.envoyer(joueur, "LancerEtape", { "presse_boulons", "presse_engrenages", "chaine_robots" }, 1)
			b.avancer(COMBAT.delaiDemande)
			b.envoyer(joueur, "LancerEtape", EQUIPE, 2)
			b.avancer(COMBAT.delaiDemande)
			profil(b, joueur).combat.etapeMax = 10
			b.envoyer(joueur, "LancerEtape", EQUIPE, 11)
			expect(#evenements(b, joueur)).to.equal(0)
			expect(#b.recus("Message", joueur)).to.equal(3)
		end)

		essai("ignore sans erreur les demandes absurdes", function(b)
			local joueur = combattant(b)
			local enorme = {}
			for i = 1, 1000 do
				enorme[i] = "presse_boulons"
			end
			for _, demande in
				{
					{},
					{ "abc", 1 },
					{ EQUIPE, "1" },
					{ EQUIPE, 0 / 0 },
					{ EQUIPE, math.huge },
					{ EQUIPE, -1 },
					{ EQUIPE, 1.5 },
					{ EQUIPE, 99 },
					{ { "presse_boulons", "presse_engrenages" }, 1 },
					{ { "presse_boulons", "presse_boulons", "atelier_cables" }, 1 },
					{ { a = "presse_boulons", b = "presse_engrenages", c = "atelier_cables" }, 1 },
					{ { 1, 2, 3 }, 1 },
					{ enorme, 1 },
				}
			do
				b.envoyer(joueur, "LancerEtape", table.unpack(demande))
				b.avancer(COMBAT.delaiDemande)
			end
			for _, demande in
				{ { 12, "base" }, { nil, nil }, { "inconnu", "base" }, { "presse_boulons", "x" }, { {}, {} } }
			do
				b.envoyer(joueur, "AmeliorerCapacite", demande[1], demande[2])
				b.avancer(COMBAT.delaiDemande)
			end
			for _, valeur in { "oui", 2, {}, nil } do
				b.envoyer(joueur, "VitesseCombat", valeur)
				b.envoyer(joueur, "ChoisirCapacite", valeur, valeur)
				b.avancer(COMBAT.delaiDemande)
			end
			expect(#evenements(b, joueur)).to.equal(0)
			expect(#b.recus("Message", joueur)).to.equal(0)
			expect(profil(b, joueur).combat.pieces).to.equal(0)
		end)

		essai("ignore les demandes d'un joueur pas encore chargé", function(b)
			local joueur = b.rejoindre(1)
			b.envoyer(joueur, "LancerEtape", EQUIPE, 1)
			b.envoyer(joueur, "AmeliorerCapacite", "presse_boulons", "base")
			b.envoyer(joueur, "QuitterCombat")
			expect(#evenements(b, joueur)).to.equal(0)
			expect(#b.recus("Message", joueur)).to.equal(0)
		end)

		essai("vitesse x2 : les animations attendues sont deux fois plus courtes", function(b)
			local joueur = combattant(b)
			b.envoyer(joueur, "VitesseCombat", true)
			b.envoyer(joueur, "LancerEtape", EQUIPE, 1)
			expect(dernierEvenement(b, joueur).vitesse).to.equal(2)
			b.avancer(COMBAT.dureeDebut)
			for _, ev in evenements(b, joueur) do
				if ev.genre == "action" then
					expect(ev.duree).to.equal(COMBAT.dureeAction / 2)
				end
			end
			b.avancer(COMBAT.delaiDemande)
			b.envoyer(joueur, "VitesseCombat", false)
			expect(dernierEvenement(b, joueur).genre).to.equal("vitesse")
			expect(dernierEvenement(b, joueur).vitesse).to.equal(1)
		end)

		essai(
			"« Retour à l'usine » : le combat est abandonné sans gain, le joueur revient sur sa parcelle",
			function(b)
				local joueur, racine = combattant(b)
				b.envoyer(joueur, "LancerEtape", EQUIPE, 1)
				b.avancer(3)
				b.envoyer(joueur, "QuitterCombat")
				local fin = dernierEvenement(b, joueur)
				expect(fin.genre).to.equal("fin")
				expect(fin.abandon).to.equal(true)
				expect(fin.victoire).to.equal(false)
				expect(profil(b, joueur).combat.etapeMax).to.equal(0)
				expect(profil(b, joueur).combat.pieces).to.equal(0)
				b.avancer(1)
				expect((racine.Position - PARCELLE).Magnitude < 0.01).to.equal(true)
				local nombre = #evenements(b, joueur)
				b.avancer(30) -- plus rien n'arrive de ce combat
				expect(#evenements(b, joueur)).to.equal(nombre)
			end
		)

		essai(
			"« Retour à l'usine » n'est jamais refusé pour cause de délai : on peut quitter aussitôt",
			function(b)
				local joueur = combattant(b)
				b.envoyer(joueur, "QuitterCombat") -- sans combat : ne fait rien
				b.envoyer(joueur, "LancerEtape", EQUIPE, 1)
				b.envoyer(joueur, "QuitterCombat") -- tout de suite après : doit abandonner le combat
				local fin = dernierEvenement(b, joueur)
				expect(fin.genre).to.equal("fin")
				expect(fin.abandon).to.equal(true)
			end
		)

		essai(
			"améliorer : pièces débitées, rang + 1 ; trop pauvre, rang max ou verrouillé : un message",
			function(b)
				local joueur = combattant(b)
				local combat = profil(b, joueur).combat
				local cout = ProgressionCombat.coutAmelioration(0)
				combat.pieces = cout
				b.envoyer(joueur, "AmeliorerCapacite", "presse_boulons", "speciale")
				expect(combat.robots.presse_boulons.rangs.speciale).to.equal(1)
				expect(combat.pieces).to.equal(0)
				expect(dernier(b, "EtatJoueur", joueur)[3].combat.robots.presse_boulons.rangs.speciale).to.equal(1)
				b.envoyer(joueur, "AmeliorerCapacite", "presse_boulons", "speciale") -- trop tôt : ignorée
				expect(#b.recus("Message", joueur)).to.equal(0)
				b.avancer(COMBAT.delaiDemande)
				b.envoyer(joueur, "AmeliorerCapacite", "presse_boulons", "speciale") -- trop pauvre
				b.avancer(COMBAT.delaiDemande)
				b.envoyer(joueur, "AmeliorerCapacite", "chaine_robots", "base") -- verrouillé
				b.avancer(COMBAT.delaiDemande)
				combat.pieces = 1e9
				combat.robots.presse_boulons.rangs.base = COMBAT.amelioration.rangMax
				b.envoyer(joueur, "AmeliorerCapacite", "presse_boulons", "base") -- rang max
				expect(#b.recus("Message", joueur)).to.equal(3)
				expect(combat.pieces).to.equal(1e9)
			end
		)

		essai("étape gagnée, XP, pièces et rangs sont sauvegardés", function(b)
			local joueur = combattant(b, 10)
			b.envoyer(joueur, "LancerEtape", EQUIPE, 1)
			jouerJusquAuBout(b, joueur)
			b.avancer(COMBAT.delaiDemande)
			profil(b, joueur).combat.pieces += ProgressionCombat.coutAmelioration(0)
			b.envoyer(joueur, "AmeliorerCapacite", "presse_boulons", "base")
			local avant = profil(b, joueur).combat
			b.partir(joueur)
			b.avancer(1)
			local apres = profil(b, arrive(b)).combat
			expect(apres.etapeMax).to.equal(1)
			expect(apres.pieces).to.equal(avant.pieces)
			expect(apres.robots.presse_boulons.niveau).to.equal(10)
			expect(apres.robots.presse_boulons.rangs.base).to.equal(1)
		end)

		essai("parti pendant le combat : rien n'est crédité, aucune erreur ensuite", function(b)
			local joueur = combattant(b, 10)
			b.envoyer(joueur, "LancerEtape", EQUIPE, 1)
			b.avancer(3)
			b.partir(joueur)
			b.avancer(120)
			expect(b.base.Joueur_1.Data.combat.etapeMax).to.equal(0)
		end)
	end)

	describe("Argent de test", function()
		local ArgentTest = require("src/partage/ArgentTest.luau")
		local COMPTE = Reglages.TEST.comptes[1]

		local function attendu(b, joueur)
			local p = profil(b, joueur)
			return ArgentTest.montant(p.achats, p.etages, p.argent, p.collecteur)
		end

		essai(
			"Studio : le bouton verse dans le collecteur la somme qui manque, état envoyé tout de suite",
			function(b)
				local joueur = arrive(b)
				expect(dernier(b, "EtatJoueur", joueur)[3].testeur).to.equal(true)
				local avant, montant = profil(b, joueur).collecteur, attendu(b, joueur)
				local envois = #b.recus("EtatJoueur", joueur)
				b.envoyer(joueur, "ArgentTest")
				expect(montant > 0).to.equal(true)
				expect(profil(b, joueur).collecteur).to.equal(avant + montant)
				expect(profil(b, joueur).argent).to.equal(0) -- il faut vider la plaque
				expect(#b.recus("EtatJoueur", joueur)).to.equal(envois + 1)
				expect(dernier(b, "EtatJoueur", joueur)[3].collecteur).to.equal(avant + montant)
			end,
			{ studio = true }
		)

		essai("place de test : tout joueur a le bouton", function(b)
			local joueur = arrive(b, 77)
			expect(dernier(b, "EtatJoueur", joueur)[3].testeur).to.equal(true)
			b.envoyer(joueur, "ArgentTest")
			expect(profil(b, joueur).collecteur > 0).to.equal(true)
		end, { placeId = Reglages.TEST.placeId })

		essai("production : le compte autorisé a le bouton", function(b)
			local joueur = arrive(b, COMPTE)
			expect(dernier(b, "EtatJoueur", joueur)[3].testeur).to.equal(true)
			b.envoyer(joueur, "ArgentTest")
			expect(profil(b, joueur).collecteur > 0).to.equal(true)
		end)

		essai("production : tout autre joueur n'a pas le bouton et son appui est ignoré", function(b)
			local joueur = arrive(b, 77)
			expect(dernier(b, "EtatJoueur", joueur)[3].testeur).to.equal(false)
			local collecteur, envois = profil(b, joueur).collecteur, #b.recus("EtatJoueur", joueur)
			b.envoyer(joueur, "ArgentTest")
			expect(profil(b, joueur).collecteur).to.equal(collecteur)
			expect(profil(b, joueur).argent).to.equal(0)
			expect(#b.recus("EtatJoueur", joueur)).to.equal(envois)
		end)

		essai("un appui trop rapproché est ignoré, le suivant après le délai passe", function(b)
			local joueur = arrive(b)
			b.envoyer(joueur, "ArgentTest")
			profil(b, joueur).collecteur = 0
			b.envoyer(joueur, "ArgentTest")
			expect(profil(b, joueur).collecteur).to.equal(0)
			b.avancer(Reglages.TEST.delaiAppui)
			profil(b, joueur).collecteur = 0
			b.envoyer(joueur, "ArgentTest")
			expect(profil(b, joueur).collecteur > 0).to.equal(true)
		end, { studio = true })

		essai("les arguments du client ne comptent pas : le montant vient du serveur", function(b)
			local joueur = arrive(b)
			local montant, avant = attendu(b, joueur), profil(b, joueur).collecteur
			b.envoyer(joueur, "ArgentTest", 1e300, "x", { collecteur = 5 })
			expect(profil(b, joueur).collecteur).to.equal(avant + montant)
		end, { studio = true })

		essai("un second appui, une fois le collecteur rempli, ne verse rien de plus", function(b)
			local joueur = arrive(b)
			b.envoyer(joueur, "ArgentTest")
			local collecteur = profil(b, joueur).collecteur
			b.avancer(Reglages.TEST.delaiAppui)
			b.envoyer(joueur, "ArgentTest")
			expect(profil(b, joueur).collecteur).to.equal(collecteur)
		end, { studio = true })

		essai("le montant versé est sauvegardé avec le reste du collecteur", function(b)
			local joueur = arrive(b)
			b.envoyer(joueur, "ArgentTest")
			local collecteur = profil(b, joueur).collecteur
			b.fermer()
			expect(b.base.Joueur_1.Data.collecteur).to.equal(collecteur)
		end, { studio = true })

		essai("une fois la plaque vidée, tout le reste s'achète, étages compris", function(b)
			local joueur = arrive(b)
			b.envoyer(joueur, "ArgentTest")
			local Profils, p = b.module("Profils"), profil(b, joueur)
			Profils.vider(p)
			local ordre = {}
			for _, achat in Reglages.ACHATS do
				table.insert(ordre, achat.id)
			end
			for _, etage in Reglages.ETAGES do
				table.insert(ordre, etage.id)
				for _, achat in etage.achats do
					table.insert(ordre, achat.id)
				end
			end
			for _, id in ordre do
				if not p.achats[id] and not (Reglages.ETAGE_PAR_ID[id] and p.etages >= Reglages.ETAGE_PAR_ID[id]) then
					expect(Profils.acheter(p, id, joueur.UserId, joueur.UserId)).never.to.be.ok()
				end
			end
			expect(p.etages).to.equal(#Reglages.ETAGES)
			expect(p.argent >= 0).to.equal(true)
			expect(ArgentTest.montant(p.achats, p.etages, p.argent, p.collecteur)).to.equal(0)
		end, { studio = true })
	end)
end
