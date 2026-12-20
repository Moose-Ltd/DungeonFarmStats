const O='ADDON.Toggle() Tick(1) ',centre='DungeonFarmStatsFrame.points = {} DungeonFarmStatsFrame:SetPoint("TOPLEFT", 240, -30) ';
const real='AUTO = false LiveNow() NOW = DarkIronLedgerDB.runs[#DarkIronLedgerDB.runs].start + 5000 DungeonFarmStatsDB = nil Boot() ';
const both=c=>`AUTO = false Both("${c}") `;
const side=i=>`Side(${i}) Tick(1) `,tab=i=>`Tab(${i}) Tick(1) `,to=n=>`DungeonFarmStatsFrame.column:ScrollTo(${n}) Tick(1) `;
const run=n=>`ADDON.Go("runs", BRD().runs[${n}]) Tick(1) `;
module.exports={
 all:real+O+centre,
 all2:real+O+centre+to(2000),
 day:real+O+centre+'Click(DungeonFarmStatsFrame.cards[1]) Tick(1) ',
 run:real+O+centre+run(14),
 run2:real+O+centre+run(14)+to(330),
 run3:real+O+centre+run(8)+to(2000),
 hover:real+O+centre+run(14)+'for _, f in ipairs(ALL) do if f.plot and f.under > 0 and f:IsVisible() then PointAt(f, 0.62) end end ',
 bosses:real+O+centre+tab(2),
 boss:real+O+centre+tab(2)+'ADDON.Go("bosses", "hurley") Tick(1) ',
 coffer:real+O+centre+tab(2)+'ADDON.Go("bosses", 160836) Tick(1) ',
 mobs:real+O+centre+tab(3),
 mob:real+O+centre+tab(3)+'Click(DungeonFarmStatsFrame.cards[1]) Tick(1) ',
 loot:real+O+centre+tab(4),
 item:real+O+centre+tab(4)+'Click(DungeonFarmStatsFrame.cards[2]) Tick(1) ',
 mara:both('MAGE')+O+centre,
 mararun:both('MAGE')+O+centre+'ADDON.Go("runs", FARM(349).runs[3]) Tick(1) ',
 marabosses:both('MAGE')+O+centre+tab(2)+'DungeonFarmStatsFrame.sides[2].scripts.OnEnter(DungeonFarmStatsFrame.sides[2]) Tick(1) ',
 zf:both('MAGE')+O+centre+side(2),
 zfmobs:both('MAGE')+O+centre+side(2)+tab(3),
 empty:'CLASS = "MAGE" DungeonFarmStatsDB = nil Boot() '+O+centre+side(3),
 hudzf:both('MAGE')+'Enter(209, "Zul\'Farrak") Hud("Start run 6") Run(200, 10) for _ = 1, 30 do FireEvent("PARTY_KILL") Loot(Mob(5646), 400, {}) end Boss2("theka") Boss2("antusul") Tick(1) ',
 hudbrd:real+'Enter() Hud("Start run 17") for i = 1, 60 do Run(7) Pick(9547, 300 + i * 9) end Run(5) FireEvent("BOSS_KILL", 231, "x") Run(1) Loot(Mob(9024), 2000, { { 11749, 1 } }) Run(5) ',
 hudmara:both('MAGE')+'Enter(349, "Foulspore Cavern") Run(2) Tick(1) ',
 toast:both('MAGE')+'Enter(349, "Foulspore Cavern") ADDON.StartRun() Run(600, 10) for _ = 1, 90 do FireEvent("PARTY_KILL") Loot(Mob(11790), 4000, {}) end Hud("Finish") Tick(1) ',
};
