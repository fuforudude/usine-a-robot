--!strict
-- Combats (spec 2026-12-15-combats) : demandes des clients (lancer un combat, améliorer un robot), un combat à la fois
-- par joueur, personnage posé sur la tribune de son arène puis ramené. Le combat est calculé et crédité d'un coup par
-- ReglesCombat.lancer ; le client le joue (contrat : Remotes, événement Combat).
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Disposition = require(ReplicatedStorage.Partage.Disposition)
local Reglages = require(ReplicatedStorage.Partage.Reglages)
local ReglesCombat = require(ReplicatedStorage.Partage.ReglesCombat)
local Remotes = require(ReplicatedStorage.Partage.Remotes)
local Donnees = require(script.Parent.Donnees)
local Parcelles = require(script.Parent.Parcelles)
local Usine = require(script.Parent.Usine)
local Validation = require(script.Parent.Validation)

type Session = {
	finCombat: number, -- os.clock() du retour sur la parcelle ; avant, aucun autre combat
	dernierLancement: number?,
	derniereAmelioration: number?,
	jeton: number, -- numéro du dernier combat : un retour programmé pour un combat plus ancien est ignoré
}

-- Refus d'une demande bien formée : le joueur est prévenu. Les autres (malformées) sont ignorées sans réponse.
local MESSAGES: { [string]: string } = {
	combat_en_cours = "Un combat est déjà en cours.",
	robot_verrouille = "Ce robot n'est pas encore débloqué : achète d'abord sa machine.",
	niveau_verrouille = "Gagne d'abord le niveau précédent.",
	trop_pauvre = "Pas assez de pièces de combat.",
}

local sessions: { [Player]: Session } = {}

local Combats = {}

-- La session d'un joueur chargé et pourvu d'une parcelle, créée au besoin ; nil sinon (pas encore chargé, ou parti).
local function sessionDe(joueur: Player): Session?
	if not Donnees.obtenir(joueur) or not Parcelles.numero(joueur) then
		return nil
	end
	local session = sessions[joueur]
	if not session then
		session = { finCombat = 0, dernierLancement = nil, derniereAmelioration = nil, jeton = 0 }
		sessions[joueur] = session
	end
	return session
end

local function prevenir(joueur: Player, refus: string?)
	local texte = if refus then MESSAGES[refus] else nil
	if texte then
		Remotes.obtenir("Message"):FireClient(joueur, texte, "erreur")
	end
end

--- Place du personnage sur la tribune de l'arène de cette parcelle.
function Combats.tribune(numero: number): CFrame
	local origine, tribune = Disposition.ARENES[numero], Disposition.ARENE.tribune
	local p = tribune.position
	return CFrame.new(origine.x + p.x, origine.y + p.y, origine.z + p.z) * CFrame.Angles(0, math.rad(tribune.lacet), 0)
end

local function lancer(joueur: Player, equipe: unknown, niveau: unknown)
	local session, profil, numero = sessionDe(joueur), Donnees.obtenir(joueur), Parcelles.numero(joueur)
	local maintenant = os.clock()
	if
		not session
		or not profil
		or not numero
		or not Validation.delaiRespecte(session.dernierLancement, maintenant, Reglages.COMBAT.delaiDemande)
	then
		return
	end
	session.dernierLancement = maintenant
	if maintenant < session.finCombat then
		prevenir(joueur, "combat_en_cours")
		return
	end
	-- Aucune attente entre la validation, le calcul et le crédit.
	local deroule, refus = ReglesCombat.lancer(profil, equipe, niveau)
	if not deroule then
		prevenir(joueur, refus)
		return
	end
	local retour = deroule.duree + Reglages.COMBAT.retour
	session.finCombat = maintenant + retour
	session.jeton += 1
	local jeton = session.jeton
	Parcelles.deplacer(joueur, Combats.tribune(numero))
	Remotes.obtenir("Combat"):FireClient(joueur, deroule)
	Usine.envoyerEtat(joueur)
	task.delay(retour, function()
		if sessions[joueur] == session and session.jeton == jeton then
			Parcelles.deplacer(joueur, nil)
		end
	end)
end

local function ameliorer(joueur: Player, type: unknown)
	local session, profil = sessionDe(joueur), Donnees.obtenir(joueur)
	local maintenant = os.clock()
	if
		not session
		or not profil
		or not Validation.delaiRespecte(session.derniereAmelioration, maintenant, Reglages.COMBAT.delaiDemande)
	then
		return
	end
	session.derniereAmelioration = maintenant
	local refus = ReglesCombat.ameliorer(profil, type)
	if refus then
		prevenir(joueur, refus)
		return
	end
	Usine.envoyerEtat(joueur)
end

--- Départ : le combat en cours est oublié (ses gains sont déjà crédités).
function Combats.fermer(joueur: Player)
	sessions[joueur] = nil
end

function Combats.demarrer()
	Remotes.obtenir("LancerCombat").OnServerEvent:Connect(function(joueur, equipe, niveau)
		lancer(joueur, equipe, niveau)
	end)
	Remotes.obtenir("AmeliorerRobot").OnServerEvent:Connect(function(joueur, type)
		ameliorer(joueur, type)
	end)
end

return Combats
