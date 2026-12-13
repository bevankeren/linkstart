"""Run with Python + lupa. Exercise real telemetry functions, no Roblox connection."""
from pathlib import Path
from lupa import LuaRuntime

src = Path(__file__).resolve().parents[1] / "src"
catalog = (src / "03_anim_catalog.lua").read_text(encoding="utf8")
runtime = (src / "04_timing_runtime.lua").read_text(encoding="utf8")
lua = LuaRuntime()
lua.execute("""
local PE = {logs={},logSeq=0,stats={defBlock=0,defDodge=0,hit=0,deltaSumMs=0,deltaCount=0}}
local S = {parry={extraRange=3.5}}
local MAX_LOGS = 600
local shortName = tostring
local t = 1
os.clock = function() return t end
math.round = function(x) return math.floor(x+0.5) end
table.clear = function(tbl) for k in pairs(tbl) do tbl[k]=nil end end
""" + catalog[catalog.index("local pending = {}"):catalog.index("function PE.formatLogLine")] + """
local a,b={},{}
local function send(actor,action)
    PE.pushLog(action,actor,"Pinch",{threat={attacker=actor,seq=12,source="Pinch",hitAt=t+0.15,geo={shape="box"}}})
end
send(a,"DEF_BLK")
t=1.30; send(a,"DEF_DDG")
local d=PE.matchOutcome(a,1.42,"dodged")
assert(d.deltaMs==120 and d.defenseSeq==2 and d.threatId==12)
assert(PE.matchOutcome(b,1.43,"hit").match=="unmatched")
assert(PE.matchOutcome(a,1.45,"parried").deltaMs==450)
assert(PE.matchOutcome(a,1.46,"hit").match=="unmatched")
send(a,"DEF_BLK"); send(a,"DEF_DDG")
assert(PE.matchOutcome(a,1.5,"hit").match=="ambiguous")
send(a,"DEF_BLK")
assert(PE.matchOutcome(a,2.2,"hit").deltaMs==nil)
send(a,"DEF_DDG"); PE.clearPendingLogs()
assert(PE.matchOutcome(a,1.5,"hit").match=="unmatched")
for i=1,605 do send(b,"DEF_BLK") end
assert(#PE.logs==600 and #pending==64 and PE.logs[600].etaMs==150)
""")
print("PASS: action timing, actor isolation, ambiguity, expiry, reset, log bounds")
geometry = runtime[runtime.index("local function applyGeoOffsetCF"):runtime.index("local function threatInside")]
lua.execute("""
local PE, S = {}, {parry={extraRange=3.5}}
local getCombatConsts=function() return {hitboxHeight=6,lagPadding=2} end
local LocalPlayer={GetAttribute=function() return nil end}
local Vector3={new=function(x,y,z) return {X=x,Y=y,Z=z,Magnitude=math.sqrt(x*x+y*y+z*z)} end}
local Vector2={new=function(x,y) return {Magnitude=math.sqrt(x*x+y*y)} end}
local cf={PointToObjectSpace=function(self,p) return p end}
""" + geometry + """
local function inside(x,z,g) return isPointInThreatGeo(Vector3.new(x,0,z),cf,g,0) end
local ring={shape="ring",innerRadius=8,range=10}
assert(inside(13.5,0,ring) and not inside(13.51,0,ring) and not inside(4,0,ring))
local circle={shape="circle",range=6,offset=4}
assert(inside(0,-13.5,circle) and not inside(0,6,circle))
local box={shape="box",range=6,width=5}
assert(inside(4.25,-9,box) and not inside(4.26,-9,box))
""")
print("PASS: ring boundaries, offset circle, lane width")

