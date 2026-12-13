# Floor 1 — offline runtime replay

Times in milliseconds. No numeric animation ID in these attack definitions; clip aliases identify animations. Queue times are synthetic, with configured hold. Charges use a moving contact forecast (probe at 4 studs); the second LungeThrust entry is the finisher. Action is isolated; sequence is without server feedback. File columns: MobData.luau and src/04_timing_runtime.lua. Catalog: src/03_anim_catalog.lua:623–707,729–752.

| actor | phase | move | clip | telegraph_ms | hold_ms | hits | radius | queue_ms | action | sequence | status | fixture | runtime | reason |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| IllfangTheKoboldLord | base | AxeCleave | Cleave | 1500.0 | 200.0 | 1 | - | 1700.0 | Block | - | OK | MobData.luau:2809 | 04_timing_runtime.lua:2343 | Telegraph; clip alias resolved |
| IllfangTheKoboldLord | base | AxeChop | Chop | 650.0 | - | 1 | - | 650.0 | Block | - | OK | MobData.luau:2829 | 04_timing_runtime.lua:2343 | Telegraph; clip alias resolved |
| IllfangTheKoboldLord | base | AxeChopAgain | ChopAgain | 550.0 | - | 1 | - | 550.0 | Block | - | OK | MobData.luau:2858 | 04_timing_runtime.lua:2343 | Telegraph; clip alias resolved |
| IllfangTheKoboldLord | base | AxeCleaveFinish | CleaveFinish | 1400.0 | 200.0 | 1 | - | 1600.0 | Block | - | OK | MobData.luau:2884 | 04_timing_runtime.lua:2343 | Telegraph; clip alias resolved |
| IllfangTheKoboldLord | base | BucklerSlam | Slam | 1000 | - | 1 | - | 1000 | Block | - | OK | MobData.luau:2908 | 04_timing_runtime.lua:2343 | Telegraph; clip alias resolved |
| IllfangTheKoboldLord | base | FeintBucklerSlam | Slam | 1000 | - | 0 | - | - | - | - | OK | MobData.luau:2930 | 04_timing_runtime.lua:1835 | Skip feint of BucklerSlam |
| IllfangTheKoboldLord | base | BucklerBash | Bash | 600.0 | - | 1 | - | 600.0 | Block | - | OK | MobData.luau:2935 | 04_timing_runtime.lua:2343 | Telegraph; clip alias resolved |
| IllfangTheKoboldLord | base | LowSweep | Sweep | 1300.0 | - | 1 | - | 1300.0 | Block | - | OK | MobData.luau:2957 | 04_timing_runtime.lua:2343 | Telegraph; clip alias resolved |
| IllfangTheKoboldLord | base | Groundbreaker | Smash | 1100.0 | - | 1 | 24 | 1100.0 | Block | - | OK | MobData.luau:2976 | 04_timing_runtime.lua:2343 | Telegraph + matching AoE: one server zone in either order |
| IllfangTheKoboldLord | base | JumpSlam | JumpSlam | 2000 | - | 1 | 30 | 2900.0 | Block | - | OK | MobData.luau:2995 | 04_timing_runtime.lua:1997 | Telegraph + matching AoE: one server zone in either order |
| IllfangTheKoboldLord | base | Rush | Rush | 1300.0 | - | 1 | - | 1300.0 | Block | - | FIXED | MobData.luau:3018 | 04_timing_runtime.lua:2388 | Moving TTC; queue time is a close-range probe, not fixed impact; preserve charge trace across frames; NPCCharge alone resolves phase + duration |
| IllfangTheKoboldLord | base | LeapCleave | LeapCleave | 1000 | - | 1 | 13 | 1800.0 | Block | - | NEEDS DATA | MobData.luau:3039 | 04_timing_runtime.lua:1997 | Telegraph + matching AoE: one server zone in either order; record chase path, AoE center/time and NPCLand; clip knot is not a damage clock |
| IllfangTheKoboldLord | base | Stomp | Stomp | 750.0 | - | 1 | 9 | 750.0 | Block | - | OK | MobData.luau:3066 | 04_timing_runtime.lua:2343 | Telegraph + matching AoE: one server zone in either order |
| IllfangTheKoboldLord | base | StompRight | StompRight | 750.0 | - | 1 | 9 | 750.0 | Block | - | OK | MobData.luau:3090 | 04_timing_runtime.lua:2343 | Telegraph + matching AoE: one server zone in either order |
| IllfangTheKoboldLord | base | Kick | Kick | 700.0 | - | 1 | - | 700.0 | Block | - | OK | MobData.luau:3114 | 04_timing_runtime.lua:2343 | Telegraph; clip alias resolved |
| IllfangTheKoboldLord | base | TailSweep | TailSweep | 1000 | - | 1 | - | 1000 | Block | - | OK | MobData.luau:3135 | 04_timing_runtime.lua:2343 | Telegraph; clip alias resolved |
| IllfangTheKoboldLord | finalPhase | BladeFlurry | BladeFlurry | 1100.0 | - | 2 | - | 1100.0;1833.3 | Block;Block | Block;Dodge | OK | MobData.luau:3226 | 04_timing_runtime.lua:2322 | Consecutive deadlines per MobClient:5989-5996; mock sequence without server feedback |
| IllfangTheKoboldLord | finalPhase | LungeThrust | LungeThrust | 1400.0 | 1000 | 1 charge + 1 swing | - | 2400.0;2850.0 | Block;Block | - | FIXED | MobData.luau:3248 | 04_timing_runtime.lua:2370 | Moving TTC; queue time is a close-range probe, not fixed impact; preserve charge trace across frames; NPCCharge alone resolves phase + duration; swing follows actual charge end |
| IllfangTheKoboldLord | finalPhase | CrescentSweep | CrescentSweep | 1600.0 | 150.0 | 1 | - | 1750.0 | Block | - | OK | MobData.luau:3279 | 04_timing_runtime.lua:2343 | Telegraph; clip alias resolved |
| IllfangTheKoboldLord | finalPhase | HelmSplitter | HelmSplitter | 1400.0 | - | 1 | 14 | 3500.0 | Block | - | FIXED | MobData.luau:3304 | 04_timing_runtime.lua:2021 | Telegraph + matching AoE: one server zone in either order; radius 14 not 45 |
| IllfangTheKoboldLord | finalPhase | Skyfall | Skyfall | 2400.0 | - | 1 | 45 | 5350.0 | Block | - | NEEDS DATA | MobData.luau:3333 | 04_timing_runtime.lua:2021 | Telegraph + matching AoE: one server zone in either order; record withdraw vs Telegraph, Ricochet dive and AoE clocks; clip blow 4250 vs forecast 5350 ms |
| IllfangTheKoboldLord | finalPhase | BladeRush | BladeRush | 1150.0 | - | 1 | - | 1150.0 | Block | - | FIXED | MobData.luau:3375 | 04_timing_runtime.lua:2388 | Moving TTC; queue time is a close-range probe, not fixed impact; preserve charge trace across frames; NPCCharge alone resolves phase + duration |
| IllfangTheKoboldLord | finalPhase | Stomp | Stomp | 750.0 | - | 1 | 9 | 750.0 | Block | - | OK | MobData.luau:3395 | 04_timing_runtime.lua:2343 | Telegraph + matching AoE: one server zone in either order |
| IllfangTheKoboldLord | finalPhase | StompRight | StompRight | 750.0 | - | 1 | 9 | 750.0 | Block | - | OK | MobData.luau:3419 | 04_timing_runtime.lua:2343 | Telegraph + matching AoE: one server zone in either order |
| IllfangTheKoboldLord | finalPhase | Kick | Kick | 700.0 | - | 1 | - | 700.0 | Block | - | OK | MobData.luau:3443 | 04_timing_runtime.lua:2343 | Telegraph; clip alias resolved |
| IllfangTheKoboldLord | finalPhase | TailSweep | TailSweep | 1000 | - | 1 | - | 1000 | Block | - | OK | MobData.luau:3464 | 04_timing_runtime.lua:2343 | Telegraph; clip alias resolved |
| FrenzyBoar | base | Gore | Gore | 600.0 | - | 1 | - | 600.0 | Block | - | OK | MobData.luau:190 | 04_timing_runtime.lua:2343 | Telegraph; clip alias resolved |
| FrenzyBoar | base | Charge | Charge | 800.0 | - | 1 | - | 800.0 | Block | - | FIXED | MobData.luau:208 | 04_timing_runtime.lua:3928 | Moving TTC; queue time is a close-range probe, not fixed impact; preserve charge trace across frames |
| FieldScarecrow | base | ScytheSweep | ScytheSweep | 900.0 | - | 1 | - | 900.0 | Block | - | OK | MobData.luau:2022 | 04_timing_runtime.lua:2343 | Telegraph; clip alias resolved |
| FieldScarecrow | base | Reap | Reap | 1200.0 | - | 1 | - | 1200.0 | Block | - | OK | MobData.luau:2039 | 04_timing_runtime.lua:2343 | Telegraph; clip alias resolved |
| RazorbackBoar | base | Gore | Gore | 700.0 | - | 1 | - | 700.0 | Block | - | OK | MobData.luau:1916 | 04_timing_runtime.lua:2343 | Telegraph; clip alias resolved |
| RazorbackBoar | base | Charge | Charge | 1000 | - | 1 | - | 1000.0 | Block | - | FIXED | MobData.luau:1934 | 04_timing_runtime.lua:3928 | Moving TTC; queue time is a close-range probe, not fixed impact; preserve charge trace across frames |
| RazorbackBoar | base | TuskSweep | TuskSweep | 1100.0 | - | 1 | - | 1100.0 | Block | - | OK | MobData.luau:1953 | 04_timing_runtime.lua:2343 | Telegraph; clip alias resolved |
| RazorbackBoar | base | Quake | Quake | 1200.0 | - | 1 | 13 | 1200.0 | Block | - | OK | MobData.luau:1971 | 04_timing_runtime.lua:2343 | Telegraph + matching AoE: one server zone in either order |
| Wolf | base | Bite | Bite | 600.0 | 100.0 | 1 | - | 700.0 | Block | - | OK | MobData.luau:278 | 04_timing_runtime.lua:2343 | Telegraph; clip alias resolved |
| Wolf | base | Pounce | Pounce | 550.0 | - | 1 | 4 | 1000.0 | Block | - | OK | MobData.luau:297 | 04_timing_runtime.lua:1997 | Telegraph + matching AoE: one server zone in either order |
| AlphaDireWolf | base | Bite | Bite | 600.0 | - | 2 | - | 600.0;900.0 | Block;Block | Block;Dodge | OK | MobData.luau:563 | 04_timing_runtime.lua:2322 | Consecutive deadlines per MobClient:5989-5996; mock sequence without server feedback |
| AlphaDireWolf | base | FeintBite | Bite | 600.0 | - | 0 | - | - | - | - | OK | MobData.luau:590 | 04_timing_runtime.lua:1835 | Skip feint of Bite |
| AlphaDireWolf | base | Pounce | Pounce | 650.0 | - | 1 | 8 | 1200.0 | Block | - | OK | MobData.luau:595 | 04_timing_runtime.lua:1997 | Telegraph + matching AoE: one server zone in either order |
| AlphaDireWolf | base | Howl | Howl | 900.0 | - | 1 | 16 | 900.0 | Block | - | OK | MobData.luau:615 | 04_timing_runtime.lua:2343 | Telegraph + matching AoE: one server zone in either order |
| AlphaDireWolf | base | Rake | Rake | 1000 | 150.0 | 1 | - | 1150.0 | Block | - | OK | MobData.luau:631 | 04_timing_runtime.lua:2343 | Telegraph; clip alias resolved |
| AlphaDireWolf | base | Lunge | Lunge | 750.0 | - | 1 | - | 750.0 | Block | - | FIXED | MobData.luau:652 | 04_timing_runtime.lua:2388 | Moving TTC; queue time is a close-range probe, not fixed impact; preserve charge trace across frames; NPCCharge alone resolves phase + duration |
| BurrowMole | base | Scratch | Scratch | 500.0 | - | 1 | - | 500.0 | Block | - | OK | MobData.luau:1683 | 04_timing_runtime.lua:2343 | Telegraph; clip alias resolved |
| BurrowMole | base | Burrow | Burrow | 800.0 | - | 1 | 4.5 | 2000.0 | Block | - | OK | MobData.luau:1702 | 04_timing_runtime.lua:1997 | Telegraph + matching AoE: one server zone in either order |
| ForestBear | base | Swipe | Swipe | 700.0 | - | 1 | - | 700.0 | Block | - | OK | MobData.luau:1104 | 04_timing_runtime.lua:2343 | Telegraph; clip alias resolved |
| ForestBear | base | RearSlam | RearSlam | 1100.0 | - | 1 | - | 1100.0 | Block | - | OK | MobData.luau:1122 | 04_timing_runtime.lua:2343 | Telegraph; clip alias resolved |
| ForestStag | base | Kick | Kick | 600.0 | - | 1 | - | 600.0 | Block | - | OK | MobData.luau:2165 | 04_timing_runtime.lua:2343 | Telegraph; clip alias resolved |
| ForestStag | base | AntlerToss | AntlerToss | 1000 | - | 1 | - | 1000 | Block | - | OK | MobData.luau:2185 | 04_timing_runtime.lua:2343 | Telegraph; clip alias resolved |
| ForestStag | base | AntlerCharge | AntlerCharge | 900.0 | - | 1 | - | 900.0 | Block | - | FIXED | MobData.luau:2203 | 04_timing_runtime.lua:2388 | Moving TTC; queue time is a close-range probe, not fixed impact; preserve charge trace across frames; NPCCharge alone resolves phase + duration |
| Mossback | base | BranchSweep | BranchSweep | 1000 | - | 1 | - | 1000 | Block | - | OK | MobData.luau:2087 | 04_timing_runtime.lua:2343 | Telegraph; clip alias resolved |
| Mossback | base | RootSlam | RootSlam | 1300.0 | - | 1 | 11 | 1300.0 | Block | - | OK | MobData.luau:2105 | 04_timing_runtime.lua:2343 | Telegraph + matching AoE: one server zone in either order |
| LittleNepent | base | VineWhip | VineWhip | 650.0 | - | 1 | - | 650.0 | Block | - | OK | MobData.luau:945 | 04_timing_runtime.lua:2343 | Telegraph; clip alias resolved |
| LittleNepent | base | FeintVineWhip | VineWhip | 650.0 | - | 0 | - | - | - | - | OK | MobData.luau:963 | 04_timing_runtime.lua:1835 | Skip feint of VineWhip |
| LittleNepent | base | AcidSpit | AcidSpit | 1000 | - | 1 | 5 | 1000 | Block | - | OK | MobData.luau:968 | 04_timing_runtime.lua:2343 | Telegraph + matching AoE: one server zone in either order |
| LakeToad | base | TongueLash | TongueLash | 800.0 | - | 1 | - | 800.0 | Block | - | OK | MobData.luau:1430 | 04_timing_runtime.lua:2343 | Telegraph; clip alias resolved |
| LakeToad | base | Hop | Hop | 700.0 | - | 1 | 4 | 1200.0 | Block | - | OK | MobData.luau:1449 | 04_timing_runtime.lua:1997 | Telegraph + matching AoE: one server zone in either order |
| ShellbackCrab | base | Pinch | Pinch | 650.0 | - | 2 | - | 650.0;950.0 | Block;Block | Block;Dodge | OK | MobData.luau:1607 | 04_timing_runtime.lua:2322 | Consecutive deadlines per MobClient:5989-5996; mock sequence without server feedback |
| ShellbackCrab | base | ClawSlam | ClawSlam | 1000 | - | 1 | - | 1000 | Block | - | OK | MobData.luau:1629 | 04_timing_runtime.lua:2343 | Telegraph; clip alias resolved |
| KoboldHound | base | Bite | Bite | 500.0 | 100.0 | 1 | - | 600.0 | Block | - | OK | MobData.luau:2255 | 04_timing_runtime.lua:2343 | Telegraph; clip alias resolved |
| KoboldHound | base | Pounce | Pounce | 700.0 | - | 1 | 4 | 1150.0 | Block | - | OK | MobData.luau:2274 | 04_timing_runtime.lua:1997 | Telegraph + matching AoE: one server zone in either order |
| KoboldHound | base | Maul | Maul | 900.0 | - | 2 | - | 900.0;1200.0 | Block;Block | Block;Dodge | OK | MobData.luau:2294 | 04_timing_runtime.lua:2322 | Consecutive deadlines per MobClient:5989-5996; mock sequence without server feedback |
| RuinKoboldTrooper | base | DoubleSlash | DoubleSlash | 800.0 | - | 2 | - | 800.0;1100.0 | Block;Block | Block;Dodge | OK | MobData.luau:2616 | 04_timing_runtime.lua:2322 | Consecutive deadlines per MobClient:5989-5996; mock sequence without server feedback |
| RuinKoboldTrooper | base | Cleave | Cleave | 1200.0 | 150.0 | 1 | - | 1350.0 | Block | - | OK | MobData.luau:2636 | 04_timing_runtime.lua:2343 | Telegraph; clip alias resolved |
| MountainRam | base | Headbutt | Headbutt | 700.0 | - | 1 | - | 700.0 | Block | - | OK | MobData.luau:2418 | 04_timing_runtime.lua:2343 | Telegraph; clip alias resolved |
| MountainRam | base | RamCharge | RamCharge | 1000 | - | 1 | - | 1000.0 | Block | - | FIXED | MobData.luau:2438 | 04_timing_runtime.lua:2388 | Moving TTC; queue time is a close-range probe, not fixed impact; preserve charge trace across frames; NPCCharge alone resolves phase + duration |
| CragLizard | base | Lunge | Lunge | 700.0 | - | 1 | - | 700.0 | Block | - | OK | MobData.luau:2348 | 04_timing_runtime.lua:2343 | Telegraph; clip alias resolved |
| CragLizard | base | TailSpin | TailSpin | 900.0 | - | 1 | 9 | 900.0 | Block | - | OK | MobData.luau:2366 | 04_timing_runtime.lua:2343 | Telegraph + matching AoE: one server zone in either order |
| RuinKoboldSentinel | base | HalberdSweep | Sweep | 800.0 | - | 1 | - | 800.0 | Block | - | OK | MobData.luau:2706 | 04_timing_runtime.lua:2343 | Telegraph; clip alias resolved |
| RuinKoboldSentinel | base | HalberdBacksweep | Backsweep | 800.0 | - | 1 | - | 800.0 | Block | - | OK | MobData.luau:2723 | 04_timing_runtime.lua:2343 | Telegraph; clip alias resolved |
| DireWolf | base | Bite | Bite | 550.0 | - | 2 | - | 550.0;850.0 | Block;Block | Block;Dodge | OK | MobData.luau:445 | 04_timing_runtime.lua:2322 | Consecutive deadlines per MobClient:5989-5996; mock sequence without server feedback |
| DireWolf | base | FeintBite | Bite | 550.0 | - | 0 | - | - | - | - | OK | MobData.luau:465 | 04_timing_runtime.lua:1835 | Skip feint of Bite |
| DireWolf | base | Pounce | Pounce | 550.0 | - | 1 | 5 | 1000.0 | Block | - | OK | MobData.luau:470 | 04_timing_runtime.lua:1997 | Telegraph + matching AoE: one server zone in either order |
| DireWolf | base | Howl | Howl | 800.0 | - | 1 | 9 | 800.0 | Block | - | OK | MobData.luau:490 | 04_timing_runtime.lua:2343 | Telegraph + matching AoE: one server zone in either order |
| BladeWolf | base | Slash | Slash | 800.0 | 100.0 | 2 | - | 900.0;1350.0 | Block;Block | Block;Dodge | OK | MobData.luau:353 | 04_timing_runtime.lua:2322 | Consecutive deadlines per MobClient:5989-5996; mock sequence without server feedback |
| BladeWolf | base | Spin | Spin | 900.0 | - | 1 | 6.5 | 900.0 | Block | - | OK | MobData.luau:374 | 04_timing_runtime.lua:2343 | Telegraph + matching AoE: one server zone in either order |
| BladeWolf | base | LeapSlash | LeapSlash | 700.0 | - | 1 | 4.5 | 1250.0 | Block | - | OK | MobData.luau:391 | 04_timing_runtime.lua:1997 | Telegraph + matching AoE: one server zone in either order |
| GrizzlyBear | base | Swipe | Swipe | 800.0 | - | 2 | - | 800.0;1100.0 | Block;Block | Block;Dodge | OK | MobData.luau:1180 | 04_timing_runtime.lua:2322 | Consecutive deadlines per MobClient:5989-5996; mock sequence without server feedback |
| GrizzlyBear | base | RearSlam | RearSlam | 1200.0 | - | 1 | - | 1200.0 | Block | - | OK | MobData.luau:1200 | 04_timing_runtime.lua:2343 | Telegraph; clip alias resolved |
| GrizzlyBear | base | BluffCharge | BluffCharge | 900.0 | - | 1 | - | 900.0 | Block | - | FIXED | MobData.luau:1220 | 04_timing_runtime.lua:2388 | Moving TTC; queue time is a close-range probe, not fixed impact; preserve charge trace across frames; NPCCharge alone resolves phase + duration |
| GrizzlyBear | base | FeintBluffCharge | BluffCharge | 900.0 | - | 0 | - | - | - | - | OK | MobData.luau:1239 | 04_timing_runtime.lua:1835 | Skip feint of BluffCharge |
| BearCub | base | Swipe | Swipe | 700.0 | - | 1 | - | 700.0 | Block | - | OK | MobData.luau:1276 | 04_timing_runtime.lua:2343 | Telegraph; clip alias resolved |
| BearCub | base | RearSlam | RearSlam | 1100.0 | - | 1 | - | 1100.0 | Block | - | OK | MobData.luau:1294 | 04_timing_runtime.lua:2343 | Telegraph; clip alias resolved |
| MotherBear | base | Swipe | Swipe | 700.0 | - | 1 | - | 700.0 | Block | - | OK | MobData.luau:1353 | 04_timing_runtime.lua:2343 | Telegraph; clip alias resolved |
| MotherBear | base | RearSlam | RearSlam | 1100.0 | - | 1 | - | 1100.0 | Block | - | OK | MobData.luau:1371 | 04_timing_runtime.lua:2343 | Telegraph; clip alias resolved |
| LittleNepentFlowering | base | VineWhip | VineWhip | 650.0 | - | 1 | - | 650.0 | Block | - | OK | MobData.luau:1017 | 04_timing_runtime.lua:2343 | Telegraph; clip alias resolved |
| LittleNepentFlowering | base | FeintVineWhip | VineWhip | 650.0 | - | 0 | - | - | - | - | OK | MobData.luau:1035 | 04_timing_runtime.lua:1835 | Skip feint of VineWhip |
| LittleNepentFlowering | base | AcidSpit | AcidSpit | 1000 | - | 1 | 5 | 1000 | Block | - | OK | MobData.luau:1040 | 04_timing_runtime.lua:2343 | Telegraph + matching AoE: one server zone in either order |
| BloatedToad | base | TongueLash | TongueLash | 800.0 | - | 1 | - | 800.0 | Block | - | OK | MobData.luau:1514 | 04_timing_runtime.lua:2343 | Telegraph; clip alias resolved |
| BloatedToad | base | PoisonSpit | PoisonSpit | 1000 | - | 1 | 5 | 1000 | Block | - | OK | MobData.luau:1533 | 04_timing_runtime.lua:2343 | Telegraph + matching AoE: one server zone in either order |
| BloatedToad | base | Hop | Hop | 700.0 | - | 1 | 5 | 1200.0 | Block | - | OK | MobData.luau:1554 | 04_timing_runtime.lua:1997 | Telegraph + matching AoE: one server zone in either order |
| TruffleMole | base | Scratch | Scratch | 500.0 | - | 1 | - | 500.0 | Block | - | OK | MobData.luau:1752 | 04_timing_runtime.lua:2343 | Telegraph; clip alias resolved |
| GiantTruffleMole | base | Scratch | Scratch | 600.0 | - | 1 | - | 600.0 | Block | - | OK | MobData.luau:1820 | 04_timing_runtime.lua:2343 | Telegraph; clip alias resolved |
| GiantTruffleMole | base | Burrow | Burrow | 800.0 | - | 1 | 9 | 2000.0 | Block | - | OK | MobData.luau:1839 | 04_timing_runtime.lua:1997 | Telegraph + matching AoE: one server zone in either order |

RagoutRabbit: no moves (MobData.luau:671–696). See moves.csv for clip sources, speed, range, duration and width.
