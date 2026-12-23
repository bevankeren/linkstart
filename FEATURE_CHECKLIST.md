# Link Start feature checklist

Opened 2026-12-23 at v6.6. Target: PlaceVersion 5152, patch "3.5: Patch". Live client: Floor 1 (place 126607615038559).
Source of the feature list: toggles in `src/10_ui_builder.lua` plus the rework scope. Anti-cheat (`src/08_overlay_guards.lua` 1B-1E) is out of scope and assumed working.

Status values: `inventoried` (listed, nothing checked) / `audited` / `rewritten` / `QC pass` / `QC fail` / `blocked`. Every status past `inventoried` needs evidence in the Evidence column.

## Combat
| Feature (UI key) | Module | Status | Evidence |
|---|---|---|---|
| Auto Parry vs mobs (`ParryEnabled`) | 04_timing_runtime, 03_anim_catalog | QC pass (Frenzy Boar only) | v6.7 live, ~49 ms ping: every attack answered, 0 hits taken in three runs. v6.9, character forced to face away: 29 of 29 parried. Other mobs and higher ping not tested |
| Auto Parry vs players | 04_timing_runtime | QC fail | v6.6 live: hits got through from several players at once, character died. Likely cause found and fixed in v6.9 (farm faced its mob, so attacks from behind could not be parried), proven with a boar but not yet against several players. v7.1: in Illfang's room two non-party players (Lv.25 and Lv.40) hit us with no defence attempted, because every player in a boss room was skipped; now only party members are skipped. Run 2 in a raid: Katana player (conmadiencuong) 3 parried, 1 dodged, 0 hit; Rapier player (Longaoden2901) landed ParallelSting twice and Linear once. Player skills are held and released at will; the release event (PVP_SKILLMOTION) arrived 37-69 ms before the hit, too late at ~60 ms ping, and the windup-based press was 0.7 s early. Runs 3-4: Katana/Greatsword combos mostly answered; misses were hits from behind (162-168 degrees) with no threat logged and one Greatsword C1 parried at 63 degrees facing. Open |
| Boss parry: Illfang and floor bosses | 04_timing_runtime | QC partial (Illfang phase 1 pass, final phase fail) | v7.1 live, one fight, ~4.5 min. Phase 1: 25 parried, 0 hit (AxeChop 2, AxeCleave 2, BucklerBash 5, BucklerSlam 4, Groundbreaker 4, JumpSlam 3, Kick 1+1 dodge, LowSweep 1, TailSweep 5); adds 5 parried, 1 dodged, 0 hit. Final phase: BladeFlurry and TailSweep hit with Block sent but facing 141/163 degrees (boss loop backing off), one hit at 18 studs with no threat logged (likely BladeRush or LungeThrust charge), and Skyfall pressed 4.3 s early with the real 240-damage dive unanswered. Character died, 1 life lost. Run 2 (v7.2, joined a raid at 64%): Illfang 7 parried, 0 hit until Skyfall; the dive was pressed 0.15 s early (real fall = perch 0.15 + diveTime 0.45 = 0.61 s, measured) and the ground AoE caused a refused second press, so the 240-damage deathblow landed. Both fixed in v7.3, not yet tested. The "hit at 33-34 studs with no threat" in both runs was this Skyfall. Runs 3-4 (v7.3/v7.4, raids of 4-6 players): Illfang hits were one unexplained 28.5-stud hit (run 3) and one Groundbreaker that landed during hitstun from a player's hit 0.07 s earlier (run 4); every other Illfang attack seen was parried or dodged. Rush charges (v7.4 diagnostics) never produced a contact prediction, but we stood behind him and none hit us, so this is not yet shown to be a bug. Skyfall dives aimed at other players were pressed for harmlessly. Most of our damage in runs 2-4 came from raid players. Other bosses not fought |
| AoE shape handling | 04_timing_runtime | QC partial (Illfang) | Groundbreaker 4 of 4 and JumpSlam 3 of 3 parried in the Illfang fight. Other bosses' AoE not seen |
| Projectile windows | 04_timing_runtime | inventoried | |
| 3D hitbox visualizer (`ParryShowHitboxes`) | 04_timing_runtime | inventoried | |
| Parry logs (`ParryDebugMenu`) | 04_timing_runtime | inventoried | |
| Auto miss / dodge | 04_timing_runtime | inventoried | |
| Blatant player attach (`BlatantAttachEnabled`) | 05b_blatant_pvp | inventoried | |
| Roll and knockback snap (`BlatantRollSnap`) | 05b_blatant_pvp | inventoried | |
| Auto attack backstab (`BlatantAutoAttack`) | 05b_blatant_pvp | inventoried | |
| Player target lock (`PlayerLockEnabled`) | 08_overlay_guards or 09_hud | inventoried | |

