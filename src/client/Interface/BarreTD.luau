--!strict
-- Ce qui reste à l'écran pendant une partie de tower defense, et rien d'autre : en haut la vague, la vie de la base,
-- l'énergie, ×2 (solo) et Quitter ; dessous « Vague suivante » quand elle sert ; en bas les robots de l'équipe et leur
-- coût, et au-dessus d'eux, au besoin, Poser / Annuler ou le panneau Renforcer / Vendre d'un robot à soi.
local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Nombres = require(ReplicatedStorage.Partage.Nombres)
local Reglages = require(ReplicatedStorage.Partage.Reglages)
local ReglesTowerDefense = require(ReplicatedStorage.Partage.ReglesTowerDefense)
local VueCombat = require(ReplicatedStorage.Partage.VueCombat)
local VueTowerDefense = require(ReplicatedStorage.Partage.VueTowerDefense)
local ApercuRobot = require(script.Parent.Composants.ApercuRobot)
local BoutonComposant = require(script.Parent.Composants.Bouton)
local Cadre = require(script.Parent.Composants.Cadre)
local Style = require(script.Parent.Style)
local Textes = require(script.Parent.Textes)

local TD = Reglages.TOWER_DEFENSE
local LARGEUR = 540 -- px : bandeau du haut ; réduit s'il ne tient pas
local CONFIRMATION = 3 -- s : « Quitter » demande un second appui

export type Actions = {
	choisir: (string) -> (),
	poser: () -> (),
	annuler: () -> (),
	renforcer: () -> (),
	vendre: () -> (),
	fermer: () -> (),
	suivante: () -> (),
	vitesse: () -> (),
	quitter: () -> (),
}
type CarteEquipe = { robot: string, bouton: BoutonComposant.Bouton, cout: TextLabel }

local BarreTD = {}

local ecran: ScreenGui? = nil
local haut: Frame? = nil
local echelleHaut: UIScale? = nil
local vague: TextLabel? = nil
local remplissage: Frame? = nil
local vie: TextLabel? = nil
local energie: TextLabel? = nil
local vitesse: BoutonComposant.Bouton? = nil
local quitter: BoutonComposant.Bouton? = nil
local suivante: BoutonComposant.Bouton? = nil
local equipe: Frame? = nil
local cartes: { CarteEquipe } = {}
local pose: Frame? = nil
local poser: BoutonComposant.Bouton? = nil
local annuler: BoutonComposant.Bouton? = nil
local panneau: Frame? = nil
local panneauTitre: TextLabel? = nil
local renforcer: BoutonComposant.Bouton? = nil
local vendre: BoutonComposant.Bouton? = nil
local fermer: BoutonComposant.Bouton? = nil
local actions: Actions? = nil
local demandeQuitter = 0
local energieAvant = 0
local echelleEnergie: UIScale? = nil

local function rangee(parent: Instance, nom: string, ancre: Vector2, position: UDim2, taille: UDim2): Frame
	local cadre = Instance.new("Frame")
	cadre.Name = nom
	cadre.BackgroundTransparency = 1
	cadre.AnchorPoint = ancre
	cadre.Position = position
	cadre.Size = taille
	local liste = Instance.new("UIListLayout")
	liste.FillDirection = Enum.FillDirection.Horizontal
	liste.HorizontalAlignment = Enum.HorizontalAlignment.Center
	liste.VerticalAlignment = Enum.VerticalAlignment.Center
	liste.Padding = UDim.new(0, 6)
	liste.SortOrder = Enum.SortOrder.LayoutOrder
	liste.Parent = cadre
	cadre.Parent = parent
	return cadre
end

local function bouton(
	parent: Instance,
	nom: string,
	texte: string,
	couleur: Color3,
	taille: Vector2,
	ordre: number,
	action: () -> ()
): BoutonComposant.Bouton
	local b = BoutonComposant.creer(parent, nom, texte, couleur, taille)
	b.racine.Size = UDim2.fromOffset(taille.X, taille.Y)
	b.racine.LayoutOrder = ordre
	b.racine.Activated:Connect(action)
	return b
end

