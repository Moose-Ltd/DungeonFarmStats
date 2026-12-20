#!/usr/bin/env node
// Checks what would break the addon in the game: every file the TOC lists must exist
// and parse as Lua 5.1, which the client runs, and write no globals but its own.
// Needs luaparse: `npm i -g luaparse@0.3.1`.
"use strict";
const fs = require("fs");
const path = require("path");
const { execSync } = require("child_process");

function load(name) {
    try { return require(name); } catch { return require(path.join(execSync("npm root -g").toString().trim(), name)); }
}
const luaparse = load("luaparse");
const root = path.resolve(__dirname, "..");
const OWN = /^(DungeonFarmStatsDB|DungeonFarmStats_Toggle|SLASH_DUNGEONFARMSTATS\d)$/;

const toc = fs.readFileSync(path.join(root, "DungeonFarmStats.toc"), "utf8").split(/\r?\n/);
let failed = 0;
const fail = (what) => { failed++; console.log("FAIL", what); };
for (const field of ["Interface", "Version", "X-Curse-Project-ID"]) {
    if (!toc.some((line) => line.startsWith(`## ${field}: `))) fail(`no ## ${field} in the TOC`);
}

const files = toc.filter((line) => line.endsWith(".lua")).map((line) => line.replace(/\\/g, "/"));
if (!files.length) fail("the TOC lists no Lua files");
for (const file of files) {
    let ast;
    try {
        ast = luaparse.parse(fs.readFileSync(path.join(root, file), "utf8"), { luaVersion: "5.1", scope: true, locations: true });
    } catch (e) {
        fail(`${file}: ${e.message}`);
        continue;
    }
    const before = failed;
    (function walk(node) {
        if (!node || typeof node !== "object") return;
        if (Array.isArray(node)) return node.forEach(walk);
        const written = node.type === "AssignmentStatement" ? node.variables : node.type === "FunctionDeclaration" && node.identifier ? [node.identifier] : [];
        for (const v of written) {
            if (v.type === "Identifier" && !v.isLocal && !OWN.test(v.name)) fail(`${file}:${v.loc.start.line}: writes the global ${v.name}`);
        }
        for (const key in node) if (key !== "loc" && key !== "globals") walk(node[key]);
    })(ast);
    if (failed === before) console.log("ok  ", file);
}
process.exit(failed ? 1 : 0);
