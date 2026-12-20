// Reads what Dungeon Farm Stats saved, adds it to a lasting archive and prints how the runs went.
//
//   node tools/report.js            every run of the dungeon farmed last: table, usual and best, boss times, rooms, pockets
//   node tools/report.js zf         the same for another dungeon: brd, zf or mara
//   node tools/report.js brd 42     one run in full, with its timeline
//   node tools/report.js brd --json the runs as JSON
//
// The game writes its file on /reload and on logging out, so do one of those first. The archive,
// data/runs.json, keeps every run and its timeline even if the game's files are deleted.

const fs = require("fs"), path = require("path");

const GAME = process.env.WOW_PATH || "C:/Games/World of Warcraft/_forever_";
const ROOT = path.join(__dirname, "..");
const ARCHIVE = process.env.DFS_ARCHIVE || path.join(ROOT, "data", "runs.json");
const FINISHED = 300;       // seconds; shorter runs are left out of the averages, as in the addon
const SOURCES = { pocket: "pockets", boss: "bosses", chest: "coffers and chests", box: "boxes", mob: "mobs", ore: "mining", herb: "herbs", skin: "skinning" };

// ---------------------------------------------------------------- reading

// A SavedVariables file: NAME = { ["key"] = value, value, [1] = value, ... }
function parse(text, name) {
    let i = text.indexOf(name + " = ");
    if (i < 0) return null;
    i += name.length + 3;
    const space = () => {
        for (;;) {
            while (/\s/.test(text[i] || "")) i++;
            if (text.startsWith("--", i)) while (i < text.length && text[i] !== "\n") i++;
            else return;
        }
    };
    const string = () => {
        let s = "";
        for (i++; text[i] !== '"'; i++) {
            if (text[i] !== "\\") { s += text[i]; continue; }
            const digits = /^\d{1,3}/.exec(text.slice(i + 1, i + 4));
            if (digits) { s += String.fromCharCode(+digits[0]); i += digits[0].length; }
            else { i++; s += text[i] === "n" ? "\n" : text[i]; }
        }
        i++;
        return s;
    };
    const value = () => {
        space();
        if (text[i] === "{") return table();
        if (text[i] === '"') return string();
        const word = /^[^\s,}\]]+/.exec(text.slice(i, i + 40))[0];
        i += word.length;
        return word === "true" ? true : word === "false" ? false : word === "nil" ? null : Number(word);
    };
    const table = () => {
        const t = {};
        let next = 1, list = true;
        for (i++; ;) {
            space();
            if (text[i] === "}") { i++; break; }
            let key = next;
            if (text[i] === "[") {
                i++;
                key = value();
                space(); i++;       // ]
                space(); i++;       // =
            }
            if (key === next) next++; else list = false;
            t[key] = value();
            space();
            if (text[i] === ",") i++;
        }
        return list && next > 1 ? Object.values(t) : t;
    };
    return value();
}

function saved(dir) {
    const files = [];
    (function walk(d, depth) {
        for (const e of fs.readdirSync(d, { withFileTypes: true })) {
            const p = path.join(d, e.name);
            if (e.isDirectory() && depth < 5) walk(p, depth + 1);
            else if (e.name === "DungeonFarmStats.lua") files.push(p);
        }
    })(dir, 0);
    return files;
}

const list = t => Array.isArray(t) ? t : Object.values(t || {});

function load() {
    const archive = fs.existsSync(ARCHIVE) ? JSON.parse(fs.readFileSync(ARCHIVE, "utf8")) : { runs: {}, items: {} };
    const account = path.join(GAME, "WTF", "Account");
    for (const file of fs.existsSync(account) ? saved(account) : []) {
        const who = path.basename(path.dirname(path.dirname(file)));
        const db = parse(fs.readFileSync(file, "utf8"), "DungeonFarmStatsDB");
        if (!db) continue;
        Object.assign(archive.items, db.items);
        if (db.keyPrice) archive.keyPrice = db.keyPrice;
        for (const r of Object.values(db.farms || {}).flatMap(f => list(f.runs))) {
            const key = who + " " + r.map + " " + r.start, old = archive.runs[key];
            if (Array.isArray(r.tl)) r.tl = r.tl.join(";");
            if (!r.tl && old) r.tl = old.tl;
            archive.runs[key] = { who, ...r, bosses: list(r.bosses) };
        }
        archive.capped = list(db.capped);
    }
    fs.mkdirSync(path.dirname(ARCHIVE), { recursive: true });
    fs.writeFileSync(ARCHIVE, JSON.stringify(archive));
    return archive;
}

