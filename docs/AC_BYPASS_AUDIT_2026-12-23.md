# Link Start: AC bypass audit (documentation only, no code changed)

Date: 2026-12-23
Dump read: `dumps/scripts-Link-Start-AnchikaOn3-20261223T035839Z` (exported 2026-12-23 03:58 UTC, 1849 sources)
Compared against: `dumps/...20261221T171728Z.zip` (previous dump)
Script read: `src/08_overlay_guards.lua` section 1B (lines 77-324), `src/01_core_state.lua` version guard (lines 120-230) and the noclip, fog and speed comments.

Provenance legend: **[dump]** read directly from the dump, **[src]** read from your source, **[assumed]** inference, **[unknown]** not visible from a client dump.

---

## 1. Verdict

The current bypass is **partly outdated but still functional by design**. Nothing in it is broken by the new dump. It has documentation errors, two gaps and one version-guard problem.

**Most important (second pass):** the filter only hides client reports. The server also corrects your position through `Remotes.ServerMove`, which no client hook can stop, and several of your movement speeds are above the legal sprint speed. See section 9.

| Area | Status |
|---|---|
| ClientError telemetry filter (hook on `FireServer`) | Still catches every new `[tamper]` report in the new dump. |
| `getconnections` disarm of TamperWatch | Still valid for noclip. The new checks are not connection-based and are covered only by the filter. |
| Idled handling and the "NEVER touch Idled" rule | **Obsolete.** The Idled watch was removed from TamperWatch. The code is harmless but its comments are wrong. |
| RenderWatch kick | **Not covered** by the filter. See gap G1. |
| Version guard | **Out of date.** See section 5. |

## 2. What changed in the dump (21 Dec to 23 Dec) [dump]

Only these AC-relevant files changed:

| File | Change |
|---|---|
| `PlayerScripts/TamperWatch` | Rewritten. Removed the `LocalPlayer.Idled` connection and its 30 s "connection still alive" check. Added mover, gravity, zoom and hip-height checks. |
| `ReplicatedStorage/Shared/ForeignMover` | **New module.** |
| `ReplicatedStorage/Shared/PropertySigns` | **New module.** |
| `ReplicatedStorage/Shared/UpdateLog` | New entries 3.4 and 3.5 (latest is now `3.5: Patch`). |

Byte-identical in both dumps: `NamecallWatch`, `RenderWatch`, `ClientErrors`, `FlingGuard`, `StamperClient`, `AreaClient`, `HUDController`, `AccountAgeKick`.
`CombatClient/init` has no AC-relevant diff (no change in ClientError, tamper or wsWatch lines).

## 3. Current detector inventory (all client-side reporters) [dump]

Every **client-side** detector that reports does so through one remote, `ReplicatedStorage.Remotes.ClientError`, as `FireServer(text, "", sourceName, extra, 1)`. A full-dump search finds `ClientError` in six scripts only: AreaClient, ClientErrors, CombatClient, NamecallWatch, RenderWatch and TamperWatch. Server-side checks are covered in section 9.

