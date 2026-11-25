--!strict
-- Production d'une usine, en fonctions pures : naissance et vente des pièces. Les pièces n'existent que dans cette table,
-- rangée par joueur (jamais par parcelle) : l'abandonner, c'est perdre les pièces en vol, qui ne créditent plus personne.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Reglages = require(ReplicatedStorage.Partage.Reglages)
local Regles = require(ReplicatedStorage.Partage.Regles)

export type Piece = { valeur: number, vente: number } -- vente : instant du crédit
export type Naissance = { trajet: string, depart: number }
export type Chaine = {
	prochaines: { [string]: number }, -- par générateur, instant de sa prochaine pièce
	pieces: { Piece },
}

local Chaine = {}

function Chaine.neuve(): Chaine
	return { prochaines = {}, pieces = {} }
end

-- DÉFAUT PROVISOIRE (à trancher par l'utilisateur) : la valeur d'une pièce est fixée à sa naissance. Pour la fixer à la
-- vente, garder le générateur dans Piece et appeler ceci à la vente.
local function valeur(generateurId: string, achats: Regles.Achats, renaissances: number): number
	return Regles.valeurPiece(generateurId, Regles.ameliorateursTraverses(generateurId, achats), renaissances)
end

--- Fait naître et vend ce qui est dû à `maintenant` ; rend l'argent gagné et les pièces nées depuis l'appel précédent.
--- Les instants viennent tous d'une même horloge qui ne recule pas.
function Chaine.avancer(
	chaine: Chaine,
	achats: Regles.Achats,
	renaissances: number,
	maintenant: number
): (number, { Naissance })
	local naissances: { Naissance } = {}
	for _, achat in Reglages.ACHATS do
		local effet = achat.effet
		if effet.genre == "generateur" and achats[achat.id] then
			local prochaine = chaine.prochaines[achat.id] or maintenant + effet.periode
			while prochaine <= maintenant do
				table.insert(naissances, { trajet = achat.id, depart = prochaine })
				table.insert(chaine.pieces, {
					valeur = valeur(achat.id, achats, renaissances),
					vente = prochaine + Regles.dureeTrajet(achat.id),
				})
				prochaine += effet.periode
			end
			chaine.prochaines[achat.id] = prochaine
		end
	end

	local gain = 0
	local pieces = chaine.pieces
	for i = #pieces, 1, -1 do
		if pieces[i].vente <= maintenant then
			gain += pieces[i].valeur
			pieces[i] = pieces[#pieces]
			pieces[#pieces] = nil
		end
	end
	return gain, naissances
end

return Chaine
