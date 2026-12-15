"""Local Release regressions. Executes isolated decision helpers with synthetic inventory only."""
import json
import re
import shutil
import subprocess
import tempfile
from pathlib import Path

from lupa import LuaRuntime

ROOT = Path(__file__).resolve().parents[1]
SRC = ROOT / "src"
lua = LuaRuntime(unpack_returned_tuples=True)


def read(name):
    return (SRC / name).read_text(encoding="utf8")


def cut(text, start, end):
    a = text.index(start)
    return text[a:text.index(end, a)]


tasks = read("06_task_runner.lua")
world = read("07_world_tasks.lua")
ui = read("10_ui_builder.lua")
core = read("01_core_state.lua")
catalog = read("03_anim_catalog.lua")
audit = json.loads((ROOT / "audits/release-manual-evidence.json").read_text(encoding="utf8"))

# All cases use the same source functions as preview and final revalidation.
probe = lua.execute("""
local GearMaint, defs = {}, {}
local qs = {quests={}}
local data = {A={objectives={{item="WaterloggedBoot"}}}}
local LS = {ps=function() return qs end, shared=function(name)
    if name=="QuestData" then return data end
    return {Items=defs}
end}
""" + cut(tasks, "local NEVER_SELL_IDS", "local function countHealingPotions")
    + cut(tasks, "local function isSingleItem", "function GearMaint.sellAtShop") + """
local function test(id, sell, fish, count, fallback, locked)
    defs[id]={kind="Material",icon=fish and "fish" or "material",sell=sell}
    local item={id=id,uid=7,count=count,locked=locked}
    local inv={items={item},isEquipped=function() return false end}
    local list, est=GearMaint.getSafeSellables(inv, fallback)
    item.uid=8
    if #list>0 then assert(list[1].uid==7 and est==sell) else assert(est==0) end
    return #list
end
assert(test("CharredMess",1,false,1,false)==1)
assert(test("WaterloggedBoot",1,false,1,false)==1)
assert(test("WaterloggedBoot",1,false,2,false)==0)
assert(test("WaterloggedBoot",1,false,1,true,true)==0)
assert(test("WaterloggedBoot",36,false,1,false)==0)
assert(test("WaterloggedBoot",1,true,1,true)==0)
qs.quests.A={state="ready"}
assert(test("WaterloggedBoot",1,false,1,true)==0)
qs.quests={}
local saved=qs
qs=nil
assert(test("WaterloggedBoot",1,false,1,false)==0)
qs=saved
return test
""")
assert len(audit["fish"]) == 17 and len(audit["nonFishInputs"]) == 23
for group in ("fish", "nonFishInputs"):
    for ident, entry in audit[group].items():
        for fallback in (False, True):
            for count in (1, 2):
                assert probe(ident, int(entry["sell"]), group == "fish", count, fallback) == 0, ident
assert "sellAtShop" not in cut(tasks, "function GearMaint.tryRepairWeapon", "local function cumulativeXp")
assert "FireServer" not in cut(tasks, 'spawnLoop("QuestTrackerSync"', 'spawnLoop("AutoQuestRunner"')
print("PASS inventory: 17 fish + 23 ingredients protected, quest reservations, locked items, repair, tracker")

lua.execute(cut(tasks, "local function occupiedSlots", 'spawnLoop("BagCapacity"')
            + cut(tasks, "local function ordinaryGear", "local function tryAutoEquipBetterGear") + """
local items={{id="horse"},{id="horse"},{id="pet"}}
for i=1,118 do table.insert(items,{id="ore",count=99}) end
assert(occupiedSlots(items,{horse={kind="Mount"},pet={kind="Familiar"}})==118)
assert(occupiedSlots(items,{})==121)
local item={id="sword",uid=1}
local def={kind="Weapon"}
local tiers={ItemTier={},of=function() return "A" end}
assert(ordinaryGear(item,def,tiers))
assert(not ordinaryGear(item,def,nil))
tiers.ItemTier.sword="Z"
assert(not ordinaryGear(item,def,tiers))
tiers.ItemTier.sword=nil
tiers.of=function() return "Z" end
assert(not ordinaryGear(item,def,tiers))
tiers.of=function() error("not ready") end
assert(not ordinaryGear(item,def,tiers))
""")
print("PASS slots, Z tier and unknown weapon tiers")

lua.execute("""
local LS={ps=function() return {items=items} end}
local function getChar() return {GetAttribute=function(_,key) return held[key] end} end
held={}
""" + cut(world, "local rodIds", "function countFishInv") + """
for _,id in ipairs({""" + ",".join(json.dumps(x) for x in audit["rod"]) + """}) do
    items={{uid=7,id=id}}
    assert(findRodUidInInv()==7)
end
items={}
assert(select(2,findRodUidInInv())=="loading")
items={{id="OakRod"}}
assert(select(2,findRodUidInInv())=="unknown")
items={{id="Other",uid=1}}
assert(select(2,findRodUidInInv())=="none")
items={{id="FishingRod",uid=1},{id="OakRod",uid=2}}
held={HeldItem="OakRod",HeldUid=2}
assert(findRodUidInInv()==2)
items={{id="Other",uid=1}}
assert(select(2,findRodUidInInv())=="unknown")
""")
assert len(audit["rod"]) == 7
print("PASS 7 rods, held priority, incomplete inventory and loading")