function BarreTD.monter(a: Actions)
	if ecran then
		return
	end
	actions = a
	local neuf = Style.creerEcran("BarreTD", 15)

	local cadre = Cadre.panneau(neuf, "Haut", { rivets = false })
	local racine = cadre.racine
	racine.AnchorPoint = Vector2.new(0.5, 0)
	racine.Position = UDim2.new(0.5, 0, 0, 4)
	racine.Size = UDim2.fromOffset(LARGEUR, 58)
	local echelle = Instance.new("UIScale")
	echelle.Parent = racine
	racine.Active = true
	haut, echelleHaut = racine, echelle
	local ligne = rangee(cadre.contenu, "Ligne", Vector2.zero, UDim2.fromScale(0, 0), UDim2.fromScale(1, 1))
	local texteVague = Style.texte(ligne, "Vague", "", { titre = true, contour = 1.5, tailleMin = 11, tailleMax = 19 })
	texteVague.Size = UDim2.fromOffset(112, 34)
	texteVague.LayoutOrder = 1
	local barre = Instance.new("Frame")
	barre.Name = "Base"
	barre.LayoutOrder = 2
	barre.Size = UDim2.fromOffset(130, 24)
	barre.BackgroundColor3 = Style.COULEURS.fondSombre
	barre.BorderSizePixel = 0
	local coins = Instance.new("UICorner")
	coins.CornerRadius = UDim.new(0, 7)
	coins.Parent = barre
	Style.contour(barre, 2)
	local fond = Instance.new("Frame")
	fond.Name = "Remplissage"
	fond.BorderSizePixel = 0
	fond.Size = UDim2.fromScale(1, 1)
	local coinsFond = Instance.new("UICorner")
	coinsFond.CornerRadius = UDim.new(0, 7)
	coinsFond.Parent = fond
	Style.degrade(fond, 170)
	fond.Parent = barre
	local texteVie = Style.texte(barre, "Vie", "", { titre = true, contour = 1.5, tailleMin = 10, tailleMax = 16 })
	texteVie.ZIndex = 2
	barre.Parent = ligne
	local texteEnergie = Style.texte(ligne, "Energie", "", {
		titre = true,
		contour = 1.5,
		couleur = Style.COULEURS.argent,
		tailleMin = 12,
		tailleMax = 22,
	})
	texteEnergie.Size = UDim2.fromOffset(84, 34)
	texteEnergie.LayoutOrder = 3
	local pop = Instance.new("UIScale")
	pop.Parent = texteEnergie
	vague, remplissage, vie, energie, echelleEnergie = texteVague, fond, texteVie, texteEnergie, pop
	vitesse = bouton(ligne, "Vitesse", Textes.tourVitesse, Style.COULEURS.fondClair, Vector2.new(56, 46), 4, a.vitesse)
	quitter = bouton(ligne, "Quitter", Textes.tdQuitter, Style.COULEURS.danger, Vector2.new(100, 46), 5, function()
		local q = quitter
		if not q then
			return
		end
		if q.texte.Text == Textes.tdConfirmer then
			q.texte.Text = Textes.tdQuitter
			a.quitter()
			return
		end
		q.texte.Text = Textes.tdConfirmer
		demandeQuitter += 1
		local numero = demandeQuitter
		task.delay(CONFIRMATION, function()
			if numero == demandeQuitter and quitter == q then
				q.texte.Text = Textes.tdQuitter
			end
		end)
	end)

	suivante = bouton(neuf, "Suivante", Textes.tdSuivante, Style.COULEURS.orange, Vector2.new(190, 44), 1, a.suivante)
	local s = (suivante :: BoutonComposant.Bouton).racine
	s.AnchorPoint = Vector2.new(0.5, 0)
	s.Position = UDim2.new(0.5, 0, 0, 64)

	local bas = Vector2.new(0.5, 1)
	equipe = rangee(neuf, "Equipe", bas, UDim2.new(0.5, 0, 1, -6), UDim2.fromOffset(360, 72))
	local rangeePose = rangee(neuf, "Pose", bas, UDim2.new(0.5, 0, 1, -84), UDim2.fromOffset(360, 50))
	poser = bouton(rangeePose, "Poser", Textes.tdPoser, Style.COULEURS.accent, Vector2.new(150, 48), 1, a.poser)
	annuler =
		bouton(rangeePose, "Annuler", Textes.tdAnnuler, Style.COULEURS.fondClair, Vector2.new(150, 48), 2, a.annuler)
	pose = rangeePose

	local fiche = Cadre.panneau(neuf, "Robot", { rivets = false })
	fiche.racine.AnchorPoint = bas
	fiche.racine.Position = UDim2.new(0.5, 0, 1, -84)
	fiche.racine.Size = UDim2.fromOffset(376, 84)
	local titre =
		Style.texte(fiche.contenu, "Titre", "", { titre = true, contour = 1.5, tailleMin = 11, tailleMax = 17 })
	titre.Size = UDim2.new(1, -12, 0, 24)
	titre.Position = UDim2.fromOffset(6, 2)
	local choix = rangee(fiche.contenu, "Choix", Vector2.zero, UDim2.fromOffset(0, 29), UDim2.new(1, 0, 0, 50))
	renforcer = bouton(choix, "Renforcer", "", Style.COULEURS.accent, Vector2.new(150, 46), 1, a.renforcer)
	vendre = bouton(choix, "Vendre", "", Style.COULEURS.orange, Vector2.new(120, 46), 2, a.vendre)
	fermer = bouton(choix, "Fermer", Textes.tdFermer, Style.COULEURS.fondClair, Vector2.new(80, 46), 3, a.fermer)
	fiche.racine.Active = true
	panneau, panneauTitre = fiche.racine, titre

	neuf.Parent = Style.interfaceJoueur()
	ecran = neuf
