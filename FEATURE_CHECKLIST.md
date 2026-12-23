# linkstart rework: feature checklist

Source: `src/*.lua` (about 31k lines bundled into `main.lua`), UI inventory from `src/10_ui_builder.lua`.
Game: Link Start [BETA], PlaceId 126607615038559. Live client was connected via roblox-executor-mcp when this was written.

Status values: `audited` (inventoried only), `live-checked`, `rewritten`, `QC pass`, `QC fail`, `blocked`.
Nothing below has been rewritten or QC-tested yet. Every row starts at `audited`.

## Out of scope (not being reworked)
- Anti-cheat bypass, honeypot evasion and stealth logic. Existing code lives mostly in `src/08_overlay_guards.lua`
  (about 25 matching lines) with a few references in 01, 02, 04, 05b and 07. It stays exactly as it is.
  No new bypasses will be written. Any rewritten module must not depend on changing that code.

## Priority 1: Auto-parry (`src/03_anim_catalog.lua`, `src/04_timing_runtime.lua`)
| Feature | Controls | Status |
|---|---|---|
| Parry master toggle, mode, chance, range | ParryEnabled, ParryMode, ParryChance, ParryRange | audited |
| Animation catalog (attack frame data) | 03_anim_catalog | audited |
| Timing runtime (latency compensation, queueing) | 04_timing_runtime | audited |
| Boss-specific mechanics and AoE shapes | BossRoom attacks | audited |
| Hitbox visualiser | ParryShowHitboxes | audited |
| Parry debug menu and JSON log export | ParryDebugMenu | audited |
| Blatant PvP parry/attach | 05b_blatant_pvp | audited |

## Combat and farming
| Feature | Controls | Status |
|---|---|---|
| Mob farm (modes, filters, zones, position, distance, speed, range, auto-skills, skill order) | Farm* | audited |
| Auto level (mode, stat build, mob delta, boss inclusion, gear changes, restock, auto-sell) | Level*, SessionLevel* | audited |
| Boss farm (min level, distance, back-off %, resume %, potion %, travel to BossDoor) | Boss* | audited |
| PvP attach (target mode, player select, roll snap, auto-attack, back distance, range, burst speed) | Blatant* | audited |
| Player lock (mode, select, range, smoothing, height) | PlayerLock* | audited |

## Life skills
| Feature | Controls | Status |
|---|---|---|
| Mining (mode, route, priority, smelt mode, forge trigger, avoid danger, buy tool, Forge Now) | Gather*, Mine*, ForgeTriggerCount | audited |
| Bazaar auto-sell for ores | SessionBazaarAutoSell, Bazaar* | audited |
| Lumbering (mode, priority, avoid danger, buy tool) | Chop* | audited |
| Bazaar auto-sell for wood | ChopBazaar* | audited |
| Auto-fishing (water filter, underground, proximity hop, glide to water) | Fish* | audited |
| Fishing extras (auto buy rod, cook, eat luck, fresh bait, webhook) | SessionFish* | audited |
| Taming (target mob, patrol, mounts, range, auto feed, perfect feed, mount tame, nearest tameable) | Tame* (`07b_taming_tasks`) | audited |

## Quests and tasks
| Feature | Controls | Status |
|---|---|---|
| Task runner and quest automation | `06_task_runner` | audited |
| World tasks (gates, daily board, forges, stations) | `07_world_tasks` | audited |
| Target progression | `05_target_progression` (9 lines, near empty) | audited |

## Travel and character
| Feature | Controls | Status |
|---|---|---|
| Glide / zone travel, floor gate travel, daily board | Travel*, GlideSpeed | audited |
| Server hop, rejoin | HopRegion | audited |
| Auto sprint, auto pickup, auto potion | Char* | audited |

## ESP and overlays
| Feature | Controls | Status |
|---|---|---|
| Advanced ESP | AdvEsp* | audited |
| ESP master, ore ESP, tree ESP, distance | Esp* | audited |
| 2D radar | EspRadar, EspRadarRng | audited |

## Utilities
| Feature | Controls | Status |
|---|---|---|
| Staff / GM guard, proximity guard | Guard* | audited |
| Discord webhooks | SessionWebhook* | audited |
| Chat logger | ChatLog* | audited |
| Performance mode | Perf* | audited |
| Menu, HUD, island pill, hide name, version check | HideName, ShowIslandPill, DisableVersionCheck | audited |
| Core state, action loop, HUD lifecycle, logo | 01, 02, 09 | audited |

## Process notes
- AGENTS.md rules apply: bump the version, run `build.ps1`, commit and push per change.
- The working tree already has uncommitted edits (src/01, 03, 04, 09_logo, main.lua, main_free.lua). Take a snapshot commit or branch before rewriting.
