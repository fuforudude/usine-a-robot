--!strict
-- Salle d'attente coop du tower defense : les joueurs présents et s'ils sont prêts, le décompte ; seul à la fin du
-- décompte, attendre encore ou jouer en solo. Tout vient de SallesTD ; fermer la fenêtre quitte la salle.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local MiseEnPageCombat = require(ReplicatedStorage.Partage.MiseEnPageCombat)
local Reglages = require(ReplicatedStorage.Partage.Reglages)
local ReglesTowerDefense = require(ReplicatedStorage.Partage.ReglesTowerDefense)
local VueTowerDefense = require(ReplicatedStorage.Partage.VueTowerDefense)
local BoutonComposant = require(script.Parent.Composants.Bouton)
local Fenetre = require(script.Parent.Composants.Fenetre)
local Style = require(script.Parent.Style)
local Textes = require(script.Parent.Textes)

local TD = Reglages.TOWER_DEFENSE

export type Actions = {
	pret: (boolean) -> (),
	solo: (ReglesTowerDefense.SalleTD) -> (),
	quitter: () -> (),
}

local SalleTD = {}

local fenetre: Fenetre.Fenetre? = nil
local titre: TextLabel? = nil
local lignes: { TextLabel } = {}
local decompte: TextLabel? = nil
local pret: BoutonComposant.Bouton? = nil
local attendre: BoutonComposant.Bouton? = nil
local passerSolo: BoutonComposant.Bouton? = nil
local salle: ReglesTowerDefense.SalleTD? = nil
local suisPret = false
local patiente = false -- « Attendre encore » choisi
local fil: thread? = nil

local function rafraichir()
	local s, f = salle, fenetre
	if not (s and f and titre and decompte and pret and attendre and passerSolo) then
		return
	end
	local nom = TD.cartes[s.carte].nom
	titre.Text = string.format(if s.infini then Textes.tdSalleInfini else Textes.tdSalleCarte, nom)
	suisPret = false
	for rang, ligne in lignes do
		local joueur = s.joueurs[rang]
		ligne.Visible = joueur ~= nil
		if joueur then
			ligne.Text = `{joueur.nom} · {if joueur.pret then Textes.tdEtatPret else Textes.tdEtatPasPret}`
			ligne.TextColor3 = if joueur.pret then Style.COULEURS.accent else Style.COULEURS.texte
			if joueur.userId == Players.LocalPlayer.UserId then
				suisPret = joueur.pret
			end
		end
	end
	if not s.seul then
		patiente = false
	end
	pret.racine.Visible = not s.seul
	pret.texte.Text = if suisPret then Textes.tdPlusPret else Textes.tdPret
	BoutonComposant.colorer(pret, if suisPret then Style.COULEURS.fondClair else Style.COULEURS.accent)
	attendre.racine.Visible = s.seul and not patiente
	passerSolo.racine.Visible = s.seul
	decompte.Text = if s.seul
		then (if patiente then Textes.tdSalleAttente else Textes.tdSalleSeul)
		elseif s.depart then string.format(
			Textes.tdSalleDepart,
			VueTowerDefense.secondes(s.depart, Workspace:GetServerTimeNow())
		)
		else Textes.tdSalleAttente
end

