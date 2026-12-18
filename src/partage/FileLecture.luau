--!strict
-- File de lecture des événements d'un combat (client/Interface/CombatTour) : les événements arrivent n'importe quand, ils
-- sont joués un par un dans l'ordre, chacun attendant la fin du précédent (animations). Un seul lecteur tourne à la fois.
-- Piège évité : `task.spawn` exécute le lecteur tout de suite ; s'il se termine sans attendre, rien ne doit rester marqué
-- « en lecture ». L'état est donc un booléen mis avant le lancement et remis à faux par le lecteur lui-même.
export type File<T> = {
	recevoir: (T) -> (),
	vider: () -> (), -- oublie ce qui attend (l'événement en cours se termine)
}

local FileLecture = {}

--- `jouer` joue un événement (peut attendre) ; `lancer` démarre le lecteur (défaut : task.spawn) ; `erreur` reçoit
--- l'erreur d'un événement qui plante (défaut : warn).
function FileLecture.nouvelle<T>(jouer: (T) -> (), lancer: ((() -> ()) -> ())?, erreur: ((unknown, T) -> ())?): File<T>
	local file: { T } = {}
	local enLecture = false

	local function lecteur()
		while #file > 0 do
			local ev = table.remove(file, 1) :: T
			xpcall(jouer, function(cause: unknown)
				if erreur then
					erreur(cause, ev)
				else
					warn(`[FileLecture] {cause}`)
				end
			end, ev)
		end
		enLecture = false
	end

	return {
		recevoir = function(ev: T)
			table.insert(file, ev)
			if not enLecture then
				enLecture = true
				if lancer then
					lancer(lecteur)
				else
					task.spawn(lecteur)
				end
			end
		end,
		vider = function()
			table.clear(file)
		end,
	}
end

return FileLecture
