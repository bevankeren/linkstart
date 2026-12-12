"""Reproduce from the repository root: python audits/floor3/nerius/replay.py.
Uses sandboxed handlers, no live game, writes only the local Nerius report CSVs.
"""
from pathlib import Path
from collections import Counter
here=Path(__file__).resolve().parent
__file__=str(here.parents[2]/'tests/floor3_review.py')
harness=Path(__file__).read_text(encoding='utf-8-sig').split('# Playtest mapping')[0]
exec(harness.rsplit('lua.execute(code)',1)[0])
import hashlib
assert R==(root/'src/04_timing_runtime.lua').read_text(encoding='utf8')
print('src/04_timing_runtime.lua',hashlib.sha256(R.encode()).hexdigest()[:16])
O=here/'after'
O.mkdir(exist_ok=True)
play=Path(os.environ.get("LINKSTART_F3_LOGS",F.parent/"floor 3 playtest"))
D=F/'StarterPlayer/StarterPlayerScripts'
a0=m.NeriusTheEvilTreant
name='NeriusTheEvilTreant'
allmoves=[(g,a) for g,b in [('base',a0),('finalPhase',a0.boss.finalPhase)] for a in b.attacks.values()]
def trace(g,a):return G.Trace(name,g,a.id,a.telegraph,a.hold or 0,None)
def clean(t):
 if lua_type(t)!='table':return t
 if len(t) and len(t)==len(list(t.keys())):return [clean(t[i+1]) for i in range(len(t))]
 return {str(k):clean(v) for k,v in t.items() if k not in ['sounds','color','_hitsline','_idline']}

assert len(allmoves)==37
def ms(x):return round(1000*x,3)
def join(it):return ';'.join(map(str,it)) or '-'
def js(t):return json.dumps(t,sort_keys=True,separators=(',',':'))
def arr(t):return [t[i+1] for i in range(len(t))]
def times(q):return join(ms(t.hitAt-10) for t in q)
# Exercise the actual runtime with the client callback argument order.
# Load the actual fixture module in the same sandbox; strip only Luau syntax.
life_src=re.sub(r': number(?=[,)])','', '\n'.join(read('LifeRings')))
life_src=life_src.replace('if v7 > 0 then (v3 - result.len[v4]) / v7 else 0','v7 > 0 and (v3 - result.len[v4]) / v7 or 0')
lua.execute('math.clamp=function(x,a,b)return math.max(a,math.min(x,b))end')
lua.globals().libs.LifeRings=load(life_src,None)
lua.execute(code+r"""
math.atan2 = math.atan2 or math.atan
table.find=table.find or function(t,v) for i,x in ipairs(t) do if x==v then return i end end end
function Cast(phase,key)
 reset()
 game.PlaceId=95274786237968
 mob.MobId='NeriusTheEvilTreant';mob.FinalPhase=phase=='finalPhase'
 local cast=PE.getMobAttack(mob.MobId,key,mob.FinalPhase)
 local function cue()handleCombatEvent("Telegraph",mob,cast.telegraph,nil,0,key)end
 return function(kind,a,b,c,d)
  if kind=='cue' then cue()
  elseif kind=='vine' then handleCombatEvent('VineSpin',mob,vec(),a,b,cast.vines,c,d)
  elseif kind=='offsetVine' then handleCombatEvent('VineSpin',mob,vec(80,0,40),a,b,cast.vines,c,d)
  elseif kind=='floor' then game.PlaceId=a
  elseif kind=='end' then handleCombatEvent('VineSpinEnd',mob,a)
  elseif kind=='aoe' then handleCombatEvent('AoE',vec(-a,0,-b),c,d,nil,mob,nil,nil,key)
  elseif kind=='spin' then handleCombatEvent('SpinCharge',mob,vec(),a,b,c,d)
  elseif kind=='sprout' then handleCombatEvent('SproutSoon',hrp.Position,a,b)
  elseif kind=='slam' then handleCombatEvent('NeriusRing',mob,vec(),110.5,a,b,c,nil,nil,'slam')
  elseif kind=='sweep' then handleCombatEvent('RootSweep',mob,vec(),a,b,110,c,2,50,3)
  elseif kind=='sweepEnd' then handleCombatEvent('RootSweepEnd',mob)
  elseif kind=='whirlpool' then handleCombatEvent('WhirlpoolEnd',mob)
  elseif kind=='fx' then handleCombatEvent('NeriusFXEnd',nil,nil,mob)
  elseif kind=='time' then return nextParryAt,nextDodgeAt,clock
  elseif kind=='parried' then handleCombatEvent('Hit',{attacker=mob,target=char,result='parried'})
  elseif kind=='cancel' then handleCombatEvent('Cancel',mob)
  elseif kind=='phase' then boss('PhaseCutscene')
  elseif kind=='locked' then char.ParalysedUntil=a
  elseif kind=='tick' then step(a)
  elseif kind=='pos' then hrp.Position=vec(a,b,c)
  elseif kind=='block' then S.parry.parryEnabled=a
  elseif kind=='life' then
   local l=cast.lifeRings
   mob.FindFirstChild=function()return {IsA=yes,Position=vec(l.lean,l.rise,0)} end
   handleCombatEvent('NeriusLifeRing',mob,vec(),a,b,l.speed,l.throat,l.zone,l.rise,999,c and vec(c,0,0) or nil)
  elseif kind=='lifeEnd' then handleCombatEvent('NeriusLifeRingsEnd',mob)
  elseif kind=='dash' then handleCombatEvent('LungeDash',mob,vec(),vec(0,0,-110),a,b)
  end
  return queue,activeWhirls[mob],#requests
 end
end
""")
G=lua.globals()
replay=[]
def finding(test,expected,observed,evidence,status):
 replay.append(dict(test=test,fixture_or_invariant=expected,runtime=observed,evidence=evidence,status=status))
