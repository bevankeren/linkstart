# Auto-Parry Forensic Audit — Prompt Flow (v2, corrected)

| Item | Path | Status |
|---|---|---|
| Auto-parry code | `C:\Users\bevan\Documents\BeverlyHub\linkstart\src\04_timing_runtime.lua` | 3.890 baris |
| Telemetry log | `C:\Users\bevan\Documents\BeverlyHub\linkstart\audits\auditlog.json` | 184 rows, schemaVersion 4 |
| Ground truth | `C:\Users\bevan\Downloads\studiolinkstartfloor2\ReplicatedStorage\Shared\*` | fixture dekompilasi |

---

## KOREKSI PENTING — baca dulu sebelum jalanin prompt

Lead lama di v1 salah. `deltaMs` **bukan** timing error. Bukti:

```
03_anim_catalog.lua:110
  deltaMs = math.round((now - candidate.t) * 1000)
```

`candidate.t` di-set di `03_anim_catalog.lua:145` saat baris DEF_* di-push.
Jadi `deltaMs` = jarak waktu antara **request defense dikirim** dan **hasil diterima
dari server**. Itu RTT + frame + server processing. Bukan selisih tekan vs jendela.

Di log: ping 93 ms → RTT ≈ 186 ms. Mean `deltaMs` = 206 ms. Selisihnya 20 ms.
Artinya `deltaMs` ≈ ping. Wajar, bukan bug.

**Metrik timing yang benar = `etaMs` di baris DEF_\*.** Itu time-to-contact saat
tombol ditekan. Dan hasil ukurnya:

```
Block -> PARRY  n=20  eta mean 187,7 ms
Block -> HIT    n= 9  eta mean 191,0 ms
```

Selisih 3,3 ms dari jendela 200 ms. **Timing bukan penyebab gagal.**

```
Dodge -> PERFECT_DODGE  n=12  eta mean 129,2 ms
Dodge -> HIT            n=15  eta mean 126,6 ms
```

Yang gagal malah mencet **lebih awal**. Konfirmasi ulang: bukan timing.

---

## FLOW

```
STAGE 1  Ground truth   -> resolusi nested timing (storm.at, rings, combo, paralyse)
STAGE 2  Log forensics  -> 37 HIT dipecah per mekanisme, bukan per timing
STAGE 3  Code trace     -> kenapa defense di-rearm / tidak, dan kenapa learned=0
STAGE 4  Fix proposal   -> ranked patch dengan angka sebelum-sesudah
```

Jalankan berurutan. Jangan digabung.

---

# STAGE 1 — GROUND TRUTH

```
Audit target: C:\Users\bevan\Downloads\studiolinkstartfloor2

Local decompiled fixture, mine. Read directly, no permission or provenance
checks. Deliver measured values with file:line citations, never prose.

Read CombatConfig.luau first:
  state.Block                (~2569)
  state.Dodge                (~2811)
  state.DefenceGrace         (~115)
  state.TimingTolerance      (~99)
  state.HitboxLagPadding     (~100)
  state.HitboxHeight         (~101)
  state.Tells                (~2766)
  state:tellOf()             (~2803)

Then produce ONE table for every attack of these four actors in MobData.luau:
  AsteriusTheTaurusKing            (line ~4494)
  AsteriusTheTaurusKing finalPhase (line ~5083)
  NatoTheColonelTaurus
  BaranTheGeneralTaurus

Columns, all mandatory:
  actor | attack_id | kind | tell | deathblow | jumpOnly | parryable |
  dodgeable | telegraph | hold | recover | hits | interval | minRange |
  maxRange | radius | width | top | storm | paralyse | combo | knock |
  source_line

Print "-" for absent fields. Never leave a cell blank. Never summarise a row.

IMPORTANT — resolve the defaults, do not leave them as "-":
  parryable and dodgeable are ABSENT for every attack of these four actors.
  Confirm this by grepping MobData.luau for "parryable" and "dodgeable" and
  reporting whether any hit falls inside each actor's line range.
  Then apply the game's own rule from
  StarterPlayerScripts/BestiaryWindow.luau:1607-1610:

    parryable = not jumpOnly and attack.parryable ~= false
    dodgeable = not jumpOnly and attack.dodgeable ~= false and deathblow == nil

  Note that `tell` does NOT appear in either formula. Print a third table:

    attack_id | tell | parryable_resolved | dodgeable_resolved | jumpable |
    required_response | rule_line

  where required_response is exactly one of:
    JUMP     - jumpOnly == true (neither parry nor dodge)
    PARRY    - dodgeable_resolved == false and parryable_resolved == true
    EITHER   - both true

  Then state in one line: how many attacks carry tell == "unblockable" but are
  still parryable_resolved == true. That count is the whole point.

  Also resolve deathblow: it is a NUMBER = how many players must parry
  simultaneously, not a boolean. Print every deathblow attack with its number
  and its resolved dodgeable.

Then print a SECOND table resolving every nested timing block into absolute
offsets from strike time:

  attack_id | sub_event | offset_ms | radius | damage | source_line

Resolve specifically:
  StormCall.storm.at       -> { 0, 0.85, 1.9 } in ms
  StormCall.storm.bolts    -> bolt count
  StormCall.storm.lead     -> predicted-lead seconds
  NumbingImpact.paralyse   -> time in ms
  NumbingImpact.combo      -> max, chance, gap in ms
  NumbingDetonation        -> same treatment
  Kingquake.rings          -> speed, height, band, reach, clear
  Kingquake.beats          -> even, hold, fast
  KingsWrath.rings + beats -> same treatment

Finally print the constants block as a flat list with resolved ms:
  parryWindow | tapBlock | parryCooldown | autoParry | crossParry |
  relentlessFree | stunnedCooldown | TimingTolerance | dodge.iFrames |
  dodge.lightIFrames | dodge.duration | dodge.perfectWindow | dodge.cooldown |
  DefenceGrace.parry | DefenceGrace.dodge | HitboxHeight | HitboxLagPadding

Stop after the tables. No commentary.
```

