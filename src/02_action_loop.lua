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
	local isMobWarded       = ClientCtx.isMobWarded
	local isInertMob        = ClientCtx.isInertMob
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
	local cancelMove        = ClientCtx.cancelMove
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
		farmBlacklist     = {},
		farmStuckMob      = nil,
		farmStuckSince    = 0,
		farmStuckHp       = 0,
		farmGroundFailAt  = 0,
		lastGroundOk      = true,
	}
	ClientCtx.Combat = Combat

	function Combat.nextAttackSeq()
		Combat.attackSeq = Combat.attackSeq + 1
		return Combat.attackSeq
	end

	function Combat.getNetMargin()
		local okP, ping = pcall(function() return LocalPlayer:GetNetworkPing() end)
		local p = (okP and type(ping) == "number" and ping > 0) and ping or 0.08
		return math.clamp(p * 0.55 + 0.08, 0.16, 0.28)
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
					Combat.nextSwingAt = math.max(Combat.nextSwingAt, now + 0.35)
				elseif a1 == "Skill" then
					Combat.refusedSkillSeq = a2 -- the cast never started: drop its release and swing again soon
					Combat.nextSwingAt = os.clock() + 0.35
					Combat.lastSwingEndAt = 0
				end
			elseif (evName == "Stagger" or evName == "Break" or evName == "Cancel" or evName == "Guard") then
				local ch = getChar()
				if ch and (a1 == ch or (type(a1) == "table" and a1.target == ch)) then
					local lockDur = (evName == "Break") and 0.90 or ((evName == "Stagger") and 0.70 or 0.35)
					Combat.nextSwingAt = math.max(Combat.nextSwingAt, os.clock() + lockDur)
				end
			elseif evName == "Hit" and type(a1) == "table" then
				local ch = getChar()
				if ch and a1.attacker == ch then
					Combat.hitsLanded = Combat.hitsLanded + 1
				elseif ch and a1.target == ch then
					-- Hitstun lockout when we take damage so next swing is never sent during server stagger
					Combat.nextSwingAt = math.max(Combat.nextSwingAt, os.clock() + 0.65)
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

	local function isFarmMobBlacklisted(mob, now)
		if not mob then return true end
		local exp = Combat.farmBlacklist[mob]
		if exp and now < exp then return true end
		if exp then Combat.farmBlacklist[mob] = nil end
		return false
	end

	local function matchesFarmFilter(h, pos, zoneCF)
		local mId = getMobId(h) or ""
		local mName = getMobDisplayName(h)
		if S.farm.mode == "Selected Mob" then
			local sel = S.farm.selectedMobs or {}
			return sel[mId] == true or sel[mName] == true
		elseif S.farm.mode == "Spawn Zone" and zoneCF then
			return (pos - zoneCF.Position).Magnitude <= 160
		end
		return true
	end

	local function pickFarmTarget(ignoreRange, includeLurking)
		local hrp = getHRP()
		if not hrp then return nil end
		local now = os.clock()
		local myPos = hrp.Position
		local maxR = ignoreRange and nil or (tonumber(S.farm.maxRange) or 180)
		local mobs = getAllMobs(maxR, includeLurking == true)

		local zoneCF = (S.farm.mode == "Spawn Zone") and getSpawnZoneCFrame(S.farm.selectedZone) or nil
		local mobPositions = {}
		for _, m in ipairs(mobs) do
			local mcf = getMobCF(m)
			if mcf then mobPositions[m] = mcf.Position end
		end
		local best, bestScore = nil, math.huge

		for _, h in ipairs(mobs) do
			if isInertMob(h) or isFarmMobBlacklisted(h, now)
				or (S.farm.skipShelled and h:GetAttribute("Shelled") == true)
				or ((not isBossModel(h)) and isMobWarded(h)) then
				-- Skip inert obstacles, blacklisted stuck mobs, shelled crabs, or warded non-bosses
			else
				local pos = mobPositions[h]
				if pos and matchesFarmFilter(h, pos, zoneCF) then
					local dPlayer = (pos - myPos).Magnitude
					local isBoss = isBossModel(h)
					local crowd = 0
					if not isBoss then
						for om, opos in pairs(mobPositions) do
							if om ~= h and (opos - pos).Magnitude <= 24 then
								crowd = crowd + 1
							end
						end
					end
					-- Gentle capped crowd tie-breaker so nearby mobs inside radius ALWAYS beat distant edge mobs
					local score = dPlayer + math.min(crowd * 18, 45)
					if h:GetAttribute("Lurking") == true or h:GetAttribute("Burrowed") == true then
						score = score + 30
					end
					if S.farm.mode == "Boss Priority" and isBoss then
						score = dPlayer * 0.25
					end
					if score < bestScore then
						best = h
						bestScore = score
					end
				end
			end
		end
		return best
	end

	local function getFallbackFarmCFrame()
		-- Inside an instanced Boss Room (BossFight attribute or X > 4000), never glide back to overworld SpawnZones
		local hrp = getHRP()
		if hrp and (LocalPlayer:GetAttribute("BossFight") ~= nil or hrp.Position.X > 4000) then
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
				local zcf, zName = getSpawnZoneForMob(sel)
				if zcf then return zcf, zName end
			end
		end
		-- Fallback for Nearest Mob / Boss Priority / unmapped mob: nearest SpawnZone on floor
		return getSpawnZoneForMob(nil)
	end

	-- Find nearby non-boss adds (e.g. Illfang's Ruin Kobold Sentinels, Nerius's NeriusVineStalk) so we clear adds & break Ward first
	local function findNearbyBossAdd(maxDist, boss)
		local hrp = getHRP()
		if not hrp then return nil end
		local allMobs = getAllMobs(nil, false)
		local bossWarded = (boss ~= nil and isMobWarded(boss))
		if not bossWarded then
			for _, h in ipairs(allMobs) do
				if isBossModel(h) and isMobWarded(h) then
					bossWarded = true
					break
				end
			end
		end
		local limit = tonumber(maxDist) or 75
		if bossWarded and limit < 220 then
			limit = 220
		end
		local bestStalk, bestStalkD = nil, limit
		local best, bestD = nil, limit
		for _, h in ipairs(allMobs) do
			if isMobAlive(h) and (not isBossModel(h)) and (not isInertMob(h)) then
				local cf = getMobCF(h)
				if cf then
					local d = (cf.Position - hrp.Position).Magnitude
					if d < limit then
						if getMobId(h) == "NeriusVineStalk" then
							if d < bestStalkD then
								bestStalk = h
								bestStalkD = d
							end
						elseif d < bestD then
							best = h
							bestD = d
						end
					end
				end
			end
		end
		return bestStalk or best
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

	local _awayMob = nil
	local _awayAt = 0
	local _awayDir = nil

	local function computeFarmTargetCF(mob, dt, posOpts)
		local cf = getMobCF(mob)
		if not cf then return nil end
		local rawReach = getMobReach(mob)
		-- Direct Boss Distance (0-8m from boss center) inside Boss Room when targeting a giant boss; standard reach+dist for normal mobs
		local inBoss = LocalPlayer:GetAttribute("BossFight") ~= nil
		local isGiantBoss = inBoss and (rawReach > 5.0 or isBossModel(mob))
		local userDist = math.max(tonumber(posOpts and posOpts.attackDist) or tonumber(S.farm.attackDist) or 2.0, 0.5)
		local dist
		if isGiantBoss then
			dist = math.clamp(tonumber(S.boss and S.boss.bossDist) or 5.5, 0, 8)
		else
			local attachReach = (rawReach > 5.0) and (rawReach * 0.85) or (rawReach + 0.45)
			dist = attachReach + userDist
		end
		local mode = (posOpts and posOpts.positionMode) or S.farm.positionMode or "Front"
		if mode == "Above" then mode = "Behind" end -- Grounded-only for anti-cheat safety
		local orbitSpd = tonumber(posOpts and posOpts.orbitSpeed) or tonumber(S.farm.orbitSpeed) or 2.6
		local packAvoid = (posOpts and posOpts.packAvoid == true)

		-- Horizontal velocity feedforward (tighter in Boss Room so Behind locks 1:1 to boss facing without overshooting)
		local mVel = getMobHorizVel(mob)
		local lead = mVel * (inBoss and 0.03 or 0.08)
		local maxLead = inBoss and 1.0 or 2.5
		if lead.Magnitude > maxLead then
			lead = lead.Unit * maxLead
		end

		local basePos = cf.Position + lead
		local flatLook = Vector3.new(cf.LookVector.X, 0, cf.LookVector.Z)
		local yawCF = (flatLook.Magnitude > 0.05) and CFrame.lookAt(basePos, basePos + flatLook.Unit) or CFrame.new(basePos)

		local pos
		local levelPos = nil
		if mode == "Level" and Combat.levelMob == mob and os.clock() - Combat.levelAt < 0.3 then
			levelPos = basePos + Combat.levelOff
		elseif mode == "Level" then
			-- Slope mobs (rams): they turn to face us, so chasing their back circles up and down the cliff.
			-- Hold the spot level with the mob whose far side (where knockback sends us) is not a drop.
			local me = getHRP()
			local mobGy = findGroundY(basePos.X, basePos.Z, basePos.Y)
			if me and mobGy then
				local best = math.huge
				for i = 0, 11 do
					local dir = Vector3.new(math.cos(i * math.pi / 6), 0, math.sin(i * math.pi / 6))
					local cand = basePos + dir * dist
					local gy = findGroundY(cand.X, cand.Z, basePos.Y)
					if gy then
						local far = cand + dir * 10
						local farGy = findGroundY(far.X, far.Z, basePos.Y)
						local drop = (farGy == nil or farGy < gy - 8) and 40 or 0
						local score = math.abs(gy - mobGy) * 4 + drop
							+ Vector2.new(cand.X - me.Position.X, cand.Z - me.Position.Z).Magnitude
						if score < best then best, levelPos = score, cand end
					end
				end
				if levelPos then Combat.levelMob, Combat.levelAt, Combat.levelOff = mob, os.clock(), levelPos - basePos end
			end
		end
		if levelPos then
			pos = levelPos
		elseif mode == "Orbit" then
			Combat.orbitAngle = (Combat.orbitAngle + orbitSpd * dt) % (math.pi * 2)
			pos = basePos + Vector3.new(math.cos(Combat.orbitAngle) * dist, 0, math.sin(Combat.orbitAngle) * dist)
		else
			-- Pack-safe flank adjustment during Auto Leveling: respects chosen mode!
			-- When mode == "Behind", strictly clamps awayDir to the REAR hemisphere so we NEVER walk into the mob's face!
			local awayDir = nil
			if packAvoid and mode == "Behind" then
				local now = os.clock()
				if mob ~= _awayMob or (now - _awayAt) >= 0.22 then
					_awayMob = mob
					_awayAt = now
					_awayDir = nil
					local neighborSum, nCnt = Vector3.zero, 0
					local ms = LS.ps("MobState")
					local mobList = nil
					if ms and type(ms.handles) == "function" then
						local okH, hList = pcall(ms.handles)
						if okH and type(hList) == "table" and #hList > 0 then
							mobList = hList
						end
					end
					if not mobList then
						mobList = getAllMobs(70, false)
					end
					for _, om in ipairs(mobList) do
						if om ~= mob and isMobAlive(om, false) then
							local ocf = getMobCF(om)
							if ocf then
								local dVec = Vector3.new(ocf.Position.X - basePos.X, 0, ocf.Position.Z - basePos.Z)
								local od = dVec.Magnitude
								if od > 0.5 and od <= 26 then
									neighborSum = neighborSum + dVec.Unit * (1 / math.max(od, 4))
									nCnt = nCnt + 1
								end
							end
						end
					end
					if nCnt > 0 and neighborSum.Magnitude > 0.01 then
						local candAway = (-neighborSum).Unit
						-- Clamp strictly to the rear hemisphere behind the mob (-fwdUnit ± flank), NEVER into the mob's front arc!
						if flatLook.Magnitude > 0.05 then
							local fwdUnit = flatLook.Unit
							if candAway:Dot(fwdUnit) > -0.30 then
								local side = candAway - fwdUnit * candAway:Dot(fwdUnit)
								if side.Magnitude > 0.05 then
									candAway = (-fwdUnit * 0.85 + side.Unit * 0.52).Unit
								else
									candAway = -fwdUnit
								end
							end
						end
						_awayDir = candAway
					end
				end
				awayDir = _awayDir
			end
			if awayDir then
				pos = basePos + awayDir * dist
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

	local function readOpenSkill(hs, slot)
		if type(hs) ~= "table" or type(hs.skillAt) ~= "function" then return nil end
		local ok, sk = pcall(hs.skillAt, slot)
		if not ok or type(sk) ~= "table" or type(sk.id) ~= "string" or sk.id == "" then return nil end
		-- Module denial takes precedence. Unknown availability is not permission.
		if hs.skillOpen ~= nil then
			if type(hs.skillOpen) ~= "function" then return nil end
			local checked, open = pcall(hs.skillOpen, sk)
			if not checked or open ~= true then return nil end
		elseif sk.skillOpen == nil then
			return nil
		end
		if type(sk.skillOpen) == "function" then
			local checked, open = pcall(sk.skillOpen, sk)
			if not checked or open ~= true then return nil end
		elseif sk.skillOpen ~= nil and sk.skillOpen ~= true then
			return nil
		end
		return sk
	end

	local function fireCombatRotation(target)
		local now = os.clock()
		local char = getChar()
		local hrp = getHRP(char)
		local rem = LS.getRemotes()
		local cr = rem and rem.CombatRequest
		if not char or not hrp or not cr then return end
		-- No swing while a Teleport Crystal charges: the game refuses it and it may break the channel.
		if ClientCtx.isTeleportCharging and ClientCtx.isTeleportCharging() then return end
		if isMobWarded(target) or isInertMob(target) then return end

		local mcf = getMobCF(target)
		if not mcf then return end
		local flat = Vector3.new(mcf.Position.X - hrp.Position.X, 0, mcf.Position.Z - hrp.Position.Z)
		local aimDir = flat.Magnitude > 0.05 and flat.Unit or hrp.CFrame.LookVector

		if not ensureUnsheathed(cr, char) then return end

		-- Skip swinging while blocking, clashing, pinned, jumping, stunned, ragdolled, bound, paralysed, or drinking potion
		if char:GetAttribute("Ragdolled") == true or char:GetAttribute("Blocking") == true then return end
		local pe = ClientCtx.PE
		if pe and (pe.activeClash == true or pe.activePin == true) then return end
		if pe and type(pe.jumpingUntil) == "number" and now < pe.jumpingUntil then return end
		local inBoss = LocalPlayer:GetAttribute("BossFight") ~= nil
		local defTail = inBoss and 0.0 or 0.20
		if pe and type(pe.defendingUntil) == "number" and now < (pe.defendingUntil + defTail) then
			return
		end
		if pe and S.parry and S.parry.enabled then
			if type(pe.getSoonestIncomingEta) == "function" then
				local wt = tostring(LocalPlayer:GetAttribute("WeaponType") or "")
				-- Weapon-speed-aware M1 hold: slow Greatsword/Greathammer (0.83-0.91s total swing) lock out Block(true)/Dodge if started right before an attack!
				if inBoss then
					local bossHold = (wt == "Greatsword" or wt == "Greathammer") and 0.58
						or ((wt == "Spear" or wt == "Katana") and 0.30 or 0.16)
					if pe.getSoonestIncomingEta(bossHold) ~= nil then
						return
					end
				else
					local ovHold = (wt == "Greatsword" or wt == "Greathammer") and 0.85
						or ((wt == "Spear" or wt == "Katana") and 0.65 or 0.56)
					local pingPad = (type(pe.getPingCompSec) == "function" and math.clamp(pe.getPingCompSec() * 0.65, 0, 0.30)) or 0
					if pe.getSoonestIncomingEta(ovHold + pingPad) ~= nil then
						return
					end
				end
			elseif type(pe.nextIncomingThreatEta) == "function" then
				local nextEta = pe.nextIncomingThreatEta()
				if type(nextEta) == "number" and nextEta <= 0.62 then
					return
				end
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

		-- Try Hotbar Skills first if enabled (or Auto Leveling with autoSkills) & SP available
		local wantSkills = S.farm.autoSkills or (S.level and S.level.enabled and S.level.autoSkills ~= false)
		-- The server refuses a skill while our own swing still runs.
		if wantSkills and now >= Combat.nextSkillAt and now >= Combat.lastSwingEndAt + Combat.getNetMargin() then
			local hs = LS.ps("HotbarState")
			local cc = LS.shared("CombatConfig")
			local wType = LocalPlayer:GetAttribute("WeaponType")
			local sp = tonumber(LocalPlayer:GetAttribute("SP")) or 0
			local baseSpCost = (cc and type(cc.SP) == "table" and tonumber(cc.SP.skillCost)) or 25
			if hs and type(hs.skillAt) == "function" and sp >= 1 then
				local order = {}
				local seen = {}
				for tok in tostring(S.farm.skillOrder or "1,2,3,4,5,6"):gmatch("%d+") do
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
				local allowAllSlots = (not S.farm.autoSkills) and (S.level and S.level.enabled)
				for step = 0, #order - 1 do
					local idx = ((startIdx + step - 1) % #order) + 1
					local slot = order[idx]
					if allowAllSlots or S.farm.skillSlots[tostring(slot)] then
						local sk = readOpenSkill(hs, slot)
						local h1 = sk and type(sk.hits) == "table" and sk.hits[1]
						local skRange = tonumber(h1 and h1.range) or tonumber(sk and sk.range) or 8.0
						if sk and sk.weapon == wType and sp >= baseSpCost and horizDist <= mobReach + skRange - 0.35 then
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

				-- A skill holds Block and Dodge until it ends (Greatsword Avalanche 1.6 s, live: every leaked hit came 0.8-1.3 s into one).
				-- Start one only when no mob can land a hit before it ends; otherwise fall through to a normal swing.
				if chosenSk and S.parry.enabled and pe and type(pe.quietWindow) == "function" then
					local lock = (tonumber(chosenSk.windup) or 0.45) + (tonumber(chosenSk.motion) or 0.25)
						+ (tonumber(chosenSk.postDelay) or 0.1) + (tonumber(chosenSk.endlag) or 0)
					local rtt = (type(pe.getPingCompSec) == "function" and pe.getPingCompSec()) or 0.05
					if pe.quietWindow(36) < lock + 0.04 + rtt + 0.15 then
						chosenSlot, chosenSk = nil, nil
					end
				end

				if chosenSlot and chosenSk then
					local wu = tonumber(chosenSk.windup) or 0.45
					local mot = tonumber(chosenSk.motion) or 0.25
					local postD = tonumber(chosenSk.postDelay) or 0.1
					local endL = tonumber(chosenSk.endlag) or 0
					local skillTotal = wu + mot + postD + endL
					-- Hold skill if an incoming parryable attack will land during skill animation
					if S.parry.enabled and pe and type(pe.getSoonestIncomingEta) == "function" then
						if pe.getSoonestIncomingEta(wu + mot + postD + 0.08) ~= nil then
							return
						end
					end
					local seq = Combat.nextAttackSeq()
					ClientCtx.setSprinting(false)
					setFlatFacing(char, mcf.Position)
					LS.playSkillWindupAnim(char, chosenSk)
					pcall(cr.FireServer, cr, "Skill", chosenSlot, aimDir, seq)
					Combat.skillCooldowns[chosenSk.id] = now + (tonumber(chosenSk.cooldown) or 6)
					Combat.nextSkillAt = now + skillTotal + 0.35
					Combat.nextSwingAt = now + skillTotal + 0.06 + Combat.getNetMargin()
					Combat.lastSwingEndAt = Combat.nextSwingAt
					Combat.comboIdx = 0
					task.delay(math.max(wu, 0.08), function()
						if not isAliveEpoch() or not isLocalAlive() or Combat.refusedSkillSeq == seq then return end
						local curChar = getChar()
						if not curChar then return end
						if curChar:GetAttribute("Ragdolled") == true or curChar:GetAttribute("Blocking") == true then return end
						local curPe = ClientCtx.PE
						local curNow = os.clock()
						if curPe and (
							curPe.activeClash == true
							or curPe.activePin == true
							or (type(curPe.defendingUntil) == "number" and curPe.defendingUntil > curNow)
							or (type(curPe.jumpingUntil) == "number" and curPe.jumpingUntil > curNow)
						) then
							return
						end
						local curHrp = getHRP(curChar)
						local curMcf = getMobCF(target)
						local relDir = aimDir
						if curHrp and curMcf then
							local d = Vector3.new(curMcf.Position.X - curHrp.Position.X, 0, curMcf.Position.Z - curHrp.Position.Z)
							if d.Magnitude > 0.05 then
								relDir = d.Unit
							end
							setFlatFacing(curChar, curMcf.Position)
						end
						pcall(cr.FireServer, cr, "SkillRelease", nil, relDir)
						LS.playSkillReleaseAnim(curChar, chosenSk)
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

			-- Hold new swing if an incoming attack lands before this swing finishes (prevents server rejecting Block/Dodge mid-swing)
			local pe = ClientCtx.PE
			if S.parry.enabled and pe and type(pe.getSoonestIncomingEta) == "function" then
				if pe.getSoonestIncomingEta(moveTotal + 0.22) ~= nil then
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
						extraComboCd = cdVal + 0.08
					end
				end
			end

			local seq = Combat.nextAttackSeq()
			Combat.swingsTotal = Combat.swingsTotal + 1
			ClientCtx.setSprinting(false)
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
	-- True while a farm, level or boss loop is moving the character, so Auto Parry may turn it.
	function ClientCtx.isAutoEngaging() return (os.clock() - lastCombatAttachAt) <= 0.45 end
	local _bossFloorY = nil
	local function engageTargetStep(target, dt, isActiveFn, allowLurking, posOpts)
		if ClientCtx.isTeleportCharging and ClientCtx.isTeleportCharging() then return end -- the channel needs us to stand still
		local now = os.clock()
		lastCombatAttachAt = now
		Combat.lastGroundOk = true
		local effPosMode = (posOpts and posOpts.positionMode) or S.farm.positionMode or "Front"
		if effPosMode == "Above" then effPosMode = "Behind" end
		local effAttackDist = math.max(tonumber(posOpts and posOpts.attackDist) or tonumber(S.farm.attackDist) or 2.0, 0.5)
		local attachCap = (type(ClientCtx.getStealthSpeedCap) == "function" and ClientCtx.getStealthSpeedCap()) or 24
		local effAttachSpd = math.clamp(tonumber(posOpts and posOpts.attachSpeed) or tonumber(S.farm.attachSpeed) or 24, 14, attachCap)

		local pe = ClientCtx.PE
		local inBoss = LocalPlayer:GetAttribute("BossFight") ~= nil
		local apJumping = pe and type(pe.jumpingUntil) == "number" and now < pe.jumpingUntil
		local apDodging = pe and type(pe.dodgingUntil) == "number" and now < pe.dodgingUntil
		local moveDefTail = inBoss and 0.03 or 0.14
		local apDefending = pe and type(pe.defendingUntil) == "number" and now < (pe.defendingUntil + moveDefTail)
		if apDodging then
			setNoclipOwner("Combat", false)
		end
		if pe and (pe.activeClash == true or pe.activePin == true or apJumping or apDodging or apDefending) then
			Combat.status = (pe.activeClash and "Clashing") or (pe.activePin and "Pinned") or (apJumping and "Jumping") or (apDodging and "Dodging") or "Defending"
			return
		end

		local ch = getChar()
		local hrp = getHRP(ch)
		local hum = getHum(ch)
		if not (ch and hrp and hum and hum.Health > 0) then return end

		-- Safety Guard #1: Never CFrame-fly in mid-air after a boss knockback/ragdoll! Let gravity land cleanly on the floor first.
		local standH = getStandHeight(ch)
		local underGy = findGroundY(hrp.Position.X, hrp.Position.Z, hrp.Position.Y + 2.0)
		local hState = hum:GetState()
		local isRagdolled = ch:GetAttribute("Ragdolled") == true
			or hState == Enum.HumanoidStateType.Ragdoll
			or hState == Enum.HumanoidStateType.FallingDown
			or hState == Enum.HumanoidStateType.Physics
		if underGy ~= nil and (not isRagdolled) and math.abs((underGy + standH) - hrp.Position.Y) <= 4.0 then
			if inBoss then _bossFloorY = underGy end
		end
		local refFloorY = underGy or _bossFloorY
		local heightAboveFloor = refFloorY and (hrp.Position.Y - (refFloorY + standH)) or 0
		if isRagdolled or (heightAboveFloor > 4.5 and (hState == Enum.HumanoidStateType.Freefall or hrp.AssemblyLinearVelocity.Y > 4 or hrp.AssemblyLinearVelocity.Y < -4)) then
			setNoclipOwner("Combat", false)
			Combat.status = isRagdolled and "Recovering Knockback..." or "Landing..."
			return
		end

		-- Safety Guard #2: Hold ground (just face boss for Parry) when boss is ACTUALLY airborne/perched high on pillars (subtract boss RootHeight, e.g. Illfang RootHeight=18.9!)
		local liveMobCF = getMobCF(target)
		if inBoss and liveMobCF and refFloorY then
			local bossRootH = (typeof(target) == "Instance" and tonumber(target:GetAttribute("RootHeight"))) or 3.0
			if (liveMobCF.Position.Y - (refFloorY + bossRootH)) > 12.0 then
				setNoclipOwner("Combat", false)
				setFlatFacing(ch, liveMobCF.Position)
				Combat.status = "Holding Ground (Boss Airborne)"
				return
			end
		end

		setNoclipOwner("Combat", true)
		local desiredCF = computeFarmTargetCF(target, dt, posOpts)
		if hrp and ch and desiredCF then
			local flatToGoal = Vector3.new(desiredCF.Position.X - hrp.Position.X, 0, desiredCF.Position.Z - hrp.Position.Z)
			local horizDist = flatToGoal.Magnitude
			local mobR = getMobReach(target)
			-- Inside flat Boss Rooms, stick directly at 24 st/s instead of triggering slow overworld moveToCFrame pathfinding on boss dashes!
			local glideThresh = inBoss and 220 or math.max(24, mobR * 2.2 + effAttackDist + 8)
			if horizDist > glideThresh then
				Combat.status = "Gliding -> " .. getMobDisplayName(target)
				moveToCFrame(desiredCF, nil, function()
					if (type(isActiveFn) == "function" and not isActiveFn()) or isGuardPaused() or (not isMobAlive(target, allowLurking)) then
						return true
					end
					local curPe = ClientCtx.PE
					if curPe then
						local curNow = os.clock()
						if curPe.activeClash == true or curPe.activePin == true
							or (type(curPe.jumpingUntil) == "number" and curNow < curPe.jumpingUntil)
							or (type(curPe.defendingUntil) == "number" and curNow < curPe.defendingUntil) then
							return true
						end
					end
					local liveCF = getMobCF(target)
					local curH = getHRP()
					if liveCF and curH then
						local dGoal = Vector3.new(desiredCF.Position.X - curH.Position.X, 0, desiredCF.Position.Z - curH.Position.Z).Magnitude
						if dGoal <= 4.5 then
							return true
						end
						if (liveCF.Position - desiredCF.Position).Magnitude > (mobR + 24) then
							return true
						end
					end
					return false
				end)
			elseif horizDist > 0.35 then
				Combat.status = "Fighting -> " .. getMobDisplayName(target)
				local safeLongSpd = math.clamp(tonumber(S.travel.glideSpeed) or 24, 14, math.min(24, attachCap))
				local followSpd = math.min((horizDist > 75) and safeLongSpd or effAttachSpd, attachCap)
				local ms = ClientCtx.MovementStatus
				if ms and type(ms.speedCap) == "number" and (now - (ms.lastCorrectionAt or 0)) < 6 then
					followSpd = math.min(followSpd, math.max(14, ms.speedCap))
				end
				local attachStepMax = (horizDist > 75) and (tonumber(S.travel.safeStepMax) or 1.4) or math.max(tonumber(S.travel.safeStepMax) or 1.4, followSpd * 0.065)
				local step = math.min(horizDist, followSpd * dt, attachStepMax)
				local nextX, nextZ
				local mcf = getMobCF(target)
				local usedArc = false
				if mcf and (effPosMode == "Behind") then
					local curOff = Vector3.new(hrp.Position.X - mcf.Position.X, 0, hrp.Position.Z - mcf.Position.Z)
					local tgtOff = Vector3.new(desiredCF.Position.X - mcf.Position.X, 0, desiredCF.Position.Z - mcf.Position.Z)
					local curR = curOff.Magnitude
					local tgtR = tgtOff.Magnitude
					if curR > 0.4 and tgtR > 0.4 and curR <= (tgtR + 18) then
						local curAng = math.atan2(curOff.Z, curOff.X)
						local tgtAng = math.atan2(tgtOff.Z, tgtOff.X)
						local diff = ((tgtAng - curAng + math.pi) % (math.pi * 2)) - math.pi
						if math.abs(diff) > 0.42 then
							local flankR = math.max(tgtR, (inBoss and mobR > 5.0) and (mobR * 0.65) or tgtR)
							local effR = curR + math.clamp(flankR - curR, -step * 0.65, step * 0.65)
							local angStep = step / math.max(effR, 2.5)
							local newAng = curAng + math.clamp(diff, -angStep, angStep)
							nextX = mcf.Position.X + math.cos(newAng) * effR
							nextZ = mcf.Position.Z + math.sin(newAng) * effR
							usedArc = true
						end
					end
				end
				if not usedArc then
					local flatDir = flatToGoal.Unit
					nextX = hrp.Position.X + flatDir.X * step
					nextZ = hrp.Position.Z + flatDir.Z * step
				end
				local gy = findGroundY(nextX, nextZ, hrp.Position.Y)
				if inBoss then
					local floorRef = refFloorY or (hrp.Position.Y - standH)
					if gy == nil or math.abs(gy - floorRef) > 4.5 then
						gy = floorRef
					end
				elseif gy == nil or (gy + standH - hrp.Position.Y) > 7 then
					local foundSafe = false
					if mcf then
						local dist = math.max(getMobReach(target) + effAttackDist, 2.5)
						local fwd = mcf.LookVector
						local baseAng = math.atan2(fwd.Z, fwd.X)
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
						Combat.lastGroundOk = false
						if mcf then setFlatFacing(ch, mcf.Position) end
						gy = nil
					end
				end
				if gy ~= nil then
					local dy = math.clamp((gy + standH) - hrp.Position.Y, -1.6, 1.2)
					local nextY = hrp.Position.Y + dy
					local nextPos = Vector3.new(nextX, nextY, nextZ)
					local look = mcf and Vector3.new(mcf.Position.X, nextPos.Y, mcf.Position.Z) or (nextPos + hrp.CFrame.LookVector)
					if inBoss then
						for _, bp in ipairs(ch:GetDescendants()) do
							if bp:IsA("BasePart") and bp.CanCollide then bp.CanCollide = false end
						end
					end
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

	-- Reworked Auto Farm loop: instant post-kill re-acquisition, strict target validation, lurking fallback inside radius & stuck-mob guard
	local farmAllowLurkingTarget = false
	spawnLoop("AutoFarm", function()
		local now = os.clock()
		local dt = math.clamp(now - Combat.lastLoopT, 0.01, 0.25)
		Combat.lastLoopT = now

		if not S.farm.enabled or isGuardPaused() or not isLocalAlive() then
			Combat.currentTarget = nil
			Combat.farmStuckMob = nil
			Combat.farmGroundFailAt = 0
			farmAllowLurkingTarget = false
			-- Never overwrite Combat.status/targetName when another combat runner (Leveling/Boss/Quest) owns engagement
			local otherCombatActive = (S.level and S.level.enabled) or (S.boss and S.boss.enabled) or (S.quest and S.quest.enabled)
			if not otherCombatActive then
				Combat.targetName = "None"
				Combat.status = isGuardPaused() and "Guard Paused" or "Idle"
			end
			task.wait(0.15)
			return
		end

		local hrp = getHRP()
		local zoneCF = (S.farm.mode == "Spawn Zone") and getSpawnZoneCFrame(S.farm.selectedZone) or nil
		local target = Combat.currentTarget

		-- Validate current target every frame (never get stuck on dead, shelled, warded, blacklisted, or filter-mismatched mobs)
		local targetValid = false
		if target and target.Parent and isMobAlive(target, farmAllowLurkingTarget)
			and (not isInertMob(target))
			and (not isFarmMobBlacklisted(target, now))
			and not (S.farm.skipShelled and target:GetAttribute("Shelled") == true)
			and (isBossModel(target) or not isMobWarded(target)) then
			local tcf = getMobCF(target)
			if tcf and matchesFarmFilter(target, tcf.Position, zoneCF) then
				targetValid = true
				-- If chasing a distant target (>45m), immediately switch if a fresh mob is much closer inside Scan Range
				if hrp then
					local curD = (tcf.Position - hrp.Position).Magnitude
					if curD > 45 then
						local closer = pickFarmTarget(false, false)
						if closer and closer ~= target then
							local ccf = getMobCF(closer)
							if ccf and (ccf.Position - hrp.Position).Magnitude < (curD * 0.55) then
								target = closer
								Combat.currentTarget = closer
								farmAllowLurkingTarget = false
								if type(cancelMove) == "function" then cancelMove() end
							end
						end
					end
				end
			end
		end

		-- If fighting a Boss (e.g. Illfang or Warded Nerius) and adds/stalks spawn nearby, clear adds first!
		if targetValid and target and isBossModel(target) then
			local addMob = findNearbyBossAdd(75, target)
			if addMob then
				target = addMob
				Combat.currentTarget = addMob
				farmAllowLurkingTarget = false
			end
		end

		if not targetValid then
			-- Cancel any stale glide from the previous (dead/dropped) mob so isMoveActive() never stalls next acquisition
			if Combat.currentTarget ~= nil then
				Combat.currentTarget = nil
				Combat.farmStuckMob = nil
				Combat.farmGroundFailAt = 0
				if type(cancelMove) == "function" then cancelMove() end
			end
			target = nil
			farmAllowLurkingTarget = false

			-- 1) Prefer nearby boss adds if inside a Boss Room
			if hrp and (LocalPlayer:GetAttribute("BossFight") ~= nil or hrp.Position.X > 4000) then
				target = findNearbyBossAdd(75)
			end
			-- 2) Scan non-lurking mobs strictly inside Scan Range first
			if not target then
				target = pickFarmTarget(false, false)
			end
			-- 3) Also check lurking/burrowed mobs inside Scan Range so mobs right next to player are never ignored
			if not target then
				target = pickFarmTarget(false, true)
				if target then farmAllowLurkingTarget = true end
			end
			-- 4) Only if ZERO mobs exist inside Scan Range, search floor-wide (non-lurking, then lurking)
			if not target then
				target = pickFarmTarget(true, false)
			end
			if not target then
				target = pickFarmTarget(true, true)
				if target then farmAllowLurkingTarget = true end
			end
			Combat.currentTarget = target
		end

		if not target then
			Combat.targetName = "None"
			Combat.status = "Searching"
			if S.farm.useSmoothGlide then
				local zcf, zName = getFallbackFarmCFrame()
				if zcf and hrp and (hrp.Position - zcf.Position).Magnitude > 28 and not isMoveActive() then
					Combat.status = "Gliding -> " .. tostring(zName or "Spawn Zone")
					moveToCFrame(zcf + Vector3.new(0, 3.5, 0), nil, function()
						return (not S.farm.enabled) or isGuardPaused()
							or (pickFarmTarget(false, false) ~= nil)
							or (pickFarmTarget(false, true) ~= nil)
					end)
				end
			end
			task.wait(0.2)
			return
		end

		-- Stuck / unreachable guard for AutoFarm (blacklists mob if undamaged for 8s at close range or wall/cliff blocked for 2.2s)
		local curHp = (type(ClientCtx.getMobHP) == "function" and ClientCtx.getMobHP(target)) or 0
		local mcf = getMobCF(target)
		local distToMob = (hrp and mcf) and (mcf.Position - hrp.Position).Magnitude or math.huge
		local pe = ClientCtx.PE
		local isDefending = pe and type(pe.defendingUntil) == "number" and now < pe.defendingUntil
		if Combat.farmStuckMob ~= target then
			Combat.farmStuckMob = target
			Combat.farmStuckSince = now
			Combat.farmStuckHp = curHp
			Combat.farmGroundFailAt = 0
		else
			if curHp < (Combat.farmStuckHp - 0.1) or distToMob > 28 or isMoveActive() or isDefending then
				Combat.farmStuckSince = now
				Combat.farmStuckHp = curHp
			elseif (now - Combat.farmStuckSince) >= 8.0 then
				Combat.farmBlacklist[target] = now + 15
				Combat.currentTarget = nil
				Combat.farmStuckMob = nil
				Combat.farmGroundFailAt = 0
				if type(cancelMove) == "function" then cancelMove() end
				RunService.Heartbeat:Wait()
				return
			end
		end

		Combat.targetName = getMobDisplayName(target)
		Combat.status = "Engaging"
		engageTargetStep(target, dt, function() return S.farm.enabled == true end, farmAllowLurkingTarget, {
			positionMode = S.farm.positionMode,
			attackDist   = S.farm.attackDist,
			orbitSpeed   = S.farm.orbitSpeed,
			attachSpeed  = S.farm.attachSpeed,
			packAvoid    = false,
		})

		if not Combat.lastGroundOk then
			if Combat.farmGroundFailAt <= 0 then
				Combat.farmGroundFailAt = now
			elseif (now - Combat.farmGroundFailAt) >= 2.2 then
				Combat.farmBlacklist[target] = now + 15
				Combat.currentTarget = nil
				Combat.farmStuckMob = nil
				Combat.farmGroundFailAt = 0
				if type(cancelMove) == "function" then cancelMove() end
			end
		else
			Combat.farmGroundFailAt = 0
		end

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
