// Simulations longues d'équilibrage du tower defense, coupées en tranches lancées en même temps (à la main, hors de
// tout-verifier : EquilibrageTowerDefense.spec en garde une version rapide).
//   lourd node outils/equilibrage/tower-defense.mjs [reussite|robots|poids|roles|debutant|coop|debit|tout] [tranches, 12 par défaut]
import { spawn } from "node:child_process";
import { availableParallelism } from "node:os";

const mesures = { reussite: ["reussite"], robots: ["robots"], poids: ["poids"], roles: ["roles"], debutant: ["debutant"], coop: ["coop"], debit: ["debit"], tout: ["reussite", "robots", "poids", "roles", "debutant", "coop", "debit"] }[
	process.argv[2] ?? "tout"
];
const tranches = Number(process.argv[3] ?? 12);
if (!mesures || !(tranches > 0)) {
	console.error("usage : node outils/equilibrage/tower-defense.mjs [reussite|robots|poids|roles|debutant|coop|debit|tout] [tranches]");
	process.exit(1);
}

const travaux = mesures.flatMap((m) => Array.from({ length: tranches }, (_, i) => [m, i + 1]));
const totaux = new Map();

function lancer([mesure, tranche]) {
	return new Promise((resoudre, rejeter) => {
		const p = spawn("lune", ["run", "outils/equilibrage/tower-defense.luau", mesure, String(tranche)]);
		let sortie = "";
		let erreurs = "";
		p.stdout.on("data", (d) => (sortie += d));
		p.stderr.on("data", (d) => (erreurs += d));
		p.on("error", rejeter);
		p.on("close", (code) => {
			if (code !== 0) {
				rejeter(new Error(`${mesure} ${tranche} : ${erreurs || sortie}`));
				return;
			}
			for (const ligne of sortie.trim().split(/\r?\n/)) {
				const [cle, ...valeurs] = ligne.split("\t");
				const t = totaux.get(cle) ?? [0, 0, 0];
				totaux.set(cle, t.map((total, i) => total + Number(valeurs[i])));
			}
			resoudre();
		});
	});
}

async function ouvrier() {
	for (let t = travaux.shift(); t; t = travaux.shift()) {
		await lancer(t);
	}
}
await Promise.all(Array.from({ length: Math.min(6, Math.max(1, availableParallelism() - 2)) }, ouvrier));
// moyenne ± deux erreurs types (nombre de parties)
for (const [cle, [somme, nombre, carres]] of [...totaux].sort(([a], [b]) => (a < b ? -1 : 1))) {
	const moyenne = somme / nombre;
	const marge = 2 * Math.sqrt(Math.max(0, carres / nombre - moyenne ** 2) / nombre);
	console.log(`${cle.padEnd(44)} ${moyenne.toFixed(2).padStart(8)} ± ${marge.toFixed(2)}  (${nombre})`);
}