lua.execute("""
local inv={items={{id="A",uid=1,count=15},{id="B",uid=2,count=1}}}
local cfg={}
local data={Items={A={kind="Material"},B={kind="Material"}}}
local LS={ps=function() return inv end, shared=function(name)
    if name=="BazaarConfig" then return cfg end
    return data
end}
local ClientCtx={BAZAAR_ORE_WHITELIST={A=true,B=true}}
local S={gather={bazaarItems={A=true,B=true},bazaarTriggerCnt=15}}
math.clamp=function(x,a,b) return math.min(b,math.max(a,x)) end
""" + cut(world, "local function getEligibleBazaarOreStacks", "local function runBazaarOreSell") + """
assert(#getEligibleBazaarOreStacks(false)==0)
cfg.whyNot=function() error("unknown") end
assert(#getEligibleBazaarOreStacks(false)==0)
cfg.whyNot=function() return "denied" end
assert(#getEligibleBazaarOreStacks(true)==0)
cfg.whyNot=function() return nil end
local first=getEligibleBazaarOreStacks(false)
assert(#first==1 and #getEligibleBazaarOreStacks(true)==2)
local function current() return stillEligible(first[1],getEligibleBazaarOreStacks(true)) end
assert(current())
inv.items[1].count=3
assert(not current())
inv.items[1].count=15
inv.items[1].locked=true
assert(not current())
inv.items[1].locked=false
S.gather.bazaarItems.A=false
assert(not current())
assert(listingQuote(150,2,cfg)==nil)
local gross,fee=listingQuote(300,1,cfg)
assert(gross==300 and fee==25)
gross,fee=listingQuote(301,3,cfg)
assert(gross==903 and fee==28)
""")
print("PASS Bazaar: deny on validator failure, per-ore threshold, stale stack, prices and fees")

lua.execute("""
local ClientCtx={MarketPrices={items={}},BazaarState={activeListings=1,maxListings=10,slotsFresh=true}}
table.clear=function(tbl) for key in pairs(tbl) do tbl[key]=nil end end
local canReadSlots=false
local baz={InvokeServer=function(_,op)
    if op=="Browse" then return {ok=true,groups={},version=2} end
    if not canReadSlots then error("timeout") end
    return {ok=true,listings={{},{}},max=10}
end}
local LS={getRemotes=function() return {BazaarRequest=baz} end}
local function getHRP() end
local function findBazaarBoardPos() end
""" + cut(world, "local refreshRevision", "ClientCtx.refreshBazaarPrices =") + """
assert(not refreshBazaarPrices(false))
assert(ClientCtx.MarketPrices.version==2 and not ClientCtx.BazaarState.slotsFresh)
canReadSlots=true
assert(refreshBazaarPrices(false))
assert(ClientCtx.BazaarState.slotsFresh and ClientCtx.BazaarState.activeListings==2)
""")
print("PASS market refresh: fresh prices never imply fresh slots")

lua.execute("""
local S={level={enabled=true}}
local attrs={Level=1,XP=100}
local LocalPlayer={GetAttribute=function(_,name) return attrs[name] end}
local LV={startTime=1}
""" + cut(tasks, "local function cumulativeXp", "-- Listen to DailyEvent") + """
assert(cumulativeXp(3,0)-cumulativeXp(1,0)==720)
assert(cumulativeXp(3,20)-cumulativeXp(1,100)==640)
assert(not cumulativeXp(41,0) and not cumulativeXp(1,144))
for _,levelFirst in ipairs({true,false}) do
    attrs={Level=1,XP=100}
    LV={startTime=1}
    syncXpTelemetry(1)
    if levelFirst then attrs.Level=2 else attrs.XP=20 end
    syncXpTelemetry(2)
    attrs={Level=2,XP=20}
    syncXpTelemetry(3)
    assert(LV.totalXpGained==64)
    syncXpTelemetry(5)
    assert(LV.xpPerHour==57600)
    attrs={Level=1,XP=0}
    syncXpTelemetry(6)
    assert(LV.totalXpGained==0)
end
""")
print("PASS XP: multi-level, callback order, idle rate and level reset")

lua.execute(cut(read("02_action_loop.lua"), "local function readOpenSkill", "local function fireCombatRotation") + """
local sk={id="test"}
local hs={skillAt=function() return sk end}
assert(not readOpenSkill(hs,1))
hs.skillOpen=function() return false end
assert(not readOpenSkill(hs,1))
sk.skillOpen=true
assert(not readOpenSkill(hs,1))
hs.skillOpen=function() error("loading") end
assert(not readOpenSkill(hs,1))
hs.skillOpen=function(s) return s.id=="test" end
assert(readOpenSkill(hs,1))
sk.skillOpen=false
assert(not readOpenSkill(hs,1))
""")
print("PASS skill: missing, locked, error and conflicting validators")

