-- Règles du jeu : production, achats, renaissance, hors ligne.
return function()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local Disposition = require(ReplicatedStorage.Partage.Disposition)
	local Reglages = require(ReplicatedStorage.Partage.Reglages)
	local Regles = require(ReplicatedStorage.Partage.Regles)

	local JOUEUR, AUTRE = 11, 22

	local function tousLesAchats()
		local achats = {}
		for _, achat in Reglages.ACHATS do
			achats[achat.id] = true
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
			expect(Regles.revenuParSeconde(profil.achats, profil.renaissances) > 0).to.equal(true)
		end)

		it("est une table neuve à chaque appel", function()
			Regles.profilNeuf().achats.statue_robot = true
			expect(Regles.profilNeuf().achats.statue_robot).never.to.be.ok()
		end)
	end)

	describe("Valeur d'une pièce", function()
		it("vaut la valeur de base sans améliorateur", function()
			expect(Regles.valeurPiece("presse_engrenages", {}, 0)).to.equal(4)
		end)

		it("est multipliée par chaque améliorateur", function()
			expect(Regles.valeurPiece("presse_engrenages", { "polissage", "peinture" }, 0)).to.equal(4 * 1.25 * 1.5)
		end)

		it("n'applique un améliorateur qu'une seule fois", function()
			expect(Regles.valeurPiece("presse_engrenages", { "peinture", "peinture", "peinture" }, 0)).to.equal(6)
		end)

		it("applique le multiplicateur de renaissance (2 renaissances : x2)", function()
			expect(Regles.valeurPiece("presse_engrenages", {}, 2)).to.equal(8)
		end)

		it("ne compte que les améliorateurs achetés, dans l'ordre du tapis", function()
			expect(#Regles.ameliorateursTraverses("presse_boulons", Regles.achatsDeDepart())).to.equal(0)
			local traverses =
				Regles.ameliorateursTraverses("presse_boulons", { polissage = true, certification = true })
			expect(#traverses).to.equal(2)
			expect(traverses[1]).to.equal("polissage")
			expect(traverses[2]).to.equal("certification")
		end)

		it("donne une durée de trajet positive à chaque générateur", function()
			for _, achat in Reglages.ACHATS do
				if achat.effet.genre == "generateur" then
					expect(Regles.dureeTrajet(achat.id) > 0).to.equal(true)
				end
			end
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
			expect(Regles.revenuParSeconde({ presse_boulons = true, presse_engrenages = true }, 0)).to.equal(1 + 2)
		end)

		it("compte améliorateurs et renaissances", function()
			expect(Regles.revenuParSeconde({ presse_boulons = true, peinture = true }, 1)).to.equal(1 * 1.5 * 1.5)
		end)

		it("ignore un achat inconnu et un décor", function()
			expect(Regles.revenuParSeconde({ presse_boulons = true, portail = true, disparu = true }, 0)).to.equal(1)
		end)

		it("vaut 0 sans générateur", function()
			expect(Regles.revenuParSeconde({ peinture = true }, 3)).to.equal(0)
		end)
	end)

	describe("Achat", function()
		local prix = Reglages.PAR_ID.presse_engrenages.prix
		local depart = Regles.achatsDeDepart()

		it("est accepté avec le prix exact", function()
			expect(Regles.refusAchat("presse_engrenages", prix, depart, JOUEUR, JOUEUR)).never.to.be.ok()
		end)

		it("est refusé au joueur trop pauvre", function()
			expect(Regles.refusAchat("presse_engrenages", prix - 0.01, depart, JOUEUR, JOUEUR)).to.equal("trop_pauvre")
		end)

		it("est refusé sur la parcelle d'un autre", function()
			expect(Regles.refusAchat("presse_engrenages", 1e9, depart, JOUEUR, AUTRE)).to.equal("parcelle_etrangere")
		end)

		it("est refusé sur une parcelle libre", function()
			expect(Regles.refusAchat("presse_engrenages", 1e9, depart, JOUEUR, 0)).to.equal("parcelle_etrangere")
			expect(Regles.refusAchat("presse_engrenages", 1e9, depart, 0, 0)).to.equal("parcelle_etrangere")
		end)

		it("est refusé s'il est déjà fait", function()
			local achats = { presse_boulons = true, presse_engrenages = true }
			expect(Regles.refusAchat("presse_engrenages", 1e9, achats, JOUEUR, JOUEUR)).to.equal("deja_achete")
		end)

		it("est refusé s'il manque un prérequis", function()
			expect(Regles.refusAchat("atelier_cables", 1e9, depart, JOUEUR, JOUEUR)).to.equal("prerequis_manquant")
		end)

		it("est refusé si l'identifiant est inconnu ou d'un mauvais type", function()
			expect(Regles.refusAchat("inconnu", 1e9, depart, JOUEUR, JOUEUR)).to.equal("inconnu")
			expect(Regles.refusAchat(12, 1e9, depart, JOUEUR, JOUEUR)).to.equal("inconnu")
			expect(Regles.refusAchat(nil, 1e9, depart, JOUEUR, JOUEUR)).to.equal("inconnu")
		end)

		it("est refusé si l'argent n'est pas un nombre valable", function()
			expect(Regles.refusAchat("presse_engrenages", 0 / 0, depart, JOUEUR, JOUEUR)).to.equal("trop_pauvre")
		end)
	end)

	describe("Bouton", function()
		it("se montre quand les prérequis sont faits et l'achat pas encore", function()
			local depart = Regles.achatsDeDepart()
			expect(Regles.boutonVisible("presse_engrenages", depart)).to.equal(true)
			expect(Regles.boutonVisible("atelier_cables", depart)).to.equal(false)
			expect(Regles.boutonVisible("presse_boulons", {})).to.equal(false)
			expect(Regles.boutonVisible("presse_engrenages", tousLesAchats())).to.equal(false)
		end)
	end)

	describe("Renaissance", function()
		local function profilComplet()
			return {
				version = 1,
				argent = 500,
				achats = tousLesAchats(),
				renaissances = 1,
				dernierDepart = 1234,
				revenu = 99,
			}
		end

		it("est impossible tant qu'il manque un achat", function()
			expect(Regles.renaissancePossible(Regles.achatsDeDepart())).to.equal(false)
			for _, achat in Reglages.ACHATS do
				local achats = tousLesAchats()
				achats[achat.id] = nil
				expect(Regles.renaissancePossible(achats)).to.equal(false)
			end
			expect(Regles.renaitre(Regles.profilNeuf())).never.to.be.ok()
		end)

		it("remet argent et achats à zéro, avec le générateur offert", function()
			local neuf = Regles.renaitre(profilComplet())
			expect(neuf.argent).to.equal(0)
			expect(compter(neuf.achats)).to.equal(1)
			expect(neuf.achats.presse_boulons).to.equal(true)
			expect(neuf.renaissances).to.equal(2)
			expect(neuf.revenu).to.equal(2) -- 1/s de départ, x2
			expect(neuf.dernierDepart).to.equal(1234)
		end)

		it("ne modifie pas le profil reçu", function()
			local avant = profilComplet()
			Regles.renaitre(avant)
			expect(avant.argent).to.equal(500)
			expect(avant.renaissances).to.equal(1)
		end)

		it("donne 1 + 0,5 x renaissances, sans limite", function()
			expect(Regles.multiplicateur(0)).to.equal(1)
			expect(Regles.multiplicateur(1)).to.equal(1.5)
			expect(Regles.multiplicateur(2)).to.equal(2)
			expect(Regles.multiplicateur(100)).to.equal(51)
		end)
	end)

	describe("Gain hors ligne", function()
		local HEURE = 3600

		it("vaut 36 000 pour 10/s pendant 6 h (plafond de 4 h)", function()
			expect(Regles.gainHorsLigne(10, 1000, 1000 + 6 * HEURE)).to.equal(36000)
		end)

		it("vaut 25 % du revenu sous le plafond", function()
			expect(Regles.gainHorsLigne(10, 1000, 1000 + HEURE)).to.equal(9000)
			expect(Regles.gainHorsLigne(10, 1000, 1000 + 4 * HEURE)).to.equal(36000)
		end)

		it("vaut 0 pour une durée négative ou nulle", function()
			expect(Regles.gainHorsLigne(10, 5000, 1000)).to.equal(0)
			expect(Regles.gainHorsLigne(10, 1000, 1000)).to.equal(0)
		end)

		it("vaut 0 pour un joueur jamais parti", function()
			expect(Regles.gainHorsLigne(10, 0, 1800000000)).to.equal(0)
		end)

		it("vaut 0 pour un revenu nul ou négatif", function()
			expect(Regles.gainHorsLigne(0, 1000, 5000)).to.equal(0)
			expect(Regles.gainHorsLigne(-5, 1000, 5000)).to.equal(0)
		end)
	end)
end
