-- Armes et combat entre joueurs (spec 2026-12-16-armes-course-portail), service Armes sur le faux Roblox (BancServeur).
return function()
	local Banc = banc -- fourni par lancer-specs
	local Reglages = require("src/partage/Reglages.luau")
	local Disposition = require("src/partage/Disposition.luau")

	local PROTECTION = Reglages.JOUEURS.invulnerabilite

	local function essai(nom, corps)
		it(nom, function()
			local b = Banc.nouveau()
			corps(b)
			expect(b.erreurs[1]).never.to.be.ok()
		end)
	end

	local function profil(b, joueur)
		return b.module("Donnees").obtenir(joueur)
	end

	-- Deux joueurs chargés, face à face sur la place (hors des bases), protection d'apparition terminée.
	local function duel(b)
		local tueur, victime = b.rejoindre(1), b.rejoindre(2)
		b.avancer(0.2)
		local racineTueur, racineVictime = b.apparaitre(tueur), b.apparaitre(victime)
		b.avancer(PROTECTION + 0.1)
		racineTueur.Position = Vector3.new(0, 3, 0)
		racineVictime.Position = Vector3.new(0, 3, -5)
		return tueur, victime, racineTueur, racineVictime
	end

	local function armer(b, joueur, id)
		local outil = b.instance("Tool", id, joueur.Character)
		outil:SetAttribute(Disposition.ATTRIBUTS.arme, id)
		return outil
	end

	local function vie(joueur)
		return joueur.Character.Humanoid.Health
	end

	local function dernier(b, nom, joueur)
		local recus = b.recus(nom, joueur)
		return recus[#recus]
	end

	describe("Coups", function()
		essai("une arme blesse un autre joueur, de la valeur décidée par le serveur", function(b)
			local tueur, victime, _, racine = duel(b)
			armer(b, tueur, "cuve")
			b.envoyer(tueur, "Attaquer", racine.Position)
			expect(vie(victime)).to.equal(Reglages.JOUEURS.vie - Reglages.PAR_ID.cuve.effet.arme.degats)
		end)

		essai("ignore sans erreur une visée absurde, l'absence d'arme ou un objet qui n'est pas une arme", function(b)
			local tueur, victime, _, racine = duel(b)
			b.envoyer(tueur, "Attaquer", racine.Position) -- sans arme
			local outil = armer(b, tueur, "cuve")
			for _, visee in { "devant", 12, nil, { X = 0 }, Vector3.new(0 / 0, 0, 0), Vector3.new(math.huge, 0, 0) } do
				b.envoyer(tueur, "Attaquer", visee)
			end
			outil:SetAttribute(Disposition.ATTRIBUTS.arme, "bureau")
			b.envoyer(tueur, "Attaquer", racine.Position)
			expect(vie(victime)).to.equal(Reglages.JOUEURS.vie)
		end)

		essai("refuse un coup trop rapproché du précédent (cadence)", function(b)
			local tueur, victime, _, racine = duel(b)
			armer(b, tueur, "cuve")
			for _ = 1, 10 do
				b.envoyer(tueur, "Attaquer", racine.Position)
			end
			expect(vie(victime)).to.equal(Reglages.JOUEURS.vie - Reglages.PAR_ID.cuve.effet.arme.degats)
		end)

		essai("refuse une cible trop loin, et un tir sans ligne de vue", function(b)
			local tueur, victime, _, racine = duel(b)
			armer(b, tueur, "cuve")
			racine.Position = Vector3.new(0, 3, -20)
			b.envoyer(tueur, "Attaquer", racine.Position)
			expect(vie(victime)).to.equal(Reglages.JOUEURS.vie)
			tueur.Character.cuve.Parent = nil
			armer(b, tueur, "entrepot")
			b.obstacle = true
			b.envoyer(tueur, "Attaquer", racine.Position)
			expect(vie(victime)).to.equal(Reglages.JOUEURS.vie)
			b.obstacle = false
			b.avancer(2)
			b.envoyer(tueur, "Attaquer", racine.Position)
			expect(vie(victime) < Reglages.JOUEURS.vie).to.equal(true)
		end)

		essai(
			"ne blesse pas un joueur qui vient d'apparaître (invulnérable), et frapper ôte sa propre protection",
			function(b)
				local tueur, victime = b.rejoindre(1), b.rejoindre(2)
				b.avancer(0.2)
				local racineTueur, racineVictime = b.apparaitre(tueur), b.apparaitre(victime)
				racineTueur.Position, racineVictime.Position = Vector3.new(0, 3, 0), Vector3.new(0, 3, -5)
				expect(victime.Character:FindFirstChildOfClass("ForceField")).to.be.ok()
				armer(b, tueur, "cuve")
				b.envoyer(tueur, "Attaquer", racineVictime.Position)
				expect(vie(victime)).to.equal(Reglages.JOUEURS.vie)
				expect(tueur.Character:FindFirstChildOfClass("ForceField")).never.to.be.ok()
				b.avancer(PROTECTION)
				expect(victime.Character:FindFirstChildOfClass("ForceField")).never.to.be.ok()
			end
		)
	end)

	describe("Mort", function()
		essai(
			"tout l'argent de la victime passe au tueur, message aux deux, collecteur de la victime intact",
			function(b)
				local tueur, victime, _, racine = duel(b)
				profil(b, tueur).argent = 40
				profil(b, victime).argent = 500
				profil(b, victime).collecteur = 70
				victime.Character.Humanoid.Health = 10
				armer(b, tueur, "cuve")
				b.envoyer(tueur, "Attaquer", racine.Position)
				expect(vie(victime)).to.equal(0)
				expect(profil(b, tueur).argent).to.equal(540)
				expect(profil(b, victime).argent).to.equal(0)
				expect(profil(b, victime).collecteur).to.equal(70)
				expect(dernier(b, "EtatJoueur", tueur)[3].argent).to.equal(540)
				expect(dernier(b, "EtatJoueur", victime)[3].argent).to.equal(0)
				expect(dernier(b, "Message", tueur)[4]).to.equal("succes")
				expect(dernier(b, "Message", victime)[4]).to.equal("erreur")
			end
		)

		essai("un mort ne peut plus être frappé, ni rapporter deux fois", function(b)
			local tueur, victime, _, racine = duel(b)
			profil(b, victime).argent = 500
			victime.Character.Humanoid.Health = 10
			armer(b, tueur, "cuve")
			b.envoyer(tueur, "Attaquer", racine.Position)
			profil(b, victime).argent = 30
			b.avancer(2)
			b.envoyer(tueur, "Attaquer", racine.Position)
			expect(profil(b, tueur).argent).to.equal(500)
			expect(profil(b, victime).argent).to.equal(30)
		end)

		essai("règle le délai de réapparition", function(b)
			expect(b.Players.RespawnTime).to.equal(Reglages.JOUEURS.reapparition)
		end)
	end)

	describe("Porte-armes", function()
		essai("n'importe quel joueur proche prend l'arme d'un porte-arme, même dans une autre base", function(b)
			local proprietaire, autre = b.rejoindre(1), b.rejoindre(2)
			b.avancer(0.2)
			local batiment = b.batiments[1].cuve
			batiment:SetAttribute(Disposition.ATTRIBUTS.achatId, "cuve")
			batiment:SetAttribute(Disposition.ATTRIBUTS.parcelle, 1)
			local presentoir = b.instance("Part", Disposition.NOMS.porteArme, batiment)
			presentoir.Position = Vector3.new(-80, 3, 70)
			b.taguer(batiment, Disposition.TAGS.batiment)
			b.avancer(0)
			local invite = presentoir:FindFirstChildOfClass("ProximityPrompt")
			expect(invite).to.be.ok()
			local racine = b.apparaitre(autre)
			racine.Position = Vector3.new(-80, 3, 300) -- trop loin : rien
			invite.Triggered:Fire(autre)
			b.avancer(0)
			expect(#autre.Backpack:GetChildren()).to.equal(0)
			racine.Position = Vector3.new(-80, 3, 74)
			invite.Triggered:Fire(autre)
			b.avancer(0)
			local outil = autre.Backpack:GetChildren()[1]
			expect(outil).to.be.ok()
			expect(outil:GetAttribute(Disposition.ATTRIBUTS.arme)).to.equal("cuve")
			expect(outil.Handle).to.be.ok() -- poignée de secours : World n'a pas livré ServerStorage.Armes
			expect(proprietaire).to.be.ok()
		end)
	end)

	describe("Portail de sécurité", function()
		local function dansParcelle1(x, z)
			local p = Disposition.versMonde(1, { x = x, y = 3, z = z })
			return Vector3.new(p.x, p.y, p.z)
		end

		essai(
			"renvoie devant la porte un autre joueur entré dans la base fermée ; le propriétaire reste",
			function(b)
				local proprietaire, intrus = b.rejoindre(1), b.rejoindre(2)
				b.avancer(0.2)
				profil(b, proprietaire).achats.portail_securite = true
				local racineProprietaire, racineIntrus = b.apparaitre(proprietaire), b.apparaitre(intrus)
				racineProprietaire.Position = dansParcelle1(10, 10)
				racineIntrus.Position = dansParcelle1(0, 0)
				b.avancer(Reglages.JOUEURS.sondagePortail * 2)
				local sortie = Disposition.versMonde(1, Disposition.EXPULSION.position)
				expect((racineIntrus.Position - Vector3.new(sortie.x, sortie.y, sortie.z)).Magnitude < 0.01).to.equal(
					true
				)
				expect((racineProprietaire.Position - dansParcelle1(10, 10)).Magnitude < 0.01).to.equal(true)
			end
		)

		essai("sans portail de sécurité, la base reste ouverte", function(b)
			local proprietaire, visiteur = b.rejoindre(1), b.rejoindre(2)
			b.avancer(0.2)
			expect(profil(b, proprietaire).achats.portail_securite).never.to.be.ok()
			local racine = b.apparaitre(visiteur)
			racine.Position = dansParcelle1(0, 0)
			b.avancer(Reglages.JOUEURS.sondagePortail * 2)
			expect((racine.Position - dansParcelle1(0, 0)).Magnitude < 0.01).to.equal(true)
		end)
	end)
end
