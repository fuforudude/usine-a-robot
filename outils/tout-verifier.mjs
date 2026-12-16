// Tout vérifier, d'une seule commande, dans l'ordre de la CI (.github/workflows/verifier.yml la lance telle quelle) :
// format, lint, types, tests, génération de la carte, carte commitée = carte générée, contrôle de la carte,
// construction Rojo. Les étapes sont celles de « roblox verifier » (format, lint, types, construction), plus les tests
// et la carte.
// S'arrête au premier échec, dit lequel et affiche sa sortie ; code de sortie 1.
//   node outils/tout-verifier.mjs            tout (en local : lourd node outils/tout-verifier.mjs)
//   node outils/tout-verifier.mjs --cartes   seulement la génération et le contrôle de la carte
//                                            (job « construire » de .github/workflows/publier.yml)
import { spawnSync } from "node:child_process";
import { existsSync, mkdirSync, readdirSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

const racine = join(dirname(fileURLToPath(import.meta.url)), "..");
const seulementCartes = process.argv.includes("--cartes");
const durees = [];
const DELAI_MAX_COMMANDE = 5 * 60; // secondes : au-delà, la commande est arrêtée

function lancer(commande, args) {
	const r = spawnSync(commande, args, {
		cwd: racine,
		encoding: "utf8",
		maxBuffer: 64 * 1024 * 1024,
		timeout: DELAI_MAX_COMMANDE * 1000,
	});
	if (r.error?.code === "ETIMEDOUT") {
		return {
			code: 124,
			sortie:
				`${r.stdout ?? ""}${r.stderr ?? ""}\n${commande} ${args.join(" ")} arrêté après ${DELAI_MAX_COMMANDE / 60} min ` +
				"sans finir : sans doute bloqué (boucle infinie ?), voir la sortie ci-dessus.",
		};
	}
	if (r.error) {
		return { code: 127, sortie: `${commande} introuvable (${r.error.message}) : « rokit install » à la racine ?` };
	}
	return { code: r.status ?? 1, sortie: `${r.stdout}${r.stderr}` };
}

function echouer(nom, sortie, raison) {
	console.log(sortie.trimEnd());
	console.error(`\nÉCHEC : ${nom}${raison ? ` (${raison})` : ""}`);
	process.exit(1);
}

/** Une étape : `faire` appelle echouer() en cas de défaut. */
function etape(nom, faire) {
	const debut = performance.now();
	process.stdout.write(`${nom} … `);
	faire();
	const secondes = (performance.now() - debut) / 1000;
	durees.push([nom, secondes]);
	console.log(`ok (${secondes.toFixed(1)} s)`);
}

/** Une commande qui doit réussir. */
function reussir(nom, commande, args) {
	etape(nom, () => {
		const { code, sortie } = lancer(commande, args);
		if (code !== 0) {
			echouer(nom, sortie, `code ${code}`);
		}
	});
}

const node = process.execPath;
const lune = (script, ...args) => ["lune", ["run", script, ...args]];

if (!seulementCartes) {
	// Dépendances non commitées, nécessaires aux tests Lune, aux types (sourcemap Rojo) et à la construction.
	if (!existsSync(join(racine, "ServerPackages"))) {
		reussir("Dépendances Wally", "wally", ["install"]);
	}
	reussir("Format (StyLua)", "stylua", ["--check", "src", "tests", "outils"]);
	reussir("Lint (Selene)", "selene", ["src"]);
	reussir("Types Luau (luau-lsp)", node, ["outils/analyser-types.mjs"]);
	reussir("Tests des outils de publication et d'intégration (Node)", node, [
		"--test",
		"outils/publier.test.mjs",
		"outils/integrer.test.mjs",
	]);
	reussir("Tests des règles (Lune)", ...lune("outils/tests/lancer-specs.luau"));
}

// Carte commitée = carte générée. La génération est déterministe (deux générations donnent les mêmes octets) : on
// garde les .rbxm présents, on régénère, et tout octet changé est un défaut. Seul repli : si les octets diffèrent mais
// que l'empreinte (outils/monde/empreinte.luau, nombres arrondis à 0,01) est identique, c'est un écart de calcul
// flottant entre machines (Windows / Linux), pas une carte oubliée : accepté, avec un avertissement.
etape("Génération de la carte, carte commitée = carte générée", () => {
	const monde = join(racine, "monde");
	const lire = () =>
		new Map(
			readdirSync(monde)
				.filter((f) => f.endsWith(".rbxm"))
				.map((f) => [f, readFileSync(join(monde, f))]),
		);
	const avant = lire();
	const generation = lancer(...lune("outils/monde/generer.luau"));
	if (generation.code !== 0) {
		echouer("génération de la carte", generation.sortie, `code ${generation.code}`);
	}
	const apres = lire();
	const changes = [...new Set([...avant.keys(), ...apres.keys()])].filter(
		(f) => !avant.has(f) || !apres.has(f) || !avant.get(f).equals(apres.get(f)),
	);
	if (changes.length === 0) {
		return;
	}
	const commitee = join(racine, "build", "carte-commitee");
	rmSync(commitee, { recursive: true, force: true });
	mkdirSync(commitee, { recursive: true });
	for (const [f, octets] of avant) {
		writeFileSync(join(commitee, f), octets);
	}
	const empreinte = (sortie, dossier) => lancer(...lune("outils/monde/empreinte.luau", sortie, dossier));
	const e1 = empreinte("build/empreinte-commitee.txt", "build/carte-commitee");
	const e2 = empreinte("build/empreinte-generee.txt", "monde");
	if (e1.code !== 0 || e2.code !== 0) {
		echouer("empreinte de la carte", e1.sortie + e2.sortie);
	}
	const a = readFileSync(join(racine, "build/empreinte-commitee.txt"), "utf8");
	const b = readFileSync(join(racine, "build/empreinte-generee.txt"), "utf8");
	if (a !== b) {
		const la = a.split("\n");
		const lb = b.split("\n");
		const ecarts = la.filter((l) => !lb.includes(l)).map((l) => `- ${l}`);
		ecarts.push(...lb.filter((l) => !la.includes(l)).map((l) => `+ ${l}`));
		echouer(
			"carte commitée = carte générée",
			`${ecarts.slice(0, 40).join("\n")}${ecarts.length > 40 ? `\n… ${ecarts.length - 40} lignes de plus` : ""}\n` +
				`Régénérée : ${changes.join(", ")}. Comparer : git diff --no-index build/empreinte-commitee.txt build/empreinte-generee.txt`,
			"la carte commitée n'est pas celle que produisent les générateurs : commiter monde/ après generer.luau",
		);
	}
	process.stdout.write(`(octets différents pour ${changes.join(", ")}, empreinte identique : accepté) `);
});

// Lancé après la génération : son propre test « .rbxm à jour » compare alors aux octets produits sur cette machine
// (l'écart avec la carte commitée vient d'être jugé ci-dessus, empreinte comprise).
reussir("Contrôle de la carte (outils/monde/controler.luau)", ...lune("outils/monde/controler.luau"));

if (!seulementCartes) {
	mkdirSync(join(racine, "build"), { recursive: true });
	reussir("Construction Rojo", "rojo", ["build", "default.project.json", "-o", "build/jeu.rbxl"]);
}

const total = durees.reduce((s, [, d]) => s + d, 0);
console.log(`\nTout est vert : ${durees.length} étapes en ${total.toFixed(1)} s.`);
