--!strict
-- Lien entre les écrans de combat, la lecture 3D et le serveur :
--   le ProximityPrompt de l'arène (part taguée Disposition.TAGS.entreeArene) ouvre le choix de l'équipe ;
--   Lancer envoie LancerCombat (ChoixCombat) ; le serveur répond par Combat (le déroulé entier) ;
--   LectureCombat joue le déroulé dans l'arène du joueur ; à la fin à l'écran, FinCombat annonce le résultat ;
--   Améliorer ouvre l'écran d'amélioration (AmeliorerRobot), depuis le choix ou depuis la fin.
-- Rien n'est décidé ici : le serveur a validé et crédité, l'interface affiche.
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local DeroulCombat = require(ReplicatedStorage.Partage.DeroulCombat)
local Disposition = require(ReplicatedStorage.Partage.Disposition)
local ReglesCombat = require(ReplicatedStorage.Partage.ReglesCombat)
local Remotes = require(ReplicatedStorage.Partage.Remotes)
local LectureCombat = require(script.Parent.Parent.LectureCombat)
local Ameliorations = require(script.Parent.Ameliorations)
local ChoixCombat = require(script.Parent.ChoixCombat)
local Etat = require(script.Parent.Etat)
local FinCombat = require(script.Parent.FinCombat)

local Combats = {}

local actif = false
local connexions: { RBXScriptConnection } = {}
local suivis: { [Instance]: { RBXScriptConnection } } = {} -- entrées d'arène : connexions du prompt
local fil: thread? = nil

--- L'invite de l'arène : pas de nouveau choix tant que le combat n'est pas fini pour le serveur (lecture, puis retour sur la
--- parcelle) ; l'écran de fin, lui, se ferme et laisse la place au choix (le joueur rejoue sans cliquer sur Continuer).
local function ouvrirChoix()
	if LectureCombat.occupe() or Ameliorations.estOuvert() then
		return
	end
	FinCombat.cacher()
	ChoixCombat.afficher()
end

local function ouvrirAmelioration(retour: (() -> ())?)
	ChoixCombat.cacher()
	FinCombat.cacher()
	Ameliorations.afficher(retour)
end

--- Le serveur a accepté la demande : le combat est calculé, on le joue ; les écrans ouverts se ferment.
local function surCombat(brut: unknown)
	if not DeroulCombat.valide(brut) then
		warn("[Combats] déroulé reçu invalide : ignoré")
		return
	end
	local deroule = brut :: ReglesCombat.Deroule
	ChoixCombat.cacher()
	Ameliorations.cacher()
	FinCombat.cacher()
	-- Le serveur a crédité les gains au lancement : le compteur de l'argent ne les montre qu'à l'écran de fin.
	Etat.retenir(deroule.gains.argent)
	LectureCombat.jouer(deroule, function()
		Etat.liberer()
		FinCombat.afficher(deroule)
	end)
end

--- Branche le prompt d'une entrée d'arène (la part porte le ProximityPrompt, ou en est un).
local function suivreEntree(instance: Instance)
	if suivis[instance] then
		return
	end
	local liste: { RBXScriptConnection } = {}
	suivis[instance] = liste
	local branche: { [Instance]: boolean } = {}
	local function brancher(candidat: Instance)
		if candidat:IsA("ProximityPrompt") and not branche[candidat] then
			branche[candidat] = true
			table.insert(
				liste,
				(candidat :: ProximityPrompt).Triggered:Connect(function()
					ouvrirChoix()
				end)
			)
		end
	end
	brancher(instance)
	for _, enfant in instance:GetDescendants() do
		brancher(enfant)
	end
	-- Le prompt peut arriver après sa part : on le prend dès qu'il vient.
	table.insert(liste, instance.DescendantAdded:Connect(brancher))
end

local function oublierEntree(instance: Instance)
	local liste = suivis[instance]
	if liste then
		for _, connexion in liste do
			connexion:Disconnect()
		end
		suivis[instance] = nil
	end
end

--- Crée les trois écrans et écoute le prompt de l'arène et le déroulé du serveur. Les écrans restent fermés jusqu'au prompt.
function Combats.monter()
	if actif then
		return
	end
	actif = true
	ChoixCombat.monter()
	Ameliorations.monter()
	FinCombat.monter()
	ChoixCombat.surAmeliorer(function()
		ouvrirAmelioration(function()
			ChoixCombat.afficher()
		end)
	end)
	FinCombat.brancher(function()
		ouvrirAmelioration(nil)
	end, nil)

	local tag = Disposition.TAGS.entreeArene
	table.insert(connexions, CollectionService:GetInstanceAddedSignal(tag):Connect(suivreEntree))
	table.insert(connexions, CollectionService:GetInstanceRemovedSignal(tag):Connect(oublierEntree))
	for _, instance in CollectionService:GetTagged(tag) do
		suivreEntree(instance)
	end
	fil = task.spawn(function()
		local ok, remote = pcall(function()
			return Remotes.obtenir("Combat")
		end)
		if ok then
			table.insert(connexions, remote.OnClientEvent:Connect(surCombat))
		else
			warn(`[Combats] remote Combat introuvable : {remote}`)
		end
	end)
end

--- Rien à afficher d'office : les écrans s'ouvrent au prompt. Garde la forme monter / afficher / cacher des autres écrans.
function Combats.afficher() end

--- Ferme tous les écrans de combat (la lecture 3D continue : elle ne gêne pas).
function Combats.cacher()
	ChoixCombat.cacher()
	Ameliorations.cacher()
	FinCombat.cacher()
end

function Combats.detruire()
	if not actif then
		return
	end
	actif = false
	if fil and coroutine.status(fil) == "suspended" then
		task.cancel(fil)
	end
	fil = nil
	for _, connexion in connexions do
		connexion:Disconnect()
	end
	table.clear(connexions)
	for instance in suivis do
		oublierEntree(instance)
	end
	LectureCombat.nettoyer()
	Etat.liberer()
	FinCombat.detruire()
	Ameliorations.detruire()
	ChoixCombat.detruire()
end

return Combats
