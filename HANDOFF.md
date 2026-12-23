# HANDOFF: linkstart rework

Updated 2026-12-23, version 6.2. Read `FEATURE_CHECKLIST.md` for the true status of each feature.

## Where it stands
- Snapshot of the pre-rework tree is commit `a452839` (branch `snapshot/pre-rework-2026-12-23`).
- v6.1 (earlier pass): hit-time learner `PE.Learn`, early feint, offline learner test.
- v6.2 (this pass): RenderWatch kick guard (`08_overlay_guards.lua` section 1C), refreshed detector comments.
- Only these two areas have been touched. Most of the 31k lines have been inventoried, not rewritten.

## Verified live (PlaceVersion 5152, patch "3.5: Patch")
- `RenderWatch` source on the client matches the audit: kick after the render step stalls 20 s, then 45 s more, unless `ProgressionConfig.inFight`.
- v6.2 loads, version string reads 6.2, no console errors, one owned GUI set after re-exec.
- Retained parry log (584 rows): Frenzy Boar 285 parried / 2 hit / 1 blocked. Learner 288 accepted, 0 rejected.

## Not verified, in priority order
1. Boss parry quality (Illfang first). Needs a character that can enter the boss room. Measure parried / (parried + hit) per attack from `PE.logs` (`byMove` in `PE.exportLogsJSON`).
2. Whether `earlyFeint` helps or hurts: compare a run with `S.parry.earlyFeint = false` against one with it on, same mob.
3. The RenderWatch kick guard's drop path (needs a real stall).
4. `ServerMove` corrections per movement mode (audit section 9.7). Attach (30 st/s default) and Blatant (55) are above the 25.6 st/s legal sprint speed.
5. Version-guard entries for Floors 2, 3, 35 (PlaceVersion not measured).

## Next steps
1. Fight Illfang or a floor boss with auto-parry on; export the log; fix the worst attacks by `hitPct`.
2. Move to farm and boss farm, then life skills, quests, travel, ESP, utilities, UI, one module at a time. Each: read the module and its consumers, change, build, live-check, update the checklist.
3. Measure `ServerMove` corrections by mode before changing any speed.

## Rules
- Each change: bump version +0.1 in `src/01_core_state.lua`, run `powershell -ExecutionPolicy Bypass -File .\build.ps1`, commit `vX.Y: ...`, push `origin main`.