def passed(test,expected,observed,evidence):
 finding(test,expected,observed,evidence,'PASS')
for g in ('base','finalPhase'):
 for yaw in (0,1.5):
  for sign in (-1,1):
   for reverse in (False,True):
    run=G.Cast(g,'VineSpin')
    if not reverse:assert len(run('cue')[0])==0
    q,w,_=run('vine',yaw,111.4,65,sign)
    if reverse:q,w,_=run('cue')
    assert abs(w.startsAt-11.4)<1e-6 and abs(w.endsAt-20.7)<1e-6
    assert w.length==65 and w.sign==sign and w.phase==g and w.yaw==yaw
    run('pos',30*math.sin(yaw),0,30*math.cos(yaw))
    for t in (10,11.30,11.399,11.401):
     q,_,n=run('tick',t)
     assert n==0 and len(q)==0
    assert run('tick',11.72)[2]==1
    assert run('tick',20.71)[1] is None
   # Independent fixture oracle: the ninth node of each arm, 4 seconds into spin.
   for arm in range(5):
    run=G.Cast(g,'VineSpin')
    run('vine',yaw,111.4,65,sign)
    angle=yaw+arm*math.tau/5+sign*(.3*4+.51*4**2/2-.12*(.3+.51*4)*.25)
    for dist,off in [(5,0),(66,0),(32.5,sign*math.pi/5)]:
     run('pos',dist*math.sin(angle+off),0,dist*math.cos(angle+off))
     assert run('tick',16)[2]==0
    run('pos',32.5*math.sin(angle),0,32.5*math.cos(angle))
    assert run('tick',16)[2]==1
   passed(f'{g} VineSpin yaw={yaw} sign={sign}','start=11.4 end=20.7 length=65','5 arms, both orders, no early or off-arm input','NeriusFXClient:6664-6686,6864-6871,6922-6945,8031-8042')
 for event in ['end','phase','cancel','whirlpool','fx']:
  run=G.Cast(g,'VineSpin');run('cue');run('vine',0,111.4,65,1)
  run('pos',0,0,30);run('locked',120)
  assert len(run('tick',11.72)[0])==1
  assert len(run('tick',11.73)[0])==1
  q,w,_=run(event,110)
  assert not len(q) and w is None
  assert run('tick',12)[2]==0
  passed(g+' '+event,'clear pending VineSpin','0 threats','NeriusFXClient:8067-8075')
 # Translate the center away from the actor; check both sides of the width
 # at the ninth node and the final retraction.
 for offset,expected in [(2,1),(3,0)]:
  run=G.Cast(g,'VineSpin');run('offsetVine',0,111.4,65,1)
  th=-.12*.3*.25
  run('pos',80+32.5*math.sin(th)-offset*math.cos(th),0,40+32.5*math.cos(th)+offset*math.sin(th))
  assert run('tick',11.95)[2]==expected
 run=G.Cast(g,'VineSpin');run('vine',0,111.4,65,1);run('pos',0,0,30)
 assert run('tick',20.6)[2]==0
 run=G.Cast(g,'VineSpin');run('cue')
 assert run('tick',12)[2]==0
 passed(g+' VineSpin geometry','translated center, width=5, retract, cue only','inside=1 outside=0 retract=0 cue=0','MobData:123-139; NeriusFXClient:6922-6936')
