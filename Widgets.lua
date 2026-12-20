-- Text formats, and the scrolling column the window's right side is built from:
-- banner, figures, rows, items and charts. The art is the client's own: the character
-- frame, the Legacy panel and the dungeon journal, with a few soft shapes for the lines.

local _, ns = ...

------------------------------------------------------------------------
-- Text
------------------------------------------------------------------------

function ns.Comma(n)
    local s, k = tostring(math.floor(n + 0.5)), nil
    repeat s, k = s:gsub("^(%-?%d+)(%d%d%d)", "%1,%2") until k == 0
    return s
end
local Comma = ns.Comma

local COINS = { { "coin-gold", "|cffffd100g|r" }, { "coin-silver", "|cffc7c7cfs|r" }, { "coin-copper", "|cffeda55fc|r" } }

local function Coin(i, size)
    local info = C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(COINS[i][1])
    if not info or (GetCVarBool and GetCVarBool("colorblindMode")) then return COINS[i][2] end
    return ("|A:%s:%d:%d:1:0|a"):format(COINS[i][1], size, size)
end

-- Copper as its two largest coins, or gold alone from 100 on. The client scales inline
-- art with the font: 12 is the height of the text, so large text takes a smaller number.
function ns.Coins(copper, size)
    local sign = copper < 0 and "-" or ""
    copper = math.floor(math.abs(copper) + 0.5)
    if copper >= 1000000 then copper = math.floor(copper / 10000 + 0.5) * 10000 end
    local units = { math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100 }
    local first = units[1] > 0 and 1 or units[2] > 0 and 2 or 3
    local parts = {}
    for i = first, math.min(first + 1, 3) do
        if i == first or units[i] > 0 then parts[#parts + 1] = Comma(units[i]) .. Coin(i, size or 12) end
    end
    return sign .. table.concat(parts, " ")
end
local Coins = ns.Coins

-- For averages and rates, where the small coins are noise: whole gold from 10 on,
-- whole silver from 10 silver to 1 gold.
function ns.Short(copper, size)
    local unit = math.abs(copper) >= 100000 and 10000 or math.abs(copper) >= 1000 and 100 or 1
    return Coins(math.floor(copper / unit + 0.5) * unit, size)
end
local Short = ns.Short

function ns.Clock(sec)
    sec = math.floor(sec + 0.5)
    local h, m, s = math.floor(sec / 3600), math.floor(sec / 60) % 60, sec % 60
    if h > 0 then return ("%d:%02d:%02d"):format(h, m, s) end
    return ("%d:%02d"):format(m, s)
end
local Clock = ns.Clock

function ns.Duration(sec)
    local h, m = math.floor(sec / 3600), math.floor(sec % 3600 / 60)
    return h > 0 and ("%dh %dm"):format(h, m) or ("%dm"):format(m)
end

local function Day(t) return date("%Y-%m-%d", t) end

function ns.DayName(t)
    if Day(t) == Day(time()) then return "Today" end
    if Day(t) == Day(time() - 86400) then return "Yesterday" end
    return tonumber(date("%d", t)) .. date(" %b", t) .. (date("%Y", t) ~= date("%Y") and date(" %Y", t) or "")
end

function ns.When(t) return ns.DayName(t) .. " " .. date("%H:%M", t) end

function ns.Plural(n, word, words) return Comma(n) .. " " .. (n == 1 and word or words or word .. "s") end

function ns.Grey(s) return "|cff8c8478" .. s .. "|r" end
local GOOD, BAD = "|cff5fd35f", "|cffe2664f"

-- How a figure compares with the usual one: "12% up", coloured by whether that is good.
function ns.Compare(value, usual, low)
    if not (value and usual) or usual == 0 then return "" end
    local change = math.floor((value / usual - 1) * 100 + 0.5)
    if math.abs(change) < 5 then return ns.Grey("as usual") end
    return ((change > 0) ~= (low or false) and GOOD or BAD) .. math.abs(change) .. "% " .. (change > 0 and "up" or "down") .. "|r"
end

-- Copper ahead of something, green, or behind it, red.
function ns.Lead(copper)
    if math.abs(copper) < 100 then return ns.Grey("level") end
    return (copper > 0 and GOOD or BAD) .. ns.Short(math.abs(copper)) .. (copper > 0 and " ahead|r" or " behind|r")
end

-- Seconds ahead or behind: "-0:42" green is ahead.
function ns.Ahead(sec)
    sec = math.floor(sec + 0.5)
    if sec == 0 then return ns.Grey("0:00") end
    return (sec < 0 and GOOD .. "-" or BAD .. "+") .. Clock(math.abs(sec)) .. "|r"
end

function ns.Figure(metric, value)
    if metric.coins then return Short(value) end
    if metric.clock then return Clock(value) end
    return value % 1 == 0 and Comma(value) or ("%.1f"):format(value)
end

function ns.RunTitle(r) return ns.DUNGEON[r.map].short .. " run " .. r.id end

------------------------------------------------------------------------
-- Building blocks
------------------------------------------------------------------------

function ns.Art(parent, layer, atlas, sub)
    local t = parent:CreateTexture(nil, layer, nil, sub)
    t:SetAtlas(atlas, true)
    return t
end
local Art = ns.Art

function ns.Text(parent, font, justify)
    local f = parent:CreateFontString(nil, "OVERLAY", font)
    f:SetJustifyH(justify or "LEFT")
    f:SetWordWrap(false)
    return f
end
local Text = ns.Text

function ns.Gradient(tex, way, from, to)
    tex:SetTexture("Interface/Buttons/WHITE8X8")
    tex:SetGradient(way, CreateColor(from[1], from[2], from[3], from[4] or 1), CreateColor(to[1], to[2], to[3], to[4] or 1))
end
local Gradient = ns.Gradient

function ns.Sound(name)
    if SOUNDKIT and SOUNDKIT[name] then PlaySound(SOUNDKIT[name]) end
end

-- The client's scroll bar, reporting how far down it is (0 to 1).
function ns.ScrollBar(parent, onScroll)
    local b = CreateFrame("EventFrame", nil, parent, "MinimalScrollBar")
    b:SetHideIfUnscrollable(true)
    b:RegisterCallback("OnScroll", function(_, fraction) onScroll(fraction) end, b)
    return b
end

function ns.FramedIcon(parent, size)
    local icon = parent:CreateTexture(nil, "ARTWORK")
    icon:SetSize(size, size)
    icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    icon.frame = Art(parent, "OVERLAY", "UI-Character-Info-OutfitIcon-Frame")
    icon.frame:SetSize(size * 1.31, size * 1.31)
    icon.frame:SetPoint("CENTER", icon)
    return icon
end

-- A dark strip behind a heading, out of which a part of the dungeon journal's picture,
-- `width` wide, rises on the right. Returns what sets the dungeon.
function ns.Banner(parent, width)
    local base = parent:CreateTexture(nil, "BACKGROUND")
    base:SetAllPoints()
    base:SetColorTexture(0.09, 0.045, 0.02, 1)
    local picture = parent:CreateTexture(nil, "BACKGROUND", nil, 1)
    picture:SetPoint("TOPRIGHT")
    picture:SetPoint("BOTTOMRIGHT")
    picture:SetWidth(width)
    local shade = parent:CreateTexture(nil, "BACKGROUND", nil, 2)
    shade:SetAllPoints(picture)
    Gradient(shade, "HORIZONTAL", { 0.09, 0.045, 0.02, 1 }, { 0.09, 0.045, 0.02, 0.40 })
    return function(dungeon)
        picture:SetTexture(dungeon.picture)
        picture:SetTexCoord(unpack(dungeon.banner))
    end
end

-- A boss's portrait: the journal's bust, or the creature's own round portrait.
function ns.Portrait(parent)
    local f = CreateFrame("Frame", nil, parent)
    f.bust = f:CreateTexture(nil, "ARTWORK")
    f.bust:SetAllPoints()
    f.face = f:CreateTexture(nil, "ARTWORK")
    f.face:SetPoint("TOP")
    f.face:SetPoint("BOTTOM")
    function f:Set(boss)
        self.bust:SetShown(boss.art ~= nil)
        self.face:SetShown(boss.art == nil)
        if boss.art then
            self.bust:SetTexture(boss.art)
            return
        end
        self.face:SetWidth(self:GetHeight())
        if not (SetPortraitTextureFromCreatureDisplayID and pcall(SetPortraitTextureFromCreatureDisplayID, self.face, boss.display)) then
            self.face:SetTexture(ns.ItemIcon(boss.loot[1]))
        end
    end
    return f
end

function ns.ItemTip(owner, id, ...)
    local known = ns.db.items[id]
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    if known and known.link then GameTooltip:SetHyperlink(known.link) else GameTooltip:SetItemByID(id) end
    for _, line in ipairs({ ... }) do GameTooltip:AddLine(line, 1, 0.82, 0) end
    GameTooltip:Show()
end

local function Tip(owner, title, line)
    if not line then return end
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:SetText(title, 1, 1, 1)
    GameTooltip:AddLine(line, 1, 0.82, 0, true)
    GameTooltip:Show()
end

------------------------------------------------------------------------
-- The column's pieces
------------------------------------------------------------------------

local W = 428
local BANNER_H, FIGURE_H, SECTION_H, ROW_H, ITEM_H, SPLIT_H = 66, 54, 28, 22, 31, 34
local ITEM_W, FOUR = W / 2 - 2, W / 4
local WHEEL = 56
local GOLD, MUTED = { 1, 0.82, 0.3 }, { 0.65, 0.60, 0.53 }

-- Lights up under the mouse. `go` is what a click does: a function, or { view, key } to show.
local function Hoverable(f, onEnter)
    f.hover = f:CreateTexture(nil, "BACKGROUND", nil, 2)
    f.hover:SetAllPoints()
    Gradient(f.hover, "HORIZONTAL", { 1, 0.82, 0.45, 0.14 }, { 1, 0.82, 0.45, 0.03 })
    f.hover:Hide()
    f:SetScript("OnEnter", function(self)
        self.hover:SetShown(self.go ~= nil)
        if onEnter then onEnter(self) end
    end)
    f:SetScript("OnLeave", function(self)
        self.hover:Hide()
        GameTooltip:Hide()
    end)
    f:SetScript("OnClick", function(self)
        if not self.go then return end
        ns.Sound("IG_MAINMENU_OPTION_CHECKBOX_ON")
        if type(self.go) == "function" then self.go() else ns.Go(self.go[1], self.go[2]) end
    end)
end

local BUILD, Column = {}, {}
Column.__index = Column

function BUILD.banner(parent)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(W, BANNER_H)
    f.setDungeon = ns.Banner(f, 228)
    local line = Art(f, "BORDER", "ui-questtracker-secondary-objective-header")
    line:SetPoint("BOTTOM", 0, -9)
    line:SetWidth(W)
    f.portrait = ns.Portrait(f)
    f.portrait:SetSize(120, 60)
    f.portrait:SetPoint("BOTTOMLEFT", -6, 0)
    f.title = Text(f, "GameFontHighlightHuge")
    f.sub = Text(f, "GameFontHighlightSmall")
    f.value = Text(f, "GameFontHighlightHuge", "RIGHT")
    f.value:SetPoint("TOPRIGHT", -14, -13)
    f.under = Text(f, "GameFontHighlightSmall", "RIGHT")
    f.under:SetPoint("TOPRIGHT", -14, -40)
    for _, t in ipairs({ f.sub, f.under }) do t:SetTextColor(0.88, 0.82, 0.72) end
    return f
end

function BUILD.figure(parent)
    local f = CreateFrame("Button", nil, parent)
    f:SetSize(FOUR, FIGURE_H)
    f.name = Text(f, "GameFontHighlightSmall")
    f.name:SetPoint("TOPLEFT", 14, -6)
    f.value = Text(f, "GameFontHighlightLarge")
    f.value:SetPoint("TOPLEFT", 14, -19)
    f.sub = Text(f, "GameFontHighlightSmall")
    f.sub:SetPoint("TOPLEFT", 14, -39)
    f.sub:SetTextColor(MUTED[1], MUTED[2], MUTED[3])
    f.rule = f:CreateTexture(nil, "BACKGROUND")
    f.rule:SetPoint("TOPLEFT", 0, -8)
    f.rule:SetPoint("BOTTOMLEFT", 0, 6)
    f.rule:SetWidth(1)
    f.rule:SetColorTexture(1, 0.8, 0.5, 0.14)
    f.lit = f:CreateTexture(nil, "BACKGROUND", nil, 1)   -- the one the chart below shows
    f.lit:SetAllPoints()
    Gradient(f.lit, "VERTICAL", { 1, 0.72, 0.2, 0.20 }, { 1, 0.72, 0.2, 0 })
    f.foot = f:CreateTexture(nil, "BORDER")
    f.foot:SetPoint("BOTTOMLEFT")
    f.foot:SetPoint("BOTTOMRIGHT")
    f.foot:SetHeight(2)
    f.foot:SetColorTexture(1, 0.76, 0.25, 1)
    Hoverable(f, function(self) Tip(self, self.name:GetText(), self.tip) end)
    return f
end

function BUILD.section(parent)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(W, SECTION_H)
    local line = Art(f, "BACKGROUND", "ui-questtracker-secondary-objective-header")
    line:SetAllPoints()
    f.name = Text(f, "GameFontNormal")
    f.name:SetPoint("LEFT", 14, -1)
    f.value = Text(f, "GameFontHighlightSmall", "RIGHT")
    f.value:SetPoint("RIGHT", -12, -1)
    f.value:SetTextColor(0.75, 0.70, 0.62)
    function f.say(text) f.value:SetText(text or f.default) end   -- for a chart to read out under the mouse
    return f
end

function BUILD.row(parent)
    local f = CreateFrame("Button", nil, parent)
    f:SetSize(W - 8, ROW_H)
    f.bar = f:CreateTexture(nil, "BACKGROUND", nil, 1)
    f.bar:SetPoint("TOPLEFT", 4, -1)
    f.bar:SetPoint("BOTTOMLEFT", 4, 1)
    Gradient(f.bar, "HORIZONTAL", { 0.80, 0.42, 0.10, 0.10 }, { 1, 0.66, 0.20, 0.34 })
    f.value = Text(f, "GameFontHighlight", "RIGHT")
    f.value:SetPoint("RIGHT", -8, 0)
    f.mid = Text(f, "GameFontHighlightSmall", "RIGHT")
    f.mid:SetPoint("RIGHT", -92, 0)
    f.mid:SetTextColor(MUTED[1], MUTED[2], MUTED[3])
    f.name = Text(f, "GameFontHighlight")
    f.name:SetPoint("LEFT", 10, 0)
    Hoverable(f, function(self) Tip(self, self.name:GetText(), self.tip) end)
    return f
end

function BUILD.split(parent)
    local f = CreateFrame("Button", nil, parent)
    f:SetSize(W - 8, SPLIT_H)
    f.portrait = ns.Portrait(f)
    f.portrait:SetSize(64, 32)
    f.portrait:SetPoint("BOTTOMLEFT", -2, 1)
    f.name = Text(f, "GameFontHighlight")
    f.name:SetPoint("LEFT", 62, 0)
    f.name:SetWidth(96)
    f.time = Text(f, "GameFontHighlight", "RIGHT")
    f.time:SetPoint("TOPRIGHT", -8, -4)
    f.sub = Text(f, "GameFontHighlightSmall", "RIGHT")
    f.sub:SetPoint("BOTTOMRIGHT", -8, 4)
    f.value = Text(f, "GameFontHighlightSmall", "RIGHT")
    f.value:SetPoint("RIGHT", -74, 0)
    f.value:SetTextColor(0.80, 0.70, 0.50)
    f.icons = {}
    for i = 1, 4 do
        local b = CreateFrame("Button", nil, f)
        b:SetSize(22, 22)
        b:SetPoint("LEFT", 160 + (i - 1) * 29, 0)
        b.icon = ns.FramedIcon(b, 20)
        b.icon:SetPoint("CENTER")
        b:SetScript("OnEnter", function(self) ns.ItemTip(self, self.id) end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        b:SetScript("OnClick", function(self) ns.Go("loot", self.id) end)
        f.icons[i] = b
    end
    Hoverable(f)
    return f
end

function BUILD.item(parent)
    local f = CreateFrame("Button", nil, parent)
    f:SetSize(ITEM_W, ITEM_H)
    f.icon = ns.FramedIcon(f, 22)
    f.icon:SetPoint("LEFT", 10, 0)
    f.name = Text(f, "GameFontHighlightSmall")
    f.name:SetPoint("TOPLEFT", 41, -4)
    f.name:SetWidth(ITEM_W - 46)
    f.note = Text(f, "GameFontHighlightSmall")
    f.note:SetPoint("BOTTOMLEFT", 41, 4)
    f.note:SetTextColor(MUTED[1], MUTED[2], MUTED[3])
    f.value = Text(f, "GameFontHighlightSmall", "RIGHT")
    f.value:SetPoint("BOTTOMRIGHT", -10, 4)
    Hoverable(f, function(self) ns.ItemTip(self, self.id, self.tip) end)
    return f
end

function BUILD.more(parent)
    local f = CreateFrame("Button", nil, parent)
    f:SetSize(W - 8, 20)
    f.name = Text(f, "GameFontHighlightSmall", "CENTER")
    f.name:SetPoint("CENTER")
    f.name:SetTextColor(0.80, 0.70, 0.50)
    Hoverable(f)
    return f
end

function BUILD.picture(parent)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(325, 280)
    f.picture = f:CreateTexture(nil, "ARTWORK")
    f.picture:SetAllPoints()
    f.picture:SetTexCoord(0.01, 0.77, 0, 0.66)
    return f
end

function BUILD.note(parent)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(W - 8, 20)
    f.name = Text(f, "GameFontHighlightSmall", "CENTER")
    f.name:SetPoint("CENTER")
    f.name:SetTextColor(MUTED[1], MUTED[2], MUTED[3])
    return f
end

------------------------------------------------------------------------
-- The column
------------------------------------------------------------------------

-- The next free piece of a kind.
function Column:Get(kind)
    local pool, i = self.pools[kind], (self.used[kind] or 0) + 1
    if not pool then pool = {}; self.pools[kind] = pool end
    self.used[kind] = i
    if not pool[i] then pool[i] = BUILD[kind](self.inner) end
    pool[i]:ClearAllPoints()
    pool[i]:Show()
    return pool[i]
end

function Column:Next(kind, height)   -- placed at the bottom of the column
    local f = self:Get(kind)
    f:SetPoint("TOP", 0, -self.y)
    self.y = self.y + height
    return f
end

-- { title, sub, value, under, boss }
function Column:Banner(b)
    local f = self:Next("banner", BANNER_H + 8)
    f.setDungeon(ns.Shown())
    local x = b.boss and 108 or 14
    f.portrait:SetShown(b.boss ~= nil)
    if b.boss then f.portrait:Set(b.boss) end
    f.title:ClearAllPoints()
    f.title:SetPoint("TOPLEFT", x, -12)
    f.title:SetWidth(W - x - (b.value and 120 or 14))
    f.title:SetFontObject("GameFontHighlightHuge")
    f.title:SetText(b.title)
    if f.title:IsTruncated() then f.title:SetFontObject("GameFontHighlightMed2") end   -- long names
    f.title:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
    f.sub:ClearAllPoints()
    f.sub:SetPoint("TOPLEFT", x, -40)
    f.sub:SetText(b.sub or "")
    f.value:SetText(b.value or "")
    f.under:SetText(b.under or "")
end

-- Four side by side: { name, value, sub, tip, go, on }
function Column:Figures(figures)
    for i, t in ipairs(figures) do
        local f = self:Get("figure")
        f:SetPoint("TOPLEFT", (i - 1) * FOUR, -self.y)
        f.name:SetText(t[1])
        f.value:SetText(t[2] or "-")
        f.sub:SetText(t[3] or "")
        f.tip, f.go = t[4], t[5]
        f.rule:SetShown(i > 1)
        f.lit:SetShown(t[6] == true)
        f.foot:SetShown(t[6] == true)
        f.name:SetTextColor(t[6] and GOLD[1] or 0.80, t[6] and GOLD[2] or 0.72, t[6] and GOLD[3] or 0.58)
        f.hover:Hide()
    end
    self.y = self.y + FIGURE_H + 4
end

function Column:Section(name, value)
    self.y = self.y + 4
    local f = self:Next("section", SECTION_H + 4)
    f.name:SetText(name)
    f.default = value or ""
    f.value:SetText(f.default)
    return f
end

-- { mid, share (0 to 1, for the bar behind it), tip, go }
function Column:Row(name, value, o)
    o = o or {}
    local f = self:Next("row", ROW_H)
    f.name:SetText(name)
    f.name:SetWidth(o.mid and 215 or 300)
    f.value:SetText(value or "")
    f.mid:SetText(o.mid or "")
    f.bar:SetShown((o.share or 0) > 0.004)
    f.bar:SetWidth(math.max(1, (o.share or 0) * (W - 16)))
    f.tip, f.go = o.tip, o.go
    f.hover:Hide()
end

-- A boss: { boss, time, sub, worth, items, go }
function Column:Split(b)
    local f = self:Next("split", SPLIT_H)
    f.portrait:Set(b.boss)
    f.name:SetText(b.boss.short)
    f.time:SetText(b.time)
    f.sub:SetText(b.sub or "")
    f.value:SetText(b.worth > 0 and Short(b.worth) or "")
    for i, icon in ipairs(f.icons) do
        icon:SetShown(b.items[i] ~= nil)
        if b.items[i] then
            icon.id = b.items[i].id
            icon.icon:SetTexture(ns.ItemIcon(icon.id))
        end
    end
    f.go = { "bosses", b.boss.key }
    f.hover:Hide()
end

-- A list that starts short: how many of `n` to show, and after them a line that
-- shows the rest. `key` tells one list from another.
function Column:Limit(key, n, most) return (self.open[key] or n <= most + 1) and n or most end
function Column:More(key, n, shown)
    if shown >= n then return end
    local f = self:Next("more", 22)
    f.name:SetText(("Show all %d"):format(n))
    f.go = function()
        self.open[key] = true
        ns.Redraw()
    end
    f.hover:Hide()
end

-- Two to a line: { id, note, value, dim, tip }
function Column:Items(key, items, most)
    local shown = self:Limit(key, #items, most or 8)
    for i = 1, shown do
        local it = items[i]
        local f, col = self:Get("item"), (i - 1) % 2
        f:SetPoint("TOPLEFT", 2 + col * ITEM_W, -self.y)
        local color = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[ns.Quality(it.id)]
        f.icon:SetTexture(ns.ItemIcon(it.id))
        f.icon:SetDesaturated(it.dim or false)
        f.icon:SetAlpha(it.dim and 0.5 or 1)
        f.name:SetText(ns.ItemName(it.id))
        f.name:SetTextColor(color and color.r or 1, color and color.g or 1, color and color.b or 1)
        f.name:SetAlpha(it.dim and 0.5 or 1)
        f.note:SetText(it.note or "")
        f.value:SetText(it.value or "")
        f.id, f.tip, f.go = it.id, it.tip, not it.dim and { "loot", it.id } or nil
        f.hover:Hide()
        if col == 1 or i == shown then self.y = self.y + ITEM_H end
    end
    self:More(key, #items, shown)
end

function Column:Picture()
    self:Next("picture", 296).picture:SetTexture(ns.Shown().picture)
end

function Column:Note(text)
    self:Next("note", 24).name:SetText(text)
end

function Column:Begin()
    self.y, self.used = 0, {}
end

function Column:End()
    for kind, pool in pairs(self.pools) do
        for i = (self.used[kind] or 0) + 1, #pool do pool[i]:Hide() end
    end
    self.fresh = false
    self.inner:SetHeight(math.max(self.y, 1))
    local height = self.frame:GetHeight()
    self.range = math.max(0, self.y - height)
    self.bar:SetVisibleExtentPercentage(self.y > 0 and math.min(1, height / self.y) or 1)
    self.bar:SetPanExtentPercentage(self.range > 0 and math.min(1, WHEEL / self.range) or 1)
    self:ScrollTo(self.scroll)
end

function Column:ScrollTo(y)
    y = math.max(0, math.min(y, self.range))
    self.bar:SetScrollPercentage(self.range > 0 and y / self.range or 0)   -- scrolls through OnScroll
end

-- `fresh` is true while a page is drawn for the first time, when charts may move.
function ns.NewColumn(parent, x, top, bottom)
    local self = setmetatable({ pools = {}, used = {}, open = {}, fresh = true, y = 0, scroll = 0, range = 0 }, Column)
    local f = CreateFrame("ScrollFrame", nil, parent)
    f:SetPoint("TOPLEFT", x, -top)
    f:SetPoint("BOTTOMRIGHT", parent, "BOTTOMLEFT", x + W, bottom)
    self.frame = f
    self.inner = CreateFrame("Frame", nil, f)
    self.inner:SetSize(W, 1)
    f:SetScrollChild(self.inner)
    self.bar = ns.ScrollBar(parent, function(fraction)
        self.scroll = fraction * self.range
        f:SetVerticalScroll(self.scroll)
    end)
    self.bar:SetPoint("TOPLEFT", f, "TOPRIGHT", 5, -2)
    self.bar:SetPoint("BOTTOMLEFT", f, "BOTTOMRIGHT", 5, 2)
    f:EnableMouseWheel(true)
    f:SetScript("OnMouseWheel", function(_, delta) self:ScrollTo(self.scroll - delta * WHEEL) end)
    return self
end

------------------------------------------------------------------------
-- The charts: gold over time as a smooth line, runs side by side as bars, and where
-- the gold came from as one divided bar. Pointing at one reads it out in its
-- heading, through `say`.
------------------------------------------------------------------------

local ART = "Interface/AddOns/DungeonFarmStats/Art/"
local WIDTH = W - 8
local REVEAL = 0.7          -- seconds a new chart takes to appear, left to right

local function Plain(t)   -- drawn where it says, not moved to whole pixels: pieces then meet without gaps
    t:SetSnapToPixelGrid(false)
    t:SetTexelSnappingBias(0)
    return t
end

local function Ease(t) return 1 - (1 - math.min(1, t)) ^ 3 end

local function Nice(most)   -- copper between lines across a chart: two or three of them
    local unit = 100
    while true do
        for _, n in ipairs({ 1, 2, 5 }) do
            if most / (n * unit) <= 3.4 then return n * unit end
        end
        unit = unit * 10
    end
end

------------------------------------------------------------------------
-- The line. It is made of quads, textures whose corners are moved, so that each
-- piece joins the next exactly.
------------------------------------------------------------------------

local STEP = 3              -- units between the points it is drawn through
local GRID = 0.5            -- how strong the small print of a chart is
local FACE_W, FACE_H, FACE_GAP = 48, 24, 40

local KINDS = {   -- thickness is for lines; flat takes the middle of the texture
    band = { art = "stroke", layer = "BORDER", sub = 0, color = { 1, 0.74, 0.28, 0.13 }, flat = true },
    fill = { art = "fade", layer = "BORDER", sub = 1, color = { 1, 0.60, 0.14, 0.46 } },
    ghost = { art = "stroke", layer = "ARTWORK", sub = 1, color = { 0.90, 0.87, 0.82, 0.55 }, thickness = 2 },
    halo = { art = "stroke", layer = "ARTWORK", sub = 2, color = { 1, 0.60, 0.15, 0.16 }, thickness = 9, add = true },
    line = { art = "stroke", layer = "ARTWORK", sub = 3, color = { 1, 0.80, 0.34, 1 }, thickness = 3 },
}
local UPPER_LEFT, LOWER_LEFT, UPPER_RIGHT, LOWER_RIGHT = 1, 2, 3, 4   -- SetVertexOffset's corners

local function Piece(f, kind)
    local pool, i = f.pieces[kind], f.used[kind] + 1
    f.used[kind] = i
    if not pool[i] then
        local k = KINDS[kind]
        local t = Plain(f.plot:CreateTexture(nil, k.layer, nil, k.sub))
        t:SetTexture(ART .. k.art)
        t:SetVertexColor(k.color[1], k.color[2], k.color[3], k.color[4])
        if k.flat then t:SetTexCoord(0, 1, 0.5, 0.5) end
        if k.add then t:SetBlendMode("ADD") end
        pool[i] = t
    end
    pool[i]:Show()
    return pool[i]
end

local function Quad(t, ulx, uly, llx, lly, urx, ury, lrx, lry)
    local left, right = math.min(ulx, llx), math.max(urx, lrx)
    local bottom, top = math.min(lly, lry), math.max(uly, ury)
    t:SetPoint("BOTTOMLEFT", left, bottom)
    t:SetSize(math.max(0.01, right - left), math.max(0.01, top - bottom))
    t:SetVertexOffset(UPPER_LEFT, ulx - left, uly - top)
    t:SetVertexOffset(LOWER_LEFT, llx - left, lly - bottom)
    t:SetVertexOffset(UPPER_RIGHT, urx - right, ury - top)
    t:SetVertexOffset(LOWER_RIGHT, lrx - right, lry - bottom)
end

-- A smooth way through evenly spaced values that never overshoots them, so that gold
-- which only grows never seems to shrink: f(0) to f(#values - 1).
local function Smooth(values)
    local n, d, m = #values, {}, {}
    for i = 1, n - 1 do d[i] = values[i + 1] - values[i] end
    m[1], m[n] = d[1] or 0, d[n - 1] or 0
    for i = 2, n - 1 do m[i] = d[i - 1] * d[i] > 0 and 2 * d[i - 1] * d[i] / (d[i - 1] + d[i]) or 0 end
    return function(x)
        local i = math.max(1, math.min(n - 1, math.floor(x) + 1))
        if n < 2 then return values[1] or 0 end
        local t = math.max(0, math.min(1, x - i + 1))
        local a, b = values[i], values[i + 1]
        return a + t * (m[i] + t * (3 * (b - a) - 2 * m[i] - m[i + 1] + t * (2 * (a - b) + m[i] + m[i + 1])))
    end
end

-- The values as points on the plot, `reach` (0 to 1) of the way across it.
local function Points(f, values, reach)
    local at, xs, ys = Smooth(values), {}, {}
    local width = math.max(1, f.wide * reach)
    local n = math.max(1, math.ceil(width / STEP))
    for i = 0, n do
        xs[i + 1] = width * i / n
        ys[i + 1] = at((#values - 1) * i / n) / f.most * f.tall
    end
    return { x = xs, y = ys, n = n + 1, width = width }
end

local function Between(f, kind, top, low)   -- the area between two lines, or a line and the ground
    for i = 1, top.n - 1 do
        Quad(Piece(f, kind), top.x[i], top.y[i], top.x[i], low and low.y[i] or 0, top.x[i + 1], top.y[i + 1], top.x[i + 1], low and low.y[i + 1] or 0)
    end
end

local function Stroke(f, kind, p)
    local half, nx, ny = KINDS[kind].thickness / 2, {}, {}
    for i = 1, p.n do   -- across the line at each point, longer where it bends
        local a, b, c = math.max(1, i - 1), i, math.min(p.n, i + 1)
        local ux, uy, vx, vy = p.x[b] - p.x[a], p.y[b] - p.y[a], p.x[c] - p.x[b], p.y[c] - p.y[b]
        local u, v = math.sqrt(ux * ux + uy * uy), math.sqrt(vx * vx + vy * vy)
        if u == 0 then ux, uy, u = vx, vy, v elseif v == 0 then vx, vy, v = ux, uy, u end
        if u == 0 then ux, vx, u, v = 1, 1, 1, 1 end
        local x, y = -(uy / u + vy / v), ux / u + vx / v
        local len = math.sqrt(x * x + y * y)
        local long = half * math.min(1.6, 2 / len) / len
        nx[i], ny[i] = x * long, y * long
    end
    for i = 1, p.n - 1 do
        local j = i + 1
        Quad(Piece(f, kind), p.x[i] + nx[i], p.y[i] + ny[i], p.x[i] - nx[i], p.y[i] - ny[i], p.x[j] + nx[j], p.y[j] + ny[j], p.x[j] - nx[j], p.y[j] - ny[j])
    end
end

local function HeightAt(p, x)
    if not p or x > p.width + 0.5 then return end
    local i = math.max(1, math.min(p.n - 1, math.floor(x / p.width * (p.n - 1)) + 1))
    local t = math.max(0, math.min(1, (x - p.x[i]) / (p.x[i + 1] - p.x[i])))
    return p.y[i] + (p.y[i + 1] - p.y[i]) * t
end

local function Dot(parent, size, r, g, b, sub)
    local t = Plain(parent:CreateTexture(nil, "OVERLAY", nil, sub))
    t:SetTexture(ART .. "dot")
    t:SetSize(size, size)
    t:SetVertexColor(r, g, b, 1)
    return t
end

local function Small(parent, justify)
    local t = Text(parent, "GameFontHighlightSmall", justify)
    t:SetTextColor(0.65, 0.60, 0.53)
    return t
end

local function BuildMark(f)
    local m = { stem = f.plot:CreateTexture(nil, "ARTWORK", nil, 0), face = ns.Portrait(f.plot), ring = Dot(f.plot, 11, 0.07, 0.04, 0.03, 1), dot = Dot(f.plot, 7, 1, 0.86, 0.50, 2) }
    m.stem:SetWidth(1)
    m.stem:SetColorTexture(1, 0.86, 0.6, 0.22)
    m.face:SetSize(FACE_W, FACE_H)
    function m:SetShown(v) for _, part in ipairs({ self.stem, self.face, self.ring, self.dot }) do part:SetShown(v) end end
    return m
end

-- Boss portraits under the line, each below its kill but never on top of another.
local function DrawMarks(f, marks, span)
    table.sort(marks, function(a, b) return a.t < b.t end)
    local at, room = {}, f.wide - FACE_W / 2
    local gap = math.min(FACE_GAP, room / math.max(1, #marks))
    for i, m in ipairs(marks) do at[i] = math.max(m.t / span * f.wide, i > 1 and at[i - 1] + gap or FACE_W / 2 - 8) end
    for i = #marks, 1, -1 do at[i] = math.min(at[i], i < #marks and at[i + 1] - gap or room) end
    for i = 1, math.max(#marks, #f.marks) do
        local m = marks[i]
        if m and not f.marks[i] then f.marks[i] = BuildMark(f) end
        local mark = f.marks[i]
        mark:SetShown(m ~= nil)
        if m then
            local x = math.min(f.wide, m.t / span * f.wide)
            local y = HeightAt(f.line, x) or 0
            m.x = x
            if x > f.line.width - 5 then f.finish:Hide() end
            mark.stem:SetPoint("BOTTOM", f.plot, "BOTTOMLEFT", x, 0)
            mark.stem:SetHeight(math.max(1, y))
            mark.ring:SetPoint("CENTER", f.plot, "BOTTOMLEFT", x, y)
            mark.dot:SetPoint("CENTER", f.plot, "BOTTOMLEFT", x, y)
            mark.face:Set(m.boss)
            mark.face:SetPoint("TOP", f.plot, "BOTTOMLEFT", at[i], -3)
        end
    end
end

local function DrawGrid(f, span)
    local step = Nice(f.most)
    for i = 1, math.max(#f.levels, 4) do
        local l, y = f.levels[i], i * step / f.most * f.tall
        local shown = y + 12 < f.tall
        if not l then
            l = { line = f.back:CreateTexture(nil, "BACKGROUND", nil, 1), text = Small(f.back) }
            l.line:SetColorTexture(1, 0.85, 0.65, 0.07)
            l.line:SetHeight(1)
            f.levels[i] = l
        end
        l.line:SetShown(shown)
        l.text:SetShown(shown)
        if shown then
            l.line:SetPoint("BOTTOMLEFT", 0, y)
            l.line:SetPoint("BOTTOMRIGHT", 0, y)
            l.text:SetPoint("BOTTOMLEFT", 2, y + 2)
            l.text:SetText(Short(i * step, 10))
            l.text:SetAlpha(GRID + 0.2)
        end
    end
    local minutes = 5
    while span / 60 / minutes > 6 do minutes = minutes * 2 end
    for i = 1, math.max(#f.ticks, 6) do
        local x = i * minutes * 60 / span * f.wide
        if not f.ticks[i] then f.ticks[i] = Small(f.back, "CENTER") end
        f.ticks[i]:SetShown(x < f.wide - 40)
        f.ticks[i]:SetPoint("BOTTOM", f.back, "BOTTOMLEFT", x, -f.under)
        f.ticks[i]:SetText(i * minutes .. "m")
    end
    f.last:SetText(Clock(span))
end

local function Move(f, elapsed)   -- appearing, and following the mouse
    if f.age then
        f.age = f.age + elapsed
        f.clip:SetWidth(math.max(1, Ease(f.age / REVEAL) * f.full))
        if f.age >= REVEAL then f.age = nil end
    end
    if f.over then
        local x = GetCursorPosition() / f:GetEffectiveScale() - f.plot:GetLeft()
        x = math.max(0, math.min(f.line.width, x))
        for _, m in ipairs(f.c.marks or {}) do
            if math.abs(m.x - x) <= 5 then x = m.x end
        end
        if x ~= f.at then
            f.at = x
            local y, sec = HeightAt(f.line, x), x / f.wide * f.c.span
            f.hair:SetPoint("BOTTOM", f.plot, "BOTTOMLEFT", x, 0)
            f.glow:SetPoint("CENTER", f.plot, "BOTTOMLEFT", x, y)
            f.ring:SetPoint("CENTER", f.plot, "BOTTOMLEFT", x, y)
            f.dot:SetPoint("CENTER", f.plot, "BOTTOMLEFT", x, y)
            local boss
            for _, m in ipairs(f.c.marks or {}) do if m.x == x then boss = m.boss end end
            local ghost = HeightAt(f.ghost, x)
            f.c.say(f.c.read(sec, y / f.tall * f.most, ghost and ghost / f.tall * f.most, boss))
        end
    end
    if not f.age and not f.over then f:SetScript("OnUpdate", nil) end
end

local function Point(f, over)
    f.over, f.at = over, nil
    for _, part in ipairs({ f.hair, f.glow, f.ring, f.dot }) do part:SetShown(over) end
    if over then f:SetScript("OnUpdate", Move) else f.c.say() end
end

-- A chart of `w` by `h` with `under` left below it for portraits and times; without
-- `under` it is the bare line, as on the panel.
function ns.NewCurve(parent, w, h, under)
    local f = CreateFrame("Frame", nil, parent)
    f.full, f.wide, f.tall, f.under = w, w - 7, h, under or 0
    f:SetSize(w, h + f.under)
    f.pieces, f.used, f.marks, f.levels, f.ticks = {}, {}, {}, {}, {}
    for kind in pairs(KINDS) do f.pieces[kind] = {} end
    f.back = CreateFrame("Frame", nil, f)
    f.back:SetPoint("TOPLEFT")
    f.back:SetSize(w, h)
    local ground = f.back:CreateTexture(nil, "BACKGROUND", nil, 1)
    ground:SetPoint("BOTTOMLEFT")
    ground:SetPoint("BOTTOMRIGHT")
    ground:SetHeight(1)
    ground:SetColorTexture(1, 0.8, 0.5, 0.28)
    f.clip = CreateFrame("Frame", nil, f)
    f.clip:SetPoint("TOPLEFT")
    f.clip:SetSize(w, h + f.under)
    f.clip:SetClipsChildren(true)
    f.plot = CreateFrame("Frame", nil, f.clip)
    f.plot:SetPoint("TOPLEFT")
    f.plot:SetSize(f.wide, h)
    f.finish = Dot(f.plot, 7, 1, 0.86, 0.50, 0)
    if not under then return f end

    f.last = Small(f.back, "RIGHT")
    f.last:SetPoint("BOTTOMRIGHT", 0, -under)
    f.hair = f.plot:CreateTexture(nil, "ARTWORK", nil, 5)
    f.hair:SetSize(1, h)
    f.hair:SetColorTexture(1, 0.95, 0.85, 0.35)
    f.glow = Plain(f.plot:CreateTexture(nil, "OVERLAY", nil, 3))
    f.glow:SetTexture(ART .. "glow")
    f.glow:SetSize(44, 44)
    f.glow:SetVertexColor(1, 0.7, 0.25, 0.55)
    f.glow:SetBlendMode("ADD")
    f.ring, f.dot = Dot(f.plot, 13, 0.07, 0.04, 0.03, 4), Dot(f.plot, 9, 1, 0.95, 0.80, 5)
    for _, part in ipairs({ f.hair, f.glow, f.ring, f.dot }) do part:Hide() end
    f:EnableMouse(true)
    f:SetScript("OnEnter", function(self) Point(self, true) end)
    f:SetScript("OnLeave", function(self) Point(self, false) end)
    return f
end

-- c: line, and `reach` of it from 0 to 1 across the chart; ghost, ghostReach: a paler
-- line to compare with; low, high: a band; span: the seconds the chart is wide;
-- marks: { { t, boss }, ... }; read(sec, value, ghost value, boss): what to say there.
function ns.DrawCurve(f, c, appear)
    local most = 1
    for _, values in ipairs({ c.line, c.ghost or {}, c.high or {} }) do
        for _, v in ipairs(values) do most = math.max(most, v) end
    end
    f.c, f.most = c, most * 1.05
    for kind in pairs(KINDS) do f.used[kind] = 0 end
    f.line = Points(f, c.line, c.reach or 1)
    f.ghost = c.ghost and Points(f, c.ghost, c.ghostReach or 1)
    if c.high then Between(f, "band", Points(f, c.high, 1), Points(f, c.low, 1)) end
    Between(f, "fill", f.line)
    if f.ghost then Stroke(f, "ghost", f.ghost) end
    Stroke(f, "halo", f.line)
    Stroke(f, "line", f.line)
    for kind, pool in pairs(f.pieces) do
        for i = f.used[kind] + 1, #pool do pool[i]:Hide() end
    end
    f.finish:Show()
    f.finish:SetPoint("CENTER", f.plot, "BOTTOMLEFT", f.line.width, f.line.y[f.line.n])
    if f.under > 0 then
        DrawMarks(f, c.marks or {}, c.span)
        DrawGrid(f, c.span)
    end
    f.clip:SetWidth(f.full)
    if appear then
        f.age = 0
        f.clip:SetWidth(1)
        f:SetScript("OnUpdate", Move)
    end
    f.at = nil
end

local CURVE_H, CURVE_UNDER = 124, 42
function BUILD.curve(parent) return ns.NewCurve(parent, WIDTH, CURVE_H, CURVE_UNDER) end

function Column:Curve(c)
    self.y = self.y + 2
    ns.DrawCurve(self:Next("curve", CURVE_H + CURVE_UNDER + 6), c, self.fresh)
end

------------------------------------------------------------------------
-- Bars
------------------------------------------------------------------------

local BARS_H, BARS_UNDER = 62, 15
local BAR_STEP, BAR_W = 40, 20      -- at most: units from bar to bar, and wide
local DASH, DASH_STEP = 6, 10
local GROW, LAG = 0.35, 0.25        -- seconds a bar takes to grow, and the last starts after the first

local DIM = { { 0.30, 0.13, 0.04, 0.9 }, { 0.72, 0.46, 0.18, 1 } }
local LIT = { { 0.55, 0.22, 0.04, 0.95 }, { 1, 0.80, 0.32, 1 } }

local function Paint(b, lit)
    local c = (lit or b.best) and LIT or DIM
    Gradient(b.fill, "VERTICAL", c[1], c[2])
    b.cap:SetAlpha((lit or b.best) and 1 or 0.45)
end

local function BuildBar(f)
    local b = CreateFrame("Button", nil, f)
    b.fill = b:CreateTexture(nil, "ARTWORK")
    b.fill:SetPoint("BOTTOM")
    b.cap = b:CreateTexture(nil, "ARTWORK", nil, 1)
    b.cap:SetPoint("TOPLEFT", b.fill)
    b.cap:SetPoint("TOPRIGHT", b.fill)
    b.cap:SetHeight(1)
    b.cap:SetColorTexture(1, 0.92, 0.62, 1)
    b:SetScript("OnEnter", function(self)
        Paint(self, true)
        f.c.say(self.text)
    end)
    b:SetScript("OnLeave", function(self)
        Paint(self)
        f.c.say()
    end)
    b:SetScript("OnClick", function(self)
        ns.Sound("IG_MAINMENU_OPTION_CHECKBOX_ON")
        ns.Go("runs", self.run)
    end)
    return b
end

local function Grow(f, elapsed)
    f.age = f.age + elapsed
    local n = #f.c.bars
    for i = 1, n do
        f.bars[i].fill:SetHeight(math.max(1, f.bars[i].tall * Ease(math.max(0, f.age - LAG * i / n) / GROW)))
    end
    if f.age >= GROW + LAG then f:SetScript("OnUpdate", nil) end
end

function BUILD.bars(parent)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(WIDTH, BARS_H + BARS_UNDER)
    local ground = f:CreateTexture(nil, "BACKGROUND", nil, 1)
    ground:SetPoint("BOTTOMLEFT", 0, BARS_UNDER)
    ground:SetPoint("BOTTOMRIGHT", 0, BARS_UNDER)
    ground:SetHeight(1)
    ground:SetColorTexture(1, 0.8, 0.5, 0.28)
    f.bars = {}
    f.over = CreateFrame("Frame", nil, f)   -- the average, on top of the bars
    f.over:SetAllPoints()
    f.over:SetFrameLevel(f:GetFrameLevel() + 5)
    f.dashes = {}
    for i = 1, math.floor(WIDTH / DASH_STEP) do
        local dash = f.over:CreateTexture(nil, "OVERLAY")
        dash:SetSize(DASH, 1)
        dash:SetColorTexture(1, 0.97, 0.90, 0.6)
        f.dashes[i] = dash
    end
    f.first, f.last = Small(f), Small(f, "RIGHT")
    f.first:SetPoint("BOTTOMLEFT", 2, 0)
    return f
end

-- c: bars = { { v, run, text }, ... } oldest first, best (a run), average, say
function Column:Bars(c)
    self.y = self.y + 2
    local f = self:Next("bars", BARS_H + BARS_UNDER + 6)
    local n, most = #c.bars, c.average or 0
    for _, b in ipairs(c.bars) do most = math.max(most, b.v) end
    most = most > 0 and most * 1.04 or 1
    f.c = c
    local step = math.min(WIDTH / n, BAR_STEP)
    local wide = math.max(1, math.min(BAR_W, math.floor(step - 2.5)))
    for i = 1, math.max(n, #f.bars) do
        local b = c.bars[i]
        if b and not f.bars[i] then f.bars[i] = BuildBar(f) end
        local bar = f.bars[i]
        bar:SetShown(b ~= nil)
        if b then
            bar:SetPoint("BOTTOMLEFT", (i - 1) * step, BARS_UNDER + 1)
            bar:SetSize(step, BARS_H)
            bar.tall, bar.run, bar.text, bar.best = b.v / most * BARS_H, b.run, b.text, b.run == c.best
            bar.fill:SetSize(wide, math.max(1, bar.tall))
            Paint(bar)
        end
    end
    for i, dash in ipairs(f.dashes) do
        dash:SetShown(c.average ~= nil and (i - 1) * DASH_STEP + DASH <= n * step)
        if c.average then dash:SetPoint("BOTTOMLEFT", (i - 1) * DASH_STEP, BARS_UNDER + 1 + c.average / most * BARS_H) end
    end
    f.first:SetText(n > 0 and "Run " .. c.bars[1].run.id or "")
    f.last:SetText(n > 2 and "Run " .. c.bars[n].run.id or "")
    f.last:ClearAllPoints()
    f.last:SetPoint("BOTTOMRIGHT", f, "BOTTOMLEFT", n * step - 2, 0)
    f.age = 0
    f:SetScript("OnUpdate", self.fresh and Grow or nil)
    if self.fresh then Grow(f, 0) end
end

------------------------------------------------------------------------
-- Shares of a whole
------------------------------------------------------------------------

local SHARES_H, SHARE_GAP, CELL_H = 10, 2, 48
local INSET = 10

function BUILD.shares(parent)
    local f = CreateFrame("Frame", nil, parent)
    f:SetWidth(WIDTH)
    f.parts = {}
    return f
end

local function BuildPart(f)
    local p = { bar = f:CreateTexture(nil, "ARTWORK"), shine = f:CreateTexture(nil, "ARTWORK", nil, 1), key = f:CreateTexture(nil, "ARTWORK"),
                name = Text(f, "GameFontHighlightSmall"), value = Text(f, "GameFontHighlight"), share = Small(f) }
    p.name:SetTextColor(0.80, 0.72, 0.58)
    p.key:SetSize(7, 7)
    p.shine:SetPoint("TOPLEFT", p.bar)
    p.shine:SetPoint("BOTTOMRIGHT", p.bar)
    Gradient(p.shine, "VERTICAL", { 0, 0, 0, 0.35 }, { 1, 1, 1, 0.16 })
    return p
end

-- parts: { { name, value, color }, ... } in their own fixed order; text(value)
function Column:Shares(parts, text)
    local shown, whole = {}, 0
    for _, p in ipairs(parts) do
        if p[2] > 0 then shown[#shown + 1], whole = p, whole + p[2] end
    end
    self.y = self.y + 4
    local f = self:Next("shares", SHARES_H + CELL_H + 8)
    f:SetHeight(SHARES_H + CELL_H)
    local x, width, down = INSET, WIDTH - 2 * INSET - SHARE_GAP * (#shown - 1), SHARES_H + 9
    local cell = (WIDTH - INSET) / math.max(4, #shown)
    for i = 1, math.max(#shown, #f.parts) do
        local p = shown[i]
        if p and not f.parts[i] then f.parts[i] = BuildPart(f) end
        for _, piece in pairs(f.parts[i]) do piece:SetShown(p ~= nil) end
        if p then
            local part, long = f.parts[i], math.max(1, p[2] / whole * width)
            local left = INSET + (i - 1) * cell
            part.bar:SetPoint("TOPLEFT", x, 0)
            part.bar:SetSize(long, SHARES_H)
            part.bar:SetColorTexture(p[3][1], p[3][2], p[3][3], 1)
            part.key:SetPoint("TOPLEFT", left, -down - 2)
            part.key:SetColorTexture(p[3][1], p[3][2], p[3][3], 1)
            part.name:SetPoint("TOPLEFT", left + 12, -down)
            part.name:SetText(p[1])
            part.value:SetPoint("TOPLEFT", left, -down - 13)
            part.value:SetText(text(p[2]))
            part.share:SetPoint("TOPLEFT", left, -down - 28)
            local percent = p[2] / whole * 100
            part.share:SetText(percent < 1 and "under 1%" or math.floor(percent + 0.5) .. "%")
            x = x + long + SHARE_GAP
        end
    end
end
