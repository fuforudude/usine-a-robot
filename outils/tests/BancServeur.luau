-- Faux Roblox pour les specs de outils/tests/services : les vrais scripts de src/serveur et le vrai ProfileStore (wally
-- install), sur un faux DataStore, de fausses instances et un temps simulé. Chaque nouveau() repart de zéro.
-- Comme dans le jeu (SignalBehavior = Deferred), un événement n'est traité qu'au prochain avancer().
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")
local taskLune = require("@lune/task")

local PROFILE_STORE = "ServerPackages/_Index/lm-loleris_profilestore@1.0.3/profilestore/ProfileStore.luau"
local EPOQUE = 1_700_000_000 -- os.time() au début d'un banc
local LATENCE = 0.05 -- s par appel au faux DataStore

-- Lues d'avance : fs.readFile rend la main à Lune, ce qu'un fil du banc ne doit jamais faire.
local sources = { [PROFILE_STORE] = fs.readFile(PROFILE_STORE) }
for _, dossier in { "src/partage/", "src/serveur/", "outils/qa/" } do
	for _, fichier in fs.readDir(dossier) do
		if string.match(fichier, "%.luau$") then
			sources[dossier .. fichier] = fs.readFile(dossier .. fichier)
		end
	end
end

-- Copie ce qu'un DataStore garderait.
local function copier(valeur)
	if typeof(valeur) ~= "table" then
		return valeur
	end
	local copie = {}
	for cle, element in valeur do
		copie[cle] = copier(element)
	end
	return copie
end

local Banc = {}

