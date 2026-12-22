// Simulations longues d'équilibrage du tower defense, coupées en tranches lancées en même temps (à la main, hors de
// tout-verifier : EquilibrageTowerDefense.spec en garde une version rapide).
//   lourd node outils/equilibrage/tower-defense.mjs [reussite|robots|poids|debutant|coop|debit|tout] [tranches, 12 par défaut]
import { spawn } from "node:child_process";
import { availableParallelism } from "node:os";

const mesures = { reussite: ["reussite"], robots: ["robots"], poids: ["poids"], debutant: ["debutant"], coop: ["coop"], debit: ["debit"], tout: ["reussite", "robots", "poids", "debutant", "coop", "debit"] }[
	process.argv[2] ?? "tout"
];
const tranches = Number(process.argv[3] ?? 12);
if (!mesures || !(tranches > 0)) {
	console.error("usage : node outils/equilibrage/tower-defense.mjs [reussite|robots|poids|debutant|coop|debit|tout] [tranches]");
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
				const [cle, somme, nombre] = ligne.split("\t");
				const t = totaux.get(cle) ?? [0, 0];
				totaux.set(cle, [t[0] + Number(somme), t[1] + Number(nombre)]);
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
for (const [cle, [somme, nombre]] of [...totaux].sort(([a], [b]) => (a < b ? -1 : 1))) {
	console.log(`${cle.padEnd(44)} ${(somme / nombre).toFixed(2).padStart(8)}  (${nombre})`);
}
