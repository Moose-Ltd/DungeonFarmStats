-- The window: the dungeon and the hour's instances along the top, a list on the
-- left, and on the right what the card picked from it comes to. The card on top
-- stands for the whole list and is the one picked at first. It shows one dungeon
-- at a time, picked with the tabs down its side.

local _, ns = ...

local WIDTH, HEIGHT, TOP = 817, 560, 21
local LIST_X, LIST_W = 12, 324
local ALL_Y, LIST_Y, LIST_H = 91, 160, 387     -- the card for everything, and the list under it
local CARD_H, HEAD_H = 43, 26
local POOL = 15                         -- cards and lines that can be in sight
local TEXT_X = 50
local COLUMN_X = 362
local WHEEL_CARDS = 2
local REDRAW = 2                        -- seconds between redraws while a run changes
local SIDE_Y, SIDE_STEP = 70, 62        -- the dungeons' tabs

local window
local view = "runs"
local selected, sorts = {}, {}          -- by view; nothing selected means the card for everything
local entries, offset, last = {}, 0, 0  -- what the list shows, entries scrolled past, and how many can be
local stale                             -- something changed since the last draw

local Text, Art = ns.Text, ns.Art

local function Value(v) if type(v) == "function" then return v() end return v end

------------------------------------------------------------------------
-- Drawing
------------------------------------------------------------------------

local function DrawCard(card, e, picked)
    card:SetShown(e ~= nil)
    card.entry = e
    if not e then return end
    local head = e.head == true
    card:SetHeight((head and HEAD_H or CARD_H) - 2)
    card.card:SetShown(not head)
    card.line:SetShown(head)
    card.picked:SetShown(picked and not head)
    card.lit:SetShown(picked and head)
    card.portrait:SetShown(e.boss ~= nil)
    card.icon:SetShown(not head and e.boss == nil)
    card.icon.frame:SetShown(not head and e.boss == nil)
    for _, part in ipairs({ card.name, card.note, card.value, card.under }) do part:SetShown(not head) end
    card.day:SetShown(head)
    card.sum:SetShown(head)
    if head then
        card.day:SetText(e.name)
        card.sum:SetText(e.value)
        return
    end
    if e.boss then
        card.portrait:Set(e.boss)
        card.portrait:SetAlpha(e.dim and 0.35 or 1)
    else
        card.icon:SetTexture(e.icon)
        card.icon:SetDesaturated(e.dim or false)
    end
    local color = e.item and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[ns.Quality(e.item)]
    local grey = e.dim and 0.5 or 1
    card.name:SetText(e.name)
    card.name:SetWidth(e.value and 172 or 250)
    card.name:SetTextColor(color and color.r or grey, color and color.g or grey, color and color.b or grey)
    card.note:SetText(e.note or "")
    card.value:SetText(e.value or "")
    card.under:SetText(e.under or "")
    card.value:ClearAllPoints()
    card.value:SetPoint("TOPRIGHT", -12, e.under and -6 or -13)
end

local function Tall(e) return e.head and HEAD_H or CARD_H end

local function DrawCards()
    local y = 0
    for i, card in ipairs(window.cards) do
        local e = entries[i + offset]
        if e and y + Tall(e) > LIST_H + 2 then e = nil end
        DrawCard(card, e, e ~= nil and e == window.picked)
        if e then
            card:SetPoint("TOPLEFT", 0, -y)
            y = y + Tall(e)
        else
            y = LIST_H * 2   -- nothing after the first that does not fit
        end
    end
end

-- How far the list scrolls, and how much of it is in sight at once.
local function Measure()
    local all, tail = 0, 0
    for _, e in ipairs(entries) do all = all + Tall(e) end
    last = 0
    for i = #entries, 1, -1 do
        tail = tail + Tall(entries[i])
        if tail > LIST_H + 2 then last = i break end
    end
    return all > 0 and math.min(1, LIST_H / all) or 1
end

local function ScrollCards(to)
    to = math.max(0, math.min(to, last))
    window.bar:SetScrollPercentage(last > 0 and to / last or 0)   -- draws through OnScroll
end

function ns.LockoutText(lock)
    if lock.wait > 0 then return "|cffe2664fCap reached.|r Next in " .. ns.Clock(lock.wait) end
    if lock.free == 1 then return "|cffffa83cOne left|r" .. (lock.next and ", next frees in " .. ns.Clock(lock.next) or "") end
    return ("%d left this hour"):format(lock.free)