snapshot = runtime[runtime.index("function PE.snapshotCombat"):runtime.index("local function serverTimeToLocal")]
lua.execute("""
local PE={logs={},stats={defBlock=0,skip=0},skipReasons={},logSeq=0,lastStallAt=9.8,lastStallMs=594}
local ClientCtx={Combat={nextSwingAt=10.35}}
local S={parry={autoCounter=false,recording=true,logSkips=true,recordRange=110}}
local observed={at=9.5,kind="skill",move="test",counter=9.1}
local LocalPlayer={GetAttribute=function(_,k) if k=="WeaponType" then return "Greatsword" elseif k=="SP" then return 72.5 end end}
local Workspace={GetServerTimeNow=function() return 120 end}
local getChar=function() return {GetAttribute=function(_,k)
    if k=="StunnedUntil" then return 120.15
    elseif k=="SnaredUntil" then return 120.4
    elseif k=="SnareFactor" then return 0.55 end
end} end
local getHum=function() return {Health=75,MaxHealth=100} end
local getHRP=function() return {AssemblyLinearVelocity={X=3,Y=0,Z=4}} end
local MAX_LOGS,shortName=600,tostring
local blockingActive=false
os.clock=function() return 10 end
""" + snapshot + catalog[catalog.index("local pending = {}"):catalog.index("function PE.formatLogLine")] + """
local pre=PE.snapshotCombat(10)
assert(pre.swingWaitMs==350 and pre.stunMs==150 and pre.snareMs==400 and pre.snareFactor==0.55 and pre.sp==72.5 and pre.hpPct==75 and pre.moveSpeed==5 and pre.moveAgeMs==500)
assert(pre.weaponType=="Greatsword" and pre.counterAttemptAgeMs==900 and pre.autoCounter==false)
blockingActive=true
PE.pushLog("DEF_BLK","mob","test",{threat={hitAt=10.1,beforeAction=pre,dist=7.34,facingDeg=18,pingCompMs=48,leadMs=10}})
assert(PE.logs[1].state.localBlock==false and PE.logs[1].sample=="beforeAction" and PE.logs[1].dist==7.3 and PE.logs[1].facingDeg==18 and PE.logs[1].pingCompMs==48)
PE.pushLog("TEST","mob","test",{})
assert(PE.logs[2].state.localBlock and PE.logs[2].stallMs==594 and PE.logs[2].stallAgeMs==200)
-- Noise skips aggregate into skipReasons without polluting PE.logs; actionable skips stay logged
PE.pushLog("SKIP","farMob","Bite",{stage="ingest",note="Outside queue range",dist=850})
PE.pushLog("SKIP","mob","Roar",{note="ZeroDmg"})
PE.pushLog("SKIP","mob","Swipe",{stage="expired",note="Defense cooldown",dist=9.2})
assert(#PE.logs==3 and PE.stats.skip==3 and PE.skipReasons["Outside queue range"]==1 and PE.skipReasons["ZeroDmg"]==1 and PE.skipReasons["Defense cooldown"]==1)
assert(PE.logs[3].ev=="SKIP" and PE.logs[3].note=="Defense cooldown")
getChar=function() return nil end
assert(PE.snapshotCombat(16).lastMove==nil)
S.parry.recording=false
PE.pushLog("TEST","mob","test",{})
assert(PE.logs[4].state==nil)
-- Always-on snapshots whenever Auto Parry is enabled even if recording flag was false
S.parry.enabled=true
PE.pushLog("TEST","mob","test",{})
assert(type(PE.logs[5].state)=="table")
""")
print("PASS: v5 snapshots (snare/hp/sp/speed), noise-skip filtering, always-on recording")

sync = runtime[runtime.index("local function syncChargeStart"):runtime.index("local function handleCombatEvent")]
timer = runtime[runtime.index("if isAliveEpoch() and blockSeqToken == myTok"):runtime.index("end)",runtime.index("if isAliveEpoch() and blockSeqToken == myTok"))]
merge = runtime[runtime.index("if not q.handled and q.geoSource == \"SERVER_AOE\" and spec"):runtime.index("nextSeq = nextSeq + 1")].rstrip().rsplit("end",2)[0]
lua.execute(sync + """
local q={hitAt=10.18}
local ch={startsAt=10.15,pendingThreat=q,hitFired=true}
syncChargeStart(ch,10,0.6)
assert(math.abs(q.hitAt-10.03)<0.0001)
syncChargeStart(ch,10.01,0.6)
assert(math.abs(q.hitAt-10.03)<0.0001)
q.handled=true
syncChargeStart(ch,11,0.6)
assert(ch.hitFired)
local blockSeqToken,myTok,blockReleaseAt=1,1,15
local released=false
local isAliveEpoch=function() return true end
local releaseBlock=function() released=true end
local function delayed()
""" + timer + """
end
os.clock=function() return 14 end
delayed(); assert(not released)
os.clock=function() return 15 end
delayed(); assert(released)
local function combine(q,spec,hitAt)
""" + merge + """
end
local zone={geoSource="SERVER_AOE",source="RearUp",hitAt=10,preferDodge=true,geo={range=9}}
local spec={geoSource="MOBDATA",source="RearUp",unblockable=true}
assert(combine(zone,spec,10.02)==zone and zone.preferDodge and zone.unblockable and zone.geo.range==9)
assert(combine(zone,spec,11)==nil)
""")
print("PASS: charge forecast refresh, extended block deadline, AoE merge")

def source_between(start, end):
    return runtime[runtime.index(start):runtime.index(end, runtime.index(start))]