# Additional regression checks
run=G.Cast('finalPhase','SwordSpin')
q,_,_=run('spin',110.5,110.95,43.5,6)
h=q[1]
assert len(q)==1 and ms(h.hitAt-10)==950 and h.serverSynced
assert (h.geo.innerRadius,h.geo.outerRadius)==(37.5,49.5)
assert G.Cast('finalPhase','SwordSpin')('spin',110.5,110.95,43.5,None)[0][1].geo.innerRadius==38.5
passed('SwordSpin SpinCharge','950ms from mock now; arg3=start, 4=end, 5=radius/extent, 6=band',
 f'{ms(h.hitAt-10)}ms; inner={h.geo.innerRadius}, outer={h.geo.outerRadius}','NeriusFXClient:7068-7146,8044-8065; MobData:11155-11163; 04:2684-2705')
for key in ['RootEruption','CanopyShake']:
 run=G.Cast('base',key)
 atk=next(a for g,a in allmoves if a.id==key)
 assert not len(run('cue')[0])
 for i,blow in enumerate(arr(atk.blows)):
  assert len(run('sprout',blow.r,atk.sprout.height)[0])==i
  q,_,_=run('aoe',i*6,4,blow.r,atk.telegraph+blow.t)
  assert len(q)==i+1 and q[i+1].geoSource=='SERVER_AOE'
  assert ms(q[i+1].hitAt-10)==ms(atk.telegraph+blow.t)
 assert len(run('sprout',blow.r,11)[0])==len(atk.blows)
 passed(key+' SproutSoon','arg3 is height 11; no deadline in this signal','AoE only: '+times(arr(q))+' ms','NeriusFXClient:5416,7904; MobData:10586-10609,10685-10718')
for rev in [False,True]:
 run=G.Cast('base','Trample')
 if not rev:run('cue')
 for b in arr(next(a.blows for g,a in allmoves if a.id=='Trample')):
  q,_,_=run('aoe',b.left,b.ahead,b.r,.8+b.t)
 if rev:q,_,_=run('cue')
 assert len(q)==3 and [x.hitIndex for x in arr(q)]==[1,2,3]
 assert all(x.geoSource=='SERVER_AOE' and x.fixedOriginCF for x in arr(q))
 assert [ms(x.hitAt-10) for x in arr(q)]==[800,1450,2150]
 measured=str(len(q))+' queue entries: '+times(arr(q))+' ms'
 assert len(run('aoe',-30,2.15,15.6,.8)[0])==4
 assert len(run('aoe',8.2,2.15,15.6,3.5)[0])==5
 passed('Trample '+('AoE first' if rev else 'Telegraph first'),'3 contacts for 3 identical event pairs',measured,'MobData:10623-10659; MobClips/NeriusTheEvilTreant/Trample:10; 04:1104-1124,2167,2521')