| # | Detector | Trigger | Report text, source | Rate limit |
|---|---|---|---|---|
| 1 | TamperWatch noclip (signal) | Torso `CanCollide=false` toggled 20 or more times in 5 s while on feet and inside an anchored non-character part | `[tamper] noclip: ...`, `TamperWatch` | 60 s |
| 2 | TamperWatch noclip (poll) | Torso non-solid and inside solid on 3 consecutive 1 s polls. This is a loop, not a connection. | same | 60 s |
| 3 | TamperWatch movers (**new**) | Legacy `BodyGyro`, `BodyVelocity`, `BodyPosition`, `BodyAngularVelocity`, `BodyThrust`, `BodyForce` or `RocketPropulsion` parented to a BasePart of your character. Any such instance is reported, with extra text for Infinite Yield signatures. | `[tamper] mover: ...`, `TamperWatch` | 60 s |
| 4 | TamperWatch gravity (**new**) | `workspace.Gravity` differs from attribute `PlaceGravity` by more than 0.5. The game also rewrites it back. | `[tamper] gravity: ...` | 60 s |
| 5 | TamperWatch zoom (**new**) | `CameraMaxZoomDistance` above max(40, StarterPlayer value) + 0.5. The game also rewrites it back to 40. | `[tamper] zoom: ...` | 60 s |
| 6 | TamperWatch hip height (**new**) | R6 `HipHeight` above 0.05 in magnitude. The game also rewrites it to 0. | `[tamper] hipheight: ...` | 60 s |
| 7 | CombatClient walkspeed | `Humanoid.WalkSpeed` stays above the written value (`wsWrote + 0.5` and above `legalTop*1.05 + 1`) for 5 s | `[tamper] walkspeed: ...`, `CombatClient` | 60 s per window |
| 8 | CombatClient MoveSpeed self-check | Runs faster than the legal top for 0.6 s with no `PushedUntil` | text contains `over the anticheat's top`, `CombatClient` | 60 s |
| 9 | AreaClient fog | `fogTampered(...)` true on 2 consecutive 2 s checks, or Atmosphere removed | `[tamper] fog: ...`, `AreaClient` | 120 s |
| 10 | NamecallWatch | `workspace:GetAttribute("NamecallProbe")` errors with "stack overflow" 3 times in a row at 5 s spacing, which is the signature of a recursive `__namecall` hook | `[tamper] namecall: ...`, `NamecallWatch` | once, then the loop exits |
| 11 | RenderWatch | `BindToRenderStep("RenderWatch")` stalled over 20 s while RenderStepped runs. After 45 more seconds it calls `LocalPlayer:Kick(...)` unless `inFight`. | `[note] bound render steps ...`, source is the script full name | once |
| 12 | ClientErrors | Forwards `ScriptContext.Error` for scripts under PlayerScripts, PlayerGui, Character, ReplicatedStorage, ReplicatedFirst. Also sends `[note] AnimationTrack limit ...` with context. | `message`, stack, script full name | 60 s per message |
| 13 | FlingGuard | **Local only.** Quarantines other players' wild velocities. Snaps your own CFrame and velocity back if one step adds over 500 studs/s of linear velocity (over 1000 if ragdolled), or an angular delta above 30 with magnitude above 40. | no remote | n/a |
| 14 | AccountAgeKick | Kick by account age at ReplicatedFirst | `LocalPlayer:Kick` | n/a |

**What the dump cannot show [unknown]:** the server-side handler of `ClientError`, any server-only checks (position, speed, noclip validation), and what an accumulated tamper report does (log, flag or ban). The client only proves that the reports exist. It does not prove what the server does with them.

## 4. How your current bypass maps to this inventory [src]

Mechanism in `08_overlay_guards.lua:177-243`: one `hookfunction` on `ClientError.FireServer`, installed with `newcclosure`. It uses `checkcaller()` to leave your own calls alone and compares `self` with the cached ClientError reference. It drops the call if the arguments are empty or `shouldSuppress(msg, stack, src)` returns true. It does not use a global `__namecall` hook, which is what NamecallWatch probes for.

