"""Offline fixture audit. No game connection. Run from repo: python tests/defense_matrix.py."""
from pathlib import Path
import re, csv, json, os, collections as co, math
from lupa import LuaRuntime,lua_type
root=Path(__file__).resolve().parents[1]
P=Path(os.getenv('LINKSTART_FIXTURE', Path.home()/'Downloads/studiolinkstartfloor2'))/'ReplicatedStorage/Shared'
O=root/'audits/combat-review'
O.mkdir(exist_ok=True)
prior=root/'audits/defense'
R=(root/'src/04_timing_runtime.lua').read_text(encoding='utf8')
A=(root/'src/03_anim_catalog.lua').read_text(encoding='utf8')
def readcsv(name):return list(csv.DictReader((prior/(name+'.csv')).open(encoding='utf-8-sig')))
def read(f):return (P/(f+'.luau')).read_text(encoding='utf-8-sig').splitlines()
def dump(name,rows):
 with (O/(name+'.csv')).open('w',encoding='utf-8-sig',newline='') as out:
  w=csv.DictWriter(out,fieldnames=list(rows[0]));w.writeheader();w.writerows(rows)
def ln(s,marker):return s[:s.index(marker)].count('\n')+1
def cut(s,x,y):
 i=s.index(x);return s[i:s.index(y,i)]
lua=LuaRuntime()
# Evaluate only the data-construction ranges of the pinned fixture in an isolated environment.
load=lua.eval("""function(s,c)
local env={state={},CombatConfig=c,table={insert=table.insert,clone=function(t)local r={} for k,v in pairs(t) do r[k]=v end return r end},math=math,string=string,pairs=pairs,ipairs=ipairs,Color3={fromRGB=function()end},Vector3={new=function()end}}
return assert(load(s,'fixture','t',env))() end""")
def data(f,ranges,c=None):
 arr=read(f);code=[]
 for a,b in ranges:
  for i in range(a,b+1):
   l=arr[i-1]
   l=re.sub(r': (string|number|boolean)\??(?=[,)])','',l)
   l=re.sub(r'^(\s*)(id|hits) = ',rf'\1_\2line = {i}, \2 = ',l)
   l=re.sub(r'for (.+?) in ([\w.]+|\{ .*? \}) do',r'for \1 in pairs(\2) do',l)
   l=l.replace('for key, value in {','for key, value in ipairs({') if i==29 and f=='MobData' else l
   if f=='MobData' and l=='} do':l='}) do'
   if f=='CombatConfig' and i==2019:l='if Heavy_8 and not tbl_25[Heavy_8] then'
   if f=='CombatConfig' and i==2025:l='end end'
   l=re.sub(r'([\w.]+) \*= ',r'\1 = \1 * ',l)
   code.append(l)
 return load('\n'.join(code)+'\nreturn state',c)

m=data('MobData',[(6,14600)])
c=data('CombatConfig',[(99,101),(115,120),(153,860),(887,979),(1340,2052),(2063,2355),(2393,2454),(2569,2581),(2811,2823)])
s=data('SkillData',[(8,1940)],c)
anim=load('\n'.join(read('AnimData')[14:]),None)
rows=readcsv('enemies'); weapons=readcsv('weapons')
assert len(rows)==442 and len(weapons)==132 and len(readcsv('definitions'))==440
assert sum(int(x['count']) for x in readcsv('blocks'))==442
assert len(list(m.keys()))==88
# Parse clip metadata only, never animation frame arrays or game scripts.
templates=lua.table()
files={}
for model in sorted(set(v.model or k for k,v in m.items())|{'IllfangTheKoboldLord'}):
 folder=P/'MobClips'/model
 f=folder/'init.luau'
 if not f.exists():f=folder.with_suffix('.luau')
 if not f.exists():continue
 text=f.read_text(encoding='utf8')
 pairs=re.search(r'\battacks\s*=\s*\{([^}]*)}',text)
 if not pairs:continue
 aliases=dict(re.findall(r'(\w+)\s*=\s*"([^"]+)"',pairs[1]))
 clips=lua.table()
 for label in set(aliases.values()):
  src=folder/(label+'.luau')
  offset=0
  if src.exists():
   with src.open(encoding='utf8') as stream:head=stream.read(4096)
  else:
   src=f
   start=text.find('\n\t\t'+label+' = {')
   if start<0:continue
   offset=text.count('\n',0,start)
   head=text[start:start+4096].split('frames =')[0]
  impact=re.search(r'\bimpact\s*=\s*\{([\s\d.,]+)\}',head)
  wu=re.search(r'\bwindup\s*=\s*([\d.]+)',head)
  files[model,label]=str(src.relative_to(P)).replace('\\','/')+':'+str(offset+head.count('\n',0,impact.start())+1 if impact else 1)
  if impact:
   clips[label]=lua.table(impact=lua.table_from([float(n) for n in impact[1].split(',') if n.strip()]),windup=float(wu[1]) if wu else 0)
 templates[model]=lua.table(attacks=lua.table_from(aliases),clips=clips)
if templates.IllfangTheKoboldLord:templates.IllfangTheKoboldLordV2=templates.IllfangTheKoboldLord
def getattack(x):
 v=m[x['actor_id']]
 t={'base':v,'phase':v.phase,'finalPhase':v.boss and v.boss.finalPhase,'flood':v.boss and v.boss.flood}[x['phase']]
 a=next(a for a in t.attacks.values() if a.id==x['attack_id'] and a._idline==int(x['line']))
 return v,a
def getmove(x):
 w,k,g=x['weapon'],x['skill_id'],x['source']
 if g=='SkillData':return s[k]
 if g=='HolyMoves':return c.HolyMoves[k]
 return c[g][w][int(k) if k.isdigit() else k]
# Independently enumerate the phase maps and compare multisets (not just counts).
identities=[]
for actor,meta in m.items():
 for phase,block in [('base',meta),('phase',meta.phase),('finalPhase',meta.boss and meta.boss.finalPhase),('flood',meta.boss and meta.boss.flood)]:
  if block and block.attacks:
   identities.extend((actor,phase,a.id,a._idline) for a in block.attacks.values())
assert co.Counter(identities)==co.Counter((x['actor_id'],x['phase'],x['attack_id'],int(x['line'])) for x in rows)
assert len(set(t[3] for t in identities))==440
assert len({(x['source'],x['weapon'],x['skill_id']) for x in weapons})==132
for x in rows:getattack(x)
for x in weapons:
 t=getmove(x);assert t is not None and (t._idline or t._hitsline)==int(x['line']),x
