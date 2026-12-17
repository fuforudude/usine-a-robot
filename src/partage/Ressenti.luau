--!strict
-- Ressenti des actions (spec 2026-12-17-ressenti-ascenseur), en fonctions pures : le client (RetourClic, Attaque) en tire
-- ses effets visuels et sonores ; rien ici ne touche au jeu ni ne change ce que le serveur valide.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Reglages = require(ReplicatedStorage.Partage.Reglages)

local Ressenti = {}

--- Le point où un coup « tombe », pour les étincelles : le point visé, ramené à `portee` studs de `origine` s'il est plus
--- loin. Une visée illisible (NaN, infinie) ou sur soi donne le point à `portee` droit devant (-Z).
function Ressenti.pointImpact(origine: Vector3, visee: Vector3, portee: number): Vector3
	local vers = visee - origine
	local longueur = vers.Magnitude
	if not (longueur > 1e-3 and longueur < math.huge) then
		return origine + Vector3.new(0, 0, -portee)
	end
	return origine + vers * (math.min(longueur, portee) / longueur)
end

export type Achats = { achats: { [string]: boolean }, etages: number }

--- Les identifiants d'achat de `apres` absents de `avant` (un étage acheté compte : l'id de son bouton). Au premier état
--- reçu (`avant` nil : chargement du jeu) rien n'est nouveau.
function Ressenti.achatsNouveaux(avant: Achats?, apres: Achats): { string }
	local nouveaux = {}
	if avant then
		for id, achete in apres.achats do
			if achete and not avant.achats[id] then
				table.insert(nouveaux, id)
			end
		end
		for numero = avant.etages + 1, apres.etages do
			local etage = Reglages.ETAGES[numero]
			if etage then
				table.insert(nouveaux, etage.id)
			end
		end
	end
	return nouveaux
end

--- La clé de Reglages.SONS d'un coup de cette arme : « coup » au corps à corps, « tir » à distance.
function Ressenti.sonArme(arme: Reglages.Arme): "coup" | "tir"
	return if arme.distance then "tir" else "coup"
end

return Ressenti
