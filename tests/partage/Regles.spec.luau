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
			expect(#haut).to.equal(10)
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

	-- Spec 2026-12-17-progression-parallele : chaînes indépendantes, tout visible.
	describe("Chaînes parallèles", function()
		-- Les boutons visibles (achats et étages), en ensemble.
		local function visibles(achats, etages)
			local liste = {}
			for _, achat in Reglages.CATALOGUE do
				if Regles.boutonVisible(achat.id, achats, etages) then
					liste[achat.id] = true
				end
			end
			for _, etage in Reglages.ETAGES do
				if Regles.boutonVisible(etage.id, achats, etages) then
					liste[etage.id] = true
				end
			end
			return liste
		end

		-- Les achats d'une catégorie à ce niveau, dans l'ordre du catalogue.
		local function chaine(niveau, categorie)
			local liste = {}
			for _, achat in Reglages.catalogue(niveau) do
				if achat.categorie == categorie then
					table.insert(liste, achat.id)
				end
			end
			return liste
		end

		local function ensemble(ids)
			local t = {}
			for _, id in ids do
				t[id] = true
			end
			return t
		end

		local function memes(a, b)
			for id in a do
				if not b[id] then
					error(`{id} visible en trop`)
				end
			end
			for id in b do
				if not a[id] then
					error(`{id} attendu visible`)
				end
			end
		end

		it(
			"dès le début, montre le premier achat de chaque chaîne du rez-de-chaussée (usine 2, buffer 1, utilitaire 1, arme 1), et aucune décoration",
			function()
				memes(
					visibles(Regles.achatsDeDepart(), 0),
					ensemble({ "presse_engrenages", "polissage", "portail", "cuve" })
				)
			end
		)

		for niveau = 0, 2 do
			for _, categorie in { "usine", "buffer", "utilitaire", "arme" } do
				it(
					`niveau {niveau}, {categorie} : chaque achat montre le suivant de sa chaîne, sans rien des autres chaînes`,
					function()
						local ids = chaine(niveau, categorie)
						local achats = Regles.achatsDeDepart()
						for rang, id in ids do
							local suivant = ids[rang + 1]
							if not achats[id] then -- (la presse à boulons est offerte)
								expect(Regles.boutonVisible(id, achats, niveau)).to.equal(true)
								expect(Regles.refusAchat(id, 1e18, achats, niveau, JOUEUR, JOUEUR)).never.to.be.ok()
								if suivant then
									expect(Regles.boutonVisible(suivant, achats, niveau)).to.equal(false)
									expect(Regles.refusAchat(suivant, 1e18, achats, niveau, JOUEUR, JOUEUR)).to.equal(
										"prerequis_manquant"
									)
								end
							end
							achats[id] = true
							if suivant then
								expect(Regles.boutonVisible(suivant, achats, niveau)).to.equal(true)
							end
						end
					end
				)
			end

			it(`niveau {niveau} : chaque décoration apparaît à son jalon (le k-ième mur), seule`, function()
				local decorations = chaine(niveau, "decoration")
				local murs = {}
				for _, id in chaine(niveau, "utilitaire") do
					if string.match(id, "^mur_") then
						table.insert(murs, id)
					end
				end
				local achats = Regles.achatsDeDepart()
				for rang, mur in murs do
					expect(Regles.boutonVisible(decorations[rang], achats, niveau)).to.equal(false)
					achats[mur] = true
					expect(Regles.boutonVisible(decorations[rang], achats, niveau)).to.equal(true)
					if decorations[rang + 1] then
						expect(Regles.boutonVisible(decorations[rang + 1], achats, niveau)).to.equal(false)
					end
				end
			end)
		end

		it("montre en même temps le prochain achat de chaque chaîne, à chaque moment de la partie", function()
			-- Quelques achats dans le désordre, au rez-de-chaussée : le prochain de chaque chaîne, et les décorations
			-- dont le jalon est atteint.
			local achats = Regles.achatsDeDepart()
			for _, id in { "presse_engrenages", "atelier_cables", "polissage", "portail", "mur_gauche", "mur_droit" } do
				achats[id] = true
			end
			memes(
				visibles(achats, 0),
				ensemble({ "atelier_moteurs", "peinture", "mur_fond", "cuve", "extincteur", "bureau" })
			)
		end)

		it("les étages 1 et 2 suivent les mêmes règles : leur achat montre le premier de chaque chaîne", function()
			for niveau = 1, 2 do
				local attendus = {}
				for _, categorie in { "usine", "buffer", "utilitaire", "arme" } do
					table.insert(attendus, chaine(niveau, categorie)[1])
				end
				memes(visibles(tousLesAchats(niveau - 1), niveau), ensemble(attendus))
			end
		end)
	end)

	-- Critère 7 : les anciennes sauvegardes gardent leurs achats, et un achat « hors ordre » ne bloque personne.
	describe("Sauvegardes hors ordre", function()
		-- Achète tout ce qui est visible (et l'étage suivant dès qu'il l'est), jusqu'à ce que plus rien ne change. Rend
		-- les achats et les étages atteints.
		local function toutAcheter(achats, etages)
			local change = true
			while change do
				change = false
				for _, achat in Reglages.CATALOGUE do
					if Regles.refusAchat(achat.id, 1e18, achats, etages, JOUEUR, JOUEUR) == nil then
						achats[achat.id], change = true, true
					end
				end
				for numero, etage in Reglages.ETAGES do
					if Regles.refusAchat(etage.id, 1e18, achats, etages, JOUEUR, JOUEUR) == nil then
						etages, change = numero, true
					end
				end
			end
			return achats, etages
		end

		local function verifierComplet(achats, etages)
			expect(etages).to.equal(#Reglages.ETAGES)
			for _, achat in Reglages.CATALOGUE do
				if not achats[achat.id] then
					error(`{achat.id} jamais achetable`)
				end
			end
		end

		-- Des sauvegardes faites avec les anciens prérequis, ou avant l'ajout d'achats (décorations, mur avant).
		local ANCIENNES = {
			["arme 2 sans arme 1 (ancien graphe)"] = { 0, { "antenne", "chromage", "bureau" } },
			["fusil et canon sans pistolet"] = { 0, { "panneaux_solaires", "entrepot", "certification" } },
			["statue sans mur avant (mur ajouté après)"] = { 0, { "statue_robot", "mur_fond" } },
			["étage 1 acheté, rez sans les nouvelles décorations"] = {
				1,
				{ "atelier_drones", "mur_gauche_etage_1" },
				{ "extincteur", "plante_verte" },
			},
			["étage 2 acheté, ascenseur avant les derniers murs"] = { 2, { "ascenseur", "mur_gauche_etage_2" } },
			-- L'ascenseur est devenu le premier utilitaire de l'étage 2 : ces murs ont été achetés sans lui.
			["étage 2 acheté, murs sans l'ascenseur (qui venait en dernier)"] = {
				2,
				{ "mur_gauche_etage_2", "mur_droit_etage_2", "mur_fond_etage_2", "mur_avant_etage_2" },
				{ "ascenseur" },
			},
			["une porte sans les précédentes"] = { 0, { "certification" } },
		}

		for nom, sauvegarde in ANCIENNES do
			it(`ne bloque pas : {nom}`, function()
				local etages, ids, absents = sauvegarde[1], sauvegarde[2], sauvegarde[3] or {}
				local achats = if etages > 0 then tousLesAchats(etages - 1) else Regles.achatsDeDepart()
				for _, id in ids do
					achats[id] = true
				end
				for _, id in absents do
					achats[id] = nil
				end
				local avant = table.clone(achats)
				local apres, etagesApres = toutAcheter(achats, etages)
				for id in avant do
					expect(apres[id]).to.equal(true) -- rien n'est perdu
				end
				verifierComplet(apres, etagesApres)
			end)
		end

		it("ne bloque pas, quel que soit le sous-ensemble d'achats sauvegardé (tirages déterministes)", function()
			local graine = 12345
			local function hasard(n)
				graine = (graine * 1103515245 + 12345) % 2147483648
				return graine % n
			end
			for _ = 1, 200 do
				local etages = hasard(#Reglages.ETAGES + 1)
				local achats = Regles.achatsDeDepart()
				for _, achat in Reglages.CATALOGUE do
					if Reglages.ETAGE_DE[achat.id] <= etages and hasard(2) == 0 then
						achats[achat.id] = true
					end
				end
				verifierComplet(toutAcheter(achats, etages))
			end
		end)
	end)

	describe("Étages", function()
		local PRIX = Reglages.ETAGES[1].prix

		it(
			"le bouton « Étage 1 » apparaît quand tout le rez-de-chaussée est acheté (décorations et armes comprises), pas avant",
			function()
				expect(Regles.boutonVisible("etage_1", tousLesAchats(), 0)).to.equal(true)
				for _, achat in Reglages.ACHATS do
					local achats = tousLesAchats()
					achats[achat.id] = nil
					expect(Regles.boutonVisible("etage_1", achats, 0)).to.equal(false)
				end
				expect(Regles.boutonVisible("etage_1", tousLesAchats(), 1)).to.equal(false) -- déjà acheté
			end
		)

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

		it("ses achats n'apparaissent qu'une fois l'étage acheté, chaque chaîne à son premier", function()
			local achats = tousLesAchats()
			expect(Regles.boutonVisible("atelier_drones", achats, 0)).to.equal(false)
			expect(Regles.refusAchat("atelier_drones", 1e12, achats, 0, JOUEUR, JOUEUR)).to.equal("prerequis_manquant")
			expect(Regles.boutonVisible("circuits_dores", achats, 0)).to.equal(false)
			expect(Regles.boutonVisible("atelier_drones", achats, 1)).to.equal(true)
			expect(Regles.boutonVisible("circuits_dores", achats, 1)).to.equal(true)
			expect(Regles.boutonVisible("atelier_androides", achats, 1)).to.equal(false)
			achats.atelier_drones = true
			expect(Regles.boutonVisible("atelier_androides", achats, 1)).to.equal(true)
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
			expect(Regles.boutonVisible("aimants_supra", complet, 2)).to.equal(true)
			expect(Regles.boutonVisible("atelier_sentinelles", complet, 2)).to.equal(false)
			expect(Regles.boutonVisible("ascenseur", complet, 2)).to.equal(true) -- premier utilitaire, avant les murs
			expect(Regles.boutonVisible("potion_force", complet, 2)).to.equal(false)
			complet.ascenseur = true
			expect(Regles.boutonVisible("potion_force", complet, 2)).to.equal(true) -- la potion, puis les murs
			expect(Regles.boutonVisible("mur_gauche_etage_2", complet, 2)).to.equal(false)
			complet.potion_force = true
			expect(Regles.boutonVisible("mur_gauche_etage_2", complet, 2)).to.equal(true)
		end)

		it("compte les robots de l'étage 2 dans le revenu, vendus au bout de leur propre tapis", function()
			local avant = Regles.revenuParSeconde(tousLesAchats(1))
			expect(Regles.revenuParSeconde(tousLesAchats(2)) > avant).to.equal(true)
			expect(Regles.dureeTrajet("atelier_cyborgs") > 0).to.equal(true)
			expect(#Regles.ameliorateursTraverses("atelier_cyborgs", tousLesAchats(2))).to.equal(10)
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
			expect(Regles.boutonVisible("potion_vitesse", achats, 1)).to.equal(true) -- premier utilitaire de l'étage 1
			expect(Regles.boutonVisible("mur_gauche_etage_1", achats, 1)).to.equal(false)
		end)

		it(
			"débloque la potion puis les murs de l'étage 1 un à un, après l'étage acheté et le précédent seul",
			function()
				local achats = tousLesAchats()
				local precedent = nil
				for _, id in
					{
						"potion_vitesse",
						"mur_gauche_etage_1",
						"mur_droit_etage_1",
						"mur_fond_etage_1",
						"mur_avant_etage_1",
					}
				do
					expect(Regles.boutonVisible(id, achats, 0)).to.equal(false) -- l'étage n'est pas acheté
					expect(Regles.refusAchat(id, 1e12, achats, 0, JOUEUR, JOUEUR)).to.equal("prerequis_manquant")
					if precedent then
						achats[precedent] = nil
						expect(Regles.boutonVisible(id, achats, 1)).to.equal(false) -- le mur précédent manque
						achats[precedent] = true
					end
					expect(Regles.boutonVisible(id, achats, 1)).to.equal(true)
					expect(Regles.refusAchat(id, 1e12, achats, 1, JOUEUR, JOUEUR)).never.to.be.ok()
					achats[id] = true
					precedent = id
				end
			end
		)

		it("est complet quand tous ses achats sont faits", function()
			expect(Regles.etageComplet(0, tousLesAchats())).to.equal(true)
			expect(Regles.etageComplet(1, tousLesAchats())).to.equal(false)
			expect(Regles.etageComplet(1, tousLesAchats(1))).to.equal(true)
		end)
	end)
end