end

-- Doors, one for each instance the hour allows: used ones are lit.
function ns.Doors(parent, size)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(ns.CAP * (size + 4) - 4, size)
    for i = 1, ns.CAP do
        f[i] = Art(f, "ARTWORK", "poi-door")
        f[i]:SetSize(size, size)
        f[i]:SetPoint("LEFT", (i - 1) * (size + 4), 0)
    end
    function f:Set(lock)
        for i = 1, ns.CAP do
            local used = i <= lock.used
            self[i]:SetDesaturated(not used)
            self[i]:SetAlpha(used and 1 or 0.35)
            local hot = used and lock.free <= 1
            self[i]:SetVertexColor(1, hot and (lock.free == 0 and 0.35 or 0.7) or 1, hot and 0.3 or 1)
        end
    end
    return f
end

function ns.LockoutTip(owner)
    local lock = ns.Lockout()
    GameTooltip:SetOwner(owner, "ANCHOR_BOTTOM")
    GameTooltip:SetText(("%d of %d instances used"):format(lock.used, ns.CAP), 1, 1, 1)
    GameTooltip:AddLine("The game lets you into five new instances an hour. Going back into one you have not reset is free.", 1, 0.82, 0, true)
    GameTooltip:AddLine("Each is counted for an hour from when you leave it, so a slot may open a little sooner than shown.", 0.65, 0.60, 0.53, true)
    if lock.next then GameTooltip:AddDoubleLine("Next one frees up in", ns.Clock(lock.next), 1, 0.82, 0, 1, 1, 1) end
    GameTooltip:AddDoubleLine("Last 24 hours", tostring(lock.day), 1, 0.82, 0, 1, 1, 1)
    GameTooltip:Show()
end

local function DrawStrip()
    local lock, strip = ns.Lockout(), window.strip
    strip.doors:Set(lock)
    strip.left:SetText(ns.LockoutText(lock))
end

