--!strict
-- Point d'entrée du serveur : démarre les services, dans cet ordre. Une erreur ici arrête tout avant l'accueil des
-- joueurs : aucune donnée n'est chargée, donc aucune n'est abîmée.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = require(ReplicatedStorage.Partage.Remotes)
local Armes = require(script.Armes)
local Ascenseurs = require(script.Ascenseurs)
local Combats = require(script.Combats)
local Donnees = require(script.Donnees)
local Joueurs = require(script.Joueurs)
local Parcelles = require(script.Parcelles)
local Potions = require(script.Potions)
local Qa = require(script.Qa)
local TowerDefense = require(script.TowerDefense)
local Usine = require(script.Usine)

Remotes.obtenir("EtatJoueur") -- crée tous les RemoteEvent, que les clients attendent
Donnees.demarrer()
Parcelles.demarrer(Usine.contact, Usine.vider)
Usine.demarrer()
Combats.demarrer()
Armes.demarrer()
Potions.demarrer()
Ascenseurs.demarrer()
TowerDefense.demarrer()
Joueurs.demarrer()
Qa.demarrer() -- pont de QA : seulement dans Studio