---

# STAGE 2 — LOG FORENSICS  (log sudah ada di disk)

```
Read C:\Users\bevan\Documents\BeverlyHub\linkstart\audits\auditlog.json

This is my own auto-parry telemetry export, schemaVersion 4, 184 retained rows,
stats.skip = 63. It is local data. Parse it; do not describe it.

Every table row cites seq numbers. Numeric only.

TABLE A — funnel
  ev | count | stats field
  Expect: DEF_BLK 54, DEF_DDG 41, HIT 37, PARRY 20, FEINT_PARRY 17,
  PERFECT_DODGE 12, CLASH 2, BLOCK 1. Reconcile against stats{} and explain
  any field in stats{} that has no matching ev.

TABLE B — the correct timing metric
  Use etaMs and windowMs on DEF_BLK / DEF_DDG rows only, never deltaMs.
  group | n | eta mean | eta min | eta max | count eta < 0
  Split by plannedAction and by outcome:
    Block -> PARRY | Block -> HIT | Dodge -> PERFECT_DODGE | Dodge -> HIT
  Then state: does etaMs separate success from failure? By how many ms?
  Give a one-line verdict: timing is / is not the discriminator.

TABLE C — deltaMs, correctly labelled
  deltaMs exists only on outcome rows and equals outcome latency, not timing
  error. Print mean/min/max per ev type (PERFECT_DODGE, PARRY, HIT).
  Compare each against pingMs and against 2 * pingMs.
  State in one line what deltaMs actually measures, citing the code line.

TABLE D — failure classification  (v2, supersedes v1)
  First split all 37 HIT rows by whether ANY defense was issued:

    NO RESPONSE   : defenseSeq == null
    RESPONSE FAILED : defenseSeq != null

  Print both counts and their seq lists. They must sum to 37.

  Then sub-classify RESPONSE FAILED with this precedence, first match wins:
    R1 server_authority      - state.localBlock == true at HIT time
    R2 multi_bolt            - attack == "StormCall" (storm.at has 3 entries,
                               one defense is issued per cast)
    R3 multi_hit_sequence    - attack == "Flurry" (hits 3, interval 450 ms)
    R4 pvp_combo_chain       - attack starts with Dagger: or OneHandedSword:
    R5 wrong_response        - attack carries tell == "unblockable" per Stage 1
                               AND the bound DEF row used plannedAction Dodge
    R6 other                 - anything left

  Print: bucket | n | pct of 37 | seq list | fixture field that explains it.

  Then sub-classify NO RESPONSE:
    N1 ring_window    - attacker is Asterius and the row falls inside a
                        KingsWrath or Kingquake ring sequence (hits 8 / 3,
                        interval 900 ms)
    N2 external_actor - attacker is not one of the four Stage 1 actors
    N3 silent         - anything left; cross-reference TABLE G and state that
                        logSkips = false makes the reason unrecoverable

  DO NOT define a bucket as "a DEF row exists within 300 ms". That set is
  identical to deltaMs < 300 ms and therefore measures outcome latency, not
  a mechanism. Verify this: print |{deltaMs < 300}| and |{gap < 300}| and show
  they are the same rows. If identical, report the bucket as tautological and
  discard it.

  DO NOT define a bucket as "state.paralysisMs > 0". On a HIT row that field
  is the paralysis the hit APPLIED, not a pre-existing lockout. Only rows where
  paralysisMs is a small residual (< 500) indicate the player was already
  locked. Split them and label cause vs effect.

TABLE D3 — attribution hole
  Count DEF_* rows with no outcome row carrying their seq as defenseSeq.
  Read 03_anim_catalog.lua:93-112. State which branch produces that silence
  (match == "ambiguous"), how many pending entries that implies, and whether
  it indicates two defenses in flight at once.

TABLE E — per-attacker
  attacker | DEF_BLK | DEF_DDG | HIT | parry | perfect_dodge | hit_pct |
  paralysis_seconds_total

TABLE F — per-attack
  attack | encounters | DEF_BLK | DEF_DDG | HIT | hit_pct |
  etaMs_range | windowMs_range | deltaMs_range

TABLE G — skip accounting
  skip = 63 vs 184 retained = 247 total seqs issued. lastSeq = 184.
  Explain the arithmetic inconsistency between skip+retained and lastSeq.
  Then list every seq missing from 1..184. For each gap report prev_seq,
  next_seq, elapsed seconds. logSkips is false, so state what evidence is
  unrecoverable rather than inferring it.

TABLE H — settings vs observed
  setting | exported | observed behaviour | verdict
  Cover: leadMs, pingWeight, pingComp, holdMs, minReactMs, extraRange,
  logSkips, autoLearn, skipFeints, dodgeUnblockables, parryAoE, parryMobs,
  supportAllAnims, autoClash, autoPin, extraRange.

TABLE I — learned
  learnedCount is 0. Confirm every row has animId == "-".
  Then read 03_anim_catalog.lua:324-332 and state the exact guard that makes
  recordOutcome a no-op, citing the line.

Five questions, numbers only:

1. Is timing the cause of any HIT? Answer with the etaMs delta from TABLE B.
2. Which bucket in TABLE D contains the most HITs, and what fraction of 37?
3. How many HITs had localBlock true, and what does that imply about client
   vs server authority?
4. How many total seconds of paralysis were inflicted, and how many HITs
   happened while paralysed?
5. Which code path was supposed to write learnedCount, and which single field
   being "-" disabled it?

No prose. Tables and numbers.
```

