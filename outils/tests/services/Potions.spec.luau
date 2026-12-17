-- Potions (spec 2026-12-17-armes-etages), service Potions sur le faux Roblox (BancServeur) : distributeur, prise,
-- boisson, effet de 30 s, cadence de 60 s par joueur et par distributeur, mort.
return function()
	local Banc = banc -- fourni par lancer-specs
	local Reglages = require("src/partage/Reglages.luau")
	local Disposition = require("src/partage/Disposition.luau")

	local POTIONS = Reglages.POTIONS
	local A = Disposition.ATTRIBUTS
	local POSITION = Vector3.new(-80, 23, 70)

	local function essai(nom, corps)
		it(nom, function()
			local b = Banc.nouveau()
			corps(b)
			expect(b.erreurs[1]).never.to.be.ok()
		end)
	end

	-- Un joueur vivant près du distributeur de cette potion (posé par World dans son bâtiment) ; rend le joueur,
	-- l'invite du distributeur et la racine du personnage.
	local function distributeur(b, id, numero)
		local joueur = b.rejoindre(numero or 1)
		b.avancer(0.2)
		local batiment = b.batiments[1][id]
		batiment:SetAttribute(A.achatId, id)
		batiment:SetAttribute(A.parcelle, 1)
		local part = b.instance("Part", Disposition.NOMS.distributeur, batiment)
		part.Position = POSITION
		b.taguer(batiment, Disposition.TAGS.batiment)
		b.avancer(0)
		local racine = b.apparaitre(joueur)
		racine.Position = POSITION + Vector3.new(0, 0, 3) -- l'apparition le pose dans sa base
		return joueur, part:FindFirstChildOfClass("ProximityPrompt"), racine
	end

	local function potions(joueur)
		local liste = {}
		for _, conteneur in { joueur.Backpack, joueur.Character } do
			for _, outil in conteneur:GetChildren() do
				if outil.ClassName == "Tool" and outil:GetAttribute(A.potion) then
					table.insert(liste, outil)
				end
			end
		end
		return liste
	end

	-- Prend la potion et la boit (en main, puis activée).
	local function boire(b, joueur, invite)
		invite.Triggered:Fire(joueur)
		b.avancer(0)
		local outil = potions(joueur)[1]
		outil.Parent = joueur.Character
		outil.Activated:Fire()
		b.avancer(0)
		return outil
	end

	describe("Distributeur", function()
		essai("pose l'invite « Prendre » sur le distributeur acheté", function(b)
			local _, invite = distributeur(b, "potion_vitesse")
			expect(invite).to.be.ok()
			expect(invite.ActionText).to.equal("Prendre")
			expect(invite.ObjectText).to.equal(Reglages.PAR_ID.potion_vitesse.nom)
			expect(invite.MaxActivationDistance).to.equal(POTIONS.porteePrise)
		end)

		essai("donne une potion, un Tool de secours si World n'a pas livré ServerStorage.Potions", function(b)
			local joueur, invite = distributeur(b, "potion_vitesse")
			invite.Triggered:Fire(joueur)
			b.avancer(0)
			local outil = potions(joueur)[1]
			expect(outil).to.be.ok()
			expect(outil:GetAttribute(A.potion)).to.equal("potion_vitesse")
			expect(outil.Handle).to.be.ok()
			expect(outil.Name).to.equal(Reglages.PAR_ID.potion_vitesse.nom)
		end)

		essai("clone le modèle de World s'il existe", function(b)
			local dossier = b.instance("Folder", Disposition.NOMS.potions, b.ServerStorage)
			local modele = b.instance("Tool", "potion_force", dossier)
			b.instance("Part", "Handle", modele)
			modele.Clone = function()
				local copie = b.instance("Tool", "potion_force")
				b.instance("Part", "Handle", copie).Color = "violet"
				return copie
			end
			local joueur, invite = distributeur(b, "potion_force")
			invite.Triggered:Fire(joueur)
			b.avancer(0)
			expect(potions(joueur)[1].Handle.Color).to.equal("violet")
		end)

		essai("refuse un joueur trop loin, et un joueur mort", function(b)
			local joueur, invite, racine = distributeur(b, "potion_vitesse")
			racine.Position = POSITION + Vector3.new(0, 0, POTIONS.porteePrise + 10)
			invite.Triggered:Fire(joueur)
			b.avancer(0)
			expect(#potions(joueur)).to.equal(0)
			racine.Position = POSITION
			joueur.Character.Humanoid.Health = 0
			b.avancer(0)
			invite.Triggered:Fire(joueur)
			b.avancer(0)
			expect(#potions(joueur)).to.equal(0)
		end)

		essai("ne redonne une potion au même joueur que 60 s plus tard, même après l'avoir bue", function(b)
			local joueur, invite = distributeur(b, "potion_vitesse")
			boire(b, joueur, invite)
			for _ = 1, 20 do
				invite.Triggered:Fire(joueur)
			end
			b.avancer(POTIONS.delai - 1)
			invite.Triggered:Fire(joueur)
			b.avancer(0)
			expect(#potions(joueur)).to.equal(0)
			b.avancer(1)
			invite.Triggered:Fire(joueur)
			b.avancer(0)
			expect(#potions(joueur)).to.equal(1)
		end)

		essai("compte le délai par joueur : un autre joueur prend sa potion tout de suite", function(b)
			local joueur, invite = distributeur(b, "potion_vitesse")
			invite.Triggered:Fire(joueur)
			b.avancer(0)
			local autre = b.rejoindre(2)
			b.avancer(0.2)
			b.apparaitre(autre).Position = POSITION + Vector3.new(3, 0, 0)
			invite.Triggered:Fire(autre)
			b.avancer(0)
			expect(#potions(autre)).to.equal(1)
		end)
	end)

	describe("Boire", function()
		essai("la potion de vitesse donne x1,5 pendant 30 s, puis retour à la normale", function(b)
			local joueur, invite = distributeur(b, "potion_vitesse")
			local outil = boire(b, joueur, invite)
			expect(outil.Parent).never.to.be.ok() -- bue : elle disparaît
			expect(joueur:GetAttribute(A.multiplicateurVitesse)).to.equal(1.5)
			expect(joueur:GetAttribute(A.multiplicateurDegats)).never.to.be.ok()
			b.avancer(POTIONS.duree - 0.5)
			expect(joueur:GetAttribute(A.multiplicateurVitesse)).to.equal(1.5)
			b.avancer(1)
			expect(joueur:GetAttribute(A.multiplicateurVitesse)).never.to.be.ok()
		end)

		essai("la potion de force donne x1,5 aux dégâts pendant 30 s", function(b)
			local joueur, invite = distributeur(b, "potion_force")
			boire(b, joueur, invite)
			expect(joueur:GetAttribute(A.multiplicateurDegats)).to.equal(1.5)
			b.avancer(POTIONS.duree + 0.5)
			expect(joueur:GetAttribute(A.multiplicateurDegats)).never.to.be.ok()
		end)

		essai("une 2e potion bue pendant l'effet le prolonge de 30 s, sans cumuler", function(b)
			local joueur, invite = distributeur(b, "potion_vitesse")
			boire(b, joueur, invite)
			b.avancer(POTIONS.delai)
			b.avancer(0)
			-- l'effet de la 1re est fini ; on en boit deux d'affilée grâce à un 2e distributeur
			local batiment = b.batiments[2].potion_vitesse
			batiment:SetAttribute(A.achatId, "potion_vitesse")
			local part = b.instance("Part", Disposition.NOMS.distributeur, batiment)
			part.Position = POSITION
			b.taguer(batiment, Disposition.TAGS.batiment)
			b.avancer(0)
			boire(b, joueur, invite)
			b.avancer(20)
			boire(b, joueur, part:FindFirstChildOfClass("ProximityPrompt"))
			expect(joueur:GetAttribute(A.multiplicateurVitesse)).to.equal(1.5)
			b.avancer(POTIONS.duree - 1)
			expect(joueur:GetAttribute(A.multiplicateurVitesse)).to.equal(1.5)
			b.avancer(2)
			expect(joueur:GetAttribute(A.multiplicateurVitesse)).never.to.be.ok()
		end)

		essai("ne fait rien si la potion n'est pas en main, ou si le personnage est mort", function(b)
			local joueur, invite = distributeur(b, "potion_vitesse")
			invite.Triggered:Fire(joueur)
			b.avancer(0)
			local outil = potions(joueur)[1]
			outil.Activated:Fire() -- dans le sac : un client tricheur
			b.avancer(0)
			expect(joueur:GetAttribute(A.multiplicateurVitesse)).never.to.be.ok()
			outil.Parent = joueur.Character
			joueur.Character.Humanoid.Health = 0
			b.avancer(0)
			outil.Activated:Fire()
			b.avancer(0)
			expect(joueur:GetAttribute(A.multiplicateurVitesse)).never.to.be.ok()
		end)
	end)

	describe("Mort", function()
		essai("efface l'effet en cours", function(b)
			local joueur, invite = distributeur(b, "potion_force")
			boire(b, joueur, invite)
			joueur.Character.Humanoid.Health = 0
			b.avancer(0)
			expect(joueur:GetAttribute(A.multiplicateurDegats)).never.to.be.ok()
		end)

		essai("fait perdre la potion pas encore bue", function(b)
			local joueur, invite = distributeur(b, "potion_force")
			invite.Triggered:Fire(joueur)
			b.avancer(0)
			joueur.Character.Humanoid.Health = 0
			b.avancer(0)
			expect(#potions(joueur)).to.equal(0)
		end)

		essai("un effet effacé par la mort ne revient pas, et une nouvelle vie repart sans effet", function(b)
			local joueur, invite = distributeur(b, "potion_vitesse")
			boire(b, joueur, invite)
			joueur.Character.Humanoid.Health = 0
			b.avancer(1)
			b.apparaitre(joueur).Position = POSITION
			b.avancer(POTIONS.duree)
			expect(joueur:GetAttribute(A.multiplicateurVitesse)).never.to.be.ok()
		end)
	end)

	essai("un joueur qui part ne laisse rien derrière lui", function(b)
		local joueur, invite = distributeur(b, "potion_vitesse")
		boire(b, joueur, invite)
		b.partir(joueur)
		b.avancer(POTIONS.duree + 1)
		expect(b.avertissements[1]).never.to.be.ok()
	end)
end
