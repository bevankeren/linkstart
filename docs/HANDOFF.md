# Link Start rework: handoff

Updated 2026-12-23 (second session). Per-feature status and evidence: [FEATURE_CHECKLIST.md](../FEATURE_CHECKLIST.md).

## Where it stands

- GitHub (`origin main`): v7.0 `82dd5b2`, v7.1 `d26865a`, v7.2 `241a8f6`, v7.3 `945543b`, v7.4 `62524e0` (see `git log` for later docs commits).
- Character: **Lv.12, 2 lives** (one lost in the first Illfang fight), Teleport Crystals in the bag (bought from Merchant Corwin, Town of Beginnings, `InventoryRequest:FireServer("Buy", "ItemShop", "TeleportCrystal")`).
- Live client runs the latest build, PlaceVersion 5152, Floor 1.

## What this session found and changed

| Finding (live unless marked) | Change | Status |
|---|---|---|
| Most leaked hits on mobs came 0.8-1.3 s into one of our Greatsword skills (lock 1.5-1.9 s); a mob attacks every ~1.3 s. Same mobs, 420 s each: skills on 10 hit of 102, skills off 1 of 109 | v7.1 `PE.earliestNextHit` (03) + `PE.quietWindow` (04): a skill starts only if no mob near can land a hit before it ends (02). v7.2 adds distance (MobData `maxRange`, `runSpeed`) | v7.1 live: 86 parried, 1 dodged, 0 hit, 85 hits landed. 16 offline checks pass |
| `ActionFreeAt` does not move for bot actions | none | measured |
| Illfang phase 1 (fight 1): 25 parried, 0 hit across 9 attacks; adds 5 parried, 1 dodged | none | QC pass |
| Fight 1 final phase: BladeFlurry and TailSweep hit with Block sent but facing 141/163 degrees while the boss loop backed off | v7.1 `mayTurnFor` always turns in a boss room while Auto Floor Boss runs | not seen again in fights 2-3 |
| Skyfall/HelmSplitter dive not tracked | v7.1 handles `RicochetMark` and `Ricochet(isDive)`; v7.3 dive lands after `perch + diveTime` (measured 0.61 s for Skyfall), the ground AoE is folded into the dive threat (a second press was refused), the guard faces the landing point; v7.4 labels the dive by the last ricochet telegraphed | v7.3/v7.4 not yet confirmed against a Skyfall aimed at us |
| Non-party players in boss rooms hit us; every player there was skipped | v7.1: only `PartyState` members are skipped | fights 2-3: Katana players parried/dodged (3 P, 1 D and more), Rapier skills still land (below) |
| No exit from a boss room | v7.2 Teleport Crystal escape (`S.boss.escapeCrystal`, `escapePct` 40, UI "Escape With Teleport Crystal"): back away, crush only in a quiet window covering the 3 s boss-fight charge, all script inputs pause while charging (`ClientCtx.isTeleportCharging`), cancel retried, 3 refusals give up, Auto Floor Boss turns off once out | **fired twice (fights 2 and 3), both times full 3.0 s charge, no cancel, arrived in town, 0 lives lost** |
| Crystal outside boss fights | none | 0.8 s crush with no charge in town and in mob combat (UpdateLog: 3 s only "in combat or a boss fight", meaning boss / player combat) |
| One Illfang hit per fight with nothing logged for ~4 s before it (18 and 28.5 studs) | v7.4 logs each charge (`INGEST ... Charge in`) and its closest predicted contact (`CHARGE_END fired=.. minTtc=.. minDist=..`) | open: likely BladeRush/LungeThrust swept-TTC never firing |
| Player skills (Rapier ParallelSting, Linear) land: the release event arrives 37-69 ms before the hit, the windup press is ~0.7 s early | none | open |

## Do this next

1. Read the latest boss run (`shared.BQ`, plus `CHARGE_END` lines in `PE.logs`) to see whether the untracked hit is a charge and why the swept TTC did not fire.
2. Player skill windups: for skills that are held and released, consider holding a plain block from the end of the windup until the release instead of a timed parry (needs a willing player to test).
3. Remaining `inventoried` rows: ESP, utilities, taming, fishing (needs a rod), server hop, edge cases.

## Test scripts (`docs/qc/`, run with the executor after `main.lua`)

| Script | What it does | Result | Stops early |
|---|---|---|---|
| `levelrun.lua` | Auto Leveling for `shared.QCMinutes` (default 8), counts swings, skills, refusals, parries, hits | `shared.QC` | below 33% HP, lost life, `shared.QCStop = true` |
| `bossrun.lua` | Auto Floor Boss with Auto Parry, outcome per attack from `PE.logs`, crystal events | `shared.BQ` (`per`, `hits`, `crystalEv`, `escape`) | `shared.BQStopHp` (set 0 so the escape keeps control), lost life, leaving the room, `shared.BQStop = true` |
| `escape_test.lua` | uses one crystal on normal mobs: fight, back off, crush in a quiet window | `shared.ET` | after one crush |
| `track.lua` | farm fight, circles the mob 45 s, records facing during windups | `shared.TR` | below 55% HP |

Set `shared.BQMinutes` long enough (40): when `bossrun.lua` times out it switches Auto Floor Boss off, which also stops the escape. A door that says "Sealed" means another raid is inside; the loop waits and joins when it opens.

## Safety notes

- Dying costs a life, 20% Col and some items. Losing the last life wipes the character.
- Raid rooms can hold players who attack you (two fights out of three).
- `tests/learner_selftest.lua` calls `PE.Learn.reset()`, so it wipes learned hit-time samples.
- PowerShell 5.1 `Set-Content -Encoding utf8` adds a BOM and re-encodes non-ASCII text; edit sources with the editor tools.
