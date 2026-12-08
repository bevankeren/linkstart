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
	-- 1. SAFE ANTI-AFK (TamperWatch monitors Player.Idled connections! NEVER
	--    disable/disconnect LocalPlayer.Idled; use VirtualUser activity only.)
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

	-- Append-only Idled listener (never disconnects TamperWatch's own Idled hook)
	regConn(LocalPlayer.Idled:Connect(function()
		if not isAliveEpoch() or not S.player.antiAfk then return end
		lastAfkPulse = os.clock()
		pcall(function()
			VirtualUser:CaptureController()
			VirtualUser:ClickButton2(Vector2.new(0, 0))
		end)
	end))

	-- ========================================================================
	-- 1B. MULTI-LAYER AC BYPASS (ClientError, ClientErrors, CombatClient, MoveClient)
	-- ========================================================================
	if type(rawget(_G, "__LinkStartBypass")) == "table" and type(_G.__LinkStartBypass.unload) == "function" then
		pcall(_G.__LinkStartBypass.unload)
	end

	local acState = {
		patchedUpvalues = {},
		hookedClosures = {},
		wrappedClosures = setmetatable({}, { __mode = "k" }),
		disabledConns = {},
		origFireServer = nil,
		origPromptJoin = nil,
		fireHookOk = false,
		travelSpeedOverride = nil,
		combatWsState = nil,
		stats = {
			clientErrorsBlocked = 0,
			clientErrorsForwarded = 0,
			upvaluesPatched = 0,
			combatSpeedHooks = 0,
			walkSpeedHooks = 0,
			groupPromptsBlocked = 0,
			serverMoveBlocked = 0,
			lastBlockedMsg = "",
		},
	}
	local clientErrorProxyCache = {}

	local function getClientErrorRemote()
		local rem = ReplicatedStorage:FindFirstChild("Remotes")
		local ev = rem and rem:FindFirstChild("ClientError")
		if ev and ev:IsA("RemoteEvent") then
			return ev
		end
		return nil
	end

	local function isTamperPayload(msg, stack, src)
		local msgStr = type(msg) == "string" and msg or tostring(msg or "")
		local stackStr = type(stack) == "string" and stack or ""
		local srcStr = type(src) == "string" and src or ""
		if srcStr == "TamperWatch" or srcStr == "CombatClient" then
			return true
		end
		if msgStr:find("^%[tamper%]") or msgStr:find("^MoveSpeed:") or msgStr:find("^%[note%]") then
			return true
		end
		local low = msgStr:lower()
		if low:find("tamper", 1, true) or low:find("walkspeed", 1, true) or low:find("animationtrack limit", 1, true) then
			return true
		end
		local combined = (msgStr .. "\n" .. stackStr .. "\n" .. srcStr):lower()
		if combined:find("clientctx", 1, true) or combined:find("fluffy", 1, true) or combined:find("hookfunction", 1, true) or combined:find("hookmetamethod", 1, true) or combined:find("newcclosure", 1, true) or combined:find("getgenv", 1, true) then
			return true
		end
		return false
	end

	local function makeClientErrorProxy(realRemote)
		if clientErrorProxyCache[realRemote] then
			return clientErrorProxyCache[realRemote]
		end
		local proxy
		proxy = {
			Name = realRemote.Name,
			ClassName = realRemote.ClassName,
			Parent = realRemote.Parent,
			IsA = function(_, cls)
				return realRemote:IsA(cls)
			end,
			FireServer = function(selfArg, ...)
				local args = { ... }
				if isAliveEpoch() and S.guard.antiDetect and isTamperPayload(args[1], args[2], args[3]) then
					acState.stats.clientErrorsBlocked = acState.stats.clientErrorsBlocked + 1
					acState.stats.lastBlockedMsg = tostring(args[1] or "")
					return nil
				end
				acState.stats.clientErrorsForwarded = acState.stats.clientErrorsForwarded + 1
				if selfArg == nil or selfArg == proxy then
					return realRemote:FireServer(...)
				end
				return realRemote.FireServer(selfArg, ...)
			end,
		}
		setmetatable(proxy, {
			__index = realRemote,
			__tostring = function()
				return tostring(realRemote)
			end,
		})
		clientErrorProxyCache[realRemote] = proxy
		return proxy
	end

	-- Persistent single-install hook table in getgenv() so re-executing loader.lua swaps callbacks
	-- cleanly instead of re-calling hookmetamethod/hookfunction on unload (which causes C stack overflow).
	local _genv = (type(getgenv) == "function" and getgenv()) or _G
	_genv._FluffyHooks = _genv._FluffyHooks or { closures = {}, handlers = {} }
	local FH = _genv._FluffyHooks
	FH.closures = FH.closures or {}
	FH.handlers = FH.handlers or {}
	local _myFireServerCb = nil
	local _myNamecallCb = nil
	local _myPromptJoinCb = nil
	local _myClosureCbs = {}

	local function installFireServerHook()
		if type(hookfunction) ~= "function" then
			return false
		end
		local clientError = getClientErrorRemote()
		if not clientError then
			return false
		end
		local cachedCE = clientError
		_myFireServerCb = function(origFn, selfArg, ...)
			if isAliveEpoch() and S.guard.antiDetect and typeof(selfArg) == "Instance" and selfArg == cachedCE then
				local args = { ... }
				if isTamperPayload(args[1], args[2], args[3]) then
					acState.stats.clientErrorsBlocked = acState.stats.clientErrorsBlocked + 1
					acState.stats.lastBlockedMsg = tostring(args[1] or "")
					return nil
				end
				local isExternal = type(checkcaller) == "function" and checkcaller()
				if not isExternal then
					acState.stats.clientErrorsForwarded = acState.stats.clientErrorsForwarded + 1
				end
			end
			return origFn(selfArg, ...)
		end
		FH.onFireServer = _myFireServerCb
		if FH.fireServerInstalled then
			acState.origFireServer = FH.origFireServer
			return true
		end
		local targetFn = clientError.FireServer
		if type(targetFn) ~= "function" then
			return false
		end
		local origFn
		origFn = hookfunction(targetFn, function(selfArg, ...)
			local cb = FH.onFireServer
			if cb then
				return cb(origFn, selfArg, ...)
			end
			return origFn(selfArg, ...)
		end)
		if type(origFn) == "function" then
			FH.fireServerInstalled = true
			FH.origFireServer = origFn
			acState.origFireServer = origFn
			return true
		end
		return false
	end

	local function installNamecallHook()
		if type(hookmetamethod) ~= "function" or type(getnamecallmethod) ~= "function" then
			return false
		end
		local cachedCE = getClientErrorRemote()
		_myNamecallCb = function(origNc, selfArg, method, ...)
			if isAliveEpoch() and S.guard.antiDetect then
				if method == "FireServer" and cachedCE and selfArg == cachedCE then
					local args = { ... }
					if isTamperPayload(args[1], args[2], args[3]) then
						acState.stats.clientErrorsBlocked = acState.stats.clientErrorsBlocked + 1
						acState.stats.lastBlockedMsg = tostring(args[1] or "")
						return nil
					end
				elseif method == "PromptJoinAsync" and typeof(selfArg) == "Instance" and selfArg.ClassName == "GroupService" then
					if S.guard.blockGroupPrompt ~= false then
						return Enum.GroupMembershipStatus.None
					end
				end
			end
			return origNc(selfArg, ...)
		end
		FH.onNamecall = _myNamecallCb
		if FH.namecallInstalled then
			acState.origNamecall = FH.origNamecall
			return true
		end
		local wrap = type(newcclosure) == "function" and newcclosure or function(f) return f end
		local origNc
		local okH, res = pcall(function()
			origNc = hookmetamethod(game, "__namecall", wrap(function(selfArg, ...)
				local cb = FH.onNamecall
				if cb then
					local method = getnamecallmethod()
					return cb(origNc, selfArg, method, ...)
				end
				return origNc(selfArg, ...)
			end))
			return origNc
		end)
		if okH and type(res) == "function" then
			FH.namecallInstalled = true
			FH.origNamecall = res
			acState.origNamecall = res
			return true
		end
		return false
	end

	local function installGroupPromptHook()
		if type(hookfunction) ~= "function" then
			return false
		end
		_myPromptJoinCb = function(origFn, selfArg, groupId, ...)
			if isAliveEpoch() and S.guard.blockGroupPrompt ~= false then
				local isExternal = type(checkcaller) == "function" and checkcaller()
				if not isExternal then
					acState.stats.groupPromptsBlocked = acState.stats.groupPromptsBlocked + 1
					return Enum.GroupMembershipStatus.None
				end
			end
			return origFn(selfArg, groupId, ...)
		end
		FH.onPromptJoin = _myPromptJoinCb
		if FH.promptJoinInstalled then
			acState.origPromptJoin = FH.origPromptJoin
			return true
		end
		local gs = game:GetService("GroupService")
		if not gs or type(gs.PromptJoinAsync) ~= "function" then
			return false
		end
		local origFn
		local repFn
		repFn = function(selfArg, groupId, ...)
			local cb = FH.onPromptJoin
			if cb then
				return cb(origFn, selfArg, groupId, ...)
			end
			return origFn(selfArg, groupId, ...)
		end
		acState.wrappedClosures[repFn] = true
		origFn = hookfunction(gs.PromptJoinAsync, repFn)
		if type(origFn) == "function" then
			FH.promptJoinInstalled = true
			FH.origPromptJoin = origFn
			acState.origPromptJoin = origFn
			return true
		end
		return false
	end

	local function patchClientErrorUpvaluesOnFn(fn, getUps, setUp)
		if type(fn) ~= "function" or type(getUps) ~= "function" or type(setUp) ~= "function" then
			return
		end
		local okU, ups = pcall(getUps, fn)
		if not okU or type(ups) ~= "table" then return end
		for upIdx, val in pairs(ups) do
			if typeof(val) == "Instance" and val:IsA("RemoteEvent") and val.Name == "ClientError" then
				local key = tostring(fn) .. "#" .. tostring(upIdx)
				if not acState.patchedUpvalues[key] then
					local proxy = makeClientErrorProxy(val)
					if pcall(setUp, fn, upIdx, proxy) then
						acState.patchedUpvalues[key] = { fn = fn, idx = upIdx, orig = val }
						acState.stats.upvaluesPatched = acState.stats.upvaluesPatched + 1
					end
				end
			elseif type(val) == "function" then
				local fnInfo = debug and debug.info
				local okS, s = fnInfo and pcall(fnInfo, val, "s")
				if okS and type(s) == "string" and s:find("ClientErrors", 1, true) then
					local okU2, ups2 = pcall(getUps, val)
					if okU2 and type(ups2) == "table" then
						for upIdx2, val2 in pairs(ups2) do
							if typeof(val2) == "Instance" and val2:IsA("RemoteEvent") and val2.Name == "ClientError" then
								local key2 = tostring(val) .. "#" .. tostring(upIdx2)
								if not acState.patchedUpvalues[key2] then
									local proxy = makeClientErrorProxy(val2)
									if pcall(setUp, val, upIdx2, proxy) then
										acState.patchedUpvalues[key2] = { fn = val, idx = upIdx2, orig = val2 }
										acState.stats.upvaluesPatched = acState.stats.upvaluesPatched + 1
									end
								end
							end
						end
					end
				end
			end
		end
	end

	local function patchInstantSignals()
		local getUps = getupvalues or (debug and debug.getupvalues)
		local setUp = setupvalue or (debug and debug.setupvalue)
		local fnInfo = debug and debug.info
		if type(getconnections) ~= "function" or type(fnInfo) ~= "function" then return end
		local sigs = { game:GetService("ScriptContext").Error, game:GetService("LogService").MessageOut }
		for _, sig in ipairs(sigs) do
			local okC, conns = pcall(getconnections, sig)
			if okC and type(conns) == "table" then
				for _, conn in ipairs(conns) do
					local fn = conn.Function
					if type(fn) == "function" then
						local okS, src = pcall(fnInfo, fn, "s")
						if okS and type(src) == "string" and src:find("ClientErrors", 1, true) then
							patchClientErrorUpvaluesOnFn(fn, getUps, setUp)
						end
					end
				end
			end
		end
	end

	local function scanAndPatchGC()
		if not isAliveEpoch() or not S.guard.antiDetect then
			return
		end
		patchInstantSignals()
		if type(getgc) ~= "function" then
			return
		end
		local getUps = getupvalues or (debug and debug.getupvalues)
		local setUp = setupvalue or (debug and debug.setupvalue)
		local fnInfo = debug and debug.info
		local okGc, objs = pcall(getgc, false)
		if not okGc or type(objs) ~= "table" then
			return
		end

		local playerName = LocalPlayer.Name
		local clientErrorsPath = "Players." .. playerName .. ".PlayerScripts.ClientErrors"
		local combatClientPath = "Players." .. playerName .. ".PlayerScripts.CombatClient"
		local sliceStart = os.clock()

		for idx, fn in ipairs(objs) do
			if idx % 12000 == 0 and (os.clock() - sliceStart) >= 0.008 then
				task.wait()
				if not isAliveEpoch() then return end
				sliceStart = os.clock()
			end
			if type(fn) == "function" and not acState.wrappedClosures[fn] and type(fnInfo) == "function" then
				local okS, src, fnName = pcall(fnInfo, fn, "sn")
				if okS and type(src) == "string" then
					if src == clientErrorsPath then
						patchClientErrorUpvaluesOnFn(fn, getUps, setUp)
					end

					if src == combatClientPath and fnName == "speedSelfCheck" and type(hookfunction) == "function" then
						if not _myClosureCbs[fn] then
							local cb = function(origFn, ...)
								if isAliveEpoch() and S.guard.antiDetect then
									return nil
								end
								return origFn(...)
							end
							_myClosureCbs[fn] = cb
							FH.handlers[fn] = cb
							if not FH.closures[fn] then
								local origFn
								local repFn
								repFn = function(...)
									local h = FH.handlers[fn]
									if h then return h(origFn, ...) end
									return origFn(...)
								end
								acState.wrappedClosures[repFn] = true
								origFn = hookfunction(fn, repFn)
								if type(origFn) == "function" then
									FH.closures[fn] = origFn
								end
							end
							if FH.closures[fn] then
								acState.hookedClosures[fn] = FH.closures[fn]
								acState.stats.combatSpeedHooks = acState.stats.combatSpeedHooks + 1
							end
						end
					end

					if src == combatClientPath and fnName == "updateWalkSpeed" and type(hookfunction) == "function" then
						if not _myClosureCbs[fn] then
							local wsStateTbl = nil
							if type(getUps) == "function" then
								local okU, ups = pcall(getUps, fn)
								if okU and type(ups) == "table" then
									for _, uv in pairs(ups) do
										if type(uv) == "table" and (rawget(uv, "wsWrote") ~= nil or rawget(uv, "wsHumanoid") ~= nil or rawget(uv, "legalTop") ~= nil) then
											wsStateTbl = uv
											acState.combatWsState = uv
											break
										end
									end
								end
							end

							local cb = function(origFn, wsHum, nowT, ...)
								if wsHum and typeof(wsHum) == "Instance" and wsStateTbl then
									local prevWrote = rawget(wsStateTbl, "wsWrote")
									if type(prevWrote) == "number" and prevWrote >= 0 and prevWrote < 500 then
										pcall(function() wsHum.WalkSpeed = prevWrote end)
									end
								end
								local res = origFn(wsHum, nowT, ...)
								if isAliveEpoch() and S.guard.antiDetect and wsHum and typeof(wsHum) == "Instance" then
									local ch = getChar()
									local myHum = ch and getHum(ch)
									if myHum and wsHum == myHum and wsHum.WalkSpeed > 0 then
										local wantSpd = acState.travelSpeedOverride
										if not wantSpd and S.player.speedBoost then
											wantSpd = math.clamp(tonumber(S.player.walkSpeed) or 42, 16, 65)
										end
										if type(wantSpd) == "number" and wantSpd > 0 then
											-- Respect CombatClient hit/block/gather slowdowns if base WalkSpeed dropped < 15
											if wsHum.WalkSpeed >= 15 then
												wsHum.WalkSpeed = wantSpd
												if wsStateTbl then
													wsStateTbl.wsWrote = wantSpd
												end
											end
										end
									end
								end
								return res
							end
							_myClosureCbs[fn] = cb
							FH.handlers[fn] = cb
							if not FH.closures[fn] then
								local origFn
								local repFn
								repFn = function(wsHum, nowT, ...)
									local h = FH.handlers[fn]
									if h then return h(origFn, wsHum, nowT, ...) end
									return origFn(wsHum, nowT, ...)
								end
								acState.wrappedClosures[repFn] = true
								origFn = hookfunction(fn, repFn)
								if type(origFn) == "function" then
									FH.closures[fn] = origFn
								end
							end
							if FH.closures[fn] then
								acState.hookedClosures[fn] = FH.closures[fn]
								acState.stats.walkSpeedHooks = acState.stats.walkSpeedHooks + 1
							end
						end
					end
				end
			end
		end
	end

	local function applyServerMoveGuard(shouldBlock)
		S.guard.blockServerMove = shouldBlock == true
		if type(getconnections) ~= "function" then
			return false
		end
		local rem = ReplicatedStorage:FindFirstChild("Remotes")
		local serverMove = rem and rem:FindFirstChild("ServerMove")
		if not serverMove or not serverMove:IsA("RemoteEvent") then
			return false
		end
		local okC, conns = pcall(getconnections, serverMove.OnClientEvent)
		if not okC or type(conns) ~= "table" then
			return false
		end

		local fnInfo = debug and debug.info
		local targetPath = "Players." .. LocalPlayer.Name .. ".PlayerScripts.MoveClient"
		for _, conn in ipairs(conns) do
			local fn = conn.Function
			if type(fn) == "function" and type(fnInfo) == "function" then
				local okS, src = pcall(fnInfo, fn, "s")
				if okS and src == targetPath then
					if S.guard.blockServerMove then
						if conn.Enabled then
							pcall(function() conn:Disable() end)
							acState.disabledConns[conn] = true
							acState.stats.serverMoveBlocked = acState.stats.serverMoveBlocked + 1
						end
					elseif acState.disabledConns[conn] then
						pcall(function() conn:Enable() end)
						acState.disabledConns[conn] = nil
					end
				end
			end
		end
		return true
	end

	acState.fireHookOk = installFireServerHook()
	acState.namecallHookOk = installNamecallHook()
	installGroupPromptHook()
	ClientCtx.regTask(task.spawn(scanAndPatchGC))
	if S.guard.blockServerMove then
		applyServerMoveGuard(true)
	end

	regConn(LocalPlayer.CharacterAdded:Connect(function()
		task.defer(function()
			if isAliveEpoch() then
				ClientCtx.regTask(task.spawn(scanAndPatchGC))
				if S.guard.blockServerMove then
					applyServerMoveGuard(true)
				end
			end
		end)
	end))

	regCleanup(function()
		for conn in pairs(acState.disabledConns) do
			pcall(function() conn:Enable() end)
		end
		table.clear(acState.disabledConns)

		local setUp = setupvalue or (debug and debug.setupvalue)
		if type(setUp) == "function" then
			for _, rec in pairs(acState.patchedUpvalues) do
				pcall(setUp, rec.fn, rec.idx, rec.orig)
			end
		end
		table.clear(acState.patchedUpvalues)

		-- Detach only our active callbacks from the persistent single-install dispatchers
		-- (NEVER re-call hookmetamethod/hookfunction on unload -> prevents C stack overflow!)
		if _myFireServerCb and FH.onFireServer == _myFireServerCb then
			FH.onFireServer = nil
		end
		if _myNamecallCb and FH.onNamecall == _myNamecallCb then
			FH.onNamecall = nil
		end
		if _myPromptJoinCb and FH.onPromptJoin == _myPromptJoinCb then
			FH.onPromptJoin = nil
		end
		for fn, cb in pairs(_myClosureCbs) do
			if FH.handlers[fn] == cb then
				FH.handlers[fn] = nil
			end
		end
		table.clear(_myClosureCbs)
		table.clear(acState.hookedClosures)
	end)

	ClientCtx.setTravelSpeedBypass = function(spd)
		if type(spd) == "number" and spd > 0 then
			acState.travelSpeedOverride = math.clamp(spd, 16, 65)
		else
			acState.travelSpeedOverride = nil
		end
	end
	ClientCtx.setBlockServerMove = applyServerMoveGuard
	ClientCtx.AcBypass = {
		setBlockServerMove = applyServerMoveGuard,
		rescan = function()
			return ClientCtx.regTask(task.spawn(scanAndPatchGC))
		end,
		getStats = function()
			return {
				antiDetect = S.guard.antiDetect,
				fireHookOk = acState.fireHookOk,
				namecallHookOk = acState.namecallHookOk,
				blockServerMove = S.guard.blockServerMove,
				stats = acState.stats,
			}
		end,
	}

	-- ========================================================================
	-- 2. STAFF & PLAYER PROXIMITY GUARDS (Admins, GameMaster, CmdrModerator, Invisible)
	-- ========================================================================
	local function getStaffReason(pl)
		if not pl or pl == LocalPlayer then return nil end
		local adm = LS.shared("Admins")
		if type(adm) == "table" then
			if adm.allowedAttribute and pl:GetAttribute(adm.allowedAttribute) == true then return tostring(adm.allowedAttribute) end
			if adm.moderatorAttribute and pl:GetAttribute(adm.moderatorAttribute) == true then return tostring(adm.moderatorAttribute) end
			if type(adm.Ids) == "table" and table.find(adm.Ids, pl.UserId) then return "Admins.Ids" end
			if type(adm.ModeratorIds) == "table" and table.find(adm.ModeratorIds, pl.UserId) then return "Admins.ModeratorIds" end
			if type(adm.DevItemKeepers) == "table" and table.find(adm.DevItemKeepers, pl.UserId) then return "Admins.DevItemKeepers" end
			if type(adm.Announcers) == "table" and table.find(adm.Announcers, pl.UserId) then return "Admins.Announcers" end
			if type(adm.permitted) == "function" then
				local okP, resP = pcall(adm.permitted, pl)
				if okP and resP == true then return "Admins.permitted" end
			end
			if type(adm.moderator) == "function" then
				local okM, resM = pcall(adm.moderator, pl)
				if okM and resM == true then return "Admins.moderator" end
			end
		end
		if pl:GetAttribute("GameMaster") == true then return "GameMaster" end
		if pl:GetAttribute("CmdrAllowed") == true then return "CmdrAllowed" end
		if pl:GetAttribute("CmdrModerator") == true then return "CmdrModerator" end
		if pl:GetAttribute("Staff") == true then return "Staff" end
		if pl:GetAttribute("ImmortalAllowed") == true then return "ImmortalAllowed" end
		-- GroupId 708463589 (Link Start?) rank/role check
		local okRank, rank = pcall(function() return pl:GetRankInGroup(708463589) end)
		if okRank and type(rank) == "number" and rank >= 50 then
			return "GroupRank:" .. tostring(rank)
		end
		local okRole, role = pcall(function() return pl:GetRoleInGroup(708463589) end)
		if okRole and type(role) == "string" and role ~= "" then
			local low = role:lower()
			for _, kw in ipairs({ "owner", "dev", "admin", "mod", "staff", "manager", "tester", "creator" }) do
				if low:find(kw, 1, true) then
					return "GroupRole:" .. role
				end
			end
		end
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

	-- Instant 0ms trigger when a Staff player joins or flips admin attributes
	local function watchPlayerForStaff(pl)
		if not pl or pl == LocalPlayer then return end
		local r = getStaffReason(pl)
		if r then triggerStaffResponse(pl, r) end
		for _, attr in ipairs({ "GameMaster", "CmdrAllowed", "CmdrModerator", "Staff", "Invisible", "HideBody", "ImmortalAllowed" }) do
			regConn(pl:GetAttributeChangedSignal(attr):Connect(function()
				if not isAliveEpoch() then return end
				local rr = getStaffReason(pl)
				if rr then triggerStaffResponse(pl, rr) end
			end))
		end
	end
	ClientCtx.regTask(task.spawn(function()
		task.wait(0.6)
		if not isAliveEpoch() then return end
		for _, pl in ipairs(Players:GetPlayers()) do
			watchPlayerForStaff(pl)
		end
	end))
	regConn(Players.PlayerAdded:Connect(function(pl)
		if not isAliveEpoch() then return end
		watchPlayerForStaff(pl)
	end))

	spawnLoop("SafetyGuards", function()
		local combat = ClientCtx.Combat
		local hrp = getHRP()
		local staffPl, staffReason, nearPlayer = nil, nil, nil

		for _, pl in ipairs(Players:GetPlayers()) do
			if pl ~= LocalPlayer then
				if S.guard.staffGuard and not staffPl then
					local r = getStaffReason(pl)
					if r then staffPl, staffReason = pl, r end
				end
				if S.guard.playerProximity and hrp and pl.Character then
					local ph = pl.Character:FindFirstChild("HumanoidRootPart")
					if ph and (ph.Position - hrp.Position).Magnitude <= (tonumber(S.guard.proximityRange) or 65) then
						nearPlayer = pl.Name
					end
				end
			end
		end

		if combat then
			local act = tostring(S.guard.staffAction or "Pause")
			combat.staffGuardPaused = (staffPl ~= nil and (act == "Pause" or act == "Hop"))
			combat.playerGuardPaused = (nearPlayer ~= nil)
		end

		if staffPl then
			triggerStaffResponse(staffPl, staffReason)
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
		local bestFood, bestFoodDef, bestFoodRegen = nil, nil, -1
		local bestPot, bestPotDef, bestPotRegen = nil, nil, -1
		local bestCrystal, bestCrystalDef, bestCrystalHeal = nil, nil, -1

		for _, item in ipairs(inv.items) do
			if type(item) == "table" and item.uid and item.id ~= "LifeCrystal" then
				local def = itemsDef[item.id]
				if type(def) == "table" and def.life ~= true and def.revive ~= true then
					local regen = tonumber(def.regen) or 0
					local cHeal = tonumber(def.crystalHeal) or 0
					if def.food == true and regen > 0 then
						-- Spare GrilledCarp (+8 FishingLuck buff) for fishing unless no other heal exists
						if item.id ~= "GrilledCarp" and regen > bestFoodRegen then
							bestFood, bestFoodDef, bestFoodRegen = item, def, regen
						end
					elseif def.crystal ~= nil and cHeal > 0 then
						if cHeal > bestCrystalHeal then
							bestCrystal, bestCrystalDef, bestCrystalHeal = item, def, cHeal
						end
					elseif (def.kind == "Consumable" or def.liquid ~= nil) and regen > 0 then
						if regen > bestPotRegen then
							bestPot, bestPotDef, bestPotRegen = item, def, regen
						end
					elseif def.kind == "Consumable" then
						local nameStr = tostring(def.name or item.id or ""):lower()
						if (nameStr:find("heal", 1, true) or nameStr:find("potion", 1, true)) and not nameStr:find("mana", 1, true) and not nameStr:find("stamina", 1, true) then
							if bestPot == nil then
								bestPot, bestPotDef, bestPotRegen = item, def, 1
							end
						end
					end
				end
			end
		end

		-- Emergency instant crystal bypasses HoT cooldown at <=25% HP
		if pct <= 25 and bestCrystal then
			pcall(rem.InventoryRequest.FireServer, rem.InventoryRequest, "Use", bestCrystal.uid)
			lastHealConsumableUntil = now + 2.5
			return true, bestCrystal.id
		end

		-- Respect active HoT regenTime (e.g. 8s for HealingPotion) so we never spam-burn multiple potions back-to-back
		if now < lastHealConsumableUntil then
			return false, nil
		end
		-- Don't start a 1.5s potion drink animation right before an incoming parry window (non-emergency HP > 25%)
		local pe = ClientCtx.PE
		if inCombat and pct > 25 and pe and S.parry and S.parry.enabled and type(pe.nextIncomingThreatEta) == "function" then
			local pComp = (type(pe.getPingCompSec) == "function") and pe.getPingCompSec() or 0
			if pe.nextIncomingThreatEta() <= (0.85 + pComp) then
				return false, nil
			end
		end

		local pick, pickDef = nil, nil
		if not inCombat and bestFood then
			pick, pickDef = bestFood, bestFoodDef
		elseif bestPot then
			pick, pickDef = bestPot, bestPotDef
		end
		if pick then
			pcall(rem.InventoryRequest.FireServer, rem.InventoryRequest, "Use", pick.uid)
			local rTime = tonumber(pickDef and pickDef.regenTime) or 8.0
			lastHealConsumableUntil = now + math.max(3.0, rTime + 0.5)
			return true, pick.id
		end
		return false, nil
	end

	-- ========================================================================
	-- 3. SAFE AUTO SPRINT, AUTO POTION/FOOD & CHARACTER ENHANCEMENTS (NO WALKSPEED WRITE!)
	-- ========================================================================
	local lastSprintAt = 0
	local lastPotionAt = 0
	local function triggerOfficialSprintToggle(wantState)
		local pgui = LocalPlayer:FindFirstChild("PlayerGui")
		local hud = pgui and pgui:FindFirstChild("HUD")
		local tb = hud and hud:FindFirstChild("TouchButtons")
		local btn = tb and tb:FindFirstChild("SprintButton")
		if btn then
			if type(getconnections) == "function" then
				local ok, list = pcall(getconnections, btn.Activated)
				if ok and type(list) == "table" and #list > 0 then
					for _, conn in ipairs(list) do
						if type(conn.Function) == "function" then
							pcall(conn.Function)
						else
							pcall(function() conn:Fire() end)
						end
						if wantState == nil or (LocalPlayer:GetAttribute("Sprinting") == true) == wantState then
							return true
						end
					end
					for _, conn in ipairs(list) do
						pcall(function() conn:Fire() end)
						if wantState == nil or (LocalPlayer:GetAttribute("Sprinting") == true) == wantState then
							return true
						end
					end
				end
			end
			if type(firesignal) == "function" then
				pcall(firesignal, btn.Activated)
				if wantState == nil or (LocalPlayer:GetAttribute("Sprinting") == true) == wantState then
					return true
				end
			end
		end
		return false
	end

	spawnLoop("CharacterAssist", function()
		if not isLocalAlive() then task.wait(0.4); return end
		local ch = getChar()
		local hum = getHum(ch)
		local rem = LS.getRemotes()

		-- Auto Sprint (or WalkSpeed Bypass > 17.5 while moving) via official toggleSprint so CombatClient plays SheathedSprint/SwordSprint!
		local wantSprintAnim = S.player.autoSprint or (S.player.speedBoost and hum and hum.MoveDirection.Magnitude > 0.1 and (tonumber(S.player.walkSpeed) or 42) > 17.5)
		if wantSprintAnim and hum then
			local isSprinting = LocalPlayer:GetAttribute("Sprinting") == true
			local busy = ch:GetAttribute("Blocking") == true or ch:GetAttribute("Ragdolled") == true
			local now = os.clock()
			if (not isSprinting) and (not busy) and (now - lastSprintAt) >= 0.22 then
				lastSprintAt = now
				triggerOfficialSprintToggle(true)
			end
		end

		-- Auto Heal (Cooked Fish/Food out-of-combat -> Healing Potions in-combat -> Crystal at <25% HP)
		if S.player.autoPotion and hum and hum.MaxHealth > 0 and (os.clock() - lastPotionAt) > 2.5 then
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
			appliedFog = true
			Lighting.FogEnd = 100000
		elseif appliedFog then
			appliedFog = false
			Lighting.FogEnd = origLight.FogEnd
		end

		task.wait(0.25)
	end)

	-- Zero-Fling Safe Noclip loop (Stepped) — pauses on ragdoll/hitstun, defers collision restore
	-- while overlapping solid parts, and clamps involuntary upward depenetration velocity spikes.
	local wasNoclipOn = false
	local deferRestoreUntil = 0
	local postRestoreClampUntil = 0
	regConn(RunService.Stepped:Connect(function()
		if not isAliveEpoch() then return end
		local active = isNoclipActive()
		local ch = getChar()
		if not ch then
			wasNoclipOn = false
			deferRestoreUntil = 0
			return
		end
		local hrp = getHRP(ch)
		local hum = getHum(ch)
		local now = os.clock()
		local humSt = hum and hum:GetState() or nil
		local isRagdollOrHit = (ch:GetAttribute("Ragdolled") == true)
			or (humSt == Enum.HumanoidStateType.Ragdoll)
			or (humSt == Enum.HumanoidStateType.FallingDown)
			or (humSt == Enum.HumanoidStateType.Physics)

		if active and not isRagdollOrHit then
			wasNoclipOn = true
			deferRestoreUntil = 0
			if type(ClientCtx.recordAndDisableCollision) == "function" then
				ClientCtx.recordAndDisableCollision(ch)
			else
				for _, p in ipairs(ch:GetDescendants()) do
					if p:IsA("BasePart") and p.CanCollide then
						p.CanCollide = false
					end
				end
			end
			-- Clamp abnormal upward physics-seam fling while noclipping (never interferes with normal Jump)
			if hrp and hum and not hum.Jump then
				local vel = hrp.AssemblyLinearVelocity
				if vel.Y > 52 then
					hrp.AssemblyLinearVelocity = Vector3.new(vel.X, 12, vel.Z)
				end
			end
		elseif wasNoclipOn then
			local overlapping = (not isRagdollOrHit)
				and type(ClientCtx.isCharOverlappingSolid) == "function"
				and ClientCtx.isCharOverlappingSolid(ch)
			if overlapping then
				if deferRestoreUntil == 0 then
					deferRestoreUntil = now + 1.25
				end
				if now < deferRestoreUntil then
					if type(ClientCtx.recordAndDisableCollision) == "function" then
						ClientCtx.recordAndDisableCollision(ch)
					end
					return
				end
			end
			wasNoclipOn = false
			deferRestoreUntil = 0
			if type(ClientCtx.restoreCharCollision) == "function" then
				ClientCtx.restoreCharCollision(ch)
			end
			postRestoreClampUntil = now + 0.18
		end

		if hrp and now < postRestoreClampUntil then
			local vel = hrp.AssemblyLinearVelocity
			if vel.Y > 24 and (not hum or not hum.Jump) then
				hrp.AssemblyLinearVelocity = Vector3.new(vel.X, 0, vel.Z)
			end
		end
	end))

	-- ========================================================================
	-- 3B. AUTO RODEO (GIANT TRUFFLE MOLE MOUNT TAMING — 100% GREEN + AUTO BRACE)
	-- ========================================================================
	local rodeoKeyA, rodeoKeyD = false, false
	local rodeoBracedIdx = {}
	local rodeoLastRig = nil
	local function releaseRodeoKeys()
		if rodeoKeyA then
			rodeoKeyA = false
			pcall(VirtualInputManager.SendKeyEvent, VirtualInputManager, false, Enum.KeyCode.A, false, game)
		end
		if rodeoKeyD then
			rodeoKeyD = false
			pcall(VirtualInputManager.SendKeyEvent, VirtualInputManager, false, Enum.KeyCode.D, false, game)
		end
	end
	regCleanup(releaseRodeoKeys)

	regConn(RunService.RenderStepped:Connect(function()
		if not isAliveEpoch() then return end
		if not (S.player and S.player.autoRodeo) then
			if rodeoKeyA or rodeoKeyD then releaseRodeoKeys() end
			return
		end
		local rsMod = LS.ps("RodeoState")
		local cur = type(rsMod) == "table" and rsMod.current or nil
		local st = cur and cur.state or nil
		if not (cur and st and not st.result and type(cur.at) == "number") then
			if rodeoKeyA or rodeoKeyD then releaseRodeoKeys() end
			if rodeoLastRig ~= nil then
				rodeoLastRig = nil
				table.clear(rodeoBracedIdx)
			end
			return
		end
		if rodeoLastRig ~= cur.rig then
			rodeoLastRig = cur.rig
			table.clear(rodeoBracedIdx)
		end

		local tNow = Workspace:GetServerTimeNow() - cur.at
		-- 1. PD balance steering: keep |x| dead-center inside green zone (< 0.38)
		local pred = (tonumber(st.x) or 0) + (tonumber(st.v) or 0) * 0.14
		local wantA = pred > 0.06
		local wantD = pred < -0.06
		if wantA ~= rodeoKeyA then
			rodeoKeyA = wantA
			pcall(VirtualInputManager.SendKeyEvent, VirtualInputManager, wantA, Enum.KeyCode.A, false, game)
		end
		if wantD ~= rodeoKeyD then
			rodeoKeyD = wantD
			pcall(VirtualInputManager.SendKeyEvent, VirtualInputManager, wantD, Enum.KeyCode.D, false, game)
		end

		-- 2. Auto-Brace: fire RodeoState.brace() exactly once per upcoming dive inside [-0.55, +0.08]
		if type(st.events) == "table" and type(rsMod.brace) == "function" then
			for idx, ev in ipairs(st.events) do
				if ev.kind == "dive" and not rodeoBracedIdx[idx] and not (st.braced and st.braced[idx]) then
					if tNow >= (ev.t - 0.55) and tNow <= (ev.t + 0.08) then
						rodeoBracedIdx[idx] = true
						pcall(rsMod.brace)
						break
					end
				end
			end
		end
	end))

	-- ========================================================================
	-- 4. ELDFORGE-STYLE 60-FPS NATIVE SCREENGUI 2D ESP + 3D HIGHLIGHT CHAMS
	-- ========================================================================
	local CoreGui = game:GetService("CoreGui")
	local espGui = nil
	local espPool = {}  -- [key] = { box, boxStroke, name, hpBg, hpFill, tracer, active, lastSeen }
	local chamPool = {} -- [model] = Highlight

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
		stroke.Thickness = 1.4
		stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		stroke.Parent = box

		local name = Instance.new("TextLabel")
		name.BackgroundTransparency = 1
		name.BorderSizePixel = 0
		name.Font = Enum.Font.GothamSemibold
		name.TextSize = 13
		name.TextStrokeTransparency = 0.25
		name.TextStrokeColor3 = Color3.new(0, 0, 0)
		name.AnchorPoint = Vector2.new(0.5, 1)
		name.Size = UDim2.fromOffset(240, 18)
		name.Visible = false
		name.Parent = parent

		local hpBg = Instance.new("Frame")
		hpBg.BackgroundColor3 = Color3.new(0, 0, 0)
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
		tracer.AnchorPoint = Vector2.new(0.5, 0.5)
		tracer.Visible = false
		tracer.Parent = parent

		local slot = {
			box       = box,
			boxStroke = stroke,
			name      = name,
			hpBg      = hpBg,
			hpFill    = hpFill,
			tracer    = tracer,
			active    = false,
		}
		espPool[key] = slot
		return slot
	end

	local function destroySlot(slot)
		if not slot then return end
		for _, obj in ipairs({ slot.box, slot.name, slot.hpBg, slot.tracer }) do
			if obj then pcall(function() obj:Destroy() end) end
		end
	end

	local function hideAllESP()
		for _, slot in pairs(espPool) do
			if slot.box then slot.box.Visible = false end
			if slot.name then slot.name.Visible = false end
			if slot.hpBg then slot.hpBg.Visible = false end
			if slot.tracer then slot.tracer.Visible = false end
		end
		for m, hl in pairs(chamPool) do
			pcall(function() hl:Destroy() end)
			chamPool[m] = nil
		end
	end

	local BIND_ESP = "FluffyLSEsp_" .. tostring(ClientCtx.Epoch)
	regCleanup(function()
		pcall(function() RunService:UnbindFromRenderStep(BIND_ESP) end)
		for _, slot in pairs(espPool) do destroySlot(slot) end
		table.clear(espPool)
		hideAllESP()
		if espGui then pcall(function() espGui:Destroy() end); espGui = nil end
	end)

	local activeChams = {}

	local function drawEntitySlot(key, worldPos, labelText, col, hpFrac, modelForCham, dist, frameNow)
		local cam = Workspace.CurrentCamera
		if not cam or not worldPos then return end
		local maxD = tonumber(S.esp.maxDist) or 600
		if dist > maxD then return end

		if modelForCham and S.esp.chams then
			activeChams[modelForCham] = true
			if not chamPool[modelForCham] or not chamPool[modelForCham].Parent then
				local chamCount = 0
				for _ in pairs(chamPool) do chamCount = chamCount + 1 end
				if chamCount < 25 then
					local hl = Instance.new("Highlight")
					hl.Name = "FluffyHighlight"
					hl.FillColor = col
					hl.OutlineColor = Color3.new(1, 1, 1)
					hl.FillTransparency = 0.72
					hl.OutlineTransparency = 0.2
					hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
					hl.Parent = modelForCham
					chamPool[modelForCham] = hl
				end
			end
		end

		local sp, onScr = cam:WorldToViewportPoint(worldPos + Vector3.new(0, 2, 0))
		if not onScr or sp.Z <= 0 then return end
		local slot = getOrAllocSlot(key)
		if not slot then return end
		slot.active = true
		slot.lastSeen = frameNow or os.clock()

		local scaleH = math.clamp(1600 / math.max(sp.Z, 4), 16, 110)
		local boxW = scaleH * 0.65
		local leftX = sp.X - boxW * 0.5
		local topY = sp.Y - scaleH * 0.4

		if slot.box then
			if S.esp.boxes then
				slot.box.Size = UDim2.fromOffset(boxW, scaleH)
				slot.box.Position = UDim2.fromOffset(leftX, topY)
				if slot.boxStroke then slot.boxStroke.Color = col end
				slot.box.Visible = true
			else
				slot.box.Visible = false
			end
		end

		if slot.name then
			if S.esp.names then
				local dTxt = S.esp.distance and (" [" .. math.floor(dist) .. "m]") or ""
				slot.name.Text = labelText .. dTxt
				slot.name.TextColor3 = col
				slot.name.Position = UDim2.fromOffset(sp.X, topY - 2)
				slot.name.Visible = true
			else
				slot.name.Visible = false
			end
		end

		if slot.hpBg and slot.hpFill then
			if hpFrac and S.esp.healthBar then
				local f = math.clamp(hpFrac, 0, 1)
				slot.hpBg.Position = UDim2.fromOffset(leftX - 6, topY)
				slot.hpBg.Size = UDim2.fromOffset(3, scaleH)
				slot.hpFill.Size = UDim2.fromScale(1, f)
				slot.hpFill.BackgroundColor3 = Color3.fromRGB(math.floor(255 * (1 - f)), math.floor(220 * f), 80)
				slot.hpBg.Visible = true
			else
				slot.hpBg.Visible = false
			end
		end

		if slot.tracer then
			if S.esp.tracers then
				local fx, fy = cam.ViewportSize.X * 0.5, cam.ViewportSize.Y - 12
				local dx, dy = sp.X - fx, sp.Y - fy
				local len = math.sqrt(dx * dx + dy * dy)
				slot.tracer.Position = UDim2.fromOffset((fx + sp.X) * 0.5, (fy + sp.Y) * 0.5)
				slot.tracer.Size = UDim2.fromOffset(len, 1.5)
				slot.tracer.Rotation = math.deg(math.atan2(dy, dx))
				slot.tracer.BackgroundColor3 = col
				slot.tracer.Visible = true
			else
				slot.tracer.Visible = false
			end
		end
	end

	local espHidden = true
	local lastEspPrune = 0
	RunService:BindToRenderStep(BIND_ESP, Enum.RenderPriority.Last.Value, function()
		if not isAliveEpoch() then return end
		local anyOn = S.esp.mobs or S.esp.bosses or S.esp.players or S.esp.gathering or S.esp.drops
		if not anyOn then
			if not espHidden then
				hideAllESP()
				espHidden = true
			end
			return
		end
		espHidden = false
		local frameNow = os.clock()
		table.clear(activeChams)
		for _, slot in pairs(espPool) do
			slot.active = false
		end

		local hrp = getHRP()
		local cam = Workspace.CurrentCamera
		local refPos = (hrp and hrp.Position) or (cam and cam.CFrame.Position) or Vector3.zero
		local maxD = tonumber(S.esp.maxDist) or 600

		-- 1. Players (blue + 3D Chams + HP Bar)
		if S.esp.players then
			for _, pl in ipairs(Players:GetPlayers()) do
				if pl ~= LocalPlayer and pl.Character then
					local ph = pl.Character:FindFirstChild("HumanoidRootPart")
					local phum = pl.Character:FindFirstChildOfClass("Humanoid")
					if ph and phum and phum.Health > 0 then
						local dist = (ph.Position - refPos).Magnitude
						if dist <= maxD then
							local frac = (phum.MaxHealth > 0) and (phum.Health / phum.MaxHealth) or 1
							local lv = pl:GetAttribute("Level")
							local lbl = (lv and ("Lv." .. tostring(lv) .. " ") or "") .. pl.DisplayName
							drawEntitySlot("P_" .. pl.UserId, ph.Position, lbl, Color3.fromRGB(96, 165, 250), frac, pl.Character, dist, frameNow)
						end
					end
				end
			end
		end

		-- 2. Mobs & Bosses (gold + Chams for Bosses, red for Mobs, Level + HP Bar)
		if S.esp.mobs or S.esp.bosses then
			for _, h in ipairs(getAllMobs(maxD)) do
				if isMobAlive(h) then
					local boss = isBossModel(h)
					if (boss and S.esp.bosses) or ((not boss) and S.esp.mobs) then
						local cf = getMobCF(h)
						if cf then
							local dist = (cf.Position - refPos).Magnitude
							local hp, maxHp = getMobHP(h)
							local frac = (maxHp > 0) and (hp / maxHp) or 1
							local lv = h:GetAttribute("Level") or h:GetAttribute("MobLevel")
							local lbl = (lv and ("Lv." .. tostring(lv) .. " ") or "") .. getMobDisplayName(h)
							local col = boss and Color3.fromRGB(251, 191, 36) or Color3.fromRGB(248, 113, 113)
							local chamModel = (boss and h:IsA("Model")) and h or nil
							drawEntitySlot(h, cf.Position, lbl, col, frac, chamModel, dist, frameNow)
						end
					end
				end
			end
		end

		-- 3. Gathering Nodes (emerald)
		if S.esp.gathering then
			local shownNodes = 0
			for _, node in ipairs(CollectionService:GetTagged("GatherNode")) do
				if node:IsA("Model") and node.Parent and node:GetAttribute("Depleted") ~= true then
					local pv = node:GetPivot()
					local dist = (pv.Position - refPos).Magnitude
					if dist <= maxD then
						shownNodes = shownNodes + 1
						drawEntitySlot(node, pv.Position, tostring(node:GetAttribute("Node") or node.Name), Color3.fromRGB(52, 211, 153), nil, nil, dist, frameNow)
						if shownNodes >= 40 then break end
					end
				end
			end
		end

		-- 4. Ground Drops & RareDrops (lime)
		if S.esp.drops then
			for _, fn in ipairs({ "GroundItems", "RareDrops" }) do
				local f = Workspace:FindFirstChild(fn)
				if f then
					for _, it in ipairs(f:GetChildren()) do
						local pos = it:IsA("BasePart") and it.Position or (it:IsA("Model") and it:GetPivot().Position)
						if pos then
							local dist = (pos - refPos).Magnitude
							if dist <= maxD then
								drawEntitySlot(it, pos, it.Name, Color3.fromRGB(190, 242, 100), nil, nil, dist, frameNow)
							end
						end
					end
				end
			end
		end

		-- Prune stale/disabled 3D chams
		for m, hl in pairs(chamPool) do
			if (not S.esp.chams) or (not activeChams[m]) or (not m.Parent) or (not hl.Parent) then
				pcall(function() hl:Destroy() end)
				chamPool[m] = nil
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
					if slot.box then slot.box.Visible = false end
					if slot.name then slot.name.Visible = false end
					if slot.hpBg then slot.hpBg.Visible = false end
					if slot.tracer then slot.tracer.Visible = false end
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

		local bg = Instance.new("Frame")
		bg.Size = UDim2.fromScale(1, 1)
		bg.BackgroundColor3 = Color3.fromRGB(12, 13, 17)
		bg.BorderSizePixel = 0
		bg.Parent = sg

		local card = Instance.new("Frame")
		card.Size = UDim2.fromOffset(420, 190)
		card.AnchorPoint = Vector2.new(0.5, 0.5)
		card.Position = UDim2.fromScale(0.5, 0.5)
		card.BackgroundColor3 = Color3.fromRGB(20, 22, 28)
		card.BorderSizePixel = 0
		card.Parent = bg
		Instance.new("UICorner", card).CornerRadius = UDim.new(0, 10)
		local stroke = Instance.new("UIStroke", card)
		stroke.Color = Color3.fromRGB(52, 58, 70)

		local title = Instance.new("TextLabel")
		title.Size = UDim2.new(1, -24, 0, 28)
		title.Position = UDim2.fromOffset(12, 14)
		title.BackgroundTransparency = 1
		title.Font = Enum.Font.GothamBold
		title.TextSize = 16
		title.TextColor3 = Color3.fromRGB(163, 230, 53)
		title.Text = "FLUFFY · LOW-POWER AFK"
		title.Parent = card

		local body = Instance.new("TextLabel")
		body.Size = UDim2.new(1, -24, 0, 54)
		body.Position = UDim2.fromOffset(12, 46)
		body.BackgroundTransparency = 1
		body.Font = Enum.Font.GothamMedium
		body.TextSize = 13
		body.TextColor3 = Color3.fromRGB(235, 238, 244)
		body.TextWrapped = true
		body.Text = "3D Rendering paused to save GPU & RAM."
		body.Parent = card

		local sub = Instance.new("TextLabel")
		sub.Size = UDim2.new(1, -24, 0, 36)
		sub.Position = UDim2.fromOffset(12, 102)
		sub.BackgroundTransparency = 1
		sub.Font = Enum.Font.Gotham
		sub.TextSize = 12
		sub.TextColor3 = Color3.fromRGB(154, 160, 174)
		sub.TextWrapped = true
		sub.Text = "Press RightShift for Hub Menu"
		sub.Parent = card

		local btn = Instance.new("TextButton")
		btn.Size = UDim2.fromOffset(170, 30)
		btn.AnchorPoint = Vector2.new(0.5, 1)
		btn.Position = UDim2.new(0.5, 0, 1, -14)
		btn.BackgroundColor3 = Color3.fromRGB(38, 44, 56)
		btn.Font = Enum.Font.GothamBold
		btn.TextSize = 12
		btn.TextColor3 = Color3.fromRGB(240, 242, 246)
		btn.Text = "Restore 3D View"
		btn.AutoButtonColor = true
		btn.BorderSizePixel = 0
		btn.Parent = card
		Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 6)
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
