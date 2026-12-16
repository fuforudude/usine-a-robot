import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { existsSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { test } from "node:test";
import { integrer } from "./integrer.mjs";

// Vrais dépôts git dans un dossier temporaire : un « origin » nu, et un clone qui joue le worktree d'intégration.
const IDENTITE = { GIT_AUTHOR_NAME: "t", GIT_AUTHOR_EMAIL: "t@t", GIT_COMMITTER_NAME: "t", GIT_COMMITTER_EMAIL: "t@t" };
const git = (cwd, ...args) =>
  execFileSync("git", args, { cwd, encoding: "utf8", env: { ...process.env, ...IDENTITE }, stdio: ["ignore", "pipe", "pipe"] });

function monde() {
  const dossier = mkdtempSync(join(tmpdir(), "integrer-"));
  const origin = join(dossier, "origin.git");
  const travail = join(dossier, "travail");
  git(dossier, "init", "--bare", "-b", "main", origin);
  git(dossier, "clone", origin, travail);
  // Identité locale au dépôt de test : integrer() fait ses propres commits de fusion, sans passer par IDENTITE.
  git(travail, "config", "user.name", "t");
  git(travail, "config", "user.email", "t@t");
  git(travail, "checkout", "-b", "main");
  writeFileSync(join(travail, "a.txt"), "a\n");
  writeFileSync(join(travail, "commun.txt"), "commun\n");
  git(travail, "add", ".");
  git(travail, "commit", "-m", "départ");
  git(travail, "push", "-u", "origin", "main");
  /** Crée une branche poussée sur origin à partir de main, avec ce fichier. */
  const branche = (nom, fichier, contenu) => {
    git(travail, "checkout", "-b", nom, "main");
    writeFileSync(join(travail, fichier), contenu);
    git(travail, "add", ".");
    git(travail, "commit", "-m", `travail ${nom}`);
    git(travail, "push", "origin", nom);
    git(travail, "checkout", "main");
  };
  return { dossier, origin, travail, branche, nettoyer: () => rmSync(dossier, { recursive: true, force: true }) };
}

/** Lance integrer() avec ces options, rend { code, lignes }. */
function lancer(options) {
  const lignes = [];
  const code = integrer({ ...options, ecrire: (l) => lignes.push(l) });
  return { code, lignes, texte: lignes.join("\n") };
}

const OK = [process.execPath, "-e", "process.exit(0)"];
const KO = [process.execPath, "-e", "console.log('ÉCHEC : Lint (Selene)'); process.exit(1)"];

test("refuse de tourner sur main", () => {
  const m = monde();
  try {
    m.branche("agents/x", "x.txt", "x\n");
    const r = lancer({ branches: ["agents/x"], cwd: m.travail, verifier: OK }); // le clone est sur main
    assert.equal(r.code, 1);
    assert.match(r.texte, /Refusé : on ne fusionne pas sur main/);
    assert.equal(existsSync(join(m.travail, "x.txt")), false);
  } finally {
    m.nettoyer();
  }
});

test("refuse un arbre sale, sans rien fusionner", () => {
  const m = monde();
  try {
    m.branche("agents/x", "x.txt", "x\n");
    git(m.travail, "checkout", "-b", "integration");
    writeFileSync(join(m.travail, "a.txt"), "modifié\n");
    const r = lancer({ branches: ["agents/x"], cwd: m.travail, verifier: OK });
    assert.equal(r.code, 1);
    assert.match(r.texte, /Arbre propre … ÉCHEC/);
    assert.match(r.texte, /a\.txt/);
    assert.equal(existsSync(join(m.travail, "x.txt")), false);
  } finally {
    m.nettoyer();
  }
});

test("sans branche, ou avec un nom qui ressemble à une option : usage", () => {
  assert.equal(lancer({ branches: [] }).code, 1);
  const r = lancer({ branches: ["--abort"] });
  assert.equal(r.code, 1);
  assert.match(r.texte, /Nom de branche invalide/);
});

test("fusionne deux branches dans l'ordre, vérifie une seule fois, pousse", () => {
  const m = monde();
  try {
    m.branche("agents/x", "x.txt", "x\n");
    m.branche("agents/y", "y.txt", "y\n");
    git(m.travail, "checkout", "-b", "integration");
    const compteur = join(m.dossier, "verifications.txt");
    const verifier = [process.execPath, "-e", `require("fs").appendFileSync(${JSON.stringify(compteur)}, "v\\n")`];
    const r = lancer({ branches: ["agents/x", "agents/y"], cwd: m.travail, verifier });
    assert.equal(r.code, 0, r.texte);
    assert.equal(readFileSync(compteur, "utf8"), "v\n");
    assert.deepEqual(
      r.lignes.map((l) => l.replace(/ \(\d+ s\)/, "")),
      [
        "Arbre propre … ok",
        "git fetch … ok",
        "Fusion de agents/x … ok",
        "Fusion de agents/y … ok",
        "Vérification … ok",
        "git push integration … ok",
      ],
    );
    const sujets = git(m.travail, "log", "--merges", "--format=%s").trim().split("\n");
    assert.deepEqual(sujets, ["Fusion : agents/y", "Fusion : agents/x"]);
    assert.match(git(m.origin, "log", "--format=%s", "integration"), /Fusion : agents\/y/);
  } finally {
    m.nettoyer();
  }
});

test("conflit : s'arrête, liste les fichiers, ne vérifie pas et ne pousse pas", () => {
  const m = monde();
  try {
    m.branche("agents/x", "commun.txt", "version x\n");
    m.branche("agents/y", "commun.txt", "version y\n");
    git(m.travail, "checkout", "-b", "integration");
    const compteur = join(m.dossier, "verifications.txt");
    const verifier = [process.execPath, "-e", `require("fs").appendFileSync(${JSON.stringify(compteur)}, "v\\n")`];
    const r = lancer({ branches: ["agents/x", "agents/y"], cwd: m.travail, verifier });
    assert.equal(r.code, 1);
    assert.match(r.texte, /Fusion de agents\/y … ÉCHEC/);
    assert.match(r.texte, /Conflits dans :\n {2}commun\.txt/);
    assert.match(r.texte, /Déjà fusionnées ici : agents\/x/);
    assert.equal(existsSync(compteur), false);
    assert.throws(() => git(m.origin, "rev-parse", "integration"));
  } finally {
    m.nettoyer();
  }
});

test("branche introuvable : échec clair, rien de poussé", () => {
  const m = monde();
  try {
    git(m.travail, "checkout", "-b", "integration");
    const r = lancer({ branches: ["agents/absente"], cwd: m.travail, verifier: OK });
    assert.equal(r.code, 1);
    assert.match(r.texte, /Fusion de agents\/absente … ÉCHEC/);
    assert.match(r.texte, /Rien n'est poussé/);
  } finally {
    m.nettoyer();
  }
});

test("vérification en échec : dit l'étape, ne pousse pas", () => {
  const m = monde();
  try {
    m.branche("agents/x", "x.txt", "x\n");
    git(m.travail, "checkout", "-b", "integration");
    const r = lancer({ branches: ["agents/x"], cwd: m.travail, verifier: KO });
    assert.equal(r.code, 1);
    assert.match(r.texte, /Vérification .* … ÉCHEC/);
    assert.match(r.texte, /ÉCHEC : Lint \(Selene\)\. Rien n'est poussé/);
    assert.throws(() => git(m.origin, "rev-parse", "integration"));
  } finally {
    m.nettoyer();
  }
});
