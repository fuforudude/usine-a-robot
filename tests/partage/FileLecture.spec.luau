-- File de lecture des événements du combat : chacun joué dans l'ordre, même si le précédent ne se fait pas attendre.
return function()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local FileLecture = require(ReplicatedStorage.Partage.FileLecture)

	local function immediat(f: () -> ())
		f()
	end

	describe("FileLecture", function()
		it("joue deux événements reçus sans attente, quand le lecteur se termine tout de suite", function()
			local joues = {}
			local file = FileLecture.nouvelle(function(ev)
				table.insert(joues, ev)
			end, immediat)
			file.recevoir("debut")
			file.recevoir("tour")
			expect(#joues).to.equal(2)
			expect(joues[1]).to.equal("debut")
			expect(joues[2]).to.equal("tour")
		end)

		it("range dans l'ordre ce qui arrive pendant que le lecteur attend", function()
			local joues, reprises = {}, {}
			local file
			file = FileLecture.nouvelle(function(ev)
				table.insert(joues, ev)
			end, function(f)
				table.insert(reprises, f) -- le lecteur démarre plus tard (attente d'une animation)
			end)
			file.recevoir("a")
			file.recevoir("b")
			expect(#reprises).to.equal(1) -- un seul lecteur à la fois
			reprises[1]()
			expect(table.concat(joues, ",")).to.equal("a,b")
			file.recevoir("c") -- le lecteur a fini : un nouveau démarre
			expect(#reprises).to.equal(2)
			reprises[2]()
			expect(table.concat(joues, ",")).to.equal("a,b,c")
		end)

		it("continue après un événement qui plante, et vider() oublie ce qui attend", function()
			local joues = {}
			local file = FileLecture.nouvelle(function(ev)
				if ev == "mauvais" then
					error("boum")
				end
				table.insert(joues, ev)
			end, immediat, function() end)
			file.recevoir("mauvais")
			file.recevoir("bon")
			expect(table.concat(joues, ",")).to.equal("bon")

			local reprises = {}
			local autre = FileLecture.nouvelle(function(ev)
				table.insert(joues, ev)
			end, function(f)
				table.insert(reprises, f)
			end)
			autre.recevoir("x")
			autre.recevoir("y")
			autre.vider()
			reprises[1]()
			expect(table.concat(joues, ",")).to.equal("bon")
		end)
	end)
end
