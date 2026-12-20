-- made-up runs, to see the window filled
local seed = 11
local function rnd() seed = (seed * 1103515245 + 12345) % 2147483648 return seed / 2147483648 end
local function int(a, b) return a + math.floor(rnd() * (b - a + 1)) end
local function any(t) return t[int(1, #t)] end
local POCKET = { 14047, 14047, 3928, 8952, 8766, 8950, 8932, 8953, 16885, 16885, 13444, 7909 }
local ROUTE = {
  { "Detention Block", 200, { 8890, 8891, 8892 }, 11, "gerstahn" },
  { "Blackrock Depths", 120, { 8893, 8894 }, 6 },
  { "Ring of the Law", 170, { 8916 }, 2, "ring" },
  { "Dark Iron Highway", 130, { 8889, 8893 }, 8 },
  { "Shadowforge City", 260, { 8902, 8904, 8895 }, 16, "fineous" },
  { "The Black Vault", 230, { 8912, 8913 }, 9, "stilgiss", "doomgrip" },
  { "The Black Anvil", 130, { 8909 }, 0, "incendius" },
  { "West Garrison", 280, { 8898, 8895, 8901 }, 18, "angerforge" },
  { "The Manufactory", 210, { 8897, 8899, 8900 }, 10, "argelmach" },
  { "The Grim Guzzler", 320, { 9545, 9547, 9554 }, 22, "hurley", "plugger", "phalanx" },
  { "Chamber of Enchantment", 150, { 8914, 8915 }, 8, "flamelash" },
}
function Boss(key)
  local b = ADDON.BOSS[key]
  if b.enc then FireEvent("BOSS_KILL", b.enc, b.name) end
  Run(int(4, 9), 5)
  local items = {} if #b.loot > 0 and rnd() > 0.15 then items[1] = { any(b.loot), 1 } end if rnd() > 0.5 then items[2 - (items[1] and 0 or 1)] = { 14047, int(2, 5) } end
  if key ~= "ring" or rnd() > 0.2 then Loot(Mob(b.npcs[1]), int(1200, 5200), items) end
end
function SimRun(pace, stop)
  Enter()
  for i, leg in ipairs(ROUTE) do
    if stop and i > stop then break end
    ROOM = leg[1]
    local sec, picks = leg[2] * pace * (0.85 + rnd() * 0.3), leg[4]
    for n = 1, math.max(1, picks) do
      STEALTH, COMBAT = rnd() > 0.35, rnd() > 0.7
      Run(sec / math.max(1, picks) * 0.9, 10)
      if picks > 0 then
        if rnd() > 0.08 then local it = {} if rnd() > 0.35 then it[1] = { any(POCKET), int(1, 2) } end Pick(any(leg[3]), int(250, 1150), it) else Cast(921) end
        if rnd() > 0.55 then FireEvent("PARTY_KILL") Loot(Mob(any(leg[3])), int(150, 900), rnd() > 0.5 and { { 14047, int(1, 3) } } or {}) end
      end
    end
    for k = 5, #leg do if rnd() > 0.12 then Boss(leg[k]) Run(int(20, 50), 10) end end
    if leg[1] == "The Black Vault" then for _ = 1, int(1, 4) do KEYS = KEYS + 1 FireEvent("BAG_UPDATE_DELAYED") KEYS = KEYS - 1 FireEvent("BAG_UPDATE_DELAYED") Loot(Object(160836), nil, { { any({ 11945, 11946 }), 1 }, { any({ 11937, 11938, 11940, 11941 }), 1 } }) Run(10, 10) end end
    if rnd() > 0.8 then FireEvent("PLAYER_DEAD") end
    if rnd() > 0.75 then Cast(1857) end
  end
  STEALTH, COMBAT = false, false
  for _ = 1, int(2, 7) do Loot("Item-5-0-16885", int(300, 2600), { { any({ 14047, 7909, 12799, 3928, 12800, 7910 }), 1 } }) Run(3) end
end
function Leave(gap) Exit() Run(20, 10) Reset() Run(gap - 20, 10) end
function History(n)
  DungeonFarmStatsDB = nil
  NOW = NOW - 86400 * 3 - 20000
  Boot()
  local left = n
  while left > 0 do
    for _ = 1, math.min(left, int(2, 4)) do SimRun(0.85 + rnd() * 0.4) Leave(int(55, 210)) left = left - 1 end
    Run(left > 0 and int(20000, 50000) or 10, 5000)
  end
end
-- runs of the other dungeons, for a class that kills: { room, seconds, mobs, how many, bosses... }
local OTHER = {
  [209] = { loot = { 4338, 8831, 4306, 7912, 3827 }, herbs = {}, legs = {
    { "Zul'Farrak", 160, { 5646, 5648, 5650, 7246 }, 24, "theka" }, { "Zul'Farrak", 90, { 8095, 8130, 8138 }, 10, "antusul" },
    { "Zul'Farrak", 220, { 7789, 7787, 7788, 8877, 7247 }, 46, "executioner", "nekrum", "sezzziz" }, { "Zul'Farrak", 80, { 5645, 5649 }, 8, "zumrah" },
    { "Zul'Farrak", 70, { 7268 }, 4, "velratha", "gahzrilla" }, { "Zul'Farrak", 60, { 7276 }, 3, "ukorz" } } },
  [349] = { loot = { 4338, 8846, 3827, 8831 }, herbs = { 142144, 142143, 142141 }, legs = {
    { "The Noxious Hollow", 150, { 12221, 12222, 12218 }, 22, "noxxion", "razorlash" }, { "Foulspore Cavern", 160, { 12219, 12220, 12224, 13142 }, 26, "gizlock" },
    { "Wicked Grotto", 120, { 11790, 11791, 11792 }, 15, "vyletongue" }, { "Poison Falls", 80, { 11793, 11794 }, 9, "celebras" },
    { "Earth Song Falls", 190, { 13323, 12207, 12206 }, 18, "landslide", "rotgrip" }, { "Zaetar's Grave", 90, { 11783, 11784 }, 6, "theradras" } } },
}
function Boss2(key)
  local b = ADDON.BOSS[key]
  if b.enc then FireEvent("ENCOUNTER_END", b.enc, b.name, 1, 1, 1) end
  Run(int(4, 9), 5)
  Loot(Mob(b.npcs[1]), int(900, 3200), rnd() > 0.1 and { { any(b.loot), 1 } } or {})
end
function Farm(map, pace)
  Enter(map) ADDON.StartRun()
  for _, leg in ipairs(OTHER[map].legs) do
    ROOM = leg[1]
    for n = 1, leg[4] do
      COMBAT = rnd() > 0.3
      Run(leg[2] * pace * (0.8 + rnd() * 0.4) / leg[4], 10)
      FireEvent("PARTY_KILL")
      if rnd() > 0.08 then Loot(Mob(any(leg[3])), int(60, 620), rnd() > 0.55 and { { any(OTHER[map].loot), int(1, 3) } } or {}) end
    end
    if #OTHER[map].herbs > 0 and rnd() > 0.3 then Cast(1235236) Run(3) Loot(Object(any(OTHER[map].herbs)), nil, { { any({ 8845, 8839, 8836 }), int(1, 3) } }) end
    for k = 5, #leg do if rnd() > 0.06 then Boss2(leg[k]) Run(int(10, 40), 10) end end
  end
  COMBAT = false
  if rnd() > 0.7 then FireEvent("PLAYER_DEAD") end
end
function Others(map, n) for _ = 1, n do Farm(map, 0.85 + rnd() * 0.4) Exit() Run(20, 10) Reset(map) Run(int(40, 160), 10) end end
function Both(class) CLASS = class or "MAGE" DungeonFarmStatsDB = nil NOW = NOW - 86400 Boot() AUTO = false Others(209, 5) Run(9000, 1000) Others(349, 5) end