for g in ('base','finalPhase'):
 for yaw in (0,1.5):
  for direction in (-1,1):
   run=G.Cast(g,'Spin')
   run('sweep',yaw,direction,4)
   angle=yaw+direction*2
   for rad in [1,51]:
    run('pos',rad*math.sin(angle),0,rad*math.cos(angle))
    assert not run('tick',10)[0][1].sweep.onPath
   run('pos',30*math.sin(angle),0,30*math.cos(angle))
   q,_,n=run('tick',10)
   expected=12-math.asin(3/30)
   assert abs(q[1].hitAt-expected)<1e-6 and n==0
   assert run('tick',10.8)[2]==0
   assert run('tick',expected-.05)[2]==1
   measured=times(arr(q))
   assert len(run('sweepEnd')[0])==0
   passed(f'{g} RootSweep yaw={yaw} dir={direction}','entry at 2-asin(3/30)','entry '+measured+' ms','NeriusAoEFX:1361-1395,1444-1466')
 run=G.Cast(g,'Spin')
 run('pos',0,0,-30);run('sweep',0,1,4)
 q=run('tick',10)[0]
 assert abs(q[1].hitAt-10-math.pi+math.asin(.1))<1e-6
 run('pos',0,0,30)
 assert not run('tick',11)[0][1].sweep.onPath
 assert run('tick',14.01)[2]==0
for yaw in (0,1.5):
 run=G.Cast('base','Spin');run('pos',0,0,-30);run('sweep',yaw,1,4)
 q=run('tick',10)[0]
 assert abs(q[1].hitAt-10-math.pi+yaw+math.asin(.1))<1e-6
 passed(f'RootSweep fixed target yaw={yaw}','pi-yaw-asin(.1)',times(arr(q))+' ms','NeriusAoEFX:1449')
assert not len(G.Cast('base','LifeforceStalks')('cue')[0])
passed('base LifeforceStalks','summon only','0 threats','MobData:10921-10940')
life=next(a.lifeRings for g,a in allmoves if g=='finalPhase' and a.id=='LifeforceStalks')
for lean in [life.lean,-life.lean,None]:
 run=G.Cast('finalPhase','LifeforceStalks')
 run('pos',70,0,0)
 q=run('life',110,90,lean)[0]
 assert len(q)==1 and ms(q[1].hitAt-10)==ms(20/44)
 # Independent chord sum to the 16th fixture node.
 arc=90-16-42
 for i in range(1,17):
  a,b=(i-1)*math.pi/64,i*math.pi/64
  arc+=math.hypot(42*(math.sin(b)-math.sin(a)),20.8*(math.cos(b)-math.cos(a)))
 height=20.8*(1-math.cos(math.pi/4))
 radius=16+42*(1-math.sin(math.pi/4))
 run('pos',radius+(lean or life.lean)*height/20.8,height,0)
 q=run('tick',10.1)[0]
 expected=10+arc/44
 assert abs(q[1].hitAt-expected)<.00002
 measured=times(arr(q))
 assert run('tick',expected-.05)[2]==1
 assert not len(run('lifeEnd')[0])
 passed('finalPhase LifeRing lean='+str(lean),'arc length / 44, shift with height','node 16 at '+measured+' ms','LifeRings:9-62; NeriusAoEFX:1146-1147,3102')
run=G.Cast('finalPhase','LifeforceStalks');run('pos',0,0,0)
run('life',110,90,0);run('life',112,90,0)
assert len(run('tick',10)[0])==2
assert run('tick',12)[2]==0 and len(run('lifeEnd')[0])==0
run=G.Cast('finalPhase','SwordLunge');run('cue')
q,_,_=run('dash',111.2,.25)
assert len(q)==1 and q[1].deathblow and abs(q[1].hitAt-11.45)<1e-5
passed('SwordLunge','1450ms, deathblow, single entry',times(arr(q))+' ms; deathblow=true','MobData:11664; 04:2387-2419')
# Observe cooldown state at #4; compare one isolated simulated outcome after #3.
for feedback in (False, True):
 run=G.Cast('finalPhase','SwordFlurry')
 blows=arr(run('cue')[0])
 assert len(blows)==5
 for frame in range(1,190):
  t=10+frame/60
  run('tick',t)
  if feedback and frame==141:run('parried')
  if frame==182:
   parry,dodge,now=run('time')
   if not feedback:print('SwordFlurry #4 without feedback: remaining ms at impact',ms(parry-blows[3].hitAt),ms(dodge-blows[3].hitAt))
 assert [h.plannedAction for h in blows[:3]]==['Block','Dodge','Block']
 assert blows[3].plannedAction==('Block' if feedback else None)
 if not feedback:assert blows[3].skipReason=='No available defense'
 finding('SwordFlurry #4 mock parry #3='+str(feedback),'observe only',blows[3].plannedAction or blows[3].skipReason,'MobData:11338-11347; CombatConfig:2607,2848','BUTUH DATA')
