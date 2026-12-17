--!strict
-- Sons du jeu (spec 2026-12-17-ressenti-ascenseur) : identifiants d'assets audio gratuits du Creator Store, bibliothèque
-- Pro Sound Effects distribuée par Roblox (utilisable dans toute expérience). Données pures, chargeables dans Lune.
-- Chaque son a été joué dans Studio (chargé, durée lue) le 2026-12-17.

local Sons = {}

-- Clic mécanique court (0,23 s) : retour d'une invite, d'un bouton d'achat, du popup de l'ascenseur.
Sons.CLIC = "rbxassetid://9119717523" -- Switch Click On Or Off Toggle Button 2

local COUP = "rbxassetid://9125672726" -- Metal Impact Sledge Hammer Hits On 5 Ft I-Beam (1,3 s)

-- Son d'attaque de chaque arme, par id d'achat (Reglages.ACHATS, effet « arme ») : coup pour les armes de contact,
-- tir pour les armes à distance.
Sons.ARMES = {
	cuve = COUP, -- clé à molette
	antenne = COUP, -- masse hydraulique
	cheminee = "rbxassetid://9117052716", -- pistolet à rivets : Nail Gun Pneumatic Air Bursts 4 (1,1 s)
	panneaux_solaires = "rbxassetid://9116226112", -- fusil laser : Laser Blast 801 (2,7 s)
	entrepot = "rbxassetid://9116227010", -- canon à plasma : Laser Blasts Transporter Elements 4 (0,8 s)
} :: { [string]: string }

return table.freeze(Sons)
