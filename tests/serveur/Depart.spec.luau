-- Départ d'un joueur : l'erreur d'une étape facultative n'empêche jamais la sauvegarde qui suit.
return function()
	local ServerScriptService = game:GetService("ServerScriptService")
	local Depart = require(ServerScriptService.Serveur.Depart)

	describe("proteger", function()
		it("une erreur de Armes.partir n'empêche pas Donnees.decharger, dans l'ordre", function()
			local ordre, alertes = {}, {}
			local function armesPartir()
				table.insert(ordre, "armes")
				error("panne simulée")
			end
			local function donneesDecharger()
				table.insert(ordre, "donnees")
			end
			Depart.proteger("armes", armesPartir, function(texte)
				table.insert(alertes, texte)
			end)
			donneesDecharger()
			expect(table.concat(ordre, ",")).to.equal("armes,donnees")
			expect(#alertes).to.equal(1)
			expect(string.find(alertes[1], "panne simulée", 1, true) ~= nil).to.equal(true)
		end)

		it("rend true sans avertir quand l'étape réussit", function()
			local alertes = 0
			local ok = Depart.proteger("armes", function() end, function()
				alertes += 1
			end)
			expect(ok).to.equal(true)
			expect(alertes).to.equal(0)
		end)
	end)
end