# Legacy shape/timing is deliberately unchanged outside the Floor 3 place.
run=G.Cast('base','VineSpin');run('floor',2)
assert run('cue')[0][1].geo.range==110
run=G.Cast('base','Trample');run('floor',2);run('cue')
assert len(run('aoe',8.2,2.15,15.6,.8)[0])==4
assert ms(run('sprout',9,11)[0][5].hitAt-10)==11000
passed('Non-F3 negative controls','no F3 override','legacy VineSpin, Trample, SproutSoon','place gate')
for record in replay:print(record['test'],record['runtime'])

log=[];byId={};display=a0.name
for j,path in enumerate(sorted(play.glob('*.txt')),1):
 data=json.loads(path.read_text(encoding='utf-8-sig'))
 for x in data['logs']:
  if x['att'] not in (display,'NeriusDrip','NeriusSprout','Vine Stalk','Fruit Nepenthes'):continue
  ident='P%d:%s'%(j,x['seq'])
  byId[ident]=x
  log.append(dict(ref=ident,file=path.name,placeVersion=data['placeVersion'],**{k:x.get(k,'-') for k in 'clk ev att src phase hb attack animId match defenseSeq threatId stage plannedAction etaMs windowMs localOk dist range ping deltaMs note'.split()}))
for hit,defense,success,move in [('P5:8185','P5:8183','P5:8238','Spin'),('P5:8144','P5:8142','P5:8199','RootRake#1')]:
 h,b,p=byId[hit],byId[defense],byId[success]
 assert h['attack']==p['attack']==move and h['match']=='estimated' and h['ev']=='HIT' and p['ev']=='PARRY'
 assert h['defenseSeq']==b['seq'] and b['localOk'] and h['state']['localBlock']
 print(move,hit,'eta/window',b['etaMs'],b['windowMs'],'localBlock',h['state']['localBlock'],'control',success)
 finding(move,'server contact unknown',f"Block eta={b['etaMs']}/{b['windowMs']}ms, localBlock=true",defense+' -> '+hit+' vs '+success,'BUTUH DATA')
