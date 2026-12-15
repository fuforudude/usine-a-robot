--!strict
-- Seul endroit du jeu où l'on crée les RemoteEvent. Côté serveur, le premier appel à obtenir les crée tous, dans
-- ReplicatedStorage.Remotes : le faire au démarrage, avant l'arrivée des joueurs. Côté client, obtenir les attend.
--
-- SERVEUR VERS CLIENT
-- - EtatJoueur(etat: EtatJoueur), au propriétaire seul (FireClient). L'état complet, à chaque fois : au chargement, puis
--   à chaque changement (les ventes regroupées selon Reglages.ETAT.delaiEnvoi). Le client remplace tout son état.
-- - NaissancePiece(parcelle: number, trajet: string, depart: number), à tous (FireAllClients).
--     parcelle : 1 à 6 ; trajet : identifiant du générateur, la pièce part de Disposition.departTapis(trajet) et va à la
--     bouche de la vente (Disposition.distanceVente) ; depart : workspace:GetServerTimeNow() à la naissance. Durée :
--     Regles.dureeTrajet(trajet) : le serveur crédite à depart + durée, et le robot disparaît à cet instant. Purement
--     visuel : la vente est calculée par le serveur ; à pleine production, plusieurs robots proches peuvent n'en faire
--     qu'un à l'écran (badge « ×N »).
--     Quand le bâtiment d'un générateur disparaît (départ du joueur, renaissance : signal de retrait du tag
--     Disposition.TAGS.batiment), le client efface ses pièces encore en route.
-- - GainHorsLigne(montant: number, duree: number), au joueur seul, une fois après son premier EtatJoueur, si montant >= 1.
--     montant : argent déjà versé (compris dans EtatJoueur) ; duree : secondes d'absence réelles, avant plafond.
-- - Message(texte: string, genre: GenreMessage), au joueur seul : texte français prêt à afficher, quelques secondes.
--
-- CLIENT VERS SERVEUR : un seul.
-- - DemandeRenaissance(), sans argument. Le serveur ignore tout argument reçu, refuse plus d'une demande par joueur
--   toutes les Reglages.RENAISSANCE.delaiDemande secondes, et revérifie Regles.renaissancePossible. Réponse : un
--   EtatJoueur en cas de succès, un Message sinon (rien si la demande est trop rapprochée).
-- Les achats ne passent par aucun RemoteEvent : le serveur écoute Touched sur les boutons.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

export type EtatJoueur = {
	argent: number, -- à afficher arrondi vers le bas
	revenu: number, -- revenu théorique par seconde, renaissances comprises
	renaissances: number, -- multiplicateur : Regles.multiplicateur(renaissances)
	achats: { [string]: boolean }, -- renaissance proposée si Regles.renaissancePossible(achats)
}

export type GenreMessage = "info" | "succes" | "erreur"

export type Nom = "EtatJoueur" | "NaissancePiece" | "GainHorsLigne" | "Message" | "DemandeRenaissance"

local NOMS: { Nom } = { "EtatJoueur", "NaissancePiece", "GainHorsLigne", "Message", "DemandeRenaissance" }
local DELAI = 30 -- s d'attente côté client

local Remotes = {}

--- Le RemoteEvent de ce nom (serveur : le crée au besoin ; client : l'attend, erreur s'il n'arrive jamais).
function Remotes.obtenir(nom: Nom): RemoteEvent
	local dossier: Instance?
	if RunService:IsServer() then
		dossier = ReplicatedStorage:FindFirstChild("Remotes")
		if not dossier then
			local neuf = Instance.new("Folder")
			neuf.Name = "Remotes"
			for _, nomRemote in NOMS do
				local remote = Instance.new("RemoteEvent")
				remote.Name = nomRemote
				remote.Parent = neuf
			end
			neuf.Parent = ReplicatedStorage
			dossier = neuf
		end
	else
		dossier = ReplicatedStorage:WaitForChild("Remotes", DELAI)
	end
	assert(dossier, "ReplicatedStorage.Remotes absent : le serveur ne l'a pas créé")
	local remote = dossier:WaitForChild(nom, DELAI)
	assert(remote and remote:IsA("RemoteEvent"), `RemoteEvent {nom} absent`)
	return remote
end

return Remotes
