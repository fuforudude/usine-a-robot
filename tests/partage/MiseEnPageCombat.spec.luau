-- Mise en page des écrans de combat : tout tient, se lit et se touche du doigt, du Galaxy A06 à l'ordinateur.
return function()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local MiseEnPageCombat = require(ReplicatedStorage.Partage.MiseEnPageCombat)
	local MiseEnPage = require(ReplicatedStorage.Partage.MiseEnPage)

	-- Zones de ScreenGui (fenêtre moins la barre du haut, 58 px sur téléphone) : 705 x 280 est celle du Galaxy A06 (705 x 338).
	local ECRANS = {
		{ 705, 338 },
		{ 705, 280 },
		{ 800, 302 },
		{ 874, 344 },
		{ 960, 490 },
		{ 1179, 819 },
		{ 1365, 768 },
		{ 1920, 1080 },
	}
	local B = MiseEnPageCombat.BOUTON_MIN

	describe("répartition", function()
		it("donne à chaque bloc au moins son minimum et remplit la hauteur sans dépasser les maximums", function()
			local blocs = { { min = 10, max = 30, poids = 1 }, { min = 20, max = 100, poids = 3 } }
			local h, ok = MiseEnPageCombat.repartir(100, blocs, 4)
			expect(ok).to.equal(true)
			expect(h[1] >= 10 and h[1] <= 30 and h[2] >= 20 and h[2] <= 100).to.equal(true)
			expect(h[1] + h[2] + 4 <= 100).to.equal(true)
			expect(h[1] + h[2] + 4 >= 97).to.equal(true) -- arrondi vers le bas : au plus 1 px perdu par bloc
			local g, ok2 = MiseEnPageCombat.repartir(1000, blocs, 4) -- grand écran : les maximums bornent
			expect(ok2 and g[1] == 30 and g[2] == 100).to.equal(true)
		end)

		it("dit quand les minimums ne tiennent pas, et les rend tels quels", function()
			local h, ok = MiseEnPageCombat.repartir(
				20,
				{ { min = 10, max = 30, poids = 1 }, { min = 20, max = 30, poids = 1 } },
				4
			)
			expect(ok).to.equal(false)
			expect(h[1] == 10 and h[2] == 20).to.equal(true)
		end)
	end)

	describe("écran de choix", function()
		it("tient dans la zone, du Galaxy A06 (705 x 280) à l'ordinateur", function()
			for _, e in ECRANS do
				local c = MiseEnPageCombat.choix(e[1], e[2])
				expect(c.ok).to.equal(true)
				expect(c.panneau.l <= e[1] - 2 * MiseEnPageCombat.MARGE_ECRAN).to.equal(true)
				expect(c.panneau.h <= e[2] - 2 * MiseEnPageCombat.MARGE_ECRAN).to.equal(true)
				-- La colonne de droite empile ses blocs sans dépasser le contenu.
				local pile = c.hauteurSlots
					+ c.hauteurNiveau
					+ c.hauteurDetail
					+ c.hauteurActions
					+ 3 * MiseEnPageCombat.ECART
				expect(pile <= c.droite.h).to.equal(true)
				expect(c.gauche.x + c.gauche.l <= c.droite.x).to.equal(true)
				expect(c.droite.x + c.droite.l <= c.panneau.l - MiseEnPageCombat.MARGE + 1e-6).to.equal(true)
			end
		end)

		it("a des boutons d'au moins 48 px, dans les deux sens, sur tous les écrans", function()
			for _, e in ECRANS do
				local c = MiseEnPageCombat.choix(e[1], e[2])
				expect(c.hauteurActions >= B and c.hauteurNiveau >= B).to.equal(true)
				expect(c.fleche >= B).to.equal(true)
				expect(c.ameliorer >= 2 * B and c.lancer >= 2 * B).to.equal(true)
				expect(c.ameliorer + c.lancer + MiseEnPageCombat.ECART).to.equal(c.droite.l)
				expect(c.bandeau >= 52).to.equal(true) -- le bouton de fermeture (48 px) tient dans le bandeau
			end
		end)

		it("a des places d'équipe d'au moins 52 px et des cartes d'au moins 72 px de large", function()
			for _, e in ECRANS do
				local c = MiseEnPageCombat.choix(e[1], e[2])
				expect(c.slot >= MiseEnPageCombat.PLACE_MIN).to.equal(true)
				expect(3 * c.slot + 2 * MiseEnPageCombat.ECART <= c.droite.l).to.equal(true)
				expect(c.carte.l >= MiseEnPageCombat.CARTE_MIN and c.carte.h > c.carte.l).to.equal(true)
				expect(c.colonnes >= 3).to.equal(true)
				local grille = c.colonnes * c.carte.l
					+ (c.colonnes - 1) * MiseEnPageCombat.ECART
					+ MiseEnPageCombat.BARRE
				expect(grille <= c.gauche.l).to.equal(true)
			end
		end)

		it(
			"sur le Galaxy A06, montre au moins la première rangée de cartes entière et la moitié de la suivante",
			function()
				local c = MiseEnPageCombat.choix(705, 280)
				expect(c.carte.h + MiseEnPageCombat.ECART + c.carte.h / 2 <= c.gauche.h + c.carte.h / 2).to.equal(true)
				expect(c.carte.h <= c.gauche.h).to.equal(true)
			end
		)

		it("signale une zone trop petite plutôt que de déborder en silence", function()
			expect(MiseEnPageCombat.choix(568, 200).ok).to.equal(false)
		end)

		it("reste de la même taille sur un très grand écran (bornes)", function()
			local a, b = MiseEnPageCombat.choix(1920, 1080), MiseEnPageCombat.choix(2560, 1440)
			expect(a.panneau.l == b.panneau.l and a.panneau.h == b.panneau.h).to.equal(true)
		end)
	end)

	describe("écran d'amélioration", function()
		it("tient, avec des lignes de 66 px au moins et un bouton d'au moins 48 px, sur tous les écrans", function()
			for _, e in ECRANS do
				local a = MiseEnPageCombat.amelioration(e[1], e[2])
				expect(a.ok).to.equal(true)
				expect(a.ligne >= 66 and a.icone >= 54).to.equal(true)
				expect(a.bouton.h >= B and a.bouton.l >= 120).to.equal(true)
				expect(a.bouton.h <= a.ligne).to.equal(true)
				expect(a.hauteurEntete + MiseEnPageCombat.ECART + a.ligne * 0.9 <= a.interieur.h).to.equal(true)
				expect(a.bandeau >= 52).to.equal(true)
			end
		end)
	end)

	describe("écran de fin", function()
		it("tient avec trois cases de gains lisibles et des boutons d'au moins 48 px, sur tous les écrans", function()
			for _, e in ECRANS do
				local f = MiseEnPageCombat.fin(e[1], e[2])
				expect(f.ok).to.equal(true)
				expect(f.hauteurGains >= 56 and f.hauteurMessage >= 34).to.equal(true)
				expect(f.bouton.h >= B and f.bouton.l >= 130).to.equal(true)
				expect(2 * f.bouton.l + MiseEnPageCombat.ECART <= f.interieur.l).to.equal(true)
				local pile = f.hauteurMessage
					+ f.hauteurGains
					+ f.hauteurInfo
					+ f.hauteurActions
					+ 3 * (MiseEnPageCombat.ECART + 2)
				expect(pile <= f.interieur.h).to.equal(true)
			end
		end)

		it(
			"en défaite, n'a ni cases de gains ni grand vide : le message et les boutons remplissent la fenêtre",
			function()
				for _, e in ECRANS do
					local victoire, defaite =
						MiseEnPageCombat.fin(e[1], e[2], true), MiseEnPageCombat.fin(e[1], e[2], false)
					expect(defaite.ok).to.equal(true)
					expect(defaite.gains).to.equal(false)
					expect(defaite.hauteurGains).to.equal(0)
					expect(victoire.gains).to.equal(true)
					expect(defaite.bouton.h >= B and defaite.bouton.l >= 130).to.equal(true)
					expect(defaite.panneau.h <= victoire.panneau.h).to.equal(true)
					local pile = defaite.hauteurMessage
						+ defaite.hauteurInfo
						+ defaite.hauteurActions
						+ 2 * (MiseEnPageCombat.ECART + 2)
					expect(pile <= defaite.interieur.h).to.equal(true)
					-- Vide restant sous les boutons : moins de 25 % du contenu (les maximums des blocs bornent la fenêtre).
					expect(defaite.interieur.h - pile <= 0.25 * defaite.interieur.h).to.equal(true)
				end
			end
		)
	end)

	describe("petits gains (niveau 1 : « 8 »)", function()
		local Textes = require(game:GetService("StarterPlayer").StarterPlayerScripts.Client.Interface.Textes)
		local Nombres = require(ReplicatedStorage.Partage.Nombres)
		local EquipeCombat = require(ReplicatedStorage.Partage.EquipeCombat)
		local PETITS = { 0, 4, 8, 10, 15, 100 } -- argent d'une 1re victoire : revenu x secondes du niveau, tout petit au début
		local GRAND = 999999

		it("la case d'argent de l'écran de fin donne aux petits nombres au moins la taille du plus grand", function()
			for _, e in ECRANS do
				local f = MiseEnPageCombat.fin(e[1], e[2], true)
				local caseL = math.floor((f.interieur.l - 2 * MiseEnPageCombat.ECART) / 3)
				-- Case : marges 6 et 4 px ; zone du chiffre : 66 % x 58 % ; texte de 12 à 30 px (FinCombat.creerCase).
				local l, h = 0.66 * (caseL - 12), 0.58 * (f.hauteurGains - 8)
				local grand = MiseEnPage.tailleTexte("+" .. Nombres.abreger(GRAND), l, h, 30)
				for _, argent in PETITS do
					local texte = "+" .. Nombres.abreger(math.floor(argent))
					local taille = MiseEnPage.tailleTexte(texte, l, h, 30)
					expect(taille >= 12).to.equal(true)
					expect(taille >= grand).to.equal(true)
				end
			end
		end)

		it("les petits nombres s'écrivent entiers, sans décimale ni suffixe", function()
			expect(Nombres.abreger(8)).to.equal("8")
			expect(Nombres.abreger(7.9)).to.equal("7") -- jamais plus que le joueur n'aura
			expect(Nombres.abreger(0)).to.equal("0")
			expect("+" .. Nombres.abreger(math.floor(10))).to.equal("+10")
		end)

		it("la ligne de gains de l'aperçu tient sur une ligne de 10 px au moins, sur tous les écrans", function()
			local combat = { niveauMax = 0, trophees = 0, pieces = 0, ameliorations = {} }
			local apercu = EquipeCombat.apercu(1, combat, 1) -- revenu de 1 par seconde : 8 d'argent au niveau 1
			expect(apercu.premiere).to.equal(true)
			expect(apercu.gains.argent).to.equal(8)
			local ligne = string.format(
				Textes.gainsPremiere,
				Nombres.abreger(apercu.gains.argent),
				apercu.gains.trophees,
				apercu.gains.pieces
			)
			expect(string.find(ligne, "+8,", 1, true) ~= nil).to.equal(true)
			local rejoue = EquipeCombat.apercu(1, { niveauMax = 1, trophees = 10, pieces = 0, ameliorations = {} }, 1)
			local ligneRejouee = string.format(Textes.gainsRejouer, rejoue.gains.pieces)
			for _, e in ECRANS do
				local c = MiseEnPageCombat.choix(e[1], e[2])
				-- Le détail porte deux lignes (ennemis, gains) de 10 px au moins.
				expect(c.hauteurDetail >= 2 * MiseEnPageCombat.TEXTE_MIN * 1.2).to.equal(true)
				for _, texte in { ligne, ligneRejouee } do
					local taille = MiseEnPage.tailleTexte(texte, c.droite.l, c.hauteurDetail / 2, 14)
					expect(taille >= MiseEnPageCombat.TEXTE_MIN).to.equal(true)
				end
			end
		end)
	end)

	describe("noms des robots sur les cartes", function()
		it("tiennent en entier, sur au plus deux lignes de 10 px au moins, sur tous les écrans", function()
			local Reglages = require(ReplicatedStorage.Partage.Reglages)
			local EquipeCombat = require(ReplicatedStorage.Partage.EquipeCombat)
			local taille = MiseEnPageCombat.TEXTE_MIN
			for _, e in ECRANS do
				local c = MiseEnPageCombat.choix(e[1], e[2]).carte
				expect(c.hauteurNom >= 2 * taille + 2).to.equal(true) -- deux lignes de 10 px
				for _, type in EquipeCombat.ordre() do
					local nom = Reglages.PAR_ID[type].nom
					expect(MiseEnPageCombat.lignes(nom, c.largeurNom, taille) <= 2).to.equal(true)
				end
			end
		end)

		it("compte les lignes d'un texte", function()
			expect(MiseEnPageCombat.lignes("Presse", 100, 10)).to.equal(1)
			expect(MiseEnPageCombat.lignes("Presse à engrenages", 80, 10)).to.equal(2)
			expect(MiseEnPageCombat.lignes("un deux trois quatre cinq six", 40, 10) > 2).to.equal(true)
			expect(MiseEnPageCombat.lignes("Anticonstitutionnellement", 40, 10) > 1).to.equal(true) -- mot trop large : coupé
		end)
	end)

	describe("boutons au Galaxy A06 (705 x 338, zone 705 x 280)", function()
		it("font tous au moins 48 px dans les deux sens, fermeture comprise", function()
			for _, e in { { 705, 338 }, { 705, 280 } } do
				local c = MiseEnPageCombat.choix(e[1], e[2])
				local a = MiseEnPageCombat.amelioration(e[1], e[2])
				local boutons = {
					{ "Fermer (choix)", MiseEnPageCombat.FERMER, MiseEnPageCombat.FERMER },
					{ "Flèche", c.fleche, c.hauteurNiveau },
					{ "Améliorer", c.ameliorer, c.hauteurActions },
					{ "Lancer", c.lancer, c.hauteurActions },
					{ "Place de l'équipe", c.slot, c.slot },
					{ "Carte de robot", c.carte.l, c.carte.h },
					{ "Améliorer (une ligne)", a.bouton.l, a.bouton.h },
				}
				for _, gagne in { true, false } do
					local f = MiseEnPageCombat.fin(e[1], e[2], gagne)
					table.insert(boutons, { "Fin", f.bouton.l, f.bouton.h })
					expect(f.bandeau >= MiseEnPageCombat.FERMER + 4).to.equal(true) -- la croix tient dans le bandeau
				end
				expect(c.bandeau >= MiseEnPageCombat.FERMER + 4 and a.bandeau >= MiseEnPageCombat.FERMER + 4).to.equal(
					true
				)
				for _, b in boutons do
					expect(b[2] >= B and b[3] >= B).to.equal(true)
				end
			end
		end)
	end)
end
