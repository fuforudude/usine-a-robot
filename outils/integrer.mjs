// Intègre une ou plusieurs branches dans la branche courante, vérifie, puis pousse.
// Usage (depuis la racine du dépôt, sur la branche d'intégration) : node outils/integrer.mjs <branche> [<branche>…]
// Étapes, une ligne chacune : arbre propre ; git fetch ; git merge --no-ff origin/<branche> (dans l'ordre donné, message
// « Fusion : <branche> ») ; node outils/tout-verifier.mjs (une seule fois, après toutes les fusions) ; git push.
// S'arrête à la première étape en échec, sans pousser. Refuse de tourner sur main. Code de sortie 1 en cas d'échec.
import { spawnSync } from "node:child_process";
import { fileURLToPath } from "node:url";

const BRANCHES_PROTEGEES = ["main", "master"];
const NOM_VALIDE = /^[A-Za-z0-9_][A-Za-z0-9_./-]*$/; // pas d'option git (-x), ni d'espace

function lancer(commande, args, cwd) {
  const r = spawnSync(commande, args, { cwd, encoding: "utf8", maxBuffer: 64 * 1024 * 1024 });
  if (r.error) {
    return { code: 127, sortie: `${commande} introuvable (${r.error.message})` };
  }
  return { code: r.status ?? 1, sortie: `${r.stdout}${r.stderr}` };
}

/** Dernières lignes d'une sortie, pour ne pas noyer le terminal. */
function fin(sortie, n = 15) {
  return sortie.trimEnd().split("\n").slice(-n).join("\n");
}

/**
 * Fait l'intégration. Rend le code de sortie (0 : poussé). `ecrire` reçoit chaque ligne affichée.
 * options.verifier : commande de vérification [programme, ...args] (par défaut node outils/tout-verifier.mjs).
 */
export function integrer({ branches, cwd = process.cwd(), ecrire = console.log, verifier } = {}) {
  verifier ??= [process.execPath, "outils/tout-verifier.mjs"];
  const git = (...args) => lancer("git", args, cwd);
  const echec = (etape, detail) => {
    ecrire(`${etape} … ÉCHEC`);
    if (detail) {
      ecrire(detail);
    }
    return 1;
  };

  if (!branches?.length) {
    ecrire("Usage : node outils/integrer.mjs <branche> [<branche>…]");
    return 1;
  }
  const invalide = branches.find((b) => !NOM_VALIDE.test(b));
  if (invalide) {
    ecrire(`Nom de branche invalide : ${invalide}`);
    return 1;
  }

  const courante = git("branch", "--show-current").sortie.trim();
  if (!courante || BRANCHES_PROTEGEES.includes(courante)) {
    ecrire(
      `Refusé : on ne fusionne pas sur ${courante || "une tête détachée"}. ` +
        "Se placer sur la branche d'intégration (git switch <branche>), qui ira sur main par pull request.",
    );
    return 1;
  }

  const sale = git("status", "--porcelain").sortie.trim();
  if (sale) {
    return echec("Arbre propre", `Arbre pas propre, commiter ou ranger d'abord :\n${fin(sale, 10)}`);
  }
  ecrire("Arbre propre … ok");

  const fetch = git("fetch");
  if (fetch.code !== 0) {
    return echec("git fetch", fin(fetch.sortie));
  }
  ecrire("git fetch … ok");

  const fusionnees = [];
  for (const branche of branches) {
    const fusion = git("merge", "--no-ff", "-m", `Fusion : ${branche}`, `origin/${branche}`);
    if (fusion.code !== 0) {
      const conflits = git("diff", "--name-only", "--diff-filter=U").sortie.trim();
      const deja = fusionnees.length ? ` Déjà fusionnées ici : ${fusionnees.join(", ")}.` : "";
      return echec(
        `Fusion de ${branche}`,
        conflits
          ? `Conflits dans :\n${conflits.replace(/^/gm, "  ")}\n` +
              `Résoudre puis « git commit », ou « git merge --abort ».${deja} Rien n'est poussé.`
          : `${fin(fusion.sortie)}\nRien n'est poussé.${deja}`,
      );
    }
    fusionnees.push(branche);
    ecrire(`Fusion de ${branche} … ok`);
  }

  const debut = performance.now();
  const verification = lancer(verifier[0], verifier.slice(1), cwd);
  if (verification.code !== 0) {
    const etape = verification.sortie.match(/^ÉCHEC : .*$/m)?.[0] ?? `code ${verification.code}`;
    return echec(`Vérification (${verifier.slice(1).join(" ")})`, `${fin(verification.sortie)}\n${etape}. Rien n'est poussé.`);
  }
  ecrire(`Vérification … ok (${((performance.now() - debut) / 1000).toFixed(0)} s)`);

  const push = git("push", "-u", "origin", courante);
  if (push.code !== 0) {
    return echec(`git push ${courante}`, fin(push.sortie));
  }
  ecrire(`git push ${courante} … ok`);
  return 0;
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  process.exit(integrer({ branches: process.argv.slice(2) }));
}