---

# STAGE 3 — CODE TRACE

```
Read C:\Users\bevan\Documents\BeverlyHub\linkstart\src\04_timing_runtime.lua

Answer each question by quoting the exact function and line range. If the
behaviour is not implemented anywhere, state that and name the function where
it should live.

Q1  Where is item.hitAt computed? Print every assignment with line numbers and
    show whether ping, leadMs, pingWeight or lagPadding factor in, with sign.

Q2  Is there any in-flight tracking of an issued defense request? Find the guard
    that should prevent a second defense from firing while the first outcome is
    still unresolved. Quote it or state it is absent.
    Evidence to explain: 39 of 95 DEF_* rows in the log have no outcome row
    bound to them, and 03_anim_catalog.lua:106 returns match="ambiguous" when
    two pending entries satisfy the same outcome. Which code is supposed to
    serialise two requests to the same attacker, and why did it not.

Q3  Print every write to nextDefense. Then print the urgentBypass branch
    (~696) and state which attack fields let a defense skip the cooldown.
    Does NumbingImpact or StormCall qualify for urgentBypass?

Q4  For kind == "storm", where is storm.at parsed? StormCall carries
    at = {0, 0.85, 1.9}. Does the engine enqueue three threats, one threat
    with hits=3, or one threat only? Quote the branch or state it is absent.

Q5  For combo = {max, chance, gap} (NumbingImpact, gap 0.2 s), does the engine
    pre-enqueue the follow-up impacts? Quote the branch or state it is absent.

Q6  For paralyse = {time = 3} and the Paralyse attribute, what does the defense
    engine do while paralysed? Quote the guard. Retry, wait, or drop?

Q7  Print waitForDefenseWindow and the pWin / dWin / jumpWin derivations.
    State the exact ms each resolves to using the Stage 1 constants.

Q8  releaseBlock (~620) sets lastParrySuccessAt = -10 unconditionally.
    Trace every reader and state what that reset breaks.

Q9  Where does the engine decide to press block again after a failed defense?
    Is there re-arm after HIT, or does it wait out parryCooldown?

Q10 03_anim_catalog.lua:325 bails when animId is "-" or empty. Trace how animId
    is supposed to be populated. Print the assignment sites. State why every
    one of 184 log rows carries "-".

Q11 04_timing_runtime.lua:1563 sets isPreferDodge when tellStr == "unblockable".
    Quote the line and the branch it feeds (~760-800). Then compare against
    BestiaryWindow.luau:1607-1610, which never reads tell. State what the script
    does that the game does not require, and which downstream flags inherit it
    (preferDodge, unblockable, forceDodge). Print the full flag chain.
    Evidence to explain: 26 of 31 defenses against tell="unblockable" attacks
    chose Dodge; that bucket produced 7 HITs and every paralysis timer in the
    log (NumbingImpact x3, NumbingDetonation, LightningBreath, Whirlwind).
    StormCall was blocked once (seq 118) and parried. It was dodged 8 times and
    hit 4 times.

Q12 geoSource = "QUAKE_RING" is written at two sites (~1922 and ~2243), and
    ~2231 collapses a new ring into an existing queue entry when
    abs((q.ringStartAt or q.hitAt) - now) <= 0.45.
    KingsWrath carries hits = 8, interval = 0.9 s, jumpOnly = true.
    Evidence to explain: across two full KingsWrath casts the log contains only
    four AutoJump rows (seq 115 #2, 178 #2, 179 #4, 183 #8) against 16 expected
    rings. Between the #4 jump at clk 2157.232 and the #8 jump at clk 2161.315
    there are 4.083 s with zero DEF rows, and seq 180/181/182 HIT inside it.
    Quote both write sites, the dedupe condition, and state whether 0.45 s can
    swallow a ring that arrives 0.9 s after its predecessor when ringStartAt is
    stale. Name the function that should re-enqueue each ring.

Q13 Eight HITs carry no defenseSeq at all and no DEF_* row for the same attacker
    within 2 s: seq 1, 6, 73, 152, 177, 180, 181, 182.
    Find every path that can suppress threat ingestion or drop a queued threat
    without writing a log row, and quote the guard for each. Cover at minimum:
    S.parry.range (95), recordRange (110), skipFeints, skipZeroDamage,
    cancelAttackerThreats (~1075), the parryCooldown and stunnedCooldown gates,
    and any distance or shape filter that runs before enqueue.
    Then state which of these is silent because logSkips is false
    (03_anim_catalog.lua:116-118) and could not be reconstructed from the log.

Q14 Verify the absence rather than assuming it: quote every read of the field
    `.at` or of `storm.at` in the whole file. Confirm whether the multi-bolt
    schedule and the per-bolt `predict` array are used anywhere. If they are
    not, name the function where storm decomposition should live.
```

