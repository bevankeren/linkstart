-- ============================================================================
-- FLUFFY (LINK START) — 08 ANTI-DETECT GUARDS, CHARACTER ENHANCEMENTS & ESP
-- ============================================================================
do (function()
	local Players           = game:GetService("Players")
	local RunService        = game:GetService("RunService")
	local Workspace         = game:GetService("Workspace")
	local Lighting          = game:GetService("Lighting")
	local VirtualUser       = game:GetService("VirtualUser")
	local CollectionService = game:GetService("CollectionService")
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local UserInputService  = game:GetService("UserInputService")
	local TextService       = game:GetService("TextService")
	local CoreGui           = game:GetService("CoreGui")
	local LocalPlayer       = Players.LocalPlayer

	local S, LS             = ClientCtx.S, ClientCtx.LS
	local isAliveEpoch      = ClientCtx.isAliveEpoch
	local regConn           = ClientCtx.regConn
	local regCleanup        = ClientCtx.regCleanup
	local spawnLoop         = ClientCtx.spawnLoop
	local getChar           = ClientCtx.getChar
	local getHRP            = ClientCtx.getHRP
	local getHum            = ClientCtx.getHum
	local isLocalAlive      = ClientCtx.isLocalAlive
	local getMobCF          = ClientCtx.getMobCF
	local getMobHP          = ClientCtx.getMobHP
	local isMobAlive        = ClientCtx.isMobAlive
	local isBossModel       = ClientCtx.isBossModel
	local getMobDisplayName = ClientCtx.getMobDisplayName
	local getAllMobs         = ClientCtx.getAllMobs
	local isNoclipActive    = ClientCtx.isNoclipActive
	local cancelMove        = ClientCtx.cancelMove
	local notify            = ClientCtx.notify

	-- ========================================================================
	-- 1. SAFE ANTI-AFK (VirtualUser activity only. TamperWatch no longer watches Idled as of 3.5, but cutting the
	--    connection is still never needed.)
	-- ========================================================================
	local lastAfkPulse = 0
	spawnLoop("SafeAntiAfk", function()
		if S.player.antiAfk and (os.clock() - lastAfkPulse) >= 240 then
			lastAfkPulse = os.clock()
			pcall(function()
				VirtualUser:CaptureController()
				VirtualUser:ClickButton2(Vector2.new(0, 0))
			end)
		end
		task.wait(5)
	end)

	-- Suppress annoying "Join Link Start?" Roblox GroupService:PromptJoinAsync popup (DailyClient/ThanksClient)
	-- Safe single-install hookfunction in getgenv() (zero __namecall hook, zero C stack overflow)
	pcall(function()
		if type(hookfunction) ~= "function" then return end
		local gs = game:GetService("GroupService")
		if not gs or type(gs.PromptJoinAsync) ~= "function" then return end
		local genv = (type(getgenv) == "function" and getgenv()) or _G
		genv._FluffyGroupBlock = genv._FluffyGroupBlock or {}
		local gb = genv._FluffyGroupBlock
		gb.active = true
		if not gb.installed then
			local origPrompt
			origPrompt = hookfunction(gs.PromptJoinAsync, function(selfArg, groupId, ...)
				if gb.active then
					return Enum.GroupMembershipStatus.None
				end
				return origPrompt(selfArg, groupId, ...)
			end)
			gb.installed = true
		end
		regCleanup(function()
			gb.active = false
		end)
	end)

	-- ========================================================================
	-- 1B. CLIENTERROR TELEMETRY QUARANTINE, UPKEEP SIDE-CHANNEL & RENDERWATCH DISARM
	-- ========================================================================
	-- Live client: PlaceId 126607615038559, PlaceVersion 5440, patch "4.2: Patch". Every client-side detector
	-- reports through Remotes.ClientError (FireServer):
	--   1) CombatClient/Upkeep noclip: Torso CanCollide toggled 20+ times in 5 s on feet inside a solid, or 3
	--      consecutive 1 s poll hits inside solid
	--   2) CombatClient/Upkeep movers (ForeignMover.LEGACY: legacy Body* / RocketPropulsion), gravity != PlaceGravity
	--      by > 0.5, camera zoom > max(40, StarterPlayer value) + 0.5, R6 Humanoid.HipHeight magnitude > 0.05.
	--      4.2 moved every watch out of StarterPlayerScripts.TamperWatch into CombatClient/Upkeep.luau::start();
	--      no feature here writes those properties except cameraUnlocked's zoom (handled in Layer 4a).
	--   3) CombatClient WalkSpeed overlap after 5 s and MoveSpeed self-check 0.6 s over legalTop without PushedUntil
	--      (legalTop in 4.2 is multiplied by MoveSpeed.pace up to 1.1 and MoveSpeed.haste up to 1.15)
	--   4) AreaClient fog tamper on two 2 s checks or a removed Atmosphere
	--   5) NamecallWatch: stack overflow on workspace:GetAttribute("NamecallProbe") 3 times, 5 s apart
	--   6) RenderWatch: [note] when BindToRenderStep("RenderWatch") stalls 20 s while RenderStepped runs, then
	--      LocalPlayer:Kick("Your game stopped working properly...") after 45 s unless ProgressionConfig.inFight
	--   7) ClientErrors: ScriptContext errors plus [note] animation-track limit
	--
	-- Cadence side-channel (4.2): ReplicatedStorage.Shared.Cadence embeds a bitmask into every
	-- CombatRequest:FireServer(..., Cadence.stamp()) payload. Upkeep.tell(text) calls Cadence.saw(kind) (noclip,
	-- mover, gravity, hipheight, zoom, removed) BEFORE firing ClientError, so even with ClientError quarantined
	-- each matched detection permanently sets its bit in Cadence.stamp() for every subsequent combat remote. The
	-- server decodes stamp with Players.LocalPlayer:GetAttribute("Cadence") + UserId; a non-zero tamper bitmask
	-- is a silent flag independent of ClientError. Cadence.ran("loop") / Cadence.ran("body") keep the LOOP/BODY
	-- bits set from Upkeep's own timers; we must not break those. Layer 5 stubs Cadence.saw only.
	-- Upkeep honeypot (4.2): Players.PlayerScripts.TamperWatch is a 2-line empty LocalScript whose removal/disable
	-- is the detection. Upkeep.checkDecoy polls it every 5 s and fires [tamper] removed if TamperWatch ~= cached
	-- reference or TamperWatch.Disabled == true. NEVER delete, unparent, replace or disable PlayerScripts.TamperWatch.
	--
	-- Layer 1 (v6.4): install a silent decoy RemoteEvent named `ClientError` as a sibling in `Remotes`, then unparent
	--   the real remote (Parent = nil; never replicated). Fresh `FindFirstChild("ClientError")` and
	--   `WaitForChild("ClientError")` lookups (e.g. ClientErrors.luau on a fresh join) resolve to the decoy, which has
	--   no server replication, so nothing yields and no report reaches the server. Cached references captured before
	--   quarantine (NamecallWatch / ClientErrors / CombatClient error path) still point at the unparented real remote
	--   and turn FireServer into a silent no-op. This replaces v6.2's RemoteEvent.FireServer property hook: colon
	--   calls bypassed it, dot calls such as Auto Farm's `pcall(cr.FireServer, cr, ...)` hung inside the hook, and
	--   one hook patched every RemoteEvent. No hook on FireServer or __namecall remains; upgrading restores the old
	--   FireServer hook once. Unload destroys the decoy first, then reparents the real remote.
	-- Layer 2: disable ONLY TamperWatch's CharacterAdded connection and current Torso/Head CanCollide listeners via
	--   getconnections (never LocalPlayer.Idled; 3.5 removed Idled watch, 4.2 moved every TamperWatch watcher into
	--   CombatClient/Upkeep so this disarm is a safe no-op on 4.2+ — kept for 3.5 and earlier).
	-- Layer 3 (1C): disable RenderWatch's Heartbeat monitoring connection so its note and kick never run; other
	--   Heartbeat connections stay untouched.
	-- Layer 4a: PropertySigns.zoom (consumer: CombatClient/Upkeep.checkZoom in 4.2, TamperWatch in 3.5) is stubbed
	--   against its live module table so cameraUnlocked can set max zoom 120 without report attempts or Upkeep
	--   snapping CameraMaxZoomDistance back to ZOOM_MOST.
	-- Layer 4b (v7.5, 4.2): PropertySigns.hipHeight is stubbed too so any future HipHeight write would not trip
	--   Upkeep.checkHip -> tell("[tamper] hipheight...") -> Cadence.saw("hipheight") and would not reset HipHeight
	--   to 0 (we don't currently write HipHeight; stub is defensive).
	-- Layer 5 (v7.5, 4.2): Shared.Cadence.saw is stubbed to a no-op so Upkeep.tell matching [tamper] <kind>:
	--   never poisons the bitmask delivered by Cadence.stamp() inside every CombatRequest. LOOP/BODY bits and
	--   stamp/encode/decode/ping are left intact so the server-side cadence check still passes.
	-- Layers 2-5 are re-applied by the sync loop. All of this suppresses client telemetry only; Remotes.ServerMove
	-- and server-side movement checks are untouched.
	local getCharBaseParts = ClientCtx.getCharBaseParts
	local function restoreSolidTorsoAndHead(ch, partsOpt)
		local parts = partsOpt or (type(getCharBaseParts) == "function" and getCharBaseParts(ch) or ch:GetDescendants())
		for _, p in ipairs(parts) do
			if p.Parent and p:IsA("BasePart") and (p.Name == "Torso" or p.Name == "UpperTorso" or p.Name == "LowerTorso" or p.Name == "Head") then
				p.CanCollide = true
			end
		end
	end

	local function readConnProp(conn, prop)
		local ok, val = pcall(function()
			return conn[prop]
		end)
		if ok then
			return val
		end
		return nil
	end

	local function isScriptConnection(conn, scriptName)
		if readConnProp(conn, "ForeignState") == true then return false end
		local fn = readConnProp(conn, "Function")
		if type(fn) ~= "function" then return false end
		if type(debug) ~= "table" or type(debug.info) ~= "function" then return false end
		local okInfo, src = pcall(debug.info, fn, "s")
		if not okInfo or type(src) ~= "string" then return false end
		return string.find(src, scriptName, 1, true) ~= nil
	end

	local function disarmSignalConnections(sig, scriptName)
		if type(getconnections) ~= "function" or not sig then return 0 end
		local okList, list = pcall(getconnections, sig)
		if not okList or type(list) ~= "table" then return 0 end
		local disabled = 0
		for _, conn in ipairs(list) do
			if readConnProp(conn, "Enabled") ~= false and isScriptConnection(conn, scriptName) then
				local okDis = pcall(function()
					conn:Disable()
				end)
				if okDis then
					disabled = disabled + 1
				end
			end
		end
		return disabled
	end

	local tamperBypassState = {
		connsDisarmed = 0,
		ceRefReady = false,
		quarantined = false,
		zoomPatched = false,
		hipHeightPatched = false,
		cadenceSawPatched = false,
		suppressedCount = function()
			local genv = (type(getgenv) == "function" and getgenv()) or _G
			local tg = genv._FluffyTamperGuard
			return tg and (tg.quarantineCount or 0) or 0
		end,
	}
	ClientCtx.TamperBypass = tamperBypassState

	local disarmRenderWatch
	pcall(function()
		local genv = (type(getgenv) == "function" and getgenv()) or _G
		genv._FluffyTamperGuard = genv._FluffyTamperGuard or {}
		local tg = genv._FluffyTamperGuard
		tg.active = true

		-- v6.2 and earlier hooked RemoteEvent.FireServer through its instance method property. Namecall
		-- (`ClientError:FireServer(...)`) bypassed it, while dot-style callers (`pcall(cr.FireServer, cr, ...)`)
		-- hung inside the hooked original. Restore the C method once so upgraded sessions drop the stale hook.
		if tg.fireServerHooked then
			local oldCe = tg.ceRef
			if oldCe and oldCe:IsA("RemoteEvent") and type(oldCe.FireServer) == "function" then
				if type(restorefunction) == "function" then
					pcall(restorefunction, oldCe.FireServer)
				elseif type(hookfunction) == "function" and type(tg.origFireServer) == "function" then
					pcall(hookfunction, oldCe.FireServer, tg.origFireServer)
				end
			end
		end
		tg.fireServerHooked = false
		tg.hookVer = nil
		tg.origFireServer = nil
		tg.shouldSuppress = nil
		tg.mode = "ClientError remote quarantine"
		tg.quarantineCount = tg.quarantineCount or 0
		tg.lastMsg = nil
		tg.lastAt = nil

		local remotesWatched = setmetatable({}, { __mode = "k" })
		local function installDecoy(parent)
			if not (parent and parent.Parent) then return nil end
			if tg.ceDecoy and tg.ceDecoy.Parent == parent then return tg.ceDecoy end
			local okCreate, decoy = pcall(function()
				local r = Instance.new("RemoteEvent")
				r.Name = "ClientError"
				r.Parent = parent
				return r
			end)
			if okCreate and decoy then
				tg.ceDecoy = decoy
				return decoy
			end
			return nil
		end
		local function quarantineClientError(ce)
			if not (ce and ce:IsA("RemoteEvent")) then return false end
			-- Install the decoy FIRST so ClientErrors.luau's WaitForChild("ClientError") and every fresh
			-- FindFirstChild lookup resolves to a silent sibling. Then unparent the real remote.
			if ce.Parent ~= nil then
				tg.ceLastParent = ce.Parent
				installDecoy(ce.Parent)
				ce.Parent = nil
				tg.quarantineCount = (tg.quarantineCount or 0) + 1
				tg.lastQuarantineAt = os.clock()
			end
			tg.ceRef = ce
			tg.quarantined = (ce.Parent == nil)
			tamperBypassState.quarantined = tg.quarantined
			tamperBypassState.ceRefReady = true
			return true
		end

		local function patchPropertySignsZoom()
			local shared = ReplicatedStorage:FindFirstChild("Shared")
			local ps = shared and shared:FindFirstChild("PropertySigns")
			if not (ps and ps:IsA("ModuleScript")) then return false end
			local okMod, mod = pcall(require, ps)
			if okMod and type(mod) == "table" and type(mod.zoom) == "function" then
				if tg.zoomPatched and tg.propertySignsInst == ps and mod.zoom == tg.zoomStub then
					tamperBypassState.zoomPatched = true
					return true
				end
				tg.origPropertyZoom = mod.zoom
				tg.zoomStub = function() return nil end
				mod.zoom = tg.zoomStub
				tg.propertySignsInst = ps
				tg.zoomPatched = true
				tamperBypassState.zoomPatched = true
				return true
			end
			return false
		end

		-- Layer 4b (v7.5, 4.2): PropertySigns.hipHeight -> nil so CombatClient/Upkeep.checkHip never
		-- calls tell("[tamper] hipheight") (which would hit Cadence.saw("hipheight")) and never resets
		-- Humanoid.HipHeight to 0. Defensive: we do not currently write HipHeight.
		local function patchPropertySignsHip()
			local shared = ReplicatedStorage:FindFirstChild("Shared")
			local ps = shared and shared:FindFirstChild("PropertySigns")
			if not (ps and ps:IsA("ModuleScript")) then return false end
			local okMod, mod = pcall(require, ps)
			if okMod and type(mod) == "table" and type(mod.hipHeight) == "function" then
				if tg.hipHeightPatched and tg.propertySignsHipInst == ps and mod.hipHeight == tg.hipHeightStub then
					tamperBypassState.hipHeightPatched = true
					return true
				end
				tg.origPropertyHip = mod.hipHeight
				tg.hipHeightStub = function() return nil end
				mod.hipHeight = tg.hipHeightStub
				tg.propertySignsHipInst = ps
				tg.hipHeightPatched = true
				tamperBypassState.hipHeightPatched = true
				return true
			end
			return false
		end

		-- Layer 5 (v7.5, 4.2): Shared.Cadence.saw -> no-op. Stops every detected tamper kind
		-- (noclip, mover, gravity, hipheight, zoom, removed) from flipping its bit inside the bitmask
		-- returned by Cadence.stamp(), which the server decodes out of every CombatRequest payload.
		-- Cadence.ran, Cadence.stamp, Cadence.encode, Cadence.decode, Cadence.ping are untouched so
		-- LOOP/BODY bits keep refreshing and the server-side cadence check still passes.
		local function patchCadenceSaw()
			local shared = ReplicatedStorage:FindFirstChild("Shared")
			local cad = shared and shared:FindFirstChild("Cadence")
			if not (cad and cad:IsA("ModuleScript")) then return false end
			local okMod, mod = pcall(require, cad)
			if okMod and type(mod) == "table" and type(mod.saw) == "function" then
				if tg.cadenceSawPatched and tg.cadenceInst == cad and mod.saw == tg.cadenceSawStub then
					tamperBypassState.cadenceSawPatched = true
					return true
				end
				tg.origCadenceSaw = mod.saw
				tg.cadenceSawStub = function() end
				mod.saw = tg.cadenceSawStub
				tg.cadenceInst = cad
				tg.cadenceSawPatched = true
				tamperBypassState.cadenceSawPatched = true
				return true
			end
			return false
		end

		local function watchRemotesFolder(rf)
			if not rf or remotesWatched[rf] then return end
			remotesWatched[rf] = true
			regConn(rf.ChildAdded:Connect(function(child)
				if not isAliveEpoch() then return end
				if child and child.Name == "ClientError" and child:IsA("RemoteEvent") and child ~= tg.ceDecoy then
					quarantineClientError(child)
				end
			end))
		end

		local function refreshClientErrorRef()
			local remotes = ReplicatedStorage:FindFirstChild("Remotes")
			if remotes then
				watchRemotesFolder(remotes)
				-- If our decoy was removed (e.g. game script cleanup), re-install it so lookups still resolve.
				if remotes:FindFirstChild("ClientError") == nil then
					installDecoy(remotes)
				end
			end
			-- Walk siblings and quarantine any real ClientError still parented (skip our decoy).
			if remotes then
				for _, child in ipairs(remotes:GetChildren()) do
					if child.Name == "ClientError" and child:IsA("RemoteEvent") and child ~= tg.ceDecoy then
						quarantineClientError(child)
					end
				end
			end
			if tg.ceRef and tg.ceRef:IsA("RemoteEvent") and tg.ceRef.Parent ~= nil then
				quarantineClientError(tg.ceRef)
			end
			tamperBypassState.ceRefReady = (tg.ceRef ~= nil)
			return tg.ceRef
		end
		tamperBypassState.refreshCeRef = refreshClientErrorRef
		refreshClientErrorRef()
		patchPropertySignsZoom()
		patchPropertySignsHip()
		patchCadenceSaw()

		regConn(ReplicatedStorage.ChildAdded:Connect(function(child)
			if not isAliveEpoch() then return end
			if child and child.Name == "Remotes" then
				refreshClientErrorRef()
			elseif child and child.Name == "Shared" then
				task.delay(0.1, function()
					if not isAliveEpoch() then return end
					patchPropertySignsZoom()
					patchPropertySignsHip()
					patchCadenceSaw()
				end)
			end
		end))

		regCleanup(function()
			-- Restore solid Torso/Head collision before disabling the tamper hook so Unload cannot strand non-solid parts.
			S.player.noclip = false
			if type(ClientCtx.clearNoclipOwners) == "function" then
				pcall(ClientCtx.clearNoclipOwners)
			elseif type(ClientCtx.setNoclipOwner) == "function" then
				for _, owner in ipairs({ "Glide", "Combat", "FishUG", "Blatant" }) do
					pcall(ClientCtx.setNoclipOwner, owner, false)
				end
			end
			ClientCtx._noclipDirty = false
			local chNow = getChar()
			local overlapping = chNow and type(ClientCtx.isCharOverlappingSolid) == "function"
				and ClientCtx.isCharOverlappingSolid(chNow)
			if chNow and not overlapping then
				restoreSolidTorsoAndHead(chNow)
			end
			local ps = tg.propertySignsInst
			if ps and tg.zoomPatched and type(tg.origPropertyZoom) == "function" then
				local okMod, mod = pcall(require, ps)
				if okMod and type(mod) == "table" and mod.zoom == tg.zoomStub then
					pcall(function() mod.zoom = tg.origPropertyZoom end)
				end
			end
			tg.propertySignsInst = nil
			tg.origPropertyZoom = nil
			tg.zoomStub = nil
			tg.zoomPatched = false
			tamperBypassState.zoomPatched = false

			-- Restore PropertySigns.hipHeight
			local psHip = tg.propertySignsHipInst
			if psHip and tg.hipHeightPatched and type(tg.origPropertyHip) == "function" then
				local okMod, mod = pcall(require, psHip)
				if okMod and type(mod) == "table" and mod.hipHeight == tg.hipHeightStub then
					pcall(function() mod.hipHeight = tg.origPropertyHip end)
				end
			end
			tg.propertySignsHipInst = nil
			tg.origPropertyHip = nil
			tg.hipHeightStub = nil
			tg.hipHeightPatched = false
			tamperBypassState.hipHeightPatched = false

			-- Restore Cadence.saw
			local cad = tg.cadenceInst
			if cad and tg.cadenceSawPatched and type(tg.origCadenceSaw) == "function" then
				local okMod, mod = pcall(require, cad)
				if okMod and type(mod) == "table" and mod.saw == tg.cadenceSawStub then
					pcall(function() mod.saw = tg.origCadenceSaw end)
				end
			end
			tg.cadenceInst = nil
			tg.origCadenceSaw = nil
			tg.cadenceSawStub = nil
			tg.cadenceSawPatched = false
			tamperBypassState.cadenceSawPatched = false
			-- Destroy the decoy BEFORE restoring the real ref so parent lookups do not briefly see two siblings.
			if tg.ceDecoy then
				pcall(function() tg.ceDecoy:Destroy() end)
				tg.ceDecoy = nil
			end
			local ce = tg.ceRef
			if ce and ce:IsA("RemoteEvent") and ce.Parent == nil and tg.ceLastParent then
				pcall(function() ce.Parent = tg.ceLastParent end)
			end
			tg.ceLastParent = nil
			tg.ceRef = nil
			tg.quarantined = false
			tg.active = false
			tamperBypassState.quarantined = false
			tamperBypassState.ceRefReady = false
		end)
	end)

	-- ========================================================================
	-- 1C. RENDERWATCH KICK GUARD
	-- RenderWatch sends its note and kicks via `LocalPlayer:Kick(...)` after Heartbeat observes the bound render
	-- step stalled for 20 s + 45 s. Colon calls bypass a hookfunction on the LocalPlayer.Kick property, so disarm
	-- RenderWatch's Heartbeat monitoring connection instead. Its bind, note and kick never run; other Heartbeat
	-- connections are left untouched. Re-applied by the sync loop if the script restarts.
	-- ========================================================================
	disarmRenderWatch = function()
		if not isAliveEpoch() then return 0 end
		local count = disarmSignalConnections(RunService.Heartbeat, "RenderWatch")
		if count > 0 then
			local genv = (type(getgenv) == "function" and getgenv()) or _G
			local kg = genv._FluffyKickGuard
			if kg then
				kg.disarmed = (kg.disarmed or 0) + count
				kg.lastDisarmedAt = os.clock()
			end
		end
		return count
	end
	pcall(function()
		local genv = (type(getgenv) == "function" and getgenv()) or _G
		genv._FluffyKickGuard = genv._FluffyKickGuard or { blocked = 0, disarmed = 0 }
		local kg = genv._FluffyKickGuard
		-- v6.2 installed a LocalPlayer.Kick property hook that colon callers bypassed; restore it once.
		if kg.installed and not kg.mode and type(restorefunction) == "function" then
			pcall(restorefunction, LocalPlayer.Kick)
		end
		kg.active = true
		kg.mode = "RenderWatch Heartbeat connection disarm"
		kg.installed = type(getconnections) == "function"
		kg.disarmed = kg.disarmed or 0
		disarmRenderWatch()
		regCleanup(function()
			kg.active = false
		end)
	end)

	local function disarmTamperWatch(ch)
		if not isAliveEpoch() or type(getconnections) ~= "function" then return end
		-- Never touch LocalPlayer.Idled (3.5 removed that watch); only CharacterAdded & CanCollide listeners.
		local count = disarmSignalConnections(LocalPlayer.CharacterAdded, "TamperWatch")
		local targetChar = ch or getChar()
		if targetChar then
			for _, partName in ipairs({ "Torso", "Head", "UpperTorso", "LowerTorso" }) do
				local part = targetChar:FindFirstChild(partName)
				if part and part:IsA("BasePart") then
					local okSig, sig = pcall(part.GetPropertyChangedSignal, part, "CanCollide")
					if okSig and sig then
						count = count + disarmSignalConnections(sig, "TamperWatch")
					end
				end
			end
		end
		if count > 0 then
			tamperBypassState.connsDisarmed = tamperBypassState.connsDisarmed + count
		end
	end

	disarmTamperWatch(getChar())
	regConn(LocalPlayer.CharacterAdded:Connect(function(newCh)
		if not isAliveEpoch() then return end
		task.spawn(function()
			for _, waitSec in ipairs({ 0, 0.05, 0.15, 0.4, 1.0 }) do
				if waitSec > 0 then task.wait(waitSec) end
				if not isAliveEpoch() or getChar() ~= newCh then return end
				disarmTamperWatch(newCh)
			end
		end)
	end))
	spawnLoop("TamperWatchDisarmSync", function()
		if type(tamperBypassState.refreshCeRef) == "function" then
			tamperBypassState.refreshCeRef()
		end
		disarmTamperWatch(getChar())
		if type(disarmRenderWatch) == "function" then
			disarmRenderWatch()
		end
		-- Re-apply module stubs (Cadence.saw, PropertySigns.zoom/hipHeight) in case any script
		-- rewrote the table slot since the last tick. require() returns the cached module table
		-- in Luau, so these pcalls are cheap when the stub is still in place.
		pcall(function()
			local genv = (type(getgenv) == "function" and getgenv()) or _G
			local tg = genv._FluffyTamperGuard
			if not tg or tg.active == false then return end
			local shared = ReplicatedStorage:FindFirstChild("Shared")
			if not shared then return end
			local ps = shared:FindFirstChild("PropertySigns")
			if ps and ps:IsA("ModuleScript") then
				local okMod, mod = pcall(require, ps)
				if okMod and type(mod) == "table" then
					if type(tg.zoomStub) == "function" and mod.zoom ~= tg.zoomStub then
						mod.zoom = tg.zoomStub
					end
					if type(tg.hipHeightStub) == "function" and mod.hipHeight ~= tg.hipHeightStub then
						mod.hipHeight = tg.hipHeightStub
					end
				end
			end
			local cad = shared:FindFirstChild("Cadence")
			if cad and cad:IsA("ModuleScript") then
				local okMod, mod = pcall(require, cad)
				if okMod and type(mod) == "table" and type(tg.cadenceSawStub) == "function"
					and mod.saw ~= tg.cadenceSawStub then
					mod.saw = tg.cadenceSawStub
				end
			end
		end)
		task.wait(2.5)
	end)

	-- ========================================================================
	-- 1D. HONEYPOT REMOTE QUARANTINE (v6.5)
	-- Dump sweep of `ReplicatedStorage.Remotes` found two RemoteEvents with zero legitimate client callers across
	-- the entire client script set: `GiveCol` and `GiveItem`. Classic flag-bait: firing them as a non-admin is a
	-- guaranteed server-side report. The hub never calls these, but defence in depth: swap each with a silent
	-- decoy using the same proven pattern as Layer 1 (no hookfunction, no __namecall hook, no dot-call hang risk).
	-- Other unreferenced remotes (`AdminCommand`/`AdminRequest` -> used by ReplicatedStorage.AdminPanel for real
	-- admins; guild/frost -> probably server-triggered only) are left alone so legit features keep working.
	-- ========================================================================
	local HONEYPOT_NAMES = { "GiveCol", "GiveItem" }
	pcall(function()
		local genv = (type(getgenv) == "function" and getgenv()) or _G
		genv._FluffyHoneypotGuard = genv._FluffyHoneypotGuard or {
			quarantined = {}, -- [name] = { real = Instance, decoy = Instance, lastParent = Instance }
			quarantineCount = 0,
			lastQuarantineAt = nil,
		}
		local hg = genv._FluffyHoneypotGuard
		hg.active = true

		local function installHoneypotDecoy(name, parent)
			if not (name and parent and parent.Parent) then return nil end
			local entry = hg.quarantined[name]
			if entry and entry.decoy and entry.decoy.Parent == parent then return entry.decoy end
			local okCreate, decoy = pcall(function()
				local r = Instance.new("RemoteEvent")
				r.Name = name
				r.Parent = parent
				return r
			end)
			if okCreate and decoy then return decoy end
			return nil
		end

		local function quarantineHoneypot(name, remote, parent)
			if not (remote and remote:IsA("RemoteEvent") and remote.Parent == parent) then return end
			local decoy = installHoneypotDecoy(name, parent)
			if not decoy then return end
			local lastParent = remote.Parent
			remote.Parent = nil
			hg.quarantined[name] = { real = remote, decoy = decoy, lastParent = lastParent }
			hg.quarantineCount = (hg.quarantineCount or 0) + 1
			hg.lastQuarantineAt = os.clock()
		end

		local function sweepHoneypots()
			local remotes = ReplicatedStorage:FindFirstChild("Remotes")
			if not remotes then return end
			for _, name in ipairs(HONEYPOT_NAMES) do
				local entry = hg.quarantined[name]
				-- 1) If our decoy was removed, reinstall it so lookups still resolve.
				if entry and entry.decoy and entry.decoy.Parent ~= remotes then
					entry.decoy = installHoneypotDecoy(name, remotes)
				end
				-- 2) Walk siblings; quarantine any real honeypot still parented (skip our own decoy).
				for _, child in ipairs(remotes:GetChildren()) do
					if child.Name == name and child:IsA("RemoteEvent")
						and (not entry or child ~= entry.decoy)
						and (not entry or child ~= entry.real or entry.real.Parent == remotes)
					then
						quarantineHoneypot(name, child, remotes)
					end
				end
				-- 3) Ensure a decoy exists even if nothing was found this pass.
				if remotes:FindFirstChild(name) == nil then
					installHoneypotDecoy(name, remotes)
				end
			end
		end
		hg.sweep = sweepHoneypots

		local remotesWatched = setmetatable({}, { __mode = "k" })
		local function watchRemotesFolderForHoneypots(rf)
			if not rf or remotesWatched[rf] then return end
			remotesWatched[rf] = true
			regConn(rf.ChildAdded:Connect(function(child)
				if not isAliveEpoch() then return end
				for _, name in ipairs(HONEYPOT_NAMES) do
					local entry = hg.quarantined[name]
					if child and child.Name == name and child:IsA("RemoteEvent") and (not entry or child ~= entry.decoy) then
						quarantineHoneypot(name, child, rf)
					end
				end
			end))
		end
		local remotes = ReplicatedStorage:FindFirstChild("Remotes")
		if remotes then watchRemotesFolderForHoneypots(remotes) end
		sweepHoneypots()

		regConn(ReplicatedStorage.ChildAdded:Connect(function(child)
			if not isAliveEpoch() then return end
			if child and child.Name == "Remotes" then
				watchRemotesFolderForHoneypots(child)
				task.delay(0, function()
					if isAliveEpoch() then sweepHoneypots() end
				end)
			end
		end))

		regCleanup(function()
			-- Destroy every decoy first, then reparent real honeypots.
			for name, entry in pairs(hg.quarantined) do
				if entry.decoy then pcall(function() entry.decoy:Destroy() end) end
			end
			for name, entry in pairs(hg.quarantined) do
				local real = entry.real
				if real and real:IsA("RemoteEvent") and real.Parent == nil and entry.lastParent then
					pcall(function() real.Parent = entry.lastParent end)
				end
			end
			hg.quarantined = {}
			hg.active = false
		end)
	end)

	-- Re-sweep honeypots along with the TamperWatch sync loop.
	spawnLoop("HoneypotQuarantineSync", function()
		local genv = (type(getgenv) == "function" and getgenv()) or _G
		local hg = genv._FluffyHoneypotGuard
		if hg and type(hg.sweep) == "function" then
			pcall(hg.sweep)
		end
		task.wait(3.0)
	end)

	-- ========================================================================
	-- 1E. ACCOUNTAGEKICK DISARM (v6.6)
	-- `ReplicatedFirst.AccountAgeKick` runs pre-join and connects
	--   `LocalPlayer:GetAttributeChangedSignal("AccountAgeKick"):Connect(kick)`
	-- which kicks via `LocalPlayer:Kick(AccountAgeKick)` whenever the server sets the `AccountAgeKick` attribute to a
	-- string. The one-shot kick at script load has already run by the time the hub executes (so we're safe for
	-- current joins), but the attribute-changed signal is still live and would kick us if the server ever set that
	-- attribute later (e.g. server-side flag). Disarm via `getconnections` on the attribute signal, filtered by
	-- script name "AccountAgeKick" so we never disable unrelated listeners. Re-applied by the sync loop below.
	-- ========================================================================
	local function disarmAccountAgeKick()
		if not isAliveEpoch() or type(getconnections) ~= "function" then return 0 end
		local okSig, sig = pcall(LocalPlayer.GetAttributeChangedSignal, LocalPlayer, "AccountAgeKick")
		if not (okSig and sig) then return 0 end
		local count = disarmSignalConnections(sig, "AccountAgeKick")
		if count > 0 then
			local genv = (type(getgenv) == "function" and getgenv()) or _G
			local aag = genv._FluffyAccountAgeGuard
			if aag then
				aag.disarmed = (aag.disarmed or 0) + count
				aag.lastDisarmedAt = os.clock()
			end
		end
		return count
	end
	pcall(function()
		local genv = (type(getgenv) == "function" and getgenv()) or _G
		genv._FluffyAccountAgeGuard = genv._FluffyAccountAgeGuard or { disarmed = 0 }
		local aag = genv._FluffyAccountAgeGuard
		aag.active = true
		aag.mode = "AccountAgeKick AttributeChangedSignal disarm"
		disarmAccountAgeKick()
		regCleanup(function()
			aag.active = false
		end)
	end)
	spawnLoop("AccountAgeKickDisarmSync", function()
		disarmAccountAgeKick()
		task.wait(5.0)
	end)

	-- ========================================================================
	-- 2. STAFF & PLAYER PROXIMITY GUARDS (Admins, GameMaster, CmdrModerator, Invisible)
	-- ========================================================================
	local function getStaffReason(pl)
		if not pl or pl == LocalPlayer then return nil end
		local adm = LS.shared("Admins")
		if type(adm) == "table" then
			if adm.allowedAttribute and pl:GetAttribute(adm.allowedAttribute) == true then return tostring(adm.allowedAttribute) end
			if adm.otherAdminAttribute and pl:GetAttribute(adm.otherAdminAttribute) == true then return tostring(adm.otherAdminAttribute) end
			if adm.moderatorAttribute and pl:GetAttribute(adm.moderatorAttribute) == true then return tostring(adm.moderatorAttribute) end
			if type(adm.Ids) == "table" and table.find(adm.Ids, pl.UserId) then return "Admins.Ids" end
			if type(adm.OtherAdminIds) == "table" and table.find(adm.OtherAdminIds, pl.UserId) then return "Admins.OtherAdminIds" end
			if type(adm.ModeratorIds) == "table" and table.find(adm.ModeratorIds, pl.UserId) then return "Admins.ModeratorIds" end
			if type(adm.DevItemKeepers) == "table" and table.find(adm.DevItemKeepers, pl.UserId) then return "Admins.DevItemKeepers" end
			if type(adm.Announcers) == "table" and table.find(adm.Announcers, pl.UserId) then return "Admins.Announcers" end
			if type(adm.permitted) == "function" then
				local okP, resP = pcall(adm.permitted, pl)
				if okP and resP == true then return "Admins.permitted" end
			end
			if type(adm.otherAdmin) == "function" then
				local okO, resO = pcall(adm.otherAdmin, pl)
				if okO and resO == true then return "Admins.otherAdmin" end
			end
			if type(adm.moderator) == "function" then
				local okM, resM = pcall(adm.moderator, pl)
				if okM and resM == true then return "Admins.moderator" end
			end
		end
		if pl:GetAttribute("DevHidden") == true then return "DevHidden" end
		if pl:GetAttribute("GameMaster") == true then return "GameMaster" end
		if pl:GetAttribute("CmdrAllowed") == true then return "CmdrAllowed" end
		if pl:GetAttribute("CmdrOtherAdmin") == true then return "CmdrOtherAdmin" end
		if pl:GetAttribute("CmdrModerator") == true then return "CmdrModerator" end
		if pl:GetAttribute("Staff") == true then return "Staff" end
		if pl:GetAttribute("ImmortalAllowed") == true then return "ImmortalAllowed" end
		-- NOTE: Do NOT flag HideBody/Invisible — normal players receive HideBody=true during character creation, intro, and cutscenes!
		return nil
	end
	ClientCtx.getStaffReason = getStaffReason

	local lastStaffAlertAt = -20
	local lastStaffHopAt = -20
	local function triggerStaffResponse(staffPl, reason)
		if not S.guard.staffGuard or not staffPl then return end
		local combat = ClientCtx.Combat
		local act = tostring(S.guard.staffAction or "Pause")
		if combat then
			combat.staffGuardPaused = (act == "Pause" or act == "Hop")
		end
		local now = os.clock()
		if (now - lastStaffAlertAt) > 12 then
			lastStaffAlertAt = now
			cancelMove()
			if act == "Hop" or act == "Pause" then
				if type(ClientCtx.releaseUndergroundFish) == "function" then
					pcall(ClientCtx.releaseUndergroundFish, true)
				end
			end
			local staffLabel = ("%s (@%s, id:%d) [%s]"):format(tostring(staffPl.DisplayName), tostring(staffPl.Name), tonumber(staffPl.UserId) or 0, tostring(reason or "Staff"))
			notify("STAFF DETECTED!", staffLabel .. " -> " .. act, 6)
			if type(ClientCtx.sendWebhook) == "function" then
				local whUrl = (tostring(S.guard.webhookUrl or "") ~= "" and S.guard.webhookUrl) or tostring(S.fish.webhookUrl or "")
				if whUrl ~= "" then
					local jobShort = tostring(game.JobId or ""):sub(1, 8)
					ClientCtx.sendWebhook("🚨 STAFF DETECTED IN SERVER!", ("> **%s** terdeteksi di server yang sama dengan **%s**!\n> Aksi otomatis: **%s**"):format(
						staffLabel,
						S.ui.hideName and "Hidden" or LocalPlayer.Name,
						act == "Hop" and "Auto Hop Server" or act
					), 16007990, {
						url = whUrl,
						force = true,
						username = "Fluffy · Staff Guard",
						authorName = "Fluffy Link Start · SAFETY ALERT",
						content = ("@everyone 🚨 **STAFF DETECTED:** `%s` (%s) di server `%s` — **%s**!"):format(
							tostring(staffPl.Name), tostring(reason or "Staff"), jobShort, act == "Hop" and "Auto Hopping" or act
						),
						allowedMentions = { parse = { "everyone" } },
						fields = {
							{ name = "🚨 Staff", value = ("**%s** (`%s`)"):format(tostring(staffPl.Name), tostring(reason or "Staff")), inline = true },
							{ name = "👤 Account", value = S.ui.hideName and "Hidden" or LocalPlayer.Name, inline = true },
							{ name = "⚡ Action", value = act == "Hop" and "**Auto Hop Server**" or ("**" .. act .. "**"), inline = true },
						},
					})
				end
			end
		end
		if act == "Hop" and (now - lastStaffHopAt) > 10 and type(ClientCtx.hopServer) == "function" then
			lastStaffHopAt = now
			ClientCtx.hopServer()
		end
	end

	-- Track DevHide ('/hide') unparented staff (DevHideClient sets player.Parent = nil after 2s and holds them inside PlayerOf.held!)
	local hiddenStaffByUid = {} -- [userId] = { pl = PlayerOrStub, reason = string }
	local function recordHiddenStaff(uid, plObj, reason)
		uid = tonumber(uid)
		if not uid or uid == LocalPlayer.UserId then return end
		local stub = plObj or { Name = "HiddenStaff_" .. tostring(uid), DisplayName = "Hidden Staff", UserId = uid, GetAttribute = function() return nil end }
		local r = reason or (plObj and getStaffReason(plObj)) or "DevHide"
		hiddenStaffByUid[uid] = { pl = stub, reason = r }
		triggerStaffResponse(stub, r)
	end

	-- Instant 0ms trigger when a Staff player joins or flips admin attributes
	local function watchPlayerForStaff(pl)
		if not pl or pl == LocalPlayer then return end
		local r = getStaffReason(pl)
		if r then
			if pl:GetAttribute("DevHidden") == true then
				hiddenStaffByUid[pl.UserId] = { pl = pl, reason = r }
			end
			triggerStaffResponse(pl, r)
		end
		for _, attr in ipairs({ "DevHidden", "GameMaster", "CmdrAllowed", "CmdrOtherAdmin", "CmdrModerator", "Staff", "Invisible", "HideBody", "ImmortalAllowed" }) do
			regConn(pl:GetAttributeChangedSignal(attr):Connect(function()
				if not isAliveEpoch() then return end
				local rr = getStaffReason(pl)
				if rr then
					if pl:GetAttribute("DevHidden") == true then
						hiddenStaffByUid[pl.UserId] = { pl = pl, reason = rr }
					end
					triggerStaffResponse(pl, rr)
				end
			end))
		end
	end
	ClientCtx.regTask(task.spawn(function()
		task.wait(0.6)
		if not isAliveEpoch() then return end
		for _, pl in ipairs(Players:GetPlayers()) do
			watchPlayerForStaff(pl)
		end
		-- Bind DevHideEvent & PlayerOf.Gone so '/hide' staff unparented from Players (Parent = nil) never slip past Staff Guard!
		local po = LS.shared("PlayerOf")
		if type(po) == "table" and po.Gone and typeof(po.Gone) == "RBXScriptSignal" then
			regConn(po.Gone:Connect(function(gonePl)
				if gonePl and tonumber(gonePl.UserId) then
					hiddenStaffByUid[tonumber(gonePl.UserId)] = nil
				end
			end))
		end
		local remotes = ReplicatedStorage:FindFirstChild("Remotes")
		local dhe = remotes and remotes:FindFirstChild("DevHideEvent")
		if dhe and dhe:IsA("RemoteEvent") then
			regConn(dhe.OnClientEvent:Connect(function(op, uid)
				if not isAliveEpoch() or type(uid) ~= "number" or uid == LocalPlayer.UserId then return end
				if op == "Hide" then
					local heldPl = (type(po) == "table" and type(po.byUserId) == "function") and select(2, pcall(po.byUserId, uid)) or Players:GetPlayerByUserId(uid)
					recordHiddenStaff(uid, heldPl, "DevHide")
				elseif op == "Left" then
					hiddenStaffByUid[uid] = nil
				end
			end))
		end
	end))
	regConn(Players.PlayerAdded:Connect(function(pl)
		if not isAliveEpoch() then return end
		watchPlayerForStaff(pl)
	end))
	regConn(Players.PlayerRemoving:Connect(function(pl)
		if not isAliveEpoch() or not pl then return end
		local po = LS.shared("PlayerOf")
		local held = type(po) == "table" and type(po.isHeld) == "function" and select(2, pcall(po.isHeld, pl)) == true
		if held then
			local r = getStaffReason(pl) or (pl:GetAttribute("DevHidden") == true and "DevHidden") or nil
			if r then
				hiddenStaffByUid[pl.UserId] = { pl = pl, reason = r }
			end
		else
			hiddenStaffByUid[pl.UserId] = nil
		end
	end))

	local friendCache = {} -- [userId] = { isFriend = bool, at = os.clock() }
	local function isFriendlyPlayer(pl)
		if not pl or pl == LocalPlayer then return true end
		local ps = LS.ps("PartyState")
		if type(ps) == "table" and type(ps.members) == "table" then
			for _, m in ipairs(ps.members) do
				if m == pl or (type(m) == "table" and (m.player == pl or m.userId == pl.UserId)) then
					return true
				end
			end
		end
		local uid = tonumber(pl.UserId)
		if uid and uid > 0 then
			local now = os.clock()
			local rec = friendCache[uid]
			if not rec or (now - rec.at) > 120 then
				local okF, isF = pcall(LocalPlayer.IsFriendsWith, LocalPlayer, uid)
				rec = { isFriend = (okF and isF == true), at = now }
				friendCache[uid] = rec
			end
			if rec.isFriend then return true end
		end
		return false
	end

	local function isPreviewBoxPos(pos)
		return pos ~= nil and pos.X < -5200 and pos.Z > 5200
	end

	local lastProxAlertAt = -20
	local lastProxHopAt = -20
	local lastFishHopAlertAt = -20
	local lastFishHopAt = -20
	spawnLoop("SafetyGuards", function()
		local combat = ClientCtx.Combat
		local hrp = getHRP()
		local staffPl, staffReason = nil, nil
		local nearPlayer, nearPlayerDist = nil, math.huge
		local fishNearPlayer, fishNearDist = nil, math.huge
		local proxRange = tonumber(S.guard.proximityRange) or 65
		local ignoreFriends = (S.guard.proximityIgnoreFriends ~= false)
		local fishHopActive = (S.fish ~= nil and S.fish.enabled == true and S.fish.proxHop == true) and not (S.blatant and S.blatant.attachEnabled)
		local fishHopRange = math.clamp(tonumber(S.fish and S.fish.proxHopDist) or 150, 40, 400)
		local fs = ClientCtx.FishState
		local fishRefPos = (fs and fs.undergroundActive and typeof(fs.shorePos) == "Vector3" and fs.shorePos) or (hrp and hrp.Position) or nil

		for _, pl in ipairs(Players:GetPlayers()) do
			if pl ~= LocalPlayer then
				if S.guard.staffGuard and not staffPl then
					local r = getStaffReason(pl)
					if r then staffPl, staffReason = pl, r end
				end
				local plInRealWorld = (pl:GetAttribute("TitleScreen") ~= true and pl:GetAttribute("InWorld") == true and pl:GetAttribute("IntroPlaying") ~= true)
				if plInRealWorld and pl.Character and not (S.blatant and S.blatant.attachEnabled) then
					if not (ignoreFriends and isFriendlyPlayer(pl)) then
						local ph = pl.Character:FindFirstChild("HumanoidRootPart")
						local pPos = ph and ph.Position or nil
						if not pPos then
							local okP, pv = pcall(pl.Character.GetPivot, pl.Character)
							if okP and typeof(pv) == "CFrame" then pPos = pv.Position end
						end
						if pPos and not isPreviewBoxPos(pPos) then
							if S.guard.playerProximity and hrp then
								local d = (pPos - hrp.Position).Magnitude
								if d <= proxRange and d < nearPlayerDist then
									nearPlayer = pl
									nearPlayerDist = d
								end
							end
							if fishHopActive and fishRefPos then
								local fd = (pPos - fishRefPos).Magnitude
								if fd <= fishHopRange and fd < fishNearDist then
									fishNearPlayer = pl
									fishNearDist = fd
								end
							end
						end
					end
				end
			end
		end

		-- Also check DevHide unparented staff (Player.Parent == nil held inside PlayerOf.held or tagged DevHideCharacter in Workspace!)
		if S.guard.staffGuard and not staffPl then
			local po = LS.shared("PlayerOf")
			if type(po) == "table" and type(po.held) == "function" then
				local getUpv = (type(debug) == "table" and type(debug.getupvalue) == "function" and debug.getupvalue) or (type(getupvalue) == "function" and getupvalue) or nil
				if getUpv then
					local okU, heldTbl = pcall(getUpv, po.held, 1)
					if okU and type(heldTbl) == "table" then
						for uid, hPl in pairs(heldTbl) do
							if hPl and hPl ~= LocalPlayer then
								local r = getStaffReason(hPl) or "DevHide(PlayerOf)"
								staffPl, staffReason = hPl, r
								break
							elseif type(uid) == "number" and uid ~= LocalPlayer.UserId then
								recordHiddenStaff(uid, nil, "DevHide(PlayerOf)")
							end
						end
					end
				end
				if not staffPl then
					local adm = LS.shared("Admins")
					if type(adm) == "table" then
						for _, listName in ipairs({ "Ids", "OtherAdminIds", "ModeratorIds", "DevItemKeepers", "Announcers" }) do
							local idList = adm[listName]
							if type(idList) == "table" then
								for _, uid in ipairs(idList) do
									if uid ~= LocalPlayer.UserId then
										local okH, hPl = pcall(po.held, uid)
										if okH and hPl ~= nil then
											staffPl, staffReason = hPl, "DevHide(" .. listName .. ")"
											break
										end
									end
								end
							end
							if staffPl then break end
						end
					end
				end
			end
			if not staffPl then
				for _, m in ipairs(CollectionService:GetTagged("DevHideCharacter")) do
					local uid = m:GetAttribute("DevHideOwner")
					if type(uid) == "number" and uid ~= LocalPlayer.UserId then
						local hPl = (type(po) == "table" and type(po.byUserId) == "function") and select(2, pcall(po.byUserId, uid)) or nil
						recordHiddenStaff(uid, hPl, "DevHideCharacter")
					end
				end
				for _, rec in pairs(hiddenStaffByUid) do
					if rec and rec.pl then
						staffPl, staffReason = rec.pl, rec.reason
						break
					end
				end
			end
		end

		local proxAct = tostring(S.guard.proximityAction or "Pause")
		if combat then
			local act = tostring(S.guard.staffAction or "Pause")
			combat.staffGuardPaused = (staffPl ~= nil and (act == "Pause" or act == "Hop"))
			combat.playerGuardPaused = (fishNearPlayer ~= nil) or (nearPlayer ~= nil and (proxAct == "Pause" or proxAct == "Server Hop"))
			combat.playerGuardHopping = (fishNearPlayer ~= nil) or (nearPlayer ~= nil and proxAct == "Server Hop")
		end

		if staffPl then
			triggerStaffResponse(staffPl, staffReason)
		elseif fishNearPlayer then
			local now = os.clock()
			local curFloor = type(ClientCtx.getCurrentFloor) == "function" and ClientCtx.getCurrentFloor() or 1
			local pName = tostring(fishNearPlayer.DisplayName or fishNearPlayer.Name)
			local dInt = math.floor(fishNearDist)
			cancelMove()
			if type(ClientCtx.cancelActiveFishCast) == "function" then
				pcall(ClientCtx.cancelActiveFishCast)
			end
			if fs then
				fs.status = ("Player Near (%dst) -> Floor %d Hop"):format(dInt, curFloor)
			end
			if (now - lastFishHopAlertAt) > 10 then
				lastFishHopAlertAt = now
				notify("Fishing Guard", ("%s within %dst (<= %dst) -> Floor %d Server List Hop!"):format(pName, dInt, math.floor(fishHopRange), curFloor), 5)
				if type(ClientCtx.sendWebhook) == "function" then
					local whUrl = (tostring(S.fish.webhookUrl or "") ~= "" and S.fish.webhookUrl) or tostring(S.guard.webhookUrl or "")
					if whUrl ~= "" then
						ClientCtx.sendWebhook("Fishing Proximity Hop", ("> **%s** mendekat (**%dst** <= %dst) saat Auto Fish di **Floor %d** — pindah server via Server List."):format(
							tostring(fishNearPlayer.Name), dInt, math.floor(fishHopRange), curFloor
						), 16753920, { url = whUrl, username = "Fluffy · Fishing Guard" })
					end
				end
			end
			if (now - lastFishHopAt) > 9 and type(ClientCtx.hopServer) == "function" then
				lastFishHopAt = now
				ClientCtx.hopServer("floor_server_list")
			end
		elseif nearPlayer then
			local now = os.clock()
			local pLbl = ("%s (%dm)"):format(tostring(nearPlayer.DisplayName or nearPlayer.Name), math.floor(nearPlayerDist))
			if proxAct == "Server Hop" then
				cancelMove()
				if (now - lastProxAlertAt) > 10 then
					lastProxAlertAt = now
					notify("Player Proximity", pLbl .. " nearby -> Server Hopping!", 5)
					if type(ClientCtx.sendWebhook) == "function" then
						local whUrl = (tostring(S.guard.webhookUrl or "") ~= "" and S.guard.webhookUrl) or tostring(S.fish.webhookUrl or "")
						if whUrl ~= "" then
							ClientCtx.sendWebhook("Player Proximity Hop", ("> **%s** mendekat (**%dm** <= %dm) ke **%s** — auto Server Hop aktif."):format(
								tostring(nearPlayer.Name), math.floor(nearPlayerDist), math.floor(proxRange), S.ui.hideName and "Hidden" or LocalPlayer.Name
							), 16753920, { url = whUrl, username = "Fluffy · Proximity Guard" })
						end
					end
				end
				if (now - lastProxHopAt) > 12 and type(ClientCtx.hopServer) == "function" then
					lastProxHopAt = now
					ClientCtx.hopServer()
				end
			elseif proxAct == "Notify" and (now - lastProxAlertAt) > 10 then
				lastProxAlertAt = now
				notify("Player Proximity", pLbl .. " within " .. math.floor(proxRange) .. "m", 3.5)
			end
		end

		task.wait(0.45)
	end)

	-- Snapshot original Lighting & Camera properties for clean restore on toggle-off / Unload
	local origLight = {
		Brightness     = Lighting.Brightness,
		Ambient        = Lighting.Ambient,
		OutdoorAmbient = Lighting.OutdoorAmbient,
		FogEnd         = Lighting.FogEnd,
	}
	local origMaxZoom = LocalPlayer.CameraMaxZoomDistance
	local appliedFB, appliedFog, appliedZoom = false, false, false

	regCleanup(function()
		pcall(function()
			if appliedFB then
				Lighting.Brightness     = origLight.Brightness
				Lighting.Ambient        = origLight.Ambient
				Lighting.OutdoorAmbient = origLight.OutdoorAmbient
			end
			if appliedFog then Lighting.FogEnd = origLight.FogEnd end
			if appliedZoom then LocalPlayer.CameraMaxZoomDistance = origMaxZoom end
		end)
	end)

	-- Smart Auto Heal helper (shared by Character Assist & Auto Leveling):
	-- * Out of combat (FamiliarClient check): prioritizes cooked fish/food (0 toxicity, higher HP regen; spares GrilledCarp luck buff!)
	-- * In combat (or if no food): uses Healing Potions (and Healing Crystals only on critical <25% HP; NEVER consumes LifeCrystal!)
	local function isPlayerInCombat()
		local srvNow = Workspace:GetServerTimeNow()
		local enemyUntil = tonumber(LocalPlayer:GetAttribute("EnemyCombatUntil")) or 0
		local playerUntil = tonumber(LocalPlayer:GetAttribute("PlayerCombatUntil")) or 0
		return srvNow < enemyUntil or srvNow < playerUntil or LocalPlayer:GetAttribute("AntiCrystalSince") ~= nil
	end
	ClientCtx.isPlayerInCombat = isPlayerInCombat

	local lastHealConsumableUntil = 0
	local crystalReadyAt = 0

	-- Strict HP-heal-only consumable selector with Toxicity-aware Crystal support:
	-- Only uses verified HP-regen potions/tonics (def.liquid ~= nil and def.regen > 0, no buff/food/cure/Tainted*)
	-- and Healing Crystals (def.crystal ~= nil and def.crystalHeal > 0; NEVER consumes LifeCrystal/Cardinal Heart!).
	function ClientCtx.useBestHealConsumable(hpPct)
		local inv = LS.ps("InventoryState")
		local idata = LS.shared("ItemData")
		local itemsDef = idata and idata.Items or {}
		local rem = LS.getRemotes()
		if not (inv and type(inv.items) == "table" and rem and rem.InventoryRequest) then
			return false, nil
		end

		local now = os.clock()
		local pct = tonumber(hpPct) or 100
		local inCombat = isPlayerInCombat()
		local inAntiCrystal = (LocalPlayer:GetAttribute("AntiCrystalSince") ~= nil)
		local ch = getChar()
		local curTox = tonumber(LocalPlayer:GetAttribute("Toxicity") or (ch and ch:GetAttribute("Toxicity"))) or 0
		local maxTox = tonumber(idata and idata.MaxToxicity) or 100
		local ss = LS.shared("StatSkills")
		if type(ss) == "table" and type(ss.maxToxicity) == "function" then
			local okMT, mt = pcall(ss.maxToxicity, LocalPlayer, maxTox)
			if okMT and type(mt) == "number" and mt > 0 then
				maxTox = mt
			end
		end

		local bestPot, bestPotDef, bestPotRegen = nil, nil, -1
		local bestCrystal, bestCrystalDef, bestCrystalHeal = nil, nil, -1

		for _, item in ipairs(inv.items) do
			if type(item) == "table" and item.uid and type(item.id) == "string" and item.id ~= "LifeCrystal" then
				local def = itemsDef[item.id]
				if type(def) == "table"
					and def.kind == "Consumable"
					and def.food ~= true
					and def.buff == nil
					and def.cure ~= true
					and def.life ~= true
					and def.revive ~= true
					and not item.id:match("^Tainted")
				then
					local regen = tonumber(def.regen) or 0
					local cHeal = tonumber(def.crystalHeal) or 0
					if def.crystal ~= nil and cHeal > 0 then
						if cHeal > bestCrystalHeal then
							bestCrystal, bestCrystalDef, bestCrystalHeal = item, def, cHeal
						end
					elseif def.liquid ~= nil and regen > 0 then
						if regen > bestPotRegen then
							bestPot, bestPotDef, bestPotRegen = item, def, regen
						end
					end
				end
			end
		end

		local potTox = bestPotDef and (tonumber(bestPotDef.toxicity) or 20) or 20
		local potBlockedByToxic = (bestPot ~= nil) and (curTox >= maxTox or (curTox + potTox) > maxTox)
		local canUseCrystal = (bestCrystal ~= nil) and (not inAntiCrystal)
		local canUsePot = (bestPot ~= nil) and (not potBlockedByToxic)

		local function useCrystalNow()
			if now < crystalReadyAt then return false, nil end -- callers run every frame; HP needs a round trip to update
			crystalReadyAt = now + 1.0
			pcall(rem.InventoryRequest.FireServer, rem.InventoryRequest, "Use", bestCrystal.uid)
			lastHealConsumableUntil = now + 2.5
			return true, bestCrystal.id
		end

		local function canStartDrinkNow()
			if now < lastHealConsumableUntil then return false end
			-- Don't start a 1.5s potion drink animation right before an incoming parry window (non-emergency HP > 25%)
			local pe = ClientCtx.PE
			if inCombat and pct > 25 and pe and S.parry and S.parry.enabled then
				if type(pe.getSoonestIncomingEta) == "function" then
					if pe.getSoonestIncomingEta(0.85) ~= nil then return false end
				elseif type(pe.nextIncomingThreatEta) == "function" then
					local nextEta = pe.nextIncomingThreatEta()
					if type(nextEta) == "number" and nextEta <= 0.85 then return false end
				end
			end
			return true
		end

		local function usePotNow()
			if not canStartDrinkNow() then return false, nil end
			pcall(rem.InventoryRequest.FireServer, rem.InventoryRequest, "Use", bestPot.uid)
			local rTime = tonumber(bestPotDef and bestPotDef.regenTime) or 8.0
			lastHealConsumableUntil = now + math.max(3.0, rTime + 0.5)
			return true, bestPot.id
		end

		local mode = tostring(S.player.healMode or "Potions -> Crystals (Max Toxic)")

		if mode == "Crystals Only" then
			if canUseCrystal and (pct <= 25 or now >= lastHealConsumableUntil) then
				return useCrystalNow()
			end
			return false, nil
		elseif mode == "Crystals First" then
			if canUseCrystal and (pct <= 25 or now >= lastHealConsumableUntil) then
				return useCrystalNow()
			end
			if canUsePot then
				return usePotNow()
			end
			return false, nil
		elseif mode == "Potions Only (Crystal <=25%)" then
			if pct <= 25 and canUseCrystal then
				return useCrystalNow()
			end
			if canUsePot then
				return usePotNow()
			end
			return false, nil
		else
			-- Default: "Potions -> Crystals (Max Toxic)"
			-- Emergency instant Healing Crystal bypasses HoT cooldown at <=25% HP
			if pct <= 25 and canUseCrystal then
				return useCrystalNow()
			end
			if canUsePot then
				return usePotNow()
			end
			-- Toxicity maxed (or out of potions): seamlessly fall back to Healing Crystals!
			if canUseCrystal and now >= lastHealConsumableUntil then
				return useCrystalNow()
			end
			return false, nil
		end
	end

	-- ========================================================================
	-- 3. SAFE AUTO SPRINT, AUTO POTION/FOOD & CHARACTER ENHANCEMENTS (NO WALKSPEED WRITE!)
	-- ========================================================================
	local lastSprintAt = 0
	local lastPotionAt = 0
	local sprintOwned = false

	spawnLoop("CharacterAssist", function()
		if not isLocalAlive() then task.wait(0.4); return end
		local ch = getChar()
		local hum = getHum(ch)

		if S.player.autoSprint and hum then
			local now = os.clock()
			local busy = ch:GetAttribute("Blocking") == true or ch:GetAttribute("Ragdolled") == true
				or (ClientCtx.Combat and now < ClientCtx.Combat.nextSwingAt) -- every swing stops sprint; do not fight it
				or ClientCtx.shieldHoldLeft() > 0
			if (not busy) and (now - lastSprintAt) >= 0.35 and ClientCtx.setSprinting(true) then
				lastSprintAt = now
				sprintOwned = true
			end
		elseif sprintOwned then
			sprintOwned = false
			ClientCtx.setSprinting(false)
		end

		-- Auto Heal (Cooked Fish/Food out-of-combat -> Healing Potions in-combat -> Crystal at <25% HP)
		if S.player.autoPotion and hum and hum.MaxHealth > 0 and (os.clock() - lastPotionAt) > 2.5 and ClientCtx.shieldHoldLeft() <= 0 then
			local pct = (hum.Health / hum.MaxHealth) * 100
			if pct <= (tonumber(S.player.potionHpPct) or 45) then
				local used = ClientCtx.useBestHealConsumable(pct)
				if used then
					lastPotionAt = os.clock()
				end
			end
		end

		-- Camera & Lighting visuals with clean restore when toggled off
		local cam = Workspace.CurrentCamera
		if cam and math.abs(cam.FieldOfView - (tonumber(S.player.fov) or 70)) > 0.5 then
			cam.FieldOfView = tonumber(S.player.fov) or 70
		end
		if S.player.cameraUnlocked then
			appliedZoom = true
			LocalPlayer.CameraMaxZoomDistance = 120
		elseif appliedZoom then
			appliedZoom = false
			LocalPlayer.CameraMaxZoomDistance = origMaxZoom
		end
		if S.player.fullbright then
			appliedFB = true
			Lighting.Brightness = 2.2
			Lighting.Ambient = Color3.fromRGB(160, 160, 160)
			Lighting.OutdoorAmbient = Color3.fromRGB(160, 160, 160)
		elseif appliedFB then
			appliedFB = false
			Lighting.Brightness = origLight.Brightness
			Lighting.Ambient = origLight.Ambient
			Lighting.OutdoorAmbient = origLight.OutdoorAmbient
		end
		if S.player.noFog then
			local lc = LS.shared("LightingConfig")
			if type(lc) == "table" and type(lc.fogTampered) == "function" then
				S.player.noFog = false
				if appliedFog then
					appliedFog = false
					Lighting.FogEnd = origLight.FogEnd
				end
				notify("Visuals", "No Fog is disabled on Patch 3.3+ (AreaClient enforces area fog bounds).", 4)
			else
				appliedFog = true
				Lighting.FogEnd = 100000
			end
		elseif appliedFog then
			appliedFog = false
			Lighting.FogEnd = origLight.FogEnd
		end

		task.wait(0.25)
	end)

	-- Zero-Fling Safe Noclip loop (Stepped) — never restores CanCollide=true while overlapping solid parts
	local wasNoclipOn = false
	local postRestoreClampUntil = 0
	regConn(RunService.Stepped:Connect(function()
		if not isAliveEpoch() then return end
		local active = isNoclipActive()
		local ch = getChar()
		if not ch then
			wasNoclipOn = false
			ClientCtx._noclipDirty = false
			return
		end
		local hrp = getHRP(ch)
		local hum = getHum(ch)
		local now = os.clock()
		local pe = ClientCtx.PE
		local apJumping = pe and type(pe.jumpingUntil) == "number" and now < pe.jumpingUntil
		if active then
			wasNoclipOn = true
			ClientCtx._noclipDirty = false
			local parts = type(getCharBaseParts) == "function" and getCharBaseParts(ch) or ch:GetDescendants()
			for _, p in ipairs(parts) do
				if p.Parent and p:IsA("BasePart") and p.CanCollide then
					p.CanCollide = false
				end
			end
			if hrp and hum and (not apJumping) and (not hum.Jump) and hum:GetState() ~= Enum.HumanoidStateType.Jumping then
				local vel = hrp.AssemblyLinearVelocity
				if vel.Y > 48 then
					hrp.AssemblyLinearVelocity = Vector3.new(vel.X, 10, vel.Z)
				end
			end
		elseif wasNoclipOn or ClientCtx._noclipDirty then
			local overlapping = type(ClientCtx.isCharOverlappingSolid) == "function"
				and ClientCtx.isCharOverlappingSolid(ch)
			local parts = type(getCharBaseParts) == "function" and getCharBaseParts(ch) or ch:GetDescendants()
			if overlapping then
				for _, p in ipairs(parts) do
					if p.Parent and p:IsA("BasePart") and p.CanCollide then
						p.CanCollide = false
					end
				end
				return
			end
			wasNoclipOn = false
			ClientCtx._noclipDirty = false
			restoreSolidTorsoAndHead(ch, parts)
			postRestoreClampUntil = now + 0.35
		end
		if hrp and now < postRestoreClampUntil and not apJumping then
			local vel = hrp.AssemblyLinearVelocity
			if vel.Y > 22 and (not hum or ((not hum.Jump) and hum:GetState() ~= Enum.HumanoidStateType.Jumping)) then
				hrp.AssemblyLinearVelocity = Vector3.new(vel.X, 0, vel.Z)
			end
		end
	end))

	-- ========================================================================
	-- 4. OPTIMIZED NATIVE SCREENGUI 2D ESP + 3D HIGHLIGHT CHAMS (ZERO AutomaticSize LOOP!)
	-- ========================================================================
	local espGui = nil
	local espPool = {}   -- [key] = { ..., last* dirty-check cache }
	local chamPool = {}  -- [model] = Highlight
	local chamCols = {}  -- [model] = Color3 (dirty-check FillColor)
	local MAX_CHAMS = 28 -- Stay safely under Roblox's ~31 simultaneous Highlight ceiling

	local textWidthCache = {}
	local textWidthCount = 0
	local function measureTextPx(txt, fontSize, fontEnum)
		local key = tostring(fontSize) .. "|" .. txt
		local cached = textWidthCache[key]
		if cached then return cached end
		local ok, sz = pcall(TextService.GetTextSize, TextService, txt, fontSize, fontEnum, Vector2.new(500, 24))
		local px = math.ceil((ok and sz and sz.X) or (#txt * (fontSize * 0.54)))
		if textWidthCount >= 320 then
			table.clear(textWidthCache)
			textWidthCount = 0
		end
		textWidthCache[key] = px
		textWidthCount = textWidthCount + 1
		return px
	end

	local function getEspGui()
		if espGui and espGui.Parent then return espGui end
		local parent = nil
		if type(gethui) == "function" then
			local okH, hui = pcall(gethui)
			if okH and hui then parent = hui end
		end
		if not parent then
			parent = pcall(function() return CoreGui.Name end) and CoreGui or LocalPlayer:FindFirstChild("PlayerGui")
		end
		if not parent then return nil end
		local sg = Instance.new("ScreenGui")
		sg.Name = "FluffyLinkStartEspGui"
		sg.ResetOnSpawn = false
		sg.IgnoreGuiInset = true
		sg.DisplayOrder = 100
		sg.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
		pcall(function() sg:SetAttribute("FluffyOwner", "LinkStart") end)
		sg.Parent = parent
		espGui = sg
		return sg
	end

	local function getOrAllocSlot(key)
		if espPool[key] then return espPool[key] end
		local parent = getEspGui()
		if not parent then return nil end

		local box = Instance.new("Frame")
		box.BackgroundTransparency = 1
		box.BorderSizePixel = 0
		box.Visible = false
		box.Parent = parent
		local stroke = Instance.new("UIStroke")
		stroke.Thickness = 1
		stroke.Transparency = 0.32
		stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		stroke.Parent = box

		-- Frameless competitive tactical ESP container (zero dark SaaS card box, centered dark-outlined text + fixed 46x4 micro HP bar)
		local pill = Instance.new("Frame")
		pill.BackgroundTransparency = 1
		pill.BorderSizePixel = 0
		pill.AnchorPoint = Vector2.new(0.5, 1)
		pill.ClipsDescendants = false
		pill.Size = UDim2.fromOffset(120, 18)
		pill.Visible = false
		pill.Parent = parent

		local pillText = Instance.new("TextLabel")
		pillText.BackgroundTransparency = 1
		pillText.BorderSizePixel = 0
		pillText.Font = Enum.Font.GothamBold
		pillText.RichText = true
		pillText.TextSize = 11
		pillText.TextColor3 = Color3.fromRGB(246, 248, 252)
		pillText.TextStrokeColor3 = Color3.fromRGB(6, 7, 10)
		pillText.TextStrokeTransparency = 0.14
		pillText.TextXAlignment = Enum.TextXAlignment.Center
		pillText.AnchorPoint = Vector2.new(0.5, 0)
		pillText.Position = UDim2.new(0.5, 0, 0, 0)
		pillText.Size = UDim2.fromOffset(240, 13)
		pillText.Parent = pill

		local pillHpBg = Instance.new("Frame")
		pillHpBg.BackgroundColor3 = Color3.fromRGB(6, 7, 10)
		pillHpBg.BackgroundTransparency = 0.15
		pillHpBg.BorderSizePixel = 0
		pillHpBg.AnchorPoint = Vector2.new(0.5, 0)
		pillHpBg.Position = UDim2.new(0.5, 0, 0, 14)
		pillHpBg.Size = UDim2.fromOffset(46, 4)
		pillHpBg.Visible = false
		pillHpBg.Parent = pill
		local pillHpFill = Instance.new("Frame")
		pillHpFill.BackgroundColor3 = Color3.fromRGB(52, 211, 153)
		pillHpFill.BorderSizePixel = 0
		pillHpFill.Position = UDim2.fromOffset(1, 1)
		pillHpFill.Size = UDim2.new(1, -2, 0, 2)
		pillHpFill.Parent = pillHpBg

		local pillSub = Instance.new("TextLabel")
		pillSub.BackgroundTransparency = 1
		pillSub.BorderSizePixel = 0
		pillSub.Font = Enum.Font.GothamSemibold
		pillSub.TextSize = 10
		pillSub.RichText = true
		pillSub.TextColor3 = Color3.fromRGB(214, 220, 232)
		pillSub.TextStrokeColor3 = Color3.fromRGB(6, 7, 10)
		pillSub.TextStrokeTransparency = 0.16
		pillSub.TextXAlignment = Enum.TextXAlignment.Center
		pillSub.AnchorPoint = Vector2.new(0.5, 0)
		pillSub.Position = UDim2.new(0.5, 0, 0, 19)
		pillSub.Size = UDim2.fromOffset(260, 12)
		pillSub.Visible = false
		pillSub.Parent = pill

		-- Subtle 1px vertical leader + 3x3 head anchor pip when anti-overlap lifts a crowd label
		local leader = Instance.new("Frame")
		leader.BorderSizePixel = 0
		leader.BackgroundColor3 = Color3.fromRGB(148, 163, 184)
		leader.BackgroundTransparency = 0.56
		leader.AnchorPoint = Vector2.new(0.5, 0)
		leader.Size = UDim2.fromOffset(1, 12)
		leader.Visible = false
		leader.Parent = parent

		local pip = Instance.new("Frame")
		pip.BorderSizePixel = 0
		pip.BackgroundColor3 = Color3.fromRGB(148, 163, 184)
		pip.BackgroundTransparency = 0.25
		pip.AnchorPoint = Vector2.new(0.5, 0.5)
		pip.Size = UDim2.fromOffset(3, 3)
		pip.Visible = false
		pip.Parent = parent
		Instance.new("UICorner", pip).CornerRadius = UDim.new(1, 0)

		-- Fallback plain text label when Pill style is turned off
		local name = Instance.new("TextLabel")
		name.BackgroundTransparency = 1
		name.BorderSizePixel = 0
		name.Font = Enum.Font.GothamSemibold
		name.TextSize = 12
		name.TextStrokeTransparency = 0.18
		name.TextStrokeColor3 = Color3.fromRGB(6, 7, 10)
		name.AnchorPoint = Vector2.new(0.5, 1)
		name.Size = UDim2.fromOffset(260, 16)
		name.Visible = false
		name.Parent = parent

		local hpBg = Instance.new("Frame")
		hpBg.BackgroundColor3 = Color3.fromRGB(6, 7, 10)
		hpBg.BorderSizePixel = 0
		hpBg.Visible = false
		hpBg.Parent = parent

		local hpFill = Instance.new("Frame")
		hpFill.BackgroundColor3 = Color3.fromRGB(74, 222, 128)
		hpFill.BorderSizePixel = 0
		hpFill.AnchorPoint = Vector2.new(0, 1)
		hpFill.Position = UDim2.fromScale(0, 1)
		hpFill.Size = UDim2.fromScale(1, 1)
		hpFill.Parent = hpBg

		local tracer = Instance.new("Frame")
		tracer.BorderSizePixel = 0
		tracer.BackgroundTransparency = 0.38
		tracer.AnchorPoint = Vector2.new(0.5, 0.5)
		tracer.Visible = false
		tracer.Parent = parent

		local slot = {
			box           = box,
			boxStroke     = stroke,
			pill          = pill,
			pillText      = pillText,
			pillSub       = pillSub,
			pillHpBg      = pillHpBg,
			pillHpFill    = pillHpFill,
			leader        = leader,
			pip           = pip,
			name          = name,
			hpBg          = hpBg,
			hpFill        = hpFill,
			tracer        = tracer,
			active        = false,
			smoothLift    = nil,
			-- Dirty-check cache (skips redundant GuiObject property writes)
			lastBoxVis    = false,
			lastPillVis   = false,
			lastNameVis   = false,
			lastPillHpVis = false,
			lastSubVis    = false,
			lastLeaderVis = false,
			lastHpVis     = false,
			lastTracerVis = false,
		}
		espPool[key] = slot
		return slot
	end

	local function destroySlot(slot)
		if not slot then return end
		for _, obj in ipairs({ slot.box, slot.pill, slot.leader, slot.pip, slot.name, slot.hpBg, slot.tracer }) do
			if obj then pcall(function() obj:Destroy() end) end
		end
	end

	local function hideSlot(slot)
		if slot.lastBoxVis then slot.box.Visible = false; slot.lastBoxVis = false end
		if slot.lastPillVis then slot.pill.Visible = false; slot.lastPillVis = false end
		if slot.lastLeaderVis then slot.leader.Visible = false; slot.pip.Visible = false; slot.lastLeaderVis = false end
		if slot.lastNameVis then slot.name.Visible = false; slot.lastNameVis = false end
		if slot.lastHpVis then slot.hpBg.Visible = false; slot.lastHpVis = false end
		if slot.lastTracerVis then slot.tracer.Visible = false; slot.lastTracerVis = false end
		slot.smoothLift = nil
	end

	local function hideAllESP()
		for _, slot in pairs(espPool) do
			hideSlot(slot)
		end
		for m, hl in pairs(chamPool) do
			pcall(function() hl:Destroy() end)
			chamPool[m] = nil
			chamCols[m] = nil
		end
	end

	local BIND_ESP = "FluffyLSEsp_" .. tostring(ClientCtx.Epoch)
	regCleanup(function()
		pcall(function() RunService:UnbindFromRenderStep(BIND_ESP) end)
		for _, slot in pairs(espPool) do destroySlot(slot) end
		table.clear(espPool)
		table.clear(textWidthCache)
		hideAllESP()
		if espGui then pcall(function() espGui:Destroy() end); espGui = nil end
	end)

	local activeChams = {}
	local activeChamCount = 0

	local function syncEntityCham(modelForCham, col, forceCham)
		if modelForCham and (S.esp.chams or forceCham) then
			local existing = chamPool[modelForCham]
			if existing and existing.Parent then
				activeChams[modelForCham] = true
				activeChamCount = activeChamCount + 1
				if chamCols[modelForCham] ~= col then
					existing.FillColor = col
					existing.OutlineColor = col
					chamCols[modelForCham] = col
				end
			elseif activeChamCount < MAX_CHAMS then
				local hl = Instance.new("Highlight")
				hl.Name = "FluffyHighlight"
				hl.FillColor = col
				hl.OutlineColor = col
				hl.FillTransparency = 0.86
				hl.OutlineTransparency = 0.42
				hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
				hl.Parent = modelForCham
				chamPool[modelForCham] = hl
				chamCols[modelForCham] = col
				activeChams[modelForCham] = true
				activeChamCount = activeChamCount + 1
			end
		end
	end

	local function drawProjectedSlot(cam, slot, spX, spY, baseY, boxW, scaleH, leftX, topY, showBox, titleRich, titlePlain, col, hpFrac, showHpBar, subRichText, tagW, tagH, curLift, alphaFade, zOrd)
		if showBox then
			if slot.lastBoxW ~= boxW or slot.lastBoxH ~= scaleH then
				slot.box.Size = UDim2.fromOffset(boxW, scaleH)
				slot.lastBoxW, slot.lastBoxH = boxW, scaleH
			end
			if slot.lastBoxX ~= leftX or slot.lastBoxY ~= topY then
				slot.box.Position = UDim2.fromOffset(leftX, topY)
				slot.lastBoxX, slot.lastBoxY = leftX, topY
			end
			if slot.lastBoxCol ~= col then
				slot.boxStroke.Color = col
				slot.lastBoxCol = col
			end
			if not slot.lastBoxVis then
				slot.box.Visible = true
				slot.lastBoxVis = true
			end
		elseif slot.lastBoxVis then
			slot.box.Visible = false
			slot.lastBoxVis = false
		end

		local anchorY = baseY - curLift
		local hasSub = (type(subRichText) == "string" and subRichText ~= "")
		local usePill = (S.esp.pillStyle ~= false)

		if S.esp.names then
			if usePill then
				if slot.lastText ~= titleRich then
					slot.pillText.Text = titleRich
					slot.lastText = titleRich
				end
				if slot.lastTextCol ~= col then
					slot.pillText.TextColor3 = col
					slot.lastTextCol = col
				end
				if slot.lastZ ~= zOrd then
					slot.pill.ZIndex = zOrd
					slot.pillText.ZIndex = zOrd + 1
					slot.pillHpBg.ZIndex = zOrd + 1
					slot.pillHpFill.ZIndex = zOrd + 2
					slot.pillSub.ZIndex = zOrd + 1
					slot.lastZ = zOrd
				end
				if slot.lastAlpha ~= alphaFade then
					local stAlpha = math.clamp(0.14 + alphaFade * 0.72, 0.14, 0.88)
					slot.pillText.TextTransparency = alphaFade
					slot.pillText.TextStrokeTransparency = stAlpha
					slot.pillSub.TextTransparency = alphaFade
					slot.pillSub.TextStrokeTransparency = math.clamp(0.16 + alphaFade * 0.72, 0.16, 0.90)
					slot.pillHpBg.BackgroundTransparency = math.clamp(0.15 + alphaFade * 0.65, 0.15, 0.85)
					slot.pillHpFill.BackgroundTransparency = alphaFade
					slot.lastAlpha = alphaFade
				end

				local subPosY = showHpBar and 19 or 14
				if hasSub then
					if slot.lastSubRich ~= subRichText then
						slot.pillSub.Text = subRichText
						slot.lastSubRich = subRichText
					end
					if slot.lastSubPosY ~= subPosY then
						slot.pillSub.Position = UDim2.new(0.5, 0, 0, subPosY)
						slot.lastSubPosY = subPosY
					end
					if not slot.lastSubVis then
						slot.pillSub.Visible = true
						slot.lastSubVis = true
					end
				elseif slot.lastSubVis then
					slot.pillSub.Visible = false
					slot.lastSubVis = false
				end

				if slot.lastTagW ~= tagW or slot.lastTagH ~= tagH then
					slot.pill.Size = UDim2.fromOffset(tagW, tagH)
					slot.pillText.Size = UDim2.fromOffset(tagW + 12, 13)
					slot.pillSub.Size = UDim2.fromOffset(tagW + 16, 12)
					slot.lastTagW, slot.lastTagH = tagW, tagH
				end
				if slot.lastPillX ~= spX or slot.lastPillY ~= anchorY then
					slot.pill.Position = UDim2.fromOffset(spX, anchorY)
					slot.lastPillX, slot.lastPillY = spX, anchorY
				end

				if showHpBar and hpFrac ~= nil then
					local f = math.floor(math.clamp(hpFrac, 0, 1) * 100 + 0.5) / 100
					if slot.lastPillHpF ~= f then
						slot.pillHpFill.Size = UDim2.new(f, -2, 0, 2)
						local hpCol = (f > 0.55) and Color3.fromRGB(52, 211, 153)
							or ((f > 0.25) and Color3.fromRGB(250, 204, 21) or Color3.fromRGB(244, 63, 94))
						slot.pillHpFill.BackgroundColor3 = hpCol
						slot.lastPillHpF = f
					end
					if not slot.lastPillHpVis then
						slot.pillHpBg.Visible = true
						slot.lastPillHpVis = true
					end
				elseif slot.lastPillHpVis then
					slot.pillHpBg.Visible = false
					slot.lastPillHpVis = false
				end

				if curLift >= 12 then
					local leadTop = anchorY + 1
					local leadLen = math.max(4, (baseY + 2) - leadTop)
					if slot.lastLeadX ~= spX or slot.lastLeadY ~= leadTop or slot.lastLeadH ~= leadLen then
						slot.leader.Position = UDim2.fromOffset(spX, leadTop)
						slot.leader.Size = UDim2.fromOffset(1, leadLen)
						slot.pip.Position = UDim2.fromOffset(spX, baseY + 2)
						slot.lastLeadX, slot.lastLeadY, slot.lastLeadH = spX, leadTop, leadLen
					end
					if slot.lastLeadCol ~= col then
						slot.leader.BackgroundColor3 = col
						slot.pip.BackgroundColor3 = col
						slot.lastLeadCol = col
					end
					if not slot.lastLeaderVis then
						slot.leader.Visible = true
						slot.pip.Visible = true
						slot.lastLeaderVis = true
					end
				elseif slot.lastLeaderVis then
					slot.leader.Visible = false
					slot.pip.Visible = false
					slot.lastLeaderVis = false
				end

				if not slot.lastPillVis then
					slot.pill.Visible = true
					slot.lastPillVis = true
				end
				if slot.lastNameVis then
					slot.name.Visible = false
					slot.lastNameVis = false
				end
			else
				if slot.lastLeaderVis then
					slot.leader.Visible = false
					slot.pip.Visible = false
					slot.lastLeaderVis = false
				end
				if slot.lastNameText ~= titlePlain then
					slot.name.Text = titlePlain
					slot.lastNameText = titlePlain
				end
				if slot.lastNameCol ~= col then
					slot.name.TextColor3 = col
					slot.lastNameCol = col
				end
				if slot.lastNameX ~= spX or slot.lastNameY ~= anchorY then
					slot.name.Position = UDim2.fromOffset(spX, anchorY)
					slot.lastNameX, slot.lastNameY = spX, anchorY
				end
				if not slot.lastNameVis then
					slot.name.Visible = true
					slot.lastNameVis = true
				end
				if slot.lastPillVis then
					slot.pill.Visible = false
					slot.lastPillVis = false
				end
			end
		else
			if slot.lastPillVis then slot.pill.Visible = false; slot.lastPillVis = false end
			if slot.lastLeaderVis then slot.leader.Visible = false; slot.pip.Visible = false; slot.lastLeaderVis = false end
			if slot.lastNameVis then slot.name.Visible = false; slot.lastNameVis = false end
		end

		if hpFrac and S.esp.healthBar and showBox then
			local f = math.floor(math.clamp(hpFrac, 0, 1) * 100 + 0.5) / 100
			local hx = leftX - 6
			if slot.lastHpX ~= hx or slot.lastHpY ~= topY then
				slot.hpBg.Position = UDim2.fromOffset(hx, topY)
				slot.lastHpX, slot.lastHpY = hx, topY
			end
			if slot.lastHpH ~= scaleH then
				slot.hpBg.Size = UDim2.fromOffset(3, scaleH)
				slot.lastHpH = scaleH
			end
			if slot.lastHpF ~= f then
				slot.hpFill.Size = UDim2.fromScale(1, f)
				slot.hpFill.BackgroundColor3 = Color3.fromRGB(math.floor(245 * (1 - f)), math.floor(215 * f), 85)
				slot.lastHpF = f
			end
			if not slot.lastHpVis then
				slot.hpBg.Visible = true
				slot.lastHpVis = true
			end
		elseif slot.lastHpVis then
			slot.hpBg.Visible = false
			slot.lastHpVis = false
		end

		if S.esp.tracers then
			local fx, fy = cam.ViewportSize.X * 0.5, cam.ViewportSize.Y - 12
			local dx, dy = spX - fx, spY - fy
			local len = math.floor(math.sqrt(dx * dx + dy * dy) + 0.5)
			local mx = math.floor((fx + spX) * 0.5 + 0.5)
			local my = math.floor((fy + spY) * 0.5 + 0.5)
			local rot = math.floor(math.deg(math.atan2(dy, dx)) * 10 + 0.5) / 10
			if slot.lastTrX ~= mx or slot.lastTrY ~= my then
				slot.tracer.Position = UDim2.fromOffset(mx, my)
				slot.lastTrX, slot.lastTrY = mx, my
			end
			if slot.lastTrLen ~= len then
				slot.tracer.Size = UDim2.fromOffset(len, 1.2)
				slot.lastTrLen = len
			end
			if slot.lastTrRot ~= rot then
				slot.tracer.Rotation = rot
				slot.lastTrRot = rot
			end
			if slot.lastTrCol ~= col then
				slot.tracer.BackgroundColor3 = col
				slot.lastTrCol = col
			end
			if not slot.lastTracerVis then
				slot.tracer.Visible = true
				slot.lastTracerVis = true
			end
		elseif slot.lastTracerVis then
			slot.tracer.Visible = false
			slot.lastTracerVis = false
		end
	end

	-- ========================================================================
	-- 4A-INTEL. PLAYER WEALTH, WEAPON TIER, PASSIVE 80M BAG SNIFFER & GUIDE ARROW
	-- ========================================================================
	if type(S.advEsp) ~= "table" then
		S.advEsp = {}
	end

	local TIER_RANK = { Z = 5, S = 4, A = 3, B = 2, C = 1 }
	local _wtCache = nil
	local _itemMapCache = nil
	local _zsByDisplayLower = nil

	local function ensureGearCatalogs()
		if not _wtCache then
			local wt = LS.shared("WeaponTiers")
			if type(wt) == "table" and type(wt.ItemTier) == "table" then
				_wtCache = wt.ItemTier
			end
		end
		if not _itemMapCache then
			local idMod = LS.shared("ItemData")
			if type(idMod) == "table" and type(idMod.Items) == "table" then
				_itemMapCache = idMod.Items
			end
		end
		if (not _zsByDisplayLower) and _wtCache and _itemMapCache then
			_zsByDisplayLower = {}
			local function indexTierItem(itemId, tier, def)
				if tier == "Z" or tier == "S" then
					local dName = (type(def) == "table" and type(def.name) == "string" and def.name ~= "") and def.name or itemId
					_zsByDisplayLower[dName:lower()] = { id = itemId, name = dName, tier = tier }
				end
			end
			for itemId, tier in pairs(_wtCache) do
				indexTierItem(itemId, tier, _itemMapCache[itemId])
			end
			-- Patch 3.3 Event Z/S weapons resolve via WeaponTiers.ItemTier metatable (__index -> def.eventTier), which pairs() skips.
			for itemId, def in pairs(_itemMapCache) do
				if type(def) == "table" and def.weaponType then
					local evTier = _wtCache[itemId] or (type(def.eventTier) == "string" and def.eventTier ~= "C" and def.eventTier or nil)
					if evTier == "Z" or evTier == "S" then
						indexTierItem(itemId, evTier, def)
					end
				end
			end
		end
		if type(setthreadidentity) == "function" then
			pcall(setthreadidentity, 8)
		end
		return _wtCache, _itemMapCache, _zsByDisplayLower
	end

	local function fmtColShort(n)
		n = math.max(0, math.floor(tonumber(n) or 0))
		if n >= 1000000 then
			return ("%.2fM"):format(n / 1000000):gsub("%.?0+M$", "M")
		elseif n >= 10000 then
			return ("%.1fk"):format(n / 1000):gsub("%.0k$", "k")
		end
		local s = tostring(n)
		local k
		repeat s, k = s:gsub("^(-?%d+)(%d%d%d)", "%1,%2") until k == 0
		return s
	end

	local function fmtColCommas(n)
		local s = tostring(math.max(0, math.floor(tonumber(n) or 0)))
		local k
		repeat s, k = s:gsub("^(-?%d+)(%d%d%d)", "%1,%2") until k == 0
		return s
	end
	ClientCtx.fmtColShort = fmtColShort
	ClientCtx.fmtColCommas = fmtColCommas

	-- Passive 80-stud Workspace.WorldMenus sniffer (caches unequipped Z/S weapons & Cardinal Heart stacks when nearby players open inventory)
	local sniffedBagCache = {} -- [userId] = { cardinalCount = number, zsMap = { [id] = { name, tier } }, updatedAt = number }
	local function normalizeMirrorText(raw)
		if type(raw) ~= "string" or raw == "" then return "" end
		-- Strip Link Start UIStyle Six-Per-Em hair-spaces (U+2006) & UTF-8 multiplication sign (×)
		local clean = raw:gsub("\226\128\134", " "):gsub("\194\160", " "):gsub("\195\151", "x"):gsub("%s+", " ")
		return (clean:match("^%s*(.-)%s*$") or "")
	end

	spawnLoop("PassiveWorldMenuSniffer", function()
		if S.advEsp and S.advEsp.bagSniffer ~= false then
			local wm = Workspace:FindFirstChild("WorldMenus")
			if wm then
				local _, _, zsByDisp = ensureGearCatalogs()
				for _, menuPart in ipairs(wm:GetChildren()) do
					local pl = (menuPart.Name ~= LocalPlayer.Name) and Players:FindFirstChild(menuPart.Name) or nil
					if pl and tonumber(pl.UserId) then
						local uid = tonumber(pl.UserId)
						local foundCard = nil
						local foundZS = nil
						for _, d in ipairs(menuPart:GetDescendants()) do
							if d:IsA("TextLabel") or d:IsA("TextButton") then
								local txt = normalizeMirrorText(d.Text)
								if txt ~= "" and #txt <= 64 then
									local low = txt:lower()
									if low:find("cardinal heart", 1, true) then
										local qty = tonumber(low:match("x%s*(%d+)")) or 1
										-- Also inspect sibling TextLabels in the same item row for stack count (e.g. "x3" or "3")
										if qty == 1 and d.Parent then
											for _, sib in ipairs(d.Parent:GetChildren()) do
												if sib ~= d and sib:IsA("TextLabel") then
													local st = normalizeMirrorText(sib.Text):lower()
													local sq = tonumber(st:match("^x?%s*(%d+)$"))
													if sq and sq >= 1 and sq <= 99 then
														qty = sq
														break
													end
												end
											end
										end
										foundCard = math.max(foundCard or 0, qty)
									elseif zsByDisp then
										for keyLow, spec in pairs(zsByDisp) do
											if low == keyLow or low:find(keyLow, 1, true) then
												foundZS = foundZS or {}
												foundZS[spec.id] = spec
											end
										end
									end
								end
							end
						end
						if foundCard or foundZS then
							local rec = sniffedBagCache[uid] or { cardinalCount = 0, zsMap = {}, updatedAt = 0 }
							if foundCard and foundCard > rec.cardinalCount then
								rec.cardinalCount = foundCard
							end
							if foundZS then
								for id, spec in pairs(foundZS) do
									rec.zsMap[id] = spec
								end
							end
							rec.updatedAt = os.clock()
							sniffedBagCache[uid] = rec
						end
					end
				end
			end
		end
		task.wait(0.85)
	end)

	local function getPlayerIntel(pl)
		if not pl then return nil end
		local wtMap, itemMap = ensureGearCatalogs()
		local col = math.max(0, math.floor(tonumber(pl:GetAttribute("Col")) or 0))
		local lv = tonumber(pl:GetAttribute("Level")) or 1
		local lives = tonumber(pl:GetAttribute("Lives"))
		local device = tostring(pl:GetAttribute("Device") or "")
		local karma = tostring(pl:GetAttribute("Karma") or "green")
		local bossRoom = pl:GetAttribute("BossRoom")

		local eqId = tostring(pl:GetAttribute("WeaponId") or "")
		local seenWeapons = {}
		local bestId, bestName, bestTier, bestRank = "", "", nil, 0
		local zsCount = 0

		local function considerWeapon(itemId)
			if type(itemId) ~= "string" or itemId == "" or seenWeapons[itemId] then return end
			local def = itemMap and itemMap[itemId]
			if def and not def.weaponType and itemId ~= eqId then return end
			seenWeapons[itemId] = true
			local tier = (wtMap and wtMap[itemId])
				or (type(def) == "table" and def.weaponType and type(def.eventTier) == "string" and def.eventTier ~= "C" and def.eventTier or nil)
			local rank = (tier and TIER_RANK[tier]) or 0
			if tier == "Z" or tier == "S" then
				zsCount = zsCount + 1
			end
			local dName = (type(def) == "table" and type(def.name) == "string" and def.name ~= "") and def.name or itemId
			if bestId == "" or rank > bestRank then
				bestId = itemId
				bestName = dName
				bestTier = tier
				bestRank = rank
			end
		end

		if eqId ~= "" then
			considerWeapon(eqId)
		end

		local hasCardinal = false
		local cardinalCount = 0
		local hotbarRaw = tostring(pl:GetAttribute("Hotbar") or "")
		if hotbarRaw ~= "" then
			for itemId in hotbarRaw:gmatch("item:[^:,]+:([%w_]+)") do
				if itemId == "LifeCrystal" then
					hasCardinal = true
					cardinalCount = math.max(cardinalCount, 1)
				else
					considerWeapon(itemId)
				end
			end
		end

		local uid = tonumber(pl.UserId)
		local sniff = uid and sniffedBagCache[uid] or nil
		local bagOnlyZS = false
		if sniff then
			if (sniff.cardinalCount or 0) > 0 then
				hasCardinal = true
				cardinalCount = math.max(cardinalCount, sniff.cardinalCount)
			end
			for id, spec in pairs(sniff.zsMap or {}) do
				if not seenWeapons[id] then
					bagOnlyZS = true
					considerWeapon(id)
				end
			end
		end

		return {
			col           = col,
			level         = lv,
			lives         = lives,
			device        = device,
			karma         = karma,
			bossRoom      = bossRoom,
			weaponId      = bestId,
			weaponName    = bestName,
			tier          = bestTier,
			tierRank      = bestRank,
			zsCount       = zsCount,
			bagSniffedZS  = bagOnlyZS,
			hasCardinal   = hasCardinal,
			cardinalCount = cardinalCount,
		}
	end
	ClientCtx.getPlayerIntel = getPlayerIntel

	local lastKnownWorldPos = {} -- [userId] = Vector3 (preserves guide/distance when distant active players stream out)

	local function isActiveWorldPlayer(pl)
		return pl ~= nil
			and pl ~= LocalPlayer
			and pl:GetAttribute("DevHidden") ~= true
			and pl:GetAttribute("TitleScreen") ~= true
			and pl:GetAttribute("InWorld") == true
			and pl:GetAttribute("IntroPlaying") ~= true
	end

	local function getPlayerWorldPos(pl)
		if not pl then return nil, false end
		local uid = tonumber(pl.UserId)
		if pl:GetAttribute("TitleScreen") == true or pl:GetAttribute("InWorld") ~= true then
			if uid then lastKnownWorldPos[uid] = nil end
			return nil, false
		end
		local ch = pl.Character
		local pos = nil
		if ch then
			local hrp = ch:FindFirstChild("HumanoidRootPart")
			if hrp then
				pos = hrp.Position
			else
				local okP, pv = pcall(ch.GetPivot, ch)
				if okP and typeof(pv) == "CFrame" then
					pos = pv.Position
				end
			end
		end
		if pos then
			if isPreviewBoxPos(pos) then
				return nil, false
			end
			if uid then lastKnownWorldPos[uid] = pos end
			return pos, false
		end
		if uid and lastKnownWorldPos[uid] then
			return lastKnownWorldPos[uid], true
		end
		return nil, false
	end

	function ClientCtx.getServerRichestList(maxRows)
		local cam = Workspace.CurrentCamera
		local myHrp = getHRP()
		local refPos = (myHrp and myHrp.Position) or (cam and cam.CFrame.Position) or Vector3.zero
		local rows = {}
		for _, pl in ipairs(Players:GetPlayers()) do
			if isActiveWorldPlayer(pl) then
				if not (type(ClientCtx.getStaffReason) == "function" and ClientCtx.getStaffReason(pl) ~= nil) then
					local pos, isApprox = getPlayerWorldPos(pl)
					if pos then
						local intel = getPlayerIntel(pl)
						local dist = math.floor((pos - refPos).Magnitude)
						rows[#rows + 1] = {
							player   = pl,
							userId   = pl.UserId,
							name     = tostring(pl.DisplayName or pl.Name),
							rawName  = tostring(pl.Name),
							intel    = intel,
							col      = intel and intel.col or 0,
							dist     = dist,
							approx   = isApprox == true,
						}
					end
				end
			end
		end
		table.sort(rows, function(a, b)
			if a.col ~= b.col then return a.col > b.col end
			local ar = (a.intel and a.intel.tierRank) or 0
			local br = (b.intel and b.intel.tierRank) or 0
			if ar ~= br then return ar > br end
			return a.dist < b.dist
		end)
		local cap = tonumber(maxRows) or 6
		if #rows > cap then
			for i = cap + 1, #rows do rows[i] = nil end
		end
		if type(setthreadidentity) == "function" then
			pcall(setthreadidentity, 8)
		end
		return rows
	end

	local function resolveAdvPlayerColor(intel, richThresh)
		if intel.tier == "Z" or intel.hasCardinal then
			return Color3.fromRGB(235, 45, 105) -- Z-Tier / Cardinal Crimson
		elseif intel.tier == "S" or intel.col >= richThresh then
			return Color3.fromRGB(250, 204, 21) -- Rich / S-Tier Gold
		elseif intel.tier == "A" then
			return Color3.fromRGB(168, 85, 247) -- A-Tier Violet
		elseif intel.karma == "red" then
			return Color3.fromRGB(249, 115, 22) -- Red Player Outlaw
		end
		return Color3.fromRGB(96, 165, 250)     -- Standard Clean Sky Blue
	end

	-- Directional Guide Arrow HUD (click any Richest Player row to toggle live guide chevron + pill)
	local GuideState = { targetPlayer = nil }
	ClientCtx.GuideState = GuideState

	local guideGui = Instance.new("ScreenGui")
	guideGui.Name = "ClientGuideGui"
	guideGui.ResetOnSpawn = false
	guideGui.IgnoreGuiInset = true
	guideGui.DisplayOrder = 105
	pcall(function() guideGui:SetAttribute("FluffyOwner", "LinkStart") end)
	do
		local parentRoot = CoreGui
		if type(gethui) == "function" then
			local okH, hui = pcall(gethui)
			if okH and hui then parentRoot = hui end
		end
		guideGui.Parent = parentRoot
	end

	local guideAnchor = Instance.new("Frame")
	guideAnchor.Name = "GuideAnchor"
	guideAnchor.Size = UDim2.fromOffset(28, 28)
	guideAnchor.AnchorPoint = Vector2.new(0.5, 0.5)
	guideAnchor.BackgroundColor3 = Color3.fromRGB(10, 11, 15)
	guideAnchor.BackgroundTransparency = 0.16
	guideAnchor.BorderSizePixel = 0
	guideAnchor.Visible = false
	guideAnchor.Parent = guideGui
	Instance.new("UICorner", guideAnchor).CornerRadius = UDim.new(1, 0)
	local gaRing = Instance.new("UIStroke", guideAnchor)
	gaRing.Thickness = 1
	gaRing.Transparency = 0.85
	gaRing.Color = Color3.fromRGB(255, 255, 255)

	local chevronWrap = Instance.new("Frame")
	chevronWrap.Size = UDim2.fromOffset(18, 18)
	chevronWrap.AnchorPoint = Vector2.new(0.5, 0.5)
	chevronWrap.Position = UDim2.fromScale(0.5, 0.5)
	chevronWrap.BackgroundTransparency = 1
	chevronWrap.Parent = guideAnchor

	local wingL = Instance.new("Frame")
	wingL.Size = UDim2.fromOffset(2, 9)
	wingL.AnchorPoint = Vector2.new(0.5, 0)
	wingL.Position = UDim2.new(0.5, -2.5, 0, 4)
	wingL.Rotation = 35
	wingL.BorderSizePixel = 0
	wingL.BackgroundColor3 = Color3.fromRGB(250, 204, 21)
	wingL.Parent = chevronWrap
	Instance.new("UICorner", wingL).CornerRadius = UDim.new(1, 0)

	local wingR = Instance.new("Frame")
	wingR.Size = UDim2.fromOffset(2, 9)
	wingR.AnchorPoint = Vector2.new(0.5, 0)
	wingR.Position = UDim2.new(0.5, 2.5, 0, 4)
	wingR.Rotation = -35
	wingR.BorderSizePixel = 0
	wingR.BackgroundColor3 = Color3.fromRGB(250, 204, 21)
	wingR.Parent = chevronWrap
	Instance.new("UICorner", wingR).CornerRadius = UDim.new(1, 0)

	local guidePill = Instance.new("Frame")
	guidePill.AutomaticSize = Enum.AutomaticSize.X
	guidePill.Size = UDim2.fromOffset(0, 22)
	guidePill.AnchorPoint = Vector2.new(0.5, 0)
	guidePill.Position = UDim2.new(0.5, 0, 1, 5)
	guidePill.BackgroundColor3 = Color3.fromRGB(10, 11, 15)
	guidePill.BackgroundTransparency = 0.14
	guidePill.BorderSizePixel = 0
	guidePill.Parent = guideAnchor
	Instance.new("UICorner", guidePill).CornerRadius = UDim.new(0, 6)
	local gpPad = Instance.new("UIPadding", guidePill)
	gpPad.PaddingLeft = UDim.new(0, 9)
	gpPad.PaddingRight = UDim.new(0, 9)
	local gpStroke = Instance.new("UIStroke", guidePill)
	gpStroke.Thickness = 1
	gpStroke.Transparency = 0.87
	gpStroke.Color = Color3.fromRGB(255, 255, 255)

	local guideLbl = Instance.new("TextLabel")
	guideLbl.AutomaticSize = Enum.AutomaticSize.X
	guideLbl.Size = UDim2.fromScale(0, 1)
	guideLbl.BackgroundTransparency = 1
	guideLbl.Font = Enum.Font.GothamMedium
	guideLbl.RichText = true
	guideLbl.TextSize = 11
	guideLbl.TextColor3 = Color3.fromRGB(244, 245, 248)
	guideLbl.Text = ""
	guideLbl.Parent = guidePill

	function ClientCtx.setGuideTarget(pl)
		if pl and GuideState.targetPlayer == pl then
			GuideState.targetPlayer = nil
			guideAnchor.Visible = false
			return nil
		end
		GuideState.targetPlayer = pl
		if not pl then
			guideAnchor.Visible = false
		end
		return pl
	end

	function ClientCtx.clearGuideTarget()
		GuideState.targetPlayer = nil
		guideAnchor.Visible = false
	end

	regConn(Players.PlayerRemoving:Connect(function(pl)
		if GuideState.targetPlayer == pl then
			ClientCtx.clearGuideTarget()
		end
		if pl and tonumber(pl.UserId) then
			local uid = tonumber(pl.UserId)
			sniffedBagCache[uid] = nil
			lastKnownWorldPos[uid] = nil
		end
	end))

	regCleanup(function()
		GuideState.targetPlayer = nil
		pcall(function() guideGui:Destroy() end)
	end)

	regConn(RunService.RenderStepped:Connect(function()
		if not isAliveEpoch() then return end
		local tpl = GuideState.targetPlayer
		if not tpl or tpl.Parent ~= Players then
			if guideAnchor.Visible then guideAnchor.Visible = false end
			GuideState.targetPlayer = nil
			return
		end
		local cam = Workspace.CurrentCamera
		local tPos = getPlayerWorldPos(tpl)
		if not (cam and tPos) then
			if guideAnchor.Visible then guideAnchor.Visible = false end
			return
		end

		local myHrp = getHRP()
		local refPos = (myHrp and myHrp.Position) or cam.CFrame.Position
		local dist = math.floor((tPos - refPos).Magnitude)
		local intel = getPlayerIntel(tpl)
		local richThresh = tonumber(S.advEsp and S.advEsp.richCol) or 10000
		local accent = intel and resolveAdvPlayerColor(intel, richThresh) or Color3.fromRGB(250, 204, 21)

		wingL.BackgroundColor3 = accent
		wingR.BackgroundColor3 = accent

		local colTxt = fmtColShort(intel and intel.col or (tonumber(tpl:GetAttribute("Col")) or 0))
		local pNameSafe = tostring(tpl.DisplayName or tpl.Name):gsub("[<>&]", "")
		local roomSuffix = (intel and intel.bossRoom) and " · Boss" or ""
		guideLbl.Text = ("<b>%s</b>  <font color=\"#FACC15\">%sc</font> <font color=\"#8C92A4\">· %dm%s</font>"):format(pNameSafe, colTxt, dist, roomSuffix)

		local vp = cam.ViewportSize
		local cx, cy = vp.X * 0.5, vp.Y * 0.5
		local sp, _ = cam:WorldToViewportPoint(tPos + Vector3.new(0, 3.4, 0))
		local inFront = sp.Z > 0
		local margin = 56
		if inFront and sp.X >= margin and sp.X <= (vp.X - margin) and sp.Y >= margin and sp.Y <= (vp.Y - margin) then
			-- On-screen: float directly above target pointing downward
			guideAnchor.Position = UDim2.fromOffset(sp.X, math.max(36, sp.Y - 22))
			chevronWrap.Rotation = 180
			guidePill.AnchorPoint = Vector2.new(0.5, 1)
			guidePill.Position = UDim2.new(0.5, 0, 0, -3)
		else
			-- Off-screen or behind camera (right-handed Camera.CFrame: +X right, +Y up, -Z forward)
			local dx, dy
			if inFront then
				dx = sp.X - cx
				dy = sp.Y - cy
			else
				local rel = cam.CFrame:PointToObjectSpace(tPos)
				dx = rel.X
				dy = -rel.Y
			end
			local mag = math.sqrt(dx * dx + dy * dy)
			local ux, uy = 0, 1
			if mag > 1e-3 then
				ux, uy = dx / mag, dy / mag
			end
			local orbitR = math.clamp(math.min(vp.X, vp.Y) * 0.24, 108, 175)
			local ax = cx + ux * orbitR
			local ay = cy + uy * orbitR
			guideAnchor.Position = UDim2.fromOffset(ax, ay)
			chevronWrap.Rotation = math.deg(math.atan2(ux, -uy))
			if uy > 0.35 then
				guidePill.AnchorPoint = Vector2.new(0.5, 1)
				guidePill.Position = UDim2.new(0.5, 0, 0, -4)
			else
				guidePill.AnchorPoint = Vector2.new(0.5, 0)
				guidePill.Position = UDim2.new(0.5, 0, 1, 4)
			end
		end
		guideAnchor.Visible = true
	end))

	-- Throttled caches for static world markers (NPCs & BossDoors) and Tameable mob lookup
	local cachedNpcMarkers = {}
	local lastNpcScanAt = 0
	local cachedBossDoors = {}
	local lastBossDoorScanAt = 0
	local tameMobSet = nil

	local function getTameMobSet()
		if tameMobSet then return tameMobSet end
		local cat = ClientCtx.TameCatalog
		if type(cat) == "table" and #cat > 0 then
			tameMobSet = {}
			for _, e in ipairs(cat) do
				if type(e) == "table" and type(e.mobId) == "string" then
					tameMobSet[e.mobId] = e
				end
			end
		end
		return tameMobSet
	end

	local function refreshNpcMarkers(now)
		if (now - lastNpcScanAt) < 0.75 then return cachedNpcMarkers end
		lastNpcScanAt = now
		table.clear(cachedNpcMarkers)
		local nd = LS.shared("NPCData")
		local vd = LS.shared("VillagerData")
		if type(nd) ~= "table" or type(vd) ~= "table" then return cachedNpcMarkers end
		local curFloor = type(ClientCtx.getCurrentFloor) == "function" and ClientCtx.getCurrentFloor() or 1
		local myFaction = tostring(LocalPlayer:GetAttribute("Faction") or "")
		local vs = LS.ps("VillagerState")
		local vPosTbl = type(vs) == "table" and type(vs.positions) == "table" and vs.positions or nil
		for townName, town in pairs(vd) do
			if type(town) == "table" and type(town.villagers) == "table" and (tonumber(town.floor) or 1) == curFloor then
				local tFac = type(town.faction) == "string" and town.faction or ""
				local hostile = (myFaction ~= "" and tFac ~= "" and tFac ~= myFaction)
				if not hostile then
					for _, v in ipairs(town.villagers) do
						local nId = type(v) == "table" and v.id or nil
						local def = nId and nd[nId]
						if type(def) == "table" then
							local isSmith = def.smith == true
							local isBazaar = type(def.title) == "string" and def.title:lower():find("bazaar", 1, true) ~= nil
							if isSmith or isBazaar then
								local pos = vPosTbl and vPosTbl[nId]
								if typeof(pos) ~= "Vector3" then
									local cv = Workspace:FindFirstChild("ClientVillagers")
									local m = cv and cv:FindFirstChild(nId)
									if m and m:IsA("PVInstance") then pos = m:GetPivot().Position end
								end
								if typeof(pos) == "Vector3" then
									cachedNpcMarkers[#cachedNpcMarkers + 1] = {
										id = nId,
										pos = pos,
										label = isBazaar and ("[BAZAAR] " .. tostring(def.name or nId)) or ("[SMITH] " .. tostring(def.name or nId)),
										col = isBazaar and Color3.fromRGB(45, 212, 191) or Color3.fromRGB(251, 146, 60),
									}
								end
							end
						end
					end
				end
			end
		end
		return cachedNpcMarkers
	end

	local function refreshBossDoorMarkers(now)
		if (now - lastBossDoorScanAt) < 0.75 then return cachedBossDoors end
		lastBossDoorScanAt = now
		table.clear(cachedBossDoors)
		for _, bd in ipairs(CollectionService:GetTagged("BossDoor")) do
			if bd:IsA("PVInstance") and bd.Parent then
				local okP, cf = pcall(function() return bd:GetPivot() end)
				if okP and typeof(cf) == "CFrame" then
					cachedBossDoors[#cachedBossDoors + 1] = { inst = bd, pos = cf.Position, label = "[BOSS DOOR]" }
				end
			end
		end
		return cachedBossDoors
	end

	-- Decoupled ~5Hz entity snapshot cache (avoids scanning workspace, attributes & strings 240x/sec!)
	local espSnapshot = {}
	local lastSnapshotAt = 0
	local lastSnapshotSig = ""
	local espHidden = true
	local lastEspPrune = 0
	local lastEspRenderAt = 0

	local function computeEspSig()
		local e = S.esp
		local a = S.advEsp or {}
		return table.concat({
			e.mobs and "1" or "0", e.bosses and "1" or "0", e.players and "1" or "0", e.tameables and "1" or "0",
			e.ores and "1" or "0", e.trees and "1" or "0", e.herbs and "1" or "0", e.chests and "1" or "0",
			e.gathering and "1" or "0", e.drops and "1" or "0", e.deathBags and "1" or "0", e.npcs and "1" or "0",
			e.bossDoors and "1" or "0", e.compactMode and "1" or "0", e.chams and "1" or "0",
			tostring(tonumber(e.maxDist) or 600), tostring(tonumber(e.maxEntities) or 40),
			a.enabled and "1" or "0", a.showCol and "1" or "0", a.showWeapon and "1" or "0",
			a.showCardinal and "1" or "0", a.showDevice and "1" or "0", a.showChams and "1" or "0", a.showBoxes and "1" or "0",
			tostring(a.filterMode or ""), tostring(tonumber(a.richCol) or 10000), tostring(tonumber(a.maxDist) or 1200),
		})
	end

	local function rebuildEspSnapshot(frameNow, refPos, maxD, compact)
		table.clear(espSnapshot)
		local maxMobs = math.clamp(math.floor(tonumber(S.esp.maxEntities) or 40), 10, 120)

		-- 1. Bosses, Tameables & Mobs (sorted nearest-first & capped to maxEntities to keep 200+ FPS!)
		if S.esp.mobs or S.esp.bosses or S.esp.tameables then
			local tSet = S.esp.tameables and getTameMobSet() or nil
			local allMobs = getAllMobs(maxD)
			local prioCands, regCands = {}, {}
			for _, h in ipairs(allMobs) do
				if isMobAlive(h) then
					local cf = getMobCF(h)
					if cf then
						local dist = (cf.Position - refPos).Magnitude
						if dist <= maxD then
							local boss = isBossModel(h)
							local mId = type(ClientCtx.getMobId) == "function" and ClientCtx.getMobId(h) or h:GetAttribute("MobId")
							local isTame = (tSet ~= nil and type(mId) == "string" and tSet[mId] ~= nil)
							local showAsBoss = boss and S.esp.bosses
							local showAsTame = (not showAsBoss) and isTame and S.esp.tameables
							local showAsMob = (not showAsBoss) and (not showAsTame) and (not boss) and S.esp.mobs
							if showAsBoss or showAsTame or showAsMob then
								local entry = { h = h, dist = dist, showAsBoss = showAsBoss, showAsTame = showAsTame }
								if showAsBoss or showAsTame then
									prioCands[#prioCands + 1] = entry
								else
									regCands[#regCands + 1] = entry
								end
							end
						end
					end
				end
			end
			if #regCands > maxMobs then
				table.sort(regCands, function(a, b) return a.dist < b.dist end)
			end
			local function appendMobEntry(c)
				local h = c.h
				local hp, maxHp = getMobHP(h)
				local frac = (maxHp > 0) and (hp / maxHp) or 1
				local lv = h:GetAttribute("Level") or h:GetAttribute("MobLevel")
				local dName = getMobDisplayName(h)
				local lbl, col, chamM, forceC
				if c.showAsBoss then
					local tag = (h:GetAttribute("Miniboss") == true) and "[MINI] " or "[BOSS] "
					lbl = tag .. (lv and ("Lv." .. tostring(lv) .. " ") or "") .. dName
					col = Color3.fromRGB(251, 191, 36)
					chamM = h:IsA("Model") and h or nil
					forceC = S.esp.chams
				elseif c.showAsTame then
					local isFriendly = h:GetAttribute("Friendly") == true
					local tag = isFriendly and "[FRIENDLY] " or "[TAME] "
					lbl = tag .. dName
					col = isFriendly and Color3.fromRGB(244, 114, 182) or Color3.fromRGB(56, 189, 248)
					chamM = (isFriendly and h:IsA("Model")) and h or nil
					forceC = isFriendly and S.esp.chams
				else
					lbl = (lv and ("Lv." .. tostring(lv) .. " ") or "") .. dName
					col = Color3.fromRGB(248, 113, 113)
					chamM = nil
					forceC = false
				end
				espSnapshot[#espSnapshot + 1] = {
					kind = "mob", key = h, inst = h, label = lbl, col = col,
					hpFrac = frac, chamM = chamM, forceC = forceC, hideBox = false,
				}
			end
			for i = 1, #prioCands do appendMobEntry(prioCands[i]) end
			for i = 1, math.min(#regCands, maxMobs) do appendMobEntry(regCands[i]) end
		end

		-- 2A. Blatant Advanced Player ESP (frameless tactical layout with Col, Z/S/A Weapon, Hotbar, Cardinal & Crowd LOD)
		local advDrawnPlayers = nil
		if S.advEsp and S.advEsp.enabled then
			advDrawnPlayers = {}
			local advMaxD = tonumber(S.advEsp.maxDist) or 1200
			local richThresh = tonumber(S.advEsp.richCol) or 10000
			local fMode = tostring(S.advEsp.filterMode or "All Players")
			for _, pl in ipairs(Players:GetPlayers()) do
				if isActiveWorldPlayer(pl) and pl.Character then
					local ph = pl.Character:FindFirstChild("HumanoidRootPart")
					local phum = pl.Character:FindFirstChildOfClass("Humanoid")
					if ph and phum and phum.Health > 0 and not isPreviewBoxPos(ph.Position) then
						local dist = (ph.Position - refPos).Magnitude
						if dist <= advMaxD then
							local intel = getPlayerIntel(pl)
							local passFilter = true
							if fMode == "Z/S Tier & Cardinal Only" then
								passFilter = (intel.tier == "Z" or intel.tier == "S" or intel.hasCardinal)
							elseif fMode == "Rich / A+ Tier Only" then
								passFilter = (intel.col >= richThresh or intel.tierRank >= 3 or intel.hasCardinal)
							end
							if passFilter then
								advDrawnPlayers[pl] = true
								local frac = (phum.MaxHealth > 0) and (phum.Health / phum.MaxHealth) or 1
								local pNameRaw = tostring(pl.DisplayName or pl.Name)
								local pNameSafe = pNameRaw:gsub("[<>&]", "")
								local titlePlain = ("%s Lv.%d"):format(pNameRaw, intel.level)
								local titleRich = ("<b>%s</b> <font color=\"#94A3B8\">Lv.%d</font>"):format(pNameSafe, intel.level)

								local richParts = {}
								local plainParts = {}
								local compactRichParts = { pNameSafe }
								local compactPlainParts = { pNameRaw }

								local valRank = 0
								if intel.tier == "Z" or intel.hasCardinal then
									valRank = 4
								elseif intel.tier == "S" or intel.col >= richThresh then
									valRank = 3
								elseif intel.tier == "A" or intel.karma == "red" then
									valRank = 2
								end

								if S.advEsp.showCardinal ~= false and intel.hasCardinal then
									local cTag = (intel.cardinalCount > 1) and ("Cardinal x" .. tostring(intel.cardinalCount)) or "Cardinal"
									richParts[#richParts + 1] = ("<font color=\"#FB7185\"><b>%s</b></font>"):format(cTag)
									plainParts[#plainParts + 1] = cTag
									compactRichParts[#compactRichParts + 1] = "<font color=\"#FB7185\"><b>♥</b></font>"
									compactPlainParts[#compactPlainParts + 1] = "H"
								end
								if S.advEsp.showWeapon ~= false and intel.weaponName ~= "" then
									local wSafe = intel.weaponName:gsub("[<>&]", "")
									local extraTag = (intel.zsCount > 1) and (" +" .. tostring(intel.zsCount - 1) .. "Z") or (intel.bagSniffedZS and " (Bag)" or "")
									local tierHex = (intel.tier == "Z" and "#FB7185")
										or (intel.tier == "S" and "#FBBF24")
										or (intel.tier == "A" and "#C084FC")
										or (intel.tier == "B" and "#60A5FA")
										or "#94A3B8"
									if intel.tier then
										richParts[#richParts + 1] = ("<font color=\"%s\"><b>%s</b> %s%s</font>"):format(tierHex, intel.tier, wSafe, extraTag)
										plainParts[#plainParts + 1] = intel.tier .. " " .. wSafe .. extraTag
										if intel.tierRank >= 3 then
											compactRichParts[#compactRichParts + 1] = ("<font color=\"%s\"><b>[%s]</b></font>"):format(tierHex, intel.tier)
											compactPlainParts[#compactPlainParts + 1] = "[" .. intel.tier .. "]"
										end
									else
										richParts[#richParts + 1] = ("<font color=\"#94A3B8\">%s</font>"):format(wSafe)
										plainParts[#plainParts + 1] = wSafe
									end
								end
								if S.advEsp.showCol ~= false then
									local cShort = fmtColShort(intel.col) .. "c"
									local cHex = (intel.col >= richThresh) and "#FACC15" or ((intel.col >= 1500) and "#E2E8F0" or "#94A3B8")
									richParts[#richParts + 1] = ("<font color=\"%s\">%s</font>"):format(cHex, cShort)
									plainParts[#plainParts + 1] = cShort
									if intel.col >= math.min(2000, richThresh) then
										compactRichParts[#compactRichParts + 1] = ("<font color=\"%s\">%s</font>"):format(cHex, cShort)
										compactPlainParts[#compactPlainParts + 1] = cShort
									end
								end
								if S.advEsp.showCardinal ~= false and type(intel.lives) == "number" and intel.lives > 0 and intel.lives < 3 then
									local lTag = tostring(intel.lives) .. "L"
									richParts[#richParts + 1] = ("<font color=\"#F87171\">%s</font>"):format(lTag)
									plainParts[#plainParts + 1] = lTag
								end
								if S.advEsp.showDevice == true and intel.device ~= "" and intel.device ~= "PC" then
									local dTag = (intel.device == "Mobile") and "Mob" or intel.device:sub(1, 3):upper()
									richParts[#richParts + 1] = ("<font color=\"#94A3B8\">%s</font>"):format(dTag)
									plainParts[#plainParts + 1] = dTag
								end

								local pCol = resolveAdvPlayerColor(intel, richThresh)
								local wantCham = (S.advEsp.showChams == true)
								espSnapshot[#espSnapshot + 1] = {
									kind = "player", key = "P_" .. pl.UserId, inst = ph, pl = pl,
									label = titlePlain,
									titleRich = titleRich,
									compactRich = table.concat(compactRichParts, " "),
									compactPlain = table.concat(compactPlainParts, " "),
									subRich = table.concat(richParts, "<font color=\"#64748B\"> · </font>"),
									subPlain = table.concat(plainParts, " · "),
									valRank = valRank,
									col = pCol,
									hpFrac = frac, chamM = wantCham and pl.Character or nil,
									forceC = wantCham, hideBox = (S.advEsp.showBoxes ~= true),
									maxD = advMaxD, yOff = 2.6,
								}
							end
						end
					end
				end
			end
		end

		-- 2B. Regular Players ESP (clean frameless tactical tag, deduplicated from Advanced ESP)
		if (S.esp.enabled ~= false) and S.esp.players then
			local colPlr = Color3.fromRGB(147, 197, 253)
			for _, pl in ipairs(Players:GetPlayers()) do
				if isActiveWorldPlayer(pl) and (not (advDrawnPlayers and advDrawnPlayers[pl])) and pl.Character then
					local ph = pl.Character:FindFirstChild("HumanoidRootPart")
					local phum = pl.Character:FindFirstChildOfClass("Humanoid")
					if ph and phum and phum.Health > 0 and not isPreviewBoxPos(ph.Position) then
						local dist = (ph.Position - refPos).Magnitude
						if dist <= maxD then
							local frac = (phum.MaxHealth > 0) and (phum.Health / phum.MaxHealth) or 1
							local lv = pl:GetAttribute("Level")
							local pNameRaw = tostring(pl.DisplayName or pl.Name)
							local pNameSafe = pNameRaw:gsub("[<>&]", "")
							local lbl = pNameRaw .. (lv and (" Lv." .. tostring(lv)) or "")
							local tRich = lv and ("<b>%s</b> <font color=\"#94A3B8\">Lv.%s</font>"):format(pNameSafe, tostring(lv)) or ("<b>%s</b>"):format(pNameSafe)
							espSnapshot[#espSnapshot + 1] = {
								kind = "player", key = "P_" .. pl.UserId, inst = ph, pl = pl,
								label = lbl, titleRich = tRich,
								compactRich = pNameSafe, compactPlain = pNameRaw,
								col = colPlr,
								hpFrac = frac, chamM = pl.Character, forceC = false, hideBox = false, yOff = 2.4,
							}
						end
					end
				end
			end
		end

		-- 3. Death Bags
		if S.esp.deathBags then
			local db = Workspace:FindFirstChild("DeathBags")
			if db then
				local colBag = Color3.fromRGB(244, 63, 94)
				for _, bag in ipairs(db:GetChildren()) do
					local pos = bag:IsA("BasePart") and bag.Position or (bag:IsA("PVInstance") and bag:GetPivot().Position)
					if pos and (pos - refPos).Magnitude <= maxD then
						espSnapshot[#espSnapshot + 1] = {
							kind = "static", key = bag, pos = pos, label = "[DEATH BAG] " .. bag.Name, col = colBag,
							chamM = bag:IsA("Model") and bag or nil, forceC = S.esp.chams, hideBox = true,
						}
					end
				end
			end
		end

		-- 4A. Dedicated Ore & Tree ESP
		local gatherEspLayers = {
			{ enabled = S.esp.ores,  prefix = "[ORE] ",  specs = ClientCtx.ORE_SPECS,  targets = S.esp.oreTargets,  showPrice = S.esp.oreShowPrice,  showChams = S.esp.oreShowChams,  limit = 32 },
			{ enabled = S.esp.trees, prefix = "[TREE] ", specs = ClientCtx.WOOD_SPECS, targets = S.esp.treeTargets, showPrice = S.esp.treeShowPrice, showChams = S.esp.treeShowChams, limit = 28 },
		}
		local gatherDrawn = nil
		local taggedGather = nil
		local lsd = (S.esp.herbs or S.esp.chests or S.esp.gathering) and LS.shared("LifeSkillData") or nil
		local lsdNodes = lsd and (lsd.Nodes or lsd.nodes or lsd) or nil
		for _, layer in ipairs(gatherEspLayers) do
			if layer.enabled and type(layer.specs) == "table" then
				gatherDrawn = gatherDrawn or {}
				taggedGather = taggedGather or CollectionService:GetTagged("GatherNode")
				local mySkillLv = tonumber(LocalPlayer:GetAttribute((layer.specs == ClientCtx.WOOD_SPECS) and "LumberingSkill" or "MiningSkill")) or 0
				local mp = ClientCtx.MarketPrices and ClientCtx.MarketPrices.items
				local idata = (not compact) and layer.showPrice and LS.shared("ItemData") or nil
				local itemsTbl = idata and type(idata.Items) == "table" and idata.Items or nil
				local cands = {}
				for _, node in ipairs(taggedGather) do
					if node:IsA("Model") and node.Parent and node:GetAttribute("Depleted") ~= true then
						local nodeId = node:GetAttribute("Node")
						local spec = nodeId and layer.specs[nodeId]
						if spec and layer.targets and layer.targets[spec.key] == true then
							local pv = node:GetPivot()
							local dist = (pv.Position - refPos).Magnitude
							if dist <= maxD then
								cands[#cands + 1] = { node = node, pos = pv.Position, dist = dist, spec = spec }
							end
						end
					end
				end
				table.sort(cands, function(a, b)
					if math.abs(a.dist - b.dist) > 2 then return a.dist < b.dist end
					return a.spec.tier > b.spec.tier
				end)
				for i = 1, math.min(#cands, layer.limit) do
					local c = cands[i]
					gatherDrawn[c.node] = true
					local spec = c.spec
					local suffix = ""
					if (not compact) and layer.showPrice ~= false then
						local mInfo = mp and mp[spec.itemId]
						if mInfo and tonumber(mInfo.lowest) and mInfo.lowest > 0 then
							suffix = (" · ~%dc"):format(math.floor(mInfo.lowest))
						elseif itemsTbl and itemsTbl[spec.itemId] and tonumber(itemsTbl[spec.itemId].sell) then
							suffix = (" · %dc"):format(itemsTbl[spec.itemId].sell)
						end
					end
					if (not compact) and (spec.reqProf or 0) > mySkillLv then
						suffix = suffix .. (" [Lv.%d]"):format(spec.reqProf)
					end
					local dangerTag = type(ClientCtx.getNodeDangerTag) == "function" and ClientCtx.getNodeDangerTag(c.node) or nil
					if dangerTag then
						suffix = suffix .. (compact and " [!]" or (" [! " .. dangerTag .. "]"))
					end
					local wantCham = (S.esp.chams ~= false) and (layer.showChams ~= false)
					local drawCol = dangerTag and Color3.fromRGB(250, 204, 21) or spec.color
					espSnapshot[#espSnapshot + 1] = {
						kind = "static", key = c.node, pos = c.pos, label = (compact and "" or layer.prefix) .. spec.label .. suffix,
						col = drawCol, chamM = wantCham and c.node or nil, forceC = wantCham, hideBox = true,
					}
				end
			end
		end

		-- 4B. Herbs, Chests & Other Gather Nodes
		if S.esp.herbs or S.esp.chests or S.esp.gathering then
			taggedGather = taggedGather or CollectionService:GetTagged("GatherNode")
			local myAlch = tonumber(LocalPlayer:GetAttribute("AlchemySkill")) or 0
			local myLoot = tonumber(LocalPlayer:GetAttribute("LootingSkill")) or 0
			local hCands, cCands, gCands = {}, {}, {}
			for _, node in ipairs(taggedGather) do
				if node:IsA("Model") and node.Parent and node:GetAttribute("Depleted") ~= true and not (gatherDrawn and gatherDrawn[node]) then
					local nid = tostring(node:GetAttribute("Node") or node.Name)
					local def = type(lsdNodes) == "table" and lsdNodes[nid] or nil
					local sk = (type(def) == "table" and def.skill) or tostring(node:GetAttribute("Skill") or "")
					local pv = node:GetPivot()
					local dist = (pv.Position - refPos).Magnitude
					if dist <= maxD then
						if S.esp.chests and (sk == "Looting" or nid:find("Chest", 1, true)) then
							cCands[#cCands + 1] = { node = node, pos = pv.Position, dist = dist, nid = nid, prof = (type(def) == "table" and tonumber(def.proficiency)) or 0 }
						elseif S.esp.herbs and sk == "Alchemy" then
							hCands[#hCands + 1] = { node = node, pos = pv.Position, dist = dist, nid = nid, prof = (type(def) == "table" and tonumber(def.proficiency)) or 0 }
						elseif S.esp.gathering and sk ~= "Mining" and sk ~= "Lumbering" then
							gCands[#gCands + 1] = { node = node, pos = pv.Position, dist = dist, nid = nid }
						end
					end
				end
			end
			if #cCands > 0 then
				table.sort(cCands, function(a, b) return a.dist < b.dist end)
				local colC = Color3.fromRGB(245, 158, 11)
				for i = 1, math.min(#cCands, 20) do
					local c = cCands[i]
					local req = ((not compact) and c.prof > myLoot) and (" [Lv." .. c.prof .. "]") or ""
					espSnapshot[#espSnapshot + 1] = {
						kind = "static", key = c.node, pos = c.pos, label = "[CHEST] " .. c.nid .. req,
						col = colC, chamM = S.esp.chams and c.node or nil, forceC = S.esp.chams, hideBox = true,
					}
				end
			end
			if #hCands > 0 then
				table.sort(hCands, function(a, b) return a.dist < b.dist end)
				for i = 1, math.min(#hCands, 28) do
					local c = hCands[i]
					local req = ((not compact) and c.prof > myAlch) and (" [Lv." .. c.prof .. "]") or ""
					local col = (c.prof >= 70) and Color3.fromRGB(192, 132, 252) or Color3.fromRGB(52, 211, 153)
					espSnapshot[#espSnapshot + 1] = {
						kind = "static", key = c.node, pos = c.pos, label = (compact and "" or "[HERB] ") .. c.nid .. req,
						col = col, hideBox = true,
					}
				end
			end
			if #gCands > 0 then
				table.sort(gCands, function(a, b) return a.dist < b.dist end)
				local colG = Color3.fromRGB(52, 211, 153)
				for i = 1, math.min(#gCands, 25) do
					local c = gCands[i]
					espSnapshot[#espSnapshot + 1] = {
						kind = "static", key = c.node, pos = c.pos, label = c.nid, col = colG, hideBox = true,
					}
				end
			end
		end

		-- 5. Ground Drops & RareDrops
		if S.esp.drops then
			local colRare, colDrop = Color3.fromRGB(250, 204, 21), Color3.fromRGB(190, 242, 100)
			for _, fn in ipairs({ "GroundItems", "RareDrops" }) do
				local f = Workspace:FindFirstChild(fn)
				if f then
					local isRare = (fn == "RareDrops")
					for _, it in ipairs(f:GetChildren()) do
						local pos = it:IsA("BasePart") and it.Position or (it:IsA("PVInstance") and it:GetPivot().Position)
						if pos and (pos - refPos).Magnitude <= maxD then
							espSnapshot[#espSnapshot + 1] = {
								kind = "static", key = it, pos = pos, label = (isRare and "[RARE] " or "[DROP] ") .. it.Name,
								col = isRare and colRare or colDrop,
								chamM = (isRare and S.esp.chams and it:IsA("Model")) and it or nil,
								forceC = isRare and S.esp.chams, hideBox = true,
							}
						end
					end
				end
			end
		end

		-- 6. Smiths & Bazaar Brokers
		if S.esp.npcs then
			for _, m in ipairs(refreshNpcMarkers(frameNow)) do
				if (m.pos - refPos).Magnitude <= maxD then
					espSnapshot[#espSnapshot + 1] = {
						kind = "static", key = "NPC_" .. m.id, pos = m.pos, label = m.label, col = m.col, hideBox = true,
					}
				end
			end
		end

		-- 7. BossDoors
		if S.esp.bossDoors then
			local colBD = Color3.fromRGB(253, 224, 71)
			for _, b in ipairs(refreshBossDoorMarkers(frameNow)) do
				if (b.pos - refPos).Magnitude <= maxD then
					espSnapshot[#espSnapshot + 1] = {
						kind = "static", key = b.inst, pos = b.pos, label = b.label, col = colBD, hideBox = true,
					}
				end
			end
		end
	end

	RunService:BindToRenderStep(BIND_ESP, Enum.RenderPriority.Last.Value, function()
		if not isAliveEpoch() then return end
		local regOn = (S.esp.enabled ~= false) and (
			S.esp.mobs or S.esp.bosses or S.esp.players or S.esp.tameables
			or S.esp.ores or S.esp.trees or S.esp.herbs or S.esp.chests or S.esp.gathering
			or S.esp.drops or S.esp.deathBags or S.esp.npcs or S.esp.bossDoors
		)
		local advOn = (S.advEsp ~= nil and S.advEsp.enabled == true)
		local anyOn = regOn or advOn
		if not anyOn then
			if not espHidden then
				hideAllESP()
				table.clear(espSnapshot)
				espHidden = true
			end
			return
		end

		local frameNow = os.clock()
		local hz = tonumber(S.esp.refreshHz)
		if hz == nil then hz = 60 end
		if hz > 0 and (frameNow - lastEspRenderAt) < (1 / hz) then
			return
		end
		lastEspRenderAt = frameNow
		espHidden = false

		local cam = Workspace.CurrentCamera
		if not cam then return end
		local hrp = getHRP()
		local refPos = (hrp and hrp.Position) or cam.CFrame.Position
		local maxD = tonumber(S.esp.maxDist) or 600
		local compact = (S.esp.compactMode == true)

		local sig = computeEspSig()
		if sig ~= lastSnapshotSig or (frameNow - lastSnapshotAt) >= 0.20 then
			lastSnapshotSig = sig
			lastSnapshotAt = frameNow
			rebuildEspSnapshot(frameNow, refPos, maxD, compact)
		end

		table.clear(activeChams)
		activeChamCount = 0
		for _, slot in pairs(espPool) do
			slot.active = false
		end

		-- Phase 1: Project visible entities & compute priority (Guided/Attached -> Crosshair Focus -> High-Value -> Nearest)
		local vp = cam.ViewportSize
		local cx, cy = vp.X * 0.5, vp.Y * 0.5
		local guidedPl = GuideState and GuideState.targetPlayer or nil
		local attachedPl = (ClientCtx.Blatant and S.blatant and S.blatant.attachEnabled and ClientCtx.Blatant.targetPlayer) or nil
		local showDist = (S.esp.distance ~= false)
		local visItems = {}

		for i = 1, #espSnapshot do
			local e = espSnapshot[i]
			local pos = e.pos
			if e.kind == "mob" then
				local inst = e.inst
				if inst and inst.Parent then
					local cf = getMobCF(inst)
					pos = cf and cf.Position or nil
				else
					pos = nil
				end
			elseif e.kind == "player" then
				local inst = e.inst
				pos = (inst and inst.Parent) and inst.Position or nil
			end
			if pos then
				local limD = e.maxD or maxD
				local dist = (pos - refPos).Magnitude
				if dist <= limD then
					syncEntityCham(e.chamM, e.col, e.forceC)
					local drawPos = e.yOff and (pos + Vector3.new(0, e.yOff, 0)) or pos
					local sp, onScr = cam:WorldToViewportPoint(drawPos + Vector3.new(0, 2, 0))
					if onScr and sp.Z > 0 then
						local spX = math.floor(sp.X + 0.5)
						local spY = math.floor(sp.Y + 0.5)
						local dxC, dyC = spX - cx, spY - cy
						local crossDist = math.sqrt(dxC * dxC + dyC * dyC)
						local isTargetFocus = (e.pl ~= nil) and (e.pl == guidedPl or e.pl == attachedPl)
						local isCrossFocus = (crossDist <= 118)
						local valRank = tonumber(e.valRank) or 0
						local isHighVal = (valRank >= 3)
						local prio
						if isTargetFocus then
							prio = -1e9 + dist
						elseif isCrossFocus then
							prio = -5e7 + crossDist * 100 + dist
						elseif isHighVal then
							prio = -1e6 - (valRank * 1e4) + dist
						elseif e.kind == "player" then
							prio = dist
						else
							prio = 10000 + dist
						end
						visItems[#visItems + 1] = {
							e             = e,
							dist          = dist,
							spX           = spX,
							spY           = spY,
							spZ           = sp.Z,
							crossDist     = crossDist,
							isTargetFocus = isTargetFocus,
							isCrossFocus  = isCrossFocus,
							isHighVal     = isHighVal,
							prio          = prio,
						}
					end
				end
			end
		end

		if #visItems > 1 then
			table.sort(visItems, function(a, b) return a.prio < b.prio end)
		end

		-- Phase 2: 2D Screen-Space Anti-Overlap De-Stacking + Crosshair/Crowd LOD
		local placedRects = {}
		local crossExpandedCount = 0
		local totalVis = #visItems

		for idx = 1, totalVis do
			local it = visItems[idx]
			local e = it.e
			local slot = getOrAllocSlot(e.key)
			if slot then
				local distInt = math.floor(it.dist)
				local distPlain = showDist and (" " .. tostring(distInt) .. "m") or ""
				local distRich = showDist and (" <font color=\"#94A3B8\">" .. tostring(distInt) .. "m</font>") or ""

				local allowCrossExpand = false
				if it.isCrossFocus and crossExpandedCount < 3 then
					allowCrossExpand = true
					crossExpandedCount = crossExpandedCount + 1
				end

				local hasSubAvail = (type(e.subRich) == "string" and e.subRich ~= "")
				local wantExpand = hasSubAvail and (it.isTargetFocus or allowCrossExpand or it.isHighVal or it.dist <= 52)
				local useCompactTitle = (not wantExpand) and (type(e.compactRich) == "string" and e.compactRich ~= "")

				local function buildLayout(expanded, compactTitle)
					local tPlain, tRich
					if compactTitle and type(e.compactPlain) == "string" then
						tPlain = e.compactPlain .. distPlain
						tRich = e.compactRich .. distRich
					else
						local basePlain = tostring(e.label or "")
						local baseRich = e.titleRich or basePlain:gsub("[<>&]", "")
						tPlain = basePlain .. (showDist and (" · " .. tostring(distInt) .. "m") or "")
						tRich = baseRich .. (showDist and (" <font color=\"#94A3B8\">· " .. tostring(distInt) .. "m</font>") or "")
					end
					local showHp = (e.hpFrac ~= nil and S.esp.healthBar ~= false)
					if showHp and (not expanded) and (not it.isTargetFocus) and (not it.isCrossFocus) and (not it.isHighVal) and it.dist > 95 and e.hpFrac >= 0.99 then
						showHp = false
					end
					local sRich = expanded and e.subRich or nil
					local sPlain = expanded and e.subPlain or nil
					local wTop = measureTextPx(tPlain, 11, Enum.Font.GothamBold) + 8
					local wSub = (sPlain and sPlain ~= "") and (measureTextPx(sPlain, 10, Enum.Font.GothamSemibold) + 8) or 0
					local wHp = showHp and 48 or 0
					local w = math.clamp(math.max(wTop, wSub, wHp), 42, 260)
					local h = 13 + (showHp and 5 or 0) + ((sRich and sRich ~= "") and 13 or 0)
					return tRich, tPlain, sRich, showHp, w, h
				end

				local scaleH = math.floor(math.clamp(1600 / math.max(it.spZ, 4), 16, 110) + 0.5)
				local boxW = math.floor(scaleH * 0.65 + 0.5)
				local leftX = math.floor(it.spX - boxW * 0.5 + 0.5)
				local topY = math.floor(it.spY - scaleH * 0.4 + 0.5)
				local showBox = (S.esp.boxes == true) and (not e.hideBox)
				local baseY = showBox and (topY - 4) or (it.spY - 6)

				local tRich, tPlain, sRich, showHp, tagW, tagH = buildLayout(wantExpand, useCompactTitle)

				local function findHitRect(cxPos, botY, w, h)
					local hw = w * 0.5 + 3
					local l, r = cxPos - hw, cxPos + hw
					local t, b = botY - h - 1, botY + 1
					for rIdx = 1, #placedRects do
						local rc = placedRects[rIdx]
						if l < rc.r and r > rc.l and t < rc.b and b > rc.t then
							return rc
						end
					end
					return nil
				end

				local collided = false
				local curBotY = baseY
				if S.esp.names then
					local hit0 = findHitRect(it.spX, curBotY, tagW, tagH)
					if hit0 then
						collided = true
						-- Auto-compact 2-line non-focused tag on first collision before lifting vertically
						if wantExpand and (not it.isTargetFocus) and (not allowCrossExpand) then
							wantExpand = false
							tRich, tPlain, sRich, showHp, tagW, tagH = buildLayout(false, type(e.compactRich) == "string" and e.compactRich ~= "")
						end
						for _ = 1, 10 do
							local hit = findHitRect(it.spX, curBotY, tagW, tagH)
							if not hit then break end
							curBotY = hit.t - 2
						end
					end
				end

				local targetLift = math.max(0, baseY - curBotY)
				local culledByCrowd = (targetLift > 122) and (not it.isTargetFocus) and (not it.isCrossFocus) and (not it.isHighVal)
				if not culledByCrowd then
					slot.active = true
					slot.lastSeen = frameNow

					if S.esp.names then
						local hw = tagW * 0.5 + 3
						placedRects[#placedRects + 1] = {
							l = it.spX - hw,
							r = it.spX + hw,
							t = curBotY - tagH,
							b = curBotY,
						}
					end

					local prevLift = slot.smoothLift
					local curLift
					if prevLift == nil or math.abs(targetLift - prevLift) > 85 then
						curLift = targetLift
					else
						curLift = prevLift + (targetLift - prevLift) * 0.38
						if math.abs(targetLift - curLift) < 0.75 then
							curLift = targetLift
						end
					end
					slot.smoothLift = curLift
					local drawLift = math.floor(curLift + 0.5)

					local alphaFade = 0
					if collided and (not it.isTargetFocus) and (not it.isCrossFocus) and (not it.isHighVal) then
						alphaFade = 0.22
					elseif (not it.isTargetFocus) and (not it.isCrossFocus) and (not it.isHighVal) and it.dist > 350 then
						alphaFade = 0.14
					end

					local zOrd = math.clamp(10 + (totalVis - idx) * 3, 10, 400)
					local titleCol = (e.kind == "player" and not it.isHighVal and not it.isTargetFocus)
						and Color3.fromRGB(244, 246, 250)
						or e.col

					drawProjectedSlot(
						cam, slot, it.spX, it.spY, baseY, boxW, scaleH, leftX, topY, showBox,
						tRich, tPlain, titleCol, e.hpFrac, showHp, sRich, tagW, tagH, drawLift, alphaFade, zOrd
					)
				end
			end
		end

		-- Prune stale/disabled 3D chams
		local anyChams = S.esp.chams
			or (S.esp.ores and S.esp.oreShowChams ~= false)
			or (S.esp.trees and S.esp.treeShowChams ~= false)
			or (S.advEsp and S.advEsp.enabled and S.advEsp.showChams == true)
		for m, hl in pairs(chamPool) do
			if (not anyChams) or (not activeChams[m]) or (not m.Parent) or (not hl.Parent) then
				pcall(function() hl:Destroy() end)
				chamPool[m] = nil
				chamCols[m] = nil
			end
		end

		-- Hide inactive slots & periodically prune stale ScreenGui elements
		local doPrune = (frameNow - lastEspPrune) >= 5
		if doPrune then lastEspPrune = frameNow end
		for key, slot in pairs(espPool) do
			if not slot.active then
				if doPrune and (frameNow - (slot.lastSeen or 0)) > 15 then
					destroySlot(slot)
					espPool[key] = nil
				else
					hideSlot(slot)
				end
			end
		end
	end)

	-- ========================================================================
	-- 5. MULTI-ACCOUNT LOW-POWER ENGINE (SMART 3D OFF, FPS CAP, POTATO & AFK)
	-- ========================================================================
	local perfState = {
		threeDOff     = false,
		fpsCap        = 0,
		windowFocused = true,
		potatoActive  = false,
	}
	ClientCtx.PerfState = perfState

	if type(iswindowactive) == "function" then
		local okA, act = pcall(iswindowactive)
		if okA and type(act) == "boolean" then
			perfState.windowFocused = act
		end
	end

	local applied3dOff = false
	local appliedFpsCap = nil
	local appliedPotato = false
	local origPotatoLight = nil
	local origPotatoTerrain = nil
	local origPostFx = setmetatable({}, { __mode = "k" })
	local origWorldVfx = setmetatable({}, { __mode = "k" })
	local overlayGui, overlayTitle, overlayBody, overlaySub = nil, nil, nil, nil

	local function ensureLowPowerOverlay()
		if overlayGui and overlayGui.Parent then return overlayGui end
		local parent = nil
		if type(gethui) == "function" then
			local okH, hui = pcall(gethui)
			if okH and hui then parent = hui end
		end
		if not parent then
			parent = pcall(function() return CoreGui.Name end) and CoreGui or LocalPlayer:FindFirstChild("PlayerGui")
		end
		if not parent then return nil end

		local sg = Instance.new("ScreenGui")
		sg.Name = "ClientLowPowerOverlay"
		sg.ResetOnSpawn = false
		sg.IgnoreGuiInset = true
		sg.DisplayOrder = 50
		pcall(function() sg:SetAttribute("FluffyOwner", "LinkStart") end)
		sg.Parent = parent

		local scheme = type(ClientCtx.getSchemeColor) == "function" and ClientCtx.getSchemeColor
			or function(_, fb) return fb end

		local bg = Instance.new("Frame")
		bg.Size = UDim2.fromScale(1, 1)
		bg.BackgroundColor3 = scheme("BackgroundColor", Color3.fromRGB(11, 11, 13))
		bg.BorderSizePixel = 0
		bg.Parent = sg

		local card = Instance.new("Frame")
		card.Size = UDim2.fromOffset(420, 190)
		card.AnchorPoint = Vector2.new(0.5, 0.5)
		card.Position = UDim2.fromScale(0.5, 0.5)
		card.BackgroundColor3 = scheme("MainColor", Color3.fromRGB(20, 21, 24))
		card.BorderSizePixel = 0
		card.Parent = bg
		Instance.new("UICorner", card).CornerRadius = UDim.new(0, 10)
		local stroke = Instance.new("UIStroke", card)
		stroke.Color = scheme("OutlineColor", Color3.fromRGB(40, 41, 47))

		local title = Instance.new("TextLabel")
		title.Size = UDim2.new(1, -24, 0, 28)
		title.Position = UDim2.fromOffset(12, 14)
		title.BackgroundTransparency = 1
		title.Font = Enum.Font.GothamBold
		title.TextSize = 16
		title.TextColor3 = scheme("AccentColor", Color3.fromRGB(224, 227, 235))
		title.Text = "FLUFFY · LOW-POWER AFK"
		title.Parent = card

		local body = Instance.new("TextLabel")
		body.Size = UDim2.new(1, -24, 0, 54)
		body.Position = UDim2.fromOffset(12, 46)
		body.BackgroundTransparency = 1
		body.Font = Enum.Font.GothamMedium
		body.TextSize = 13
		body.TextColor3 = scheme("FontColor", Color3.fromRGB(240, 241, 245))
		body.TextWrapped = true
		body.Text = "3D Rendering paused to save GPU & RAM."
		body.Parent = card

		local sub = Instance.new("TextLabel")
		sub.Size = UDim2.new(1, -24, 0, 36)
		sub.Position = UDim2.fromOffset(12, 102)
		sub.BackgroundTransparency = 1
		sub.Font = Enum.Font.Gotham
		sub.TextSize = 12
		sub.TextColor3 = scheme("MutedFontColor", Color3.fromRGB(154, 158, 168))
		sub.TextWrapped = true
		sub.Text = "Press RightShift for Hub Menu"
		sub.Parent = card

		local btn = Instance.new("TextButton")
		btn.Size = UDim2.fromOffset(170, 30)
		btn.AnchorPoint = Vector2.new(0.5, 1)
		btn.Position = UDim2.new(0.5, 0, 1, -14)
		btn.BackgroundColor3 = scheme("SurfaceColor", Color3.fromRGB(28, 29, 34))
		btn.Font = Enum.Font.GothamBold
		btn.TextSize = 12
		btn.TextColor3 = scheme("FontColor", Color3.fromRGB(240, 241, 245))
		btn.Text = "Restore 3D View"
		btn.AutoButtonColor = true
		btn.BorderSizePixel = 0
		btn.Parent = card
		Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 6)
		local btnStroke = Instance.new("UIStroke", btn)
		btnStroke.Color = scheme("OutlineColor", Color3.fromRGB(40, 41, 47))
		btn.MouseButton1Click:Connect(function()
			S.perf.disable3d = false
			local lib = ClientCtx.Library
			if lib and lib.Toggles and lib.Toggles.PerfDisable3d then
				pcall(lib.Toggles.PerfDisable3d.SetValue, lib.Toggles.PerfDisable3d, false)
			end
			if type(ClientCtx.syncLowPower) == "function" then
				ClientCtx.syncLowPower()
			end
		end)

		overlayGui, overlayTitle, overlayBody, overlaySub = sg, title, body, sub
		return sg
	end

	local function isVfxClass(inst)
		return inst:IsA("ParticleEmitter") or inst:IsA("Trail") or inst:IsA("Beam")
			or inst:IsA("Fire") or inst:IsA("Smoke") or inst:IsA("Sparkles")
	end

	local function applyPotatoGraphics(enable)
		if enable and not appliedPotato then
			appliedPotato = true
			perfState.potatoActive = true
			pcall(function()
				origPotatoLight = { GlobalShadows = Lighting.GlobalShadows }
				Lighting.GlobalShadows = false
				for _, ch in ipairs(Lighting:GetChildren()) do
					if ch:IsA("PostEffect") then
						origPostFx[ch] = ch.Enabled
						ch.Enabled = false
					end
				end
				local ter = Workspace:FindFirstChildOfClass("Terrain")
				if ter then
					origPotatoTerrain = {
						WaterWaveSize = ter.WaterWaveSize,
						WaterWaveSpeed = ter.WaterWaveSpeed,
						WaterReflectance = ter.WaterReflectance,
						WaterTransparency = ter.WaterTransparency,
					}
					ter.WaterWaveSize = 0
					ter.WaterWaveSpeed = 0
					ter.WaterReflectance = 0
					ter.WaterTransparency = 0
				end
				local myChar = getChar()
				for _, inst in ipairs(Workspace:GetDescendants()) do
					if isVfxClass(inst) then
						local skip = (myChar and inst:IsDescendantOf(myChar))
							or (espHolder and inst:IsDescendantOf(espHolder))
						if not skip and inst.Enabled == true then
							origWorldVfx[inst] = true
							inst.Enabled = false
						end
					end
				end
			end)
		elseif (not enable) and appliedPotato then
			appliedPotato = false
			perfState.potatoActive = false
			pcall(function()
				if origPotatoLight then
					Lighting.GlobalShadows = origPotatoLight.GlobalShadows
					origPotatoLight = nil
				end
				for fx, wasOn in pairs(origPostFx) do
					if fx and fx.Parent then pcall(function() fx.Enabled = wasOn end) end
					origPostFx[fx] = nil
				end
				if origPotatoTerrain then
					local ter = Workspace:FindFirstChildOfClass("Terrain")
					if ter then
						ter.WaterWaveSize = origPotatoTerrain.WaterWaveSize
						ter.WaterWaveSpeed = origPotatoTerrain.WaterWaveSpeed
						ter.WaterReflectance = origPotatoTerrain.WaterReflectance
						ter.WaterTransparency = origPotatoTerrain.WaterTransparency
					end
					origPotatoTerrain = nil
				end
				for vfx, wasOn in pairs(origWorldVfx) do
					if vfx and vfx.Parent then pcall(function() vfx.Enabled = wasOn end) end
					origWorldVfx[vfx] = nil
				end
			end)
		end
	end

	local function updateLowPowerOverlayText()
		if not (overlayGui and overlayGui.Enabled and overlayTitle and overlayBody and overlaySub) then return end
		local pName = S.ui.hideName and "Hidden" or tostring(LocalPlayer.Name)
		local lv = tonumber(LocalPlayer:GetAttribute("Level")) or 1
		local col = tonumber(LocalPlayer:GetAttribute("Col")) or 0
		local fProf = tonumber(LocalPlayer:GetAttribute("FishingSkill")) or 0
		local cProf = tonumber(LocalPlayer:GetAttribute("CookingSkill")) or 0
		local fs = ClientCtx.FishState
		local line1
		if S.fish.enabled and fs then
			line1 = ("Fish: %s | Catches: %d (%d/hr) | Perf: %d | 2x: %d"):format(
				tostring(fs.status or "Idle"), fs.catches or 0, fs.fishPerHour or 0, fs.perfects or 0, fs.doubles or 0
			)
		elseif S.level.enabled and ClientCtx.Leveler then
			line1 = ("Leveler: %s | Target: %s"):format(tostring(ClientCtx.Leveler.status or "Idle"), tostring(ClientCtx.Leveler.targetText or "-"))
		else
			line1 = "Status: Running in Low-Power Mode (3D Rendering OFF)"
		end
		overlayTitle.Text = ("FLUFFY · %s (Lv.%d · %d Col)"):format(pName, lv, col)
		overlayBody.Text = line1
		overlaySub.Text = ("Fish Lv.%d · Cook Lv.%d · Blue Carp: %d · Hearts: %d · FPS Cap: %s"):format(
			fProf, cProf, (fs and fs.blueCarps) or 0, (fs and fs.cardinals) or 0,
			perfState.fpsCap > 0 and tostring(perfState.fpsCap) or "Default"
		)
	end

	local function syncLowPower()
		if not isAliveEpoch() then return end
		local lp = S.perf
		if type(lp) ~= "table" then return end

		local active = (lp.lowPower == true)
		local want3dOff = active and (lp.disable3d == true) and ((lp.disable3dBgOnly ~= true) or (not perfState.windowFocused))
		if want3dOff ~= applied3dOff then
			applied3dOff = want3dOff
			perfState.threeDOff = want3dOff
			pcall(RunService.Set3dRenderingEnabled, RunService, not want3dOff)
		end

		local wantFps = nil
		if active and lp.fpsCapEnabled == true then
			if perfState.windowFocused then
				wantFps = math.clamp(math.floor(tonumber(lp.fpsFocused) or 60), 15, 240)
			else
				wantFps = math.clamp(math.floor(tonumber(lp.fpsBackground) or 20), 15, 120)
			end
		end
		if type(setfpscap) == "function" then
			if wantFps and wantFps ~= appliedFpsCap then
				appliedFpsCap = wantFps
				perfState.fpsCap = wantFps
				pcall(setfpscap, wantFps)
			elseif (not wantFps) and appliedFpsCap ~= nil then
				local restoreFps = math.max(60, math.floor(tonumber(lp.fpsFocused) or 60))
				appliedFpsCap = nil
				perfState.fpsCap = 0
				pcall(setfpscap, restoreFps)
			end
		else
			perfState.fpsCap = 0
		end

		applyPotatoGraphics(active and lp.potatoGraphics == true)

		local wantOverlay = active and (lp.blackOverlay == true) and applied3dOff
		if wantOverlay then
			local sg = ensureLowPowerOverlay()
			if sg then
				sg.Enabled = true
				updateLowPowerOverlayText()
			end
		elseif overlayGui and overlayGui.Parent then
			overlayGui.Enabled = false
		end
	end
	ClientCtx.syncLowPower = syncLowPower

	regConn(UserInputService.WindowFocused:Connect(function()
		if not isAliveEpoch() then return end
		perfState.windowFocused = true
		syncLowPower()
	end))
	regConn(UserInputService.WindowFocusReleased:Connect(function()
		if not isAliveEpoch() then return end
		perfState.windowFocused = false
		syncLowPower()
	end))

	regCleanup(function()
		if applied3dOff then
			applied3dOff = false
			pcall(RunService.Set3dRenderingEnabled, RunService, true)
		end
		if appliedFpsCap ~= nil and type(setfpscap) == "function" then
			local restoreFps = math.max(60, math.floor(tonumber(S.perf and S.perf.fpsFocused) or 60))
			appliedFpsCap = nil
			pcall(setfpscap, restoreFps)
		end
		applyPotatoGraphics(false)
		if overlayGui then pcall(function() overlayGui:Destroy() end); overlayGui = nil end
	end)

	spawnLoop("PerfSaverLoop", function()
		if type(iswindowactive) == "function" then
			local okA, act = pcall(iswindowactive)
			if okA and type(act) == "boolean" then
				perfState.windowFocused = act
			end
		end
		syncLowPower()
		task.wait(0.75)
	end)
end)() end
