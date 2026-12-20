-- Development only, not in the released addon: takes over the runs kept by Dark
-- Iron Ledger, which this grew out of. Enable both once; the ledger's own data is
-- only read. Runs already here, or deleted here, are left alone.

local _, ns = ...

local BRD = 230

local function Copy(t)
    if type(t) ~= "table" then return t end
    local c = {}
    for k, v in pairs(t) do c[k] = Copy(v) end
    return c
end

function ns.Import(db)
    local old = DarkIronLedgerDB
    if type(old) ~= "table" or type(old.runs) ~= "table" then return end
    db.imported = db.imported or {}
    local farm, added = ns.Farm(BRD), 0

    local function known(r)
        if r.open or not r.left or db.imported[r.start] then return true end
        for _, mine in ipairs(farm.runs) do   -- recorded by both at once
            if r.start < (mine.left or math.huge) and r.left > mine.start then return true end
        end
        return false
    end
    for _, r in ipairs(old.runs) do
        if not known(r) then
            local c = Copy(r)
            c.map, c.session = BRD, nil
            table.insert(farm.runs, c)
            db.imported[r.start], added = true, added + 1
        end
    end
    if added == 0 then return end

    table.sort(farm.runs, function(a, b) return a.start < b.start end)
    local taken, clash = {}, false
    for _, r in ipairs(farm.runs) do clash, taken[r.id] = clash or taken[r.id], true end
    if clash then
        for i, r in ipairs(farm.runs) do r.id = i end
    end
    farm.ended = nil
    for id, item in pairs(old.items or {}) do db.items[id] = db.items[id] or Copy(item) end
    if #db.visits == 0 then
        for _, v in ipairs(old.visits or {}) do
            local c = Copy(v)
            c.left = c.left or c.start
            table.insert(db.visits, c)
        end
    end
    db.keyPrice = db.keyPrice or old.keyPrice
    db.windowPos = db.windowPos or Copy(old.windowPos)
    if not next(db.hud) then db.hud = Copy(old.hud or {}) end
    C_Timer.After(5, function() print("|cffff8033Dungeon Farm Stats:|r " .. added .. " runs taken over from Dark Iron Ledger. You can switch that one off now.") end)
end
