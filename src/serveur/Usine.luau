--!strict
-- La partie d'un joueur : production, achats, renaissance, gain d'absence, et l'état envoyé à son client.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Reglages = require(ReplicatedStorage.Partage.Reglages)
local Regles = require(ReplicatedStorage.Partage.Regles)
local Remotes = require(ReplicatedStorage.Partage.Remotes)
local Chaine = require(script.Parent.Chaine)
local Donnees = require(script.Parent.Donnees)
local Parcelles = require(script.Parent.Parcelles)
local Profils = require(script.Parent.Profils)
local Validation = require(script.Parent.Validation)

type Session = {
	chaine: Chaine.Chaine,
	aEnvoyer: boolean, -- une vente n'est pas encore connue du client
	dernierEnvoi: number,
	derniereDemande: number?, -- de renaissance
	bouton: string?, -- dernier bouton de sa parcelle touché, pas encore payé
	reprise: number, -- pas de production avant cet instant (après une erreur)
}

local PAS = 0.1 -- s entre deux passages de la boucle de production
local DELAI_REAPPARITION = 0.25 -- s tout masqué à la renaissance : le client voit disparaître l'achat offert et efface ses pièces

local DELAI_REPRISE = 30 -- s sans production pour un joueur dont la production vient de planter (et entre deux avertissements)

local sessions: { [Player]: Session } = {}

local Usine = {}

local function envoyerEtat(joueur: Player)
	local session, profil = sessions[joueur], Donnees.obtenir(joueur)
	if not session or not profil then
		return
	end
	session.aEnvoyer = false
	session.dernierEnvoi = os.clock()
	local etat: Remotes.EtatJoueur = {
		argent = profil.argent,
		revenu = Regles.revenuParSeconde(profil.achats, profil.renaissances),
		renaissances = profil.renaissances,
		achats = profil.achats,
	}
	Remotes.obtenir("EtatJoueur"):FireClient(joueur, etat)
end

-- Relit le profil et le propriétaire : sans effet si le joueur est parti entre-temps.
local function afficher(joueur: Player)
	local profil = Donnees.obtenir(joueur)
	if profil then
		Parcelles.afficher(joueur, profil.achats)
	end
end

--- Profil chargé : verse le gain d'absence, montre l'usine, lance la production. Aucune attente depuis le chargement.
--- Le client peut ne pas être prêt : Roblox garde les événements jusqu'à ce qu'il s'y connecte, dans l'ordre, et chaque
--- vente renvoie de toute façon l'état complet.
function Usine.ouvrir(joueur: Player, profil: Regles.Profil)
	local gain, duree = Profils.arriver(profil, os.time())
	sessions[joueur] = {
		chaine = Chaine.neuve(),
		aEnvoyer = false,
		dernierEnvoi = 0,
		derniereDemande = nil,
		bouton = nil,
		reprise = 0,
	}
	afficher(joueur)
	envoyerEtat(joueur)
	if gain >= 1 then -- en dessous, crédité sans panneau
		Remotes.obtenir("GainHorsLigne"):FireClient(joueur, gain, duree)
	end
end

--- Départ : les pièces en vol sont perdues (décision de jeu).
function Usine.fermer(joueur: Player)
	sessions[joueur] = nil
end

--- Contact avec un bouton : Parcelles a validé le personnage et la distance, Profils.acheter valide le reste.
function Usine.contact(joueur: Player, id: string, proprietaire: number)
	local session, profil = sessions[joueur], Donnees.obtenir(joueur)
	if not session or not profil then
		return
	end
	local refus = Profils.acheter(profil, id, joueur.UserId, proprietaire)
	if not refus then
		session.bouton = nil
		afficher(joueur)
		envoyerEtat(joueur)
	elseif refus == "trop_pauvre" then
		session.bouton = id
	end
end

-- Achat automatique : le joueur est resté sur un bouton devenu payable. Un seul bouton par joueur, et sa position n'est
-- regardée qu'une fois la somme réunie.
local function acheterSousLesPieds(joueur: Player, session: Session, profil: Regles.Profil)
	local id = session.bouton
	if id and profil.argent >= Reglages.PAR_ID[id].prix and Parcelles.estSurBouton(joueur, id) then
		Usine.contact(joueur, id, joueur.UserId) -- sa parcelle : estSurBouton le garantit
	end
end

local function renaissance(joueur: Player)
	local session, profil = sessions[joueur], Donnees.obtenir(joueur)
	local maintenant = os.clock()
	if
		not session
		or not profil
		or not Validation.delaiRespecte(session.derniereDemande, maintenant, Reglages.RENAISSANCE.delaiDemande)
	then
		return
	end
	session.derniereDemande = maintenant
	local neuf = Regles.renaitre(profil)
	if not neuf then
		Remotes.obtenir("Message"):FireClient(joueur, "Achète d'abord tous les bâtiments pour renaître.", "erreur")
		return
	end
	Donnees.remplacer(joueur, neuf)
	session.chaine = Chaine.neuve() -- décision de jeu : pièces en vol perdues
	session.bouton = nil
	Parcelles.masquer(joueur)
	task.delay(DELAI_REAPPARITION, afficher, joueur)
	envoyerEtat(joueur)
end

local function produirePour(joueur: Player, session: Session, maintenant: number, decalage: number)
	local profil, numero = Donnees.obtenir(joueur), Parcelles.numero(joueur)
	if not profil or not numero then
		return
	end
	local gain, naissances = Chaine.avancer(session.chaine, profil.achats, profil.renaissances, maintenant)
	if gain > 0 then
		profil.argent += gain
		session.aEnvoyer = true
	end
	local remote = Remotes.obtenir("NaissancePiece")
	for _, naissance in naissances do
		remote:FireAllClients(numero, naissance.trajet, naissance.depart + decalage)
	end
	if gain > 0 then
		acheterSousLesPieds(joueur, session, profil)
	end
	if session.aEnvoyer and maintenant - session.dernierEnvoi >= Reglages.ETAT.delaiEnvoi then
		envoyerEtat(joueur)
	end
end

local function produire()
	local maintenant = os.clock() -- les comptes suivent os.clock, qui ne saute pas ; seul l'affichage est en temps partagé
	local decalage = Workspace:GetServerTimeNow() - maintenant
	for joueur, session in sessions do
		if maintenant >= session.reprise then
			-- L'erreur d'un joueur n'arrête pas la production des autres.
			xpcall(produirePour, function(erreur)
				session.reprise = maintenant + DELAI_REPRISE
				warn(`[Usine] production de {joueur.Name} suspendue {DELAI_REPRISE} s : {erreur}\n{debug.traceback()}`)
			end, joueur, session, maintenant, decalage)
		end
	end
end

function Usine.demarrer()
	Remotes.obtenir("DemandeRenaissance").OnServerEvent:Connect(function(joueur) -- arguments du client ignorés
		renaissance(joueur)
	end)
	task.spawn(function()
		while true do
			task.wait(PAS)
			produire()
		end
	end)
end

return Usine