// ---------------------------------------------------------------- figures

const archive = load();
const args = process.argv.slice(2), every = Object.values(archive.runs).sort((a, b) => a.start - b.start);
const MAPS = { brd: 230, zf: 209, mara: 349 }, map = MAPS[args[0]?.toLowerCase()] || every.at(-1)?.map;
if (MAPS[args[0]?.toLowerCase()]) args.shift();
const runs = every.filter(r => r.map === map);
const lua = [path.join(ROOT, "Data.lua"), ...fs.readdirSync(path.join(ROOT, "Dungeons")).map(f => path.join(ROOT, "Dungeons", f))].map(f => fs.readFileSync(f, "utf8")).join("\n");
const bossNames = Object.fromEntries([...lua.matchAll(/key = "(\w+)", name = "([^"]+)"/g)].map(m => [m[1], m[2]]));
const ids = Object.fromEntries([...lua.matchAll(/\[(\d+)\] = (?:\{ name = )?"([^"]+)"/g)].map(m => [m[1], m[2]]));
for (const m of lua.matchAll(/name = "([^"]+)"[^\n]*npcs = \{ ([\d, ]+) \}/g)) for (const id of m[2].split(", ")) ids[id] = ids[id] || m[1];

const price = id => archive.items[id]?.price || 0;
const itemName = id => /\[(.+?)\]/.exec(archive.items[id]?.link || "")?.[1] || "item " + id;
const sum = a => a.reduce((x, y) => x + y, 0);
const worthOf = t => (t.c || 0) + sum(Object.entries(t.i || {}).map(([id, n]) => n * price(id)));
const median = a => { const s = [...a].sort((x, y) => x - y), m = s.length >> 1; return s.length ? s.length % 2 ? s[m] : (s[m - 1] + s[m]) / 2 : NaN; };

for (const r of runs) {
    r.by = { ...r.coins };
    for (const [source, items] of Object.entries(r.loot || {})) for (const [id, n] of Object.entries(items)) r.by[source] = (r.by[source] || 0) + n * price(id);
    r.boxes = r.n?.box || 0;
    for (const [id, o] of Object.entries(r.opened || {})) {   // as ns.Worth does it
        if (r.loot?.chest?.[id]) { r.by.box -= worthOf(o); r.by.chest += worthOf(o); r.boxes -= o.n; }
        let n = o.n;
        for (const [source, items] of Object.entries(r.loot || {})) {
            const gone = Math.min(n, items[id] || 0);
            n -= gone;
            r.by[source] -= gone * price(id);
        }
    }
    r.worth = sum(Object.values(r.by));
    const coffer = r.chests?.[160836];
    r.coffers = coffer?.n || 0;
    r.cofferWorth = coffer ? worthOf(coffer) : 0;
    for (const [id, n] of Object.entries(coffer?.i || {})) {
        const o = r.opened?.[id];
        if (o?.n) r.cofferWorth += Math.min(n, o.n) * (worthOf(o) / o.n - price(id));
    }
    // World buffs it had for at least half the run; "?" where only the player's word says so, so others may be missing.
    const had = Object.entries(r.buffs || {}).filter(([, v]) => v === true || v >= r.inside / 2).map(([k]) => bossNames[k] || k).sort();
    r.buffText = r.buffs ? (had.join("+") || "none") + (r.byHand ? "?" : "") : "not seen";
    const net = r.worth - (r.keys || 0) * (archive.keyPrice || 0);
    r.rate = net / r.inside * 3600;
    r.real = net / (r.inside + r.out + (r.gap || 0)) * 3600;
    r.pockets = r.n?.pocket || 0;
}

// ---------------------------------------------------------------- printing

const gold = c => isFinite(c) ? (c / 10000).toFixed(2) + "g" : "-";
const clock = s => isFinite(s) ? `${Math.floor(Math.round(s) / 60)}:${String(Math.round(s) % 60).padStart(2, "0")}` : "-";
const when = t => new Date(t * 1000).toLocaleString("sv-SE").slice(5, 16);
const percent = (a, b) => b ? Math.round(a / b * 100) + "%" : "-";

function table(head, rows) {
    const all = [head, ...rows.map(r => r.map(String))], width = head.map((_, c) => Math.max(...all.map(r => r[c].length)));
    for (const r of all) console.log("  " + r.map((v, c) => c ? v.padStart(width[c]) : v.padEnd(width[c])).join("  "));
}
const title = t => console.log("\n" + t);

function timeline(r) {
    const words = {
        p: a => `pocket  ${ids[a[0]] || a[0]}: ${gold(+a[1] + +a[2])}`, k: a => `corpse  ${ids[a[0]] || a[0]}: ${gold(+a[1] + +a[2])}`,
        c: a => `chest   ${ids[a[0]] || a[0]}: ${gold(+a[1] + +a[2])}`, o: a => `box     ${itemName(a[0])}: ${gold(+a[1] + +a[2])}`,
        b: a => `BOSS    ${bossNames[a[0]] || a[0]}`, z: a => `-- ${a[0]}`, f: () => "combat", e: () => "out of combat",
        d: () => "DIED", v: () => "Vanish", x: () => "walked out", i: () => "walked in",
    };
    return (r.tl || "").split(";").filter(Boolean).map((s, n) => { const [t, kind, ...a] = s.split(","); return { t: +t, n, text: words[kind]?.(a) || s }; })
        .sort((a, b) => a.t - b.t || a.n - b.n);
}

function showRun(r) {
    title(`Run ${r.id}, ${r.who}, ${when(r.start)}${r.open ? " (going when last saved, at " + when(r.left).slice(6) + ": finished if that was a logout, which the game only marks at the next login)" : ""}`);
    table(["", "value"], [["inside", clock(r.inside)], ["break before", clock(r.gap ?? NaN)], ["outside, then back", clock(r.out)], ["worth", gold(r.worth)],
        ["gold an hour", gold(r.rate)], ["with breaks", gold(r.real)], ["pockets / casts", `${r.pockets} / ${r.casts}`], ["in combat", percent(r.combat, r.inside)],
        ["stealthed", percent(r.stealth, r.inside)], ["deaths", r.deaths], ["keys used", r.keys],
        ["coffers", r.coffers ? `${r.coffers}, ${gold(r.cofferWorth)} in them, ${gold(r.cofferWorth - r.keys * (archive.keyPrice || 0))} after keys` : "none"],
        ["world buffs", Object.entries(r.buffs || {}).map(([k, v]) => (bossNames[k] || k) + (v === true ? " (said by hand)" : " for " + clock(v))).join(", ") || r.buffText]]);
    title("Where it came from");
    table(["source", "times", "worth"], Object.entries(r.by).sort((a, b) => b[1] - a[1]).map(([s, v]) => [SOURCES[s], s === "box" ? r.boxes : r.n?.[s] || 0, gold(v)]));
    title("Bosses");
    table(["boss", "at", "worth", "items"], r.bosses.map(b => [bossNames[b.k], clock(b.t), gold(worthOf(b)), Object.keys(b.i || {}).map(itemName).join(", ")]));
    title("Rooms");
    table(["room", "time", "pockets", "worth"], Object.entries(r.rooms).sort((a, b) => b[1].t - a[1].t).map(([n, v]) => [n, clock(v.t), v.p, gold(v.v)]));
    title("Timeline");
    for (const e of timeline(r)) console.log("  " + clock(e.t).padStart(6) + "  " + e.text);
}

function showAll() {
    const done = runs.filter(r => !r.open && r.inside >= FINISHED);
    title(`${runs.length} runs, ${gold(sum(runs.map(r => r.worth)))} at vendor prices, ${(sum(runs.map(r => r.inside)) / 3600).toFixed(1)} hours inside`);
    table(["run", "started", "inside", "break", "worth", "per hour", "w/ breaks", "pockets", "bosses", "coffers", "boxes", "deaths", "combat", "stealth", "buffs"],
        runs.map(r => [r.id + (r.open ? "*" : ""), when(r.start), clock(r.inside), clock(r.gap ?? NaN), gold(r.worth), gold(r.rate), gold(r.real), r.pockets,
            r.bosses.length, r.coffers, r.boxes, r.deaths, percent(r.combat, r.inside), percent(r.stealth, r.inside), r.buffText]));
    if (!done.length) return console.log("\n  No finished run of 5 minutes or more yet.");

    title(`Over ${done.length} finished runs`);
    const figure = (name, of, show, low) => {
        const have = done.filter(r => isFinite(of(r) ?? NaN)).sort((a, b) => low ? of(a) - of(b) : of(b) - of(a));
        return have.length ? [name, show(median(have.map(of))), show(of(have[0])), have[0].id, show(of(have.at(-1)))] : [name, "-", "-", "-", "-"];
    };
    table(["", "median", "best", "run", "worst"], [figure("gold an hour", r => r.rate, gold), figure("with breaks", r => r.real, gold), figure("worth", r => r.worth, gold),
        figure("inside", r => r.inside, clock, true), figure("break", r => r.gap, clock, true), figure("pockets", r => r.pockets, Math.round),
        figure("pockets a minute", r => r.pockets / r.inside * 60, v => v.toFixed(2)), figure("bosses", r => r.bosses.length, Math.round)]);

    title("With and without coffers and buffs (averages; per hour is after keys)");
    const kinds = {};
    for (const r of done) (kinds[(r.coffers ? "coffers" : "no coffers") + ", buffs: " + r.buffText] ||= []).push(r);
    const mean = (a, of) => sum(a.map(of)) / a.length, spent = r => r.keys * (archive.keyPrice || 0);
    table(["runs like this", "runs", "inside", "Verek at", "in combat", "after keys", "per hour", "coffer profit"], Object.entries(kinds).map(([k, a]) => {
        const verek = a.map(r => r.bosses.find(b => b.k === "verek")?.t).filter(Boolean);
        return [k, a.length, clock(mean(a, r => r.inside)), verek.length ? clock(sum(verek) / verek.length) : "-", clock(mean(a, r => r.combat)), gold(mean(a, r => r.worth - spent(r))),
            gold(sum(a.map(r => r.worth - spent(r))) / sum(a.map(r => r.inside)) * 3600), a[0].coffers ? gold(mean(a, r => r.cofferWorth - spent(r))) : "-"];
    }));

    title("Boss times");
    const kills = {};
    for (const r of runs) for (const b of r.bosses) (kills[b.k] ||= []).push({ r, b });
    table(["boss", "kills", "of runs", "median", "best", "run", "worth each"], Object.entries(kills).map(([k, a]) => {
        const fast = a.reduce((x, y) => y.b.t < x.b.t ? y : x);
        return [median(a.map(x => x.b.t)), [bossNames[k], a.length, percent(a.length, runs.length), clock(median(a.map(x => x.b.t))), clock(fast.b.t), fast.r.id, gold(sum(a.map(x => worthOf(x.b))) / a.length)]];
    }).sort((a, b) => a[0] - b[0]).map(x => x[1]));

    const group = (field, value) => {
        const all = {};
        for (const r of done) for (const [k, v] of Object.entries(r[field] || {})) {
            const g = all[k] ||= { runs: 0, t: 0, n: 0, v: 0 };
            g.runs++; g.t += v.t || 0; g.n += v.p ?? v.n; g.v += value(v);
        }
        return Object.entries(all);
    };
    title("Rooms, by time a run");
    table(["room", "runs", "time", "pockets", "worth", "per hour"], group("rooms", v => v.v).sort((a, b) => b[1].t - a[1].t)
        .map(([k, g]) => [k, g.runs, clock(g.t / g.runs), (g.n / g.runs).toFixed(1), gold(g.v / g.runs), g.t >= 60 ? gold(g.v / g.t * 3600) : "-"]));
    title("Pockets by mob (before opening boxes)");
    table(["mob", "picked", "a run", "each", "worth"], group("mobs", worthOf).sort((a, b) => b[1].v - a[1].v)
        .map(([k, g]) => [ids[k] || k, g.n, (g.n / done.length).toFixed(1), gold(g.v / g.n), gold(g.v)]));
    title("Chests and boxes");
    table(["what", "opened", "each", "worth"], [...group("chests", worthOf).map(([k, g]) => [ids[k] || "object " + k, g]), ...group("opened", worthOf).map(([k, g]) => [itemName(k), g])]
        .sort((a, b) => b[1].v - a[1].v).map(([n, g]) => [n, g.n, gold(g.v / g.n), gold(g.v)]));
    if (archive.capped?.length) {
        title("Times the game refused another instance (minutes since each was left)");
        for (const c of archive.capped) console.log("  " + when(c.t) + "  " + list(c).filter(v => v?.start).map(v => Math.round((c.t - v.left) / 60)).join(", "));
    }
}

const want = args[0];
if (want === "--json") console.log(JSON.stringify(runs, null, 1));
else if (!runs.length) console.log("No runs saved yet. The game writes them on /reload and on logging out.");
else if (want) {
    const found = runs.filter(r => r.id === +want);
    if (found.length) found.forEach(showRun); else console.log("No run " + want + ".");
} else showAll();
