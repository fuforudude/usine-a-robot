// Hook Stop : si des .luau ont changé depuis le dernier commit (ou sont non suivis), lance `stylua --check` et
// `selene` sur ces seuls fichiers. Erreur : détail sur stderr et code 2, ce qui refuse l'arrêt. Sinon silencieux.
import { spawnSync } from "node:child_process";
import { existsSync, readFileSync } from "node:fs";

let entree = {};
try {
	entree = JSON.parse(readFileSync(0, "utf8"));
} catch {
	process.exit(0); // entrée illisible : ne jamais bloquer
}
// Déjà relancé par ce hook : sortir évite une boucle sans fin.
if (entree.stop_hook_active) process.exit(0);

const cwd = entree.cwd || process.cwd();
const git = (...args) => spawnSync("git", args, { cwd, encoding: "utf8" });

const racine = git("rev-parse", "--show-toplevel");
if (racine.status !== 0) process.exit(0);
const base = racine.stdout.trim();

const noms = new Set([
	...git("diff", "--name-only", "HEAD").stdout.split("\n"),
	...git("ls-files", "--others", "--exclude-standard").stdout.split("\n"),
]);
const fichiers = [...noms].filter((f) => f.endsWith(".luau") && existsSync(`${base}/${f}`));
if (fichiers.length === 0) process.exit(0);

const erreurs = [];
for (const [outil, args] of [
	["stylua", ["--check"]],
	["selene", []],
]) {
	const r = spawnSync(outil, [...args, ...fichiers], { cwd: base, encoding: "utf8" });
	if (r.error?.code === "ENOENT") {
		console.error(`verif-luau : ${outil} introuvable, contrôle ignoré (rokit install ?).`);
		continue;
	}
	if (r.status !== 0) erreurs.push(`${outil} a échoué :\n${r.stdout}${r.stderr}`);
}
if (erreurs.length > 0) {
	console.error(`Vérification Luau en échec sur : ${fichiers.join(", ")}\n${erreurs.join("\n")}`);
	process.exit(2);
}