assert len(list(s.keys()))==57
assert sum(len(list(x.keys())) for g in [c.Combos,c.Moves,c.ItemMoves] for x in g.values())+len(list(c.HolyMoves.keys()))==75
print('Verified fixture: 442 enemy phase entries, 132 combat moves/skills')
# Fixture leap scaling with Luau's conditional expression lowered for Lua.
leap='\n'.join(read('CombatConfig')[2355:2392]).replace(': number','').replace('if copy_29.hang > 0 then v3 / copy_29.hang else peakAt','copy_29.hang > 0 and v3 / copy_29.hang or peakAt').replace('in self.hits do','in ipairs(self.hits) do')
lua.globals().state=c
lua.execute(leap)
ranged=load('\n'.join(read('RangedData')[5:101]).replace('CFrame.new','Vector3.new')+'\nreturn state',None)
ranged.LIFE=4
lua.globals().libs=lua.table(RangedData=ranged,MobData=m,CombatConfig=c,SkillData=s,AnimData=anim,MobClips=lua.table(templates=templates))
# Mock Roblox value types, clocks, actors and input sink. Real catalog, queue, event,
# geometry, action selection, cooldown, logging and RenderStepped bodies run below.
mock=r"""
local function noop() end
local function yes() return true end
local clock,ping=10,.05
os.clock=function() return clock end
math.clamp=function(x,a,b) return math.max(a,math.min(x,b)) end
math.round=function(n) return math.floor(n+.5) end
table.clear=function(t) for k in pairs(t) do t[k]=nil end end
table.clone=function(t)local r={} for k,v in pairs(t) do r[k]=v end return r end
local V={}
local function vec(x,y,z)return setmetatable({X=x or 0,Y=y or 0,Z=z or 0,kind="Vector3"},V) end
V.__add=function(a,b)return vec(a.X+b.X,a.Y+b.Y,a.Z+b.Z)end
V.__sub=function(a,b)return vec(a.X-b.X,a.Y-b.Y,a.Z-b.Z)end
V.__unm=function(a)return vec(-a.X,-a.Y,-a.Z)end
V.__mul=function(a,b) if type(a)=='number' then a,b=b,a end return vec(a.X*b,a.Y*b,a.Z*b) end
V.__div=function(a,b)return a*(1/b)end
function V:Dot(b)return self.X*b.X+self.Y*b.Y+self.Z*b.Z end
function V:Lerp(b,t)return self+(b-self)*t end
V.__index=function(a,k)
 if k=='Magnitude' then return math.sqrt(a:Dot(a)) end
 if k=='Unit' then return a/math.max(.000001,a.Magnitude) end
 return V[k]
end
Vector3={new=vec,zero=vec()}; Vector2={new=vec}
local F={}; F.__index=F
local function cf(x,y,z)
 return setmetatable({Position=type(x)=='table' and x or vec(x,y,z),LookVector=vec(0,0,-1),RightVector=vec(1,0,0),kind='CFrame'},F)
end
F.__add=function(a,b)return cf(a.Position+b)end
F.__mul=function(a,b)return cf(a.Position+b.Position)end
function F:PointToObjectSpace(b)return b-self.Position end
function F:VectorToWorldSpace(b)return b end
function F:PointToWorldSpace(b)return b+self.Position end
CFrame={new=cf,lookAt=function(p,d)local f=cf(p);f.LookVector=(d-p).Unit;return f end}
typeof=function(x)return type(x)=='table' and x.kind or type(x) end
Enum={HumanoidStateType={Jumping='jump',Freefall='free'},AnimationPriority={Core=0,Idle=1,Movement=2}}
local function actor(id)
 return {kind="Instance",Parent=true,Name=id,MobId=id,Scale=1,Value=cf(),GetAttribute=function(self,k)return self[k] end,IsA=function(_,k)return k=="CFrameValue" end}
end
local mob,other,char=actor("a"),actor("b"),actor("local")
local hrp={Position=vec(0,0,-4),CFrame=cf(),AssemblyLinearVelocity=vec()}
local hum={GetStateEnabled=yes,UseJumpPower=true,JumpPower=50,JumpHeight=7,Health=100,GetState=function(self)return self.state end,ChangeState=function(self,st)self.state=st end}
local function getChar()return char end
local function getHRP()return hrp end
local function getHum()return hum end
local LocalPlayer=actor("player");LocalPlayer.WeaponId="test"
local Players={GetPlayerFromCharacter=noop}
local Workspace={GetServerTimeNow=function()return clock+100 end}
local ReplicatedStorage={FindFirstChild=noop}
local function id(v)return v end
local resolveMobModel,resolveMobHandle,actorAllowed,isAliveEpoch,isLocalAlive=id,id,yes,yes,yes
local function getActorCF(a) return a and a.Value end
local function getActorVel(a)return a.vel or vec() end
local function getMobDisplayName(a)return a.Name end
local function isFriendlyOrDead()return false end
local function getPingSec()return ping end
local getLivePingSec=getPingSec
local task={delay=noop,spawn=noop,defer=noop}
local requests={}
local remote={IsA=yes,FireServer=function(_,a,b)table.insert(requests,{a,b})end}
local LS={shared=function(k)return libs[k]end, getRemotes=function()return {CombatRequest=remote}end,playParryAnim=noop,playDodgeAnim=noop,playUnblockAnim=noop}
local S={farm={},parry={enabled=true,parryEnabled=true,dodgeEnabled=true,dodgeUnblockables=true,parryAoE=true,parryProjectiles=true,skipFeints=true,skipZeroDamage=true,hitboxCheck=true,mode="Smart (Parry+Dodge)",logSkips=true,pingComp=true,pingWeight=.9,leadMs=10,extraRange=3.5,recording=false,supportAllAnims=true}}
local ClientCtx={S=S,LS=LS}
libs.PlayerOf={character=id}
libs.CombatConfig.comboFor=function(w)return libs.CombatConfig.Combos[w] end
libs.CombatConfig.movesFor=function(w,wp)return libs.CombatConfig.ItemMoves[wp] or libs.CombatConfig.Moves[w] end

local tryFeintCancelBeforeParry,notifyAP,updateHitboxVisuals=noop,noop,noop
"""
code=mock+cut(A,'local CAL_PATH','-- 6. UNIVERSAL ANIMATOR')+"""
PE.buildCatalog()
"""+cut(R,'local function getCombatConsts','-- Built-in Auto Feint')+cut(R,'local lastSwingCoverage','-- Local observations only')+cut(R,'local function serverTimeToLocal','-- 1. FILTERING')+cut(R,'local function effectivePingComp','local function notifyAP')+cut(R,'local function releaseBlock','-- Bind CombatEvent')+"""
local function boss(evName,...)
"""+cut(R[R.index('regConn(rem.BossEvent.OnClientEvent'):],'if not isAliveEpoch()','end))')+"""
end
local function ranged(evName, shotId, shooter, weaponId, origin, dir, speed, range, startedAt, gravity)
"""+cut(R[R.index('regConn(rem.RangedEvent.OnClientEvent'):],'if not isAliveEpoch()','end))')+"""
end
"""+cut(R,'local function getChargeTrace','local function updateHitboxVisuals')+"""
local function tick(dt)
"""+cut(R[R.index('-- 7. HIGH-RESPONSIVENESS'):],'if not isAliveEpoch()', 'updateHitboxVisuals(now, parryOpenWindow)')+"""
end
"""
code+=r"""
local function reset()
 clock,ping=10,.05
 queue,activeWhirls,activeCharges,activeProjectiles={},{},{},{}
 activeClash,activePin,blockingActive=false,false,false
 nextDefense,nextParryAt,nextDodgeAt,relentlessUntil=0,0,0,0
 lastParryAt,lastParrySuccessAt,lastParryHitAt,lastParryAttacker=-10,-10,0,nil
 blockReleaseAt,PE.jumpingUntil,PE.defendingUntil=0,0,0
 mob,other,char=actor("a"),actor("b"),actor("local")
 hum.state,hum.Jump=nil,false
 hrp.Position,hrp.AssemblyLinearVelocity=vec(0,0,-4),vec()
 S.parry.mode="Smart (Parry+Dodge)"
 S.parry.dodgeEnabled,S.parry.parryEnabled=true,true
 PE.logs,requests={},{}
 PE.clearPendingLogs()
end
local function step(t)clock=t or clock;tick(.016)end
local function add(t,a,opts)
 local spec={attacker=a or mob,hitAt=clock+t,source="mock",geo={shape="circle",range=10}}
 for k,v in pairs(opts or {})do spec[k]=v end
 return enqueueThreat(spec)
end
local function testAction(a,required)
 reset()
 local item=add(.08,mob,{deathblow=a.deathblow~=nil,unparryable=a.unparryable,jumpOnly=a.jumpOnly,preferDodge=a.preferDodge})
 step()
 local want=required=='JUMP' and 'Jump' or required=='DODGE' and 'Dodge' or 'Block'
 assert(item.handled and item.plannedAction==want,required..':'..tostring(item.plannedAction))
 reset()
 item=add(.08,mob,{deathblow=a.deathblow~=nil,unparryable=a.unparryable,jumpOnly=a.jumpOnly,preferDodge=a.preferDodge})
 if required=='DODGE' then nextDodgeAt=12 elseif required=='JUMP' then hum.state='free' else S.parry.parryEnabled=false end
 step()
 if required=='EITHER' then assert(item.plannedAction=='Dodge' and item.handled)
 else assert(not item.handled and #requests==0) end
end
local function runThreat(q)
 reset()
 local origin=q.fixedOriginCF or cf()
 local g=q.geo
 local at=q.hitAt
 if q.ringStartAt then
  hrp.Position=origin.Position+vec(0,0,-10)
  at=q.ringStartAt+(q.ringInward and q.ringStartR-10 or 10)/q.ringSpeed
 elseif q.waveStartAt then
  hrp.Position=origin.Position+vec(0,0,-(q.waveFrom+10))
  at=q.waveStartAt+10/q.waveSpeed
 else
  local z=0
  if g.shape=='lane' or g.shape=='box' then z=(g.behind and 1 or -1)*((g.near or 0)+(g.range or 8))*.5 end
  if g.shape=='ring' then z=-((g.innerRadius or 0)+(g.outerRadius or g.range or 1))*.5 end
  hrp.Position=origin.Position+vec(-(g.atLeft or 0),0,z-(g.atAhead or 0)-(g.offset or 0))
 end
 q.attacker=mob
 q.handled,q.plannedAction,q.localOk=false,nil,nil
 if q.chargeRec then q.chargeRec.handle=mob end
 queue={q}
 step(math.max(10,at-.04))
 return q.plannedAction or q.skipReason or "none",q.handled
end
function Trace(name,phase,k,w,hold,wp)
 reset()
 mob.MobId=name
 mob.FinalPhase=phase=='finalPhase' or phase=='phase'
 mob.WeaponId=wp or name
 mob.Scale=libs.MobData[name] and libs.MobData[name].scale or 1
 if phase=='SkillData' then handleCombatEvent('Action',mob,'Skill',k,name)
 elseif phase=='SkillMotion' then handleCombatEvent('SkillMotion',mob,k,0)
 elseif phase=='Combos' then handleCombatEvent('Action',mob,'Combo',tonumber(k),name)
 elseif phase=='Moves' or phase=='HolyMoves' or phase=='ItemMoves' then
  local config=libs.CombatConfig
  local orig=config.movesFor
  if phase=='HolyMoves' then config.movesFor=function()return config.HolyMoves end end
  handleCombatEvent('Action',mob,'Move',k,name)
  config.movesFor=orig
 else
  local atk=PE.getMobAttack(name,k,mob.FinalPhase)
  assert(atk and atk.id==k,name..'/'..phase..'/'..k)
  handleCombatEvent('Telegraph',mob,w,nil,hold,k)
  if activeCharges[mob] then
   local ch=activeCharges[mob]
   hrp.Position=vec(0,0,-4)
   clock=ch.startsAt-.08;tick(.016)
  end
 end
 return queue
end
function Special(name,phase,k,evt,n,rad,dt)
 reset();mob.MobId=name;mob.FinalPhase=phase=='finalPhase'
 if evt=="EnsnareChase" then handleCombatEvent(evt,mob,1,110,{{vine=1,character=char,travel=dt}})
 elseif evt=="GrowthStart" then handleCombatEvent(evt,mob,{{from=vec(),character=char}},110,rad.speed,rad.chase)
 elseif evt=="BrandVeins" then handleCombatEvent(evt,mob,vec(),110,{0,0,0,-9,dt},rad.erupt,rad.spray,rad.width)
 elseif evt=="RoofDrop" then handleCombatEvent(evt,mob,nil,hrp.Position,110,dt)
 elseif evt=="NeriusLifeRing" then handleCombatEvent(evt,mob,vec(),110,rad.zone,rad.speed)
 elseif evt=='bolt' then handleCombatEvent('StormBolt',mob,hrp.Position,rad,dt,k=="Upthrust" and "pillar" or nil)
 elseif evt=='AoE' then handleCombatEvent('AoE',hrp.Position,rad,dt,nil,mob,nil,nil,k)
 elseif evt=='wave' then handleCombatEvent('PoisonWave',mob,cf(),1,rad,nil,110+dt,rad.reach)
 elseif evt=='ring' then handleCombatEvent('QuakeRing',mob,vec(),110+dt,rad.speed,rad.reach,rad.height)
 elseif evt=='pulse' then handleCombatEvent('NeriusRing',mob,vec(),110+dt,rad.speed,rad.reach,rad.band,nil,nil,"pulse")
 end
 return queue[1]
end
function Probe(q)
 local v=table.clone(q)
 return (runThreat(v))
end
function CheckClass(name,k,phase,resp)
 local a=PE.getMobAttack(name,k,phase=='phase' or phase=='finalPhase')
 assert(a)
 testAction(a,resp)
 return a
end
function CheckAnim(name,clip)
 reset()
 local track={Name=name,Animation={AnimationId=clip.id,Name=name},Speed=1,TimePosition=clip.start or 0,Length=clip.finish,Priority=4}
 PE.onAnimPlay(track,mob)
 return queue
end
function Sequence(list)
 reset()
 local items={}
 for i,h in ipairs(list) do
  local v=table.clone(h)
  v.attacker=mob
  v.handled,v.localOk,v.plannedAction=false,nil,nil
  queue[i],items[i]=v,v
 end
 local first=items[1]
 local anchor=first.fixedOriginCF or cf()
 local pos=anchor.Position+vec(0,0,-4)
 if first.waveSpeed then pos=anchor.Position+vec(0,0,-(first.waveFrom+10)) end
 if first.ringSpeed then pos=anchor.Position+vec(0,0,-10) end
 hrp.Position=pos
 local last=items[#items].hitAt+1
 local landed=0
 for frame=0,math.ceil((last-10)*60) do
  local t=10+frame/60
  if hum.state=='jump' and t>=landed then hum.state=nil end
  local previous=hum.state
  step(t)
  if hum.state=='jump' and not previous then landed=t+.5 end
 end
 return items
end
function SubSkill(event,k,i)
 reset();handleCombatEvent(event,mob,k,i);return queue
end
function Fallback(q)
 reset()
 local v=table.clone(q)
 if v.jumpOnly then hum.state='free'
 elseif v.unparryable then nextDodgeAt=12
 else S.parry.parryEnabled=false end
 v.attacker=mob
 v.hitAt=10.04
 v.handled,v.plannedAction=false,nil
 local act=executeDefense(v,10,.15,.10,.2)
 return act and v.plannedAction or v.skipReason
end
function RangedProbe(k,spd,reach,gravity)
 reset()
 ranged('Shot',17,mob,k,vec(0,0,16),vec(0,0,-1),spd,reach,110,gravity)
 step()
 return queue[1]
end
local function cases()
 reset()
 assert(PE.mobAtkCount==442)
 assert(PE.getMobAttack("AsteriusTheTaurusKing","StormCall",false).storm.bolts==10)
 assert(PE.getMobAttack("AsteriusTheTaurusKing","StormCall",true).storm.bolts==14)
 assert(PE.getMobAttack("WythegeTheHippocampus","TidalRushSwim",false))
 assert(PE.resolveAnimTrack({Animation={AnimationId=""}})==nil)
 assert(PE.resolveAnimTrack({Name="Unknown",Animation={AnimationId=libs.AnimData.RisingCut.id},Priority=4})==nil)
 assert(#CheckAnim("RisingCut",libs.AnimData.RisingCut)==1)
 assert(#CheckAnim("MindbreakerStrike",libs.AnimData.MindbreakerStrike)==2)
 for _,shape in ipairs({"circle","sphere","cone","lane","box","ring"})do
  local g={shape=shape,angle=90,range=10,width=5}
  local function inside(x,y,z)return isPointInThreatGeo(vec(x,y,z),cf(),g,0)end
  assert(inside(0,0,-13.5) and inside(0,0,-13.49) and not inside(0,0,-13.51),shape)
  assert(not inside(0,18,-6),shape)
  assert(inside(0,0,9)==(shape=="circle" or shape=="sphere" or shape=="ring"),shape)
  if shape=="lane" or shape=="box" then assert(inside(4.25,0,-9) and not inside(4.26,0,-9)) end
  if shape=="sphere" then assert(inside(0,13.5,0) and not inside(0,10,-10)) end
 end
 assert(computeProjectileTTC(vec(0,0,10),vec(0,0,-10),1,vec(),vec(),1,2)==.8)
 assert(not computeProjectileTTC(vec(2.01,0,10),vec(0,0,-10),1,vec(),vec(),1,2))
 reset()
 local ring={shape='ring',innerRadius=7,outerRadius=12}
 assert(not isPointInThreatGeo(vec(0,0,-3.49),cf(),ring,0))
 assert(isPointInThreatGeo(vec(0,0,-3.5),cf(),ring,0))
 local wave={fixedOriginCF=cf(),geo={shape='ring',range=200},waveStartAt=10,waveSpeed=85,waveFrom=14,waveArc=120,waveReach=200}
 hrp.Position=vec(0,0,-22.5);assert(threatInside(wave,.125))
 hrp.Position=vec(0,0,22.5);assert(not threatInside(wave,.125))
 hrp.Position=vec(0,0,-32.125);assert(threatInside(wave,.125))
 hrp.Position=vec(0,0,-32.135);assert(not threatInside(wave,.125))
 for _,p in ipairs({.01,.25})do
  reset();ping=p
  local q=add(.06);step();assert(q.handled and q.windowMs==math.round(114+p*900))
 end
 for _,k in ipairs({'ParalysedUntil','Ragdolled','BoundUntil','clash','pin'})do
  reset()
  if k=='clash' then activeClash=true elseif k=='pin' then activePin=true else char[k]=k=='Ragdolled' and true or 111 end
  local q=add(.06);step();assert(not q.handled and #requests==0 and q.skipReason)
  step(10.20);assert(#queue==0 and PE.logs[1].ev=='SKIP' and PE.logs[1].stage=='expired')
 end
 reset();char.StunnedUntil=111;add(.08);step();assert(requests[1][2]=='parry' and nextParryAt==11)
 reset();add(.08);step();assert(blockingActive);step(10.6);assert(not blockingActive and requests[2][2]==false)
 reset();add(.08);step();handleCombatEvent('Hit',{target=char,attacker=mob,result='hit'});assert(nextParryAt>clock and PE.logs[#PE.logs].stage=='outcome')
 reset();hum.state='free';local q=add(.08,mob,{jumpOnly=true});step();assert(not q.handled and #PE.logs==0)
 hum.state=nil;step(10.03);assert(q.handled and hum.Jump)
 assert(PE.matchOutcome(mob,clock+.1,'dodged').match=='unmatched')
 for _,same in ipairs({true,false})do
  reset();local q1=add(.06);local q2=add(.12,same and mob or other,{source='D',unparryable=true})
  step();assert(q1.plannedAction=='Dodge' and #requests==1);step(10.04);assert(#requests==1)
  reset();q1=add(.06);q2=add(.12,same and mob or other,{source='D',unparryable=true,geo={shape='circle',range=1},fixedOriginCF=cf(200,0,0)})
  step();assert(q1.plannedAction=='Block' and not q2.handled)
 end
 reset();local h=add(.05,mob,{hitIndex=1});add(.05,mob,{hitIndex=1});add(.09,mob,{hitIndex=2});assert(#queue==2)
 local function area(k,rad,delay,shape)handleCombatEvent('AoE',hrp.Position,rad,delay,nil,mob,nil,nil,k,shape)end
 for _,first in ipairs({true,false})do
  reset();mob.MobId='NatoTheColonelTaurus'
  if first then area('NumbingImpact',16,.9)end
  handleCombatEvent('Telegraph',mob,.9,nil,0,'NumbingImpact')
  if not first then area('NumbingImpact',16,.9)end
  assert(#queue==1 and queue[1].geoSource=='SERVER_AOE' and not queue[1].preferDodge)
  area('unrelated',16,.9);assert(#queue==2 and queue[2].catalogMiss)
 end
 reset();area('Ball',5,.1,'sphere');assert(queue[1].geo.shape=='sphere')
 for _,id in ipairs({'Dragonslayer','Lizardslayer'})do
  reset();mob.WeaponId=id
  handleCombatEvent('DragonLeap',mob,hrp.Position,15,1)
  assert(queue[1].deathblow==(id=='Dragonslayer'));S.parry.mode='Dodge Only';step()
  assert(queue[1].plannedAction==(id=='Dragonslayer' and 'Block' or 'Dodge'))
 end
 reset();local function shot(i)
  ranged('Shot',i,mob,'ElvenLongbow',vec(0,0,26),vec(0,0,-1),100,300,109.8,0)
 end
 shot(1);shot(2);step()
 assert(#queue==2 and math.abs(queue[1].hitAt-10.054)<.001 and queue[1].serverSynced)
 reset();ranged('Shot',3,mob,'ElvenLongbow',vec(0,0,26),vec(0,0,-1),100,300,110,0);step()
 assert(#queue==1 and #requests==0);ranged('Land',3);assert(#queue==0)
 reset();handleCombatEvent('QuakeRing',mob,vec(),110,38,200,2.6)
 handleCombatEvent('QuakeRing',mob,vec(),110,38,200,2.6);assert(#queue==1)
 clock=clock+.9;handleCombatEvent('QuakeRing',mob,vec(),110.9,38,200,2.6);assert(#queue==2)
assert(math.abs(queue[2].hitAt-10.9-4/38)<.00001)
 reset();clock=10.09
 handleCombatEvent('QuakeRing',mob,vec(),110,38,200,2.6)
 assert(math.abs(queue[1].ringStartAt-10)<.00001 and queue[1].ringSpeed==38 and queue[1].serverSynced)
 reset();mob.MobId="AsteriusTheTaurusKing";mob.FinalPhase=true
 handleCombatEvent('Telegraph',mob,1,nil,.3,"KingsWrath")
 assert(#queue==8)
 for i=1,8 do
  local t=111.3+(i-1)*.9
  handleCombatEvent('QuakeRing',mob,vec(0,0,-29),t,38,200,2.6)
  assert(#queue==8 and queue[i].ringServerTime==t and queue[i].ringBand==3 and queue[i].phase=="finalPhase")
 end
 boss('PhaseCutscene');assert(#queue==0)
 mob.FinalPhase=false;handleCombatEvent('Telegraph',mob,1,nil,0,'Kingquake');assert(#queue==3 and queue[1].phase=='base')
 reset();handleCombatEvent('HammerRing',mob,vec(),110,32,16,2.5)
 assert(queue[1].geoSource=='HAMMER_RING' and queue[1].hitAt==10.125)
 step(10.08);assert(queue[1].plannedAction=='Block')
 reset();boss('Drip',vec(),hrp.Position,109.9,.2,6,1,false);step(10.06);assert(queue[1].plannedAction=='Dodge')
 reset();hum.JumpPower=0;local jump=add(.07,mob,{jumpOnly=true});step()
 assert(not jump.handled and jump.skipReason=="Jump disabled");hum.JumpPower=50
 reset();local a1=add(.05);local a2=add(.11,mob,{hitIndex=2})
 step();assert(a1.handled and not a2.handled);step(10.02)
 assert(#requests==1 and a2.handled and PE.logs[1].localOk and PE.logs[2].stage=='held')
 reset();add(.08);step();add(.09,other,{jumpOnly=true});step(10.02);assert(not blockingActive and hum.Jump)
 reset();S.parry.predictVel=true
 local q=add(.08,mob,{geo={shape="circle",range=2}})
 hrp.Position=vec(0,0,20);step();assert(not q.handled)
 hrp.Position=vec(0,0,0);step(10.02);assert(q.handled)
 S.parry.predictVel=false
 reset();local save=remote.FireServer;remote.FireServer=function()error('offline')end
 q=add(.06);step();assert(not q.handled and q.localOk==false)
 step(10.21);assert(PE.logs[1].localOk==false and PE.logs[1].stage=='expired')
 remote.FireServer=save
 reset();handleCombatEvent("Telegraph",mob,.1,"unblockable",0,"no-id")
 assert(queue[1].catalogMiss and not queue[1].forceDodge)
 step();assert(queue[1].plannedAction=="Block")
 reset();handleCombatEvent("EnsnareChase",mob,2,110,{{character=other,vine=2,travel=.4}})
 assert(#queue==0)
 handleCombatEvent("EnsnareChase",mob,2,110,{{character=char,vine=2,travel=.4}})
 assert(math.abs(queue[1].hitAt-10.4)<.0001);step(10.37);assert(queue[1].plannedAction=="Dodge")
 reset();handleCombatEvent("BrandVeins",mob,vec(),110,{90,0,90,-20,.3},1,.7,3.5)
 assert(#queue==0)
 handleCombatEvent("BrandVeins",mob,vec(),110,{0,0,0,-10,.3},1,.7,3.5)
 assert(math.abs(queue[1].hitAt-11.3)<.0001);step(11.26);assert(queue[1].plannedAction=="Dodge")
 reset();handleCombatEvent("SkillMotion",mob,"StormCall",0);assert(#queue==0)
 handleCombatEvent("StormBolt",mob,hrp.Position,5,.7)
 handleCombatEvent("StormBolt",mob,hrp.Position+vec(1,0,0),5,.7)
 handleCombatEvent("StormBolt",mob,hrp.Position,5,.7);assert(#queue==2)
 step(10.65);assert(queue[1].plannedAction=='Block' and #requests==1)
 reset();ranged('Shot',40,mob,'ElvenLongbow',vec(0,0,26),vec(0,0,-1),100,300,110,0);step()
 hrp.Position=vec(8,0,-4);step(10.22);assert(#requests==0 and not queue[1].handled)
 reset();handleCombatEvent('SkillChain',mob,'LordsCleave',9);assert(#queue==0)
 reset();handleCombatEvent('Action',mob,'Skill','EnGarde','Rapier');assert(#queue==0)
 handleCombatEvent('Countered',mob,'EnGarde');assert(#queue==1)
 reset();handleCombatEvent('Action',mob,'Skill','Skybreaker','Greatsword')
 handleCombatEvent('SkillMotion',mob,'Skybreaker',1)
 assert(#queue==1 and queue[1].geoSource=='PVP_SKILLMOTION')
end
cases()
"""
lua.execute(code)
print('PASS: queue, scheduler, geometry, animation, overlap, status, clock, jump, projectiles, phase, PvP and merge order')
G=lua.globals()

