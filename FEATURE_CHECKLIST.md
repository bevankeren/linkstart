# Link Start feature checklist

Opened 2026-12-23 at v6.6. Target: PlaceVersion 5152, patch "3.5: Patch". Live client: Floor 1 (place 126607615038559).
Source of the feature list: toggles in `src/10_ui_builder.lua` plus the rework scope. Anti-cheat (`src/08_overlay_guards.lua` 1B-1E) is out of scope and assumed working.

Status values: `inventoried` (listed, nothing checked) / `audited` / `rewritten` / `QC pass` / `QC fail` / `blocked`. Every status past `inventoried` needs evidence in the Evidence column.

## Combat
| Feature (UI key) | Module | Status | Evidence |
|---|---|---|---|
| Auto Parry (`ParryEnabled`) | 04_timing_runtime, 03_anim_catalog | inventoried | v6.1 learner + early feint exist, no real fight measured |
| Boss parry: Illfang and floor bosses | 04_timing_runtime | inventoried | |
| AoE shape handling | 04_timing_runtime | inventoried | |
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
| Auto Farm (`FarmEnabled`) | 02_action_loop | inventoried | v6.3 live: engaged Frenzy Boar, 0 ServerMove corrections |
| Auto weapon skills (`FarmAutoSkills`) | 02_action_loop | inventoried | |
| Auto Leveling (`LevelEnabled`) | 06_task_runner | inventoried | |
| Level: sword skills, include bosses, gear changes, restock potions, auto sell junk | 06_task_runner | inventoried | |
| Auto Floor Boss (`BossEnabled`) | 06_task_runner | inventoried | |
| Boss back off when low (`BossBackOff`) | 06_task_runner | inventoried | |

## Life skills
| Feature | Module | Status | Evidence |
|---|---|---|---|
| Auto Mine (`GatherEnabled`), avoid danger, buy tool | 06/07 | inventoried | |
| Auto Chop (`ChopEnabled`), avoid danger, buy axe | 06/07 | inventoried | |
| Auto Fish (`FishEnabled`), underground, prox hop, rod, cook, eat luck, fresh bait, webhook | 06/07 | inventoried | |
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
| Auto sprint (`CharAutoSprint`) | 02/08 | inventoried | |
| Auto pickup drops (`CharAutoPickup`) | 02 | inventoried | |
| Auto heal (`CharAutoPot`) | 02 | inventoried | |

## ESP and overlays
| Feature | Module | Status | Evidence |
|---|---|---|---|
| Advanced player ESP (`AdvEspEnabled`) | 08_overlay_guards | inventoried | |
| ESP master, ore ESP, tree ESP | 08_overlay_guards | inventoried | |
| 2D radar (`EspRadar`) | 08_overlay_guards | inventoried | |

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
