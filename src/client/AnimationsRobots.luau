--!strict
-- Animations de combat des robots (spec 2026-12-18-v3-combat-tour-par-tour, tâche World) : coup, tir, soin, bouclier,
-- special (Reglages.Animation), environ 1 s chacune. Purement visuel et local : l'UI (lecture du combat) les appelle sur
-- les modèles qu'elle a posés dans l'arène ; aucune n'attend le serveur.
--
-- CONTRAT (pièces nommées des modèles de ReplicatedStorage.Robots et RobotsCorrompus, voir l'en-tête de
-- outils/monde/Robots.luau) :
--   Corps (PrimaryPart) : tout le robot suit Corps ; ses attaches PivotArme (épaule du geste) et PointTir (départ d'un
--     tir ou d'un soin).
--   BrasArme, Arme : tournent ensemble autour de PivotArme (le geste). Les autres pièces suivent Corps.
--   Le modèle peut être mis à l'échelle (Model:ScaleTo) avant : les distances suivent Model:GetScale().
-- Poses (pures, testées) : partage/PosesRobots ; PosesRobots.IMPACT[animation] x duree = instant où montrer les résultats.
--
-- Usage : AnimationsRobots.jouer(modele, "coup", { cible = positionDeLaCible, duree = 1.2 }) bloque jusqu'à la fin et
-- remet le robot à sa place ; le lancer dans task.spawn pour ne pas attendre. Ne pas jouer deux animations à la fois sur
-- le même modèle (la seconde attend la fin de la première).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local PosesRobots = require(ReplicatedStorage.Partage.PosesRobots)

export type Options = {
	cible: Vector3?, -- point visé (centre de la cible) : coup, tir, soin et bouclier sur un autre ; nil : sur soi
	duree: number?, -- secondes (défaut 1)
	ecart: number?, -- studs entre le robot et sa cible au contact (coup) ; défaut : 2,4 x échelle
	parent: Instance?, -- où poser les effets passagers (défaut : workspace)
	arreter: (() -> boolean)?, -- vrai : l'animation s'arrête là, sans rien remettre en place (robot abattu, détruit)
	sansEffets: boolean?, -- le geste seul : l'appelant montre lui-même le tir et l'impact (tower defense)
}

local SOIN = Color3.fromRGB(90, 255, 140)
local BOUCLIER = Color3.fromRGB(110, 200, 255)
local SPECIAL = Color3.fromRGB(255, 200, 60)

local AnimationsRobots = {}

local enCours: { [Model]: boolean } = {}

-- Une pièce d'effet passagère : ancrée, sans collision ni requête, sans ombre.
local function effet(parent: Instance, taille: Vector3, cadre: CFrame, couleur: Color3, forme: Enum.PartType?): Part
	local p = Instance.new("Part")
	p.Name = "EffetCombat"
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Material = Enum.Material.Neon
	p.Color = couleur
	p.Size = taille
	p.CFrame = cadre
	if forme then
		p.Shape = forme
	end
	p.Parent = parent
	return p
end

local function fondre(p: Part, duree: number, taille: Vector3?, cadre: CFrame?)
	local but: { [string]: any } = { Transparency = 1 }
	if taille then
		but.Size = taille
	end
	if cadre then
		but.CFrame = cadre
	end
	local tween = TweenService:Create(p, TweenInfo.new(duree, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), but)
	tween.Completed:Once(function()
		p:Destroy()
	end)
	tween:Play()
end

-- Couleur du tir d'un robot : celle de ses yeux (rouges pour un corrompu).
local function couleurTir(modele: Model): Color3
	local oeil = modele:FindFirstChild("Oeil") or modele:FindFirstChild("Phare") or modele:FindFirstChild("Cerveau")
	return if oeil and oeil:IsA("BasePart") then oeil.Color else SPECIAL
end

-- Éclair blanc d'un coup reçu.
local function eclat(ou: Vector3, s: number, parent: Instance, duree: number)
	local p = effet(parent, Vector3.one * 0.6 * s, CFrame.new(ou), Color3.new(1, 1, 1), Enum.PartType.Ball)
	p.Transparency = 0.2
	fondre(p, duree * 0.25, Vector3.one * 2.2 * s)
end

-- Effet au moment de l'impact, au point `ou` (échelle s) ; sol : point au sol sous le robot qui joue.
local function impact(
	animation: string,
	modele: Model,
	ou: Vector3,
	sol: Vector3,
	s: number,
	parent: Instance,
	duree: number
)
	if animation == "coup" or animation == "tir" then
		eclat(ou, s, parent, duree)
	elseif animation == "soin" then
		for k = 1, 3 do
			local angle = k * 2 * math.pi / 3
			local depart = ou + Vector3.new(math.cos(angle), 0, math.sin(angle)) * 0.9 * s
			for _, taille in { Vector3.new(0.45, 0.15, 0.1), Vector3.new(0.15, 0.45, 0.1) } do
				local p = effet(parent, taille * s, CFrame.new(depart), SOIN)
				fondre(p, duree * 0.45, nil, CFrame.new(depart + Vector3.new(0, 1.8 * s, 0)))
			end
		end
	elseif animation == "bouclier" then
		local p = effet(parent, Vector3.one * 1.5 * s, CFrame.new(ou), BOUCLIER, Enum.PartType.Ball)
		p.Material = Enum.Material.ForceField
		p.Transparency = 0.1
		fondre(p, duree * 0.6, Vector3.one * 3.6 * s)
	elseif animation == "special" then
		local anneau = CFrame.new(sol + Vector3.new(0, 0.1, 0)) * CFrame.Angles(0, 0, math.pi / 2)
		local p = effet(parent, Vector3.new(0.1, 1, 1) * 2 * s, anneau, couleurTir(modele), Enum.PartType.Cylinder)
		p.Transparency = 0.2
		fondre(p, duree * 0.35, Vector3.new(0.1, 7, 7) * s)
		if (ou - sol).Magnitude > 3 * s then -- spéciale lancée sur une autre cible
			eclat(ou, s, parent, duree)
		end
	end
end

-- Projectile du tir : de `depart` à `arrivee` en `vol` secondes.
local function projectile(modele: Model, depart: Vector3, arrivee: Vector3, vol: number, s: number, parent: Instance)
	local longueur = 0.9 * s
	local p =
		effet(parent, Vector3.new(0.22 * s, 0.22 * s, longueur), CFrame.lookAt(depart, arrivee), couleurTir(modele))
	local tween = TweenService:Create(p, TweenInfo.new(vol, Enum.EasingStyle.Linear), {
		CFrame = CFrame.lookAt(arrivee, arrivee + (arrivee - depart)),
	})
	tween.Completed:Once(function()
		p:Destroy()
	end)
	tween:Play()
end

--- Joue `animation` sur `modele` (posé à sa place, Corps comme PrimaryPart) et le remet à sa place à la fin.
function AnimationsRobots.jouer(modele: Model, animation: string, options: Options?)
	local o: Options = options or {}
	local corps = modele.PrimaryPart
	if not corps then
		return
	end
	while enCours[modele] do
		task.wait()
	end
	enCours[modele] = true
	local duree = math.max(o.duree or 1, 0.1)
	local parent = o.parent or workspace
	local s = modele:GetScale()
	local base = corps.CFrame
	local pivotAttache = corps:FindFirstChild("PivotArme")
	local pivot = if pivotAttache and pivotAttache:IsA("Attachment") then pivotAttache.CFrame else CFrame.identity
	local tirAttache = corps:FindFirstChild("PointTir")
	-- Les pièces et leur place dans le repère de Corps ; le geste pour BrasArme et Arme.
	local pieces: { { part: BasePart, decalage: CFrame, geste: boolean } } = {}
	for _, enfant in modele:GetChildren() do
		if enfant:IsA("BasePart") and enfant ~= corps then
			table.insert(pieces, {
				part = enfant,
				decalage = base:ToObjectSpace(enfant.CFrame),
				geste = enfant.Name == "BrasArme" or enfant.Name == "Arme",
			})
		end
	end
	-- Le coup va jusqu'au contact : la cible moins l'écart, à hauteur de la place du robot.
	local deplacement = Vector3.zero
	if animation == "coup" and o.cible then
		local plat = Vector3.new(o.cible.X - base.Position.X, 0, o.cible.Z - base.Position.Z)
		local distance = plat.Magnitude
		local ecart = o.ecart or 2.4 * s
		if distance > ecart then
			deplacement = plat.Unit * (distance - ecart)
		end
	end
	local lieu = o.cible or corps.Position
	local boite, taille = modele:GetBoundingBox()
	local sol = Vector3.new(base.Position.X, boite.Position.Y - taille.Y / 2, base.Position.Z)
	local instantImpact = (PosesRobots.IMPACT :: any)[animation] or 0.5
	local tirParti, impactMontre = false, false

	local function poser(t: number)
		local pose = PosesRobots.pose(animation, t)
		local cadre = (base + deplacement * pose.avance)
			* CFrame.new(0, pose.hauteur * s, pose.recul * s)
			* CFrame.Angles(0, pose.tour, 0)
			* CFrame.Angles(-pose.inclinaison, 0, 0)
		corps.CFrame = cadre
		local geste = pivot * CFrame.Angles(pose.geste, 0, 0) * pivot:Inverse()
		for _, p in pieces do
			p.part.CFrame = if p.geste then cadre * geste * p.decalage else cadre * p.decalage
		end
	end

	local arreter = o.arreter
	local debut = os.clock()
	while true do
		local t = (os.clock() - debut) / duree
		if t >= 1 then
			break
		end
		if arreter and arreter() then
			enCours[modele] = nil
			return
		end
		poser(t)
		if animation == "tir" and not o.sansEffets and not tirParti and t >= PosesRobots.DEPART_TIR then
			tirParti = true
			local depart = if tirAttache and tirAttache:IsA("Attachment")
				then tirAttache.WorldPosition
				else corps.Position
			local vol = (instantImpact - PosesRobots.DEPART_TIR) * duree
			projectile(modele, depart, lieu, vol, s, parent)
		end
		if not (o.sansEffets or impactMontre) and t >= instantImpact then
			impactMontre = true
			impact(animation, modele, lieu, sol, s, parent, duree)
		end
		RunService.Heartbeat:Wait()
	end
	if arreter and arreter() then -- abattu dans la dernière image : on le laisse où il est
		enCours[modele] = nil
		return
	end
	if not (o.sansEffets or impactMontre) then -- image trop longue : l'effet se montre quand même
		impact(animation, modele, lieu, sol, s, parent, duree)
	end
	corps.CFrame = base
	for _, p in pieces do
		p.part.CFrame = base * p.decalage
	end
	enCours[modele] = nil
end

return AnimationsRobots
