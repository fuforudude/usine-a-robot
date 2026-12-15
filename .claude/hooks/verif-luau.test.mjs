import assert from "node:assert/strict";
import { execFileSync, spawnSync } from "node:child_process";
import { copyFileSync, mkdirSync, mkdtempSync, rmSync, unlinkSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";

const hook = join(dirname(fileURLToPath(import.meta.url)), "verif-luau.mjs");
const projet = join(dirname(hook), "../..");
const MAL_FORMATE = "local   x =   1\nreturn x\n"; // StyLua le réécrit (espaces), Selene n'y trouve rien
const ERREUR_SELENE = "local x = 1\nreturn y_inconnu\n"; // bien formaté, mais variable inconnue

/** Dépôt d'essai jetable avec un commit initial. */
function depot() {
	const d = mkdtempSync(join(tmpdir(), "verif-luau-"));
	// Les shims Rokit (stylua, selene) exigent rokit.toml dans le dossier ; stylua.toml/selene.toml font vraiment
	// appliquer les règles du projet (sans eux le test passerait pour une mauvaise raison).
	for (const f of ["rokit.toml", "stylua.toml", "selene.toml"]) copyFileSync(join(projet, f), join(d, f));
	const g = (...a) => execFileSync("git", a, { cwd: d });
	g("init", "-q");
	g("config", "core.autocrlf", "false");
	g("add", ".");
	g("-c", "user.name=t", "-c", "user.email=t@t", "commit", "-q", "-m", "init");
	return d;
}
function ecrire(d, chemin, texte) {
	mkdirSync(dirname(join(d, chemin)), { recursive: true });
	writeFileSync(join(d, chemin), texte);
}
function lancer(cwd, entree = {}, env = process.env) {
	return spawnSync(process.execPath, [hook], { cwd, input: JSON.stringify({ cwd, ...entree }), encoding: "utf8", env });
}
const avecDepot = (faire) => () => {
	const d = depot();
	try {
		faire(d);
	} finally {
		rmSync(d, { recursive: true, force: true });
	}
};

test("aucun fichier changé : silencieux", avecDepot((d) => {
	const r = lancer(d);
	assert.equal(r.status, 0);
	assert.equal(r.stderr, "");
}));

test("fichier .luau non suivi correct : silencieux", avecDepot((d) => {
	ecrire(d, "src/ok.luau", "local x = 1\nreturn x\n");
	const r = lancer(d);
	assert.equal(r.status, 0, r.stderr);
	assert.equal(r.stderr, "");
}));

test("fichier non suivi mal formaté : code 2 et diff StyLua sur stderr", avecDepot((d) => {
	ecrire(d, "src/ko.luau", MAL_FORMATE);
	const r = lancer(d);
	assert.equal(r.status, 2);
	assert.match(r.stderr, /Diff in/);
	assert.match(r.stderr, /ko\.luau/);
}));

test("fichier suivi puis modifié : contrôlé", avecDepot((d) => {
	ecrire(d, "src/suivi.luau", "local x = 1\nreturn x\n");
	execFileSync("git", ["add", "."], { cwd: d });
	execFileSync("git", ["-c", "user.name=t", "-c", "user.email=t@t", "commit", "-q", "-m", "a"], { cwd: d });
	assert.equal(lancer(d).status, 0);
	ecrire(d, "src/suivi.luau", MAL_FORMATE);
	const r = lancer(d);
	assert.equal(r.status, 2);
	assert.match(r.stderr, /Diff in/);
}));

test("erreur Selene dans src : code 2", avecDepot((d) => {
	ecrire(d, "src/ko.luau", ERREUR_SELENE);
	const r = lancer(d);
	assert.equal(r.status, 2);
	assert.match(r.stderr, /selene a échoué/);
}));

test("fichier supprimé : ignoré", avecDepot((d) => {
	ecrire(d, "src/vieux.luau", "local x = 1\nreturn x\n");
	execFileSync("git", ["add", "."], { cwd: d });
	execFileSync("git", ["-c", "user.name=t", "-c", "user.email=t@t", "commit", "-q", "-m", "a"], { cwd: d });
	unlinkSync(join(d, "src/vieux.luau"));
	const r = lancer(d);
	assert.equal(r.status, 0, r.stderr);
	assert.equal(r.stderr, "");
}));

test("hors dossier contrôlé par Selene (tests/) : Selene ignoré, StyLua appliqué", avecDepot((d) => {
	ecrire(d, "tests/x.spec.luau", ERREUR_SELENE); // formaté mais Selene l'aurait refusé
	const r = lancer(d);
	assert.equal(r.status, 0, r.stderr);
	assert.equal(r.stderr, "");
	ecrire(d, "tests/y.spec.luau", MAL_FORMATE); // StyLua contrôle tests/ comme la CI
	assert.equal(lancer(d).status, 2);
}));

test("fichier copié sous outils/ : StyLua appliqué, Selene non", avecDepot((d) => {
	ecrire(d, "outils/x.luau", ERREUR_SELENE); // formaté mais Selene l'aurait refusé
	const r = lancer(d);
	assert.equal(r.status, 0, r.stderr);
	assert.equal(r.stderr, "");
	ecrire(d, "outils/y.luau", MAL_FORMATE);
	assert.equal(lancer(d).status, 2);
}));

test("dossier non contrôlé par la CI (vitrine/) : ignoré", avecDepot((d) => {
	ecrire(d, "vitrine/ko.luau", MAL_FORMATE);
	const r = lancer(d);
	assert.equal(r.status, 0);
	assert.equal(r.stderr, "");
}));

test("session lancée depuis un sous-dossier : le fichier est vu et contrôlé", avecDepot((d) => {
	ecrire(d, "src/Partage/ko.luau", MAL_FORMATE);
	const r = lancer(join(d, "src/Partage"));
	assert.equal(r.status, 2);
	assert.match(r.stderr, /Diff in/);
}));

test("nom accentué : contrôlé", avecDepot((d) => {
	ecrire(d, "src/Thèmes/été.luau", MAL_FORMATE);
	const r = lancer(d);
	assert.equal(r.status, 2);
	assert.match(r.stderr, /Diff in/);
}));

test("stop_hook_active : ne bloque pas ; sans le drapeau, le même cas bloque", avecDepot((d) => {
	ecrire(d, "src/ko.luau", MAL_FORMATE);
	const actif = lancer(d, { stop_hook_active: true });
	assert.equal(actif.status, 0);
	assert.equal(actif.stderr, "");
	assert.equal(lancer(d).status, 2);
}));

test("entrée invalide ou null : ne bloque pas", avecDepot((d) => {
	for (const input of ["pas du json", "null", ""]) {
		const r = spawnSync(process.execPath, [hook], { cwd: d, input, encoding: "utf8" });
		assert.equal(r.status, 0, input);
		assert.doesNotMatch(r.stderr, /TypeError/);
	}
}));

test("stylua et selene introuvables : une ligne, ne bloque pas", avecDepot((d) => {
	ecrire(d, "src/ko.luau", MAL_FORMATE);
	const git = execFileSync(process.platform === "win32" ? "where" : "which", ["git"], { encoding: "utf8" }).split(/\r?\n/)[0];
	const r = lancer(d, {}, { ...process.env, PATH: dirname(git) });
	assert.equal(r.status, 0);
	assert.match(r.stderr, /introuvable/);
	assert.doesNotMatch(r.stderr, /null/);
}));
