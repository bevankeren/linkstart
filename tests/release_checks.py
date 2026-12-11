from pathlib import Path
from lupa import LuaRuntime
s=(Path(__file__).resolve().parents[1]/'src/06_task_runner.lua').read_text(encoding='utf8')
lua=LuaRuntime()
lua.execute('local NEVER_SELL_IDS={} local MAX_JUNK_UNIT_SELL=35\n'+s[s.index('local function isProtectedMaterial'):s.index('local function countHealingPotions')]+"""
for _,k in ipairs({"Memory","Cape","Weapon","NewKind"}) do assert(isProtectedMaterial("x",{kind=k,sell=1})) end
assert(isProtectedMaterial("x",{kind="Material",memoryId="y",sell=1}))
assert(isProtectedMaterial("x",{kind="Material",sell=36}))
assert(not isProtectedMaterial("x",{kind="Material",sell=35}))
""")
f=lua.eval('function(v) local S={level={targetLevel=v}} '+s[s.index('local requested = tonumber(S.level.targetLevel)'):s.index('if myLevel >= targetLvl then')]+'return targetLvl end')
assert [f(v) for v in (0,20,40,100)]==[40,20,40,40]
print('PASS: protected categories, value boundary, level targets')

a=(Path(__file__).resolve().parents[1]/'src/02_action_loop.lua').read_text(encoding='utf8')
lua.execute(a[a.index('local function readOpenSkill'):a.index('local function fireCombatRotation')]+s[s.index('local function isSingleItem'):s.index('function GearMaint.getSafeSellables')]+"""
local hs={skillAt=function(n) if n==6 then error("invalid slot") end return {id="test",skillOpen=function() if n==2 then error("unknown") end return n==1 end} end}
assert(readOpenSkill(hs,1) and not readOpenSkill(hs,2) and not readOpenSkill(hs,3) and not readOpenSkill(hs,6))
assert(isSingleItem({count=1}) and isSingleItem({qty=1}))
assert(not isSingleItem({}) and not isSingleItem({count=2}) and not isSingleItem({count=1,qty=2}))
""")
print("PASS: invalid skill slots, failed checks, single-item restrictions")
