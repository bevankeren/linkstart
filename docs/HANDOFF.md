# Link Start rework: handoff

Written 2026-12-23, when the work was paused. Per-feature status and evidence: [FEATURE_CHECKLIST.md](../FEATURE_CHECKLIST.md).

## Where it stands

- GitHub (`origin main`) has **v6.9** (`4dca839`) plus a docs commit (`0fbce89`).
- The working tree has **v7.0, not committed**: `src/01`, `02`, `04`, `05b`, `06`, `main.lua`, `main_free.lua`, `FEATURE_CHECKLIST.md`, `docs/HANDOFF.md`, `docs/qc/`. Both builds pass the block check (exit 0).
- The client was left running v7.0 with every toggle off. Character: Lv.11, XP 15528, Col 2712, 3 lives, full HP, 16 unspent stat points, Greatsword durability 270.
- The rework is not finished. 32 checklist rows still say `inventoried`, which means nobody has tested them properly.

## What v7.0 changes

| Change | Files | Live result |
|---|---|---|
| Mobs that walk while winding up keep aiming at us, but the facing we see trails by 20-37 degrees. Within reach and roughly facing us now counts as a threat | 04, `threatInside` | A script walked the character in circles around a boar: 6 of 13 attacks hit before, 1 of 26 after |
| The character also turns to the attacker in manual play, but only when Dodge will not be ready in time (or dodging is off) | 04, `mayTurnFor` | Same test as above |
| Own swing counted 0.04 s longer, so Block is not sent right at its end | 04, `localSwingEndAt` | Only tested together with the rows above |
| NPCs that fell below the map are skipped for 10 minutes, and `talkToNPC` gives up at once | 06, `getNPCCFrame` | Auto Leveling no longer makes the 66 s trip to Tamsin |
| Skills wait for the current swing to end and for the target to be in range, cost 25 SP instead of 50, and drop their release when refused | 02, 05b | **Not tested in a fight** |
| Parry knows how long our own skill lasts, as it already did for M1 | 04, `pa.windup` / `pa.playAction` | **Not tested in a fight** |

Auto Leveling against Crag Lizards, before the two skill rows were added (346 s): 75 parried, 4 dodged, 5 hit, so 79 of 84 attacks were stopped. There were 24 `Refused: Skill`. Three of the first four hits came 1.1-1.3 s after a parry with no M1 of ours running. The skill lock is the suspected cause, not a proven one.

The last run (146 s) was stopped before any fight. It did hand in "The Withered Grove" (+2250 XP) and accept it again.

## Do this first

1. Load `main.lua` and run `docs/qc/levelrun.lua` for about 7 minutes. It fights Crag Lizards through Auto Leveling.
2. Look for `REFUSED:Skill` near 0 (it was 24), `SKILL` above 0, and fewer hits that follow a parry by 1.1-1.3 s.
3. If it passes, record it in the checklist, then commit `v7.0: ...` and push. If it fails, start with `Q.bad`, which lists the parry log around every hit taken.

## Then

1. Reach Lv.12 (roughly 1,900 XP away, worked out from an earlier reading), then test Auto Floor Boss on Illfang. Its default minimum level is 12. This is the top priority of the rework: no boss parry, AoE shape or projectile has been tested in a fight.
2. Parry against several players at once. The v6.6 test failed; the likely cause was fixed in v6.9 but never retested.
3. The remaining `inventoried` rows, including the edge cases: server hop recovery, respawn, death, zone changes, failed waits, missing tool, empty inventory.
4. Fishing is blocked until the bag has a rod.
5. Final deliverables: completed checklist, QC result per feature, and a summary of architecture, new features, unknowns and follow-ups.

## Known issues and open questions

- All 11 models in `Workspace.Fighters` were around Y -500. Tamsin had no `HumanoidRootPart`. It is not known whether other servers have this too.
- `TheWindmillSail` (4 OakLog, 2600 XP, 360 Col) needs Tamsin. The bag had 6 OakLog, so on a server where Tamsin stands normally it is quick XP.
- `talkWithFailGuard` counts switching Auto Leveling off mid-talk as a failure. Three failures blacklist the quest for 120 s. Not fixed.
- The healing crystal gap and the boss loop's Auto Parry menu sync (both v6.9) were never tested live.
- Auto Leveling does not spend stat points, change gear, restock or sell by default. Those settings are all off.

## Testing safely

- Dying costs a life and half the items. Losing the last life wipes the character.
- Keep Auto Parry on until the character is back in town at (0, -90). Switching it off at low HP caused the earlier death.
- Do not call `getgc(true)` during a fight. It probably froze the client and cost most of the HP bar.
- Use `shared.ClientCtx` for live state: `Toggles`, `PE.logs`, `Combat`, `Leveler`, `moveToXZ`, `cancelMove`.

## Test scripts (`docs/qc/`)

Run them with the executor after `main.lua` has loaded. Both walk the character back to town and switch Auto Parry off when they finish.

| Script | What it does | Result | Stops early |
|---|---|---|---|
| `levelrun.lua` | Runs Auto Leveling for `shared.QCMinutes` (default 8) and counts swings, skills, refusals, parries and hits | `shared.QC` (`cnt`, `bad`, `tl`, `min`) | Below 33% HP, on a lost life, or with `shared.QCStop = true` |
| `track.lua` | Starts a farm fight, then circles the mob for 45 s and records its facing during each windup | `shared.TR` (`rows`, `onme`, `min`) | Below 55% HP |
