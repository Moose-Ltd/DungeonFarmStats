-- The panel on screen while farming, the record toast, the chat messages about
-- runs and the hourly cap, and /farm.

local _, ns = ...

local WIDTH, HEADER, LINE = 232, 42, 17
local BUTTON, GAP = 22, 4   -- button height, and the space between buttons
local LINE_H, PARTS = 40, 40  -- gold so far as a line: how high, and in how many parts
local TOAST_TIME, FADE = 8, 0.5
local NEW_BESTS = 3         -- finished runs before a new best is worth a toast
local GREEN, ORANGE, RED = "|cff5fd35f", "|cffffa83c", "|cffe2664f"

local Text, Art, Coins, Clock = ns.Text, ns.Art, ns.Coins, ns.Clock

local function Say(text) print("|cffff8033Dungeon Farm Stats:|r " .. text) end

------------------------------------------------------------------------
-- The panel. It shows the run being recorded, or else a Start button.
------------------------------------------------------------------------

local hud

StaticPopupDialogs["DUNGEONFARMSTATS_LOSE"] = {
    text = "%s", button1 = YES, button2 = NO,
    OnAccept = function(_, go) go() end,
    timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}

-- Does `go` to the run that is going, asking first once it has counted anything.
local function Lose(question, go)
    local r = ns.Run()
    if not r then return end
    if not r.n and not r.bosses[1] then return go() end
    StaticPopup_Show("DUNGEONFARMSTATS_LOSE", question:format(ns.RunTitle(r), Clock(r.inside), Coins(ns.Worth(r).total)), nil, function()
        if ns.Run() == r then go() end
    end)
end

local FINISH = { text = "Finish", tip = "Ends the run and saves it. Logging out does the same.", click = function() ns.FinishRun() end }
local RESTART = { text = "Restart", tip = "Throws away what this run has counted and starts it again from zero.", click = function() Lose("Restart %s from zero? What it has counted so far is lost: %s, %s.", ns.RestartRun) end }
local DISCARD = { text = "Discard", tip = "Throws this run away. It is not saved.", click = function() Lose("Throw away %s? What it has counted is lost: %s, %s.", ns.DiscardRun) end }
local CONTINUE = { text = "Continue run %d", tip = "Goes on with this run, for when you lost your connection or ended it by mistake. The time since is not counted.", click = function() ns.ContinueRun() end }
local DELETE = { text = "Delete run %d", tip = "Deletes this run for good.", click = function()
    local r = ns.Ended()
    if r then StaticPopup_Show("DUNGEONFARMSTATS_DELETE", ns.RunTitle(r), nil, r) end
end }

local function Button(parent)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetScript("OnClick", function(self)
        ns.Sound("IG_MAINMENU_OPTION_CHECKBOX_ON")
        GameTooltip:Hide()
        self.does.click()
    end)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:SetText(self:GetText(), 1, 1, 1)
        GameTooltip:AddLine(self.does.tip, 1, 0.82, 0, true)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return b
end

