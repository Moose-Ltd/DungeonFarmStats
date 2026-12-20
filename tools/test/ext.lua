local R = getmetatable(UIParent)
function R:SetScrollChild(c) self.child, self.isScroll = c, true c.points = {} c:SetPoint("TOPLEFT", self, "TOPLEFT", 0, 0) end
function R:SetVerticalScroll(v) self.child:SetPoint("TOPLEFT", self, "TOPLEFT", 0, v) end
function R:RegisterUnitEvent(e) self.events[e] = true end
function R:SetDesaturated(v) assert(type(v) == "boolean", "SetDesaturated needs a boolean") self.grey = v end
function R:GetLeft() return (self:rect()) end
function R:GetTop() local _, _, _, t = self:rect() return t end
string.split = strsplit
TICKERS = {}
C_Timer.NewTicker = function(s, f) TICKERS[#TICKERS + 1] = { s = s, f = f } end
SOUNDS = {}
SOUNDKIT = setmetatable({}, { __index = function(_, k) return k end }) PlaySound = function(s) SOUNDS[#SOUNDS + 1] = s end
UnitLevel = function() return 60 end
MAP, KIND, ROOM = 0, "none", "Blackrock Mountain"
DUNGEONS = { [230] = "Blackrock Depths", [229] = "Blackrock Spire", [329] = "Stratholme", [209] = "Zul'Farrak", [349] = "Maraudon" }
GetInstanceInfo = function() return DUNGEONS[MAP] or "Azeroth", KIND, 1, "Normal", 5, 0, false, MAP, 0 end
GetMinimapZoneText = function() return ROOM end GetSubZoneText = function() return ROOM end
UnitAffectingCombat = function() return COMBAT == true end IsStealthed = function() return STEALTH == true end GetNumGroupMembers = function() return 0 end
IsShiftKeyDown = function() return SHIFT == true end
GetCVarBool = function() return false end
YES, NO, StaticPopupDialogs = "Yes", "No", {}
StaticPopup_Show = function(n, a, b, d) POPUP = { n, a, d } end
INSTANCE_RESET_SUCCESS = "%s has been reset."
TRANSFER_ABORT_TOO_MANY_INSTANCES = "You have entered too many instances recently."
SECRET = "SECRET" issecretvalue = function(v) return v == SECRET end
SetPortraitTextureFromCreatureDisplayID = function(t, id) t:SetTexture(134400) t.circle = true end
KEYS = 5 C_Item.GetItemCount = function() return KEYS end
SlashCmdList = {}
AURAS = {}
C_UnitAuras = { GetAuraDataByIndex = function(u, i) if COMBAT then error("Auras cannot be accessed when secret while tainted") end return AURAS[i] end }
C_Spell = { GetSpellName = function(id) return ({ [8613] = "Skinning", [10768] = "Skinning", [2575] = "Mining", [2366] = "Herbalism", [1235236] = "Herb Gathering", [921] = "Pick Pocket", [1856] = "Vanish", [1857] = "Vanish" })[id] or "Spell" .. id end }
CHAT = {} print = function(...) CHAT[#CHAT + 1] = table.concat({ ... }, " ") end
LOOT = {}
GetNumLootItems = function() return #LOOT end
GetLootSourceInfo = function(i) return LOOT[i].src, 1 end
GetLootSlotType = function(i) return LOOT[i].id and 1 or 2 end
LATE = {}
GetLootSlotLink = function(i) local id = LOOT[i] and LOOT[i].id return id and not LATE[id] and ("|cffffffff|Hitem:%d::::|h[%s]|h|r"):format(id, C_Item.GetItemNameByID(id) or "Thing " .. id) end
GetLootSlotInfo = function(i) local l = LOOT[i] return 1, "x", l.n or 0, nil, l.id and C_Item.GetItemQualityByID(l.id) or 0, l.locked or false end
function Open(src, coin, items) LOOT = {} if coin then LOOT[1] = { src = src } end for _, it in ipairs(items or {}) do LOOT[#LOOT + 1] = { src = src, id = it[1], n = it[2] or 1, locked = it[3] } end
  FireEvent("LOOT_READY") FireEvent("LOOT_OPENED") end
function Pay(c) MONEY_NOW = MONEY_NOW + c FireEvent("PLAYER_MONEY") end
function Take() for i, l in ipairs(LOOT) do if l.id and not l.locked then FireEvent("LOOT_SLOT_CLEARED", i) end end FireEvent("LOOT_CLOSED") end
function Loot(src, coin, items) Open(src, coin, items) if coin then Pay(coin) end Take() end
function Cast(id) FireEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "g", id) end
COPY, SPAWN = 100, 0
function Mob(npc) SPAWN = SPAWN + 1 return ("Creature-0-%d-%d-%d-%d-%d"):format(SPAWN * 7919 % 65536, MAP, SPAWN * 104729 % 16777216, npc or 8890, SPAWN) end
function Object(id) SPAWN = SPAWN + 1 return ("GameObject-0-%d-%d-%d-%d-%d"):format(SPAWN * 7919 % 65536, MAP, SPAWN * 104729 % 16777216, id, SPAWN) end
function Pick(npc, coin, items) Cast(921) Loot(Mob(npc), coin, items) end
function Timers() local keep, due = {}, {} for _, t in ipairs(TIMERS) do if t[1] <= CLOCK then due[#due + 1] = t else keep[#keep + 1] = t end end TIMERS = keep for _, t in ipairs(due) do t[2]() end end
function Run(sec, step) step = step or 1 local t = 0 while t < sec do local d = math.min(step, sec - t) t = t + d CLOCK = CLOCK + d NOW = NOW + d Timers() for _, k in ipairs(TICKERS) do k.f() end end end
function Enter(map, room) MAP, KIND, ROOM = map or 230, "party", room or "Detention Block" FireEvent("PLAYER_ENTERING_WORLD", false, false) end
function Exit() MAP, KIND, ROOM = 0, "none", "Blackrock Mountain" FireEvent("PLAYER_ENTERING_WORLD", false, false) end
function Reset(map) FireEvent("CHAT_MSG_SYSTEM", (DUNGEONS[map or 230]) .. " has been reset.") COPY = COPY + 1 end
FILES = { "Data", "Dungeons/BlackrockDepths", "Dungeons/ZulFarrak", "Dungeons/Maraudon", "Record", "Stats", "Widgets", "Views", "Window", "Hud", "Import" }
function Boot(login)
  for _, f in ipairs(ALL) do f.events = {} if f.parent == UIParent then f.shown = false end end
  TICKERS, TIMERS, ADDON = {}, {}, {}
  for _, name in ipairs(FILES) do local f, e = load(require("js").global.SRC[name], "@" .. name) if not f then error(e) end f("DungeonFarmStats", ADDON) end
  FireEvent("ADDON_LOADED", "DungeonFarmStats") FireEvent("PLAYER_ENTERING_WORLD", (BOOT or { true, false })[1], (BOOT or { true, false })[2])
end
function Logout() FireEvent("PLAYER_LOGOUT") end
function eq(a, b, what) if a ~= b then error(("%s: got %s, want %s"):format(what, tostring(a), tostring(b)), 2) end end
function Price(id) return select(11, C_Item.GetItemInfo(id)) end
function said(text) for _, l in ipairs(CHAT) do if l:find(text, 1, true) then return true end end return false end
function Click(f, b) f.scripts.OnClick(f, b or "LeftButton") end
function Tab(i) Click(_G["DungeonFarmStatsFrameTab" .. i]) end

GROUP, LEADER, GHOST = false, false, false
IsInGroup = function() return GROUP end UnitIsGroupLeader = function() return LEADER end UnitIsDeadOrGhost = function() return GHOST end
function Reload(sec) Logout() NOW = NOW + (sec or 5) BOOT = { false, true } Boot() end
function Relog(sec, room, copy) Logout() NOW = NOW + sec BOOT = { true, false } if copy then COPY = COPY + 1 end ROOM = nil Boot() Run(2) ROOM = "Blackrock Depths" Run(1) ROOM = room Run(2) end

UnitFullName = function() return "South", "Africa" end
function Got(enc, id, n, who) FireEvent("ENCOUNTER_LOOT_RECEIVED", enc, id, ("|cnIQ3:|Hitem:%d::::|h[%s]|h|r"):format(id, C_Item.GetItemNameByID(id) or "Thing " .. id), n or 1, who or "South Africa", "ROGUE") end

BUTTON_FILE = 130828
function Hud(text)
  local h = DungeonFarmStatsHud if not (h and h.shown) then return false end
  for _, b in ipairs({ h.start, h.buttons[1], h.buttons[2], h.buttons[3] }) do if b.shown and b.Text.text == text then b.scripts.OnEnter(b) Click(b) return true end end return false end
function Yes() local d = StaticPopupDialogs[POPUP[1]] d.OnAccept(nil, POPUP[3]) end
-- most tests are about what is recorded: walking in also presses Start
AUTO = true
local walk = Enter
function Enter(...) walk(...) if AUTO and MAP == 230 then ADDON.StartRun() end end

-- the saved data as the tests for Blackrock Depths see it: its runs, and what all dungeons share
function FARM(map) return setmetatable({}, { __index = function(_, k) local d = DungeonFarmStatsDB if k == "runs" or k == "sessions" or k == "ended" then return (d.farms[map] or { runs = {}, sessions = {} })[k] end return d[k] end }) end
function BRD() return FARM(230) end
CLASS = "ROGUE" UnitClass = function() return CLASS, CLASS, 4 end
function Side(i) Click(DungeonFarmStatsFrame.sides[i]) end
function R:SetFontObject(f) self.font = type(f) == "string" and assert(FONTS[f], f) or f end
function R:IsTruncated() local w = self.width or self.w return w ~= nil and w > 0 and self:natural() > w + 0.6 end

-- quads with moved corners, clipping and the mouse, for the charts
UPPER_LEFT_VERTEX, LOWER_LEFT_VERTEX, UPPER_RIGHT_VERTEX, LOWER_RIGHT_VERTEX = 1, 2, 3, 4
function R:SetVertexOffset(i, x, y) assert(i >= 1 and i <= 4) self.corners = self.corners or {} self.corners[i] = { x, y } end
function R:SetSnapToPixelGrid() end function R:SetTexelSnappingBias() end
function R:SetClipsChildren(v) self.clips = v end
MOUSE = { 0, 0 } GetCursorPosition = function() return MOUSE[1], MOUSE[2] end
function PointAt(f, fx, fy) local l, b, r, t = f:rect() MOUSE = { l + (r - l) * fx, b + (t - b) * (fy or 0.5) } if HOVERED and HOVERED ~= f then HOVERED:Fire("OnLeave") end HOVERED = f f:Fire("OnEnter") if f.scripts.OnUpdate then f.scripts.OnUpdate(f, 0.02) end end
for q, name in pairs({ [0] = "Poor", "Common", "Uncommon", "Rare", "Epic", "Legendary" }) do _G["ITEM_QUALITY" .. q .. "_DESC"] = name end
