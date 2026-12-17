-- Règles du jeu : production, achats, étages.
return function()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local Disposition = require(ReplicatedStorage.Partage.Disposition)
	local Reglages = require(ReplicatedStorage.Partage.Reglages)
	local Regles = require(ReplicatedStorage.Partage.Regles)

	local JOUEUR, AUTRE = 11, 22

	-- Tous les achats du rez-de-chaussée (et des étages jusqu'à `etages`).
	local function tousLesAchats(etages)
		local achats = {}
		for etage = 0, etages or 0 do
			for _, achat in Reglages.catalogue(etage) do
				achats[achat.id] = true
			end
		end
		return achats
	end

	local function compter(t)
		local n = 0
		for _ in t do
			n += 1
		end
		return n
	end

	describe("Parcelle neuve", function()
		it("contient un générateur offert, et lui seul", function()
			local achats = Regles.achatsDeDepart()
			expect(compter(achats)).to.equal(1)
			local id = next(achats)
			expect(Reglages.PAR_ID[id].prix).to.equal(0)
			expect(Reglages.PAR_ID[id].effet.genre).to.equal("generateur")
		end)

		it("produit dès zéro argent", function()
			local profil = Regles.profilNeuf()
			expect(profil.argent).to.equal(0)
			expect(Regles.revenuParSeconde(profil.achats) > 0).to.equal(true)
			expect(profil.etages).to.equal(0)
			expect(profil.combat.niveauMax).to.equal(0)
			expect(profil.combat.pieces).to.equal(0)
			expect(next(profil.combat.ameliorations)).never.to.be.ok()
			expect(profil.renaissances).never.to.be.ok()
		end)

		it("est une table neuve à chaque appel", function()
			Regles.profilNeuf().achats.statue_robot = true
			expect(Regles.profilNeuf().achats.statue_robot).never.to.be.ok()
		end)
	end)

	describe("Valeur d'une pièce", function()
		it("vaut la valeur de base sans améliorateur", function()
			expect(Regles.valeurPiece("presse_engrenages", {})).to.equal(4)
		end)

		it("est multipliée par chaque améliorateur", function()
			expect(Regles.valeurPiece("presse_engrenages", { "polissage", "peinture" })).to.equal(4 * 1.25 * 1.5)
		end)

		it("n'applique un améliorateur qu'une seule fois", function()
			expect(Regles.valeurPiece("presse_engrenages", { "peinture", "peinture", "peinture" })).to.equal(6)
		end)

		it("ne compte que les améliorateurs achetés, dans l'ordre du tapis", function()
			expect(#Regles.ameliorateursTraverses("presse_boulons", Regles.achatsDeDepart())).to.equal(0)
			local traverses =
				Regles.ameliorateursTraverses("presse_boulons", { polissage = true, certification = true })
			expect(#traverses).to.equal(2)
			expect(traverses[1]).to.equal("polissage")
			expect(traverses[2]).to.equal("certification")
		end)

		it("donne une durée de trajet positive à chaque générateur, étages compris", function()
			for _, achat in Reglages.CATALOGUE do
				if achat.effet.genre == "generateur" then
					expect(Regles.dureeTrajet(achat.id) > 0).to.equal(true)
				end
			end
		end)

		it("ne fait passer une pièce d'étage que sous les portes de son étage, et inversement", function()
			local achats = tousLesAchats(1)
			local haut = Regles.ameliorateursTraverses("atelier_drones", achats)
			expect(#haut).to.equal(5)
			for _, id in haut do
				expect(Reglages.ETAGE_DE[id]).to.equal(1)
			end
			for _, id in Regles.ameliorateursTraverses("chaine_robots", achats) do
				expect(Reglages.ETAGE_DE[id]).to.equal(0)
			end
		end)

		it("vend une pièce d'étage à la bouche de la vente de son étage, après le bout de son tapis", function()
			for _, achat in Reglages.ETAGES[1].achats do
				if achat.effet.genre == "generateur" then
					local duree = Regles.dureeTrajet(achat.id)
					local arrive = Disposition.departTapis(achat.id) + Reglages.TAPIS.vitesse * duree
					expect(math.abs(arrive - Disposition.distanceVente(1)) < 1e-9).to.equal(true)
				end
			end
			local jusquAuBout = (Disposition.longueurTapis(1) - Disposition.departTapis("atelier_drones"))
				/ Reglages.TAPIS.vitesse
			expect(Regles.dureeTrajet("atelier_drones") > jusquAuBout).to.equal(true)
			expect(Disposition.distanceVente(1) ~= Disposition.distanceVente()).to.equal(true)
		end)
		it("mène la pièce de son point de départ à la bouche de la vente, à la vitesse du tapis", function()
			for _, achat in Reglages.ACHATS do
				if achat.effet.genre == "generateur" then
					local duree = Regles.dureeTrajet(achat.id)
					local arrive = Disposition.departTapis(achat.id) + Reglages.TAPIS.vitesse * duree
					expect(math.abs(arrive - Disposition.distanceVente()) < 1e-9).to.equal(true)
				end
			end
		end)

		it("vend après le bout du tapis, pas au bout : le point de vente est la bouche de la vente", function()
			local depart = Disposition.departTapis("presse_boulons")
			local jusquAuBout = (Disposition.longueurTapis() - depart) / Reglages.TAPIS.vitesse
			expect(Regles.dureeTrajet("presse_boulons") > jusquAuBout).to.equal(true)
		end)

		it(
			"vend les deux robots de générateurs face à face à des dates distinctes d'au moins l'espace des robots",
			function()
				-- Face à face : même distanceTapis, départ décalé de 3 studs, donc 0,3 s de moins pour le second.
				local ecart = Regles.dureeTrajet("presse_boulons") - Regles.dureeTrajet("atelier_capteurs")
				expect(ecart ~= 0).to.equal(true)
				expect(Disposition.BATIMENTS.presse_boulons.distanceTapis).to.equal(
					Disposition.BATIMENTS.atelier_capteurs.distanceTapis
				)
				expect(math.abs(ecart) >= 3 / Reglages.TAPIS.vitesse - 1e-9).to.equal(true)
			end
		)
	end)

	describe("Revenu théorique par seconde", function()
		it("additionne valeur / période de chaque générateur", function()
			expect(Regles.revenuParSeconde({ presse_boulons = true, presse_engrenages = true })).to.equal(1 + 2)
		end)

		it("compte les améliorateurs", function()
			expect(Regles.revenuParSeconde({ presse_boulons = true, peinture = true })).to.equal(1 * 1.5)
		end)

		it("additionne le revenu de tous les étages", function()
			local bas = tousLesAchats(0)
			local haut = { atelier_drones = true, circuits_dores = true }
			local tout = tousLesAchats(0)
			for id in haut do
				tout[id] = true
			end
			local attendu = Regles.revenuParSeconde(bas) + Regles.revenuParSeconde(haut)
			expect(math.abs(Regles.revenuParSeconde(tout) - attendu) < 1e-6).to.equal(true)
			expect(Regles.revenuParSeconde(haut)).to.equal(25000 * 1.25 / 2)
		end)

		it("ignore un achat inconnu et un décor", function()
			expect(Regles.revenuParSeconde({ presse_boulons = true, portail = true, disparu = true })).to.equal(1)
		end)

		it("vaut 0 sans générateur", function()
			expect(Regles.revenuParSeconde({ peinture = true })).to.equal(0)
		end)
	end)

	describe("Achat", function()
		local prix = Reglages.PAR_ID.presse_engrenages.prix
		local depart = Regles.achatsDeDepart()

		it("est accepté avec le prix exact", function()
			expect(Regles.refusAchat("presse_engrenages", prix, depart, 0, JOUEUR, JOUEUR)).never.to.be.ok()
		end)

		it("est refusé au joueur trop pauvre", function()
			expect(Regles.refusAchat("presse_engrenages", prix - 0.01, depart, 0, JOUEUR, JOUEUR)).to.equal(
				"trop_pauvre"
			)
		end)

		it("est refusé sur la parcelle d'un autre", function()
			expect(Regles.refusAchat("presse_engrenages", 1e9, depart, 0, JOUEUR, AUTRE)).to.equal("parcelle_etrangere")
		end)

		it("est refusé sur une parcelle libre", function()
			expect(Regles.refusAchat("presse_engrenages", 1e9, depart, 0, JOUEUR, 0)).to.equal("parcelle_etrangere")
			expect(Regles.refusAchat("presse_engrenages", 1e9, depart, 0, 0, 0)).to.equal("parcelle_etrangere")
		end)

		it("est refusé s'il est déjà fait", function()
			local achats = { presse_boulons = true, presse_engrenages = true }
			expect(Regles.refusAchat("presse_engrenages", 1e9, achats, 0, JOUEUR, JOUEUR)).to.equal("deja_achete")
		end)

		it("est refusé s'il manque un prérequis", function()
			expect(Regles.refusAchat("atelier_cables", 1e9, depart, 0, JOUEUR, JOUEUR)).to.equal("prerequis_manquant")
		end)

		it("est refusé si l'identifiant est inconnu ou d'un mauvais type", function()
			expect(Regles.refusAchat("inconnu", 1e9, depart, 0, JOUEUR, JOUEUR)).to.equal("inconnu")
			expect(Regles.refusAchat(12, 1e9, depart, 0, JOUEUR, JOUEUR)).to.equal("inconnu")
			expect(Regles.refusAchat(nil, 1e9, depart, 0, JOUEUR, JOUEUR)).to.equal("inconnu")
		end)

		it("est refusé si l'argent n'est pas un nombre valable", function()
			expect(Regles.refusAchat("presse_engrenages", 0 / 0, depart, 0, JOUEUR, JOUEUR)).to.equal("trop_pauvre")
		end)
	end)

	describe("Bouton", function()
		it("se montre quand les prérequis sont faits et l'achat pas encore", function()
			local depart = Regles.achatsDeDepart()
			expect(Regles.boutonVisible("presse_engrenages", depart, 0)).to.equal(true)
			expect(Regles.boutonVisible("atelier_cables", depart, 0)).to.equal(false)
			expect(Regles.boutonVisible("presse_boulons", {}, 0)).to.equal(false)
			expect(Regles.boutonVisible("presse_engrenages", tousLesAchats(), 0)).to.equal(false)
		end)
	end)

	describe("Étages", function()
		local PRIX = Reglages.ETAGES[1].prix

		it("le bouton « Étage 1 » apparaît quand tout le rez-de-chaussée est acheté, pas avant", function()
			expect(Regles.boutonVisible("etage_1", tousLesAchats(), 0)).to.equal(true)
			for _, achat in Reglages.ACHATS do
				local achats = tousLesAchats()
				achats[achat.id] = nil
				expect(Regles.boutonVisible("etage_1", achats, 0)).to.equal(false)
			end
			expect(Regles.boutonVisible("etage_1", tousLesAchats(), 1)).to.equal(false) -- déjà acheté
		end)

		it("s'achète au prix de l'étage, une seule fois", function()
			local complet = tousLesAchats()
			expect(Regles.refusAchat("etage_1", PRIX, complet, 0, JOUEUR, JOUEUR)).never.to.be.ok()
			expect(Regles.refusAchat("etage_1", PRIX - 1, complet, 0, JOUEUR, JOUEUR)).to.equal("trop_pauvre")
			expect(Regles.refusAchat("etage_1", 1e12, complet, 1, JOUEUR, JOUEUR)).to.equal("deja_achete")
			expect(Regles.refusAchat("etage_1", 1e12, complet, 0, JOUEUR, AUTRE)).to.equal("parcelle_etrangere")
			expect(Regles.refusAchat("etage_1", 1e12, Regles.achatsDeDepart(), 0, JOUEUR, JOUEUR)).to.equal(
				"prerequis_manquant"
			)
			expect(Regles.prix("etage_1")).to.equal(PRIX)
		end)

		it("ses machines et portes n'apparaissent qu'une fois l'étage acheté, une à une", function()
			local achats = tousLesAchats()
			expect(Regles.boutonVisible("atelier_drones", achats, 0)).to.equal(false)
			expect(Regles.refusAchat("atelier_drones", 1e12, achats, 0, JOUEUR, JOUEUR)).to.equal("prerequis_manquant")
			expect(Regles.boutonVisible("atelier_drones", achats, 1)).to.equal(true)
			expect(Regles.boutonVisible("circuits_dores", achats, 1)).to.equal(false)
			achats.atelier_drones = true
			expect(Regles.boutonVisible("circuits_dores", achats, 1)).to.equal(true)
			expect(Regles.refusAchat("circuits_dores", 1e12, achats, 1, JOUEUR, JOUEUR)).never.to.be.ok()
		end)

		-- Étage 2 (spec 2026-12-17-etage-2-ascenseur, critère 1).
		it(
			"le bouton « Étage 2 » apparaît quand l'étage 1 est complet, mur avant de l'étage 1 compris, pas avant",
			function()
				local complet = tousLesAchats(1)
				expect(Regles.boutonVisible("etage_2", complet, 1)).to.equal(true)
				expect(Regles.boutonVisible("etage_2", complet, 0)).to.equal(false) -- étage 1 pas acheté
				expect(Regles.boutonVisible("etage_2", complet, 2)).to.equal(false) -- déjà acheté
				for _, achat in Reglages.ETAGES[1].achats do
					local achats = tousLesAchats(1)
					achats[achat.id] = nil
					expect(Regles.boutonVisible("etage_2", achats, 1)).to.equal(false)
				end
			end
		)

		it("s'achète au prix de l'étage 2, une seule fois, sur sa parcelle, et ouvre ses achats un à un", function()
			local prix = Reglages.ETAGES[2].prix
			local complet = tousLesAchats(1)
			expect(Regles.refusAchat("etage_2", prix, complet, 1, JOUEUR, JOUEUR)).never.to.be.ok()
			expect(Regles.refusAchat("etage_2", prix - 1, complet, 1, JOUEUR, JOUEUR)).to.equal("trop_pauvre")
			expect(Regles.refusAchat("etage_2", 1e15, complet, 2, JOUEUR, JOUEUR)).to.equal("deja_achete")
			expect(Regles.refusAchat("etage_2", 1e15, complet, 1, JOUEUR, AUTRE)).to.equal("parcelle_etrangere")
			local sansMurAvant = tousLesAchats(1)
			sansMurAvant.mur_avant_etage_1 = nil
			expect(Regles.refusAchat("etage_2", 1e15, sansMurAvant, 1, JOUEUR, JOUEUR)).to.equal("prerequis_manquant")
			expect(Regles.refusAchat("atelier_cyborgs", 1e15, complet, 1, JOUEUR, JOUEUR)).to.equal(
				"prerequis_manquant"
			)
			expect(Regles.boutonVisible("atelier_cyborgs", complet, 2)).to.equal(true)
			expect(Regles.boutonVisible("aimants_supra", complet, 2)).to.equal(false)
			expect(Regles.boutonVisible("ascenseur", complet, 2)).to.equal(false)
		end)

		it("compte les robots de l'étage 2 dans le revenu, vendus au bout de leur propre tapis", function()
			local avant = Regles.revenuParSeconde(tousLesAchats(1))
			expect(Regles.revenuParSeconde(tousLesAchats(2)) > avant).to.equal(true)
			expect(Regles.dureeTrajet("atelier_cyborgs") > 0).to.equal(true)
			expect(#Regles.ameliorateursTraverses("atelier_cyborgs", tousLesAchats(2))).to.equal(5)
		end)

		it("n'ouvre l'étage 1 que si le mur avant est acheté aussi : « bas complet »", function()
			local sansMurAvant = tousLesAchats()
			sansMurAvant.mur_avant = nil
			expect(Regles.etageComplet(0, sansMurAvant)).to.equal(false)
			expect(Regles.boutonVisible("etage_1", sansMurAvant, 0)).to.equal(false)
			expect(Regles.refusAchat("etage_1", 1e12, sansMurAvant, 0, JOUEUR, JOUEUR)).to.equal("prerequis_manquant")
			local complet = tousLesAchats()
			expect(Regles.boutonVisible("etage_1", complet, 0)).to.equal(true)
			expect(Regles.refusAchat("etage_1", PRIX, complet, 0, JOUEUR, JOUEUR)).never.to.be.ok()
		end)

		it("ne montre le bouton du mur avant qu'après le mur du fond, et pas deux fois", function()
			local achats = tousLesAchats()
			achats.mur_avant = nil
			achats.mur_fond = nil
			expect(Regles.boutonVisible("mur_avant", achats, 0)).to.equal(false)
			expect(Regles.refusAchat("mur_avant", 1e12, achats, 0, JOUEUR, JOUEUR)).to.equal("prerequis_manquant")
			achats.mur_fond = true
			expect(Regles.boutonVisible("mur_avant", achats, 0)).to.equal(true)
			expect(Regles.refusAchat("mur_avant", 1e12, achats, 0, JOUEUR, JOUEUR)).never.to.be.ok()
			expect(Regles.refusAchat("mur_avant", Reglages.PAR_ID.mur_avant.prix - 1, achats, 0, JOUEUR, JOUEUR)).to.equal(
				"trop_pauvre"
			)
			achats.mur_avant = true
			expect(Regles.refusAchat("mur_avant", 1e12, achats, 0, JOUEUR, JOUEUR)).to.equal("deja_achete")
		end)

		it("garde jouable une ancienne sauvegarde : étage 1 acheté avant que le mur avant existe", function()
			local achats = tousLesAchats()
			achats.mur_avant = nil
			expect(Regles.boutonVisible("mur_avant", achats, 1)).to.equal(true)
			expect(Regles.refusAchat("etage_1", 1e12, achats, 1, JOUEUR, JOUEUR)).to.equal("deja_achete")
			expect(Regles.boutonVisible("mur_gauche_etage_1", achats, 1)).to.equal(false)
			achats.atelier_androides = true
			expect(Regles.boutonVisible("mur_gauche_etage_1", achats, 1)).to.equal(true)
		end)

		it("débloque les murs de l'étage 1 un à un, après l'étage acheté et leurs prérequis", function()
			local achats = tousLesAchats()
			local etage = Reglages.ETAGES[1].achats
			for _, id in { "mur_gauche_etage_1", "mur_droit_etage_1", "mur_fond_etage_1", "mur_avant_etage_1" } do
				expect(Regles.boutonVisible(id, achats, 0)).to.equal(false) -- l'étage n'est pas acheté
				expect(Regles.refusAchat(id, 1e12, achats, 0, JOUEUR, JOUEUR)).to.equal("prerequis_manquant")
				expect(Regles.boutonVisible(id, achats, 1)).to.equal(false) -- ses prérequis ne sont pas faits
				for _, achat in etage do
					if achat.id == id then
						break
					end
					achats[achat.id] = true
				end
				expect(Regles.boutonVisible(id, achats, 1)).to.equal(true)
				expect(Regles.refusAchat(id, 1e12, achats, 1, JOUEUR, JOUEUR)).never.to.be.ok()
			end
		end)

		it("est complet quand tous ses achats sont faits", function()
			expect(Regles.etageComplet(0, tousLesAchats())).to.equal(true)
			expect(Regles.etageComplet(1, tousLesAchats())).to.equal(false)
			expect(Regles.etageComplet(1, tousLesAchats(1))).to.equal(true)
		end)
	end)
end