# Matrix generation: separate the checked client path from an unobserved server verdict.
def obj(t):
 if lua_type(t)!='table':return t
 if len(t) and len(t)==len(list(t.keys())):return [obj(t[i+1]) for i in range(len(t))]
 return {str(k):obj(v) for k,v in t.items() if k not in ['sounds','color','icon','_hitsline','_idline']}
def js(v):return json.dumps(v,sort_keys=True,separators=(',',':'),ensure_ascii=True)
def vals(t):return [t[i+1] for i in range(len(t))]
def ms(x):return round(x*1000,4) if x!=None else '-'
def seq(v):return ';'.join(str(a) for a in v) or '-'
def lineR(marker):return '04_timing_runtime.lua:'+str(ln(R,marker))
def lineA(marker):return '03_anim_catalog.lua:'+str(ln(A,marker))
def ref(evt):
 return lineR('evName == "'+evt+'"') if 'evName == "'+evt+'"' in R else lineR('evName ~= "'+evt+'"')
def runprobe(h):
 # Preserve the original hit; Probe uses a clone in a fresh actor/clock sandbox.
 act=G.Probe(h)
 assert act in ('Block','Dodge','Jump'),(h.source,act)
 if h.jumpOnly:assert act=='Jump'
 if h.unparryable:assert act=='Dodge'
 if h.deathblow:assert act=='Block'
 return act