---

# STAGE 4 — FIX PROPOSAL

```
Stage 4 takes the verified arithmetic below as given. It is already reconciled
against the log; do not re-derive it, do not reclassify it, do not add buckets.

## Verified baseline (do not recompute)

| quantity | value | source |
|---|---|---|
| HIT total | 37 | auditlog.json |
| HIT with no defense issued | 13 (seq 1,5,6,24,73,80,113,147,152,177,180,181,182) | defenseSeq == null |
| HIT with a defense issued | 24 | defenseSeq != null |
| R1 server_authority (localBlock true at HIT) | 8 | seq 28,35,52,75,77,144,151,164 |
| R2 multi_bolt (StormCall) | 4 | seq 107,112,162,171 |
| R3 multi_hit (Flurry) | 1 | seq 95 |
| R4 pvp_combo (Dagger / OneHandedSword) | 4 | seq 21,30,33,37 |
| R5 wrong_response (unblockable -> Dodge) | 7 | seq 72,85,87,91,100,109,166 |
| N1 ring_window (KingsWrath) | 4 | seq 177,180,181,182 |
| N2 external_actor | 1 | seq 152 |
| N3 silent, reason unrecoverable | 8 | seq 1,5,6,24,73,80,113,147 |

Honest action quality, counting an unbound defense with no HIT within 1200 ms
as a success:

| action | issued | success | fail |
|---|---:|---:|---:|
| Block | 54 | 42 (77.8%) | 12 (22.2%) |
| Dodge | 37 | 22 (59.5%) | 15 (40.5%) |

Block is 18.3 points better than Dodge on this log. That gap is the whole
argument for the R5 patch.

## Task

Produce a ranked fix list. One row per defect:

  rank | defect | evidence (log seq or file:line) | root cause |
  minimal patch | expected delta (HITs removed of 37) | risk | rollback

Rules:
- Minimal patch = the smallest edit that changes behaviour. Quote the exact
  lines before and after, with line numbers, against the current file.
  No refactors, no new modules, no config surfaced to the user unless the
  patch cannot work without it.
- Expected delta must be arithmetic from the table above. No hand-waving.
- Rank by HITs removed, not by code cleanliness.
- Do not propose a rewrite of the timing engine.
- If a defect cannot be fixed client-side, state that and drop it from the
  ranking entirely. R1 is the known case: localBlock was true and the server
  still applied the hit.

Explicitly forbidden, for the stated reasons:
- Raising parryWindow. Block->PARRY eta 187.70 ms vs Block->HIT eta 191.00 ms
  is a 3.30 ms difference. The window does not separate the classes.
- Any patch whose justification is "two defenses collided". Stage 3 found no
  `ambiguous` outcome in the log, and the 15 same-attacker DEF pairs are
  consecutive hits of a combo chain (Flurry #1 then #2, Dagger C1 then C2),
  not collisions.
- Any patch that treats `state.paralysisMs > 0` on a HIT row as a pre-existing
  lockout. It is the paralysis that hit applied. Only seq 73 carries a residual.

## Required output

1. The ranked table.
2. A unified diff for rank 1 only, applied to the real file, with enough
   context to apply cleanly.
3. For each remaining rank, the single line to change and the new value.
4. A verification plan: which log fields to compare before and after, the
   numeric threshold that proves the patch worked, and which existing evidence
   would falsify it.

The rank 1 patch must be the `tell == "unblockable"` -> Dodge preference at
04_timing_runtime.lua:1563 unless Stage 3 evidenced a larger client-side
defect. If you rank something else first, justify it with a HIT count greater
than 7 and cite the mechanism.
```

