-- Production d'une usine : naissance des pièces, vente en bout de tapis.
return function()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local ServerScriptService = game:GetService("ServerScriptService")
	local Regles = require(ReplicatedStorage.Partage.Regles)
	local Chaine = require(ServerScriptService.Serveur.Chaine)

	local DEPART = 1000

	-- Avance par petits pas jusqu'à DEPART + duree ; rend le gain total et les naissances.
	local function simuler(chaine, achats, duree, pas)
		local total, toutes = 0, {}
		for i = 0, math.floor(duree / pas) do
			local gain, naissances = Chaine.avancer(chaine, achats, DEPART + i * pas)
			total += gain
			for _, naissance in naissances do
				table.insert(toutes, naissance)
			end
		end
		return total, toutes
	end

	describe("Naissance", function()
		it("dépose une pièce par période, datée à son instant exact", function()
			local _, naissances = simuler(Chaine.neuve(), { presse_boulons = true }, 3, 0.125)
			expect(#naissances).to.equal(3)
			expect(naissances[1].trajet).to.equal("presse_boulons")
			expect(naissances[1].depart).to.equal(DEPART + 1)
			expect(naissances[3].depart).to.equal(DEPART + 3)
		end)

		it("rattrape toutes les pièces d'un serveur figé, sans en perdre", function()
			local chaine = Chaine.neuve()
			Chaine.avancer(chaine, { presse_boulons = true }, DEPART)
			local _, naissances = Chaine.avancer(chaine, { presse_boulons = true }, DEPART + 5)
			expect(#naissances).to.equal(5)
		end)

		it("une erreur en plein rattrapage ne fait pas naître une pièce deux fois", function()
			local chaine = Chaine.neuve()
			local achats = { presse_boulons = true }
			Chaine.avancer(chaine, achats, DEPART)
			local valeurPiece, appels = Regles.valeurPiece, 0
			Regles.valeurPiece = function(...)
				appels += 1
				if appels == 3 then
					error("panne simulée")
				end
				return valeurPiece(...)
			end
			local ok = pcall(Chaine.avancer, chaine, achats, DEPART + 5)
			Regles.valeurPiece = valeurPiece
			expect(ok).to.equal(false)
			Chaine.avancer(chaine, achats, DEPART + 5)
			expect(#chaine.pieces).to.equal(5)
			expect((Chaine.avancer(chaine, {}, DEPART + 100))).to.equal(5)
		end)

		it("ne produit rien avec un améliorateur, un décor ou un achat inconnu", function()
			local gain, naissances =
				simuler(Chaine.neuve(), { polissage = true, portail = true, disparu = true }, 60, 0.5)
			expect(gain).to.equal(0)
			expect(#naissances).to.equal(0)
		end)

		it("ne compte pas le temps d'avant l'achat d'un générateur", function()
			local chaine = Chaine.neuve()
			Chaine.avancer(chaine, {}, DEPART)
			local _, naissances = Chaine.avancer(chaine, { presse_boulons = true }, DEPART + 500)
			expect(#naissances).to.equal(0)
		end)
	end)

	describe("Vente", function()
		local TRAJET = Regles.dureeTrajet("presse_boulons")

		-- Une seule pièce, née à DEPART + 1.
		local function unePiece(achats)
			local chaine = Chaine.neuve()
			Chaine.avancer(chaine, achats, DEPART)
			Chaine.avancer(chaine, achats, DEPART + 1)
			return chaine
		end

		it("crédite à la fin du trajet, pas avant", function()
			local chaine = unePiece({ presse_boulons = true })
			expect((Chaine.avancer(chaine, {}, DEPART + 1 + TRAJET - 0.01))).to.equal(0)
			expect((Chaine.avancer(chaine, {}, DEPART + 1 + TRAJET))).to.equal(1)
		end)

		it("crédite chaque pièce une seule fois", function()
			local chaine = unePiece({ presse_boulons = true })
			expect((Chaine.avancer(chaine, {}, DEPART + 100))).to.equal(1)
			expect((Chaine.avancer(chaine, {}, DEPART + 200))).to.equal(0)
		end)

		it("garde la valeur fixée à la naissance (un améliorateur acheté ensuite ne compte pas)", function()
			local chaine = unePiece({ presse_boulons = true })
			expect((Chaine.avancer(chaine, { polissage = true }, DEPART + 100))).to.equal(1)
		end)

		it("applique les améliorateurs de la naissance", function()
			local chaine = unePiece({ presse_boulons = true, peinture = true })
			expect((Chaine.avancer(chaine, {}, DEPART + 100))).to.equal(1 * 1.5)
		end)

		it("vend chaque pièce d'étage au bout du tapis de son étage, en plus du rez-de-chaussée", function()
			local achats = { presse_boulons = true, atelier_drones = true, circuits_dores = true }
			local chaine = Chaine.neuve()
			Chaine.avancer(chaine, achats, DEPART)
			local _, naissances = Chaine.avancer(chaine, achats, DEPART + 2)
			local drone
			for _, naissance in naissances do
				if naissance.trajet == "atelier_drones" then
					drone = naissance
				end
			end
			expect(drone.depart).to.equal(DEPART + 2)
			local fin = DEPART + 2 + Regles.dureeTrajet("atelier_drones")
			local avant = Chaine.avancer(chaine, {}, fin - 0.01)
			expect(avant < 25000).to.equal(true)
			expect((Chaine.avancer(chaine, {}, fin))).to.equal(25000 * 1.25)
		end)

		it("rejoint le revenu théorique, même avec des pas irréguliers", function()
			local achats = { presse_boulons = true, presse_engrenages = true, atelier_cables = true, polissage = true }
			local chaine = Chaine.neuve()
			local vendu, instant, i = 0, DEPART, 0
			while instant < DEPART + 600 do
				local gain = Chaine.avancer(chaine, achats, instant)
				vendu += gain
				i += 1
				instant += 0.1 + 0.07 * (i % 3)
			end
			local enVol = 0
			for _, piece in chaine.pieces do
				enVol += piece.valeur
			end
			local attendu = Regles.revenuParSeconde(achats) * 600
			expect(math.abs(vendu + enVol - attendu) < attendu * 0.01).to.equal(true)
		end)

		it("une chaîne neuve (joueur suivant) n'a aucune pièce en vol", function()
			local ancienne = unePiece({ presse_boulons = true })
			expect(#ancienne.pieces).to.equal(1)
			local neuve = Chaine.neuve()
			expect(#neuve.pieces).to.equal(0)
			expect((Chaine.avancer(neuve, {}, DEPART + 100))).to.equal(0)
		end)
	end)
end
