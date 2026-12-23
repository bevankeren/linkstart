# Link Start rework: findings and plan

Written 2026-12-23. Sources: dump `20261223T035839Z`, live Floor 1 (PlaceVersion 5152, patch "3.5: Patch"), `src/` at 624be23.
Tags: [live] read in the running game, [dump] read in game code, [src] read in our script, [open] not checked yet.

## Why Auto Parry misses

1. **The timing learner does not learn.** [src]
   - `PE.recordOutcome` gets fixed numbers: 0 on a parry or dodge, -0.04 on every hit (`04_timing_runtime.lua` 2409, 2526, 2576). It never measures how early or late the hit was, so each hit taken moves the press the same way, right or wrong.
   - It only runs for threats with an animation id. Threats built from `CombatEvent` have none (`spec.animId or "-"`, line 1880), so mobs, bosses and player combos never learn.
   - The save file stores the PlaceVersion but the loader ignores it, so old values survive patches.
   - Demon Hunter measures the real error per attack, uses the median, and saves per PlaceVersion.
2. **It cancels our own swing too late.** [src] The feint is only tried when the parry is already due. The light attack feint window closes 0.05 s before the swing goes off, so a press during the late part of our swing waits or is lost. Demon Hunter had the same fault and now feints as soon as a reachable attack starts.
3. **One 2,500 line event handler.** [src] About 70 events each build their own threat with their own flags. No tests, so a fix for one boss can break another unnoticed.

How much each one costs is [open]: there was no saved parry log, and no mob or boss hit was recorded during this session.

## Parry rules the engine must follow [dump]

| Rule | Value |
|---|---|
| Parry window after pressing Block | 0.20 s |
| Cooldown after a missed parry | 1.2 s, 1.0 s while stunned |
| Cooldown after a successful parry | none |
| Guard keeps parrying the rest of a chain | 0.45 s, 0.1 s against another player's cross hit |
| Late press grace | up to 0.1 s |
| Dodge | 0.3 s safe, 0.15 s perfect, 1.8 s cooldown |
| Light attack feint cooldown | 1.0 s (heavy 3, skill 4) |

`Telegraph(mob, windup, tell, hold, attackId)` gives the hit time up front: windup + hold.
`Hit` gives the server's verdict: hit, blocked, parried or dodged.

Enemy data [live]: 70 enemies, 269 base attacks. 9 are feints, 3 are deathblows, 6 cannot be parried, 31 hit more than once, 91 are area or leap attacks (red mark, a plain block breaks).

## Floors and bosses

| Floor | Town | Boss (level) | State [dump] |
|---|---|---|---|
| 1 | Town of Beginnings | Illfang (12) | open |
| 2 | Urbus | Asterius (20), Nato (18), Baran (19) | has an opening date |
| 3 | Zumfut | Nerius (40) | has an opening date |
| 4 | Rovia | Wythege | closed |
| 35 | Myujen | Nicholas (42) | Christmas event only |
| 55, 75 | Granzam, Collinia | none, Skull Reaper | hidden |

Nato and Baran are placed on Floor 2 by assumption: their rows carry no floor.

## What the update changed

- All remotes and shared modules the script uses still exist on Floor 1, except `XmasEvent`. That one is probably Floor 35 only [open].
- Data tables still load: 70 mobs, 249 quests, 153 NPCs, 57 skills, 32 gathering nodes, 18 fish [live].
- Rows can now be loaded per floor (`PlaceRows`, `KeptOut`), so the rewrite reads tables at runtime and copies nothing into the script.
- The version table says 4991 and needs 5152 for Floor 1.

## What the game reports [dump]

Reports go out through `ClientError`: a non-solid torso inside a wall for 3 s or toggled 20 times in 5 s, foreign body movers, changed gravity, camera zoom, hip height, walk speed and fog.

The rewrite leaves out the `ClientError` hook, the TamperWatch disarm and the invisible-copy check for admin bait. The old code for these is unchanged and untested. It also leaves out what depends on them: noclip, underground fishing and hover attach. Movement uses a solid character.

## Plan

1. **Core and Auto Parry.** One threat format, one table of event adapters, one decision function, one learner fed by `Hit`. Decision and learner are plain functions with offline tests: ping 20 to 200 ms, feints, chains, deathblows, two attackers, own swing in progress.
2. **Live check of Auto Parry** on Floor 1 mobs, then Illfang, then a willing player. Compare old and new by parried / (parried + hit) for each attack.
3. **Farm and boss**, sharing the parry engine.
4. **Fishing, mining, lumbering, taming**, using the game's own requests (`Cast`, `Hook`, `Land`, `Gather`, `Strike`).
5. **Quests, travel, ESP, settings**, then remove the old modules.

The old `main.lua` stays as it is until step 2 shows the new engine is better.

Still to read before steps 3 and 4: boss entry flow, phase changes, fishing tension and mining strike timing, Floors 2, 3 and 35 live.

## Status 2026-12-23 (v6.1)

Done in `src/` (built, loaded live on Floor 1, PlaceVersion 5152, no console errors):

- **Hit-time learner** (`PE.Learn`, `03_anim_catalog.lua`). Each telegraph-based threat records its raw predicted hit time; the server's `Hit` event on us resolves it. The residual goes into a ring of 9 per attack key (`MobId/AttackId|source#hit` or `anim:<id>|source#hit`); the median (3 samples, or 2 that agree within 50 ms, clamped to ±120 ms) is added to the next prediction in `enqueueThreat`. Geometry-driven and server-clock timings are left out. Saved per PlaceVersion; a file from another PlaceVersion is ignored.
- The fixed `-0.04` / `0` outcome nudge in `PE.recordOutcome` and the `biasSec` read in the animation path are removed, so the error is applied once.
- **Early feint** (`04_timing_runtime.lua`, scheduler): while an M1 or skill windup is feintable and an attack we must answer is within 1.2 s and our swing would still hold the guard at press time, the swing is cancelled at once. `S.parry.earlyFeint`, default on.
- Offline logic check: `tests/learner_selftest.lua` (11 checks, all pass live on 2026-12-23).

Not verified: any real fight. The character was in town, nearest mob 676 studs away. Measure parried / (parried + hit) per attack before and after on Floor 1 mobs, then Illfang.
