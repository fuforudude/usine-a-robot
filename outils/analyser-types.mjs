// Analyse de types Luau (luau-lsp) : `--!strict` est en tête de chaque fichier, mais seul cet outil le vérifie
// (StyLua, Selene et « rojo build » ne regardent pas les types).
// Usage (depuis n'importe où) : node outils/analyser-types.mjs   -> code de sortie 1 au moindre TypeError.
// Lancé par « roblox verifier ».
import { spawnSync } from "node:child_process";
import { existsSync, mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

const racine = join(dirname(fileURLToPath(import.meta.url)), "..");

// Périmètre analysé : tout le code du jeu (règles partagées, serveur, client).
const DOSSIERS = ["src/partage", "src/serveur", "src/client"];

// Les définitions des types Roblox, à la version de luau-lsp épinglée dans rokit.toml.
const rokit = readFileSync(join(racine, "rokit.toml"), "utf8");
const version = /luau-lsp\s*=\s*"[^"@]+@([^"]+)"/.exec(rokit)?.[1];
if (!version) {
	console.error("luau-lsp absent de rokit.toml : rokit add JohnnyMorganz/luau-lsp");
	process.exit(2);
}
const dossierTypes = join(racine, ".types");
const definitions = join(dossierTypes, `globalTypes-${version}.d.luau`);
if (!existsSync(definitions)) {
	const url = `https://raw.githubusercontent.com/JohnnyMorganz/luau-lsp/${version}/scripts/globalTypes.d.luau`;
	const reponse = await fetch(url);
	if (!reponse.ok) {
		console.error(`Téléchargement des définitions impossible (${reponse.status}) : ${url}`);
		process.exit(2);
	}
	mkdirSync(dossierTypes, { recursive: true });
	writeFileSync(definitions, await reponse.text());
}

function lancer(outil, args) {
	const r = spawnSync(outil, args, { cwd: racine, stdio: "inherit" });
	if (r.error || r.status === null) {
		console.error(`${outil} introuvable : lancer « rokit install » à la racine du projet.`);
		process.exit(2);
	}
	return r.status;
}

if (lancer("rojo", ["sourcemap", "default.project.json", "--output", "sourcemap.json"]) !== 0) {
	process.exit(2);
}
const statut = lancer("luau-lsp", [
	"analyze",
	`--definitions=${definitions}`,
	"--sourcemap=sourcemap.json",
	...DOSSIERS,
]);
if (statut !== 0) {
	console.error("Analyse de types en échec.");
}
console.log(`Analyse de types : ${DOSSIERS.join(", ")}.`);
process.exit(statut);
