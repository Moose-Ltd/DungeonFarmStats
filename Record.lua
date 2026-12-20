-- Records runs of the dungeons in ns.DUNGEONS, and every instance entered for the
-- hourly cap. A run goes from Start until it is finished, the character logs out,
-- the dungeon is reset or another of them is entered; nothing is recorded
-- otherwise. Instances are counted without being told, and have no say in runs.
--
-- Saved per character in DungeonFarmStatsDB:
--   farms     [dungeon's map id] = { runs, ended, noGap }
--   runs      oldest first; the last is `open` while it is going, one over all dungeons
--     id, map, start (clock time), left (when it ended)
--     inside    seconds in the dungeon, or dead and running back. Every time within a run is on this clock
--     out       seconds of trips outside, and between ending a run and continuing it
--     away      seconds outside just now; goes to `out` on coming back
--     gap       seconds from the end of the run before to starting this one; nil if that was long ago
--     coins     [source] = copper          n  [source] = loot windows
--     loot      [source][itemID] = count
--     mobs      [npcID] = tally of pockets picked     slain  [npcID] = tally of corpses
--     chests    [objectID] = tally, herbs and ore too  opened [box itemID] = tally
--     bosses    list of tallies with k (boss key), t (kill time), npc
--               a tally is { n = times, c = copper, i = { [itemID] = count },
--               x = { [itemID] = how many of those came on top of one a drop } }
--     rooms     [room] = { t = seconds, v = copper, p = pockets }
--     mins      [minute] = copper gained in it, coin and items
--     casts (of Pick Pocket), kills, deaths, vanish, keys, combat, stealth, group, net
--     buffs     [key] = seconds a world buff was on you, or true for the whole run; nil if not known
--     tl        all of it in order: "second,kind,..." joined by ";", see Note()
--   ended     id of the run that ended last, until another is started or it is thrown away
--   noGap     the next run has no gap: a run was thrown away since the last
--   map       the dungeon the window shows
--   visits    every dungeon and raid copy entered in the last day; room is where you logged out
--   items     [itemID] = { link, q, price }, so old runs never wait on item data
--   capped    times the game refused another instance, and the visits before it

local ADDON, ns = ...

local HOUR, DAY = 3600, 86400
local SAME = 1800           -- an empty dungeon is kept this long before it resets by itself
local BREAK = 2700          -- a longer gap than this between runs is not a break any more
local SETTLE = 6            -- seconds after logging in until the name of the room can be trusted
local TIMELINES = 150       -- runs that keep their full timeline
local ARRIVE = 10           -- seconds between an item leaving its loot window and the game naming who got it
local CAST_WINDOW = 5       -- seconds from a Pick Pocket or gathering cast to its loot window
local MONEY_WINDOW = 5      -- seconds from a loot window to its coin arriving
local MONEY_EARLY = 2       -- seconds coin may arrive before its loot window
ns.CAP = 5                  -- instances an hour

local db
local run                   -- the run that is going, or nil
local visit                 -- the copy you are in, nil outside
local pending               -- logged in inside, not yet clear in which copy: { old, name, now, t }
local lastTick, lastMoney, lastKeys, lastRoom
local win                   -- the last loot window: { run, src, id, tally, live, at, t, v, c, room, min }
local slots, windowSeen     -- the items in the open loot window, and whether it was counted
local lastCast, earlyMoney, lastUsed
local rolls = {}            -- [itemID] = the window an item being rolled for came from
local taken = {}            -- items just counted from a window: { id, t }
local received = {}         -- boss loot the game says you got, until it is matched with the above
local warned                -- said that nothing is being recorded, since the last run or arrival
local buffOf = {}           -- [spell ID or name] = key of the world buff
local buffsOn, buffsAt      -- the world buffs on you, and when that was seen
local seen = {}             -- loot sources already counted in this copy, and their run

ns.listeners = {}
local function Changed(what, r)
    for _, listen in ipairs(ns.listeners) do listen(what, r) end
end

local function Num(v) return type(v) == "number" and not (issecretvalue and issecretvalue(v)) end
local function Str(v) return type(v) == "string" and not (issecretvalue and issecretvalue(v)) and v ~= "" end

local function Bump(t, field, key, n)
    if not t[field] then t[field] = {} end
    t[field][key] = (t[field][key] or 0) + n
end

local function TallyIn(t, field, key)
    if not t[field] then t[field] = {} end
    if not t[field][key] then t[field][key] = { n = 0, c = 0, i = {} } end
    return t[field][key]
end

-- Vendor price, or nil while the client is still fetching the item.
function ns.Price(id)
    local known = db.items[id]
    if known and known.price then return known.price end
    local get = C_Item and C_Item.GetItemInfo or GetItemInfo
    local ok, price = pcall(function() return (select(11, get(id))) end)
    if ok and Num(price) then
        if known then known.price = price end
        return price
    end
    if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
end

------------------------------------------------------------------------
-- The timeline: what happened, second by second, to go over runs later
------------------------------------------------------------------------

-- p,npc,coin,items     pocket picked      k,npc,coin,items  corpse looted
-- c,object,coin,items  chest looted       o,item,coin,items  box opened
-- b,boss               boss killed        z,room  walked into
-- f / e  combat began / ended    d  died    v  Vanish    x / i  walked out / in
local function Note(kind, ...)
    if run then run.tl[#run.tl + 1] = table.concat({ math.floor(run.inside), kind, ... }, ",") end
end

local KIND = { pocket = "p", mob = "k", boss = "k", skin = "k", chest = "c", ore = "c", herb = "c", box = "o" }

-- A window's coin and items arrive after it opens, so it is written down once
-- the next one opens.
local function Flush()
    if win and win.live and not win.noted and win.run == run then
        run.tl[#run.tl + 1] = table.concat({ win.t, KIND[win.src], win.id, win.c, win.v - win.c }, ",")
    end
    if win then win.noted = true end
end

------------------------------------------------------------------------
-- Runs
------------------------------------------------------------------------

local COUNTERS = { "inside", "combat", "stealth", "casts", "kills", "deaths", "vanish", "keys", "net" }

local function Farm(map)
    if not db.farms[map] then db.farms[map] = { runs = {} } end
    return db.farms[map]
end
ns.Farm = Farm

-- The dungeon you are in, if it is one of those followed.
local function Here() return visit and ns.DUNGEON[visit.map] end
function ns.Here() return Here() or pending and ns.DUNGEON[pending.old.map] or nil end
local function Inside() return run ~= nil and visit ~= nil and visit.map == run.map end   -- recording
ns.Inside = Inside
function ns.Run() return run end

local function Remove(r)
    local runs = Farm(r.map).runs
    for i, other in ipairs(runs) do
        if other == r then table.remove(runs, i) break end
    end
end

local function Forget()   -- what was being looted belongs to no run now
    win, slots, lastRoom, lastKeys, warned = nil, nil, nil, nil, nil
    buffsOn, buffsAt = nil, nil
    rolls, received, taken = {}, {}, {}
end

-- The run is over. One that counted nothing is not kept.
local function Close(now)
    local r, farm = run, Farm(run.map)
    Flush()
    r.open, r.left, r.away = nil, now - math.floor(r.away or 0), nil
    for _, k in ipairs({ "inside", "combat", "stealth", "out" }) do r[k] = math.floor(r[k] + 0.5) end
    for _, room in pairs(r.rooms) do room.t = math.floor(room.t + 0.5) end
    for key, sec in pairs(r.buffs or {}) do if sec ~= true then r.buffs[key] = math.floor(sec + 0.5) end end
    r.tl = table.concat(r.tl, ";")
    run = nil
    if r.n or r.bosses[1] or r.casts > 0 or r.kills > 0 then
        farm.ended = r.id
    else
        Remove(r)
        farm.ended, farm.noGap = nil, true
        return Changed("empty", r)
    end
    for i = 1, #farm.runs - TIMELINES do farm.runs[i].tl = nil end
    Changed("closed", r)
end

local function EmptyRun(map, id, now, gap)
    local r = { map = map, id = id, start = now, gap = gap, open = true, out = 0,
                group = 1, level = UnitLevel("player"), bosses = {}, rooms = {}, mins = {}, tl = {} }
    for _, k in ipairs(COUNTERS) do r[k] = 0 end
    return r
end

------------------------------------------------------------------------
-- Instances entered, for the hourly cap
------------------------------------------------------------------------

local function Where()
    local name, kind, _, _, _, _, _, map = GetInstanceInfo()
    if (kind == "party" or kind == "raid") and Num(map) then return map, Str(name) and name or "?" end
end

local function LastVisit(test)
    for i = #db.visits, 1, -1 do
        if test(db.visits[i]) then return db.visits[i], i end
    end
end

local function RoomName()
    local room = GetMinimapZoneText and GetMinimapZoneText() or GetSubZoneText()
    return Str(room) and room or "?"
end

local function Begin(map, name, now)   -- a new copy
    visit = { map = map, name = name, start = now }
    table.insert(db.visits, visit)
end

local function Resume(old)   -- the copy from before
    old.left, visit = nil, old
end

local function Arrived()
    warned = nil
    if Here() then
        db.map = visit.map   -- the window follows you
        if run and run.map ~= visit.map then Close(run.left or time()) end   -- on to another farm
    end
    if Inside() then
        run.out, run.away = run.out + (run.away or 0), nil
        Note("i")
    end
    Changed("arrive")
end

-- Nothing in the game names the copy you are in (the ids of mobs are scrambled
-- in dungeons), so it goes by how you came in. Resetting shows a message, but
-- only to the leader: a member of a group may be walking into a new copy.
local function Arrive(map, name, now, how)
    local old = LastVisit(function(v) return v.map == map end)
    if not old or old.reset or now - old.left > SAME then
        if run and run.map == map then Close(run.left or now) end   -- the copy it was in is gone
        Begin(map, name, now)
    elseif how == "login" then
        pending = { old = old, name = name, now = now, t = GetTime() }
        return
    elseif how == "reload" or old.ghost or not IsInGroup() or UnitIsGroupLeader("player") then
        Resume(old)
    else
        Begin(map, name, now)
    end
    Arrived()
end

-- Logged in inside: the same copy puts you back in the room you logged out in,
-- one that was reset meanwhile puts you at its entrance.
local function Settle(now)
    local p, room = pending, RoomName()
    local loading = room == "?" or room == p.name   -- the dungeon's own name shows until the room is known
    if loading and not now and GetTime() - p.t < SETTLE then return end
    pending = nil
    if room == p.old.room then Resume(p.old) else Begin(p.old.map, p.name, p.now) end
    Arrived()
end

local function Leave(now)
    if Inside() then
        Flush()
        Note("x")
    end
    visit.left, visit.ghost = now, UnitIsDeadOrGhost("player") or nil   -- died, and will run back
    visit = nil
    Changed("leave")
end

local function Reset(name, now)
    local v = LastVisit(function(v) return v.name == name end)
    if not v or not v.left then return end
    v.reset = now
    if run and run.map == v.map then Close(now) end
    Changed("visits")
end

-- How many of this hour's instances are used, and when the next one frees up.
-- Each counts for an hour from when you last left it. If the game really counts
-- from entering, slots free up sooner than this says, never later.
function ns.Lockout(now)
    now = now or time()
    local used, day, ends = 0, 0, {}
    for _, v in ipairs(db.visits) do
        local left = v.left or now
        if now - left < HOUR then
            used = used + 1
            if v.left then ends[#ends + 1] = v.left + HOUR - now end
        end
        if now - left < DAY then day = day + 1 end
    end
    table.sort(ends)
    return { used = used, free = math.max(0, ns.CAP - used), day = day, next = ends[1],
             wait = used >= ns.CAP and (ends[used - ns.CAP + 1] or HOUR) or 0 }   -- until another may be entered
end

------------------------------------------------------------------------
-- Loot
------------------------------------------------------------------------

local CASTS = { [921] = "pocket", [8613] = "skin", [2575] = "ore", [2366] = "herb", [1235236] = "herb", [1856] = "vanish" }   -- rank 1; the rest by name
local castNames = {}

local function SpellName(id)
    local name = C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(id)
    return Str(name) and name or nil
end

local function OnCast(spellID)
    if not Num(spellID) then return end
    local what = CASTS[spellID] or castNames[SpellName(spellID) or ""]
    if what == "vanish" then
        if Inside() then
            run.vanish = run.vanish + 1
            Note("v")
        end
    elseif what then
        lastCast = { what = what, t = GetTime() }
        if what == "pocket" and Inside() then run.casts = run.casts + 1 end
    end
end

local function Credit(w, copper)   -- worth gained from a window, by room and minute too
    w.v = w.v + copper
    w.run.stamp = (w.run.stamp or 0) + 1
    if not w.live then return end
    w.room.v = w.room.v + copper
    w.run.mins[w.min] = (w.run.mins[w.min] or 0) + copper
end

local function GainItem(w, id, n, link, quality)
    local known = db.items[id] or {}
    known.link, known.q = link or known.link, quality or known.q
    db.items[id] = known
    w.run.loot = w.run.loot or {}
    Bump(w.run.loot, w.src, id, n)
    w.tally.i[id] = (w.tally.i[id] or 0) + n
    local again = w.got and w.got[id]   -- a second stack in one window is the same drop
    if n > 1 or again then Bump(w.tally, "x", id, again and n or n - 1) end
    w.got = w.got or {}
    w.got[id] = true
    local price = ns.Price(id)
    Credit(w, (price or 0) * n)
    if not price then
        local tries = 0
        local function Again()
            tries, price = tries + 1, ns.Price(id)
            if not price and tries < 10 then return C_Timer.After(1.5, Again) end
            Credit(w, (price or 0) * n)
            Changed("loot")
        end
        C_Timer.After(1.5, Again)
    end
    Changed("loot")
end

local function Take(w, id, n, link, quality)
    taken[#taken + 1] = { id = id, t = GetTime() }
    if #taken > 60 then table.remove(taken, 1) end
    GainItem(w, id, n, link, quality)
end

local function GainCoin(w, copper)
    Bump(w.run, "coins", w.src, copper)
    w.tally.c, w.c = w.tally.c + copper, w.c + copper
    Credit(w, copper)
    Changed("loot")
end

-- A boss died, or its corpse was looted: one entry a run, whichever comes first.
local function KillBoss(boss, npc)
    for _, b in ipairs(run.bosses) do
        if b.k == boss.key then
            b.npc = b.npc or npc
            return b
        end
    end
    local b = { k = boss.key, t = math.floor(run.inside), npc = npc, n = 1, c = 0, i = {} }
    table.insert(run.bosses, b)
    Note("b", boss.key)
    Changed("boss")
    return b
end

-- The newest run that found a box like this and has not opened all of them, so
-- boxes opened in town count for the run they came from.
local function RunOfBox(id)
    local newest
    for _, farm in pairs(db.farms) do
        for i = #farm.runs, math.max(1, #farm.runs - 30), -1 do
            local r, found = farm.runs[i], 0
            if newest and r.start <= newest.start then break end
            for _, items in pairs(r.loot or {}) do found = found + (items[id] or 0) end
            if found > (r.opened and r.opened[id] and r.opened[id].n or 0) then newest = r end
        end
    end
    return newest
end

local function RoomHere()
    local name = RoomName()
    if name == "?" then name = lastRoom or visit.name end   -- still loading
    if not run.rooms[name] then run.rooms[name] = { t = 0, v = 0, p = 0 } end
    return run.rooms[name], name
end

local function Missed()
    if run or warned or not Here() then return end
    warned = true
    Changed("missed")
end

-- Looting in one of the dungeons without a run going.
function ns.Missing() return warned and not run or false end

-- What the open loot window is: fills in src, id, run and tally, or returns nil
-- for loot that is not part of a run.
local function Place(w, guid)
    local kind, _, _, _, _, id = strsplit("-", guid)
    w.id = tonumber(id)
    if kind == "Item" then
        w.id = C_Item.GetItemIDByGUID and C_Item.GetItemIDByGUID(guid) or lastUsed and GetTime() - lastUsed.t <= 10 and lastUsed.id
        w.run = seen["box" .. guid] or w.id and RunOfBox(w.id)
        if not w.run then return end
        w.src, w.live, w.tally = "box", w.live and w.run == run, TallyIn(w.run, "opened", w.id)
        return w
    end
    if not (w.live and w.id) then return Missed() end
    local cast = lastCast and GetTime() - lastCast.t <= CAST_WINDOW and lastCast.what
    if kind == "GameObject" then
        w.src, w.tally = ns.NodeKind(w.id) or (cast == "ore" or cast == "herb") and cast or "chest", TallyIn(run, "chests", w.id)
    elseif kind ~= "Creature" and kind ~= "Vehicle" then
        return
    elseif cast == "pocket" then
        w.src, w.tally = "pocket", TallyIn(run, "mobs", w.id)
    elseif cast == "skin" then
        w.src, w.tally = "skin", TallyIn(run, "slain", w.id)
    elseif ns.BOSS_BY_NPC[w.id] then
        w.src, w.tally = "boss", KillBoss(ns.BOSS_BY_NPC[w.id], w.id)
    else
        w.src, w.tally = "mob", TallyIn(run, "slain", w.id)
    end
    if w.src == cast then lastCast = nil end
    return w
end

local ITEM_SLOT = Enum and Enum.LootSlotType and Enum.LootSlotType.Item or 1

-- What lies in the open window. The client may not have an item's data yet the
-- first time it drops, so this is asked again whenever the window changes.
local function ReadSlots()
    if not (slots and slots.win == win and windowSeen) then return end
    for slot = 1, GetNumLootItems() or 0 do
        if not slots[slot] and not slots.done[slot] and GetLootSlotType(slot) == ITEM_SLOT then
            local link = GetLootSlotLink(slot)
            local _, _, n, _, quality, locked = GetLootSlotInfo(slot)
            local item = Str(link) and tonumber(link:match("item:(%d+)"))
            if item and locked then
                rolls[item] = win
            elseif item then
                slots[slot] = { id = item, link = link, n = Num(n) and n > 0 and n or 1, q = Num(quality) and quality or nil }
            end
        end
    end
end

local function OnLoot()
    local count = GetNumLootItems() or 0
    if windowSeen then return ReadSlots() end
    if count == 0 then return end
    windowSeen = true
    local guid
    for slot = 1, count do
        guid = GetLootSourceInfo and GetLootSourceInfo(slot)
        if guid then break end
    end
    Flush()
    if pending then Settle(true) end
    win = { live = Inside(), run = run, at = GetTime(), v = 0, c = 0 }
    if not (Str(guid) and Place(win, guid)) then   -- remembered, so that its coin is not taken for another's
        win = { at = GetTime() }
        earlyMoney = nil
        return
    end
    if win.live then
        win.t, win.min, win.room = math.floor(run.inside), math.floor(run.inside / 60) + 1, RoomHere()
    end

    local key = win.src .. guid
    if not seen[key] then
        seen[key] = win.run
        Bump(win.run, "n", win.src, 1)
        if win.src ~= "boss" and win.src ~= "skin" then win.tally.n = win.tally.n + 1 end
        if win.src == "pocket" then win.room.p = win.room.p + 1 end
    end
    if earlyMoney and GetTime() - earlyMoney.t <= MONEY_EARLY then GainCoin(win, earlyMoney.copper) end
    earlyMoney = nil

    slots = { win = win, done = {} }
    ReadSlots()
    Changed("loot")
end

local function OnSlotCleared(slot)
    if win then win.at = GetTime() end   -- coin taken by hand, late
    if not slots or slots.done[slot] then return end
    ReadSlots()
    local it = slots[slot]
    slots[slot], slots.done[slot] = nil, true
    if it then Take(slots.win, it.id, it.n, it.link, it.q) end
end

local function OnLootClosed()
    if win then win.at = GetTime() end
    windowSeen = nil
    local mine = slots
    C_Timer.After(2, function() if slots == mine then slots = nil end end)   -- late slot clears
end

local function OnRollWon(link, n)
    local id = Str(link) and tonumber(link:match("item:(%d+)"))
    local w = id and rolls[id]
    if not w then return end
    rolls[id] = nil
    Take(w, id, Num(n) and n > 0 and n or 1, link)
end

local function IsMe(name)   -- names are "First Last" here
    local first, last = (UnitFullName or UnitName)("player")
    return Str(name) and Str(first) and (name == first or Str(last) and (name == first .. " " .. last or name == first .. "-" .. last))
end

-- Counts what the game says you got from a boss but no loot window showed.
local function WasTaken(id, t)
    for i, it in ipairs(taken) do
        if it.id == id and math.abs(it.t - t) <= ARRIVE then return table.remove(taken, i) end
    end
end

local function CheckReceived(all)
    for i = #received, 1, -1 do
        local r = received[i]
        if WasTaken(r.id, r.t) then
            table.remove(received, i)
        elseif all or GetTime() - r.t >= 2.9 then
            table.remove(received, i)
            GainItem(r.w, r.id, r.n, r.link)
            if r.w.noted and type(r.w.run.tl) == "table" then
                table.insert(r.w.run.tl, table.concat({ r.w.t, KIND[r.w.src], r.w.id, 0, (ns.Price(r.id) or 0) * r.n }, ","))
            end
        end
    end
end

local function OnReceived(enc, id, link, n, name)
    if not (Inside() and Num(id) and IsMe(name)) or WasTaken(id, GetTime()) then return end
    local boss = Num(enc) and ns.BOSS_BY_ENC[enc]
    local w = rolls[id]
    if w then
        rolls[id] = nil
    elseif win and win.live and win.run == run and GetTime() - win.at <= ARRIVE and (not boss or win.src == "boss" or win.src == "chest") then
        w = win
    elseif boss then
        w = { live = true, run = run, at = GetTime(), src = "boss", id = boss.npcs[1], tally = KillBoss(boss), v = 0, c = 0, noted = true,
              t = math.floor(run.inside), min = math.floor(run.inside / 60) + 1, room = RoomHere() }
    else
        return
    end
    received[#received + 1] = { id = id, link = Str(link) and link or nil, n = Num(n) and n > 0 and n or 1, w = w, t = GetTime() }
    C_Timer.After(3, function() CheckReceived() end)
end

-- Money from a vendor, the mail, a trade or a quest is not loot.
local function MoneyFromElsewhere()
    for _, name in ipairs({ "MerchantFrame", "MailFrame", "TradeFrame", "QuestFrame", "GossipFrame", "AuctionHouseFrame" }) do
        if _G[name] and _G[name]:IsShown() then return true end
    end
    return false
end

local function OnMoney()
    local money = GetMoney()
    if not Num(money) then return end
    local change = lastMoney and money - lastMoney or 0
    lastMoney = money
    if run then run.net = run.net + change end
    if change <= 0 or MoneyFromElsewhere() then return end
    if win and GetTime() - win.at <= MONEY_WINDOW then
        if win.run then GainCoin(win, change) end
    else
        earlyMoney = { copper = change, t = GetTime() }   -- its loot window may be on the way
    end
end

local function KeyCount()
    local coffer = Here() and Here().coffer
    local n = coffer and C_Item.GetItemCount and C_Item.GetItemCount(coffer.key)
    return Num(n) and n or nil
end

local function OnKeys()   -- fewer coffer keys than before: one was used
    local now = KeyCount()
    if not now then return end
    if lastKeys and now < lastKeys and Inside() then
        run.keys = run.keys + lastKeys - now
        Changed("loot")
    end
    lastKeys = now
end

------------------------------------------------------------------------
-- The clock
------------------------------------------------------------------------

-- The world buffs on you, or nil while the game hides them, as it does in combat.
local function ReadBuffs()
    if not (C_UnitAuras and C_UnitAuras.GetAuraDataByIndex) or UnitAffectingCombat("player")
        or C_Secrets and C_Secrets.ShouldAurasBeSecret and C_Secrets.ShouldAurasBeSecret() then return end
    local found = {}
    for i = 1, 80 do
        local ok, aura = pcall(C_UnitAuras.GetAuraDataByIndex, "player", i, "HELPFUL")
        if not ok then return end
        if not aura then break end
        local id, name = Num(aura.spellId) and aura.spellId, Str(aura.name) and aura.name
        if not (id or name) then return end
        local key = id and buffOf[id] or name and buffOf[name]
        if key then found[key] = true end
    end
    return found
end

local function CountBuffs(t, dt)
    if not buffsAt or t - buffsAt >= 5 then
        local now = ReadBuffs()
        if now then buffsOn, buffsAt = now, t end
    end
    if not buffsOn then return end
    run.buffs = run.buffs or {}
    for key in pairs(buffsOn) do
        if run.buffs[key] ~= true then run.buffs[key] = (run.buffs[key] or 0) + dt end
    end
end

local function Tick()
    local t = GetTime()
    local dt = lastTick and t - lastTick or 0
    lastTick = t
    if pending then Settle() end
    local last = not visit and db.visits[#db.visits]
    if last and last.ghost and not UnitIsDeadOrGhost("player") and not Where() then
        last.ghost = nil   -- back to life outside: walking in is not running back
    end
    if not run then return end
    if not Inside() then
        if UnitIsDeadOrGhost("player") then run.inside = run.inside + dt else run.away = (run.away or 0) + dt end
        return
    end
    run.inside = run.inside + dt
    local room, name = RoomHere()
    room.t = room.t + dt
    if name ~= lastRoom then
        lastRoom = name
        Note("z", (name:gsub("[,;]", " ")))
    end
    CountBuffs(t, dt)
    if UnitAffectingCombat("player") then run.combat = run.combat + dt end
    if IsStealthed and IsStealthed() then run.stealth = run.stealth + dt end
    run.group = math.max(run.group, GetNumGroupMembers and GetNumGroupMembers() or 0)
end

------------------------------------------------------------------------
-- What the player can do with runs. Each says whether it did it.
------------------------------------------------------------------------

function ns.NextID(map)
    local runs = Farm(map).runs
    return (runs[1] and runs[#runs].id or 0) + 1
end

local function RanElsewhere(map, since)
    for other, farm in pairs(db.farms) do
        local last = farm.runs[#farm.runs]
        if other ~= map and last and last.start >= since then return true end
    end
    return false
end

function ns.StartRun()
    if pending then Settle(true) end
    if run or not Here() then return false end
    local map, now = visit.map, time()
    local farm = Farm(map)
    local last = farm.runs[#farm.runs]
    local gap = last and now - last.left
    if gap and (farm.noGap or gap > BREAK or RanElsewhere(map, last.left)) then gap = nil end
    run = EmptyRun(map, ns.NextID(map), now, gap)
    farm.noGap, farm.ended, db.map = nil, nil, map
    table.insert(farm.runs, run)
    Forget()
    seen, lastTick, lastKeys = {}, GetTime(), KeyCount()
    Note("i")
    Changed("start")
    return true
end

function ns.FinishRun()
    if not run then return false end
    Tick()
    CheckReceived(true)
    Close(time())
    return true
end

function ns.RestartRun()   -- back to nothing, with the same number
    if not run then return false end
    local away, runs = run.away, Farm(run.map).runs
    run = EmptyRun(run.map, run.id, time(), run.gap)
    run.away = away
    runs[#runs] = run
    Forget()
    seen, lastTick, lastKeys = {}, GetTime(), KeyCount()
    Note("i")
    Changed("start")
    return true
end

function ns.DeleteRun(r)
    if r.open then return false end
    Remove(r)
    local farm = Farm(r.map)
    if farm.ended == r.id then farm.ended, farm.noGap = nil, true end
    Changed("runs")
    return true
end

function ns.DiscardRun()
    if not run then return false end
    Remove(run)
    Farm(run.map).noGap, run = true, nil
    Forget()
    Changed("runs")
    return true
end

-- The run that just ended in the dungeon you are in, while it can still be continued.
function ns.Ended()
    local here = ns.Here()
    local farm = here and Farm(here.map)
    local last = farm and farm.runs[#farm.runs]
    return not run and last and last.id == farm.ended and time() - last.left <= SAME and last or nil
end

function ns.ContinueRun()
    if pending then Settle(true) end
    local r = ns.Ended()
    if not (r and Here()) then return false end
    local tl = {}
    for entry in (r.tl or ""):gmatch("[^;]+") do tl[#tl + 1] = entry end
    r.out = r.out + math.max(0, time() - r.left)
    r.open, r.left, r.tl, r.stamp = true, nil, tl, (r.stamp or 0) + 1
    run, Farm(r.map).ended = r, nil
    Forget()
    lastTick, lastKeys = GetTime(), KeyCount()
    Note("i")
    Changed("start")
    return true
end

------------------------------------------------------------------------
-- Events
------------------------------------------------------------------------

local function Moved(how)
    local map, name = Where()
    if map == (visit and visit.map or pending and pending.old.map) then return end
    pending, lastTick = nil, GetTime()   -- loading screens are not on the clock
    if visit then Leave(time()) end
    if map then Arrive(map, name, time(), how) end
end

local function Load()
    DungeonFarmStatsDB = DungeonFarmStatsDB or { version = 1 }
    db = DungeonFarmStatsDB
    ns.db = db
    for _, field in ipairs({ "farms", "visits", "items", "capped", "hud" }) do db[field] = db[field] or {} end
    for i = #db.visits, 1, -1 do
        local v = db.visits[i]
        v.left = v.left or v.start
        if time() - v.left > DAY then table.remove(db.visits, i) end
    end
    if ns.Import then ns.Import(db) end
    for _, farm in pairs(db.farms) do
        local last = farm.runs[#farm.runs]
        if last and last.open then run = last end
    end
    if run then run.left = run.left or time() end
end

local resetText, refusals
local function LearnTexts()
    for id, what in pairs(CASTS) do
        if SpellName(id) then castNames[SpellName(id)] = what end
    end
    for _, buff in ipairs(ns.BUFFS) do
        for _, id in ipairs(buff.ids) do
            buffOf[id] = buff.key
            if SpellName(id) then buffOf[SpellName(id)] = buff.key end
        end
    end
    local text = (INSTANCE_RESET_SUCCESS or "%s has been reset."):gsub("([%(%)%.%+%-%*%?%[%]%^%$])", "%%%1")
    resetText = "^" .. text:gsub("%%s", "(.+)") .. "$"
    refusals = {}
    for _, name in ipairs({ "TRANSFER_ABORT_TOO_MANY_INSTANCES", "TRANSFER_ABORT_TOO_MANY_REALM_INSTANCES" }) do
        if _G[name] then refusals[_G[name]] = true end
    end
end

local function OnMessage(text)
    if not Str(text) then return end
    local name = text:match(resetText)
    if name then
        Reset(name, time())
    elseif refusals[text] then
        local last = db.capped[#db.capped]
        if last and time() - last.t <= 5 then return end
        local refused = { t = time() }
        for _, v in ipairs(db.visits) do refused[#refused + 1] = { start = v.start, left = v.left } end
        table.insert(db.capped, refused)
        Changed("capped")
    end
end

local function OnBossEvent(enc)
    local boss = Num(enc) and ns.BOSS_BY_ENC[enc]
    if boss and Inside() then KillBoss(boss) end
end

local HANDLERS = {
    PLAYER_ENTERING_WORLD = function(login, reload)
        lastMoney = GetMoney()
        Moved(login and "login" or reload and "reload")
        if run and run.left then   -- it was going when the interface unloaded
            if login then
                Close(run.left)
            else
                local where = Inside() and "inside" or "away"
                run[where] = (run[where] or 0) + time() - run.left
                run.left, lastTick = nil, GetTime()
            end
        end
        Changed("arrive")
    end,
    ZONE_CHANGED_NEW_AREA = function() Moved() end,
    LOOT_READY = OnLoot, LOOT_OPENED = OnLoot, LOOT_SLOT_CLEARED = OnSlotCleared, LOOT_CLOSED = OnLootClosed,
    LOOT_SLOT_CHANGED = ReadSlots, LOOT_ITEM_ROLL_WON = OnRollWon, ENCOUNTER_LOOT_RECEIVED = OnReceived,
    PLAYER_MONEY = OnMoney,
    BAG_UPDATE_DELAYED = OnKeys,
    UNIT_SPELLCAST_SUCCEEDED = function(_, _, spellID) OnCast(spellID) end,
    BOSS_KILL = OnBossEvent,
    ENCOUNTER_END = function(enc, _, _, _, success) if success == 1 then OnBossEvent(enc) end end,
    PARTY_KILL = function() if Inside() then run.kills = run.kills + 1 end end,   -- who died is hidden, that they did is not
    PLAYER_DEAD = function()
        if not Inside() then return end
        run.deaths = run.deaths + 1
        Note("d")
    end,
    PLAYER_REGEN_DISABLED = function() if Inside() then Note("f") end end,
    PLAYER_REGEN_ENABLED = function() if Inside() then Note("e") end end,
    CHAT_MSG_SYSTEM = OnMessage,
    UI_ERROR_MESSAGE = function(_, text) OnMessage(text) end,
    PLAYER_LOGOUT = function()
        if pending then Settle(true) end
        Tick()
        CheckReceived(true)
        if run then
            Flush()
            run.left = time()
        end
        if visit then visit.left, visit.room = time(), RoomName() end
    end,
}

local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")
frame:SetScript("OnEvent", function(self, event, ...)
    if HANDLERS[event] then return HANDLERS[event](...) end
    if ... ~= ADDON then return end
    self:UnregisterEvent("ADDON_LOADED")
    Load()
    LearnTexts()
    for name in pairs(HANDLERS) do
        if name == "UNIT_SPELLCAST_SUCCEEDED" then self:RegisterUnitEvent(name, "player")
        else pcall(self.RegisterEvent, self, name) end
    end
    if C_Container and C_Container.UseContainerItem then
        hooksecurefunc(C_Container, "UseContainerItem", function(bag, slot)
            local id = C_Container.GetContainerItemID and C_Container.GetContainerItemID(bag, slot)
            if Num(id) then lastUsed = { id = id, t = GetTime() } end
        end)
    end
    C_Timer.NewTicker(1, function()
        Tick()
        Changed("tick")
    end)
    Changed("loaded")
end)