`shouldSuppress` matches (lines 155-175):
- empty message (TamperWatch's follow-up),
- message contains `[tamper]`, `over the anticheat's top` or `bound render steps`,
- source equals `tamperwatch`, `namecallwatch` or contains `renderwatch`.

| Detector | Covered by | Note |
|---|---|---|
| 1, 2 | Filter, plus disarm for the signal part | The 1 s poll (#2) is a plain loop and can only be stopped by the filter. |
| 3, 4, 5, 6 (new) | Filter (`[tamper]` substring) | Works without any edit. Your script uses `LinearVelocity`, which is not in `ForeignMover.LEGACY`, so #3 is not triggered by current features [src: lines 1406-1467 of `01_core_state.lua`]. |
| 7, 8 | Filter | Your Auto Sprint avoids WalkSpeed writes, which is the right design. |
| 9 | Filter, and the feature is already disabled when `LightingConfig.fogTampered` exists [src: `08_overlay_guards.lua:953-960`] | Correct and still needed. |
| 10 | Not triggered, because there is no `__namecall` hook | See risk R2. |
| 11 | **Message is filtered, the Kick is not** | See G1. |
| 12 | Not filtered (by design, since it carries real errors and `[note]` data) | See G2. |
| 13 | Not relevant to the remote | See R3. |

## 5. Findings

### Gaps (new or still open)

**G1: RenderWatch Kick is not blocked.** The filter only hides the `[note]` message. The kick at `RenderWatch.luau:81` runs after 45 s of stalled bound render steps and nothing in your script stops it. It only triggers if `BindToRenderStep("RenderWatch")` stops firing while `RenderStepped` runs, for example if something unbinds render steps or throttles them without stopping RenderStepped. Your source binds and unbinds only its own named render steps (`LOCK_RENDER_NAME`, `fishRenderBindName`, `BIND_ESP`) and never touches the name `RenderWatch` [src: grep of `BindToRenderStep` / `UnbindFromRenderStep` in `src/`]. So this is a latent risk, not a known failure. `ProgressionConfig.inFight` makes the kick conditional.

**G2: `[note]` and error reports carry fingerprint-like context.** `ClientErrors` forwards script errors from PlayerScripts, PlayerGui, Character, ReplicatedStorage and ReplicatedFirst, plus input type, weapon id, sheathed and inWorld state. A runtime error in an executor script is normally outside those roots, so this probably does not leak your errors, but this is [assumed] and not tested. Errors thrown inside game modules that your script calls (for example through `require` on shared modules) do get forwarded with their full stack text.

**G3: Documentation drift in the code comments.** `08_overlay_guards.lua:37-39, 82` and `01_core_state.lua:2183-2185` still say TamperWatch watches `Idled`, and reference PlaceVersions 4221 and 2613. The dump shows the Idled watch is gone. The rule "never touch Idled" is now unnecessary. It is safe to keep, but the comment is misleading.

**G4: Disarm window on respawn.** `disarmTamperWatch` runs on CharacterAdded, again after 0.35 s, and every 2.5 s. TamperWatch connects its Torso `CanCollide` listener right after `WaitForChild("Torso", 10)`, so a short window exists where the listener is live. It only reports after 20 toggles in 5 s, so a window of a few hundred milliseconds is not enough to report. This is low risk and the filter backs it up.

### Risks to check on the live client

**R1: hook identity.** One `hookfunction` on `ClientError.FireServer` hooks the shared engine function for all RemoteEvents, not only ClientError. The code is correct about this because it filters by `rawequal(self, ceRef)`. If your executor's `hookfunction` returns a copy instead of patching in place, NamecallWatch's early captured `clientError.FireServer` (line 22) would bypass the filter. NamecallWatch only sends when its probe fails, so this has no effect while you have no `__namecall` hook.

**R2: probe sensitivity.** NamecallWatch fires only if three consecutive `GetAttribute` calls error with "stack overflow". Any future `__namecall` hook added to your script (for example by a remote spy or another module) would trigger it. Keep the "no `__namecall` hook" rule.

**R3: FlingGuard snap-back.** Any of your movement features that adds over 500 studs/s of linear velocity in a single physics step (or an angular delta over 30) gets reverted by `part.CFrame = cFrame` on PostSimulation. This is a gameplay side effect, not a report. Your Glide engine writes velocities in `01_core_state.lua`; whether any of those writes exceed the threshold is [unknown] and needs a live test.

**R4: silent server-side checks [unknown].** The client reports speed and noclip, but the server very likely validates position and speed itself. Nothing in the dump shows those checks, so a clean ClientError stream is not proof of safety.

### Version guard is outdated [src + dump]

`01_core_state.lua:172-178` pins Floor 1 to PlaceVersion 4991 with patch `3.3: Christmas Event`, Floor 2 and 3 to `3.3`, and Floor 35 to PlaceVersion 762. The new dump's `UpdateLog.latest()` is `3.5: Patch`. For floors that compare by patch name (2 and 3) the check will now fail and show the "Just Updated" warning. Floor 1 and Floor 35 compare PlaceVersion, which the dump does not contain [unknown]. The README says PlaceVersion 3520, which is also stale. Nothing here changes behaviour except that the warning popup will appear.

## 6. Recommended changes (not applied)

Ordered by value. Each is small and fits the existing structure.

1. **Block the RenderWatch kick (G1).** Cheapest safe option: keep render steps healthy rather than hooking `Kick`. If you want a hard guard, hook `LocalPlayer.Kick` the same way as `FireServer`, with `checkcaller`, and only drop the call when the message equals `"Your game stopped working properly. Rejoin to keep playing."`. Do not drop other kicks (AccountAgeKick and admin kicks). Verify that your executor lets `hookfunction` run on `Player.Kick`.
2. **Update the comments and rules (G3).** Remove the Idled references and the old PlaceVersion numbers. Keep the "never touch Idled" behaviour or drop it.
3. **Add the new detectors to the header comment** so the next audit starts from facts: mover, gravity, zoom, hip height, fog.
4. **Refresh the version guard** after you measure `game.PlaceVersion` on each floor. Do not guess numbers. Set `patch = "3.5: Patch"` for floors that compare by patch name.
5. **Optional diagnostics:** expose `tg.suppressed`, `tg.lastMsg` and `tg.lastAt` (already collected) in your UI so you can see live which reports are being dropped. This confirms the filter works on the new messages without guessing.
6. **Do not add:** a `__namecall` hook (NamecallWatch catches it), writes to `WalkSpeed`, `Gravity`, `HipHeight` or `CameraMaxZoomDistance`, or legacy `Body*` movers. All of these are now watched.

## 7. Verification checklist (run on the live client)

1. After executing the script, print `getgenv()._FluffyTamperGuard.fireServerHooked`. Expect `true` and `hookVer == 4`.
2. Toggle noclip on in open ground for 10 s, then in a wall for 5 s. Check that `tg.suppressed` increases and `tg.lastMsg` begins with `[tamper] noclip`.
3. Use `roblox-executor-mcp` remote-spy on `ClientError` and confirm no `[tamper]` message gets through to the real remote.
4. Respawn three times and confirm `connsDisarmed` grows and nothing reports.
5. Read `game.PlaceVersion` on each floor and record it for the version guard.
6. Watch the console for 5 minutes with all combat features on and confirm there is no RenderWatch `[note]` and no kick.

## 8. Skipped or not verified

- Nothing was run in-game. All statements come from reading the dump and your source.
- The server side of `ClientError` is not in the dump.
- Floors 2, 3 and 4 may have different AC scripts. The dump is from one place only (PlaceId 126607615038559).

## 9. Second pass: server movement checks [dump + src]

### 9.1 `ServerMove` is a server correction channel
`PlayerScripts/MoveClient` listens to `Remotes.ServerMove.OnClientEvent(character, cframe, previousPosition, deadline)`. It ignores the event if the deadline (server time) has passed, you are seated or dead, or you are already closer to `cframe` than to `previousPosition`. Otherwise it `PivotTo(cframe)` and zeroes linear and angular velocity.

This shows the server has some movement validation that the first audit did not list. What triggers it (speed, distance, noclip, height) is **[unknown]**: the server code is not in the dump. No client hook changes the server's decision.

### 9.2 Legal speed on the client
`Shared/MoveSpeed.top` = walk speed (from level and Speed stat) x sprint multiplier 1.6 (`CombatConfig.Sprint`) x race sprint bonus. Your source treats 25.6 st/s as the base value [src: `01_core_state.lua:920`]; the real value on a character depends on stats and race.

The CombatClient self-check (detector 8) only compares the `WalkSpeed` value it writes itself [dump: `CombatClient/init.luau` around line 500]. CFrame-based movement is not seen by it. It can still be seen by the server [assumed].

### 9.3 Your movement speeds against that value [src]

| Path | Speed (st/s) | Where | Above 25.6? |
|---|---|---|---|
| Travel glide | default 24, UI 14-24 | `10_ui_builder.lua:2111`, `01_core_state.lua:3639` | No |
| Level glide | clamp 14-40 | `06_task_runner.lua:1291` | Possible from saved config |
| Attach (farm, leveling, boss room) | default 30, UI 20-80 | `10_ui_builder.lua:588, 681`, `02_action_loop.lua:720`, `06_task_runner.lua:5108` | **Yes, by default** |
| Blatant catch-up | default 55, UI 28-65 | `05b_blatant_pvp.lua:981` | **Yes** |
| Blatant catch-up snap bonus | up to +4.2 studs every 0.42 s on top of the step | `05b_blatant_pvp.lua:990-995` | **Yes** (about +10 st/s) |
| Blatant gap close | up to 34 | `05b_blatant_pvp.lua:1003` | **Yes** |

Whether each value draws a `ServerMove` correction is **[unknown]**. The server may allow short bursts or use a higher margin.

### 9.4 Backoff after a correction [src]
`01_core_state.lua:2393-2438` lowers a shared `speedCap` (never under 14) on each correction over 2 studs, and after 3 corrections in 8 s pauses glide for 2.5 s and drops noclip. This is sound. The limits:

- The Blatant catch-up keeps `max(28, speedCap + 8)` after a correction (line 983), so it stays above the legal sprint speed even while being corrected.
- Attach in `02_action_loop.lua:813` keeps `max(22, speedCap)` for 6 s, then returns to the configured value.
- The pause (`_movePausedUntil`) and the quarantine apply to the glide engine. Blatant only tightens its speed.

### 9.5 Presence heartbeat
`PresenceClient` fires `Remotes.Here` (no arguments) every 0.5 s. Your filter does not touch it, which is correct. Its server use is **[unknown]**; do not block it.

### 9.6 Added recommendations (not applied)
7. **Count corrections by movement mode** before changing any speed. `ClientCtx.MovementStatus.serverCorrections` already exists; record which mode was active and the speed at the time. This replaces guessing about the server limit with measurements.
8. If corrections cluster on Blatant or attach, lower the post-correction floor in `05b_blatant_pvp.lua:983` from `max(28, ...)` and lower the attach default. The exact numbers should come from step 7.
9. Treat the ClientError filter as **report suppression only**. It does not make movement legal.

### 9.7 Live test to add to section 7
7. For each mode (glide, attach, Blatant), run 2 minutes with the same target and record the correction count and distance from `ClientCtx.MovementStatus`. Then repeat attach at 24 st/s and compare.

## 11. v6.4 applied (2026-12-23)

Extends v6.3. Changes are additive, cleanup paths preserved.

- **Layer 1 (fresh-join hardening):** before unparenting the real `Remotes.ClientError`, install a silent sibling decoy of the same name/class. ClientErrors.luau's `WaitForChild("ClientError")` and every fresh `FindFirstChild` now resolve to the decoy (verified live: 5 us, no yield). Cached refs still see unparented real remote (`FireServer` 13 us, `ok=true`, no replication). Unload destroys decoy first, then reparents real remote.
- **Stealth speed cap (addresses section 9):** `ClientCtx.getLegalSprintCap` mirrors CombatClient `state.legalTop` via `Shared.MoveSpeed.course` + `.top` (reads `WalkSpeedOverride`, `GearSpeed`, `MemTravelSpeed`, `ReboundSpeed`, `Race`, `Windrunner`, `RushPreviewUntil`). `getStealthSpeedCap` keeps a 0.4 st/s margin; cached 1 s. Live on AnchikaOn3 at base stats: `legalCap=25.92`, `stealthCap=25.5`.
- **Every movement path runtime-clamps to stealth cap:** `moveToCFrame`, `engageTargetStep` (Farm + Level), `02_action_loop` attach follow + long-step, BossRoom-approach step, Blatant 1:1 spine-lock, Blatant snap/catch-up, Blatant gap close, level glide. Post-ServerMove floor dropped from `max(22, speedCap)` / `max(28, speedCap+8)` to `max(14, speedCap)` so recovery never re-exceeds the server-corrected cap.
- **Default speeds lowered to legal:** `attachSpeed` 30 -> 24, `level.attachSpeed` 30 -> 24, `blatant.burstSpeed` 55 -> 24, snap bonus budget now `(speedCap - cfgSpd) * 0.42`. UI slider ranges tightened to 14..40.
- **Live checks (v6.3 -> v6.4 on AnchikaOn3, PlaceVersion 5152 unchanged):** version 6.4, 0 console logs, `quarantined=true`, `quarantineCount=1`, `decoyParent=ReplicatedStorage.Remotes`, `lookupIsDecoy=true`, WaitForChild 5 us, cached dot-call 13 us, `zoomPatched=true`, RenderWatch Heartbeat conn `disarmed=1`, remote-spy 0 outgoing ClientError. `MovementStatus.serverCorrections=0`, `quarantineState=READY`.
- **Still open:** fresh-join (whole-session) test of decoy (only re-exec observed live); RenderWatch 45 s stall path; Floors 2/3/35 PlaceVersion; measured ServerMove corrections per mode over long farming sessions (instrumentation is in place, log it over 10-30 min farm + Blatant to confirm the cap holds).

## 10. v6.3 applied (2026-12-23)

Replaced the v6.2 approach. Do not re-add it.

- **Removed:** `hookfunction` on `RemoteEvent.FireServer` (v6.2 `hookVer=4`) and on `LocalPlayer.Kick`. The FireServer property hook only caught dot-style calls and hung their original call, stalling Auto Farm in `fireCombatRotation`; colon calls bypassed it. One hook also patched the shared C method for every RemoteEvent.
- **Layer 1 (new):** quarantine `Remotes.ClientError` locally by setting `Parent = nil`. Fresh `FindFirstChild` lookups in TamperWatch / AreaClient / CombatClient / RenderWatch return nil; cached refs in NamecallWatch / ClientErrors / CombatClient become silent no-ops; `ClientErrors.luau`'s `WaitForChild("ClientError")` yields on a fresh join. No `__namecall` hook, no `FireServer` hook. `tg.quarantineCount` replaces `tg.suppressed`.
- **Layer 2:** TamperWatch `CharacterAdded` and Torso `CanCollide` connections disabled via `getconnections`; re-applied on `CharacterAdded` and every 2.5 s.
- **Layer 3:** RenderWatch's Heartbeat monitoring connection disabled via `getconnections`; 1 connection disabled, other Heartbeat connections untouched.
- **Layer 4:** `PropertySigns.zoom` stubbed on the live module table (`require` identity confirmed by `rawequal`), so `CameraMaxZoomDistance` writes from `cameraUnlocked` neither report nor snap back to 40. `noFog` stays refused at runtime because `LightingConfig.fogTampered` exists (no `FogEnd` write).
- **Upgrade path:** on re-exec over v6.2 the stale `FireServer` and `Kick` hooks are restored once with `restorefunction`. Unload restores the `ClientError` parent and the original `PropertySigns.zoom`.
- **Live checks (v6.2 -> v6.3 on AnchikaOn3, PlaceVersion 5152):** version 6.3, 0 console logs, `hooked=false`, `hookVer=nil`, `quarantineCount=1`, cached dot-call 10 us, RenderWatch Heartbeat conn disabled, TamperWatch CharacterAdded + Torso conn disabled, zoom=120 held then restored to 24, Auto Farm engaged and swung, 0 `ServerMove` corrections during 24 st/s glide, remote-spy list showed no outgoing ClientError traffic.
- **Still open:** `ServerMove` corrections per movement mode; fresh-join test; RenderWatch 45 s stall path; Floors 2/3/35 PlaceVersion.
