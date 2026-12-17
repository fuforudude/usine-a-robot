-- Bouton d'argent de test (spec 2026-12-17-argent-de-test) : le droit et le montant.
return function()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local ArgentTest = require(ReplicatedStorage.Partage.ArgentTest)
	local Reglages = require(ReplicatedStorage.Partage.Reglages)

	local COMPTE = Reglages.TEST.comptes[1]
	local AUTRE = 12345

	-- Tout ce que possède un joueur arrivé à ce nombre d'étages, étages compris.
	local function achatsJusqua(etages)
		local achats = {}
		for etage = 0, etages do
			for _, achat in Reglages.catalogue(etage) do
				achats[achat.id] = true
			end
		end
		return achats
	end

	-- Prix de tout le catalogue et de tous les étages, calculés ici sans passer par la règle.
	local function toutLeCatalogue()
		local somme = 0
		for _, achat in Reglages.CATALOGUE do
			somme += achat.prix
		end
		for _, etage in Reglages.ETAGES do
			somme += etage.prix
		end
		return somme
	end

	describe("Droit au bouton", function()
		it("tout joueur dans Studio", function()
			expect(ArgentTest.droit(true, 1, AUTRE)).to.equal(true)
		end)

		it("tout joueur sur la place de test", function()
			expect(ArgentTest.droit(false, Reglages.TEST.placeId, AUTRE)).to.equal(true)
		end)

		it("le compte autorisé, en production", function()
			expect(COMPTE).to.equal(648492337)
			expect(ArgentTest.droit(false, 1, COMPTE)).to.equal(true)
		end)

		it("refuse tout autre joueur en production", function()
			expect(ArgentTest.droit(false, 1, AUTRE)).to.equal(false)
			expect(ArgentTest.droit(false, 1, 0)).to.equal(false)
		end)
	end)

	describe("Montant", function()
		it("compte tout le catalogue et tous les étages pour un joueur sans rien et sans argent", function()
			local depart = {}
			for _, achat in Reglages.ACHATS do
				if achat.prix == 0 then
					depart[achat.id] = true
				end
			end
			expect(ArgentTest.montant(depart, 0, 0, 0)).to.equal(toutLeCatalogue())
		end)

		it("retire l'argent et le collecteur", function()
			expect(ArgentTest.montant({}, 0, 1000, 500)).to.equal(toutLeCatalogue() - 1500)
		end)

		it("ne compte pas ce qui est déjà acheté (rez-de-chaussée, étage et ses achats)", function()
			local tout = toutLeCatalogue()
			local rez = 0
			for _, achat in Reglages.ACHATS do
				rez += achat.prix
			end
			expect(ArgentTest.montant(achatsJusqua(0), 0, 0, 0)).to.equal(tout - rez)
			local etage1 = Reglages.ETAGES[1].prix
			for _, achat in Reglages.ETAGES[1].achats do
				etage1 += achat.prix
			end
			expect(ArgentTest.montant(achatsJusqua(1), 1, 0, 0)).to.equal(tout - rez - etage1)
		end)

		it("compte le bouton de l'étage tant qu'il n'est pas acheté, même si ses achats le sont", function()
			local avec = ArgentTest.montant(achatsJusqua(1), 0, 0, 0)
			local sans = ArgentTest.montant(achatsJusqua(1), 1, 0, 0)
			expect(avec - sans).to.equal(Reglages.ETAGES[1].prix)
		end)

		it("vaut 0 quand tout est acheté", function()
			expect(ArgentTest.montant(achatsJusqua(#Reglages.ETAGES), #Reglages.ETAGES, 0, 0)).to.equal(0)
		end)

		it("ne descend jamais sous 0 quand le joueur a déjà plus qu'il ne faut", function()
			expect(ArgentTest.montant({}, 0, 1e18, 1e18)).to.equal(0)
			local tous = #Reglages.ETAGES
			expect(ArgentTest.montant(achatsJusqua(tous), tous, 5, 7)).to.equal(0)
		end)

		it("compte chaque achat du catalogue : étage 2, ascenseur, décorations, armes", function()
			local base = toutLeCatalogue()
			local vus = 0
			for _, achat in Reglages.CATALOGUE do
				expect(ArgentTest.montant({ [achat.id] = true }, 0, 0, 0)).to.equal(base - achat.prix)
				vus += 1
			end
			expect(vus >= #Reglages.ACHATS + #Reglages.ETAGES[2].achats).to.equal(true)
			for _, id in { "ascenseur", "statue_robot", "globe_holographique", "entrepot" } do
				expect(Reglages.PAR_ID[id]).to.be.ok()
			end
		end)

		it("un second appui juste après le premier ne donne rien", function()
			local achats = achatsJusqua(0)
			local premier = ArgentTest.montant(achats, 0, 100, 40)
			expect(premier > 0).to.equal(true)
			expect(ArgentTest.montant(achats, 0, 100, 40 + premier)).to.equal(0)
		end)
	end)

	describe("Pas de vol sur un testeur en production", function()
		it("en production, le testeur est protégé : son tueur ne prend rien", function()
			expect(ArgentTest.protegeDuVol(false, 1, COMPTE)).to.equal(true)
		end)

		it("sur la place de test, le testeur est volé normalement", function()
			expect(ArgentTest.protegeDuVol(false, Reglages.TEST.placeId, COMPTE)).to.equal(false)
		end)

		it("dans Studio, le testeur est volé normalement", function()
			expect(ArgentTest.protegeDuVol(true, 1, COMPTE)).to.equal(false)
		end)

		it("un non-testeur en production est volé", function()
			expect(ArgentTest.protegeDuVol(false, 1, AUTRE)).to.equal(false)
		end)
	end)
end
