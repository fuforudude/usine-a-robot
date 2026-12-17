-- Simulation d'une partie, avec la production du serveur (Chaine) et le collecteur (spec 2026-12-16-collecteur-rythme) :
-- l'ordre d'achat prévu (celui du catalogue, puis chaque étage), puis de mauvais ordres, qui doivent rester bornés.
return function()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local ServerScriptService = game:GetService("ServerScriptService")
	local Disposition = require(ReplicatedStorage.Partage.Disposition)
	local Reglages = require(ReplicatedStorage.Partage.Reglages)
	local Regles = require(ReplicatedStorage.Partage.Regles)
	local Chaine = require(ServerScriptService.Serveur.Chaine)
	local ReglesCombat = require(ReplicatedStorage.Partage.ReglesCombat)

	local PAS = 0.1 -- s simulées par itération
	local VITESSE_MARCHE = 16 -- studs/s : la marche par défaut de Roblox
	local PLAQUE = { x = Disposition.COLLECTEUR.position.x, z = Disposition.COLLECTEUR.position.z - 1.8, etage = 0 } -- plaque devant le collecteur (outils/monde/Parcelles.luau)
	local DEPART = { x = Disposition.APPARITION.position.x, z = Disposition.APPARITION.position.z, etage = 0 }
	local ATTENTE_MAX = 30 -- s au plus entre deux achats en jouant activement (spec, critère 4)
	local LIMITE_MAUVAIS_ORDRE = 2 * 3600 -- s

	-- Étage où se trouve le bouton : celui de l'achat, ou celui du dessous pour un bouton d'étage.
	local function etageDuBouton(id)
		local numero = Reglages.ETAGE_PAR_ID[id]
		return if numero then numero - 1 else Reglages.ETAGE_DE[id]
	end

	-- Point { x, z, etage } du bouton de cet achat, dans le plan de la parcelle.
	local function pointBouton(id)
		local position = Disposition.bouton(id).position
		return { x = position.x, z = position.z, etage = etageDuBouton(id) }
	end

	local function distance(a, b)
		return math.sqrt((a.x - b.x) ^ 2 + (a.z - b.z) ^ 2)
	end

	-- Secondes de marche d'un point à l'autre, en ligne droite sur un même étage. D'un étage à l'autre, à pied (l'ascenseur
	-- n'est pas compté : il ne fait que raccourcir) : pour chaque étage franchi, jusqu'au pied de son escalier, la pente
	-- (longueur et hauteur de l'escalier), puis depuis son sommet (l'escalier monte vers +x, Disposition.ETAGES[n].escalier).
	local function trajet(a, b)
		if a.etage == b.etage then
			return distance(a, b) / VITESSE_MARCHE
		end
		local bas, haut = a, b
		if a.etage > b.etage then
			bas, haut = b, a
		end
		local metres, ici = 0, bas
		for n = bas.etage + 1, haut.etage do
			local escalier = Disposition.ETAGES[n].escalier
			local longueur = math.max(escalier.taille.x, escalier.taille.z)
			local pied = { x = escalier.position.x - longueur / 2, z = escalier.position.z }
			metres += distance(ici, pied) + math.sqrt(longueur ^ 2 + escalier.taille.y ^ 2)
			ici = { x = escalier.position.x + longueur / 2, z = escalier.position.z }
		end
		return (metres + distance(ici, haut)) / VITESSE_MARCHE
	end

	-- Le joueur choisit un bouton visible par `choisir(visibles, achats, possibles)` (visibles : dans l'ordre du catalogue,
	-- puis le bouton d'étage, de la forme { id, prix } ; possibles : ceux d'entre eux qu'il paierait en ATTENTE_MAX
	-- secondes au plus, à son revenu du moment, argent et collecteur compris) jusqu'à finir l'étage `dernier` (0 :
	-- rez-de-chaussée). Il joue
	-- activement : si son argent suffit, il va droit au bouton (trajet à pied depuis où il est) ; sinon il va à la plaque du collecteur, la vide
	-- dès que argent + collecteur paient l'achat, puis va au bouton. Les ventes vont au collecteur, jamais à l'argent.
	-- Rend la durée en secondes jusqu'au dernier achat, la plus longue attente entre deux achats (la première comptée
	-- depuis le début de la partie), les achats faits, l'instant de l'achat de chaque étage, la liste des achats (id, attente, instant, revenu juste après)
	-- et, à chaque choix, le nombre de boutons visibles et possibles.
	local function simuler(choisir, dernier)
		local argent, collecteur, temps, dernierAchat, pireAttente = 0, 0, 0, 0, 0
		local achats, etages = Regles.achatsDeDepart(), 0
		local chaine = Chaine.neuve()
		local iteration, cible, achatsEtages, attentes, choix = 0, nil, {}, {}, {}
		local arriveePlaque, achatPrevu, ici = nil, nil, DEPART
		while etages < (dernier or 0) or not Regles.etageComplet(dernier or 0, achats) do
			iteration += 1
			temps = iteration * PAS
			assert(temps < 12 * 3600, "la simulation ne finit pas en 12 h")
			collecteur += Chaine.avancer(chaine, achats, temps)
			if not cible then
				local visibles = {}
				for _, achat in Reglages.CATALOGUE do
					if Regles.boutonVisible(achat.id, achats, etages) then
						table.insert(visibles, achat)
					end
				end
				for _, etage in Reglages.ETAGES do
					if Regles.boutonVisible(etage.id, achats, etages) and dernier and dernier > 0 then
						table.insert(visibles, etage)
					end
				end
				local budget = argent + collecteur + ATTENTE_MAX * Regles.revenuParSeconde(achats)
				local possibles = {}
				for _, achat in visibles do
					if achat.prix <= budget then
						table.insert(possibles, achat)
					end
				end
				table.insert(choix, { visibles = #visibles, possibles = #possibles })
				cible = choisir(visibles, achats, possibles)
				if argent >= cible.prix then
					achatPrevu = dernierAchat + trajet(ici, pointBouton(cible.id))
				else
					arriveePlaque = dernierAchat + trajet(ici, PLAQUE)
				end
			end
			if not achatPrevu and temps >= arriveePlaque and argent + collecteur >= cible.prix then
				argent, collecteur = argent + collecteur, 0
				achatPrevu = temps + trajet(PLAQUE, pointBouton(cible.id))
			end
			if achatPrevu and temps >= achatPrevu then
				assert(Regles.refusAchat(cible.id, argent, achats, etages, 1, 1) == nil, cible.id)
				argent -= cible.prix
				local numero = Reglages.ETAGE_PAR_ID[cible.id]
				if numero then
					etages = numero
					achatsEtages[numero] = temps
				else
					achats[cible.id] = true
				end
				table.insert(attentes, {
					id = cible.id,
					attente = temps - dernierAchat,
					instant = temps,
					revenu = Regles.revenuParSeconde(achats),
				})
				pireAttente = math.max(pireAttente, temps - dernierAchat)
				dernierAchat = temps
				cible, arriveePlaque, achatPrevu, ici = nil, nil, nil, pointBouton(cible.id)
			end
		end
		return temps, pireAttente, achats, achatsEtages, attentes, choix
	end

	-- Le visible de plus petite note (le premier du catalogue en cas d'égalité).
	local function parNote(noter)
		return function(visibles, achats)
			local choisi, meilleure = nil, math.huge
			for _, achat in visibles do
				local note = noter(achat, achats)
				if note < meilleure then
					choisi, meilleure = achat, note
				end
			end
			return choisi
		end
	end

	local ordrePrevu = parNote(function(achat)
		return table.find(Reglages.CATALOGUE, achat) or 0 -- le bouton d'étage n'est visible que seul
	end)

	-- Un mauvais ordre parmi les achats possibles (spec 2026-12-17-progression-parallele : toutes les chaînes sont
	-- visibles, seul le prix freine) : le joueur prend, parmi ce qu'il paierait en 30 s, celui de plus petite note ; s'il
	-- n'y en a aucun, le moins cher des visibles. Un joueur qui attendrait des heures un achat hors de prix (le canon à
	-- plasma dès la première minute) n'est pas simulé : chaque chaîne montre aussi son prochain achat, moins cher.
	local function parmiPossibles(noter)
		local mauvais = parNote(noter)
		local moinsCher = parNote(function(achat)
			return achat.prix
		end)
		return function(visibles, achats, possibles)
			return if #possibles > 0 then mauvais(possibles, achats) else moinsCher(visibles, achats)
		end
	end

	-- Les décors (et les armes) avant les machines, puis par prix croissant (signe 1) ou décroissant (signe -1).
	local function decorsDabord(signe)
		return parmiPossibles(function(achat)
			return (if achat.effet.genre == "decor" or achat.effet.genre == "arme" then -1e12 else 0)
				+ signe * achat.prix
		end)
	end

	local MAUVAIS_ORDRES = {
		["décors d'abord, le moins cher"] = decorsDabord(1),
		["décors d'abord, le plus cher"] = decorsDabord(-1),
		["le plus cher d'abord"] = parmiPossibles(function(achat)
			return -achat.prix
		end),
		["le moins rentable d'abord"] = parmiPossibles(function(achat, achats)
			local apres = table.clone(achats)
			apres[achat.id] = true
			return (Regles.revenuParSeconde(apres) - Regles.revenuParSeconde(achats)) / achat.prix
		end),
		["le moins cher d'abord"] = parNote(function(achat)
			return achat.prix
		end),
	}

	local function afficher(nom, duree, pireAttente)
		print(string.format("[Équilibrage] %s : %.1f min, plus longue attente %.0f s", nom, duree / 60, pireAttente))
	end

	describe("Équilibrage", function()
		it(
			`en jouant activement, jamais plus de {ATTENTE_MAX} s entre deux achats, du premier bouton au dernier du dernier étage`,
			function()
				local dernier = #Reglages.ETAGES
				local duree, pireAttente, achats, achatsEtages, attentes = simuler(ordrePrevu, dernier)
				afficher(`ordre prévu, jusqu'à l'étage {dernier} complet`, duree, pireAttente)
				for numero, instant in achatsEtages do
					print(string.format("[Équilibrage] étage %d acheté à %.1f min", numero, instant / 60))
				end
				print(string.format("[Équilibrage] revenu final %.0f /s", Regles.revenuParSeconde(achats)))
				local pire = attentes[1]
				for _, a in attentes do
					pire = if a.attente > pire.attente then a else pire
				end
				print(string.format("[Équilibrage] attente la plus longue : %s, %.1f s", pire.id, pire.attente))
				for _, a in attentes do
					if a.attente > ATTENTE_MAX then
						error(`{a.id} : {a.attente} s d'attente`)
					end
				end
				expect(pireAttente <= ATTENTE_MAX).to.equal(true)
				expect(#attentes).to.equal(#Reglages.CATALOGUE - 1 + #Reglages.ETAGES) -- tout, sauf l'achat offert
			end
		)

		it(
			"les trajets viennent du plan : à vol d'oiseau en bas, par l'escalier pour monter, dans les deux sens",
			function()
				local pireBas, pireHaut, pire2 = 0, 0, 0
				for id in Disposition.ETAGES[2].boutons do
					local bouton = pointBouton(id)
					expect(math.abs(trajet(PLAQUE, bouton) - trajet(bouton, PLAQUE)) < 1e-9).to.equal(true)
					if bouton.etage == 2 then
						-- par les deux escaliers : plus long que jusqu'au palier de l'étage 1
						local palier = { x = Disposition.ETAGES[1].escalier.position.x + 16, z = 47, etage = 1 }
						expect(trajet(PLAQUE, bouton) > trajet(PLAQUE, palier)).to.equal(true)
						pire2 = math.max(pire2, trajet(PLAQUE, bouton))
					end
				end
				for id in Disposition.BOUTONS do
					local bouton = pointBouton(id)
					expect(trajet(PLAQUE, bouton)).to.equal(trajet(bouton, PLAQUE))
					expect(trajet(PLAQUE, bouton)).to.equal(distance(PLAQUE, bouton) / VITESSE_MARCHE)
					pireBas = math.max(pireBas, trajet(PLAQUE, bouton))
				end
				for id in Disposition.ETAGES[1].boutons do
					local bouton = pointBouton(id)
					expect(trajet(PLAQUE, bouton)).to.equal(trajet(bouton, PLAQUE))
					pireHaut = math.max(pireHaut, trajet(PLAQUE, bouton))
					if bouton.etage == 1 then
						expect(trajet(PLAQUE, bouton) > distance(PLAQUE, bouton) / VITESSE_MARCHE).to.equal(true)
					end
				end
				print(
					string.format(
						"[Équilibrage] plaque au bouton le plus loin : %.1f s en bas, %.1f s à l'étage 1, %.1f s à l'étage 2",
						pireBas,
						pireHaut,
						pire2
					)
				)
				expect(pireBas > 0 and pireHaut > pireBas and pire2 > pireHaut).to.equal(true)
			end
		)

		it(
			"les murs ajoutés (mur avant, les murs des étages 1 et 2) et l'ascenseur sont achetés en moins de 30 s, trajets compris",
			function()
				local _, _, _, _, attentes = simuler(ordrePrevu, #Reglages.ETAGES)
				local MURS = { "mur_avant", "ascenseur" }
				for n = 1, 2 do
					for _, cote in { "gauche", "droit", "fond", "avant" } do
						table.insert(MURS, `mur_{cote}_etage_{n}`)
					end
				end
				for _, id in MURS do
					local attente
					for _, a in attentes do
						if a.id == id then
							attente = a.attente
						end
					end
					local bouton = pointBouton(id)
					print(
						string.format(
							"[Équilibrage] %s : %.0f studs depuis la plaque (%.1f s à pied), attente %.1f s",
							id,
							distance(PLAQUE, bouton),
							trajet(PLAQUE, bouton),
							attente
						)
					)
					expect(attente ~= nil and attente <= ATTENTE_MAX).to.equal(true)
				end
			end
		)

		it(
			"laisse plusieurs achats possibles la plupart du temps : au moins 2 payables en 30 s à 3 choix sur 4",
			function()
				local _, _, _, _, _, choix = simuler(ordrePrevu, #Reglages.ETAGES)
				local plusieurs, visibles, comptes = 0, 0, {}
				for _, c in choix do
					plusieurs += if c.possibles >= 2 then 1 else 0
					visibles += c.visibles
					comptes[c.possibles] = (comptes[c.possibles] or 0) + 1
				end
				local repartition = {}
				for n = 0, 10 do
					if comptes[n] then
						table.insert(repartition, `{n} : {comptes[n]}`)
					end
				end
				print(
					string.format(
						"[Équilibrage] %d choix ; 2 achats possibles ou plus à %.0f %% d'entre eux ; %.1f boutons visibles en moyenne ; achats possibles (nombre : choix) %s",
						#choix,
						100 * plusieurs / #choix,
						visibles / #choix,
						table.concat(repartition, ", ")
					)
				)
				expect(plusieurs / #choix >= 0.75).to.equal(true)
			end
		)

		it("finit le rez-de-chaussée dans l'ordre prévu, prêt pour l'étage 1", function()
			local duree, pireAttente, achats = simuler(ordrePrevu)
			afficher("ordre prévu, rez-de-chaussée", duree, pireAttente)
			expect(Regles.boutonVisible("etage_1", achats, 0)).to.equal(true)
		end)

		for nom, choisir in MAUVAIS_ORDRES do
			it(`reste borné à 2 h dans un mauvais ordre : {nom}`, function()
				local duree, pireAttente = simuler(choisir)
				afficher(nom, duree, pireAttente)
				expect(duree <= LIMITE_MAUVAIS_ORDRE).to.equal(true)
			end)
		end
	end)

	-- Les machines des étages (spec 2026-12-17-armes-etages) : 9 par étage, de plus en plus rentables ; un étage produit
	-- plus que le précédent. Les cinq premières de chaque étage gardent leur valeur d'avant (aucun joueur n'y perd).
	describe("Étages", function()
		local tousBas = {}
		for _, achat in Reglages.ACHATS do
			tousBas[achat.id] = true
		end

		-- Production d'une machine d'un étage quand toutes les portes de cet étage sont achetées.
		local function production(numero, id)
			local achats = { [id] = true }
			for _, achat in Reglages.ETAGES[numero].achats do
				if achat.effet.genre == "ameliorateur" then
					achats[achat.id] = true
				end
			end
			return Regles.revenuParSeconde(achats)
		end

		local function usines(numero)
			local liste = {}
			for _, achat in Reglages.ETAGES[numero].achats do
				if achat.effet.genre == "generateur" then
					table.insert(liste, achat.id)
				end
			end
			return liste
		end

		local chaineRobots = Regles.revenuParSeconde(tousBas)
			- Regles.revenuParSeconde((function()
				local sans = table.clone(tousBas)
				sans.chaine_robots = nil
				return sans
			end)())

		it("la 1re machine de l'étage 1 produit plus que la chaîne de robots du bas, étage complet", function()
			local premiere = production(1, usines(1)[1])
			print(
				string.format(
					"[Équilibrage] chaîne de robots %.0f /s ; étage 1 complet : 1re machine %.0f /s (x%.1f), dernière %.0f /s",
					chaineRobots,
					premiere,
					premiere / chaineRobots,
					production(1, usines(1)[#usines(1)])
				)
			)
			expect(premiere > chaineRobots).to.equal(true)
		end)

		it("chaque machine d'un étage produit plus que la précédente, et l'étage 2 plus que l'étage 1", function()
			for numero = 1, #Reglages.ETAGES do
				local liste = usines(numero)
				expect(#liste).to.equal(9)
				for rang = 2, #liste do
					expect(production(numero, liste[rang]) > production(numero, liste[rang - 1])).to.equal(true)
				end
			end
			local derniere1, premiere2 = production(1, usines(1)[9]), production(2, usines(2)[1])
			print(
				string.format(
					"[Équilibrage] dernière machine de l'étage 1 %.0f /s ; 1re de l'étage 2 %.0f /s ; dernière de l'étage 2 %.0f /s",
					derniere1,
					premiere2,
					production(2, usines(2)[9])
				)
			)
			expect(premiere2 > derniere1).to.equal(true)
		end)
	end)

	-- Les combats (spec 2026-12-16-collecteur-rythme, décisions après l'équilibrage) : la première victoire d'un niveau
	-- rapporte environ un achat, celui que le joueur s'apprête à faire quand le niveau devient accessible.
	describe("Gains des combats", function()
		-- Rang, dans l'ordre du catalogue, du plus fort robot nécessaire à chaque niveau (voir « Équilibrage des
		-- combats » dans ReglesCombat.spec) ; les ranges croissent avec le niveau, donc gagner le niveau est possible
		-- dès l'achat de cette machine, si les niveaux d'avant ont été gagnés au fil des achats.
		local RANG_PAR_NIVEAU = { 1, 2, 5, 7, 8, 9, 10, 11, 13, 15 }
		local TOLERANCE = 1.5 -- le gain vaut entre 1/1,5 et 1,5 fois l'achat de référence

		local TYPES = {}
		for _, achat in Reglages.CATALOGUE do
			if achat.effet.genre == "generateur" then
				table.insert(TYPES, achat.id)
			end
		end

		-- Pour chaque niveau : instant d'accès, revenu à cet instant, achat de référence (le suivant) et son prix.
		local function references()
			local _, _, _, _, attentes = simuler(ordrePrevu, #Reglages.ETAGES)
			local rang = {}
			for i, achat in attentes do
				rang[achat.id] = i
			end
			local lignes = {}
			for niveau, necessaire in RANG_PAR_NIVEAU do
				local type = TYPES[necessaire]
				local i = rang[type] -- nil : machine offerte, accessible dès le départ
				local suivant = attentes[(i or 0) + 1]
				local revenu = if i then attentes[i].revenu else Regles.revenuParSeconde(Regles.achatsDeDepart())
				lignes[niveau] = {
					instant = if i then attentes[i].instant else 0,
					revenu = revenu,
					reference = suivant.id,
					prix = Regles.prix(suivant.id) :: number,
					gain = ReglesCombat.gains(niveau, true, revenu).argent,
				}
			end
			return lignes
		end

		it(
			`une première victoire vaut environ un achat (entre 1/{TOLERANCE} et {TOLERANCE} fois le suivant)`,
			function()
				local hors = {}
				for niveau, ligne in references() do
					print(
						string.format(
							"[Équilibrage] niveau %d accessible à %.1f min, revenu %.0f /s : gain %.0f, achat de référence %s %.0f (x%.2f)",
							niveau,
							ligne.instant / 60,
							ligne.revenu,
							ligne.gain,
							ligne.reference,
							ligne.prix,
							ligne.gain / ligne.prix
						)
					)
					if ligne.gain < ligne.prix / TOLERANCE or ligne.gain > ligne.prix * TOLERANCE then
						table.insert(hors, niveau)
					end
				end
				expect(table.concat(hors, ",")).to.equal("") -- niveaux hors de la fourchette
			end
		)

		it("les niveaux deviennent accessibles dans l'ordre, les trois derniers avec l'étage 1", function()
			local precedent = 0
			local lignes = references()
			for _, ligne in lignes do
				expect(ligne.instant >= precedent).to.equal(true)
				precedent = ligne.instant
			end
			local duree, _, _, achatsEtages = simuler(ordrePrevu, #Reglages.ETAGES)
			expect(precedent <= duree).to.equal(true)
			expect(lignes[7].instant < achatsEtages[1] and lignes[8].instant >= achatsEtages[1]).to.equal(true)
		end)

		it("rejouer un niveau ne rapporte aucun argent", function()
			for niveau = 1, #Reglages.COMBAT.niveaux do
				expect(ReglesCombat.gains(niveau, false, 1e9).argent).to.equal(0)
			end
		end)
	end)
end