lua.execute(cut(read("09_hud_lifecycle.lua"), "local function validWebhook", "function ClientCtx.sendWebhook") + """
assert(validWebhook("https://discord.com/api/webhooks/123/dummy_abc-123"))
assert(not validWebhook("https://discord.invalid/api/webhooks/123/dummy"))
assert(not validWebhook("http://discord.com/api/webhooks/123/dummy"))
assert(not validWebhook("https://discord.com/api/webhooks/123/.."))
assert(not validWebhook("https://discord.com/api/webhooks/123/dummy?x"))
""")
ignored = cut(ui, "SaveManager:SetIgnoreIndexes", "SaveManager:SetFolder")
keys = re.findall(r'(?:AddInput|AddToggle|AddDropdown)\("(Session\w+)"', ui)
assert len(keys) >= 14 and all(f'"{key}"' in ignored for key in keys)
for key in ("webhookEnabled", "autoBuyRod", "autoBuyTool", "autoRestock", "autoCookFish", "autoEatLuckFood"):
    assert not re.search(rf"\b{key}\s*=\s*true", core + ui)
assert 'SaveAutoloadConfig("MultiFish", "All")' not in ui
print("PASS session-only controls, no forced MultiFish autoload, local webhook validation")

lua.execute("""
local calls=0
local function httpRequest() calls=calls+1; return {StatusCode=429} end
local S={guard={webhookEnabled=true,webhookUrl="https://discord.com/api/webhooks/1/fake"},
         fish={webhookEnabled=true,webhookUrl=""},ui={hideName=true}}
local HttpService={JSONEncode=function(_,p) assert(#p.allowed_mentions.parse==0); return "dummy" end}
local game={PlaceId=0}
local task={spawn=function(fn) fn() end}
local ClientCtx={}
local function isAliveEpoch() return true end
local function regTask() end
""" + cut(read("09_hud_lifecycle.lua"), "local function validWebhook", "-- 2. FLOOR TRAVEL") + """
assert(not ClientCtx.sendWebhook("test","test",0,{channel="fish"}))
assert(calls==0)
assert(ClientCtx.sendWebhook("test","test",0))
assert(calls==1)
S.guard.webhookEnabled=false
assert(not ClientCtx.sendWebhook("test","test",0,{force=true}))
assert(calls==1)
""")
print("PASS webhook: no fallback, no group mentions, no forced sends, no blind retry")

lua.execute("""
local PE={logs={{seq=2,ev="HIT",att="Spider",src="Thread",match="unmatched",ping=120,state={snareMs=500,stunMs=0}},{seq=3,ev="PARRY",att="Spider",src="Bite",match="estimated",deltaMs=140}},logSeq=3,stats={hit=5,skip=12},skipReasons={["Outside queue range"]=12}}
local S={parry={}}
local ClientCtx={Version="test"}
local game={PlaceId=0,PlaceVersion=0}
local HttpService={JSONEncode=function(_,p)
    assert(p.schemaVersion==5 and p.retained==2 and p.firstSeq==2 and p.lastSeq==3 and p.dropped==1)
    assert(p.retainedStats.events.HIT==1 and p.stats.hit==5 and p.retainedStats.matches.estimated==1)
    assert(p.skipReasons["Outside queue range"]==12 and p.summary.hitBreakdown.total==1 and p.summary.hitBreakdown.whileSnared==1 and p.summary.hitBreakdown.highPing==1)
    assert(p.summary.byAttacker.Spider.hit==1 and p.summary.byAttacker.Spider.parry==1 and p.summary.byAttacker.Spider.hitPct==50)
    return "encoded"
end}
local writes=0
local function writefile() writes=writes+1 end
""" + cut(catalog, "function PE.exportLogsJSON", "-- 2. AUTO-LEARN") + """
assert(PE.exportLogsJSON()=="encoded")
HttpService.JSONEncode=function() error("bad value") end
assert(not PE.saveLogsToFile() and writes==0)
assert(PE.exportStatus():find("encoding failed") and writes==0)
""")
print("PASS telemetry: v5 summary/skipReasons, retained vs session, no overwrite when encoding fails")

# Exercise only a disposable one-file project, never overwrite the working bundle.
shell = shutil.which("pwsh") or shutil.which("powershell")
if shell:
    with tempfile.TemporaryDirectory() as temp:
        folder = Path(temp)
        shutil.copy2(ROOT / "build.ps1", folder)
        (folder / "src").mkdir()
        candidate = folder / "src/01.lua"
        output = folder / "main.lua"
        for source, valid in [("return true", True), ("if true then", False), ("return 42", True)]:
            candidate.write_text(source, encoding="utf8")
            run = subprocess.run([shell, "-NoProfile", "-ExecutionPolicy", "Bypass", "-File", str(folder / "build.ps1"), "-Quiet"],
                                 cwd=folder, capture_output=True)
            assert (run.returncode == 0) == valid, run.stderr
            assert output.read_text().strip() == (source if valid else "return true")
            assert not list(folder.glob("*.tmp"))
    print("PASS build: create, reject malformed source without replacing bundle, replace valid")
else:
    print("SKIP build regression: PowerShell unavailable")
