-- Passe une commande de QA au serveur du jeu, par le pont ServerStorage.PontQa (créé seulement dans Studio, voir
-- src/serveur/Qa.luau). À lancer par execute_luau, en mode Play, contexte serveur, après l'arrivée du joueur.
-- Mode d'emploi : outils/qa/LISEZMOI.md. Coller tout ce fichier en remplaçant seulement la ligne COMMANDE ci-dessous.
local COMMANDE = { action = "lire" }

local pont = game:GetService("ServerStorage"):FindFirstChild("PontQa")
	or error("[qa] pont absent : lancer le test en jeu (Play) dans Studio, côté serveur", 0)
local reponse = pont:Invoke(COMMANDE)
if not reponse.ok then
	error(reponse.texte, 0)
end
return reponse.texte
