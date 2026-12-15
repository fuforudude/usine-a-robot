--!strict
-- Règles pures des robots animés (src/client/AnimationPieces) : quelles portes un robot a franchies, comment se cumulent
-- les marques, combien de pièces on accepte de déplacer par image. Aucun accès à Roblox : se teste dans Lune.
local MarquesRobots = {}

export type Porte = { id: string, distance: number } -- distance depuis le début du tapis, en studs
export type Marque = { couleur: Color3?, matiere: string?, cibles: { string } }
export type Effet = { couleur: Color3?, matiere: string? }
export type Decision = "accepter" | "evincer" | "refuser"

--- Portes amélioratrices dans l'ordre où un robot les franchit : par distance sur le tapis, à égalité dans l'ordre de
--- `ordre` (Reglages.ACHATS). `distances` : distanceTapis des bâtiments (Disposition.BATIMENTS).
function MarquesRobots.portes(
	ordre: { string },
	ameliorateurs: { [string]: boolean },
	distances: { [string]: number }
): { Porte }
	local portes: { Porte } = {}
	local rang: { [string]: number } = {}
	for i, id in ordre do
		rang[id] = i
		local distance = distances[id]
		if ameliorateurs[id] and distance then
			table.insert(portes, { id = id, distance = distance })
		end
	end
	table.sort(portes, function(a: Porte, b: Porte)
		if a.distance ~= b.distance then
			return a.distance < b.distance
		end
		return rang[a.id] < rang[b.id]
	end)
	return portes
end

--- Portes franchies quand le robot est à `distance` du début du tapis, à partir de `suivante` (indice de la première
--- porte pas encore traitée). Rend le nouvel indice et, dans l'ordre du tapis, les identifiants des portes franchies dont
--- `presente` dit que le bâtiment est là (une porte non achetée ne laisse aucune marque, mais est quand même dépassée).
function MarquesRobots.franchies(
	portes: { Porte },
	suivante: number,
	distance: number,
	presente: (string) -> boolean
): (number, { string })
	local ids: { string } = {}
	while suivante <= #portes and portes[suivante].distance <= distance do
		if presente(portes[suivante].id) then
			table.insert(ids, portes[suivante].id)
		end
		suivante += 1
	end
	return suivante, ids
end

--- Noms de pièces d'un attribut Cible (« Corps,Tete ») : séparés par des virgules, espaces ignorés, vides écartés.
function MarquesRobots.parserCibles(texte: string): { string }
	local noms: { string } = {}
	for morceau in string.gmatch(texte, "[^,]+") do
		local nom = string.match(morceau, "^%s*(.-)%s*$") :: string
		if nom ~= "" then
			table.insert(noms, nom)
		end
	end
	return noms
end

--- Ajoute l'effet d'une marque à l'état d'un robot (nom de pièce -> couleur et matière courantes) : la dernière marque
--- franchie l'emporte, pièce par pièce et propriété par propriété. Rend les noms de pièces touchés.
function MarquesRobots.cumuler(etat: { [string]: Effet }, marque: Marque): { string }
	for _, nom in marque.cibles do
		local effet: Effet = etat[nom] or {}
		if marque.couleur then
			effet.couleur = marque.couleur
		end
		if marque.matiere then
			effet.matiere = marque.matiere
		end
		etat[nom] = effet
	end
	return marque.cibles
end

--- Peut-on déplacer `cout` pièces de plus quand `total` le sont déjà, sous `plafond` ? « accepter » si ça tient ;
--- sinon « evincer » pour la parcelle du joueur local (on retire des pièces d'une autre parcelle), « refuser » pour les autres.
function MarquesRobots.decider(total: number, cout: number, plafond: number, locale: boolean): Decision
	if total + cout <= plafond then
		return "accepter"
	end
	return if locale then "evincer" else "refuser"
end

return MarquesRobots