dump('replay',replay)
dump('evidence',log)
notes={
'Spin':('2445','Lingkaran r42.9; P5:8185 HIT, bukan VineSpin.'),
'Kick':('2215','Uji jarak dan gerak step; belum ada volume server.'),
'GroundSmash':('2215','Offset maju 27.3; weight=0, pemicu aktual tidak diketahui.'),
'BrambleLash':('2215','Uji batas lane dan orientasi.'),
'RootRake':('2275,2286','Dua marker: interval 300 ms. P5:8142-8144 vs P5:8197-8199.'),
'TimberFall':('1980','Titik mendarat perlu dikonfirmasi AoE.'),
'ThornVolley':('2130,2445','15 blow; event AoE, bukan 3 serangan berdasarkan marker. NeriusFXClient:7952.'),
'RootEruption':('2445,2817','SproutSoon hanya tinggi; waktu dari AoE. NeriusFXClient:5416,7904.'),
'Trample':('1104,2167,2521','Tiga injakan, AoE dan Telegraph dua urutan. P4:5790-5800 adalah baseline.'),
'Rootwalk':('1980,2445','Burrow lalu leap; landing aktual bergantung AoE.'),
'CanopyShake':('2445,2817','10 blow acak, waktu tiap titik dari AoE. MobData:10704-10718.'),
'RightJab':('741,1024','Pusat lingkaran berbeda dari posisi boss. Guard sudah dipisah; quick/kombo bergantung event berikut.'),
'LeftJab':('741,1024','Guard sudah dipisah; combo menuju TwoHandSlam bersyarat.'),
'TwoHandSlam':('2445,2584','Slam langsung + NeriusRing; radius 16, ring speed 70. Ring tanpa ID cast tidak diatribusikan.'),
'HeartbeatPulse':('2584','3 pulse; beats variabel, setiap start perlu event NeriusRing.'),
'RoofClimb':('1127,2710,2730','Rain + drop + ring; penggabungan terbatas pasangan identik. P4:5666 ambiguous.'),
'VineWalls':('1980','Leap + dinding; pemicu threshold. VineWallsSoon tidak membuktikan hit baru.'),
'VineSpin':('1278,1314,1819,2887,2928,3893','Lima akar mengikuti sudut, arah, grow, akselerasi, bend dan retract. Trigger hanya dari event VineSpin.'),
'LifeforceStalks':('480,486,566,2622,3962','P1 summon; P2 panjang busur dan pusat bergerak. LifeRings:36-62, NeriusAoEFX:1146-1147.'),
'Ensnare':('2837','Target + travel per vine; harus Dodge, bukan Block.'),
'HeartwoodGrowth':('2857','Estimasi awal dari cabang dan speed; target bergerak belum terbukti.'),
'SwordSpin':('2684','SpinCharge: arg4 timestamp detonasi, arg5 radius. NeriusFXClient:8044-8054.'),
'SwordKick':('2215','SwordLunge bersyarat (40%, gap 150ms), bukan otomatis.'),
'SwordTempest':('1854','Crash + 12 blow terjadwal. Uji cooldown aktual dan hazard sekunder.'),
'SwordLunge':('2027,2387','Deathblow numerik; thrust 1450 ms. LungeDash memperbarui deadline; slam bersyarat.'),
'BlightBrand':('2750','Dodge; segmen dihitung saat diterima, belum mengikuti perpindahan.'),
'SwordWhirl':('2782','8 PoisonWave, selang nominal 450ms, butuh CF dan start dari setiap event.'),
'SwordSkewer':('2055','Dodge grab 950 ms; toss dan catch bukan hit bebas yang terkonfirmasi.')}
notes['SwordFlurry']=('882,1635,2307','Tanpa hasil parry, #4 masih cooldown. Dengan parry sintetis #3, #4 Block. Belum ada bukti server.')
def supplemental(a,g):
 k=a.id
 if a.blows and k!='Trample':
  return [G.Special(name,g,k,'AoE',i,b.r,a.telegraph+b.t) for i,b in enumerate(arr(a.blows))]
 if k=='VineSpin':
  run=G.Cast(g,k);run('vine',0,111.4,65,1);run('pos',0,0,30)
  return arr(run('tick',11.72)[0])
 if k=='SwordWhirl':return [G.Special(name,g,k,'wave',i,a.wave,a.telegraph+i*a.interval) for i in range(a.hits)]
 if k=='HeartbeatPulse':return [G.Special(name,g,k,'pulse',i,a.rings,a.telegraph+i*a.interval) for i in range(a.hits)]
 if k=='TwoHandSlam':
  run=G.Cast(g,k);return arr(run('slam',a.rings.speed,a.rings.reach,a.rings.band)[0])
 if k=='RoofClimb':return [G.Special(name,g,k,'RoofDrop',1,None,a.roof.drop.fall)]
 if k=='Ensnare':return [G.Special(name,g,k,'EnsnareChase',1,None,a.ensnare.chase[1])]
 if a.lifeRings:
  run=G.Cast(g,k);run('pos',70,0,0)
  return arr(run('life',110,90,a.lifeRings.lean)[0])
 if a.growth:return [G.Special(name,g,k,'GrowthStart',1,a.growth,0)]
 if a.brand:return [G.Special(name,g,k,'BrandVeins',1,a.brand,0)]
 return []