def same(x,y):return len(x)==len(y) and all(abs(a-b)<.00001 for a,b in zip(x,y))
matrix=[];chains=[];hits=[];extra=[];animations=[]
D=P.parents[1]/'StarterPlayer/StarterPlayerScripts'
def georec(h):
 return dict(source=h.geoSource,origin='fixed' if h.fixedOriginCF else 'actor',geometry=obj(h.geo),ringSpeed=h.ringSpeed,ringBand=h.ringBand,waveSpeed=h.waveSpeed,waveFrom=h.waveFrom,waveArc=h.waveArc,serverClock=bool(h.serverSynced))
def entry(category,name,phase,k,source,t,path,queue,allowed,expected,why,*,clip='-',na=False,external=False,asset=None,scale=1,meta='PASS'):
 ismob=source.startswith('MobData')
 got=[h.hitAt-10 for h in queue]
 if len(queue)>1 and (phase in ('Combos','Moves','HolyMoves','ItemMoves','SkillData') or t.hits or queue[0].geoSource=='MOBCLIP_MULTI'):
  chain=vals(G.Sequence(lua.table_from(queue)))
  assert len(chain)==len(queue)
  for idx,h in enumerate(chain,1):
   chains.append(dict(actor=name,attack=k,phase=phase,fixture=source,hit=idx,scheduled_ms=ms(h.hitAt-10),local_input=h.plannedAction if h.localOk else '-',result='requested' if h.localOk else 'held' if h.handled else 'skipped',reason=h.skipReason or h.fallback or '-',server='UNKNOWN'))
 actions=[runprobe(h) for h in queue]
 fall=[G.Fallback(h) for h in queue]
 if allowed in ['DODGE','PARRY','JUMP'] and not na:
  assert all(v==dict(DODGE='Dodge',PARRY='Block',JUMP='Jump')[allowed] for v in actions),(name,k,actions)
 observed=[(h.ringStartAt or h.waveStartAt or h.hitAt)-10 for h in queue]
 timing='N/A' if na else 'UNKNOWN' if not queue else 'PARTIAL' if not expected or external else 'PASS' if same(observed,expected) else 'MISMATCH'
 if timing=='MISMATCH':why+='; offset/count differs from direct schedule'
 for i,h in enumerate(queue):
  hits.append(dict(actor=name,phase=phase,attack=k,fixture=source,hit_index=i+1,queue_idx=h.hitIndex or '-',path=path,source=h.source,
   expected_ms=ms(expected[i]) if expected and i<len(expected) else '-',start_ms=ms(observed[i]),hit_at_ms=ms(got[i]),
   runtime_geometry=js(georec(h)),chosen=actions[i],fallback=fall[i],runtime_test='PASS',timing_status=timing))
 status='N/A' if na else 'UNKNOWN' if not actions else 'PARTIAL'
 data=dict(category=category,actor=name,phase=phase,attack_weapon_skill=k,source_fixture=source,kind=t.kind or phase,
  animation_id=asset or 'NOT_REQUIRED',animation_basis='RangedData.shoot; Shot determines flight' if asset else 'Event identity, no required track ID',
  clip_source=clip,detection_path=path,hit_index=seq(range(1,len(queue)+1)),hit_offset_ms=seq(map(ms,got)),expected_start_ms=seq(map(ms,expected or [])),
  windup_ms=ms(t.telegraph if ismob else t.windup),hold_ms=ms(t.hold) if isinstance(t.hold,(float,int)) else '-',
  interval_ms=ms(t.interval),duration_ms=ms(t.duration or t.motion),recover_ms=ms(t.recover or t.postDelay),
  scale=scale,fixture_geometry=js(obj(t)),runtime_geometry=js([georec(h) for h in queue]),
  allowed_responses='N/A' if na else allowed,chosen_response=seq(actions),fallback=seq(fall),
  catalog_status=meta,timing_status=timing,geometry_status='N/A' if na else 'PARTIAL' if queue else 'UNKNOWN',
  runtime_test_status='N/A' if na else 'PASS' if actions else 'UNKNOWN',final_status=status,
  evidence=';'.join([ref(e) for e in path.split('+')]+[lineR('local function executeDefense'),lineR('local inputSent'),lineA('function PE.getMobAttack(') if ismob else lineR('local function buildSkillGeo') if phase=='SkillData' else lineR('local function enqueueThreat')]),
  unresolved_reason=why)
 matrix.append(data)
