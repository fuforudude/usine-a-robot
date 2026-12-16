-- Mise en page selon l'écran : HUD compact, zones réservées, taille et hauteur des étiquettes.
return function()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local MiseEnPage = require(ReplicatedStorage.Partage.MiseEnPage)

	describe("hud", function()
		it("est plus compact sur un petit écran (téléphone en paysage)", function()
			local petit, grand = MiseEnPage.hud(360), MiseEnPage.hud(1080)
			expect(petit.largeur < grand.largeur).to.equal(true)
			expect(petit.minHauteur < grand.minHauteur).to.equal(true)
			expect(MiseEnPage.hud(MiseEnPage.PETIT_ECRAN).largeur).to.equal(grand.largeur)
		end)
	end)

	-- Écrans testés : Galaxy A06 (705x338), téléphones 800x360 et 874x402, fenêtre basse 960x548, tablette 1179x819, PC.
	-- Tailles de la zone d'un ScreenGui (fenêtre moins l'inset du haut, 58 px sur téléphone) : 705x280 est celle du Galaxy
	-- A06 (fenêtre 705x338), 800x302 celle d'un 800x360, 874x344 d'un 874x402. Les autres sont prises telles quelles.
	local ECRANS_HUD = {
		{ 705, 280 },
		{ 800, 302 },
		{ 874, 344 },
		{ 705, 338 },
		{ 800, 360 },
		{ 874, 402 },
		{ 960, 548 },
		{ 1179, 819 },
		{ 1365, 768 },
		{ 1920, 1080 },
	}
	-- Taille du HUD avant la v2 (0,6 x 0,13 de la zone, 560 x 100 au plus ; petit écran : 0,42, minimum 240 x 54).
	local function hudAvant(largeur: number, hauteur: number): (number, number)
		if hauteur < MiseEnPage.PETIT_ECRAN then
			return math.clamp(0.42 * largeur, 240, 560), math.clamp(0.13 * hauteur, 54, 100)
		end
		return math.clamp(0.6 * largeur, 280, 560), math.clamp(0.13 * hauteur, 64, 100)
	end

	describe("taille du HUD", function()
		it(
			"fait les deux tiers de l'ancienne sur ordinateur et tablette (373 x 67 au plus, 560 x 100 avant)",
			function()
				for _, ecran in { { 1179, 819 }, { 1365, 768 }, { 1920, 1080 } } do
					local avantL, avantH = hudAvant(ecran[1], ecran[2])
					local l, h = MiseEnPage.hudPixels(ecran[1], ecran[2])
					expect(math.abs(l / avantL - 2 / 3) < 0.01).to.equal(true)
					expect(math.abs(h / avantH - 2 / 3) < 0.01).to.equal(true)
				end
			end
		)

		it("est plus petit partout, d'au moins un cinquième en largeur et en hauteur", function()
			for _, ecran in ECRANS_HUD do
				local avantL, avantH = hudAvant(ecran[1], ecran[2])
				local l, h = MiseEnPage.hudPixels(ecran[1], ecran[2])
				expect(l <= 0.8 * avantL + 1e-6).to.equal(true)
				expect(h <= 0.8 * avantH + 1e-6).to.equal(true)
			end
		end)

		it(
			"reste de 236 x 41 px sur le Galaxy A06 (zone 705 x 280) : le plus petit où les légendes tiennent à 10 px",
			function()
				local l, h = MiseEnPage.hudPixels(705, 280)
				expect(l).to.equal(236) -- avant : 296 x 54, soit 80 % et 76 %
				expect(h).to.equal(41)
			end
		)
	end)

	local COLONNES = { "argent", "revenu", "etages" }

	describe("icônes", function()
		it("ne sont jamais de taille nulle : largeur Scale pleine, la hauteur borne le carré", function()
			-- Avant : Size = (0, h) + FitWithinMaxSize = un carré de 0 x 0 (QA : pièce, engrenage, étoile invisibles).
			expect(MiseEnPage.coteIcone(80, 36, MiseEnPage.tailleIcone(0.7))).to.equal(25.2) -- 0,7 x 36 : la hauteur borne
			expect(MiseEnPage.coteIcone(20, 36, MiseEnPage.tailleIcone(0.7))).to.equal(20) -- parent étroit : la largeur borne
			expect(MiseEnPage.coteIcone(80, 36, { x = 0, y = 0.8 })).to.equal(0) -- l'ancienne taille
		end)

		it("celles du HUD ont une taille lisible et tiennent avec leurs textes dans l'alvéole", function()
			for _, ecran in ECRANS_HUD do
				for _, nom in COLONNES do
					local c = MiseEnPage.hudColonne(ecran[1], ecran[2], nom)
					expect(c.icone >= 16).to.equal(true)
					expect(c.icone + MiseEnPage.HUD.ecartIcone * c.largeur + c.textes <= c.largeur + 1e-6).to.equal(
						true
					)
				end
			end
		end)
	end)

	describe("valeurs du HUD", function()
		local Nombres = require(ReplicatedStorage.Partage.Nombres)
		-- Formats de src/client/Interface/Textes.luau et de Hud.luau, recopiés (une spec de tests/ ne requiert pas src/client).
		local function argent(valeur: number)
			return Nombres.abreger(valeur, nil, true)
		end
		local function revenu(valeur: number)
			return string.format("%s/s", Nombres.abreger(valeur, 1, true))
		end
		local function etages(nombre: number)
			return tostring(nombre)
		end

		-- La valeur la plus longue de chaque colonne, parmi celles que le jeu peut afficher : l'argent jusqu'aux Tn, le
		-- revenu jusqu'à 999 M/s (le jeu en est à quelques dizaines de milliers par seconde), 99 étages.
		local function pires(): { [string]: string }
			local pire = { argent = "", revenu = "", etages = "" }
			local function garder(cle: string, texte: string)
				if utf8.len(texte) > utf8.len(pire[cle]) then
					pire[cle] = texte
				end
			end
			for exposant = 0, 17 do
				for _, mantisse in { 1, 9.99, 99.9, 999 } do
					garder("argent", argent(mantisse * 10 ^ exposant))
				end
			end
			for exposant = 0, 8 do
				for _, mantisse in { 1, 9.99, 99.9, 999.9 } do
					if mantisse * 10 ^ exposant < 1e9 then
						garder("revenu", revenu(mantisse * 10 ^ exposant))
					end
				end
			end
			for nombre = 0, 99 do
				garder("etages", etages(nombre))
			end
			return pire
		end

		it(
			"tiennent à 10 px au moins dans leur colonne, sur tous les écrans, même la valeur la plus longue",
			function()
				local pire = pires()
				expect(MiseEnPage.VALEUR_MIN).to.equal(10)
				for _, ecran in ECRANS_HUD do
					for _, nom in COLONNES do
						local c = MiseEnPage.hudColonne(ecran[1], ecran[2], nom)
						local taille = MiseEnPage.tailleTexte(pire[nom], c.textes, c.valeur, MiseEnPage.VALEUR_MAX)
						expect(taille >= MiseEnPage.VALEUR_MIN).to.equal(true)
					end
				end
			end
		)

		it("sur le Galaxy A06 (705x338), les pires valeurs sont courtes (6, 7 et 2 caractères au plus)", function()
			local pire = pires()
			expect(utf8.len(pire.argent) <= 6).to.equal(true)
			expect(utf8.len(pire.revenu) <= 7).to.equal(true)
			expect(utf8.len(pire.etages) <= 2).to.equal(true)
			-- Le garde-fou voit bien un format trop long : « 999,9 Md » (8 caractères) ne tiendrait pas à 10 px.
			local c = MiseEnPage.hudColonne(705, 338, "argent")
			expect(MiseEnPage.tailleTexte("999,9 Md", c.textes, c.valeur, MiseEnPage.VALEUR_MAX) < 10).to.equal(true)
		end)
	end)

	describe("légendes du HUD", function()
		-- Libellés de src/client/Interface/Textes.luau, recopiés : une spec de tests/ ne peut pas requérir src/client.
		local Textes = { argent = "Argent", revenu = "Revenu", etages = "Étages" }
		local LIBELLES = {
			argent = { Textes.argent },
			revenu = { Textes.revenu },
			etages = { Textes.etages },
		}

		it("restent lisibles : au moins LEGENDE_MIN px sur chaque écran, libellé entier ou court", function()
			for _, ecran in ECRANS_HUD do
				for _, nom in COLONNES do
					local c = MiseEnPage.hudColonne(ecran[1], ecran[2], nom)
					local texte = MiseEnPage.legendeHud(LIBELLES[nom][1], LIBELLES[nom][2], ecran[1], ecran[2], nom)
					local taille = MiseEnPage.tailleTexte(texte, c.textes, c.legende, MiseEnPage.LEGENDE_MAX)
					expect(taille >= MiseEnPage.LEGENDE_MIN).to.equal(true)
				end
			end
		end)

		it("sur le Galaxy A06 (705x338) : légende de 12 px de haut au moins, libellés entiers", function()
			for _, nom in COLONNES do
				expect(MiseEnPage.hudColonne(705, 338, nom).legende >= 12).to.equal(true) -- avant : 8,3 px
				expect(MiseEnPage.legendeHud(LIBELLES[nom][1], LIBELLES[nom][2], 705, 338, nom)).to.equal(
					LIBELLES[nom][1]
				)
			end
		end)

		it("ont une police réelle d'au moins 10 px sur la zone du Galaxy A06 (705x280) et sur 800x302", function()
			-- La police suit la plus petite de la hauteur de
			-- la boîte et de la largeur du texte sur une ligne : on la calcule avec le libellé réellement affiché.
			for _, ecran in { { 705, 280 }, { 800, 302 } } do
				for _, nom in COLONNES do
					local c = MiseEnPage.hudColonne(ecran[1], ecran[2], nom)
					local texte = MiseEnPage.legendeHud(LIBELLES[nom][1], LIBELLES[nom][2], ecran[1], ecran[2], nom)
					expect(MiseEnPage.tailleTexte(texte, c.textes, c.legende, MiseEnPage.LEGENDE_MAX) >= 10).to.equal(
						true
					)
					expect(c.legende >= 12).to.equal(true) -- boîte de légende, hors du plancher du texte
				end
			end
		end)

		it("refusent une colonne inconnue avec un message clair (un nom affiché n'est pas une clé)", function()
			for _, mauvais in { "Argent", "Étages", "inconnue", "" } do
				local ok, message = pcall(MiseEnPage.hudColonne, 705, 280, mauvais)
				expect(ok).to.equal(false)
				expect(string.find(tostring(message), "colonne de HUD inconnue", 1, true) ~= nil).to.equal(true)
				expect(pcall(MiseEnPage.legendeHud, "Argent", nil, 705, 280, mauvais)).to.equal(false)
			end
		end)

		it("gardent le libellé entier là où la place existe (grand écran)", function()
			expect(MiseEnPage.legendeHud(Textes.etages, nil, 1920, 1080, "etages")).to.equal(Textes.etages)
		end)
	end)

	describe("pastille du collecteur", function()
		-- Le vrai libellé (Textes.collecteur) et le vrai format du montant du HUD (serré).
		local Textes = require(game:GetService("StarterPlayer").StarterPlayerScripts.Client.Interface.Textes)
		local CollecteurAffichage = require(ReplicatedStorage.Partage.CollecteurAffichage)
		local LIBELLE = Textes.collecteur
		local function montant(valeur: number)
			return CollecteurAffichage.texteMontant(valeur, true)
		end
		local function pire(): string
			local garde = ""
			for exposant = 0, 17 do
				for _, mantisse in { 1, 9.99, 99.9, 999 } do
					local texte = montant(mantisse * 10 ^ exposant)
					if utf8.len(texte) > utf8.len(garde) then
						garde = texte
					end
				end
			end
			return garde
		end

		it("se lit à 10 px au moins (libellé et plus long montant), sur tous les écrans", function()
			local plusLong = pire()
			expect(utf8.len(plusLong) <= 6).to.equal(true)
			for _, ecran in ECRANS_HUD do
				local p = MiseEnPage.pastille(ecran[1], ecran[2])
				expect(
					MiseEnPage.tailleTexte(LIBELLE, p.legende, p.texte, MiseEnPage.LEGENDE_MAX)
						>= MiseEnPage.LEGENDE_MIN
				).to.equal(true)
				expect(
					MiseEnPage.tailleTexte(plusLong, p.valeur, p.texte, MiseEnPage.VALEUR_MAX) >= MiseEnPage.VALEUR_MIN
				).to.equal(true)
				expect(p.icone >= 14).to.equal(true)
			end
		end)

		it(
			"est plus étroite que le HUD et basse : 26 à 36 px de haut, jamais plus de 3/4 de la hauteur du HUD",
			function()
				for _, ecran in ECRANS_HUD do
					local hudL, hudH = MiseEnPage.hudPixels(ecran[1], ecran[2])
					local p = MiseEnPage.pastille(ecran[1], ecran[2])
					expect(p.largeur <= hudL).to.equal(true)
					expect(p.hauteur >= 26 and p.hauteur <= 36).to.equal(true)
					expect(p.hauteur <= 0.75 * hudH).to.equal(true)
				end
			end
		)

		it("sur le Galaxy A06 (zone 705x280) : 150 x 26 px, sous le HUD de 236 x 41 px", function()
			local p = MiseEnPage.pastille(705, 280)
			expect(p.largeur).to.equal(150)
			expect(p.hauteur).to.equal(26)
			expect(p.haut).to.equal(41 + MiseEnPage.PASTILLE.ecart)
		end)

		it("tient dans la zone, hors de la liste des joueurs et des commandes tactiles, sous le HUD", function()
			for _, ecran in ECRANS_HUD do
				local zones = MiseEnPage.zonesReservees(ecran[1], ecran[2])
				local c = zones.collecteur
				expect(c.y0 >= zones.hud.y1).to.equal(true)
				expect(c.x0 >= 0 and c.x1 <= ecran[1]).to.equal(true)
				for _, autre in { "listeJoueurs", "saut", "joystick" } do
					local z = zones[autre]
					local separe = c.x1 <= z.x0 or c.x0 >= z.x1 or c.y1 <= z.y0 or c.y0 >= z.y1
					expect(separe).to.equal(true)
				end
			end
		end)

		it("laisse la place avant les messages (Notifications) sur tous les écrans", function()
			for _, ecran in ECRANS_HUD do
				local c = MiseEnPage.zonesReservees(ecran[1], ecran[2]).collecteur
				local debutMessages = MiseEnPage.NOTIFICATIONS.y * ecran[2] + MiseEnPage.NOTIFICATIONS.decalage
				expect(c.y1 <= debutMessages).to.equal(true)
			end
		end)
	end)

	describe("zones réservées", function()
		-- Écrans de la QA : téléphone 800x360 et 874x402, tablette 1179x819, PC tactile 1365x768.
		local ECRANS = { { 800, 360 }, { 874, 402 }, { 1179, 819 }, { 1365, 768 } }

		it("la zone de la liste couvre la capture de la QA (tablette 1179x819 : 1009,4 à 1182,68)", function()
			local liste = MiseEnPage.zonesReservees(1179, 819).listeJoueurs
			expect(liste.x0 <= 1009 and liste.y0 <= 4 and liste.y1 >= 68).to.equal(true)
		end)
		it("garde les zones réservées à leur place (le test ci-dessus ne passe pas par des zones vides)", function()
			for _, ecran in ECRANS do
				for _, zone in MiseEnPage.zonesReservees(ecran[1], ecran[2]) do
					expect(zone.x1 > zone.x0 and zone.y1 > zone.y0).to.equal(true)
				end
			end
		end)
	end)

	describe("tactile", function()
		it("suit la dernière vraie entrée : toucher oui, souris, clavier et manette non", function()
			for _, avant in { true, false } do
				expect(MiseEnPage.tactile("Touch", avant)).to.equal(true)
				for _, autre in { "MouseMovement", "MouseButton1", "MouseWheel", "Keyboard", "Gamepad1", "Gamepad4" } do
					expect(MiseEnPage.tactile(autre, avant)).to.equal(false)
				end
			end
		end)

		it("garde la valeur précédente pour une entrée qui n'en est pas une (Focus, None…)", function()
			for _, autre in { "Focus", "None", "TextInput", "Accelerometer", "InputMethod" } do
				expect(MiseEnPage.tactile(autre, true)).to.equal(true)
				expect(MiseEnPage.tactile(autre, false)).to.equal(false)
			end
		end)
	end)

	describe("etiquette", function()
		local HAUTEURS = { 240, 360, 480, 600, 720, 900, 1080, 1440, 2160 }
		local CHAMPS = { 20, 30, 40, 55, 70, 90 }

		it("a une taille en pixels bornée, quel que soit l'écran", function()
			for _, hauteur in HAUTEURS do
				local e = MiseEnPage.etiquette(hauteur, 70)
				expect(e.largeur >= 120 and e.largeur <= 188).to.equal(true)
				expect(e.hauteur).to.equal(e.largeur / 2)
			end
		end)

		it(
			"est plus petite qu'avant la v2 (150 à 220 px de large, 0,32 de la hauteur d'écran) : 85 % au plus",
			function()
				for _, hauteur in HAUTEURS do
					local avant = math.clamp(hauteur * 0.32, 150, 220)
					expect(MiseEnPage.etiquette(hauteur, 70).largeur <= 0.86 * avant).to.equal(true)
				end
			end
		)

		it("borne la distance où l'étiquette disparaît, au moins 45 studs", function()
			expect(MiseEnPage.DISTANCE_MIN).to.equal(45)
			for _, hauteur in HAUTEURS do
				for _, champ in CHAMPS do
					local d = MiseEnPage.etiquette(hauteur, champ).distanceMax
					expect(d >= MiseEnPage.DISTANCE_MIN and d <= MiseEnPage.DISTANCE_MAX).to.equal(true)
				end
			end
		end)

		it("ne baisse pas la distance quand l'écran grandit", function()
			for _, champ in CHAMPS do
				local avant = 0
				for hauteur = 200, 2400, 10 do
					local d = MiseEnPage.etiquette(hauteur, champ).distanceMax
					expect(d >= avant - 1e-9).to.equal(true)
					avant = d
				end
			end
		end)

		it("augmente la distance quand le champ de vision se resserre", function()
			for _, hauteur in HAUTEURS do
				local avant = 0
				for champ = 90, 20, -5 do
					local d = MiseEnPage.etiquette(hauteur, champ).distanceMax
					expect(d >= avant - 1e-9).to.equal(true)
					avant = d
				end
			end
			-- La monotonie ne doit pas être celle d'une valeur constante.
			expect(MiseEnPage.etiquette(1080, 20).distanceMax > MiseEnPage.etiquette(1080, 90).distanceMax).to.equal(
				true
			)
			expect(MiseEnPage.etiquette(2160, 70).distanceMax > MiseEnPage.etiquette(240, 70).distanceMax).to.equal(
				true
			)
		end)

		it("ne laisse pas deux étiquettes voisines se recouvrir quand les bornes ne jouent pas", function()
			local actifs, plancher = 0, 0
			for _, hauteur in HAUTEURS do
				for _, champ in CHAMPS do
					local e = MiseEnPage.etiquette(hauteur, champ)
					local focale = (hauteur / 2) / math.tan(math.rad(champ) / 2)
					local ecartPixels = focale * MiseEnPage.ECART_BOUTONS / e.distanceMax
					if e.distanceMax > MiseEnPage.DISTANCE_MIN and e.distanceMax < MiseEnPage.DISTANCE_MAX then
						actifs += 1
						expect(ecartPixels >= e.largeur - 1e-6).to.equal(true)
					elseif e.distanceMax == MiseEnPage.DISTANCE_MIN then
						plancher += 1 -- compromis accepté : léger chevauchement possible avant 45 studs
					end
				end
			end
			-- Garde-fou : le test doit réellement exercer les cas où la distance vient du calcul.
			expect(actifs > 0).to.equal(true)
			expect(plancher > 0).to.equal(true)
		end)

		it("suppose un écart entre boutons que la parcelle respecte", function()
			local Disposition = require(ReplicatedStorage.Partage.Disposition)
			local plusPetit = math.huge
			for idA, a in Disposition.BOUTONS do
				for idB, b in Disposition.BOUTONS do
					if idA < idB then
						local dx, dz = a.position.x - b.position.x, a.position.z - b.position.z
						plusPetit = math.min(plusPetit, math.sqrt(dx * dx + dz * dz))
					end
				end
			end
			expect(MiseEnPage.ECART_BOUTONS <= plusPetit + 1e-6).to.equal(true)
		end)
	end)

	describe("niveauxParHauteur (boutons de l'immeuble)", function()
		local Disposition = require(ReplicatedStorage.Partage.Disposition)
		local function tous()
			local p = {}
			for id, b in Disposition.BOUTONS do
				p[id] = b.position
			end
			for _, plan in Disposition.ETAGES do
				for id, b in plan.boutons do
					p[id] = b.position
				end
			end
			return p
		end

		it("donne un niveau 0 ou 1 à chaque bouton, étage compris (11 boutons de l'étage 1 dont etage_1)", function()
			local niveaux = MiseEnPage.niveauxParHauteur(tous(), MiseEnPage.SEUIL_VOISINS)
			local nombre = 0
			for id in tous() do
				nombre += 1
				expect(niveaux[id] == 0 or niveaux[id] == 1).to.equal(true)
			end
			expect(nombre > 40).to.equal(true)
			expect(niveaux.etage_1 ~= nil and niveaux.atelier_drones ~= nil and niveaux.noyau_quantique ~= nil).to.equal(
				true
			)
		end)

		it("traite le rez-de-chaussée comme avant : les boutons de l'étage ne changent rien en bas", function()
			local seul = {}
			for id, b in Disposition.BOUTONS do
				seul[id] = { x = b.position.x, z = b.position.z }
			end
			local avant = MiseEnPage.niveauxEtiquettes(seul, MiseEnPage.SEUIL_VOISINS)
			local reduitesAvant = MiseEnPage.etiquettesReduites(seul, avant, MiseEnPage.SEUIL_VOISINS)
			local niveaux, reduites = MiseEnPage.niveauxParHauteur(tous(), MiseEnPage.SEUIL_VOISINS)
			for id, niveau in avant do
				expect(niveaux[id]).to.equal(niveau)
				expect(reduites[id] == true).to.equal(reduitesAvant[id] == true)
			end
		end)

		it("alterne les deux hauteurs entre les machines de l'étage (12 studs d'écart)", function()
			local niveaux = MiseEnPage.niveauxParHauteur(tous(), MiseEnPage.SEUIL_VOISINS)
			local machines =
				{ "atelier_drones", "atelier_androides", "atelier_mechas", "atelier_titans", "forge_colosses" }
			for rang = 1, #machines - 1 do
				expect(niveaux[machines[rang]] ~= niveaux[machines[rang + 1]]).to.equal(true)
			end
		end)

		it(
			"ne mélange pas les sols : un bouton d'étage n'a pas pour voisin celui qui est 20 studs plus bas",
			function()
				-- etage_1 est posé au rez-de-chaussée, au pied de l'escalier (y = 0) : il se compte avec le bas.
				local p = { haut = { x = 0, y = 20, z = 0 }, bas = { x = 0, y = 0, z = 0 } }
				local niveaux = MiseEnPage.niveauxParHauteur(p, MiseEnPage.SEUIL_VOISINS)
				expect(niveaux.haut).to.equal(0)
				expect(niveaux.bas).to.equal(0)
			end
		)

		it("suppose un écart entre boutons de l'étage que MiseEnPage.ECART_BOUTONS respecte", function()
			local plus = math.huge
			for _, plan in Disposition.ETAGES do
				for a, pa in plan.boutons do
					for b, pb in plan.boutons do
						if a < b and pa.position.y == pb.position.y then
							plus = math.min(
								plus,
								math.sqrt((pa.position.x - pb.position.x) ^ 2 + (pa.position.z - pb.position.z) ^ 2)
							)
						end
					end
				end
			end
			expect(MiseEnPage.ECART_BOUTONS <= plus + 1e-6).to.equal(true)
		end)
	end)

	describe("niveauxEtiquettes", function()
		local Disposition = require(ReplicatedStorage.Partage.Disposition)
		local function positions()
			local p = {}
			for id, b in Disposition.BOUTONS do
				p[id] = { x = b.position.x, z = b.position.z }
			end
			return p
		end
		local function distance(a, b)
			return math.sqrt((a.x - b.x) ^ 2 + (a.z - b.z) ^ 2)
		end

		it("n'a que deux hauteurs, 0 et 1", function()
			for _, niveau in MiseEnPage.niveauxEtiquettes(positions(), MiseEnPage.SEUIL_VOISINS) do
				expect(niveau == 0 or niveau == 1).to.equal(true)
			end
		end)

		it("donne des hauteurs différentes à la rangée à 8 studs et à presque tous les voisins", function()
			local p = positions()
			local niveaux = MiseEnPage.niveauxEtiquettes(p, MiseEnPage.SEUIL_VOISINS)
			local paires, huit, memes = 0, 0, 0
			for a, pa in p do
				for b, pb in p do
					if a < b and distance(pa, pb) < MiseEnPage.SEUIL_VOISINS then
						paires += 1
						if niveaux[a] == niveaux[b] then
							memes += 1
						end
						if math.abs(distance(pa, pb) - MiseEnPage.ECART_BOUTONS) < 1e-6 then
							huit += 1
						end
					end
				end
			end
			expect(paires > 0 and huit > 0).to.equal(true) -- le test exerce de vraies paires
			expect(memes * 5 <= paires).to.equal(true) -- au plus une paire proche sur cinq reste à la même hauteur
			-- Disposition : seconde branche, z = -22 + 8 * rang, x = 12.
			expect(niveaux.vernis ~= niveaux.calibrage).to.equal(true)
			expect(niveaux.calibrage ~= niveaux.programmation).to.equal(true)
		end)

		it("réduit toute étiquette trop proche d'une voisine de même hauteur, et elle seule", function()
			local p = positions()
			local niveaux = MiseEnPage.niveauxEtiquettes(p, MiseEnPage.SEUIL_VOISINS)
			local reduites = MiseEnPage.etiquettesReduites(p, niveaux, MiseEnPage.SEUIL_VOISINS)
			local nombre = 0
			for a, pa in p do
				local voisine = false
				for b, pb in p do
					if a ~= b and niveaux[a] == niveaux[b] and distance(pa, pb) < MiseEnPage.SEUIL_VOISINS then
						voisine = true
					end
				end
				expect(reduites[a] == true).to.equal(voisine)
				if voisine then
					nombre += 1
				end
			end
			expect(nombre > 0 and nombre <= 8).to.equal(true) -- il en reste, mais peu (6 aujourd'hui)
			expect(MiseEnPage.ECHELLE_REDUITE < 1 and MiseEnPage.ECHELLE_REDUITE >= 0.5).to.equal(true)
		end)

		it("est le même à chaque appel, quel que soit l'ordre d'itération", function()
			local a = MiseEnPage.niveauxEtiquettes(positions(), MiseEnPage.SEUIL_VOISINS)
			local inverse = {}
			local ids = {}
			for id in positions() do
				table.insert(ids, id)
			end
			table.sort(ids, function(x, y)
				return x > y
			end)
			local p = positions()
			for _, id in ids do
				inverse[id] = p[id]
			end
			local b = MiseEnPage.niveauxEtiquettes(inverse, MiseEnPage.SEUIL_VOISINS)
			for id, niveau in a do
				expect(b[id]).to.equal(niveau)
			end
		end)

		it(
			"pose le niveau 0 juste sous la hauteur des yeux, au-dessus du bouton (centre du bouton à 0,25 stud du sol)",
			function()
				local centre = 0.25 + MiseEnPage.hauteurEtiquette(0, 720, 70) -- studs au-dessus du sol
				expect(centre < MiseEnPage.HAUTEUR_YEUX).to.equal(true)
				expect(centre > MiseEnPage.HAUTEUR_YEUX - 2).to.equal(true)
			end
		)

		it("tient chaque étiquette dans l'écran, caméra à hauteur des yeux, de 12 à 20 studs", function()
			-- Le haut de l'étiquette (centre + demi-hauteur en pixels) ne dépasse pas le haut de l'écran : le joueur la lit
			-- sans lever la caméra (caméra horizontale à la hauteur des yeux, même modèle que le test précédent).
			local niveaux = MiseEnPage.niveauxEtiquettes(positions(), MiseEnPage.SEUIL_VOISINS)
			local verifies = 0
			for _, hauteur in { 338, 402, 548, 768, 819, 1080 } do
				for _, champ in { 55, 70, 90 } do
					local focale = (hauteur / 2) / math.tan(math.rad(champ) / 2)
					local pixels = MiseEnPage.etiquette(hauteur, champ).hauteur
					for _, niveau in niveaux do
						do
							local haut = 0.25
								+ MiseEnPage.hauteurEtiquette(niveau, hauteur, champ)
								- MiseEnPage.HAUTEUR_YEUX
							for dist = 12, MiseEnPage.DISTANCE_PRIX, 2 do
								verifies += 1
								expect(focale * haut / dist + pixels / 2 <= hauteur / 2 + 1e-6).to.equal(true)
							end
						end
					end
				end
			end
			expect(verifies > 0).to.equal(true)
		end)

		it(
			"sur le Galaxy A06 (705 x 338), caméra par défaut : toutes les étiquettes visibles tiennent dans l'écran",
			function()
				local p = positions()
				local niveaux = MiseEnPage.niveauxEtiquettes(p, MiseEnPage.SEUIL_VOISINS)
				local reduites = MiseEnPage.etiquettesReduites(p, niveaux, MiseEnPage.SEUIL_VOISINS)
				local hauteur, champ = 338, 70
				local focale = (hauteur / 2) / math.tan(math.rad(champ) / 2)
				local mesure = MiseEnPage.etiquette(hauteur, champ)
				local verifiees = 0
				for id, niveau in niveaux do
					local demi = mesure.hauteur / 2 * (if reduites[id] then MiseEnPage.ECHELLE_REDUITE else 1)
					local dessus = 0.25 + MiseEnPage.hauteurEtiquette(niveau, hauteur, champ) - MiseEnPage.HAUTEUR_YEUX
					-- De 8 studs (le joueur au pied du bouton, caméra derrière lui) jusqu'à la distance où l'étiquette disparaît.
					local dist = 8
					while dist <= mesure.distanceMax do
						verifiees += 1
						expect(focale * dessus / dist + demi <= hauteur / 2 + 1e-6).to.equal(true) -- haut
						expect(focale * dessus / dist - demi >= -hauteur / 2 - 1e-6).to.equal(true) -- bas
						dist += 1
					end
				end
				expect(verifiees > 0).to.equal(true)
			end
		)

		it("garde deux niveaux au plus (les étiquettes ne montent pas trop haut)", function()
			local haut = 0
			for _, niveau in MiseEnPage.niveauxEtiquettes(positions(), MiseEnPage.SEUIL_VOISINS) do
				haut = math.max(haut, niveau)
			end
			expect(haut).to.equal(1)
		end)

		it(
			"sépare deux étiquettes voisines de hauteurs différentes d'au moins la hauteur d'une étiquette, de 12 à 20 studs",
			function()
				local p = positions()
				local niveaux = MiseEnPage.niveauxEtiquettes(p, MiseEnPage.SEUIL_VOISINS)
				for _, hauteur in { 360, 402, 768, 819, 1080 } do
					for _, champ in { 55, 70, 90 } do
						local pas = MiseEnPage.pasEtiquette(hauteur, champ)
						local focale = (hauteur / 2) / math.tan(math.rad(champ) / 2)
						local pixels = MiseEnPage.etiquette(hauteur, champ).hauteur
						for a, pa in p do
							for b, pb in p do
								if
									a < b
									and niveaux[a] ~= niveaux[b]
									and distance(pa, pb) < MiseEnPage.SEUIL_VOISINS
								then
									local ecart = math.abs(niveaux[a] - niveaux[b]) * pas
									for dist = 12, MiseEnPage.DISTANCE_PRIX, 2 do
										-- écart vertical à l'écran, en pixels, au moins la hauteur d'une étiquette
										expect(ecart * focale / dist >= pixels - 1e-6).to.equal(true)
									end
								end
							end
						end
					end
				end
			end
		)
	end)
end
