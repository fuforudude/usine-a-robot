--!strict
-- Affichage des nombres du jeu, en fonctions pures (ni game, ni require) : testé dans Lune.
-- Les valeurs sont toujours arrondies VERS LE BAS : jamais plus d'argent affiché que le joueur n'en a.

local Nombres = {}

-- Puissances de 1000, notation française : k (mille), M (million), Md (milliard), Bn (billion), Bd (billiard), Tn (trillion).
local SUFFIXES = { "k", "M", "Md", "Bn", "Bd", "Tn" }
local EPSILON = 1e-9 -- 1,15 x 100 vaut 114,999… en flottant : sans cela, 1,15 s'afficherait 1,14

--- Virgule décimale française, zéros de fin retirés : 1.50 -> "1,5", 2.00 -> "2".
local function texteDecimal(valeur: number, decimales: number): string
	local texte = string.format(`%.{decimales}f`, valeur)
	if decimales > 0 then
		texte = string.gsub(texte, "0+$", "")
		texte = string.gsub(texte, "%.$", "")
	end
	return (string.gsub(texte, "%.", ","))
end

--- Arrondi vers le bas à `decimales` décimales.
local function plancher(valeur: number, decimales: number): number
	local echelle = 10 ^ decimales
	return math.floor(valeur * echelle + EPSILON) / echelle
end

--- Nombre abrégé sur trois chiffres significatifs : 950 -> "950", 12 345 -> "12,3 k", 1 500 000 -> "1,5 M".
--- `decimales` : décimales gardées sous 1 000 (0 pour de l'argent, 1 pour un revenu par seconde).
--- `serre` : sans espace avant le suffixe (« 12,3k »), pour les places étroites comme le HUD d'un petit téléphone.
--- Négatif : signe moins devant. NaN : "0". Infini : "∞".
function Nombres.abreger(valeur: number, decimales: number?, serre: boolean?): string
	if valeur ~= valeur then
		return "0"
	elseif valeur < 0 then
		return "-" .. Nombres.abreger(-valeur, decimales, serre)
	elseif valeur == math.huge then
		return "∞"
	end
	if valeur < 1000 then
		return texteDecimal(plancher(valeur, decimales or 0), decimales or 0)
	end
	local rang, reduit = 0, valeur
	while reduit >= 1000 and rang < #SUFFIXES do
		reduit /= 1000
		rang += 1
	end
	local chiffres = if reduit < 10 then 2 elseif reduit < 100 then 1 else 0
	-- 999 999,9 doit donner « 999 k » et non « 1000 k » : l'arrondi vers le bas ne franchit jamais le palier.
	return texteDecimal(plancher(reduit, chiffres), chiffres) .. (if serre then "" else " ") .. SUFFIXES[rang]
end

--- Durée lisible : 45 -> "45 s", 125 -> "2 min 05 s", 6 h -> "6 h 00 min". Négatif ou NaN : "0 s".
function Nombres.duree(secondes: number): string
	if not (secondes > 0) or secondes == math.huge then
		return "0 s"
	end
	local total = math.floor(secondes)
	if total >= 3600 then
		return string.format("%d h %02d min", total // 3600, (total % 3600) // 60)
	elseif total >= 60 then
		return string.format("%d min %02d s", total // 60, total % 60)
	end
	return string.format("%d s", total)
end

return Nombres