def record_extra(event,k,i,t,queue,exp,src,why):
 times=[h.hitAt-10 for h in queue]
 actions=[runprobe(h) for h in queue]
 if exp:assert same(times,exp),(event,k,i,times,exp)
 extra.append(dict(event=event,id=k,step=i,fixture=src,definition=js(obj(t)),expected_ms=seq(map(ms,exp)),runtime_ms=seq(map(ms,times)),action=seq(actions),fallback=seq(G.Fallback(h) for h in queue),test='PASS' if queue else 'UNKNOWN',status='PARTIAL' if queue else 'UNKNOWN',evidence=ref(event),reason=why))
for x in rows:
 v,a=getattack(x);n,k,g=x['actor_id'],a.id,x['phase']
 source='MobData.luau:'+x['line']
 category=('boss/'+g if v.boss else 'miniboss' if v.miniboss else 'mob')
 req=x['required_response']
 assert req==('JUMP' if a.jumpOnly else 'PARRY' if a.deathblow!=None else 'DODGE' if a.parryable==False else 'EITHER')
 t=G.CheckClass(n,k,g,req)
 assert t.phase==g and t.id==k,(n,g,k,t.phase)
 base=(a.telegraph or 0)+(a.hold or 0)
 q=vals(G.Trace(n,g,k,a.telegraph or 0,a.hold or 0,None))
 expected=[];path='Telegraph';external=False
 model=v.model or n;tm=templates[model];clipname=tm and (tm.attacks[a.clipAs or k] or tm.attacks[k])
 clip=files.get(('IllfangTheKoboldLord' if model.endswith('LordV2') else model,clipname),'-')
 why='No server hit volume or live marker confirmation'
 na=bool(a.feint or a.damage==0 and not (a.lifeRings or a.breath or k=='LastStand' or a.bind))
 if na:
  assert not q,(k,len(q))
  why='Feint; no independent hit' if a.feint else 'No direct damage; summon, stance or call is not its child attack'
 elif a.storm:
  path+='+StormBolt';external=True
  expected=[a.storm.lead+dt for dt in vals(a.storm.at)]
  q=[G.Special(n,g,k,'bolt',i,a.storm.radius,t0) for i,t0 in enumerate(expected)]
  assert same([h.hitAt-10 for h in q],expected)
  why='Three synthetic wave delays; per-bolt targets/count and server emission not proven; not a cast forecast'
 elif a.id in ('HeartbeatPulse','SwordWhirl'):
  evt='pulse' if a.id=='HeartbeatPulse' else 'wave'
  path+='+'+('NeriusRing' if evt=='pulse' else 'PoisonWave');external=True
  expected=[base+i*a.interval for i in range(a.hits)]
  q=[G.Special(n,g,k,evt,i,a.rings or a.wave,dt) for i,dt in enumerate(expected)]
  assert same([(h.ringStartAt or h.waveStartAt)-10 for h in q],expected)
  why='Injected each server start; spacing/turns and player motion not verified live'
 elif a.kind in ('ensnare','brand','growth','roof') or a.lifeRings:
  evt='NeriusLifeRing' if a.lifeRings else dict(ensnare='EnsnareChase',brand='BrandVeins',growth='GrowthStart',roof='RoofDrop')[a.kind]
  path+='+'+evt;external=True
  delay=a.ensnare.chase[1] if a.ensnare else a.roof.drop.fall if a.roof else 0
  q=[G.Special(n,g,k,evt,1,a.brand or a.growth or a.lifeRings,delay)]
  why={'brand':'Segment filter at receipt; movement and spray not proven','growth':'Homing after start not modelled','ensnare':'Requires targeted character and travel event','roof':'Drop tested; rain/vines and rings need actual events','stalks':'Inward ring sample; dynamic zone and number of emissions unknown'}[a.kind]
 elif a.lob or a.blows and not q:
  path+='+AoE';external=True
  pairs=[(a.radius,a.lob.flight)] if a.lob else [(b.r,base+b.t) for b in vals(a.blows)]
  q=[G.Special(n,g,k,'AoE',i,r,dt) for i,(r,dt) in enumerate(pairs)]
  expected=[max(dt,.05) for _,dt in pairs]
  assert same([h.hitAt-10 for h in q],expected)
  why='AoE at synthetic target per payload; actual center, ordering and dispatch unverified'
 elif a.breath:
  why='Zero parent damage; nested breath damage and ticks lack validated onset and response'
 elif a.hits:
  expected=[base+i*a.interval for i in range(a.hits)]
  assert same([(h.ringStartAt or h.hitAt)-10 for h in q],expected),(n,k)
  why='Nominal interval checked; alternate beats, cooldown chain and server contact unresolved'
 elif q and q[0].geoSource=='MOBCLIP_MULTI':
  marks=vals(tm.clips[clipname].impact)
  expected=[base+x-marks[0] for x in marks]
  assert same([h.hitAt-10 for h in q],expected)
  why='Procedural clip impacts; damage on every marker and body extents unconfirmed'
 elif q and q[0].geoSource=='MOBDATA':
  expected=[base]
  if a.kind not in ('aoe','melee','snore','throw'):why='Generic volume only: '+a.kind+' secondary geometry/time unknown'
 elif q:why='Dynamic '+q[0].geoSource+'; actor path, body extent or secondary timing unconfirmed'
 else:why='No queue from isolated Telegraph; follow-up event unknown'
 if a.combo:why+='; conditional repetitions need new signals'
 if a.followUp or a.followup:why+='; conditional follow-up not guaranteed'
 if req!='EITHER':assert q,(n,k)
 entry(category,n,g,k,source,a,path,q,req,expected,why,clip=clip,na=na,external=external,scale=v.scale or 1)
