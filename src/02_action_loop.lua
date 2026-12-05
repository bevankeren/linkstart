-- ============================================================================
-- FLUFFY (LINK START) — 02 COMBAT ACTION LOOP, AUTO FARM & DROP COLLECTION
-- ============================================================================
do
	local Players           = game:GetService("Players")
	local RunService        = game:GetService("RunService")
	local Workspace         = game:GetService("Workspace")
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local LocalPlayer       = Players.LocalPlayer

	local S, LS             = ClientCtx.S, ClientCtx.LS
	local isAliveEpoch      = ClientCtx.isAliveEpoch
	local spawnLoop         = ClientCtx.spawnLoop
	local getChar           = ClientCtx.getChar
	local getHRP            = ClientCtx.getHRP
	local getHum            = ClientCtx.getHum
	local isLocalAlive      = ClientCtx.isLocalAlive
	local getMobCF          = ClientCtx.getMobCF
	local isMobAlive        = ClientCtx.isMobAlive
	local isBossModel       = ClientCtx.isBossModel
	local getMobId          = ClientCtx.getMobId
	local getMobDisplayName = ClientCtx.getMobDisplayName
	local getAllMobs         = ClientCtx.getAllMobs
	local getSpawnZoneCFrame= ClientCtx.getSpawnZoneCFrame
	local getSpawnZoneForMob= ClientCtx.getSpawnZoneForMob
	local moveToCFrame      = ClientCtx.moveToCFrame
	local isMoveActive      = ClientCtx.isMoveActive

	local Combat = {
		currentTarget     = nil,
		targetName        = "None",
		status            = "Idle",
		playerGuardPaused = false,
		staffGuardPaused  = false,
		comboIdx          = 0,
		attackSeq         = 100,
		nextSwingAt       = 0,
		nextSkillAt       = 0,
		skillCooldowns    = {},
		orbitAngle        = 0,
		lastLoopT         = os.clock(),
	}
	ClientCtx.Combat = Combat

	local function isGuardPaused()
		return Combat.playerGuardPaused == true or Combat.staffGuardPaused == true
	end

	local function getMobReach(mob)
		local ms = LS.ps("MobState")
		if ms and type(ms.boxOf) == "function" then
			local ok, _, sz = pcall(ms.boxOf, mob)
			if ok and typeof(sz) == "Vector3" then
				return math.max(sz.X, sz.Z) * 0.5
			end
		end
		return 2.5
	end

	local function pickFarmTarget(ignoreRange)
		local hrp = getHRP()
		if not hrp then return nil end
		local myPos = hrp.Position
		local maxR = ignoreRange and nil or (tonumber(S.farm.maxRange) or 180)
		local mobs = getAllMobs(maxR)

		local zoneCF = (S.farm.mode == "Spawn Zone") and getSpawnZoneCFrame(S.farm.selectedZone) or nil
		local best, bestScore = nil, math.huge

		for _, h in ipairs(mobs) do
			if S.farm.skipShelled and h:GetAttribute("Shelled") == true then
				-- Skip shelled crabs/mobs when requested
			else
				local cf = getMobCF(h)
				if cf then
					local dPlayer = (cf.Position - myPos).Magnitude
					local mId = getMobId(h) or ""
					local mName = getMobDisplayName(h)
					local okMode = true
					if S.farm.mode == "Selected Mob" then
						local sel = S.farm.selectedMobs or {}
						okMode = sel[mId] == true or sel[mName] == true
					elseif S.farm.mode == "Spawn Zone" and zoneCF then
						okMode = (cf.Position - zoneCF.Position).Magnitude <= 160
					end
					if okMode then
						local score = dPlayer
						if S.farm.mode == "Boss Priority" and isBossModel(h) then
							score = score * 0.25
						end
						if score < bestScore then
							best = h
							bestScore = score
						end
					end
				end
			end
		end
		return best
	end

	local function getFallbackFarmCFrame()
		if S.farm.mode == "Spawn Zone" then
			return getSpawnZoneCFrame(S.farm.selectedZone), tostring(S.farm.selectedZone)
		elseif S.farm.mode == "Selected Mob" then
			local sel = S.farm.selectedMobs
			if type(sel) == "table" and next(sel) ~= nil then
				local zcf, zName = getSpawnZoneForMob(sel)
				if zcf then return zcf, zName end
			end
		end
		-- Fallback for Nearest Mob / Boss Priority / unmapped mob: nearest SpawnZone on floor
		return getSpawnZoneForMob(nil)
	end

	local function computeFarmTargetCF(mob, dt)
		local cf = getMobCF(mob)
		if not cf then return nil end
		local reach = getMobReach(mob)
		local dist = reach + (tonumber(S.farm.attackDist) or 5.5)
		local yOff = tonumber(S.farm.hoverOffset) or 0
		local mode = S.farm.positionMode or "Behind"

		local pos
		if mode == "Orbit" then
			Combat.orbitAngle = (Combat.orbitAngle + (tonumber(S.farm.orbitSpeed) or 2.6) * dt) % (math.pi * 2)
			pos = cf.Position + Vector3.new(math.cos(Combat.orbitAngle) * dist, yOff, math.sin(Combat.orbitAngle) * dist)
		elseif mode == "Front" then
			pos = (cf * CFrame.new(0, yOff, -dist)).Position
		elseif mode == "Above" then
			pos = cf.Position + Vector3.new(0, math.max(dist + 2, 7) + yOff, 0)
		else -- "Behind"
			pos = (cf * CFrame.new(0, yOff, dist)).Position
		end
		local lookAt = Vector3.new(cf.Position.X, pos.Y, cf.Position.Z)
		if (lookAt - pos).Magnitude < 0.1 then
			return CFrame.new(pos)
		end
		return CFrame.lookAt(pos, lookAt)
	end

	local function ensureUnsheathed(cr, char)
		if not S.farm.autoUnsheathe then return true end
		if char:GetAttribute("Sheathed") == true then
			pcall(cr.FireServer, cr, "Sheathe", false)
			return false
		end
		return true
	end

	local function fireCombatRotation(target)
		local now = os.clock()
		local char = getChar()
		local hrp = getHRP(char)
		local rem = LS.getRemotes()
		local cr = rem and rem.CombatRequest
		if not char or not hrp or not cr then return end

		local mcf = getMobCF(target)
		if not mcf then return end
		local flat = Vector3.new(mcf.Position.X - hrp.Position.X, 0, mcf.Position.Z - hrp.Position.Z)
		local aimDir = flat.Magnitude > 0.05 and flat.Unit or hrp.CFrame.LookVector

		if not ensureUnsheathed(cr, char) then return end

		-- Try Hotbar Skills first if enabled & SP available
		if S.farm.autoSkills and now >= Combat.nextSkillAt then
			local hs = LS.ps("HotbarState")
			local wType = LocalPlayer:GetAttribute("WeaponType")
			local sp = tonumber(LocalPlayer:GetAttribute("SP")) or 0
			if hs and type(hs.skillAt) == "function" and sp >= 1 then
				for slot = 1, 6 do
					if S.farm.skillSlots[tostring(slot)] then
						local sk = hs.skillAt(slot)
						if sk and sk.weapon == wType then
							local cdAt = Combat.skillCooldowns[sk.id] or 0
							if now >= cdAt then
								Combat.attackSeq = Combat.attackSeq + 1
								local seq = Combat.attackSeq
								local wu = tonumber(sk.windup) or 0.5
								local mot = tonumber(sk.motion) or 0.35
								pcall(cr.FireServer, cr, "Skill", slot, aimDir, seq)
								Combat.skillCooldowns[sk.id] = now + (tonumber(sk.cooldown) or 6)
								Combat.nextSkillAt = now + wu + mot + 0.55
								Combat.nextSwingAt = now + wu + mot + 0.15
								task.delay(math.max(wu, 0.15), function()
									if isAliveEpoch() then
										pcall(cr.FireServer, cr, "SkillRelease", nil, slot)
									end
								end)
								return
							end
						end
					end
				end
			end
		end

		-- Basic Combo / Heavy rotation using CombatConfig.Combos timings
		if S.farm.autoAttack and now >= Combat.nextSwingAt then
			local cc = LS.shared("CombatConfig")
			local wType = LocalPlayer:GetAttribute("WeaponType") or "OneHandedSword"
			local comboTbl = cc and cc.Combos and cc.Combos[wType]
			local maxHits = type(comboTbl) == "table" and #comboTbl or 4

			if S.farm.autoCombo then
				Combat.comboIdx = (Combat.comboIdx % maxHits) + 1
			else
				Combat.comboIdx = 1
			end

			local mv = type(comboTbl) == "table" and comboTbl[Combat.comboIdx]
			local wu = (mv and tonumber(mv.windup)) or 0.32
			local mot = (mv and tonumber(mv.motion)) or 0.14
			local endLag = (Combat.comboIdx == maxHits and mv and tonumber(mv.endlag)) or 0.08

			Combat.attackSeq = Combat.attackSeq + 1
			local moveTag = "Combo" .. tostring(Combat.comboIdx)
			if S.farm.autoHeavy and Combat.comboIdx == maxHits then
				moveTag = "Heavy"
			end

			pcall(cr.FireServer, cr, "Attack", moveTag, aimDir, Combat.attackSeq)
			Combat.nextSwingAt = now + wu + mot + endLag
		end
	end

	-- Reusable single-step engagement (shared by Auto Farm & Auto Quest)
	local function engageTargetStep(target, dt, isActiveFn)
		local now = os.clock()
		local pe = ClientCtx.PE
		if pe and type(pe.defendingUntil) == "number" and now < pe.defendingUntil then
			Combat.status = "Defending"
			RunService.Heartbeat:Wait()
			return
		end

		local hrp = getHRP()
		local ch = getChar()
		local desiredCF = computeFarmTargetCF(target, dt)
		if hrp and ch and desiredCF then
			local dist = (desiredCF.Position - hrp.Position).Magnitude
			if dist > 20 and S.farm.useSmoothGlide then
				Combat.status = "Gliding -> " .. getMobDisplayName(target)
				moveToCFrame(desiredCF, nil, function()
					if (type(isActiveFn) == "function" and not isActiveFn()) or isGuardPaused() or (not isMobAlive(target)) then
						return true
					end
					local liveCF = getMobCF(target)
					if liveCF and (liveCF.Position - desiredCF.Position).Magnitude > 24 then
						return true
					end
					return false
				end)
			elseif dist > 2.2 then
				local step = math.min(dist, math.max(S.travel.glideSpeed, 28) * dt)
				local nextPos = hrp.Position + (desiredCF.Position - hrp.Position).Unit * step
				local mcf = getMobCF(target)
				local look = mcf and Vector3.new(mcf.Position.X, nextPos.Y, mcf.Position.Z) or (nextPos + hrp.CFrame.LookVector)
				hrp.AssemblyLinearVelocity = Vector3.zero
				ch:PivotTo(CFrame.lookAt(nextPos, look))
			else
				local mcf = getMobCF(target)
				if mcf then
					local look = Vector3.new(mcf.Position.X, hrp.Position.Y, mcf.Position.Z)
					if (look - hrp.Position).Magnitude > 0.1 then
						ch:PivotTo(CFrame.lookAt(hrp.Position, look))
					end
				end
			end
		end

		local mcf = getMobCF(target)
		if hrp and mcf and (mcf.Position - hrp.Position).Magnitude <= (getMobReach(target) + (tonumber(S.farm.attackDist) or 5.5) + 4) then
			fireCombatRotation(target)
		end
	end
	Combat.engageTargetStep = engageTargetStep
	Combat.fireCombatRotation = fireCombatRotation

	-- Main Auto Farm loop
	spawnLoop("AutoFarm", function()
		local now = os.clock()
		local dt = math.clamp(now - Combat.lastLoopT, 0.01, 0.25)
		Combat.lastLoopT = now

		if not S.farm.enabled or isGuardPaused() or not isLocalAlive() then
			Combat.currentTarget = nil
			Combat.targetName = "None"
			Combat.status = isGuardPaused() and "Guard Paused" or "Idle"
			task.wait(0.15)
			return
		end

		local target = Combat.currentTarget
		if not target or not isMobAlive(target) then
			-- 1) Prefer mobs inside Scan Range
			target = pickFarmTarget(false)
			-- 2) If none in range, search ALL live mobs on the floor & glide to them
			if not target then
				target = pickFarmTarget(true)
			end
			Combat.currentTarget = target
		end

		if not target then
			Combat.targetName = "None"
			Combat.status = "Searching"
			-- Even if no mob is alive right now, always glide to the mob's spawn zone to wait for respawn
			if S.farm.useSmoothGlide then
				local zcf, zName = getFallbackFarmCFrame()
				local hrp = getHRP()
				if zcf and hrp and (hrp.Position - zcf.Position).Magnitude > 28 and not isMoveActive() then
					Combat.status = "Gliding -> " .. tostring(zName or "Spawn Zone")
					moveToCFrame(zcf + Vector3.new(0, 3.5, 0), nil, function()
						return (not S.farm.enabled) or isGuardPaused() or (pickFarmTarget(false) ~= nil) or (pickFarmTarget(true) ~= nil)
					end)
				end
			end
			task.wait(0.25)
			return
		end

		Combat.targetName = getMobDisplayName(target)
		Combat.status = "Engaging"
		engageTargetStep(target, dt, function() return S.farm.enabled == true end)

		RunService.Heartbeat:Wait()
	end)

	-- Auto Collect GroundItems / RareDrops + TakeAllDropped loop
	local lastTakeAllAt = 0
	spawnLoop("AutoCollectDrops", function()
		if not S.farm.autoCollectDrops or isGuardPaused() or not isLocalAlive() then
			task.wait(0.6)
			return
		end
		local hrp = getHRP()
		if not hrp then task.wait(0.5); return end
		local foundNear = false
		for _, folderName in ipairs({ "GroundItems", "RareDrops" }) do
			local f = Workspace:FindFirstChild(folderName)
			if f then
				for _, item in ipairs(f:GetChildren()) do
					local pPos = item:IsA("BasePart") and item.Position or (item:IsA("Model") and item:GetPivot().Position)
					if pPos and (pPos - hrp.Position).Magnitude <= 16 then
						foundNear = true
						local prompt = item:FindFirstChildWhichIsA("ProximityPrompt", true)
						if prompt and prompt.Enabled and (pPos - hrp.Position).Magnitude <= (prompt.MaxActivationDistance + 4) then
							pcall(fireproximityprompt, prompt)
						end
					end
				end
			end
		end
		if foundNear and (os.clock() - lastTakeAllAt) >= 1.5 then
			local rem = LS.getRemotes()
			if rem and rem.InventoryRequest then
				lastTakeAllAt = os.clock()
				pcall(rem.InventoryRequest.FireServer, rem.InventoryRequest, "TakeAllDropped")
			end
		end
		task.wait(0.35)
	end)
end
