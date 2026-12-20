-- What the addon knows of the game: the dungeons it follows, which the files in
-- Dungeons add, world buffs and gathering nodes. What is not listed still
-- counts: a drop joins its table when it is first looted, and a mob shows by
-- its number.

local _, ns = ...

ns.ROGUE = select(2, UnitClass("player")) == "ROGUE"   -- everything saved is per character

ns.DUNGEONS, ns.DUNGEON = {}, {}   -- in order, and by GetInstanceInfo's map id
ns.BOSS, ns.BOSS_BY_ENC, ns.BOSS_BY_NPC = {}, {}, {}
ns.CHESTS = {}
local MOBS = {}

-- map, name, short
-- icon      the dungeon finder's picture of it
-- picture   the dungeon journal's, 394x340 of 512x512
-- banner    the part of it behind the headings: left, right, top and bottom, 0 to 1
-- bosses    in the order the client itself lists them: { key, name, short, npcs, loot, rare }
--           enc: encounter id. art: dungeon journal portrait, a 128x64 bust. display: the
--           creature's display id, for a round portrait where the journal has no bust.
-- chests    [object id] = { name, loot }
-- mobs      [npc id] = name: in dungeons the client hides names from addons, but not ids
-- coffer    { object, key }: chests that take a key worth its price
-- pockets   rogues come here to pick pockets
-- elsewhere what the time spent in no named room is called
-- beta      not yet checked against real runs
function ns.AddDungeon(d)
    ns.DUNGEONS[#ns.DUNGEONS + 1], ns.DUNGEON[d.map] = d, d
    for i, boss in ipairs(d.bosses) do
        boss.map, boss.order = d.map, i
        ns.BOSS[boss.key] = boss
        if boss.enc then ns.BOSS_BY_ENC[boss.enc] = boss end
        for _, npc in ipairs(boss.npcs) do ns.BOSS_BY_NPC[npc] = boss end
    end
    for id, chest in pairs(d.chests or {}) do ns.CHESTS[id] = chest end
    for id, name in pairs(d.mobs) do MOBS[id] = name end
end

function ns.MobName(id)
    return MOBS[id] or ns.BOSS_BY_NPC[id] and ns.BOSS_BY_NPC[id].name or "Mob " .. id
end

local ORE = {
    [324] = "Small Thorium Vein", [1734] = "Gold Vein", [1735] = "Iron Deposit", [2040] = "Mithril Deposit", [2047] = "Truesilver Deposit",
    [123310] = "Ooze Covered Mithril Deposit", [123848] = "Ooze Covered Thorium Vein", [165658] = "Dark Iron Deposit", [175404] = "Rich Thorium Vein",
}
local HERBS = {
    [1624] = "Kingsblood", [2041] = "Liferoot", [2042] = "Fadeleaf", [2043] = "Khadgar's Whisker", [2046] = "Goldthorn", [2866] = "Firebloom",
    [142140] = "Purple Lotus", [142141] = "Arthas' Tears", [142142] = "Sungrass", [142143] = "Blindweed", [142144] = "Ghost Mushroom",
    [142145] = "Gromsblood", [176583] = "Golden Sansam", [176584] = "Dreamfoil", [176586] = "Mountain Silversage", [176587] = "Plaguebloom",
    [176588] = "Icecap",
}
function ns.NodeKind(id) return ORE[id] and "ore" or HERBS[id] and "herb" or nil end

function ns.ChestName(id)   -- anything on the ground that opens, herbs and ore too
    return ns.CHESTS[id] and ns.CHESTS[id].name or ORE[id] or HERBS[id] or "Chest " .. id
end

-- World buffs, with every spell this client has for them: the ones in use here are the last.
ns.BUFFS = {
    { key = "ony", name = "Onyxia", full = "Rallying Cry of the Dragonslayer", icon = 134153, ids = { 22888, 355363, 1304452 } },
    { key = "rend", name = "Rend", full = "Warchief's Blessing", icon = 135759, ids = { 16609, 355366, 1304594 } },
    { key = "zg", name = "Zandalar", full = "Spirit of Zandalar", icon = 132107, ids = { 24425, 355365 } },
    { key = "song", name = "Flower", full = "Songflower Serenade", icon = 135934, ids = { 15366, 1304690 } },
    { key = "ferocity", name = "Ferocity", full = "Fengus' Ferocity", icon = 136109, ids = { 22817, 1304759 } },
    { key = "moxie", name = "Moxie", full = "Mol'dar's Moxie", icon = 136054, ids = { 22818, 1304753 } },
    { key = "savvy", name = "Savvy", full = "Slip'kik's Savvy", icon = 135930, ids = { 22820, 1304751 } },
    { key = "sayge", name = "Fortune", full = "Sayge's Dark Fortune", icon = 134334,
      ids = { 23735, 23736, 23737, 23738, 23766, 23767, 23768, 23769, 353694, 1304767, 1304769, 1304771, 1304772, 1304775, 1304778, 1304780, 1304782 } },
    { key = "silithyst", name = "Silithyst", full = "Traces of Silithyst", icon = 136106, ids = { 29534, 1216566 } },
}

-- Where loot comes from, in the order the window lists it.
ns.SOURCES = {
    { "pocket", "Pockets" }, { "boss", "Bosses" }, { "mob", "Mobs" }, { "chest", "Chests" }, { "box", "Boxes opened" },
    { "ore", "Mining" }, { "herb", "Herbs" }, { "skin", "Skinning" },
}