defense = source_between("local function waitForDefenseWindow", "local function enqueueThreat")
coverage = source_between("local function canCoverReactiveSwing", "local function handleCombatEvent")
lua.execute("""
math.clamp=function(x,lo,hi) return math.max(lo,math.min(hi,x)) end
local sent={}
local char={GetAttribute=function() return nil end}
local getChar=function() return char end
local getHRP=function() return {} end
local getHum=function() return {Health=100} end
local typeof=type
local Workspace={GetServerTimeNow=function() return 100 end}
local PE={pushLog=function() end}
local S={parry={recording=false,dodgeUnblockables=true},farm={}}
local cc={dodgeIFrames=.30,dodgeDuration=.25,dodgeCooldown=1.8,parryCooldown=1.2,parryWindow=.2,tapBlock=.25}
local nextDefense,nextDodgeAt,nextParryAt,relentlessUntil,blockSeqToken=0,0,0,0,0
local blockReleaseAt,lastParryHitAt=0,0
local parryReady,dodgeReady,blockingActive=true,true,false
local canParryNow=function() return parryReady end
local canDodgeNow=function() return dodgeReady end
local releaseBlock=function() blockingActive=false end
local queue={}
local threatInside=function() return true end
local computeDodgeDir=function() return {} end
local getMobDisplayName=tostring
local cr={IsA=function() return true end,FireServer=function(_,action) sent[#sent+1]=action end}
local noop=function() end
local LS={getRemotes=function() return {CombatRequest=cr} end,playDodgeAnim=noop,playParryAnim=noop}
local task={delay=noop}
local notifyAP,tryFeintCancelBeforeParry=noop,noop
local getPingSec=function() return .05 end
local getCombatConsts=function() return cc end
local DETACHED_WORLD_SOURCES={SERVER_AOE=true}
""" + defense + coverage + """
local mob={}
local function setup(mode)
    S.parry.mode=mode
    nextDefense,nextDodgeAt,nextParryAt,relentlessUntil,blockSeqToken=0,0,0,0,0
    PE.totalDodges,PE.totalBlocks=0,0
    parryReady,dodgeReady,blockingActive=true,true,false
    sent={}
    return {attacker=mob,hitAt=1.15,geo={shape="lane"}}
end
local item=setup("Dodge Only")
assert(not executeDefense(item,1,.16,.11,.22) and #sent==0)
assert(item.skipReason=="Waiting for Dodge window")
assert(executeDefense(item,1.06,.16,.11,.22) and sent[1]=="Dodge")
assert(item.windowMs==110 and item.plannedAction=="Dodge")
item=setup("Smart (Parry+Dodge)")
parryReady=false
assert(not executeDefense(item,1,.16,.11,.22) and #sent==0)
assert(executeDefense(item,1.06,.16,.11,.22) and sent[1]=="Dodge")
item=setup("Smart (Parry+Dodge)")
item.preferDodge=true
dodgeReady=false
assert(executeDefense(item,1,.16,.11,.22) and sent[1]=="Block")
item=setup("Dodge Only")
item.deathblow=true
assert(executeDefense(item,1,.16,.11,.22) and sent[1]=="Block")
item=setup("Parry Only")
item.unparryable=true
dodgeReady=false
assert(not executeDefense(item,1.06,.16,.11,.22) and #sent==0)

local function inside() return true end
local function outside() return false end
item.hitAt,item.unparryable=1.08,false
assert(swingAlreadyCovered(mob,1,{item},{},inside))
assert(not swingAlreadyCovered(mob,1,{item},{},outside))
assert(not swingAlreadyCovered({},1,{item},{},inside))
item.handled=true
assert(not swingAlreadyCovered(mob,1,{item},{},inside))
item.handled,item.geoSource=false,"SERVER_AOE"
assert(not swingAlreadyCovered(mob,1,{item},{},inside))
item.geoSource,item.attackKind=nil,"throw"
assert(not swingAlreadyCovered(mob,1,{item},{},inside))
item.attackKind,item.hitAt=nil,.85
assert(not swingAlreadyCovered(mob,1,{item},{},inside))
assert(swingAlreadyCovered(mob,1,{}, {[mob]=1.05},inside))
assert(not swingAlreadyCovered(mob,1,{}, {[mob]=.75},inside))
""")
print("PASS: action windows across modes, fallback, deathblow and NPCSwing suppression")

