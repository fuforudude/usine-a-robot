--!strict
-- Le seul module qui touche aux données sauvegardées des joueurs. ProfileStore (Wally) gère les DataStore : verrou de
-- session, sauvegardes périodiques et à la fermeture. Voir docs/adr/0001-profilestore.md.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Regles = require(ReplicatedStorage.Partage.Regles)
local Depart = require(script.Parent.Depart)
local Profils = require(script.Parent.Profils)
local ProfileStore = require(ServerScriptService.ServerPackages.ProfileStore) :: any

type Profil = Regles.Profil

local STORE = "Joueurs" -- ne jamais renommer : toutes les sauvegardes y sont
local DELAI_CHARGEMENT = 90 -- s ; plus long que la reprise par ProfileStore d'une session abandonnée (environ 55 s)
local PAS_ATTENTE = 0.2 -- s

local ECHEC = "Impossible de charger ta progression : elle est intacte. Réessaie dans un instant."
local PLUS_RECENT = "Le jeu vient d'être mis à jour : reviens dans un instant."
local SESSION_FINIE = "Ta partie est ouverte ailleurs ou ce serveur ferme. Reviens dans un instant."

local store: any = nil
local profils: { [Player]: any } = {}
local avantFin: { (Player) -> () } = {}
local enFermeture: { [string]: boolean } = {} -- par clé : sessions finies ici, dernière écriture pas encore confirmée

local Donnees = {}

--- `f` est appelée juste avant la fin d'une session que le joueur n'a pas quittée lui-même (fermeture du serveur, partie
--- reprise sur un autre serveur), tant que son profil se modifie encore : pour créditer ce qui est en cours. Sans attente.
function Donnees.surFin(f: (Player) -> ())
	table.insert(avantFin, f)
end

--- Le profil du joueur, ou nil s'il n'est pas chargé ou plus chargé. À redemander avant chaque modification, sans le
--- garder d'une image à l'autre : après la fin de session, plus rien ne doit le modifier.
function Donnees.obtenir(joueur: Player): Profil?
	local profil = profils[joueur]
	return if profil then profil.Data else nil
end

local function renvoyer(joueur: Player, message: string)
	if joueur.Parent == Players then
		joueur:Kick(message)
	end
end

--- Charge le profil (attend) ; en cas d'échec, renvoie le joueur, laisse sa sauvegarde intacte et rend nil.
function Donnees.charger(joueur: Player): Profil?
	local cle = `Joueur_{joueur.UserId}`
	local limite = os.clock() + DELAI_CHARGEMENT
	local function abandon(): boolean
		return joueur.Parent ~= Players or os.clock() > limite
	end

	-- Retour rapide sur ce serveur : relire avant la fin de la dernière écriture rendrait une progression ancienne.
	while enFermeture[cle] and not abandon() do
		task.wait(PAS_ATTENTE)
	end
	if abandon() then
		renvoyer(joueur, ECHEC)
		return nil
	end

	local ok, resultat = pcall(function()
		return store:StartSessionAsync(cle, { Cancel = abandon })
	end)
	if not ok then
		warn(`[Donnees] chargement de {cle} : {resultat}`)
	end
	local profil = if ok then resultat else nil
	if not profil then
		renvoyer(joueur, ECHEC)
		return nil
	end

	-- Une migration qui plante a le même sort qu'une sauvegarde illisible, sinon la session resterait prise.
	local lu, lecture, refus = pcall(Profils.lire, profil.Data)
	local propre = if lu then lecture else nil
	if not propre then
		-- Rien n'a été modifié : la fin de session réécrit exactement ce qui a été lu.
		warn(`[Donnees] sauvegarde de {cle} refusée : {tostring(if lu then refus else lecture)}`)
		profil:EndSession()
		renvoyer(joueur, if refus == "plus_recent" then PLUS_RECENT else ECHEC)
		return nil
	end
	profil:AddUserId(joueur.UserId) -- RGPD : permet de retrouver et d'effacer les données d'un joueur
	profil.Data = propre
	profil.OnLastSave:Connect(function()
		if profils[joueur] == profil then
			for _, f in avantFin do
				Depart.proteger("fin de session", function() -- une erreur ici ne doit jamais empêcher la sauvegarde
					f(joueur)
				end)
			end
		end
	end)
	profil.OnSessionEnd:Connect(function()
		enFermeture[cle] = true
		if profils[joueur] == profil then -- pas un départ : autre serveur ou fermeture
			profils[joueur] = nil
			renvoyer(joueur, SESSION_FINIE)
		end
	end)
	profil.OnAfterSave:Connect(function()
		if not profil:IsActive() then
			enFermeture[cle] = nil
		end
	end)
	if joueur.Parent ~= Players then
		profil:EndSession()
		return nil
	end
	profils[joueur] = profil
	return propre
end

--- Fin de session au départ du joueur : le profil n'est plus modifiable, puis il est sauvegardé.
function Donnees.decharger(joueur: Player)
	local profil = profils[joueur]
	if profil then
		profils[joueur] = nil
		profil:EndSession()
	end
end

function Donnees.demarrer()
	store = ProfileStore.New(STORE, Regles.profilNeuf())
end

return Donnees