end

--- Nouvelle partie : les cartes des robots de l'équipe.
function BarreTD.debut(partie: VueTowerDefense.Partie)
	local parent, a = equipe, actions
	if not (parent and a and ecran and quitter) then
		return
	end
	for _, carte in cartes do
		carte.bouton.racine:Destroy()
	end
	table.clear(cartes)
	for rang, robot in partie.equipe do
		local b = bouton(parent, robot, "", Style.COULEURS.fondClair, Vector2.new(64, 68), rang, function()
			a.choisir(robot)
		end)
		b.texte.Visible = false
		local image = Instance.new("Frame")
		image.Name = "Image"
		image.BackgroundTransparency = 1
		image.Position = UDim2.fromScale(0.08, 0.04)
		image.Size = UDim2.fromScale(0.84, 0.64)
		image.ZIndex = 3
		image.Parent = b.face
		ApercuRobot.creer(image, "Robot", robot).ZIndex = 3
		local cout = Style.texte(b.face, "Cout", "", {
			titre = true,
			contour = 1.5,
			couleur = Style.COULEURS.argent,
			tailleMin = 11,
			tailleMax = 16,
		})
		cout.Position = UDim2.fromScale(0, 0.68)
		cout.Size = UDim2.fromScale(1, 0.3)
		cout.ZIndex = 4
		table.insert(cartes, { robot = robot, bouton = b, cout = cout })
	end
	quitter.texte.Text = Textes.tdQuitter
	energieAvant = partie.energie
	ecran.Enabled = true
end

