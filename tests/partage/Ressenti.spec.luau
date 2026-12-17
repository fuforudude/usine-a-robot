-- Ressenti des actions (spec 2026-12-17-ressenti-ascenseur, critères 2 et 3) : règles pures du retour au clic et des
-- effets d'arme. Le rendu (tweens, sons, étincelles) est côté client et n'est pas testé ici.
return function()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local Reglages = require(ReplicatedStorage.Partage.Reglages)
	local Ressenti = require(ReplicatedStorage.Partage.Ressenti)

	local ORIGINE = Vector3.new(0, 3, 0)

	describe("Le point d'impact d'un coup", function()
		it("reste au point visé quand il est à portée", function()
			local p = Ressenti.pointImpact(ORIGINE, Vector3.new(0, 3, -5), 7)
			expect((p - Vector3.new(0, 3, -5)).Magnitude < 1e-6).to.equal(true)
		end)

		it("est ramené à la portée de l'arme quand la visée est plus loin", function()
			local p = Ressenti.pointImpact(ORIGINE, Vector3.new(0, 3, -100), 7)
			expect((p - Vector3.new(0, 3, -7)).Magnitude < 1e-6).to.equal(true)
		end)

		it("ne produit jamais de point absurde (visée NaN ou infinie, visée sur soi)", function()
			for _, visee in { Vector3.new(0 / 0, 0, 0), Vector3.new(math.huge, 0, 0), ORIGINE } do
				local p = Ressenti.pointImpact(ORIGINE, visee, 7)
				expect(p.X == p.X and p.Y == p.Y and p.Z == p.Z and p.Magnitude < math.huge).to.equal(true)
				expect((p - ORIGINE).Magnitude <= 7 + 1e-6).to.equal(true)
			end
		end)
	end)

	local function etat(achats, etages)
		return { achats = achats, etages = etages or 0 }
	end

	describe("Les achats nouveaux d'un état", function()
		it("ne signale rien au premier état reçu (chargement du jeu)", function()
			expect(#Ressenti.achatsNouveaux(nil, etat({ a = true, b = true }, 2))).to.equal(0)
		end)

		it("signale les achats ajoutés, jamais ceux déjà là", function()
			local nouveaux = Ressenti.achatsNouveaux(etat({ a = true }), etat({ a = true, b = true, c = true }))
			table.sort(nouveaux)
			expect(table.concat(nouveaux, ",")).to.equal("b,c")
			expect(#Ressenti.achatsNouveaux(etat({ a = true }), etat({ a = true }))).to.equal(0)
		end)

		it("ne signale rien quand des achats disparaissent", function()
			expect(#Ressenti.achatsNouveaux(etat({ a = true, b = true }), etat({ a = true }))).to.equal(0)
		end)

		it("signale l'achat d'un étage par l'identifiant de son bouton", function()
			local nouveaux = Ressenti.achatsNouveaux(etat({}, 0), etat({}, 1))
			expect(table.concat(nouveaux, ",")).to.equal(Reglages.ETAGES[1].id)
			expect(#Ressenti.achatsNouveaux(etat({}, 1), etat({}, 1))).to.equal(0)
		end)
	end)

	describe("Le son d'une arme", function()
		it("distingue le coup au corps à corps du tir", function()
			expect(Ressenti.sonArme({ distance = false, degats = 1, cadence = 1, portee = 1 })).to.equal("coup")
			expect(Ressenti.sonArme({ distance = true, degats = 1, cadence = 1, portee = 1 })).to.equal("tir")
		end)

		it("existe pour chaque arme du catalogue dans Reglages.SONS", function()
			for _, achat in Reglages.ACHATS do
				if achat.effet.genre == "arme" then
					expect(typeof(Reglages.SONS[Ressenti.sonArme(achat.effet.arme)])).to.equal("string")
				end
			end
			expect(typeof(Reglages.SONS.clic)).to.equal("string")
		end)
	end)

	describe("Le recul d'une arme à distance", function()
		-- Poignée dans la main : Part1.CFrame = Part0.CFrame * C0 * C1:Inverse() (soudure RightGrip), ici dans le repère de la main.
		local C0 = CFrame.new(0, -1, 0) * CFrame.Angles(-math.pi / 2, 0, 0)
		local function poignee(c1)
			return C0 * c1:Inverse()
		end

		for nom, c1 in { identite = CFrame.new(), ["main en haut de la crosse"] = CFrame.new(0, 0.35, 0) } do
			it(`recule vers l'arrière et cabre la bouche vers le haut ({nom})`, function()
				local repos = poignee(c1)
				local tir = poignee(Ressenti.reculC1(c1, 0.45, 12))
				local relatif = repos:Inverse() * tir -- le mouvement dans le repère de l'arme (-Z : la bouche, +Y : le haut)
				expect(relatif.Position.Z > 0.3 and relatif.Position.Z <= 0.45 + 1e-6).to.equal(true) -- vers l'arrière
				local cabrage = math.deg(math.asin(relatif.LookVector.Y))
				expect(math.abs(cabrage - 12) < 1e-3).to.equal(true) -- la bouche monte de 12 degrés
			end)
		end

		it("ne bouge pas sans recul ni cabrage", function()
			local c1 = CFrame.new(0, 0.35, 0)
			local relatif = poignee(c1):Inverse() * poignee(Ressenti.reculC1(c1, 0, 0))
			expect(relatif.Position.Magnitude < 1e-6).to.equal(true)
		end)
	end)

	describe("La bouche d'une arme", function()
		local centre, avant = Vector3.new(0, 1, -2.4), Vector3.new(0, 0, -1)

		it("est au bout du canon, côté pointe, quel que soit le sens de son axe", function()
			for _, axe in { Vector3.new(0, 0, -1), Vector3.new(0, 0, 1), Vector3.new(0, 0, -3) } do
				local bouche = Ressenti.boucheCanon(centre, axe, 1.4, avant)
				expect((bouche - Vector3.new(0, 1, -3.1)).Magnitude < 1e-6).to.equal(true)
			end
		end)

		it("est au bout de la Bouche du canon à plasma (cylindre court, bien en avant de la poignée)", function()
			local bouche = Ressenti.boucheCanon(Vector3.new(0, 0.8, -2.9), Vector3.new(0, 0, -1), 0.5, avant)
			expect((bouche - Vector3.new(0, 0.8, -3.15)).Magnitude < 1e-6).to.equal(true)
		end)

		it("reste au centre d'un axe nul ou absurde", function()
			for _, axe in { Vector3.zero, Vector3.new(0 / 0, 0, 0) } do
				expect((Ressenti.boucheCanon(centre, axe, 1.4, avant) - centre).Magnitude < 1e-6).to.equal(true)
			end
		end)
	end)

	describe("Geste du corps à corps (spec 2026-12-17-armes-etages)", function()
		local R = Reglages.RESSENTI
		-- Où pointe le haut d'une arme tenue tête en haut, dans le repère de la main (-Z devant), pour ce côté poignée C1.
		local function tete(c1)
			return c1:Inverse():VectorToWorldSpace(Vector3.new(0, 1, 0))
		end

		it("bascule la tête de l'arme vers l'avant à la frappe, en arrière à l'élan", function()
			expect(tete(Ressenti.basculeC1(CFrame.new(), R.angleCoup)).Z < -0.5).to.equal(true)
			expect(tete(Ressenti.basculeC1(CFrame.new(), -R.elan)).Z > 0.3).to.equal(true)
		end)

		it(
			"part de la tenue de l'arme : une arme modelée à plat, redressée par son Grip, frappe aussi vers l'avant",
			function()
				local grip = CFrame.new(0, -0.6, 0) * CFrame.Angles(math.rad(-90), 0, 0) -- sa tête (-Z du modèle) en haut
				local function pointe(c1)
					return c1:Inverse():VectorToWorldSpace(Vector3.new(0, 0, -1))
				end
				expect(pointe(grip).Y > 0.99).to.equal(true)
				expect(pointe(Ressenti.basculeC1(grip, R.angleCoup)).Z < -0.5).to.equal(true)
			end
		)

		it("lève le bras tendu à l'élan, autour de l'épaule, même pour une épaule tournée (R6)", function()
			for _, c0 in { CFrame.new(1, 0.5, 0), CFrame.new(1, 0.5, 0) * CFrame.Angles(0, math.rad(90), 0) } do
				local leve = Ressenti.leverBras(c0, R.bras)
				local devant = (leve * c0:Inverse()):VectorToWorldSpace(Vector3.new(0, 0, -1))
				expect(devant.Y > 0.5).to.equal(true)
				expect((leve.Position - c0.Position).Magnitude < 1e-6).to.equal(true)
			end
		end)

		it("est ample et lisible : plus d'un demi-tour de bascule, moins d'une demi-seconde", function()
			expect(R.elan + R.angleCoup >= 100).to.equal(true)
			expect(R.dureeGeste > 0.2 and R.dureeGeste <= 0.6).to.equal(true)
			expect(R.dureeRayon > 0 and R.dureeRayon <= 0.5).to.equal(true)
		end)
	end)

	describe("Les réglages du ressenti", function()
		it("sont bornés : un clic bref, des étincelles peu nombreuses, un recul discret", function()
			local R = Reglages.RESSENTI
			expect(R.dureeClic > 0 and R.dureeClic <= 0.5).to.equal(true)
			expect(R.etincelles >= 1 and R.etincelles <= 20).to.equal(true)
			expect(R.enfoncement > 0 and R.enfoncement <= 0.5).to.equal(true)
			expect(R.recul > 0 and R.recul <= 1).to.equal(true)
			expect(R.cabrage > 0 and R.cabrage <= 30).to.equal(true)
			expect(R.dureeCoup > 0 and R.dureeCoup <= 0.5).to.equal(true) -- recul d'un tir
			expect(R.volume > 0 and R.volume <= 1).to.equal(true)
		end)
	end)
end
