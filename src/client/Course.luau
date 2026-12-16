--!strict
-- Course (spec 2026-12-16-armes-course-portail) : Maj maintenue sur PC, gâchette gauche (L2) sur manette ; rien n'est
-- ajouté à l'écran, donc pas de course sur mobile. Système d'entrée de Roblox (InputContext, InputAction). La Maj ne
-- sert plus au verrouillage de la souris (StarterPlayer.EnableMouseLockOption = false, default.project.json).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Reglages = require(ReplicatedStorage.Partage.Reglages)

local TOUCHES = { Enum.KeyCode.LeftShift, Enum.KeyCode.RightShift, Enum.KeyCode.ButtonL2 }

local contexte: InputContext? = nil
local connexions: { RBXScriptConnection } = {}

local Course = {}

function Course.demarrer()
	local joueur = Players.LocalPlayer
	local nouveau = Instance.new("InputContext")
	nouveau.Name = "Course"
	local action = Instance.new("InputAction") -- de type Bool : pressée ou non
	action.Name = "Courir"
	action.Parent = nouveau
	for _, touche in TOUCHES do
		local liaison = Instance.new("InputBinding")
		liaison.KeyCode = touche
		liaison.Parent = action
	end
	nouveau.Parent = joueur:WaitForChild("PlayerScripts")
	contexte = nouveau

	local function appliquer()
		local personnage = joueur.Character
		local humanoide = if personnage then personnage:FindFirstChildOfClass("Humanoid") else nil
		if humanoide then
			local court = action:GetState() == true
			humanoide.WalkSpeed = if court then Reglages.JOUEURS.vitesseCourse else Reglages.JOUEURS.vitesseMarche
		end
	end
	table.insert(connexions, action.StateChanged:Connect(appliquer))
	table.insert(
		connexions,
		joueur.CharacterAdded:Connect(function(personnage)
			personnage:WaitForChild("Humanoid", 10)
			appliquer()
		end)
	)
end

function Course.arreter()
	for _, connexion in connexions do
		connexion:Disconnect()
	end
	table.clear(connexions)
	if contexte then
		contexte:Destroy()
		contexte = nil
	end
end

return Course