--- options.sansCarte : pas de parcelles ; options.sansEtages : parcelles sans étages (World ne les a pas construits) ;
--- options.sansCollecteur : parcelles sans modèle Collecteur ; options.studio : RunService:IsStudio() vrai (pont de QA) ; options.placeId : game.PlaceId (1 par défaut) ; options.base : contenu du DataStore { [clé] = données }.
function Banc.nouveau(options)
	options = options or {}
	local banc = {
		erreurs = {}, -- erreurs non rattrapées
		avertissements = {},
		envois = {}, -- { nom, joueur ou "tous", arguments… }
		base = {},
		task = nil, -- le `task` du faux Roblox (horloge du banc)
		pannes = 0, -- nombre de prochains appels au DataStore qui échouent
		ordonnes = {}, -- OrderedDataStore : { [nom] = { [clé] = nombre } }
		ecrituresOrdonnees = 0, -- appels UpdateAsync aux OrderedDataStore, réussis ou non
		pannesOrdonnees = 0, -- nombre de prochains appels aux OrderedDataStore qui échouent
		decalage = 0, -- s ajoutées à os.time()
		boutons = {}, -- [parcelle][id] : gardés ici, car masqués ils quittent la carte (étages compris)
		batiments = {},
		etages = {}, -- [parcelle][numéro] : structure de l'étage
		trappes = {}, -- [parcelle][numéro] : trappe de l'étage sur le trou de la cage d'ascenseur
		plaques = {}, -- [parcelle] : plaque du collecteur (tag PlaqueCollecteur)
	}

	-- Temps simulé -----------------------------------------------------------------------------------------------------
	local temps, rang, file = 1000, 0, {}

	-- Reprise immédiate, jusqu'à la prochaine attente.
	local reprendre = taskLune.spawn
	local function enFil(f)
		if typeof(f) == "thread" then
			return f
		end
		return coroutine.create(function(...)
			local ok, erreur = xpcall(f, debug.traceback, ...)
			if not ok then
				table.insert(banc.erreurs, erreur)
			end
		end)
	end
	local function planifier(delai, f, ...)
		rang += 1
		table.insert(file, { quand = temps + delai, rang = rang, fil = enFil(f), args = table.pack(...) })
	end
	local task = {
		spawn = function(f, ...)
			local fil = enFil(f)
			reprendre(fil, ...)
			return fil
		end,
		defer = function(f, ...)
			planifier(0, f, ...)
		end,
		delay = planifier,
		wait = function(delai)
			planifier(math.max(delai or 0, 1 / 60), coroutine.running())
			return coroutine.yield()
		end,
	}
	banc.task = task

	--- Fait passer `duree` secondes ; 0 : traite seulement les événements en attente.
	function banc.avancer(duree)
		local limite = temps + duree
		while true do
			local premier
			for i, tache in file do
				local choisie = file[premier]
				if
					not choisie
					or tache.quand < choisie.quand
					or (tache.quand == choisie.quand and tache.rang < choisie.rang)
				then
					premier = i
				end
			end
			if not premier or file[premier].quand > limite then
				break
			end
			local tache = table.remove(file, premier)
			temps = math.max(temps, tache.quand)
			reprendre(tache.fil, table.unpack(tache.args, 1, tache.args.n))
		end
		temps = limite
	end

	-- Instances --------------------------------------------------------------------------------------------------------
	local function signal()
		local connexions = {}
		local sig
		sig = {
			Once = function(_, f)
				local connexion
				connexion = sig:Connect(function(...)
					connexion.Disconnect()
					f(...)
				end)
				return connexion
			end,
			Connect = function(_, f)
				local connexion = { active = true }
				function connexion.Disconnect()
					connexion.active = false
				end
				table.insert(connexions, { f = f, connexion = connexion })
				return connexion
			end,
			Fire = function(_, ...)
				for _, c in connexions do
					planifier(0, function(...)
						if c.connexion.active then
							c.f(...)
						end
					end, ...)
				end
			end,
		}
		return sig
	end

	local function instance(classe, nom, parent)
		local i =
			{ enfants = {}, attributs = {}, Name = nom, ClassName = classe, Touched = signal(), Destroying = signal() }
		local p = setmetatable({}, {
			__index = function(_, cle)
				if i[cle] ~= nil then
					return i[cle]
				end
				return i.enfants[cle]
			end,
			__newindex = function(p, cle, valeur)
				if cle == "Health" and classe == "Humanoid" and valeur <= 0 and (i.Health or 0) > 0 then
					i.Died:Fire() -- coup, Reset ou chute : comme Roblox, une fois par vie
				end
				if cle == "Parent" then
					if i.Parent then
						i.Parent.enfants[i.Name] = nil
					end
					if valeur then
						valeur.enfants[i.Name] = p
					end
				end
				i[cle] = valeur
			end,
		})
		function i.FindFirstChild(_, n)
			return i.enfants[n]
		end
		i.WaitForChild = i.FindFirstChild -- rien n'arrive en retard dans un banc
		function i.IsA(_, c)
			return c == classe or (c == "BasePart" and classe == "Part")
		end
		function i.GetFullName()
			return i.Name
		end
		local changements = {}
		function i.SetAttribute(_, cle, valeur)
			local avant = i.attributs[cle]
			i.attributs[cle] = valeur
			if changements[cle] and avant ~= valeur then
				changements[cle]:Fire()
			end
		end
		function i.GetAttributeChangedSignal(_, cle)
			changements[cle] = changements[cle] or signal()
			return changements[cle]
		end
		function i.GetAttribute(_, cle)
			return i.attributs[cle]
		end
		function i.Destroy()
			p.Parent = nil
		end
		function i.FindFirstAncestorOfClass(_, c)
			local ancetre = i.Parent
			while ancetre and ancetre.ClassName ~= c do
				ancetre = ancetre.Parent
			end
			return ancetre
		end
		function i.FindFirstChildOfClass(_, c)
			for _, enfant in i.enfants do
				if enfant.ClassName == c then
					return enfant
				end
			end
			return nil
		end
		function i.GetChildren()
			local liste = {}
			for _, enfant in i.enfants do
				table.insert(liste, enfant)
			end
			return liste
		end
		function i.GetDescendants()
			local liste = {}
			for _, enfant in i.enfants do
				table.insert(liste, enfant)
				for _, d in enfant:GetDescendants() do
					table.insert(liste, d)
				end
			end
			return liste
		end
		function i.FindFirstChildWhichIsA(_, c, recursif)
			for _, enfant in if recursif then p:GetDescendants() else i.enfants do
				if enfant:IsA(c) then
					return enfant
				end
			end
			return nil
		end
		--- Copie de l'instance et de ses descendants (attributs compris, sans parent ni signaux branchés).
		function i.Clone()
			local copie = instance(classe, i.Name)
			for cle, valeur in i.attributs do
				copie:SetAttribute(cle, valeur)
			end
			for _, enfant in i.enfants do
				enfant:Clone().Parent = copie
			end
			return copie
		end
		if classe == "Model" then
			i.persistants = {} -- joueurs pour qui le modèle est persistant
			function i.PivotTo(_, cframe)
				i.pivot = cframe
			end
			function i.AddPersistentPlayer(_, joueur)
				i.persistants[joueur] = true
			end
			function i.RemovePersistentPlayer(_, joueur)
				i.persistants[joueur] = nil
			end
		end
		i.DescendantAdded = signal()
		function i.IsDescendantOf(_, cible)
			local ancetre = i.Parent
			while ancetre and ancetre ~= cible do
				ancetre = ancetre.Parent
			end
			return ancetre ~= nil
		end
		if classe == "Humanoid" then
			i.Died = signal()
			function i.TakeDamage(_, degats)
				p.Health = math.max(0, p.Health - degats)
			end
		elseif classe == "ProximityPrompt" then
			i.Triggered = signal()
		elseif classe == "Player" then
			i.CharacterAdded = signal()
		elseif classe == "Tool" then
			i.Activated = signal()
		end
		if classe == "BindableFunction" then
			function i.Invoke(_, ...)
				return i.OnInvoke(...)
			end
		end
		if classe == "RemoteEvent" then
			i.OnServerEvent = signal()
			function i.FireClient(_, joueur, ...)
				table.insert(banc.envois, { i.Name, joueur, ... })
			end
			function i.FireAllClients(_, ...)
				table.insert(banc.envois, { i.Name, "tous", ... })
			end
		elseif classe == "DataStoreOptions" then
			i.SetExperimentalFeatures = function() end
		end
		if parent then
			p.Parent = parent
		end
		return p
	end
	banc.instance = instance

	-- Services ---------------------------------------------------------------------------------------------------------
	local Workspace = instance("Workspace", "Workspace")
	local Players = instance("Players", "Players")
	local ReplicatedStorage = instance("ReplicatedStorage", "ReplicatedStorage")
	banc.Workspace, banc.Players = Workspace, Players
	banc.obstacle = false -- Workspace:Raycast touche-t-il quelque chose (un mur entre deux joueurs) ?
	Workspace.Raycast = function(_, origine, _direction, parametres)
		banc.parametresRayon = parametres -- les derniers RaycastParams, pour vérifier ce qui est exclu
		return if banc.obstacle then { Position = origine } else nil -- le mur est collé au départ du rayon
	end
	Workspace.GetServerTimeNow = function()
		return temps + 5000
	end
	Players.PlayerAdded, Players.PlayerRemoving = signal(), signal()
	Players.GetPlayers = function()
		local joueurs = {}
		for _, joueur in Players.enfants do
			table.insert(joueurs, joueur)
		end
		return joueurs
	end
	Players.GetPlayerByUserId = function(_, id)
		return Players.enfants["J" .. id]
	end
	Players.GetNameFromUserIdAsync = function(_, id)
		task.wait(LATENCE)
		return "Compte" .. id
	end
	Players.GetPlayerFromCharacter = function(_, personnage)
		for _, joueur in Players.enfants do
			if joueur.Character == personnage then
				return joueur
			end
		end
		return nil
	end

	local function modules(dossier)
		return setmetatable({}, {
			__index = function(_, nom)
				return dossier .. nom .. ".luau"
			end,
		})
	end
	local serveur = modules("src/serveur/")
	ReplicatedStorage.Partage = modules("src/partage/")
	local datastore = {
		UpdateAsync = function(_, cle, transformer)
			task.wait(LATENCE)
			if banc.pannes > 0 then
				banc.pannes -= 1
				error("panne simulée", 0)
			end
			banc.base[cle] = copier(transformer(copier(banc.base[cle])))
			return copier(banc.base[cle]), {}
		end,
	}
	local function ordonne(nom)
		banc.ordonnes[nom] = banc.ordonnes[nom] or {}
		local valeurs = banc.ordonnes[nom]
		local function appel()
			task.wait(LATENCE)
			if banc.pannesOrdonnees > 0 then
				banc.pannesOrdonnees -= 1
				error("panne simulée", 0)
			end
		end
		return {
			UpdateAsync = function(_, cle, transformer)
				banc.ecrituresOrdonnees += 1
				appel()
				local neuve = transformer(valeurs[cle])
				if neuve ~= nil then
					valeurs[cle] = neuve
				end
			end,
			GetSortedAsync = function(_, _croissant, nombre)
				appel()
				local page = {}
				for cle, valeur in valeurs do
					table.insert(page, { key = cle, value = valeur })
				end
				table.sort(page, function(a, b)
					return a.value > b.value
				end)
				return {
					GetCurrentPage = function()
						return table.move(page, 1, math.min(nombre, #page), 1, {})
					end,
				}
			end,
		}
	end
	local rien = function() end
	banc.Heartbeat = signal()
	-- Tags : posés par banc.taguer, jamais retirés.
	local tagues, ajouts = {}, {}
	local function ajoutDe(tag)
		ajouts[tag] = ajouts[tag] or signal()
		return ajouts[tag]
	end
	function banc.taguer(objet, tag)
		tagues[tag] = tagues[tag] or {}
		table.insert(tagues[tag], objet)
		ajoutDe(tag):Fire(objet)
	end
	local fermetures = {}
	local services = {
		Players = Players,
		Workspace = Workspace,
		ReplicatedStorage = ReplicatedStorage,
		ServerScriptService = { Serveur = serveur, ServerPackages = { ProfileStore = PROFILE_STORE } },
		CollectionService = {
			GetTagged = function(_, tag)
				return table.clone(tagues[tag] or {})
			end,
			GetInstanceAddedSignal = function(_, tag)
				return ajoutDe(tag)
			end,
			AddTag = function(_, objet, tag)
				banc.taguer(objet, tag)
			end,
			GetInstanceRemovedSignal = function()
				return signal()
			end,
		},
		RunService = {
			IsServer = function()
				return true
			end,
			IsStudio = function()
				return options.studio == true
			end,
			Heartbeat = banc.Heartbeat,
		},
		HttpService = {
			GenerateGUID = function()
				return "guid"
			end,
		},
		MessagingService = {
			SubscribeAsync = function()
				return { Disconnect = rien }
			end,
			PublishAsync = rien,
		},
		PhysicsService = {
			RegisterCollisionGroup = rien,
			CollisionGroupSetCollidable = rien,
		},
		ServerStorage = instance("ServerStorage", "ServerStorage"),
		DataStoreService = {
			GetDataStore = function()
				return datastore
			end,
			GetOrderedDataStore = function(_, nom)
				return ordonne(nom)
			end,
		},
	}
	banc.ReplicatedStorage, banc.ServerStorage = ReplicatedStorage, services.ServerStorage
	local jeu = {
		PlaceId = options.placeId or 1,
		JobId = "serveur-A",
		GetService = function(_, nom)
			return services[nom] or error(`service {nom} absent du banc`)
		end,
		BindToClose = function(_, f)
			table.insert(fermetures, f)
		end,
	}

	local cache = {}
	local function environnement(script, chemin)
		local env = {
			game = jeu,
			require = banc.charger,
			script = script or { Parent = serveur, Name = chemin },
			task = task,
			os = {
				clock = function()
					return temps
				end,
				time = function()
					return EPOQUE + math.floor(temps) + banc.decalage
				end,
			},
			print = rien,
			coroutine = setmetatable({ resume = reprendre }, { __index = coroutine }),
			warn = function(...)
				table.insert(banc.avertissements, table.concat({ ... }, " "))
			end,
			Vector3 = roblox.Vector3,
			CFrame = roblox.CFrame,
			Color3 = roblox.Color3,
			Enum = roblox.Enum,
			RaycastParams = {
				new = function()
					return {}
				end,
			},
			Instance = {
				new = function(classe)
					return instance(classe, classe)
				end,
			},
		}
		return setmetatable(env, { __index = _G })
	end
	--- Un module du jeu, par son chemin (chargé une fois par banc).
	function banc.charger(chemin, script)
		if cache[chemin] == nil then
			cache[chemin] = luau.load(sources[chemin], {
				debugName = chemin,
				environment = environnement(script, chemin),
			})() or true
		end
		return cache[chemin]
	end
	--- Lance un script d'outils/qa dans un fil du banc, comme execute_luau le ferait côté serveur, en remplaçant sa ligne
	--- « local COMMANDE = … » par `commande` (code Luau). Rend { fini, resultat, erreur } ; `fini` passe à true quand le
	--- script a rendu la main, après banc.avancer() si le script attend.
	function banc.outil(chemin, commande)
		local sortie = { fini = false }
		local source = string.gsub(sources[chemin], "local COMMANDE = [^\n]*", function()
			return "local COMMANDE = " .. commande
		end, 1)
		task.spawn(function()
			local ok, resultat = pcall(function()
				return luau.load(source, { debugName = chemin, environment = environnement(nil, chemin) })()
			end)
			sortie.fini = true
			if ok then
				sortie.resultat = resultat
			else
				sortie.erreur = tostring(resultat)
			end
		end)
		return sortie
	end
	function banc.module(nom)
		return banc.charger(serveur[nom])
	end

	--- Sauvegarde telle que ProfileStore la range.
	function banc.ecrire(cle, donnees, session)
		banc.base[cle] = {
			Data = donnees,
			MetaData = { ProfileCreateTime = 0, SessionLoadCount = 1, ActiveSession = session, LastUpdate = EPOQUE },
			GlobalUpdates = { 0, {} },
		}
	end
	function banc.maintenant()
		return EPOQUE + math.floor(temps) + banc.decalage
	end

	-- Joueurs ----------------------------------------------------------------------------------------------------------
	function banc.partir(joueur)
		if joueur.Parent then
			Players.PlayerRemoving:Fire(joueur)
			joueur.Parent = nil
		end
	end
	function banc.rejoindre(id)
		local joueur = instance("Player", "J" .. id)
		joueur.UserId, joueur.DisplayName = id, "Nom" .. id
		instance("Backpack", "Backpack", joueur)
		joueur.Kick = function(_, message)
			joueur.renvoi = message
			banc.partir(joueur)
		end
		joueur.Parent = Players
		Players.PlayerAdded:Fire(joueur)
		banc.avancer(0)
		return joueur
	end
	--- Personnage vivant à cette position ; rend son HumanoidRootPart.
	function banc.apparaitre(joueur, position)
		local personnage = instance("Model", "Perso" .. joueur.UserId, Workspace)
		local racine = instance("Part", "HumanoidRootPart", personnage)
		racine.Position = position
		racine.CFrame = roblox.CFrame.new() -- regarde vers -Z ; seule son orientation est lue
		instance("Humanoid", "Humanoid", personnage).Health = 100
		personnage.PivotTo = function(_, cframe)
			racine.Position = cframe.Position
		end
		joueur.Character = personnage
		joueur.CharacterAdded:Fire(personnage)
		banc.avancer(0.1)
		return racine
	end
	--- Le personnage touche ce bouton, debout dessus.
	function banc.toucher(racine, bouton)
		racine.Position = bouton.Position + roblox.Vector3.new(0, 3, 0)
		bouton.Touched:Fire(racine)
	end
	--- Le client du joueur envoie ce RemoteEvent, avec ces arguments.
	function banc.envoyer(joueur, nom, ...)
		ReplicatedStorage.Remotes[nom].OnServerEvent:Fire(joueur, ...)
		banc.avancer(0)
	end
	--- Envois de ce remote à ce joueur (ou à « tous »).
	function banc.recus(nom, destinataire)
		local recus = {}
		for _, envoi in banc.envois do
			if envoi[1] == nom and envoi[2] == destinataire then
				table.insert(recus, envoi)
			end
		end
		return recus
	end
	--- Le serveur ferme : tout est sauvegardé.
	function banc.fermer()
		for _, fermeture in fermetures do
			task.spawn(fermeture)
		end
		banc.avancer(5)
	end

	-- Carte ------------------------------------------------------------------------------------------------------------
	local Disposition = banc.charger("src/partage/Disposition.luau")
	--- Pose le modèle Collecteur de la parcelle n, près de sa vente (World le construit) ; rend sa plaque.
	function banc.poserCollecteur(n)
		local collecteur = instance("Model", "Collecteur", banc.parcelles[n])
		local plaque = instance("Part", "Plaque", collecteur)
		local p = Disposition.versMonde(n, { x = 30, y = 0, z = 44 })
		plaque.Position = roblox.Vector3.new(p.x, p.y, p.z)
		plaque.CFrame = roblox.CFrame.new(plaque.Position)
		plaque.Size = roblox.Vector3.new(5.6, 0.35, 4.4) -- celle de outils/monde/Parcelles.luau
		banc.plaques[n] = plaque
		banc.taguer(plaque, Disposition.TAGS.plaqueCollecteur)
		return plaque
	end
	local monde = instance("Folder", "Monde", Workspace)
	if not options.sansCarte then
		local dossier = instance("Model", "Parcelles", monde)
		banc.parcelles = {}
		for n = 1, 6 do
			local modele = instance("Model", "Parcelle" .. n, dossier)
			local boutons, batiments = instance("Folder", "Boutons", modele), instance("Folder", "Batiments", modele)
			banc.parcelles[n], banc.boutons[n], banc.batiments[n] = modele, {}, {}
			for id, emplacement in Disposition.BOUTONS do
				local bouton = instance("Part", id, boutons)
				local p = Disposition.versMonde(n, emplacement.position)
				bouton.Position = roblox.Vector3.new(p.x, p.y, p.z)
				banc.boutons[n][id] = bouton
			end
			for id in Disposition.BATIMENTS do
				banc.batiments[n][id] = instance("Model", id, batiments)
			end
			banc.etages[n], banc.trappes[n] = {}, {}
			if not options.sansEtages then
				local dossierEtages = instance("Folder", "Etages", modele)
				for numero, plan in Disposition.ETAGES do
					banc.etages[n][numero] = instance("Model", "Etage" .. numero, dossierEtages)
					banc.trappes[n][numero] = instance("Part", Disposition.NOMS.trappeAscenseur, banc.etages[n][numero])
					for id, emplacement in plan.boutons do
						local bouton = instance("Part", id, boutons)
						local p = Disposition.versMonde(n, emplacement.position)
						bouton.Position = roblox.Vector3.new(p.x, p.y, p.z)
						banc.boutons[n][id] = bouton
					end
					for id in plan.batiments do
						banc.batiments[n][id] = instance("Model", id, batiments)
					end
				end
			end
			if not options.sansCollecteur then
				banc.poserCollecteur(n)
			end
		end
	end
	for cle, donnees in options.base or {} do
		banc.ecrire(cle, donnees)
	end

	task.spawn(function()
		banc.charger("src/serveur/init.server.luau", serveur)
	end)
	return banc
end

return Banc
