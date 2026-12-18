-- Plan des parcelles : rien ne se chevauche, tout tient dans la parcelle, tout achat a sa place.
return function()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local Disposition = require(ReplicatedStorage.Partage.Disposition)
	local Reglages = require(ReplicatedStorage.Partage.Reglages)

	local function presque(a, b)
		return math.abs(a - b) < 1e-6
	end

	-- Rectangle au sol d'un emplacement (la taille est déjà donnée selon les axes de la parcelle). Avec `enHauteur`, il
	-- porte aussi sa hauteur (y1, y2) : deux pièces qui se superposent au sol sans se toucher en hauteur (l'enseigne posée
	-- sur le mur avant) ne se chevauchent pas.
	local function rectangle(nom, position, taille, enHauteur)
		return {
			nom = nom,
			x1 = position.x - taille.x / 2,
			x2 = position.x + taille.x / 2,
			z1 = position.z - taille.z / 2,
			z2 = position.z + taille.z / 2,
			y1 = if enHauteur then position.y else nil,
			y2 = if enHauteur then position.y + taille.y else nil,
		}
	end

	local function seTouchent(a, b)
		if a.y1 and b.y1 and (a.y1 >= b.y2 or b.y1 >= a.y2) then
			return false
		end
		return a.x1 < b.x2 and b.x1 < a.x2 and a.z1 < b.z2 and b.z1 < a.z2
	end

	-- Le ou les rectangles pleins d'un bâtiment : un mur à ouverture (le mur avant, que le portail comble) est en deux
	-- pans, de part et d'autre de l'ouverture.
	local function rectanglesBatiment(nom, batiment)
		local plein = rectangle(nom, batiment.position, batiment.taille, true)
		local ouverture = batiment.ouverture
		if not ouverture then
			return { plein }
		end
		local trou = rectangle("ouverture", ouverture.position, ouverture.taille)
		local gauche, droite = table.clone(plein), table.clone(plein)
		gauche.nom, gauche.x2 = `{nom} (pan gauche)`, trou.x1
		droite.nom, droite.x1 = `{nom} (pan droit)`, trou.x2
		return { gauche, droite }
	end

	local function verifierSansChevauchement(rectangles)
		for i, a in rectangles do
			for j = i + 1, #rectangles do
				if seTouchent(a, rectangles[j]) then
					error(`{a.nom} chevauche {rectangles[j].nom}`)
				end
			end
		end
	end

	local function emprises()
		local liste = {
			rectangle("vente", Disposition.VENTE.position, Disposition.VENTE.taille),
			rectangle("enseigne", Disposition.ENSEIGNE.position, Disposition.ENSEIGNE.taille, true),
			rectangle("apparition", Disposition.APPARITION.position, Disposition.APPARITION.taille),
			rectangle("collecteur", Disposition.COLLECTEUR.position, Disposition.COLLECTEUR.taille),
			rectangle("bouton etage_1", Disposition.bouton("etage_1").position, Disposition.bouton("etage_1").taille),
		}
		for id, batiment in Disposition.BATIMENTS do
			for _, r in rectanglesBatiment(`bâtiment {id}`, batiment) do
				table.insert(liste, r)
			end
		end
		for id, bouton in Disposition.BOUTONS do
			table.insert(liste, rectangle(`bouton {id}`, bouton.position, bouton.taille))
		end
		return liste
	end

	local function rectanglesTapis()
		local liste = {}
		local points, largeur = Disposition.TAPIS.points, Disposition.TAPIS.largeur
		for i = 1, #points - 1 do
			local a, b = points[i], points[i + 1]
			table.insert(liste, {
				nom = `tapis {i}`,
				x1 = math.min(a.x, b.x) - largeur / 2,
				x2 = math.max(a.x, b.x) + largeur / 2,
				z1 = math.min(a.z, b.z) - largeur / 2,
				z2 = math.max(a.z, b.z) + largeur / 2,
			})
		end
		return liste
	end

	-- Ce qui est posé sur le sol d'un étage (0 : rez-de-chaussée, sans ses décors fixes : voir emprises) : vente,
	-- bâtiments (cage de l'ascenseur comprise, à l'étage 2), boutons de ce sol (dont celui de l'étage du dessus).
	local function emprisesDeLEtage(n)
		local chaine = Disposition.chaine(n)
		local y = if n == 0 then 0 else Disposition.ETAGES[n].hauteur
		local liste = { rectangle(`vente (étage {n})`, chaine.vente.position, chaine.vente.taille) }
		for id, batiment in chaine.batiments do
			table.insert(liste, rectangle(`bâtiment {id}`, batiment.position, batiment.taille))
		end
		local boutons = table.clone(chaine.boutons)
		local dessus = Disposition.ETAGES[n + 1]
		if dessus then
			local id = Reglages.ETAGES[n + 1].id
			boutons[id] = dessus.boutons[id]
		end
		for id, bouton in boutons do
			if bouton.position.y == y then
				table.insert(liste, rectangle(`bouton {id}`, bouton.position, bouton.taille))
			end
		end
		return liste
	end

	local function tapisDeLEtage(n)
		local liste = {}
		local tapis = Disposition.chaine(n).tapis
		local points, largeur = tapis.points, tapis.largeur
		for i = 1, #points - 1 do
			local a, b = points[i], points[i + 1]
			table.insert(liste, {
				nom = `tapis {i} (étage {n})`,
				x1 = math.min(a.x, b.x) - largeur / 2,
				x2 = math.max(a.x, b.x) + largeur / 2,
				z1 = math.min(a.z, b.z) - largeur / 2,
				z2 = math.max(a.z, b.z) + largeur / 2,
			})
		end
		return liste
	end

	-- Palier d'arrivée de l'escalier de l'étage n : là où il débouche sur le plancher, 5 studs libres
	-- (outils/monde/controler.luau).
	local function palierDe(n)
		local plan = Disposition.ETAGES[n]
		local t = rectangle(`palier (étage {n})`, plan.tremie.position, plan.tremie.taille)
		t.x1, t.x2 = t.x2, t.x2 + 5
		return t
	end

	describe("Catalogue et plan", function()
		it("donnent un bâtiment à chaque achat, et rien de plus", function()
			for _, achat in Reglages.ACHATS do
				expect(Disposition.BATIMENTS[achat.id]).to.be.ok()
			end
			for id in Disposition.BATIMENTS do
				expect(Reglages.PAR_ID[id]).to.be.ok()
			end
		end)

		it("donnent un bouton à chaque achat payant, et pas à l'achat offert", function()
			for _, achat in Reglages.ACHATS do
				expect(Disposition.BOUTONS[achat.id] ~= nil).to.equal(achat.prix > 0)
			end
			for id in Disposition.BOUTONS do
				expect(Reglages.PAR_ID[id]).to.be.ok()
			end
		end)

		it("ne placent sur le tapis que générateurs et améliorateurs", function()
			for _, achat in Reglages.ACHATS do
				local distance = Disposition.BATIMENTS[achat.id].distanceTapis
				local genre = achat.effet.genre
				expect(distance ~= nil).to.equal(genre == "generateur" or genre == "ameliorateur")
			end
		end)
	end)

	-- Spec 2026-12-17-progression-parallele : 4 décorations par niveau, 3 discrètes et la 4e qui se voit de loin. Leur
	-- place hors des chaînes, des escaliers, des trémies et de la cage est vérifiée avec le reste (chevauchements, tapis,
	-- escaliers, ascenseur) ; leur hauteur, par « La hauteur utile ».
	describe("Les décorations", function()
		local DISCRETE = { x = 4, y = 6, z = 4 } -- encombrement maximal d'une décoration discrète
		local GRANDE = 12 -- studs de haut au moins pour la 4e

		for niveau = 0, #Disposition.ETAGES do
			it(
				`niveau {niveau} : un bâtiment et un bouton par décoration, 3 discrètes, la 4e grande et la plus haute`,
				function()
					local decorations = {}
					for _, achat in Reglages.catalogue(niveau) do
						if achat.categorie == "decoration" then
							table.insert(decorations, achat.id)
						end
					end
					expect(#decorations).to.equal(4)
					local chaine = Disposition.chaine(niveau)
					local hauteur = if niveau == 0 then 0 else Disposition.ETAGES[niveau].hauteur
					local grande = chaine.batiments[decorations[4]]
					expect(grande.taille.y >= GRANDE).to.equal(true)
					for rang, id in decorations do
						local batiment, bouton = chaine.batiments[id], chaine.boutons[id]
						expect(batiment ~= nil and bouton ~= nil).to.equal(true)
						expect(batiment.position.y).to.equal(hauteur)
						expect(bouton.position.y).to.equal(hauteur)
						expect(batiment.distanceTapis).never.to.be.ok()
						-- le bureau du rez-de-chaussée existait avant la spec : il garde sa taille
						if rang < 4 and id ~= "bureau" then
							local t = batiment.taille
							if t.x > DISCRETE.x or t.y > DISCRETE.y or t.z > DISCRETE.z then
								error(`{id} n'est pas discrète : {t.x} x {t.y} x {t.z}`)
							end
						end
						if rang < 4 then
							expect(batiment.taille.y < grande.taille.y).to.equal(true)
						end
					end
				end
			)
		end
	end)

	describe("Une parcelle", function()
		it("n'a aucun chevauchement entre bâtiments, boutons, vente, enseigne et apparition", function()
			verifierSansChevauchement(emprises())
		end)

		it("ne laisse que les améliorateurs enjamber le tapis", function()
			for _, emprise in emprises() do
				local id = string.match(emprise.nom, "^bâtiment ([%w_]+)")
				local enjambe = id ~= nil and Reglages.PAR_ID[id].effet.genre == "ameliorateur"
				local touche = false
				for _, troncon in rectanglesTapis() do
					touche = touche or seTouchent(emprise, troncon)
				end
				if touche ~= enjambe then
					error(`{emprise.nom} : touche le tapis = {touche}, attendu = {enjambe}`)
				end
			end
		end)

		it("contient tout", function()
			local liste = emprises()
			for _, troncon in rectanglesTapis() do
				table.insert(liste, troncon)
			end
			local demiX, demiZ = Disposition.TAILLE_PARCELLE.x / 2, Disposition.TAILLE_PARCELLE.z / 2
			for _, r in liste do
				if r.x1 < -demiX or r.x2 > demiX or r.z1 < -demiZ or r.z2 > demiZ then
					error(`{r.nom} sort de la parcelle`)
				end
			end
		end)
	end)

	-- Le mur avant, sa porte et la hauteur utile (spec 2026-12-16-collecteur-rythme, « Décors et murs »).
	describe("Le mur avant du rez-de-chaussée", function()
		local mur = Disposition.BATIMENTS.mur_avant
		local PORTE = Disposition.PORTE
		local VITESSE_MARCHE = 16 -- studs/s : la marche par défaut de Roblox

		it("ferme le côté de l'entrée comme le mur du fond ferme l'autre, sans rien dépasser du plan", function()
			expect(mur).to.be.ok()
			local fond = Disposition.BATIMENTS.mur_fond
			expect(mur.position.x).to.equal(fond.position.x)
			expect(mur.position.z).to.equal(-fond.position.z)
			expect(mur.taille.x).to.equal(fond.taille.x)
			expect(mur.taille.y).to.equal(fond.taille.y)
			expect(mur.taille.z).to.equal(fond.taille.z)
			expect(mur.lacet).to.equal(0)
			expect(mur.distanceTapis).never.to.be.ok()
			expect(Disposition.BOUTONS.mur_avant).to.be.ok()
		end)

		it("laisse une porte de 6 studs au moins de large et 7 de haut, dans son ouverture, au sol", function()
			expect(PORTE).to.be.ok()
			expect(PORTE.taille.x >= 6 and PORTE.taille.y >= 7).to.equal(true)
			expect(PORTE.position.y).to.equal(0)
			local ouverture = rectangle("ouverture", mur.ouverture.position, mur.ouverture.taille)
			local porte = rectangle("porte", PORTE.position, PORTE.taille)
			expect(ouverture.x1 <= porte.x1 and porte.x2 <= ouverture.x2).to.equal(true)
			expect(ouverture.z1 <= porte.z1 and porte.z2 <= ouverture.z2).to.equal(true)
			-- l'ouverture est dans le mur, bord à bord de part et d'autre
			local plein = rectangle("mur", mur.position, mur.taille)
			expect(plein.x1 < ouverture.x1 and ouverture.x2 < plein.x2).to.equal(true)
			expect(plein.z1 <= ouverture.z1 and ouverture.z2 <= plein.z2).to.equal(true)
		end)

		it(
			"a sa porte dans l'axe du chemin d'entrée : de la place à l'apparition, puis à la plaque du collecteur",
			function()
				local depart, collecteur = Disposition.APPARITION.position, Disposition.COLLECTEUR.position
				local plaque = { x = collecteur.x, z = collecteur.z - 1.8 } -- devant le coffre (outils/monde/Parcelles.luau)
				-- Le chemin prolongé en arrière jusqu'au mur coupe le mur dans la porte, avec un stud de marge de chaque côté.
				local part = (PORTE.position.z - depart.z) / (plaque.z - depart.z)
				local xAuMur = depart.x + (plaque.x - depart.x) * part
				expect(xAuMur - 1 >= PORTE.position.x - PORTE.taille.x / 2).to.equal(true)
				expect(xAuMur + 1 <= PORTE.position.x + PORTE.taille.x / 2).to.equal(true)
				-- la place est dans l'axe de l'apparition : on entre tout droit
				expect(math.abs(PORTE.position.x - depart.x) <= PORTE.taille.x / 2 - 1).to.equal(true)
				-- mesure de la QA : de l'entrée à la plaque, environ 5,2 s à pied
				local metres = math.sqrt((plaque.x - depart.x) ^ 2 + (plaque.z - depart.z) ^ 2)
				expect(math.abs(metres / VITESSE_MARCHE - 5.2) < 0.1).to.equal(true)
			end
		)

		it("ne coupe ni l'apparition ni la plaque, ni l'escalier et son palier", function()
			for _, pan in rectanglesBatiment("mur avant", mur) do
				expect(
					seTouchent(
						pan,
						rectangle("apparition", Disposition.APPARITION.position, Disposition.APPARITION.taille)
					)
				).to.equal(false)
				expect(
					seTouchent(
						pan,
						rectangle("collecteur", Disposition.COLLECTEUR.position, Disposition.COLLECTEUR.taille)
					)
				).to.equal(false)
				local escalier = Disposition.ETAGES[1].escalier
				expect(seTouchent(pan, rectangle("escalier", escalier.position, escalier.taille))).to.equal(false)
			end
		end)

		it("pose son bouton côté parcelle, à côté de la porte et pas dans son passage", function()
			local bouton =
				rectangle("bouton", Disposition.BOUTONS.mur_avant.position, Disposition.BOUTONS.mur_avant.taille)
			expect(bouton.z1 >= mur.position.z + mur.taille.z / 2).to.equal(true)
			expect(seTouchent(bouton, rectangle("porte", PORTE.position, PORTE.taille))).to.equal(false)
			-- passage libre devant la porte, jusqu'à l'apparition : aucun bouton, aucun bâtiment entre les deux
			local couloir = {
				nom = "couloir",
				x1 = PORTE.position.x - PORTE.taille.x / 2,
				x2 = PORTE.position.x + PORTE.taille.x / 2,
				z1 = PORTE.position.z - PORTE.taille.z / 2,
				z2 = Disposition.APPARITION.position.z,
			}
			-- le portail et l'enseigne, posée sur lui (y = 14 à 19), enjambent le passage
			for _, r in emprises() do
				if r.nom ~= "apparition" and r.nom ~= "enseigne" and not string.find(r.nom, "portail", 1, true) then
					expect(seTouchent(r, couloir)).to.equal(false)
				end
			end
		end)

		it(
			"n'a aucun bouton dans le couloir d'entrée : de la porte à l'apparition, 3 studs de marge de chaque côté",
			function()
				-- Le joueur entre n'importe où dans la largeur de la porte, puis traverse l'apparition : rien à fouler
				-- sans le vouloir. Au-delà commence l'usine (boutons des améliorateurs devant le tapis), où il va exprès.
				local MARGE = 3
				local a = Disposition.APPARITION
				local couloir = {
					nom = "couloir d'entrée",
					x1 = PORTE.position.x - PORTE.taille.x / 2 - MARGE,
					x2 = PORTE.position.x + PORTE.taille.x / 2 + MARGE,
					z1 = PORTE.position.z - PORTE.taille.z / 2,
					z2 = a.position.z + a.taille.z / 2,
				}
				local boutons = {}
				for id, b in Disposition.BOUTONS do
					table.insert(boutons, rectangle(`bouton {id}`, b.position, b.taille))
				end
				table.insert(
					boutons,
					rectangle(
						"bouton etage_1",
						Disposition.bouton("etage_1").position,
						Disposition.bouton("etage_1").taille
					)
				)
				for _, r in boutons do
					if seTouchent(r, couloir) then
						error(`{r.nom} est dans le couloir d'entrée`)
					end
				end
			end
		)

		it("pose l'enseigne dans l'ouverture, sur le portail : face à la place, jusque sous le plancher", function()
			local e = Disposition.ENSEIGNE
			local portail = Disposition.BATIMENTS.portail
			expect(e.position.y).to.equal(portail.position.y + portail.taille.y)
			expect(e.position.y + e.taille.y).to.equal(Disposition.hauteurUtile(0))
			-- elle comble la largeur de l'ouverture, dans le plan du mur : rien ne la cache depuis la place
			local r = rectangle("enseigne", e.position, e.taille)
			local o = rectangle("ouverture", mur.ouverture.position, mur.ouverture.taille)
			expect(presque(r.x1, o.x1) and presque(r.x2, o.x2) and presque(r.z1, o.z1)).to.equal(true)
		end)

		it(
			"monte, comme les autres murs du bas, jusque sous le plancher de l'étage 1 : plus de vide entre les deux",
			function()
				for _, id in { "mur_gauche", "mur_droit", "mur_fond", "mur_avant" } do
					local b = Disposition.BATIMENTS[id]
					expect(b.position.y + b.taille.y).to.equal(Disposition.ETAGES[1].plancher.position.y)
				end
				expect(mur.ouverture.taille.y).to.equal(mur.taille.y)
			end
		)
	end)

	describe("La hauteur utile", function()
		it("va du sol jusque sous le plancher de l'étage du dessus", function()
			local plan = Disposition.ETAGES[1]
			expect(Disposition.hauteurUtile(0)).to.equal(plan.plancher.position.y)
			expect(Disposition.hauteurUtile(0) + plan.plancher.taille.y).to.equal(plan.hauteur)
		end)

		it("est la même au dernier étage, qui n'a rien au-dessus : celle de l'étage du dessous", function()
			expect(Disposition.hauteurUtile(#Disposition.ETAGES)).to.equal(
				Disposition.hauteurUtile(#Disposition.ETAGES - 1)
			)
		end)

		it("refuse un étage sans plan au lieu de redescendre sans fin", function()
			for _, etage in { -1, 0.5, #Disposition.ETAGES + 1 } do
				expect(pcall(Disposition.hauteurUtile, etage)).to.equal(false)
			end
			-- sans aucun étage, le rez-de-chaussée n'a pas de plafond : erreur aussi
			local etages = Disposition.ETAGES
			local sauves = table.clone(etages)
			table.clear(etages)
			local ok = pcall(Disposition.hauteurUtile, 0)
			for i, plan in sauves do
				etages[i] = plan
			end
			expect(ok).to.equal(false)
			expect(Disposition.hauteurUtile(0)).to.equal(Disposition.ETAGES[1].plancher.position.y)
		end)

		it("contient tous les bâtiments, murs et décors, de chaque niveau (sauf la cage de l'ascenseur)", function()
			for n = 0, #Disposition.ETAGES do
				for id, batiment in Disposition.chaine(n).batiments do
					if id ~= Disposition.ASCENSEUR.id and batiment.taille.y > Disposition.hauteurUtile(n) then
						error(`{id} dépasse la hauteur utile de l'étage {n}`)
					end
				end
			end
		end)

		it("fait monter les murs de l'étage 1 jusque sous le plancher de l'étage 2, sans vide", function()
			for _, cote in { "gauche", "droit", "fond", "avant" } do
				local mur = Disposition.ETAGES[1].batiments[`mur_{cote}_etage_1`]
				expect(mur.position.y + mur.taille.y).to.equal(Disposition.ETAGES[2].plancher.position.y)
			end
			expect(Disposition.hauteurUtile(1)).to.equal(19)
		end)
	end)

	describe("Le tapis", function()
		local points = Disposition.TAPIS.points

		it("commence et finit aux bons points", function()
			local debut = Disposition.pointTapis(0)
			local fin = Disposition.pointTapis(Disposition.longueurTapis())
			expect(presque(debut.x, points[1].x) and presque(debut.z, points[1].z)).to.equal(true)
			expect(presque(fin.x, points[#points].x) and presque(fin.z, points[#points].z)).to.equal(true)
			expect(Disposition.longueurTapis()).to.equal(168)
		end)

		it("pose les pièces sur le dessus de la bande", function()
			for _, distance in { -5, 0, 50, 64, 100, 168, 1e6 } do
				expect(Disposition.pointTapis(distance).y).to.equal(Disposition.TAPIS.dessus)
			end
		end)

		it("ne sort pas de ses bouts", function()
			expect(presque(Disposition.pointTapis(-5).z, points[1].z)).to.equal(true)
			expect(presque(Disposition.pointTapis(1e6).z, points[#points].z)).to.equal(true)
		end)

		it("passe sous chaque améliorateur, à sa distance", function()
			for _, achat in Reglages.ACHATS do
				if achat.effet.genre == "ameliorateur" then
					local batiment = Disposition.BATIMENTS[achat.id]
					local point = Disposition.pointTapis(batiment.distanceTapis)
					expect(presque(point.x, batiment.position.x)).to.equal(true)
					expect(presque(point.z, batiment.position.z)).to.equal(true)
					-- l'avant de l'améliorateur (-Z local) suit le sens du tapis
					local suite = Disposition.pointTapis(batiment.distanceTapis + 1)
					local angle = math.rad(batiment.lacet)
					expect(presque(suite.x - point.x, -math.sin(angle))).to.equal(true)
					expect(presque(suite.z - point.z, -math.cos(angle))).to.equal(true)
				end
			end
		end)

		it("reçoit la pièce de chaque générateur en face de lui", function()
			for _, achat in Reglages.ACHATS do
				if achat.effet.genre == "generateur" then
					local batiment = Disposition.BATIMENTS[achat.id]
					local point = Disposition.pointTapis(batiment.distanceTapis)
					expect(presque(point.z, batiment.position.z)).to.equal(true)
					expect(math.abs(point.x - batiment.position.x)).to.equal(8)
					-- l'avant du générateur (-Z local) regarde le tapis
					local avantX = -math.sin(math.rad(batiment.lacet))
					expect(avantX * (point.x - batiment.position.x) > 0).to.equal(true)
				end
			end
		end)

		it("vend à la bouche de la vente, dans son axe, après le bout du tapis", function()
			local longueur = Disposition.longueurTapis()
			local vente = Disposition.distanceVente()
			expect(vente > longueur).to.equal(true)
			expect(vente - longueur < Disposition.VENTE.taille.z).to.equal(true)
			-- Le dernier tronçon va en +Z, au même x que la vente : l'avant du robot touche la bouche à ce point.
			local fin = Disposition.pointTapis(longueur)
			expect(presque(fin.x, Disposition.VENTE.position.x)).to.equal(true)
			local avantRobot = fin.z + (vente - longueur) + 1.2
			expect(avantRobot < Disposition.VENTE.position.z and avantRobot > Disposition.VENTE.position.z - 0.5).to.equal(
				true
			)
		end)

		it("décale d'au moins un robot les générateurs face à face, sans franchir une porte", function()
			local depots: { number } = {}
			local premierAmeliorateur = math.huge
			for _, achat in Reglages.ACHATS do
				local batiment = Disposition.BATIMENTS[achat.id]
				if achat.effet.genre == "generateur" then
					table.insert(depots, Disposition.departTapis(achat.id))
					expect(Disposition.departTapis(achat.id) >= batiment.distanceTapis).to.equal(true)
				elseif achat.effet.genre == "ameliorateur" then
					premierAmeliorateur = math.min(premierAmeliorateur, batiment.distanceTapis)
				end
			end
			table.sort(depots)
			for i = 2, #depots do
				expect(depots[i] - depots[i - 1] >= 3 - 1e-9).to.equal(true)
			end
			expect(depots[#depots] < premierAmeliorateur).to.equal(true)
		end)

		it("fait passer toute pièce avant tous les améliorateurs", function()
			local dernierDepot, premierAmeliorateur = 0, math.huge
			for _, achat in Reglages.ACHATS do
				local distance = Disposition.BATIMENTS[achat.id].distanceTapis
				if achat.effet.genre == "generateur" then
					dernierDepot = math.max(dernierDepot, distance)
				elseif achat.effet.genre == "ameliorateur" then
					premierAmeliorateur = math.min(premierAmeliorateur, distance)
				end
			end
			expect(dernierDepot < premierAmeliorateur).to.equal(true)
		end)
	end)

	describe("Tous les étages", function()
		it(
			"donne un plan à chaque étage des réglages, un bâtiment et un bouton à chaque achat, un bouton à l'étage",
			function()
				expect(#Reglages.ETAGES > 0).to.equal(true)
				for n, etage in Reglages.ETAGES do
					local plan = Disposition.ETAGES[n]
					expect(plan).to.be.ok()
					expect(Disposition.bouton(etage.id)).to.be.ok()
					for _, achat in etage.achats do
						expect(plan.batiments[achat.id]).to.be.ok()
						expect(plan.boutons[achat.id]).to.be.ok()
					end
				end
			end
		)
	end)

	for numero = 1, #Disposition.ETAGES do
		describe(`L'étage {numero}`, function()
			local plan = Disposition.ETAGES[numero]
			local h = plan.hauteur
			local sol = if numero == 1 then 0 else Disposition.ETAGES[numero - 1].hauteur -- sol de l'étage du dessous
			local idEtage = Reglages.ETAGES[numero].id

			local function emprisesEtage()
				return emprisesDeLEtage(numero)
			end

			local function tapisEtage()
				return tapisDeLEtage(numero)
			end

			it(
				"donne un bâtiment et un bouton à chaque achat de l'étage, et un bouton à l'étage lui-même",
				function()
					for _, achat in Reglages.ETAGES[numero].achats do
						expect(plan.batiments[achat.id]).to.be.ok()
						expect(plan.boutons[achat.id]).to.be.ok()
						expect(Disposition.batiment(achat.id)).to.equal(plan.batiments[achat.id])
						expect(Disposition.bouton(achat.id)).to.equal(plan.boutons[achat.id])
					end
					expect(Disposition.bouton(idEtage).position.y).to.equal(sol) -- sur l'étage du dessous
					expect(Disposition.bouton("presse_engrenages")).to.equal(Disposition.BOUTONS.presse_engrenages)
					expect(Disposition.batiment("inconnu")).never.to.be.ok()
				end
			)

			it("n'a aucun chevauchement sur son plancher, et rien dans la trémie de l'escalier", function()
				local liste = emprisesEtage()
				table.insert(liste, rectangle("trémie", plan.tremie.position, plan.tremie.taille))
				verifierSansChevauchement(liste)
				for _, troncon in tapisEtage() do
					expect(seTouchent(troncon, rectangle("trémie", plan.tremie.position, plan.tremie.taille))).to.equal(
						false
					)
				end
			end)

			it("ne laisse que les portes enjamber le tapis de l'étage, et tient sur le plancher", function()
				local plancher = rectangle("plancher", plan.plancher.position, plan.plancher.taille)
				local liste = emprisesEtage()
				for _, emprise in liste do
					local id = string.match(emprise.nom, "^bâtiment (.+)$")
					local enjambe = id ~= nil and Reglages.PAR_ID[id].effet.genre == "ameliorateur"
					local touche = false
					for _, troncon in tapisEtage() do
						touche = touche or seTouchent(emprise, troncon)
					end
					if touche ~= enjambe then
						error(`{emprise.nom} : touche le tapis = {touche}, attendu = {enjambe}`)
					end
				end
				for _, troncon in tapisEtage() do
					table.insert(liste, troncon)
				end
				for _, r in liste do
					if r.x1 < plancher.x1 or r.x2 > plancher.x2 or r.z1 < plancher.z1 or r.z2 > plancher.z2 then
						error(`{r.nom} sort du plancher`)
					end
				end
			end)

			it(
				"a la même emprise que le bas : toute la surface entre les faces intérieures des murs du rez-de-chaussée",
				function()
					local plancher = rectangle("plancher", plan.plancher.position, plan.plancher.taille)
					local B = Disposition.BATIMENTS
					local g, d =
						rectangle("g", B.mur_gauche.position, B.mur_gauche.taille),
						rectangle("d", B.mur_droit.position, B.mur_droit.taille)
					local f, a =
						rectangle("f", B.mur_fond.position, B.mur_fond.taille),
						rectangle("a", B.mur_avant.position, B.mur_avant.taille)
					expect(plancher.x1).to.equal(g.x2)
					expect(plancher.x2).to.equal(d.x1)
					expect(plancher.z1).to.equal(a.z2)
					expect(plancher.z2).to.equal(f.z1)
				end
			)

			it("pose son plancher au-dessus de tout le bas qu'il couvre, et tient dans la parcelle", function()
				local plancher = rectangle("plancher", plan.plancher.position, plan.plancher.taille)
				expect(plan.plancher.position.y + plan.plancher.taille.y).to.equal(h)
				for id, batiment in Disposition.chaine(numero - 1).batiments do
					if seTouchent(plancher, rectangle(id, batiment.position, batiment.taille)) then
						if batiment.position.y + batiment.taille.y > plan.plancher.position.y then
							error(`{id} traverse le plancher de l'étage`)
						end
					end
				end
				local demiX, demiZ = Disposition.TAILLE_PARCELLE.x / 2, Disposition.TAILLE_PARCELLE.z / 2
				expect(
					plancher.x1 >= -demiX and plancher.x2 <= demiX and plancher.z1 >= -demiZ and plancher.z2 <= demiZ
				).to.equal(true)
			end)

			it("a un escalier qui monte du sol à l'étage, sous la trémie, sans rien toucher en bas", function()
				local escalier = plan.escalier
				expect(escalier.position.y).to.equal(sol)
				expect(escalier.taille.y).to.equal(h - sol)
				local r = rectangle("escalier", escalier.position, escalier.taille)
				local t = rectangle("trémie", plan.tremie.position, plan.tremie.taille)
				expect(presque(r.x1, t.x1) and presque(r.x2, t.x2) and presque(r.z1, t.z1) and presque(r.z2, t.z2)).to.equal(
					true
				)
				local liste = if numero == 1 then emprises() else emprisesDeLEtage(numero - 1)
				for _, troncon in tapisDeLEtage(numero - 1) do
					table.insert(liste, troncon)
				end
				table.insert(
					liste,
					rectangle(`bouton {idEtage}`, plan.boutons[idEtage].position, plan.boutons[idEtage].taille)
				)
				if numero > 1 then -- la trémie et le palier de l'étage du dessous
					local dessous = Disposition.ETAGES[numero - 1]
					table.insert(liste, rectangle("trémie du dessous", dessous.tremie.position, dessous.tremie.taille))
					table.insert(liste, palierDe(numero - 1))
				end
				for _, emprise in liste do
					if seTouchent(r, emprise) then
						error(`l'escalier chevauche {emprise.nom}`)
					end
				end
			end)

			local function palier()
				return palierDe(numero)
			end

			local MURS = {}
			for _, cote in { "gauche", "droit", "fond", "avant" } do
				table.insert(MURS, `mur_{cote}_etage_{numero}`)
			end

			it("a ses quatre murs sur son plancher, dans la hauteur utile, qui ne se chevauchent pas", function()
				local plancher = rectangle("plancher", plan.plancher.position, plan.plancher.taille)
				local liste = {}
				for _, id in MURS do
					local mur = plan.batiments[id]
					expect(mur).to.be.ok()
					expect(mur.distanceTapis).never.to.be.ok()
					expect(mur.position.y).to.equal(h) -- posé sur le plancher
					expect(mur.taille.y <= Disposition.hauteurUtile(numero)).to.equal(true)
					local r = rectangle(id, mur.position, mur.taille)
					expect(r.x1 >= plancher.x1 and r.x2 <= plancher.x2 and r.z1 >= plancher.z1 and r.z2 <= plancher.z2).to.equal(
						true
					)
					table.insert(liste, r)
				end
				verifierSansChevauchement(liste)
				-- le mur de gauche est à gauche, celui de droite à droite, celui du fond au fond, l'avant à l'avant
				local g, d = plan.batiments[MURS[1]].position, plan.batiments[MURS[2]].position
				local f, a = plan.batiments[MURS[3]].position, plan.batiments[MURS[4]].position
				expect(g.x < 0 and d.x > 0 and f.z > 0 and a.z < 0).to.equal(true)
			end)

			it("ne laisse aucun mur gêner l'arrivée de l'escalier : ni trémie, ni escalier, ni palier", function()
				local zones = {
					rectangle("trémie", plan.tremie.position, plan.tremie.taille),
					rectangle("escalier", plan.escalier.position, plan.escalier.taille),
					palier(),
				}
				for _, id in MURS do
					local mur = plan.batiments[id]
					for _, zone in zones do
						if seTouchent(rectangle(id, mur.position, mur.taille), zone) then
							error(`{id} empiète sur {zone.nom}`)
						end
					end
				end
			end)

			it("laisse le palier libre de tout bâtiment, bouton et tapis de l'étage", function()
				for _, emprise in emprisesEtage() do
					if seTouchent(emprise, palier()) then
						error(`{emprise.nom} empiète sur le palier`)
					end
				end
				for _, troncon in tapisEtage() do
					expect(seTouchent(troncon, palier())).to.equal(false)
				end
			end)

			it("a un bouton par mur, sur le plancher, à côté de son mur et loin du palier", function()
				for _, id in MURS do
					local bouton = plan.boutons[id]
					expect(bouton).to.be.ok()
					expect(bouton.position.y).to.equal(h)
				end
				local gauche, droite = plan.boutons[MURS[1]], plan.boutons[MURS[2]]
				expect(gauche.position.x < plan.tapis.points[1].x and droite.position.x > plan.tapis.points[4].x).to.equal(
					true
				)
				expect(plan.boutons[MURS[3]].position.z > plan.vente.position.z).to.equal(true)
				expect(plan.boutons[MURS[4]].position.z < plan.tapis.points[2].z).to.equal(true)
			end)

			it(
				"a un tapis comme celui du bas : générateurs en face, portes dessus, toute pièce avant toute porte",
				function()
					local dernierDepot, premiere = 0, math.huge
					expect(Disposition.pointTapis(0, numero).y).to.equal(plan.tapis.dessus)
					expect(plan.tapis.dessus).to.equal(h + Disposition.TAPIS.dessus)
					for _, achat in Reglages.ETAGES[numero].achats do
						local batiment = plan.batiments[achat.id]
						if achat.effet.genre ~= "generateur" and achat.effet.genre ~= "ameliorateur" then
							expect(batiment.distanceTapis).never.to.be.ok() -- un mur, une arme ou une potion n'est pas sur le tapis
							continue
						end
						local point = Disposition.pointTapis(batiment.distanceTapis, numero)
						if achat.effet.genre == "generateur" then
							expect(presque(point.z, batiment.position.z)).to.equal(true)
							expect(math.abs(point.x - batiment.position.x)).to.equal(8)
							expect(-math.sin(math.rad(batiment.lacet)) * (point.x - batiment.position.x) > 0).to.equal(
								true
							)
							dernierDepot = math.max(dernierDepot, batiment.distanceTapis)
						else
							expect(presque(point.x, batiment.position.x) and presque(point.z, batiment.position.z)).to.equal(
								true
							)
							local suite = Disposition.pointTapis(batiment.distanceTapis + 1, numero)
							local angle = math.rad(batiment.lacet)
							expect(presque(suite.x - point.x, -math.sin(angle))).to.equal(true)
							expect(presque(suite.z - point.z, -math.cos(angle))).to.equal(true)
							premiere = math.min(premiere, batiment.distanceTapis)
						end
					end
					expect(dernierDepot < premiere).to.equal(true)
					local fin = Disposition.pointTapis(Disposition.longueurTapis(numero), numero)
					expect(presque(fin.z + 5, plan.vente.position.z)).to.equal(true)
				end
			)
		end)
	end

	describe("L'ascenseur", function()
		local A = Disposition.ASCENSEUR
		local cage = rectangle("cage de l'ascenseur", A.cage.position, A.cage.taille)

		it(
			"est un achat de l'étage 2 dont la cage est le bâtiment, avec un bouton sur le plancher de l'étage 2",
			function()
				local plan = Disposition.ETAGES[2]
				expect(Reglages.ETAGE_DE[A.id]).to.equal(2)
				expect(plan.batiments[A.id].position).to.equal(A.cage.position)
				expect(plan.batiments[A.id].taille).to.equal(A.cage.taille)
				expect(plan.boutons[A.id].position.y).to.equal(plan.hauteur)
				expect(seTouchent(rectangle("bouton", plan.boutons[A.id].position, plan.boutons[A.id].taille), cage)).to.equal(
					false
				)
			end
		)

		it("dessert trois niveaux : le rez-de-chaussée, l'étage 1 et l'étage 2", function()
			expect(#A.arrets).to.equal(3)
			expect(A.arrets[1]).to.equal(0)
			expect(A.arrets[2]).to.equal(Disposition.ETAGES[1].hauteur)
			expect(A.arrets[3]).to.equal(Disposition.ETAGES[2].hauteur)
			expect(#A.paliers).to.equal(3)
		end)

		it(
			"a une cage du sol au-dessus du dernier arrêt, dans la base, et une cabine qui y glisse avec du jeu",
			function()
				expect(A.cage.position.y).to.equal(0)
				expect(A.cage.taille.y >= A.arrets[3] + A.cabine.y + 1).to.equal(true)
				local interieur = Disposition.INTERIEUR
				expect(A.cage.taille.y <= interieur.position.y + interieur.taille.y).to.equal(true)
				local plancher = Disposition.ETAGES[1].plancher
				local r = rectangle("plancher", plancher.position, plancher.taille)
				expect(cage.x1 >= r.x1 and cage.x2 <= r.x2 and cage.z1 >= r.z1 and cage.z2 <= r.z2).to.equal(true)
				-- 0,5 stud de jeu de chaque côté, parois de la cage comprises (0,5 au plus)
				expect(A.cage.taille.x - A.cabine.x >= 2 and A.cage.taille.z - A.cabine.z >= 2).to.equal(true)
				expect(A.porte.hauteur <= A.cabine.y - 1 and A.porte.largeur <= A.cabine.z).to.equal(true)
			end
		)

		it("a un palier libre devant sa porte (côté -X) à chaque niveau", function()
			for n, palier in A.paliers do
				expect(palier.position.y).to.equal(A.arrets[n])
				local r = rectangle("palier", palier.position, palier.taille)
				expect(r.x2).to.equal(cage.x1)
				expect(
					r.z1 <= A.cage.position.z - A.porte.largeur / 2 and r.z2 >= A.cage.position.z + A.porte.largeur / 2
				).to.equal(true)
			end
		end)

		-- Ce que la cage et chaque palier ne doivent pas toucher, au niveau n (0 : rez-de-chaussée).
		local function obstacles(n)
			local liste = if n == 0 then emprises() else emprisesDeLEtage(n)
			for _, troncon in tapisDeLEtage(n) do
				table.insert(liste, troncon)
			end
			if n == 0 then
				local e = Disposition.ETAGES[1].escalier
				table.insert(liste, rectangle("escalier de l'étage 1", e.position, e.taille))
			else
				local plan = Disposition.ETAGES[n]
				table.insert(liste, rectangle(`trémie (étage {n})`, plan.tremie.position, plan.tremie.taille))
				table.insert(liste, palierDe(n))
				local dessus = Disposition.ETAGES[n + 1]
				if dessus then
					table.insert(
						liste,
						rectangle(`escalier de l'étage {n + 1}`, dessus.escalier.position, dessus.escalier.taille)
					)
				end
			end
			return liste
		end

		it(
			"ne gêne ni chaîne, ni escalier, ni trémie, ni palier, ni bouton, à aucun niveau, et son palier non plus",
			function()
				for n = 0, #Disposition.ETAGES do
					for _, r in obstacles(n) do
						if not string.find(r.nom, A.id, 1, true) then
							if seTouchent(cage, r) then
								error(`la cage touche {r.nom} (niveau {n})`)
							end
							local palier = A.paliers[n + 1]
							if seTouchent(rectangle("palier", palier.position, palier.taille), r) then
								error(`le palier de l'ascenseur touche {r.nom} (niveau {n})`)
							end
						end
					end
				end
			end
		)
	end)

	describe("Les arènes", function()
		it("une par parcelle, hors du terrain, sans se chevaucher", function()
			expect(#Disposition.ARENES).to.equal(Reglages.PARCELLES)
			local taille = Disposition.ARENE.taille
			local liste = {}
			for numero, origine in Disposition.ARENES do
				expect(math.abs(origine.z) - taille.z / 2 > Disposition.TERRAIN.z / 2).to.equal(true)
				table.insert(liste, rectangle(`arène {numero}`, origine, taille))
			end
			verifierSansChevauchement(liste)
		end)

		it(
			"a la place de chaque robot et de la tribune dans l'arène, assez d'emplacements pour chaque niveau",
			function()
				local arene = Disposition.ARENE
				expect(#arene.joueurs).to.equal(Reglages.COMBAT.equipe)
				expect(#arene.ennemis).to.equal(Reglages.COMBAT.equipe)
				for _, etape in Reglages.COMBAT.etapes do
					expect(#etape.ennemis <= #arene.ennemis).to.equal(true)
				end
				-- Deux robots voisins (boss compris, à 2 x echelle) ne se touchent pas : 2,4 studs de côté à l'échelle 1.
				local cote = 2.4 * arene.echelle
				for _, liste in { arene.joueurs, arene.ennemis } do
					for k = 2, #liste do
						expect(math.abs(liste[k].x - liste[1].x) >= cote * 1.5 + 1).to.equal(true)
					end
				end
				for _, liste in { arene.joueurs, arene.ennemis } do
					for _, p in liste do
						expect(math.abs(p.x) <= arene.taille.x / 2 and math.abs(p.z) <= arene.taille.z / 2).to.equal(
							true
						)
					end
				end
			end
		)
	end)

	describe("Le plan du monde", function()
		local function rectangleMonde(numero)
			local demi = { x = Disposition.TAILLE_PARCELLE.x / 2, y = 0, z = Disposition.TAILLE_PARCELLE.z / 2 }
			local a = Disposition.versMonde(numero, demi)
			local b = Disposition.versMonde(numero, { x = -demi.x, y = 0, z = -demi.z })
			return {
				nom = `parcelle {numero}`,
				x1 = math.min(a.x, b.x),
				x2 = math.max(a.x, b.x),
				z1 = math.min(a.z, b.z),
				z2 = math.max(a.z, b.z),
			}
		end

		it("a autant de parcelles que le réglage", function()
			expect(#Disposition.PARCELLES).to.equal(Reglages.PARCELLES)
		end)

		it("n'a aucun chevauchement entre parcelles et place centrale, et tient sur le terrain", function()
			local liste = { rectangle("place", { x = 0, z = 0 }, Disposition.PLACE) }
			for numero in Disposition.PARCELLES do
				table.insert(liste, rectangleMonde(numero))
			end
			verifierSansChevauchement(liste)
			local terrain = Disposition.TERRAIN
			for _, r in liste do
				expect(math.max(-r.x1, r.x2) <= terrain.x / 2 and math.max(-r.z1, r.z2) <= terrain.z / 2).to.equal(true)
			end
		end)

		it("tourne l'entrée de chaque parcelle vers la place", function()
			for numero, parcelle in Disposition.PARCELLES do
				local entree = Disposition.versMonde(numero, { x = 0, y = 0, z = -Disposition.TAILLE_PARCELLE.z / 2 })
				expect(math.abs(entree.z) < math.abs(parcelle.position.z)).to.equal(true)
			end
		end)

		it("tourne comme CFrame.Angles(0, lacet, 0)", function()
			-- parcelle 1 : lacet 0 ; parcelle 4 : lacet 180
			local p1, p4 = Disposition.PARCELLES[1], Disposition.PARCELLES[4]
			local m1 = Disposition.versMonde(1, { x = 3, y = 2, z = 5 })
			expect(presque(m1.x, p1.position.x + 3)).to.equal(true)
			expect(presque(m1.y, p1.position.y + 2)).to.equal(true)
			expect(presque(m1.z, p1.position.z + 5)).to.equal(true)
			local m4 = Disposition.versMonde(4, { x = 3, y = 2, z = 5 })
			expect(presque(m4.x, p4.position.x - 3)).to.equal(true)
			expect(presque(m4.z, p4.position.z - 5)).to.equal(true)
		end)
	end)
end
