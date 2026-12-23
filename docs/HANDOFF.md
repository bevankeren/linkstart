# Link Start rework: handoff

Updated 2026-12-23 (second session). Per-feature status and evidence: [FEATURE_CHECKLIST.md](../FEATURE_CHECKLIST.md).

## Where it stands

- GitHub (`origin main`): v7.0 (`82dd5b2`) and v7.1 (see `git log`).
- Character after this session: **Lv.12, 2 lives** (one lost to Illfang's final phase), Col 2303, no healing items, Greatsword.
- Live client runs v7.1, PlaceVersion 5152, Floor 1.

## What this session found and changed

| Finding (live unless marked) | Change | Status |
|---|---|---|
| Most leaked hits on mobs came 0.8-1.3 s into one of our Greatsword skills (lock 1.5-1.9 s); a mob attacks every ~1.3 s (MobData: Crag Lizard Lunge telegraph 0.7 + recover 0.6). Same mobs, 420 s each: skills on 10 hit of 102, skills off 1 of 109 | v7.1: `PE.earliestNextHit` (03) estimates each mob's next possible hit from its last telegraph plus MobData `recover`/`cooldown`/`telegraph`/combo; `PE.quietWindow` (04) takes the soonest over mobs within 36 studs; Auto Farm/Level/Boss start a skill only when it ends before that (02) | 11 offline checks pass; lizard regression run in `FEATURE_CHECKLIST.md` |
| `ActionFreeAt` is the game's own action lock, but it does not move for bot actions (stayed frozen 190 s while farming) | None; not usable as a Block gate | measured |
| Press lead is RTT + ~0.10 s (window centre), failures had the same lead as successes | None | measured |
| Illfang phase 1: 25 parried, 0 hit across 9 attacks; adds 5 parried, 1 dodged | None | QC pass |
| Illfang final phase: BladeFlurry and TailSweep hit with Block sent but facing 141/163 degrees while the boss loop backed off | v7.1: `mayTurnFor` always allows turning in a boss room while Auto Floor Boss runs | not fight-tested |
| Skyfall: Telegraph forecast pressed 4.3 s early; the real dive (240 damage) came after `RicochetMark` with no threat | v7.1: handles `RicochetMark(mob, player, sec)` and `Ricochet(mob, pos, kick, isDive)` from CombatEvent (MobClient:6269-6292); dive threat faces the boss | not fight-tested; dive timing after the mark is an estimate (`sec + diveTime`) until the dive event replaces it |
| Two non-party players hit us in Illfang's room; every player was skipped there | v7.1: only `PartyState` members are skipped | not retested |
| One final-phase hit at 18 studs with no threat logged at all | None yet | open: likely BladeRush or LungeThrust (charge, `clash = true`) |

## Do this next

1. **Second Illfang attempt is the user's call** (2 lives left, the room has no exit). If approved: `shared.BQMinutes = 17`, run `docs/qc/bossrun.lua`, then read `shared.BQ.per` (per attack) and `shared.BQ.hits`. Pass bar: 0 hits from Skyfall/CrescentSweep (deathblows), BladeFlurry and TailSweep parried facing < 60 degrees.
2. Find the untracked final-phase charge: log every CombatEvent name from Illfang during the final phase (BladeRush, LungeThrust), check `activeCharges` gets a swept-TTC threat for both, and whether `ClashStart` fires.
3. Buying healing potions before a boss (Auto Leveling has a restock option, off by default, session-only consent) would leave more margin; not done because it spends Col.
4. Remaining `inventoried` rows: ESP, utilities, taming, fishing (needs a rod), server hop, edge cases.

## Test scripts (`docs/qc/`, run with the executor after `main.lua`)

| Script | What it does | Result | Stops early |
|---|---|---|---|
| `levelrun.lua` | Auto Leveling for `shared.QCMinutes` (default 8), counts swings, skills, refusals, parries, hits | `shared.QC` | below 33% HP, lost life, `shared.QCStop = true` |
| `bossrun.lua` | Auto Floor Boss with Auto Parry, outcome per boss attack from `PE.logs` | `shared.BQ` (`per`, `hits`, `tl`, `minHp`) | below `shared.BQStopHp` (0.18), lost life, leaving the room, `shared.BQStop = true` |
| `track.lua` | farm fight, circles the mob 45 s, records facing during windups | `shared.TR` | below 55% HP |

`levelrun.lua` walks back to town for at most 90 s and then switches Auto Parry off, wherever the character is.

## Safety notes

- Dying costs a life, 20% Col and some items. Losing the last life wipes the character.
- No exit from a boss room; Auto Floor Boss backs off at 28% HP and resumes at 55% by regen only (no potions).
- `tests/learner_selftest.lua` calls `PE.Learn.reset()`, so it wipes learned hit-time samples.
- Do not call `getgc(true)` during a fight.