for x in weapons:
 t=getmove(x);n,k,g=x['weapon'],x['skill_id'],x['source']
 skill=g=='SkillData';cat='skill' if skill else 'PvP combo' if g=='Combos' else 'PvP move'
 src=('SkillData' if skill else 'CombatConfig')+'.luau:'+x['line']
 path='Action';q=vals(G.Trace(n,g,k,0,0,n))
 exp=[t.windup+h.at for h in vals(t.hits)]
 why='Default actor, no haste/shield, server hit volume unverified'
 external=False
 if skill:
  h=t.hits[1]
  if t.counter and not h:
   assert not q
   path+='+Countered';q=vals(G.SubSkill('Countered',k,None))
   exp=[r.at for r in vals(t.counter.hits)]
   why='Only the counter event produces hits; target direction unconfirmed'
  elif h and h.bolt:
   assert not q
   q=[G.Special(n,g,k,'bolt',1,h.area,h.bolt.warn)]
   exp=[h.bolt.warn];path+='+StormBolt';external=True
   why='Synthetic impact center; aim and actual event delay unconfirmed'
  else:
   assert len(q)==len(t.hits)
   why='Skill hold/release, moving origin and server hit volume unverified'
  for charge in ([0,.5,1] if t.leap else [0]):
   seq2=vals(G.SubSkill('SkillMotion',k,charge))
   scaled=c.leapFor(t,charge)
   direct=[hit.at for hit in vals(scaled.hits) if not hit.bolt]
   assert len(seq2)==len(direct)
   if t.leap:assert abs(seq2[0].geo.range-scaled.leap.radius)<.00001
   record_extra('SkillMotion',k,charge,t,seq2,direct,src,'Countered or StormBolt required' if not direct else 'Conditional release; actor pose unknown')
  f=t.followUp
  parts=[]
  if t.counter:parts.append(('Countered',0,t.counter))
  if f:
   if f.finish:parts.append(('SkillFinish',0,f.finish))
   if f.stance:parts.append(('SkillLunge',0,f.stance.lunge))
   if f.chain or f.volley:parts.extend(('SkillChain',j,step) for j,step in enumerate(vals((f.chain or f.volley).steps),1))
  for evt,j,part in parts:
   sub=vals(G.SubSkill(evt,k,j))
   exp2=[(0 if evt=='Countered' else part.windup)+r.at for r in vals(part.hits) if not r.bolt]
   assert len(sub)==len(exp2)
   record_extra(evt,k,j,part,sub,exp2,'SkillData.luau:'+str(part._hitsline),'No aim on SkillChain; awaiting StormBolt' if not sub else 'Triggered branch only; additional FX not server proof')
   if not sub:
    b=part.hits[1]
    record_extra('StormBolt',k,j,b,[G.Special(n,g,k,'bolt',1,b.area,b.bolt.warn)],[b.bolt.warn],'SkillData.luau:'+str(part._hitsline),'Target and delay injected')
  if parts:why+='; see branches.csv'
 if t.leap:why+='; final landing/radius depends on charge'
 assert same([h.hitAt-10 for h in q],exp),(k,exp)
 entry(cat,n,g,k,src,t,path,q,'PARRY' if t.deathblow is not None else 'EITHER',exp,why,external=external)
