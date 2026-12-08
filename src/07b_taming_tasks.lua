-- ============================================================================
-- FLUFFY (LINK START) — 07B AUTO TAMING (PATROL, TRUST APPROACH & PERFECT FEED)
-- ============================================================================
do (function()
	local Players    = game:GetService("Players")
	local RunService = game:GetService("RunService")
	local Workspace  = game:GetService("Workspace")
	local LocalPlayer = Players.LocalPlayer

	local S, LS         = ClientCtx.S, ClientCtx.LS
	local isAliveEpoch  = ClientCtx.isAliveEpoch
	local regConn       = ClientCtx.regConn
	local regCleanup    = ClientCtx.regCleanup
	local regTask       = ClientCtx.regTask
	local spawnLoop     = ClientCtx.spawnLoop
	local getHRP        = ClientCtx.getHRP
	local isLocalAlive  = ClientCtx.isLocalAlive
	local getMobCF      = ClientCtx.getMobCF
	local getMobId      = ClientCtx.getMobId
	local isMobAlive    = ClientCtx.isMobAlive
	local getAllMobs    = ClientCtx.getAllMobs
	local resolveMobHandle = ClientCtx.resolveMobHandle
	local getSpawnZoneForMob = ClientCtx.getSpawnZoneForMob
	local moveToCFrame  = ClientCtx.moveToCFrame
	local cancelMove    = ClientCtx.cancelMove
	local notify        = ClientCtx.notify

	-- Verified against ReplicatedStorage.Shared.FamiliarData & MountData (place=126607615038559)
	local TAME_CATALOG = {
		{ label = "Wolf (Wolf Cub)",             mobId = "Wolf",             species = "WolfCub",      taming = 0,  isMount = false, food = "Boar Skewer" },
		{ label = "Ragout Rabbit",               mobId = "RagoutRabbit",     species = "RagoutRabbit", taming = 0,  isMount = false, food = "Marigold" },
		{ label = "Snow Rabbit",                 mobId = "SnowRabbit",       species = "SnowRabbit",   taming = 0,  isMount = false, food = "Marigold" },
		{ label = "Truffle Mole",                mobId = "TruffleMole",      species = "TruffleMole",  taming = 0,  isMount = false, food = "Peanuts" },
		{ label = "Trembling Ox (Ox Calf)",      mobId = "TremblingOx",      species = "OxCalf",       taming = 10, isMount = false, food = "Aloe" },
		{ label = "Storm Hornet (Hornet)",       mobId = "StormHornet",      species = "Hornet",       taming = 10, isMount = false, food = "Tremble Shortcake" },
		{ label = "Whip Spider (Silkling)",      mobId = "WhipSpider",       species = "Silkling",     taming = 20, isMount = false, food = "Moth Wings" },
		{ label = "Hollow Owl (Owlet)",          mobId = "HollowOwl",        species = "Owlet",        taming = 20, isMount = false, food = "Moth Wings" },
		{ label = "Mistwood Squirrel (Nutkin)",  mobId = "AcornHoarder",     species = "Nutkin",       taming = 20, isMount = false, food = "Hoarded Acorns" },
		{ label = "Burl Lurker (Burlkin)",       mobId = "BurlLurker",       species = "Burlkin",      taming = 20, isMount = false, food = "Tree Sap" },
		{ label = "Giant Truffle Mole (Mount)",  mobId = "GiantTruffleMole", species = "GiantMole",    taming = 75, isMount = true,  food = "Rodeo / Dig" },
		{ label = "Mistbough Leo (Mount)",       mobId = "MistboughLeo",     species = "MistLeo",      taming = 75, isMount = true,  food = "Parry 4x" },
	}

	local BY_LABEL = {}
	local BY_MOBID = {}
	local TAME_DROPDOWN_VALUES = { "All Tameable" }
	for _, entry in ipairs(TAME_CATALOG) do
		BY_LABEL[entry.label] = entry
		BY_MOBID[entry.mobId] = entry
		table.insert(TAME_DROPDOWN_VALUES, entry.label)
	end
	ClientCtx.TameCatalog = TAME_CATALOG
	ClientCtx.TameDropdownValues = TAME_DROPDOWN_VALUES

	ClientCtx.TameState = {
		status        = "Idle",
		activeMob     = "None",
		phase         = "idle",
		trust         = 0,
		trustNeed     = 0,
		requiredFood  = "-",
		rolledCount   = 0,
		killedCount   = 0,
		friendlyFound = 0,
		tamedCount    = 0,
		nearbyCount   = 0,
	}
	local TS = ClientCtx.TameState

	local visitedHandles = {} -- [handle] = expireClock (os.clock() + 605)
	local activeFeedHandle = nil
	local lastFeedFireAt = 0
	local lastMountTameAt = 0
	local lastZoneGlideAt = 0
	local lastHopAt = 0

	local function isGuardPaused()
		local c = ClientCtx.Combat
		return c ~= nil and (c.playerGuardPaused == true or c.staffGuardPaused == true)
	end

	local function getPlayerTamingStat()
		local v = LocalPlayer:GetAttribute("StatTaming")
			or LocalPlayer:GetAttribute("Taming")
			or LocalPlayer:GetAttribute("Stat_Taming")
			or LocalPlayer:GetAttribute("TamingSkill")
		return tonumber(v) or 0
	end

	local function isMobPassive(mobId)
		local md = LS.shared("MobData")
		local def = md and mobId and md[mobId]
		if type(def) == "table" then
			return def.attacks == nil or #def.attacks == 0
		end
		return mobId == "RagoutRabbit" or mobId == "SnowRabbit" or mobId == "TruffleMole"
	end

	local function getFoodLabelForHandle(handle)
		local mobId = handle and handle:GetAttribute("MobId")
		local cat = mobId and BY_MOBID[mobId]
		if cat then return cat.food end
		local fd = LS.shared("FamiliarData")
		if fd and type(fd.forMob) == "function" and mobId then
			local sp = fd.forMob(mobId)
			if sp and type(fd.tameFoodOf) == "function" then
				local foodId = fd.tameFoodOf(sp)
				local idMod = LS.shared("ItemData")
				local item = idMod and idMod.Items and foodId and idMod.Items[foodId]
				return (item and item.name) or tostring(foodId or "-")
			end
		end
		return "-"
	end

	local function getAllMobHandles()
		local ms = LS.ps("MobState")
		if ms and type(ms.handles) == "function" then
			local ok, list = pcall(ms.handles)
			if ok and type(list) == "table" then
				return list
			end
		end
		-- Fallback to getAllMobs if MobState is unavailable
		local out = {}
		local mobs = getAllMobs(S.tame.maxRange or 1200, false)
		for _, m in ipairs(mobs) do
			local h = resolveMobHandle(m)
			if h then table.insert(out, h) end
		end
		return out
	end

	local function getHandlePos(handle)
		if not handle or not handle.Parent then return nil end
		local cf = getMobCF(handle)
		if cf then return cf.Position end
		if handle:IsA("CFrameValue") then
			return handle.Value.Position
		end
		return nil
	end

	local function findActiveFriendlyHandle()
		local nowServer = Workspace:GetServerTimeNow()
		local uid = LocalPlayer.UserId
		local handles = getAllMobHandles()
		for _, h in ipairs(handles) do
			if h and h.Parent then
				if h:GetAttribute("FriendlyTo") == uid then
					local untilT = tonumber(h:GetAttribute("FriendlyUntil")) or 0
					if untilT > nowServer then
						return h, "familiar"
					end
				end
				if h:GetAttribute("MountTamer") == uid then
					return h, "mount"
				end
			end
		end
		return nil, nil
	end

	local function isTargetAllowed(mobId)
		local cat = BY_MOBID[mobId]
		if not cat then return false end
		local sel = tostring(S.tame.targetMob or "All Tameable")
		if sel == "All Tameable" then
			if cat.isMount and not S.tame.includeMounts then
				return false
			end
			-- If player's Taming stat is readable and lower than required, skip un-tameable high-floor mobs in All mode
			local tStat = getPlayerTamingStat()
			if cat.taming > 0 and tStat < cat.taming then
				return false
			end
			return true
		end
		local chosen = BY_LABEL[sel]
		if chosen then
			return chosen.mobId == mobId
		end
		return mobId == sel
	end

	local function pruneVisited()
		local now = os.clock()
		for h, exp in pairs(visitedHandles) do
			if not h or not h.Parent or exp <= now then
				visitedHandles[h] = nil
			end
		end
	end

	local function findNearestPatrolTarget(ignoreVisited)
		local hrp = getHRP()
		if not hrp then return nil, 0 end
		local myPos = hrp.Position
		local maxRange = tonumber(S.tame.maxRange) or 1200
		local now = os.clock()
		local handles = getAllMobHandles()
		local bestH, bestDist = nil, math.huge
		local totalMatching = 0

		for _, h in ipairs(handles) do
			if h and h.Parent then
				local mobId = h:GetAttribute("MobId")
				if mobId and isTargetAllowed(mobId) then
					local hp = tonumber(h:GetAttribute("Health"))
					if hp == nil or hp > 0 then
						local pos = getHandlePos(h)
						if pos then
							local d = (pos - myPos).Magnitude
							if d <= maxRange then
								totalMatching += 1
								local exp = visitedHandles[h]
								if ignoreVisited or not exp or exp <= now then
									if d < bestDist then
										bestDist = d
										bestH = h
									end
								end
							end
						end
					end
				end
			end
		end
		return bestH, bestDist, totalMatching
	end

	local function safeApproachPos(mobPos, desiredRadius)
		local hrp = getHRP()
		if not hrp then return CFrame.new(mobPos) end
		local flat = Vector3.new(hrp.Position.X - mobPos.X, 0, hrp.Position.Z - mobPos.Z)
		local dir = flat.Magnitude > 0.25 and flat.Unit or Vector3.new(1, 0, 0)
		local targetPos = mobPos + dir * desiredRadius
		return CFrame.lookAt(targetPos, Vector3.new(mobPos.X, targetPos.Y, mobPos.Z))
	end

	-- Hook FamiliarEvent & MountEvent for instant Friendly detection & Auto Perfect Feed
	local function bindTameRemotes()
		local rem = LS.getRemotes()
		if not rem then return end

		if rem.FamiliarEvent then
			regConn(rem.FamiliarEvent.OnClientEvent:Connect(function(kind, handle, a, b, c, d)
				if not isAliveEpoch() then return end

				if kind == "Befriend" and typeof(handle) == "Instance" then
					TS.friendlyFound += 1
					local mobId = handle:GetAttribute("MobId") or tostring(a or "Pet")
					local food = getFoodLabelForHandle(handle)
					TS.activeMob = tostring(handle:GetAttribute("DisplayName") or mobId)
					TS.requiredFood = food
					if S.tame.enabled then
						cancelMove()
						notify("Auto Tame", ("Friendly %s ditemukan! Makanan: %s"):format(TS.activeMob, food), 4.5)
					end

				elseif kind == "Feed" and typeof(handle) == "Instance" and typeof(a) == "number" and typeof(b) == "number" and typeof(c) == "number" then
					activeFeedHandle = handle
					TS.phase = "feed"
					TS.status = "Feeding (Perfect)..."
					if S.tame.autoPerfectFeed then
						local startTime = a
						local duration = b
						local centre = c
						local biasSec = (tonumber(S.tame.feedBiasMs) or 0) / 1000
						local targetServerTime = startTime + (centre * duration) + biasSec
						local deadline = os.clock() + math.max(duration + 0.5, 2.0)

						regTask(task.spawn(function()
							while isAliveEpoch() and activeFeedHandle == handle and os.clock() < deadline do
								local nowSrv = Workspace:GetServerTimeNow()
								local remSec = targetServerTime - nowSrv
								if remSec <= 0.012 then
									local r = LS.getRemotes()
									if r and r.FamiliarRequest then
										pcall(r.FamiliarRequest.FireServer, r.FamiliarRequest, "FeedPress", Workspace:GetServerTimeNow())
									end
									activeFeedHandle = nil
									break
								end
								if remSec > 0.06 then
									task.wait(math.min(remSec - 0.03, 0.05))
								else
									task.wait()
								end
							end
						end))
					end

				elseif kind == "FeedResult" then
					if activeFeedHandle == handle then
						activeFeedHandle = nil
					end

				elseif kind == "Tamed" then
					activeFeedHandle = nil
					TS.tamedCount += 1
					TS.phase = "tamed"
					TS.status = "Tamed!"
					notify("Auto Tame", "Pet berhasil di-tame!", 4.5)

				elseif kind == "TameOver" then
					if activeFeedHandle == handle then
						activeFeedHandle = nil
					end
				end
			end))
		end

		if rem.MountEvent then
			regConn(rem.MountEvent.OnClientEvent:Connect(function(kind, handle)
				if not isAliveEpoch() then return end
				if kind == "ChaseStart" and typeof(handle) == "Instance" then
					TS.friendlyFound += 1
					if S.tame.enabled then
						cancelMove()
						notify("Auto Tame", "Mount chase dimulai! Parry sampai tired.", 4.5)
					end
				elseif kind == "Tamed" then
					TS.tamedCount += 1
					TS.status = "Mount Tamed!"
					notify("Auto Tame", "Mount berhasil di-tame!", 4.5)
				end
			end))
		end
	end

	bindTameRemotes()

	-- Exposed helper actions for UI buttons
	function ClientCtx.resetTameCooldowns()
		table.clear(visitedHandles)
		notify("Auto Tame", "Cooldown patrol mob di-reset.", 2.0)
	end

	function ClientCtx.glideToNearestTameable()
		local h, dist = findNearestPatrolTarget(true)
		if not h then
			notify("Auto Tame", "Tidak ada mob tameable yang cocok di sekitar.", 2.5)
			return
		end
		local pos = getHandlePos(h)
		if not pos then return end
		local name = tostring(h:GetAttribute("DisplayName") or h:GetAttribute("MobId") or "Mob")
		notify("Auto Tame", ("Gliding ke %s (%dm)..."):format(name, math.floor(dist)), 2.5)
		task.spawn(function()
			moveToCFrame(safeApproachPos(pos, 24), nil, function()
				return not isAliveEpoch() or not h.Parent
			end)
		end)
	end

	regCleanup(function()
		activeFeedHandle = nil
		table.clear(visitedHandles)
	end)

	-- Main Auto Tame loop
	spawnLoop("AutoTame", function()
		if not isAliveEpoch() then return end
		if not S.tame.enabled then
			TS.status = "Idle"
			TS.phase = "idle"
			task.wait(0.4)
			return
		end
		if isGuardPaused() then
			TS.status = "Paused (Guard)"
			task.wait(0.4)
			return
		end
		if not isLocalAlive() then
			TS.status = "Waiting Respawn"
			task.wait(0.5)
			return
		end

		pruneVisited()
		local hrp = getHRP()
		if not hrp then
			task.wait(0.3)
			return
		end

		-- Priority 1: Handle active Friendly Familiar or Mount Chase
		local friendlyH, friendlyKind = findActiveFriendlyHandle()
		if friendlyH then
			local fPos = getHandlePos(friendlyH)
			local fName = tostring(friendlyH:GetAttribute("DisplayName") or friendlyH:GetAttribute("MobId") or "Pet")
			local mobId = tostring(friendlyH:GetAttribute("MobId") or "")
			TS.activeMob = fName
			TS.requiredFood = getFoodLabelForHandle(friendlyH)

			if friendlyKind == "mount" then
				TS.phase = "mount"
				local mPhase = tostring(friendlyH:GetAttribute("MountPhase") or "")
				local parries = tonumber(friendlyH:GetAttribute("MountParries")) or 0
				local need = tonumber(friendlyH:GetAttribute("MountNeed")) or 4
				TS.trust = parries
				TS.trustNeed = need
				if mPhase == "tired" then
					TS.status = ("Mount Tired: %s"):format(fName)
					if fPos and S.tame.autoApproach and (fPos - hrp.Position).Magnitude > 10 then
						moveToCFrame(safeApproachPos(fPos, 7), nil, function()
							return not S.tame.enabled or not friendlyH.Parent or friendlyH:GetAttribute("MountPhase") ~= "tired"
						end)
					end
					if S.tame.autoMountTame and (os.clock() - lastMountTameAt) > 1.2 then
						local r = LS.getRemotes()
						if r and r.MountRequest then
							lastMountTameAt = os.clock()
							pcall(r.MountRequest.FireServer, r.MountRequest, "Tame", friendlyH)
						end
					end
				else
					TS.status = ("Mount Chase: %s (%d/%d)"):format(fName, parries, need)
				end
				task.wait(0.2)
				return
			end

			-- Familiar handling
			local tamePhase = tostring(friendlyH:GetAttribute("TamePhase") or "")
			local trust = tonumber(friendlyH:GetAttribute("TameTrust")) or 0
			local need = tonumber(friendlyH:GetAttribute("TameNeed")) or 5
			TS.trust = trust
			TS.trustNeed = need

			if S.tame.stopOnFriendly and tamePhase ~= "ready" then
				TS.phase = "friendly"
				TS.status = ("Friendly Found: %s (Manual)"):format(fName)
				task.wait(0.3)
				return
			end

			if tamePhase == "ready" then
				TS.phase = "ready"
				TS.status = ("Ready to Feed: %s (%s)"):format(fName, TS.requiredFood)
				if fPos then
					local d = (fPos - hrp.Position).Magnitude
					if d > 8.0 and S.tame.autoApproach then
						moveToCFrame(safeApproachPos(fPos, 5.5), nil, function()
							return not S.tame.enabled or not friendlyH.Parent or friendlyH:GetAttribute("TamePhase") ~= "ready"
						end)
					elseif d <= 9.2 and S.tame.autoFeed and activeFeedHandle ~= friendlyH and (os.clock() - lastFeedFireAt) > 1.8 then
						local r = LS.getRemotes()
						if r and r.FamiliarRequest then
							lastFeedFireAt = os.clock()
							pcall(r.FamiliarRequest.FireServer, r.FamiliarRequest, "Feed", friendlyH)
						end
					end
				end
				task.wait(0.2)
				return
			elseif tamePhase == "test" then
				TS.phase = "test"
				local passive = isMobPassive(mobId)
				TS.status = ("Trust Test: %s (%d/%d %s)"):format(fName, math.floor(trust), math.floor(need), passive and "Stand Still" or "Parry/Dodge")
				if fPos and S.tame.autoApproach then
					local d = (fPos - hrp.Position).Magnitude
					if passive then
						-- Passive mobs require standing still within 9 studs
						if d > 7.5 then
							moveToCFrame(safeApproachPos(fPos, 5.0), nil, function()
								return not S.tame.enabled or not friendlyH.Parent or friendlyH:GetAttribute("TamePhase") ~= "test"
							end)
						end
					else
						-- Aggressive mobs: stay within test range (~8-11 studs), let Auto Parry handle attacks
						if d > 12.5 then
							moveToCFrame(safeApproachPos(fPos, 8.5), nil, function()
								return not S.tame.enabled or not friendlyH.Parent or friendlyH:GetAttribute("TamePhase") ~= "test"
							end)
						end
					end
				end
				task.wait(0.25)
				return
			else
				TS.phase = "friendly"
				TS.status = ("Friendly! Approaching %s"):format(fName)
				if fPos and S.tame.autoApproach then
					local d = (fPos - hrp.Position).Magnitude
					if d > 11.0 then
						moveToCFrame(safeApproachPos(fPos, 8.0), nil, function()
							return not S.tame.enabled or not friendlyH.Parent
								or friendlyH:GetAttribute("FriendlyTo") ~= LocalPlayer.UserId
								or friendlyH:GetAttribute("TamePhase") == "test"
						end)
					end
				end
				task.wait(0.25)
				return
			end
		end

		-- Priority 2: Patrol tameable mobs to trigger Befriend roll (<= 40 studs)
		TS.activeMob = "None"
		TS.phase = "patrol"
		if not S.tame.autoPatrol then
			TS.status = "Watching (Patrol Off)"
			task.wait(0.4)
			return
		end

		local targetH, targetDist, totalMatching = findNearestPatrolTarget(false)
		TS.nearbyCount = totalMatching or 0

		if not targetH then
			-- Try gliding to a known SpawnZone for the specifically chosen mob if none streamed nearby
			local sel = tostring(S.tame.targetMob or "All Tameable")
			local chosen = BY_LABEL[sel]
			if chosen and type(getSpawnZoneForMob) == "function" and (os.clock() - lastZoneGlideAt) > 15 then
				local zcf = getSpawnZoneForMob(chosen.mobId)
				if zcf and (zcf.Position - hrp.Position).Magnitude > 60 then
					lastZoneGlideAt = os.clock()
					TS.status = ("Moving to %s zone..."):format(chosen.mobId)
					moveToCFrame(zcf, nil, function()
						if not S.tame.enabled or not S.tame.autoPatrol then return true end
						local fh = findActiveFriendlyHandle()
						return fh ~= nil
					end)
					task.wait(0.3)
					return
				end
			end

			if tostring(S.tame.onFailedRoll or "") == "Server Hop" and TS.rolledCount > 0 and (os.clock() - lastHopAt) > 12 and type(ClientCtx.hopServer) == "function" then
				lastHopAt = os.clock()
				TS.status = "All rolled -> Server Hopping..."
				notify("Auto Tame", "Semua mob sudah di-roll. Server hopping untuk mob fresh...", 3.5)
				ClientCtx.hopServer()
				task.wait(2.0)
				return
			end

			TS.status = ("Waiting respawn/CD (Nearby: %d)"):format(TS.nearbyCount)
			task.wait(0.8)
			return
		end

		local tPos = getHandlePos(targetH)
		if not tPos then
			task.wait(0.2)
			return
		end

		local tName = tostring(targetH:GetAttribute("DisplayName") or targetH:GetAttribute("MobId") or "Mob")
		TS.status = ("Patrol: %s (%dm)"):format(tName, math.floor(targetDist))

		if targetDist > 30 then
			moveToCFrame(safeApproachPos(tPos, 24), nil, function()
				if not S.tame.enabled or not S.tame.autoPatrol then return true end
				if not targetH.Parent then return true end
				local fh = findActiveFriendlyHandle()
				return fh ~= nil
			end)
		end

		if not S.tame.enabled or not isAliveEpoch() then return end

		-- Dwell briefly inside 40 studs so server runs Befriend roll
		local dwellEnd = os.clock() + 1.15
		local becameFriendly = false
		while os.clock() < dwellEnd and S.tame.enabled and isAliveEpoch() and targetH.Parent do
			local fh = findActiveFriendlyHandle()
			if fh then
				becameFriendly = true
				break
			end
			task.wait(0.15)
		end

		if not becameFriendly and targetH.Parent then
			TS.rolledCount += 1
			local mode = tostring(S.tame.onFailedRoll or "Wait Cooldown")
			local combat = ClientCtx.Combat
			if mode == "Kill Failed Mob" and combat and type(combat.engageTargetStep) == "function" then
				TS.phase = "kill"
				TS.status = ("Killing Failed: %s"):format(tName)
				local killDeadline = os.clock() + 35
				local lastStepT = os.clock()
				local killed = false
				local abortedFriendly = false

				while os.clock() < killDeadline and S.tame.enabled and isAliveEpoch() and not isGuardPaused() and isLocalAlive() do
					if tostring(S.tame.onFailedRoll or "") ~= "Kill Failed Mob" then break end
					if findActiveFriendlyHandle() ~= nil then
						abortedFriendly = true
						break
					end
					if not targetH.Parent or not isMobAlive(targetH, false) then
						killed = true
						break
					end
					-- Never hit a mob that just became friendly
					if targetH:GetAttribute("FriendlyTo") == LocalPlayer.UserId then
						abortedFriendly = true
						break
					end
					local nowT = os.clock()
					local dt = math.clamp(nowT - lastStepT, 0.005, 0.08)
					lastStepT = nowT
					combat.engageTargetStep(targetH, dt, function()
						return S.tame.enabled and isAliveEpoch() and not isGuardPaused() and findActiveFriendlyHandle() == nil
					end, false)
					RunService.Heartbeat:Wait()
				end

				if killed then
					TS.killedCount += 1
				elseif not abortedFriendly and targetH.Parent then
					-- Timed out or stopped before kill; put on cooldown so we don't loop forever
					visitedHandles[targetH] = os.clock() + 605
				end
			else
				-- Server Befriend.rollsBack = 600s; mark visited so we move to the next mob immediately
				visitedHandles[targetH] = os.clock() + 605
			end
		end
		task.wait(0.1)
	end)
end)() end
