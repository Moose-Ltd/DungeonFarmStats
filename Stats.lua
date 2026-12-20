-- Sums over the recorded runs of one dungeon at a time: the one the window shows,
-- unless told another. Nothing here is saved: every figure comes from
-- the runs themselves, so deleting one or opening a box late corrects them all.

local _, ns = ...

local RECENT = 20           -- "usual" is the average of this many finished runs
local FINISHED = 300        -- shorter runs are left out of averages and records
local MIN_RATE_TIME = 60    -- no gold per hour before this many seconds

------------------------------------------------------------------------
-- Items
------------------------------------------------------------------------

function ns.Quality(id)
    local known = ns.db.items[id]
    return known and known.q or C_Item.GetItemQualityByID and C_Item.GetItemQualityByID(id) or 1
end

function ns.ItemName(id)
    local known = ns.db.items[id]
    local name = known and known.link and known.link:match("%[(.-)%]") or C_Item.GetItemNameByID and C_Item.GetItemNameByID(id)
    if not name and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
    return name or "Item " .. id
end

function ns.ItemIcon(id) return C_Item.GetItemIconByID(id) or 134400 end

local function Price(id) return ns.Price(id) or 0 end

-- The items in a { [id] = count } table, most valuable first.
function ns.ItemList(items)
    local list = {}
    for id, n in pairs(items or {}) do list[#list + 1] = { id = id, n = n, value = Price(id) * n } end
    table.sort(list, function(a, b)
        if a.value ~= b.value then return a.value > b.value end
        local qa, qb = ns.Quality(a.id), ns.Quality(b.id)
        if qa ~= qb then return qa > qb end
        return a.id < b.id
    end)
    return list
end

function ns.TallyWorth(t)
    local copper = t.c or 0
    for id, n in pairs(t.i or {}) do copper = copper + Price(id) * n end
    return copper
end

local function AddTally(into, from)
    into.n, into.c = into.n + from.n, into.c + from.c
    for id, n in pairs(from.i) do into.i[id] = (into.i[id] or 0) + n end
    for id, n in pairs(from.x or {}) do into.x[id] = (into.x[id] or 0) + n end
end

-- What a tally is worth with the sacks and boxes in it opened, each at what one
-- held on average, and how many that were. With `cap`, only those really opened.
function ns.WithSacks(t, opened, cap)
    local copper, sacks = ns.TallyWorth(t), 0
    for id, n in pairs(t.i or {}) do
        local o = opened and opened[id]
        if o and o.n > 0 then
            if cap then n = math.min(n, o.n) end
            copper, sacks = copper + n * (ns.TallyWorth(o) / o.n - Price(id)), sacks + n
        end
    end
    return math.floor(copper + 0.5), sacks
end

-- How many times an item dropped, however many came each time.
function ns.Drops(tally, id) return tally.i[id] - (tally.x and tally.x[id] or 0) end

------------------------------------------------------------------------
-- One run
------------------------------------------------------------------------

-- Sacks out of a coffer are part of what the coffer gave, not boxes of their own.
local function FromChest(r, id) return r.loot and r.loot.chest and r.loot.chest[id] end

local worths = setmetatable({}, { __mode = "k" })

-- { total, coin, items, by = { [source] }, all = { [itemID] = n } }, in copper at vendor prices.
function ns.Worth(r)
    local w = worths[r]
    if w and w.stamp == (r.stamp or 0) then return w end
    w = { stamp = r.stamp or 0, coin = 0, items = 0, by = {}, all = {} }
    for source, copper in pairs(r.coins or {}) do
        w.coin = w.coin + copper
        w.by[source] = copper
    end
    for source, items in pairs(r.loot or {}) do
        for id, n in pairs(items) do
            local value = Price(id) * n
            w.items = w.items + value
            w.by[source] = (w.by[source] or 0) + value
            w.all[id] = (w.all[id] or 0) + n
        end
    end
    for id, o in pairs(r.opened or {}) do
        local n, value = o.n, ns.TallyWorth(o)
        if FromChest(r, id) and w.by.box then
            w.by.box, w.by.chest = w.by.box - value, w.by.chest + value
            if w.by.box == 0 then w.by.box = nil end
        end
        for source, items in pairs(r.loot or {}) do   -- once opened it cannot be sold any more
            local gone = math.min(n, items[id] or 0)
            local price = gone * Price(id)
            n, w.items, w.by[source] = n - gone, w.items - price, w.by[source] - price
        end
    end
    w.total = w.coin + w.items
    worths[r] = w
    return w
end

function ns.KeyCost(r) return r.keys * (ns.db.keyPrice or 0) end

local function PerHour(copper, sec) return sec >= MIN_RATE_TIME and copper / sec * 3600 or nil end

function ns.Span(r) return r.inside + r.out end                     -- from walking in to walking out for good
function ns.Count(r, source)
    local n = r.n and r.n[source] or 0
    if source == "box" then
        for id, o in pairs(r.opened or {}) do if FromChest(r, id) then n = n - o.n end end
    end
    return n
end
local function Coffers(r)
    local coffer = ns.DUNGEON[r.map].coffer
    return coffer and r.chests and r.chests[coffer.object]
end
function ns.Coffers(r) return Coffers(r) and Coffers(r).n or 0 end   -- chests opened with a key
function ns.CofferWorth(r)   -- what they gave, with the sacks in them
    local t = Coffers(r)
    return t and ns.WithSacks(t, r.opened, true) or 0
end
-- Seconds a world buff was on, `true` when you said so, or nil. Buffed is at least half the run.
function ns.BuffTime(r, key) return r.buffs and r.buffs[key] end
function ns.Buffed(r, key)
    local sec = ns.BuffTime(r, key)
    return sec == true or (sec or 0) > 0 and sec >= r.inside / 2
end
function ns.Kills(r) return math.max(r.kills, ns.Count(r, "mob") + #r.bosses) end

function ns.Rate(r) return PerHour(ns.Worth(r).total - ns.KeyCost(r), r.inside) end

-- Gold an hour with the break before the run and the trips out of it counted in.
function ns.RealRate(r) return PerHour(ns.Worth(r).total - ns.KeyCost(r), ns.Span(r) + (r.gap or 0)) end

-- The finest thing found: the rarest, then the most valuable.
function ns.BestFind(r)
    local best, bq, bv
    for id in pairs(ns.Worth(r).all) do
        local q, v = ns.Quality(id), Price(id)
        if not best or q > bq or q == bq and (v > bv or v == bv and id < best) then best, bq, bv = id, q, v end
    end
    return best
end

-- When the gold came in: { t = { seconds... }, c = { copper so far... }, n }. Saved
-- are the copper of every minute and, for recent runs, the second of every loot
-- window, which spreads a minute's copper over the windows in it.
local LOOTED = { p = true, k = true, c = true, o = true }
local gained = setmetatable({}, { __mode = "k" })

local function Gained(r)
    local g = gained[r]
    if g and g.stamp == (r.stamp or 0) and g.notes == #(r.tl or "") then return g end
    local list, share = {}, {}
    local function read(entry)
        local sec, kind, coin, items = entry:match("^(%d+),(%a),%d+,(%-?%d+),(%-?%d+)")
        local v = LOOTED[kind] and tonumber(coin) + tonumber(items) or 0
        if v <= 0 then return end
        local e = { t = tonumber(sec), m = math.floor(sec / 60) + 1, v = v }
        list[#list + 1], share[e.m] = e, (share[e.m] or 0) + v
    end
    if type(r.tl) == "table" then for _, entry in ipairs(r.tl) do read(entry) end
    else for entry in (r.tl or ""):gmatch("[^;]+") do read(entry) end end
    local sum = 0
    for m, copper in pairs(r.mins) do
        sum = sum + copper
        if not share[m] then list[#list + 1] = { t = math.min(r.inside, m * 60 - 30), v = copper } end
    end
    table.sort(list, function(a, b) return a.t < b.t end)
    g = { stamp = r.stamp or 0, notes = #(r.tl or ""), t = {}, c = {}, n = #list }
    local scale, so = sum > 0 and ns.Worth(r).total / sum or 0, 0   -- so that it ends on what the run was worth
    for i, e in ipairs(list) do
        so = so + (e.m and e.v / share[e.m] * (r.mins[e.m] or 0) or e.v) * scale
        g.t[i], g.c[i] = e.t, so
    end
    gained[r] = g
    return g
end

-- Copper gained by `parts` + 1 moments evenly spread over the first `span` seconds.
function ns.Flow(r, parts, span)
    local g, flow, i = Gained(r), {}, 0
    for p = 0, parts do
        local sec = span * p / parts
        while i < g.n and g.t[i + 1] <= sec do i = i + 1 end
        flow[p + 1] = i > 0 and g.c[i] or 0
    end
    return flow
end

-- An average run: copper at evenly spread moments of it, and between what most of
-- them were (the middle 8 of 10).
local POOL = 60             -- newest runs it is made from
function ns.AverageFlow(runs, parts)
    local flows, span = {}, 0
    for i = math.max(1, #runs - POOL + 1), #runs do
        flows[#flows + 1] = ns.Flow(runs[i], parts, runs[i].inside)
        span = span + runs[i].inside
    end
    local a = { mean = {}, low = {}, high = {}, n = #flows, span = span / math.max(1, #flows) }
    for p = 1, parts + 1 do
        local at, sum = {}, 0
        for i, flow in ipairs(flows) do at[i], sum = flow[p], sum + flow[p] end
        table.sort(at)
        local off = math.floor(#at * 0.1)
        a.mean[p], a.low[p], a.high[p] = sum / math.max(1, #at), at[1 + off] or 0, at[#at - off] or 0
    end
    return a
end

------------------------------------------------------------------------
-- All runs
------------------------------------------------------------------------

-- The dungeon the window shows: the one you were in last, or picked since.
function ns.Shown() return ns.DUNGEON[ns.db.map] or ns.DUNGEONS[1] end

function ns.Runs(map) return ns.Farm(map or ns.Shown().map).runs end   -- oldest first

local function Finished(r) return not r.open and r.inside >= FINISHED end
ns.Finished = Finished

-- Whether you go to a dungeon for the pockets or to kill things: whichever recent
-- runs had more of, or before those what it is known for.
function ns.ByPocket(map)
    if not ns.ROGUE then return false end
    local runs, picked, looted = ns.Runs(map), 0, 0
    for i = #runs, math.max(1, #runs - RECENT), -1 do
        if not runs[i].open then picked, looted = picked + ns.Count(runs[i], "pocket"), looted + ns.Count(runs[i], "mob") end
    end
    if picked == looted then return (map and ns.DUNGEON[map] or ns.Shown()).pockets or false end
    return picked > looted
end

-- What figure(run) usually is, over recent finished runs other than this one in
-- the same dungeon.
function ns.Usual(figure, except, map)
    local sum, n, runs = 0, 0, ns.Runs(except and except.map or map)
    for i = #runs, 1, -1 do
        local r = runs[i]
        if r ~= except and Finished(r) and n < RECENT then
            local v = figure(r)
            if v then sum, n = sum + v, n + 1 end
        end
    end
    return n > 0 and sum / n or nil, n
end

-- How much further ahead this run is than usual at this point of the clock, in copper.
function ns.Pace(r)
    local minute = math.floor(r.inside / 60) + 1
    local part = r.inside / 60 % 1
    local usual = ns.Usual(function(other)
        if other.inside < r.inside then return end
        local sum = (other.mins[minute] or 0) * part
        for m = 1, minute - 1 do sum = sum + (other.mins[m] or 0) end
        return sum
    end, r)
    if not usual then return end
    local now = 0
    for _, copper in pairs(r.mins) do now = now + copper end
    return now - usual
end

local function KillTime(r, key)
    for _, b in ipairs(r.bosses) do
        if b.k == key then return b.t end
    end
end
ns.KillTime = KillTime

-- The quickest and the usual kill time of a boss over the other runs.
function ns.Splits(key, except)
    local best, map = nil, ns.BOSS[key].map
    for _, r in ipairs(ns.Runs(map)) do
        local t = r ~= except and KillTime(r, key)
        if t and (not best or t < best) then best = t end
    end
    return best, (ns.Usual(function(r) return KillTime(r, key) end, except, map))
end

-- A run is full when it brought in at least half of what one usually does, so
-- that one given up early does not count as the fastest.
local function Full(r)
    local usual = ns.Usual(function(o) return ns.Worth(o).total end, nil, r.map)
    return not usual or ns.Worth(r).total >= usual / 2
end

-- What runs are compared by. of(run) may be nil; average(sum) where that is not the
-- average of the runs; `low` means less is better; `fair` says which runs count for
-- a best; `pocket` is for dungeons you go to for the pockets, or (false) to kill.
ns.METRICS = {
    { key = "rate", name = "Gold per hour", short = "Per hour", of = ns.Rate, average = function(s) return s.rate end, coins = true, tip = "Time inside only, less the cost of keys if you have set it. Items count at vendor price." },
    { key = "real", name = "Gold per hour with breaks", short = "With breaks", of = ns.RealRate, average = function(s) return s.real end, coins = true, tip = "The same, with the breaks between runs and trips outside counted in." },
    { key = "total", name = "Gold in a run", short = "A run", of = function(r) return ns.Worth(r).total end, coins = true, tip = "Coin, and every item at its vendor price." },
    { key = "time", name = "Time of a run", short = "Time", of = function(r) return r.inside end, fair = Full, clock = true, low = true, tip = "From Start to the end, without trips outside." },
    { key = "gap", name = "Break before a run", of = function(r) return r.gap end, clock = true, low = true },
    { key = "pockets", pocket = true, name = "Pockets picked", of = function(r) return ns.Count(r, "pocket") end },
    { key = "purse", pocket = true, name = "Gold from pockets", of = function(r) return ns.Worth(r).by.pocket end, coins = true },
    { key = "kills", pocket = false, name = "Kills", of = function(r) return ns.Kills(r) end },
    { key = "corpses", pocket = false, name = "Gold from mobs", of = function(r) return ns.Worth(r).by.mob end, coins = true },
    { key = "bosses", name = "Bosses killed", of = function(r) return #r.bosses end },
    { key = "spoils", name = "Gold from bosses", of = function(r) return ns.Worth(r).by.boss end, coins = true },
}
ns.METRIC = {}
for _, m in ipairs(ns.METRICS) do ns.METRIC[m.key] = m end

-- Finished runs that have this figure, best first: { { run, value }, ... }.
function ns.Ranking(metric, map)
    local list = {}
    for _, r in ipairs(ns.Runs(map)) do
        local v = Finished(r) and (not metric.fair or metric.fair(r)) and metric.of(r)
        if v and (v > 0 or metric.low) then list[#list + 1] = { run = r, value = v } end
    end
    table.sort(list, function(a, b)
        if a.value ~= b.value then return (a.value > b.value) ~= (metric.low or false) end
        return a.run.id < b.run.id
    end)
    return list
end

-- Some of the runs added up.
function ns.Sum(runs)
    local s = { total = 0, cost = 0, inside = 0, time = 0, casts = 0, kills = 0, bosses = 0, by = {}, rooms = {} }
    for _, r in ipairs(runs) do
        local w = ns.Worth(r)
        s.total, s.cost = s.total + w.total, s.cost + ns.KeyCost(r)
        s.inside, s.time = s.inside + r.inside, s.time + ns.Span(r) + (r.gap or 0)
        s.casts, s.kills, s.bosses = s.casts + r.casts, s.kills + ns.Kills(r), s.bosses + #r.bosses
        for source, copper in pairs(w.by) do s.by[source] = (s.by[source] or 0) + copper end
        for name, room in pairs(r.rooms) do
            local all = s.rooms[name] or { t = 0, v = 0 }
            s.rooms[name], all.t, all.v = all, all.t + room.t, all.v + room.v
        end
    end
    s.rate, s.real = PerHour(s.total - s.cost, s.inside), PerHour(s.total - s.cost, s.time)
    return s
end

-- What a run usually comes to, over these.
function ns.Average(metric, runs)
    if metric.average then return metric.average(ns.Sum(runs)) end
    local sum, n = 0, 0
    for _, r in ipairs(runs) do
        local v = metric.of(r)
        if v then sum, n = sum + v, n + 1 end
    end
    return n > 0 and sum / n or nil
end

function ns.Done(runs)   -- the finished ones
    local done = {}
    for _, r in ipairs(runs) do if Finished(r) then done[#done + 1] = r end end
    return done
end

-- The runs by the day they were started: { { key, start, runs }, ... }, oldest first.
function ns.Days()
    local list = {}
    for _, r in ipairs(ns.Runs()) do
        local key = date("%Y-%m-%d", r.start)
        if not list[1] or list[#list].key ~= key then list[#list + 1] = { key = key, start = r.start, runs = {} } end
        table.insert(list[#list].runs, r)
    end
    return list
end

-- Every boss, chest, mob and item over all runs of the dungeon.
function ns.Collect()
    local data = { runs = ns.Runs(), bosses = {}, chests = {}, mobs = {}, slain = {}, opened = {}, items = {} }
    local function group(set, key)
        if not set[key] then set[key] = { n = 0, c = 0, i = {}, x = {}, runs = {} } end
        return set[key]
    end
    local function found(id, n, r, from)
        local it = data.items[id]
        if not it then
            it = { n = 0, runs = {}, from = {} }
            data.items[id] = it
        end
        it.n, it.last = it.n + n, r
        it.from[from] = (it.from[from] or 0) + n
        local last = it.runs[#it.runs]
        if last and last.run == r then last.n = last.n + n else it.runs[#it.runs + 1] = { run = r, n = n } end
    end
    for _, r in ipairs(data.runs) do
        for _, b in ipairs(r.bosses) do
            local g = group(data.bosses, b.k)
            AddTally(g, b)
            g.runs[#g.runs + 1] = { run = r, t = b.t, v = ns.TallyWorth(b) }
            for id, n in pairs(b.i) do found(id, n, r, ns.BOSS[b.k].name) end
        end
        for field, name in pairs({ chests = ns.ChestName, mobs = ns.MobName, slain = ns.MobName, opened = ns.ItemName }) do
            for key, tally in pairs(r[field] or {}) do
                local g = group(data[field], key)
                AddTally(g, tally)
                g.runs[#g.runs + 1] = { run = r, n = tally.n, v = field == "chests" and ns.WithSacks(tally, r.opened, true) or ns.TallyWorth(tally) }
                for id, n in pairs(tally.i) do found(id, n, r, name(key)) end
            end
        end
    end
    return data
end
