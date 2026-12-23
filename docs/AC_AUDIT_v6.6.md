# Link Start — AC audit & vulnerability notes (v6.6)

Date: 2026-12-23. Live PlaceVersion 5152, patch "3.5: Patch". Dump: `dumps/scripts-Link-Start-AnchikaOn3-20261223T035839Z` (1849 sources).

## Coverage matrix

| # | Detector / kick path | Source | Reports via | v6.6 handling |
|---|---|---|---|---|
| 1 | TamperWatch noclip (signal, 20 toggles in 5 s on feet in solid) | `PlayerScripts/TamperWatch` | `Remotes.ClientError` | ClientError decoy (Layer 1) + CanCollide listener disarm (Layer 2) |
| 2 | TamperWatch noclip (poll, 3 consecutive 1 s hits inside solid) | same | `Remotes.ClientError` | ClientError decoy (poll loop stays, FireServer → decoy) |
| 3 | TamperWatch movers (legacy Body* / RocketPropulsion) | same | `Remotes.ClientError` | ClientError decoy; hub uses `LinearVelocity`, not triggered |
| 4 | TamperWatch gravity (workspace.Gravity vs PlaceGravity ±0.5) | same | `Remotes.ClientError` | ClientError decoy; hub never writes `Gravity` |
| 5 | TamperWatch zoom (CameraMaxZoomDistance over max(40, StarterPlayer)+0.5) | same | `Remotes.ClientError` | ClientError decoy + `Shared.PropertySigns.zoom` stub (Layer 4) |
| 6 | TamperWatch hip height (R6 HipHeight magnitude > 0.05) | same | `Remotes.ClientError` | ClientError decoy; hub never writes `HipHeight` |
| 7 | CombatClient walkspeed (above wsWrote + 0.5 and legalTop * 1.05 + 1 for 5 s) | `PlayerScripts/CombatClient` | `Remotes.ClientError` | ClientError decoy; auto-sprint never writes `WalkSpeed` |
| 8 | CombatClient MoveSpeed self-check (above legalTop for 0.6 s without PushedUntil) | same | `Remotes.ClientError` | ClientError decoy + `getStealthSpeedCap` keeps every movement path under `legalTop` |
| 9 | AreaClient fog (`fogTampered` true on 2x 2 s checks or removed Atmosphere) | `PlayerScripts/AreaClient` | `Remotes.ClientError` | ClientError decoy; `noFog` refuses writes while `LightingConfig.fogTampered` exists |
| 10 | NamecallWatch (recursive `__namecall` hook probe via `workspace:GetAttribute("NamecallProbe")`) | `PlayerScripts/NamecallWatch` | `Remotes.ClientError` | Not triggered (no `__namecall` hook); ClientError decoy as backstop |
| 11 | RenderWatch (BindToRenderStep("RenderWatch") stall > 20 s → note; > 45 s → kick) | `PlayerScripts/RenderWatch` | `Remotes.ClientError` + `LocalPlayer:Kick` | Heartbeat monitoring connection disabled via `getconnections` (Layer 3); note and kick never run |
| 12 | ClientErrors forwarder (ScriptContext.Error + LogService.MessageOut "AnimationTrack limit") | `PlayerScripts/ClientErrors` | `Remotes.ClientError` | ClientError decoy. ScriptContext.Error only forwards errors from PlayerScripts / PlayerGui / Character / ReplicatedStorage / ReplicatedFirst — executor scripts are outside those roots |
| 13 | FlingGuard (local CFrame snapback on own velocity Δ > 500 st/s or angular Δ > 30 at mag > 40) | `PlayerScripts/FlingGuard` | **local only, no remote** | Not disarmed; mitigated by `getStealthSpeedCap` keeping every movement path far below 500 st/s |
| 14 | AccountAgeKick (`LocalPlayer:Kick(AccountAgeKick)` on attribute change) | `ReplicatedFirst.AccountAgeKick` | `LocalPlayer:Kick` | **NEW v6.6**: `AttributeChangedSignal("AccountAgeKick")` connection disabled via `getconnections`, filtered by script name "AccountAgeKick"; re-applied every 5 s |
| 15 | GiveCol / GiveItem (honeypot RemoteEvents, zero legitimate client callers in dump) | `ReplicatedStorage.Remotes` | server-side on `FireServer` | Section 1D (v6.5): silent sibling decoys installed, real remotes unparented |

## Audit method

* **Pattern sweeps on every client script** (`PlayerScripts`, `PlayerGui`, `ReplicatedStorage`, `ReplicatedFirst`, `StarterPlayer`) for every known report pattern: `LocalPlayer:Kick`, `ClientError`, `FireServer`, `AnalyticsReport`, `NamecallProbe`, `DevHidden`, `HideBody`, `ScriptContext.Error`, `LogService.MessageOut`, `GetAttributeChangedSignal`, `script:Destroy`, `BreakJoints`, `Humanoid.Health = 0`. Also anti-executor probes: `getgenv`, `getrenv`, `getfenv`, `getreg`, `identifyexecutor`, `getupvalue`, `setupvalue`, `loadstring`, `debug.info`, `debug.getupvalues`, `script_key`.
* **Result:** no detector beyond #1-15 exists in the current client dump. **Zero** anti-executor / VM-detect / executor-globals probes in any client script.

