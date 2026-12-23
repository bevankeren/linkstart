-- ============================================================================
-- FLUFFY (LINK START) — 05B BLATANT PVP PLAYER ATTACH (1:1 SPINE LOCK & SNAP)
-- ============================================================================
-- Verified against PlaceVersion 4565:
--   * CombatClient.Predict.query: directional hitboxes project strictly forward
--     (+LookVector, 0..range), so 1:1 back-attachment (-LookVector * backOffset)
--     stays completely outside all standard enemy M1/Heavy/Lunge/Directional boxes.
--   * CombatEvent ("Dodge", "PhantomStep", "Hit"/shove): zero-latency detection
--     of enemy rolls (14.4 st / 0.25s), AirDashes (13.6 st / 0.17s), blinks, and
--     finisher knockbacks (7.5 st / 0.25s) with ServerMove-safe micro-snap + burst.
--   * CombatClient:1545 PvP hit registration: player hits require sending both
--     CombatRequest("Attack", moveTag, aimDir, seq) and timed
--     CombatRequest("Claim", hitIdx, { targetChar }, seq) at windup + hit.at.
do (function()
	local Players           = game:GetService("Players")
	local RunService        = game:GetService("RunService")
	local Workspace         = game:GetService("Workspace")
	local CollectionService = game:GetService("CollectionService")
	local LocalPlayer       = Players.LocalPlayer

	local S, LS             = ClientCtx.S, ClientCtx.LS
	local isAliveEpoch      = ClientCtx.isAliveEpoch
	local regConn           = ClientCtx.regConn
	local regCleanup        = ClientCtx.regCleanup
	local regTask           = ClientCtx.regTask
	local getChar           = ClientCtx.getChar
	local getHRP            = ClientCtx.getHRP
	local getHum            = ClientCtx.getHum
	local isLocalAlive      = ClientCtx.isLocalAlive
	local getPingSec        = ClientCtx.getPingSec
	local setNoclipOwner    = ClientCtx.setNoclipOwner
	local findGroundY       = ClientCtx.findGroundY
	local getStandHeight    = ClientCtx.getStandHeight
	local setRootCFrame     = ClientCtx.setRootCFrame
	local setFlatFacing     = ClientCtx.setFlatFacing
	local cancelMove        = ClientCtx.cancelMove
	local isMoveActive      = ClientCtx.isMoveActive

	if type(S.blatant) ~= "table" then
		S.blatant = {}
	end

	local Blatant = {
		status                 = "Idle",
		targetPlayer           = nil,
		targetChar             = nil,
		targetName             = "None",
		targetHp               = 0,
		targetMaxHp            = 0,
		targetDist             = 0,
		latched                = false,
		rollsCaught            = 0,
		knocksCaught           = 0,
		swingsSent             = 0,
		claimsSent             = 0,
		hitsConfirmed          = 0,
		burstUntil             = 0,
		burstKind              = "",
		burstStartedAt         = 0,
		burstDuration          = 0,
		burstSpeed             = 0,
		burstDir               = nil,
		snapPending            = false,
		lastSnapAt             = -10,
		phantomDestCF          = nil,
		phantomDestUntil       = 0,
		targetDodgeIFrameUntil = 0,
		lastTargetPos          = nil,
		lastTargetChar         = nil,
		lastUnsheatheAt        = 0,
		wasActive              = false,
	}
	ClientCtx.Blatant = Blatant

	-- Cache friend checks to avoid yielding inside Heartbeat
	local friendCache = {} -- [userId] = { isFriend = bool, at = number }
	local pendingFriendCheck = {}
	local function isFriendCached(uid)
		uid = tonumber(uid)
		if not uid or uid <= 0 then return false end
		local now = os.clock()
		local rec = friendCache[uid]
		if rec and (now - rec.at) < 120 then
			return rec.isFriend
		end
		if not pendingFriendCheck[uid] then
			pendingFriendCheck[uid] = true
			regTask(task.spawn(function()
				local okF, resF = pcall(LocalPlayer.IsFriendsWith, LocalPlayer, uid)
				friendCache[uid] = { isFriend = (okF and resF == true), at = os.clock() }
				pendingFriendCheck[uid] = nil
			end))
		end
		return rec and rec.isFriend or false
	end

	local function isPartyMember(pl)
		if not pl or pl == LocalPlayer then return false end
		local ps = LS.ps("PartyState")
		if type(ps) == "table" and type(ps.members) == "table" then
			for _, m in ipairs(ps.members) do
				if m == pl or (type(m) == "table" and (m.player == pl or m.userId == pl.UserId)) then
					return true
				end
			end
		end
		return false
	end

	-- Predict.inVineBall exception for Untouchable attribute (CombatClient.Predict:133)
	local function isInVineBall(ch, srvNow)
		local boundUntil = ch:GetAttribute("BoundUntil")
		if type(boundUntil) ~= "number" or boundUntil <= srvNow then
			return false
		end
		local reviveAt = ch:GetAttribute("ReviveAt")
		if type(reviveAt) == "number" and srvNow < (reviveAt + 5) then
			return false
		end
		return ch:GetAttribute("ImpaledUntil") == nil
			and ch:GetAttribute("SkeweredUntil") == nil
			and ch:GetAttribute("PiercedUntil") == nil
			and ch:GetAttribute("HookedUntil") == nil
			and ch:GetAttribute("ChainedUntil") == nil
	end

	local function isInsideSafeZone(pos)
		local sa = LS.shared("SafeArea")
		if type(sa) == "table" then
			if type(sa.zoneAt) == "function" then
				local okZ, zone = pcall(sa.zoneAt, pos)
				if okZ and zone ~= nil then
					return true
				end
			end
			if type(sa.noPvPAt) == "function" then
				local okN, np = pcall(sa.noPvPAt, pos)
				if okN and np ~= nil then
					return true
				end
			end
		end
		local fd = LS.shared("FloorData")
		local xe = LS.shared("XmasEvent")
		if type(fd) == "table" and type(fd.isChristmas) == "function" then
			local okC, isXmas = pcall(fd.isChristmas)
			if okC and isXmas and type(xe) == "table" and type(xe.bracket) == "function" then
				local okB, br = pcall(xe.bracket)
				if okB and type(br) == "table" and br.id == 1 then
					return true
				end
			end
		end
		return false
	end

	local function isFiniteVec3(v)
		return typeof(v) == "Vector3"
			and v.X == v.X and v.Y == v.Y and v.Z == v.Z
			and math.abs(v.X) < 1e6 and math.abs(v.Y) < 1e5 and math.abs(v.Z) < 1e6
	end

	local function formatPlayerOption(pl)
		if not pl then return "" end
		local disp = tostring(pl.DisplayName or pl.Name)
		local name = tostring(pl.Name)
		if disp ~= "" and disp ~= name then
			return ("%s (@%s)"):format(disp, name)
		end
		return name
	end

	function ClientCtx.getPvpPlayerDropdownValues()
		local out = {}
		for _, pl in ipairs(Players:GetPlayers()) do
			if pl ~= LocalPlayer then
				out[#out + 1] = formatPlayerOption(pl)
			end
		end
		table.sort(out)
		if #out == 0 then
			out[1] = "(No Other Players)"
		end
		return out
	end

	local function matchesSelectedPlayer(pl, rawSel)
		if not pl or type(rawSel) ~= "string" or rawSel == "" or rawSel == "(No Other Players)" then
			return false
		end
		if pl.Name == rawSel or pl.DisplayName == rawSel or formatPlayerOption(pl) == rawSel then
			return true
		end
		local atName = rawSel:match("@([%w_]+)%)$")
		if atName and pl.Name == atName then
			return true
		end
		return false
	end

	local function isEligiblePvpTarget(pl)
		if not pl or pl == LocalPlayer or pl.Parent ~= Players then
			return false, "Invalid"
		end
		if type(ClientCtx.getStaffReason) == "function" and ClientCtx.getStaffReason(pl) ~= nil then
			return false, "Staff"
		end
		if pl:GetAttribute("DevHidden") == true or pl:GetAttribute("Invisible") == true then
			return false, "Hidden"
		end
		if pl:GetAttribute("IntroPlaying") == true then
			return false, "Intro"
		end

		local ch = pl.Character
		if not (ch and ch.Parent) then
			return false, "NoChar"
		end
		if CollectionService:HasTag(ch, "TownNPC") or ch:GetAttribute("Rider") ~= nil then
			return false, "NPC"
		end
		if type(ClientCtx.isPhantomModel) == "function" and ClientCtx.isPhantomModel(ch) then
			return false, "Phantom"
		end

		local hum = getHum(ch)
		local hrp = getHRP(ch)
		if not (hum and hrp and hum.Health > 0 and hum:GetState() ~= Enum.HumanoidStateType.Dead) then
			return false, "Dead"
		end
		if not isFiniteVec3(hrp.Position) then
			return false, "BadPos"
		end

		local srvNow = Workspace:GetServerTimeNow()
		local tpUntil = ch:GetAttribute("TeleportingUntil")
		if type(tpUntil) == "number" and srvNow < tpUntil then
			return false, "Teleporting"
		end

		-- Active 1v1 Duel override (Predict.mate:117): only target our duel opponent when in a duel
		local myDuelUid = LocalPlayer:GetAttribute("DuelWith")
		local isDuelOpponent = (type(myDuelUid) == "number" and myDuelUid == pl.UserId)
		if type(myDuelUid) == "number" and myDuelUid > 0 and not isDuelOpponent then
			return false, "InOtherDuel"
		end

		if ch:GetAttribute("Untouchable") == true and not isInVineBall(ch, srvNow) then
			return false, "Untouchable"
		end

		if not isDuelOpponent then
			local cc = LS.shared("CombatConfig")
			local minLv = (cc and type(cc.PvP) == "table" and tonumber(cc.PvP.minLevel)) or 5
			local myLv = tonumber(LocalPlayer:GetAttribute("Level")) or 1
			local plLv = tonumber(pl:GetAttribute("Level")) or minLv
			if myLv < minLv or plLv < minLv then
				return false, "MinLevel"
			end
			if isPartyMember(pl) then
				return false, "Party"
			end
			if S.blatant.ignoreFriends ~= false and isFriendCached(pl.UserId) then
				return false, "Friend"
			end
			if S.blatant.skipSafeZone ~= false and isInsideSafeZone(hrp.Position) then
				return false, "SafeZone"
			end
		end

		return true, nil
	end
	Blatant.isEligiblePvpTarget = isEligiblePvpTarget

	-- Track softened target character limb collisions so R6/R15 overlap never pushes us off their spine
	local softenedTargetParts = setmetatable({}, { __mode = "k" })
	local function restoreSoftenedTargetParts()
		for part, origCollide in pairs(softenedTargetParts) do
			if typeof(part) == "Instance" and part.Parent then
				pcall(function() part.CanCollide = origCollide end)
			end
			softenedTargetParts[part] = nil
		end
	end

	local function softenCharacterCollision(targetChar)
		if not (targetChar and targetChar.Parent) then return end
		for _, ch in ipairs(targetChar:GetChildren()) do
			if ch:IsA("BasePart") and ch.CanCollide then
				if softenedTargetParts[ch] == nil then
					softenedTargetParts[ch] = true
				end
				ch.CanCollide = false
			end
		end
	end

	local function releaseAttachState(idleReason)
		if Blatant.wasActive then
			Blatant.wasActive = false
			setNoclipOwner("Blatant", false)
			restoreSoftenedTargetParts()
		end
		Blatant.latched = false
		Blatant.targetPlayer = nil
		Blatant.targetChar = nil
		Blatant.targetName = "None"
		Blatant.targetHp = 0
		Blatant.targetMaxHp = 0
		Blatant.targetDist = 0
		Blatant.lastTargetPos = nil
		Blatant.lastTargetChar = nil
		Blatant.snapPending = false
		Blatant.status = idleReason or "Idle"
	end

	regCleanup(function()
		S.blatant.attachEnabled = false
		releaseAttachState("Idle")
	end)

	local function pickPvpTarget(myHrp)
		local maxR = math.clamp(tonumber(S.blatant.maxRange) or 55, 15, 150)
		local stickyR = math.max(maxR * 1.35, maxR + 18)
		local mode = tostring(S.blatant.targetMode or "Nearest Player")
		local myPos = myHrp.Position

		-- 1. Selected Player mode: strictly lock onto chosen player when eligible & within sticky range
		if mode == "Selected Player" then
			local rawSel = tostring(S.blatant.selectedPlayer or "")
			for _, pl in ipairs(Players:GetPlayers()) do
				if matchesSelectedPlayer(pl, rawSel) then
					local okT, why = isEligiblePvpTarget(pl)
					if not okT then
						return nil, "Target Unavailable (" .. tostring(why) .. ")"
					end
					local th = getHRP(pl.Character)
					local d = th and (th.Position - myPos).Magnitude or math.huge
					if d <= stickyR then
						return pl, nil
					end
					return nil, ("Target Out of Range (%dm)"):format(math.floor(d))
				end
			end
			return nil, "Select a Player..."
		end

		-- 2. Locked Target mode: prioritize native CombatClient LockOn target if it is an eligible player
		if mode == "Locked Target" then
			local lo = LS.ccMod("LockOn")
			if type(lo) == "table" and type(lo.getTarget) == "function" then
				local okL, lockedModel = pcall(lo.getTarget)
				if okL and typeof(lockedModel) == "Instance" and lockedModel:IsA("Model") then
					local lockedPl = Players:GetPlayerFromCharacter(lockedModel)
					if lockedPl and isEligiblePvpTarget(lockedPl) then
						local th = getHRP(lockedModel)
						if th and (th.Position - myPos).Magnitude <= stickyR then
							return lockedPl, nil
						end
					end
				end
			end
		end

		-- 3. Sticky lock: hold current target during rolls/dashes so target never swaps mid-combo
		if S.blatant.stickyTarget ~= false and Blatant.targetPlayer then
			local curPl = Blatant.targetPlayer
			if isEligiblePvpTarget(curPl) then
				local th = getHRP(curPl.Character)
				if th and (th.Position - myPos).Magnitude <= stickyR then
					return curPl, nil
				end
			end
		end

		-- 4. Scan all eligible players within maxRange
		local bestPl = nil
		local bestScore = math.huge
		local getIntel = ClientCtx.getPlayerIntel
		for _, pl in ipairs(Players:GetPlayers()) do
			if pl ~= LocalPlayer and isEligiblePvpTarget(pl) then
				local ch = pl.Character
				local th = getHRP(ch)
				local thum = getHum(ch)
				if th and thum then
					local d = (th.Position - myPos).Magnitude
					if d <= maxR then
						local score = d
						if mode == "Lowest HP" then
							score = thum.Health * 100 + d
						elseif mode == "Richest Player (Col)" then
							local col = tonumber(pl:GetAttribute("Col")) or 0
							score = -col * 1000 + d
						elseif mode == "Z/S Tier & Cardinal" then
							local intel = type(getIntel) == "function" and getIntel(pl) or nil
							local rank = (intel and intel.tierRank) or 0
							local cardBonus = (intel and intel.hasCardinal) and 6 or 0
							local col = (intel and intel.col) or (tonumber(pl:GetAttribute("Col")) or 0)
							score = -(rank + cardBonus) * 1e9 - col * 100 + d
						end
						if score < bestScore then
							bestScore = score
							bestPl = pl
						end
					end
				end
			end
		end

		if bestPl then
			return bestPl, nil
		end
		return nil, "Scanning Players..."
	end

	-- Zero-latency CombatEvent hooks for enemy Roll ("Dodge"), Blink ("PhantomStep") & Knockback ("Hit")
	task.spawn(function()
		local rem = LS.getRemotes()
		local ce = rem and rem.CombatEvent
		if not ce then return end
		regConn(ce.OnClientEvent:Connect(function(evName, a1, a2, a3)
			if not isAliveEpoch() then return end
			local now = os.clock()

			if evName == "Hit" and type(a1) == "table" then
				local myCh = getChar()
				if myCh and a1.attacker == myCh and a1.result == "hit" then
					local tModel = a1.target
					if typeof(tModel) == "Instance" and tModel:IsA("Model") and Players:GetPlayerFromCharacter(tModel) ~= nil then
						Blatant.hitsConfirmed = Blatant.hitsConfirmed + 1
					end
				end
				if S.blatant.attachEnabled and Blatant.targetChar and a1.target == Blatant.targetChar and a1.result == "hit" then
					local hasShove = typeof(a1.shove) == "Vector3" and a1.shove.Magnitude > 0.2
					local isKnock = hasShove or a1.knocked == true or a1.weight == "finisher" or a1.weight == "heavy"
					if isKnock then
						Blatant.burstUntil = math.max(Blatant.burstUntil, now + 0.42)
						Blatant.burstKind = "Knockback"
						Blatant.burstStartedAt = now
						Blatant.burstDuration = 0.25
						Blatant.burstSpeed = hasShove and math.clamp(a1.shove.Magnitude, 28, 60) or 34
						Blatant.burstDir = hasShove and Vector3.new(a1.shove.X, 0, a1.shove.Z) or nil
						Blatant.snapPending = true
						Blatant.knocksCaught = Blatant.knocksCaught + 1
					end
				end
				return
			end

			if not S.blatant.attachEnabled or not Blatant.targetChar then return end

			if evName == "Dodge" and a1 == Blatant.targetChar then
				local isAir = typeof(a3) == "Vector3" and a3.Magnitude > 0.5
				local rawDir = isAir and a3 or a2
				local cc = LS.shared("CombatConfig")
				local ddg = cc and type(cc.Dodge) == "table" and cc.Dodge or nil
				local air = cc and type(cc.AirDash) == "table" and cc.AirDash or nil
				local dur = isAir and ((air and tonumber(air.duration)) or 0.1105) or ((ddg and tonumber(ddg.duration)) or 0.25)
				local spd = isAir and ((air and tonumber(air.speed)) or 80) or ((ddg and tonumber(ddg.speed)) or 57.6)
				local ifr = (ddg and tonumber(ddg.iFrames)) or 0.30
				Blatant.burstUntil = math.max(Blatant.burstUntil, now + dur + 0.20)
				Blatant.burstKind = isAir and "AirDash" or "Roll"
				Blatant.burstStartedAt = now
				Blatant.burstDuration = dur
				Blatant.burstSpeed = spd
				Blatant.burstDir = (typeof(rawDir) == "Vector3" and rawDir.Magnitude > 0.05)
					and Vector3.new(rawDir.X, 0, rawDir.Z) or nil
				Blatant.targetDodgeIFrameUntil = math.max(Blatant.targetDodgeIFrameUntil, now + ifr)
				Blatant.snapPending = true
				Blatant.rollsCaught = Blatant.rollsCaught + 1
			elseif evName == "PhantomStep" and a1 == Blatant.targetChar and typeof(a3) == "CFrame" then
				Blatant.phantomDestCF = a3
				Blatant.phantomDestUntil = now + 0.28
				Blatant.burstUntil = math.max(Blatant.burstUntil, now + 0.44)
				Blatant.burstKind = "Blink"
				Blatant.snapPending = true
				Blatant.rollsCaught = Blatant.rollsCaught + 1
			end
		end))
	end)

	-- Raycast-verified spine offset solver: stays strictly at 0 deg behind enemy spine,
	-- squeezing or flanking gently only when enemy backs directly against a solid pillar/cliff.
	local FLANK_ANGLES = { 0, 0.58, -0.58, 1.15, -1.15, 1.72, -1.72 }
	local function computeBackLatchGoal(myHrp, tHrp, standH, now)
		local usePhantom = (Blatant.phantomDestCF ~= nil and now < Blatant.phantomDestUntil)
		local baseCF = usePhantom and Blatant.phantomDestCF or tHrp.CFrame
		local tPos = baseCF.Position
		local tVel = tHrp.AssemblyLinearVelocity
		local flatVel = Vector3.new(tVel.X, 0, tVel.Z)
		local flatSpd = flatVel.Magnitude

		local worldRp = type(ClientCtx.buildWorldRaycastParams) == "function" and ClientCtx.buildWorldRaycastParams(true) or nil

		-- Short ping-compensated velocity lead during fast rolls / dashes / knockbacks
		if (not usePhantom) and (flatSpd >= 22 or now < Blatant.burstUntil) then
			local leadVec = flatVel
			if flatSpd < 10 and Blatant.burstDir and Blatant.burstDir.Magnitude > 0.05 and (now - Blatant.burstStartedAt) <= Blatant.burstDuration then
				leadVec = Blatant.burstDir.Unit * math.min(Blatant.burstSpeed, 58)
			end
			if leadVec.Magnitude >= 10 then
				local leadSec = math.clamp(getPingSec() * 0.32 + 0.014, 0.016, 0.060)
				local delta = leadVec * leadSec
				if delta.Magnitude > 3.2 then
					delta = delta.Unit * 3.2
				end
				if worldRp then
					local hitLead = Workspace:Raycast(tPos, delta, worldRp)
					if hitLead then
						local safeD = math.max(0, (hitLead.Position - tPos).Magnitude - 0.9)
						delta = delta.Unit * safeD
					end
				end
				tPos = tPos + delta
			end
		end

		local rawLook = baseCF.LookVector
		local flatLook = Vector3.new(rawLook.X, 0, rawLook.Z)
		if flatLook.Magnitude < 0.05 then
			local fromMe = Vector3.new(tPos.X - myHrp.Position.X, 0, tPos.Z - myHrp.Position.Z)
			flatLook = (fromMe.Magnitude > 0.05) and fromMe.Unit or Vector3.new(0, 0, -1)
		else
			flatLook = flatLook.Unit
		end

		local backDist = math.clamp(tonumber(S.blatant.backOffset) or 8.0, 6.0, 8.0)
		local backBaseAng = math.atan2(-flatLook.Z, -flatLook.X)

		for idx, angOff in ipairs(FLANK_ANGLES) do
			local ang = backBaseAng + angOff
			local dir = Vector3.new(math.cos(ang), 0, math.sin(ang))
			local tryDist = backDist

			if worldRp then
				local hit = Workspace:Raycast(tPos, dir * (backDist + 0.65), worldRp)
				if hit then
					local clearDist = (hit.Position - tPos).Magnitude - 0.65
					if idx == 1 and clearDist >= 2.0 then
						-- Target has their back near a wall: pull closer before flanking
						tryDist = clearDist
					elseif clearDist < 2.0 then
						tryDist = -1
					else
						tryDist = math.min(backDist, clearDist)
					end
				end
			end

			if tryDist > 0 then
				local gx = tPos.X + dir.X * tryDist
				local gz = tPos.Z + dir.Z * tryDist
				local gy = findGroundY(gx, gz, tPos.Y + 3.0)
				if gy ~= nil and math.abs((gy + standH) - tPos.Y) <= 9.5 then
					return Vector3.new(gx, gy + standH, gz), tPos
				elseif idx == 1 and math.abs(myHrp.Position.Y - tPos.Y) <= 8.0 then
					-- Airborne enemy (jump / AirDash): match enemy Y cleanly when ground exists beneath target
					local tGy = findGroundY(tPos.X, tPos.Z, tPos.Y + 4.0)
					if tGy ~= nil and (tPos.Y - tGy) <= 14.0 then
						return Vector3.new(gx, math.max(tGy + standH, tPos.Y), gz), tPos
					end
				end
			end
		end

		-- Fallback: stay at target's own verified elevation
		local fbPos = tPos - flatLook * math.min(backDist, 4.5)
		return Vector3.new(fbPos.X, tPos.Y, fbPos.Z), tPos
	end

	local function schedulePvpClaims(cr, targetChar, hitsList, wu, fallbackMot, fallbackRange, seq)
		local cfgBack = math.clamp(tonumber(S.blatant.backOffset) or 8.0, 6.0, 8.0)
		local list = (type(hitsList) == "table" and #hitsList > 0) and hitsList or { { at = fallbackMot, range = fallbackRange } }
		for hitIdx, hitDef in ipairs(list) do
			local hitAt = tonumber(hitDef.at) or fallbackMot or 0.12
			local delaySec = math.max(0.01, wu + hitAt)
			local maxClaimDist = math.max((tonumber(hitDef.range) or fallbackRange or 8.5) + 3.4, cfgBack + 2.8)
			regTask(task.delay(delaySec, function()
				if not isAliveEpoch() or not isLocalAlive() then return end
				local cNow = getChar()
				local hNow = getHRP(cNow)
				if not (cNow and hNow) then return end
				if cNow:GetAttribute("Ragdolled") == true or cNow:GetAttribute("Blocking") == true then return end
				if not (targetChar and targetChar.Parent) then return end
				local thNow = getHRP(targetChar)
				local thumNow = getHum(targetChar)
				if not (thNow and thumNow and thumNow.Health > 0) then return end
				if targetChar:GetAttribute("Untouchable") == true and not isInVineBall(targetChar, Workspace:GetServerTimeNow()) then
					return
				end
				local dx = thNow.Position.X - hNow.Position.X
				local dz = thNow.Position.Z - hNow.Position.Z
				local dy = math.abs(thNow.Position.Y - hNow.Position.Y)
				if math.sqrt(dx * dx + dz * dz) <= maxClaimDist and dy <= 8.5 then
					pcall(cr.FireServer, cr, "Claim", hitIdx, { targetChar }, seq)
					Blatant.claimsSent = Blatant.claimsSent + 1
				end
			end))
		end
	end

	local function readOpenHotbarSkill(hs, slot)
		if type(hs) ~= "table" or type(hs.skillAt) ~= "function" then return nil end
		local okS, sk = pcall(hs.skillAt, slot)
		if not okS or type(sk) ~= "table" or type(sk.id) ~= "string" or sk.id == "" then return nil end
		-- Match HotbarState:skillOpen(sk) (module denial takes precedence; unknown availability is not permission).
		if hs.skillOpen ~= nil then
			if type(hs.skillOpen) ~= "function" then return nil end
			local okO, openFlag = pcall(hs.skillOpen, sk)
			if not okO or openFlag ~= true then return nil end
		elseif sk.skillOpen == nil then
			return nil
		end
		if type(sk.skillOpen) == "function" then
			local okO, openFlag = pcall(sk.skillOpen, sk)
			if not okO or openFlag ~= true then return nil end
		elseif sk.skillOpen ~= nil and sk.skillOpen ~= true then
			return nil
		end
		return sk
	end

	local function firePvpOffenseStep(myChar, myHrp, targetChar, tHrp, now)
		if not S.blatant.autoAttack then return end
		local combat = ClientCtx.Combat
		if not combat then return end

		local rem = LS.getRemotes()
		local cr = rem and rem.CombatRequest
		if not cr then return end

		-- Auto-unsheathe weapon for PvP backstab
		if myChar:GetAttribute("Sheathed") == true then
			if (now - Blatant.lastUnsheatheAt) >= 0.45 then
				Blatant.lastUnsheatheAt = now
				pcall(cr.FireServer, cr, "Sheathe", false)
			end
			return
		end

		if myChar:GetAttribute("Blocking") == true or myChar:GetAttribute("Ragdolled") == true then
			return
		end
		local srvNow = Workspace:GetServerTimeNow()
		for _, attrName in ipairs({ "StunnedUntil", "ParalysedUntil", "BoundUntil", "DrinkingUntil" }) do
			local untilT = myChar:GetAttribute(attrName)
			if type(untilT) == "number" and srvNow < untilT then
				return
			end
		end

		local pe = ClientCtx.PE
		if pe and (
			pe.activeClash == true
			or pe.activePin == true
			or (type(pe.defendingUntil) == "number" and now < pe.defendingUntil)
			or (type(pe.dodgingUntil) == "number" and now < pe.dodgingUntil)
			or (type(pe.jumpingUntil) == "number" and now < pe.jumpingUntil)
		) then
			return
		end

		local flatVec = Vector3.new(tHrp.Position.X - myHrp.Position.X, 0, tHrp.Position.Z - myHrp.Position.Z)
		local horizDist = flatVec.Magnitude
		local aimDir = (horizDist > 0.05) and flatVec.Unit or Vector3.new(myHrp.CFrame.LookVector.X, 0, myHrp.CFrame.LookVector.Z)
		if aimDir.Magnitude < 0.05 then
			aimDir = Vector3.new(0, 0, -1)
		else
			aimDir = aimDir.Unit
		end

		local cc = LS.shared("CombatConfig")
		local wType = LocalPlayer:GetAttribute("WeaponType") or "OneHandedSword"
		local wId = LocalPlayer:GetAttribute("WeaponId")

		-- 1. Optional PvP Weapon Skill weaving (with melee Claim packets)
		local curBackCfg = math.clamp(tonumber(S.blatant.backOffset) or 8.0, 6.0, 8.0)
		if S.blatant.autoSkills and now >= combat.nextSkillAt and horizDist <= math.max(10.5, curBackCfg + 3.0) then
			local hs = LS.ps("HotbarState")
			local sp = tonumber(LocalPlayer:GetAttribute("SP")) or 0
			local baseCost = (cc and type(cc.SP) == "table" and tonumber(cc.SP.skillCost)) or 25
			if hs and sp >= 1 then
				for slot = 1, 5 do
					local sk = readOpenHotbarSkill(hs, slot)
					if sk and sk.weapon == wType then
						local spCost = baseCost
						if cc and type(cc.skillCost) == "function" then
							local okC, cVal = pcall(cc.skillCost, LocalPlayer, sk)
							if okC and type(cVal) == "number" and cVal > 0 then spCost = cVal end
						elseif tonumber(sk.sp) or tonumber(sk.cost) then
							spCost = tonumber(sk.sp) or tonumber(sk.cost)
						end
						if sp >= spCost and now >= (combat.skillCooldowns[sk.id] or 0) then
							local wu = tonumber(sk.windup) or 0.45
							local mot = tonumber(sk.motion) or 0.25
							local postD = tonumber(sk.postDelay) or 0.10
							local endL = tonumber(sk.endlag) or 0
							local skillTotal = wu + mot + postD + endL
							if S.parry.enabled and pe and type(pe.getSoonestIncomingEta) == "function" then
								if pe.getSoonestIncomingEta(wu + mot + postD + 0.10) ~= nil then
									return
								end
							end
							local seq = combat.nextAttackSeq()
							setFlatFacing(myChar, tHrp.Position)
							LS.playSkillWindupAnim(myChar, sk)
							pcall(cr.FireServer, cr, "Skill", slot, aimDir, seq)
							Blatant.swingsSent = Blatant.swingsSent + 1
							combat.skillCooldowns[sk.id] = now + (tonumber(sk.cooldown) or 6)
							combat.nextSkillAt = now + skillTotal + 0.35
							combat.nextSwingAt = now + skillTotal + 0.06 + combat.getNetMargin()
							combat.lastSwingEndAt = combat.nextSwingAt
							combat.comboIdx = 0
							schedulePvpClaims(cr, targetChar, sk.hits, wu, mot, tonumber(sk.range) or 9.5, seq)
							regTask(task.delay(math.max(wu, 0.08), function()
								if not isAliveEpoch() or not isLocalAlive() then return end
								local curCh = getChar()
								if not curCh or curCh:GetAttribute("Ragdolled") == true or curCh:GetAttribute("Blocking") == true then return end
								local curH = getHRP(curCh)
								local curTh = targetChar and targetChar.Parent and getHRP(targetChar) or nil
								local relDir = aimDir
								if curH and curTh then
									local d = Vector3.new(curTh.Position.X - curH.Position.X, 0, curTh.Position.Z - curH.Position.Z)
									if d.Magnitude > 0.05 then relDir = d.Unit end
									setFlatFacing(curCh, curTh.Position)
								end
								pcall(cr.FireServer, cr, "SkillRelease", nil, relDir)
								LS.playSkillReleaseAnim(curCh, sk)
							end))
							return
						end
					end
				end
			end
		end

		-- 2. M1 Backstab Combo (+ optional Heavy finisher) with PvP "Claim"
		if now < combat.nextSwingAt then return end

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
		if combat.lastSwingEndAt > 0 and (now - combat.lastSwingEndAt) > resetTime then
			combat.comboIdx = 0
		end

		local nextIdx = (combat.comboIdx % maxHits) + 1
		if nextIdx == 1 and now < combat.comboCooldownUntil then
			return
		end

		local useHeavy = false
		local heavyMv = nil
		if S.blatant.autoHeavy and nextIdx == maxHits and now >= combat.nextHeavyAt then
			if cc and type(cc.movesFor) == "function" then
				local hsMod = LS.shared("HolySword")
				local holy = hsMod and type(hsMod.active) == "function" and select(2, pcall(hsMod.active, LocalPlayer)) == true
				local okM, mvTbl = pcall(cc.movesFor, wType, wId, holy, shield)
				if okM and type(mvTbl) == "table" and type(mvTbl.Heavy) == "table" then
					useHeavy = true
					heavyMv = mvTbl.Heavy
				end
			end
		end

		local mv = useHeavy and heavyMv or (type(comboTbl) == "table" and comboTbl[nextIdx])
		local h1 = mv and type(mv.hits) == "table" and mv.hits[1] or nil
		local hitRange = (h1 and tonumber(h1.range)) or 8.0
		local cfgBack = math.clamp(tonumber(S.blatant.backOffset) or 8.0, 6.0, 8.0)
		if horizDist > math.max(hitRange + 1.5, cfgBack + 1.5) then
			return
		end

		local wu = (mv and tonumber(mv.windup)) or 0.34
		local mot = (mv and tonumber(mv.motion)) or 0.14
		local postD = (mv and tonumber(mv.postDelay)) or 0.06
		local endLag = (mv and tonumber(mv.endlag)) or 0
		local firstHitAt = (h1 and tonumber(h1.at)) or mot
		local moveTotal = wu + mot + postD + endLag

		-- Time swing windup so the hit frame lands right after enemy Dodge i-frames expire
		if (now + wu + firstHitAt) < (Blatant.targetDodgeIFrameUntil - 0.02) then
			return
		end

		-- Hold swing if Auto Parry predicts an incoming AoE/3rd-party hit before we can recover/feint
		if S.parry.enabled and pe and type(pe.getSoonestIncomingEta) == "function" then
			if pe.getSoonestIncomingEta(wu + firstHitAt + 0.16) ~= nil then
				return
			end
		end

		local moveTag
		local extraComboCd = 0
		if useHeavy then
			moveTag = "Heavy"
			combat.comboIdx = 0
			local berserkFree = cc and type(cc.berserkFree) == "function" and select(2, pcall(cc.berserkFree, LocalPlayer)) == true
			local heavyCd = (heavyMv and tonumber(heavyMv.cooldown)) or (cc and cc.Charge and tonumber(cc.Charge.cooldown)) or 2.8
			combat.nextHeavyAt = berserkFree and now or (now + heavyCd)
		else
			combat.comboIdx = nextIdx
			moveTag = "Combo" .. tostring(nextIdx)
			if nextIdx == maxHits and cc and type(cc.comboCooldownFor) == "function" then
				local okCd, cdVal = pcall(cc.comboCooldownFor, wType, haste)
				if okCd and type(cdVal) == "number" then
					extraComboCd = cdVal + 0.08
				end
			end
		end

		local seq = combat.nextAttackSeq()
		combat.swingsTotal = combat.swingsTotal + 1
		Blatant.swingsSent = Blatant.swingsSent + 1
		if LocalPlayer:GetAttribute("Sprinting") == true then
			pcall(cr.FireServer, cr, "Sprint", false)
		end
		setFlatFacing(myChar, tHrp.Position)
		pcall(cr.FireServer, cr, "Attack", moveTag, aimDir, seq)
		LS.playAttackAnim(myChar, moveTag, nextIdx)
		schedulePvpClaims(cr, targetChar, mv and mv.hits, wu, mot, hitRange, seq)

		local margin = combat.getNetMargin()
		combat.lastSwingEndAt = now + moveTotal
		combat.nextSwingAt = now + moveTotal + extraComboCd + margin
		if extraComboCd > 0 then
			combat.comboCooldownUntil = now + moveTotal + extraComboCd + margin
		end
	end

	local lastBeatT = os.clock()
	regConn(RunService.Heartbeat:Connect(function(dtArg)
		if not isAliveEpoch() then return end
		local now = os.clock()
		local dt = math.clamp(tonumber(dtArg) or (now - lastBeatT), 0.004, 0.08)
		lastBeatT = now

		if not S.blatant.attachEnabled then
			if Blatant.wasActive or Blatant.status ~= "Idle" then
				releaseAttachState("Idle")
			end
			return
		end

		local combat = ClientCtx.Combat
		if combat and combat.staffGuardPaused == true then
			releaseAttachState("Paused (Staff Guard)")
			return
		end

		local myChar = getChar()
		local myHrp = getHRP(myChar)
		local myHum = getHum(myChar)
		if not (myChar and myHrp and myHum and myHum.Health > 0) then
			releaseAttachState("Waiting Respawn...")
			return
		end

		local targetPl, scanMsg = pickPvpTarget(myHrp)
		if not targetPl or not targetPl.Character then
			releaseAttachState(scanMsg or "Scanning Players...")
			return
		end

		local tChar = targetPl.Character
		local tHrp = getHRP(tChar)
		local tHum = getHum(tChar)
		if not (tHrp and tHum and tHum.Health > 0) then
			releaseAttachState("Scanning Players...")
			return
		end

		if isMoveActive() then
			cancelMove()
		end

		if Blatant.lastTargetChar ~= tChar then
			restoreSoftenedTargetParts()
			Blatant.lastTargetChar = tChar
			Blatant.lastTargetPos = tHrp.Position
			Blatant.phantomDestCF = nil
			Blatant.phantomDestUntil = 0
		end

		Blatant.wasActive = true
		Blatant.targetPlayer = targetPl
		Blatant.targetChar = tChar
		Blatant.targetName = tostring(targetPl.DisplayName or targetPl.Name)
		Blatant.targetHp = math.floor(tHum.Health)
		Blatant.targetMaxHp = math.max(1, math.floor(tHum.MaxHealth))
		Blatant.targetDist = (tHrp.Position - myHrp.Position).Magnitude

		-- Detect sudden enemy displacement (weapon skill dashes / lunges / unannounced blinks)
		if Blatant.lastTargetPos then
			local frameJump = Vector3.new(tHrp.Position.X - Blatant.lastTargetPos.X, 0, tHrp.Position.Z - Blatant.lastTargetPos.Z).Magnitude
			if frameJump >= math.max(2.1, 34 * dt) then
				local wasBursting = (now < Blatant.burstUntil)
				Blatant.burstUntil = math.max(Blatant.burstUntil, now + 0.30)
				if Blatant.burstKind == "" or not wasBursting then
					Blatant.burstKind = "Dash"
				end
				if frameJump >= 4.2 then
					Blatant.snapPending = true
				end
			end
		end
		Blatant.lastTargetPos = tHrp.Position

		-- Yield position CFrame override during local ragdoll, ServerMove settle, or Auto Parry Dodge/Jump/Clash/Pin
		local hState = myHum:GetState()
		local isRagdolled = myChar:GetAttribute("Ragdolled") == true
			or hState == Enum.HumanoidStateType.Ragdoll
			or hState == Enum.HumanoidStateType.FallingDown
			or hState == Enum.HumanoidStateType.Physics
			or myHum.SeatPart ~= nil
		if isRagdolled then
			setNoclipOwner("Blatant", false)
			Blatant.latched = false
			Blatant.status = "Recovering Ragdoll..."
			return
		end

		if type(ClientCtx.isMoveQuarantined) == "function" and ClientCtx.isMoveQuarantined() then
			setNoclipOwner("Blatant", false)
			Blatant.latched = false
			setFlatFacing(myChar, tHrp.Position)
			Blatant.status = "Settling ServerMove..."
			return
		end

		local pe = ClientCtx.PE
		local apJumping = pe and type(pe.jumpingUntil) == "number" and now < pe.jumpingUntil
		local apDodging = pe and type(pe.dodgingUntil) == "number" and now < pe.dodgingUntil
		if pe and (pe.activeClash == true or pe.activePin == true or apJumping or apDodging) then
			if apDodging then
				setNoclipOwner("Blatant", false)
			end
			Blatant.status = (pe.activeClash and "Clashing") or (pe.activePin and "Pinned") or (apJumping and "Auto-Jumping") or "Auto-Dodging"
			return
		end

		-- Soften collision on our character + target limbs so mobs/players never snag or shove us off the spine
		setNoclipOwner("Blatant", true)
		softenCharacterCollision(tChar)

		local standH = getStandHeight(myChar)
		local goalPos, lookTargetPos = computeBackLatchGoal(myHrp, tHrp, standH, now)
		local curPos = myHrp.Position
		local flatDelta = Vector3.new(goalPos.X - curPos.X, 0, goalPos.Z - curPos.Z)
		local horizDist = flatDelta.Magnitude

		local tVel = tHrp.AssemblyLinearVelocity
		local tFlatSpd = Vector3.new(tVel.X, 0, tVel.Z).Magnitude
		local enemyBursting = (now < Blatant.burstUntil) or (tFlatSpd >= 26)
		local ms = ClientCtx.MovementStatus
		local recentCorr = ms and ((now - (ms.lastCorrectionAt or 0)) < 5.0) or false

		local speedCap = (type(ClientCtx.getStealthSpeedCap) == "function" and ClientCtx.getStealthSpeedCap()) or 24
		local nextX, nextZ, nextY
		if horizDist <= 3.8 then
			-- 1:1 Zero-Gap Spine Lock: glue directly onto goalPos every frame
			nextX = goalPos.X
			nextZ = goalPos.Z
			nextY = curPos.Y + math.clamp(goalPos.Y - curPos.Y, -2.6, 2.6)
			Blatant.latched = true
			Blatant.snapPending = false
			Blatant.status = ("Latched 1:1 -> %s"):format(Blatant.targetName)
		elseif S.blatant.rollKnockSnap ~= false and (enemyBursting or horizDist <= 22.0) then
			-- Hybrid Micro-Snap + High-Speed Burst Catch-Up for Roll (14.4 st), AirDash (13.6 st) & Knockback (7.5 st)
			local cfgSpd = math.clamp(tonumber(S.blatant.burstSpeed) or 24, 14, speedCap)
			if recentCorr and ms and type(ms.speedCap) == "number" then
				cfgSpd = math.min(cfgSpd, math.max(14, ms.speedCap))
			end
			local step = math.min(horizDist, cfgSpd * dt, 2.85)
			if Blatant.snapPending and (now - Blatant.lastSnapAt) >= 0.42 and not recentCorr then
				-- Snap may only spend the unused legal speed budget so average catch-up stays at or under the stealth cap
				local snapBonus = math.min(4.2, horizDist * 0.48, math.max(0, (speedCap - cfgSpd) * 0.42))
				step = math.min(horizDist, step + snapBonus)
				Blatant.lastSnapAt = now
				Blatant.snapPending = false
			end
			local dir = flatDelta.Unit
			nextX = curPos.X + dir.X * step
			nextZ = curPos.Z + dir.Z * step
			local stepGy = findGroundY(nextX, nextZ, math.max(curPos.Y, goalPos.Y) + 2.0)
			local wantY = (stepGy ~= nil and math.abs((stepGy + standH) - goalPos.Y) <= 8.0) and (stepGy + standH) or goalPos.Y
			nextY = curPos.Y + math.clamp(wantY - curPos.Y, -2.8, 2.6)
			Blatant.latched = (horizDist - step) <= 2.5
			local tag = (now < Blatant.burstUntil and Blatant.burstKind ~= "") and Blatant.burstKind or "Snap"
			Blatant.status = ("%s Catch-Up -> %s (%.1fst)"):format(tag, Blatant.targetName, math.max(0, horizDist - step))
		else
			-- Smooth anti-cheat-safe gap close (>22 st up to maxRange)
			local closeSpd = math.min(speedCap, math.clamp(tonumber(S.blatant.burstSpeed) or 24, 14, 65))
			if recentCorr and ms and type(ms.speedCap) == "number" then
				closeSpd = math.min(closeSpd, math.max(14, ms.speedCap))
			end
			local step = math.min(horizDist, closeSpd * dt, 1.85)
			local dir = flatDelta.Unit
			nextX = curPos.X + dir.X * step
			nextZ = curPos.Z + dir.Z * step
			local stepGy = findGroundY(nextX, nextZ, curPos.Y + 3.0)
			local wantY = (stepGy ~= nil) and (stepGy + standH) or goalPos.Y
			nextY = curPos.Y + math.clamp(wantY - curPos.Y, -2.2, 1.8)
			Blatant.latched = false
			Blatant.status = ("Closing -> %s (%dst)"):format(Blatant.targetName, math.floor(horizDist))
		end

		local nextPos = Vector3.new(nextX, nextY, nextZ)
		local lookPos = Vector3.new(lookTargetPos.X, nextY, lookTargetPos.Z)
		if (lookPos - nextPos).Magnitude < 0.05 then
			lookPos = nextPos + Vector3.new(tHrp.CFrame.LookVector.X, 0, tHrp.CFrame.LookVector.Z)
		end

		myHrp.AssemblyLinearVelocity = Vector3.zero
		myHrp.AssemblyAngularVelocity = Vector3.zero
		setRootCFrame(myChar, CFrame.lookAt(nextPos, lookPos))

		firePvpOffenseStep(myChar, myHrp, tChar, tHrp, now)
	end))

	-- ========================================================================
	-- DEDICATED PLAYER TARGET LOCK (native CombatClient.LockOn is NPC-only)
	-- Verified against dump LockOn.luau:
	--   * candidates() only iterates CollectionService:GetTagged("NPC")
	--   * LockOnCamera calls module.clear() when PlayerOf.character(model) ~= nil
	-- Mirrors native LockOn camera framing, horizontal facing & diamond marker
	-- while targeting players with clean release/restore on unlock or unload.
	-- ========================================================================
	if type(S.playerLock) ~= "table" then
		S.playerLock = {}
	end

	local PlayerLock = {
		targetPlayer = nil,
		targetChar   = nil,
		targetName   = "None",
		targetDist   = 0,
		status       = "Idle",
		weSetCam     = false,
		markerGui    = nil,
		markerRot    = 45,
	}
	ClientCtx.PlayerLock = PlayerLock

	local LOCK_RENDER_NAME = "FluffyPlayerLockCamera"
	local lockRayParams = RaycastParams.new()
	lockRayParams.FilterType = Enum.RaycastFilterType.Exclude
	lockRayParams.IgnoreWater = true

	local function destroyLockMarker()
		if PlayerLock.markerGui then
			pcall(function() PlayerLock.markerGui:Destroy() end)
			PlayerLock.markerGui = nil
		end
	end

	local function ensureLockMarker(tChar)
		if not S.playerLock.showMarker then
			destroyLockMarker()
			return nil
		end
		local aimPart = tChar:FindFirstChild("UpperTorso")
			or tChar:FindFirstChild("Torso")
			or tChar:FindFirstChild("HumanoidRootPart")
		if not aimPart then
			destroyLockMarker()
			return nil
		end
		if PlayerLock.markerGui and PlayerLock.markerGui.Parent and PlayerLock.markerGui.Adornee == aimPart then
			return PlayerLock.markerGui
		end
		destroyLockMarker()
		local pg = LocalPlayer:FindFirstChild("PlayerGui")
		if not pg then return nil end

		local gui = Instance.new("BillboardGui")
		gui.Name = "FluffyPlayerLockMarker"
		gui.Adornee = aimPart
		gui.StudsOffsetWorldSpace = Vector3.new(0, tonumber(S.playerLock.lockHeightOffset) or 1.2, 0)
		gui.Size = UDim2.fromOffset(56, 56)
		gui.AlwaysOnTop = true
		gui.ResetOnSpawn = false
		gui:SetAttribute("FluffyOwner", "LinkStart")

		local diamond = Instance.new("Frame")
		diamond.Name = "Diamond"
		diamond.AnchorPoint = Vector2.new(0.5, 0.5)
		diamond.Position = UDim2.fromScale(0.5, 0.5)
		diamond.Size = UDim2.fromOffset(34, 34)
		diamond.Rotation = PlayerLock.markerRot
		diamond.BackgroundTransparency = 1
		diamond.Parent = gui

		local stroke = Instance.new("UIStroke")
		stroke.Color = Color3.fromRGB(255, 80, 80)
		stroke.Thickness = 2
		stroke.Parent = diamond

		local dot = Instance.new("Frame")
		dot.Name = "Dot"
		dot.AnchorPoint = Vector2.new(0.5, 0.5)
		dot.Position = UDim2.fromScale(0.5, 0.5)
		dot.Size = UDim2.fromOffset(6, 6)
		dot.Rotation = 45
		dot.BorderSizePixel = 0
		dot.BackgroundColor3 = Color3.fromRGB(255, 80, 80)
		dot.Parent = gui

		gui.Parent = pg
		PlayerLock.markerGui = gui
		return gui
	end

	local function restoreCameraIfOwned()
		if PlayerLock.weSetCam then
			PlayerLock.weSetCam = false
			local cam = Workspace.CurrentCamera
			if cam and cam.CameraType == Enum.CameraType.Scriptable then
				cam.CameraType = Enum.CameraType.Custom
			end
		end
	end

	local function clearPlayerLock(reason)
		PlayerLock.targetPlayer = nil
		PlayerLock.targetChar = nil
		PlayerLock.targetName = "None"
		PlayerLock.targetDist = 0
		PlayerLock.status = reason or "Idle"
		destroyLockMarker()
		restoreCameraIfOwned()
	end
	PlayerLock.clear = clearPlayerLock

	local function isPlayerLockCandidate(pl, myHrp, maxR)
		if not pl or pl == LocalPlayer or pl.Parent ~= Players then return false end
		if pl:GetAttribute("DevHidden") == true or pl:GetAttribute("Invisible") == true then return false end
		local ch = pl.Character
		if not (ch and ch.Parent) then return false end
		if CollectionService:HasTag(ch, "TownNPC") or ch:GetAttribute("Rider") ~= nil then return false end
		local hum = getHum(ch)
		local hrp = getHRP(ch)
		if not (hum and hrp and hum.Health > 0 and hum:GetState() ~= Enum.HumanoidStateType.Dead) then return false end
		if not isFiniteVec3(hrp.Position) then return false end
		if myHrp and (hrp.Position - myHrp.Position).Magnitude > maxR then return false end

		local myDuelUid = LocalPlayer:GetAttribute("DuelWith")
		local isDuelOpponent = (type(myDuelUid) == "number" and myDuelUid == pl.UserId)
		if not isDuelOpponent then
			if isPartyMember(pl) then return false end
			if S.playerLock.ignoreFriends ~= false and isFriendCached(pl.UserId) then return false end
			if S.playerLock.skipSafeZone == true and isInsideSafeZone(hrp.Position) then return false end
		end
		return true
	end

	local function pickPlayerLockTarget(myHrp)
		local cam = Workspace.CurrentCamera
		local maxR = math.clamp(tonumber(S.playerLock.maxRange) or 120, 20, 250)
		local mode = tostring(S.playerLock.targetMode or "Nearest to Crosshair")

		if mode == "Selected Player" then
			local rawSel = tostring(S.playerLock.selectedPlayer or "")
			if rawSel ~= "" and rawSel ~= "(No Other Players)" then
				local selName = rawSel:match("^([%w_]+)") or rawSel
				local pl = Players:FindFirstChild(selName)
				if pl and isPlayerLockCandidate(pl, myHrp, maxR * 1.25) then
					return pl
				end
			end
			return nil
		end

		if S.playerLock.stickyTarget ~= false and PlayerLock.targetPlayer then
			if isPlayerLockCandidate(PlayerLock.targetPlayer, myHrp, maxR * 1.15) then
				return PlayerLock.targetPlayer
			end
		end

		local bestPl, bestScore = nil, -math.huge
		local camPos = cam and cam.CFrame.Position or myHrp.Position
		local camLook = cam and cam.CFrame.LookVector or myHrp.CFrame.LookVector

		for _, pl in ipairs(Players:GetPlayers()) do
			if isPlayerLockCandidate(pl, myHrp, maxR) then
				local hrp = getHRP(pl.Character)
				local hum = getHum(pl.Character)
				local dist = (hrp.Position - myHrp.Position).Magnitude
				local score
				if mode == "Nearest Player" then
					score = -dist
				elseif mode == "Lowest HP" then
					local hpFrac = (hum.MaxHealth > 0) and (hum.Health / hum.MaxHealth) or 1
					score = -(hpFrac * 1000) - (dist * 0.1)
				else
					-- Nearest to Crosshair (matches native LockOn pickTarget dot/range balance)
					local dir = hrp.Position - camPos
					local dot = (dir.Magnitude > 0.01) and camLook:Dot(dir.Unit) or 0
					score = (dot * 2.0) - math.min(dist / maxR, 1.0)
				end
				if score > bestScore then
					bestScore = score
					bestPl = pl
				end
			end
		end
		return bestPl
	end

	function PlayerLock.cycleTarget(dir)
		local myChar = getChar()
		local myHrp = myChar and getHRP(myChar)
		if not myHrp then return nil end
		local cam = Workspace.CurrentCamera
		if not cam then return nil end
		local maxR = math.clamp(tonumber(S.playerLock.maxRange) or 120, 20, 250)
		local stepDir = (dir and dir < 0) and -1 or 1

		local curPl = PlayerLock.targetPlayer
		local curX = cam.ViewportSize.X * 0.5
		if curPl and curPl.Character then
			local chrp = getHRP(curPl.Character)
			if chrp then
				local vp = cam:WorldToViewportPoint(chrp.Position)
				if vp.Z > 0 then curX = vp.X end
			end
		end

		local bestNext, bestDist = nil, math.huge
		local wrapPl, wrapDist = nil, -math.huge
		for _, pl in ipairs(Players:GetPlayers()) do
			if pl ~= curPl and isPlayerLockCandidate(pl, myHrp, maxR) then
				local hrp = getHRP(pl.Character)
				local vp = cam:WorldToViewportPoint(hrp.Position)
				if vp.Z > 0 then
					local dx = (vp.X - curX) * stepDir
					if dx > 0 and dx < bestDist then
						bestDist = dx
						bestNext = pl
					elseif dx <= 0 and (-dx) > wrapDist then
						wrapDist = -dx
						wrapPl = pl
					end
				end
			end
		end

		local chosen = bestNext or wrapPl
		if chosen and chosen.Character then
			PlayerLock.targetPlayer = chosen
			PlayerLock.targetChar = chosen.Character
			PlayerLock.targetName = chosen.Name
			ensureLockMarker(chosen.Character)
			PlayerLock.status = ("Locked -> %s"):format(chosen.Name)
		end
		return chosen
	end

	local function isFreecamActive()
		local fc = LS.ccMod("Freecam")
		if type(fc) == "table" and type(fc.on) == "function" then
			local ok, on = pcall(fc.on)
			return ok and on == true
		end
		return false
	end

	local function stepPlayerLockCamera(dt)
		if not isAliveEpoch() or S.playerLock.enabled ~= true then
			if PlayerLock.targetPlayer or PlayerLock.markerGui or PlayerLock.weSetCam then
				clearPlayerLock("Idle")
			end
			return
		end
		if LocalPlayer:GetAttribute("IntroPlaying") == true or isFreecamActive() then
			clearPlayerLock("Paused (Cutscene/Freecam)")
			return
		end
		local myChar = getChar()
		local myHum = myChar and getHum(myChar)
		local myHrp = myChar and getHRP(myChar)
		if not (myChar and myHum and myHrp and myHum.Health > 0) then
			clearPlayerLock("Waiting for character")
			return
		end

		local targetPl = pickPlayerLockTarget(myHrp)
		if not targetPl or not targetPl.Character then
			clearPlayerLock("No player in range")
			return
		end
		local tChar = targetPl.Character
		local tHrp = getHRP(tChar)
		if not tHrp then
			clearPlayerLock("Target lost")
			return
		end

		local dist = (tHrp.Position - myHrp.Position).Magnitude
		PlayerLock.targetPlayer = targetPl
		PlayerLock.targetChar = tChar
		PlayerLock.targetName = targetPl.Name
		PlayerLock.targetDist = dist
		PlayerLock.status = ("Locked -> %s (%.0fst)"):format(targetPl.Name, dist)

		local aimOffset = tonumber(S.playerLock.lockHeightOffset) or 1.2
		local aimPos = tHrp.Position + Vector3.new(0, aimOffset, 0)
		local flatDelta = Vector3.new(aimPos.X - myHrp.Position.X, 0, aimPos.Z - myHrp.Position.Z)
		local flatUnit = (flatDelta.Magnitude >= 0.05) and flatDelta.Unit or nil

		-- Horizontal character facing (skip if Blatant Attach is already driving CFrame)
		local attachDriving = (S.blatant and S.blatant.attachEnabled == true)
		if S.playerLock.faceTarget ~= false and flatUnit and not attachDriving then
			local downed = (myChar:GetAttribute("Ragdolled") == true)
				or (myHum.PlatformStand == true)
				or (myHrp:GetAttribute("Spinning") == true)
			if not downed then
				myHrp.CFrame = CFrame.lookAt(myHrp.Position, myHrp.Position + flatUnit)
			end
		end

		-- Camera framing (mirrors native LockOnCamera)
		if S.playerLock.lockCamera ~= false and flatUnit then
			local cam = Workspace.CurrentCamera
			if cam then
				if cam.CameraType == Enum.CameraType.Custom then
					cam.CameraType = Enum.CameraType.Scriptable
					PlayerLock.weSetCam = true
				end
				if cam.CameraType == Enum.CameraType.Scriptable then
					local right = flatUnit:Cross(Vector3.new(0, 1, 0))
					local camPos = myHrp.Position - flatUnit * 11 + right * 2.5 + Vector3.new(0, 4.5, 0)
					local lookAt = myHrp.Position:Lerp(aimPos, 0.6) + Vector3.new(0, 1.0, 0)
					local goalCF = CFrame.lookAt(camPos, lookAt)
					local alpha = math.clamp(dt * math.clamp(tonumber(S.playerLock.smoothness) or 12, 4, 30), 0, 1)
					local lerpedCF = cam.CFrame:Lerp(goalCF, alpha)

					-- Keep camera clear of walls
					local origin = myHrp.Position + Vector3.new(0, 1.5, 0)
					local toCam = lerpedCF.Position - origin
					lockRayParams.FilterDescendantsInstances = { myChar, tChar }
					local hit = Workspace:Raycast(origin, toCam, lockRayParams)
					if hit then
						local safePos = hit.Position - toCam.Unit * 0.45
						lerpedCF = CFrame.lookAt(safePos, lookAt)
					end
					cam.CFrame = lerpedCF
				end
			end
		else
			restoreCameraIfOwned()
		end

		-- Update rotating diamond marker
		local gui = ensureLockMarker(tChar)
		if gui then
			gui.StudsOffsetWorldSpace = Vector3.new(0, aimOffset, 0)
			local diamond = gui:FindFirstChild("Diamond")
			if diamond then
				PlayerLock.markerRot = (PlayerLock.markerRot + dt * 90) % 360
				diamond.Rotation = PlayerLock.markerRot
			end
		end
	end

	pcall(function() RunService:UnbindFromRenderStep(LOCK_RENDER_NAME) end)
	RunService:BindToRenderStep(LOCK_RENDER_NAME, Enum.RenderPriority.Camera.Value + 2, stepPlayerLockCamera)
	regCleanup(function()
		pcall(function() RunService:UnbindFromRenderStep(LOCK_RENDER_NAME) end)
		S.playerLock.enabled = false
		clearPlayerLock("Idle")
	end)
end)() end
