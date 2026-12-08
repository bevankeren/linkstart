-- ============================================================================
-- FLUFFY (LINK START) — 04 TIMING RUNTIME, ALL BOSS/PVP MOVES, CLASH & 3D HITBOX
-- ============================================================================
do (function()
	local Players           = game:GetService("Players")
	local RunService        = game:GetService("RunService")
	local Workspace         = game:GetService("Workspace")
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local UserInputService  = game:GetService("UserInputService")
	local CollectionService = game:GetService("CollectionService")
	local CoreGui           = game:GetService("CoreGui")
	local LocalPlayer       = Players.LocalPlayer

	local S, LS, PE         = ClientCtx.S, ClientCtx.LS, ClientCtx.PE
	local isAliveEpoch      = ClientCtx.isAliveEpoch
	local regConn           = ClientCtx.regConn
	local regCleanup        = ClientCtx.regCleanup
	local spawnLoop         = ClientCtx.spawnLoop
	local getChar           = ClientCtx.getChar
	local getHRP            = ClientCtx.getHRP
	local getHum            = ClientCtx.getHum
	local isLocalAlive      = ClientCtx.isLocalAlive
	local getPingSec        = ClientCtx.getPingSec
	local getMobCF          = ClientCtx.getMobCF
	local resolveMobHandle  = ClientCtx.resolveMobHandle
	local resolveMobModel   = ClientCtx.resolveMobModel
	local getMobDisplayName = ClientCtx.getMobDisplayName
	local notify            = ClientCtx.notify

	-- Authoritative CombatConfig constants (PlaceVersion 3520)
	local function getCombatConsts()
		local cc = LS.shared("CombatConfig") or {}
		local blk = type(cc.Block) == "table" and cc.Block or {}
		local ddg = type(cc.Dodge) == "table" and cc.Dodge or {}
		local dgr = type(cc.DefenceGrace) == "table" and cc.DefenceGrace or {}
		return {
			parryWindow   = tonumber(blk.parryWindow) or 0.20,
			tapBlock      = tonumber(blk.tapBlock) or 0.25,
			parryCooldown = tonumber(blk.parryCooldown) or 1.20,
			stunnedCd     = tonumber(blk.stunnedCooldown) or 1.00,
			autoParry     = tonumber(blk.autoParry) or 0.45,
			relentless    = tonumber(blk.relentlessFree) or 0.60,
			dodgeIFrames  = tonumber(ddg.iFrames) or 0.30,
			dodgePerfect  = tonumber(ddg.perfectWindow) or 0.15,
			dodgeDuration = tonumber(ddg.duration) or 0.25,
			dodgeCooldown = tonumber(ddg.cooldown) or 1.80,
			parryGrace    = tonumber(dgr.parry) or 0.10,
			dodgeGrace    = tonumber(dgr.dodge) or 0.05,
			hitboxHeight  = tonumber(cc.HitboxHeight) or 7.0,
			lagPadding    = tonumber(cc.HitboxLagPadding) or 2.0,
		}
	end

	-- Runtime defense & tracking state
	local queue = {}
	local nextSeq = 0
	local nextParryAt = 0
	local nextDodgeAt = 0
	local nextDefense = 0
	local relentlessUntil = 0
	local blockingActive = false
	local blockReleaseAt = 0
	local lastParryAt = -10
	local lastParryHitAt = 0
	local lastParryAttacker = nil
	local lastDefendedAnimId = nil
	local blockSeqToken = 0

	-- Built-in Auto Feint-Cancel state (tracks both manual CombatClient & bot M1/Heavy/Skill windups!)
	local localAttackKind = nil          -- "m1" | "heavy" | "skill"
	local localAttackFeintUntil = 0
	local nextFeintAt = { m1 = 0, heavy = 0, skill = 0 }

	do
		local pa = LS.shared("PoseAnimator")
		if type(pa) == "table" and type(pa.playAction) == "function" and type(pa.windup) == "function" then
			local origPlayAction = pa.playAction
			local origWindup = pa.windup
			local sd = LS.shared("SkillData")
			local ccMod = LS.shared("CombatConfig")
			local tol = (ccMod and tonumber(ccMod.TimingTolerance)) or 0.10

			pa.playAction = function(charArg, mv, ...)
				if isAliveEpoch() and charArg == getChar() and type(mv) == "table" then
					local nowT = os.clock()
					local wu = tonumber(mv.windup) or 0
					if wu > 0.04 then
						local h1 = type(mv.hits) == "table" and mv.hits[1]
						local hitAt = (h1 and tonumber(h1.at)) or tonumber(mv.motion) or 0.05
						local isSkill = type(mv.id) == "string" and type(sd) == "table" and sd[mv.id] ~= nil
						local isHeavy = (not isSkill) and (mv.m2 ~= nil)
						localAttackKind = isSkill and "skill" or (isHeavy and "heavy" or "m1")
						localAttackFeintUntil = nowT + math.max(wu + hitAt - (tol * 0.5), wu * 0.85)
					end
				end
				return origPlayAction(charArg, mv, ...)
			end

			pa.windup = function(charArg, sk, ...)
				if isAliveEpoch() and charArg == getChar() and type(sk) == "table" then
					local nowT = os.clock()
					local wu = tonumber(sk.windup) or 0.45
					if wu > 0.04 and sk.feint ~= false then
						localAttackKind = "skill"
						localAttackFeintUntil = nowT + wu
					end
				end
				return origWindup(charArg, sk, ...)
			end

			regCleanup(function()
				if pa.playAction ~= origPlayAction then pa.playAction = origPlayAction end
				if pa.windup ~= origWindup then pa.windup = origWindup end
			end)
		end
	end

	local function tryFeintCancelBeforeParry(char, cr, now)
		if not localAttackKind or now >= localAttackFeintUntil then return false end
		local kind = localAttackKind
		if now < (nextFeintAt[kind] or 0) then return false end

		local ccMod = LS.shared("CombatConfig")
		local fCfg = (ccMod and type(ccMod.Feint) == "table") and ccMod.Feint or {}
		local cd = (kind == "m1" and (tonumber(fCfg.m1Cooldown) or 1.0))
			or (kind == "heavy" and (tonumber(fCfg.heavyCooldown) or 3.0))
			or (tonumber(fCfg.skillCooldown) or 4.0)
		local rec = tonumber(fCfg.recovery) or 0.20

		local ok
		if kind == "m1" then
			ok = pcall(cr.FireServer, cr, "Feint", "m1")
		else
			ok = pcall(cr.FireServer, cr, "Feint")
		end
		if not ok then return false end

		nextFeintAt[kind] = now + cd
		localAttackFeintUntil = 0
		localAttackKind = nil
		LS.playFeintAnim(char, rec)
		return true
	end
	local lastTelegraphByAttacker = setmetatable({}, { __mode = "k" })
	local lastHandledByAttacker   = setmetatable({}, { __mode = "k" })
	local activeProjectiles = {}
	local activeCharges = {}    -- [handle] = { handle, width, speed, endsAt, unblockable, source, hitFired }
	local activeWhirls = {}     -- [handle] = { handle, radius, again, nextTickAt, endsAt, source }
	local activePin = false
	local activeClash = false
	local clashToken = 0
	local clashConn = nil
	local lastPinPulse = 0
	local lastNotifyAt = -10
	local lastNotifyText = ""

	PE.defendingUntil = 0

	-- ========================================================================
	-- 1. FILTERING, PING, OFFSET HITBOX GEOMETRY & VELOCITY PREDICTION
	-- ========================================================================
	local function isFriendlyOrDead(actor)
		if not actor or not actor.Parent then return true end
		local myChar = getChar()
		if actor == myChar then return true end

		local h = resolveMobHandle(actor) or actor
		if h:GetAttribute("Dead") == true then return true end
		local hp = h:GetAttribute("Health")
		if type(hp) == "number" and hp <= 0 then return true end

		local m = resolveMobModel(actor) or (actor:IsA("Model") and actor or nil)
		if m then
			if type(ClientCtx.isPhantomModel) == "function" and ClientCtx.isPhantomModel(m) then
				return true
			end
			local hum = m:FindFirstChildOfClass("Humanoid")
			if hum and hum.Health <= 0 then return true end
			if CollectionService:HasTag(m, "TownNPC") then return true end
			local fs = LS.shared("FighterStanding")
			if fs then
				if type(fs.passesThrough) == "function" then
					local ok, ally = pcall(fs.passesThrough, m, LocalPlayer)
					if ok and ally == true then return true end
				end
				if type(fs.immortal) == "function" then
					local ok2, imm = pcall(fs.immortal, m, LocalPlayer)
					if ok2 and imm == true then return true end
				end
			end
		end
		return false
	end

	local function actorAllowed(actor)
		if not actor or not actor.Parent then return false end
		if typeof(actor) == "Instance" and type(ClientCtx.isPhantomModel) == "function" and ClientCtx.isPhantomModel(actor) then
			return false
		end
		if isFriendlyOrDead(actor) then return false end
		local isMob = actor:IsA("CFrameValue") or resolveMobHandle(actor) ~= nil
		if isMob then
			return S.parry.parryMobs == true
		end
		local po = LS.shared("PlayerOf")
		local p = po and type(po.character) == "function" and po.character(actor) or Players:GetPlayerFromCharacter(actor)
		if p then
			-- Inside a PvE Boss Room (X > 4000), never waste parry cooldowns on raid teammates swinging nearby!
			local myHrp = getHRP()
			if myHrp and myHrp.Position.X > 4000 then
				return false
			end
			return S.parry.parryPlayers == true
		end
		return S.parry.parryFighters == true
	end

	local function getActorCF(actor)
		if not actor then return nil end
		local cf = getMobCF(actor)
		if cf then return cf end
		if typeof(actor) == "Instance" and actor:IsA("PVInstance") then
			return actor:GetPivot()
		end
		return nil
	end

	local function getActorVel(actor)
		if not actor then return Vector3.zero end
		local ms = LS.ps("MobState")
		if ms and type(ms.velocityOf) == "function" then
			local ok, v = pcall(ms.velocityOf, actor)
			if ok and typeof(v) == "Vector3" then return v end
		end
		if typeof(actor) == "Instance" and actor:IsA("Model") then
			local hrp = actor:FindFirstChild("HumanoidRootPart") or actor.PrimaryPart
			if hrp and hrp:IsA("BasePart") then return hrp.AssemblyLinearVelocity end
		end
		return Vector3.zero
	end

	local function effectivePingComp()
		local p = getPingSec()
		PE.lastPingMs = math.round(p * 1000)
		if not S.parry.pingComp then return 0 end
		local weight = tonumber(S.parry.pingWeight) or 0.88
		return math.clamp(p * weight, 0, 0.70)
	end
	PE.getPingCompSec = effectivePingComp

	-- Apply MobData at={left, ahead} offset in attacker's local space (-X = Left, -Z = Ahead)
	local function applyGeoOffsetCF(originCF, geo)
		if not originCF or not geo then return originCF end
		local left = tonumber(geo.atLeft) or 0
		local ahead = tonumber(geo.atAhead) or 0
		if left ~= 0 or ahead ~= 0 then
			return originCF * CFrame.new(-left, 0, -ahead)
		end
		return originCF
	end

	local function getMobBodyExtents(handle)
		if typeof(handle) ~= "Instance" then return 0, 0 end
		local bsz = handle:GetAttribute("BodySize")
		local bbo = handle:GetAttribute("BodyOffset")
		if typeof(bsz) == "Vector3" then
			local boZ = (typeof(bbo) == "Vector3") and bbo.Z or 0
			local front = math.max(0, -boZ + bsz.Z * 0.5)
			local back  = math.max(0,  boZ + bsz.Z * 0.5)
			return front, back
		end
		local sz = handle:GetAttribute("Size")
		local bo = handle:GetAttribute("BoxOffset")
		if typeof(sz) == "Vector3" then
			local boZ = (typeof(bo) == "Vector3") and bo.Z or 0
			local front = math.max(0, -boZ + sz.Z * 0.5) * 0.85
			local back  = math.max(0,  boZ + sz.Z * 0.5) * 0.85
			return front, back
		end
		return 0, 0
	end

	local function getLaneBoxBounds(geo, extraPad)
		local rawRng = tonumber(geo.range) or 10
		local rawWid = tonumber(geo.width) or 8
		local off = tonumber(geo.offset) or 0
		local cc = getCombatConsts()
		local userExtra = tonumber(S.parry.extraRange) or 3.5
		-- Matches server HitboxLagPadding (2.0) + player body half-width (~1.5), respecting user extraRange slider
		local effPad = (tonumber(extraPad) or 0) + math.max(userExtra, cc.lagPadding)
		local effRng = rawRng + effPad
		local effWid = math.max(rawWid + effPad, geo.tightMelee and 7.0 or 8.0)
		local zMin, zMax
		if geo.behind == true then
			zMin = -2.5
			zMax = effRng + off
		else
			zMin = -effRng - off
			zMax = (geo.tightMelee and 3.5 or 4.0) - off
		end
		local boxH = tonumber(geo.height) or cc.hitboxHeight
		return effRng, effWid, zMin, zMax, boxH
	end

	local function isPointInThreatGeo(playerPos, originCF, geo, extraPad)
		if not playerPos or not originCF or not geo then return false end
		local pad = (tonumber(extraPad) or 0) + (tonumber(S.parry.extraRange) or 3.5)
		local shape = geo.shape or "cone"
		local rng = (tonumber(geo.range) or 10) + pad
		local off = tonumber(geo.offset) or 0

		local refCF = applyGeoOffsetCF(originCF, geo)
		local localPt = refCF:PointToObjectSpace(playerPos)
		local horizDist = Vector3.new(localPt.X, 0, localPt.Z).Magnitude
		-- Skip strict Y check for airborne slams/leaps/ricochets (e.g. Illfang HelmSplitter/Skyfall at 40-50 studs height) and scale vertical tolerance for huge bosses (hipHeight=12.6)!
		if not geo.ignoreY then
			local baseH = tonumber(geo.height) or getCombatConsts().hitboxHeight
			local halfH = math.max(baseH * 0.5 + 3.5, 16.0)
			if math.abs(localPt.Y) > halfH then return false end
		end

		if shape == "circle" or shape == "sphere" or shape == "aoe" then
			local centerZ = -off
			local d = Vector2.new(localPt.X, localPt.Z - centerZ).Magnitude
			return d <= rng
		elseif shape == "ring" then
			local innerR = math.max((tonumber(geo.innerRadius) or 0) - pad, 0)
			local outerR = (tonumber(geo.outerRadius) or rng) + pad
			return horizDist >= innerR and horizDist <= outerR
		elseif shape == "lane" or shape == "box" then
			local rawRng = tonumber(geo.range) or 10
			local _, effWid, zMin, zMax = getLaneBoxBounds(geo, extraPad)
			-- Close omnidirectional catch inside true strike reach so point-blank Wolf Bites, Boar Gores & fast slashes never return [OUT]!
			if horizDist <= math.min(rawRng + 0.8, 6.5) then
				return true
			end
			return math.abs(localPt.X) <= effWid * 0.5 and localPt.Z >= zMin and localPt.Z <= zMax
		else -- "cone"
			if horizDist > rng then return false end
			if horizDist <= 3.5 then return true end
			local ang = tonumber(geo.angle) or 150
			local halfRad = math.rad(math.clamp(ang, 20, 360) * 0.5)
			local fwd = refCF.LookVector
			local flatFwd = Vector3.new(fwd.X, 0, fwd.Z)
			local toPlayer = refCF:VectorToWorldSpace(Vector3.new(localPt.X, 0, localPt.Z))
			local flatTo = Vector3.new(toPlayer.X, 0, toPlayer.Z)
			if flatFwd.Magnitude < 0.01 or flatTo.Magnitude < 0.01 then return true end
			local dot = math.clamp(flatFwd.Unit:Dot(flatTo.Unit), -1, 1)
			return math.acos(dot) <= halfRad
		end
	end
	PE.isPointInThreatGeo = isPointInThreatGeo

	local function threatInside(item, eta)
		if not S.parry.hitboxCheck then return true end
		local hrp = getHRP()
		if not hrp then return false end
		local curPos = hrp.Position
		local leadT = math.clamp(eta or 0, 0, 0.55)

		local rawCF = item.fixedOriginCF
		local predCF = rawCF
		if not rawCF then
			local acf = getActorCF(item.attacker)
			if not acf then return false end
			rawCF = acf
			predCF = acf
			if S.parry.predictVel then
				local vel = getActorVel(item.attacker)
				local shift = vel * (leadT * 0.70)
				local walkSpd = item.geo and tonumber(item.geo.walkSpeed) or 0
				if walkSpd > 0 and leadT > 0.02 then
					local flatFwd = Vector3.new(acf.LookVector.X, 0, acf.LookVector.Z)
					if flatFwd.Magnitude > 0.05 then
						flatFwd = flatFwd.Unit
						local toMe = Vector3.new(curPos.X - acf.Position.X, 0, curPos.Z - acf.Position.Z)
						local horizToMe = toMe.Magnitude
						local maxLunge = math.max(0, horizToMe - 2.0)
						local walkAdv = math.min(walkSpd * leadT * 0.75, maxLunge)
						local velFwd = shift:Dot(flatFwd)
						if walkAdv > velFwd then
							shift = shift + flatFwd * (walkAdv - velFwd)
						end
					end
				end
				predCF = acf + shift
			end
		end

		if item.geo and item.geo.shape == "ring" and item.ringSpeed and item.ringStartAt then
			local myPos = S.parry.predictVel and (curPos + hrp.AssemblyLinearVelocity * (leadT * 0.65)) or curPos
			local elapsed = math.max((os.clock() + leadT) - item.ringStartAt, 0)
			local rNow = elapsed * item.ringSpeed
			local band = (item.ringBand or 5) * 0.5 + (tonumber(S.parry.extraRange) or 3.5)
			local d = (Vector3.new(myPos.X, 0, myPos.Z) - Vector3.new(predCF.Position.X, 0, predCF.Position.Z)).Magnitude
			return math.abs(d - rNow) <= band
		end

		-- Check BOTH current positions AND velocity-predicted positions so lunging/moving mobs never falsely report [OUT]
		if isPointInThreatGeo(curPos, rawCF, item.geo, 0) then
			return true
		end
		if S.parry.predictVel and leadT > 0.01 then
			local predPos = curPos + hrp.AssemblyLinearVelocity * (leadT * 0.65)
			if isPointInThreatGeo(predPos, predCF, item.geo, 0) then
				return true
			end
		end
		return false
	end

	-- ========================================================================
	-- 2. ANALYTICAL PROJECTILE & SWEPT-CHARGE TTC
	-- ========================================================================
	local function computeProjectileTTC(p0, vp, projRad, m0, vm, playerRad, maxHorizon)
		local r = (p0 - m0)
		local v = (vp - vm)
		local R = (projRad or 1.5) + (playerRad or 2.6)
		local a = v:Dot(v)
		local b = 2 * r:Dot(v)
		local c = r:Dot(r) - R * R
		if c <= 0 then return 0 end
		if a < 1e-4 then return nil end
		local disc = b * b - 4 * a * c
		if disc < 0 then return nil end
		local sq = math.sqrt(disc)
		local t1 = (-b - sq) / (2 * a)
		local t2 = (-b + sq) / (2 * a)
		local t = (t1 >= 0 and t1) or (t2 >= 0 and t2) or nil
		if t and t <= (maxHorizon or 2.5) then
			return t
		end
		return nil
	end
	PE.computeProjectileTTC = computeProjectileTTC

	-- ========================================================================
	-- 3. DEFENSE EXECUTION (Block true / "parry" / false & Dodge)
	-- ========================================================================
	local function notifyAP(kind, attackerName, moveName, etaSec, extra)
		if not S.parry.notifyResponse then return end
		local now = os.clock()
		local msg = string.format("%s: %s (%s)%s",
			kind,
			tostring(attackerName or "Threat"),
			tostring(moveName or "Attack"),
			(type(etaSec) == "number" and etaSec >= 0 and etaSec < 10) and string.format(" · %.2fs", etaSec) or ""
		)
		if extra then msg = msg .. " [" .. tostring(extra) .. "]" end
		if msg == lastNotifyText and (now - lastNotifyAt) < 0.30 then return end
		if (now - lastNotifyAt) < 0.20 then return end
		lastNotifyAt = now
		lastNotifyText = msg
		PE.lastActionText = msg
		PE.hudDirty = true
		notify("Auto Parry", msg, 1.8)
	end

	local function releaseBlock()
		if not blockingActive then return end
		blockingActive = false
		blockSeqToken = blockSeqToken + 1
		LS.playUnblockAnim(getChar())
		local rem = LS.getRemotes()
		local cr = rem and rem.CombatRequest
		if cr and cr:IsA("RemoteEvent") then
			pcall(cr.FireServer, cr, "Block", false)
		end
	end

	local function canParryNow(char, now, item)
		if not S.parry.parryEnabled then return false end
		if char:GetAttribute("Sheathed") == true then return false end
		if typeof(LocalPlayer:GetAttribute("WeaponId")) ~= "string" then return false end
		if item and (item.relentless or item.deathblow) then return true end
		if now < nextParryAt and now >= relentlessUntil then return false end
		return true
	end

	local function canDodgeNow(char, now)
		if not S.parry.dodgeEnabled then return false end
		if now < nextDodgeAt then return false end
		if char:GetAttribute("Flying") == true or LocalPlayer:GetAttribute("Flying") == true then return false end
		return true
	end

	local function computeDodgeDir(char, attacker, fixedOriginCF, preferRadialAway)
		local hrp = getHRP(char)
		if not hrp then return Vector3.new(0, 0, -1) end
		local threatPos = (fixedOriginCF and fixedOriginCF.Position) or (attacker and getActorCF(attacker) and getActorCF(attacker).Position)
		if threatPos then
			local away = Vector3.new(hrp.Position.X - threatPos.X, 0, hrp.Position.Z - threatPos.Z)
			if away.Magnitude > 0.1 then
				if preferRadialAway then
					return away.Unit
				end
				local side = Vector3.new(-away.Z, 0, away.X).Unit
				return (away.Unit * 0.55 + side * 0.83).Unit
			end
		end
		local look = hrp.CFrame.LookVector
		local flat = Vector3.new(-look.Z, 0, look.X)
		return flat.Magnitude > 0.05 and flat.Unit or Vector3.new(1, 0, 0)
	end

	local function executeDefense(item, now)
		local char = getChar()
		local hrp = getHRP(char)
		local hum = getHum(char)
		if not char or not hrp or not hum or hum.Health <= 0 then return false end
		if char:GetAttribute("Ragdolled") == true then return false end
		local srvNow = Workspace:GetServerTimeNow()
		local par = char:GetAttribute("ParalysedUntil")
		local bnd = char:GetAttribute("BoundUntil")
		if (type(par) == "number" and srvNow < par) or (type(bnd) == "number" and srvNow < bnd) then
			return false
		end
		if now < nextDefense then return false end

		local rem = LS.getRemotes()
		local cr = rem and rem.CombatRequest
		if not cr or not cr:IsA("RemoteEvent") then return false end

		local cc = getCombatConsts()
		-- Jump-only expanding shockwave rings (e.g. Asterius Kingquake / KingsWrath): CANNOT be parried or dodged -> MUST JUMP!
		if item.jumpOnly == true then
			if hum:GetState() ~= Enum.HumanoidStateType.Freefall and hum:GetState() ~= Enum.HumanoidStateType.Jumping then
				hum.Jump = true
				pcall(hum.ChangeState, hum, Enum.HumanoidStateType.Jumping)
			end
			PE.defendingUntil = math.max(PE.defendingUntil or 0, now + 0.35)
			PE.pushLog("DEF_DDG", getMobDisplayName(item.attacker), item.source, {
				animId = item.animId,
				hb = item.geoSource,
				dist = item.dist,
				note = "AutoJump",
			})
			notifyAP("Jump", getMobDisplayName(item.attacker), item.source, math.max(0, (item.hitAt or now) - now), "JumpOnly")
			return true
		end

		local isDeathblow = (item.deathblow == true)
		local isUnblockable = (not isDeathblow) and (item.forceDodge == true or item.unblockable == true) and S.parry.dodgeUnblockables
		local action = "Block"

		if isDeathblow then
			action = "Block"
		elseif S.parry.mode == "Dodge Only" or isUnblockable then
			action = "Dodge"
		elseif S.parry.mode == "Parry Only" then
			action = "Block"
		elseif S.parry.mode == "Block Then Dodge" then
			if blockingActive and item.hitAt > blockReleaseAt then
				action = "Dodge"
			else
				action = "Block"
			end
		else -- "Smart (Parry+Dodge)"
			if canParryNow(char, now, item) then
				action = "Block"
			elseif canDodgeNow(char, now) and not (blockingActive and now < blockReleaseAt) then
				action = "Dodge"
			else
				return false
			end
		end

		if action == "Block" and not canParryNow(char, now, item) then
			if char:GetAttribute("Sheathed") == true and S.farm.autoUnsheathe then
				pcall(cr.FireServer, cr, "Sheathe", false)
			end
			if (not isDeathblow) and S.parry.mode ~= "Parry Only" and canDodgeNow(char, now) and not (blockingActive and now < blockReleaseAt) then
				action = "Dodge"
			else
				return false
			end
		end

		if action == "Dodge" and not canDodgeNow(char, now) then
			if not isUnblockable and S.parry.mode ~= "Dodge Only" and canParryNow(char, now, item) then
				action = "Block"
			else
				return false
			end
		end

		if S.parry.faceAttacker and action == "Block" then
			local acf = item.fixedOriginCF or getActorCF(item.attacker)
			if acf then
				local toAtt = Vector3.new(acf.Position.X - hrp.Position.X, 0, acf.Position.Z - hrp.Position.Z)
				if toAtt.Magnitude > 0.2 then
					hrp.CFrame = CFrame.lookAt(hrp.Position, hrp.Position + toAtt.Unit)
				end
			end
		end

		local etaLeft = math.max(0, (item.hitAt or now) - now)
		local attLabel = getMobDisplayName(item.attacker)

		if action == "Dodge" then
			releaseBlock()
			local isCircleAoe = item.geo and (item.geo.shape == "circle" or item.geo.shape == "ring")
			local dDir = computeDodgeDir(char, item.attacker, item.fixedOriginCF, isCircleAoe)
			local ok = pcall(cr.FireServer, cr, "Dodge", dDir)
			if not ok then return false end
			LS.playDodgeAnim(char, dDir, cc.dodgeDuration)
			nextDodgeAt = now + cc.dodgeCooldown
			nextDefense = now + 0.20
			PE.defendingUntil = math.max(PE.defendingUntil or 0, now + cc.dodgeDuration + 0.05)
			lastDefendedAnimId = (item.animId and item.animId ~= "-") and item.animId or nil
			if item.attacker and typeof(item.attacker) == "Instance" then
				lastHandledByAttacker[item.attacker] = now
			end
			PE.totalDodges = PE.totalDodges + 1
			PE.pushLog("DEF_DDG", attLabel, item.source, {
				animId = item.animId,
				hb = item.geoSource,
				dist = item.dist,
				note = isUnblockable and "Unblockable" or "Dodge",
			})
			notifyAP("Dodge", attLabel, item.source, etaLeft, isUnblockable and "Unblockable" or nil)
			return true
		else
			-- Extend existing guard if inside autoParry / relentless chain (unless noAutoParry requires fresh parry)
			if blockingActive and not item.noAutoParry then
				local sameChain = item.attacker and lastParryAttacker == item.attacker and (now - lastParryAt) <= cc.autoParry
				if (sameChain or item.isMulti) and item.hitAt <= (lastParryAt + cc.autoParry + 0.1) then
					blockReleaseAt = math.max(blockReleaseAt, item.hitAt + 0.08)
					PE.defendingUntil = math.max(PE.defendingUntil or 0, blockReleaseAt)
					return true
				end
				-- Different attacker hitting from flank/back while we are already blocking someone in front!
				-- A frontal block CANNOT protect against a backstab -> use 360-degree Dodge i-frames if available!
				local acf2 = item.fixedOriginCF or getActorCF(item.attacker)
				if acf2 and item.attacker ~= lastParryAttacker then
					local toAtt2 = Vector3.new(acf2.Position.X - hrp.Position.X, 0, acf2.Position.Z - hrp.Position.Z)
					local flatLook = Vector3.new(hrp.CFrame.LookVector.X, 0, hrp.CFrame.LookVector.Z)
					if toAtt2.Magnitude > 0.2 and flatLook.Magnitude > 0.1 then
						local dot = flatLook.Unit:Dot(toAtt2.Unit)
						if dot < 0.45 then
							if (not isDeathblow) and canDodgeNow(char, now) then
								releaseBlock()
								local dDir = computeDodgeDir(char, item.attacker, item.fixedOriginCF)
								local okD = pcall(cr.FireServer, cr, "Dodge", dDir)
								if okD then
									LS.playDodgeAnim(char, dDir, cc.dodgeDuration)
									nextDodgeAt = now + cc.dodgeCooldown
									nextDefense = now + 0.14
									PE.defendingUntil = math.max(PE.defendingUntil or 0, now + cc.dodgeDuration + 0.05)
									if typeof(item.attacker) == "Instance" then lastHandledByAttacker[item.attacker] = now end
									PE.totalDodges = PE.totalDodges + 1
									PE.pushLog("DEF_DDG", attLabel, item.source, { animId = item.animId, hb = item.geoSource, dist = item.dist, note = "BackstabDodge" })
									notifyAP("Dodge", attLabel, item.source, etaLeft, "BackstabDodge")
									return true
								end
							else
								-- Dodge on cooldown: snap-face the flanking attacker so our active block covers them
								hrp.CFrame = CFrame.lookAt(hrp.Position, hrp.Position + toAtt2.Unit)
								lastParryAttacker = item.attacker
								blockReleaseAt = math.max(blockReleaseAt, item.hitAt + 0.08)
								PE.defendingUntil = math.max(PE.defendingUntil or 0, blockReleaseAt)
								return true
							end
						end
					end
				end
				if item.hitAt <= blockReleaseAt then
					return true
				end
				-- ONLY release & re-parry strictly AFTER the previous parry's impact has already passed (+40ms safety margin).
				-- Never release BEFORE lastParryHitAt or we drop our own block right into Hit #1 and burn 1.2s parryCooldown!
				if lastParryHitAt > 0 and now >= (lastParryHitAt + 0.04) then
					releaseBlock()
				else
					return false
				end
			elseif blockingActive and item.noAutoParry then
				-- Fresh parry required (e.g. VenomTempest)
				releaseBlock()
			end

			local stunAttr = char:GetAttribute("StunnedUntil")
			local isStunned = type(stunAttr) == "number" and srvNow < stunAttr
			local feinted = (not isStunned) and tryFeintCancelBeforeParry(char, cr, now) or false
			local blockArg = isStunned and "parry" or true
			local ok = pcall(cr.FireServer, cr, "Block", blockArg)
			if not ok then return false end
			LS.playParryAnim(char, isStunned, cc.parryWindow)
			if feinted then
				PE.pushLog("FEINT_PARRY", attLabel, item.source, { note = "Feint->Parry" })
			end

			local holdSec = math.clamp((tonumber(S.parry.holdMs) or 210) / 1000, 0.14, cc.parryWindow + cc.tapBlock)
			local pingPad = math.clamp(getPingSec() * 0.85, 0.08, 0.28)
			blockingActive = true
			lastParryAt = now
			lastParryHitAt = item.hitAt or now
			lastParryAttacker = item.attacker
			lastDefendedAnimId = (item.animId and item.animId ~= "-") and item.animId or nil
			if item.attacker and typeof(item.attacker) == "Instance" then
				lastHandledByAttacker[item.attacker] = now
			end
			blockReleaseAt = math.max(now + holdSec + pingPad * 0.5, (item.hitAt or now) + 0.10 + pingPad)
			PE.defendingUntil = math.max(PE.defendingUntil or 0, blockReleaseAt)
			nextParryAt = (now <= relentlessUntil or item.relentless) and now or (now + (isStunned and cc.stunnedCd or cc.parryCooldown))
			nextDefense = now + 0.12
			blockSeqToken = blockSeqToken + 1
			local myTok = blockSeqToken

			PE.totalBlocks = PE.totalBlocks + 1
			PE.pushLog("DEF_BLK", attLabel, item.source, {
				animId = item.animId,
				hb = item.geoSource,
				dist = item.dist,
				note = item.isMulti and "MultiParry" or (isStunned and "StunParry" or "Parry"),
			})
			notifyAP("Parry", attLabel, item.source, etaLeft)

			task.delay(math.max(blockReleaseAt - now, 0.14), function()
				if isAliveEpoch() and blockSeqToken == myTok then
					releaseBlock()
				end
			end)
			return true
		end
	end

	-- ========================================================================
	-- 4. PRIORITY THREAT QUEUE & INGESTION
	-- ========================================================================
	local function enqueueThreat(spec)
		if not S.parry.enabled or not isAliveEpoch() or not isLocalAlive() then return nil end
		local now = os.clock()
		local hitAt = tonumber(spec.hitAt)
		if not hitAt or hitAt < (now - 0.04) then return nil end

		local hrp = getHRP()
		local originPos = (spec.fixedOriginCF and spec.fixedOriginCF.Position) or (spec.attacker and getActorCF(spec.attacker) and getActorCF(spec.attacker).Position)
		local dist = (hrp and originPos) and (hrp.Position - originPos).Magnitude or 0
		if dist > (tonumber(S.parry.range) or 95) + 45 then return nil end

		-- Deduplicate same attacker + source within 0.08s; also absorb duplicate SERVER_AOE when authoritative MOBDATA/LEAP/RICOCHET arrives
		for i = #queue, 1, -1 do
			local q = queue[i]
			if q.attacker == spec.attacker then
				if q.source == spec.source and math.abs(q.hitAt - hitAt) < 0.08 then
					return q
				end
				if q.geoSource == "SERVER_AOE" and spec.geoSource ~= "SERVER_AOE" and math.abs(q.hitAt - hitAt) <= 0.65 then
					-- Authoritative Telegraph (MOBDATA / MOBDATA_LEAP / MOBDATA_RICOCHET) replaces earlier SERVER_AOE so we never fire DEF_BLK before DEF_DDG!
					if q.fixedOriginCF and not spec.fixedOriginCF then
						spec.fixedOriginCF = q.fixedOriginCF
					end
					table.remove(queue, i)
				end
			end
		end

		nextSeq = nextSeq + 1
		local item = {
			seq           = nextSeq,
			attacker      = spec.attacker,
			source        = spec.source or "Attack",
			animId        = spec.animId or "-",
			geoSource     = spec.geoSource or "DEFAULT",
			geo           = spec.geo or { shape = "cone", range = 10, angle = 150, offset = 0 },
			fixedOriginCF = spec.fixedOriginCF,
			ringSpeed     = spec.ringSpeed,
			ringBand      = spec.ringBand,
			ringStartAt   = spec.ringStartAt,
			hitAt         = hitAt,
			createdAt     = now,
			forceDodge    = spec.forceDodge == true,
			unblockable   = spec.unblockable == true,
			jumpOnly      = spec.jumpOnly == true,
			deathblow     = spec.deathblow == true,
			relentless    = spec.relentless == true,
			noAutoParry   = spec.noAutoParry == true,
			isMulti       = spec.isMulti == true,
			dist          = dist,
			handled       = false,
		}
		table.insert(queue, item)
		if #queue > 64 then
			table.sort(queue, function(a, b) return a.hitAt < b.hitAt end)
			table.remove(queue, #queue)
		end
		return item
	end
	PE.enqueueThreat = enqueueThreat

	function PE.nextIncomingThreatEta()
		local now = os.clock()
		local best = math.huge
		for _, q in ipairs(queue) do
			if not q.handled and q.hitAt >= (now - 0.04) then
				local eta = q.hitAt - now
				if eta < best then best = eta end
			end
		end
		return best
	end

	local function cancelAttackerThreats(attacker, reason, onlyGeoSource)
		if not attacker then return end
		local removed = 0
		for i = #queue, 1, -1 do
			if queue[i].attacker == attacker and (not onlyGeoSource or queue[i].geoSource == onlyGeoSource) then
				table.remove(queue, i)
				removed = removed + 1
			end
		end
		if not onlyGeoSource then
			activeCharges[attacker] = nil
			activeWhirls[attacker] = nil
		end
		if removed > 0 and reason then
			PE.pushLog("SKIP", attacker, reason, { note = "Cancelled (" .. removed .. ")" })
		end
	end

	-- Wire Universal AnimationTrack callback from 03_anim_catalog.lua
	PE.onAnimPlay = function(track, actor)
		if not actorAllowed(actor) then return end
		local resolved = PE.resolveAnimTrack(track, actor)
		if not resolved then return end

		local now = os.clock()
		for idx, eta in ipairs(resolved.hitETAs) do
			enqueueThreat({
				attacker    = actor,
				source      = resolved.animName,
				animId      = resolved.animId,
				geoSource   = resolved.sourceKind,
				geo         = { shape = "cone", range = resolved.range, angle = 150, offset = 0 },
				hitAt       = now + eta,
				unblockable = resolved.unblockable,
				forceDodge  = resolved.unblockable,
				isMulti     = #resolved.hitETAs > 1 or idx > 1,
			})
		end
	end

	-- ========================================================================
	-- 5. LIVE GAME REMOTE THREAT LISTENERS (ALL 18 MOB/BOSS KINDS + FULL PVP + CLASH/PIN)
	-- ========================================================================
	local function handleCombatEvent(evName, ...)
		if not isAliveEpoch() then return end
		local now = os.clock()
		local rem = LS.getRemotes()
		local cr = rem and rem.CombatRequest
		local args = { ... }

		-- A. Auto Clash & Auto Pin (Bosses & PvP — supports both Ring QTE {start,lap,arcs} & Classic Mash Clash!)
		if evName == "ClashStart" then
			local char = getChar()
			local a1, a2 = args[1], args[2]
			local isMe1 = (char and a1 == char) or (a1 == LocalPlayer)
			local isMe2 = (char and a2 == char) or (a2 == LocalPlayer)
			if isMe1 or isMe2 then
				activeClash = true
				PE.activeClash = true
				clashToken = clashToken + 1
				local myToken = clashToken
				if clashConn then
					pcall(clashConn.Disconnect, clashConn)
					clashConn = nil
				end
				local isDeathblow = (args[5] == true)
				if (not isDeathblow) and S.parry.enabled and S.parry.autoClash and cr then
					local ringData = args[6]
					if type(ringData) == "table" and type(ringData.arcs) == "table" and #ringData.arcs > 0 then
						-- Ring QTE Clash: arcs[i] = { passServerTime, halfWindow, width }
						-- Use RenderStepped synced to Workspace:GetServerTimeNow() (same clock as CombatHUD.ringStep)
						-- so narrow 34-degree (+/-28ms) late pips never drift out of window.
						local fromIdx = (isMe1 and type(ringData.from) == "number") and ringData.from or 1
						local queue = {}
						for i = fromIdx, #ringData.arcs do
							local arc = ringData.arcs[i]
							if type(arc) == "table" and type(arc[1]) == "number" then
								queue[#queue + 1] = {
									pass = arc[1],
									half = math.max(tonumber(arc[2]) or 0.03, 0.015),
								}
							end
						end
						local qIdx = 1
						local hud = LS.ccMod("CombatHUD")
						local safetyEnd = os.clock() + math.clamp(tonumber(args[3]) or 5.5, 1.0, 12.0) + 1.0
						clashConn = RunService.RenderStepped:Connect(function()
							if (not isAliveEpoch()) or (not activeClash) or clashToken ~= myToken or os.clock() > safetyEnd or qIdx > #queue then
								if clashConn then
									pcall(clashConn.Disconnect, clashConn)
									clashConn = nil
								end
								return
							end
							if not (S.parry.enabled and S.parry.autoClash) then return end
							local cur = queue[qIdx]
							local nowSrv = Workspace:GetServerTimeNow()
							local lead = math.min(cur.half * 0.35, 0.018)
							if nowSrv >= (cur.pass - lead) then
								local pressT = math.clamp(nowSrv, cur.pass - cur.half * 0.5, cur.pass + cur.half * 0.5)
								if hud and type(hud.clashPress) == "function" then
									pcall(hud.clashPress, pressT)
								end
								pcall(cr.FireServer, cr, "ClashPress", pressT)
								qIdx = qIdx + 1
							end
						end)
						regConn(clashConn)
					elseif type(ringData) == "table" and #ringData > 0 then
						-- Legacy beat array fallback synced on RenderStepped
						local queue = {}
						for _, bTime in ipairs(ringData) do
							if type(bTime) == "number" then
								queue[#queue + 1] = bTime
							end
						end
						local qIdx = 1
						local hud = LS.ccMod("CombatHUD")
						clashConn = RunService.RenderStepped:Connect(function()
							if (not isAliveEpoch()) or (not activeClash) or clashToken ~= myToken or qIdx > #queue then
								if clashConn then
									pcall(clashConn.Disconnect, clashConn)
									clashConn = nil
								end
								return
							end
							if not (S.parry.enabled and S.parry.autoClash) then return end
							local nowSrv = Workspace:GetServerTimeNow()
							if nowSrv >= (queue[qIdx] - 0.015) then
								local pressT = queue[qIdx]
								if hud and type(hud.clashPress) == "function" then
									pcall(hud.clashPress, pressT)
								end
								pcall(cr.FireServer, cr, "ClashPress", pressT)
								qIdx = qIdx + 1
							end
						end)
						regConn(clashConn)
					else
						-- Classic Mash Clash (CombatHUD.ringOn() == false): fire ClashPress every 0.06s until ClashEnd
						local clashDur = math.clamp(tonumber(args[3]) or 4.0, 0.5, 10.0)
						task.spawn(function()
							local endT = os.clock() + clashDur + 0.3
							while isAliveEpoch() and activeClash and clashToken == myToken and S.parry.enabled and S.parry.autoClash and os.clock() < endT do
								pcall(cr.FireServer, cr, "ClashPress")
								task.wait(0.06)
							end
						end)
					end
					PE.pushLog("CLASH", isMe1 and a2 or a1, "ClashStart", { note = (type(ringData) == "table" and type(ringData.arcs) == "table") and ("RingQTE x" .. tostring(#ringData.arcs)) or "MashClash" })
				end
			end
			return
		end
		if evName == "ClashMark" then
			return
		end
		if evName == "ClashEnd" then
			activeClash = false
			PE.activeClash = false
			clashToken = clashToken + 1
			if clashConn then
				pcall(clashConn.Disconnect, clashConn)
				clashConn = nil
			end
			return
		end
		if evName == "PinStart" then
			local char = getChar()
			if char and args[1] == char then
				activePin = true
				if S.parry.enabled and S.parry.autoPin then
					PE.pushLog("PIN", args[2], "PinStart", { note = "AutoPin" })
				end
			end
			return
		end
		if evName == "PinEnd" then
			local char = getChar()
			if char and args[2] == char then activePin = false end
			return
		end

		-- B. Hit Outcomes (Parry cooldown reset, auto-release, auto-counter & auto-learn)
		if evName == "Hit" then
			local info = args[1]
			if type(info) ~= "table" then return end
			local char = getChar()
			if not char or info.target ~= char then return end

			local res = tostring(info.result or "")
			local att = info.attacker
			local attLabel = getMobDisplayName(att)
			local deltaMs = (lastParryAt > 0) and math.round((now - lastParryAt) * 1000) or nil

			if res == "parried" then
				PE.perfectBlocks = PE.perfectBlocks + 1
				nextParryAt = 0
				nextDefense = 0
				local cc = getCombatConsts()
				local rel = type(info.relentless) == "number" and info.relentless or cc.relentless
				if info.relentless then
					relentlessUntil = now + rel
				end
				local hasChain = false
				for _, q in ipairs(queue) do
					if not q.handled and not q.noAutoParry and q.hitAt > now and (q.hitAt - now) <= cc.autoParry then
						hasChain = true; break
					end
				end
				if not hasChain then
					releaseBlock()
				end
				if lastDefendedAnimId then PE.recordOutcome(lastDefendedAnimId, "PARRY", 0) end
				PE.pushLog("PARRY", att, info.skill or "Melee", { deltaMs = deltaMs })

				if (not hasChain) and S.parry.enabled and S.parry.autoCounter and not isFriendlyOrDead(att) and cr then
					local pSec = (PE.lastPingMs or 50) / 1000
					local counterDelay = math.clamp(pSec * 0.65 + 0.06, 0.095, 0.45)
					task.delay(counterDelay, function()
						if (not isAliveEpoch()) or (not S.parry.enabled) or (not S.parry.autoCounter) then return end
						if isFriendlyOrDead(att) then return end
						local ccCfg = LS.shared("CombatConfig")
						local wType = LocalPlayer:GetAttribute("WeaponType") or "OneHandedSword"
						local wId = LocalPlayer:GetAttribute("WeaponId")
						local haste = (ccCfg and type(ccCfg.hasteOf) == "function") and select(2, pcall(ccCfg.hasteOf, LocalPlayer)) or 1
						local shield = (ccCfg and type(ccCfg.shieldOf) == "function") and select(2, pcall(ccCfg.shieldOf, LocalPlayer)) or nil
						local comboTbl = (ccCfg and type(ccCfg.comboFor) == "function") and select(2, pcall(ccCfg.comboFor, wType, wId, haste, shield)) or nil
						local mv1 = type(comboTbl) == "table" and comboTbl[1] or nil
						local moveTotal = ((mv1 and tonumber(mv1.windup)) or 0.37)
							+ ((mv1 and tonumber(mv1.motion)) or 0.14)
							+ ((mv1 and tonumber(mv1.postDelay)) or 0.06)
							+ ((mv1 and tonumber(mv1.endlag)) or 0)
						-- Skip counter if another mob/boss attack lands during our swing, OR if Feint is on cooldown while 2+ enemies surround us!
						local chkNow = os.clock()
						local guardWin = math.max(0.75, moveTotal + 0.28 + effectivePingComp())
						for _, q in ipairs(queue) do
							if not q.handled and q.hitAt > chkNow and (q.hitAt - chkNow) <= guardWin then
								return
							end
						end
						local ch = getChar()
						local hrp = getHRP(ch)
						local acf = getActorCF(att)
						if not (ch and hrp and acf) then return end
						if chkNow < (nextFeintAt.m1 or 0) then
							local nearbyHostiles = 0
							for _, m in ipairs(ClientCtx.getAllMobs(34) or {}) do
								if not isFriendlyOrDead(m) then nearbyHostiles = nearbyHostiles + 1 end
							end
							if nearbyHostiles >= 2 then
								return
							end
						end
						local cbt = ClientCtx.Combat
						local counterDeadline = now + 0.72 -- inside CombatConfig.Counter.window (0.80s)
						if cbt then
							while os.clock() < counterDeadline and os.clock() < (cbt.nextSwingAt or 0) do
								task.wait(0.02)
							end
							if os.clock() < (cbt.nextSwingAt or 0) or os.clock() < (cbt.comboCooldownUntil or 0) then
								return
							end
						end
						if ch:GetAttribute("Blocking") == true or ch:GetAttribute("Ragdolled") == true or ch:GetAttribute("Sheathed") == true then
							return
						end
						local srvNow = Workspace:GetServerTimeNow()
						for _, attrName in ipairs({ "StunnedUntil", "ParalysedUntil", "BoundUntil", "DrinkingUntil" }) do
							local ut = ch:GetAttribute(attrName)
							if type(ut) == "number" and srvNow < ut then return end
						end
						-- Compute real attacker hurtbox reach (prefer BodySize over huge weapon-inclusive Size so we never whiff thin air on bosses)
						local mobReach = 2.5
						local bodySz = typeof(att) == "Instance" and att:GetAttribute("BodySize") or nil
						if typeof(bodySz) == "Vector3" then
							mobReach = math.max(bodySz.X, bodySz.Z) * 0.5 * 0.82
						else
							local ms = LS.ps("MobState")
							if ms and type(ms.boxOf) == "function" then
								local okB, _, sz = pcall(ms.boxOf, att)
								if okB and typeof(sz) == "Vector3" then
									local rawR = math.max(sz.X, sz.Z) * 0.5
									mobReach = (rawR > 5.0) and (rawR * 0.65) or rawR
								end
							end
						end
						local hitRange = (mv1 and type(mv1.hits) == "table" and mv1.hits[1] and tonumber(mv1.hits[1].range)) or 8.0
						local dir = Vector3.new(acf.Position.X - hrp.Position.X, 0, acf.Position.Z - hrp.Position.Z)
						if dir.Magnitude <= 0.1 or dir.Magnitude > (mobReach + hitRange - 0.25) then
							return
						end
						local margin = (cbt and type(cbt.getNetMargin) == "function") and cbt.getNetMargin() or 0.10
						local seq = (cbt and type(cbt.nextAttackSeq) == "function") and cbt.nextAttackSeq() or (9001 + (nextSeq % 900))
						if cbt and type(cbt.notifyExternalSwing) == "function" then
							cbt.notifyExternalSwing(moveTotal + margin, 1)
							cbt.swingsTotal = (cbt.swingsTotal or 0) + 1
						end
						if type(ClientCtx.setFlatFacing) == "function" then
							ClientCtx.setFlatFacing(ch, acf.Position)
						end
						pcall(cr.FireServer, cr, "Attack", "Combo1", dir.Unit, seq)
						LS.playAttackAnim(ch, "Combo1", 1)
					end)
				end
			elseif res == "dodged" then
				if info.perfect then
					PE.perfectDodges = PE.perfectDodges + 1
					PE.pushLog("PERFECT_DODGE", att, info.skill or "Dodge", { deltaMs = deltaMs })
				else
					PE.pushLog("EVADE", att, info.skill or "Dodge", { deltaMs = deltaMs })
				end
				if lastDefendedAnimId then PE.recordOutcome(lastDefendedAnimId, "DODGE", 0) end
			elseif res == "blocked" then
				PE.pushLog("BLOCK", att, info.skill or "Block", { deltaMs = deltaMs })
			elseif res == "hit" then
				PE.totalMisses = PE.totalMisses + 1
				if lastDefendedAnimId then PE.recordOutcome(lastDefendedAnimId, "HIT", -0.04) end
				PE.pushLog("HIT", att, info.skill or "Hit", { deltaMs = deltaMs, note = info.guardBreak and "GuardBreak" or nil })
			end
			return
		end

		if not S.parry.enabled or not isLocalAlive() then return end

		if evName == "NPCFeint" or evName == "Feint" or evName == "Cancel" then
			local actor = resolveMobHandle(args[1]) or args[1]
			if S.parry.skipFeints then
				cancelAttackerThreats(actor, evName)
			end
			return
		end

		if evName == "Stagger" or evName == "Break" or evName == "Shatter" then
			local actor = resolveMobHandle(args[1]) or args[1]
			cancelAttackerThreats(actor, evName)
			return
		end

		-- C. Mob, Boss & Dummy Telegraph: ("Telegraph", mobHandle, windupSec, tellStr, extraHoldSec, attackIdOrAimVec)
		if evName == "Telegraph" then
			local rawMob, windup, tellArg, extraHold, attackIdOrAim = args[1], args[2], args[3], args[4], args[5]
			local handle = resolveMobHandle(rawMob) or rawMob
			if not actorAllowed(handle) or type(windup) ~= "number" then return end

			local attackId  = (type(attackIdOrAim) == "string" and attackIdOrAim ~= "") and attackIdOrAim or nil
			local tellStr   = (type(tellArg) == "string" and tellArg ~= "") and tellArg or nil
			local mobId     = handle:GetAttribute("MobId")
			local atkMap    = type(mobId) == "string" and PE.mobAttackDb[mobId] or nil
			local atk       = (atkMap and attackId) and atkMap[attackId] or nil
			local moveLabel = attackId or (typeof(attackIdOrAim) == "Vector3" and "DummyStrike") or "MobAttack"

			-- Skip feints and non-damaging roars/summons (call, stalks, damage=0)
			if S.parry.skipFeints and atk and atk.feint then
				PE.pushLog("SKIP", handle, moveLabel, { note = "Feint" })
				return
			end
			if S.parry.skipZeroDamage and atk and atk.nonDamaging then
				PE.pushLog("SKIP", handle, moveLabel, { note = "ZeroDmg" })
				return
			end

			local totalWindup = windup + (type(extraHold) == "number" and extraHold or 0)
			if typeof(handle) == "Instance" then
				lastTelegraphByAttacker[handle] = now + totalWindup
			end

			-- Note: Boss Deathblows (tell == "deathblow") cannot be dodged/blocked and MUST be parried.
			local isUnblockable = (atk and atk.unblockable)
				or (tellStr == "unblockable")
				or (attackId == "unblockable")
			local scale = tonumber(handle:GetAttribute("Scale")) or 1
			-- MobData already authors range/width at the mob's default scale (e.g. RazorbackBoar scale=2, Illfang scale=3);
			-- only scale proportionally if runtime Scale differs from defScale, and add physical snout/body protrusion (frontExt)!
			local defScale = (atk and tonumber(atk.defScale) and atk.defScale > 0) and atk.defScale or 1
			local relScale = scale / defScale
			local frontExt, backExt = getMobBodyExtents(handle)
			local atLeft  = (atk and atk.atLeft or 0) * relScale
			local atAhead = (atk and atk.atAhead or 0) * relScale
			local isRelentless = atk and atk.relentless or false
			local noAutoP = atk and atk.noAutoParry or false

			-- 1. Tempest multi-step boss choreography (VenomTempest / SwordTempest)
			if atk and atk.kind == "tempest" and type(atk.tempest) == "table" then
				local tp = atk.tempest
				if type(tp.crash) == "table" and type(tp.crash.at) == "number" then
					enqueueThreat({
						attacker    = handle,
						source      = moveLabel .. ":Crash",
						geoSource   = "BOSS_TEMPEST",
						geo         = { shape = "circle", range = (tonumber(tp.crash.radius) or 16) * relScale, offset = 0 },
						hitAt       = now + tp.crash.at,
						relentless  = true,
						noAutoParry = noAutoP,
					})
				end
				for sIdx, step in ipairs(tp.steps or {}) do
					local baseAt = tonumber(step.at) or 0
					for bIdx, bl in ipairs(step.blows or {}) do
						local tOff = tonumber(bl.t) or 0.2
						local stepGeo = bl.land
							and { shape = "circle", range = (step.leap and tonumber(step.leap.radius) or 16) * relScale, offset = 0 }
							or  { shape = "lane", range = (atk.range or 24) * relScale + frontExt, width = (atk.width or 28) * relScale, offset = 0 }
						enqueueThreat({
							attacker    = handle,
							source      = moveLabel .. "#" .. sIdx,
							geoSource   = "BOSS_TEMPEST",
							geo         = stepGeo,
							hitAt       = now + baseAt + tOff,
							relentless  = true,
							noAutoParry = noAutoP,
							isMulti     = true,
						})
					end
				end
				return
			end

			-- 2. Continuous Charge / LogRoll (register for real-time swept-capsule TTC from snout frontExt!)
			if atk and (atk.kind == "charge" or atk.kind == "logroll") then
				local dur = (atk.duration and atk.duration > 0) and atk.duration or (atk.roll and atk.roll.time) or 0.8
				local spd = (atk.speed and atk.speed > 0) and atk.speed or 42
				local wid = (atk.width or 7) * relScale
				activeCharges[handle] = {
					handle      = handle,
					source      = moveLabel,
					width       = wid,
					speed       = spd,
					frontExt    = frontExt,
					startsAt    = now + totalWindup,
					endsAt      = now + totalWindup + dur + 0.15,
					unblockable = isUnblockable,
					hitFired    = false,
				}
				-- Immediate point-blank impact check accounts for mob snout/body protrusion (frontExt)!
				local acfNow = getActorCF(handle)
				local myHrp = getHRP()
				local pbReach = 5.5 + frontExt
				if acfNow and myHrp and (acfNow.Position - myHrp.Position).Magnitude <= pbReach then
					enqueueThreat({
						attacker    = handle,
						source      = moveLabel,
						geoSource   = "MOBDATA_CHARGE",
						geo         = { shape = "lane", range = pbReach, width = wid, offset = 0 },
						hitAt       = now + math.max(0.05, totalWindup - 0.10),
						forceDodge  = isUnblockable,
						unblockable = isUnblockable,
					})
				end
				-- Charge with finisher swing (e.g. Illfang Phase 2 LungeThrust: swing={top=14, range=34, width=60})
				if type(atk.swing) == "table" then
					enqueueThreat({
						attacker    = handle,
						source      = moveLabel .. ":Swing",
						geoSource   = "MOBDATA_CHARGE_SWING",
						geo         = { shape = "lane", range = (tonumber(atk.swing.range) or 34) * relScale + frontExt, width = (tonumber(atk.swing.width) or 60) * relScale, offset = 0, ignoreY = true },
						hitAt       = now + totalWindup + dur,
						forceDodge  = isUnblockable,
						unblockable = isUnblockable,
					})
				end
				return
			end

			-- 3. Whirl / VineSpin continuous multi-parry aura
			if atk and (atk.kind == "whirl" or atk.kind == "vinespin") then
				local rad = (atk.whirl and atk.whirl.radius) or (atk.vines and atk.vines.ahead) or 16
				local again = (atk.whirl and atk.whirl.again) or (atk.vines and atk.vines.again) or 0.55
				local dur = (atk.whirl and atk.whirl.time) or (atk.vines and atk.vines.spin) or 7.0
				activeWhirls[handle] = {
					handle     = handle,
					source     = moveLabel,
					radius     = rad * relScale,
					again      = again,
					nextTickAt = now + totalWindup,
					endsAt     = now + totalWindup + dur,
				}
				enqueueThreat({
					attacker   = handle,
					source     = moveLabel,
					geoSource  = "BOSS_WHIRL",
					geo        = { shape = "circle", range = rad * relScale, offset = 0 },
					hitAt      = now + totalWindup,
					relentless = true,
					isMulti    = true,
				})
				return
			end

			-- 4. Leap (telegraph + airborne duration + offset landing radius; ignoreY because boss leaps 18+ studs high!)
			if atk and atk.kind == "leap" then
				local dur = (atk.duration and atk.duration > 0) and atk.duration or 0.6
				enqueueThreat({
					attacker    = handle,
					source      = moveLabel,
					geoSource   = "MOBDATA_LEAP",
					geo         = { shape = "circle", range = (atk.radius or atk.range or 14) * relScale, atLeft = atLeft, atAhead = atAhead, offset = 0, ignoreY = true },
					hitAt       = now + totalWindup + dur,
					forceDodge  = isUnblockable,
					unblockable = isUnblockable,
				})
				return
			end

			-- 4B. Ricochet aerial slam (e.g. Illfang Phase 2 HelmSplitter & Skyfall Deathblow)
			if atk and atk.kind == "ricochet" then
				local firstT = tonumber(atk.first) or 0
				local perchT = tonumber(atk.perch) or 0
				local diveT  = (atk.diveTime and atk.diveTime > 0) and atk.diveTime or 0.5
				local kicksN = (type(atk.kicks) == "table" and tonumber(atk.kicks[1])) or 1
				local hopT   = (atk.hop and atk.hop > 0 and kicksN > 1) and (atk.hop * (kicksN - 1)) or 0
				local wdT    = (type(atk.withdraw) == "table") and ((tonumber(atk.withdraw.spring) or 0) + (tonumber(atk.withdraw.flight) or 0) + (tonumber(atk.withdraw.skidTime) or 0)) or 0
				local airTime = wdT + firstT + hopT + perchT + diveT
				local isDeathblow = (atk.deathblow ~= nil) or (tellStr == "deathblow")
				local rad = math.max((atk.radius or 20) * scale, 22)
				enqueueThreat({
					attacker    = handle,
					source      = moveLabel,
					geoSource   = "MOBDATA_RICOCHET",
					geo         = { shape = "circle", range = atk.atTarget and math.max(rad, 55) or rad, offset = 0, ignoreY = true },
					hitAt       = now + totalWindup + airTime,
					forceDodge  = (not isDeathblow) and isUnblockable,
					unblockable = (not isDeathblow) and isUnblockable,
					deathblow   = isDeathblow,
					relentless  = isDeathblow or isRelentless,
				})
				return
			end

			-- 5. Volley (ElderTreant RootSpikes, etc.)
			if atk and atk.kind == "volley" and type(atk.blows) == "table" then
				for bIdx, b in ipairs(atk.blows) do
					local tOff = tonumber(b.t) or ((bIdx - 1) * 0.08)
					local ahead = (tonumber(b.ahead) or 18) * scale
					local r = (tonumber(b.r) or 5) * scale
					enqueueThreat({
						attacker    = handle,
						source      = moveLabel .. "#" .. bIdx,
						geoSource   = "MOBDATA_VOLLEY",
						geo         = { shape = "circle", range = r, atAhead = ahead, offset = 0 },
						hitAt       = now + totalWindup + tOff,
						forceDodge  = isUnblockable or true,
						unblockable = true,
						isMulti     = bIdx > 1,
					})
				end
				return
			end

			-- 5B. Jump-only expanding shockwave rings (e.g. Asterius Kingquake x3 & KingsWrath x8)
			if atk and (atk.kind == "quake" or atk.jumpOnly) and type(atk.rings) == "table" then
				local rSpeed = tonumber(atk.rings.speed) or 38
				local rBand  = tonumber(atk.rings.band) or 3.5
				local rReach = tonumber(atk.rings.reach) or 200
				local rCount = math.clamp(tonumber(atk.hits) or 1, 1, 10)
				local rIntv  = (atk.interval and atk.interval > 0) and atk.interval or 0.90
				local acfQ   = getActorCF(handle)
				local myHrpQ = getHRP()
				if acfQ and myHrpQ then
					local origin = acfQ.Position
					local dNow = (Vector3.new(myHrpQ.Position.X, 0, myHrpQ.Position.Z) - Vector3.new(origin.X, 0, origin.Z)).Magnitude
					if dNow <= rReach then
						for rIdx = 1, rCount do
							local startAt = now + totalWindup + (rIdx - 1) * rIntv
							enqueueThreat({
								attacker      = handle,
								source        = moveLabel .. "#" .. rIdx,
								geoSource     = "QUAKE_RING",
								fixedOriginCF = CFrame.new(origin),
								geo           = { shape = "ring", range = rReach, ignoreY = true },
								ringSpeed     = rSpeed,
								ringBand      = rBand,
								ringStartAt   = startAt,
								hitAt         = startAt + math.max(dNow / rSpeed, 0.03),
								jumpOnly      = true,
								forceDodge    = true,
								unblockable   = true,
								isMulti       = rIdx > 1,
							})
						end
					end
				end
				return
			end

			-- 6. HammerThrow / Throw / Growth / Snore / Ensnare / AoE / Melee (with exact frontExt snout protrusion & atLeft/atAhead!)
			local geo
			if atk then
				if atk.kind == "aoe" or atk.kind == "snore" or atk.kind == "ensnare" then
					local r = (atk.snore and atk.snore.radius) or atk.radius or atk.range or 14
					geo = { shape = "circle", range = r * relScale, atLeft = atLeft, atAhead = atAhead, offset = 0, ignoreY = true }
				elseif atk.kind == "hammerThrow" or atk.kind == "throw" or atk.kind == "growth" then
					geo = { shape = "lane", range = (atk.range or 30) * relScale + frontExt, width = (atk.width or 9) * relScale, atLeft = atLeft, atAhead = atAhead, offset = 0 }
				else
					local bodyExt = (atk.behind == true) and backExt or frontExt
					geo = {
						shape      = "lane",
						range      = (atk.range or 10) * relScale + bodyExt,
						width      = (atk.width or 9) * relScale,
						atLeft     = atLeft,
						atAhead    = atAhead,
						offset     = 0,
						tightMelee = true,
						behind     = atk.behind == true,
						walkSpeed  = tonumber(atk.walk) or 0,
						height     = (atk.top and atk.top > 0) and (atk.top * relScale) or nil,
					}
				end
			else
				geo = { shape = "cone", range = 12 * scale + frontExt, angle = 155, offset = 0 }
			end

			local clipMap = type(mobId) == "string" and PE.mobClipDb[mobId] or nil
			local clipName = atk and (atk.clipAs or atk.id) or attackId
			local clip = (clipMap and type(clipName) == "string") and clipMap[clipName] or nil

			if clip and type(clip.impact) == "table" and #clip.impact > 1 then
				local firstImp = tonumber(clip.impact[1]) or (clip.windup > 0 and clip.windup or totalWindup)
				for hIdx, impT in ipairs(clip.impact) do
					local delta = math.max((tonumber(impT) or firstImp) - firstImp, 0)
					enqueueThreat({
						attacker    = handle,
						source      = moveLabel .. "#" .. hIdx,
						geoSource   = "MOBCLIP_MULTI",
						geo         = geo,
						hitAt       = now + totalWindup + delta,
						forceDodge  = isUnblockable,
						unblockable = isUnblockable,
						relentless  = isRelentless,
						noAutoParry = noAutoP,
						isMulti     = hIdx > 1,
					})
				end
			elseif atk and atk.hits > 1 then
				local intv = atk.interval or 0.30
				for hIdx = 1, math.min(atk.hits, 8) do
					enqueueThreat({
						attacker    = handle,
						source      = moveLabel .. "#" .. hIdx,
						geoSource   = "MOBDATA_MULTI",
						geo         = geo,
						hitAt       = now + totalWindup + (hIdx - 1) * intv,
						forceDodge  = isUnblockable,
						unblockable = isUnblockable,
						relentless  = isRelentless,
						noAutoParry = noAutoP,
						isMulti     = hIdx > 1,
					})
				end
			else
				local isDeathblowMelee = (atk and atk.deathblow ~= nil) or (tellStr == "deathblow")
				enqueueThreat({
					attacker    = handle,
					source      = moveLabel,
					geoSource   = atk and "MOBDATA" or "TELEGRAPH_GENERIC",
					geo         = geo,
					hitAt       = now + totalWindup,
					forceDodge  = (not isDeathblowMelee) and isUnblockable,
					unblockable = (not isDeathblowMelee) and isUnblockable,
					deathblow   = isDeathblowMelee,
					relentless  = isDeathblowMelee or isRelentless,
					noAutoParry = noAutoP,
				})
			end
			return
		end

		if evName == "NPCCharge" then
			local handle = resolveMobHandle(args[1]) or args[1]
			local dur = tonumber(args[2]) or 0.8
			if not actorAllowed(handle) then return end
			local existing = activeCharges[handle]
			if existing then
				existing.startsAt = now
				existing.endsAt = now + dur + 0.1
			else
				local fExt = getMobBodyExtents(handle)
				activeCharges[handle] = {
					handle = handle, source = "Charge", width = 8, speed = 42, frontExt = fExt,
					startsAt = now, endsAt = now + dur + 0.1, unblockable = false, hitFired = false,
				}
			end
			return
		end

		if evName == "WhirlpoolEnd" then
			local handle = resolveMobHandle(args[1]) or args[1]
			if handle then activeWhirls[handle] = nil end
			return
		end

		if evName == "NPCSwing" or evName == "LungeDash" then
			local handle = resolveMobHandle(args[1]) or args[1]
			if not actorAllowed(handle) then return end
			if typeof(handle) == "Instance" then
				local lastH = lastHandledByAttacker[handle]
				if lastH and (now - lastH) < 0.85 then return end
				local lastT = lastTelegraphByAttacker[handle]
				if lastT and math.abs(now - lastT) < 0.55 then return end
			end
			for _, q in ipairs(queue) do
				if q.attacker == handle and (q.hitAt - now) < 0.45 then return end
			end
			enqueueThreat({
				attacker  = handle,
				source    = evName,
				geoSource = "REACTIVE_SWING",
				geo       = { shape = "cone", range = 11, angle = 155, offset = 0 },
				hitAt     = now + 0.06,
			})
			return
		end

		if evName == "AoE" and S.parry.parryAoE then
			local pos, radius, duration, tell, srcMob, _, _, aoeAtkId = args[1], args[2], args[3], args[4], args[5], args[6], args[7], args[8]
			if typeof(pos) == "Vector3" and type(radius) == "number" and type(duration) == "number" then
				local resolvedSrc = resolveMobHandle(srcMob) or srcMob or "AoE"
				local isRedColor = (typeof(tell) == "Color3" and tell.R >= 0.85 and tell.G <= 0.35 and tell.B <= 0.35)
				local isUnblock = (tell == "unblockable") or isRedColor
				local isDeathblow = (tell == "deathblow")
				-- Cross-check MobData on resolvedSrc by attackId or unique radius (catches Asterius StormCall 10.5, Nato NumbingImpact 16, Baran NumbingDetonation 22!)
				if (not isUnblock) and typeof(resolvedSrc) == "Instance" then
					local mId = resolvedSrc:GetAttribute("MobId")
					local atkMap = type(mId) == "string" and PE.mobAttackDb[mId] or nil
					if type(atkMap) == "table" then
						local directAtk = (type(aoeAtkId) == "string") and atkMap[aoeAtkId] or nil
						if directAtk and (directAtk.unblockable or directAtk.tell == "unblockable") then
							isUnblock = true
						else
							local sc = tonumber(resolvedSrc:GetAttribute("Scale")) or 1
							for _, a in pairs(atkMap) do
								if a.unblockable or a.tell == "unblockable" then
									local ar = (type(a.storm) == "table" and tonumber(a.storm.radius)) or tonumber(a.radius)
									if ar and (math.abs(radius - ar) <= 1.2 or math.abs(radius - (ar * sc)) <= 1.5) then
										isUnblock = true
										break
									end
								end
							end
						end
					end
				end
				local aoeHitAt = now + math.max(duration, 0.05)
				-- Deduplicate/refine existing Telegraph or Ricochet threat from the same mob (prevents Stomp/MawSlam/Erupt/Skyfall double-fire)
				for _, q in ipairs(queue) do
					if not q.handled and q.attacker == resolvedSrc and (q.geoSource == "MOBDATA_RICOCHET" or math.abs(q.hitAt - aoeHitAt) <= 0.65) then
						q.fixedOriginCF = CFrame.new(pos)
						q.geo = { shape = "circle", range = radius, offset = 0, ignoreY = true }
						q.hitAt = aoeHitAt
						if isDeathblow then
							q.deathblow = true
							q.relentless = true
							q.forceDodge = false
							q.unblockable = false
						elseif isUnblock then
							q.forceDodge = true
							q.unblockable = true
						end
						return
					end
				end
				enqueueThreat({
					attacker      = resolvedSrc,
					source        = "AoE Zone",
					geoSource     = "SERVER_AOE",
					fixedOriginCF = CFrame.new(pos),
					geo           = { shape = "circle", range = radius, offset = 0, ignoreY = true },
					hitAt         = aoeHitAt,
					forceDodge    = (not isDeathblow) and isUnblock,
					unblockable   = (not isDeathblow) and isUnblock,
					deathblow     = isDeathblow,
					relentless    = isDeathblow,
				})
			end
			return
		end

		if evName == "QuakeRing" and S.parry.parryAoE then
			local srcMob, pos, speed, band, maxReach = args[1], args[2], args[3], args[4], args[5]
			if typeof(pos) == "Vector3" and type(speed) == "number" and speed > 1 then
				local hrp = getHRP()
				if hrp then
					local d = (Vector3.new(hrp.Position.X, 0, hrp.Position.Z) - Vector3.new(pos.X, 0, pos.Z)).Magnitude
					if d <= (tonumber(maxReach) or 200) then
						enqueueThreat({
							attacker      = srcMob or "Quake",
							source        = "QuakeRing",
							geoSource     = "QUAKE_RING",
							fixedOriginCF = CFrame.new(pos),
							geo           = { shape = "ring", range = maxReach or 200, ignoreY = true },
							ringSpeed     = speed,
							ringBand      = tonumber(band) or 5,
							ringStartAt   = now,
							hitAt         = now + math.max(d / speed, 0.03),
							jumpOnly      = true,
							forceDodge    = true,
							unblockable   = true,
						})
					end
				end
			end
			return
		end

		-- D. Player PvP Special Events (HammerThrow, HammerSplash, DragonLeap, Trait Hammer, Afterimage, SkillMotion, Action)
		if evName == "HammerThrow" or evName == "NPCHammerThrow" then
			-- Verified CombatClient L5466: (model, fromPos, toPos, flight, ripAt, catchAt, blast, sentAt)
			local actor, fromPos, toPos, flight, _, _, blast, sentAt = args[1], args[2], args[3], args[4], args[5], args[6], args[7], args[8]
			if actorAllowed(actor) and typeof(fromPos) == "Vector3" and typeof(toPos) == "Vector3" then
				local delta = toPos - fromPos
				local dist = delta.Magnitude
				local elapsed = (typeof(sentAt) == "number") and math.max(Workspace:GetServerTimeNow() - sentAt, 0) or 0
				local flightSec = tonumber(flight)
				local remFlight = (flightSec and flightSec > 0.05) and math.max(flightSec - elapsed, 0.05) or nil
				local spd = remFlight and (dist / remFlight) or ((evName == "NPCHammerThrow") and 170 or 120)
				if dist > 1 then
					local flyDur = remFlight or (dist / spd)
					activeProjectiles["ham_" .. tostring(nextSeq + 1)] = {
						shooter = actor, weaponId = "HammerThrow", origin = fromPos,
						vel = delta.Unit * spd, gravity = 0, bornAt = now,
						expiresAt = now + flyDur + 0.45,
						unblockable = (evName == "NPCHammerThrow"),
					}
					local blastRad = tonumber(blast)
					if blastRad and blastRad > 0 and S.parry.parryAoE then
						enqueueThreat({
							attacker      = actor,
							source        = "HammerThrow:Blast",
							geoSource     = "PVP_SPLASH",
							fixedOriginCF = CFrame.new(toPos),
							geo           = { shape = "circle", range = blastRad, offset = 0 },
							hitAt         = now + flyDur,
							forceDodge    = (evName == "NPCHammerThrow"),
							unblockable   = (evName == "NPCHammerThrow"),
						})
					end
				end
			end
			return
		end

		if evName == "HammerSplash" and S.parry.parryAoE then
			-- Verified LeapClient.splashEvent(actor, pos, radius)
			local actor, pos, radius
			if typeof(args[1]) == "Vector3" then
				actor, pos, radius = "HammerSplash", args[1], args[2]
			else
				actor, pos, radius = args[1], args[2], args[3]
			end
			if typeof(pos) == "Vector3" and (type(actor) == "string" or actorAllowed(actor)) then
				enqueueThreat({
					attacker      = actor,
					source        = "HammerSplash",
					geoSource     = "PVP_SPLASH",
					fixedOriginCF = CFrame.new(pos),
					geo           = { shape = "circle", range = tonumber(radius) or 6, offset = 0 },
					hitAt         = now + 0.10,
				})
			end
			return
		end

		if evName == "DragonLeap" and S.parry.parryAoE then
			-- Verified LeapClient.event(actor, pos, radius, charge)
			local actor, pos, radius = args[1], args[2], args[3]
			if actorAllowed(actor) and typeof(pos) == "Vector3" then
				local cc = LS.shared("CombatConfig")
				local defRad = (cc and type(cc.DragonLeap) == "table" and tonumber(cc.DragonLeap.radius)) or 10
				enqueueThreat({
					attacker      = actor,
					source        = "DragonLeap",
					geoSource     = "PVP_LEAP",
					fixedOriginCF = CFrame.new(pos),
					geo           = { shape = "circle", range = tonumber(radius) or defRad, offset = 0 },
					hitAt         = now + 0.08,
				})
			end
			return
		end

		if evName == "Hammer" then
			-- Verified TraitClient L1077: Blacksmith HammerFollowup(actor, target, delay)
			local actor, target, delaySec = args[1], args[2], args[3]
			if actorAllowed(actor) and target == getChar() then
				local ts = LS.shared("TraitSkills")
				local defDelay = (ts and type(ts.HammerFollowup) == "table" and tonumber(ts.HammerFollowup.delay)) or 0.26
				enqueueThreat({
					attacker  = actor,
					source    = "Trait:HammerFollowup",
					geoSource = "PVP_TRAIT_HAMMER",
					geo       = { shape = "circle", range = 14, offset = 0 },
					hitAt     = now + (tonumber(delaySec) or defDelay),
				})
			end
			return
		end

		if evName == "Afterimage" then
			-- Verified StatSkillClient L4225: Agility 75+ Afterimage(actor, cframe)
			local actor, cf = args[1], args[2]
			if actorAllowed(actor) and typeof(cf) == "CFrame" then
				local ss = LS.shared("StatSkills")
				local strikeAfter = (ss and type(ss.Afterimage) == "table" and tonumber(ss.Afterimage.strikeAfter)) or 1.0
				enqueueThreat({
					attacker      = actor,
					source        = "Stat:Afterimage",
					geoSource     = "PVP_AFTERIMAGE",
					fixedOriginCF = cf,
					geo           = { shape = "lane", range = 10, width = 8, offset = 0 },
					hitAt         = now + strikeAfter,
				})
			end
			return
		end

		if evName == "AfterimageGone" then
			local actor = args[1]
			if actor then cancelAttackerThreats(actor, "AfterimageGone", "PVP_AFTERIMAGE") end
			return
		end

		if evName == "ParryStop" or evName == "Shatter" then
			local actor = args[1]
			if actor then cancelAttackerThreats(actor, evName) end
			return
		end

		-- Helper to build accurate PvP skill hitbox (Leap 360°, Maelstrom Spin 360°, Dash reach, Area circle, Lane)
		local function buildSkillGeo(sk, h, charge)
			if sk.leapCfg then
				local rMin = tonumber(sk.leapCfg.radius) or 10
				local rMax = tonumber(sk.leapCfg.radiusMax) or rMin
				local c = math.clamp(tonumber(charge) or 0, 0, 1)
				return { shape = "circle", range = rMin + c * (rMax - rMin), offset = 0 }
			elseif sk.spin then
				return { shape = "circle", range = math.max(h.range or 8, (h.width or 16) * 0.5), offset = 0 }
			elseif h.area then
				return { shape = "circle", range = h.area, atAhead = math.max((h.range or 8) - h.area, 0), offset = 0 }
			else
				local rng = h.range or sk.range or 8
				if (sk.dashReach or 0) > 0 then
					rng = rng + math.min(sk.dashReach * 0.65, 22)
				end
				return { shape = "lane", range = rng, width = h.width or sk.width or 8, offset = 0 }
			end
		end

		-- Exact zero-latency Player SkillMotion (replaces windup estimate, feint-proof!)
		-- Verified CombatClient L4608: (actor, skillId, charge)
		if evName == "SkillMotion" then
			local rawActor, skillId, charge = args[1], args[2], args[3]
			if not actorAllowed(rawActor) or type(skillId) ~= "string" then return end
			cancelAttackerThreats(rawActor, nil, "SKILL_WINDUP")
			local sk = PE.skillById[skillId]
			if sk then
				local hitsToUse = sk.hits
				if sk.leapCfg and typeof(charge) == "number" and type(sk.raw) == "table" then
					local cc = LS.shared("CombatConfig")
					if cc and type(cc.leapFor) == "function" then
						local okL, scaled = pcall(cc.leapFor, table.clone(sk.raw), charge)
						if okL and type(scaled) == "table" and type(scaled.hits) == "table" and #scaled.hits > 0 then
							hitsToUse = scaled.hits
						end
					end
				end
				for idx, h in ipairs(hitsToUse) do
					enqueueThreat({
						attacker    = rawActor,
						source      = sk.name,
						geoSource   = "PVP_SKILLMOTION",
						geo         = buildSkillGeo(sk, h, charge),
						hitAt       = now + (tonumber(h.at) or 0.08),
						forceDodge  = sk.unblockable,
						unblockable = sk.unblockable,
						isMulti     = idx > 1,
					})
				end
			end
			return
		end

		-- Full PvP Player & Bot Actions ("Action", actor, subKind, moveKey, weaponType, speedTag)
		-- Verified against CombatClient L4535: local v1, text_7, text_8, v2, v3 = ... (text_8=moveKey, v2=weaponType)
		if evName == "Action" then
			local rawActor, subKind, moveKey, weaponType, speedTag = args[1], args[2], args[3], args[4], args[5]
			if not actorAllowed(rawActor) then return end
			local cc = LS.shared("CombatConfig")
			local po = LS.shared("PlayerOf")
			local hs = LS.shared("HolySword")
			local actorModel = resolveMobModel(rawActor) or rawActor
			local pl = po and type(po.character) == "function" and po.character(actorModel) or Players:GetPlayerFromCharacter(actorModel)
			local wpId = pl and pl:GetAttribute("WeaponId") or nil
			local haste = (cc and type(cc.hasteOf) == "function") and cc.hasteOf(pl) or nil
			local shield = (cc and type(cc.shieldOf) == "function") and cc.shieldOf(pl) or false
			local holy = (hs and type(hs.active) == "function") and hs.active(pl) or false

			if subKind == "Skill" and type(moveKey) == "string" then
				local sk = PE.skillById[moveKey]
				if sk then
					for idx, h in ipairs(sk.hits) do
						enqueueThreat({
							attacker    = rawActor,
							source      = sk.name,
							geoSource   = "SKILL_WINDUP",
							geo         = buildSkillGeo(sk, h, 0),
							hitAt       = now + sk.windup + (h.at or 0.1),
							forceDodge  = sk.unblockable,
							unblockable = sk.unblockable,
							isMulti     = idx > 1,
						})
					end
				end
			elseif subKind == "Combo" and cc then
				local okC, comboTbl = pcall(function()
					if type(speedTag) == "string" and not pl and type(cc.comboTimedAs) == "function" then
						return cc.comboTimedAs(weaponType, speedTag)
					elseif type(cc.comboFor) == "function" then
						return cc.comboFor(weaponType, wpId, haste, shield)
					end
					return cc.Combos and cc.Combos[weaponType]
				end)
				local mv = okC and type(comboTbl) == "table" and comboTbl[moveKey] or nil
				if type(mv) == "table" then
					local wu = tonumber(mv.windup) or 0.35
					for idx, h in ipairs(mv.hits or { { at = 0.05, range = 8.5, width = 8.5 } }) do
						enqueueThreat({
							attacker  = rawActor,
							source    = tostring(weaponType) .. ":C" .. tostring(moveKey),
							geoSource = "PVP_COMBO",
							geo       = { shape = "lane", range = tonumber(h.range) or 8.5, width = tonumber(h.width) or 8.5, offset = 0 },
							hitAt     = now + wu + (tonumber(h.at) or 0.05),
							isMulti   = idx > 1,
						})
					end
				end
			elseif subKind == "Move" and cc then
				local okM, moveTbl = pcall(function()
					if type(cc.movesFor) == "function" then
						return cc.movesFor(weaponType, wpId, holy, shield)
					end
					return cc.Moves and cc.Moves[weaponType]
				end)
				local mv = okM and type(moveTbl) == "table" and moveTbl[moveKey] or nil
				if type(mv) == "table" then
					local wu = tonumber(mv.windup) or 0.35
					local isCharged = (type(cc.isCharged) == "function" and cc.isCharged(moveKey)) or moveKey == "Charged" or moveKey == "ChargedAlt"
					for idx, h in ipairs(mv.hits or { { at = 0.10, range = 9.5, width = 10 } }) do
						local geo = h.area
							and { shape = "circle", range = h.area, atAhead = math.max((h.range or 10) - h.area, 0), offset = 0 }
							or  { shape = "lane", range = tonumber(h.range) or 9.5, width = tonumber(h.width) or 10, offset = 0 }
						enqueueThreat({
							attacker    = rawActor,
							source      = tostring(weaponType) .. ":" .. tostring(moveKey),
							geoSource   = isCharged and "PVP_CHARGED" or "PVP_MOVE",
							geo         = geo,
							hitAt       = now + wu + (tonumber(h.at) or 0.10),
							forceDodge  = false, -- Heavy & Charged are parryable in Link Start!
							unblockable = false,
							isMulti     = idx > 1,
						})
					end
				end
			end
			return
		end
	end

	-- Bind CombatEvent & RangedEvent
	task.spawn(function()
		local rem = LS.getRemotes()
		if not rem then return end
		if rem.CombatEvent and rem.CombatEvent:IsA("RemoteEvent") then
			regConn(rem.CombatEvent.OnClientEvent:Connect(function(evName, ...)
				pcall(handleCombatEvent, evName, ...)
			end))
		end
		if rem.RangedEvent and rem.RangedEvent:IsA("RemoteEvent") then
			regConn(rem.RangedEvent.OnClientEvent:Connect(function(evName, shotId, shooter, weaponId, origin, dir, speed, range, startedAt, gravity)
				if not isAliveEpoch() then return end
				if evName == "Land" then
					activeProjectiles[shotId] = nil
					return
				end
				if evName ~= "Shot" or not S.parry.enabled or not S.parry.parryProjectiles then return end
				if shooter == getChar() or not actorAllowed(shooter) then return end
				if typeof(origin) ~= "Vector3" or typeof(dir) ~= "Vector3" then return end
				local rd = LS.shared("RangedData")
				local def = rd and type(rd.of) == "function" and rd.of(weaponId) or nil
				local spd = tonumber(speed) or (def and def.speed) or 140
				activeProjectiles[shotId] = {
					id        = shotId,
					shooter   = shooter,
					weaponId  = tostring(weaponId or "Projectile"),
					origin    = origin,
					vel       = dir.Unit * spd,
					gravity   = tonumber(gravity) or 0,
					bornAt    = os.clock(),
					expiresAt = os.clock() + ((tonumber(range) or 220) / math.max(spd, 20)) + 0.5,
				}
			end))
		end
	end)

	-- ========================================================================
	-- 6. ULTRA-RESPONSIVE COLOR-CODED 3D HITBOX VISUALIZER
	-- ========================================================================
	local hitboxParts = {}
	local hitboxHolder = nil
	local function ensureHitboxHolder()
		if hitboxHolder and hitboxHolder.Parent then return hitboxHolder end
		local f = Instance.new("Folder")
		f.Name = "FluffyHitboxPreview"
		f.Parent = Workspace
		hitboxHolder = f
		return f
	end
	local function clearHitboxes()
		for _, p in pairs(hitboxParts) do
			if p.part then pcall(function() p.part:Destroy() end) end
		end
		table.clear(hitboxParts)
		if hitboxHolder then pcall(function() hitboxHolder:Destroy() end); hitboxHolder = nil end
	end
	regCleanup(clearHitboxes)

	local COL_SAFE    = Color3.fromRGB(52, 211, 153)
	local COL_INSIDE  = Color3.fromRGB(251, 191, 36)
	local COL_ARMED   = Color3.fromRGB(56, 189, 248)
	local COL_DODGE   = Color3.fromRGB(244, 63, 94)

	local function updateHitboxVisuals(now, parryWin)
		if not S.parry.showHitboxes or not S.parry.enabled then
			if next(hitboxParts) or hitboxHolder then clearHitboxes() end
			return
		end
		local holder = ensureHitboxHolder()
		local seen = {}
		for _, item in ipairs(queue) do
			if not item.handled and item.hitAt >= now - 0.05 and item.hitAt <= now + 3.0 then
				local baseCF = item.fixedOriginCF or getActorCF(item.attacker)
				if baseCF then
					local cf = applyGeoOffsetCF(baseCF, item.geo)
					seen[item.seq] = true
					local eta = math.max(item.hitAt - now, 0)
					local inside = threatInside(item, eta)
					local col = item.forceDodge and COL_DODGE
						or (inside and eta <= (parryWin + 0.08) and COL_ARMED)
						or (inside and COL_INSIDE)
						or COL_SAFE

					local entry = hitboxParts[item.seq]
					if not entry then
						local p = Instance.new("Part")
						p.Anchored = true; p.CanCollide = false; p.CanQuery = false; p.CanTouch = false; p.CastShadow = false
						p.Material = Enum.Material.ForceField
						p.Transparency = 0.62
						local g = item.geo or {}
						if g.shape == "circle" or g.shape == "sphere" or g.shape == "ring" then
							p.Shape = Enum.PartType.Cylinder
							local r = (tonumber(g.range) or 10) + (tonumber(S.parry.extraRange) or 3.5)
							p.Size = Vector3.new(2.2, r * 2, r * 2)
						elseif g.shape == "lane" or g.shape == "box" then
							local _, effWid, zMin, zMax, boxH = getLaneBoxBounds(g, 0)
							p.Size = Vector3.new(effWid, math.clamp(boxH, 4.5, 10), math.max(zMax - zMin, 2))
						else
							local rng = (tonumber(g.range) or 10) + (tonumber(S.parry.extraRange) or 3.5)
							local wid = (tonumber(g.width) or 8) + (tonumber(S.parry.extraRange) or 3.5)
							p.Size = Vector3.new(wid, 5, rng)
						end
						local lbl = nil
						if S.parry.hitboxShowLabels then
							local bb = Instance.new("BillboardGui")
							bb.Size = UDim2.fromOffset(160, 26)
							bb.StudsOffset = Vector3.new(0, 4.2, 0)
							bb.AlwaysOnTop = true
							bb.Parent = p
							lbl = Instance.new("TextLabel")
							lbl.Size = UDim2.fromScale(1, 1)
							lbl.BackgroundTransparency = 1
							lbl.Font = Enum.Font.GothamBold
							lbl.TextSize = 12
							lbl.TextStrokeTransparency = 0.25
							lbl.Parent = bb
						end
						p.Parent = holder
						entry = { part = p, label = lbl }
						hitboxParts[item.seq] = entry
					end

					entry.part.Color = col
					entry.part.Transparency = inside and 0.45 or 0.75
					local g = item.geo or {}
					if g.shape == "ring" and item.ringSpeed and item.ringStartAt then
						local rNow = math.max((now - item.ringStartAt) * item.ringSpeed, 2)
						entry.part.Size = Vector3.new(2.2, rNow * 2, rNow * 2)
						entry.part.CFrame = CFrame.new(cf.Position) * CFrame.Angles(0, 0, math.pi * 0.5)
					elseif g.shape == "circle" or g.shape == "sphere" then
						entry.part.CFrame = CFrame.new(cf.Position) * CFrame.Angles(0, 0, math.pi * 0.5)
					elseif g.shape == "lane" or g.shape == "box" then
						local _, effWid, zMin, zMax, boxH = getLaneBoxBounds(g, 0)
						entry.part.Size = Vector3.new(effWid, math.clamp(boxH, 4.5, 10), math.max(zMax - zMin, 2))
						entry.part.CFrame = cf * CFrame.new(0, 0, (zMin + zMax) * 0.5)
					else
						local rng = (tonumber(g.range) or 10) + (tonumber(S.parry.extraRange) or 3.5)
						entry.part.CFrame = cf * CFrame.new(0, 0, -rng * 0.5 - (g.offset or 0))
					end
					if entry.label then
						entry.label.TextColor3 = col
						entry.label.Text = string.format("%s · %.2fs [%s]", tostring(item.source), eta, item.forceDodge and "DODGE" or (inside and "IN" or "OUT"))
					end
				end
			end
		end
		for seq, entry in pairs(hitboxParts) do
			if not seen[seq] then
				if entry.part then pcall(function() entry.part:Destroy() end) end
				hitboxParts[seq] = nil
			end
		end
	end

	-- ========================================================================
	-- 7. HIGH-RESPONSIVENESS PRIORITY SCHEDULER (RenderStepped)
	-- ========================================================================
	regConn(RunService.RenderStepped:Connect(function()
		if not isAliveEpoch() then return end
		local now = os.clock()

		if blockingActive and now >= blockReleaseAt then
			releaseBlock()
		end

		-- Auto Pin masher
		if activePin and S.parry.enabled and S.parry.autoPin and (now - lastPinPulse) >= 0.09 then
			lastPinPulse = now
			local rem = LS.getRemotes()
			if rem and rem.CombatRequest then
				pcall(rem.CombatRequest.FireServer, rem.CombatRequest, "ClashPress")
			end
		end

		if not S.parry.enabled or not isLocalAlive() then
			if next(hitboxParts) then clearHitboxes() end
			return
		end

		local hrp = getHRP()
		if not hrp then return end

		local pingComp = effectivePingComp()
		local leadSec = (tonumber(S.parry.leadMs) or 10) / 1000
		local minReact = (tonumber(S.parry.minReactMs) or 15) / 1000
		local cc = getCombatConsts()
		-- Dead-center server-arrival timing (~95ms before impact inside 200ms parryWindow across 20ms..700ms ping)
		local parryOpenWindow = math.clamp((cc.parryWindow * 0.52) + leadSec + pingComp, 0.10, pingComp + cc.parryWindow * 0.88)
		local dodgeOpenWindow = math.clamp((cc.dodgePerfect * 0.55) + leadSec + pingComp, 0.08, pingComp + cc.dodgeIFrames)

		-- Swept-capsule TTC for active charging mobs (MountainRam, Boar, Bear, Illfang Rush, Nato/Baran/Asterius, SkullReaper)
		for handle, ch in pairs(activeCharges) do
			if now >= ch.endsAt or not handle.Parent or isFriendlyOrDead(handle) then
				activeCharges[handle] = nil
			elseif now >= ch.startsAt - math.max(0.30, parryOpenWindow + 0.12) and not ch.hitFired then
				local acf = getActorCF(handle)
				if acf then
					local rawVel = getActorVel(handle)
					local dir = (rawVel.Magnitude >= (ch.speed * 0.55)) and rawVel.Unit or acf.LookVector
					local chargeVel = dir * math.max(rawVel.Magnitude, ch.speed)
					local waitBeforeStart = math.max(0, ch.startsAt - now)
					local frontShift = ch.frontExt or 0
					local frontPos = acf.Position + dir * frontShift
					-- Balanced swept radius from mob snout frontPos: catches wide boss charges & Boar tusks on time (no ~96ms late pivot lag!)
					local effRad = math.clamp(ch.width * 0.45, 3.8, 14.0)
					local chargeLookahead = math.max(0.95, parryOpenWindow + 0.50)
					local ttc = computeProjectileTTC(frontPos, chargeVel, effRad, hrp.Position, Vector3.zero, 2.2, chargeLookahead)
					local effTtc = ttc and (ttc + waitBeforeStart) or nil
					local curDist = (frontPos - hrp.Position).Magnitude
					if now >= ch.startsAt - (parryOpenWindow + 0.05) and curDist <= math.clamp(ch.width * 0.45 + 5.0, 9.0, 18.0) then
						effTtc = math.min(effTtc or waitBeforeStart, waitBeforeStart)
					end
					if effTtc and effTtc <= (parryOpenWindow + 0.07) then
						ch.hitFired = true
						enqueueThreat({
							attacker    = handle,
							source      = ch.source,
							geoSource   = "SWEPT_CHARGE_TTC",
							geo         = { shape = "circle", range = ch.width + 8, offset = 0 },
							hitAt       = now + math.max(0.02, effTtc - 0.11),
							forceDodge  = ch.unblockable,
							unblockable = ch.unblockable,
						})
					end
				end
			end
		end

		-- Continuous multi-parry ticks for active Whirl / VineSpin boss auras
		for handle, wh in pairs(activeWhirls) do
			if now >= wh.endsAt or not handle.Parent or isFriendlyOrDead(handle) then
				activeWhirls[handle] = nil
			elseif now >= wh.nextTickAt then
				wh.nextTickAt = now + wh.again
				enqueueThreat({
					attacker   = handle,
					source     = wh.source,
					geoSource  = "BOSS_WHIRL_TICK",
					geo        = { shape = "circle", range = wh.radius, offset = 0 },
					hitAt      = now + 0.12,
					relentless = true,
					isMulti    = true,
				})
			end
		end

		-- Active ranged projectiles & hammer throws via analytical TTC
		for id, proj in pairs(activeProjectiles) do
			if now >= proj.expiresAt then
				activeProjectiles[id] = nil
			else
				local elapsed = now - proj.bornAt
				local pNow = proj.origin + proj.vel * elapsed + Vector3.new(0, -0.5 * proj.gravity * elapsed * elapsed, 0)
				local ttc = computeProjectileTTC(pNow, proj.vel, 2.0, hrp.Position, hrp.AssemblyLinearVelocity, 2.6, 1.8)
				if ttc then
					enqueueThreat({
						attacker      = proj.shooter,
						source        = proj.weaponId,
						geoSource     = "PROJECTILE_TTC",
						fixedOriginCF = CFrame.new(hrp.Position),
						geo           = { shape = "circle", range = 12, offset = 0 },
						hitAt         = now + ttc,
						forceDodge    = proj.unblockable == true,
						unblockable   = proj.unblockable == true,
					})
					activeProjectiles[id] = nil
				end
			end
		end

		-- Prune expired queue entries
		for i = #queue, 1, -1 do
			if queue[i].handled or queue[i].hitAt < (now - 0.12) then
				table.remove(queue, i)
			end
		end

		table.sort(queue, function(a, b) return a.hitAt < b.hitAt end)

		-- Continuous facing lock:
		-- 1) While actively blocking, keep HRP facing lastParryAttacker every frame so nothing turns our back mid-parry.
		-- 2) Before Block(true) fires (eta <= 0.34s), pre-face the soonest imminent attacker so Roblox's 20Hz CFrame replication
		--    replicates our new facing to the server BEFORE Block(true) arrives (eliminates backstab misses from flanking kroco!).
		if S.parry.faceAttacker then
			if blockingActive and lastParryAttacker then
				local acfLock = getActorCF(lastParryAttacker)
				if acfLock then
					local toLock = Vector3.new(acfLock.Position.X - hrp.Position.X, 0, acfLock.Position.Z - hrp.Position.Z)
					if toLock.Magnitude > 0.2 then
						hrp.CFrame = CFrame.lookAt(hrp.Position, hrp.Position + toLock.Unit)
					end
				end
			else
				-- Ping-scaled pre-face window: always starts >= 180ms BEFORE Block(true) even at 300-600ms ping!
				local preFaceLead = math.max(0.18, pingComp * 0.45)
				local preFaceWindow = parryOpenWindow + preFaceLead
				for _, item in ipairs(queue) do
					local eta = item.hitAt - now
					if eta > parryOpenWindow and eta <= preFaceWindow and threatInside(item, eta) then
						local acfPre = item.fixedOriginCF or getActorCF(item.attacker)
						if acfPre then
							local toPre = Vector3.new(acfPre.Position.X - hrp.Position.X, 0, acfPre.Position.Z - hrp.Position.Z)
							if toPre.Magnitude > 0.2 then
								hrp.CFrame = CFrame.lookAt(hrp.Position, hrp.Position + toPre.Unit)
								PE.defendingUntil = math.max(PE.defendingUntil or 0, now + preFaceLead + 0.06)
							end
						end
						break
					end
				end
			end
		end

		for _, item in ipairs(queue) do
			-- Dynamically refresh arrival time for expanding jumpOnly shockwave rings as player moves!
			if item.ringSpeed and item.ringStartAt and item.fixedOriginCF then
				local dRing = (Vector3.new(hrp.Position.X, 0, hrp.Position.Z) - Vector3.new(item.fixedOriginCF.Position.X, 0, item.fixedOriginCF.Position.Z)).Magnitude
				item.hitAt = item.ringStartAt + (dRing / math.max(item.ringSpeed, 1))
			end
			local eta = item.hitAt - now
			local triggerWin = item.jumpOnly and math.clamp(0.20 + pingComp * 0.40, 0.18, 0.50)
				or (item.forceDodge and dodgeOpenWindow or parryOpenWindow)
			if eta <= triggerWin and eta >= -0.05 then
				if threatInside(item, math.max(eta, 0)) then
					if eta >= -0.04 or eta <= minReact then
						local fired = executeDefense(item, now)
						if fired then
							item.handled = true
							break
						end
					end
				end
			end
		end

		updateHitboxVisuals(now, parryOpenWindow)
	end))

	-- Expose soonest incoming threat ETA so Auto Farm / Auto Leveling holds swings instead of locking out Block/Parry
	function PE.getSoonestIncomingEta(maxLookahead)
		if not S.parry.enabled then return nil end
		local now = os.clock()
		local cap = tonumber(maxLookahead) or 0.85
		local soonest = nil
		for _, item in ipairs(queue) do
			if not item.handled then
				local eta = item.hitAt - now
				if eta >= -0.04 and eta <= cap then
					if threatInside(item, math.max(eta, 0)) then
						if not soonest or eta < soonest then
							soonest = eta
						end
					end
				end
			end
		end
		-- Also hold bot swings when an active charge (e.g. RamCharge / Boar) is closing in so M1 doesn't lock out Block
		local hrp = getHRP()
		if hrp then
			for handle, ch in pairs(activeCharges) do
				if not ch.hitFired and now < ch.endsAt and handle.Parent and not isFriendlyOrDead(handle) then
					local acf = getActorCF(handle)
					if acf then
						local waitStart = math.max(0, ch.startsAt - now)
						if waitStart <= cap then
							local curDist = (acf.Position - hrp.Position).Magnitude
							if curDist <= (ch.width * 0.5 + 8.5) then
								if not soonest or waitStart < soonest then
									soonest = waitStart
								end
							else
								local rawVel = getActorVel(handle)
								local dir = (rawVel.Magnitude >= (ch.speed * 0.55)) and rawVel.Unit or acf.LookVector
								local chargeVel = dir * math.max(rawVel.Magnitude, ch.speed)
								local ttc = computeProjectileTTC(acf.Position, chargeVel, ch.width * 0.5 + 1.5, hrp.Position, Vector3.zero, 3.0, cap)
								if ttc then
									local eta = ttc + waitStart
									if eta <= cap and (not soonest or eta < soonest) then
										soonest = eta
									end
								end
							end
						end
					end
				end
			end
		end
		return soonest
	end

	-- ========================================================================
	-- 8. LIVE PARRY TELEMETRY HUD
	-- ========================================================================
	local parryHudGui, statsLbl, rowLabels = nil, nil, {}
	local function ensureParryHud()
		if parryHudGui and parryHudGui.Parent then return parryHudGui end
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
		sg.Name = "ClientParryHud"
		sg.ResetOnSpawn = false
		sg.IgnoreGuiInset = true
		sg.DisplayOrder = 110
		pcall(function() sg:SetAttribute("FluffyOwner", "LinkStart") end)
		sg.Parent = parent

		local frame = Instance.new("Frame")
		frame.Size = UDim2.fromOffset(485, 265)
		frame.Position = UDim2.new(0, 18, 0.5, -130)
		frame.BackgroundColor3 = Color3.fromRGB(16, 17, 20)
		frame.BorderSizePixel = 0
		frame.Parent = sg
		Instance.new("UICorner", frame).CornerRadius = UDim.new(0, 8)
		local stroke = Instance.new("UIStroke", frame)
		stroke.Color = Color3.fromRGB(48, 52, 62)

		local topBar = Instance.new("Frame")
		topBar.Size = UDim2.new(1, 0, 0, 28)
		topBar.BackgroundColor3 = Color3.fromRGB(23, 25, 30)
		topBar.BorderSizePixel = 0
		topBar.Parent = frame
		Instance.new("UICorner", topBar).CornerRadius = UDim.new(0, 8)

		local title = Instance.new("TextLabel")
		title.Position = UDim2.fromOffset(10, 0)
		title.Size = UDim2.new(1, -155, 1, 0)
		title.BackgroundTransparency = 1
		title.Font = Enum.Font.GothamBold
		title.Text = "FLUFFY · AP TELEMETRY"
		title.TextSize = 11
		title.TextColor3 = Color3.fromRGB(235, 238, 246)
		title.TextXAlignment = Enum.TextXAlignment.Left
		title.Parent = topBar

		local function mkBtn(txt, xOff, w, cb)
			local b = Instance.new("TextButton")
			b.Size = UDim2.fromOffset(w, 20)
			b.Position = UDim2.new(1, xOff, 0, 4)
			b.BackgroundColor3 = Color3.fromRGB(36, 40, 50)
			b.BorderSizePixel = 0
			b.Font = Enum.Font.GothamMedium
			b.Text = txt
			b.TextSize = 10
			b.TextColor3 = Color3.fromRGB(215, 220, 232)
			b.Parent = topBar
			Instance.new("UICorner", b).CornerRadius = UDim.new(0, 4)
			b.Activated:Connect(cb)
		end

		mkBtn("Export", -136, 44, function()
			local ok = PE.saveLogsToFile()
			if type(setclipboard) == "function" then pcall(setclipboard, PE.exportLogsJSON()) end
			notify("Parry Telemetry", ok and "Exported JSON to file + clipboard" or "Copied JSON to clipboard", 2.5)
		end)
		mkBtn("Reset", -88, 42, function() PE.resetCalibrations() end)
		mkBtn("Clear", -42, 36, function() PE.clearLogs() end)

		do
			local dragging, dragStart, startPos = false, nil, nil
			regConn(topBar.InputBegan:Connect(function(inp)
				if inp.UserInputType == Enum.UserInputType.MouseButton1 then
					dragging = true; dragStart = inp.Position; startPos = frame.Position
				end
			end))
			regConn(UserInputService.InputChanged:Connect(function(inp)
				if dragging and inp.UserInputType == Enum.UserInputType.MouseMovement then
					local d = inp.Position - dragStart
					frame.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X, startPos.Y.Scale, startPos.Y.Offset + d.Y)
				end
			end))
			regConn(UserInputService.InputEnded:Connect(function(inp)
				if inp.UserInputType == Enum.UserInputType.MouseButton1 then dragging = false end
			end))
		end

		statsLbl = Instance.new("TextLabel")
		statsLbl.Position = UDim2.fromOffset(10, 31)
		statsLbl.Size = UDim2.new(1, -20, 0, 18)
		statsLbl.BackgroundTransparency = 1
		statsLbl.Font = Enum.Font.Code
		statsLbl.TextSize = 11
		statsLbl.TextColor3 = Color3.fromRGB(163, 230, 53)
		statsLbl.TextXAlignment = Enum.TextXAlignment.Left
		statsLbl.Parent = frame

		local scroll = Instance.new("ScrollingFrame")
		scroll.Position = UDim2.fromOffset(8, 52)
		scroll.Size = UDim2.new(1, -16, 1, -60)
		scroll.BackgroundColor3 = Color3.fromRGB(12, 13, 16)
		scroll.BorderSizePixel = 0
		scroll.ScrollBarThickness = 3
		scroll.CanvasSize = UDim2.fromOffset(0, 0)
		scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
		scroll.Parent = frame
		Instance.new("UICorner", scroll).CornerRadius = UDim.new(0, 5)
		local lay = Instance.new("UIListLayout", scroll)
		lay.Padding = UDim.new(0, 2)

		for i = 1, 12 do
			local r = Instance.new("TextLabel")
			r.Size = UDim2.new(1, -6, 0, 15)
			r.BackgroundTransparency = 1
			r.Font = Enum.Font.Code
			r.TextSize = 10
			r.TextColor3 = Color3.fromRGB(205, 210, 224)
			r.TextXAlignment = Enum.TextXAlignment.Left
			r.TextTruncate = Enum.TextTruncate.AtEnd
			r.Text = ""
			r.Parent = scroll
			rowLabels[i] = r
		end
		parryHudGui = sg
		return sg
	end

	regCleanup(function()
		releaseBlock()
		activePin = false
		activeClash = false
		PE.activeClash = false
		clashToken = clashToken + 1
		if clashConn then
			pcall(clashConn.Disconnect, clashConn)
			clashConn = nil
		end
		table.clear(activeCharges)
		table.clear(activeWhirls)
		if parryHudGui then pcall(function() parryHudGui:Destroy() end) end
	end)

	spawnLoop("ParryHudSync", function()
		if S.parry.logHud then
			local hud = ensureParryHud()
			if hud then hud.Enabled = true end
			if PE.hudDirty then
				PE.hudDirty = false
				if statsLbl then
					statsLbl.Text = ("Parry:%d  Dodge:%d  Blk:%d  Hit:%d  Cal:%d  MobAtks:%d  Anims:%d"):format(
						PE.perfectBlocks, PE.perfectDodges, PE.totalBlocks, PE.totalMisses,
						PE.learnedCount, PE.mobAtkCount, PE.catalogCount
					)
				end
				for i, lbl in ipairs(rowLabels) do
					local entry = PE.logs[#PE.logs - i + 1]
					lbl.Text = entry and PE.formatLogLine(entry) or ""
					if entry then
						if entry.ev == "PARRY" or entry.ev == "PERFECT_DODGE" or entry.ev == "EVADE" or entry.ev == "CLASH" then
							lbl.TextColor3 = Color3.fromRGB(163, 230, 53)
						elseif entry.ev == "HIT" then
							lbl.TextColor3 = Color3.fromRGB(248, 113, 113)
						elseif entry.ev == "DEF_BLK" or entry.ev == "DEF_DDG" or entry.ev == "PIN" then
							lbl.TextColor3 = Color3.fromRGB(251, 191, 36)
						else
							lbl.TextColor3 = Color3.fromRGB(205, 210, 224)
						end
					end
				end
			end
		elseif parryHudGui and parryHudGui.Parent then
			parryHudGui.Enabled = false
		end
		PE.flushCalibrations(false)
		task.wait(0.12)
	end)
end)() end