assert len(matrix)==574
for k,weapon in sorted(ranged.Tools.items()):
 q=G.RangedProbe(k,weapon.speed,weapon.range,weapon.gravity)
 assert q and q.serverSynced
 entry('ranged',k,'Shot',weapon.kind,'RangedData.luau:'+str(11 if weapon.kind=='arrow' else 49),weapon,'Shot',[q],'UNKNOWN',[],
 'Tangent TTC, heuristic radii, gravity between frames and landing unconfirmed',external=True,asset=str(weapon.anims.shoot))
print('sequence tests',len(chains),co.Counter(x["result"] for x in chains))
print('OK: primary',len(matrix),'hit probes',len(hits),'branches',len(extra))

for k,clip in sorted(anim.items()):
 hs=vals(G.CheckAnim(k,clip))
 expected=[t-clip.start for t in vals(clip.hits)]
 assert same([h.hitAt-10 for h in hs],expected)
 actions=[runprobe(h) for h in hs]
 fixture='AnimData.luau:'+str(ln('\n'.join(read('AnimData')),'\t'+k+' = {'))
 animations.append(dict(name=k,id=clip.id.split('//')[-1],fixture=fixture,markers_ms=seq(map(ms,vals(clip.hits))),start_ms=ms(clip.start),eta_ms=seq(map(ms,expected)),actions=seq(actions),test='PASS',status='PARTIAL' if hs else 'N/A',reason='Exact track, no verified actor/skill binding' if hs else 'No attack marker',runtime=lineA('function PE.resolveAnimTrack')))