## What v6.6 does NOT handle (by design)

* **`PlayerScripts/AnalyticsClient.AnalyticsReport`** — pure business telemetry: device type, gamepad class, input mode (once at start) + perf (fps, total memory MB, per-area fps, hitches, worst frame ms, every 300 s). Not a tamper channel. Memory MB can differ with an executor loaded (fingerprint-ish, low severity). Left untouched to avoid breaking legitimate analytics flow.
* **FlingGuard** — local-only CFrame snapback, not a report. v6.6 keeps every movement path under 500 st/s so it never triggers.
* **Server-side `ServerMove`** — fundamentally cannot be bypassed from client. Mitigated by `getStealthSpeedCap` clamping every path to `max(MoveSpeed.course(ws, true), MoveSpeed.top(ws, GearSpeed+MemTravelSpeed+ReboundSpeed, Race, Windrunner|RushPreview))` − 0.4 st/s margin.

## Vulnerabilities / observations (client view only — server scripts not in dump)

### 1. Honeypot remotes with no legitimate callers
* `GiveCol`, `GiveItem` — classical flag bait. No client script fires either. Guaranteed server-side report on call.
* **Status:** handled by v6.5 Section 1D (decoy swap).

### 2. Unreferenced-by-client admin remotes
* `AdminCommand` — only caller: `ReplicatedStorage.AdminPanel` (admin UI). Non-admin invocation would be flagged.
* `AdminRequest` — same pattern (RemoteFunction).
* `GuildTierRequest/Event`, `GuildBaseRequest/Event`, `FrostRequest` — no client caller; probably server-sent only or feature gated.
* **Status:** **not touched** (admin calls legit for real admins). Hub never calls these.

### 3. ClientErrors forwarder boundary
* `ScriptContext.Error` forwards only errors from scripts under `LocalPlayer.PlayerScripts`, `LocalPlayer.PlayerGui`, `LocalPlayer.Character`, `ReplicatedStorage`, `ReplicatedFirst`. Executor-loaded scripts live outside these roots and do NOT trigger the forwarder when they error.
* A game-module error reached via `require` from executor code (e.g. `require(Shared.CombatConfig)` fails internally) **is** attributable to the game module and would be forwarded. ClientError decoy swallows it anyway.

### 4. PropertySigns singleton surface
* `Shared.PropertySigns.zoom` is the only client-side callable that reports camera zoom tampering. Stubbed on the live module table (require identity confirmed with `rawequal`) — any future caller gets a silent noop.
* Other `PropertySigns.*` keys (not `zoom`) are untouched.

### 5. No client-side VM / executor detection
* Zero references to `identifyexecutor`, `getgenv`, `getrenv`, `getfenv`, `getreg`, `loadstring`, `debug.getupvalues`, `debug.setupvalues`, `script_key`, SYN/SENTINEL markers. The game does not probe for executors from the client side.

### 6. Rate limits on reports (client-side)
* Detectors 1-9 all rate-limit at 60-120 s and only one report per window. Detector 10 fires once then exits. Detector 11 fires once. Detector 12 rate-limits per message text at 60 s, cap 20 queued.

## Instrumentation (post-v6.6)

| genv key | Field | Meaning |
|---|---|---|
| `_FluffyTamperGuard` | `mode` | `"ClientError remote quarantine"` |
| | `quarantineCount` | times the real ClientError was unparented (should be ≥ 1 after load) |
| | `ceRef.Parent` | should be `nil` (real remote unparented) |
| | `ceDecoy.Parent` | should be `ReplicatedStorage.Remotes` |
| | `zoomPatched` | `true` after `PropertySigns.zoom` stubbed |
| `_FluffyKickGuard` | `mode` | `"RenderWatch Heartbeat connection disarm"` |
| | `disarmed` | number of RenderWatch Heartbeat conns disabled (≥ 1) |
| `_FluffyHoneypotGuard` | `quarantineCount` | 2 after load (GiveCol + GiveItem) |
| | `quarantined[name].real.Parent` | `nil` for each honeypot |
| | `quarantined[name].decoy.Parent` | `ReplicatedStorage.Remotes` |
| `_FluffyAccountAgeGuard` | `mode` | `"AccountAgeKick AttributeChangedSignal disarm"` (NEW v6.6) |
| | `disarmed` | ≥ 1 after load |
| `ClientCtx.getStealthSpeedCap` | return value | legalTop − 0.4 st/s margin (base stats ≈ 25.5 st/s) |

## Verification checklist (live re-exec)

1. `getgenv().ClientCtx.Version == "6.6"`
2. `getgenv()._FluffyAccountAgeGuard.disarmed >= 1`
3. `getgenv()._FluffyTamperGuard.quarantined == true`
4. `getgenv()._FluffyHoneypotGuard.quarantineCount == 2`
5. `getgenv()._FluffyKickGuard.disarmed >= 1`
6. `ReplicatedStorage.Remotes.ClientError` resolves to `_FluffyTamperGuard.ceDecoy`
7. `ReplicatedStorage.Remotes.GiveCol/.GiveItem` resolve to honeypot decoys
8. `remote-spy` outgoing shows 0 ClientError traffic
9. Console: 0 script errors after full load
