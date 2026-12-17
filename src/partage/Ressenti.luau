--!strict
-- Ressenti des actions (spec 2026-12-17-ressenti-ascenseur), en fonctions pures : le client (RetourClic, Attaque) en tire
-- ses effets visuels et sonores ; rien ici ne touche au jeu ni ne change ce que le serveur valide.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Reglages = require(ReplicatedStorage.Partage.Reglages)

local Ressenti = {}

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

--- Le côté poignée (C1 de la soudure RightGrip) d'une arme à distance au plus fort de son tir. La poignée est placée par
--- Part0.CFrame * C0 * C1:Inverse() : décaler C1 de +Z pousse donc la poignée vers +Z de l'arme (vers la bouche), et
--- tourner C1 de +a la baisse. Il faut l'inverse pour reculer de `recul` studs et relever la bouche de `cabrage` degrés.
function Ressenti.reculC1(origine: CFrame, recul: number, cabrage: number): CFrame
	return origine * CFrame.new(0, 0, -recul) * CFrame.Angles(-math.rad(cabrage), 0, 0)
end

--- Le côté poignée (C1 de la soudure RightGrip) d'une arme au corps à corps basculée de `degres` autour de l'axe X de la
--- main (spec 2026-12-17-armes-etages) : positif, la tête de l'arme tenue en haut part vers l'avant (frappe) ; négatif,
--- vers l'arrière (élan). La bascule se fait dans le repère de la main : elle part de la tenue, quel que soit le Grip.
function Ressenti.basculeC1(origine: CFrame, degres: number): CFrame
	return origine * CFrame.Angles(math.rad(degres), 0, 0)
end

--- Le décalage à ajouter à gauche du Transform de l'épaule droite (AnimationConstraint de l'Avatar Joint Upgrade, ou
--- Motor6D) pour lever le bras de `degres` vers le haut (négatif : vers le bas), autour de l'épaule et de l'axe
--- gauche-droite du torse. `repere` : le repère de la jointure dans le torse (Attachment0.CFrame, ou C0 d'un Motor6D),
--- dont seule l'orientation compte (R15 ou R6 tourné).
function Ressenti.leverBras(repere: CFrame, degres: number): CFrame
	local orientation = repere.Rotation
	return orientation:Inverse() * CFrame.Angles(math.rad(degres), 0, 0) * orientation
end

-- Quadratique : accélère (In), freine (Out) ou les deux (InOut), de 0 à 1.
local function adoucir(x: number, sens: "In" | "Out" | "InOut"): number
	if sens == "In" then
		return x * x
	elseif sens == "Out" then
		return 1 - (1 - x) * (1 - x)
	end
	return if x < 0.5 then 2 * x * x else 1 - (-2 * x + 2) ^ 2 / 2
end

-- Le geste du bras au corps à corps : élan (lever de `bras`), frappe (jusqu'à `bras / 2` sous le repos), retour.
local ETAPES_BRAS: { { part: number, vers: number, sens: "In" | "Out" | "InOut" } } = {
	{ part = 0.3, vers = 1, sens = "Out" },
	{ part = 0.25, vers = -0.5, sens = "In" },
	{ part = 0.45, vers = 0, sens = "InOut" },
}

--- L'angle (degrés, positif vers le haut) du bras qui frappe au corps à corps, `t` secondes après le début du geste
--- (Reglages.RESSENTI : bras, dureeGeste) ; 0 avant et après. Mêmes temps que la bascule de l'arme (Attaque).
function Ressenti.angleBras(t: number): number
	local R = Reglages.RESSENTI
	local debut, depuis = 0, 0
	for _, etape in ETAPES_BRAS do
		local duree = R.dureeGeste * etape.part
		if t < debut + duree and t >= 0 then
			return R.bras * (depuis + (etape.vers - depuis) * adoucir((t - debut) / duree, etape.sens))
		end
		debut, depuis = debut + duree, etape.vers
	end
	return 0
end

--- La bouche d'une arme : le bout du canon (cylindre de `longueur` studs centré en `centre`, d'axe `axe`), du côté où l'arme
--- pointe (`avant`), quel que soit le sens de l'axe. Un axe nul ou illisible donne le centre.
function Ressenti.boucheCanon(centre: Vector3, axe: Vector3, longueur: number, avant: Vector3): Vector3
	local norme = axe.Magnitude
	if not (norme > 1e-6 and norme < math.huge) then
		return centre
	end
	local sens = if axe:Dot(avant) >= 0 then 1 else -1
	return centre + axe * (sens * longueur / 2 / norme)
end

--- La clé de Reglages.SONS d'un coup de cette arme : « coup » au corps à corps, « tir » à distance.
function Ressenti.sonArme(arme: Reglages.Arme): "coup" | "tir"
	return if arme.distance then "tir" else "coup"
end

return Ressenti