for k,w in sorted(ranged.Tools.items()):
 for role,num in sorted(w.anims.items()):
  assert not len(G.CheckAnim(role,lua.table(id=str(num),start=0,finish=1)))
  animations.append(dict(name=k+'.'+role,id=num,fixture='RangedData.luau:'+str(ln('\n'.join(read('RangedData')),str(num))),markers_ms='-',start_ms='-',eta_ms='-',actions='-',test='PASS',status='N/A',reason='No contact marker; Shot carries trajectory',runtime=lineA('local ranged = LS.shared')))
assert len(animations)==33
for a in animations:a['same_id_count']=sum(str(r['id'])==str(a['id']) for r in animations)
tracked=set(re.findall(r'evName [~=]= "(\w+)"',R))
sites=co.defaultdict(set)
# Index visible client comparisons for each remote's dispatch parameter. These are not server publishers.
for file in sorted(D.rglob('*.luau')):
 text=file.read_text(encoding='utf-8-sig',errors='replace')
 if not any(token in text for token in ('CombatEvent','BossEvent','RangedEvent')):continue
 rel=file.relative_to(D).as_posix()
 for num,line in enumerate(text.splitlines(),1):
  if len(line)>2000:continue
  for var,event in re.findall(r'\b(\w+)\s*[~=]=\s*"(\w+)"',line):
   if event in tracked or (var.startswith('text') and ('CombatEvent' in text or 'BossEvent' in text or 'RangedEvent' in text) and re.match(r'[A-Z]',event)):
    sites[event].add(f'{rel}:{num}')
  if 'NicholasFXClient' in rel:
   match=re.match(r'\s*(Nicholas\w+) = \w+,',line)
   if match:sites[match[1]].add(f'{rel}:{num}')
events=[]
for event in sorted(tracked|set(sites)):
 active=event in tracked
 events.append(dict(event_or_candidate=event,fixture_comparisons=seq(sorted(sites[event])),runtime=ref(event) if active else '-',status='PARTIAL' if active and sites[event] else 'UNKNOWN',reason='Client comparison only; not proof of publication' if active else 'No direct named branch; candidate may be FX, state or unrelated string'))
summary=[]
for group in dict.fromkeys(x['category'] for x in matrix):
 members=[x for x in matrix if x['category']==group];n=len(members)
 cnt=co.Counter(r['final_status'] for r in members);tested=sum(r['runtime_test_status']=='PASS' for r in members)
 summary.append(dict(group=group,entries=n,action_tested=tested,action_pct=round(100*tested/n,2),timing_pass=sum(r['timing_status']=='PASS' for r in members),partial=cnt['PARTIAL'],unknown=cnt['UNKNOWN'],na=cnt['N/A'],supported=0,supported_pct=0))
 print(*summary[-1].values())
dump('sequences',chains);dump('matrix',matrix);dump('hits',hits);dump('branches',extra);dump('animations',animations);dump('coverage',summary);dump('events',events)
dump('unresolved',[{c:r[c] for c in ('category','actor','phase','attack_weapon_skill','source_fixture','final_status','unresolved_reason')} for r in matrix if r['final_status']!='N/A'])
audit=json.loads((root/'audits/auditlog.json').read_text(encoding='utf-8-sig'))
logs=audit['logs'];assert len(logs)==184 and all(v['animId']=='-' for v in logs)
by=co.defaultdict(list)
for v in logs:by[v['hb']].append(v['seq'])
dump('telemetry',[dict(hb=k,count=len(v),seq=seq(v),anim_id='-',runtime=lineA('animId = (info and info.animId)') if 'animId = (info and info.animId)' in A else lineA('or (item and item.animId)')) for k,v in sorted(by.items())])
print('fixture',len(identities),len(set(row[0] for row in identities)),len(set((r[0],r[1]) for r in identities)),len(set(row[3] for row in identities)),'events',len(tracked),'candidates',len(events),'timing',co.Counter(r['timing_status'] for r in matrix))
print('action probes',co.Counter(h['chosen'] for h in hits),'branch hits',sum(len(r['action'].split(';')) for r in extra if r['action']!='-'))
print('11 dodge-only, 9 numeric deathblows and 3 jump-only phase entries: tested')

