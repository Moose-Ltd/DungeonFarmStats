-- The window's tabs. Each has
--   sorts            names of the orders its list can be in
--   (sorts and empty may be functions, where they depend on the dungeon)
--   all(data)        the card on top of the list, for everything in it together
--   overview(col, data)  fills the right side for that card: what a run usually comes to
--   list(data, sort) the cards: { key, name, note, icon or boss, value, under, weight (its order), dim },
--                    or { head, key, name, value } for a line between them
--   show(col, e, data)   fills the right side for the card picked

local _, ns = ...

local Coins, Short, Clock, Comma, Plural, Grey = ns.Coins, ns.Short, ns.Clock, ns.Comma, ns.Plural, ns.Grey
local TREND = 40            -- newest runs on a chart
local PARTS = 60            -- moments a run is cut into for gold over time
local ROOMS = 5             -- rooms listed at first
local BANDED = 5            -- runs before the range they were in says much

ns.TABS = { "runs", "bosses", "mobs", "loot" }
ns.VIEWS = {}

local metric                -- what the runs are compared by
function ns.CompareBy(key) metric = key end
ns.CompareBy("rate")

------------------------------------------------------------------------
-- Shared pieces
------------------------------------------------------------------------

local function Percent(part, whole) return whole > 0 and math.floor(part / whole * 100 + 0.5) .. "%" or "-" end

-- How often something drops: "12%", or "0.4%" when it is rare.
local function Chance(n, of)
    if of == 0 then return "-" end
    local p = n / of * 100
    return p < 10 and ("%.1f%%"):format(p) or math.floor(p + 0.5) .. "%"
end

local function Number(v) return (v >= 20 or v % 1 == 0) and Comma(v) or ("%.1f"):format(v) end
local function RunName(r) return "Run " .. r.id end
local function ObjectWord(id) return ns.NodeKind(id) and "gathered" or "opened" end
local function Each(copper, n) return n > 0 and Short(copper / n) or "-" end
local function Looted(it) return Comma(it.n) .. " looted" end

-- Small pictures behind a run's name: a key if it opened coffers, then its world buffs.
local function Tags(r)
    local tags = ""
    local function add(icon) tags = tags .. ("|T%d:13:13:0:0:64:64:5:59:5:59|t "):format(icon) end
    if ns.Coffers(r) > 0 then add(ns.ItemIcon(ns.DUNGEON[r.map].coffer.key)) end
    for _, b in ipairs(ns.BUFFS) do if ns.Buffed(r, b.key) then add(b.icon) end end
    return tags ~= "" and "  " .. tags or ""
end

