# linkstart rework: feature checklist

Source: `src/*.lua` (about 31k lines bundled into `main.lua`), UI inventory from `src/10_ui_builder.lua`.
Game: Link Start [BETA], PlaceId 126607615038559, PlaceVersion 5152 (Floor 1, patch "3.5: Patch"), measured live 2026-12-23.

Status values: `audited` (inventoried only), `live-checked` (observed on the live client, code unchanged),
`rewritten` (code changed, built, not yet observed live), `QC pass`, `QC fail`, `blocked`.
Evidence is written next to each row. A row is only raised when something was actually observed.

## Scope correction (2026-12-23)
Anti-cheat is IN scope. The earlier "out of scope" note was wrong and is removed. See the AC section below and
`docs/AC_BYPASS_AUDIT_2026-12-23.md` (provenance-tagged audit; its section 9 covers server-side `ServerMove`).

## Priority 1: Auto-parry (`src/03_anim_catalog.lua`, `src/04_timing_runtime.lua`)
| Feature | Controls | Status | Evidence |
|---|---|---|---|
| Parry master toggle, mode, chance, range | ParryEnabled, ParryMode, ParryChance, ParryRange | live-checked | Toggle and mode exist in `S.parry`; reads back after reload (enabled=false default, mode "Smart (Parry+Dodge)") |
| Hit-time learner (`PE.Learn`) | autoLearn | rewritten (v6.1), live-checked on mobs | Live: 288 observed / 288 accepted / 0 rejected; 11 offline checks in `tests/learner_selftest.lua` passed 2026-12-23 |
| Early feint of our own swing | earlyFeint | rewritten (v6.1), not observed | No fight observed with it on; compare with the Frenzy Boar log first |
| Mob parry quality | - | live-checked | Frenzy Boar: 285 parried, 2 hit, 1 blocked in the retained log (parry rate 99.0%, 288 answered). Only one mob type |
| Boss parry quality (Illfang, floor bosses) | - | blocked | No boss fight observed yet. This is the open 9/10 question; needs a character able to enter BossRooms |
| Player (PvP) parry quality | - | blocked | No willing player fight observed |
| Animation catalog (attack frame data) | 03_anim_catalog | audited | |
| Timing runtime (latency compensation, queueing) | 04_timing_runtime | audited | |
| Boss-specific mechanics and AoE shapes | BossRoom attacks | audited | |
| Hitbox visualiser | ParryShowHitboxes | audited | |
| Parry debug menu and JSON log export | ParryDebugMenu | live-checked | `PE.logs` holds 584 rows with per-attacker and per-move counts; export function reads them |
| Blatant PvP parry/attach | 05b_blatant_pvp | audited | |

## Anti-cheat (`src/08_overlay_guards.lua`, `src/01_core_state.lua`)
| Feature | Status | Evidence |
|---|---|---|
| ClientError quarantine + decoy (v6.4) | live-checked | v6.4 installs a silent sibling decoy `RemoteEvent` named `ClientError` BEFORE unparenting the real one. Verified live on AnchikaOn3 2026-12-23 at PlaceVersion 5152: `quarantined=true`, `quarantineCount=1`, `tg.ceRef.Parent=nil`, `tg.ceDecoy.Parent=ReplicatedStorage.Remotes`, `R:FindFirstChild("ClientError") == decoy`, fresh `WaitForChild` returned the decoy in 5 us (no yield), `FireServer` on cached real returned `ok=true` in 13 us with no error, remote-spy shows 0 outgoing `ClientError` traffic. Fixes fresh-join `WaitForChild` yield gap left open by v6.3. |
| Stealth sprint cap (v6.4, addresses server-move corrections) | live-checked | `ClientCtx.getLegalSprintCap` mirrors CombatClient `state.legalTop` via `Shared.MoveSpeed.course` + `.top` (reads WalkSpeedOverride, GearSpeed, MemTravelSpeed, ReboundSpeed, Race, Windrunner, RushPreviewUntil); 0.4 st/s margin; cached 1 s. Live on base stats: `legalCap=25.92`, `stealthCap=25.5`. Every movement path (`moveToCFrame`, `engageTargetStep`, attach follow, Blatant snap/catch-up/gap-close, boss approach, level glide) runtime-clamps to this cap. Default speeds lowered: `attachSpeed` 30 -> 24, `level.attachSpeed` 30 -> 24, `blatant.burstSpeed` 55 -> 24. Post-ServerMove floor dropped from `max(22, speedCap)` / `max(28, speedCap+8)` to `max(14, speedCap)`. |
| TamperWatch listener disarm | live-checked | After re-exec: TamperWatch `CharacterAdded` connection and current `Torso.CanCollide` listener are disabled (`Enabled=false` via `getconnections`); after a death/respawn the new character has no TamperWatch Torso listener attached. The `HipHeight` listener stays enabled and is covered by the quarantined `ClientError` |
| `PropertySigns.zoom` stub | live-checked | Wrote `CameraMaxZoomDistance = 120` on the live client; readback stayed 120 (TamperWatch did not snap it back to 40 or report), then restored to 24. `PropertySigns.zoom` is consumed only by TamperWatch in the dump |
| RenderWatch kick guard (`_FluffyKickGuard`, 1C) | live-checked (v6.3) | v6.2 `LocalPlayer.Kick` property hook restored via `restorefunction`. Disarmed RenderWatch's Heartbeat monitoring connection (`rwConnections=1`, disabled=1; other Heartbeat connections untouched, `kg.disarmed=1`, `mode="RenderWatch Heartbeat connection disarm"`). The 45 s stall path itself is still unobserved |
| Auto Farm FireServer hang (v6.2 regression) | live-checked fixed | On v6.3, Auto Farm enabled on the live client engaged (`Fighting -> Frenzy Boar`), swings kept firing, target HP dropped, glide at 24 st/s had 0 `ServerMove` corrections, console stayed empty (0/0 logs). v6.2's dot-style call hung inside the hooked original |
| No Fog / Camera Unlock writes | live-checked | `noFog` is refused while `LightingConfig.fogTampered` exists (no `FogEnd` write). `cameraUnlocked` writes only `CameraMaxZoomDistance`, covered by the zoom stub above |
| Version guard | live-checked | Floor 1 entry matches live 5152 / "3.5: Patch". Floors 2, 3, 35 still carry old patch/version values and have not been measured |
| `ServerMove` correction behaviour per movement mode | audited | Audit section 9: attach (30) and Blatant (55) default speeds exceed the 25.6 st/s sprint speed; whether the server corrects them is unmeasured |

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
| Core state, action loop, HUD lifecycle, logo | 01, 02, 09 | live-checked (loads, v6.3 badge value, one owned GUI set: Obsidian, ObsidianOverlay, ClientGuideGui, no console errors) |

## Process notes
- AGENTS.md rules apply: bump the version, run `build.ps1`, commit and push per change.
- Snapshot of the pre-rework tree: commit `a452839`, branch `snapshot/pre-rework-2026-12-23` (main was fast-forwarded to it).
- This checklist is the root copy; `docs/FEATURE_CHECKLIST.md` is the older duplicate and is not maintained.