local function DrawDungeon()
    local shown = ns.Shown()
    local runs = ns.Runs()
    window.strip.name:SetText(shown.name)
    window.strip.since:SetText(#runs > 0 and "Since " .. ns.DayName(runs[1].start):lower() or "No runs yet")
    window:SetPortraitToAsset(shown.icon)
    for _, side in ipairs(window.sides) do
        local on = side.dungeon == shown
        side.picked:SetShown(on)
        side.icon:SetDesaturated(not on)
        side.icon:SetAlpha(on and 1 or 0.7)
    end
end

-- With `reveal`, the list scrolls to the picked card if it is out of sight.
local function Draw(reveal)
    if not (window and window:IsShown()) then return end
    stale = nil
    DrawDungeon()
    DrawStrip()
    local data, v, sort, column = ns.Collect(), ns.VIEWS[view], sorts[view] or 1, window.column
    entries = v.list(data, sort)
    local picked, at
    for i, e in ipairs(entries) do
        if selected[view] ~= nil and e.key == selected[view] then picked, at = e, i end
    end
    window.picked = picked
    local any = #data.runs > 0
    DrawCard(window.all, any and v.all(data) or nil, picked == nil)
    window.sort:SetShown(any and #entries > 0)
    window.sort.text:SetText(Value(v.sorts)[sort]:gsub("^%l", string.upper) .. "  |A:auctionhouse-ui-sortarrow:9:9|a")
    window.empty:SetText(Value(v.empty))
    window.empty:SetShown(#entries == 0)

    local share = Measure()
    window.bar:SetVisibleExtentPercentage(share)
    window.bar:SetPanExtentPercentage(last > 0 and 1 / last or 1)
    if reveal and at and (at <= offset or at > offset + 8) then offset = math.max(0, at - 2) end
    ScrollCards(offset)

    column:Begin()
    if picked then v.show(column, picked, data) elseif any then v.overview(column, data) else ns.Welcome(column) end
    column:End()
end

local function Fresh()   -- the page is about to show something else
    window.column.scroll, window.column.fresh, window.column.open = 0, true, {}
end

-- Draws the window again; `fresh` lets the charts move as if it were just opened.
function ns.Redraw(fresh)
    if fresh then window.column.fresh = true end
    Draw()
end

local function SetView(name)
    view, offset = name, 0
    Fresh()
    for i, tab in ipairs(ns.TABS) do
        if tab == name then PanelTemplates_SetTab(window, i) end
    end
end

-- Shows another dungeon's runs, in the same tab.
function ns.ShowDungeon(map)
    if ns.Shown().map == map then return end
    ns.db.map, selected = map, {}
    if not window then return end
    SetView(view)
    Draw()
end

-- Opens a tab on a card, or on its overview without `key`.
function ns.Go(name, key)
    if not window or not window:IsShown() then ns.Toggle() end
    if type(key) == "table" and key.map then ns.ShowDungeon(key.map) end
    if name ~= view then SetView(name) end
    selected[name] = key
    Fresh()
    Draw(true)
end

table.insert(ns.listeners, function(what)
    if not (window and window:IsShown()) then return end
    if what == "tick" then DrawStrip()
    elseif what == "loot" or what == "boss" then stale = stale or GetTime()
    else Draw() end
end)

------------------------------------------------------------------------
-- Building it
------------------------------------------------------------------------

StaticPopupDialogs["DUNGEONFARMSTATS_DELETE"] = {
    text = "Delete %s? This cannot be undone.", button1 = YES, button2 = NO,
    OnAccept = function(_, r) ns.DeleteRun(r) end,
    timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}

local function BuildCard(parent)
    local f = CreateFrame("Button", nil, parent)
    f:SetSize(LIST_W, CARD_H - 2)
    f:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    f.card = Art(f, "BACKGROUND", "UI-Character-Info-OutfitCard")
    f.card:SetAllPoints()
    f.picked = Art(f, "BORDER", "UI-Character-Info-OutfitCard-Selected")
    f.picked:SetAllPoints()
    f.hover = Art(f, "BORDER", "UI-Character-Info-OutfitCard-Hover", 1)
    f.hover:SetAllPoints()
    f.hover:Hide()
    f.icon = ns.FramedIcon(f, 28)
    f.icon:SetPoint("LEFT", 8, 0)
    f.portrait = ns.Portrait(f)
    f.portrait:SetSize(60, 30)
    f.portrait:SetPoint("BOTTOMLEFT", -6, 3)
    f.name = Text(f, "GameFontHighlight")
    f.name:SetPoint("TOPLEFT", TEXT_X, -7)
    f.note = Text(f, "GameFontHighlightSmall")
    f.note:SetPoint("BOTTOMLEFT", TEXT_X, 7)
    f.note:SetWidth(170)
    f.note:SetTextColor(0.65, 0.60, 0.53)
    f.value = Text(f, "GameFontHighlight", "RIGHT")
    f.under = Text(f, "GameFontHighlightSmall", "RIGHT")
    f.under:SetPoint("BOTTOMRIGHT", -12, 7)
    f.under:SetTextColor(0.80, 0.70, 0.50)
    f.day = Text(f, "GameFontNormalSmall")   -- these are for the line above a day's runs
    f.day:SetPoint("BOTTOMLEFT", 4, 5)
    f.sum = Text(f, "GameFontHighlightSmall", "RIGHT")
    f.sum:SetPoint("BOTTOMRIGHT", -4, 5)
    f.sum:SetTextColor(0.75, 0.70, 0.62)
    f.line = f:CreateTexture(nil, "BORDER")
    f.line:SetPoint("BOTTOMLEFT", 2, 1)
    f.line:SetPoint("BOTTOMRIGHT", -2, 1)
    f.line:SetHeight(1)
    f.line:SetColorTexture(1, 0.8, 0.5, 0.18)
    f.lit = f:CreateTexture(nil, "BACKGROUND", nil, 1)
    f.lit:SetAllPoints()
    ns.Gradient(f.lit, "HORIZONTAL", { 1, 0.72, 0.2, 0.28 }, { 1, 0.72, 0.2, 0.06 })
    f:SetScript("OnEnter", function(self)
        self.hover:SetShown(not self.entry.head)
        local about = self.entry.about
        if self.entry.item then
            ns.ItemTip(self, self.entry.item)
        elseif about and not self.entry.key.open then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText("Run " .. self.entry.key.id, 1, 1, 1)
            if about ~= "" then GameTooltip:AddLine(about, 1, 0.82, 0, true) end
            GameTooltip:AddLine("Shift + right-click to delete it.", 0.65, 0.60, 0.53)
            GameTooltip:Show()
        end
    end)
    f:SetScript("OnLeave", function(self)
        self.hover:Hide()
        GameTooltip:Hide()
    end)
    f:SetScript("OnClick", function(self, mouse)
        local e = self.entry
        if mouse == "RightButton" then
            if e.about and IsShiftKeyDown() and not e.key.open then StaticPopup_Show("DUNGEONFARMSTATS_DELETE", ns.RunTitle(e.key), nil, e.key) end
            return
        end
        ns.Sound("IG_MAINMENU_OPTION_CHECKBOX_ON")
        ns.Go(view, e.key)
    end)
    return f
end

local function BuildList(p)
    p.all = BuildCard(p)
    p.all:SetPoint("TOPLEFT", LIST_X, -ALL_Y)
    local list = CreateFrame("Frame", nil, p)
    list:SetPoint("TOPLEFT", LIST_X, -LIST_Y)
    list:SetSize(LIST_W, LIST_H)
    p.cards = {}
    for i = 1, POOL do p.cards[i] = BuildCard(list) end
    p.empty = Text(list, "GameFontDisable", "CENTER")
    p.empty:SetPoint("CENTER", 0, 20)

    local sort = CreateFrame("Button", nil, list)
    sort:SetSize(150, 18)
    sort:SetPoint("BOTTOMLEFT", list, "TOPLEFT", 2, 3)
    sort.text = Text(sort, "GameFontHighlightSmall")
    sort.text:SetPoint("LEFT", 2, 0)
    sort.text:SetTextColor(0.80, 0.70, 0.50)
    sort:SetScript("OnEnter", function(self) self.text:SetTextColor(1, 1, 1) end)
    sort:SetScript("OnLeave", function(self) self.text:SetTextColor(0.80, 0.70, 0.50) end)
    sort:SetScript("OnClick", function()
        sorts[view] = (sorts[view] or 1) % #Value(ns.VIEWS[view].sorts) + 1
        ns.Sound("IG_MAINMENU_OPTION_CHECKBOX_ON")
        offset = 0
        Draw()
    end)
    p.sort = sort

    p.bar = ns.ScrollBar(p, function(fraction)
        offset = math.floor(fraction * last + 0.5)
        DrawCards()
    end)
    p.bar:SetPoint("TOPLEFT", list, "TOPRIGHT", 6, -1)
    p.bar:SetPoint("BOTTOMLEFT", list, "BOTTOMRIGHT", 6, 1)
    list:EnableMouseWheel(true)
    list:SetScript("OnMouseWheel", function(_, delta) ScrollCards(offset - delta * WHEEL_CARDS) end)
    list:SetScript("OnUpdate", function()
        if stale and GetTime() - stale >= REDRAW then Draw() end
    end)
end

local function BuildStrip(p)
    local strip = CreateFrame("Frame", nil, p)
    strip:SetPoint("TOPLEFT", 64, -TOP - 2)
    strip:SetPoint("TOPRIGHT", -14, -TOP - 2)
    strip:SetHeight(52)
    strip.name = Text(strip, "GameFontHighlightHuge")
    strip.name:SetPoint("TOPLEFT", 10, -10)
    strip.since = Text(strip, "GameFontHighlightSmall")
    strip.since:SetPoint("TOPLEFT", 11, -34)
    strip.since:SetTextColor(0.75, 0.70, 0.62)
    local cap = CreateFrame("Button", nil, strip)
    cap:SetPoint("TOPRIGHT")
    cap:SetSize(218, 52)
    strip.doors = ns.Doors(cap, 22)
    strip.doors:SetPoint("TOPRIGHT", 0, -6)
    strip.left = Text(cap, "GameFontHighlightSmall", "RIGHT")
    strip.left:SetPoint("TOPRIGHT", 0, -34)
    cap:SetScript("OnEnter", ns.LockoutTip)
    cap:SetScript("OnLeave", function() GameTooltip:Hide() end)
    p.strip = strip
end

-- The dungeons, as tabs down the right side like the quest log's.
local function BuildSides(p)
    p.sides = {}
    for i, d in ipairs(ns.DUNGEONS) do
        local b = CreateFrame("Button", nil, p)
        b:SetSize(51, 60)
        b:SetPoint("TOPLEFT", p, "TOPRIGHT", -3, -SIDE_Y - (i - 1) * SIDE_STEP)
        Art(b, "BACKGROUND", "questlog-tab-side"):SetAllPoints()
        b.dungeon = d
        b.icon = b:CreateTexture(nil, "ARTWORK")
        b.icon:SetSize(30, 30)
        b.icon:SetPoint("CENTER", -3, 2)
        b.icon:SetTexture(d.icon)
        b.picked = Art(b, "OVERLAY", "questlog-tab-side-glow-select")
        b.picked:SetAllPoints()
        b.hover = Art(b, "OVERLAY", "questlog-tab-side-glow-hover", 1)
        b.hover:SetAllPoints()
        b.hover:Hide()
        b:SetScript("OnEnter", function(self)
            self.hover:Show()
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(d.name, 1, 1, 1)
            local n = #ns.Runs(d.map)
            GameTooltip:AddLine(n > 0 and ns.Plural(n, "run") or "No runs yet", 1, 0.82, 0)
            if d.beta then GameTooltip:AddLine("New here: the boss and loot lists are still being checked. Anything missing is added when you loot it.", 0.65, 0.60, 0.53, true) end
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function(self)
            self.hover:Hide()
            GameTooltip:Hide()
        end)
        b:SetScript("OnClick", function()
            ns.Sound("IG_CHARACTER_INFO_TAB")
            ns.ShowDungeon(d.map)
        end)
        p.sides[i] = b
    end
end

local function BuildWindow()
    local p = CreateFrame("Frame", "DungeonFarmStatsFrame", UIParent, "PortraitFrameBaseTemplate")
    window = p
    p:Hide()
    p:SetSize(WIDTH, HEIGHT)
    p:SetToplevel(true)
    p:SetClampedToScreen(true)
    p:SetMovable(true)
    p:EnableMouse(true)
    p:RegisterForDrag("LeftButton")
    p:SetScript("OnDragStart", p.StartMoving)
    p:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local x, y = self:GetCenter()
        local ux, uy = UIParent:GetCenter()
        ns.db.windowPos = { x - ux, y - uy }
    end)
    local pos = ns.db.windowPos or { 0, 30 }
    p:SetPoint("CENTER", UIParent, "CENTER", pos[1], pos[2])
    p:SetTitle("Dungeon Farm Stats")
    CreateFrame("Button", nil, p, "UIPanelCloseButtonDefaultAnchors")

    local back = Art(p, "BACKGROUND", "Legacy-Challenge-BG")
    back:SetPoint("TOPLEFT", 2, -TOP)
    back:SetPoint("BOTTOMRIGHT", -2, 3)
    local divider = p:CreateTexture(nil, "BORDER")
    divider:SetPoint("TOPLEFT", COLUMN_X - 8, -ALL_Y)
    divider:SetPoint("BOTTOMLEFT", COLUMN_X - 8, 12)
    divider:SetWidth(1)
    divider:SetColorTexture(1, 0.8, 0.5, 0.12)

    BuildStrip(p)
    BuildList(p)
    BuildSides(p)
    p.column = ns.NewColumn(p, COLUMN_X, ALL_Y - 5, 12)

    for i, name in ipairs(ns.TABS) do
        local t = CreateFrame("Button", "DungeonFarmStatsFrameTab" .. i, p, "PanelTabButtonTemplate")
        t:SetID(i)
        t:SetText(ns.VIEWS[name].tab)
        if i == 1 then t:SetPoint("BOTTOMLEFT", 16, -30) end
        t:SetScript("OnClick", function()
            ns.Sound("IG_CHARACTER_INFO_TAB")
            selected[name] = nil
            SetView(name)
            Draw()
        end)
    end
    PanelTemplates_SetNumTabs(p, #ns.TABS)

    p:SetScript("OnEvent", function() stale = stale or GetTime() - REDRAW + 0.2 end)   -- items loading in, in bursts
    p:SetScript("OnShow", function(self)
        ns.Sound("IG_CHARACTER_INFO_OPEN")
        self:RegisterEvent("GET_ITEM_INFO_RECEIVED")
        selected = {}
        ns.CompareBy("rate")
        SetView(view)
        Draw()
    end)
    p:SetScript("OnHide", function(self)
        ns.Sound("IG_CHARACTER_INFO_CLOSE")
        self:UnregisterEvent("GET_ITEM_INFO_RECEIVED")
    end)
    table.insert(UISpecialFrames, "DungeonFarmStatsFrame")   -- Escape closes it
end

function ns.Toggle()
    if not window then BuildWindow() end
    window:SetShown(not window:IsShown())
end

function DungeonFarmStats_Toggle() ns.Toggle() end   -- the addon list by the minimap
