# HANDOFF: linkstart rework

Updated 2026-12-23, version 6.3. Read `FEATURE_CHECKLIST.md` for the true status of each feature.

## Where it stands
- Snapshot of the pre-rework tree is commit `a452839` (branch `snapshot/pre-rework-2026-12-23`).
- v6.1 (earlier pass): hit-time learner `PE.Learn`, early feint, offline learner test.
- v6.2 (earlier pass): RenderWatch kick guard prototype, refreshed detector comments.
- v6.3 (this pass): removed the v6.2 `RemoteEvent.FireServer` and `LocalPlayer.Kick` property hooks; replaced with `Remotes.ClientError` quarantine (unparent), TamperWatch listener disarm, RenderWatch Heartbeat connection disarm, and a `PropertySigns.zoom` stub. Stale v6.2 hooks are restored once on upgrade.
- Only AC/guard areas and their docs have been touched. Most of the 31k lines have been inventoried, not rewritten.

## Verified live (PlaceVersion 5152, patch "3.5: Patch")
- v6.3 re-exec over live v6.2: version string 6.3, one owned GUI set (Obsidian, ObsidianOverlay, ClientGuideGui), console 0/0 logs.
- `_FluffyTamperGuard`: hooked=false, hookVer=nil, mode="ClientError remote quarantine", quarantineCount=1, cached ref unparented; dot-style call on that ref returns in ~10 us with no error.
- TamperWatch `CharacterAdded` + current Torso `CanCollide` connections disabled; new character after respawn has no TamperWatch Torso listener; HipHeight listener remains but only reaches the quarantined ClientError.
- `_FluffyKickGuard`: LocalPlayer.Kick restored, mode="RenderWatch Heartbeat connection disarm", RenderWatch Heartbeat connection disabled (1), other Heartbeat connections untouched, disarmed=1.
- `PropertySigns.zoom` stub: CameraMaxZoomDistance=120 stayed 120 across reads (no snap-back to 40), restored to 24 afterwards.
- Auto Farm: enabled on live client, engaged `Fighting -> Frenzy Boar`, swings fired, target HP dropped, 24 st/s glide had 0 ServerMove corrections.
- remote-spy list: no outgoing ClientError traffic observed.
- Retained parry log (584 rows): Frenzy Boar 285 parried / 2 hit / 1 blocked. Learner 288 accepted, 0 rejected.

## Not verified, in priority order
1. ServerMove corrections per movement mode (audit section 9.7). Attach (30 st/s default) and Blatant (55) are still above the 25.6 st/s legal sprint speed.
2. Fresh-session behavior of the ClientError quarantine (only the upgrade path v6.2 -> v6.3 was observed live); in particular game `ClientErrors.luau` calls `WaitForChild("ClientError")` and would yield when the remote is unparented at join.
3. RenderWatch kick path itself (needs a real 45 s render-step stall).
4. Boss parry quality (Illfang first) and earlyFeint comparison (other model's feature scope).
5. Version-guard entries for Floors 2, 3, 35 (PlaceVersion not measured).

## Next steps
1. Measure ServerMove corrections by movement mode; bring attach/Blatant defaults and post-correction floors to measured legal range.
2. Fresh-join test of ClientError quarantine.
3. Boss parry quality and earlyFeint A/B; then the remaining feature passes one module at a time.

## Rules
- Each change: bump version +0.1 in `src/01_core_state.lua`, run `powershell -ExecutionPolicy Bypass -File .\build.ps1`, commit `vX.Y: ...`, push `origin main`.