-- The same in words, with how long for a buff that did not last.
local function About(r)
    local about = {}
    if ns.Coffers(r) > 0 then about[1] = Plural(ns.Coffers(r), "coffer") end
    for _, b in ipairs(ns.BUFFS) do
        local sec = ns.BuffTime(r, b.key)
        if sec then about[#about + 1] = (sec == true or sec >= r.inside - 30) and b.name or b.name .. " for " .. Clock(sec) end
    end
    if r.deaths > 0 then about[#about + 1] = "|cffe2664f" .. Plural(r.deaths, "death") .. "|r" end
    return table.concat(about, ", ")
end

local function NewestFirst(list)   -- in place
    for i = 1, math.floor(#list / 2) do list[i], list[#list + 1 - i] = list[#list + 1 - i], list[i] end
    return list
end

local function ByWeight(a, b)
    if a.weight ~= b.weight then return a.weight > b.weight end
    return tostring(a.name) < tostring(b.name)
end

-- Runs side by side by value(run), each bar leading to its run.
local function RunByRun(col, title, runs, value, text, average, low)
    local bars, best = {}, nil
    for i = math.max(1, #runs - TREND + 1), #runs do
        local v = value(runs[i])
        if v then
            local b = { v = v, run = runs[i], text = RunName(runs[i]) .. "   |cffffffff" .. text(v) .. "|r" }
            bars[#bars + 1] = b
            if not best or low and v < best.v or not low and v > best.v then best = b end
        end
    end
    if #bars < 2 then return end
    local head = col:Section(title, average and "Average " .. text(average))
    col:Bars({ bars = bars, best = best.run, average = average, say = head.say })
end

local COLORS = { pocket = { 0.60, 0.53, 0.94 }, boss = { 0.82, 0.56, 0.02 }, chest = { 0, 0.66, 0.53 }, mob = { 0.20, 0.55, 0.93 }, box = { 0.91, 0.40, 0.14 }, gathered = { 0.89, 0.30, 0.55 } }

local function Sources(col, by, runs)   -- in a fixed order and color, gathering as one
    local function each(source) return math.max(0, (by[source] or 0) / runs) end
    local parts = {
        { "Pockets", each("pocket"), COLORS.pocket }, { "Bosses", each("boss"), COLORS.boss }, { "Chests", each("chest"), COLORS.chest }, { "Mobs", each("mob"), COLORS.mob },
        { "Boxes", each("box"), COLORS.box }, { "Gathering", each("ore") + each("herb") + each("skin"), COLORS.gathered },
    }
    local sum = 0
    for _, p in ipairs(parts) do sum = sum + p[2] end
    if sum == 0 then return end
    col:Section("Where the gold comes from", runs > 1 and "An average run" or nil)
    col:Shares(parts, Short)
end

local function Rooms(col, rooms, runs)
    local list, most = {}, 0
    for name, room in pairs(rooms) do
        if room.t >= 5 * runs or room.v > 0 then
            list[#list + 1] = { name = name, t = room.t / runs, v = room.v / runs }
            most = math.max(most, room.t / runs)
        end
    end
    if #list < 2 then return end
    table.sort(list, function(a, b) return a.t > b.t end)
    col:Section("Where the time goes", "Time and gold")
    local shown = col:Limit("rooms", #list, ROOMS)
    for i = 1, shown do
        local room = list[i]
        col:Row(room.name == ns.Shown().name and (ns.Shown().elsewhere or "Elsewhere") or room.name, Short(room.v),
                { mid = Clock(room.t), share = room.t / most, tip = room.t >= 30 and Short(room.v * 3600 / room.t) .. " an hour here." or nil })
    end
    col:More("rooms", #list, shown)
end

-- A loot table: everything that dropped, with how often, then what is known to drop besides.
local function LootTable(col, title, known, tally, key)
    local rows, got, listed = {}, 0, {}
    for _, it in ipairs(ns.ItemList(tally.i)) do
        listed[it.id], got = true, got + 1
        local drops = ns.Drops(tally, it.id)
        rows[#rows + 1] = { id = it.id, note = ("%s of %s"):format(Comma(drops), Comma(tally.n)), value = Chance(drops, tally.n) }
    end
    for _, id in ipairs(known or {}) do
        if not listed[id] then rows[#rows + 1] = { id = id, note = "Not seen yet", dim = true } end
    end
    col:Section(title, known and #rows > 0 and ("%d of %d found"):format(got, #rows) or nil)
    if #rows == 0 then return col:Note("Nothing yet.") end
    col:Items(key, rows)
end

local function ShowItems(col, title, value, key, list)
    if #list == 0 then return end
    local rows = {}
    for i, it in ipairs(list) do rows[i] = { id = it.id, note = Looted(it), value = it.value > 0 and Coins(it.value) or "" } end
    col:Section(title, value)
    col:Items(key, rows)
end

-- What the right side says while there is nothing to list.
function ns.Welcome(col)
    col:Picture()
    col:Note("Inside " .. ns.Shown().name .. ", press Start on the panel.")
    col:Note("Press Finish when you are done, or just log out.")
end

------------------------------------------------------------------------
-- Runs
------------------------------------------------------------------------

local function Marks(runs, span)   -- when each boss died: in one run, or usually and by at least half of them
    local marks = {}
    for _, boss in ipairs(ns.Shown().bosses) do
        local sum, n = 0, 0
        for _, r in ipairs(runs) do
            local t = ns.KillTime(r, boss.key)
            if t then sum, n = sum + t / r.inside, n + 1 end
        end
        if n > 0 and n * 2 >= #runs then marks[#marks + 1] = { t = sum / n * span, boss = boss } end
    end
    return marks
end

local function ReadOut(sec, gold, lead, boss)
    return (boss and boss.short .. "   " or "") .. Clock(sec) .. "   |cffffffff" .. Short(gold) .. "|r" .. (lead and "   " .. lead or "")
end

-- One run's gold over time, against the best one's.
local function GoldOverTime(col, r, best)
    if r.inside < 60 then return end
    local ghost = best ~= r and best or nil
    local span = math.max(r.inside, ghost and ghost.inside or 0)
    local head = col:Section("Gold over time", ghost and "Pale line: your best run" or nil)
    col:Curve({
        line = ns.Flow(r, PARTS, r.inside), reach = r.inside / span, span = span,
        ghost = ghost and ns.Flow(ghost, PARTS, ghost.inside), ghostReach = ghost and ghost.inside / span,
        marks = Marks({ r }, r.inside), say = head.say,
        read = function(sec, gold, other, boss) return ReadOut(sec, gold, other and ns.Lead(gold - other), boss) end,
    })
end

-- An average run's, with the range most of them were in.
local function AverageRun(col, runs)
    local a = ns.AverageFlow(runs, PARTS)
    local banded = a.n >= BANDED
    local head = col:Section("An average run", banded and "Shaded: 8 in 10 runs" or nil)
    col:Curve({
        line = a.mean, span = a.span, low = banded and a.low or nil, high = banded and a.high or nil,
        marks = Marks(runs, a.span), say = head.say,
        read = function(sec, gold, _, boss) return ReadOut(sec, gold, nil, boss) end,
    })
end

-- What some runs come to: all of them, or a day's.
local function Overview(col, title, runs)
    local all, done = ns.Sum(runs), ns.Done(runs)
    col:Banner({ title = title, sub = Plural(#runs, "run") .. ", " .. ns.Duration(all.inside) .. " inside", value = Coins(all.total, 8), under = "looted" })
    if #done == 0 then return col:Note("Averages start with your first finished run of 5 minutes.") end

    local among, figures = {}, {}
    for _, r in ipairs(done) do among[r] = true end
    for i, key in ipairs({ "rate", "real", "total", "time" }) do
        local m, best = ns.METRIC[key], nil
        for _, e in ipairs(ns.Ranking(m)) do
            if not best and among[e.run] then best = e.value end
        end
        local average = ns.Average(m, done)
        figures[i] = { m.short, average and ns.Figure(m, average), best and "best " .. ns.Figure(m, best), m.tip, function()
            ns.CompareBy(key)
            ns.Redraw(true)
        end, key == metric }
    end
    col:Figures(figures)
    local m = ns.METRIC[metric]
    RunByRun(col, m.name, done, m.of, function(v) return ns.Figure(m, v) end, ns.Average(m, done), m.low)
    AverageRun(col, done)
    local s = ns.Sum(done)
    Sources(col, s.by, #done)
    Rooms(col, s.rooms, #done)
end

local function CofferRow(col, r)
    local n = ns.Coffers(r)
    if n == 0 then return end
    local got, cost = ns.CofferWorth(r), ns.KeyCost(r)
    col:Section("Relic Coffers", cost > 0 and "Less what the keys cost" or nil)
    col:Row(Plural(n, "coffer") .. " opened", Coins(got - cost), cost > 0 and { mid = Coins(got) .. " in them" } or { tip = "Set what a key costs you with /farm key 40s to see what is left over." })
end

local function ShowRun(col, r)
    local w, rate = ns.Worth(r), ns.Rate(r)
    local top = ns.Ranking(ns.METRIC.rate)[1]
    local best = top and top.run
    local about = About(r)
    local when = r.open and (ns.Inside() and "|cff5fd35fRecording|r" or "|cffffa83cPaused, you are outside|r") or ns.When(r.start)
    col:Banner({ title = RunName(r) .. (r == best and "  |cffffffffbest|r" or ""), sub = when .. (about ~= "" and ", " .. about or ""),
                 value = Coins(w.total, 8), under = rate and Short(rate) .. " an hour" or nil })

    local function figure(name, key)   -- against the usual; a click compares all runs by it
        local m = ns.METRIC[key]
        local v = m.of(r)
        v = v and v > 0 and v or nil
        return { name, v and ns.Figure(m, v), v and not r.open and ns.Compare(v, (ns.Usual(m.of, r)), m.low) or nil, m.tip, function()
            ns.CompareBy(key)
            ns.Go("runs")
        end }
    end
    col:Figures({
        figure("Time", "time"),
        ns.ByPocket(r.map) and figure("Pockets", "pockets") or figure("Kills", "kills"),
        figure("From bosses", "spoils"),
        figure("Break before", "gap"),
    })
    GoldOverTime(col, r, best)
    if #r.bosses > 0 then
        col:Section("Bosses", "Time, against your usual")
        for _, b in ipairs(r.bosses) do
            local _, usual = ns.Splits(b.k, r)
            col:Split({ boss = ns.BOSS[b.k], time = Clock(b.t), sub = usual and ns.Ahead(b.t - usual), worth = ns.TallyWorth(b), items = ns.ItemList(b.i) })
        end
    end
    CofferRow(col, r)
    Sources(col, w.by, 1)
    Rooms(col, r.rooms, 1)
    local items = ns.ItemList(w.all)
    ShowItems(col, "Loot", Plural(#items, "kind"), "loot", items)
end

ns.VIEWS.runs = {
    tab = "Runs", sorts = { "newest first", "best per hour", "most gold", "fastest" }, empty = "No runs here yet.",
    all = function(data)
        local done = ns.Done(data.runs)
        local rate = ns.Average(ns.METRIC.rate, #done > 0 and done or data.runs)
        return { name = "All runs", note = Plural(#data.runs, "run"), icon = ns.Shown().icon, value = rate and Short(rate), under = rate and "an hour" }
    end,
    overview = function(col, data) Overview(col, "All runs", data.runs) end,
    list = function(data, sort)
        local best = ns.Ranking(ns.METRIC.rate)[1]
        local function card(r)
            local w, rate, find = ns.Worth(r), ns.Rate(r), ns.BestFind(r)
            return {
                key = r, name = RunName(r) .. (r.open and "  |cff5fd35fnow|r" or best and best.run == r and "  |cffffd100best|r" or "") .. Tags(r),
                note = (sort == 1 and date("%H:%M", r.start) or ns.When(r.start)) .. ", " .. Clock(r.inside), icon = find and ns.ItemIcon(find) or 134240,
                value = Coins(w.total), under = rate and Short(rate) .. " an hour",
                weight = sort == 2 and (rate or 0) or sort == 3 and w.total or -r.inside, about = About(r),
            }
        end
        local list = {}
        if sort > 1 then
            for _, r in ipairs(data.runs) do list[#list + 1] = card(r) end
            table.sort(list, ByWeight)
            return list
        end
        for _, day in ipairs(NewestFirst(ns.Days())) do
            local rate = ns.Sum(day.runs).rate
            list[#list + 1] = { head = true, key = day.key, day = day, name = ns.DayName(day.start), value = Plural(#day.runs, "run") .. (rate and ", " .. Short(rate) .. " an hour" or "") }
            for i = #day.runs, 1, -1 do list[#list + 1] = card(day.runs[i]) end
        end
        return list
    end,
    show = function(col, e)
        if e.head then Overview(col, ns.DayName(e.day.start), e.day.runs) else ShowRun(col, e.key) end
    end,
}

------------------------------------------------------------------------
-- Bosses and chests
------------------------------------------------------------------------

local EMPTY = { n = 0, c = 0, i = {}, runs = {} }

-- What something brought in, run by run.
local function GoldByRun(col, g)
    local of, runs, sum = {}, {}, 0
    for _, k in ipairs(g.runs) do
        if not of[k.run] then of[k.run], runs[#runs + 1] = 0, k.run end
        of[k.run], sum = of[k.run] + k.v, sum + k.v
    end
    RunByRun(col, "Gold, run by run", runs, function(r) return of[r] end, Short, #runs > 0 and sum / #runs or nil)
end

local function ShowBoss(col, boss, data)
    local g = data.bosses[boss.key] or EMPTY
    local worth, best, usual = ns.TallyWorth(g), ns.Splits(boss.key)
    local killed = g.n > 0
    col:Banner({ boss = boss, title = boss.name, sub = killed and "Killed " .. Plural(g.n, "time") or boss.rare and "Rare, not killed yet" or "Not killed yet",
                 value = killed and Coins(worth, 8) or nil, under = killed and "looted" or nil })
    if killed then
        col:Figures({
            { "A kill", Each(worth, g.n) },
            { "Killed in", Percent(g.n, #data.runs), "of runs" },
            { "Usually at", usual and Clock(usual), nil, "Time into the run." },
            { "Fastest", Clock(best), nil, "Time into the run." },
        })
    end
    LootTable(col, "Loot table", boss.loot, g, boss.key)
    GoldByRun(col, g)
end

local function ShowChest(col, id, data)
    local g = data.chests[id] or EMPTY
    local worth, full = ns.WithSacks(g, data.opened, true), ns.WithSacks(g, data.opened)
    local coffer, price = ns.Shown().coffer, ns.db.keyPrice
    local word = ObjectWord(id)
    col:Banner({ title = ns.ChestName(id), sub = Comma(g.n) .. " " .. word, value = Coins(worth, 8), under = "looted" })
    local figures = {
        { "One gives", Each(full, g.n), nil, "With what was in the sacks from it." },
        { "A run", #data.runs > 0 and Number(g.n / #data.runs), word },
    }
    if coffer and id == coffer.object then
        figures[3] = { "A key costs", price and Short(price), not price and "not set" or nil, "Set it with /farm key 40s." }
        if price then figures[4] = { "Left over", Each(full - price * g.n, g.n), "each" } end
    end
    col:Figures(figures)
    LootTable(col, "Loot table", ns.CHESTS[id] and ns.CHESTS[id].loot, g, id)
    GoldByRun(col, g)
end

ns.VIEWS.bosses = {
    tab = "Bosses", sorts = { "in the order you kill them", "most gold", "most kills" }, empty = "",
    all = function(data)
        local s, n = ns.Sum(data.runs), #data.runs
        return { name = "All bosses", note = Plural(s.bosses, "kill"), icon = 133730, value = n > 0 and Each(s.by.boss or 0, n), under = n > 0 and "a run" }
    end,
    overview = function(col, data)
        local s, n = ns.Sum(data.runs), #data.runs
        local gold, finds, route = s.by.boss or 0, 0, {}
        for key, g in pairs(data.bosses) do
            local best, usual = ns.Splits(key)
            for id in pairs(g.i) do if ns.Quality(id) >= 3 then finds = finds + ns.Drops(g, id) end end
            route[#route + 1] = { boss = ns.BOSS[key], at = usual or best, time = Clock(usual or best), sub = Grey("best " .. Clock(best)), worth = ns.TallyWorth(g) / g.n, items = ns.ItemList(g.i) }
        end
        col:Banner({ title = "All bosses", sub = Plural(s.bosses, "kill") .. " in " .. Plural(n, "run"), value = Coins(gold, 8), under = "looted" })
        if #route == 0 then return col:Note("No boss killed yet.") end
        col:Figures({
            { "A run", Each(gold, n) },
            { "A kill", Each(gold, s.bosses) },
            { "Of your gold", Percent(gold, s.total) },
            { "Blue drops", Number(finds / n), "a run" },
        })
        local done, m = ns.Done(data.runs), ns.METRIC.spoils
        RunByRun(col, m.name, done, m.of, Short, ns.Average(m, done))
        table.sort(route, function(a, b) return a.at < b.at end)
        col:Section("A usual run", "Gold a kill, and when")
        for _, b in ipairs(route) do col:Split(b) end
    end,
    list = function(data, sort)
        local list, chests, missing = {}, {}, {}
        for _, boss in ipairs(ns.Shown().bosses) do
            local g = data.bosses[boss.key]
            if g then
                local worth, best, usual = ns.TallyWorth(g), ns.Splits(boss.key)
                list[#list + 1] = { key = boss.key, boss = boss, name = boss.name, note = Plural(g.n, "kill"), value = Coins(worth), under = Each(worth, g.n) .. " each", weight = sort == 1 and -(usual or best) or sort == 2 and worth or g.n }
            else
                missing[#missing + 1] = { key = boss.key, boss = boss, name = boss.name, note = boss.rare and "Rare, not killed yet" or "Not killed yet", dim = true }
            end
        end
        for id, g in pairs(data.chests) do
            local worth = ns.WithSacks(g, data.opened, true)
            chests[#chests + 1] = { key = id, name = ns.ChestName(id), icon = ns.NodeKind(id) and next(g.i) and ns.ItemIcon(ns.ItemList(g.i)[1].id) or 132594, note = Comma(g.n) .. " " .. ObjectWord(id),
                                    value = Coins(worth), under = Each(worth, g.n) .. " each", weight = sort == 3 and g.n or worth }
        end
        table.sort(list, ByWeight)
        table.sort(chests, ByWeight)
        for _, e in ipairs(chests) do list[#list + 1] = e end
        if sort > 1 then table.sort(list, ByWeight) end
        for _, e in ipairs(missing) do list[#list + 1] = e end
        return list
    end,
    show = function(col, e, data)
        if e.boss then ShowBoss(col, e.boss, data) else ShowChest(col, e.key, data) end
    end,
}

------------------------------------------------------------------------
-- Mobs: whose pockets pay, or whose corpses where you go to kill
------------------------------------------------------------------------

local MOBS = {
    [true] = { field = "mobs", all = "All pockets", many = "pockets", did = "picked", unit = "pocket", icon = 133644, loot = "In the pockets", metric = "purse",
               sorts = { "most gold", "best pocket", "most picked" }, empty = "Every mob you pickpocket shows up here." },
    [false] = { field = "slain", all = "All mobs", many = "mobs", did = "looted", unit = "corpse", icon = 132349, loot = "On the corpses", metric = "corpses",
                sorts = { "most gold", "best corpse", "most looted" }, empty = "Every mob you loot shows up here." },
}
local function Mobs() return MOBS[ns.ByPocket()] end

local function Together(set)   -- several tallies as one
    local all = { n = 0, c = 0, i = {}, x = {} }
    for _, g in pairs(set) do
        all.n, all.c = all.n + g.n, all.c + g.c
        for id, n in pairs(g.i) do all.i[id] = (all.i[id] or 0) + n end
        for id, n in pairs(g.x) do all.x[id] = (all.x[id] or 0) + n end
    end
    return all
end

ns.VIEWS.mobs = {
    tab = "Mobs", sorts = function() return Mobs().sorts end, empty = function() return Mobs().empty end,
    all = function(data)
        local m, n = Mobs(), #data.runs
        local g = Together(data[m.field])
        return { name = m.all, note = Comma(g.n) .. " " .. m.did, icon = m.icon, value = n > 0 and Each(ns.TallyWorth(g), n), under = n > 0 and "a run" }
    end,
    overview = function(col, data)
        local m, n = Mobs(), #data.runs
        local g, s = Together(data[m.field]), ns.Sum(data.runs)
        local gold = ns.TallyWorth(g)
        col:Banner({ title = m.all, sub = Comma(g.n) .. " " .. m.did .. " in " .. Plural(n, "run"), value = Coins(gold, 8), under = "looted" })
        if g.n == 0 then return col:Note(Mobs().empty) end
        local pockets = ns.ByPocket()
        col:Figures({
            { "A run", Each(gold, n) },
            { "A " .. m.unit, Each(gold, g.n) },
            { pockets and "Pockets" or "Kills", Number((pockets and g.n or s.kills) / n), "a run" },
            pockets and { "Missed", Percent(math.max(0, s.casts - g.n), s.casts), "of your tries", "Tries that were resisted or found an empty pocket." } or { "Of your gold", Percent(gold, s.total) },
        })
        local done, by = ns.Done(data.runs), ns.METRIC[m.metric]
        RunByRun(col, by.name, done, by.of, Short, ns.Average(by, done))
        LootTable(col, m.loot, nil, g, "mobs")
    end,
    list = function(data, sort)
        local list, m = {}, Mobs()
        for id, g in pairs(data[m.field]) do
            local worth, find = ns.TallyWorth(g), ns.ItemList(g.i)[1]
            list[#list + 1] = { key = id, name = ns.MobName(id), icon = find and ns.ItemIcon(find.id) or m.icon,
                                note = Comma(g.n) .. " " .. m.did, value = Coins(worth), under = Each(worth, g.n) .. " each",
                                weight = sort == 1 and worth or sort == 2 and worth / math.max(1, g.n) or g.n }
        end
        table.sort(list, ByWeight)
        return list
    end,
    show = function(col, e, data)
        local m = Mobs()
        local g, all = data[m.field][e.key], Together(data[m.field])
        local worth, slain = ns.TallyWorth(g), ns.ByPocket() and data.slain[e.key]
        col:Banner({ title = e.name, sub = Comma(g.n) .. " " .. m.did, value = Coins(worth, 8), under = "looted" })
        col:Figures({
            { "A " .. m.unit, Each(worth, g.n), g.n > 0 and ns.Compare(worth / g.n, ns.TallyWorth(all) / all.n), "Against your average " .. m.unit .. " here." },
            { "A run", Number(g.n / math.max(1, #data.runs)), m.did },
            { "Coin", Each(g.c, g.n), "a " .. m.unit },
            { "Of the gold", Percent(worth, ns.TallyWorth(all)), "from " .. m.many },
        })
        LootTable(col, m.loot, nil, g, e.key)
        if slain then LootTable(col, "On the corpses", nil, slain, "slain" .. e.key) end
        GoldByRun(col, g)
    end,
}

------------------------------------------------------------------------
-- Loot
------------------------------------------------------------------------

local function Finest(a, b)
    if a.q ~= b.q then return a.q > b.q end
    if a.price ~= b.price then return a.price > b.price end
    return a.id < b.id
end

ns.VIEWS.loot = {
    tab = "Loot", sorts = { "most valuable", "rarest", "most looted", "latest" }, empty = "Everything you loot shows up here.",
    all = function(data)
        local n, kinds = 0, 0
        for _, it in pairs(data.items) do n, kinds = n + it.n, kinds + 1 end
        local runs = #data.runs
        return { name = "All loot", note = Plural(kinds, "kind"), icon = 133639, value = runs > 0 and Number(math.floor(n / runs + 0.5)), under = runs > 0 and "items a run" }
    end,
    overview = function(col, data)
        local n, kinds, gold, coin, good = 0, 0, 0, 0, 0
        local finest, by, runs = {}, {}, math.max(1, #data.runs)
        for id, it in pairs(data.items) do
            local q, price = ns.Quality(id), ns.Price(id) or 0
            n, kinds, gold, by[q] = n + it.n, kinds + 1, gold + price * it.n, (by[q] or 0) + price * it.n
            if q >= 2 then finest[#finest + 1] = { id = id, n = it.n, q = q, price = price, value = price * it.n } end
            if q >= 3 then good = good + it.n end
        end
        for _, r in ipairs(data.runs) do coin = coin + ns.Worth(r).coin end
        col:Banner({ title = "All loot", sub = Plural(n, "item") .. ", " .. Plural(kinds, "kind"), value = Coins(gold, 8), under = "at vendor prices" })
        if n == 0 then return col:Note("Nothing looted yet.") end
        col:Figures({
            { "Items", Number(math.floor(n / runs + 0.5)), "a run" },
            { "Worth", Each(gold, runs), "a run" },
            { "Coin", Each(coin, runs), "a run" },
            { "Blue or better", Number(good / runs), "a run" },
        })
        local parts = {}
        for q = 0, 5 do
            local c = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
            if c then parts[#parts + 1] = { _G["ITEM_QUALITY" .. q .. "_DESC"] or "Quality " .. q, (by[q] or 0) / runs, { c.r * 0.85, c.g * 0.85, c.b * 0.85 } } end
        end
        col:Section("Worth by quality", "An average run")
        col:Shares(parts, Short)
        table.sort(finest, Finest)
        ShowItems(col, "Finest finds", nil, "finest", finest)
    end,
    list = function(data, sort)
        local list = {}
        for id, it in pairs(data.items) do
            local price = ns.Price(id) or 0
            list[#list + 1] = { key = id, item = id, name = ns.ItemName(id), icon = ns.ItemIcon(id), note = Looted(it),
                                value = price > 0 and Coins(price * it.n), under = price > 0 and it.n > 1 and Coins(price) .. " each",
                                weight = sort == 2 and ns.Quality(id) * 1e9 + price or sort == 3 and it.n or sort == 4 and it.last.id or price * it.n }
        end
        table.sort(list, ByWeight)
        return list
    end,
    show = function(col, e, data)
        local it, price, opened = data.items[e.key], ns.Price(e.key) or 0, data.opened[e.key]
        col:Banner({ title = e.name, sub = Looted(it), value = price > 0 and Coins(price * it.n, 8) or nil, under = price > 0 and "at vendor price" or nil })
        col:Figures({
            opened and { "One held", Each(ns.TallyWorth(opened), opened.n), Comma(opened.n) .. " opened" } or { "One sells for", price > 0 and Coins(price) },
            { "A run", Number(it.n / math.max(1, #data.runs)) },
            { "Found in", Percent(#it.runs, #data.runs), "of runs" },
            { "Last", RunName(it.last), ns.DayName(it.last.start), nil, { "runs", it.last } },
        })
        if opened then LootTable(col, "What was in it", nil, opened, e.key) end
        local from = {}
        for name, n in pairs(it.from) do from[#from + 1] = { name = name, n = n } end
        table.sort(from, function(a, b)
            if a.n ~= b.n then return a.n > b.n end
            return a.name < b.name
        end)
        col:Section("Dropped by")
        local shown = col:Limit("from", #from, 8)
        for i = 1, shown do col:Row(from[i].name, Comma(from[i].n), { mid = Percent(from[i].n, it.n), share = from[i].n / from[1].n }) end
        col:More("from", #from, shown)
    end,
}
