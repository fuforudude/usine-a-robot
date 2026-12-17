-- L'ascenseur (spec 2026-12-17-etage-2-ascenseur, critère 4) : file des arrêts, trajet en douceur, demandes validées,
-- joueur coincé dans le puits.
return function()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local ServerScriptService = game:GetService("ServerScriptService")
	local Disposition = require(ReplicatedStorage.Partage.Disposition)
	local Reglages = require(ReplicatedStorage.Partage.Reglages)
	local Cabine = require(ServerScriptService.Serveur.Cabine)

	local REGLAGES, ASCENSEUR = Reglages.ASCENSEUR, Disposition.ASCENSEUR

	local function presque(a, b)
		return math.abs(a - b) < 1e-6
	end

	-- Fait avancer la cabine par pas de 0,05 s jusqu'à `fin` ; rend les événements { quand, evenement, niveau }.
	local function derouler(etat, debut, fin)
		local evenements = {}
		local t = debut
		while t <= fin do
			local _, evenement = Cabine.avancer(etat, t)
			if evenement then
				table.insert(evenements, { quand = t, evenement = evenement, niveau = etat.arrivee or etat.niveau })
			end
			t += 0.05
		end
		return evenements
	end

	describe("Les arrêts", function()
		it("dessert les trois niveaux : rez-de-chaussée, étage 1, étage 2", function()
			expect(Cabine.niveaux()).to.equal(3)
			expect(Cabine.decalage(0)).to.equal(0)
			expect(Cabine.decalage(1)).to.equal(Disposition.ETAGES[1].hauteur)
			expect(Cabine.decalage(2)).to.equal(Disposition.ETAGES[2].hauteur)
		end)

		it("attend au rez-de-chaussée, portes ouvertes, et part dès la première demande", function()
			local etat = Cabine.neuve(100)
			expect(etat.niveau).to.equal(0)
			expect(etat.arrivee).never.to.be.ok()
			expect(Cabine.demander(etat, 2)).to.equal(true)
			local decalage, evenement = Cabine.avancer(etat, 100)
			expect(evenement).to.equal("depart")
			expect(decalage).to.equal(0)
			expect(etat.arrivee).to.equal(2)
		end)

		it("arrive au bout de sa durée, exactement au niveau demandé", function()
			local etat = Cabine.neuve(0)
			Cabine.demander(etat, 2)
			local evenements = derouler(etat, 0, 20)
			expect(#evenements).to.equal(2)
			expect(evenements[2].evenement).to.equal("arrivee")
			expect(math.abs(evenements[2].quand - Cabine.duree(0, 2)) <= 0.05 + 1e-9).to.equal(true)
			expect(etat.niveau).to.equal(2)
			expect(Cabine.avancer(etat, 21)).to.equal(Cabine.decalage(2))
		end)

		it("ignore le niveau où elle est arrêtée, celui qu'elle vise et un niveau déjà demandé", function()
			local etat = Cabine.neuve(0)
			expect(Cabine.demander(etat, 0)).to.equal(false)
			expect(Cabine.demander(etat, 1)).to.equal(true)
			expect(Cabine.demander(etat, 1)).to.equal(false)
			Cabine.avancer(etat, 0) -- part vers 1
			expect(Cabine.demander(etat, 1)).to.equal(false)
			expect(Cabine.demander(etat, 0)).to.equal(true) -- le niveau de départ, une fois partie
			expect(#etat.file).to.equal(1)
		end)

		it(
			"sert les demandes dans l'ordre, portes ouvertes Reglages.ASCENSEUR.attente secondes à chaque arrêt",
			function()
				local etat = Cabine.neuve(0)
				Cabine.demander(etat, 2)
				Cabine.demander(etat, 1)
				local evenements = derouler(etat, 0, 40)
				local niveaux = {}
				for _, e in evenements do
					if e.evenement == "arrivee" then
						table.insert(niveaux, e.niveau)
					end
				end
				expect(table.concat(niveaux, ",")).to.equal("2,1")
				-- arrivée à 2, puis départ vers 1 au bout de l'attente, pas avant
				expect(evenements[3].evenement).to.equal("depart")
				expect(evenements[3].quand - evenements[2].quand >= REGLAGES.attente - 1e-9).to.equal(true)
				expect(evenements[3].quand - evenements[2].quand <= REGLAGES.attente + 0.05 + 1e-9).to.equal(true)
			end
		)

		it("ne part pas tant qu'un joueur occupe le seuil, et part dès qu'il est libre", function()
			local etat = Cabine.neuve(0)
			Cabine.demander(etat, 2)
			local libre = false
			local function peutPartir()
				return libre
			end
			for t = 0, 20 do
				local decalage, evenement = Cabine.avancer(etat, t, peutPartir)
				expect(evenement).never.to.be.ok()
				expect(decalage).to.equal(0)
			end
			expect(etat.arrivee).never.to.be.ok()
			libre = true
			local _, evenement = Cabine.avancer(etat, 21, peutPartir)
			expect(evenement).to.equal("depart")
			expect(etat.arrivee).to.equal(2)
		end)

		it("ne consulte le seuil qu'au moment de partir", function()
			local etat = Cabine.neuve(0)
			local appels = 0
			local function peutPartir()
				appels += 1
				return true
			end
			Cabine.avancer(etat, 0, peutPartir) -- aucune demande
			expect(appels).to.equal(0)
			Cabine.demander(etat, 1)
			Cabine.avancer(etat, 0, peutPartir)
			expect(appels).to.equal(1)
			Cabine.avancer(etat, 0.5, peutPartir) -- en trajet
			expect(appels).to.equal(1)
		end)

		it("n'ouvre la porte qu'une fois la cabine réellement à l'arrêt visé", function()
			expect(Cabine.calee(Cabine.decalage(1), 1)).to.equal(true)
			expect(Cabine.calee(Cabine.decalage(1) - 0.05, 1)).to.equal(true)
			expect(Cabine.calee(Cabine.decalage(1) - 2, 1)).to.equal(false)
			expect(Cabine.calee(0, 2)).to.equal(false)
			expect(Cabine.calee(0 / 0, 0)).to.equal(false)
		end)

		it("reprend à l'arrêt visé quand son bâtiment revient, sans les anciennes demandes", function()
			local etat = Cabine.neuve(0)
			Cabine.demander(etat, 2)
			Cabine.avancer(etat, 0)
			Cabine.demander(etat, 1)
			Cabine.reprendre(etat, 1)
			expect(etat.niveau).to.equal(2)
			expect(etat.arrivee).never.to.be.ok()
			expect(#etat.file).to.equal(0)
		end)
	end)

	describe("Le trajet en douceur", function()
		it(
			"monte et descend sans à-coup : vitesse nulle au départ et à l'arrivée, au plus la vitesse réglée",
			function()
				for _, trajet in { { 0, 2 }, { 2, 0 }, { 0, 1 }, { 2, 1 } } do
					local a, b = trajet[1], trajet[2]
					local duree = Cabine.duree(a, b)
					local dt = 0.01
					local pire = 0
					local t = 0
					while t + dt <= duree do
						local v = math.abs(Cabine.hauteur(a, b, t + dt) - Cabine.hauteur(a, b, t)) / dt
						pire = math.max(pire, v)
						t += dt
					end
					expect(pire <= REGLAGES.vitesse + 1e-6).to.equal(true)
					expect(pire >= REGLAGES.vitesse * 0.99).to.equal(true)
					local debut = math.abs(Cabine.hauteur(a, b, dt) - Cabine.hauteur(a, b, 0)) / dt
					local fin = math.abs(Cabine.hauteur(a, b, duree) - Cabine.hauteur(a, b, duree - dt)) / dt
					expect(debut < REGLAGES.vitesse * 0.01 and fin < REGLAGES.vitesse * 0.01).to.equal(true)
					expect(presque(Cabine.hauteur(a, b, 0), Cabine.decalage(a))).to.equal(true)
					expect(presque(Cabine.hauteur(a, b, duree + 5), Cabine.decalage(b))).to.equal(true)
				end
			end
		)

		it("ne dépasse jamais l'arrêt visé ni ne passe sous l'arrêt de départ", function()
			local duree = Cabine.duree(0, 2)
			local precedent = -1
			for i = 0, 100 do
				local h = Cabine.hauteur(0, 2, duree * i / 100)
				expect(h >= precedent and h >= 0 and h <= Cabine.decalage(2)).to.equal(true)
				precedent = h
			end
		end)

		it("relie le rez-de-chaussée à l'étage 2 en moins de 10 s", function()
			print(
				string.format(
					"[Ascenseur] rez -> étage 2 : %.1f s, rez -> étage 1 : %.1f s",
					Cabine.duree(0, 2),
					Cabine.duree(0, 1)
				)
			)
			expect(Cabine.duree(0, 2) < 10).to.equal(true)
		end)
	end)

	describe("Les demandes des joueurs", function()
		it("accepte un bouton proche, la première fois ou après le délai", function()
			expect(Cabine.refus(1, 3, nil, 10)).never.to.be.ok()
			expect(Cabine.refus(2, REGLAGES.portee, 10 - REGLAGES.delaiDemande, 10)).never.to.be.ok()
		end)

		it("refuse un niveau qui n'existe pas ou mal formé", function()
			for _, niveau in { -1, 3, 1.5, "1", nil, 0 / 0, math.huge, {} } do
				expect(Cabine.refus(niveau, 1, nil, 10)).to.equal("niveau")
			end
		end)

		it("refuse un bouton trop loin, ou une distance absurde", function()
			expect(Cabine.refus(1, REGLAGES.portee + 50, nil, 10)).to.equal("trop_loin")
			expect(Cabine.refus(1, 0 / 0, nil, 10)).to.equal("trop_loin")
			expect(Cabine.refus(1, math.huge, nil, 10)).to.equal("trop_loin")
		end)

		it("refuse une demande trop rapprochée de la précédente du même joueur", function()
			expect(Cabine.refus(1, 1, 10, 10 + REGLAGES.delaiDemande / 2)).to.equal("trop_souvent")
		end)
	end)

	describe("Le choix d'un niveau depuis la cabine (ChoisirNiveau)", function()
		local servis = Cabine.niveaux() - 1 -- étages achetés : tous les niveaux

		it("accepte un niveau desservi, depuis la cabine, la première fois ou après le délai", function()
			expect(Cabine.refusChoix(1, 2, nil, 10, servis)).never.to.be.ok()
			expect(Cabine.refusChoix(2, REGLAGES.porteeCabine, 10 - REGLAGES.delaiDemande, 10, servis)).never.to.be.ok()
		end)

		it("refuse un niveau mal formé ou qui n'existe pas", function()
			for _, niveau in { -1, 3, 1.5, "1", nil, 0 / 0, math.huge, -math.huge, {}, true } do
				expect(Cabine.refusChoix(niveau, 1, nil, 10, servis)).to.equal("niveau")
			end
		end)

		it("refuse un niveau pas encore desservi (étage pas acheté)", function()
			expect(Cabine.refusChoix(2, 1, nil, 10, 1)).to.equal("non_desservi")
			expect(Cabine.refusChoix(1, 1, nil, 10, 0)).to.equal("non_desservi")
			expect(Cabine.refusChoix(0, 1, nil, 10, 0)).never.to.be.ok() -- le rez-de-chaussée l'est toujours
			expect(Cabine.refusChoix(1, 1, nil, 10, 1)).never.to.be.ok()
		end)

		it("refuse un joueur hors de la cabine, ou une distance absurde", function()
			expect(Cabine.refusChoix(1, REGLAGES.porteeCabine + 10, nil, 10, servis)).to.equal("trop_loin")
			expect(Cabine.refusChoix(1, 0 / 0, nil, 10, servis)).to.equal("trop_loin")
			expect(Cabine.refusChoix(1, math.huge, nil, 10, servis)).to.equal("trop_loin")
		end)

		it("refuse une demande trop rapprochée de la précédente du même joueur", function()
			expect(Cabine.refusChoix(1, 1, 10, 10 + REGLAGES.delaiDemande / 2, servis)).to.equal("trop_souvent")
		end)

		it("refuse un nombre d'étages absurde (jamais de niveau accepté sur une valeur douteuse)", function()
			expect(Cabine.refusChoix(1, 1, nil, 10, 0 / 0)).to.equal("non_desservi")
		end)

		it("est plus strict qu'un bouton ordinaire : la cabine, pas le palier voisin", function()
			expect(REGLAGES.porteeCabine < REGLAGES.portee + 4).to.equal(true)
			local loin = REGLAGES.porteeCabine + 1
			expect(Cabine.refusChoix(1, loin, nil, 10, servis)).to.equal("trop_loin")
			expect(Cabine.refus(1, loin, nil, 10)).never.to.be.ok()
		end)

		it("la cabine d'un niveau non servi n'est pas appelée par un palier non plus", function()
			expect(Cabine.refus(2, 1, nil, 10, 1)).to.equal("non_desservi")
			expect(Cabine.refus(2, 1, nil, 10)).never.to.be.ok()
		end)
	end)

	describe("Le puits", function()
		local taille = ASCENSEUR.cabine

		it("laisse tranquille un joueur dans la cabine, ou hors de la cage", function()
			expect(Cabine.coince(0, 3, 0)).to.equal(false)
			expect(Cabine.coince(2, taille.y - 0.5, -2)).to.equal(false)
			expect(Cabine.coince(taille.x, -10, 0)).to.equal(false) -- sur le palier, devant la porte
			expect(Cabine.coince(0, -10, taille.z + 2)).to.equal(false)
		end)

		it("repère un joueur sous la cabine ou sur son toit, dans le puits", function()
			expect(Cabine.coince(0, -5, 0)).to.equal(true)
			expect(Cabine.coince(1, taille.y + 3, -1)).to.equal(true)
		end)
	end)
end
