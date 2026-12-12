--!strict
-- Livraison d'un événement qui ne doit être ni perdu ni montré deux fois, quel que soit l'ordre d'arrivée : l'événement
-- (déposer), l'ouverture (la condition est remplie : par exemple le premier état est arrivé) et le premier écran abonné.
-- Une valeur déposée est gardée jusqu'à ce que l'ouverture ait eu lieu ET qu'au moins un auditeur existe ; elle est alors
-- livrée une fois à chaque auditeur présent, puis oubliée. Module pur : se teste dans Lune.

export type Livraison<T> = {
	deposer: (valeur: T) -> (),
	ouvrir: () -> (), -- la condition est remplie : livre ce qui attendait
	abonner: ((valeur: T) -> ()) -> () -> (), -- rend la fonction qui se désabonne
}

local Livraison = {}

--- `lancer` appelle chaque auditeur de façon isolée (task.spawn côté jeu) : une erreur chez l'un ne coupe pas les suivants.
--- Par défaut : un appel protégé par pcall, l'erreur est écrite par `warn`.
function Livraison.nouvelle<T>(lancer: ((() -> ()) -> ())?): Livraison<T>
	local appeler = lancer
		or function(travail: () -> ())
			xpcall(travail, function(erreur: unknown)
				warn(`[Livraison] auditeur en erreur : {erreur}`)
			end)
		end
	local attente: { T } = {}
	local auditeurs: { (T) -> () } = {}
	local ouvert = false

	local function vider()
		if not ouvert or #auditeurs == 0 then
			return
		end
		local valeurs = attente
		attente = {}
		for _, valeur in valeurs do
			for _, auditeur in table.clone(auditeurs) do
				appeler(function()
					auditeur(valeur)
				end)
			end
		end
	end

	return {
		deposer = function(valeur: T)
			table.insert(attente, valeur)
			vider()
		end,
		ouvrir = function()
			ouvert = true
			vider()
		end,
		abonner = function(fonction: (T) -> ()): () -> ()
			table.insert(auditeurs, fonction)
			vider()
			return function()
				local rang = table.find(auditeurs, fonction)
				if rang then
					table.remove(auditeurs, rang)
				end
			end
		end,
	}
end

return Livraison