## Farming
| Feature | Module | Status | Evidence |
|---|---|---|---|
| Auto Farm (`FarmEnabled`) | 02_action_loop, 04_timing_runtime | QC pass (Nearest Mob, Greatsword, Frenzy Boar) | v6.7 live, 70 s: 37 of 37 swings hit, 0 refused, 0 hits taken. v6.7 before the scheduling fix: 6 of 37 hit, 15 refused. Other modes and weapons not tested |
| Auto weapon skills (`FarmAutoSkills`) | 02_action_loop | rewritten v7.1 | v7.0 live, 420 s: 60 skills sent, 0 refused, but skills caused most leaked hits: with skills 10 hit of 102 attacks, with skills off 1 of 109 (same mobs, 420 s each). A Greatsword skill holds us 1.5-1.9 s and the lizards attack every ~1.3 s. v7.1 starts a skill only when no mob near can land a hit before it ends (`PE.quietWindow`, from each mob's last telegraph plus MobData recover/cooldown/telegraph). v7.1 live, same mobs, 420 s: 86 parried, 1 dodged, 0 hit, lowest HP 100%, 8 skills, 85 of our hits landed (v7.0: 92% stopped, 93 hits; skills off: 99% stopped, 67 hits) |
| Auto Leveling (`LevelEnabled`) | 06_task_runner | rewritten, QC in progress (Floor 1, Lv.11) | v7.0 live, Crag Lizards, 346 s: 75 parried, 4 dodged, 5 hit, 24 skills refused. Quest hand-in works (+2250 XP). v7.0 re-run, Crag Lizards, 420 s: 68 parried, 3 dodged, 6 hit (71 of 77 stopped), 60 skills, 0 refused, lowest HP 35%, 0 lives lost. All 6 hits were Lunge or TailSpin pressed at the normal 145-162 ms lead; nothing separated them from the successes. Stat points, gear, restock and selling are off by default |
| Auto Repair (Auto Leveling) | 06_task_runner | QC pass | v7.0 live: durability 0 to 300, cost 150 Col |
| Level: sword skills, include bosses, gear changes, restock potions, auto sell junk | 06_task_runner | inventoried | |
| Auto Floor Boss (`BossEnabled`) | 06_task_runner | QC fail (Illfang, Lv.12, no potions) | v7.1 live: travelled ~1,350 m to the F1 door with 0 ServerMove, entered, fought Illfang from 91% to the final phase, then died (see boss parry row). The boss room has no exit ("Not in a boss room" in ExitClient), so a fight ends only on win, death or the 900 s limit |
| Boss back off when low (`BossBackOff`) | 06_task_runner | inventoried | |
| Escape with Teleport Crystal (`BossEscapeCrystal`, v7.2) | 06_task_runner, 04_timing_runtime | QC pass (3 of 3) | Runs 3 and 4 the same: crushed at 84 and 77 HP after waiting for an opening (run 4 waited ~8 s at 1.4-2.6 s of quiet), full 3.0 s charge, no cancel, arrived, 0 lives lost. Run 2: HP fell to 81 (32%, mostly PvP from raid players), the loop backed off and crushed the crystal in a quiet window; `TeleportCharge` ran the full 3.0 s (128.42 -> Used 131.41) without a cancel and the character arrived in town, 0 lives lost, Auto Floor Boss switched itself off. Outside boss fights the crystal does not charge (0.8 s crush, tested in town and in mob combat) |

## Life skills
| Feature | Module | Status | Evidence |
|---|---|---|---|
| Auto Mine (`GatherEnabled`) | 07_world_tasks | QC pass (Floor 1, default settings) | v6.9 live, 100 s: 4 Coal and 3 IronOre in the bag, 0 ServerMove, HP 100%. Danger evasion, tool purchase and smelting not tested |
| Auto Chop (`ChopEnabled`) | 07_world_tasks | QC pass (Floor 1, default settings) | v6.9 live, 100 s: 11 BirchLog and 6 OakLog, 42 of 43 strikes perfect, 0 ServerMove, HP 100%. Danger evasion and axe purchase not tested |
| Auto Fish (`FishEnabled`), underground, prox hop, rod, cook, eat luck, fresh bait, webhook | 07_world_tasks | blocked | No fishing rod in the bag; needs one bought first |
| Auto Tame (`TameEnabled`), patrol, mounts, feed, perfect feed, tired mount | 07b_taming_tasks | inventoried | |
| Bazaar auto sell (`SessionBazaarAutoSell`, `ChopBazaarAutoSell`) | 06/07 | inventoried | |

## Quests
| Feature | Module | Status | Evidence |
|---|---|---|---|
| Task runner | 06_task_runner | inventoried | |
| World tasks | 07_world_tasks | inventoried | |
| Target progression | 05_target_progression | inventoried | 9 lines |

## Travel
| Feature | Module | Status | Evidence |
|---|---|---|---|
| Glide / movement modes | 01, 02 | inventoried | ServerMove corrections per mode unmeasured |
| Floor gates | 07_world_tasks | inventoried | |
| Server hop | 06/09 | inventoried | |

## Character
| Feature | Module | Status | Evidence |
|---|---|---|---|
| Auto sprint (`CharAutoSprint`) | 01, 08 | QC pass | v6.8 live, 1.5 s walks: off 24.5 studs at 16.2, on 38.7 studs at 25.9, off again 24.5 at 16.2 |
| Auto pickup drops (`CharAutoPickup`) | 02 | inventoried | |
| Auto heal (`CharAutoPot`) | 02 | inventoried | |

## ESP and overlays
| Feature | Module | Status | Evidence |
|---|---|---|---|
| Advanced player ESP (`AdvEspEnabled`) | 08_overlay_guards | inventoried | toggle smoke test only (v6.7 live): objects appear and are removed, 0 errors, ~60 fps. Positions, labels and filters not checked |
| ESP master, ore ESP, tree ESP | 08_overlay_guards | inventoried | toggle smoke test only (v6.7 live): objects appear and are removed, 0 errors, ~60 fps. Positions, labels and filters not checked |
| 2D radar (`EspRadar`) | 08_overlay_guards | inventoried | toggle smoke test only (v6.7 live): objects appear and are removed, 0 errors, ~60 fps. Positions, labels and filters not checked |

## Utilities
| Feature | Module | Status | Evidence |
|---|---|---|---|
| Staff / GM guard (`GuardStaff`) | 08_overlay_guards | inventoried | |
| Player proximity guard, ignore friends | 08_overlay_guards | inventoried | |
| Discord webhook (`SessionWebhookOn`) | 09_hud_lifecycle | inventoried | |
| Chat logger overlay and 5 options | 09_hud_lifecycle | inventoried | |
| Performance mode (7 toggles) | 09_hud_lifecycle | inventoried | |
| HUD / menu / island pill / hide name | 09, 10_ui_builder | inventoried | |
| Version check toggle | 01_core_state | inventoried | Table already lists 5152 for Floor 1 |

## Assumptions to confirm on the live client before editing code
Remote names and argument shapes, attribute names, animation IDs, timing windows, zone and NPC identifiers, boss mechanics. Each confirmed item gets a line here with the live evidence.

- [live 2026-12-23] PlaceVersion 5152 on Floor 1.
- [live 2026-12-23] `MobData`: 70 mobs, 348 attack rows (base + final phase). All 348 are in the parry engine's tables and 16 numeric fields per row match (0 missing, 0 mismatched).
- [live 2026-12-23] Bosses in `MobData`: IllfangTheKoboldLord, AsteriusTheTaurusKing, BaranTheGeneralTaurus, NatoTheColonelTaurus, NeriusTheEvilTreant, NicholasTheRenegade.
- [live 2026-12-23] No saved parry log exists on this client; a new baseline is needed.

## Bugs fixed
- v6.7: with Auto Parry on, early feint cancelled most Auto Farm swings and the next combo hit was refused by the server, so farm stopped doing damage once a mob fought back. A feint now happens only when the swing would still run at the last moment the guard can go up, using the real swing length from `CombatConfig`.
- v6.7: the defending state is released on a confirmed parry; Block waits for our own swing to end; a refused attack clears the local swing state.
- v6.7: boss check in the parry engine used a hand-written list with 4 IDs that do not exist and without Baran and Nato; it now uses `isBossModel`.
- v6.7: `07_world_tasks` compared `def.boss == true` although it is a table, so that fallback never recognised a boss.
- v6.8: sprint could not be turned off. Farm, PvP and ore travel sent `Sprint` straight to the server, so the client kept sprinting while the server thought it had stopped; the glide clean-up read the wrong attribute and never ran. All of them now use `ClientCtx.setSprinting`, which presses the game's own button. Farm retest, 75 s: 36 swings, 0 refused, 0 ServerMove.
- v6.9: while farm, level or boss loops drive the character, Auto Parry now turns it to an attacker at the side or back 0.45 s before the hit. Forced-away test on a boar: turning together with Block let 5 of 12 hits through, turning early let 0 of 29 through. Farm retest, 90 s: 46 swings, 0 refused, 0 ServerMove, 0 hits taken. Manual play is not turned.
- v6.9: at 25% HP or lower the boss loop asked for a Healing Crystal every frame with no delay. Crystals now have a 1 s gap. Found by reading, not tested live (would use up a crystal).
- v6.9: Auto Floor Boss switched Auto Parry on without updating the menu toggle, and showed 75% as the resume HP when the default is 55%. Not tested live.
- v7.0: see `docs/HANDOFF.md` history in git for the changes.
- v7.1: skills only in a quiet window (leak 10 of 102 down to 0 of 87 on lizards); Auto Parry turns to the attacker in boss rooms while the boss loop backs off; Skyfall/HelmSplitter dive tracked from `RicochetMark`/`Ricochet`; non-party players in boss rooms are parried. The last three are not fight-tested, see `docs/HANDOFF.md`.
