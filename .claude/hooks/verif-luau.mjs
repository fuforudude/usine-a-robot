// Hook Stop : si des .luau ont changé depuis le dernier commit (ou sont non suivis), lance `stylua --check` et
// `selene` sur ces seuls fichiers, dans les dossiers que la CI contrôle (outils/tout-verifier.mjs). Erreur : détail sur
// stderr et code 2, ce qui refuse l'arrêt. Sinon silencieux.
import { spawnSync } from "node:child_process";
import { existsSync, readFileSync } from "node:fs";

let entree = {};
try {
	entree = JSON.parse(readFileSync(0, "utf8")) ?? {};
} catch {
	process.exit(0); // entrée illisible : ne jamais bloquer
}
// Déjà relancé par ce hook : sortir évite une boucle sans fin.
if (entree.stop_hook_active) process.exit(0);

const cwd = entree.cwd || process.cwd();
// core.quotePath=false : les noms accentués sortent tels quels au lieu d'être échappés.
const git = (dossier, ...args) => spawnSync("git", ["-c", "core.quotePath=false", ...args], { cwd: dossier, encoding: "utf8" });

const racine = git(cwd, "rev-parse", "--show-toplevel");
if (racine.status !== 0) process.exit(0);
const base = racine.stdout.trim();

// Les chemins de git sont relatifs à la racine du dépôt, d'où le cwd = racine.
const noms = new Set([
	...git(base, "diff", "--name-only", "HEAD").stdout.split("\n"),
	...git(base, "ls-files", "--others", "--exclude-standard").stdout.split("\n"),
]);
const luau = [...noms].filter((f) => f.endsWith(".luau") && existsSync(`${base}/${f}`));
const dans = (dossiers) => luau.filter((f) => dossiers.some((d) => f.startsWith(`${d}/`)));

// Mêmes dossiers que outils/tout-verifier.mjs : StyLua sur src tests outils, Selene sur src seulement.
const controles = [
	["stylua", ["--check"], dans(["src", "tests", "outils"])],
	["selene", [], dans(["src"])],
];

// Lots d'environ 20 000 caractères : la ligne de commande Windows est limitée.
function lots(fichiers) {
	const res = [];
	let courant = [];
	let taille = 0;
	for (const f of fichiers) {
		if (courant.length > 0 && taille + f.length + 1 > 20000) {
			res.push(courant);
			courant = [];
			taille = 0;
		}
		courant.push(f);
		taille += f.length + 1;
	}
	if (courant.length > 0) res.push(courant);
	return res;
}

const erreurs = [];
for (const [outil, args, fichiers] of controles) {
	for (const lot of lots(fichiers)) {
		const r = spawnSync(outil, [...args, "--", ...lot], { cwd: base, encoding: "utf8" });
		if (r.error?.code === "ENOENT") {
			console.error(`verif-luau : ${outil} introuvable, contrôle ignoré (rokit install ?).`);
			break;
		}
		if (r.error) erreurs.push(`${outil} n'a pas pu s'exécuter : ${r.error.message}`);
		else if (r.status !== 0) erreurs.push(`${outil} a échoué :\n${r.stdout ?? ""}${r.stderr ?? ""}`);
	}
}
if (erreurs.length > 0) {
	console.error(`Vérification Luau en échec :\n${erreurs.join("\n")}`);
	process.exit(2);
}