charge_ttc = source_between("-- 2. ANALYTICAL PROJECTILE & 2D XZ SWEPT-CHARGE TTC", "PE.computeChargeTTC2D = computeChargeTTC2D") + "\nPE.computeChargeTTC2D = computeChargeTTC2D"
charge_refresh = source_between("local function getChargeTrace", "local function updateHitboxVisuals")
threat_fn = source_between("local function threatInside", "local function notifyAP")
lua.execute("""
math.clamp=function(x,lo,hi) return math.max(lo,math.min(hi,x)) end
local vecMt = {}
local function vec3(x,y,z)
    local m=math.sqrt(x*x+y*y+z*z)
    return setmetatable({X=x,Y=y,Z=z,Magnitude=m}, vecMt)
end
vecMt.__add=function(a,b) return vec3(a.X+b.X,a.Y+b.Y,a.Z+b.Z) end
vecMt.__sub=function(a,b) return vec3(a.X-b.X,a.Y-b.Y,a.Z-b.Z) end
vecMt.__mul=function(a,k) if type(a)=="number" then return vec3(k.X*a,k.Y*a,k.Z*a) end return vec3(a.X*k,a.Y*k,a.Z*k) end
vecMt.__index=function(self,k)
    if k=="Unit" then local m=self.Magnitude return m>1e-9 and vec3(self.X/m,self.Y/m,self.Z/m) or vec3(0,0,0)
    elseif k=="Dot" then return function(a,b) return a.X*b.X+a.Y*b.Y+a.Z*b.Z end
    elseif k=="Lerp" then return function(a,b,alpha) return vec3(a.X+(b.X-a.X)*alpha,a.Y+(b.Y-a.Y)*alpha,a.Z+(b.Z-a.Z)*alpha) end end
end
local Vector3={new=vec3,zero=vec3(0,0,0)}
local PE,S,now,hrpPos,hrpVel,mobPos,mobVel,mobLook,dead={},{parry={hitboxCheck=true,predictVel=false,extraRange=3.5}},10,vec3(0,0,-40),vec3(0,0,0),vec3(0,0,0),vec3(0,0,-150),vec3(0,0,-1),false
os.clock=function() return now end
local getActorCF=function() return {Position=mobPos,LookVector=mobLook} end
local getActorVel=function() return mobVel end
local getHRP=function() return {Position=hrpPos,AssemblyLinearVelocity=hrpVel} end
local isFriendlyOrDead=function() return dead end
local isPointInThreatGeo=function() return true end
local getCombatConsts=function() return {hitboxHeight=7,lagPadding=2} end
local LocalPlayer={GetAttribute=function() return nil end}
local Vector2={new=function(x,y) return {Magnitude=math.sqrt(x*x+y*y)} end}
""" + charge_ttc + "\n" + charge_refresh + """
local threatInside
do
    local ok
    local function getLaneBoxBounds() return 0,0,0,0,7 end
    local function getHitboxHalfHeight() return 3.5 end
    local function applyGeoOffsetCF(cf) return cf end
    """ + source_between("local function threatInside", "-- 2. ANALYTICAL PROJECTILE") + """
    _G.__threatInside = threatInside
end
local cow={Parent=true}
local ch={handle=cow,width=13,speed=50,frontExt=13.5,startsAt=10,endsAt=10.7,hitFired=true}
local effTtc,_,vel=computeSweptChargeContact(cow,ch,hrpPos,hrpVel,2.0,10)
-- 1) 150 st/s packet spike clamped to <=57.5 st/s: dist = 40 - 13.5 = 26.5, contactRad = 5.85+2.2=8.05 -> rem=18.45 -> effTtc ~ 0.321s (not 0.12s!)
assert(effTtc and effTtc > 0.28 and effTtc < 0.38 and vel.Magnitude <= 57.6)
-- 2) Dynamic refresh postpones hitAt if mob slows / dashes later instead of staying frozen
local item={attacker=cow,geoSource="SWEPT_CHARGE_TTC",chargeRec=ch,chargeOnCourse=true,hitAt=10.2,geo={shape="lane",width=13,range=20}}
mobVel=vec3(0,0,-35); now=10.1
assert(refreshSweptChargeItem(item,hrpPos,hrpVel,now))
assert(item.hitAt > 10.35 and item.chargeOnCourse and _G.__threatInside(item, 0.1))
-- 3) Lateral miss clears chargeOnCourse and keeps threatInside false
mobVel=vec3(50,0,0); hrpPos=vec3(-25,0,-40)
assert(refreshSweptChargeItem(item,hrpPos,hrpVel,now) and not item.chargeOnCourse and not _G.__threatInside(item,0.1))
-- 4) Inside snout-to-torso segment triggers immediate contact; behind mob does not
local chClose={handle=cow,width=13,speed=50,frontExt=13.5,startsAt=10,endsAt=10.7}
mobPos=vec3(0,0,0); mobVel=vec3(0,0,-50)
assert(computeSweptChargeContact(cow,chClose,vec3(0,0,-6),vec3(0,0,0),2.0,10.05) == 0)
assert(computeSweptChargeContact(cow,chClose,vec3(0,0,6),vec3(0,0,0),2.0,10.05) == nil)
-- 5) Expired charge signals removal
now=10.75
assert(not refreshSweptChargeItem(item,hrpPos,hrpVel,now))
""")
print("PASS: swept charge velocity clamp, dynamic refresh, lateral miss and snout overlap")
