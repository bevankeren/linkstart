-- ============================================================================
-- FLUFFY (LINK START) — 02 COMBAT ACTION LOOP, AUTO FARM & DROP COLLECTION
-- ============================================================================
do (function()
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
	local setNoclipOwner    = ClientCtx.setNoclipOwner
	local hasWallAhead      = ClientCtx.hasWallAhead
	local findGroundY       = ClientCtx.findGroundY
	local getStandHeight    = ClientCtx.getStandHeight
	local setRootCFrame     = ClientCtx.setRootCFrame
	local setFlatFacing     = ClientCtx.setFlatFacing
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
		nextHeavyAt       = 0,
		lastSwingEndAt    = 0,
		nextSkillAt       = 0,
		skillSeqIdx       = 0,
		skillCooldowns    = {},
		orbitAngle        = 0,
		lastLoopT         = os.clock(),
	}
	ClientCtx.Combat = Combat

	function Combat.nextAttackSeq()
		Combat.attackSeq = Combat.attackSeq + 1
		return Combat.attackSeq
	end

	function Combat.notifyExternalSwing(durationSec)
		local now = os.clock()
		local dur = tonumber(durationSec) or 0.62
		Combat.nextSwingAt = math.max(Combat.nextSwingAt, now + dur)
		Combat.lastSwingEndAt = math.max(Combat.lastSwingEndAt, now + dur)
	end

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

	local function getMobHorizVel(mob)
		if not mob then return Vector3.zero end
		local part = mob:IsA("BasePart") and mob or (mob:IsA("Model") and (mob.PrimaryPart or mob:FindFirstChild("HumanoidRootPart") or mob:FindFirstChildWhichIsA("BasePart")))
		if not part then return Vector3.zero end
		local ok, v = pcall(function() return part.AssemblyLinearVelocity end)
		if ok and typeof(v) == "Vector3" then
			return Vector3.new(v.X, 0, v.Z)
		end
		return Vector3.zero
	end

	local function computeFarmTargetCF(mob, dt)
		local cf = getMobCF(mob)
		if not cf then return nil end
		local reach = getMobReach(mob)
		local dist = reach + (tonumber(S.farm.attackDist) or 3.5)
		local mode = S.farm.positionMode or "Behind"
		if mode == "Above" then mode = "Behind" end -- Grounded-only for anti-cheat safety

		-- Horizontal velocity feedforward (clamped to 2.5 studs)
		local mVel = getMobHorizVel(mob)
		local lead = mVel * 0.08
		if lead.Magnitude > 2.5 then
			lead = lead.Unit * 2.5
		end

		local basePos = cf.Position + lead
		local flatLook = Vector3.new(cf.LookVector.X, 0, cf.LookVector.Z)
		local yawCF = (flatLook.Magnitude > 0.05) and CFrame.lookAt(basePos, basePos + flatLook.Unit) or CFrame.new(basePos)

		local pos
		if mode == "Orbit" then
			Combat.orbitAngle = (Combat.orbitAngle + (tonumber(S.farm.orbitSpeed) or 2.6) * dt) % (math.pi * 2)
			pos = basePos + Vector3.new(math.cos(Combat.orbitAngle) * dist, 0, math.sin(Combat.orbitAngle) * dist)
		elseif mode == "Front" then
			pos = (yawCF * CFrame.new(0, 0, -dist)).Position
		else -- "Behind"
			pos = (yawCF * CFrame.new(0, 0, dist)).Position
		end

		local lookAt = Vector3.new(basePos.X, pos.Y, basePos.Z)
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

		-- Skip swinging while stunned, ragdolled, bound, paralysed, or drinking potion
		if char:GetAttribute("Ragdolled") == true then return end
		local srvNow = Workspace:GetServerTimeNow()
		for _, attrName in ipairs({ "StunnedUntil", "ParalysedUntil", "BoundUntil", "DrinkingUntil" }) do
			local untilT = char:GetAttribute(attrName)
			if type(untilT) == "number" and srvNow < untilT then
				return
			end
		end

		local mobReach = getMobReach(target)
		local horizDist = flat.Magnitude

		-- Try Hotbar Skills first if enabled & SP available (respects Priority / Sequence order)
		if S.farm.autoSkills and now >= Combat.nextSkillAt then
			local hs = LS.ps("HotbarState")
			local wType = LocalPlayer:GetAttribute("WeaponType")
			local sp = tonumber(LocalPlayer:GetAttribute("SP")) or 0
			if hs and type(hs.skillAt) == "function" and sp >= 1 then
				local order = {}
				local seen = {}
				for tok in tostring(S.farm.skillOrder or "1,2,3,4"):gmatch("%d+") do
					local sl = tonumber(tok)
					if sl and sl >= 1 and sl <= 6 and not seen[sl] then
						seen[sl] = true
						order[#order + 1] = sl
					end
				end
				for sl = 1, 6 do
					if not seen[sl] then order[#order + 1] = sl end
				end

				local chosenSlot, chosenSk = nil, nil
				local isSeq = S.farm.skillMode == "Sequence"
				local startIdx = isSeq and ((Combat.skillSeqIdx % #order) + 1) or 1
				for step = 0, #order - 1 do
					local idx = ((startIdx + step - 1) % #order) + 1
					local slot = order[idx]
					if S.farm.skillSlots[tostring(slot)] then
						local sk = hs.skillAt(slot)
						if sk and sk.weapon == wType then
							local cdAt = Combat.skillCooldowns[sk.id] or 0
							if now >= cdAt then
								chosenSlot = slot
								chosenSk = sk
								if isSeq then Combat.skillSeqIdx = idx end
								break
							end
						end
					end
				end

				if chosenSlot and chosenSk then
					local wu = tonumber(chosenSk.windup) or 0.5
					local mot = tonumber(chosenSk.motion) or 0.35
					local postD = tonumber(chosenSk.postDelay) or 0.1
					local endL = tonumber(chosenSk.endlag) or 0.15
					-- Hold skill if an incoming parryable attack will land during skill animation
					local pe = ClientCtx.PE
					if S.parry.enabled and pe and type(pe.getSoonestIncomingEta) == "function" then
						if pe.getSoonestIncomingEta(wu + mot + postD + 0.10) ~= nil then
							return
						end
					end
					local seq = Combat.nextAttackSeq()
					setFlatFacing(char, mcf.Position)
					LS.playSkillWindupAnim(char, chosenSk)
					pcall(cr.FireServer, cr, "Skill", chosenSlot, aimDir, seq)
					Combat.skillCooldowns[chosenSk.id] = now + (tonumber(chosenSk.cooldown) or 6)
					Combat.nextSkillAt = now + wu + mot + postD + endL + 0.45
					Combat.nextSwingAt = now + wu + mot + postD + endL + 0.08
					Combat.lastSwingEndAt = Combat.nextSwingAt
					Combat.comboIdx = 0
					task.delay(math.max(wu, 0.15), function()
						if isAliveEpoch() then
							pcall(cr.FireServer, cr, "SkillRelease", nil, chosenSlot)
							LS.playSkillReleaseAnim(getChar(), chosenSk)
						end
					end)
					return
				end
			end
		end

		-- Basic Combo / Heavy rotation using exact live CombatConfig.comboFor + comboCooldownFor timings
		if S.farm.autoAttack and now >= Combat.nextSwingAt then
			local cc = LS.shared("CombatConfig")
			local wType = LocalPlayer:GetAttribute("WeaponType") or "OneHandedSword"
			local wId = LocalPlayer:GetAttribute("WeaponId")
			local haste = (cc and type(cc.hasteOf) == "function") and select(2, pcall(cc.hasteOf, LocalPlayer)) or 1
			local shield = (cc and type(cc.shieldOf) == "function") and select(2, pcall(cc.shieldOf, LocalPlayer)) or nil

			local comboTbl = nil
			if cc and type(cc.comboFor) == "function" then
				local okC, tbl = pcall(cc.comboFor, wType, wId, haste, shield)
				if okC and type(tbl) == "table" and #tbl > 0 then
					comboTbl = tbl
				end
			end
			if not comboTbl and cc and type(cc.Combos) == "table" then
				comboTbl = cc.Combos[wType]
			end
			local maxHits = type(comboTbl) == "table" and math.max(#comboTbl, 1) or 4

			local resetTime = (cc and tonumber(cc.ComboResetTime)) or 0.90
			if Combat.lastSwingEndAt > 0 and (now - Combat.lastSwingEndAt) > resetTime then
				Combat.comboIdx = 0
			end

			local nextIdx = S.farm.autoCombo and ((Combat.comboIdx % maxHits) + 1) or 1
			local useHeavy = false
			local heavyMv = nil
			if S.farm.autoHeavy and nextIdx == maxHits and now >= Combat.nextHeavyAt then
				if cc and type(cc.movesFor) == "function" then
					local hs = LS.shared("HolySword")
					local holy = hs and type(hs.active) == "function" and select(2, pcall(hs.active, LocalPlayer)) == true
					local okM, mvTbl = pcall(cc.movesFor, wType, wId, holy, shield)
					if okM and type(mvTbl) == "table" and type(mvTbl.Heavy) == "table" then
						useHeavy = true
						heavyMv = mvTbl.Heavy
					end
				end
			end

			local mv = useHeavy and heavyMv or (type(comboTbl) == "table" and comboTbl[nextIdx])
			local hitRange = (mv and type(mv.hits) == "table" and mv.hits[1] and tonumber(mv.hits[1].range)) or 8.0
			-- Never burn an attack/cooldown if the mob is currently outside weapon hit range
			if horizDist > (mobReach + hitRange - 0.35) then
				return
			end

			local wu = (mv and tonumber(mv.windup)) or 0.37
			local mot = (mv and tonumber(mv.motion)) or 0.14
			local postD = (mv and tonumber(mv.postDelay)) or 0.06
			local endLag = (mv and tonumber(mv.endlag)) or 0
			local moveTotal = wu + mot + postD + endLag

			-- Hold new swing if an incoming attack lands before this swing finishes (prevents server rejecting Block mid-swing)
			local pe = ClientCtx.PE
			if S.parry.enabled and pe and type(pe.getSoonestIncomingEta) == "function" then
				if pe.getSoonestIncomingEta(moveTotal + 0.08) ~= nil then
					return
				end
			end

			local moveTag
			local extraComboCd = 0
			if useHeavy then
				moveTag = "Heavy"
				Combat.comboIdx = 0
				local berserkFree = cc and type(cc.berserkFree) == "function" and select(2, pcall(cc.berserkFree, LocalPlayer)) == true
				local heavyCd = (heavyMv and tonumber(heavyMv.cooldown)) or (cc and cc.Charge and tonumber(cc.Charge.cooldown)) or 2.8
				Combat.nextHeavyAt = berserkFree and now or (now + heavyCd)
			else
				Combat.comboIdx = nextIdx
				moveTag = "Combo" .. tostring(nextIdx)
				if nextIdx == maxHits and cc and type(cc.comboCooldownFor) == "function" then
					local okCd, cdVal = pcall(cc.comboCooldownFor, wType, haste)
					if okCd and type(cdVal) == "number" then
						extraComboCd = cdVal
					end
				end
			end

			local seq = Combat.nextAttackSeq()
			setFlatFacing(char, mcf.Position)
			pcall(cr.FireServer, cr, "Attack", moveTag, aimDir, seq)
			LS.playAttackAnim(char, moveTag, nextIdx)

			-- Exact server-matched lockout (+0.04s network margin) so every swing registers cleanly
			Combat.lastSwingEndAt = now + moveTotal
			Combat.nextSwingAt = now + moveTotal + extraComboCd + 0.04
		end
	end

	-- Reusable terrain-hugging Smooth Glide engagement (shared by Auto Farm, Auto Leveling & Auto Quest).
	-- Direct HRP CFrame (no R6 Head sink), verified ground Y only (nil-safe, <= 1.2 stud/frame Y clamp -> impossible to rocket!).
	-- Keeps Combat noclip owner active while attached so Behind/Orbit never snags on ruin pillars, rocks, or fences.
	local lastCombatAttachAt = 0
	local function engageTargetStep(target, dt, isActiveFn)
		local now = os.clock()
		lastCombatAttachAt = now
		setNoclipOwner("Combat", true)
		local pe = ClientCtx.PE
		if pe and type(pe.defendingUntil) == "number" and now < pe.defendingUntil then
			Combat.status = "Defending"
			RunService.Heartbeat:Wait()
			return
		end

		local ch = getChar()
		local hrp = getHRP(ch)
		local desiredCF = computeFarmTargetCF(target, dt)
		if hrp and ch and desiredCF then
			local flatToGoal = Vector3.new(desiredCF.Position.X - hrp.Position.X, 0, desiredCF.Position.Z - hrp.Position.Z)
			local horizDist = flatToGoal.Magnitude
			if horizDist > 20 then
				Combat.status = "Gliding -> " .. getMobDisplayName(target)
				moveToCFrame(desiredCF, nil, function()
					if (type(isActiveFn) == "function" and not isActiveFn()) or isGuardPaused() or (not isMobAlive(target)) then
						return true
					end
					local liveCF = getMobCF(target)
					local curH = getHRP()
					if liveCF and curH then
						local dMob = Vector3.new(liveCF.Position.X - curH.Position.X, 0, liveCF.Position.Z - curH.Position.Z).Magnitude
						if dMob <= (getMobReach(target) + (tonumber(S.farm.attackDist) or 3.5) + 2) then
							return true
						end
						if (liveCF.Position - desiredCF.Position).Magnitude > 22 then
							return true
						end
					end
					return false
				end)
			elseif horizDist > 0.55 then
				local followSpd = math.clamp(tonumber(S.travel.glideSpeed) or 42, 22, 65)
				local step = math.min(horizDist, followSpd * dt, tonumber(S.travel.safeStepMax) or 3.2)
				local flatDir = flatToGoal.Unit
				local nextX = hrp.Position.X + flatDir.X * step
				local nextZ = hrp.Position.Z + flatDir.Z * step
				local standH = getStandHeight(ch)
				local gy = findGroundY(nextX, nextZ, hrp.Position.Y)
				local mcf = getMobCF(target)
				-- Never let attachBehind clip through a hollow mountain wall or step over void (gy == nil)!
				if gy == nil or (gy + standH - hrp.Position.Y) > 7 then
					local foundSafe = false
					if mcf then
						local dist = math.max(getMobReach(target) + (tonumber(S.farm.attackDist) or 3.5), 2.5)
						local fwd = mcf.LookVector
						local baseAng = math.atan2(fwd.Z, fwd.X)
						-- Try right flank, left flank, front-right, front-left, front over verified solid ground
						for _, off in ipairs({ 1.57, -1.57, 0.78, -0.78, 0 }) do
							local ang = baseAng + off
							local ax = mcf.Position.X + math.cos(ang) * dist
							local az = mcf.Position.Z + math.sin(ang) * dist
							local agy = findGroundY(ax, az, mcf.Position.Y)
							if agy ~= nil and math.abs((agy + standH) - hrp.Position.Y) <= 8 then
								local aDelta = Vector3.new(ax - hrp.Position.X, 0, az - hrp.Position.Z)
								if aDelta.Magnitude > 0.1 then
									local aStep = math.min(aDelta.Magnitude, step)
									local sx = hrp.Position.X + aDelta.Unit.X * aStep
									local sz = hrp.Position.Z + aDelta.Unit.Z * aStep
									local sgy = findGroundY(sx, sz, hrp.Position.Y)
									if sgy ~= nil then
										nextX, nextZ, gy = sx, sz, sgy
										foundSafe = true
										break
									end
								end
							end
						end
					end
					if not foundSafe then
						-- Stay safely on current solid ground & face the mob rather than clipping into void/mountain
						if mcf then setFlatFacing(ch, mcf.Position) end
						gy = nil
					end
				end
				if gy ~= nil then
					local dy = math.clamp((gy + standH) - hrp.Position.Y, -1.6, 1.2)
					local nextY = hrp.Position.Y + dy
					local nextPos = Vector3.new(nextX, nextY, nextZ)
					local look = mcf and Vector3.new(mcf.Position.X, nextPos.Y, mcf.Position.Z) or (nextPos + hrp.CFrame.LookVector)
					hrp.AssemblyLinearVelocity = Vector3.zero
					setRootCFrame(ch, CFrame.lookAt(nextPos, look))
				end
			else
				local mcf = getMobCF(target)
				if mcf then
					setFlatFacing(ch, mcf.Position)
				end
			end
		end

		local mcf = getMobCF(target)
		if hrp and mcf then
			local flatD = Vector3.new(mcf.Position.X - hrp.Position.X, 0, mcf.Position.Z - hrp.Position.Z).Magnitude
			if flatD <= (getMobReach(target) + 8.5) then
				fireCombatRotation(target)
			end
		end
	end
	Combat.engageTargetStep = engageTargetStep
	Combat.fireCombatRotation = fireCombatRotation

	-- Release Combat noclip automatically whenever not actively attached to a mob
	spawnLoop("CombatNoclipRelease", function()
		if (os.clock() - lastCombatAttachAt) > 0.45 then
			setNoclipOwner("Combat", false)
		end
		task.wait(0.25)
	end)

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

	-- Auto-take DeathBag items when DeathBagEvent opens a bag
	task.spawn(function()
		local rem = LS.getRemotes()
		local dbe = rem and rem.DeathBagEvent
		local dbr = rem and rem.DeathBagRequest
		if not dbe or not dbr then return end
		ClientCtx.regConn(dbe.OnClientEvent:Connect(function(evName, payload)
			if not isAliveEpoch() or not S.farm.autoCollectDrops then return end
			if evName == "Open" and type(payload) == "table" and payload.id ~= nil then
				task.delay(0.15, function()
					if isAliveEpoch() and S.farm.autoCollectDrops then
						pcall(dbr.FireServer, dbr, "TakeAll", payload.id)
					end
				end)
			end
		end))
	end)

	-- Auto Collect GroundItems / RareDrops / DeathBags + TakeAllDropped loop
	local lastTakeAllAt = 0
	spawnLoop("AutoCollectDrops", function()
		if not S.farm.autoCollectDrops or isGuardPaused() or not isLocalAlive() then
			task.wait(0.6)
			return
		end
		local hrp = getHRP()
		if not hrp then task.wait(0.5); return end
		local foundNear = false
		for _, folderName in ipairs({ "GroundItems", "RareDrops", "DeathBags" }) do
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
end)() end
