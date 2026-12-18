--!strict
-- Poses des animations de combat des robots (spec 2026-12-18-v3-combat-tour-par-tour, contrat World), en fonctions pures :
-- client/AnimationsRobots les applique aux pièces nommées des modèles (contrat en tête de outils/monde/Robots.luau). Une
-- animation (Reglages.Animation) dure ce que l'appelant veut (Reglages.COMBAT.dureeAction, divisée par la vitesse) : ici
-- tout se compte en part de cette durée, de 0 (début) à 1 (fin), et le robot est au repos aux deux bouts.
--   coup : élan vers la cible, bras levé puis abattu, retour ;   tir : visée, recul au départ du tir ;
--   soin : petit saut, bras levé ;   bouclier : accroupi, bras en garde ;   special : bond, tour complet, retombée.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Reglages = require(ReplicatedStorage.Partage.Reglages)

export type Pose = {
	avance: number, -- part du chemin vers la cible (0 : sa place ; 1 : au contact)
	hauteur: number, -- studs (robot à l'échelle 1) au-dessus de sa place
	recul: number, -- studs (échelle 1) vers l'arrière du robot
	inclinaison: number, -- radians, buste penché vers l'avant (positif) ou l'arrière
	geste: number, -- radians, BrasArme et Arme autour de PivotArme (positif : vers l'avant et le haut)
	tour: number, -- radians autour de la verticale (0 ou 2 pi : de face)
}

local REPOS: Pose = { avance = 0, hauteur = 0, recul = 0, inclinaison = 0, geste = 0, tour = 0 }

-- Images clés : t (part de la durée) et les champs de la pose qui ne sont pas au repos.
type Cle = { t: number, pose: { [string]: number } }

local CLES: { [Reglages.Animation]: { Cle } } = {
	coup = {
		{ t = 0, pose = {} },
		{ t = 0.25, pose = { avance = 0.4, inclinaison = -0.15, geste = 2.6 } },
		{ t = 0.45, pose = { avance = 0.9, inclinaison = 0.35, geste = 1 } },
		{ t = 0.6, pose = { avance = 0.85, inclinaison = 0.25, geste = 0.8 } },
		{ t = 1, pose = {} },
	},
	tir = {
		{ t = 0, pose = {} },
		{ t = 0.25, pose = { geste = 1.5, inclinaison = -0.05 } },
		{ t = 0.35, pose = { geste = 1.75, recul = 0.4, inclinaison = -0.15 } },
		{ t = 0.7, pose = { geste = 1.5 } },
		{ t = 1, pose = {} },
	},
	soin = {
		{ t = 0, pose = {} },
		{ t = 0.3, pose = { hauteur = 0.6, geste = 2.8, inclinaison = -0.1 } },
		{ t = 0.55, pose = { hauteur = 0.3, geste = 2.6 } },
		{ t = 0.8, pose = { geste = 1 } },
		{ t = 1, pose = {} },
	},
	bouclier = {
		{ t = 0, pose = {} },
		{ t = 0.25, pose = { hauteur = -0.15, inclinaison = 0.25, geste = 1.3 } },
		{ t = 0.75, pose = { hauteur = -0.15, inclinaison = 0.2, geste = 1.3 } },
		{ t = 1, pose = {} },
	},
	special = {
		{ t = 0, pose = {} },
		{ t = 0.15, pose = { hauteur = -0.15, inclinaison = 0.2 } },
		{ t = 0.4, pose = { hauteur = 1.4, tour = math.pi, geste = 2.6 } },
		{ t = 0.6, pose = { hauteur = 1.2, tour = 2 * math.pi, geste = 2.8 } },
		{ t = 0.75, pose = { inclinaison = 0.3, tour = 2 * math.pi, geste = 1 } },
		{ t = 1, pose = { tour = 2 * math.pi } },
	},
}

local PosesRobots = {}

-- Instant (part de la durée) où l'effet touche la cible : l'UI y montre les résultats (dégâts, soin, bouclier).
PosesRobots.IMPACT = {
	coup = 0.45,
	tir = 0.6,
	soin = 0.55,
	bouclier = 0.35,
	special = 0.75,
} :: { [Reglages.Animation]: number }

-- Départ du projectile d'un tir (de PointTir à la cible, arrivée à IMPACT.tir).
PosesRobots.DEPART_TIR = 0.35

PosesRobots.REPOS = REPOS

local function adoucir(x: number): number
	return x * x * (3 - 2 * x)
end

--- La pose de `animation` à la part `t` de sa durée (bornée à [0, 1]) ; une animation inconnue reste au repos.
function PosesRobots.pose(animation: string, t: number): Pose
	local cles = CLES[animation :: Reglages.Animation]
	if not cles or t ~= t then
		return table.clone(REPOS)
	end
	local x = math.clamp(t, 0, 1)
	local a, b = cles[1], cles[#cles]
	for k = 1, #cles - 1 do
		if x <= cles[k + 1].t then
			a, b = cles[k], cles[k + 1]
			break
		end
	end
	local f = if b.t > a.t then adoucir((x - a.t) / (b.t - a.t)) else 1
	local pose: { [string]: number } = {}
	for champ, repos in REPOS :: any do
		local va, vb = a.pose[champ] or repos, b.pose[champ] or repos
		pose[champ] = va + (vb - va) * f
	end
	return pose :: any
end

return PosesRobots
