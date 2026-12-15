import assert from "node:assert/strict";
import { execFileSync, spawnSync } from "node:child_process";
import { copyFileSync, mkdtempSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";

const hook = join(dirname(fileURLToPath(import.meta.url)), "verif-luau.mjs");

/** Dépôt d'essai jetable avec un commit initial. */
function depot() {
	const d = mkdtempSync(join(tmpdir(), "verif-luau-"));
	// Les shims Rokit (stylua, selene) exigent un rokit.toml dans le dossier.
	copyFileSync(join(dirname(hook), "../../rokit.toml"), join(d, "rokit.toml"));
	const g = (...a) => execFileSync("git", a, { cwd: d });
	g("init", "-q");
	g("-c", "user.name=t", "-c", "user.email=t@t", "commit", "-q", "--allow-empty", "-m", "init");
	return d;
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

test("fichier .luau correct : silencieux", avecDepot((d) => {
	writeFileSync(join(d, "ok.luau"), "local x = 1\nreturn x\n");
	const r = lancer(d);
	assert.equal(r.status, 0, r.stderr);
	assert.equal(r.stderr, "");
}));

test("fichier .luau en erreur : code 2 et message", avecDepot((d) => {
	writeFileSync(join(d, "ko.luau"), "local x =\n");
	const r = lancer(d);
	assert.equal(r.status, 2);
	assert.match(r.stderr, /ko\.luau/);
}));

test("stop_hook_active : ne bloque pas", avecDepot((d) => {
	writeFileSync(join(d, "ko.luau"), "local x =\n");
	const r = lancer(d, { stop_hook_active: true });
	assert.equal(r.status, 0);
	assert.equal(r.stderr, "");
}));

test("entrée invalide : ne bloque pas", avecDepot((d) => {
	const r = spawnSync(process.execPath, [hook], { cwd: d, input: "pas du json", encoding: "utf8" });
	assert.equal(r.status, 0);
}));

test("stylua et selene introuvables : une ligne, ne bloque pas", avecDepot((d) => {
	writeFileSync(join(d, "ko.luau"), "local x =\n");
	const git = execFileSync(process.platform === "win32" ? "where" : "which", ["git"], { encoding: "utf8" }).split(/\r?\n/)[0];
	const r = lancer(d, {}, { ...process.env, PATH: dirname(git) });
	assert.equal(r.status, 0);
	assert.match(r.stderr, /introuvable/);
}));