--- choisi : robot en cours de pose ; selection : id du robot dont le panneau est ouvert.
function BarreTD.actualiser(partie: VueTowerDefense.Partie, choisi: string?, selection: number?)
	if not (ecran and haut and echelleHaut and vague and remplissage and vie and energie and vitesse) then
		return
	end
	if
		not (suivante and pose and poser and annuler and panneau and panneauTitre and renforcer and vendre and fermer)
	then
		return
	end
	echelleHaut.Scale = math.min(1, (Style.zoneSure(ecran).X - 8) / LARGEUR)
	vague.Text = if partie.infini
		then string.format(Textes.tdVagueInfini, partie.vague)
		elseif partie.boss then string.format(Textes.tdVagueBoss, partie.vague)
		else string.format(Textes.tdVague, partie.vague, #TD.cartes[partie.carte].vagues)
	vague.TextColor3 = if partie.boss then Style.COULEURS.danger else Style.COULEURS.texte
	local fraction = VueCombat.fraction(partie.vieBase, partie.vieBaseMax)
	remplissage.Size = UDim2.fromScale(fraction, 1)
	remplissage.BackgroundColor3 = if fraction > 0.5
		then Style.COULEURS.accent
		elseif fraction > 0.25 then Style.COULEURS.orange
		else Style.COULEURS.danger
	vie.Text = string.format(Textes.tdBase, Nombres.abreger(partie.vieBase, 0), Nombres.abreger(partie.vieBaseMax, 0))
	energie.Text = string.format(Textes.tdEnergie, math.floor(partie.energie))
	if partie.energie > energieAvant and echelleEnergie then
		Style.pop(echelleEnergie, 0.15)
	end
	energieAvant = partie.energie
	vitesse.racine.Visible = not partie.coop
	BoutonComposant.colorer(
		vitesse,
		if partie.horloge.rythme > 1 then Style.COULEURS.accent else Style.COULEURS.fondClair
	)
	suivante.racine.Visible = VueTowerDefense.peutAppeler(partie) or (partie.pause and partie.coop)
	suivante.texte.Text = if partie.coop
		then string.format(Textes.tdSuivanteAppels, partie.appels, partie.requis)
		else Textes.tdSuivante
	if suivante.actif ~= VueTowerDefense.peutAppeler(partie) then
		BoutonComposant.activer(suivante, VueTowerDefense.peutAppeler(partie))
	end

	for _, carte in cartes do
		local cout = ReglesTowerDefense.coutPose(carte.robot)
		carte.cout.Text = string.format(Textes.tdEnergie, cout)
		local possible = partie.energie >= cout or carte.robot == choisi
		if carte.bouton.actif ~= possible then
			BoutonComposant.activer(carte.bouton, possible)
		end
		local couleur = if carte.robot == choisi then Style.COULEURS.accent else Style.COULEURS.fondClair
		if carte.bouton.couleur ~= couleur then
			BoutonComposant.colorer(carte.bouton, couleur)
		end
	end

	-- Au clavier et à la manette, la touche accompagne le mot ; au toucher, « Poser » confirme la place choisie.
	local entree = UserInputService.PreferredInput
	local manette = entree == Enum.PreferredInput.Gamepad
	local clavier = entree == Enum.PreferredInput.KeyboardAndMouse
	pose.Visible = choisi ~= nil
	poser.racine.Visible = not clavier -- à la souris, un clic sur le terrain pose
	poser.texte.Text = if manette then string.format(Textes.tdAvecTouche, Textes.tdPoser, "A") else Textes.tdPoser
	annuler.texte.Text = if manette
		then string.format(Textes.tdAvecTouche, Textes.tdAnnuler, "B")
		elseif clavier then string.format(Textes.tdAvecTouche, Textes.tdAnnuler, "Q")
		else Textes.tdAnnuler

	local robot = if selection then partie.robots[selection] else nil
	panneau.Visible = robot ~= nil and choisi == nil
	if robot then
		local choix = VueTowerDefense.actions(robot.robot, robot.palier, partie.energie)
		panneauTitre.Text =
			string.format(Textes.tdPanneauTitre, ApercuRobot.nom(robot.robot), robot.palier, #TD.paliers)
		renforcer.texte.Text = if choix.cout then string.format(Textes.tdRenforcer, choix.cout) else Textes.tdPalierMax
		if renforcer.actif ~= choix.possible then
			BoutonComposant.activer(renforcer, choix.possible)
		end
		vendre.texte.Text = string.format(Textes.tdVendre, choix.vente)
	end
end

--- Pour la manette : le premier bouton du panneau ouvert (nil s'il est fermé).
function BarreTD.focusPanneau(): GuiObject?
	if not (panneau and panneau.Visible and renforcer and vendre) then
		return nil
	end
	return if renforcer.actif then renforcer.racine else vendre.racine
end

--- Ce point de la fenêtre est-il sur un bouton ou un panneau de la barre ? Un bouton grisé (Interactable = false) laisse
--- passer le clic vers le terrain : on le vérifie nous-mêmes avant de poser quoi que ce soit.
function BarreTD.couvre(ou: Vector2): boolean
	local e = ecran
	if not (e and e.Enabled) then
		return false
	end
	local point = ou - (GuiService:GetGuiInset())
	for _, objet in Style.interfaceJoueur():GetGuiObjectsAtPosition(point.X, point.Y) do
		if (objet:IsA("GuiButton") or objet.Active) and objet:IsDescendantOf(e) then
			return true
		end
	end
	return false
end

function BarreTD.cacher()
	if ecran then
		ecran.Enabled = false
	end
end

function BarreTD.detruire()
	if ecran then
		ecran:Destroy()
	end
	ecran, haut, echelleHaut, vague, remplissage, vie, energie = nil, nil, nil, nil, nil, nil, nil
	vitesse, quitter, suivante, equipe, pose, poser, annuler = nil, nil, nil, nil, nil, nil, nil
	panneau, panneauTitre, renforcer, vendre, fermer, actions = nil, nil, nil, nil, nil, nil
	echelleEnergie = nil
	table.clear(cartes)
end

return BarreTD
