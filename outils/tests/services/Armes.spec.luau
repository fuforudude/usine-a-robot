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

		essai("accepte un coup que le réseau a un peu rapproché du précédent (marge de cadence)", function(b)
			local tueur, victime, _, racine = duel(b)
			armer(b, tueur, "cuve")
			local arme = Reglages.PAR_ID.cuve.effet.arme
			b.envoyer(tueur, "Attaquer", racine.Position)
			b.avancer((Reglages.JOUEURS.toleranceCadence + 0.05) / arme.cadence)
			b.envoyer(tueur, "Attaquer", racine.Position)
			expect(vie(victime)).to.equal(Reglages.JOUEURS.vie - 2 * arme.degats)
		end)

		essai("refuse une cible trop loin, et un tir sans ligne de vue", function(b)
			local tueur, victime, _, racine = duel(b)
			armer(b, tueur, "cuve")
			racine.Position = Vector3.new(0, 3, -20)
			b.envoyer(tueur, "Attaquer", racine.Position)
			expect(vie(victime)).to.equal(Reglages.JOUEURS.vie)
			tueur.Character.cuve.Parent = nil
			armer(b, tueur, "panneaux_solaires")
			b.obstacle = true
			b.envoyer(tueur, "Attaquer", racine.Position)
			expect(vie(victime)).to.equal(Reglages.JOUEURS.vie)
			b.obstacle = false
			b.avancer(2)
			b.envoyer(tueur, "Attaquer", racine.Position)
			expect(vie(victime) < Reglages.JOUEURS.vie).to.equal(true)
		end)

		essai("corps à corps derrière un obstacle : aucun coup à travers un mur", function(b)
			local tueur, victime, _, racine = duel(b)
			armer(b, tueur, "cuve")
			b.obstacle = true
			b.envoyer(tueur, "Attaquer", racine.Position)
			expect(vie(victime)).to.equal(Reglages.JOUEURS.vie)
		end)

		essai("le champ de force du portail de sécurité ne bloque pas les coups", function(b)
			local tueur, _, _, racine = duel(b)
			local batiment = b.batiments[1].portail_securite
			batiment:SetAttribute(Disposition.ATTRIBUTS.achatId, "portail_securite")
			batiment:SetAttribute(Disposition.ATTRIBUTS.parcelle, 1)
			local champ = b.instance("Part", Disposition.NOMS.champForce, batiment)
			b.taguer(batiment, Disposition.TAGS.batiment)
			b.avancer(0)
			armer(b, tueur, "cuve")
			b.envoyer(tueur, "Attaquer", racine.Position)
			expect(table.find(b.parametresRayon.FilterDescendantsInstances, champ)).to.be.ok()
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

	describe("Corps à corps et tirs (spec 2026-12-17-armes-etages)", function()
		-- Fait voler les projectiles `duree` secondes, par pas de 1/20 s.
		local function voler(b, duree)
			for _ = 1, math.ceil(duree * 20) do
				b.Heartbeat:Fire(0.05)
				b.avancer(0.05)
			end
		end

		essai("frappe au contact même quand la visée tombe sur soi ou aux pieds de la cible", function(b)
			local tueur, victime, racineTueur, racine = duel(b)
			armer(b, tueur, "cuve")
			racine.Position = Vector3.new(0, 3, -2.5)
			b.envoyer(tueur, "Attaquer", racineTueur.Position + Vector3.new(0, 1, 0.3))
			expect(vie(victime)).to.equal(Reglages.JOUEURS.vie - Reglages.PAR_ID.cuve.effet.arme.degats)
			b.avancer(1)
			b.envoyer(tueur, "Attaquer", Vector3.new(0, 0, -1.5))
			expect(vie(victime)).to.equal(Reglages.JOUEURS.vie - 2 * Reglages.PAR_ID.cuve.effet.arme.degats)
		end)

		essai("un coup accepté est montré à tous, avec le numéro du client", function(b)
			local tueur, _, _, racine = duel(b)
			armer(b, tueur, "cuve")
			b.envoyer(tueur, "Attaquer", racine.Position, 7)
			local coup = dernier(b, "Coup", "tous")
			expect(coup[3]).to.equal(tueur)
			expect(coup[4]).to.equal("cuve")
			expect(coup[5]).to.equal(7)
		end)

		essai("un rivet blesse à son arrivée sur la cible, pas au tir", function(b)
			local tueur, victime, _, racine = duel(b)
			armer(b, tueur, "cheminee")
			b.envoyer(tueur, "Attaquer", racine.Position, 1)
			expect(vie(victime)).to.equal(Reglages.JOUEURS.vie)
			voler(b, 0.5)
			expect(vie(victime)).to.equal(Reglages.JOUEURS.vie - Reglages.PAR_ID.cheminee.effet.arme.degats)
			local impact = dernier(b, "Impact", "tous")
			expect(impact[3]).to.equal(tueur)
			expect(impact[4]).to.equal(1)
		end)

		essai("un rivet esquivé (la cible s'écarte pendant le vol) ne blesse pas", function(b)
			local tueur, victime, _, racine = duel(b)
			racine.Position = Vector3.new(0, 3, -30)
			armer(b, tueur, "cheminee")
			b.envoyer(tueur, "Attaquer", racine.Position)
			voler(b, 0.2)
			racine.Position = Vector3.new(6, 3, -30)
			voler(b, 2)
			expect(vie(victime)).to.equal(Reglages.JOUEURS.vie)
			expect(dernier(b, "Impact", "tous")).to.be.ok() -- arrêté au bout de sa portée
		end)

		essai("un projectile arrêté par un mur ne blesse personne", function(b)
			local tueur, victime, _, racine = duel(b)
			armer(b, tueur, "cheminee")
			b.envoyer(tueur, "Attaquer", racine.Position)
			b.obstacle = true
			voler(b, 0.5)
			expect(vie(victime)).to.equal(Reglages.JOUEURS.vie)
		end)

		essai("l'explosion du canon à plasma blesse aussi un voisin de la cible", function(b)
			local tueur, victime, _, racine = duel(b)
			local voisin = b.rejoindre(3)
			b.avancer(0.2)
			local racineVoisin = b.apparaitre(voisin)
			b.avancer(PROTECTION + 0.1)
			racineVoisin.Position = Vector3.new(4, 3, -5)
			armer(b, tueur, "entrepot")
			b.envoyer(tueur, "Attaquer", racine.Position)
			voler(b, 0.5)
			local degats = Reglages.PAR_ID.entrepot.effet.arme.degats
			expect(vie(victime)).to.equal(Reglages.JOUEURS.vie - degats)
			expect(vie(voisin)).to.equal(Reglages.JOUEURS.vie - degats)
			expect(vie(tueur)).to.equal(Reglages.JOUEURS.vie)
		end)

		essai("le souffle de l'explosion ne passe pas à travers un mur", function(b)
			local tueur, victime, _, racine = duel(b)
			local voisin = b.rejoindre(3)
			b.avancer(0.2)
			local racineVoisin = b.apparaitre(voisin)
			b.avancer(PROTECTION + 0.1)
			racineVoisin.Position = Vector3.new(4, 3, -5)
			-- Un mur entre le point d'explosion et le voisin, et seulement là.
			b.Workspace.Raycast = function(_, origine, direction)
				local vise = origine + direction
				return if (vise - racineVoisin.Position).Magnitude < 1e-3 then { Position = origine } else nil
			end
			armer(b, tueur, "entrepot")
			b.envoyer(tueur, "Attaquer", racine.Position)
			voler(b, 0.5)
			expect(vie(victime)).to.equal(Reglages.JOUEURS.vie - Reglages.PAR_ID.entrepot.effet.arme.degats)
			expect(vie(voisin)).to.equal(Reglages.JOUEURS.vie)
		end)

		essai("envoie le projectile vers la cible de l'aide à la visée, comme le tir montré au tireur", function(b)
			local tueur, victime, racineTueur, racine = duel(b)
			armer(b, tueur, "cheminee")
			-- Visée à 5 degrés de la cible : l'aide à la visée la choisit, le serveur annonce le tir dans sa direction.
			local visee = racineTueur.Position + Vector3.new(math.tan(math.rad(5)) * 5, 0, -5)
			b.envoyer(tueur, "Attaquer", visee)
			local coup = dernier(b, "Coup", "tous")
			local direction = (coup[7] - coup[6]).Unit
			expect((direction - (racine.Position - racineTueur.Position).Unit).Magnitude < 1e-6).to.equal(true)
			voler(b, 0.5)
			expect(vie(victime)).to.equal(Reglages.JOUEURS.vie - Reglages.PAR_ID.cheminee.effet.arme.degats)
		end)

		essai("le fusil laser touche aussitôt, son rayon s'arrête sur la cible", function(b)
			local tueur, victime, _, racine = duel(b)
			armer(b, tueur, "panneaux_solaires")
			b.envoyer(tueur, "Attaquer", racine.Position + Vector3.new(0.5, 0, 0))
			expect(vie(victime)).to.equal(Reglages.JOUEURS.vie - Reglages.PAR_ID.panneaux_solaires.effet.arme.degats)
			expect(dernier(b, "Coup", "tous")[7]).to.equal(racine.Position)
		end)

		essai(
			"la potion de force (attribut MultiplicateurDegats) multiplie les dégâts, projectiles compris",
			function(b)
				local tueur, victime, _, racine = duel(b)
				tueur:SetAttribute(Disposition.ATTRIBUTS.multiplicateurDegats, 1.5)
				armer(b, tueur, "cuve")
				b.envoyer(tueur, "Attaquer", racine.Position)
				local coup = Reglages.PAR_ID.cuve.effet.arme.degats
				expect(vie(victime)).to.equal(Reglages.JOUEURS.vie - 1.5 * coup)
				tueur.Character.cuve.Parent = nil
				armer(b, tueur, "cheminee")
				b.avancer(1) -- cadence
				b.envoyer(tueur, "Attaquer", racine.Position)
				voler(b, 0.5)
				expect(vie(victime)).to.equal(
					Reglages.JOUEURS.vie - 1.5 * (coup + Reglages.PAR_ID.cheminee.effet.arme.degats)
				)
			end
		)

		essai("les projectiles d'un joueur qui part disparaissent avec lui", function(b)
			local tueur, victime, _, racine = duel(b)
			armer(b, tueur, "cheminee")
			b.envoyer(tueur, "Attaquer", racine.Position)
			b.partir(tueur)
			voler(b, 0.5)
			expect(vie(victime)).to.equal(Reglages.JOUEURS.vie)
		end)
	end)

	describe("Mort", function()
		essai(
			"25 % de l'argent de la victime passent au tueur, message aux deux, collecteur de la victime intact",
			function(b)
				local tueur, victime, _, racine = duel(b)
				profil(b, tueur).argent = 40
				profil(b, victime).argent = 500
				profil(b, victime).collecteur = 70
				victime.Character.Humanoid.Health = 10
				armer(b, tueur, "cuve")
				b.envoyer(tueur, "Attaquer", racine.Position)
				expect(vie(victime)).to.equal(0)
				expect(profil(b, tueur).argent).to.equal(165)
				expect(profil(b, victime).argent).to.equal(375)
				expect(profil(b, victime).collecteur).to.equal(70)
				expect(dernier(b, "EtatJoueur", tueur)[3].argent).to.equal(165)
				expect(dernier(b, "EtatJoueur", victime)[3].argent).to.equal(375)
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
			expect(profil(b, tueur).argent).to.equal(125)
			expect(profil(b, victime).argent).to.equal(30)
		end)

		essai("pas de message quand la part volée vaut 0 (argent nul ou trop petit)", function(b)
			local tueur, victime, _, racine = duel(b)
			profil(b, victime).argent = 3
			victime.Character.Humanoid.Health = 10
			armer(b, tueur, "cuve")
			b.envoyer(tueur, "Attaquer", racine.Position)
			expect(vie(victime)).to.equal(0)
			expect(#b.recus("Message", tueur)).to.equal(0)
			expect(#b.recus("Message", victime)).to.equal(0)
		end)

		essai("règle le délai de réapparition", function(b)
			expect(b.Players.RespawnTime).to.equal(Reglages.JOUEURS.reapparition)
		end)
	end)

	describe("Fuite après un coup (Reset, chute, départ)", function()
		local DELAI = Reglages.JOUEURS.delaiVol

		-- Le tueur frappe une fois sans tuer ; la victime a 500.
		local function frapper(b)
			local tueur, victime, _, racine = duel(b)
			profil(b, tueur).argent = 40
			profil(b, victime).argent = 500
			armer(b, tueur, "cuve")
			b.envoyer(tueur, "Attaquer", racine.Position)
			expect(vie(victime) > 0).to.equal(true)
			return tueur, victime
		end

		essai("mort sans coup final dans le délai (chute dans le vide) : l'argent va au dernier attaquant", function(b)
			local tueur, victime = frapper(b)
			b.avancer(DELAI - 1)
			victime.Character.Humanoid:TakeDamage(1000)
			b.avancer(0)
			expect(profil(b, tueur).argent).to.equal(165)
			expect(profil(b, victime).argent).to.equal(375)
			expect(dernier(b, "Message", tueur)[4]).to.equal("succes")
			expect(dernier(b, "Message", victime)[4]).to.equal("erreur")
		end)

		essai("Reset dans le délai : l'argent va au dernier attaquant, une seule fois", function(b)
			local tueur, victime = frapper(b)
			b.avancer(2)
			victime.Character.Humanoid.Health = 0
			b.avancer(0)
			expect(profil(b, tueur).argent).to.equal(165)
			profil(b, victime).argent = 30 -- gagné depuis : ni la même mort ni le départ ne le reprennent
			b.partir(victime)
			b.avancer(0)
			expect(profil(b, tueur).argent).to.equal(165)
		end)

		essai("départ du serveur dans le délai : l'argent va au dernier attaquant, avant la sauvegarde", function(b)
			local tueur, victime = frapper(b)
			b.avancer(2)
			b.partir(victime)
			b.avancer(5)
			expect(profil(b, tueur).argent).to.equal(165)
			expect(b.base[`Joueur_{victime.UserId}`].Data.argent).to.equal(375)
			expect(dernier(b, "Message", tueur)[4]).to.equal("succes")
		end)

		essai("délai dépassé : rien ne passe", function(b)
			local tueur, victime = frapper(b)
			b.avancer(DELAI + 0.5)
			victime.Character.Humanoid.Health = 0
			b.avancer(0)
			expect(profil(b, tueur).argent).to.equal(40)
			expect(profil(b, victime).argent).to.equal(500)
			expect(#b.recus("Message", tueur)).to.equal(0)
		end)

		essai("attaquant parti du serveur : rien ne passe", function(b)
			local tueur, victime = frapper(b)
			b.partir(tueur)
			b.avancer(1)
			victime.Character.Humanoid.Health = 0
			b.avancer(0)
			expect(profil(b, victime).argent).to.equal(500)
			expect(b.base[`Joueur_{tueur.UserId}`].Data.argent).to.equal(40)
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

		essai("pas de doublon d'outil au porte-arme, dans le sac ou en main", function(b)
			local joueur = b.rejoindre(1)
			b.avancer(0.2)
			local batiment = b.batiments[1].cuve
			batiment:SetAttribute(Disposition.ATTRIBUTS.achatId, "cuve")
			local presentoir = b.instance("Part", Disposition.NOMS.porteArme, batiment)
			presentoir.Position = Vector3.new(-80, 3, 70)
			b.taguer(batiment, Disposition.TAGS.batiment)
			b.avancer(0)
			local invite = presentoir:FindFirstChildOfClass("ProximityPrompt")
			b.apparaitre(joueur).Position = Vector3.new(-80, 3, 72)
			invite.Triggered:Fire(joueur)
			invite.Triggered:Fire(joueur)
			b.avancer(0)
			expect(#joueur.Backpack:GetChildren()).to.equal(1)
			joueur.Backpack:GetChildren()[1].Parent = joueur.Character -- en main
			invite.Triggered:Fire(joueur)
			b.avancer(0)
			expect(#joueur.Backpack:GetChildren()).to.equal(0)
		end)
	end)

	describe("Groupes de collision (le propriétaire passe son champ de force)", function()
		essai("suivent la parcelle du joueur, même attribuée après l'apparition", function(b)
			local joueur = b.rejoindre(1)
			b.avancer(0.2)
			local racine = b.apparaitre(joueur)
			expect(racine.CollisionGroup).to.equal(`Proprietaire{joueur:GetAttribute(Disposition.ATTRIBUTS.parcelle)}`)
			joueur:SetAttribute(Disposition.ATTRIBUTS.parcelle, 4)
			b.avancer(0)
			expect(racine.CollisionGroup).to.equal("Proprietaire4")
			local main = b.instance("Part", "Main", joueur.Character)
			joueur.Character.DescendantAdded:Fire(main)
			b.avancer(0)
			expect(main.CollisionGroup).to.equal("Proprietaire4")
			joueur:SetAttribute(Disposition.ATTRIBUTS.parcelle, nil)
			b.avancer(0)
			expect(racine.CollisionGroup).to.equal("Default")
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