table=[];probes=[];chains=[]
for g,a in allmoves:
 k=a.id
 t=templates[name];label=t.attacks[a.clipAs or k] or t.attacks[k]
 clip=t.clips[label] if label else None
 req='PARRY' if a.deathblow is not None else 'DODGE' if a.parryable==False else 'EITHER'
 assert G.CheckClass(name,k,g,req).phase==g
 cue=arr(trace(g,a));other=supplemental(a,g)
 for kind,items in [('Telegraph',cue),('Synthetic event',other)]:
  for i,h in enumerate(items,1):
   if k=='VineSpin':
    acts=[]
    for block in (True,False):
     live=G.Cast(g,k);live('block',block);live('vine',0,111.4,65,1);live('pos',0,0,30)
     acts.append(live('tick',11.72)[0][1].plannedAction)
    act,fb=acts
    assert (act,fb)==('Block','Dodge')
   elif h.lifePath:
    # The generic ring probe places the player inside the throat (r=10).
    # Use the same r=70 straight-leg crossing as in the path test above.
    acts=[]
    for block in (True,False):
     live=G.Cast(g,k);live('pos',70,0,0)
     live('block',block)
     ring=live('life',110,90,a.lifeRings.lean)[0][1]
     live('tick',ring.hitAt-.04)
     acts.append(ring.plannedAction)
    act,fb=acts
    assert (act,fb)==('Block','Dodge')
   else:
    act=G.Probe(h);fb=G.Fallback(h)
   if req!='EITHER':assert act==('Block' if req=='PARRY' else 'Dodge')
   probes.append(dict(phase=g,attack=k,source=kind,index=i,hb=h.geoSource,hit_ms=ms(h.hitAt-10),shape=js(clean(h.geo)),action=act,block_or_required_unavailable=fb,server='UNKNOWN'))
  if len(items)>1 and (kind=='Telegraph' or k in ['HeartbeatPulse','SwordWhirl']):
   for i,h in enumerate(arr(G.Sequence(lua.table_from(items))),1):
    chains.append(dict(phase=g,attack=k,index=i,hb=h.geoSource,result='input' if h.localOk else 'held' if h.handled else 'skipped',action=h.plannedAction or '-',reason=h.skipReason or h.fallback or '-',server='UNKNOWN'))
 els=[]
 for j,x in byId.items():
  if x['att']!=display:continue
  tag=x.get('attack') or x['src']
  if tag.split('#')[0].split(':')[0]!=k:continue
  defense=byId.get(j.split(':')[0]+':'+str(x.get('defenseSeq')),{})
  phase=x.get('phase') or defense.get('phase')
  if phase and g!=phase:continue
  if not phase and k in ['VineSpin','VineWalls','LifeforceStalks'] and g=='finalPhase':continue
  els.append((j,x))
 rt,note=notes.get(k,('2307','Cek lane dan masing-masing slash. PoisonSlash FX tidak membuktikan hit sekunder.'))
 table.append(dict(phase=g,move=k,fixture='MobData.luau:'+str(a._idline),catalog='03_anim_catalog.lua:597,729',runtime='04_timing_runtime.lua:'+rt,
   clip=label or '-',clip_source=files.get((name,label),'-'),track_ID='NOT_REQUIRED',clip_impact_ms=join(ms(x) for x in arr(clip.impact)) if clip else '-',
   telegraph_ms=ms(a.telegraph),quick_ms=ms(a.quick) if a.quick else '-',direct_queue_ms=times(cue),mock_extra=len(other),
   response='SUMMON' if k=='LifeforceStalks' and g=='base' else req,raw=js(clean(a)),
   defense_seq=join(j for j,x in els if x['ev'].startswith('DEF')),estimated_parry=join(j for j,x in els if x['ev']=='PARRY'),
   estimated_hit=join(j for j,x in els if x['ev']=='HIT'),status='PASS (offline)' if k in ['Trample','VineSpin','SwordSpin','RootEruption','CanopyShake','LifeforceStalks'] else 'BUTUH DATA' if k in ['Spin','RootRake','SwordFlurry'] else 'PARTIAL',note=note))
assert len(table)==37 and all(h['action'] in ('Dodge','Block','Jump') for h in probes)
dump('moves',table);dump('actions',probes);dump('chains',chains)
print('replay verdict',Counter(row['status'] for row in replay))
print('moves',len(table),'unique',len(set(a.id for _,a in allmoves)),'probes',len(probes),'sequence',Counter(r['result'] for r in chains))
for k in sorted(set(r['attack'] for r in chains)):print(k,Counter(r['result'] for r in chains if r['attack']==k))

