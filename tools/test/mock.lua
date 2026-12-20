-- A small stand-in for the WoW frame API: enough layout, layering and templates to draw one window.
local js = require "js"
local W = js.global
strsplit = function(sep, s) local t = {} for p in (s .. sep):gmatch("(.-)" .. sep) do t[#t + 1] = p end return table.unpack(t) end
strtrim = function(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
unpack, tinsert = table.unpack, table.insert
math.atan2 = math.atan2 or function(y, x) return math.atan(y, x) end
NOW = NOW or 1797685000
local realdate, realtime = os.date, os.time
date = function(f, t) return realdate(f, math.floor(t or NOW)) end
time = function(t) if t then return realtime(t) end return NOW end
CLOCK = 1000
GetTime = function() return CLOCK end
issecretvalue = function() return false end
BreakUpLargeNumbers = function(n) local s = ("%d"):format(n) local r = s:reverse():gsub("(%d%d%d)", "%1,"):reverse() return (r:gsub("^,", "")) end
CreateColor = function(r, g, b, a) return { r = r, g = g, b = b, a = a or 1 } end
ITEM_QUALITY_COLORS = { [0] = CreateColor(.62, .62, .62), CreateColor(1, 1, 1), CreateColor(.12, 1, 0), CreateColor(0, .44, .87), CreateColor(.64, .21, .93) }
hooksecurefunc = function() end
SOUNDKIT, PlaySound = {}, function() end
UISpecialFrames = {}
UnitClass = function() return "Rogue", "ROGUE", 4 end
MONEY_NOW = 5000000
GetMoney = function() return MONEY_NOW end
TIMERS = {}
C_Timer = { After = function(s, f) TIMERS[#TIMERS + 1] = { CLOCK + s, f } end }
local function item(id) return W:itemInfo(id) end
C_Item = {
  GetItemInfo = function(id) local i = item(id) if i == js.null or not i then return nil end return i.name, nil, i.q, 1, 1, "", "", 1, "", i.icon, i.sell end,
  RequestLoadItemDataByID = function() end,
  GetItemIconByID = function(id) return item(id).icon end,
  GetItemQualityByID = function(id) return item(id).q end,
  GetItemNameByID = function(id) return item(id).name end,
  GetItemIDByGUID = function(g) return tonumber(g:match("(%d+)$")) end,
}
GetMinimapShape = function() return "ROUND" end
FONTS = { GameFontNormal = { 12, 1, .82, 0 }, GameFontHighlight = { 12, 1, 1, 1 }, GameFontDisable = { 12, .5, .5, .5 },
  GameFontNormalSmall = { 10, 1, .82, 0 }, GameFontHighlightSmall = { 10, 1, 1, 1 }, GameFontDisableSmall = { 10, .5, .5, .5 },
  GameFontNormalMed3 = { 14, 1, .82, 0 }, GameFontHighlightMed2 = { 14, 1, 1, 1 }, GameFontHighlightLarge = { 16, 1, 1, 1 }, GameFontHighlightHuge = { 20, 1, 1, 1 }, SystemFont_Shadow_Huge3 = { 25, 1, 1, 1 } }
for k, v in pairs(FONTS) do _G[k] = v end

-- regions ------------------------------------------------------------------
local R = {}  R.__index = R
local serial = 0
ALL = {}
local function new(kind, parent)
  serial = serial + 1
  local o = setmetatable({ kind = kind, parent = parent, points = {}, shown = true, alpha = 1, id = serial, children = {}, scripts = {}, events = {}, level = parent and (parent.level or 0) + 1 or 0 }, R)
  if parent then parent.children[#parent.children + 1] = o end
  ALL[#ALL + 1] = o
  return o
end
local nop = function() end
for _, n in ipairs({ "SetToplevel", "SetClampedToScreen", "SetMovable", "RegisterForDrag", "RegisterForClicks", "StartMoving", "StopMovingOrSizing", "SetFrameStrata", "SetID_", "SetPropagateMouseClicks" }) do R[n] = nop end
function R:SetID(i) self.idn = i end function R:GetID() return self.idn end
function R:EnableMouse(v) self.mouse = v ~= false end
function R:EnableMouseWheel() self.wheel = true end
function R:SetFrameLevel(l) local d = l - self.level self.level = l for _, c in ipairs(self.children) do if c.kind == "frame" and not c.fixed then c:SetFrameLevel(c.level + d) end end end
function R:GetFrameLevel() return self.level end
function R:SetPoint(p, a, b, c, d)
  local rel, rp, x, y
  if type(a) == "number" then rel, rp, x, y = self.parent, p, a, b
  elseif a == nil then rel, rp, x, y = self.parent, p, 0, 0
  elseif type(a) == "string" then rel, rp, x, y = self.parent, a, b, c
  else if type(b) == "number" then rel, rp, x, y = a, p, b, c else rel, rp, x, y = a, b or p, c, d end end
  self.points[p] = { rel, rp, x or 0, y or 0 }
end
function R:ClearAllPoints() self.points = {} end
function R:SetAllPoints(o) self.points = {} self:SetPoint("TOPLEFT", o or self.parent, "TOPLEFT", 0, 0) self:SetPoint("BOTTOMRIGHT", o or self.parent, "BOTTOMRIGHT", 0, 0) end
function R:SetSize(w, h) self.w, self.h = w, h end
function R:SetWidth(w) self.w = w end function R:SetHeight(h) self.h = h end
local HX = { LEFT = 0, RIGHT = 1 } local VY = { TOP = 1, BOTTOM = 0 }
local function frac(p) return p:find("LEFT") and 0 or p:find("RIGHT") and 1 or .5, p:find("TOP") and 1 or p:find("BOTTOM") and 0 or .5 end
function R:Text_() return self.text or "" end
function R:natural()
  if self.kind == "font" then
    local wrapw = self.wrap and self.w or 0
    local m = W:measure(self:Text_(), self.font[1], wrapw or 0, self.spacing or 0)
    return m.w, m.h
  end
  return 0, 0
end
function R:rect()   -- left, bottom, right, top; y up
  if self.root then return 0, 0, self.w, self.h end
  local xs, ys = {}, {}
  for p, a in pairs(self.points) do
    local l, b, r, t = a[1]:rect()
    local fx, fy = frac(a[2]) local px, py = frac(p)
    xs[px] = l + (r - l) * fx + a[3]
    ys[py] = b + (t - b) * fy + a[4]
  end
  local nw, nh = self.w, self.h
  if self.kind == "font" then local a, b = self:natural() nw = (nw and nw > 0) and nw or a nh = (nh and nh > 0) and nh or b end
  nw, nh = nw or 0, nh or 0
  local function solve(s, size)
    if s[0] and s[1] then return s[0], s[1] end
    if s[0] and s[.5] then return s[0], s[0] + 2 * (s[.5] - s[0]) end
    if s[0] then return s[0], s[0] + size end
    if s[1] then return s[1] - size, s[1] end
    if s[.5] then return s[.5] - size / 2, s[.5] + size / 2 end
    return 0, size
  end
  -- LEFT/RIGHT points give a centre y as well; a corner point wins over it
  if ys[.5] and (ys[0] or ys[1]) then ys[.5] = nil end
  if xs[.5] and (xs[0] or xs[1]) then xs[.5] = nil end
  local l, r = solve(xs, nw) local b, t = solve(ys, nh)
  return l, b, r, t
end
function R:GetWidth() if self.w and not (self.points.TOPLEFT and self.points.BOTTOMRIGHT) then return self.w end local l, _, r = self:rect() return r - l end
function R:GetHeight() if self.h and not (self.points.TOPLEFT and self.points.BOTTOMRIGHT) then return self.h end local _, b, _, t = self:rect() return t - b end
function R:GetCenter() local l, b, r, t = self:rect() return (l + r) / 2, (b + t) / 2 end
function R:GetEffectiveScale() return 1 end
function R:SetAlpha(a) self.alpha = a end
function R:IsShown() return self.shown end
function R:IsVisible() local o = self while o do if not o.shown then return false end o = o.parent end return true end
function R:Fire(n, ...) if self.scripts[n] then self.scripts[n](self, ...) end end
function R:Show() if not self.shown then self.shown = true self:Fire("OnShow") end end
function R:Hide() if self.shown then self.shown = false self:Fire("OnHide") end end
function R:SetShown(v) assert(type(v) == "boolean", "SetShown needs a boolean, got " .. type(v)) if v then self:Show() else self:Hide() end end
function R:SetScript(n, f) self.scripts[n] = f end function R:GetScript(n) return self.scripts[n] end
function R:RegisterEvent(e) self.events[e] = true end function R:UnregisterEvent(e) self.events[e] = nil end
function R:IsMouseOver() return HOVER == self end
-- textures
function R:CreateTexture(_, layer, _, sub) local t = new("tex", self) t.layer, t.sub = layer or "ARTWORK", sub or 0 return t end
function R:SetTexture(f) self.file, self.atlas, self.color = f, nil, nil end
function R:SetColorTexture(r, g, b, a) self.color, self.file, self.atlas = { r, g, b, a or 1 }, nil, nil end
function R:SetAtlas(a, size)
  local i = W:atlasInfo(a:lower()) assert(i ~= js.null and i, "no atlas " .. a)
  self.atlas, self.file, self.color = a:lower(), nil, nil
  if size then self.w, self.h = i.w, i.h end
end
function R:SetGradient(o, a, b) self.grad, self.across = { a, b }, o == "HORIZONTAL" end
function R:SetTexCoord(l, r, t, b) self.tc = { l, r, t, b } end
function R:SetVertexColor(r, g, b, a) self.vc = { r, g, b, a or 1 } end
function R:SetBlendMode(m) self.blend = m end
function R:SetMask() self.circle = true end
-- font strings
function R:CreateFontString(_, layer, font) local t = new("font", self) t.layer, t.sub = layer or "ARTWORK", 0 t.font = assert(FONTS[font], "font " .. tostring(font)) t.justify = "CENTER" return t end
function R:SetFontObject(f) self.font = f end
function R:SetText(s) if self.kind == "frame" then if self.Text then self.Text:SetText(s) end return end self.text = s end
function R:GetText() return self.text end
function R:SetJustifyH(j) self.justify = j end function R:SetWordWrap(v) self.wrap = v end function R:SetSpacing(n) self.spacing = n end
function R:SetTextColor(r, g, b, a) self.tcol = { r, g, b, a or 1 } end
function R:GetStringWidth() return (self:natural()) end
-- buttons
for _, n in ipairs({ "Normal", "Pushed", "Disabled", "Highlight" }) do
  R["Set" .. n .. "Texture"] = function(self, f, blend) local t = self:CreateTexture(nil, n == "Highlight" and "HIGHLIGHT" or "ARTWORK") t:SetTexture(f) t:SetAllPoints() t.blend = blend t.state = n self["st" .. n] = t end
end
function R:SetEnabled(v) self.disabled = not v end function R:Enable() self.disabled = false end function R:Disable() self.disabled = true end
function R:SetTitle(t) self.TitleContainer.TitleText:SetText(t) end
function R:SetPortraitToAsset(f) self.PortraitContainer.portrait:SetTexture(f) end

local T = {}
local function slice(f, atlas, pts, layer) local t = f:CreateTexture(nil, layer or "OVERLAY") t:SetAtlas(atlas, true) for _, p in ipairs(pts) do t:SetPoint(table.unpack(p)) end return t end
function T.PortraitFrameBaseTemplate(f)
  local n = new("frame", f) n:SetAllPoints() n.level, n.fixed = 500, true f.NineSlice = n
  local tl = slice(n, "UI-Frame-PortraitMetal-CornerTopLeft", { { "TOPLEFT", -13, 16 } })
  local tr = slice(n, "UI-Frame-Metal-CornerTopRight", { { "TOPRIGHT", 2, 16 } })
  local bl = slice(n, "UI-Frame-Metal-CornerBottomLeft", { { "BOTTOMLEFT", -13, -8 } })
  local br = slice(n, "UI-Frame-Metal-CornerBottomRight", { { "BOTTOMRIGHT", 2, -8 } })
  slice(n, "_UI-Frame-Metal-EdgeTop", { { "TOPLEFT", tl, "TOPRIGHT" }, { "TOPRIGHT", tr, "TOPLEFT" } }).tile = "h"
  slice(n, "_UI-Frame-Metal-EdgeBottom", { { "BOTTOMLEFT", bl, "BOTTOMRIGHT" }, { "BOTTOMRIGHT", br, "BOTTOMLEFT" } }).tile = "h"
  slice(n, "!UI-Frame-Metal-EdgeLeft", { { "TOPLEFT", tl, "BOTTOMLEFT" }, { "BOTTOMLEFT", bl, "TOPLEFT" } }).tile = "v"
  slice(n, "!UI-Frame-Metal-EdgeRight", { { "TOPRIGHT", tr, "BOTTOMRIGHT" }, { "BOTTOMRIGHT", br, "TOPRIGHT" } }).tile = "v"
  local pc = new("frame", f) pc:SetSize(1, 1) pc:SetPoint("TOPLEFT") pc.level, pc.fixed = 400, true f.PortraitContainer = pc
  pc.portrait = pc:CreateTexture(nil, "OVERLAY") pc.portrait:SetSize(62, 62) pc.portrait:SetPoint("TOPLEFT", -5, 7) pc.portrait.circle = true
  local tc = new("frame", f) tc:SetPoint("TOPLEFT", 58, -1) tc:SetPoint("TOPRIGHT", -24, -1) tc:SetHeight(20) tc.level, tc.fixed = 510, true f.TitleContainer = tc
  local tt = tc:CreateFontString(nil, "OVERLAY", "GameFontNormal") tt:SetPoint("TOP", 0, -5) tt:SetPoint("LEFT") tt:SetPoint("RIGHT") tc.TitleText = tt
  tt.points.LEFT = nil tt.points.RIGHT = nil
end
function T.UIPanelCloseButtonDefaultAnchors(f)
  f.level, f.fixed = 510, true f:SetSize(28, 28) f:SetPoint("TOPRIGHT", 0, 3)
  f:CreateTexture(nil, "ARTWORK"):SetAtlas("RedButton-Exit") f.children[1]:SetAllPoints()
  f:SetScript("OnClick", function(s) s.parent:Hide() end)
end
function T.PanelTabButtonTemplate(f)
  f.level = f.level + 4 f:SetSize(10, 32)
  f.parent.Tabs = f.parent.Tabs or {} table.insert(f.parent.Tabs, f)
  local function set(pre, names, lx, rx)
    f[names[1]] = slice(f, pre .. "-left", { { "TOPLEFT", lx, 0 } }, "BACKGROUND")
    f[names[2]] = slice(f, pre .. "-right", { { "TOPRIGHT", rx, 0 } }, "BACKGROUND")
    f[names[3]] = slice(f, "_" .. pre .. "-center", { { "TOPLEFT", f[names[1]], "TOPRIGHT" }, { "TOPRIGHT", f[names[2]], "TOPLEFT" } }, "BACKGROUND") f[names[3]].tile = "h"
  end
  set("uiframe-activetab", { "LeftActive", "RightActive", "MiddleActive" }, -1, 8)
  set("uiframe-tab", { "Left", "Right", "Middle" }, -3, 7)
  f.Text = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
end
-- MinimalScrollBar: the parts of ScrollBarMixin the module uses, after ScrollBar.lua
function T.MinimalScrollBar(f)
  f:SetWidth(8) f.pan, f.vis, f.pct = 0.1, 0, 0
  local track = new("frame", f) track:SetPoint("TOP", 0, -19) track:SetPoint("BOTTOM", 0, 19) track:SetWidth(8) f.Track = track
  local a = slice(track, "minimal-scrollbar-track-top", { { "TOPLEFT" } }, "ARTWORK")
  local b = slice(track, "minimal-scrollbar-track-bottom", { { "BOTTOMLEFT" } }, "ARTWORK")
  slice(track, "!minimal-scrollbar-track-middle", { { "TOPLEFT", a, "BOTTOMLEFT" }, { "BOTTOMRIGHT", b, "TOPRIGHT" } }, "ARTWORK")
  local thumb = new("frame", track) thumb:SetWidth(8) track.Thumb = thumb
  a = slice(thumb, "minimal-scrollbar-small-thumb-top", { { "TOPLEFT" } }, "ARTWORK")
  b = slice(thumb, "minimal-scrollbar-small-thumb-bottom", { { "BOTTOMLEFT" } }, "ARTWORK")
  slice(thumb, "minimal-scrollbar-small-thumb-middle", { { "TOPLEFT", a, "BOTTOMLEFT" }, { "BOTTOMRIGHT", b, "TOPRIGHT" } }, "ARTWORK")
  slice(f, "minimal-scrollbar-arrow-top", { { "TOP" } }, "BACKGROUND") slice(f, "minimal-scrollbar-arrow-bottom", { { "BOTTOM" } }, "BACKGROUND")
  function f:Update()
    local h = self.Track:GetHeight() local size = math.max(23, h * self.vis)
    thumb:SetHeight(size) thumb:SetPoint("TOP", track, "TOP", 0, -(h - size) * self.pct)
    local can = self.vis > 1e-6 and self.vis < 1 - 1e-6 thumb:SetShown(can) if self.hide then self:SetShown(can) end
  end
  function f:SetHideIfUnscrollable(v) self.hide = v self:Update() end
  function f:SetVisibleExtentPercentage(v) self.vis = math.max(0, math.min(1, v)) self:Update() end
  function f:SetPanExtentPercentage(v) self.pan = v end
  function f:RegisterCallback(e, fn, owner) assert(e == "OnScroll") self.cb = function(...) fn(owner, ...) end end
  function f:SetScrollPercentage(v) self.pct = math.max(0, math.min(1, v)) self:Update() if self.cb then self.cb(self.pct) end end
  function f:Step(d) self:SetScrollPercentage(self.pct + d * self.pan) end
end
function T.UIPanelButtonTemplate(f)
  f.w, f.h = 40, 22
  local function part(x, l, r) local t = f:CreateTexture(nil, "BACKGROUND") t:SetTexture(BUTTON_FILE) t:SetTexCoord(l, r, 0, 0.6875) t:SetSize(12, f.h) t.w = 12 return t end
  local a, b, c = part(0, 0, 0.09375), part(0, 0.53125, 0.625), part(0, 0.09375, 0.53125) a:SetPoint("TOPLEFT") a:SetPoint("BOTTOMLEFT") b:SetPoint("TOPRIGHT") b:SetPoint("BOTTOMRIGHT") c:SetPoint("TOPLEFT", a, "TOPRIGHT") c:SetPoint("BOTTOMRIGHT", b, "BOTTOMLEFT")
  f.Text = f:CreateFontString(nil, "OVERLAY", "GameFontNormal") f.Text:SetPoint("CENTER")
end
C_Texture = { GetAtlasInfo = function(a) local i = W:atlasInfo(a:lower()) if i == js.null or not i then return nil end return i end }
function PanelTemplates_SetNumTabs(p, n) p.numTabs = n for i = 2, n do p.Tabs[i]:SetPoint("TOPLEFT", p.Tabs[i - 1], "TOPRIGHT", 3, 0) end
  for _, t in ipairs(p.Tabs) do t:SetWidth(math.max(t.Left.w + t.Right.w, t.Text:GetStringWidth() + 20)) end end
function PanelTemplates_SetTab(p, id) p.selectedTab = id for i, t in ipairs(p.Tabs) do local on = i == id
  for _, k in ipairs({ "Left", "Middle", "Right" }) do t[k]:SetShown(not on) t[k .. "Active"]:SetShown(on) end
  t.disabled = on t.Text:SetTextColor(1, on and 1 or .82, on and 1 or 0) t.Text:SetPoint("CENTER", t, "CENTER", 0, on and -3 or 2) end end

UIParent = new("frame") UIParent.root, UIParent.w, UIParent.h = true, 1140, 690
Minimap = new("frame", UIParent) Minimap:SetSize(140, 140) Minimap:SetPoint("TOPRIGHT", 400, 0)
function CreateFrame(_, name, parent, template)
  local f = new("frame", parent) if not parent then f.w, f.h = 0, 0 end
  if name then _G[name] = f end
  if template then assert(T[template], "template " .. template)(f) end
  return f
end
-- tooltip: text only, recorded for the preview and tests
GameTooltip = { lines = {} }
function GameTooltip:SetOwner(o) self.owner, self.lines, self.shown = o, {}, false end
function GameTooltip:GetOwner() return self.owner end function GameTooltip:IsShown() return self.shown end
function GameTooltip:SetText(t, r, g, b) self.lines = { { t, nil, { r or 1, g or .82, b or 0 }, big = true } } end
function GameTooltip:AddLine(t, r, g, b, wrap) self.lines[#self.lines + 1] = { t, nil, { r or 1, g or .82, b or 0 }, wrap = wrap } end
function GameTooltip:AddDoubleLine(a, b, r, g, bb, r2, g2, b2) self.lines[#self.lines + 1] = { a, b, { r, g, bb }, { r2, g2, b2 } } end
function GameTooltip:SetHyperlink(l) self:SetText(l:match("%[(.-)%]"), 1, 1, 1) end
function GameTooltip:SetItemByID(i) self:SetText("item " .. i) end
function GameTooltip:Show() self.shown = true end function GameTooltip:Hide() self.shown = false end

-- draw list ------------------------------------------------------------------
local LAYER = { BACKGROUND = 1, BORDER = 2, ARTWORK = 3, OVERLAY = 4, HIGHLIGHT = 5 }
function DrawList()
  local out = {}
  local function walk(f, alpha)
    if not f.shown then return end
    alpha = alpha * f.alpha
    for _, c in ipairs(f.children) do
      if c.kind == "frame" then walk(c, alpha)
      elseif c.shown then
        local skip = c.state == "Disabled" and not f.disabled or c.state == "Normal" and f.disabled or c.state == "Pushed" or c.state == "Highlight" and HOVER ~= f
        if not skip then out[#out + 1] = { c, alpha * c.alpha, f.level } end
      end
    end
  end
  walk(UIParent, 1)
  table.sort(out, function(a, b)
    if a[3] ~= b[3] then return a[3] < b[3] end
    local x, y = a[1], b[1]
    if x.parent ~= y.parent then return x.parent.id < y.parent.id end
    if LAYER[x.layer] ~= LAYER[y.layer] then return LAYER[x.layer] < LAYER[y.layer] end
    if x.sub ~= y.sub then return x.sub < y.sub end
    if (x.kind == "font") ~= (y.kind == "font") then return y.kind == "font" end
    return x.id < y.id
  end)
  W:clearCanvas()
  for _, o in ipairs(out) do
    local c = o[1]
    local l, b, r, t = c:rect()
    local d = js.new(W.Object)
    d.x, d.y, d.w, d.h, d.alpha = l, UIParent.h - t, r - l, t - b, o[2]
    local sf, cl, cb, cr, ct = c.parent, -1e9, -1e9, 1e9, 1e9
    while sf do if sf.isScroll or sf.clips then local a, b2, c2, d2 = sf:rect() cl, cb, cr, ct = math.max(cl, a), math.max(cb, b2), math.min(cr, c2), math.min(ct, d2) end sf = sf.parent end
    if cl > -1e8 then d.cx, d.cy, d.cw, d.ch = cl, UIParent.h - ct, math.max(0, cr - cl), math.max(0, ct - cb) end
    if c.corners then
      local v, q = c.corners, js.new(W.Object)
      local function at(i, x, y) local o = v[i] or { 0, 0 } return x + o[1], UIParent.h - (y + o[2]) end
      local p = js.new(W.Array) local n = 0
      for i, xy in ipairs({ { l, t }, { l, b }, { r, t }, { r, b } }) do local x, y = at(i, xy[1], xy[2]) p[n], p[n + 1] = x, y n = n + 2 end
      local col = c.vc or { 1, 1, 1, 1 }
      q.p, q.file, q.r, q.gr, q.b, q.a, q.v0, q.v1, q.add = p, c.file, col[1] * 255, col[2] * 255, col[3] * 255, col[4] * o[2], c.tc and c.tc[3] or 0, c.tc and c.tc[4] or 1, c.blend == "ADD"
      q.cx, q.cy, q.cw, q.ch = d.cx, d.cy, d.cw, d.ch
      W:quad(q) goto continue
    end
    if c.kind == "font" then
      local col = c.tcol or { c.font[2], c.font[3], c.font[4], 1 }
      d.text, d.size, d.justify, d.wrap, d.spacing = c:Text_(), c.font[1], c.justify, c.wrap and true or false, c.spacing or 0
      d.color = ("rgb(%d,%d,%d)"):format(math.floor(col[1] * 255), math.floor(col[2] * 255), math.floor(col[3] * 255))
      if c:natural() > d.w + 0.6 and not c.wrap then TRUNCATED = TRUNCATED or {} TRUNCATED[c:Text_()] = true end
    else
      if c.atlas then d.atlas = c.atlas elseif c.grad then d.g1 = c.grad[1] and ("rgba(%d,%d,%d,%.3f)"):format(math.floor(c.grad[1].r * 255), math.floor(c.grad[1].g * 255), math.floor(c.grad[1].b * 255), c.grad[1].a)
        d.g2 = ("rgba(%d,%d,%d,%.3f)"):format(math.floor(c.grad[2].r * 255), math.floor(c.grad[2].g * 255), math.floor(c.grad[2].b * 255), c.grad[2].a)
      elseif c.color then d.fill = ("rgba(%d,%d,%d,%.3f)"):format(math.floor(c.color[1] * 255), math.floor(c.color[2] * 255), math.floor(c.color[3] * 255), c.color[4])
      elseif c.file then d.file = tostring(c.file) end
      if c.tc then d.tl, d.tr, d.tt, d.tb = c.tc[1], c.tc[2], c.tc[3], c.tc[4] end
      d.grey = c.grey or false
      if d.file and d.file:lower():find("dungeonfarmstats/art", 1, true) then
        local v = c.vc or { 1, 1, 1, 1 } d.own, d.owna = ("rgb(%d,%d,%d)"):format(math.floor(v[1] * 255), math.floor(v[2] * 255), math.floor(v[3] * 255)), v[4]
      elseif c.vc and (c.vc[1] < 1 or c.vc[2] < 1 or c.vc[3] < 1) then d.tint = ("rgb(%d,%d,%d)"):format(math.floor(c.vc[1] * 255), math.floor(c.vc[2] * 255), math.floor(c.vc[3] * 255)) end
      d.tile, d.blend, d.circle, d.across = c.tile, c.blend, c.circle or false, c.across or false
    end
    W:draw(d)
    ::continue::
  end
  W:flush()
end
function Tick(dt)
  CLOCK = CLOCK + dt
  for _, f in ipairs(ALL) do if f.kind == "frame" and f.scripts.OnUpdate and f:IsVisible() then f.scripts.OnUpdate(f, dt) end end
  local keep = {} for _, t in ipairs(TIMERS) do if t[1] <= CLOCK then t[2]() else keep[#keep + 1] = t end end TIMERS = keep
end
function FireEvent(e, ...) for _, f in ipairs(ALL) do if f.events[e] then f.scripts.OnEvent(f, e, ...) end end end

-- the parts of Core.lua the module uses
NS = { db = { lockpickButton = true } }
function NS.IsSecret() return false end function NS.Print(m) PRINTED = m end
function NS.ItemIDFrom(t) return tonumber(t:match("item:(%d+)")) end
function NS.ItemNameByID(id) return C_Item.GetItemNameByID(id) or ("item:" .. id) end
function NS.SafeRegisterEvent(f, e) f:RegisterEvent(e) end
function NS.NumBags() return 4 end
function NS:RegisterModule(m) MODULE = m end
