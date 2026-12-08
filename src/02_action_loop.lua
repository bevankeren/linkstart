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
	local getMobAggroInfo   = ClientCtx.getMobAggroInfo
	local evaluateMobIsolation = ClientCtx.evaluateMobIsolation
	local getSpawnZoneCFrame= ClientCtx.getSpawnZoneCFrame
	local getSpawnZoneForMob= ClientCtx.getSpawnZoneForMob
	local setNoclipOwner    = ClientCtx.setNoclipOwner
	local hasWallAhead      = ClientCtx.hasWallAhead
	local hasWallBetween    = ClientCtx.hasWallBetween
	local findGroundY       = ClientCtx.findGroundY
	local findOpenEscapePoint = ClientCtx.findOpenEscapePoint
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
		comboCooldownUntil= 0,
		nextHeavyAt       = 0,
		lastSwingEndAt    = 0,
		nextSkillAt       = 0,
		skillSeqIdx       = 0,
		skillCooldowns    = {},
		orbitAngle        = 0,
		lastLoopT         = os.clock(),
		swingsTotal       = 0,
		hitsLanded        = 0,
		refusedCount      = 0,
	}
	ClientCtx.Combat = Combat

	function Combat.nextAttackSeq()
		Combat.attackSeq = Combat.attackSeq + 1
		return Combat.attackSeq
	end

	function Combat.getNetMargin()
		local okP, ping = pcall(function() return LocalPlayer:GetNetworkPing() end)
		local p = (okP and type(ping) == "number" and ping > 0) and ping or 0.08
		return math.clamp(p * 0.38, 0.09, 0.16)
	end

	function Combat.notifyExternalSwing(durationSec, newComboIdx)
		local now = os.clock()
		local dur = tonumber(durationSec) or (0.57 + Combat.getNetMargin())
		Combat.nextSwingAt = math.max(Combat.nextSwingAt, now + dur)
		Combat.lastSwingEndAt = math.max(Combat.lastSwingEndAt, now + dur)
		if type(newComboIdx) == "number" then
			Combat.comboIdx = newComboIdx
		end
	end

	-- Listen to official CombatEvent("Refused" / "Hit") so comboIdx & swing lockout never desync from server
	task.spawn(function()
		local rem = LS.getRemotes()
		local ce = rem and rem.CombatEvent
		if not ce then return end
		ClientCtx.regConn(ce.OnClientEvent:Connect(function(evName, a1, a2, a3)
			if not isAliveEpoch() then return end
			if evName == "Refused" then
				if a1 == "Attack" then
					Combat.refusedCount = Combat.refusedCount + 1
					if type(a3) == "number" then
						Combat.comboIdx = a3
					end
					local now = os.clock()
					Combat.nextSwingAt = math.max(Combat.nextSwingAt, now + 0.18)
				end
			elseif evName == "Hit" and type(a1) == "table" then
				local ch = getChar()
				if ch and a1.attacker == ch then
					Combat.hitsLanded = Combat.hitsLanded + 1
				end
			end
		end))
	end)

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
		local allFloorMobs = (S.farm.prefer1v1 ~= false) and getAllMobs(nil) or nil
		local myUid = LocalPlayer and LocalPlayer.UserId or 0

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
						if S.farm.prefer1v1 ~= false and evaluateMobIsolation and not isBossModel(h) then
							local hp = ClientCtx.getMobHP(h)
							local maxHp = tonumber(h:GetAttribute("MaxHealth")) or tonumber(h:GetAttribute("MaxHP")) or 0
							local hpPct = (maxHp > 0 and hp > 0) and math.clamp(hp / maxHp, 0, 1) or 1
							local engaged = (h:GetAttribute("LastHitBy") == myUid) or (hpPct < 0.98)
							if engaged and dPlayer <= 34 then
								-- Finish already-aggroed/damaged attackers first to shrink 1vMany -> 1v1 fast
								score = dPlayer - 60 - (1 - hpPct) * 55
							else
								local iso = evaluateMobIsolation(h, allFloorMobs, myPos)
								score = dPlayer + iso.penalty
							end
						end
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
		-- Inside an instanced Boss Room (X > 4000), never glide back to Floor 1 overworld SpawnZones (which slams into the left wall!)
		local hrp = getHRP()
		if hrp and hrp.Position.X > 4000 then
			-- Walk straight toward the Throne / Arena trigger ahead (-Z) to wake the boss cleanly
			local bestPart, bestD = nil, math.huge
			for _, d in ipairs(Workspace:GetDescendants()) do
				if d:IsA("BasePart") and (d.Name:lower():find("throne") or d.Name:lower():find("bosstrigger")) then
					local dist = (d.Position - hrp.Position).Magnitude
					if dist < 500 and dist < bestD then
						bestD = dist
						bestPart = d
					end
				end
			end
			if bestPart then
				return CFrame.new(bestPart.Position + Vector3.new(0, 3, 18)), "Boss Throne"
			end
			return CFrame.new(hrp.Position.X, hrp.Position.Y, hrp.Position.Z - 140), "Boss Arena"
		end
		if S.farm.mode == "Spawn Zone" then
			return getSpawnZoneCFrame(S.farm.selectedZone), tostring(S.farm.selectedZone)
		elseif S.farm.mode == "Selected Mob" then
			local sel = S.farm.selectedMobs
			if type(sel) == "table" and next(sel) ~= nil then
				-- 1) Prefer any live or lurking mob matching the selection on this floor (handles mobs without SpawnZones like CragLizard!)
				local bestCF, bestName, bestD = nil, nil, math.huge
				local myPos = hrp and hrp.Position or Vector3.zero
				for _, h in ipairs(getAllMobs(nil, true)) do
					local mId = getMobId(h) or ""
					local mName = getMobDisplayName(h)
					if sel[mId] == true or sel[mName] == true then
						local cf = getMobCF(h)
						if cf then
							local d = (cf.Position - myPos).Magnitude
							if d < bestD then
								bestD = d
								bestCF = cf
								bestName = mName
							end
						end
					end
				end
				if bestCF then return bestCF, bestName end
				-- 2) Fallback to SpawnZones part matching the mob
				local zcf, zName = getSpawnZoneForMob(sel)
				if zcf then return zcf, zName end
			end
		end
		-- Fallback for Nearest Mob / Boss Priority / unmapped mob: nearest SpawnZone on floor
		return getSpawnZoneForMob(nil)
	end

	-- Find nearby non-boss adds (e.g. Illfang's Ruin Kobold Sentinels) so we clear kroco first & never get 4v1 dogpiled
	local function findNearbyBossAdd(maxDist)
		local hrp = getHRP()
		if not hrp then return nil end
		local limit = tonumber(maxDist) or 75
		local best, bestD = nil, limit
		for _, h in ipairs(getAllMobs(nil, false)) do
			if isMobAlive(h) and not isBossModel(h) then
				local cf = getMobCF(h)
				if cf then
					local d = (cf.Position - hrp.Position).Magnitude
					if d < bestD then
						best = h
						bestD = d
					end
				end
			end
		end
		return best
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
		local rawReach = getMobReach(mob)
		-- Cap effective Behind offset on huge bosses (e.g. Razorback Boar Z=16.1 -> reach=8.05) so we hug hindquarters cleanly inside weapon hitRange
		local attachReach = (rawReach > 5.0) and (rawReach * 0.72) or rawReach
		local dist = attachReach + (tonumber(S.farm.attackDist) or 3.5)
		local mode = S.farm.positionMode or "Front"
		if mode == "Above" then mode = "Front" end -- Grounded-only for anti-cheat safety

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
		else
			-- 1v1 safe-side standoff: if other aggressive/heavy mobs are near target, stand on the outward side
			-- so target stays between us and the neighboring pack (maximizing clearance from neighbors' aggro circles)
			local safePos = nil
			if S.farm.prefer1v1 ~= false and evaluateMobIsolation and not isBossModel(mob) then
				local nearAll = getAllMobs(95)
				local iso = evaluateMobIsolation(mob, nearAll, nil)
				if iso.awayDir then
					local baseAng = math.atan2(iso.awayDir.Z, iso.awayDir.X)
					for _, off in ipairs({ 0, 0.55, -0.55, 1.15, -1.15 }) do
						local ang = baseAng + off
						local cand = Vector3.new(basePos.X + math.cos(ang) * dist, basePos.Y, basePos.Z + math.sin(ang) * dist)
						local cgy = findGroundY(cand.X, cand.Z, basePos.Y + 4, false)
						if cgy ~= nil and math.abs(cgy - basePos.Y) <= 8 then
							local grounded = Vector3.new(cand.X, cgy + 1.5, cand.Z)
							if (not hasWallBetween) or not hasWallBetween(basePos, grounded) then
								safePos = Vector3.new(cand.X, basePos.Y, cand.Z)
								break
							end
						end
					end
				end
			end
			if safePos then
				pos = safePos
			elseif mode == "Front" then
				pos = (yawCF * CFrame.new(0, 0, -dist)).Position
			else -- "Behind"
				pos = (yawCF * CFrame.new(0, 0, dist)).Position
			end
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

		-- Skip swinging while blocking, stunned, ragdolled, bound, paralysed, or drinking potion
		if char:GetAttribute("Ragdolled") == true or char:GetAttribute("Blocking") == true then return end
		local pe = ClientCtx.PE
		if pe and S.parry and S.parry.enabled and type(pe.nextIncomingThreatEta) == "function" then
			local pComp = (type(pe.getPingCompSec) == "function") and pe.getPingCompSec() or 0
			local nextEta = pe.nextIncomingThreatEta()
			if nextEta <= (0.48 + math.min(pComp, 0.25)) then
				return
			end
		end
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
					Combat.nextSwingAt = now + wu + mot + postD + endL + Combat.getNetMargin()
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
			-- Respect server's post-Combo4 cooldown (v35 in CombatClient) so Combo1 is never sent early & refused
			if nextIdx == 1 and now < Combat.comboCooldownUntil then
				return
			end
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
			Combat.swingsTotal = Combat.swingsTotal + 1
			setFlatFacing(char, mcf.Position)
			pcall(cr.FireServer, cr, "Attack", moveTag, aimDir, seq)
			LS.playAttackAnim(char, moveTag, nextIdx)

			-- Exact server-matched lockout (+ping-scaled jitter margin) so every swing registers cleanly without Refused
			local margin = Combat.getNetMargin()
			Combat.lastSwingEndAt = now + moveTotal
			Combat.nextSwingAt = now + moveTotal + extraComboCd + margin
			if extraComboCd > 0 then
				Combat.comboCooldownUntil = now + moveTotal + extraComboCd + margin
			end
		end
	end

	-- Reusable terrain-hugging Smooth Glide engagement (shared by Auto Farm, Auto Leveling & Auto Quest).
	-- Direct HRP CFrame (no R6 Head sink), verified ground Y only (nil-safe, <= 1.2 stud/frame Y clamp -> impossible to rocket!).
	-- Keeps Combat noclip owner active while attached so Behind/Orbit never snags on ruin pillars, rocks, or fences.
	local lastCombatAttachAt = 0
	local lastCombatMoveAt = 0
	local combatLastPos = nil
	local combatProgressAt = 0
	local combatChasing = false
	local pullTargetRef = nil
	local pullCountForTarget = 0
	local lastPullOutAt = 0
	local pullOutGoal = nil
	local pullOutUntil = 0
	local lastRepositionAt = 0

	local function pickSafePullPoint(curPos, awayVec, stepDist, nearMobs, ignoreTarget, standH)
		if not curPos or not awayVec then return nil end
		local flat = Vector3.new(awayVec.X, 0, awayVec.Z)
		if flat.Magnitude < 0.05 then return nil end
		local baseAng = math.atan2(flat.Z, flat.X)
		local bestPt, bestScore = nil, -math.huge
		for _, off in ipairs({ 0, 0.45, -0.45, 0.90, -0.90, 1.35, -1.35 }) do
			local ang = baseAng + off
			local dir = Vector3.new(math.cos(ang), 0, math.sin(ang))
			if not hasWallAhead(curPos, dir, stepDist + 1.5, true) then
				local px = curPos.X + dir.X * stepDist
				local pz = curPos.Z + dir.Z * stepDist
				local pgy = findGroundY(px, pz, curPos.Y, false)
				local mgy = findGroundY(curPos.X + dir.X * (stepDist * 0.5), curPos.Z + dir.Z * (stepDist * 0.5), curPos.Y, false)
				if pgy ~= nil and mgy ~= nil and math.abs((pgy + standH) - curPos.Y) <= 4.0 and math.abs((mgy + standH) - curPos.Y) <= 4.0 then
					local minOtherD = math.huge
					local aggroViolations = 0
					for _, o in ipairs(nearMobs) do
						if o ~= ignoreTarget and isMobAlive(o) then
							local ocf = getMobCF(o)
							if ocf then
								local oInfo = getMobAggroInfo and getMobAggroInfo(o) or nil
								if (not oInfo) or oInfo.aggressive or oInfo.isHeavy then
									local od = Vector3.new(px - ocf.Position.X, 0, pz - ocf.Position.Z).Magnitude
									if od < minOtherD then minOtherD = od end
									local effR = oInfo and math.max(oInfo.aggroRange, oInfo.isHeavy and 28 or 16) or 18
									if od <= (effR + 2.0) then
										aggroViolations = aggroViolations + (oInfo and oInfo.isHeavy and 3 or 1)
									end
								end
							end
						end
					end
					local score = math.min(minOtherD, 50) - (aggroViolations * 35) - (math.abs(off) * 4)
					if score > bestScore then
						bestScore = score
						bestPt = Vector3.new(px, pgy + standH, pz)
					end
				end
			end
		end
		return bestPt
	end

	local function engageTargetStep(target, dt, isActiveFn, allowLurking)
		if not isMobAlive(target, allowLurking) then return end
		local now = os.clock()
		lastCombatAttachAt = now
		if pullTargetRef ~= target then
			pullTargetRef = target
			pullCountForTarget = 0
			pullOutGoal = nil
			pullOutUntil = 0
			combatChasing = false
		end
		local useSafeMove = (S.travel.safeMove ~= false)
		local noclipEnabled = (S.travel.noclipTravel ~= false) or (S.player.noclip == true)
		if (not useSafeMove) then
			setNoclipOwner("Combat", true)
		elseif not noclipEnabled then
			setNoclipOwner("Combat", false)
		end
		local pe = ClientCtx.PE
		if pe and type(pe.defendingUntil) == "number" and now < pe.defendingUntil then
			Combat.status = "Defending"
			RunService.Heartbeat:Wait()
			return
		end

		local ch = getChar()
		local hrp = getHRP(ch)
		local hum = getHum(ch)

		-- Active 1v1 edge-pull (lure engaged mob out of neighbors' aggro border) & anti-surround cone spacing
		if useSafeMove and ch and hrp and hum and S.farm.prefer1v1 ~= false and not isBossModel(target) then
			if pullOutGoal and now < pullOutUntil then
				local dPull = Vector3.new(pullOutGoal.X - hrp.Position.X, 0, pullOutGoal.Z - hrp.Position.Z).Magnitude
				if dPull <= 2.4 then
					pullOutGoal = nil
					pullOutUntil = 0
				else
					Combat.status = "Luring 1v1 -> " .. getMobDisplayName(target)
					if noclipEnabled then
						setNoclipOwner("Combat", true)
					end
					if type(ClientCtx.setTravelSpeedBypass) == "function" then
						ClientCtx.setTravelSpeedBypass(math.clamp(tonumber(S.travel.glideSpeed) or 25, 16, 48))
					end
					if type(ClientCtx.setTravelSprint) == "function" then
						ClientCtx.setTravelSprint(true)
					end
					if (now - lastCombatMoveAt) >= 0.08 then
						lastCombatMoveAt = now
						pcall(hum.MoveTo, hum, pullOutGoal)
					end
					local mcfPull = getMobCF(target)
					if mcfPull and Vector3.new(mcfPull.Position.X - hrp.Position.X, 0, mcfPull.Position.Z - hrp.Position.Z).Magnitude <= (getMobReach(target) + 7.5) then
						fireCombatRotation(target)
					end
					return
				end
			else
				pullOutGoal = nil
				local mcfChk = getMobCF(target)
				if mcfChk then
					local dToTgt = Vector3.new(mcfChk.Position.X - hrp.Position.X, 0, mcfChk.Position.Z - hrp.Position.Z)
					if dToTgt.Magnitude <= (getMobReach(target) + 12) then
						local myUid = LocalPlayer and LocalPlayer.UserId or 0
						local tHp = ClientCtx.getMobHP(target)
						local tMaxHp = tonumber(target:GetAttribute("MaxHealth")) or tonumber(target:GetAttribute("MaxHP")) or 0
						local tgtEngaged = (target:GetAttribute("LastHitBy") == myUid) or (tMaxHp > 0 and tHp > 0 and tHp < tMaxHp)
						local nearMobs = getAllMobs(52)
						local borderCount, flanked = 0, false
						local borderAwayX, borderAwayZ = 0, 0
						local closeAwayX, closeAwayZ = 0, 0
						local tgtDir = dToTgt.Magnitude > 0.2 and dToTgt.Unit or nil
						for _, o in ipairs(nearMobs) do
							if o ~= target and isMobAlive(o) then
								local ocf = getMobCF(o)
								if ocf then
									local oInfo = getMobAggroInfo and getMobAggroInfo(o) or nil
									if (not oInfo) or oInfo.aggressive or oInfo.isHeavy or o:GetAttribute("LastHitBy") == myUid then
										local vx = hrp.Position.X - ocf.Position.X
										local vz = hrp.Position.Z - ocf.Position.Z
										local od = math.sqrt(vx * vx + vz * vz)
										local effAggro = oInfo and math.max(oInfo.aggroRange, oInfo.isHeavy and 28 or 16) or 18
										if od <= 14.5 then
											local w = 1 / math.max(od, 3)
											closeAwayX = closeAwayX + (vx / math.max(od, 0.2)) * w
											closeAwayZ = closeAwayZ + (vz / math.max(od, 0.2)) * w
											if tgtDir and od > 0.5 then
												local toOther = Vector3.new(-vx / od, 0, -vz / od)
												if tgtDir:Dot(toOther) < 0.20 then
													flanked = true
												end
											end
										elseif od <= (effAggro + 6.5) then
											borderCount = borderCount + 1
											local w = (oInfo and oInfo.isHeavy and 2.5 or 1.0) / math.max(od, 4)
											borderAwayX = borderAwayX + (vx / math.max(od, 0.2)) * w
											borderAwayZ = borderAwayZ + (vz / math.max(od, 0.2)) * w
										end
									end
								end
							end
						end
						local standH = getStandHeight(ch)
						if flanked and (now - lastRepositionAt) >= 2.1 then
							local allAway = Vector3.new(closeAwayX - (tgtDir and tgtDir.X * 0.4 or 0), 0, closeAwayZ - (tgtDir and tgtDir.Z * 0.4 or 0))
							local stepPt = pickSafePullPoint(hrp.Position, allAway, 9.5, nearMobs, nil, standH)
							if stepPt then
								lastRepositionAt = now
								pullOutGoal = stepPt
								pullOutUntil = now + 0.55
								pcall(hum.MoveTo, hum, stepPt)
								return
							end
						elseif tgtEngaged and borderCount > 0 and pullCountForTarget < 2 and (now - lastPullOutAt) >= 3.2 then
							local bAway = Vector3.new(borderAwayX, 0, borderAwayZ)
							local lurePt = pickSafePullPoint(hrp.Position, bAway, 15.0, nearMobs, target, standH)
							if lurePt then
								lastPullOutAt = now
								pullCountForTarget = pullCountForTarget + 1
								pullOutGoal = lurePt
								pullOutUntil = now + 1.05
								Combat.status = "Luring 1v1 -> " .. getMobDisplayName(target)
								pcall(hum.MoveTo, hum, lurePt)
								return
							end
						end
					end
				end
			end
		end

		local desiredCF = computeFarmTargetCF(target, dt)
		if hrp and ch and desiredCF then
			local flatToGoal = Vector3.new(desiredCF.Position.X - hrp.Position.X, 0, desiredCF.Position.Z - hrp.Position.Z)
			local horizDist = flatToGoal.Magnitude
			local mobR = getMobReach(target)
			local mcfNow = getMobCF(target)
			local posMode = S.farm.positionMode or "Front"
			local flatToMob = mcfNow and Vector3.new(mcfNow.Position.X - hrp.Position.X, 0, mcfNow.Position.Z - hrp.Position.Z).Magnitude or horizDist
			local minSafeDist = math.max(mobR + 1.0, 2.2)
			local maxMeleeDist = mobR + math.max(tonumber(S.farm.attackDist) or 3.5, 3.0) + 1.2
			local inFrontStand = (posMode == "Front" or posMode == "Above") and (flatToMob <= maxMeleeDist) and (flatToMob >= minSafeDist)
			local tooCloseToMob = (flatToMob < minSafeDist)
			local holdingMelee = useSafeMove and (inFrontStand or tooCloseToMob)

			local noclipChase = (S.travel.noclipTravel ~= false) or (S.player.noclip == true)
			local blockedDirect = (not holdingMelee) and (not noclipChase) and (horizDist > 4.5) and hasWallAhead(hrp.Position, flatToGoal, math.min(horizDist, 16))
			local combatStuck = false
			if useSafeMove and (not holdingMelee) and horizDist > 3.5 then
				if (not combatLastPos) or (hrp.Position - combatLastPos).Magnitude > 1.2 then
					combatLastPos = hrp.Position
					combatProgressAt = now
				elseif (now - combatProgressAt) >= 0.70 then
					combatStuck = true
					combatProgressAt = now
				end
			else
				combatLastPos = hrp.Position
				combatProgressAt = now
			end
			local glideThresh = useSafeMove
				and ((blockedDirect or combatStuck) and 4 or math.max(18, mobR * 2.0 + 8))
				or (blockedDirect and math.max(24, mobR * 2.2 + (tonumber(S.farm.attackDist) or 3.5) + 8) or math.max(52, mobR * 2.5 + 16))
			if (not holdingMelee) and horizDist > glideThresh then
				Combat.status = (useSafeMove and "Moving -> " or "Gliding -> ") .. getMobDisplayName(target)
				moveToCFrame(desiredCF, nil, function()
					if (type(isActiveFn) == "function" and not isActiveFn()) or isGuardPaused() or (not isMobAlive(target, allowLurking)) then
						return true
					end
					local liveCF = getMobCF(target)
					local curH = getHRP()
					if liveCF and curH then
						-- Cancel long-range move early ONLY when close AND line-of-sight is actually clear (no fence/wall ping-pong!)
						local toGoal = Vector3.new(desiredCF.Position.X - curH.Position.X, 0, desiredCF.Position.Z - curH.Position.Z)
						local dGoal = toGoal.Magnitude
						if dGoal <= 9.0 and (dGoal < 2.5 or not hasWallAhead(curH.Position, toGoal, dGoal)) then
							return true
						end
						if (liveCF.Position - desiredCF.Position).Magnitude > (mobR + 24) then
							return true
						end
					end
					return false
				end)
			elseif useSafeMove and hum then
				local mcf = mcfNow or getMobCF(target)
				-- Hysteresis deadband prevents Chasing <-> Fighting flicker & Sprint/WalkSpeed stutter
				local isFrontOrAbove = (posMode == "Front" or posMode == "Above")
				local startChaseD = isFrontOrAbove and (maxMeleeDist + 1.0) or 3.4
				local stopChaseD = isFrontOrAbove and math.max(minSafeDist, maxMeleeDist - 0.9) or 1.9
				local measDist = isFrontOrAbove and flatToMob or horizDist
				local wasChasing = combatChasing
				if tooCloseToMob then
					combatChasing = false
				elseif not combatChasing and measDist > startChaseD then
					combatChasing = true
				elseif combatChasing and measDist <= stopChaseD then
					combatChasing = false
				end
				if combatChasing then
					Combat.status = "Chasing -> " .. getMobDisplayName(target)
					if noclipChase then
						setNoclipOwner("Combat", true)
					end
					local chaseSpd = math.clamp(tonumber(S.travel.glideSpeed) or 25, 16, 65)
					if ClientCtx.MovementStatus and type(ClientCtx.MovementStatus.speedCap) == "number" then
						chaseSpd = math.min(chaseSpd, ClientCtx.MovementStatus.speedCap)
					end
					if type(ClientCtx.setTravelSpeedBypass) == "function" then
						ClientCtx.setTravelSpeedBypass(chaseSpd)
					end
					if type(ClientCtx.setTravelSprint) == "function" then
						ClientCtx.setTravelSprint(horizDist > 4.0 or chaseSpd > 17.5)
					end
					local moveGoal = desiredCF.Position
					local gy = findGroundY(moveGoal.X, moveGoal.Z, hrp.Position.Y)
					local wallBlk = noclipChase
						and (type(ClientCtx.hasThickObstacleAhead) == "function" and ClientCtx.hasThickObstacleAhead(hrp.Position, flatToGoal.Unit, math.min(horizDist, 7.5)) or false)
						or hasWallAhead(hrp.Position, flatToGoal.Unit, math.min(horizDist, 7.5))
					if gy == nil or wallBlk then
						if mcf then
							local dist = math.max(mobR + (tonumber(S.farm.attackDist) or 3.5), 2.5)
							local fwd = mcf.LookVector
							local baseAng = math.atan2(fwd.Z, fwd.X)
							for _, off in ipairs({ 1.57, -1.57, 0.78, -0.78, 0 }) do
								local ang = baseAng + off
								local ax = mcf.Position.X + math.cos(ang) * dist
								local az = mcf.Position.Z + math.sin(ang) * dist
								local agy = findGroundY(ax, az, math.max(hrp.Position.Y, mcf.Position.Y) + 8, true)
								if agy ~= nil then
									local dVec = Vector3.new(ax - hrp.Position.X, 0, az - hrp.Position.Z)
									local candBlk = dVec.Magnitude >= 0.2 and (
										noclipChase
										and (type(ClientCtx.hasThickObstacleAhead) == "function" and ClientCtx.hasThickObstacleAhead(hrp.Position, dVec.Unit, math.min(dVec.Magnitude, 6.5)) or false)
										or hasWallAhead(hrp.Position, dVec.Unit, math.min(dVec.Magnitude, 6.5))
									)
									if not candBlk then
										moveGoal = Vector3.new(ax, agy + getStandHeight(ch), az)
										break
									end
								end
							end
						end
					end
					if (now - lastCombatMoveAt) >= 0.10 then
						lastCombatMoveAt = now
						pcall(hum.MoveTo, hum, moveGoal)
					end
				else
					Combat.status = "Fighting -> " .. getMobDisplayName(target)
					-- Release Combat noclip while standing in melee so taking hits/knockback NEVER causes depenetration sky-flings!
					setNoclipOwner("Combat", false)
					if wasChasing then
						if type(ClientCtx.setTravelSpeedBypass) == "function" then
							ClientCtx.setTravelSpeedBypass(nil)
						end
						if type(ClientCtx.setTravelSprint) == "function" then
							ClientCtx.setTravelSprint(false)
						end
						pcall(hum.MoveTo, hum, hrp.Position)
					end
					if mcf then
						setFlatFacing(ch, mcf.Position)
					end
				end
			elseif horizDist > 0.55 then
				Combat.status = "Fighting -> " .. getMobDisplayName(target)
				local followSpd = math.clamp(tonumber(S.travel.glideSpeed) or 24, 14, 48)
				if S.guard.antiDetect and type(ClientCtx.getLegalMaxSpeed) == "function" then
					local _, legalTop = ClientCtx.getLegalMaxSpeed()
					followSpd = math.min(followSpd, math.max(15, legalTop * 0.94))
				end
				local stepCap = tonumber(S.travel.safeStepMax) or 1.4
				if S.guard.antiDetect then
					stepCap = math.min(stepCap, 1.4)
				end
				local step = math.min(horizDist, followSpd * dt, stepCap)
				local flatDir = flatToGoal.Unit
				local nextX = hrp.Position.X + flatDir.X * step
				local nextZ = hrp.Position.Z + flatDir.Z * step
				local standH = getStandHeight(ch)
				local mcf = getMobCF(target)
				local gy = findGroundY(nextX, nextZ, hrp.Position.Y)
				-- On steep hills (e.g. Crag Lizard slopes in The Withered Grove), retry using mob's Y as reference!
				if gy == nil and mcf then
					gy = findGroundY(nextX, nextZ, math.max(hrp.Position.Y, mcf.Position.Y) + 8, true)
				end
				-- Never let attachBehind clip through a hollow mountain wall or step over void (gy == nil)!
				if gy == nil or (gy + standH - hrp.Position.Y) > 12 then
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
							local agy = findGroundY(ax, az, math.max(hrp.Position.Y, mcf.Position.Y) + 8, true)
							if agy ~= nil and math.abs((agy + standH) - hrp.Position.Y) <= 14 then
								local aDelta = Vector3.new(ax - hrp.Position.X, 0, az - hrp.Position.Z)
								if aDelta.Magnitude > 0.1 then
									local aStep = math.min(aDelta.Magnitude, step)
									local sx = hrp.Position.X + aDelta.Unit.X * aStep
									local sz = hrp.Position.Z + aDelta.Unit.Z * aStep
									local sgy = findGroundY(sx, sz, math.max(hrp.Position.Y, mcf.Position.Y) + 8, true)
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
					local dy = math.clamp((gy + standH) - hrp.Position.Y, -2.0, 1.8)
					local nextY = hrp.Position.Y + dy
					local nextPos = Vector3.new(nextX, nextY, nextZ)
					local look = mcf and Vector3.new(mcf.Position.X, nextPos.Y, mcf.Position.Z) or (nextPos + hrp.CFrame.LookVector)
					hrp.AssemblyLinearVelocity = Vector3.zero
					setRootCFrame(ch, CFrame.lookAt(nextPos, look))
				end
			else
				Combat.status = "Fighting -> " .. getMobDisplayName(target)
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
		-- If fighting a Boss (e.g. Illfang) and adds/kroco (Ruin Kobold Sentinel) spawn nearby, clear adds first!
		if target and isMobAlive(target) and isBossModel(target) then
			local addMob = findNearbyBossAdd(75)
			if addMob then
				target = addMob
				Combat.currentTarget = addMob
			end
		elseif target and isMobAlive(target) and S.farm.prefer1v1 ~= false and not isBossModel(target) then
			-- If multiple mobs are crowding us, focus-fire the weakest close attacker first to shrink 1vMany -> 1v1
			local curHrp = getHRP()
			if curHrp then
				local curHp = ClientCtx.getMobHP(target)
				local bestWeak, bestWeakHp = nil, curHp * 0.65
				for _, h in ipairs(getAllMobs(18)) do
					if h ~= target and not isBossModel(h) then
						local ohp = ClientCtx.getMobHP(h)
						local oMax = tonumber(h:GetAttribute("MaxHealth")) or tonumber(h:GetAttribute("MaxHP")) or 0
						if ohp > 0 and oMax > 0 and ohp < oMax and ohp <= 95 and ohp < bestWeakHp then
							bestWeak = h
							bestWeakHp = ohp
						end
					end
				end
				if bestWeak then
					target = bestWeak
					Combat.currentTarget = bestWeak
				end
			end
		end
		if not target or not isMobAlive(target) then
			target = nil
			-- 1) Prefer nearby boss adds if inside a Boss Room (X > 4000)
			local curHrp = getHRP()
			if curHrp and curHrp.Position.X > 4000 then
				target = findNearbyBossAdd(75)
			end
			-- 2) Prefer mobs inside Scan Range
			if not target then
				target = pickFarmTarget(false)
			end
			-- 3) If none in range, search ALL live mobs on the floor & glide to them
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
