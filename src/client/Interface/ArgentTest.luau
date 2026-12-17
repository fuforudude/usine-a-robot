--!strict
-- Bouton « Argent de test » (spec 2026-12-17-argent-de-test) : petit, au bord gauche de l'écran, à mi-hauteur (loin du menu
-- Roblox en haut à gauche, du joystick et du saut en bas, de la barre d'armes en bas au centre). Visible seulement si le
-- serveur dit etat.testeur ; un appui envoie ArgentTest, le serveur décide du droit et du montant.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = require(ReplicatedStorage.Partage.Remotes)
local BoutonComposant = require(script.Parent.Composants.Bouton)
local Etat = require(script.Parent.Etat)
local Style = require(script.Parent.Style)
local Textes = require(script.Parent.Textes)

local ArgentTest = {}

local ecran: ScreenGui? = nil
local montre = false
local testeur = false
local remote: RemoteEvent? = nil
local desabonner: (() -> ())? = nil
local connexion: RBXScriptConnection? = nil

local function majVisibilite()
	if ecran then
		ecran.Enabled = montre and testeur
	end
end

--- Crée l'écran (une seule fois), caché jusqu'à afficher() et jusqu'à un état où testeur est vrai.
function ArgentTest.monter()
	if ecran then
		return
	end
	local neuf = Style.creerEcran("ArgentTest", 8)
	local bouton = BoutonComposant.creer(neuf, "Bouton", Textes.argentTest, Style.COULEURS.orange, Vector2.new(112, 44))
	bouton.racine.AnchorPoint = Vector2.new(0, 0.5)
	bouton.racine.Position = UDim2.fromScale(0.01, 0.4)
	bouton.racine.Size = UDim2.fromScale(0.11, 0.07)
	local limite = bouton.racine:FindFirstChildOfClass("UISizeConstraint")
	if limite then
		limite.MaxSize = Vector2.new(150, 48)
	end
	connexion = bouton.racine.Activated:Connect(function()
		if remote then
			remote:FireServer()
		end
	end)
	task.spawn(function()
		local ok, obtenu = pcall(function()
			return Remotes.obtenir("ArgentTest")
		end)
		if ok then
			remote = obtenu
		else
			warn(`[ArgentTest] remote introuvable : {obtenu}`)
		end
	end)
	neuf.Parent = Style.interfaceJoueur()
	ecran = neuf
	desabonner = Etat.surEtat(function(etat)
		testeur = etat.testeur == true
		majVisibilite()
	end)
	local deja = Etat.courant()
	if deja then
		testeur = deja.testeur == true
		majVisibilite()
	end
end

function ArgentTest.afficher()
	montre = true
	majVisibilite()
end

function ArgentTest.cacher()
	montre = false
	majVisibilite()
end

function ArgentTest.detruire()
	if desabonner then
		desabonner()
		desabonner = nil
	end
	if connexion then
		connexion:Disconnect()
		connexion = nil
	end
	if ecran then
		ecran:Destroy()
	end
	ecran, remote = nil, nil
	montre, testeur = false, false
end

return ArgentTest