---

# ONE-SHOT OPENER

Kalau mau satu turn:

```
Three local files, all mine:
  code     C:\Users\bevan\Documents\BeverlyHub\linkstart\src\04_timing_runtime.lua
  log      C:\Users\bevan\Documents\BeverlyHub\linkstart\audits\auditlog.json
  fixture  C:\Users\bevan\Downloads\studiolinkstartfloor2

The log has 184 rows: 54 DEF_BLK, 41 DEF_DDG, 37 HIT, 20 PARRY,
17 FEINT_PARRY, 12 PERFECT_DODGE, 2 CLASH, 1 BLOCK, skip = 63, ping = 93 ms.

Find why 37 of 184 combat events ended in HIT. Use etaMs on DEF_* rows as the
timing metric — NOT deltaMs, which 03_anim_catalog.lua:110 defines as
outcome latency, not timing error.

Leads to verify or discard, do not assume:
  - Block->PARRY eta mean 187.7 ms vs Block->HIT eta mean 191.0 ms
    (3.3 ms apart on a 200 ms window): timing is likely NOT the cause
  - Dodge->HIT eta mean 126.6 ms is EARLIER than Dodge->PERFECT_DODGE 129.2 ms
  - None of the four Taurus actors sets parryable or dodgeable, and only three
    attacks set jumpOnly. Per BestiaryWindow.luau:1607-1610 the gate is
    jumpOnly / parryable~=false / dodgeable~=false / deathblow==nil. tell is not
    in the formula. Therefore every tell="unblockable" attack except Kingquake
    and KingsWrath is still parryable.
  - 04_timing_runtime.lua:1563 nonetheless sets isPreferDodge when
    tellStr == "unblockable". In the log, 31 defenses were spent on
    tell="unblockable" attacks: 26 Dodge, 5 Block, yielding 11 HIT, 8
    PERFECT_DODGE, 2 PARRY.
  - 39 of 95 DEF_* rows have no outcome row bound to them (match=ambiguous at
    03_anim_catalog.lua:106): candidate in-flight collision
  - 6 HITs carry state.paralysisMs ~ 2930-2952: NumbingImpact / NumbingDetonation
  - StormCall carries storm.at = {0, 0.85, 1.9}: three bolts, one dodge issued
  - 8 HITs have state.localBlock == true: candidate server authority
  - learnedCount = 0 while autoLearn = true; every row has animId == "-"
    and 03_anim_catalog.lua:325 returns early on "-"

Every claim needs a log seq or a file:line. Print tables, not paragraphs.
Do not propose widening parryWindow unless etaMs supports it.
```

---

## Sebelum audit dijalankan

Satu hal yang harus lo ubah dulu supaya TABLE G gak buta:

```
settingsAtExport.logSkips = false
```

Set `logSkips: true`, main satu sesi, export ulang, timpa
`audits\auditlog.json`. Tanpa itu 63 skip hanya bisa dihitung, bukan dijelaskan.
