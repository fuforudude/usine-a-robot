-- Mise en page des fenêtres de combat : le panneau tient dans la zone et le bouton de fermeture dans le bandeau, du
-- Galaxy A06 à l'ordinateur.
return function()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local MiseEnPageCombat = require(ReplicatedStorage.Partage.MiseEnPageCombat)

	-- Zones de ScreenGui (fenêtre moins la barre du haut, 58 px sur téléphone) : 705 x 280 est celle du Galaxy A06 (705 x 338).
	local ZONES =
		{ { 705, 280 }, { 800, 302 }, { 874, 344 }, { 960, 490 }, { 1179, 819 }, { 1365, 768 }, { 1920, 1080 } }

	describe("fenêtres", function()
		it("le panneau tient dans la zone, marges d'écran comprises", function()
			for _, z in ZONES do
				local l, h = MiseEnPageCombat.panneau(z[1], z[2], 860, 540)
				expect(l <= 860 and h <= 540).to.equal(true)
				expect(l <= z[1] - 2 * MiseEnPageCombat.MARGE_ECRAN).to.equal(true)
				expect(h <= z[2] - 2 * MiseEnPageCombat.MARGE_ECRAN).to.equal(true)
			end
		end)

		it("le bandeau garde la croix de fermeture, et l'intérieur reste utilisable au plus petit écran", function()
			for _, z in ZONES do
				local l, h = MiseEnPageCombat.panneau(z[1], z[2], 860, 540)
				expect(MiseEnPageCombat.bandeau(h) >= MiseEnPageCombat.FERMER + 4).to.equal(true)
				local ul, uh = MiseEnPageCombat.interieur(l, h)
				expect(ul > 0 and uh > MiseEnPageCombat.BOUTON_MIN).to.equal(true)
			end
		end)
	end)
end