local function BuildHud()
    local f = CreateFrame("Frame", "DungeonFarmStatsHud", UIParent)
    hud = f
    f:SetSize(WIDTH, 120)
    f:SetFrameStrata("MEDIUM")
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    local function place()   -- by its top, so that it grows downwards
        f:ClearAllPoints()
        f:SetPoint("TOPLEFT", UIParent, "TOPLEFT", ns.db.hud.x or 30, ns.db.hud.y or -240)
    end
    place()
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        ns.db.hud.x, ns.db.hud.y = self:GetLeft(), self:GetTop() - UIParent:GetHeight()
        place()
    end)

    local back = Art(f, "BACKGROUND", "common-dropdown-bg")
    back:SetPoint("TOPLEFT", -6, 5)
    back:SetPoint("BOTTOMRIGHT", 6, -9)
    local top = CreateFrame("Button", nil, f)
    top:SetPoint("TOPLEFT", 5, -4)
    top:SetPoint("TOPRIGHT", -5, -4)
    top:SetHeight(HEADER)
    f.setDungeon = ns.Banner(top, 145)
    local line = top:CreateTexture(nil, "ARTWORK")
    line:SetPoint("BOTTOMLEFT")
    line:SetPoint("BOTTOMRIGHT")
    line:SetHeight(1)
    line:SetColorTexture(1, 0.74, 0.22, 0.5)
    f.title = Text(top, "GameFontNormal")
    f.title:SetPoint("TOPLEFT", 9, -8)
    f.sub = Text(top, "GameFontHighlightSmall")
    f.sub:SetPoint("BOTTOMLEFT", 9, 7)
    f.sub:SetTextColor(0.92, 0.86, 0.76)
    f.clock = Text(top, "GameFontHighlightHuge", "RIGHT")
    f.clock:SetPoint("RIGHT", -9, 0)
    top:SetScript("OnClick", function() ns.Toggle() end)
    top:RegisterForDrag("LeftButton")
    top:SetScript("OnDragStart", function() f:StartMoving() end)
    top:SetScript("OnDragStop", function() f:GetScript("OnDragStop")(f) end)
    top:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:SetText("Dungeon Farm Stats", 1, 1, 1)
        GameTooltip:AddLine("Click to open your runs, drag to move. /farm hud hides this.", 1, 0.82, 0, true)
        GameTooltip:Show()
    end)
    top:SetScript("OnLeave", function() GameTooltip:Hide() end)

    f.start = Button(f)
    f.start:SetSize(WIDTH - 16, 30)
    f.start:SetPoint("TOPLEFT", 8, -(HEADER + 11))
    f.start.does = { tip = "Starts the clock. Everything you loot from here on counts for this run, until you finish it or log out.", click = function() ns.StartRun() end }
    f.about = Text(f, "GameFontDisableSmall")   -- over the figures, when they are not of a run being recorded
    f.rule = f:CreateTexture(nil, "ARTWORK")
    f.rule:SetHeight(1)
    f.rule:SetColorTexture(1, 0.74, 0.22, 0.25)

    f.curve = ns.NewCurve(f, WIDTH - 24, LINE_H)

    f.cells = {}
    for i = 1, 4 do f.cells[i] = { name = Text(f, "GameFontNormalSmall"), value = Text(f, "GameFontHighlightMed2") } end
    f.lines, f.buttons = {}, {}
    for i = 1, 3 do f.buttons[i] = Button(f) end
    f.doors = ns.Doors(f, 18)
    f.cap = CreateFrame("Button", nil, f)
    f.cap:SetSize(WIDTH - 16, 22)
    f.cap:SetScript("OnEnter", ns.LockoutTip)
    f.cap:SetScript("OnLeave", function() GameTooltip:Hide() end)
    f.left = Text(f, "GameFontHighlightSmall", "RIGHT")
end

-- Each of these draws one part of the panel from `y` down and returns where the next starts.

local function DrawCells(y, figures)
    for i, cell in ipairs(hud.cells) do
        local f = figures and figures[i]
        cell.name:SetShown(f ~= nil)
        cell.value:SetShown(f ~= nil)
        if f then
            local x, down = i % 2 == 1 and 12 or 122, y + math.floor((i - 1) / 2) * 33
            cell.name:SetPoint("TOPLEFT", x, -down)
            cell.name:SetText(f[1])
            cell.value:SetPoint("TOPLEFT", x, -down - 12)
            cell.value:SetText(f[2])
        end
    end
    return figures and y + 71 or y
end