function SalleTD.monter(actions: Actions)
	if fenetre then
		return
	end
	local f = Fenetre.creer({
		nom = "SalleTD",
		ordre = 61,
		titre = Textes.tdSalleTitre,
		couleur = Style.COULEURS.violet,
		taille = function(zoneL: number, zoneH: number): (number, number)
			return MiseEnPageCombat.panneau(zoneL, zoneH, 520, 420)
		end,
		surFermer = actions.quitter,
	})
	fenetre = f
	local marges = Instance.new("UIPadding")
	for _, cote in { "PaddingLeft", "PaddingRight", "PaddingTop", "PaddingBottom" } do
		(marges :: any)[cote] = UDim.new(0, MiseEnPageCombat.MARGE + 2)
	end
	marges.Parent = f.contenu
	local pile = Instance.new("UIListLayout")
	pile.SortOrder = Enum.SortOrder.LayoutOrder
	pile.HorizontalAlignment = Enum.HorizontalAlignment.Center
	pile.Padding = UDim.new(0.02, 0)
	pile.Parent = f.contenu

	local function texte(nom: string, hauteur: number, ordre: number, grand: boolean): TextLabel
		local t = Style.texte(f.contenu, nom, "", {
			titre = grand,
			gras = not grand,
			contour = 1.5,
			tailleMin = 11,
			tailleMax = if grand then 24 else 19,
		})
		t.Size = UDim2.fromScale(1, hauteur)
		t.LayoutOrder = ordre
		return t
	end
	titre = texte("Carte", 0.13, 1, true)
	for rang = 1, TD.joueurs.max do
		lignes[rang] = texte(`Joueur{rang}`, 0.1, 1 + rang, false)
	end
	decompte = texte("Decompte", 0.12, 10, false)

	local boutons = Instance.new("Frame")
	boutons.Name = "Actions"
	boutons.BackgroundTransparency = 1
	boutons.Size = UDim2.new(1, 0, 0.2, 0)
	boutons.LayoutOrder = 11
	local ligne = Instance.new("UIListLayout")
	ligne.FillDirection = Enum.FillDirection.Horizontal
	ligne.HorizontalAlignment = Enum.HorizontalAlignment.Center
	ligne.Padding = UDim.new(0, 8)
	ligne.SortOrder = Enum.SortOrder.LayoutOrder
	ligne.Parent = boutons
	local function bouton(nom: string, libelle: string, couleur: Color3, ordre: number): BoutonComposant.Bouton
		local b = BoutonComposant.creer(boutons, nom, libelle, couleur, Vector2.new(120, 48))
		b.racine.Size = UDim2.fromScale(0.44, 1)
		b.racine.LayoutOrder = ordre
		return b
	end
	local boutonPret = bouton("Pret", Textes.tdPret, Style.COULEURS.accent, 1)
	local boutonAttendre = bouton("Attendre", Textes.tdAttendre, Style.COULEURS.fondClair, 2)
	local boutonSolo = bouton("Solo", Textes.tdPasserSolo, Style.COULEURS.accent, 3)
	boutons.Parent = f.contenu
	pret, attendre, passerSolo = boutonPret, boutonAttendre, boutonSolo
	boutonPret.racine.Activated:Connect(function()
		actions.pret(not suisPret)
	end)
	boutonAttendre.racine.Activated:Connect(function()
		patiente = true
		rafraichir()
	end)
	boutonSolo.racine.Activated:Connect(function()
		if salle then
			actions.solo(salle)
		end
	end)
end

--- Ouvre ou rafraîchit la salle donnée.
function SalleTD.montrer(nouvelle: ReglesTowerDefense.SalleTD)
	local f = fenetre
	if not f then
		return
	end
	salle = nouvelle
	if not f.ouvert then
		patiente = false
		Fenetre.ouvrir(f, pret and pret.racine)
	end
	rafraichir()
	if not fil then
		fil = task.spawn(function()
			while f.ouvert do
				task.wait(0.25)
				rafraichir() -- le décompte
			end
			fil = nil
		end)
	end
end

function SalleTD.cacher()
	salle = nil
	if fenetre then
		Fenetre.cacher(fenetre)
	end
end

function SalleTD.estOuvert(): boolean
	return fenetre ~= nil and fenetre.ouvert
end

function SalleTD.detruire()
	if fil and coroutine.status(fil) == "suspended" then
		task.cancel(fil)
	end
	fil = nil
	if fenetre then
		Fenetre.detruire(fenetre)
	end
	fenetre, titre, decompte, pret, attendre, passerSolo, salle = nil, nil, nil, nil, nil, nil, nil
	table.clear(lignes)
end

return SalleTD