local function DrawLines(y, rows)
    for i = 1, math.max(#rows, #hud.lines) do
        local l, row = hud.lines[i], rows[i]
        if not l then
            l = { left = Text(hud, "GameFontHighlightSmall"), mid = Text(hud, "GameFontHighlightSmall", "RIGHT"), right = Text(hud, "GameFontHighlightSmall", "RIGHT") }
            l.left:SetWidth(134)
            hud.lines[i] = l
        end
        for _, part in pairs(l) do part:SetShown(row ~= nil) end
        if row then
            local c = row.color
            l.left:SetPoint("TOPLEFT", 12, -y)
            l.left:SetText(row[1])
            l.left:SetTextColor(c and c.r or 1, c and c.g or 1, c and c.b or 1)
            l.mid:SetPoint("TOPRIGHT", -62, -y)
            l.mid:SetText(row[2])
            l.right:SetPoint("TOPRIGHT", -12, -y)
            l.right:SetText(row[3])
            y = y + LINE
        end
    end
    return y
end

local function DrawDoors(y, lock)
    hud.cap:SetPoint("TOPLEFT", 8, -y)
    hud.doors:SetPoint("TOPLEFT", 10, -y - 1)
    hud.doors:Set(lock)
    hud.left:SetPoint("TOPRIGHT", -12, -y - 5)
    hud.left:SetText(lock.wait > 0 and RED .. "next in " .. Clock(lock.wait) .. "|r"
        or lock.free == 1 and ORANGE .. "1 instance left|r" or lock.free .. " instances left")
    return y + 26
end

local function DrawButtons(y, does, id)
    local width = (WIDTH - 16 - GAP * (#does - 1)) / math.max(1, #does)
    for i, b in ipairs(hud.buttons) do
        b.does = does[i]
        b:SetShown(does[i] ~= nil)
        if does[i] then
            b:SetSize(width, BUTTON)
            b:SetText(does[i].text:format(id))
            b:SetPoint("TOPLEFT", 8 + (i - 1) * (width + GAP), -y)
        end
    end
    return #does > 0 and y + BUTTON + 6 or y
end

local function Figures(r, first)
    local rate = ns.Rate(r)
    return { first or { "Gold", Coins(ns.Worth(r).total) }, first and { "Gold", Coins(ns.Worth(r).total) } or { "Per hour", rate and ns.Short(rate) or "-" },
             ns.ByPocket(r.map) and { "Pockets", ns.Comma(ns.Count(r, "pocket")) } or { "Kills", ns.Comma(ns.Kills(r)) }, { "Bosses", ns.Comma(#r.bosses) } }
end

local usual, usualOf = nil, nil         -- an average run, and the runs it was made from

-- Gold so far, over what it usually is by then.
local function DrawLine(y, r)
    local done = ns.Done(ns.Runs(r.map))
    if usualOf ~= r.map .. ":" .. #done then usual, usualOf = ns.AverageFlow(done, PARTS), r.map .. ":" .. #done end
    local shown = r.inside >= 60
    hud.curve:SetShown(shown)
    if not shown then return y end
    local span = math.max(r.inside, usual.span)
    hud.curve:SetPoint("TOPLEFT", 12, -y)
    ns.DrawCurve(hud.curve, { line = ns.Flow(r, PARTS, r.inside), reach = r.inside / span, ghost = usual.n > 0 and usual.mean or nil, ghostReach = usual.span / span })
    return y + LINE_H + 8
end

local function DrawRun(r, lock)
    local paused = not ns.Inside() and not UnitIsDeadOrGhost("player")
    hud.title:SetText(ns.RunTitle(r))
    hud.sub:SetText(paused and ORANGE .. "Paused, you are outside|r" or GREEN .. "Recording|r")
    hud.clock:SetText(paused and ns.Grey(Clock(r.inside)) or Clock(r.inside))

    local rows = {}
    local pace = ns.Pace(r)
    if pace then rows[1] = { pace >= 0 and "Ahead of your usual" or "Behind your usual", "", (pace >= 0 and GREEN or RED) .. ns.Short(math.abs(pace)) .. "|r" } end
    local b = r.bosses[#r.bosses]
    if b then
        local _, usual = ns.Splits(b.k, r)
        rows[#rows + 1] = { ns.BOSS[b.k].short, Clock(b.t), usual and ns.Ahead(b.t - usual) or "" }
    end
    local y = DrawLine(DrawCells(HEADER + 11, Figures(r)), r)
    return DrawButtons(DrawDoors(DrawLines(y, rows) + 4, lock), { FINISH, RESTART, DISCARD }, r.id)
end

local function DrawReady(lock, here)
    hud.curve:Hide()
    hud.title:SetText(here.name)
    hud.sub:SetText(ns.Missing() and ORANGE .. "This loot is not being counted!|r" or "No run going")
    hud.clock:SetText("")
    hud.start:SetText("Start run " .. ns.NextID(here.map))
    local y, last = HEADER + 49, ns.Ended()
    if last then
        hud.rule:SetPoint("TOPLEFT", 12, -y)
        hud.rule:SetPoint("TOPRIGHT", -12, -y)
        hud.about:SetPoint("TOPLEFT", 12, -y - 8)
        hud.about:SetText("Last run, saved as run " .. last.id)
        y = DrawCells(y + 25, Figures(last, { "Time", Clock(last.inside) }))
    end
    y = DrawButtons(DrawLines(y, {}), last and { CONTINUE, DELETE } or {}, last and last.id)
    return DrawDoors(y + 2, lock)
end

local function DrawFull(lock)
    hud.curve:Hide()
    hud.title:SetText("Instance limit reached")
    hud.sub:SetText("You can enter again in")
    hud.clock:SetText(Clock(lock.wait))
    DrawCells(0)
    DrawLines(0, {})
    DrawButtons(0, {})
    return DrawDoors(HEADER + 9, lock)
end

local function DrawHud()
    local r, lock = ns.Run(), ns.Lockout()
    local here = ns.Here()
    local ready = not r and here ~= nil
    local shown = not ns.db.hud.off and (r ~= nil or ready or lock.wait > 0)
    if not hud then
        if not shown then return end
        BuildHud()
    end
    hud:SetShown(shown)
    if not shown then return end
    hud.setDungeon(r and ns.DUNGEON[r.map] or here or ns.Shown())
    hud.start:SetShown(ready)
    hud.about:SetShown(ready and ns.Ended() ~= nil)
    hud.rule:SetShown(ready and ns.Ended() ~= nil)
    hud:SetHeight(r and DrawRun(r, lock) or ready and DrawReady(lock, here) or DrawFull(lock))
end

------------------------------------------------------------------------
-- New bests
------------------------------------------------------------------------

local toast

local function ShowToast(title, lines, r)
    if not toast then
        local f = CreateFrame("Button", nil, UIParent)
        toast = f
        f:SetSize(275, 100)
        f:SetPoint("TOP", 0, -150)
        f:SetFrameStrata("HIGH")
        Art(f, "BACKGROUND", "evergreen-toast-celebration-bg"):SetPoint("CENTER")
        Art(f, "BORDER", "evergreen-toast-celebration-topfiligree"):SetPoint("BOTTOM", f, "CENTER", 0, 0)
        Art(f, "BORDER", "evergreen-toast-celebration-bottomline"):SetPoint("TOP", f, "CENTER", 0, -18)
        f.medal = f:CreateTexture(nil, "BORDER", nil, 1)   -- fills the ring in the ornament
        f.medal:SetSize(54, 54)
        f.medal:SetPoint("CENTER", f, "CENTER", 0, 49)
        f.medal:SetMask("Interface/CharacterFrame/TempPortraitAlphaMask")
        f.title = Text(f, "GameFontNormal", "CENTER")
        f.title:SetPoint("CENTER", 0, 18)
        f.lines = {}
        for i = 1, 2 do
            f.lines[i] = Text(f, "GameFontHighlightMed2", "CENTER")
            f.lines[i]:SetPoint("CENTER", 0, 17 - i * 17)
        end
        f:SetScript("OnUpdate", function(self, dt)
            self.age = self.age + dt
            self:SetAlpha(math.max(0, math.min(1, self.age / FADE, (TOAST_TIME - self.age) / FADE)))
            if self.age >= TOAST_TIME then self:Hide() end
        end)
        f:SetScript("OnClick", function(self)
            self:Hide()
            ns.Go("runs", self.run)
        end)
    end
    toast.age, toast.run = 0, r
    toast:SetAlpha(0)
    toast.medal:SetTexture(ns.DUNGEON[r.map].icon)
    toast.title:SetText(title)
    for i, line in ipairs(toast.lines) do line:SetText(lines[i] or "") end
    toast:Show()
    ns.Sound("UI_EPICLOOT_TOAST")
end

local TOASTED = { "rate", "total", "time", "pockets", "kills", "bosses", "gap" }   -- in order of how much they matter

local function CheckBests(r)
    local lines = {}
    for _, key in ipairs(TOASTED) do
        local metric = ns.METRIC[key]
        local ranking = (metric.pocket == nil or metric.pocket == ns.ByPocket(r.map)) and ns.Ranking(metric, r.map) or {}
        if #ranking >= NEW_BESTS and ranking[1].run == r then
            lines[#lines + 1] = metric.name .. ": " .. ns.Figure(metric, ranking[1].value)
        end
    end
    if #lines == 0 then return end
    ShowToast(#lines == 1 and "New best" or #lines .. " new bests", lines, r)
    Say("new best in " .. ns.DUNGEON[r.map].name .. "! " .. table.concat(lines, ", "))
end

local function RunClosed(r)
    local rate = ns.Rate(r)
    Say(("%s saved. %s: %s%s, %s, %s."):format(ns.RunTitle(r), Clock(r.inside), Coins(ns.Worth(r).total), rate and " (" .. Coins(rate) .. " an hour)" or "",
        ns.ByPocket(r.map) and ns.Plural(ns.Count(r, "pocket"), "pocket") or ns.Plural(ns.Kills(r), "kill"), ns.Plural(#r.bosses, "boss", "bosses")))
    if ns.Finished(r) then CheckBests(r) end
end

------------------------------------------------------------------------
-- The hourly cap
------------------------------------------------------------------------

local lastUsed, waiting

local function CheckCap()
    local lock = ns.Lockout()
    if lastUsed and lock.used > lastUsed and lock.free <= 1 then
        if lock.free == 1 then
            Say("|cffffa83c" .. lock.used .. " of " .. ns.CAP .. " instances used this hour|r, one left." .. (lock.next and " The next frees up in " .. Clock(lock.next) .. "." or ""))
        else
            Say("|cffe2664fthat was the last instance this hour.|r" .. (lock.next and " The next frees up in " .. Clock(lock.next) .. "." or ""))
        end
        ns.Sound("RAID_WARNING")
    elseif waiting and lock.wait == 0 then
        Say("|cff5fd35fyou can enter a new instance again.|r")
        ns.Sound("READY_CHECK")
    end
    lastUsed, waiting = lock.used, lock.wait > 0
end

table.insert(ns.listeners, function(what, r)
    if what == "loaded" then
        lastUsed, waiting = ns.Lockout().used, ns.Lockout().wait > 0
        return
    elseif what == "closed" then
        RunClosed(r)
    elseif what == "empty" then
        Say(ns.RunTitle(r) .. " was empty, so it was not saved.")
    elseif what == "missed" then
        Say(ORANGE .. "no run is going, so this loot is not being counted.|r Press Start on the panel, or type /farm start.")
        ns.Sound("RAID_WARNING")
    elseif what == "capped" then
        local lock = ns.Lockout()
        Say("the game says too many instances." .. (lock.next and " By this count the next frees up in " .. Clock(lock.next) .. "." or ""))
    end
    CheckCap()
    DrawHud()
end)

------------------------------------------------------------------------
-- /farm
------------------------------------------------------------------------

-- "40s", "1g 20s" or "0.4" (gold) as copper.
local function ParseMoney(text)
    local copper = 0
    for n, unit in text:gmatch("([%d%.]+)%s*([gsc]?)") do
        copper = copper + (tonumber(n) or 0) * (unit == "s" and 100 or unit == "c" and 1 or 10000)
    end
    return math.floor(copper + 0.5)
end

local names = {}
for i, d in ipairs(ns.DUNGEONS) do names[i] = d.name end
local FOLLOWED = table.concat(names, ", ", 1, #names - 1) .. " or " .. names[#names]

local DO = {   -- what a command does, and why it could not
    start = { ns.StartRun, "a run starts inside " .. FOLLOWED .. ", when none is going." },
    finish = { ns.FinishRun, "no run is going." },
    restart = { ns.RestartRun, "no run is going." },
    discard = { ns.DiscardRun, "no run is going." },
    continue = { ns.ContinueRun, "only a run that ended in the last 30 minutes can go on, inside its dungeon." },
}
DO.stop = DO.finish

SLASH_DUNGEONFARMSTATS1, SLASH_DUNGEONFARMSTATS2 = "/farm", "/dfs"   -- the second in case another addon takes the first
SlashCmdList.DUNGEONFARMSTATS = function(text)
    local command, rest = text:lower():match("^%s*(%S*)%s*(.-)%s*$")
    if command == "" then
        ns.Toggle()
    elseif command == "hud" then
        ns.db.hud.off = not ns.db.hud.off or nil
        DrawHud()
        Say(ns.db.hud.off and "panel hidden. /farm hud brings it back." or "panel on. It shows inside " .. FOLLOWED .. ".")
    elseif DO[command] then
        local does = DO[command]
        if not does[1]() then Say(does[2]) end
    elseif command == "key" then
        if rest ~= "" then ns.db.keyPrice = ParseMoney(rest) end
        if ns.db.keyPrice == 0 then ns.db.keyPrice = nil end
        Say(ns.db.keyPrice and "Relic Coffer Keys cost you " .. Coins(ns.db.keyPrice) .. " each. Used ones come off gold per hour."
            or "no price set for Relic Coffer Keys. /farm key 40s sets one.")
    else
        Say("/farm opens your runs, /farm hud shows or hides the panel. Runs: /farm start, finish, restart, discard, continue.")
        Say("/farm key 40s sets what a Relic Coffer Key for Blackrock Depths costs you.")
    end
end
