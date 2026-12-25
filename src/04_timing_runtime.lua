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
	local getLivePingSec    = ClientCtx.getLivePingSec or getPingSec
	local getMobCF          = ClientCtx.getMobCF
	local resolveMobHandle  = ClientCtx.resolveMobHandle
	local resolveMobModel   = ClientCtx.resolveMobModel
	local getMobDisplayName = ClientCtx.getMobDisplayName
	local notify            = ClientCtx.notify

	-- Teleport Crystal channel (ItemData.TeleportCharge, 3 s; character attribute TeleportChargeUntil in server time).
	-- The game's own client freezes movement and refuses Block, Dodge and attacks while it runs
	-- (CombatClient:534, 684, 4421, 4806, 2265), so none of our loops may send them either.
	function ClientCtx.isTeleportCharging()
		local ch = getChar()
		local u = ch and ch:GetAttribute("TeleportChargeUntil")
		if type(u) == "number" and Workspace:GetServerTimeNow() < u then return true end
		return os.clock() < (tonumber(ClientCtx.crystalHoldUntil) or 0)
	end

	-- CombatConfig values read at runtime; fallbacks match PlaceVersion 5152 (Block, Dodge, DefenceGrace)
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
			crossParry    = tonumber(blk.crossParry) or 0.10,
			swingStep     = tonumber(cc.SwingStep) or 1.20,
			chaseMost     = (type(cc.ChaseAttack) == "table" and tonumber(cc.ChaseAttack.most)) or 18.0,
		}
	end

	-- Runtime defense & tracking state
	local queue = {}
	local nextSeq = 0
	local telegraphLearnKey = nil -- "<MobId>/<AttackId>" while one Telegraph is being turned into threats
	local nextParryAt = 0
	local nextDodgeAt = 0
	local nextDefense = 0
	local relentlessUntil = 0
	local blockingActive = false
	local blockReleaseAt = 0
	local lastParryAt = -10
	local lastParrySuccessAt = -10
	local lastParryHitAt = 0
	local lastParryAttacker = nil
	local blockSeqToken = 0
	local localUnfeintableLockUntil = 0
	local localHitstunUntil = 0
	local localGankEscapeUntil = 0
	local localBlockStunUntil = 0
	local serverParryReadyAt = 0

	-- Built-in Auto Feint-Cancel state (tracks both manual CombatClient & bot M1/Heavy/Skill windups!)
	local localAttackKind = nil          -- "m1" | "heavy" | "skill"
	local localAttackFeintUntil = 0
	local localSwingEndAt = 0             -- when our current M1 (windup + motion + postDelay + endlag) is over
	local observed = {}
	local nextFeintAt = { m1 = 0, heavy = 0, skill = 0 }
	local checkLocalFeintable = function(nowT, uplinkSec)
		return (localAttackKind ~= nil) and ((nowT + (uplinkSec or 0)) < localAttackFeintUntil) and (nowT >= (nextFeintAt[localAttackKind] or 0))
	end

	do
		local pa = LS.shared("PoseAnimator")
		if type(pa) == "table" and type(pa.playAction) == "function" and type(pa.windup) == "function" then
			local origPlayAction = pa.playAction
			local origWindup = pa.windup
			local origCharge = type(pa.charge) == "function" and pa.charge or nil
			local sd = LS.shared("SkillData")
			local ccMod = LS.shared("CombatConfig")
			local tol = (ccMod and tonumber(ccMod.TimingTolerance)) or 0.10

			pa.playAction = function(charArg, mv, ...)
				local extraArgs = { ... }
				if isAliveEpoch() and charArg == getChar() and type(mv) == "table" then
					local nowT = os.clock()
					local isSkill = type(mv.id) == "string" and type(sd) == "table" and sd[mv.id] ~= nil
					local isHeavy = (not isSkill) and (mv.m2 ~= nil or mv.stepNow == true)
					observed.at, observed.move = nowT, tostring(mv.id or mv.name or "action")
					observed.kind = isSkill and "skill" or (isHeavy and "heavy" or "m1")
					local wu = tonumber(mv.windup) or 0
					local h1 = type(mv.hits) == "table" and mv.hits[1]
					local hitAt = (h1 and tonumber(h1.at)) or tonumber(mv.motion) or 0.05
					if isSkill or isHeavy then
						-- Committed SkillMotion or released Heavy/RunSlash cannot be feinted (CombatClient:2714,2756)
						localAttackKind = nil
						localAttackFeintUntil = 0
						if (wu + hitAt) > 0.04 then
							localUnfeintableLockUntil = nowT + wu + hitAt
						end
						if isSkill then
							localSwingEndAt = nowT + wu + (tonumber(mv.motion) or hitAt) + (tonumber(mv.postDelay) or 0) + (tonumber(mv.endlag) or 0) + 0.04
						end
					elseif wu > 0.04 then
						-- CombatClient:2124: M1 feint window closes strictly at wu - TimingTolerance * 0.5 (without + hitAt)
						localAttackKind = "m1"
						localAttackFeintUntil = nowT + math.max(wu - (tol * 0.5), 0)
						localUnfeintableLockUntil = nowT + wu + hitAt
						localSwingEndAt = nowT + wu + (tonumber(mv.motion) or hitAt) + (tonumber(mv.postDelay) or 0) + (tonumber(mv.endlag) or 0) + 0.04 -- network jitter: a guard sent right at the end is still refused
					end
				end
				return origPlayAction(charArg, mv, table.unpack(extraArgs))
			end

			pa.windup = function(charArg, sk, ...)
				local extraArgs = { ... }
				if isAliveEpoch() and charArg == getChar() and type(sk) == "table" then
					local nowT = os.clock()
					observed.at, observed.move, observed.kind = nowT, tostring(sk.id or sk.name or "windup"), "skill"
					local wu = tonumber(sk.windup) or 0.45
					localSwingEndAt = nowT + wu + (tonumber(sk.motion) or 0) + (tonumber(sk.postDelay) or 0) + (tonumber(sk.endlag) or 0) + 0.04
					if wu > 0.04 and sk.feint ~= false then
						localAttackKind = "skill"
						localAttackFeintUntil = nowT + wu
					end
				end
				return origWindup(charArg, sk, table.unpack(extraArgs))
			end

			if origCharge then
				pa.charge = function(charArg, ...)
					local extraArgs = { ... }
					if isAliveEpoch() and charArg == getChar() then
						local nowT = os.clock()
						observed.at, observed.move, observed.kind = nowT, "charge", "heavy"
						localAttackKind = "heavy"
						localAttackFeintUntil = nowT + 4.0
					end
					return origCharge(charArg, table.unpack(extraArgs))
				end
			end

			regCleanup(function()
				if pa.playAction ~= origPlayAction then pa.playAction = origPlayAction end
				if pa.windup ~= origWindup then pa.windup = origWindup end
				if origCharge and pa.charge ~= origCharge then pa.charge = origCharge end
			end)
		end
	end

	local function tryFeintCancelBeforeParry(char, cr, now)
		if not localAttackKind then return false end
		local pSec = (type(getLivePingSec) == "function") and getLivePingSec() or getPingSec()
		local uplink = math.clamp((tonumber(pSec) or 0.05) * 0.5, 0.01, 0.25)
		if (now + uplink) >= localAttackFeintUntil then return false end
		local kind = localAttackKind
		if now < (nextFeintAt[kind] or 0) then return false end

		local ccMod = LS.shared("CombatConfig")
		local fCfg = (ccMod and type(ccMod.Feint) == "table") and ccMod.Feint or {}
		local cd = (kind == "m1" and (tonumber(fCfg.m1Cooldown) or 1.0))
			or (kind == "heavy" and (tonumber(fCfg.heavyCooldown) or 3.0))
			or (tonumber(fCfg.skillCooldown) or 4.0)
		local rec = tonumber(fCfg.recovery) or 0.20
		if ccMod and type(ccMod.feintRecoveryFor) == "function" and LocalPlayer then
			local okR, rVal = pcall(ccMod.feintRecoveryFor, LocalPlayer:GetAttribute("WeaponType"))
			if okR and type(rVal) == "number" then rec = rVal end
		end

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
		localUnfeintableLockUntil = 0
		localSwingEndAt = 0
		if ClientCtx.Combat then ClientCtx.Combat.comboIdx = 0 end -- a feint ends the combo on the server; Combo2 after it is refused
		LS.playFeintAnim(char, rec)
		return true
	end
	local lastSwingCoverage = setmetatable({}, { __mode = "k" })
	local rawHandleVel            = setmetatable({}, { __mode = "k" }) -- zero-lag handle.Value & Model GetPivot velocity samples
	local swingChanceRolls        = setmetatable({}, { __mode = "k" }) -- 1 Parry Chance roll per incoming attack cast
	local activeSkillCastKeys     = setmetatable({}, { __mode = "k" }) -- links Action("Skill") -> SkillMotion cast roll
	local phantomStepPos          = setmetatable({}, { __mode = "k" }) -- zero-lag post-PhantomStep destination CFrame
	local castRollNonce           = 0
	local activeProjectiles = {}
	local activeCharges = {}    -- [handle] = { handle, width, speed, frontExt, startsAt, endsAt, unblockable, unparryable, preferDodge, source, hitFired, smoothVel, lastVelAt, pendingThreat }
	local activeWhirls = {}     -- [handle] = { handle, radius, again, nextTickAt, endsAt, source, autoParryWin, anyFacing }
	local activePin = false
	local activeClash = false
	local activeClashFoe = nil
	local activeClashEndsAt = 0
	local clashToken = 0
	local clashConn = nil
	local lastPinPulse = 0
	local lastNotifyAt = -10
	local lastNotifyText = ""

	PE.defendingUntil = 0
	PE.dodgingUntil   = 0
	PE.jumpingUntil   = 0
	PE.activeClash    = false
	PE.activePin      = false

	-- Local observations only. A swing timer does not prove a server-side lock.
	function PE.snapshotCombat(now)
		local char = getChar()
		local cbt = ClientCtx.Combat
		local function remaining(deadline, clock)
			if type(deadline) == "number" and deadline > clock then
				return math.round((deadline - clock) * 1000)
			end
			return 0
		end
		local state = {
			weaponId = LocalPlayer:GetAttribute("WeaponId"),
			weaponType = LocalPlayer:GetAttribute("WeaponType"),
			localBlock = blockingActive, pin = activePin, clash = activeClash,
			swingWaitMs = remaining(cbt and cbt.nextSwingAt, now),
			feintWindowMs = remaining(localAttackFeintUntil, now),
			autoCounter = S.parry.autoCounter,
		}
		if observed.at and now - observed.at <= 5 then
			state.lastMove, state.moveKind = observed.move, observed.kind
			state.moveAgeMs = math.round((now - observed.at) * 1000)
		end
		if observed.counter and now - observed.counter <= 5 then
			state.counterAttemptAgeMs = math.round((now - observed.counter) * 1000)
		end
		if char then
			local srv = Workspace:GetServerTimeNow()
			state.blocking = char:GetAttribute("Blocking")
			state.ragdolled = char:GetAttribute("Ragdolled")
			state.sheathed = char:GetAttribute("Sheathed")
			state.stunMs = remaining(char:GetAttribute("StunnedUntil"), srv)
			state.boundMs = remaining(char:GetAttribute("BoundUntil"), srv)
			state.paralysisMs = remaining(char:GetAttribute("ParalysedUntil"), srv)
			local snareMs = remaining(char:GetAttribute("SnaredUntil"), srv)
			state.snareMs = snareMs
			if snareMs > 0 then
				local sf = tonumber(char:GetAttribute("SnareFactor"))
				if sf then state.snareFactor = math.floor(sf * 100 + 0.5) / 100 end
			end
			local sp = tonumber(char:GetAttribute("SP") or LocalPlayer:GetAttribute("SP") or char:GetAttribute("Stamina"))
			if sp then state.sp = math.floor(sp * 10 + 0.5) / 10 end
			if type(getHum) == "function" then
				local hum = getHum(char)
				if hum and type(hum.Health) == "number" and type(hum.MaxHealth) == "number" and hum.MaxHealth > 0 then
					state.hpPct = math.round((hum.Health / hum.MaxHealth) * 100)
				end
			end
			if type(getHRP) == "function" then
				local hrp = getHRP(char)
				local vel = hrp and hrp.AssemblyLinearVelocity
				if vel and type(vel.X) == "number" and type(vel.Z) == "number" then
					state.moveSpeed = math.floor(math.sqrt(vel.X * vel.X + vel.Z * vel.Z) * 10 + 0.5) / 10
				end
			end
		end
		return state
	end

	local function serverTimeToLocal(srvT)
		return os.clock() + (srvT - Workspace:GetServerTimeNow())
	end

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

	local function isPartyMate(pl)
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
			-- Party members never hit us. Other players in a boss room can (live 2026-12-23: two hits from non-party players
			-- in Illfang's room went unanswered while every player there was skipped), so only the party is left out.
			if isPartyMate(p) then return false end
			return (S.parry.parryPlayers == true) or (S.blatant ~= nil and S.blatant.attachEnabled == true)
		end
		return S.parry.parryFighters == true
	end

	-- Zero-lag server CFrame: prefer raw CFrameValue.Value over MobState.cframeOf (which lags 160ms via segment(now - 0.16))
	local function getActorCF(actor)
		if not actor then return nil end
		local ps = phantomStepPos[actor]
		if ps then
			if os.clock() <= ps.untilAt then
				if typeof(actor) == "Instance" and actor:IsA("PVInstance") then
					local piv = actor:GetPivot()
					if piv and (piv.Position - ps.cf.Position).Magnitude <= 3.5 then
						phantomStepPos[actor] = nil
						return piv
					end
				end
				return ps.cf
			end
			phantomStepPos[actor] = nil
		end
		local h = resolveMobHandle(actor) or (typeof(actor) == "Instance" and actor:IsA("CFrameValue") and actor or nil)
		if h and h:IsA("CFrameValue") and typeof(h.Value) == "CFrame" then
			return h.Value
		end
		local cf = getMobCF(actor)
		if cf then return cf end
		if typeof(actor) == "Instance" and actor:IsA("PVInstance") then
			return actor:GetPivot()
		end
		return nil
	end

	local function getActorVel(actor)
		if not actor then return Vector3.zero end
		local h = resolveMobHandle(actor) or (typeof(actor) == "Instance" and actor:IsA("CFrameValue") and actor or nil)
		if h and h:IsA("CFrameValue") and typeof(h.Value) == "CFrame" then
			local now = os.clock()
			local pos = h.Value.Position
			local rec = rawHandleVel[h]
			if not rec then
				rawHandleVel[h] = { pos = pos, t = now, vel = Vector3.zero, movedAt = now }
			else
				local dt = now - rec.t
				local disp = pos - rec.pos
				if disp.Magnitude > 0.02 and dt >= 0.01 then
					if dt <= 0.35 then
						rec.vel = disp / dt
					else
						rec.vel = Vector3.zero
					end
					rec.pos = pos
					rec.t = now
					rec.movedAt = now
				elseif (now - rec.movedAt) > 0.18 then
					rec.vel = Vector3.zero
					rec.pos = pos
					rec.t = now
				end
				if rec.vel.Magnitude > 0.05 then
					return rec.vel
				end
			end
		end
		local ms = LS.ps("MobState")
		if ms and type(ms.velocityOf) == "function" then
			local ok, v = pcall(ms.velocityOf, actor)
			if ok and typeof(v) == "Vector3" then return v end
		end
		if typeof(actor) == "Instance" and actor:IsA("Model") then
			local hrp = actor:FindFirstChild("HumanoidRootPart") or actor.PrimaryPart
			local asmVel = (hrp and hrp:IsA("BasePart") and typeof(hrp.AssemblyLinearVelocity) == "Vector3") and hrp.AssemblyLinearVelocity or Vector3.zero
			local okP, piv = pcall(actor.GetPivot, actor)
			local pos = (okP and typeof(piv) == "CFrame" and piv.Position) or (hrp and hrp:IsA("BasePart") and hrp.Position) or nil
			if pos then
				local now = os.clock()
				local rec = rawHandleVel[actor]
				if not rec then
					rawHandleVel[actor] = { pos = pos, t = now, vel = Vector3.zero, movedAt = now }
				else
					local dt = now - rec.t
					local disp = pos - rec.pos
					if disp.Magnitude > 0.02 and dt >= 0.01 then
						-- Reject >135 st/s blink/PhantomStep discontinuities while tracking live sprints, steps & dashes
						if dt <= 0.35 and (disp.Magnitude / dt) <= 135 then
							rec.vel = disp / dt
						else
							rec.vel = Vector3.zero
						end
						rec.pos = pos
						rec.t = now
						rec.movedAt = now
					elseif (now - rec.movedAt) > 0.18 then
						rec.vel = Vector3.zero
						rec.pos = pos
						rec.t = now
					end
					if rec.vel.Magnitude > asmVel.Magnitude and rec.vel.Magnitude > 0.05 then
						return rec.vel
					end
				end
			end
			return asmVel
		end
		return Vector3.zero
	end

	local function effectivePingComp()
		-- getLivePingSec() returns smoothed full RTT (2x one-way GetNetworkPing or Data Ping RTT) with fast spike attack
		local p = (type(getLivePingSec) == "function") and getLivePingSec() or getPingSec()
		PE.lastPingMs = math.round(p * 1000)
		if not S.parry.pingComp then return 0 end
		local weight = tonumber(S.parry.pingWeight) or 0.90
		return math.clamp(p * weight, 0, 0.90)
	end
	PE.getPingCompSec = effectivePingComp

	-- Smoothed live RTT for Dodge (0.12s cancel iFrames / 0.15s perfect)
	local function effectiveDodgePingComp()
		local p = (type(getLivePingSec) == "function") and getLivePingSec() or getPingSec()
		if not S.parry.pingComp then return 0 end
		local weight = tonumber(S.parry.pingWeight) or 0.90
		return math.clamp(p * weight, 0, 0.80)
	end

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
		local nearDead = tonumber(geo.near) or 0
		local rearExt = math.max(0, tonumber(geo.rearExt) or 0)
		if geo.behind == true then
			zMin = -2.5
			zMax = effRng + off
		else
			zMin = -effRng - off
			if nearDead > 0 then
				zMax = math.min(-(nearDead - effPad * 0.5) - off, (geo.tightMelee and 3.5 or 4.0) - off) + rearExt
			else
				zMax = (geo.tightMelee and 3.5 or 4.0) - off + rearExt
			end
		end
		local boxH = tonumber(geo.height) or cc.hitboxHeight
		return effRng, effWid, zMin, zMax, boxH
	end

	local function getHitboxHalfHeight(baseH)
		return math.max(baseH * 0.5 + 3.5, 16.0)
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
		if shape == "sphere" then
			return Vector3.new(localPt.X, localPt.Y, localPt.Z + off).Magnitude <= rng
		end
		if not geo.ignoreY then
			local baseH = tonumber(geo.height) or getCombatConsts().hitboxHeight
			local halfH = getHitboxHalfHeight(baseH)
			if math.abs(localPt.Y) > halfH then return false end
		end

		if shape == "circle" or shape == "aoe" then
			local centerZ = -off
			local d = Vector2.new(localPt.X, localPt.Z - centerZ).Magnitude
			return d <= rng
		elseif shape == "ring" then
			local innerR = math.max((tonumber(geo.innerRadius) or 0) - pad, 0)
			local outerR = (tonumber(geo.outerRadius) or tonumber(geo.range) or 10) + pad
			return horizDist >= innerR and horizDist <= outerR
		elseif shape == "lane" or shape == "box" then
			local rawRng = tonumber(geo.range) or 10
			local _, effWid, zMin, zMax = getLaneBoxBounds(geo, extraPad)
			-- Scale rear/close catch for huge bosses (Illfang/Asterius) down to rawRng >= 12 (catches Kick 15, TailSweep 17, AxeCleave 26 at tight 2.5m behind!)
			local bossRearPad = (LocalPlayer:GetAttribute("BossFight") ~= nil and rawRng >= 12) and 7.5 or 0
			if geo.behind ~= true and (tonumber(geo.near) or 0) <= 0 and horizDist <= math.min(rawRng + 0.8, 6.5 + bossRearPad) then
				return true
			end
			return math.abs(localPt.X) <= effWid * 0.5 and localPt.Z >= zMin and localPt.Z <= (zMax + bossRearPad)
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

	-- NeriusAoEFX:1361-1395,1444-1466: +Z rotated by yaw + speed * elapsed.
	-- Find entry into the finite strip, wrapping only in its direction of travel.
	local function sweepDeadline(sweep, pos, now)
		local x, z = pos.X - sweep.center.X, pos.Z - sweep.center.Z
		local d = math.sqrt(x*x + z*z)
		if d < sweep.inner or d > sweep.outer or d == 0 then return nil end
		local at = math.max(now, sweep.start)
		local yaw = sweep.yaw + sweep.speed * (at - sweep.start)
		local angle = math.atan2(x, z) - yaw
		local gap = ((sweep.speed < 0 and -angle or angle) + math.pi) % (2 * math.pi) - math.pi
		local edge = math.min(math.asin(math.min(1, sweep.thick / d)), math.acos(sweep.inner / d))
		if math.abs(gap) <= edge then return at end
		if sweep.speed == 0 then return nil end
		local entry = at + (gap % (2 * math.pi) - edge) / math.abs(sweep.speed)
		if entry <= sweep.finish then return entry end
		return nil
	end

	-- LifeRings:36-62; NeriusAoEFX:1093-1122,1146-1147,3089-3103.
	-- Distance is arc length. Move the center toward the heart as the rim rises.
	local function lifePoint(path, travel)
		local r, y = path.lib.at(path, path.radius, path.rise, travel)
		local c = path.center + path.lean * math.clamp(y / path.rise, 0, 1)
		return r, c + Vector3.new(0, y, 0)
	end

	local function lifeDeadline(path, pos)
		local function gap(at)
			local r, c = lifePoint(path, at)
			return math.sqrt((pos.X-c.X)^2 + (pos.Z-c.Z)^2) - r
		end
		local initial = gap(0)
		if initial >= -path.flat then return path.start + math.max(-initial, 0) / path.speed end
		-- Search the bend in order: lean can make the gap non-monotone near the throat.
		local lo = path.flat
		for i = 1, 32 do
			local hi = path.flat + (path.total - path.flat) * i / 32
			if gap(hi) >= 0 then
				for _ = 1, 12 do
					local mid = (lo + hi) / 2
					if gap(mid) >= 0 then
						hi = mid
					else
						lo = mid
					end
				end
				return path.start + hi / path.speed
			end
			lo = hi
		end
		return path.finish
	end

	-- Integrate scripted weapon/skill dash bursts over [fromT, toT] along attacker's flat LookVector
	local function evalDashSchedule(sched, fromT, toT)
		if type(sched) ~= "table" or toT <= fromT then return 0 end
		local disp = 0
		for i = 1, #sched do
			local seg = sched[i]
			local a = math.max(fromT, seg.t0 or 0)
			local b = math.min(toT, seg.t1 or 0)
			if b > a then
				disp = disp + (b - a) * (seg.speed or 0) * (seg.dirSign or 1)
			end
		end
		return disp
	end

	local function threatInside(item, eta)
		if item.sweep then return item.sweep.onPath == true end
		if item.crack then return item.crack.onPath == true end
		if item.axeFlight then return item.axeFlight.onPath == true end
		if not S.parry.hitboxCheck and not item.lifePath then return true end
		local hrp = getHRP()
		if not hrp then return false end
		if item.geo and item.geo.shape == "target" then return true end
		if item.projectile then return item.onTrajectory == true end
		if item.geoSource == "SWEPT_CHARGE_TTC" and item.chargeRec ~= nil then
			return item.chargeOnCourse == true
		end
		local curPos = hrp.Position
		local nowT = os.clock()
		local leadT = math.clamp(eta or 0, 0, 0.55)
		local dashLeadT = math.clamp(eta or 0, 0, 1.25)

		local rawCF = item.fixedOriginCF
		local predCF = rawCF
		local midCF = rawCF
		local leapExtraPad = 0
		local isModelAttacker = false
		local hasDashSched = type(item.dashSchedule) == "table" and #item.dashSchedule > 0
		if not rawCF then
			local acf = getActorCF(item.attacker)
			if not acf then return false end
			rawCF = acf
			predCF = acf
			midCF = acf
			local attMobH = typeof(item.attacker) == "Instance" and resolveMobHandle(item.attacker) or nil
			isModelAttacker = typeof(item.attacker) == "Instance" and item.attacker:IsA("Model")
				and not (typeof(attMobH) == "Instance" and attMobH:IsA("CFrameValue"))
			local vel = S.parry.predictVel and getActorVel(item.attacker) or Vector3.zero
			local velScale = (isModelAttacker or (item.leapOriginPredict and (math.abs(vel.Y) > 5 or vel.Magnitude > 35))) and 1.0 or 0.70
			if S.parry.predictVel and item.leapOriginPredict and vel.Magnitude > 40 then
				leapExtraPad = 6.0
			end
			local flatFwd = Vector3.new(acf.LookVector.X, 0, acf.LookVector.Z)
			local hasFwd = flatFwd.Magnitude > 0.05
			if hasFwd then flatFwd = flatFwd.Unit end
			local walkSpd = item.geo and tonumber(item.geo.walkSpeed) or 0
			local toMeFlat = Vector3.new(curPos.X - acf.Position.X, 0, curPos.Z - acf.Position.Z)
			local toMeDist = toMeFlat.Magnitude
			local toMeUnit = toMeDist > 0.1 and (toMeFlat / toMeDist) or nil
			local closingSpd = (S.parry.predictVel and isModelAttacker and toMeUnit) and Vector3.new(vel.X, 0, vel.Z):Dot(toMeUnit) or 0
			local replLagAtt = (closingSpd > 1.0) and math.clamp(effectivePingComp() + 0.09, 0.10, 0.22) or 0
			if hasDashSched and hasFwd then
				local firstT0 = item.dashSchedule[1] and tonumber(item.dashSchedule[1].t0) or nowT
				if not item.dashOriginPos and nowT >= (firstT0 - 0.02) then
					item.dashOriginPos = acf.Position
				end
			end

				local function projectAttackerCF(dtMove, dtDash)
				local shift = S.parry.predictVel and (vel * (dtMove * velScale)) or Vector3.zero
				if replLagAtt > 0 and toMeUnit then
					local lagAdv = math.min(closingSpd * replLagAtt, math.max(0, toMeDist - 1.5), 5.0)
					if lagAdv > 0 then
						shift = shift + toMeUnit * lagAdv
					end
				end
				if hasFwd then
					if S.parry.predictVel and walkSpd > 0 and dtMove > 0.02 then
						local maxLunge = math.max(0, toMeDist - 2.0)
						local walkScale = isModelAttacker and 0.90 or 0.75
						local walkAdv = math.min(walkSpd * dtMove * walkScale, maxLunge)
						local velFwd = shift:Dot(flatFwd)
						if walkAdv > velFwd then
							shift = shift + flatFwd * (walkAdv - velFwd)
						end
					end
					if hasDashSched and dtDash > 0.005 then
						local dashDisp = evalDashSchedule(item.dashSchedule, nowT, nowT + dtDash)
						if item.dashOriginPos then
							local firstT0 = item.dashSchedule[1] and tonumber(item.dashSchedule[1].t0) or item.createdAt or nowT
							local totalByTarget = evalDashSchedule(item.dashSchedule, firstT0, nowT + dtDash)
							if totalByTarget > 0 then
								local movedFwd = math.max((acf.Position - item.dashOriginPos):Dot(flatFwd), 0)
								local unrepDash = math.max(totalByTarget - movedFwd, 0)
								if unrepDash > dashDisp then
									dashDisp = unrepDash
								end
							end
						end
						local velFwd = shift:Dot(flatFwd)
						if dashDisp > 0 and dashDisp > velFwd then
							shift = shift + flatFwd * (dashDisp - math.max(velFwd, 0))
						elseif dashDisp < 0 and dashDisp < velFwd then
							shift = shift + flatFwd * (dashDisp - math.min(velFwd, 0))
						end
					end
				end
				return (shift.X ~= 0 or shift.Y ~= 0 or shift.Z ~= 0) and (acf + shift) or acf
			end

			if S.parry.predictVel or hasDashSched then
				predCF = projectAttackerCF(leadT, dashLeadT)
				if leadT >= 0.05 or dashLeadT >= 0.05 then
					midCF = projectAttackerCF(leadT * 0.5, dashLeadT * 0.5)
				end
			end
		end

		-- Expanding (outward) or Contracting (inward, e.g. NeriusLifeRing) shockwave rings
		if item.geo and item.geo.shape == "ring" and item.ringSpeed and item.ringStartAt then
			local myPos = S.parry.predictVel and (curPos + hrp.AssemblyLinearVelocity * (leadT * 0.65)) or curPos
			local elapsed = math.max((nowT + leadT) - item.ringStartAt, 0)
			local band = (item.ringBand or 5) * 0.5 + (tonumber(S.parry.extraRange) or 3.5)
			local d = (Vector3.new(myPos.X, 0, myPos.Z) - Vector3.new(predCF.Position.X, 0, predCF.Position.Z)).Magnitude
			if item.lifePath then
				local path = item.lifePath
				if nowT > path.finish then return false end
				local r, center = lifePoint(path, elapsed * item.ringSpeed)
				local radial = math.sqrt((myPos.X-center.X)^2 + (myPos.Z-center.Z)^2)
				return math.abs(radial - r) <= band and math.abs(myPos.Y-center.Y) <= getCombatConsts().hitboxHeight / 2
			end
			if item.ringInward == true then
				local startR = item.ringStartR or (tonumber(item.geo.range) or 150)
				if d > startR + band then return false end
				local rNow = math.max(startR - elapsed * item.ringSpeed, 0)
				return math.abs(d - rNow) <= band
			else
				local maxR = tonumber(item.geo.range) or 200
				if d > maxR + band then return false end
				local rNow = elapsed * item.ringSpeed
				return math.abs(d - rNow) <= band
			end
		end

		-- Expanding arc waves (e.g. Nerius SwordWhirl PoisonWave)
		if item.waveSpeed and item.waveStartAt then
			local myPos = S.parry.predictVel and (curPos + hrp.AssemblyLinearVelocity * (leadT * 0.65)) or curPos
			local elapsed = math.max((nowT + leadT) - item.waveStartAt, 0)
			local band = 4.0 + (tonumber(S.parry.extraRange) or 3.5)
			local maxR = item.waveReach or (tonumber(item.geo and item.geo.range) or 200)
			local fromR = item.waveFrom or 0
			local toMe = Vector3.new(myPos.X - predCF.Position.X, 0, myPos.Z - predCF.Position.Z)
			local d = toMe.Magnitude
			if d < (fromR - band) or d > (maxR + band) then return false end
			local rNow = fromR + elapsed * item.waveSpeed
			if math.abs(d - rNow) > band then return false end
			if d > 2.0 then
				local flatFwd = Vector3.new(predCF.LookVector.X, 0, predCF.LookVector.Z)
				if flatFwd.Magnitude > 0.05 then
					local halfRad = math.rad(math.clamp((item.waveArc or 120) + 24, 30, 360) * 0.5)
					local dot = math.clamp(flatFwd.Unit:Dot(toMe.Unit), -1, 1)
					if math.acos(dot) > halfRad then return false end
				end
			end
			return true
		end

		-- Check current, midpoint, impact-time AND server/attacker-client lag-trail hurtbox (fixes backing up with 'S' vs Predict.query!)
		if isPointInThreatGeo(curPos, rawCF, item.geo, leapExtraPad) then
			return true
		end
		if predCF ~= rawCF and isPointInThreatGeo(curPos, predCF, item.geo, leapExtraPad) then
			return true
		end
		local myVel = S.parry.predictVel and hrp.AssemblyLinearVelocity or Vector3.zero
		if S.parry.predictVel and rawCF then
			local toAttFlat = Vector3.new(rawCF.Position.X - curPos.X, 0, rawCF.Position.Z - curPos.Z)
			local toAttDist = toAttFlat.Magnitude
			if toAttDist > 0.1 then
				local toAttUnit = toAttFlat / toAttDist
				local retreatSpd = -Vector3.new(myVel.X, 0, myVel.Z):Dot(toAttUnit)
				if retreatSpd > 1.0 then
					local lagWin = isModelAttacker and math.clamp(effectivePingComp() * 1.35 + 0.13, 0.16, 0.28)
						or math.clamp(effectivePingComp() + 0.06, 0.08, 0.18)
					local lagShift = math.min(retreatSpd * lagWin, math.max(0, toAttDist - 1.5), isModelAttacker and 5.5 or 3.5)
					if lagShift > 0.1 then
						local lagPos = curPos + toAttUnit * lagShift
						if isPointInThreatGeo(lagPos, predCF, item.geo, leapExtraPad)
							or (predCF ~= rawCF and isPointInThreatGeo(lagPos, rawCF, item.geo, leapExtraPad)) then
							return true
						end
					end
				end
			end
		end
		if (S.parry.predictVel or hasDashSched) and (leadT > 0.01 or dashLeadT > 0.01) then
			local predPos = curPos + myVel * (leadT * 0.80)
			if isPointInThreatGeo(predPos, predCF, item.geo, leapExtraPad) then
				return true
			end
			if leadT >= 0.05 or dashLeadT >= 0.05 then
				local midPos = curPos + myVel * (leadT * 0.40)
				if isPointInThreatGeo(midPos, midCF, item.geo, leapExtraPad) then
					return true
				end
			end
		end
		-- A mob that walks through its windup keeps aiming at its target until the windup ends. The facing we see trails
		-- that aim by 20-37 degrees when we circle it (live), so within reach and roughly facing us counts as aimed at us.
		if item.geoSource == "MOBDATA" and not item.fixedOriginCF and item.geo and (tonumber(item.geo.walkSpeed) or 0) > 0
			and item.geo.shape == "lane" and item.geo.behind ~= true and not ClientCtx.isBossModel(item.attacker) then
			local to = Vector3.new(curPos.X - rawCF.Position.X, 0, curPos.Z - rawCF.Position.Z)
			local fwd = Vector3.new(rawCF.LookVector.X, 0, rawCF.LookVector.Z)
			if to.Magnitude > 0.1 and to.Magnitude <= (tonumber(item.geo.range) or 0) + 0.5 and fwd.Magnitude > 0.05 then
				return fwd.Unit:Dot(to.Unit) >= 0.5
			end
		end
		return false
	end

	-- ========================================================================
	-- 2. ANALYTICAL PROJECTILE & 2D XZ SWEPT-CHARGE TTC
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

	-- Ballistic parabolic TTC against moving R6 vertical hurtbox capsule (exact straight-line delegation when gravity == 0)
	local function computeBallisticTTC(p0, vp, gravity, projRad, m0, vm, playerRad, maxHorizon)
		local g = tonumber(gravity) or 0
		if math.abs(g) <= 1e-4 then
			return computeProjectileTTC(p0, vp, projRad, m0, vm, playerRad, maxHorizon)
		end
		local horizon = maxHorizon or 2.5
		if horizon <= 0 then return nil end
		local R = (projRad or 2.0) + (playerRad or 2.6)
		local rx, rz = p0.X - m0.X, p0.Z - m0.Z
		local vx, vz = vp.X - vm.X, vp.Z - vm.Z
		local aXZ = vx * vx + vz * vz
		local bXZ = 2 * (rx * vx + rz * vz)
		local cXZ = rx * rx + rz * rz - R * R
		local tEnter, tExit
		if cXZ <= 0 then
			tEnter = 0
			if aXZ < 1e-4 then
				tExit = horizon
			else
				local disc = math.max(0, bXZ * bXZ - 4 * aXZ * cXZ)
				tExit = math.max(0, (-bXZ + math.sqrt(disc)) / (2 * aXZ))
			end
		else
			if aXZ < 1e-4 then return nil end
			local disc = bXZ * bXZ - 4 * aXZ * cXZ
			if disc < 0 then return nil end
			local sq = math.sqrt(disc)
			tEnter = (-bXZ - sq) / (2 * aXZ)
			tExit = (-bXZ + sq) / (2 * aXZ)
		end
		if tExit < 0 or tEnter > horizon then return nil end
		tEnter = math.max(0, tEnter)
		tExit = math.min(horizon, tExit)
		if tEnter > tExit then return nil end

		local R2 = R * R
		local function capsuleDistSq(t)
			local dx = rx + vx * t
			local dz = rz + vz * t
			local py = p0.Y + vp.Y * t - 0.5 * g * t * t
			local my = m0.Y + vm.Y * t
			local dy = 0
			if py < my - 2.5 then
				dy = py - (my - 2.5)
			elseif py > my + 2.2 then
				dy = py - (my + 2.2)
			end
			return dx * dx + dz * dz + dy * dy
		end

		if capsuleDistSq(tEnter) <= R2 then
			return tEnter
		end
		local steps = 12
		local prevT = tEnter
		for i = 1, steps do
			local curT = tEnter + (tExit - tEnter) * (i / steps)
			if capsuleDistSq(curT) <= R2 then
				local lo, hi = prevT, curT
				for _ = 1, 6 do
					local mid = (lo + hi) * 0.5
					if capsuleDistSq(mid) <= R2 then
						hi = mid
					else
						lo = mid
					end
				end
				return hi
			end
			prevT = curT
		end
		return nil
	end
	PE.computeBallisticTTC = computeBallisticTTC

	-- 2D XZ swept-capsule TTC with separate |DeltaY| gate so tall bosses (Illfang hipHeight=12.6, Asterius=10.8) never fail disc < 0!
	local function computeChargeTTC2D(p0, vp, projRad, m0, vm, playerRad, maxHorizon, maxDeltaY)
		if math.abs(p0.Y - m0.Y) > (maxDeltaY or 24) then
			return nil
		end
		return computeProjectileTTC(
			Vector3.new(p0.X, 0, p0.Z),
			Vector3.new(vp.X, 0, vp.Z),
			projRad,
			Vector3.new(m0.X, 0, m0.Z),
			Vector3.new(vm.X, 0, vm.Z),
			playerRad,
			maxHorizon
		)
	end
	PE.computeChargeTTC2D = computeChargeTTC2D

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
		lastParrySuccessAt = -10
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
		if not (S.parry.parryEnabled or (S.blatant ~= nil and S.blatant.attachEnabled == true)) then return false end
		if char:GetAttribute("Sheathed") == true then return false end
		if typeof(LocalPlayer:GetAttribute("WeaponId")) ~= "string" then return false end
		if item and (item.relentless or item.deathblow) then return true end
		local srvParryReady = tonumber(serverParryReadyAt) or 0
		if nextParryAt == 0 and srvParryReady > 0 then srvParryReady = 0; serverParryReadyAt = 0 end
		if (srvParryReady - now) > 15 then srvParryReady = 0; serverParryReadyAt = 0 end
		-- During 1v1 hitstun when server parryCooldown is still burning, only allow plain hold-Block on blockable moves (never on guard-breaking unblockables!)
		if now < srvParryReady and now >= relentlessUntil then
			local hitStunEnd = tonumber(localHitstunUntil) or 0
			local gankEnd = tonumber(localGankEscapeUntil) or 0
			if (hitStunEnd - now) > 15 then hitStunEnd = 0; localHitstunUntil = 0 end
			if (gankEnd - now) > 15 then gankEnd = 0; localGankEscapeUntil = 0 end
			local srvNow = Workspace:GetServerTimeNow()
			local stunAttr = char:GetAttribute("StunnedUntil")
			local inOneVOneHitstun = ((type(stunAttr) == "number" and srvNow < stunAttr) or (now < hitStunEnd)) and now >= (gankEnd + 0.05)
			local isUnblock = item and (item.unblockable == true or item.unparryable == true or item.forceDodge == true)
			if not inOneVOneHitstun or isUnblock then
				return false
			end
		end
		if now < nextParryAt and now >= relentlessUntil then return false end
		return true
	end

	local function canDodgeNow(char, now)
		if S.blatant ~= nil and S.blatant.attachEnabled == true then return false end
		if not S.parry.dodgeEnabled then return false end
		if now < nextDodgeAt then return false end
		if char:GetAttribute("Flying") == true or (LocalPlayer and LocalPlayer:GetAttribute("Flying") == true) then return false end
		local blkStunEnd = tonumber(localBlockStunUntil) or 0
		if (blkStunEnd - now) > 15 then blkStunEnd = 0; localBlockStunUntil = 0 end
		if now < blkStunEnd then return false end
		-- CombatClient:4437: 1v1 hitstun forbids Dodge unless gank-escape is active (use Block/StunParry instead!)
		local hitStunEnd = tonumber(localHitstunUntil) or 0
		local gankEnd = tonumber(localGankEscapeUntil) or 0
		if (hitStunEnd - now) > 15 then hitStunEnd = 0; localHitstunUntil = 0 end
		if (gankEnd - now) > 15 then gankEnd = 0; localGankEscapeUntil = 0 end
		local srvNow = Workspace:GetServerTimeNow()
		local stunAttr = char:GetAttribute("StunnedUntil")
		local stunned = (type(stunAttr) == "number" and srvNow < stunAttr) or (now < hitStunEnd)
		if stunned and now >= (gankEnd + 0.05) then
			return false
		end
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

	-- Floor 1 only. NPCCharge has no move ID (MobClient:8067-8088).
	local function floorOneChargeActor(id)
		return game and game.PlaceId == 126607615038559 and (
			id == "IllfangTheKoboldLord" or id == "AlphaDireWolf" or id == "GrizzlyBear"
			or id == "ForestStag" or id == "MountainRam" or id == "FrenzyBoar" or id == "RazorbackBoar")
	end

	-- Floor 3: Nerius jabs are offset circles (MobData:10739-10799).
	-- Keep the zone for hit testing, but face the attacker, not the fist.
	local function neriusF3(actor)
		return game and game.PlaceId == 95274786237968 and typeof(actor) == "Instance"
			and actor:GetAttribute("MobId") == "NeriusTheEvilTreant"
	end

	-- Floor 35 (Myujen / Christmas Event) actors.
	local function floor35Actor(id)
		return id == "NicholasTheRenegade" or id == "Rednose" or id == "WanderingFir"
			or id == "EvilSnowman" or id == "Yeti" or id == "Reindeer"
			or id == "PresentMimic" or id == "SnowRabbit"
	end

	-- WhirlingHew (MobData:7227-7241): blade angle sweep in attacker's local XZ space (0 deg = ahead -Z, +90 = right +X).
	local function whirlSweepOffset(sweepTbl, originCF, playerPos)
		if type(sweepTbl) ~= "table" or #sweepTbl < 2 or not originCF or not playerPos then return 0 end
		local localPt = originCF:PointToObjectSpace(playerPos)
		if not localPt then return tonumber(sweepTbl[1][1]) or 0 end
		if (localPt.X * localPt.X + localPt.Z * localPt.Z) < 0.01 then
			return tonumber(sweepTbl[1][1]) or 0
		end
		local deg = math.deg(math.atan2(localPt.X, -localPt.Z))
		local firstDeg = tonumber(sweepTbl[1][2]) or 180
		local lastDeg = tonumber(sweepTbl[#sweepTbl][2]) or -180
		if firstDeg > lastDeg then
			if deg > firstDeg and (deg - 360) >= lastDeg then
				deg = deg - 360
			end
			if deg >= firstDeg then return tonumber(sweepTbl[1][1]) or 0 end
			if deg <= lastDeg then return tonumber(sweepTbl[#sweepTbl][1]) or 0 end
			for i = 1, #sweepTbl - 1 do
				local a0, a1 = tonumber(sweepTbl[i][2]) or 0, tonumber(sweepTbl[i + 1][2]) or 0
				if deg <= a0 and deg >= a1 then
					local t0, t1 = tonumber(sweepTbl[i][1]) or 0, tonumber(sweepTbl[i + 1][1]) or 0
					local span = math.max(a0 - a1, 1e-6)
					return t0 + (t1 - t0) * ((a0 - deg) / span)
				end
			end
		else
			if deg < firstDeg and (deg + 360) <= lastDeg then
				deg = deg + 360
			end
			if deg <= firstDeg then return tonumber(sweepTbl[1][1]) or 0 end
			if deg >= lastDeg then return tonumber(sweepTbl[#sweepTbl][1]) or 0 end
			for i = 1, #sweepTbl - 1 do
				local a0, a1 = tonumber(sweepTbl[i][2]) or 0, tonumber(sweepTbl[i + 1][2]) or 0
				if deg >= a0 and deg <= a1 then
					local t0, t1 = tonumber(sweepTbl[i][1]) or 0, tonumber(sweepTbl[i + 1][1]) or 0
					local span = math.max(a1 - a0, 1e-6)
					return t0 + (t1 - t0) * ((deg - a0) / span)
				end
			end
		end
		return tonumber(sweepTbl[1][1]) or 0
	end

	-- NicholasCrack (NicholasFXClient:394-525): traveling ice fissure along flat origin + dir * (t * speed).
	local function evalCrackDeadline(crack, playerPos, extraPad)
		if not crack or not playerPos then return nil end
		local pad = math.clamp(tonumber(extraPad) or 2.0, 0, 6.0)
		local relX = playerPos.X - crack.origin.X
		local relZ = playerPos.Z - crack.origin.Z
		local along = relX * crack.dir.X + relZ * crack.dir.Z
		local perp = math.abs(relX * (-crack.dir.Z) + relZ * crack.dir.X)
		local effHalfW = (crack.halfWidth or 6) + pad
		if perp > effHalfW then return nil end
		if along < -effHalfW or along > (crack.length + pad) then return nil end
		return crack.start + math.max(along, 0) / math.max(crack.speed or 110, 1)
	end

	-- NicholasAxeToss (AxeFlight:42-80): quadratic outbound (1-(1-m)^2) & return (1-m^2) boomerang arc.
	local function evalAxeTossDeadline(axe, playerPos, now, extraPad, retPosOpt)
		if not axe or not playerPos then return nil end
		local pad = math.clamp(tonumber(extraPad) or 2.0, 0, 5.0)
		local hitR = (axe.radius or 7) + pad
		if axe.leg == "out" then
			local sx, sz = axe.startPos.X, axe.startPos.Z
			local tx, tz = axe.turnPos.X, axe.turnPos.Z
			local dx, dz = tx - sx, tz - sz
			local lenSq = dx * dx + dz * dz
			if lenSq < 1e-4 then
				local d = math.sqrt((playerPos.X - tx) ^ 2 + (playerPos.Z - tz) ^ 2)
				return d <= hitR and math.max(now, axe.start) or nil
			end
			local len = math.sqrt(lenSq)
			local u = math.clamp(((playerPos.X - sx) * dx + (playerPos.Z - sz) * dz) / lenSq, 0, 1)
			local px, pz = sx + dx * u, sz + dz * u
			local perp = math.sqrt((playerPos.X - px) ^ 2 + (playerPos.Z - pz) ^ 2)
			if perp > hitR then return nil end
			local touchLead = math.sqrt(math.max(hitR * hitR - perp * perp, 0))
			local uContact = math.clamp(u - touchLead / len, 0, 1)
			local arrival = axe.start + axe.outT * (1 - math.sqrt(math.max(1 - uContact, 0)))
			-- Also catch walking into the hanging axe at turnPos during [outT, outT + hangT]
			local hangStart = axe.start + axe.outT
			local hangEnd = hangStart + axe.hangT
			if arrival < now - 0.05 and now >= hangStart and now <= hangEnd then
				local dTurn = math.sqrt((playerPos.X - tx) ^ 2 + (playerPos.Z - tz) ^ 2)
				if dTurn <= hitR then return now end
			end
			return arrival
		else
			local retPos = retPosOpt or axe.startPos
			local tx, tz = axe.turnPos.X, axe.turnPos.Z
			local rx, rz = retPos.X, retPos.Z
			local dx, dz = rx - tx, rz - tz
			local lenSq = dx * dx + dz * dz
			if lenSq < 1e-4 then
				local d = math.sqrt((playerPos.X - tx) ^ 2 + (playerPos.Z - tz) ^ 2)
				return d <= hitR and math.max(now, axe.start) or nil
			end
			local len = math.sqrt(lenSq)
			local v = math.clamp(((playerPos.X - tx) * dx + (playerPos.Z - tz) * dz) / lenSq, 0, 1)
			local px, pz = tx + dx * v, tz + dz * v
			local perp = math.sqrt((playerPos.X - px) ^ 2 + (playerPos.Z - pz) ^ 2)
			if perp > hitR then return nil end
			local touchLead = math.sqrt(math.max(hitR * hitR - perp * perp, 0))
			local vContact = math.clamp(v - touchLead / len, 0, 1)
			return axe.start + axe.backT * math.sqrt(vContact)
		end
	end

	local function guardOrigin(item)
		if item.geoSource == "RICOCHET_DIVE" then
			-- face where the boss lands (live: at press time it was right above us, 1.2 studs, so its own position gives no direction)
			return item.landingCF or getActorCF(item.attacker) or item.fixedOriginCF
		end
		if item.geoSource == "SERVER_AOE" and (item.source == "RightJab" or item.source == "LeftJab")
			and not item.deathblow and not item.jumpOnly and item.phase == "base" and neriusF3(item.attacker) then
			return getActorCF(item.attacker) or item.fixedOriginCF
		end
		return item.fixedOriginCF or getActorCF(item.attacker)
	end

	-- Turn the character for a parry when a farm loop drives it, or in manual play when Dodge will not be ready in time.
	local function mayTurnFor(item)
		if ClientCtx.isAutoEngaging and ClientCtx.isAutoEngaging() then return true end
		-- In a boss room the boss loop also backs off and steps out of AoE facing where it walks. Live: BladeFlurry and
		-- TailSweep landed at 141 and 163 degrees with Block sent, while the loop was backing off at low HP.
		if S.boss and S.boss.enabled and LocalPlayer:GetAttribute("BossFight") ~= nil then return true end
		return not S.parry.dodgeEnabled or nextDodgeAt > item.hitAt - 0.05
	end

	local function waitForDefenseWindow(item, eta, window, action)
		if eta <= window then return false end
		item.skipReason = "Waiting for " .. action .. " window"
		return true
	end

	local function measureActorGeometry(actor, fixedOriginCF)
		if type(getHRP) ~= "function" then return nil, nil end
		local hrp = getHRP()
		local hrpPos = hrp and hrp.Position
		if not hrpPos then return nil, nil end
		local acf = fixedOriginCF or (actor and type(getActorCF) == "function" and getActorCF(actor)) or nil
		local aPos = acf and acf.Position
		if not aPos then return nil, nil end
		local dx, dy, dz = aPos.X - hrpPos.X, aPos.Y - hrpPos.Y, aPos.Z - hrpPos.Z
		local dist = math.floor(math.sqrt(dx * dx + dy * dy + dz * dz) * 10 + 0.5) / 10
		local facingDeg = nil
		local cf = hrp.CFrame
		local lv = cf and cf.LookVector
		if lv then
			local fMag = math.sqrt(dx * dx + dz * dz)
			local lMag = math.sqrt(lv.X * lv.X + lv.Z * lv.Z)
			if fMag > 0.1 and lMag > 0.1 then
				local dot = math.clamp((lv.X * dx + lv.Z * dz) / (lMag * fMag), -1, 1)
				facingDeg = math.floor(math.deg(math.acos(dot)) + 0.5)
			end
		end
		return dist, facingDeg
	end

	local function captureDefenseState(item, now, window, action)
		item.windowMs = math.round(window * 1000)
		item.plannedAction = action
		item.leadMs = tonumber(S.parry.leadMs) or 10
		if (action == "Dodge" or action == "BackstabDodge") and type(effectiveDodgePingComp) == "function" then
			item.pingCompMs = math.round(effectiveDodgePingComp() * 1000)
		elseif type(effectivePingComp) == "function" then
			item.pingCompMs = math.round(effectivePingComp() * 1000)
		end
		local d, fDeg = measureActorGeometry(item.attacker, item.fixedOriginCF)
		if d then item.dist = d end
		if fDeg then item.facingDeg = fDeg end
		if (S.parry.enabled == true) or (S.parry.recording ~= false) then
			local ok, state = pcall(PE.snapshotCombat, now)
			item.beforeAction = ok and state or nil
		end
	end

	local function executeDefense(item, now, pWin, dWin, jumpWin)
		if activeClash or activePin then
			item.skipReason = activeClash and "Clash" or "Pin"
			return false
		end
		if ClientCtx.isTeleportCharging() then
			item.skipReason = "Teleport Crystal charging"
			return false
		end
		if ClientCtx.shieldHoldLeft() > 0 then
			item.skipReason = "Spawn barrier hold"
			return false
		end
		-- Execution-time honeypot & stealth re-check (catches StreamingEnabled delayed-replication Phantom clones & mid-swing '/invisible' admins!)
		if item.attacker and typeof(item.attacker) == "Instance" then
			if (ClientCtx and type(ClientCtx.isPhantomModel) == "function" and ClientCtx.isPhantomModel(item.attacker))
				or (type(isFriendlyOrDead) == "function" and isFriendlyOrDead(item.attacker)) then
				item.handled = true
				item.skipReason = "Phantom or invalid attacker"
				return false
			end
		end
		local char = getChar()
		local hrp = getHRP(char)
		local hum = getHum(char)
		if not char or not hrp or not hum or hum.Health <= 0 then return false end
		if char:GetAttribute("Ragdolled") == true then
			item.skipReason = "Ragdolled"
			return false
		end
		local srvNow = Workspace:GetServerTimeNow()
		local par = char:GetAttribute("ParalysedUntil")
		local bnd = char:GetAttribute("BoundUntil")
		if (type(par) == "number" and srvNow < par) or (type(bnd) == "number" and srvNow < bnd) then
			item.skipReason = type(par) == "number" and srvNow < par and "Paralysed" or "Bound"
			return false
		end
		-- Reuse the current local guard only for the same actor inside its fresh window.
		-- No new request and no inferred server result.
		local cc = getCombatConsts()
		if blockingActive and lastParryAttacker == item.attacker and not item.noAutoParry
			and not (item.jumpOnly or item.unparryable or item.preferDodge or item.forceDodge or item.deathblow)
			and item.hitAt <= math.min(blockReleaseAt, lastParryAt + cc.parryWindow) then
			captureDefenseState(item, now, pWin, "Block")
			PE.pushLog("COVER", item.attacker, item.source, { threat = item, hb = item.geoSource, stage = "held", note = "Local guard only" })
			return true
		end
		-- Hold active guard across rapid multi-hit chains (hit delta <= Block.autoParry = 0.45s) even while server parry confirmation is in flight!
		if blockingActive and lastParryAttacker == item.attacker and not item.noAutoParry
			and item.isMulti and item.chainMulti == true
			and not (item.jumpOnly or item.unparryable or item.preferDodge or item.forceDodge or item.deathblow) then
			local autoWin = item.autoParryWin or cc.autoParry
			local chainRefAt = (lastParryHitAt > 0) and lastParryHitAt or lastParryAt
			if (item.hitAt or now) <= (chainRefAt + autoWin) then
				if waitForDefenseWindow(item, item.hitAt - now, pWin, "Block") then return false end
				captureDefenseState(item, now, pWin, "Block")
				local pingPad = math.clamp(((type(getLivePingSec) == "function") and getLivePingSec() or getPingSec()) * 0.50, 0.06, 0.32)
				lastParryHitAt = math.max(lastParryHitAt, item.hitAt or now)
				blockReleaseAt = math.max(blockReleaseAt, (item.hitAt or now) + 0.10 + pingPad)
				PE.defendingUntil = math.max(PE.defendingUntil or 0, blockReleaseAt)
				PE.pushLog("COVER", item.attacker, item.source, { threat = item, hb = item.geoSource, stage = "held", note = "AutoParry chain hold" })
				return true
			end
		end
		local urgentBypass = (item.jumpOnly == true) or (item.unparryable == true) or (item.deathblow == true)
		if (not urgentBypass) and now < nextDefense then
			item.skipReason = "Defense cooldown"
			return false
		end

		local rem = LS.getRemotes()
		local cr = rem and rem.CombatRequest
		if not cr or not cr:IsA("RemoteEvent") then return false end

		local eta = item.hitAt - now
		-- Hold defense if we are mid-swing AFTER feint cutoff and our swing lock ends BEFORE enemy impact (prevents server-dropped Block burning 1.2s CD!)
		local lockUntil = math.max(tonumber(localUnfeintableLockUntil) or 0, localSwingEndAt)
		local hitStunEnd = tonumber(localHitstunUntil) or 0
		if (lockUntil - now) > 15 then lockUntil = 0; localUnfeintableLockUntil, localSwingEndAt = 0, 0 end
		if (hitStunEnd - now) > 15 then hitStunEnd = 0; localHitstunUntil = 0 end
		if now < lockUntil and not ((type(char:GetAttribute("StunnedUntil")) == "number" and srvNow < char:GetAttribute("StunnedUntil")) or now < hitStunEnd) then
			local pSec = (type(getLivePingSec) == "function") and getLivePingSec() or getPingSec()
			local uplink = math.clamp((tonumber(pSec) or 0.05) * 0.5, 0.01, 0.25)
			local feintable = (type(checkLocalFeintable) == "function") and checkLocalFeintable(now, uplink) or false
			if not feintable and item.hitAt > (lockUntil + uplink + 0.015) then
				item.skipReason = "Awaiting local swing unlock"
				return false
			end
		end
		local blatantParryOnly = (S.blatant ~= nil and S.blatant.attachEnabled == true)
		local effMode = blatantParryOnly and "Parry Only" or S.parry.mode

		-- 1) Jump-only expanding shockwave rings (Asterius Kingquake / KingsWrath): CANNOT be parried or dodged -> MUST JUMP!
		if item.jumpOnly == true then
			if blatantParryOnly then
				item.skipReason = "Blatant Parry-Only"
				return false
			end
			if waitForDefenseWindow(item, eta, jumpWin, "jump") then return false end
			local st = hum:GetState()
			if not hum:GetStateEnabled(Enum.HumanoidStateType.Jumping) or (hum.UseJumpPower and hum.JumpPower <= 0) or (not hum.UseJumpPower and hum.JumpHeight <= 0) then
				item.skipReason = "Jump disabled"
				return false
			end
			if st == Enum.HumanoidStateType.Jumping or st == Enum.HumanoidStateType.Freefall then
				item.skipReason = "Airborne; no new jump"
				return false
			end
			captureDefenseState(item, now, jumpWin, "Jump")
			releaseBlock()
			tryFeintCancelBeforeParry(char, cr, now)
			hum.Jump = true
			local ok = pcall(hum.ChangeState, hum, Enum.HumanoidStateType.Jumping)
			item.localOk = ok
			if not ok then
				item.skipReason = "Jump request failed"
				return false
			end
			PE.jumpingUntil   = math.max(PE.jumpingUntil or 0, now + 0.65)
			PE.defendingUntil = math.max(PE.defendingUntil or 0, now + 0.45)
			PE.pushLog("DEF_DDG", getMobDisplayName(item.attacker), item.source, { threat = item,
				animId = item.animId,
				hb = item.geoSource,
				dist = item.dist,
				note = "AutoJump",
			})
			notifyAP("Jump", getMobDisplayName(item.attacker), item.source, math.max(0, (item.hitAt or now) - now), "JumpOnly")
			return true
		end

		-- 2) 4-way defense classification (BestiaryWindow:1549-1600):
		--    deathblow   : MUST parry (cannot dodge)
		--    unparryable : parryable == false -> MUST dodge (NEVER fall back to Block/Parry!)
		--    preferDodge : explicit red unblockable -> prefer Dodge when S.parry.dodgeUnblockables & ready, ELSE fall back to Parry!
		--    unblockable : plain block breaks -> never hold an expired block into it, must parry or dodge
		local isDeathblow   = (item.deathblow == true)
		local isUnparryable = (not isDeathblow) and (item.unparryable == true)
		local isPreferDodge = (not isDeathblow) and (isUnparryable or ((item.forceDodge == true or item.preferDodge == true) and S.parry.dodgeUnblockables))
		local isUnblockable = (not isDeathblow) and (item.unblockable == true or isUnparryable or item.forceDodge == true)
		local action = "Block"
		item.fallback = nil

		-- Estimate overlap from the input time using the base Dodge duration; never infer a server outcome.
		local overlapUnparryable = false
		if (not isDeathblow) and (not isPreferDodge) and canDodgeNow(char, now) then
			local tEnd = now + cc.dodgeIFrames
			for _, q2 in ipairs(queue) do
				if q2 ~= item and not q2.handled and q2.unparryable == true and q2.hitAt >= (now - 0.02) and q2.hitAt <= tEnd then
					if threatInside(q2, math.max(q2.hitAt - now, 0)) then
						overlapUnparryable = true
						break
					end
				end
			end
		end

		if blatantParryOnly then
			if isUnparryable then
				item.skipReason = "Blatant Parry-Only (unparryable)"
				return false
			end
			action = "Block"
		elseif isDeathblow or ((not isUnparryable) and (not overlapUnparryable) and (not isPreferDodge) and effMode == "Parry Only") then
			action = "Block"
		elseif isUnparryable or overlapUnparryable or effMode == "Dodge Only" or isPreferDodge then
			action = "Dodge"
		elseif effMode == "Block Then Dodge" then
			if blockingActive and item.hitAt > blockReleaseAt then
				action = "Dodge"
			else
				action = "Block"
			end
		else -- "Smart (Parry+Dodge)"
			if canParryNow(char, now, item) then
				action = "Block"
			elseif canDodgeNow(char, now) and (not (blockingActive and now < blockReleaseAt) or item.attacker ~= lastParryAttacker) then
				action = "Dodge"
				item.fallback = "Block unavailable"
			else
				item.skipReason = "No available defense"
				return false
			end
		end

		if action == "Block" and not canParryNow(char, now, item) then
			if eta <= pWin and not item.requestedUnsheathe and char:GetAttribute("Sheathed") == true and S.farm.autoUnsheathe then
				item.requestedUnsheathe = true
				pcall(cr.FireServer, cr, "Sheathe", false)
			end
			if (not isDeathblow) and effMode ~= "Parry Only" and canDodgeNow(char, now) and (not (blockingActive and now < blockReleaseAt) or item.attacker ~= lastParryAttacker or isUnblockable) then
				action = "Dodge"
				item.fallback = "Block unavailable"
			else
				item.skipReason = "Block unavailable"
				return false
			end
		end

		if action == "Dodge" and not canDodgeNow(char, now) then
			-- Unparryable (parryable==false) can NEVER fall back to Block; parryable unblockables CAN fall back to Parry!
			if (not isUnparryable) and effMode ~= "Dodge Only" and canParryNow(char, now, item) then
				action = "Block"
				item.fallback = "Dodge unavailable"
			else
				item.skipReason = "Dodge unavailable"
				return false
			end
		end

		-- Directional crossParry & point-blank cross-up awareness (the character is only turned while a farm loop drives it):
		-- Server directional Block/Parry requires flatLook:Dot(toThreatUnit) >= Block.crossParry (0.10).
		-- 1) Against non-boss Model Fighters/Players AND real non-boss overworld CFrameValue mobs attacking from flank/back,
		--    roll-dodge instead of eating a failed back-hit (preserving Dodge cooldown in Boss fights for unparryable hazards).
		-- 2) At ultra-close point-blank PvP melee range (< 3.0 studs), lateral micro-steps or forward step-through flip
		--    server `from` past crossParry (0.10); roll-dodge cleanly when Dodge is off cooldown!
		item.flankDodge = nil
		local attMobH = (typeof(item.attacker) == "Instance" and type(resolveMobHandle) == "function") and resolveMobHandle(item.attacker) or nil
		local isCFrameMob = typeof(attMobH) == "Instance" and type(attMobH.IsA) == "function" and attMobH:IsA("CFrameValue")
		local inBossFight = (LocalPlayer ~= nil and LocalPlayer:GetAttribute("BossFight") ~= nil)
		local isFighterOrPvp = typeof(item.attacker) == "Instance" and type(item.attacker.IsA) == "function" and item.attacker:IsA("Model")
			and (not isCFrameMob) and (not inBossFight)
		local isOverworldFlankMob = false
		if isCFrameMob and (not inBossFight) then
			local mId = type(attMobH.GetAttribute) == "function" and attMobH:GetAttribute("MobId") or nil
			local isBossMob = (ClientCtx and type(ClientCtx.isBossModel) == "function" and ClientCtx.isBossModel(attMobH))
			isOverworldFlankMob = (type(mId) == "string" and #mId > 2 and not isBossMob)
		end
		if (isFighterOrPvp or isOverworldFlankMob) and action == "Block" and (not isDeathblow) and (not item.anyFacing) and effMode ~= "Parry Only" and canDodgeNow(char, now) then
			local hcf = hrp.CFrame
			if hrp.Position and hcf and hcf.Position and hcf.LookVector and (hcf.Position - hrp.Position).Magnitude < 0.25 then
				local flatLook = Vector3.new(hcf.LookVector.X, 0, hcf.LookVector.Z)
				local tcf = guardOrigin(item)
				if flatLook.Magnitude > 0.1 and tcf and tcf.Position then
					local lookUnit = flatLook.Unit
					local myPos = hrp.Position
					local toCur = Vector3.new(tcf.Position.X - myPos.X, 0, tcf.Position.Z - myPos.Z)
					local curDistXZ = toCur.Magnitude
					local minDot = (curDistXZ > 0.25) and lookUnit:Dot(toCur.Unit) or 1.0
					local isPassThrough = (item.geo and (tonumber(item.geo.rearExt) or 0) > 0) or (item.geoSource == "SWEPT_CHARGE_TTC")
					local predDistXZ = curDistXZ
					if (isPassThrough or isFighterOrPvp) and not item.fixedOriginCF and item.attacker then
						local dtPred = math.clamp(eta, 0, 0.25)
						local predShift = S.parry.predictVel and (getActorVel(item.attacker) * dtPred) or Vector3.zero
						if type(item.dashSchedule) == "table" and tcf.LookVector then
							local fAtt = Vector3.new(tcf.LookVector.X, 0, tcf.LookVector.Z)
							if fAtt.Magnitude > 0.05 then
								fAtt = fAtt.Unit
								local dDisp = evalDashSchedule(item.dashSchedule, now, now + dtPred)
								local vFwd = predShift:Dot(fAtt)
								if dDisp > 0 and dDisp > vFwd then
									predShift = predShift + fAtt * (dDisp - math.max(vFwd, 0))
								end
							end
						end
						local myPred = S.parry.predictVel and (myPos + hrp.AssemblyLinearVelocity * (dtPred * 0.80)) or myPos
						local attPred = tcf.Position + predShift
						local toPred = Vector3.new(attPred.X - myPred.X, 0, attPred.Z - myPred.Z)
						predDistXZ = toPred.Magnitude
						if isPassThrough and predDistXZ > 0.25 then
							minDot = math.min(minDot, lookUnit:Dot(toPred.Unit))
						elseif isFighterOrPvp and predDistXZ > 0.15 and curDistXZ < 3.5 and (item.dashSchedule == nil) then
							minDot = math.min(minDot, lookUnit:Dot(toPred.Unit))
						end
					end
					-- Point-blank PvP cross-up protection (curDistXZ < 2.35 or moving inside < 2.85 studs): roll-dodge if off CD!
					local mySpdXZ = hrp.AssemblyLinearVelocity and Vector3.new(hrp.AssemblyLinearVelocity.X, 0, hrp.AssemblyLinearVelocity.Z).Magnitude or 0
					local attVel = item.attacker and getActorVel(item.attacker) or Vector3.zero
					local attSpdXZ = Vector3.new(attVel.X, 0, attVel.Z).Magnitude
					local pointBlankCrossRisk = isFighterOrPvp and (item.geoSource == "PVP_COMBO" or item.geoSource == "PVP_MOVE" or item.geoSource == "PVP_CHARGED")
						and (curDistXZ < 2.35 or (curDistXZ < 2.85 and (mySpdXZ > 1.5 or attSpdXZ > 1.5)))
					local canTurn = mayTurnFor(item) -- the Block branch faces the attacker, keep Dodge for later
					if (minDot < ((cc.crossParry or 0.10) + 0.12) and not canTurn) or pointBlankCrossRisk then
						action = "Dodge"
						item.flankDodge = true
						item.fallback = pointBlankCrossRisk and (minDot >= ((cc.crossParry or 0.10) + 0.12)) and "Point-blank cross-up" or "Flank angle"
					end
				end
			end
		end

		local window = action == "Dodge" and dWin or pWin
		if waitForDefenseWindow(item, eta, window, action) then return false end
		local etaLeft = math.max(0, eta)
		local attLabel = getMobDisplayName(item.attacker)

		if action == "Dodge" then
			captureDefenseState(item, now, dWin, "Dodge")
			releaseBlock()
			-- CombatClient:4424,4458: server & tryDodge REJECT Dodge during M1 windup (text_4 == "basic" and now < v31) AND during Heavy Charge (inCritical/flag_3)!
			-- Must feint M1 windup ("Feint", "m1") or cancel Heavy Charge ("Charge", false) right before Dodge!
			local feintedDodge = false
			if localAttackKind == "m1" then
				feintedDodge = tryFeintCancelBeforeParry(char, cr, now) or false
			elseif localAttackKind == "heavy" and now < (tonumber(localAttackFeintUntil) or 0) then
				pcall(cr.FireServer, cr, "Charge", false)
				localAttackKind = nil
				localAttackFeintUntil = 0
				feintedDodge = true
			end
			local isCircleAoe = item.geo and (item.geo.shape == "circle" or item.geo.shape == "ring" or item.geo.shape == "sphere")
			local dDir = computeDodgeDir(char, item.attacker, item.fixedOriginCF, isCircleAoe)
			local usedNative = (not feintedDodge) and (type(LS.tryNativeDodge) == "function") and LS.tryNativeDodge(char, dDir) or false
			local ok = usedNative
			if not usedNative then
				ok = pcall(cr.FireServer, cr, "Dodge", dDir)
			end
			item.localOk = ok
			if not ok then
				item.skipReason = "Dodge request failed"
				return false
			end
			if not usedNative then
				LS.playDodgeAnim(char, dDir, cc.dodgeDuration)
			end
			-- Add +35ms ping-jitter safety margin on Dodge cooldown (prevents 1.79s early packet drops on server!)
			nextDodgeAt = now + cc.dodgeCooldown + 0.035
			nextDefense = now + 0.20
			PE.dodgingUntil   = math.max(PE.dodgingUntil or 0, now + cc.dodgeDuration + 0.05)
			PE.defendingUntil = math.max(PE.defendingUntil or 0, now + cc.dodgeDuration + 0.05)

			PE.totalDodges = PE.totalDodges + 1
			PE.pushLog("DEF_DDG", attLabel, item.source, { threat = item,
				animId = item.animId,
				hb = item.geoSource,
				dist = item.dist,
				note = isUnparryable and "Unparryable" or (overlapUnparryable and "OverlapDodge" or (item.flankDodge and "FlankDodge" or (isUnblockable and "Unblockable" or "Dodge"))),
			})
			notifyAP("Dodge", attLabel, item.source, etaLeft, isUnparryable and "Unparryable" or (item.flankDodge and "Flank" or (isUnblockable and "Unblockable" or nil)))
			return true
		else
			captureDefenseState(item, now, pWin, "Block")
			-- Extend existing guard / handle multi-boss flank (BackstabDodge when dot < 0.45)
			if blockingActive and not item.noAutoParry then
				local autoWin = item.autoParryWin or cc.autoParry
				local sameAtt = item.attacker and lastParryAttacker == item.attacker
				local parryConfirmed = (lastParrySuccessAt >= lastParryAt) and ((item.hitAt or now) <= (lastParrySuccessAt + autoWin))
				local sameChain = sameAtt and (now - lastParrySuccessAt) <= autoWin
				-- Hold guard across rapid multi-hit chains (Maelstrom 0.25s, Tempest/Cyclone 0.24s) even while server parry confirmation is in flight
				local chainRefAt = (lastParryHitAt > 0) and lastParryHitAt or lastParryAt
				local chainHoldWin = (item.chainMulti == true) and autoWin or math.max(cc.parryWindow - 0.03, 0.12)
				local withinFreshParry = sameAtt and item.isMulti and ((item.hitAt or now) <= (chainRefAt + chainHoldWin))
				if (parryConfirmed and (sameChain or (item.isMulti and sameAtt) or item.anyFacing)) or withinFreshParry then
					lastParryHitAt = math.max(lastParryHitAt, item.hitAt or now)
					blockReleaseAt = math.max(blockReleaseAt, (item.hitAt or now) + 0.08)
					PE.defendingUntil = math.max(PE.defendingUntil or 0, blockReleaseAt)
					return true
				end
				-- Different attacker hitting from flank/back while we are already blocking someone in front!
				local acf2 = guardOrigin(item)
				if acf2 and item.attacker ~= lastParryAttacker and not item.anyFacing then
					local toAtt2 = Vector3.new(acf2.Position.X - hrp.Position.X, 0, acf2.Position.Z - hrp.Position.Z)
					local flatLook = Vector3.new(hrp.CFrame.LookVector.X, 0, hrp.CFrame.LookVector.Z)
					if toAtt2.Magnitude > 0.2 and flatLook.Magnitude > 0.1 then
						local dot = flatLook.Unit:Dot(toAtt2.Unit)
						if dot < 0.45 then
							if (not isDeathblow) and canDodgeNow(char, now) then
								if waitForDefenseWindow(item, eta, dWin, "BackstabDodge") then return false end
								captureDefenseState(item, now, dWin, "BackstabDodge")
								releaseBlock()
								local dDir = computeDodgeDir(char, item.attacker, item.fixedOriginCF)
								local usedNativeD = (type(LS.tryNativeDodge) == "function") and LS.tryNativeDodge(char, dDir) or false
								local okD = usedNativeD
								if not usedNativeD then
									okD = pcall(cr.FireServer, cr, "Dodge", dDir)
								end
								item.localOk = okD
								if not okD then
									item.skipReason = "BackstabDodge request failed"
									return false
								else
									if not usedNativeD then
										LS.playDodgeAnim(char, dDir, cc.dodgeDuration)
									end
									nextDodgeAt = now + cc.dodgeCooldown
									nextDefense = now + 0.14
									PE.dodgingUntil   = math.max(PE.dodgingUntil or 0, now + cc.dodgeDuration + 0.05)
									PE.defendingUntil = math.max(PE.defendingUntil or 0, now + cc.dodgeDuration + 0.05)
									PE.totalDodges = PE.totalDodges + 1
									PE.pushLog("DEF_DDG", attLabel, item.source, { threat = item, animId = item.animId, hb = item.geoSource, dist = item.dist, note = "BackstabDodge" })
									notifyAP("Dodge", attLabel, item.source, etaLeft, "BackstabDodge")
									return true
								end
							elseif lastParrySuccessAt >= lastParryAt or lastParryHitAt == 0 or now >= (lastParryHitAt + 0.03) then
								lastParryAttacker = item.attacker
								if (not isUnblockable) and (item.hitAt or now) <= (lastParryAt + cc.parryWindow) then
									blockReleaseAt = math.max(blockReleaseAt, (item.hitAt or now) + 0.08)
									PE.defendingUntil = math.max(PE.defendingUntil or 0, blockReleaseAt)
									return true
								end
								releaseBlock()
							else
								-- Boss A hasn't landed yet & Dodge on CD: keep current guard on Boss A
								return false
							end
						end
					end
				end
				-- Only reuse active block if STILL inside active parryWindow (never hold an expired plain block into unblockables/Boss B!)
				if blockingActive and (item.hitAt or now) <= blockReleaseAt and (item.hitAt or now) <= (lastParryAt + cc.parryWindow) and (sameAtt or item.anyFacing) then
					return true
				end
				-- Release & re-parry strictly AFTER previous parry's impact passed (+30ms margin)
				if blockingActive then
					if lastParryHitAt == 0 or now >= (lastParryHitAt + 0.03) then
						releaseBlock()
					else
						return false
					end
				end
			elseif blockingActive and item.noAutoParry then
				-- Fresh parry required (SwordTempest / VenomTempest), but NEVER drop active block before Blow #1 lands at high ping!
				if lastParryHitAt > 0 and lastParryAttacker == item.attacker and now < (lastParryHitAt + 0.02) then
					return false
				end
				releaseBlock()
			end

			local stunAttr = char:GetAttribute("StunnedUntil")
			local isAttrStunned = type(stunAttr) == "number" and srvNow < stunAttr
			local isHitStunned = isAttrStunned or (now < (tonumber(localHitstunUntil) or 0))
			local feinted = false
			if not isHitStunned then
				if localAttackKind == "heavy" and now < (tonumber(localAttackFeintUntil) or 0) then
					-- CombatClient:2251: send ("Charge", false) + ("Feint") so server cancels heavy charge cleanly without heavyCooldown drop
					pcall(cr.FireServer, cr, "Charge", false)
					feinted = tryFeintCancelBeforeParry(char, cr, now) or true
					localAttackKind = nil
					localAttackFeintUntil = 0
				else
					feinted = tryFeintCancelBeforeParry(char, cr, now) or false
				end
			end
			local srvParryReady = tonumber(serverParryReadyAt) or 0
			local isHoldGuardInStun = isHitStunned and (now < srvParryReady) and (now >= relentlessUntil) and (not item.relentless) and (not item.deathblow)
			-- CombatClient:4204 vs 4254: "parry" arg is for StunnedUntil/stagger; plain hold-block while parryCooldown burns uses "hold"; normal parry sends true!
			local blockArg = isAttrStunned and "parry" or (isHoldGuardInStun and "hold" or true)
			if (not item.anyFacing) and mayTurnFor(item) then
				-- Farm faces its mob; the server only parries what is in front. The farm holds still until defendingUntil.
				local from = guardOrigin(item)
				if from then ClientCtx.setFlatFacing(char, from.Position) end
			end
			local ok = pcall(cr.FireServer, cr, "Block", blockArg)
			item.localOk = ok
			if not ok then
				item.skipReason = "Block request failed"
				return false
			end
			LS.playParryAnim(char, isHitStunned, cc.parryWindow)
			if feinted then
				PE.pushLog("FEINT_PARRY", attLabel, item.source, { note = "Feint->Parry" })
			end

			local holdSec = math.clamp((tonumber(S.parry.holdMs) or 210) / 1000, 0.14, cc.parryWindow + cc.tapBlock)
			local pingPad = math.clamp(((type(getLivePingSec) == "function") and getLivePingSec() or getPingSec()) * 0.50, 0.06, 0.32)
			blockingActive = true
			lastParryAt = now
			lastParryHitAt = item.hitAt or now
			lastParryAttacker = item.attacker

			blockReleaseAt = math.max(now + holdSec + pingPad * 0.5, (item.hitAt or now) + 0.10 + pingPad)
			if not item.noAutoParry then
				local nextChainAt = nil
				for _, q in ipairs(queue) do
					if q ~= item and not q.handled and q.chainMulti == true and q.attacker == item.attacker
						and not q.noAutoParry and not q.unparryable and not q.jumpOnly and not q.deathblow then
						local aWin = q.autoParryWin or cc.autoParry
						if q.hitAt > lastParryHitAt and q.hitAt <= (lastParryHitAt + aWin) and (not nextChainAt or q.hitAt < nextChainAt) then
							nextChainAt = q.hitAt
						end
					end
				end
				if nextChainAt then
					blockReleaseAt = math.max(blockReleaseAt, nextChainAt + 0.10 + pingPad)
				end
			end
			PE.defendingUntil = math.max(PE.defendingUntil or 0, blockReleaseAt)
			if not isHoldGuardInStun then
				local cdBase = isHitStunned and (cc.stunnedCd or cc.parryCooldown) or cc.parryCooldown
				-- +35ms ping-jitter margin on regular parries prevents sending parry 3ms early while server parryCooldown is at 1.197s < 1.200s (seq=209->210)!
				local jitterPad = isAttrStunned and 0 or 0.035
				nextParryAt = (now <= relentlessUntil or item.relentless) and now or (now + cdBase + (isHitStunned and 0 or jitterPad))
				serverParryReadyAt = (now <= relentlessUntil or item.relentless) and now or (now + cdBase + jitterPad)
			end
			nextDefense = now + 0.12
			blockSeqToken = blockSeqToken + 1
			local myTok = blockSeqToken

			PE.totalBlocks = PE.totalBlocks + 1
			PE.pushLog("DEF_BLK", attLabel, item.source, { threat = item,
				animId = item.animId,
				hb = item.geoSource,
				dist = item.dist,
				note = item.isMulti and "MultiParry" or (isHoldGuardInStun and "StunGuard" or (isHitStunned and "StunParry" or (isDeathblow and "DeathblowParry" or "Parry"))),
			})
			notifyAP("Parry", attLabel, item.source, etaLeft, isDeathblow and "Deathblow" or nil)

			task.delay(math.max(blockReleaseAt - now, 0.14), function()
				if isAliveEpoch() and blockSeqToken == myTok and os.clock() >= blockReleaseAt then
					releaseBlock()
				end
			end)
			return true
		end
	end

	-- ========================================================================
	-- 4. PRIORITY THREAT QUEUE & INGESTION
	-- ========================================================================
	local function nextCastKey(prefix)
		castRollNonce = castRollNonce + 1
		return tostring(prefix or "Cast") .. "#" .. tostring(castRollNonce)
	end

	-- 1 Parry Chance roll (1-100%) per incoming attack cast, shared across multi-hits & windup->motion refinements
	local function checkParryChance(item, now)
		if item.chancePass ~= nil then
			return item.chancePass
		end
		local pct = math.clamp(tonumber(S.parry and S.parry.parryChance) or 100, 1, 100)
		if pct >= 100 then
			item.chancePass = true
			return true
		end
		local attKey = item.attacker or "World"
		local castKey = item.attackCastKey
		if castKey ~= nil then
			local rec = swingChanceRolls[attKey]
			if rec and rec.key == castKey and now <= rec.expiresAt then
				item.chancePass = rec.pass
				return rec.pass
			end
		end
		local pass = (math.random() * 100) < pct
		if castKey ~= nil then
			local castSpan = math.max((item.hitAt or now) - now, 0) + 2.5
			swingChanceRolls[attKey] = {
				key = castKey,
				pass = pass,
				expiresAt = now + castSpan,
			}
		end
		item.chancePass = pass
		return pass
	end

	local function enqueueThreat(spec)
		if not S.parry.enabled or not isAliveEpoch() or not isLocalAlive() then return nil end
		local now = os.clock()
		local hitAt = tonumber(spec.hitAt)
		if not hitAt or hitAt < (now - 0.04) then
			PE.pushLog("SKIP", spec.attacker, spec.source, { stage = "ingest", hb = spec.geoSource, note = "Missing or stale deadline" })
			return nil
		end

		local hrp = getHRP()
		local originPos = (spec.fixedOriginCF and spec.fixedOriginCF.Position) or (spec.attacker and getActorCF(spec.attacker) and getActorCF(spec.attacker).Position)
		local dist = (hrp and originPos) and (hrp.Position - originPos).Magnitude or 0
		if dist > (tonumber(S.parry.range) or 95) + 125 then
			PE.pushLog("SKIP", spec.attacker, spec.source, { stage = "ingest", hb = spec.geoSource, note = "Outside queue range", dist = dist })
			return nil
		end

		-- Learned hit-time error (PE.Learn). Only for timings that are a fixed delay from the telegraph: anything that
		-- follows geometry, a projectile or a server clock is recomputed every frame or already exact.
		local learnKey, rawHitAt = nil, hitAt
		local learnBase = spec.learnKey or telegraphLearnKey or ((spec.animId and spec.animId ~= "-") and ("anim:" .. spec.animId) or nil)
		if learnBase and S.parry.autoLearn and typeof(spec.attacker) == "Instance"
			and not Players:GetPlayerFromCharacter(spec.attacker)
			and not (spec.sweep or spec.crack or spec.axeFlight or spec.ringSpeed or spec.waveSpeed or spec.whirlSweep
				or spec.lifePath or spec.projectile or spec.dashSchedule or spec.leapOriginPredict or spec.trample
				or spec.roofRain or spec.serverSynced or spec.isPlayerSkillWindup or spec.catalogMiss) then
			learnKey = learnBase .. "|" .. tostring(spec.source or "") .. (spec.hitIndex and ("#" .. spec.hitIndex) or "")
			hitAt = hitAt + PE.Learn.bias(learnKey)
		end

		-- Deduplicate same attacker + source within 0.08s; also absorb duplicate SERVER_AOE when authoritative MOBDATA/LEAP/RICOCHET arrives
		for i = #queue, 1, -1 do
			local q = queue[i]
			if q.attacker == spec.attacker then
				-- The ricochet's ground AoE (SERVER_AOE: exact centre and clock) arrives after the dive event. Fold it into the
				-- dive threat instead of pressing again: live Skyfall, a second Block 0.19 s after the first was refused.
				if q.geoSource == "RICOCHET_DIVE" and spec.geoSource == "SERVER_AOE" and type(spec.source) == "string"
					and tostring(q.source) == spec.source .. ":Dive" and math.abs(q.hitAt - hitAt) <= 0.45 then
					if not q.handled then
						q.hitAt = hitAt
						q.serverSynced = spec.serverSynced or q.serverSynced
						if spec.fixedOriginCF then q.fixedOriginCF = spec.fixedOriginCF end
					end
					q.landingCF = spec.fixedOriginCF or q.landingCF
					return q
				end
				if q.geoSource == "SERVER_AOE" and spec.geoSource == "RICOCHET_DIVE" and type(q.source) == "string"
					and tostring(spec.source) == q.source .. ":Dive" and math.abs(q.hitAt - hitAt) <= 0.45 then
					q.deathblow = q.deathblow or spec.deathblow
					q.relentless = q.relentless or spec.relentless
					return q
				end
				-- Trample alone has three fixed footfalls (MobData:10631-10650).
				-- #1 and #3 reuse the same foot; require both location and time.
				if spec.trample and q.trample and not q.handled and q.geoSource ~= spec.geoSource
					and math.abs(q.hitAt - hitAt) <= 0.45 then
					local volley = spec.hitIndex and spec or q
					local area = spec.hitIndex and q or spec
					-- Actor scale can lag the AoE. Compare in the server radius's scale.
					local scale = area.geo.range / volley.geo.range
					local foot = applyGeoOffsetCF(getActorCF(spec.attacker), {
						atLeft = volley.geo.atLeft * scale, atAhead = volley.geo.atAhead * scale,
					})
					if foot then
						local delta = foot.Position - area.fixedOriginCF.Position
						if delta.X^2 + delta.Z^2 <= 4^2 then
							q.source, q.geoSource, q.hitAt = area.source, area.geoSource, area.hitAt
							q.fixedOriginCF, q.geo = area.fixedOriginCF, area.geo
							q.hitIndex, q.isMulti, q.trample = volley.hitIndex, volley.hitIndex > 1, nil
							return q
						end
					end
				end
				-- One roof rain impact can arrive as both AoE and RoofVine.
				-- Keep catalog rules and the absolute impact clock (NeriusAoEFX:2887).
				if not q.handled and ((q.roofRain and spec.geoSource == "ROOF_VINE")
					or (spec.roofRain and q.geoSource == "ROOF_VINE"))
					and now - q.createdAt < 0.08 and math.abs(q.hitAt - hitAt) <= 0.45
					and q.geo.range == spec.geo.range and q.fixedOriginCF.Position == spec.fixedOriginCF.Position then
					if spec.roofRain then
						q.source, q.geoSource, q.phase = spec.source, spec.geoSource, spec.phase
						q.preferDodge, q.unblockable = spec.preferDodge, spec.unblockable
						q.roofRain = true
					else
						q.hitAt, q.serverSynced = hitAt, true
					end
					return q
				end
				if q.source == spec.source and q.hitIndex == spec.hitIndex and q.shotId == spec.shotId and q.ringServerTime == spec.ringServerTime and not (q.geoSource == "SERVER_AOE" and spec.geoSource == "MOBDATA") and math.abs(q.hitAt - hitAt) < 0.08 then
					local sameOrigin = (not q.fixedOriginCF) or (not spec.fixedOriginCF) or (q.fixedOriginCF.Position - spec.fixedOriginCF.Position).Magnitude <= ((spec.source == "StormCall" or spec.source == "Upthrust") and 0 or 4)
					local qStart = q.ringStartAt or q.waveStartAt
					local sStart = spec.ringStartAt or spec.waveStartAt
					local sameWave = (not qStart) or (not sStart) or math.abs(qStart - sStart) < 0.08
					if sameOrigin and sameWave then
						return q
					end
				end
				if not q.handled and q.geoSource == "SERVER_AOE" and spec.source == q.source
					and (spec.geoSource == "MOBDATA" or spec.geoSource == "MOBDATA_LEAP" or spec.geoSource == "MOBDATA_RICOCHET") and math.abs(q.hitAt - hitAt) <= 0.65 then
					-- Preserve the server center, radius and deadline in either event order.
					q.phase = spec.phase or q.phase
					if spec.jumpOnly then
						q.jumpOnly = true
					end
					if spec.relentless then
						q.relentless = true
					end
					if spec.whirlSweep and not q.whirlSweep then
						q.whirlSweep = { sweep = spec.whirlSweep.sweep, startAt = q.hitAt }
						local acfW = getActorCF(q.attacker) or q.fixedOriginCF
						if acfW and hrp then
							q.hitAt = q.whirlSweep.startAt + whirlSweepOffset(q.whirlSweep.sweep, acfW, hrp.Position)
						end
					end
					if spec.deathblow then
						q.deathblow, q.relentless = true, true
						q.preferDodge, q.unblockable, q.unparryable, q.forceDodge = false, false, false, false
					elseif not q.deathblow then
						for _, key in ipairs({"preferDodge", "unblockable", "unparryable", "forceDodge"}) do
							if spec[key] then q[key] = true end
						end
					end
					return q
				end
			end
		end

		nextSeq = nextSeq + 1
		local item = {
			seq               = nextSeq,
			attacker          = spec.attacker,
			source            = spec.source or "Attack",
			animId            = spec.animId or "-",
			hitIndex          = spec.hitIndex,
			shotId            = spec.shotId,
			trample           = spec.trample,
			roofRain          = spec.roofRain,
			projectile        = spec.projectile,
			catalogMiss       = spec.catalogMiss,
			phase             = spec.phase,
			geoSource         = spec.geoSource or "DEFAULT",
			attackKind        = spec.attackKind,
			geo               = spec.geo or { shape = "cone", range = 10, angle = 150, offset = 0 },
			fixedOriginCF     = spec.fixedOriginCF,
			lifePath          = spec.lifePath,
			sweep             = spec.sweep,
			whirlSweep        = spec.whirlSweep,
			crack             = spec.crack,
			axeFlight         = spec.axeFlight,
			ringSpeed         = spec.ringSpeed,
			ringBand          = spec.ringBand,
			ringStartAt       = spec.ringStartAt,
			ringServerTime    = spec.ringServerTime,
			ringInward        = spec.ringInward == true,
			ringStartR        = spec.ringStartR,
			waveSpeed         = spec.waveSpeed,
			waveReach         = spec.waveReach,
			waveArc           = spec.waveArc,
			waveFrom          = spec.waveFrom,
			waveStartAt       = spec.waveStartAt,
			hitAt             = hitAt,
			createdAt         = now,
			forceDodge        = spec.forceDodge == true,
			preferDodge       = spec.preferDodge == true,
			unblockable       = spec.unblockable == true,
			unparryable       = spec.unparryable == true,
			jumpOnly          = spec.jumpOnly == true,
			deathblow         = spec.deathblow == true,
			relentless        = spec.relentless == true,
			noAutoParry       = spec.noAutoParry == true,
			autoParryWin      = spec.autoParryWin,
			anyFacing         = spec.anyFacing == true,
			leapOriginPredict = spec.leapOriginPredict == true,
			serverSynced      = spec.serverSynced == true,
			isMulti           = spec.isMulti == true,
			chainMulti        = spec.chainMulti == true,
			dashSchedule      = spec.dashSchedule,
			dashOriginPos     = (type(spec.dashSchedule) == "table" and spec.dashSchedule[1] and (tonumber(spec.dashSchedule[1].t0) or math.huge) <= (now + 0.02)) and originPos or nil,
			attackCastKey     = spec.attackCastKey,
			isPlayerSkillWindup = spec.isPlayerSkillWindup == true,
			skillFirstAt      = spec.skillFirstAt,
			skillAlwaysAwaitMotion = spec.skillAlwaysAwaitMotion == true,
			holdExpiresAt     = spec.holdExpiresAt,
			dist              = dist,
			handled           = false,
			learnKey          = learnKey,
		}
		if learnKey then PE.Learn.predict(learnKey, spec.attacker, rawHitAt) end
		table.insert(queue, item)
		if #queue > 64 then
			table.sort(queue, function(a, b) return a.hitAt < b.hitAt or (a.hitAt == b.hitAt and a.seq < b.seq) end)
			local dropped = table.remove(queue, #queue)
			PE.pushLog("SKIP", dropped.attacker, dropped.source, { threat = dropped, stage = "capacity", note = "Queue full" })
			if dropped == item then return nil end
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

	local DETACHED_WORLD_SOURCES = {
		QUAKE_RING = true,
		NERIUS_RING = true,
		HAMMER_RING = true,
		NERIUS_LIFE_RING = true,
		POISON_WAVE = true,
		SPIN_DETONATE = true,
		BRAND_VEINS = true,
		SERVER_AOE = true,
		BOSS_DRIP = true,
		ROOF_VINE = true,
		ROOF_DROP = true,
		SPROUT_SOON = true,
		RING_ROT = true,
		PROJECTILE_TTC = true,
		INDOLENT_SNORE = true,
		NICHOLAS_CRACK = true,
		NICHOLAS_ICICLE = true,
		NICHOLAS_AXE_OUT = true,
		NICHOLAS_AXE_BACK = true,
		PVP_SPLASH = true,
		PVP_FAULTLINE = true,
		PVP_AFTERIMAGE = true,
		PVP_POTION_SPLASH = true,
		PVP_ROCKLINE = true,
	}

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

	-- NeriusFXClient:6664-6686,6704-6705,6896-6945. Use the 18-segment
	-- centerlines, not the cosmetic node jitter or a filled disk.
	local function rootContact(rot, t, x, z)
		local v = rot.vines
		local d = math.sqrt(x*x + z*z)
		if d < v.inner or d > rot.length then return false end
		local u = math.max(t - v.grow, 0)
		local s = math.min(u, v.spin)
		local omega = v.start + v.accel * s
		local turn = v.start * s + v.accel * s * s / 2 + omega * (u - s)
		local a = math.clamp(t < v.grow and t / v.grow or 1 - (u - v.spin) / v.retract, 0, 1)
		local reach = rot.length * a * a * (3 - 2 * a)
		if d > reach then return false end
		local half, segment = v.width / 2, rot.length / 18
		local first = math.max(0, math.floor((d - half) / segment))
		local last = math.min(18, math.ceil((d + half) / segment) + 1)
		for arm = 0, v.count - 1 do
			local yaw = rot.yaw + arm * 2 * math.pi / v.count + rot.sign * turn
			local px, pz
			for i = first, last do
				local theta = yaw - rot.sign * v.bend * omega * (i / 18)^2
				local r = math.min(i * segment, reach)
				local nx, nz = math.sin(theta) * r, math.cos(theta) * r
				if px then
					local dx, dz = nx - px, nz - pz
					local len2 = dx*dx + dz*dz
					local k = len2 > 0 and math.clamp(((x-px)*dx + (z-pz)*dz) / len2, 0, 1) or 0
					if (x-px-k*dx)^2 + (z-pz-k*dz)^2 <= half*half then return true end
				end
				if r >= reach then break end
				px, pz = nx, nz
			end
		end
		return false
	end

	-- Search only the current defense window, sampling at most half a width
	-- of tip travel per step. Recheck the player's position before dispatch.
	local function updateRoots(rot, hrp, now, window)
		if now < rot.startsAt then return end
		local pending = rot.pending
		if pending and not pending.handled and not table.find(queue, pending) then
			rot.pending, pending = nil, nil
		end
		if pending and pending.handled then
			rot.readyAt = pending.hitAt + rot.again
			rot.pending, pending = nil, nil
		end
		local lo, hi = math.max(now, rot.readyAt or now), math.min(now + window, rot.endsAt)
		if lo > hi then return end
		local v = rot.vines
		local omega = math.abs(v.start) + math.abs(v.accel) * v.spin
		local speed = (omega + math.abs(v.bend * v.accel)) * rot.length
		local vel = S.parry.predictVel and hrp.AssemblyLinearVelocity or Vector3.new()
		local steps = math.ceil((hi - lo) * (speed + vel.Magnitude) * 2 / v.width)
		steps = math.clamp(steps, 1, 128) -- bound per-frame work on extreme velocities
		local pos = hrp.Position - rot.center
		local hit
		for i = 0, steps do
			local at = lo + (hi - lo) * i / steps
			if rootContact(rot, at - rot.startsAt, pos.X + vel.X * (at-now), pos.Z + vel.Z * (at-now)) then
				hit = at
				break
			end
		end
		if not hit then
			if pending then
				cancelAttackerThreats(rot.handle, nil, "BOSS_WHIRL_TICK")
				rot.pending = nil
			end
		elseif pending then
			pending.hitAt = hit
		else
			rot.pending = enqueueThreat({
				attacker = rot.handle, source = rot.source, phase = rot.phase, geoSource = "BOSS_WHIRL_TICK",
				fixedOriginCF = CFrame.new(rot.center), geo = { shape = "target", range = rot.length, width = v.width },
				hitAt = hit, serverSynced = true, relentless = true, isMulti = true,
				autoParryWin = rot.autoParryWin, anyFacing = true,
			})
		end
	end

	-- Cancel superseded melee/windup threats on a new Telegraph while keeping detached in-flight world hazards alive
	local function cancelWindupThreats(attacker)
		if not attacker then return end
		for i = #queue, 1, -1 do
			local q = queue[i]
			if q.attacker == attacker and not DETACHED_WORLD_SOURCES[q.geoSource] then
				if not q.handled then
					PE.pushLog("SKIP", attacker, q.source, { threat = q, stage = "superseded", hb = q.geoSource, note = "New Telegraph" })
				end
				table.remove(queue, i)
			end
		end
	end

	local function cancelByGeoSourceSet(sourceSet, attackerOpt)
		for i = #queue, 1, -1 do
			local q = queue[i]
			if sourceSet[q.geoSource] and (not attackerOpt or q.attacker == attackerOpt) then
				table.remove(queue, i)
			end
		end
	end

	-- Wire Universal AnimationTrack callback from 03_anim_catalog.lua
	PE.onAnimPlay = function(track, actor)
		if not actorAllowed(actor) then return end
		local resolved, reason = PE.resolveAnimTrack(track, actor)
		if not resolved then
			if reason then
				PE.pushLog("SKIP", actor, track.Name, { note = reason, animId = PE.extractAnimDigits(track.Animation.AnimationId) })
			end
			return
		end

		local now = os.clock()
		local castKey = nextCastKey("Anim:" .. tostring(resolved.animId))
		for idx, eta in ipairs(resolved.hitETAs) do
			enqueueThreat({
				attacker      = actor,
				source        = resolved.animName,
				animId        = resolved.animId,
				attackCastKey = castKey,
				geoSource     = resolved.sourceKind,
				geo           = { shape = "cone", range = resolved.range, angle = 150, offset = 0 },
				hitAt         = now + eta,
				unblockable   = resolved.unblockable,
				forceDodge    = resolved.unblockable,
				hitIndex      = idx,
				isMulti       = #resolved.hitETAs > 1 or idx > 1,
			})
		end
	end

	-- ========================================================================
	-- 5. LIVE GAME REMOTE THREAT LISTENERS (ALL 18 MOB/BOSS KINDS + FULL PVP + CLASH/PIN)
	-- ========================================================================
	-- A charge-start event supersedes the forecast. Never postpone an imminent contact.
	local function syncChargeStart(ch, now, duration)
		local q = ch.pendingThreat
		if q and not q.handled and q.hitAt >= now - 0.05 then
			local early = math.max(ch.startsAt - now, 0)
			q.hitAt = math.max(now, q.hitAt - early)
		elseif q and not q.handled then
			ch.hitFired, ch.pendingThreat = false, nil
		end
		ch.startsAt, ch.endsAt = now, now + duration + 0.1
	end

	-- NPCSwing has no move ID. Only suppress nearby melee candidates for the same actor.
	local function canCoverReactiveSwing(item)
		local shape = item.geo and item.geo.shape
		return not item.jumpOnly and (shape == "lane" or shape == "box" or shape == "cone")
			and (item.attackKind == nil or item.attackKind == "melee")
			and not DETACHED_WORLD_SOURCES[item.geoSource]
	end

	local function swingAlreadyCovered(handle, now, threats, seen, inside)
		local previous = seen[handle]
		if previous and math.abs(previous - now) <= 0.12 then return true end
		for _, q in ipairs(threats) do
			local eta = q.hitAt - now
			if q.attacker == handle and not q.handled and canCoverReactiveSwing(q)
				and eta >= -0.05 and eta <= 0.12 and inside(q, math.max(eta, 0)) then
				return true
			end
		end
		return false
	end

	local function handleCombatEvent(evName, ...)
		if not isAliveEpoch() then return end
		local now = os.clock()
		local rem = LS.getRemotes()
		local cr = rem and rem.CombatRequest
		local args = { ... }
		telegraphLearnKey = nil

		-- A. Auto Clash & Auto Pin (Bosses & PvP — supports both Ring QTE {start,lap,arcs} & Classic Mash Clash!)
		if evName == "ClashStart" then
			local char = getChar()
			local a1, a2 = args[1], args[2]
			local isMe1 = (char and a1 == char) or (a1 == LocalPlayer)
			local isMe2 = (char and a2 == char) or (a2 == LocalPlayer)
			if isMe1 or isMe2 then
				if activeClash and os.clock() < activeClashEndsAt then return end
				local foe = isMe1 and a2 or a1
				local clashDur = math.clamp(tonumber(args[3]) or 5.5, 0.8, 12.0)
				activeClash = true
				activeClashFoe = foe
				activeClashEndsAt = os.clock() + clashDur + 0.8
				PE.activeClash = true
				-- Clear block state locally ONLY (never FireServer("Block", false) when ClashStart arrives, matching CombatClient.stopBlock!)
				blockingActive = false
				lastParrySuccessAt = -10
				blockSeqToken = blockSeqToken + 1
				cancelAttackerThreats(resolveMobHandle(foe) or foe, "ClashStart")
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
						local fromIdx = (isMe1 and type(ringData.from) == "number") and math.max(1, math.floor(ringData.from)) or 1
						local ringStartSrv = (type(ringData.start) == "number") and ringData.start or 0
						local clashQueue = {}
						for i = fromIdx, #ringData.arcs do
							local arc = ringData.arcs[i]
							if type(arc) == "table" and type(arc[1]) == "number" then
								clashQueue[#clashQueue + 1] = {
									pass = arc[1],
									half = math.max(tonumber(arc[2]) or 0.03, 0.015),
								}
							end
						end
						local qIdx = 1
						local hud = LS.ccMod("CombatHUD")
						local safetyEnd = os.clock() + clashDur + 1.0
						clashConn = RunService.RenderStepped:Connect(function()
							if (not isAliveEpoch()) or (not activeClash) or clashToken ~= myToken or os.clock() > safetyEnd or qIdx > #clashQueue then
								if clashConn then
									pcall(clashConn.Disconnect, clashConn)
									clashConn = nil
								end
								return
							end
							if not (S.parry.enabled and S.parry.autoClash) then return end
							local cur = clashQueue[qIdx]
							local nowSrv = Workspace:GetServerTimeNow()
							local lead = math.min(cur.half * 0.35, 0.018)
							if nowSrv >= math.max(cur.pass - lead, ringStartSrv) then
								local pressT = math.clamp(nowSrv, math.max(ringStartSrv, cur.pass - cur.half * 0.5), cur.pass + cur.half * 0.5)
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
						local clashQueue = {}
						for _, bTime in ipairs(ringData) do
							if type(bTime) == "number" then
								clashQueue[#clashQueue + 1] = bTime
							end
						end
						local qIdx = 1
						local hud = LS.ccMod("CombatHUD")
						clashConn = RunService.RenderStepped:Connect(function()
							if (not isAliveEpoch()) or (not activeClash) or clashToken ~= myToken or qIdx > #clashQueue then
								if clashConn then
									pcall(clashConn.Disconnect, clashConn)
									clashConn = nil
								end
								return
							end
							if not (S.parry.enabled and S.parry.autoClash) then return end
							local nowSrv = Workspace:GetServerTimeNow()
							if nowSrv >= (clashQueue[qIdx] - 0.015) then
								local pressT = clashQueue[qIdx]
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
						task.spawn(function()
							local endT = os.clock() + clashDur + 0.3
							while isAliveEpoch() and activeClash and clashToken == myToken and S.parry.enabled and S.parry.autoClash and os.clock() < endT do
								pcall(cr.FireServer, cr, "ClashPress")
								task.wait(0.06)
							end
						end)
					end
					PE.pushLog("CLASH", foe, "ClashStart", { note = (type(ringData) == "table" and type(ringData.arcs) == "table") and ("RingQTE x" .. tostring(#ringData.arcs) .. " from=" .. tostring(ringData.from or 1)) or "MashClash" })
				end
			end
			return
		end
		if evName == "ClashMark" then
			return
		end
		if evName == "ClashEnd" then
			-- Verify participant/foe belongs to OUR active clash (resolving handles/models) so teammates ending their clash never cross-kill ours!
			if not activeClash then return end
			local char = getChar()
			local foe, participants = args[1], args[2]
			local activeH = activeClashFoe and (resolveMobHandle(activeClashFoe) or activeClashFoe) or nil
			local foeH = foe and (resolveMobHandle(foe) or foe) or nil
			local mine = (char and foe == char) or (foe == LocalPlayer) or (activeH ~= nil and foeH == activeH)
			if (not mine) and char and type(participants) == "table" then
				for _, p in ipairs(participants) do
					local pH = resolveMobHandle(p) or p
					if p == char or p == LocalPlayer or (activeH ~= nil and pH == activeH) then
						mine = true
						break
					end
				end
			end
			if not mine and activeClashFoe ~= nil then return end
			activeClash = false
			activeClashFoe = nil
			activeClashEndsAt = 0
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
				PE.activePin = true
				releaseBlock()
				if S.parry.enabled and S.parry.autoPin then
					PE.pushLog("PIN", args[2], "PinStart", { note = "AutoPin" })
				end
			end
			return
		end
		if evName == "PinEnd" then
			local char = getChar()
			if char and args[2] == char then
				activePin = false
				PE.activePin = false
			end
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
			if S.parry.autoLearn then PE.Learn.resolve(resolveMobHandle(att) or att, now) end
			local attLabel = getMobDisplayName(att)
			local outcome = PE.matchOutcome(att, now, res)
			local dHit, fDeg = measureActorGeometry(att, nil)
			if dHit then outcome.dist = dHit end
			if fDeg then outcome.facingDeg = fDeg end
			if tonumber(info.damage) then outcome.damage = math.floor(tonumber(info.damage) * 10 + 0.5) / 10 end
			local lastDefendedAnimId = outcome.animId ~= "-" and outcome.animId or nil

			-- Purge any unhandled direct swing from this attacker that ALREADY landed so it never fires a late post-HIT parry burning 1.2s CD!
			if att ~= nil then
				for i = #queue, 1, -1 do
					local q = queue[i]
					if not q.handled and q.attacker == att and not DETACHED_WORLD_SOURCES[q.geoSource] and q.hitAt <= (now + 0.09) then
						PE.pushLog("SKIP", q.attacker, q.source, { threat = q, hb = q.geoSource, stage = "expired", note = "Landed before defense: " .. tostring(q.skipReason or "not evaluated") })
						table.remove(queue, i)
					end
				end
			end

			if res == "parried" then
				localHitstunUntil = math.min(localHitstunUntil, now)
				localGankEscapeUntil = math.min(localGankEscapeUntil, now)
				localBlockStunUntil = math.min(localBlockStunUntil, now)
				PE.perfectBlocks = PE.perfectBlocks + 1
				lastParrySuccessAt = now
				nextParryAt = 0
				serverParryReadyAt = 0
				nextDefense = 0
				local cc = getCombatConsts()
				local rel = type(info.relentless) == "number" and info.relentless or cc.relentless
				if info.relentless then
					relentlessUntil = now + rel
				end
				-- Only hold block across chained parryable threats actually hitting us (never across jumpOnly/unparryable/out-of-range!)
				local hasChain = false
				local nextChainAtt = nil
				for _, q in ipairs(queue) do
					local qAuto = q.autoParryWin or cc.autoParry
					if not q.handled and not q.noAutoParry and not q.jumpOnly and not q.unparryable
						and q.hitAt > now and (q.hitAt - now) <= qAuto
						and threatInside(q, math.max(q.hitAt - now, 0))
					then
						hasChain = true
						nextChainAtt = q.attacker
						break
					end
				end
				if hasChain and nextChainAtt then
					lastParryAttacker = nextChainAtt
				end
				if not hasChain then
					releaseBlock()
					PE.defendingUntil = math.min(PE.defendingUntil or 0, now) -- answered: Auto Farm may swing before the next attack
				end
				if lastDefendedAnimId then PE.recordOutcome(lastDefendedAnimId, "PARRY", 0) end
				PE.pushLog("PARRY", att, info.skill or "Melee", outcome)

				if (not hasChain) and S.parry.enabled and S.parry.autoCounter and not (S.blatant ~= nil and S.blatant.attachEnabled == true) and not isFriendlyOrDead(att) and cr then
					local attHandle = resolveMobHandle(att) or att
					if typeof(attHandle) == "Instance" and (attHandle:GetAttribute("Warded") == true or attHandle:GetAttribute("Burrowed") == true) then
						return
					end
					local pSec = (PE.lastPingMs or 50) / 1000
					local counterDelay = math.clamp(pSec * 0.65 + 0.06, 0.095, 0.45)
					task.delay(counterDelay, function()
						if (not isAliveEpoch()) or (not S.parry.enabled) or (not S.parry.autoCounter) or (S.blatant ~= nil and S.blatant.attachEnabled == true) then return end
						if activeClash or activePin or blockingActive or ClientCtx.isTeleportCharging() then return end
						if isFriendlyOrDead(att) then return end
						local ah = resolveMobHandle(att) or att
						if typeof(ah) == "Instance" and (ah:GetAttribute("Warded") == true or ah:GetAttribute("Burrowed") == true) then
							return
						end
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
						-- Skip counter if another mob/boss attack or charge lands during our swing, OR if Feint is on CD while 2+ enemies surround us!
						local chkNow = os.clock()
						local guardWin = math.max(0.75, moveTotal + 0.28 + effectivePingComp())
						if type(PE.getSoonestIncomingEta) == "function" and PE.getSoonestIncomingEta(guardWin) ~= nil then
							return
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
						-- Re-check incoming threats & defense state AFTER waiting so we never swing into a newly telegraphed attack!
						if activeClash or activePin or blockingActive or os.clock() < (PE.jumpingUntil or 0) then
							return
						end
						if type(PE.getSoonestIncomingEta) == "function" and PE.getSoonestIncomingEta(guardWin) ~= nil then
							return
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
						observed.counter = os.clock()
						pcall(cr.FireServer, cr, "Attack", "Combo1", dir.Unit, seq)
						LS.playAttackAnim(ch, "Combo1", 1)
					end)
				end
			elseif res == "dodged" then
				localHitstunUntil = math.min(localHitstunUntil, now)
				localGankEscapeUntil = math.min(localGankEscapeUntil, now)
				localBlockStunUntil = math.min(localBlockStunUntil, now)
				if info.perfect then
					PE.perfectDodges = PE.perfectDodges + 1
					PE.pushLog("PERFECT_DODGE", att, info.skill or "Dodge", outcome)
				else
					PE.pushLog("EVADE", att, info.skill or "Dodge", outcome)
				end
				if lastDefendedAnimId then PE.recordOutcome(lastDefendedAnimId, "DODGE", 0) end
			elseif res == "blocked" then
				-- CombatClient:6885-6891: plain Block clears 1v1 hitstun, inflicts blockStun (~0.20s), and MUST release guard unless a rapid multi-hit chain follows (prevents C4 GuardBreak ragdoll!)
				localHitstunUntil = math.min(localHitstunUntil, now)
				local ccCfg = LS.shared("CombatConfig")
				local bStun = 0.22
				if ccCfg and type(ccCfg.blockStunFor) == "function" and typeof(att) == "Instance" then
					local po = LS.shared("PlayerOf")
					local plAtt = (po and type(po.character) == "function" and po.character(att)) or (Players and Players:GetPlayerFromCharacter(att))
					local wTypeAtt = (plAtt and plAtt:GetAttribute("WeaponType")) or att:GetAttribute("WeaponType")
					local okBs, bsVal = pcall(ccCfg.blockStunFor, wTypeAtt)
					if okBs and type(bsVal) == "number" then bStun = bsVal end
				end
				localBlockStunUntil = math.max(localBlockStunUntil, now + bStun)
				local hasRapidChain = false
				for _, q in ipairs(queue) do
					if not q.handled and q.attacker == att and q.chainMulti == true and not q.unblockable and not q.unparryable and q.hitAt > now and (q.hitAt - now) <= 0.30 then
						hasRapidChain = true
						break
					end
				end
				if not hasRapidChain and blockingActive then
					releaseBlock()
				end
				PE.pushLog("BLOCK", att, info.skill or "Block", outcome)
			elseif res == "hit" then
				PE.totalMisses = PE.totalMisses + 1
				local stunSec = tonumber(info.stun)
				if stunSec and stunSec > 0 then
					localHitstunUntil = math.max(localHitstunUntil, now + stunSec)
					if info.gank == true then
						localGankEscapeUntil = localHitstunUntil
					end
					if info.interrupted == true then
						localUnfeintableLockUntil = 0
						localSwingEndAt = 0
						localAttackKind = nil
						localAttackFeintUntil = 0
					end
					-- CombatClient:6938-6956: taking a stunned hit cancels local charge & block on server,
					-- WITHOUT resetting server parryCooldown (`serverParryReadyAt` stays intact while `nextParryAt` allows StunGuard on blockable C2!)
					if localAttackKind == "heavy" then
						localAttackKind = nil
						localAttackFeintUntil = 0
					end
					if blockingActive then
						blockingActive = false
						blockSeqToken = blockSeqToken + 1
						nextParryAt = math.min(nextParryAt, now + 0.18)
					end
				end
				if lastDefendedAnimId then PE.recordOutcome(lastDefendedAnimId, "HIT", -0.04) end
				outcome.note = info.guardBreak and "GuardBreak" or nil
				PE.pushLog("HIT", att, info.skill or "Hit", outcome)
			end
			return
		end

		if evName == "Refused" and (args[1] == "Attack" or args[1] == "Skill") then
			-- The swing never started on the server, so nothing holds the guard.
			localAttackKind, localAttackFeintUntil = nil, 0
			localUnfeintableLockUntil, localSwingEndAt = 0, 0
			return
		end

		if not S.parry.enabled or not isLocalAlive() then return end

		if evName == "NPCFeint" or evName == "Feint" or evName == "Cancel" or evName == "DodgeCancel" then
			local actor = resolveMobHandle(args[1]) or args[1]
			if actor then activeSkillCastKeys[actor] = nil end
			if S.parry.skipFeints or evName == "DodgeCancel" or (evName == "Cancel" and activeWhirls[actor] and activeWhirls[actor].vines) then
				if evName == "Feint" or evName == "DodgeCancel" then
					cancelWindupThreats(actor)
				else
					cancelAttackerThreats(actor, evName)
				end
			end
			return
		end

		if evName == "PhantomStep" then
			local actor, _, toCF = args[1], args[2], args[3]
			if actor and typeof(toCF) == "CFrame" then
				phantomStepPos[actor] = { cf = toCF, untilAt = now + 0.25 }
			end
			return
		end

		if evName == "Stagger" or evName == "Break" or evName == "Shatter" then
			local actor = resolveMobHandle(args[1]) or args[1]
			if actor then activeSkillCastKeys[actor] = nil end
			cancelAttackerThreats(actor, evName)
			return
		end

		-- C0. Ricochet dive (Illfang HelmSplitter / Skyfall deathblow). MobClient:6269-6292:
		--   ("RicochetMark", mob, player, seconds) puts a ring on the target that follows it for `seconds`,
		--   ("Ricochet", mob, kickPos, kickKey, isDive) starts each wall kick, and with isDive the dive onto the marked player.
		-- Live 2026-12-23: the Telegraph forecast pressed Skyfall 4.3 s early and the real dive (240 damage) went unanswered.
		if evName == "RicochetMark" or evName == "Ricochet" then
			local isMark = evName == "RicochetMark"
			if isMark and args[2] ~= LocalPlayer then return end
			if (not isMark) and args[4] ~= true then return end -- wall kicks do not land on us
			local handle = resolveMobHandle(args[1]) or args[1]
			if typeof(handle) ~= "Instance" or not actorAllowed(handle) then return end
			local mobId = handle:GetAttribute("MobId")
			local isFP = handle:GetAttribute("FinalPhase") == true
			local hist = PE.attackHist[handle]
			-- the dive belongs to the last ricochet telegraphed (Skyfall or HelmSplitter), not to whatever came after it
			local atkId = hist and (hist.lastRicochet or hist.lastAtk)
			local atk = (type(mobId) == "string" and atkId) and PE.getMobAttack(mobId, atkId, isFP) or nil
			if not (atk and atk.kind == "ricochet") then
				atk, atkId = nil, nil
				for id, a in pairs(PE.getMobAttackMap(mobId, isFP) or {}) do
					if a.kind == "ricochet" and (not atk or (a.deathblow or 0) > (atk.deathblow or 0)) then atk, atkId = a, id end
				end
			end
			if not atk then return end
			local dive = (atk.diveTime and atk.diveTime > 0) and atk.diveTime or 0.5
			-- Live 2026-12-23 (Skyfall): the hit landed 0.61 s after the dive event = perch 0.15 + diveTime 0.45.
			local fall = (tonumber(atk.perch) or 0) + dive
			local hitAt = isMark and (now + (tonumber(args[3]) or 1.2) + fall) or (now + fall)
			cancelByGeoSourceSet({ RICOCHET_DIVE = true }, handle)
			local hrp = getHRP()
			local defScale = (tonumber(atk.defScale) and atk.defScale > 0) and atk.defScale or 1
			local relScale = (tonumber(handle:GetAttribute("Scale")) or 1) / defScale
			local isDb = atk.deathblow ~= nil
			enqueueThreat({
				phase         = atk.phase,
				attacker      = handle,
				source        = atkId .. ":Dive",
				geoSource     = "RICOCHET_DIVE",
				-- the dive lands on the marked player; guardOrigin still faces the boss
				geo           = { shape = "circle", range = math.max((atk.radius or 14) * relScale, 14), offset = 0, ignoreY = true },
				fixedOriginCF = hrp and hrp.CFrame or nil,
				hitAt         = hitAt,
				deathblow     = isDb,
				relentless    = isDb or atk.relentless == true,
				unparryable   = (not isDb) and atk.unparryable == true,
				unblockable   = (not isDb) and atk.unblockable == true,
				preferDodge   = (not isDb) and atk.unparryable == true,
				forceDodge    = (not isDb) and atk.unparryable == true,
			})
			PE.pushLog("INGEST", handle, atkId .. ":Dive", { note = isMark and ("Mark " .. tostring(args[3]) .. "s") or "Dive", hb = "RICOCHET_DIVE" })
			return
		end

		-- C. Mob, Boss & Dummy Telegraph: ("Telegraph", mobHandle, windupSec, tellStr, extraHoldSec, attackIdOrAimVec)
		if evName == "Telegraph" then
			local rawMob, windup, extraHold, attackIdOrAim = args[1], args[2], args[4], args[5]
			local handle = resolveMobHandle(rawMob) or rawMob
			if not actorAllowed(handle) or type(windup) ~= "number" then return end

			local attackId  = (type(attackIdOrAim) == "string" and attackIdOrAim ~= "") and attackIdOrAim or nil
			local mobId     = handle:GetAttribute("MobId")
			local isFP      = handle:GetAttribute("FinalPhase") == true
			local atk       = (type(mobId) == "string" and attackId and type(PE.getMobAttack) == "function")
				and PE.getMobAttack(mobId, attackId, isFP)
				or ((type(mobId) == "string" and attackId and PE.mobAttackDb[mobId]) and PE.mobAttackDb[mobId][attackId] or nil)
			local moveLabel = attackId or (typeof(attackIdOrAim) == "Vector3" and "DummyStrike") or "MobAttack"

			-- Telegraph has no arm geometry. Only VineSpin may start this clock.
			if atk and atk.kind == "vinespin" and neriusF3(handle) then return end
			if type(mobId) == "string" and attackId then
				telegraphLearnKey = mobId .. "/" .. attackId .. (isFP and "/FP" or "")
				task.defer(function() telegraphLearnKey = nil end) -- never leaks into later callers
			end

			-- Cancel any superseded non-detached windup/combo hits from this attacker (e.g. SwordTempest/VenomTempest reprisal!)
			cancelWindupThreats(handle)
			if activeCharges[handle] and (floorOneChargeActor(mobId) or floor35Actor(mobId)) then
				activeCharges[handle] = nil
			end

			-- Skip feints and non-damaging roars/summons (call, stalks without lifeRings, damage=0)
			if S.parry.skipFeints and atk and atk.feint then
				PE.pushLog("SKIP", handle, moveLabel, { note = "Feint" })
				return
			end
			if S.parry.skipZeroDamage and atk and atk.nonDamaging then
				PE.pushLog("SKIP", handle, moveLabel, { note = "ZeroDmg" })
				return
			end

			local totalWindup = windup + (type(extraHold) == "number" and extraHold or 0)
			if type(mobId) == "string" and attackId then
				PE.noteAttackStart(handle, mobId, attackId, now, now + totalWindup)
				if atk and atk.kind == "ricochet" then PE.attackHist[handle].lastRicochet = attackId end
			end

			-- 4-way defense flags (BestiaryWindow:1549-1600):
			local isDeathblow   = atk ~= nil and atk.deathblow ~= nil
			local isUnparryable = atk ~= nil and not atk.jumpOnly and atk.parryable == false
			local isPreferDodge = isUnparryable
			local isUnblockable = (not isDeathblow) and (isPreferDodge or (atk and atk.unblockable == true) or false)

			local scale = tonumber(handle:GetAttribute("Scale")) or 1
			local defScale = (atk and tonumber(atk.defScale) and atk.defScale > 0) and atk.defScale or 1
			local relScale = scale / defScale
			local frontExt, backExt = getMobBodyExtents(handle)
			local atLeft  = (atk and atk.atLeft or 0) * relScale
			local atAhead = (atk and atk.atAhead or 0) * relScale
			local isRelentless = atk and atk.relentless or false
			local noAutoP = atk and atk.noAutoParry or false
			local autoPWin = atk and atk.autoParry or nil
			local anyFace = atk and atk.anyFacing == true or false

			-- 1. Tempest multi-step boss choreography (Nerius SwordTempest 12 blows / NephilaRegina VenomTempest 11 steps)
			-- Always parryable (relentless=true, noAutoParry=true) — never burn Dodge!
			if atk and atk.kind == "tempest" and type(atk.tempest) == "table" then
				local tp = atk.tempest
				local spinRad = (type(tp.spin) == "table" and tonumber(tp.spin.radius)) or 52
				if type(tp.crash) == "table" and type(tp.crash.at) == "number" then
					enqueueThreat({
						phase = atk and atk.phase,
						attacker          = handle,
						source            = moveLabel .. ":Crash",
						geoSource         = "BOSS_TEMPEST",
						geo               = { shape = "circle", range = (tonumber(tp.crash.radius) or 16) * relScale, offset = 0, ignoreY = true },
						hitAt             = now + tp.crash.at,
						unblockable       = isUnblockable,
						preferDodge       = false,
						unparryable       = false,
						relentless        = true,
						noAutoParry       = noAutoP,
						leapOriginPredict = true,
					})
				end
				for sIdx, step in ipairs(tp.steps or {}) do
					local baseAt = tonumber(step.at) or 0
					for bIdx, bl in ipairs(step.blows or {}) do
						local tOff = tonumber(bl.t) or 0.2
						local stepGeo
						local isLeapStep = false
						if bl.spin then
							stepGeo = { shape = "circle", range = spinRad * relScale, offset = 0, ignoreY = true }
						elseif bl.land then
							stepGeo = { shape = "circle", range = (step.leap and tonumber(step.leap.radius) or 16) * relScale, offset = 0, ignoreY = true }
							isLeapStep = true
						else
							stepGeo = { shape = "lane", range = (atk.range or 24) * relScale + frontExt, width = (atk.width or 28) * relScale, offset = 0, ignoreY = true }
						end
						enqueueThreat({
							phase = atk and atk.phase,
							attacker          = handle,
							source            = moveLabel .. "#" .. sIdx .. "." .. bIdx,
							geoSource         = "BOSS_TEMPEST",
							geo               = stepGeo,
							hitAt             = now + baseAt + tOff,
							unblockable       = isUnblockable,
							preferDodge       = false,
							unparryable       = false,
							relentless        = true,
							noAutoParry       = noAutoP,
							leapOriginPredict = isLeapStep,
							isMulti           = true,
						})
					end
				end
				return
			end

			-- 2. Continuous Charge / LogRoll (register for 2D XZ swept-capsule TTC from snout frontExt!)
			if atk and (atk.kind == "charge" or atk.kind == "logroll") then
				local dur = (atk.duration and atk.duration > 0) and atk.duration or (atk.roll and tonumber(atk.roll.time)) or 0.8
				local spd = (atk.speed and atk.speed > 0) and atk.speed or (atk.roll and tonumber(atk.roll.speed)) or 42
				local wid = ((atk.kind == "logroll" and atk.roll and tonumber(atk.roll.to)) or atk.width or 7) * relScale
				local chargeRec = {
					phase = atk.phase,
					handle      = handle,
					source      = moveLabel,
					width       = wid,
					speed       = spd,
					frontExt    = frontExt,
					startsAt    = now + totalWindup,
					endsAt      = now + totalWindup + dur + 0.15,
					unblockable = isUnblockable,
					unparryable = isUnparryable,
					preferDodge = isPreferDodge,
					hitFired    = false,
				}
				activeCharges[handle] = chargeRec
				PE.pushLog("INGEST", handle, moveLabel, { hb = "SWEPT_CHARGE_TTC", note = string.format("Charge in %.2fs for %.2fs at %d, width %.0f", totalWindup, dur, spd, wid) })
				-- Charge with finisher swing (e.g. Illfang Phase 2 LungeThrust: swing={top=14, range=34, width=60})
				if type(atk.swing) == "table" then
					enqueueThreat({
						phase = atk and atk.phase,
						attacker    = handle,
						source      = moveLabel .. ":Swing",
						geoSource   = "MOBDATA_CHARGE_SWING",
						geo         = { shape = "lane", range = (tonumber(atk.swing.range) or 34) * relScale + frontExt, width = (tonumber(atk.swing.width) or 60) * relScale, offset = 0, ignoreY = true },
						hitAt       = now + totalWindup + dur,
						forceDodge  = isUnparryable,
						preferDodge = isPreferDodge,
						unblockable = isUnblockable,
						unparryable = isUnparryable,
					})
				end
				return
			end

			-- 3. Whirl / VineSpin continuous multi-parry aura (pre-enqueued in RenderStepped before parryOpenWindow!)
			if atk and (atk.kind == "whirl" or atk.kind == "vinespin") then
				local rad = (atk.kind == "vinespin") and 110 or ((atk.whirl and tonumber(atk.whirl.radius)) or 16) * relScale
				local again = (atk.whirl and tonumber(atk.whirl.again)) or (atk.vines and tonumber(atk.vines.again)) or 0.55
				local dur = (atk.whirl and tonumber(atk.whirl.time)) or (atk.vines and tonumber(atk.vines.spin)) or 7.0
				local riseGrow = (atk.kind == "vinespin" and atk.vines)
					and ((tonumber(atk.vines.rise) or 0) + (tonumber(atk.vines.grow) or 0))
					or 0
				local firstHitAt = now + math.max(totalWindup, riseGrow)
				activeWhirls[handle] = {
					handle       = handle,
					source       = moveLabel,
					radius       = rad,
					again        = again,
					nextTickAt   = firstHitAt + again,
					endsAt       = firstHitAt + dur,
					autoParryWin = autoPWin,
					anyFacing    = anyFace,
				}
				enqueueThreat({
					phase = atk and atk.phase,
					attacker     = handle,
					source       = moveLabel,
					geoSource    = "BOSS_WHIRL",
					geo          = { shape = "circle", range = rad, offset = 0, ignoreY = true },
					hitAt        = firstHitAt,
					relentless   = true,
					isMulti      = true,
					autoParryWin = autoPWin,
					anyFacing    = anyFace,
				})
				return
			end

			-- 4. Leap (telegraph + airborne duration + offset landing radius; ignoreY because boss leaps 18+ studs high!)
			if atk and atk.kind == "leap" then
				local dur = (atk.duration and atk.duration > 0) and atk.duration or 0.6
				enqueueThreat({
					phase = atk and atk.phase,
					attacker    = handle,
					source      = moveLabel,
					geoSource   = "MOBDATA_LEAP",
					geo         = { shape = "circle", range = (atk.radius or atk.range or 14) * relScale, atLeft = atLeft, atAhead = atAhead, offset = 0, ignoreY = true },
					hitAt       = now + totalWindup + dur,
					forceDodge  = isUnparryable,
					preferDodge = isPreferDodge,
					unblockable = isUnblockable,
					unparryable = isUnparryable,
					deathblow   = isDeathblow,
					relentless  = isDeathblow or isRelentless,
				})
				return
			end

			-- 4B. Ricochet aerial slam (Illfang Phase 2 HelmSplitter & Skyfall Deathblow — use relScale, NOT raw scale!)
			if atk and atk.kind == "ricochet" then
				local firstT = tonumber(atk.first) or 0
				local perchT = tonumber(atk.perch) or 0
				local diveT  = (atk.diveTime and atk.diveTime > 0) and atk.diveTime or 0.5
				local kicksN = (type(atk.kicks) == "table" and tonumber(atk.kicks[1])) or 1
				local hopT   = (atk.hop and atk.hop > 0 and kicksN > 1) and (atk.hop * (kicksN - 1)) or 0
				local wdT    = (type(atk.withdraw) == "table") and ((tonumber(atk.withdraw.spring) or 0) + (tonumber(atk.withdraw.flight) or 0) + (tonumber(atk.withdraw.skidTime) or 0)) or 0
				local airTime = wdT + firstT + hopT + perchT + diveT
				local rad = math.max((atk.radius or 20) * relScale, 14)
				local targetRadius = atk.atTarget and math.max(rad, 45) or rad
				if mobId == "IllfangTheKoboldLord" and floorOneChargeActor(mobId) and atk.radius then
					-- atTarget selects the landing point, not Skyfall's radius.
					targetRadius = atk.radius * relScale
				end
				enqueueThreat({
					phase = atk and atk.phase,
					attacker    = handle,
					source      = moveLabel,
					geoSource   = "MOBDATA_RICOCHET",
					geo         = { shape = "circle", range = targetRadius, offset = 0, ignoreY = true },
					hitAt       = now + totalWindup + airTime,
					forceDodge  = (not isDeathblow) and isUnparryable,
					preferDodge = (not isDeathblow) and isPreferDodge,
					unblockable = (not isDeathblow) and isUnblockable,
					unparryable = (not isDeathblow) and isUnparryable,
					deathblow   = isDeathblow,
					relentless  = isDeathblow or isRelentless,
				})
				return
			end

			-- Nerius SwordLunge: numeric deathblow (MobData:11664).
			if atk and atk.kind == "lunge" then
				local lng = atk.lunge or {}
				local hitT = math.max(totalWindup, tonumber(lng.thrustAt) or totalWindup)
				enqueueThreat({
					phase = atk and atk.phase,
					attacker    = handle,
					source      = moveLabel,
					geoSource   = "MOBDATA_LUNGE",
					geo         = {
						shape   = "lane",
						range   = (tonumber(lng.travel) or 110) * relScale + frontExt,
						width   = (tonumber(lng.width) or 10) * relScale + 4,
						height  = tonumber(lng.top) or 12,
						offset  = 0,
						ignoreY = true,
					},
					hitAt       = now + hitT,
					deathblow   = isDeathblow,
					relentless  = true,
					forceDodge  = false,
					preferDodge = false,
					unblockable = false,
					unparryable = false,
				})
				return
			end

			-- 4D. Nerius P2 SwordSkewer (kind == "skewer", parryable == false — MUST DODGE!)
			if atk and atk.kind == "skewer" then
				local skw = atk.skewer or {}
				local grabT = tonumber(skw.grabAt) or totalWindup
				enqueueThreat({
					phase = atk and atk.phase,
					attacker    = handle,
					source      = moveLabel,
					geoSource   = "MOBDATA_SKEWER",
					geo         = { shape = "lane", range = (tonumber(skw.range) or 26) * relScale + frontExt, width = 12 * relScale, offset = 0, ignoreY = true },
					hitAt       = now + grabT,
					forceDodge  = true,
					preferDodge = true,
					unblockable = true,
					unparryable = true,
				})
				return
			end

			-- 4E. Asterius 3-phase HammerThrow (outbound flight -> embedded blast -> boomerang return)
			if atk and atk.kind == "hammerThrow" then
				local hm = atk.hammer or {}
				local acfH = getActorCF(handle)
				local myHrpH = getHRP()
				local distH = (acfH and myHrpH) and Vector3.new(acfH.Position.X - myHrpH.Position.X, 0, acfH.Position.Z - myHrpH.Position.Z).Magnitude or 40
				local outSpd = math.max(tonumber(hm.speed) or 170, 40)
				local retSpd = math.max(tonumber(hm.returnSpeed) or 260, 50)
				local embedT = tonumber(hm.embed) or 0.65
				local flyOut = math.clamp(distH / outSpd, 0.05, 0.85)
				local flyRet = math.clamp(distH / retSpd, 0.05, 0.65)
				local headW = (tonumber(hm.head) or 5.5) * 2 * relScale
				local blastR = (tonumber(hm.blast) or 11.5) * relScale
				-- Phase 1: Outbound throw
				enqueueThreat({
					phase = atk and atk.phase,
					attacker    = handle,
					source      = moveLabel .. ":Throw",
					geoSource   = "MOBDATA_HAMMER",
					geo         = { shape = "lane", range = (atk.range or 95) * relScale + frontExt, width = headW, offset = 0, ignoreY = true },
					hitAt       = now + totalWindup + flyOut,
					preferDodge = true,
					unblockable = true,
					unparryable = false,
				})
				-- Phase 2: Embedded AoE blast
				if myHrpH then
					enqueueThreat({
						phase = atk and atk.phase,
						attacker      = handle,
						source        = moveLabel .. ":Blast",
						geoSource     = "MOBDATA_HAMMER",
						fixedOriginCF = CFrame.new(myHrpH.Position),
						geo           = { shape = "circle", range = blastR, offset = 0, ignoreY = true },
						hitAt         = now + totalWindup + flyOut + embedT,
						preferDodge   = true,
						unblockable   = true,
						unparryable   = false,
						isMulti       = true,
					})
				end
				-- Phase 3: Boomerang return
				enqueueThreat({
					phase = atk and atk.phase,
					attacker    = handle,
					source      = moveLabel .. ":Return",
					geoSource   = "MOBDATA_HAMMER",
					geo         = { shape = "lane", range = (atk.range or 95) * relScale + frontExt, width = headW, offset = 0, ignoreY = true },
					hitAt       = now + totalWindup + flyOut + embedT + flyRet,
					preferDodge = true,
					unblockable = true,
					unparryable = false,
					isMulti     = true,
				})
				return
			end

			-- 4F. Event-driven boss hazards: skip bogus generic melee fallback (exact coordinates/times arrive via dedicated CombatEvents!)
			-- StormCall (AoE bolts), ThornVolley/Treefeller (per-blow AoE events), RoofClimb (RoofVine/RoofDrop/NeriusRing),
			-- BlightBrand (BrandVeins), Ensnare (EnsnareChase), HeartwoodGrowth (GrowthStart), SwordWhirl (PoisonWave),
			-- LifeforceStalks (NeriusLifeRing), FruitNepenthes/EvilSnowman Lob (AoE),
			-- Floor 35 Nicholas (BootStomp/AxeToss/BlizzardBreath/IcicleRain/PresentToss) & Rednose (SkyStomp/JingleHex/AntlerVolley/GuidingLight).
			if atk and (
				atk.kind == "storm"
				or atk.kind == "roof"
				or atk.kind == "brand"
				or atk.kind == "ensnare"
				or atk.kind == "growth"
				or atk.kind == "stalks"
				or atk.kind == "stomps"
				or atk.kind == "axeToss"
				or atk.kind == "frostBreath"
				or atk.kind == "icicles"
				or atk.kind == "presents"
				or atk.kind == "skyStomp"
				or atk.kind == "jingleHex"
				or atk.kind == "antlerVolley"
				or atk.kind == "guidingLight"
				or atk.id == "ThornVolley"
				or atk.id == "Treefeller"
				or (atk.wave ~= nil)
				or (atk.lob ~= nil)
			) then
				return
			end

			-- 4H. Floor 35 Nicholas dedicated Telegraph geometries (SplittingMaul chop, GlacialGrasp grab, FrostGust windup)
			if atk and atk.kind == "frostMaul" then
				local ml = atk.maul or {}
				enqueueThreat({
					phase       = atk.phase,
					attacker    = handle,
					source      = moveLabel .. ":Chop",
					geoSource   = "MOBDATA_MAUL",
					attackKind  = atk.kind,
					geo         = {
						shape      = "lane",
						range      = (tonumber(ml.range) or 42) * relScale + frontExt,
						width      = (tonumber(ml.chopWidth) or 26) * relScale,
						offset     = 0,
						tightMelee = true,
						ignoreY    = true,
					},
					hitAt       = now + totalWindup,
					unblockable = true,
					preferDodge = false,
					unparryable = false,
					relentless  = isRelentless,
				})
				return
			end

			if atk and atk.kind == "grasp" then
				local gr = atk.grasp or {}
				enqueueThreat({
					phase       = atk.phase,
					attacker    = handle,
					source      = moveLabel,
					geoSource   = "MOBDATA_GRASP",
					attackKind  = atk.kind,
					geo         = {
						shape      = "lane",
						range      = (tonumber(gr.range) or 42) * relScale + frontExt,
						width      = (tonumber(gr.width) or 24) * relScale,
						offset     = 0,
						tightMelee = true,
						ignoreY    = true,
					},
					hitAt       = now + totalWindup,
					forceDodge  = true,
					preferDodge = true,
					unblockable = true,
					unparryable = true,
				})
				return
			end

			if atk and atk.kind == "frostGust" then
				local gst = atk.gust or {}
				enqueueThreat({
					phase       = atk.phase,
					attacker    = handle,
					source      = moveLabel,
					geoSource   = "NICHOLAS_GUST",
					attackKind  = atk.kind,
					geo         = {
						shape   = "circle",
						range   = (tonumber(gst.radius) or 78) * relScale,
						offset  = 0,
						ignoreY = true,
					},
					hitAt       = now + totalWindup,
					forceDodge  = true,
					preferDodge = true,
					unblockable = true,
					unparryable = true,
				})
				return
			end

			-- 4G. BicepsArchelon LastStand (<10% HP pull vortex)
			if atk and atk.lastStand then
				local lsCfg = atk.lastStand
				enqueueThreat({
					phase = atk and atk.phase,
					attacker    = handle,
					source      = moveLabel,
					geoSource   = "BOSS_LASTSTAND",
					geo         = { shape = "circle", range = (tonumber(lsCfg.radius) or 90) * relScale, offset = 0, ignoreY = true },
					hitAt       = now + (tonumber(lsCfg.windup) or totalWindup),
					relentless  = true,
					unblockable = false,
				})
				return
			end

			-- 5. Volley (ThornVolley, Trample — skip random onPlayers/around like RootEruption/CanopyShake timed by AoE!)
			if atk and atk.kind == "volley" and type(atk.blows) == "table" then
				local trample = moveLabel == "Trample" and atk.phase == "base" and neriusF3(handle)
				for bIdx, b in ipairs(atk.blows) do
					if not b.onPlayers and not b.around then
						local tOff = tonumber(b.t) or ((bIdx - 1) * 0.08)
						local ahead = (tonumber(b.ahead) or 18) * relScale
						local left  = (tonumber(b.left) or 0) * relScale
						local r = (tonumber(b.r) or 5) * relScale
						enqueueThreat({
							phase = atk and atk.phase,
							attacker    = handle,
							source      = moveLabel .. "#" .. bIdx,
							trample     = trample,
							hitIndex    = trample and bIdx or nil,
							geoSource   = "MOBDATA_VOLLEY",
							geo         = { shape = "circle", range = r, atLeft = left, atAhead = ahead, offset = 0, ignoreY = true },
							hitAt       = now + totalWindup + tOff,
							forceDodge  = isUnparryable,
							preferDodge = isPreferDodge,
							unblockable = isUnblockable,
							unparryable = isUnparryable,
							isMulti     = bIdx > 1,
						})
					end
				end
				return
			end

			-- 5B. Jump-only expanding shockwave rings (ONLY when atk.jumpOnly == true: Asterius Kingquake x3 & KingsWrath x8!)
			-- NOTE: Nerius HeartbeatPulse has kind=="quake" WITHOUT jumpOnly -> handled accurately by CombatEvent("NeriusRing")!
			if atk and atk.jumpOnly == true and type(atk.rings) == "table" then
				local rSpeed = tonumber(atk.rings.speed) or 38
				local rBand  = tonumber(atk.rings.band) or 3.5
				local rReach = tonumber(atk.rings.reach) or 200
				local rCount = math.clamp(tonumber(atk.hits) or 1, 1, 10)
				local rIntv  = (atk.interval and atk.interval > 0) and atk.interval or 0.90
				local acfQ   = getActorCF(handle)
				local myHrpQ = getHRP()
				if acfQ and myHrpQ then
					-- Apply ahead offset (Asterius Kingquake/KingsWrath spawn 29 studs AHEAD of boss!)
					local flatFwd = Vector3.new(acfQ.LookVector.X, 0, acfQ.LookVector.Z)
					local origin = acfQ.Position + ((flatFwd.Magnitude > 0.05) and flatFwd.Unit or Vector3.zero) * atAhead
					local dNow = (Vector3.new(myHrpQ.Position.X, 0, myHrpQ.Position.Z) - Vector3.new(origin.X, 0, origin.Z)).Magnitude
					if dNow <= rReach then
						for rIdx = 1, rCount do
							local startAt = now + totalWindup + (rIdx - 1) * rIntv
							enqueueThreat({
								phase = atk and atk.phase,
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
								hitIndex     = rIdx,
								isMulti       = rIdx > 1,
							})
						end
					end
				end
				return
			elseif atk and atk.kind == "quake" and not atk.jumpOnly then
				-- Non-jumpOnly quake (Nerius HeartbeatPulse): exact beats arrive via CombatEvent("NeriusRing")
				return
			end

			-- 6. Throw / Snore / AoE / Melee (with exact frontExt snout protrusion, atLeft/atAhead, near dead-zone!)
			local geo
			if atk then
				if atk.kind == "aoe" or atk.kind == "snore" then
					local r = (atk.snore and tonumber(atk.snore.radius)) or atk.radius or atk.range or 14
					geo = { shape = "circle", range = r * relScale, atLeft = atLeft, atAhead = atAhead, offset = 0, ignoreY = true }
				elseif atk.kind == "throw" then
					geo = { shape = "lane", range = (atk.range or 30) * relScale + frontExt, width = (atk.width or 9) * relScale, atLeft = atLeft, atAhead = atAhead, offset = 0 }
				else
					local bodyExt = (atk.behind == true) and backExt or frontExt
					geo = {
						shape      = "lane",
						range      = (atk.range or 10) * relScale + bodyExt,
						width      = (atk.width or 9) * relScale,
						near       = (atk.near or 0) * relScale,
						atLeft     = atLeft,
						atAhead    = atAhead,
						offset     = 0,
						tightMelee = true,
						behind     = atk.behind == true,
						walkSpeed  = tonumber(atk.walk) or 0,
						height     = (atk.top and atk.top > 0) and (atk.top * relScale) or nil,
						ignoreY    = (atk.hipHeight and atk.hipHeight >= 8) or nil,
					}
				end
			else
				geo = { shape = "cone", range = 12 * scale + frontExt, angle = 155, offset = 0 }
			end

			-- MobClient resolves lazy templates by model, then maps clipAs/attack ID to clip.
			local template = atk and PE.clipTemplates and PE.clipTemplates[atk.model or mobId]
			local clipMap = (template and template.clips) or (atk and PE.mobClipDb[atk.model or mobId])
			local clipName = atk and (atk.clipAs or atk.id) or attackId
			if template and template.attacks then
				clipName = template.attacks[clipName] or template.attacks[attackId] or clipName
			end
			local clip = (clipMap and type(clipName) == "string") and clipMap[clipName] or nil

			if atk and clip and type(clip.impact) == "table" and #clip.impact > 1 and not (atk.hits > 1 and atk.interval > 0) then
				local firstImp = tonumber(clip.impact[1]) or (clip.windup > 0 and clip.windup or totalWindup)
				local pace = (tonumber(atk.pace) and tonumber(atk.pace) > 0) and tonumber(atk.pace) or 1
				for hIdx, impT in ipairs(clip.impact) do
					local delta = math.max(((tonumber(impT) or firstImp) - firstImp) / pace, 0)
					enqueueThreat({
						phase = atk and atk.phase,
						attacker     = handle,
						source       = moveLabel .. "#" .. hIdx,
						geoSource    = "MOBCLIP_MULTI",
						attackKind   = atk and atk.kind,
						geo          = geo,
						hitAt        = now + totalWindup + delta,
						forceDodge   = (not isDeathblow) and isUnparryable,
						preferDodge  = (not isDeathblow) and isPreferDodge,
						unblockable  = (not isDeathblow) and isUnblockable,
						unparryable  = (not isDeathblow) and isUnparryable,
						deathblow    = isDeathblow,
						relentless   = isDeathblow or isRelentless,
						noAutoParry  = noAutoP,
						autoParryWin = autoPWin,
						anyFacing    = anyFace,
						hitIndex     = hIdx,
						isMulti      = hIdx > 1,
					})
				end
			elseif atk and atk.hits > 1 then
				local intv = atk.interval or 0.30
				local autoChainF35 = floor35Actor(mobId) and intv <= (getCombatConsts().autoParry - 0.01)
				for hIdx = 1, math.min(atk.hits, 16) do
					enqueueThreat({
						phase = atk and atk.phase,
						attacker     = handle,
						source       = moveLabel .. "#" .. hIdx,
						geoSource    = "MOBDATA_MULTI",
						attackKind   = atk and atk.kind,
						geo          = geo,
						hitAt        = now + totalWindup + (hIdx - 1) * intv,
						forceDodge   = (not isDeathblow) and isUnparryable,
						preferDodge  = (not isDeathblow) and isPreferDodge,
						unblockable  = (not isDeathblow) and isUnblockable,
						unparryable  = (not isDeathblow) and isUnparryable,
						deathblow    = isDeathblow,
						relentless   = isDeathblow or isRelentless,
						noAutoParry  = noAutoP,
						autoParryWin = autoPWin,
						anyFacing    = anyFace,
						hitIndex     = hIdx,
						isMulti      = hIdx > 1,
						chainMulti   = (hIdx > 1) and autoChainF35,
					})
				end
			else
				local sweepStartAt = now + totalWindup
				local whirlSweepRec = nil
				local sweepHitAt = sweepStartAt
				if atk and type(atk.sweep) == "table" then
					whirlSweepRec = { sweep = atk.sweep, startAt = sweepStartAt }
					local acfW = getActorCF(handle)
					local hrpW = getHRP()
					if acfW and hrpW then
						sweepHitAt = sweepStartAt + whirlSweepOffset(atk.sweep, acfW, hrpW.Position)
					end
				end
				enqueueThreat({
					phase = atk and atk.phase,
					attacker     = handle,
					source       = moveLabel,
					geoSource    = atk and "MOBDATA" or "TELEGRAPH_GENERIC",
					catalogMiss  = not atk,
					attackKind   = atk and atk.kind,
					geo          = geo,
					whirlSweep   = whirlSweepRec,
					hitAt        = sweepHitAt,
					forceDodge   = (not isDeathblow) and isUnparryable,
					preferDodge  = (not isDeathblow) and isPreferDodge,
					unblockable  = (not isDeathblow) and isUnblockable,
					unparryable  = (not isDeathblow) and isUnparryable,
					deathblow    = isDeathblow,
					relentless   = isDeathblow or isRelentless,
					noAutoParry  = noAutoP,
					autoParryWin = autoPWin,
					anyFacing    = anyFace,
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
				syncChargeStart(existing, now, dur)
				if existing.source == "LungeThrust" and floorOneChargeActor(handle:GetAttribute("MobId"))
					and type(args[2]) == "number" then
					for _, q in ipairs(queue) do
						if q.attacker == handle and not q.handled and q.geoSource == "MOBDATA_CHARGE_SWING"
							and q.source == "LungeThrust:Swing" then
							q.hitAt = now + dur
							break
						end
					end
				end
			else
				local fExt = getMobBodyExtents(handle)
				local mobId = typeof(handle) == "Instance" and handle:GetAttribute("MobId") or nil
				local isFP = typeof(handle) == "Instance" and handle:GetAttribute("FinalPhase") == true
				local atk = (type(mobId) == "string" and type(PE.getMobAttack) == "function")
					and (PE.getMobAttack(mobId, "Charge", isFP) or PE.getMobAttack(mobId, "HornCharge", isFP))
					or ((type(mobId) == "string" and PE.mobAttackDb[mobId]) and (PE.mobAttackDb[mobId].Charge or PE.mobAttackDb[mobId].HornCharge) or nil)
				local resolved
				if not atk and floorOneChargeActor(mobId) and type(args[2]) == "number" then
					-- Only infer an unambiguous real charge in this phase, never its feint.
					for _, candidate in pairs(PE.getMobAttackMap(mobId, isFP) or {}) do
						if candidate.phase == (isFP and "finalPhase" or "base") and candidate.kind == "charge"
							and not candidate.feint and math.abs(candidate.duration - dur) < 0.000001 then
							if resolved then
								resolved = nil
								break
							end
							resolved = candidate
						end
					end
					atk = resolved
				end
				local scale = (typeof(handle) == "Instance" and tonumber(handle:GetAttribute("Scale"))) or 1
				local defScale = (atk and tonumber(atk.defScale) and atk.defScale > 0) and atk.defScale or 1
				local relScale = scale / defScale
				local wid = ((atk and tonumber(atk.width)) or 8) * relScale
				local spd = (atk and tonumber(atk.speed) and atk.speed > 0) and atk.speed or 42
				activeCharges[handle] = {
					handle = handle, source = resolved and resolved.id or "Charge", phase = resolved and resolved.phase, width = wid, speed = spd, frontExt = fExt,
					startsAt = now, endsAt = now + dur + 0.1, unblockable = false, unparryable = false, preferDodge = false, hitFired = false,
				}
				if resolved and resolved.id == "LungeThrust" and resolved.swing then
					enqueueThreat({
						attacker = handle, source = "LungeThrust:Swing", phase = resolved.phase,
						geoSource = "MOBDATA_CHARGE_SWING", hitAt = now + dur,
						geo = { shape = "lane", range = resolved.swing.range * relScale + fExt,
							width = resolved.swing.width * relScale, offset = 0, ignoreY = true },
					})
				end
			end
			return
		end

		if evName == "WhirlpoolEnd" then
			local handle = resolveMobHandle(args[1]) or args[1]
			if handle then
				if activeWhirls[handle] and activeWhirls[handle].vines then
					cancelAttackerThreats(handle, evName, "BOSS_WHIRL_TICK")
				end
				activeWhirls[handle] = nil
			end
			return
		end

		-- Nerius P2 SwordLunge dash: ("LungeDash", mobHandle, from, to, startTime, dur) — Deathblow (MUST PARRY!)
		if evName == "LungeDash" then
			local handle = resolveMobHandle(args[1]) or args[1]
			local fromPos, toPos, startTime, dur = args[2], args[3], args[4], args[5]
			if not actorAllowed(handle) then return end
			if typeof(fromPos) == "Vector3" and typeof(toPos) == "Vector3" and type(startTime) == "number" and type(dur) == "number" then
				local delta = toPos - fromPos
				local flatDelta = Vector3.new(delta.X, 0, delta.Z)
				local distL = math.max(flatDelta.Magnitude, 15)
				local originCF = (flatDelta.Magnitude > 0.1) and CFrame.lookAt(fromPos, fromPos + flatDelta.Unit) or CFrame.new(fromPos)
				local hitAt = serverTimeToLocal(startTime + dur)
				-- Refine queued MOBDATA_LUNGE if present
				for _, q in ipairs(queue) do
					if not q.handled and q.attacker == handle and q.geoSource == "MOBDATA_LUNGE" then
						q.fixedOriginCF = originCF
						q.geo = { shape = "lane", range = distL + 12, width = 14, offset = 0, ignoreY = true }
						q.hitAt = hitAt
						q.serverSynced = true
						q.deathblow = true
						q.relentless = true
						return
					end
				end
				enqueueThreat({
					attacker      = handle,
					source        = "SwordLunge",
					geoSource     = "MOBDATA_LUNGE",
					fixedOriginCF = originCF,
					geo           = { shape = "lane", range = distL + 12, width = 14, offset = 0, ignoreY = true },
					hitAt         = hitAt,
					deathblow     = true,
					relentless    = true,
					serverSynced  = true,
				})
			end
			return
		end

		if evName == "NPCSwing" then
			local handle = resolveMobHandle(args[1]) or args[1]
			if not actorAllowed(handle) then return end
			if swingAlreadyCovered(handle, now, queue, lastSwingCoverage, threatInside) then return end
			enqueueThreat({
				attacker  = handle,
				source    = evName,
				geoSource = "REACTIVE_SWING",
				geo       = { shape = "cone", range = 11, angle = 155, offset = 0 },
				hitAt     = now + 0.06,
			})
			return
		end

		-- AsteriusSkillFX:132-145 / CombatClient:6964-6983: use the actual target, not the caster.
		if evName == "StormBolt" and S.parry.parryAoE then
			local actor, pos, radius, delay, style = args[1], args[2], args[3], args[4], args[5]
			if style ~= nil and style ~= "pillar" then return end
			if not actorAllowed(actor) or type(radius) ~= "number" or type(delay) ~= "number" then return end
			args = { pos, radius, delay, nil, actor, nil, nil, style == "pillar" and "Upthrust" or "StormCall" }
		end
		if (evName == "AoE" or evName == "StormBolt") and S.parry.parryAoE then
			local pos, radius, duration, srcMob, aoeAtkId = args[1], args[2], args[3], args[5], args[8]
			if typeof(pos) == "Vector3" and type(radius) == "number" and type(duration) == "number" then
				local resolvedSrc = resolveMobHandle(srcMob) or srcMob or "AoE"
				local areaShape = args[9] == "sphere" and "sphere" or "circle"
				local catalogMiss = true
				local catalogPhase
				if typeof(resolvedSrc) == "Instance" and not actorAllowed(resolvedSrc) then
					return
				end
				local isDeathblow, isJumpOnly = false, false
				local isUnparryable = false
				local isPreferDodge = false
				local isUnblock     = isPreferDodge
				local isRelentlessAoe = false
				local directSweep   = nil
				-- MobClient.attackOf uses attack identity, not a shared radius.
				if typeof(resolvedSrc) == "Instance" then
					local mId = resolvedSrc:GetAttribute("MobId")
					local isFP = resolvedSrc:GetAttribute("FinalPhase") == true
					local directAtk = (type(mId) == "string" and type(aoeAtkId) == "string" and type(PE.getMobAttack) == "function")
						and PE.getMobAttack(mId, aoeAtkId, isFP) or nil
					if directAtk then
						catalogMiss = false
						catalogPhase = directAtk.phase
						isDeathblow = directAtk.deathblow ~= nil
						isJumpOnly = directAtk.jumpOnly == true
						isUnparryable = not isJumpOnly and directAtk.parryable == false
						isPreferDodge = isUnparryable
						isUnblock     = (not isDeathblow) and (isPreferDodge or directAtk.unblockable == true)
						isRelentlessAoe = directAtk.relentless == true
						if type(directAtk.sweep) == "table" then
							directSweep = directAtk.sweep
						end
					end
				end
				local aoeHitAt = now + math.max(duration, evName == "StormBolt" and 0 or 0.05)
				local aoeSource = (type(aoeAtkId) == "string" and aoeAtkId ~= "") and aoeAtkId or "AoE Zone"
				-- Refine eligible Telegraph/Ricochet/Leap/Tempest-crash threats OR spatially identical SERVER_AOE (<= 4 studs) so multi-AoEs NEVER overwrite each other!
				for _, q in ipairs(queue) do
					if not q.handled and q.attacker == resolvedSrc then
						local sameMove = q.source == aoeSource
							or (q.geoSource == "BOSS_TEMPEST" and q.source:match("^[^#:]+") == aoeSource)
						local isTelegraphRefine = sameMove and (
							q.geoSource == "MOBDATA_RICOCHET"
							or q.geoSource == "MOBDATA_LEAP"
							or q.geoSource == "MOBDATA"
							or (q.geoSource == "BOSS_TEMPEST" and q.leapOriginPredict == true)
						) and (q.geoSource == "MOBDATA_RICOCHET" or math.abs(q.hitAt - aoeHitAt) <= 0.65)
						local bolt = aoeSource == "StormCall" or aoeSource == "Upthrust"
						local isSameSpotAoE = sameMove and q.geoSource == "SERVER_AOE" and q.fixedOriginCF
							and (q.fixedOriginCF.Position - pos).Magnitude <= (bolt and 0 or 4)
							and math.abs(q.hitAt - aoeHitAt) <= (bolt and 0.08 or 0.45)
						if isTelegraphRefine or isSameSpotAoE then
							q.geoSource = "SERVER_AOE"
							q.phase = catalogPhase or q.phase
							q.catalogMiss = catalogMiss
							q.fixedOriginCF = CFrame.new(pos)
							q.geo = { shape = areaShape, range = radius, offset = 0, ignoreY = areaShape ~= "sphere" }
							local sweepData = (q.whirlSweep and q.whirlSweep.sweep) or directSweep
							if sweepData then
								q.whirlSweep = { sweep = sweepData, startAt = aoeHitAt }
								local acfW = getActorCF(resolvedSrc) or q.fixedOriginCF
								local hrpW = getHRP()
								q.hitAt = aoeHitAt + ((acfW and hrpW) and whirlSweepOffset(sweepData, acfW, hrpW.Position) or 0)
							else
								q.hitAt = aoeHitAt
							end
							if isJumpOnly then
								q.jumpOnly = true
							end
							if isDeathblow then
								q.deathblow = true
								q.relentless = true
								q.forceDodge = false
								q.preferDodge = false
								q.unparryable = false
								q.unblockable = false
							else
								if isRelentlessAoe then q.relentless = true end
								if isUnparryable then q.unparryable = true; q.forceDodge = true end
								if isPreferDodge then q.preferDodge = true end
								if isUnblock then q.unblockable = true end
							end
							return
						end
					end
				end
				local aoeWhirlRec = nil
				local effAoeHitAt = aoeHitAt
				if directSweep then
					aoeWhirlRec = { sweep = directSweep, startAt = aoeHitAt }
					local acfW = getActorCF(resolvedSrc) or CFrame.new(pos)
					local hrpW = getHRP()
					if acfW and hrpW then
						effAoeHitAt = aoeHitAt + whirlSweepOffset(directSweep, acfW, hrpW.Position)
					end
				end
				enqueueThreat({
					attacker      = resolvedSrc,
					source        = aoeSource,
					trample       = aoeSource == "Trample" and catalogPhase == "base" and args[6] ~= "linger"
						and areaShape == "circle" and neriusF3(resolvedSrc),
					roofRain      = aoeSource == "RoofClimb" and args[6] ~= "linger" and catalogPhase == "base"
						and not (isDeathblow or isJumpOnly or isUnparryable) and neriusF3(resolvedSrc),
					geoSource     = "SERVER_AOE",
					catalogMiss   = catalogMiss,
					phase         = catalogPhase,
					fixedOriginCF = CFrame.new(pos),
					geo           = { shape = areaShape, range = radius, offset = 0, ignoreY = areaShape ~= "sphere" },
					whirlSweep    = aoeWhirlRec,
					hitAt         = effAoeHitAt,
					forceDodge    = (not isDeathblow) and isUnparryable,
					preferDodge   = (not isDeathblow) and isPreferDodge,
					unblockable   = (not isDeathblow) and isUnblock,
					unparryable   = (not isDeathblow) and isUnparryable,
					jumpOnly      = isJumpOnly,
					deathblow     = isDeathblow,
					relentless    = isDeathblow or isRelentlessAoe,
				})
			end
			return
		end

		-- MobClient:7165,9071-9083: arg3 is server time, arg4 speed, arg6 visual height (NOT band).
		if evName == "QuakeRing" and S.parry.parryAoE then
			local handle = resolveMobHandle(args[1]) or args[1]
			local pos, startTime, speed, reach = args[2], args[3], args[4], args[5]
			local hrp = getHRP()
			if not hrp or typeof(pos) ~= "Vector3" or type(startTime) ~= "number"
				or type(speed) ~= "number" or speed <= 0 or type(reach) ~= "number" then return end
			local start = serverTimeToLocal(startTime)
			local d = (Vector3.new(hrp.Position.X, 0, hrp.Position.Z) - Vector3.new(pos.X, 0, pos.Z)).Magnitude
			local best, gap
			for _, q in ipairs(queue) do
				if q.geoSource == "QUAKE_RING" and q.attacker == handle then
					if q.serverSynced then
						if q.ringServerTime == startTime then return end
					else
						local dt = math.abs(q.ringStartAt - start)
						if dt <= 0.45 and (not gap or dt < gap) then
							best, gap = q, dt
						end
					end
				end
			end
			if best then
				best.fixedOriginCF = CFrame.new(pos)
				best.ringSpeed, best.geo.range = speed, reach
				best.ringStartAt, best.hitAt = start, start + d / speed
				best.serverSynced, best.ringServerTime = true, startTime
			elseif d <= reach then
				enqueueThreat({
					attacker = handle, source = "QuakeRing", geoSource = "QUAKE_RING",
					fixedOriginCF = CFrame.new(pos), geo = { shape = "ring", range = reach, ignoreY = true },
					ringSpeed = speed, ringStartAt = start, ringServerTime = startTime,
					hitAt = start + d / speed, serverSynced = true, jumpOnly = true,
				})
			end
			return
		end

		-- ====================================================================
		-- C2. FLOOR 3 NERIUS & INDOLENT TREANT LIVE COMBATEVENT LISTENERS
		-- ====================================================================
		if (evName == "NeriusRing" or evName == "HammerRing") and S.parry.parryAoE then
			-- Verified NeriusAoEFX 32b:469: (mobHandle, center, startTime, speed, reach, band, color, _, style, armTime)
			-- Parryable expanding rings (HeartbeatPulse style="pulse", TwoHandSlam / RoofClimb style="slam") — NOT jumpOnly!
			-- SkillFX:12100,12209-12211 uses the same center/start/speed/reach/band ordering.
			local hammer = evName == "HammerRing"
			local handle = hammer and args[1] or resolveMobHandle(args[1]) or args[1]
			local center, startTime, speed, reach, band, style = args[2], args[3], args[4], args[5], args[6], args[9]
			if actorAllowed(handle) and typeof(center) == "Vector3" and type(startTime) == "number" and type(speed) == "number" and speed > 1 then
				local hrp = getHRP()
				if hrp then
					local maxR = tonumber(reach) or 200
					local d = (Vector3.new(hrp.Position.X, 0, hrp.Position.Z) - Vector3.new(center.X, 0, center.Z)).Magnitude
					if d <= maxR + 10 then
						local localStart = serverTimeToLocal(startTime)
						enqueueThreat({
							attacker      = handle,
							source        = hammer and "HammerRing" or (style == "pulse") and "HeartbeatPulse" or "NeriusRing",
							geoSource     = hammer and "HAMMER_RING" or "NERIUS_RING",
							fixedOriginCF = CFrame.new(center),
							geo           = { shape = "ring", range = maxR, ignoreY = true },
							ringSpeed     = speed,
							ringBand      = tonumber(band) or 4,
							ringStartAt   = localStart,
							hitAt         = localStart + math.max(d / speed, 0.02),
							jumpOnly      = false,
							unblockable   = true,
							preferDodge   = false, -- Parryable!
							unparryable   = false,
							relentless    = (style == "pulse"),
							anyFacing     = true,
							serverSynced  = true,
						})
					end
				end
			end
			return
		end

		if evName == "NeriusLifeRing" and S.parry.parryAoE then
			-- Verified NeriusAoEFX 32b:492: INWARD-CONTRACTING rising funnel ring (P2 LifeforceStalks every 2s)
			local handle = resolveMobHandle(args[1]) or args[1]
			local center, startTime, startRadius, speed = args[2], args[3], args[4], args[5]
			if actorAllowed(handle) and typeof(center) == "Vector3" and type(startTime) == "number" and type(startRadius) == "number" and type(speed) == "number" and speed > 1 then
				local hrp = getHRP()
				if hrp then
					local d = (Vector3.new(hrp.Position.X, 0, hrp.Position.Z) - Vector3.new(center.X, 0, center.Z)).Magnitude
					if d <= startRadius + 10 then
						local localStart = serverTimeToLocal(startTime)
						local path
						if neriusF3(handle) then
							local throat, zone, rise, lean = args[6], args[7], args[8], args[10]
							local lib = LS.shared("LifeRings")
							if not lib or type(throat) ~= "number" or type(zone) ~= "number" or type(rise) ~= "number" then return end
							if typeof(lean) ~= "Vector3" then
								local model = resolveMobModel(handle)
								local heart = model and model:FindFirstChild("Torso_Heart", true)
								lean = Vector3.new()
								if heart and heart:IsA("BasePart") then
									local offset = heart.Position - center
									lean = Vector3.new(offset.X, 0, offset.Z)
									rise = math.clamp(offset.Y, 12, 80)
								end
							end
							if rise <= 0 then return end
							path = { lib = lib, center = center, radius = startRadius, throat = throat, zone = zone,
								rise = rise, lean = lean, speed = speed, start = localStart,
								flat = math.max(startRadius - throat - zone, 0) }
							path.total = lib.length(path, startRadius, rise)
							path.finish = localStart + path.total / speed
						end
						enqueueThreat({
							attacker      = handle,
							source        = "LifeforceRing",
							geoSource     = "NERIUS_LIFE_RING",
							fixedOriginCF = CFrame.new(center),
							geo           = { shape = "ring", range = startRadius, ignoreY = true },
							lifePath      = path,
							ringInward    = true,
							ringStartR    = startRadius,
							ringSpeed     = speed,
							ringBand      = 4,
							ringStartAt   = localStart,
							hitAt         = path and lifeDeadline(path, hrp.Position) or localStart + math.max((startRadius - d) / speed, 0.02),
							jumpOnly      = false,
							relentless    = true,
							anyFacing     = true,
							serverSynced  = true,
						})
					end
				end
			end
			return
		end

		if evName == "NeriusLifeRingsEnd" or evName == "NeriusLifeRingEnd" then
			local handle = resolveMobHandle(args[1]) or args[1]
			cancelAttackerThreats(handle, evName, "NERIUS_LIFE_RING")
			return
		end

		if evName == "SpinCharge" and S.parry.parryAoE then
			-- NeriusFXClient:8044-8054 sends two absolute clocks, then radius and optional band.
			local handle = resolveMobHandle(args[1]) or args[1]
			local center, startTime, detonate, rad, band = args[2], args[3], args[4], args[5], args[6]
			local f3 = neriusF3(handle)
			if not f3 then
				rad, startTime, detonate = startTime, detonate, rad
			end
			if actorAllowed(handle) and typeof(center) == "Vector3" and type(rad) == "number" and type(startTime) == "number" and type(detonate) == "number" then
				local b = tonumber(band) or (f3 and 5 or 6)
				enqueueThreat({
					attacker      = handle,
					source        = "SwordSpin:Detonate",
					geoSource     = "SPIN_DETONATE",
					fixedOriginCF = CFrame.new(center),
					geo           = { shape = "ring", innerRadius = math.max(rad - b, 0), outerRadius = rad + b, range = rad + b, ignoreY = true },
					hitAt         = serverTimeToLocal(f3 and detonate or startTime + detonate),
					unblockable   = true,
					preferDodge   = false,
					anyFacing     = true,
					serverSynced  = true,
				})
			end
			return
		end

		if evName == "RoofVine" and S.parry.parryAoE then
			-- Verified NeriusAoEFX 32b:650: (mobHandle, from, land, impactTime, stayDur, radius)
			local handle = resolveMobHandle(args[1]) or args[1]
			local land, impactTime, rad = args[3], args[4], args[6]
			if actorAllowed(handle) and typeof(land) == "Vector3" and type(impactTime) == "number" then
				enqueueThreat({
					attacker      = handle,
					source        = "RoofVine",
					geoSource     = "ROOF_VINE",
					fixedOriginCF = CFrame.new(land),
					geo           = { shape = "circle", range = tonumber(rad) or 5.5, offset = 0, ignoreY = true },
					hitAt         = serverTimeToLocal(impactTime),
					unblockable   = true,
					preferDodge   = true,
					serverSynced  = true,
				})
			end
			return
		end

		if evName == "RoofDrop" and S.parry.parryAoE then
			-- Verified NeriusAoEFX 32b:670: (mobHandle, _, land, startTime, fallTime)
			local handle = resolveMobHandle(args[1]) or args[1]
			local land, startTime, fallTime = args[3], args[4], args[5]
			if actorAllowed(handle) and typeof(land) == "Vector3" and type(startTime) == "number" and type(fallTime) == "number" then
				enqueueThreat({
					attacker      = handle,
					source        = "RoofDrop",
					geoSource     = "ROOF_DROP",
					fixedOriginCF = CFrame.new(land),
					geo           = { shape = "circle", range = 24, offset = 0, ignoreY = true },
					hitAt         = serverTimeToLocal(startTime + fallTime),
					unblockable   = true,
					preferDodge   = true,
					serverSynced  = true,
				})
			end
			return
		end

		if evName == "BrandVeins" and S.parry.parryAoE then
			-- NeriusFXClient:5944-5971,6293-6335: packed world-space x,z,x,z,at; erupt delay is arg5.
			local handle = resolveMobHandle(args[1]) or args[1]
			local origin, startTime, segments, erupt, width = args[2], args[3], args[4], args[5], args[7]
			local hrp = getHRP()
			if not hrp or not actorAllowed(handle) or typeof(origin) ~= "Vector3" or type(startTime) ~= "number"
				or type(segments) ~= "table" or type(erupt) ~= "number" or type(width) ~= "number" then return end
			local pos = Vector3.new(hrp.Position.X, 0, hrp.Position.Z)
			local radius = width * 0.5
			local start = serverTimeToLocal(startTime)
			for i = 1, #segments - 4, 5 do
				local x, z, x2, z2, at = segments[i], segments[i+1], segments[i+2], segments[i+3], segments[i+4]
				if type(x) == "number" and type(z) == "number" and type(x2) == "number" and type(z2) == "number" and type(at) == "number" then
					local a = Vector3.new(x, 0, z)
					local ab = Vector3.new(x2, 0, z2) - a
					if ab.Magnitude > 0.05 then
						local nearest = a + ab * math.clamp((pos - a):Dot(ab) / ab:Dot(ab), 0, 1)
						if (nearest - pos).Magnitude <= radius + (tonumber(S.parry.extraRange) or 3.5) then
							enqueueThreat({
								attacker = handle, source = "BlightBrand", geoSource = "BRAND_VEINS",
								fixedOriginCF = CFrame.new(nearest + Vector3.new(0, origin.Y, 0)),
								geo = { shape = "circle", range = radius, ignoreY = true },
								hitIndex = (i + 4) / 5, hitAt = start + at + erupt,
								unparryable = true, unblockable = true, serverSynced = true,
							})
						end
					end
				end
			end
			return
		end

		if evName == "PoisonWave" and S.parry.parryAoE then
			-- Verified NeriusFXClient 31b:821: (mobHandle, cf, dirSign, waveCfg, opts, startTime, reach) -> SwordWhirl 8 waves
			local handle = resolveMobHandle(args[1]) or args[1]
			local cf, waveCfg, startTime, reach = args[2], args[4], args[6], args[7]
			if actorAllowed(handle) and typeof(cf) == "CFrame" and type(startTime) == "number" then
				local hrp = getHRP()
				if hrp then
					local wSpd = (type(waveCfg) == "table" and tonumber(waveCfg.speed)) or 85
					local wReach = tonumber(reach) or (type(waveCfg) == "table" and tonumber(waveCfg.reach)) or 200
					local wFrom = (type(waveCfg) == "table" and tonumber(waveCfg.from)) or 14
					local wArc = (type(waveCfg) == "table" and tonumber(waveCfg.arc)) or 120
					local d = (Vector3.new(hrp.Position.X, 0, hrp.Position.Z) - Vector3.new(cf.Position.X, 0, cf.Position.Z)).Magnitude
					if d <= wReach + 10 then
						local localStart = serverTimeToLocal(startTime)
						enqueueThreat({
							attacker      = handle,
							source        = "SwordWhirl:Wave",
							geoSource     = "POISON_WAVE",
							fixedOriginCF = cf,
							geo           = { shape = "circle", range = wReach, offset = 0, ignoreY = true },
							waveSpeed     = wSpd,
							waveReach     = wReach,
							waveArc       = wArc,
							waveFrom      = wFrom,
							waveStartAt   = localStart,
							hitAt         = localStart + math.max((d - wFrom) / math.max(wSpd, 1), 0.02),
							relentless    = true,
							serverSynced  = true,
						})
					end
				end
			end
			return
		end

		if evName == "SproutSoon" and S.parry.parryAoE then
			-- NeriusFXClient:5416,7904: (pos, radius, height) only prepares the model.
			-- Each random blow has its own timed AoE (MobClient:8814).
			if game and game.PlaceId == 95274786237968 then return end
			local pos, rad, warnT = args[1], args[2], args[3]
			if typeof(pos) == "Vector3" and type(warnT) == "number" then
				enqueueThreat({
					attacker      = "NeriusSprout",
					source        = "RootSprout",
					geoSource     = "SPROUT_SOON",
					fixedOriginCF = CFrame.new(pos),
					geo           = { shape = "circle", range = tonumber(rad) or 9, offset = 0, ignoreY = true },
					hitAt         = now + math.max(warnT, 0.05),
					unblockable   = true,
					preferDodge   = true,
				})
			end
			return
		end

		if evName == "EnsnareChase" then
			-- NeriusFXClient:5116,5221-5237: chaseAt is an absolute server clock, travel is per vine.
			local handle = resolveMobHandle(args[1]) or args[1]
			local chaseAt, targets = args[3], args[4]
			local char = getChar()
			if char and actorAllowed(handle) and type(chaseAt) == "number" and type(targets) == "table" then
				for _, target in pairs(targets) do
					if type(target) == "table" and target.character == char and type(target.travel) == "number" then
						enqueueThreat({
							attacker = handle, source = "Ensnare", geoSource = "ENSNARE_CHASE",
							geo = { shape = "target" }, hitIndex = target.vine,
							hitAt = serverTimeToLocal(chaseAt + target.travel),
							unparryable = true, unblockable = true, serverSynced = true,
						})
					end
				end
			end
			return
		end

		if evName == "GrowthStart" then
			-- NeriusFXClient:2755-2777,2804-2809: each branch starts at its own origin.
			local handle = resolveMobHandle(args[1]) or args[1]
			local targets, startTime, speed, chase = args[2], args[3], args[4], args[5]
			local char, hrp = getChar(), getHRP()
			if char and hrp and actorAllowed(handle) and type(targets) == "table" and type(speed) == "number"
				and speed > 0 and type(chase) == "number" then
				local start = type(startTime) == "number" and serverTimeToLocal(startTime) or now
				for index, target in pairs(targets) do
					if type(target) == "table" and target.character == char and typeof(target.from) == "Vector3" then
						local travel = math.max((hrp.Position - target.from).Magnitude - 3.5, 0) / speed
						if travel <= chase then
							enqueueThreat({
								attacker = handle, source = "HeartwoodGrowth", geoSource = "GROWTH_CHASE",
								geo = { shape = "target" }, hitIndex = index, anyFacing = true,
								hitAt = start + travel, serverSynced = type(startTime) == "number",
							})
						end
					end
				end
			end
			return
		end

		if evName == "GrowthEnd" then
			local handle = resolveMobHandle(args[1]) or args[1]
			cancelAttackerThreats(handle, "GrowthEnd", "GROWTH_CHASE")
			return
		end

		if evName == "VineSpin" then
			-- Keep the legacy event layout outside Floor 3.
			local handle = resolveMobHandle(args[1]) or args[1]
			if neriusF3(handle) then
				-- NeriusFXClient:8031-8042. Yaw is NOT a timestamp.
				local center, yaw, start, cfg, length, sign = args[2], args[3], args[4], args[5], args[6], args[7]
				if not actorAllowed(handle) or typeof(center) ~= "Vector3" or type(yaw) ~= "number"
					or type(start) ~= "number" or type(length) ~= "number" or length <= 0 or type(cfg) ~= "table" then return end
				for _, k in ipairs({"grow","spin","retract","count","inner","width","start","accel","bend","again"}) do
					if type(cfg[k]) ~= "number" then return end
				end
				if cfg.count < 1 or cfg.width <= 0 or cfg.grow <= 0 or cfg.retract <= 0 then return end
				local t = serverTimeToLocal(start)
				local atk = PE.getMobAttack(handle:GetAttribute("MobId"), "VineSpin", handle:GetAttribute("FinalPhase") == true)
				cancelAttackerThreats(handle, nil, "BOSS_WHIRL_TICK")
				activeWhirls[handle] = {
					handle = handle, source = "VineSpin", center = center, yaw = yaw, vines = cfg,
					sign = sign == -1 and -1 or 1, length = length, again = cfg.again,
					startsAt = t, endsAt = t + cfg.grow + cfg.spin + cfg.retract,
					autoParryWin = atk and atk.autoParry, phase = atk and atk.phase,
				}
				return
			end
			local startTime, dur, vinesCfg = args[3], args[4], args[5]
			if actorAllowed(handle) and type(startTime) == "number" and type(dur) == "number" then
				local localStart = serverTimeToLocal(startTime)
				local again = (type(vinesCfg) == "table" and tonumber(vinesCfg.again)) or 0.5
				activeWhirls[handle] = {
					handle       = handle,
					source       = "VineSpin",
					radius       = 110,
					again        = again,
					nextTickAt   = math.max(localStart, now + 0.05),
					endsAt       = localStart + dur,
					autoParryWin = 1.0,
					anyFacing    = true,
				}
			end
			return
		end

		if evName == "VineSpinEnd" then
			local handle = resolveMobHandle(args[1]) or args[1]
			if neriusF3(handle) then
				activeWhirls[handle] = nil
				cancelAttackerThreats(handle, evName, "BOSS_WHIRL_TICK")
				cancelAttackerThreats(handle, evName, "BOSS_WHIRL")
				return
			end
			local endAt = args[2]
			if handle then
				if type(endAt) == "number" and activeWhirls[handle] then
					local localEnd = serverTimeToLocal(endAt)
					if localEnd > now + 0.05 then
						activeWhirls[handle].endsAt = math.min(activeWhirls[handle].endsAt, localEnd)
					else
						activeWhirls[handle] = nil
						cancelAttackerThreats(handle, "VineSpinEnd", "BOSS_WHIRL_TICK")
					end
				else
					activeWhirls[handle] = nil
					cancelAttackerThreats(handle, "VineSpinEnd", "BOSS_WHIRL_TICK")
				end
			end
			return
		end

		if evName == "RingRot" and S.parry.parryAoE then
			-- Verified BossRoomClient:1110: (part, warnTime, stayTime)
			local part, warnT = args[1], args[2]
			if typeof(part) == "Instance" and part:IsA("BasePart") and type(warnT) == "number" then
				enqueueThreat({
					attacker      = "RingRot",
					source        = "RingRot",
					geoSource     = "RING_ROT",
					fixedOriginCF = CFrame.new(part.Position),
					geo           = { shape = "circle", range = math.max(part.Size.X, part.Size.Z) * 0.5, offset = 0, ignoreY = true },
					hitAt         = now + math.max(warnT, 0.05),
					unblockable   = true,
					preferDodge   = true,
				})
			end
			return
		end

		if evName == "RootSweep" and S.parry.parryAoE then
			-- Verified NeriusAoEFX 32b:523: (mobHandle, center, startAngle, angSpeed, startTime, dur, innerR, outerR, thick)
			local handle = resolveMobHandle(args[1]) or args[1]
			local center, startTime, dur, innerR, outerR = args[2], args[5], args[6], args[7], args[8]
			if actorAllowed(handle) and typeof(center) == "Vector3" and type(startTime) == "number" and type(dur) == "number" then
				local localStart = serverTimeToLocal(startTime)
				if neriusF3(handle) then
					local yaw, speed, thick = args[3], args[4], args[9]
					if type(yaw) ~= "number" or type(speed) ~= "number" or type(thick) ~= "number"
						or type(innerR) ~= "number" or type(outerR) ~= "number" then return end
					local sweep = { center = center, yaw = yaw, speed = speed, start = localStart,
						finish = localStart + dur, inner = innerR, outer = outerR, thick = thick }
					cancelAttackerThreats(handle, nil, "ROOT_SWEEP")
					enqueueThreat({
						attacker = handle, source = "RootSweep", geoSource = "ROOT_SWEEP", sweep = sweep,
						fixedOriginCF = CFrame.new(center), geo = { shape = "lane", range = outerR, width = thick * 2 },
						hitAt = sweep.finish, unblockable = true, serverSynced = true,
					})
					return
				end
				enqueueThreat({
					attacker      = handle,
					source        = "RootSweep",
					geoSource     = "ROOT_SWEEP",
					fixedOriginCF = CFrame.new(center),
					geo           = { shape = "ring", innerRadius = tonumber(innerR) or 0, outerRadius = tonumber(outerR) or 150, range = tonumber(outerR) or 150, ignoreY = true },
					hitAt         = localStart + math.min(dur * 0.35, 0.8),
					unblockable   = true,
					preferDodge   = false,
					serverSynced  = true,
				})
			end
			return
		end

		if evName == "RootSweepEnd" then
			local handle = resolveMobHandle(args[1]) or args[1]
			cancelAttackerThreats(handle, "RootSweepEnd", "ROOT_SWEEP")
			return
		end

		if evName == "RotTide" and S.parry.parryAoE then
			-- Verified NeriusAoEFX 32b:545: (mobHandle, center, radius, holeCenter, holeR, startTime, dur, ...)
			local handle = resolveMobHandle(args[1]) or args[1]
			local center, rad, holeCenter, holeR, startTime, dur = args[2], args[3], args[4], args[5], args[6], args[7]
			if actorAllowed(handle) and typeof(center) == "Vector3" and type(startTime) == "number" and type(dur) == "number" then
				local hrp = getHRP()
				local inSafeHole = false
				if hrp and typeof(holeCenter) == "Vector3" and type(holeR) == "number" then
					local dh = (Vector3.new(hrp.Position.X, 0, hrp.Position.Z) - Vector3.new(holeCenter.X, 0, holeCenter.Z)).Magnitude
					if dh <= holeR then inSafeHole = true end
				end
				if not inSafeHole then
					enqueueThreat({
						attacker      = handle,
						source        = "RotTide",
						geoSource     = "ROT_TIDE",
						fixedOriginCF = CFrame.new(center),
						geo           = { shape = "circle", range = tonumber(rad) or 150, offset = 0, ignoreY = true },
						hitAt         = serverTimeToLocal(startTime + dur * 0.5),
						unblockable   = true,
						preferDodge   = true,
						serverSynced  = true,
					})
				end
			end
			return
		end

		if evName == "RotTideEnd" then
			local handle = resolveMobHandle(args[1]) or args[1]
			cancelAttackerThreats(handle, "RotTideEnd", "ROT_TIDE")
			return
		end

		if evName == "NeriusFXEnd" then
			cancelByGeoSourceSet({
				NERIUS_RING = true,
		HAMMER_RING = true, NERIUS_LIFE_RING = true, SPIN_DETONATE = true,
				ROOF_VINE = true, ROOF_DROP = true, BRAND_VEINS = true,
				POISON_WAVE = true, SPROUT_SOON = true, ENSNARE_CHASE = true,
				GROWTH_CHASE = true, BOSS_WHIRL_TICK = true, BOSS_DRIP = true,
				ROOT_SWEEP = true, ROT_TIDE = true, RING_ROT = true,
			})
			local hOpt = args[3] and (resolveMobHandle(args[3]) or args[3]) or nil
			if hOpt then
				activeWhirls[hOpt] = nil
			else
				table.clear(activeWhirls)
			end
			return
		end

		-- Indolent Treant live FX events (IndolentFXClient 37b:134-358)
		if evName == "IndolentWhirl" then
			local handle = resolveMobHandle(args[1]) or args[1]
			local startTime, dur = args[2], args[3]
			if actorAllowed(handle) and type(startTime) == "number" and type(dur) == "number" then
				local localStart = serverTimeToLocal(startTime)
				local existing = activeWhirls[handle]
				if existing then
					existing.endsAt = math.max(existing.endsAt, localStart + dur)
					-- IndolentFXClient:184-226,786: refine only a pending first Whirl.
					if game.PlaceId == 95274786237968 and handle:GetAttribute("MobId") == "TheIndolentTreent"
						and existing.source == "Whirl" and localStart >= now then
						for _, q in ipairs(queue) do
							if q.attacker == handle and q.geoSource == "BOSS_WHIRL" and not q.handled and not q.serverSynced then
								q.hitAt, q.serverSynced = localStart, true
								existing.nextTickAt, existing.endsAt = localStart + existing.again, localStart + dur
								existing.serverSynced = true
								break
							end
						end
					end
				else
					activeWhirls[handle] = {
						handle = handle, source = "Whirl", radius = 14, again = 0.6,
						nextTickAt = math.max(localStart, now + 0.05), endsAt = localStart + dur,
					}
				end
			end
			return
		end

		if evName == "IndolentDeflect" then
			-- Each parry extends whirl duration toward the 10-parry overload IndolentBurst!
			local handle = resolveMobHandle(args[1]) or args[1]
			local wh = handle and activeWhirls[handle] or nil
			if wh then
				wh.endsAt = math.max(wh.endsAt, now + 3.0)
			end
			return
		end

		if evName == "IndolentWhirlEnd" or evName == "IndolentBurst" then
			local handle = resolveMobHandle(args[1]) or args[1]
			if handle then
				activeWhirls[handle] = nil
				cancelAttackerThreats(handle, evName, "BOSS_WHIRL_TICK")
			end
			return
		end

		if evName == "IndolentRoll" then
			-- LogRoll (parryable == false -> MUST DODGE!)
			local handle = resolveMobHandle(args[1]) or args[1]
			local startTime, dur = args[2], args[3]
			if actorAllowed(handle) and type(startTime) == "number" and type(dur) == "number" then
				local localStart = serverTimeToLocal(startTime)
				local fExt = getMobBodyExtents(handle)
				activeCharges[handle] = {
					handle = handle, source = "LogRoll", width = 26, speed = 33, frontExt = fExt,
					startsAt = localStart, endsAt = localStart + dur + 0.1,
					unblockable = true, unparryable = true, preferDodge = true, hitFired = false,
				}
			end
			return
		end

		if evName == "IndolentSnore" and S.parry.parryAoE then
			-- Verified IndolentFXClient 37b:355: (mobHandle, blastAtServerTime, blastRadius) — UNPARRYABLE!
			local handle = resolveMobHandle(args[1]) or args[1]
			local blastAt, blastR = args[2], args[3]
			if actorAllowed(handle) and type(blastAt) == "number" then
				cancelAttackerThreats(handle, nil, "MOBDATA")
				enqueueThreat({
					attacker     = handle,
					source       = "Snore",
					geoSource    = "INDOLENT_SNORE",
					geo          = { shape = "circle", range = tonumber(blastR) or 26, offset = 0, ignoreY = true },
					hitAt        = serverTimeToLocal(blastAt),
					forceDodge   = true,
					preferDodge  = true,
					unblockable  = true,
					unparryable  = true,
					serverSynced = true,
				})
			end
			return
		end

		-- ====================================================================
		-- C3. FLOOR 35 NICHOLAS & REDNOSE LIVE COMBATEVENT LISTENERS
		-- ====================================================================
		if evName == "NicholasCrack" and S.parry.parryAoE then
			-- Verified NicholasFXClient:394: (handle, startSrvTime, originPos, dirVec, length, speed, width)
			local handle = resolveMobHandle(args[1]) or args[1]
			local startSrv, originPos, dirVec, length, speed, width = args[2], args[3], args[4], args[5], args[6], args[7]
			if actorAllowed(handle) and type(startSrv) == "number" and typeof(originPos) == "Vector3" and typeof(dirVec) == "Vector3" then
				local flatDir = Vector3.new(dirVec.X, 0, dirVec.Z)
				local unitDir = flatDir.Magnitude > 0.01 and flatDir.Unit or Vector3.new(0, 0, -1)
				local len = math.max(tonumber(length) or 150, 10)
				local spd = math.max(tonumber(speed) or 110, 10)
				local halfW = math.max((tonumber(width) or 12) * 0.5, 2)
				local localStart = serverTimeToLocal(startSrv)
				local finish = localStart + len / spd
				local crackRec = {
					origin    = originPos,
					dir       = unitDir,
					length    = len,
					speed     = spd,
					halfWidth = halfW,
					start     = localStart,
					finish    = finish,
					onPath    = false,
				}
				local hrpC = getHRP()
				local hit = hrpC and evalCrackDeadline(crackRec, hrpC.Position, 2.0) or nil
				crackRec.onPath = (hit ~= nil and hit >= now - 0.05)
				enqueueThreat({
					attacker      = handle,
					source        = "SplittingMaul:Crack",
					geoSource     = "NICHOLAS_CRACK",
					fixedOriginCF = CFrame.lookAt(originPos, originPos + unitDir),
					geo           = { shape = "lane", range = len, width = halfW * 2, offset = 0, ignoreY = true },
					crack         = crackRec,
					hitAt         = crackRec.onPath and hit or finish,
					unblockable   = true,
					anyFacing     = true,
					serverSynced  = true,
				})
			end
			return
		end

		if evName == "NicholasStomps" and S.parry.parryAoE then
			-- Verified NicholasFXClient:687: (handle, firstSrvTime, count, gapSec, radius)
			local handle = resolveMobHandle(args[1]) or args[1]
			local firstSrv, count, gapSec, radius = args[2], args[3], args[4], args[5]
			if actorAllowed(handle) and type(firstSrv) == "number" then
				local nStomps = math.clamp(math.floor(tonumber(count) or 3), 1, 8)
				local gap = math.max(tonumber(gapSec) or 0.5, 0.15)
				local rad = math.max(tonumber(radius) or 26, 4)
				local canChain = gap <= (getCombatConsts().autoParry - 0.01)
				for i = 1, nStomps do
					enqueueThreat({
						attacker     = handle,
						source       = "BootStomp#" .. i,
						geoSource    = "NICHOLAS_STOMP",
						geo          = { shape = "circle", range = rad, offset = 0, ignoreY = true },
						hitAt        = serverTimeToLocal(firstSrv + (i - 1) * gap),
						relentless   = true,
						anyFacing    = true,
						serverSynced = true,
						hitIndex     = i,
						isMulti      = i > 1,
						chainMulti   = (i > 1) and canChain,
					})
				end
			end
			return
		end

		if evName == "NicholasAxeToss" and S.parry.parryProjectiles then
			-- Verified NicholasFXClient:755 & AxeFlight:42-80: (handle, startSrvTime, startPos, turnPos, groundY, cfg)
			local handle = resolveMobHandle(args[1]) or args[1]
			local startSrv, startPos, turnPos, cfg = args[2], args[3], args[4], args[6]
			if actorAllowed(handle) and type(startSrv) == "number" and typeof(startPos) == "Vector3" and typeof(turnPos) == "Vector3" then
				local outT = (type(cfg) == "table" and tonumber(cfg.out)) or 0.6
				local hangT = (type(cfg) == "table" and tonumber(cfg.hang)) or 0.7
				local backT = (type(cfg) == "table" and tonumber(cfg.back)) or 1.15
				local rad = (type(cfg) == "table" and tonumber(cfg.radius)) or 7
				local localStart = serverTimeToLocal(startSrv)
				local hrpA = getHRP()
				local castKey = nextCastKey("AxeToss")
				local outRec = {
					leg      = "out",
					handle   = handle,
					startPos = startPos,
					turnPos  = turnPos,
					outT     = outT,
					hangT    = hangT,
					backT    = backT,
					radius   = rad,
					start    = localStart,
					finish   = localStart + outT + hangT,
					onPath   = false,
				}
				local outHit = hrpA and evalAxeTossDeadline(outRec, hrpA.Position, now, 2.0) or nil
				outRec.onPath = (outHit ~= nil and outHit >= now - 0.05)
				enqueueThreat({
					attacker      = handle,
					source        = "AxeToss:Out",
					geoSource     = "NICHOLAS_AXE_OUT",
					fixedOriginCF = CFrame.new(startPos),
					geo           = { shape = "circle", range = rad, offset = 0, ignoreY = true },
					axeFlight     = outRec,
					attackCastKey = castKey,
					hitAt         = outRec.onPath and outHit or outRec.finish,
					unblockable   = false,
					serverSynced  = true,
					hitIndex      = 1,
				})
				local backStart = localStart + outT + hangT
				local backRec = {
					leg      = "back",
					handle   = handle,
					startPos = startPos,
					turnPos  = turnPos,
					outT     = outT,
					hangT    = hangT,
					backT    = backT,
					radius   = rad,
					start    = backStart,
					finish   = backStart + backT,
					onPath   = false,
				}
				local acfRet = getActorCF(handle)
				local backHit = hrpA and evalAxeTossDeadline(backRec, hrpA.Position, now, 2.0, acfRet and acfRet.Position or startPos) or nil
				backRec.onPath = (backHit ~= nil and backHit >= now - 0.05)
				enqueueThreat({
					attacker      = handle,
					source        = "AxeToss:Return",
					geoSource     = "NICHOLAS_AXE_BACK",
					fixedOriginCF = CFrame.new(turnPos),
					geo           = { shape = "circle", range = rad, offset = 0, ignoreY = true },
					axeFlight     = backRec,
					attackCastKey = castKey,
					hitAt         = backRec.onPath and backHit or backRec.finish,
					unblockable   = false,
					serverSynced  = true,
					hitIndex      = 2,
					isMulti       = true,
				})
			end
			return
		end

		if evName == "NicholasBreath" and S.parry.parryAoE then
			-- Verified NicholasFXClient:1000: (handle, startSrvTime, duration, range, halfAngleDeg)
			local handle = resolveMobHandle(args[1]) or args[1]
			local startSrv, dur, rng, halfAngle = args[2], args[3], args[4], args[5]
			if actorAllowed(handle) and type(startSrv) == "number" then
				local localStart = serverTimeToLocal(startSrv)
				local isFP = typeof(handle) == "Instance" and handle:GetAttribute("FinalPhase") == true
				local atkB = type(PE.getMobAttack) == "function" and PE.getMobAttack("NicholasTheRenegade", "BlizzardBreath", isFP) or nil
				local hitEvery = (atkB and atkB.breath and tonumber(atkB.breath.hitEvery)) or 0.5
				local duration = math.max(tonumber(dur) or (atkB and atkB.breath and tonumber(atkB.breath.time)) or 3.0, hitEvery)
				local range = math.max(tonumber(rng) or (atkB and atkB.breath and tonumber(atkB.breath.range)) or 90, 20)
				local coneAngle = math.clamp(((tonumber(halfAngle) or (atkB and atkB.breath and tonumber(atkB.breath.angle)) or 20) * 2) + 8, 24, 180)
				cancelAttackerThreats(handle, nil, "NICHOLAS_BREATH")
				activeWhirls[handle] = {
					handle       = handle,
					source       = "BlizzardBreath",
					geoSource    = "NICHOLAS_BREATH",
					radius       = range,
					coneAngle    = coneAngle,
					again        = hitEvery,
					nextTickAt   = localStart + hitEvery,
					endsAt       = localStart + duration,
					serverSynced = true,
					anyFacing    = false,
				}
				enqueueThreat({
					attacker     = handle,
					source       = "BlizzardBreath",
					geoSource    = "NICHOLAS_BREATH",
					geo          = { shape = "cone", range = range, angle = coneAngle, offset = 0, ignoreY = true },
					hitAt        = localStart,
					relentless   = true,
					serverSynced = true,
				})
			end
			return
		end

		if evName == "NicholasBreathEnd" then
			local handle = resolveMobHandle(args[1]) or args[1]
			if handle then
				if activeWhirls[handle] and activeWhirls[handle].geoSource == "NICHOLAS_BREATH" then
					activeWhirls[handle] = nil
				end
				cancelAttackerThreats(handle, evName, "NICHOLAS_BREATH")
			end
			return
		end

		if evName == "NicholasGust" and S.parry.parryAoE then
			-- Verified NicholasFXClient:1345: (handle, startSrvTime, radius, spinDur) — UNPARRYABLE (parryable == false)!
			local handle = resolveMobHandle(args[1]) or args[1]
			local startSrv, radius = args[2], args[3]
			if actorAllowed(handle) and type(startSrv) == "number" then
				local localStart = serverTimeToLocal(startSrv)
				local rad = math.max(tonumber(radius) or 78, 15)
				for _, q in ipairs(queue) do
					if not q.handled and q.attacker == handle and q.geoSource == "NICHOLAS_GUST" then
						q.hitAt = localStart
						q.geo = { shape = "circle", range = rad, offset = 0, ignoreY = true }
						q.serverSynced = true
						q.forceDodge = true
						q.preferDodge = true
						q.unblockable = true
						q.unparryable = true
						return
					end
				end
				enqueueThreat({
					attacker     = handle,
					source       = "FrostGust",
					geoSource    = "NICHOLAS_GUST",
					geo          = { shape = "circle", range = rad, offset = 0, ignoreY = true },
					hitAt        = localStart,
					forceDodge   = true,
					preferDodge  = true,
					unblockable  = true,
					unparryable  = true,
					serverSynced = true,
				})
			end
			return
		end

		if evName == "NicholasIcicles" and S.parry.parryAoE then
			-- Verified NicholasFXClient:1491: (handle, positionsArray, impactSrvTime, radius, waveIdx, shoutTime)
			local handle = resolveMobHandle(args[1]) or args[1]
			local positions, impactSrv, radius, waveIdx = args[2], args[3], args[4], args[5]
			local hrpI = getHRP()
			if actorAllowed(handle) and hrpI and type(positions) == "table" and type(impactSrv) == "number" then
				local localHitAt = serverTimeToLocal(impactSrv)
				local rad = math.max(tonumber(radius) or 10, 3)
				local maxDist = rad + 18
				local nearPts = {}
				for idx, p in ipairs(positions) do
					if typeof(p) == "Vector3" then
						local dx = hrpI.Position.X - p.X
						local dz = hrpI.Position.Z - p.Z
						local dXZ = math.sqrt(dx * dx + dz * dz)
						if dXZ <= maxDist then
							table.insert(nearPts, { pos = p, dist = dXZ, idx = idx })
						end
					end
				end
				table.sort(nearPts, function(a, b) return a.dist < b.dist end)
				for k = 1, math.min(#nearPts, 6) do
					local entry = nearPts[k]
					enqueueThreat({
						attacker      = handle,
						source        = "IcicleRain",
						geoSource     = "NICHOLAS_ICICLE",
						shotId        = "icicle:" .. tostring(waveIdx or 1) .. ":" .. tostring(entry.idx),
						fixedOriginCF = CFrame.new(entry.pos),
						geo           = { shape = "circle", range = rad, offset = 0, ignoreY = true },
						hitAt         = localHitAt,
						unblockable   = true,
						anyFacing     = true,
						serverSynced  = true,
					})
				end
			end
			return
		end

		if evName == "NPCClip" and S.parry.parryAoE then
			-- Verified NicholasMoveFXClient:619-639 & MobData:7443: GraspCatch triggers slam splash after smashAt (0.7s).
			local handle = resolveMobHandle(args[1]) or args[1]
			local clipName, opts = args[2], args[3]
			if clipName == "GraspCatch" and actorAllowed(handle) and typeof(handle) == "Instance" and handle:GetAttribute("MobId") == "NicholasTheRenegade" then
				local from = (type(opts) == "table" and tonumber(opts.from)) or 0
				local isFP = handle:GetAttribute("FinalPhase") == true
				local atkG = type(PE.getMobAttack) == "function" and PE.getMobAttack("NicholasTheRenegade", "GlacialGrasp", isFP) or nil
				local smashAt = (atkG and atkG.grasp and tonumber(atkG.grasp.smashAt)) or 0.7
				local splashR = (atkG and atkG.grasp and tonumber(atkG.grasp.splashRadius)) or 22
				enqueueThreat({
					attacker    = handle,
					source      = "GlacialGrasp:Smash",
					geoSource   = "NICHOLAS_GRASP_SMASH",
					geo         = { shape = "circle", range = splashR + 6, offset = 0, ignoreY = true },
					hitAt       = now + math.max(smashAt - from, 0.05),
					unblockable = true,
					anyFacing   = true,
				})
			end
			return
		end

		if evName == "RednoseSpines" and S.parry.parryProjectiles then
			-- Verified RednoseFXClient:378-445: (handle, startSrvTime, speed, rows = {{from, dir, reach}, ...}, color)
			local handle = resolveMobHandle(args[1]) or args[1]
			local startSrv, speed, rows = args[2], args[3], args[4]
			if actorAllowed(handle) and type(startSrv) == "number" and type(speed) == "number" and speed > 1 and type(rows) == "table" then
				local localBorn = serverTimeToLocal(startSrv)
				local castKey = nextCastKey("RednoseSpines")
				for rIdx, row in ipairs(rows) do
					if type(row) == "table" and typeof(row[1]) == "Vector3" and typeof(row[2]) == "Vector3" and type(row[3]) == "number" and row[3] > 0 then
						local dir = row[2]
						if dir.Magnitude > 1e-4 then
							local unitDir = dir.Unit
							local flyDur = row[3] / speed
							activeProjectiles[{}] = {
								id            = "spine:" .. tostring(rIdx) .. ":" .. tostring(startSrv),
								shooter       = handle,
								weaponId      = "AntlerVolley",
								origin        = row[1],
								vel           = unitDir * speed,
								gravity       = 0,
								bornAt        = localBorn,
								expiresAt     = localBorn + flyDur + 0.12,
								unblockable   = false,
								serverSynced  = true,
								attackCastKey = castKey,
							}
						end
					end
				end
			end
			return
		end

		if evName == "RednoseBeam" and S.parry.parryAoE then
			-- Verified RednoseFXClient:20-26, 456-461, 475-565, 822-827:
			-- sweeps from t0+1.15 to t0+2.45 across v2 in [-0.6, +0.6] via CFrame.fromAxisAngle(Y, -v2) * look * 22.
			local handle = resolveMobHandle(args[1]) or args[1]
			local t0Srv, center, lookVec = args[2], args[3], args[4]
			if actorAllowed(handle) and type(t0Srv) == "number" and typeof(center) == "Vector3" and typeof(lookVec) == "Vector3" then
				local flatLook = Vector3.new(lookVec.X, 0, lookVec.Z)
				if flatLook.Magnitude > 1e-4 then
					flatLook = flatLook.Unit
					local start = serverTimeToLocal(t0Srv + 1.15)
					local finish = serverTimeToLocal(t0Srv + 2.45)
					local yaw = math.atan2(flatLook.X, flatLook.Z) + 0.6
					local sweep = {
						center = center,
						yaw    = yaw,
						speed  = -1.2 / 1.30,
						start  = start,
						finish = finish,
						inner  = 0.01,
						outer  = 25.5,
						thick  = 2.6,
						onPath = false,
					}
					cancelAttackerThreats(handle, nil, "REDNOSE_BEAM")
					local hrpB = getHRP()
					local hit = hrpB and sweepDeadline(sweep, hrpB.Position, now) or nil
					sweep.onPath = not not hit
					enqueueThreat({
						attacker      = handle,
						source        = "GuidingLight",
						geoSource     = "REDNOSE_BEAM",
						fixedOriginCF = CFrame.new(center),
						geo           = { shape = "circle", range = 25.5, offset = 0, ignoreY = true },
						sweep         = sweep,
						hitAt         = hit or finish,
						unblockable   = true,
						preferDodge   = false,
						unparryable   = false,
						anyFacing     = true,
						serverSynced  = true,
					})
				end
			end
			return
		end

		if evName == "RednoseBeamEnd" then
			local handle = resolveMobHandle(args[1]) or args[1]
			if handle then
				cancelAttackerThreats(handle, evName, "REDNOSE_BEAM")
			end
			return
		end

		-- D. Player PvP Special Events (HammerThrow, HammerSplash, FaultLine, DragonLeap, Trait Hammer, Afterimage, SkillMotion, Action)
		if evName == "HammerThrow" or evName == "NPCHammerThrow" then
			-- Verified CombatClient:7162 & LightningFX.playerHammerThrow: (model, fromPos, toPos, flight, ripAt, catchAt, blast, sentAt)
			local actor, fromPos, toPos, flight, ripAt, catchAt, blast, sentAt = args[1], args[2], args[3], args[4], args[5], args[6], args[7], args[8]
			if actorAllowed(actor) and typeof(fromPos) == "Vector3" and typeof(toPos) == "Vector3" then
				local delta = toPos - fromPos
				local dist = delta.Magnitude
				local hasSrvTime = (typeof(sentAt) == "number")
				local elapsed = hasSrvTime and math.max(Workspace:GetServerTimeNow() - sentAt, 0) or 0
				local flightSec = tonumber(flight)
				local remFlight = (flightSec and flightSec > 0.05) and math.max(flightSec - elapsed, 0.05) or nil
				local spd = remFlight and (dist / remFlight) or ((evName == "NPCHammerThrow") and 170 or 120)
				local castKey = nextCastKey("HammerThrow")
				if dist > 1 then
					local flyDur = remFlight or (dist / spd)
					-- Phase 1: Outward flight
					activeProjectiles[{}] = {
						shooter = actor, weaponId = "HammerThrow", origin = fromPos,
						vel = delta.Unit * spd, gravity = 0, bornAt = now,
						expiresAt = now + flyDur + 0.45,
						unblockable = (evName == "NPCHammerThrow"),
						serverSynced = hasSrvTime,
						attackCastKey = castKey,
					}
					-- Phase 2: Ground impact blast at toPos
					local blastRad = tonumber(blast)
					if blastRad and blastRad > 0 and S.parry.parryAoE then
						enqueueThreat({
							attacker      = actor,
							source        = "HammerThrow:Blast",
							attackCastKey = castKey,
							geoSource     = "PVP_SPLASH",
							fixedOriginCF = CFrame.new(toPos),
							geo           = { shape = "circle", range = blastRad, offset = 0 },
							hitAt         = now + flyDur,
							preferDodge   = (evName == "NPCHammerThrow"),
							unblockable   = (evName == "NPCHammerThrow"),
							serverSynced  = hasSrvTime,
						})
					end
					-- Phase 3: Kingsmaul boomerang return from toPos back to live wielder position over [ripAt, catchAt]
					local ripSec, catchSec = tonumber(ripAt), tonumber(catchAt)
					if ripSec and catchSec and catchSec > (ripSec + 0.04) then
						local ripLocal = now + math.max(ripSec - elapsed, 0.02)
						local retDur = math.max(catchSec - ripSec, 0.05)
						activeProjectiles[{}] = {
							shooter = actor, weaponId = "HammerThrow:Return", origin = toPos,
							vel = (-delta.Unit) * (dist / retDur), gravity = 0, bornAt = ripLocal,
							expiresAt = ripLocal + retDur + 0.35,
							returnToActor = actor, returnDur = retDur,
							unblockable = (evName == "NPCHammerThrow"),
							serverSynced = hasSrvTime,
							attackCastKey = nextCastKey("HammerReturn"),
						}
					end
				end
			end
			return
		end

		if evName == "FaultLine" and S.parry.parryAoE then
			-- Verified CombatClient:7135: ("FaultLine", actor, pointsList, radius, color)
			local actor, pts, radius = args[1], args[2], args[3]
			if (actor == nil or actorAllowed(actor)) and type(pts) == "table" and #pts > 0 then
				local hrp = getHRP()
				local rad = tonumber(radius) or 5
				local nPts = #pts
				local castKey = nextCastKey("FaultLine")
				local ccConsts = getCombatConsts()
				for idx, pt in ipairs(pts) do
					if typeof(pt) == "Vector3" then
						local closeEnough = (not hrp) or (Vector3.new(hrp.Position.X - pt.X, 0, hrp.Position.Z - pt.Z).Magnitude <= rad + (tonumber(S.parry.extraRange) or 3.5) + 12)
						if closeEnough then
							local delay = (nPts > 1) and ((idx - 1) / (nPts - 1) * 0.30) or 0
							enqueueThreat({
								attacker      = actor or "FaultLine",
								source        = "FaultLine",
								attackCastKey = castKey,
								geoSource     = "PVP_FAULTLINE",
								fixedOriginCF = CFrame.new(pt),
								geo           = { shape = "circle", range = rad, offset = 0, ignoreY = true },
								hitAt         = now + math.max(delay, 0.06),
								hitIndex      = idx,
								isMulti       = idx > 1,
								chainMulti    = idx > 1,
								autoParryWin  = ccConsts.autoParry,
							})
						end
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
				-- DragonLeap is shared; only the equipped leap's move data identifies a deathblow.
				local po = LS.shared("PlayerOf")
				local model = resolveMobModel(actor) or actor
				local owner = po and type(po.character) == "function" and po.character(model) or Players:GetPlayerFromCharacter(model)
				local moves = owner and cc and cc.ItemMoves and cc.ItemMoves[owner:GetAttribute("WeaponId")]
				local leap = moves and moves.Charged
				local defRad = (cc and type(cc.DragonLeap) == "table" and tonumber(cc.DragonLeap.radius)) or 10
				enqueueThreat({
					attacker      = actor,
					source        = "DragonLeap",
					geoSource     = "PVP_LEAP",
					deathblow     = leap and leap.leap ~= nil and leap.deathblow ~= nil,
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

		local function resolveAfterimageSwing(actor)
			local cc = LS.shared("CombatConfig")
			local po = LS.shared("PlayerOf")
			local model = resolveMobModel(actor) or actor
			local owner = (po and type(po.character) == "function" and po.character(model))
				or (Players and type(Players.GetPlayerFromCharacter) == "function" and Players:GetPlayerFromCharacter(model))
				or nil
			local wType = (owner and owner:GetAttribute("WeaponType"))
				or (typeof(model) == "Instance" and model:GetAttribute("WeaponType"))
				or "OneHandedSword"
			local wId = (owner and owner:GetAttribute("WeaponId"))
				or (typeof(model) == "Instance" and model:GetAttribute("WeaponId"))
				or nil
			local comboTbl = (cc and type(cc.comboFor) == "function") and select(2, pcall(cc.comboFor, wType, wId))
				or (cc and cc.Combos and cc.Combos[wType])
				or nil
			local mv1 = type(comboTbl) == "table" and comboTbl[1] or nil
			local wu = (mv1 and tonumber(mv1.windup)) or 0.35
			local h1 = (mv1 and type(mv1.hits) == "table" and mv1.hits[1]) or nil
			local hAt = (h1 and tonumber(h1.at)) or 0.06
			local rng = (h1 and (tonumber(h1.range) or 0) > 0 and tonumber(h1.range)) or 9.5
			local wid = (h1 and (tonumber(h1.width) or 0) > 0 and tonumber(h1.width)) or 8.5
			local stepPad = math.max(0, (mv1 and tonumber(mv1.step)) or 0)
			return wu + hAt, rng + stepPad, wid
		end

		if evName == "Afterimage" then
			-- Verified StatSkillClient:4040-4171: ghost spawns at t=0, then at strikeAfter (1.0s) plays comboFor(wType, wId)[1]!
			local actor, cf = args[1], args[2]
			if actorAllowed(actor) and typeof(cf) == "CFrame" then
				cancelAttackerThreats(actor, nil, "PVP_AFTERIMAGE")
				local ss = LS.shared("StatSkills")
				local strikeAfter = (ss and type(ss.Afterimage) == "table" and tonumber(ss.Afterimage.strikeAfter)) or 1.0
				local swingDelay, rng, wid = resolveAfterimageSwing(actor)
				enqueueThreat({
					attacker      = actor,
					source        = "Stat:Afterimage",
					attackCastKey = nextCastKey("Afterimage"),
					geoSource     = "PVP_AFTERIMAGE",
					fixedOriginCF = cf,
					geo           = { shape = "lane", range = rng, width = wid, offset = 0 },
					hitAt         = now + strikeAfter + swingDelay,
				})
			end
			return
		end

		if evName == "AfterimageSwing" then
			-- Exact re-aimed ghost CFrame & swing onset (StatSkillClient:4046,4166)
			local actor, cf = args[1], args[2]
			if actorAllowed(actor) and typeof(cf) == "CFrame" then
				local prevKey = nil
				for _, q in ipairs(queue) do
					if q.attacker == actor and q.geoSource == "PVP_AFTERIMAGE" and not q.handled then
						prevKey = q.attackCastKey
						break
					end
				end
				cancelAttackerThreats(actor, nil, "PVP_AFTERIMAGE")
				local swingDelay, rng, wid = resolveAfterimageSwing(actor)
				enqueueThreat({
					attacker      = actor,
					source        = "Stat:Afterimage",
					attackCastKey = prevKey or nextCastKey("Afterimage"),
					geoSource     = "PVP_AFTERIMAGE",
					fixedOriginCF = cf,
					geo           = { shape = "lane", range = rng, width = wid, offset = 0 },
					hitAt         = now + swingDelay,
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
			if actor then
				activeSkillCastKeys[actor] = nil
				cancelAttackerThreats(actor, evName)
			end
			return
		end

		-- Build scripted time-windowed dash trajectory for skills & lunging moves (supports both {speed,duration} in SkillData & {distance,time}!)
		local function parseDashSeg(seg, startAt, sign)
			if type(seg) ~= "table" then return nil end
			local dur = math.max(tonumber(seg.duration) or tonumber(seg.time) or 0.18, 0.04)
			local spd = tonumber(seg.speed)
			if not spd or spd <= 0 then
				local dist = tonumber(seg.distance) or 0
				if dist > 0 then
					spd = dist / dur
				end
			end
			if spd and spd > 0 then
				local t0 = startAt + (tonumber(seg.at) or 0)
				return { t0 = t0, t1 = t0 + dur, speed = spd, dirSign = sign }
			end
			return nil
		end

		local function buildSkillDashSchedule(rawSk, startAt)
			if type(rawSk) ~= "table" then return nil end
			local sched = nil
			local sBack = parseDashSeg(rawSk.dashBack, startAt, -1)
			if sBack then
				sched = sched or {}
				sched[#sched + 1] = sBack
			end
			local sFwd = parseDashSeg(rawSk.dash, startAt, 1)
			if sFwd then
				sched = sched or {}
				sched[#sched + 1] = sFwd
			end
			if type(rawSk.dashes) == "table" then
				for _, seg in ipairs(rawSk.dashes) do
					local s = parseDashSeg(seg, startAt, 1)
					if s then
						sched = sched or {}
						sched[#sched + 1] = s
					end
				end
			end
			return sched
		end

		-- Helper to build accurate PvP skill hitbox (Leap 360°, Maelstrom Spin 360°, Dash-through rear trail, Area circle, Lane)
		local function buildSkillGeo(sk, h, charge, leapRadiusOverride)
			local hRng = (tonumber(h.range) or 0) > 0 and tonumber(h.range) or nil
			local hWid = (tonumber(h.width) or 0) > 0 and tonumber(h.width) or nil
			if sk.leapCfg or (type(sk.leap) == "table") then
				if type(leapRadiusOverride) == "number" and leapRadiusOverride > 0 then
					return { shape = "circle", range = leapRadiusOverride, offset = 0 }
				end
				local lc = sk.leapCfg or sk.leap
				local rMin = tonumber(lc.radius) or 10
				local rMax = tonumber(lc.radiusMax) or rMin
				local c = math.clamp(tonumber(charge) or 0, 0, 1)
				return { shape = "circle", range = rMin + c * (rMax - rMin), offset = 0 }
			elseif sk.spin then
				-- Maelstrom (walkScale=3.125) closes distance rapidly during spin; add 3.5-stud movement pad
				return { shape = "circle", range = math.max(hRng or 8, (hWid or 16) * 0.5) + 3.5, offset = 0 }
			elseif h.area then
				return { shape = "circle", range = h.area, atAhead = math.max((hRng or 8) - h.area, 0), offset = 0 }
			else
				local rng = hRng or ((tonumber(sk.range) or 0) > 0 and tonumber(sk.range) or 8)
				local rawSk = sk.raw or sk
				local isThrough = (sk.dashThrough == true) or (type(rawSk.dash) == "table" and rawSk.dash.through == true)
				local rawDashDist = (type(rawSk.dash) == "table")
					and (tonumber(rawSk.dash.distance) or ((tonumber(rawSk.dash.speed) or 0) * (tonumber(rawSk.dash.duration) or tonumber(rawSk.dash.time) or 0)))
					or 0
				local rearExt = isThrough and math.max(tonumber(sk.dashReach) or rawDashDist, 12) or 0
				return {
					shape   = "lane",
					range   = rng,
					width   = hWid or ((tonumber(sk.width) or 0) > 0 and tonumber(sk.width) or 8),
					rearExt = rearExt > 0 and rearExt or nil,
					offset  = 0,
				}
			end
		end

		local function isChainHit(hitsList, idx, autoWin)
			if type(hitsList) ~= "table" or idx <= 1 then return false end
			local curAt = tonumber(hitsList[idx] and hitsList[idx].at)
			local prevAt = tonumber(hitsList[idx - 1] and hitsList[idx - 1].at)
			return (curAt ~= nil and prevAt ~= nil and (curAt - prevAt) >= 0 and (curAt - prevAt) <= (autoWin or 0.45))
		end

		-- CombatClient:3830-3852,6042-6093. Follow-ups only exist when their event arrives.
		if evName == "Countered" or evName == "SkillLunge" or evName == "SkillChain" or evName == "SkillFinish" then
			local actor, id, step = args[1], args[2], args[3]
			if not actorAllowed(actor) or type(id) ~= "string" then return end
			local skill = PE.skillById[id]
			local raw = skill and skill.raw
			local follow = raw and raw.followUp
			local part
			if evName == "Countered" then
				part = raw and raw.counter
			elseif evName == "SkillLunge" then
				part = follow and follow.stance and follow.stance.lunge
			elseif evName == "SkillChain" then
				local chain = follow and (follow.chain or follow.volley)
				part = chain and chain.steps and chain.steps[step]
			else
				part = follow and follow.finish
			end
			if not part or not part.hits then
				PE.pushLog("SKIP", actor, id, { stage = "ingest", note = evName .. " catalog miss" })
				return
			end
			if evName == "Countered" then
				cancelAttackerThreats(actor, nil, "SKILL_WINDUP")
			end
			local windup = evName == "Countered" and 0 or (tonumber(part.windup) or 0)
			local dashSched = buildSkillDashSchedule(part, now + windup)
			local ccConsts = getCombatConsts()
			local castKey = nextCastKey(id .. ":" .. evName .. tostring(step or ""))
			for index, hit in ipairs(part.hits) do
				if hit.bolt then
					-- Await StormBolt for the aim point; the caster is not the impact center.
					PE.pushLog("SKIP", actor, id, { stage = "deferred", hitIndex = index, note = "Await StormBolt" })
				else
					local chained = isChainHit(part.hits, index, ccConsts.autoParry)
					enqueueThreat({
						attacker = actor, source = id .. ":" .. evName .. (evName == "SkillChain" and tostring(step) or ""),
						attackCastKey = castKey,
						geoSource = "PVP_FOLLOWUP", geo = buildSkillGeo(part, hit, 0),
						dashSchedule = dashSched,
						hitAt = now + windup + hit.at, hitIndex = index, isMulti = index > 1,
						chainMulti = chained, autoParryWin = chained and ccConsts.autoParry or nil,
						unblockable = part.unblockable == true, deathblow = part.deathblow ~= nil,
					})
				end
			end
			return
		end

		-- Exact zero-latency Player SkillMotion (replaces windup estimate, feint-proof & AugmentState.widen aware!)
		-- Verified CombatClient:6248: (actor, skillId, charge)
		if evName == "SkillMotion" then
			local rawActor, skillId, charge = args[1], args[2], args[3]
			if not actorAllowed(rawActor) or type(skillId) ~= "string" then return end
			local sharedCastKey = activeSkillCastKeys[rawActor]
			activeSkillCastKeys[rawActor] = nil
			cancelAttackerThreats(rawActor, nil, "SKILL_WINDUP")
			local sk = PE.skillById[skillId]
			if sk then
				local hitsToUse = sk.hits
				local leapRadOverride = nil
				local motionSpec = type(sk.raw) == "table" and sk.raw or nil
				if sk.leapCfg and typeof(charge) == "number" and motionSpec then
					local cc = LS.shared("CombatConfig")
					if cc and type(cc.leapFor) == "function" then
						local okL, scaled = pcall(cc.leapFor, table.clone(motionSpec), charge)
						if okL and type(scaled) == "table" then
							motionSpec = scaled
							if type(scaled.hits) == "table" and #scaled.hits > 0 then
								hitsToUse = scaled.hits
							end
							if type(scaled.leap) == "table" and tonumber(scaled.leap.radius) then
								leapRadOverride = tonumber(scaled.leap.radius)
							end
						end
					end
				end
				-- Apply AugmentState.widen (1.4x width/area/leap radius when Charged Memory Augment reaches charge >= 1)
				if typeof(charge) == "number" and charge >= 1 and motionSpec then
					local aug = LS.shared("AugmentState")
					local po = LS.shared("PlayerOf")
					local model = resolveMobModel(rawActor) or rawActor
					local pl = (po and type(po.character) == "function" and po.character(model))
						or (Players and type(Players.GetPlayerFromCharacter) == "function" and Players:GetPlayerFromCharacter(model))
						or nil
					if aug and type(aug.widen) == "function" and pl then
						local okW, widened = pcall(aug.widen, pl, sk.raw, motionSpec, charge)
						if okW and type(widened) == "table" then
							if type(widened.hits) == "table" and #widened.hits > 0 then
								hitsToUse = widened.hits
							end
							if type(widened.leap) == "table" and tonumber(widened.leap.radius) then
								leapRadOverride = tonumber(widened.leap.radius)
							end
						end
					end
				end
				local ccConsts = getCombatConsts()
				local dashSched = buildSkillDashSchedule(sk.raw, now)
				local castKey = sharedCastKey or nextCastKey("Skill:" .. skillId)
				for idx, h in ipairs(hitsToUse) do
					if h.bolt then
						PE.pushLog("SKIP", rawActor, sk.id, { stage = "deferred", hitIndex = idx, note = "Await StormBolt" })
					else
						local chained = isChainHit(hitsToUse, idx, ccConsts.autoParry)
						enqueueThreat({
							attacker      = rawActor,
							source        = sk.name,
							attackCastKey = castKey,
							geoSource     = "PVP_SKILLMOTION",
							geo           = buildSkillGeo(sk, h, charge, leapRadOverride),
							dashSchedule  = dashSched,
							hitAt         = now + (tonumber(h.at) or 0.08),
							forceDodge    = sk.unblockable,
							unblockable   = sk.unblockable,
							hitIndex      = idx,
							isMulti       = idx > 1,
							chainMulti    = chained,
							autoParryWin  = chained and ccConsts.autoParry or nil,
						})
					end
				end
			end
			return
		end

		-- Full PvP Player & Bot Actions ("Action", actor, subKind, moveKey, weaponType, speedTag)
		-- Verified against CombatClient:6009: (actor, subKind, moveKey, weaponType, speedTag)
		if evName == "Action" then
			local rawActor, subKind, moveKey, weaponType, speedTag = args[1], args[2], args[3], args[4], args[5]
			if not actorAllowed(rawActor) then return end
			local cc = LS.shared("CombatConfig")
			local po = LS.shared("PlayerOf")
			local hs = LS.shared("HolySword")
			local actorModel = resolveMobModel(rawActor) or rawActor
			local pl = po and type(po.character) == "function" and po.character(actorModel) or Players:GetPlayerFromCharacter(actorModel)
			local isRealPlayer = (typeof(rawActor) == "Instance" and rawActor:IsA("Model")
				and Players and type(Players.GetPlayerFromCharacter) == "function" and Players:GetPlayerFromCharacter(rawActor) ~= nil)
			local wpId = pl and pl:GetAttribute("WeaponId") or nil
			local haste = (cc and type(cc.hasteOf) == "function") and cc.hasteOf(pl) or nil
			local shield = (cc and type(cc.shieldOf) == "function") and cc.shieldOf(pl) or false
			local holy = (hs and type(hs.active) == "function") and hs.active(pl) or false

			if subKind == "Skill" and type(moveKey) == "string" then
				cancelWindupThreats(rawActor)
				local sk = PE.skillById[moveKey]
				if sk then
					local castKey = nextCastKey("Skill:" .. sk.id)
					activeSkillCastKeys[rawActor] = castKey
					-- SkillParts unblockable grab skills (e.g. NeriusSkewer: grabAt = 1.45s, never fires SkillMotion!)
					if sk.isGrabSkill then
						enqueueThreat({
							attacker      = rawActor,
							source        = sk.name,
							attackCastKey = castKey,
							geoSource     = "SKILL_GRAB",
							geo           = { shape = "lane", range = tonumber(sk.grabRange) or 7, width = tonumber(sk.grabWidth) or 6, offset = 0 },
							hitAt         = now + (tonumber(sk.grabAt) or 1.45),
							forceDodge    = true,
							preferDodge   = true,
							unblockable   = true,
							unparryable   = true,
						})
						return
					end
					local ccConsts = getCombatConsts()
					local dashSched = buildSkillDashSchedule(sk.raw, now + sk.windup)
					local firstAt = tonumber(sk.hits[1] and sk.hits[1].at) or 0.10
					local aug = LS.shared("AugmentState")
					local holdMax = (cc and type(cc.SkillHold) == "table" and tonumber(cc.SkillHold.max)) or 3.0
					if aug and type(aug.holdMax) == "function" and pl and type(sk.raw) == "table" then
						local okH, hm = pcall(aug.holdMax, pl, sk.raw)
						if okH and type(hm) == "number" and hm > 0 then holdMax = hm end
					end
					local hasNativeHold = (sk.leapCfg ~= nil) or (type(sk.raw) == "table" and (tonumber(sk.raw.hold) or 0) > 0)
					for idx, h in ipairs(sk.hits) do
						if h.bolt then
							PE.pushLog("SKIP", rawActor, sk.id, { stage = "deferred", hitIndex = idx, note = "Await StormBolt" })
						else
							local chained = isChainHit(sk.hits, idx, ccConsts.autoParry)
							enqueueThreat({
								attacker               = rawActor,
								source                 = sk.name,
								attackCastKey          = castKey,
								geoSource              = "SKILL_WINDUP",
								geo                    = buildSkillGeo(sk, h, 0),
								dashSchedule           = dashSched,
								hitAt                  = now + sk.windup + (h.at or 0.1),
								forceDodge             = sk.unblockable,
								unblockable            = sk.unblockable,
								hitIndex               = idx,
								isMulti                = idx > 1,
								chainMulti             = chained,
								autoParryWin           = chained and ccConsts.autoParry or nil,
								isPlayerSkillWindup    = isRealPlayer,
								skillFirstAt           = firstAt,
								skillAlwaysAwaitMotion = hasNativeHold,
								holdExpiresAt          = isRealPlayer and (now + sk.windup + holdMax + 0.65) or nil,
							})
						end
					end
				end
			elseif subKind == "Combo" and cc then
				cancelWindupThreats(rawActor)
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
					local stepPad = math.max(0, tonumber(mv.step) or 0)
					-- CombatClient:1686-1689 & CombatConfig.LightAttackSlow = 1.0: PvP M1 combos advance at full walk/sprint speed (~18 st/s unless mv.still)!
					local comboWalkSpd = (mv.still == true) and (tonumber(mv.walkSpeed) or 7) or math.max(tonumber(mv.walkSpeed) or 0, 18)
					local hitsList = mv.hits or { { at = 0.05, range = 8.5, width = 8.5 } }
					local ccConsts = getCombatConsts()
					local castKey = nextCastKey(tostring(weaponType) .. ":C" .. tostring(moveKey))
					for idx, h in ipairs(hitsList) do
						local hRng = (tonumber(h.range) or 0) > 0 and tonumber(h.range) or 8.5
						local hWid = (tonumber(h.width) or 0) > 0 and tonumber(h.width) or 8.5
						local chained = isChainHit(hitsList, idx, ccConsts.autoParry)
						enqueueThreat({
							attacker      = rawActor,
							source        = tostring(weaponType) .. ":C" .. tostring(moveKey),
							attackCastKey = castKey,
							geoSource     = "PVP_COMBO",
							geo           = { shape = "lane", range = hRng + stepPad, width = hWid, offset = 0, walkSpeed = comboWalkSpd },
							hitAt         = now + wu + (tonumber(h.at) or 0.05),
							unblockable   = (mv.unblockable == true) or (tonumber(moveKey) == 4 and #hitsList == 1 and weaponType ~= "Dagger" and weaponType ~= "Rapier"),
							hitIndex      = idx,
							isMulti       = idx > 1,
							chainMulti    = chained,
							autoParryWin  = chained and ccConsts.autoParry or nil,
						})
					end
				end
			elseif subKind == "Move" and cc then
				cancelWindupThreats(rawActor)
				local okM, moveTbl = pcall(function()
					if type(cc.movesFor) == "function" then
						return cc.movesFor(weaponType, wpId, holy, shield)
					end
					return cc.Moves and cc.Moves[weaponType]
				end)
				local mv = okM and type(moveTbl) == "table" and moveTbl[moveKey] or nil
				if type(mv) == "table" then
					local ccConsts = getCombatConsts()
					local wu = tonumber(mv.windup) or 0.35
					local isCharged = (type(cc.isCharged) == "function" and cc.isCharged(moveKey)) or moveKey == "Charged" or moveKey == "ChargedAlt"
					local isLeapMove = type(mv.leap) == "table"
					local stepPad = (mv.step ~= nil) and math.max(0, tonumber(mv.step) or 0) or (isLeapMove and 0 or ccConsts.swingStep)
					-- M2Perks lunges (Spear 14-stud / 0.32s, Rapier 16-stud / 0.30s) start immediately at t0 = now (CombatClient:1778)!
					local lunge = (type(mv.m2) == "table" and type(mv.m2.lunge) == "table") and mv.m2.lunge
						or (type(mv.lunge) == "table" and mv.lunge)
						or nil
					local moveDashSched = nil
					if lunge and (tonumber(lunge.distance) or 0) > 0 then
						local lDist = tonumber(lunge.distance)
						local lDur = math.max(tonumber(lunge.time) or tonumber(lunge.duration) or 0.30, 0.05)
						moveDashSched = { { t0 = now, t1 = now + lDur, speed = lDist / lDur, dirSign = 1 } }
					elseif moveKey == "RunSlash" or mv.stepNow == true then
						-- CombatClient:1657,1780-1824: RunSlash ChaseAttack dashes up to ChaseAttack.most (18 studs) over windup + hit1.at!
						local acf = getActorCF(rawActor)
						local myHrp = getHRP()
						if acf and myHrp then
							local toMe = Vector3.new(myHrp.Position.X - acf.Position.X, 0, myHrp.Position.Z - acf.Position.Z)
							local fFwd = Vector3.new(acf.LookVector.X, 0, acf.LookVector.Z)
							if toMe.Magnitude > 1.0 and toMe.Magnitude <= 26.0 and fFwd.Magnitude > 0.05 and fFwd.Unit:Dot(toMe.Unit) >= 0.45 then
								local h1 = type(mv.hits) == "table" and mv.hits[1]
								local v42 = math.max(wu + ((h1 and tonumber(h1.at)) or tonumber(mv.motion) or 0.08), 0.12)
								local myV = myHrp.AssemblyLinearVelocity or Vector3.zero
								local fleeAdv = math.max(Vector3.new(myV.X, 0, myV.Z):Dot(toMe.Unit), 0) * v42
								local chaseCfg = type(cc.ChaseAttack) == "table" and cc.ChaseAttack or nil
								local chaseClose = (chaseCfg and tonumber(chaseCfg.close)) or 4.0
								local chaseMost = (chaseCfg and tonumber(chaseCfg.most)) or 18.0
								local chaseStep = math.clamp(toMe.Magnitude + fleeAdv - chaseClose, stepPad, chaseMost)
								stepPad = 0
								moveDashSched = { { t0 = now, t1 = now + v42, speed = chaseStep / v42, dirSign = 1 } }
							end
						end
					end
					-- Nerius boss weapon slashes/thrusts (Heartrend 12, Heartskewer 19.6 / 9.2, Heartsplinter 11.7)
					local neriusReach, neriusWid = 0, 0
					if type(mv.neriusSlash) == "table" then
						local ns = type(mv.neriusSlash.slash) == "table" and mv.neriusSlash.slash
							or (type(cc.HeartrendSlash) == "table" and cc.HeartrendSlash)
							or nil
						if type(ns) == "table" then
							if ns.kind == "thrust" then
								neriusReach = (tonumber(ns.to) or 0) + (tonumber(ns.splash) or 0)
								neriusWid = (tonumber(ns.width) or 2) + (tonumber(ns.splash) or 0) * 2
							elseif tonumber(ns.radius) then
								neriusReach = tonumber(ns.radius)
								neriusWid = tonumber(ns.radius) * 1.5
							end
						elseif mv.neriusSlash.slash == nil then
							neriusReach = 12
							neriusWid = 16
						end
					end
					local hitsList = mv.hits or { { at = 0.10, range = 9.5, width = 10 } }
					local castKey = nextCastKey(tostring(weaponType) .. ":" .. tostring(moveKey))
					for idx, h in ipairs(hitsList) do
						local rawRng = tonumber(h.range) or 0
						local rawWid = tonumber(h.width) or 0
						local geo
						if isLeapMove and rawRng <= 0 and rawWid <= 0 then
							-- Leap moves (e.g. Dragonslayer.Charged with range=0,width=0): use leap radius circle instead of broken 0x0 lane
							geo = { shape = "circle", range = tonumber(mv.leap.radius) or 16, offset = 0 }
						else
							local hRng = math.max(rawRng > 0 and rawRng or 9.5, neriusReach)
							local hWid = math.max(rawWid > 0 and rawWid or 10, neriusWid)
							geo = h.area
								and { shape = "circle", range = h.area, atAhead = math.max(hRng - h.area, 0), offset = 0 }
								or  { shape = "lane", range = hRng + stepPad, width = hWid, offset = 0 }
						end
						local chained = isChainHit(hitsList, idx, ccConsts.autoParry)
						enqueueThreat({
							attacker      = rawActor,
							source        = tostring(weaponType) .. ":" .. tostring(moveKey),
							attackCastKey = castKey,
							geoSource     = isCharged and "PVP_CHARGED" or "PVP_MOVE",
							geo           = geo,
							dashSchedule  = moveDashSched,
							hitAt         = now + wu + (tonumber(h.at) or 0.10),
							deathblow     = mv.deathblow ~= nil,
							unblockable   = mv.unblockable == true,
							hitIndex      = idx,
							isMulti       = idx > 1,
							chainMulti    = chained,
							autoParryWin  = chained and ccConsts.autoParry or nil,
						})
					end
				end
			end
			return
		end
	end
	PE.handleCombatEvent = handleCombatEvent

	-- MemoryToolEvent PvP Arts (Kick, Punch, ChargedRock RockLine, ArtMissed) — MemoryToolClient:142-240 & CombatClient:7212
	local function handleMemoryToolEvent(mtName, ...)
		if not isAliveEpoch() then return end
		local now = os.clock()
		local args = { ... }
		if mtName == "ArtMissed" then
			local actor = args[1]
			if actor then cancelAttackerThreats(actor, "ArtMissed", "SKILL_GRAB") end
			return
		end
		if not S.parry.enabled or not isLocalAlive() then return end
		if mtName == "Kick" or mtName == "Punch" then
			local actor, startSrv = args[1], args[2]
			if actorAllowed(actor) and type(startSrv) == "number" then
				local ma = LS.shared("MemoryArts")
				local spec = type(ma) == "table" and ma[mtName] or nil
				local hitDelay = (type(spec) == "table" and tonumber(spec.HIT)) or 1.45
				enqueueThreat({
					attacker      = actor,
					source        = "MemoryArt:" .. mtName,
					attackCastKey = nextCastKey("MemoryArt:" .. mtName),
					geoSource     = "PVP_MEMORY_ART",
					geo           = { shape = "lane", range = 8.5, width = 7.5, offset = 0 },
					hitAt         = serverTimeToLocal(startSrv + hitDelay),
					serverSynced  = true,
				})
			end
		elseif mtName == "RockLine" and S.parry.parryProjectiles then
			local actor, aimPos, sentSrv, homingTarget = args[1], args[2], args[3], args[4]
			if actor ~= getChar() and actorAllowed(actor) and typeof(aimPos) == "Vector3" then
				local ra = LS.shared("RockArc")
				local spd = (type(ra) == "table" and tonumber(ra.FLY)) or 420
				local acf = getActorCF(actor)
				local fromPos = acf and (acf.Position + Vector3.new(0, 1.5, 0)) or nil
				if fromPos then
					local synced = type(sentSrv) == "number"
					local born = synced and serverTimeToLocal(sentSrv) or now
					local castKey = nextCastKey("RockLine")
					if homingTarget ~= nil and homingTarget == getChar() then
						local hrp = getHRP()
						local dist = (hrp and (hrp.Position - fromPos).Magnitude) or (aimPos - fromPos).Magnitude
						local flyT = math.max(0.06, dist / math.max(spd, 1))
						enqueueThreat({
							attacker      = actor,
							source        = "MemoryArt:ChargedRock",
							attackCastKey = castKey,
							geoSource     = "PVP_ROCKLINE",
							geo           = { shape = "target", range = 6, width = 6 },
							hitAt         = born + flyT,
							serverSynced  = synced,
						})
					else
						local delta = aimPos - fromPos
						if delta.Magnitude > 1 then
							local flyT = math.max(0.06, delta.Magnitude / math.max(spd, 1))
							activeProjectiles[{}] = {
								shooter       = actor,
								weaponId      = "MemoryArt:ChargedRock",
								origin        = fromPos,
								vel           = delta.Unit * spd,
								gravity       = 0,
								bornAt        = born,
								expiresAt     = born + flyT + 0.35,
								serverSynced  = synced,
								attackCastKey = castKey,
							}
						end
					end
				end
			end
		end
	end
	PE.handleMemoryToolEvent = handleMemoryToolEvent

	-- InventoryEvent Alchemist Splash Potions (PotionClient:360-375 & PotionThrowFX:303,321)
	local function handleInventoryEvent(invName, ...)
		if not isAliveEpoch() or not S.parry.enabled or not S.parry.parryAoE or not isLocalAlive() then return end
		if invName == "PotionThrow" then
			local args = { ... }
			local actor, itemKey, toVec, flightSec = args[1], args[2], args[4], args[5]
			if actor ~= getChar() and actorAllowed(actor) and typeof(toVec) == "Vector3" and type(flightSec) == "number" then
				local ts = LS.shared("TraitSkills")
				local sp = (ts and type(ts.Splash) == "table") and ts.Splash or nil
				local rel = (sp and tonumber(sp.release)) or 0.30
				local rad = (sp and tonumber(sp.radius)) or 9.0
				enqueueThreat({
					attacker      = actor,
					source        = "Potion:" .. tostring(itemKey or "Splash"),
					attackCastKey = nextCastKey("PotionThrow"),
					geoSource     = "PVP_POTION_SPLASH",
					fixedOriginCF = CFrame.new(toVec),
					geo           = { shape = "circle", range = rad, offset = 0, ignoreY = true },
					hitAt         = os.clock() + rel + math.max(flightSec, 0.05),
					forceDodge    = true,
					preferDodge   = true,
					unblockable   = true,
					unparryable   = true,
				})
			end
		end
	end
	PE.handleInventoryEvent = handleInventoryEvent

	-- Bind CombatEvent, BossEvent & RangedEvent
	task.spawn(function()
		local rem = LS.getRemotes()
		if not rem then return end
		if rem.CombatEvent and rem.CombatEvent:IsA("RemoteEvent") then
			regConn(rem.CombatEvent.OnClientEvent:Connect(function(evName, ...)
				pcall(handleCombatEvent, evName, ...)
			end))
		end
		if rem.BossEvent and rem.BossEvent:IsA("RemoteEvent") then
			regConn(rem.BossEvent.OnClientEvent:Connect(function(evName, ...)
				if not isAliveEpoch() then return end
				local args = { ... }
				if evName == "Drip" and S.parry.enabled and S.parry.parryAoE and isLocalAlive() then
					-- Verified BossRoomClient:853: ("Drip", from, land, startTime, fallTime, radius, lastTime, isRing)
					local land, startTime, fallTime, rad, _, isRing = args[2], args[3], args[4], args[5], args[6], args[7]
					if typeof(land) == "Vector3" and type(startTime) == "number" and type(fallTime) == "number" then
						enqueueThreat({
							attacker      = "NeriusDrip",
							source        = (isRing == true) and "AcidDripRing" or "AcidDrip",
							geoSource     = "BOSS_DRIP",
							fixedOriginCF = CFrame.new(land),
							geo           = { shape = "circle", range = (isRing == true) and 8 or (tonumber(rad) or 6), offset = 0, ignoreY = true },
							hitAt         = serverTimeToLocal(startTime + fallTime),
							unblockable   = true,
							preferDodge   = true,
							serverSynced  = true,
						})
					end
				elseif evName == "PhaseCutscene" then
					-- Verified PhaseCutsceneClient 33b:396: purge stale boss threats cleanly during phase transition!
					table.clear(queue)
					table.clear(activeCharges)
					table.clear(activeWhirls)
					table.clear(activeProjectiles)
					PE.clearPendingLogs()
					releaseBlock()
				end
			end))
		end
		if rem.RangedEvent and rem.RangedEvent:IsA("RemoteEvent") then
			regConn(rem.RangedEvent.OnClientEvent:Connect(function(evName, shotId, shooter, weaponId, origin, dir, speed, range, startedAt, gravity)
				if not isAliveEpoch() then return end
				if evName == "Land" and shotId ~= nil then
					activeProjectiles[shotId] = nil
					for i = #queue, 1, -1 do
						local q = queue[i]
						if shotId ~= nil and q.shotId == shotId and not q.handled then
							PE.pushLog("SKIP", q.attacker, q.source, { threatId = q.seq, hb = q.geoSource, note = "Projectile landed" })
							table.remove(queue, i)
						end
					end
					return
				end
				if evName ~= "Shot" or not S.parry.enabled or not S.parry.parryProjectiles then return end
				if shooter == getChar() or not actorAllowed(shooter) then return end
				if typeof(origin) ~= "Vector3" or typeof(dir) ~= "Vector3" then return end
				local rd = LS.shared("RangedData")
				local def = rd and type(rd.of) == "function" and rd.of(weaponId) or nil
				local spd = tonumber(speed) or (def and def.speed)
				if not spd or spd <= 0 or dir.Magnitude == 0 or shotId == nil then return end
				local synced = type(startedAt) == "number"
				local born = synced and serverTimeToLocal(startedAt) or os.clock()
				activeProjectiles[shotId] = {
					id            = shotId,
					shooter       = shooter,
					weaponId      = tostring(weaponId or "Projectile"),
					origin        = origin,
					vel           = dir * spd,
					gravity       = tonumber(gravity) or 0,
					bornAt        = born,
					serverSynced  = synced,
					attackCastKey = nextCastKey("Ranged:" .. tostring(shotId)),
					expiresAt     = born + ((rd and rd.LIFE) or ((tonumber(range) or 220) / math.max(spd, 20))),
				}
			end))
		end
		if rem.MemoryToolEvent and rem.MemoryToolEvent:IsA("RemoteEvent") then
			regConn(rem.MemoryToolEvent.OnClientEvent:Connect(function(mtName, ...)
				pcall(handleMemoryToolEvent, mtName, ...)
			end))
		end
		if rem.InventoryEvent and rem.InventoryEvent:IsA("RemoteEvent") then
			regConn(rem.InventoryEvent.OnClientEvent:Connect(function(invName, ...)
				pcall(handleInventoryEvent, invName, ...)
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

	local COL_SAFE    = Color3.fromRGB(52, 211, 153)
	local COL_INSIDE  = Color3.fromRGB(251, 191, 36)
	local COL_ARMED   = Color3.fromRGB(56, 189, 248)
	local COL_DODGE   = Color3.fromRGB(244, 63, 94)

	local function getChargeTrace(handle, ch, now)
		local acf = getActorCF(handle)
		if not acf then return nil end
		local tNow = now or os.clock()
		local rawVel = getActorVel(handle)
		local flatRawVel = Vector3.new(rawVel.X, 0, rawVel.Z)
		local flatLook = Vector3.new(acf.LookVector.X, 0, acf.LookVector.Z)
		local vel
		if tNow >= (ch.startsAt or 0) and flatRawVel.Magnitude >= (ch.speed * 0.35) then
			local rawDir = flatRawVel.Unit
			local clampedSpd = math.clamp(flatRawVel.Magnitude, ch.speed * 0.65, ch.speed * 1.15)
			local sampleVel = rawDir * clampedSpd
			if not ch.smoothVel then
				ch.smoothVel = sampleVel
				ch.lastVelAt = tNow
			elseif (tNow - (ch.lastVelAt or 0)) >= 0.008 then
				ch.smoothVel = ch.smoothVel:Lerp(sampleVel, 0.45)
				ch.lastVelAt = tNow
			end
			vel = ch.smoothVel
		else
			ch.smoothVel = nil
			ch.lastVelAt = nil
			local lookDir = flatLook.Magnitude > 0.05 and flatLook.Unit or Vector3.new(0, 0, -1)
			vel = lookDir * ch.speed
		end
		local dir = vel.Magnitude > 0.05 and vel.Unit or (flatLook.Magnitude > 0.05 and flatLook.Unit or Vector3.new(0, 0, -1))
		return acf.Position + dir * (ch.frontExt or 0), vel,
			math.clamp(ch.width * 0.45, 3.8, 14.0), acf.Position, dir
	end

	local function getChargeLookahead(parryWin)
		return math.max(0.95, parryWin + 0.50)
	end

	local function computeSweptChargeContact(handle, ch, hrpPos, hrpVel, maxHorizon, now)
		local frontPos, chargeVel, effRad, bodyCenter, dir = getChargeTrace(handle, ch, now)
		if not frontPos or not bodyCenter then return nil end
		if math.abs(frontPos.Y - hrpPos.Y) > 24 then return nil end
		local waitBeforeStart = math.max(0, (ch.startsAt or now) - now)
		local effTtc = nil
		local rel = Vector3.new(hrpPos.X - bodyCenter.X, 0, hrpPos.Z - bodyCenter.Z)
		local along = rel:Dot(dir)
		local perpSq = math.max(0, rel:Dot(rel) - along * along)
		local contactRad = effRad + 2.2
		if waitBeforeStart <= 0.18 and along >= 0 and along <= ((ch.frontExt or 0) + contactRad * 0.65) and perpSq <= (contactRad * contactRad) then
			effTtc = waitBeforeStart
		else
			local remHorizon = math.max(0.05, (maxHorizon or 2.0) - waitBeforeStart)
			local ttc = computeChargeTTC2D(frontPos, chargeVel, effRad, hrpPos, hrpVel, 2.2, remHorizon, 24)
			if ttc then
				effTtc = ttc + waitBeforeStart
			end
		end
		if not effTtc or (now + effTtc) > ((ch.endsAt or (now + 1.0)) + 0.12) then
			return nil
		end
		return effTtc, bodyCenter, chargeVel, effRad
	end

	local function refreshSweptChargeItem(item, hrpPos, hrpVel, now)
		local ch = item.chargeRec
		if not ch or not ch.handle or not ch.handle.Parent or now >= (ch.endsAt or 0) or isFriendlyOrDead(ch.handle) then
			if ch then ch.pendingThreat = nil end
			return false
		end
		local effTtc, bodyCenter, chargeVel, effRad = computeSweptChargeContact(ch.handle, ch, hrpPos, hrpVel, 2.2, now)
		if bodyCenter then
			item.dist = Vector3.new(bodyCenter.X - hrpPos.X, 0, bodyCenter.Z - hrpPos.Z).Magnitude
		end
		if effTtc then
			item.hitAt = now + math.max(0.01, effTtc)
			item.chargeOnCourse = true
			if item.geo then
				item.geo.shape = "lane"
				item.geo.width = ch.width
				item.geo.range = math.clamp(effTtc * chargeVel.Magnitude + effRad + 2.5, 6, 42) + (ch.frontExt or 0)
				item.geo.ignoreY = true
			end
		else
			item.chargeOnCourse = false
			item.hitAt = math.max(item.hitAt or now, ch.endsAt or now)
		end
		return true
	end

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
					local col = (item.jumpOnly or item.unparryable or item.forceDodge or item.preferDodge) and COL_DODGE
						or (inside and eta <= (parryWin + 0.08) and COL_ARMED)
						or (inside and COL_INSIDE)
						or COL_SAFE

					local entry = hitboxParts[item.seq]
					if not entry then
						local p = Instance.new("Part")
						p.Anchored = true; p.CanCollide = false; p.CanQuery = false; p.CanTouch = false; p.CastShadow = false
						p.Material = Enum.Material.ForceField
						p.Transparency = 0.62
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
					local isRound = g.shape == "circle" or g.shape == "sphere" or g.shape == "ring" or g.shape == "aoe"
					entry.part.Shape = isRound and Enum.PartType.Cylinder or Enum.PartType.Block
					if g.shape == "ring" and item.ringSpeed and item.ringStartAt then
						local rNow = item.ringInward
							and math.max((item.ringStartR or tonumber(g.range) or 150) - (now - item.ringStartAt) * item.ringSpeed, 2)
							or math.max((now - item.ringStartAt) * item.ringSpeed, 2)
						if item.lifePath then
							local center
							rNow, center = lifePoint(item.lifePath, math.max(0, now - item.ringStartAt) * item.ringSpeed)
							cf = CFrame.new(center)
						end
						entry.part.Size = Vector3.new(2.2, rNow * 2, rNow * 2)
						entry.part.CFrame = CFrame.new(cf.Position) * CFrame.Angles(0, 0, math.pi * 0.5)
					elseif g.shape == "circle" or g.shape == "sphere" or g.shape == "aoe" or g.shape == "ring" then
						local ring = g.shape == "ring"
						local radius = (ring and tonumber(g.outerRadius) or tonumber(g.range) or 10) + (tonumber(S.parry.extraRange) or 3.5)
						local center = ring and cf or cf * CFrame.new(0, 0, -(tonumber(g.offset) or 0))
						entry.part.Size = Vector3.new(2.2, radius * 2, radius * 2)
						entry.part.CFrame = CFrame.new(center.Position) * CFrame.Angles(0, 0, math.pi * 0.5)
					elseif g.shape == "lane" or g.shape == "box" then
						local rawRng = tonumber(g.range) or 10
						local _, effWid, zMin, zMax, boxH = getLaneBoxBounds(g, 0)
						local bossRearPad = (LocalPlayer:GetAttribute("BossFight") ~= nil and rawRng >= 12) and 7.5 or 0
						local adjZMax = zMax + bossRearPad
						entry.part.Size = Vector3.new(effWid, g.ignoreY and 5 or 2 * getHitboxHalfHeight(boxH), math.max(adjZMax - zMin, 2))
						entry.part.CFrame = cf * CFrame.new(0, 0, (zMin + adjZMax) * 0.5)
					else
						local rng = (tonumber(g.range) or 10) + (tonumber(S.parry.extraRange) or 3.5)
						local wid = (tonumber(g.width) or 8) + (tonumber(S.parry.extraRange) or 3.5)
						entry.part.Size = Vector3.new(wid, 5, rng)
						entry.part.CFrame = cf * CFrame.new(0, 0, -rng * 0.5 - (g.offset or 0))
					end
					if entry.label then
						local tag = item.jumpOnly and "JUMP"
							or (item.unparryable and "UNPARRY")
							or (item.deathblow and "DEATHBLOW")
							or ((item.forceDodge or item.preferDodge) and "DODGE")
							or (inside and "IN" or "OUT")
						entry.label.TextColor3 = col
						if item.geoSource == "SWEPT_CHARGE_TTC" then tag = "TTC zone " .. tag
						elseif g.shape == "ring" then tag = "RIM " .. tag
						elseif g.ignoreY then tag = tag .. " / XZ" end
						entry.label.Text = string.format("%s · %.2fs [%s]", tostring(item.source), eta, tag)
					end
				end
			end
		end
		-- Flat purple box bounds the solver sweep; the circular TTC zone is separate.
		for handle, ch in pairs(activeCharges) do
			if now >= ch.startsAt - math.max(0.30, parryWin + 0.12) and now < ch.endsAt then
				local origin, vel, rad = getChargeTrace(handle, ch)
				if origin and vel.Magnitude > 0.01 then
					seen[ch] = true
					local entry = hitboxParts[ch]
					if not entry then
						local part = Instance.new("Part")
						part.Name = "ChargeSweepBounds"
						part.Anchored = true; part.CanCollide = false; part.CanQuery = false; part.CanTouch = false; part.CastShadow = false
						part.Color = Color3.fromRGB(167, 139, 250)
						part.Transparency = 0.72
						part.Parent = holder
						entry = { part = part }
						hitboxParts[ch] = entry
					end
					local delta = vel * getChargeLookahead(parryWin)
					local center = origin + delta * 0.5
					local band = 2 * (rad + 2.2)
					entry.part.Size = Vector3.new(band, 0.35, delta.Magnitude + band)
					entry.part.CFrame = CFrame.lookAt(center, center + vel)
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
	regConn(RunService.RenderStepped:Connect(function(dt)
		if not isAliveEpoch() then return end
		PE.frameMs = math.round(dt * 1000)
		if PE.frameMs >= 100 then
			PE.lastStallAt, PE.lastStallMs = os.clock(), PE.frameMs
		end
		local now = os.clock()

		if blockingActive and now >= blockReleaseAt then
			local ccRel = getCombatConsts()
			local chainRef = (lastParryHitAt > 0) and lastParryHitAt or lastParryAt
			local nextChainAt = nil
			for _, q in ipairs(queue) do
				if not q.handled and q.chainMulti == true and q.attacker == lastParryAttacker
					and not q.noAutoParry and not q.unparryable and not q.jumpOnly and not q.deathblow then
					local aWin = q.autoParryWin or ccRel.autoParry
					if q.hitAt >= (now - 0.02) and q.hitAt <= (chainRef + aWin) and (not nextChainAt or q.hitAt < nextChainAt) then
						nextChainAt = q.hitAt
					end
				end
			end
			if nextChainAt then
				blockReleaseAt = math.max(blockReleaseAt, nextChainAt + 0.10)
			else
				releaseBlock()
			end
		end
		if activeClash and activeClashEndsAt > 0 and now > activeClashEndsAt then
			activeClash = false
			activeClashFoe = nil
			activeClashEndsAt = 0
			PE.activeClash = false
			clashToken = clashToken + 1
			if clashConn then
				pcall(clashConn.Disconnect, clashConn)
				clashConn = nil
			end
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
		local dodgePingComp = effectiveDodgePingComp()
		local leadSec = (tonumber(S.parry.leadMs) or 10) / 1000
		local cc = getCombatConsts()
		-- Client-arrival events (Telegraph/Action/SkillMotion/AoE): full RTT compensation (downlink + uplink)
		local parryOpenWindow    = math.clamp((cc.parryWindow * 0.52) + leadSec + pingComp, 0.10, pingComp + cc.parryWindow * 0.88)
		local parryOpenWindowAoe = math.clamp((cc.parryWindow * 0.48) + leadSec + dodgePingComp, 0.10, dodgePingComp + cc.parryWindow * 0.85)
		-- Calibrated to 60ms target lead (dodgePerfect * 0.40) + live RTT so Dodge lands inside both 0.12s cancel iFrames and 0.15s perfect window
		local dodgeOpenWindow    = math.clamp((cc.dodgePerfect * 0.40) + leadSec + dodgePingComp, 0.06, dodgePingComp + cc.dodgeIFrames * 0.80)
		-- Server-timestamped events (GetServerTimeNow): uplink-only compensation (pingComp * 0.50 = ~one-way latency)
		local parryOpenWindowSrv = math.clamp((cc.parryWindow * 0.52) + leadSec + pingComp * 0.50, 0.10, pingComp * 0.50 + cc.parryWindow * 0.88)
		local dodgeOpenWindowSrv = math.clamp((cc.dodgePerfect * 0.40) + leadSec + dodgePingComp * 0.50, 0.06, dodgePingComp * 0.50 + cc.dodgeIFrames * 0.80)

		-- 2D XZ Swept-capsule TTC for active charging mobs (zero-lag raw handle.Value, handles tall bosses like Illfang/Asterius!)
		for handle, ch in pairs(activeCharges) do
			if now >= ch.endsAt or not handle.Parent or isFriendlyOrDead(handle) then
				-- Diagnostics (live: Illfang hits at 18 and 28 studs with nothing logged, likely BladeRush/LungeThrust).
				PE.pushLog("CHARGE_END", handle, ch.source, { hb = "SWEPT_CHARGE_TTC", note = string.format("fired=%s minTtc=%s minDist=%s",
					tostring(ch.hitFired), ch.minTtc and string.format("%.2f", ch.minTtc) or "nil", ch.minDist and string.format("%.1f", ch.minDist) or "nil") })
				activeCharges[handle] = nil
			elseif now >= ch.startsAt - math.max(0.30, parryOpenWindow + 0.12) and not ch.hitFired then
				local chargeLookahead = math.max(getChargeLookahead(parryOpenWindow), 1.40)
				local effTtc, _, chargeVel, effRad = computeSweptChargeContact(handle, ch, hrp.Position, hrp.AssemblyLinearVelocity, chargeLookahead, now)
				if effTtc and (not ch.minTtc or effTtc < ch.minTtc) then ch.minTtc = effTtc end
				local acf = getActorCF(handle)
				if acf then
					local dd = Vector3.new(acf.Position.X - hrp.Position.X, 0, acf.Position.Z - hrp.Position.Z).Magnitude
					if not ch.minDist or dd < ch.minDist then ch.minDist = dd end
				end
				if effTtc and effTtc <= math.max(parryOpenWindow + 0.22, 0.45) then
					local queued = enqueueThreat({
						attacker       = handle,
						source         = ch.source,
							phase          = ch.phase,
						geoSource      = "SWEPT_CHARGE_TTC",
						geo            = { shape = "lane", range = math.clamp(effTtc * chargeVel.Magnitude + effRad + 2.5, 6, 42) + (ch.frontExt or 0), width = ch.width, offset = 0, ignoreY = true },
						hitAt          = now + math.max(0.01, effTtc),
						chargeRec      = ch,
						chargeOnCourse = true,
						forceDodge     = ch.unparryable == true,
						preferDodge    = ch.preferDodge == true,
						unblockable    = ch.unblockable == true,
						unparryable    = ch.unparryable == true,
					})
					-- enqueueThreat does not copy the live trace. Keep it for Floor 1 and Floor 35 charge actors.
					local chargeMobId = handle:GetAttribute("MobId")
					if queued and (floorOneChargeActor(chargeMobId) or floor35Actor(chargeMobId)) then
						queued.chargeRec, queued.chargeOnCourse = ch, true
					end
					ch.pendingThreat = queued
					ch.hitFired = queued ~= nil
				end
			end
		end

		-- Continuous multi-parry ticks for active Whirl / VineSpin boss auras (PRE-ENQUEUED before parryOpenWindow — zero 120ms tick lag!)
		local whirlLead = math.max(parryOpenWindow + 0.10, 0.22)
		for handle, wh in pairs(activeWhirls) do
			if now >= wh.endsAt or not handle.Parent or isFriendlyOrDead(handle) then
				if wh.vines then
					cancelAttackerThreats(handle, nil, "BOSS_WHIRL_TICK")
				end
				activeWhirls[handle] = nil
			elseif wh.vines then
				updateRoots(wh, hrp, now, math.max(parryOpenWindowSrv, dodgeOpenWindowSrv))
			elseif now >= (wh.nextTickAt - whirlLead) and wh.nextTickAt <= wh.endsAt then
				local tickAt = wh.nextTickAt
				wh.nextTickAt = tickAt + wh.again
				local tickGeo = wh.coneAngle
					and { shape = "cone", range = wh.radius, angle = wh.coneAngle, offset = 0, ignoreY = true }
					or { shape = "circle", range = wh.radius, offset = 0, ignoreY = true }
				enqueueThreat({
					attacker     = handle,
					source       = wh.source,
					geoSource    = wh.geoSource or "BOSS_WHIRL_TICK",
					geo          = tickGeo,
					hitAt        = tickAt,
					serverSynced = wh.serverSynced,
					relentless   = true,
					isMulti      = true,
					autoParryWin = wh.autoParryWin,
					anyFacing    = wh.anyFacing == true,
				})
			end
		end

		-- Active ranged projectiles & hammer throws via ballistic/analytical TTC (re-evaluated with live gravity until within trigger horizon!)
		local projCommitWin = math.max(parryOpenWindow, dodgeOpenWindow) + 0.18
		for id, proj in pairs(activeProjectiles) do
			if now >= proj.expiresAt then
				activeProjectiles[id] = nil
			elseif now >= proj.bornAt or ((not proj.returnToActor) and (proj.bornAt - now) <= projCommitWin) then
				if proj.returnToActor and not proj.returnLocked and now >= proj.bornAt then
					proj.returnLocked = true
					local acf = getActorCF(proj.returnToActor)
					if acf and (acf.Position - proj.origin).Magnitude > 1 then
						proj.vel = (acf.Position - proj.origin) / math.max(proj.returnDur or 0.15, 0.05)
					end
				end
				local dtLead = math.max(0, proj.bornAt - now)
				local ttc
				if dtLead > 0 then
					local pTarget = hrp.Position + hrp.AssemblyLinearVelocity * dtLead
					local ttcAfter = computeBallisticTTC(proj.origin, proj.vel, proj.gravity, 2.0, pTarget, hrp.AssemblyLinearVelocity, 2.6, math.min(1.8, math.max(proj.expiresAt - proj.bornAt, 0.05)))
					ttc = ttcAfter and (dtLead + ttcAfter) or nil
				else
					local elapsed = math.max(0, now - proj.bornAt)
					local pNow = proj.origin + proj.vel * elapsed + Vector3.new(0, -0.5 * proj.gravity * elapsed * elapsed, 0)
					local vNow = proj.vel + Vector3.new(0, -proj.gravity * elapsed, 0)
					ttc = computeBallisticTTC(pNow, vNow, proj.gravity, 2.0, hrp.Position, hrp.AssemblyLinearVelocity, 2.6, 1.8)
				end
				if ttc and ttc <= projCommitWin and now + ttc <= proj.expiresAt then
					enqueueThreat({
						attacker      = proj.shooter,
						source        = proj.weaponId,
						shotId        = proj.id,
						projectile    = proj,
						attackCastKey = proj.attackCastKey,
						geoSource     = "PROJECTILE_TTC",
						fixedOriginCF = CFrame.new(hrp.Position),
						geo           = { shape = "sphere", range = 2.0 + 2.6, offset = 0 },
						hitAt         = now + ttc,
						preferDodge   = proj.unblockable == true,
						unblockable   = proj.unblockable == true,
						serverSynced  = proj.serverSynced == true,
					})
					activeProjectiles[id] = nil
				end
			end
		end

		-- Prune expired queue entries (and expire held player SKILL_WINDUPs that never committed SkillMotion)
		for i = #queue, 1, -1 do
			local old = queue[i]
			if old.isPlayerSkillWindup and not old.handled and old.holdExpiresAt and now > old.holdExpiresAt then
				PE.pushLog("SKIP", old.attacker, old.source, { threat = old, hb = old.geoSource, stage = "expired", note = "Skill windup aborted" })
				table.remove(queue, i)
			else
				if old.sweep and not old.handled then
					local hit = now <= old.sweep.finish and sweepDeadline(old.sweep, hrp.Position, now)
					old.sweep.onPath = not not hit
					old.hitAt = hit or old.sweep.finish
				elseif old.crack and not old.handled then
					local hit = now <= old.crack.finish and evalCrackDeadline(old.crack, hrp.Position, 2.0)
					old.crack.onPath = (hit ~= nil and hit >= now - 0.05)
					old.hitAt = old.crack.onPath and hit or old.crack.finish
				elseif old.axeFlight and not old.handled then
					local retPos = (old.axeFlight.leg == "back" and old.axeFlight.handle) and (getActorCF(old.axeFlight.handle) and getActorCF(old.axeFlight.handle).Position or old.axeFlight.startPos) or nil
					local hit = now <= old.axeFlight.finish and evalAxeTossDeadline(old.axeFlight, hrp.Position, now, 2.0, retPos)
					old.axeFlight.onPath = (hit ~= nil and hit >= now - 0.05)
					old.hitAt = old.axeFlight.onPath and hit or old.axeFlight.finish
				end
				if old.handled or old.hitAt < (now - 0.12) then
					if not old.handled then
						PE.pushLog("SKIP", old.attacker, old.source, { threat = old, hb = old.geoSource, stage = "expired", note = old.skipReason or "Expired before evaluation" })
					end
					table.remove(queue, i)
				end
			end
		end

		-- Refresh dynamic ring, wave, player skill-hold & swept-charge arrival times BEFORE table.sort so queue priority is never stale!
		for i = #queue, 1, -1 do
			local item = queue[i]
			if item.isPlayerSkillWindup and not item.handled then
				-- Only defer SKILL_WINDUP for native holds/leaps or skills with >= 120ms post-motion cushion (so fast-dash skills like Avalanche 0.20s never fire late!)
				if item.skillAlwaysAwaitMotion or ((tonumber(item.skillFirstAt) or 0) >= (parryOpenWindow + pingComp * 0.5 + 0.12)) then
					item.hitAt = math.max(item.hitAt, now + parryOpenWindow + 0.04)
				end
			elseif item.whirlSweep and not item.handled then
				local acfW = getActorCF(item.attacker) or item.fixedOriginCF
				if acfW then
					item.hitAt = item.whirlSweep.startAt + whirlSweepOffset(item.whirlSweep.sweep, acfW, hrp.Position)
				end
			elseif item.ringSpeed and item.ringStartAt and item.fixedOriginCF then
				local dRing = (Vector3.new(hrp.Position.X, 0, hrp.Position.Z) - Vector3.new(item.fixedOriginCF.Position.X, 0, item.fixedOriginCF.Position.Z)).Magnitude
				if item.lifePath then
					item.hitAt = lifeDeadline(item.lifePath, hrp.Position)
				elseif item.ringInward == true then
					local startR = item.ringStartR or (item.geo and tonumber(item.geo.range)) or 150
					item.hitAt = item.ringStartAt + math.max((startR - dRing) / math.max(item.ringSpeed, 1), 0)
				else
					item.hitAt = item.ringStartAt + (dRing / math.max(item.ringSpeed, 1))
				end
			elseif item.waveSpeed and item.waveStartAt and item.fixedOriginCF then
				local dWave = (Vector3.new(hrp.Position.X, 0, hrp.Position.Z) - Vector3.new(item.fixedOriginCF.Position.X, 0, item.fixedOriginCF.Position.Z)).Magnitude
				item.hitAt = item.waveStartAt + math.max((dWave - (item.waveFrom or 0)) / math.max(item.waveSpeed, 1), 0)
			elseif item.projectile and not item.handled then
				local proj = item.projectile
				local dtLead = math.max(0, proj.bornAt - now)
				local remaining
				if dtLead > 0 then
					local pTarget = hrp.Position + hrp.AssemblyLinearVelocity * dtLead
					local remAfter = computeBallisticTTC(proj.origin, proj.vel, proj.gravity, 2.0, pTarget, hrp.AssemblyLinearVelocity, 2.6, math.max(proj.expiresAt - proj.bornAt, 0.05))
					remaining = remAfter and (dtLead + remAfter) or nil
				else
					local t = math.max(0, now - proj.bornAt)
					local pos = proj.origin + proj.vel * t + Vector3.new(0, -0.5 * proj.gravity * t * t, 0)
					local vel = proj.vel + Vector3.new(0, -proj.gravity * t, 0)
					remaining = computeBallisticTTC(pos, vel, proj.gravity, 2.0, hrp.Position, hrp.AssemblyLinearVelocity, 2.6, proj.expiresAt - now)
				end
				item.onTrajectory = now <= proj.expiresAt and remaining ~= nil
				if item.onTrajectory and remaining > 0 then
					item.hitAt = now + remaining
				end
			elseif item.geoSource == "SWEPT_CHARGE_TTC" and item.chargeRec and not item.handled then
				if not refreshSweptChargeItem(item, hrp.Position, hrp.AssemblyLinearVelocity, now) then
					PE.pushLog("SKIP", item.attacker, item.source, { threat = item, stage = "expired", note = "Charge ended" })
					table.remove(queue, i)
				end
			end
		end

		table.sort(queue, function(a, b) return a.hitAt < b.hitAt or (a.hitAt == b.hitAt and a.seq < b.seq) end)

		-- The server refuses the guard while our own swing runs, and the M1 feint window shuts before the strike.
		-- Cancel the swing as soon as an attack we must answer is on its way, but only when the swing would still be
		-- running at the last moment the guard can go up. A swing that ends before that keeps its damage.
		if (localAttackKind == "m1" or localAttackKind == "skill") and S.parry.earlyFeint ~= false
			and (tonumber(S.parry.parryChance) or 100) >= 100 and not activeClash and not activePin then
			local uplinkE = math.clamp(((tonumber(getLivePingSec()) or 0.05)) * 0.5, 0.01, 0.25)
			local swingEnd = localSwingEndAt
			for _, item in ipairs(queue) do
				local etaE = item.hitAt - now
				if not item.handled and not item.jumpOnly and etaE > 0 and etaE <= 1.2
					and swingEnd > item.hitAt - uplinkE - 0.08 and threatInside(item, etaE) then
					local remE = LS.getRemotes()
					local crE = remE and remE.CombatRequest
					if crE and checkLocalFeintable(now, uplinkE) then
						tryFeintCancelBeforeParry(getChar(), crE, now)
					end
					break
				end
			end
		end

		-- A farm loop faces its mob, and the server judges the parry on the facing it last received. Turning together
		-- with Block was too late (live: 5 of 12 got through), so face an attacker at the side or back well before.
		if not activeClash and not activePin and not (S.blatant and S.blatant.attachEnabled == true)
			and not (blockingActive and now < lastParryHitAt + 0.10) and not ClientCtx.isTeleportCharging() then
			local myChar = getChar()
			local myHrp = getHRP(myChar)
			for _, item in ipairs(queue) do
				local etaT = item.hitAt - now
				if myHrp and not item.handled and not item.anyFacing and not item.jumpOnly and not item.unparryable
					and etaT > 0 and etaT <= 0.45 and mayTurnFor(item) and threatInside(item, etaT) then
					local from = guardOrigin(item)
					local to = from and Vector3.new(from.Position.X - myHrp.Position.X, 0, from.Position.Z - myHrp.Position.Z)
					if to and to.Magnitude > 0.3 then
						local look = myHrp.CFrame.LookVector
						if item.turned or Vector3.new(look.X, 0, look.Z).Unit:Dot(to.Unit) < 0.45 then
							item.turned = true
							ClientCtx.setFlatFacing(myChar, from.Position)
							PE.defendingUntil = math.max(PE.defendingUntil or 0, now + 0.06) -- keeps the farm from turning back
						end
					end
					break
				end
			end
		end

		local inputSent = false
		for _, item in ipairs(queue) do
			if inputSent then
				item.skipReason = item.skipReason or "Earlier input this frame"
			elseif not item.handled then
				local eta = item.hitAt - now
				local pWin = item.serverSynced and parryOpenWindowSrv or (item.geoSource == "SERVER_AOE" and parryOpenWindowAoe or parryOpenWindow)
				local dWin = item.serverSynced and dodgeOpenWindowSrv or dodgeOpenWindow
				local jumpWin = math.clamp(0.20 + pingComp * 0.35, 0.18, 0.45)
				-- This is only an evaluation horizon. The chosen action owns its deadline.
				local horizon = item.jumpOnly and jumpWin or math.max(pWin, dWin)
				if eta <= horizon and eta >= -0.05 then
					if threatInside(item, math.max(eta, 0)) then
						if not checkParryChance(item, now) then
							local pct = math.clamp(tonumber(S.parry and S.parry.parryChance) or 100, 1, 100)
							item.handled = true
							item.skipReason = string.format("Parry chance (%d%%)", pct)
							PE.pushLog("SKIP", item.attacker, item.source, { threat = item, hb = item.geoSource, stage = "chance", note = item.skipReason })
						else
							item.skipReason = nil
							local fired = executeDefense(item, now, pWin, dWin, jumpWin)
							if not fired and not item.skipReason then item.skipReason = "Defense declined" end
							if fired then
								item.handled = true
								if item.attacker and canCoverReactiveSwing(item) then
									lastSwingCoverage[item.attacker] = item.hitAt
								end
								inputSent = item.localOk == true
							end
						end
					else
						item.skipReason = "Outside predicted hitbox"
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
			if not item.handled and item.chancePass ~= false then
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
		-- 2D XZ active charge check (matches RenderStepped so tall bosses like Illfang/Asterius hold swings properly!)
		local hrp = getHRP()
		if hrp then
			for handle, ch in pairs(activeCharges) do
				if not ch.hitFired and now < ch.endsAt and handle.Parent and not isFriendlyOrDead(handle) then
					local eta = computeSweptChargeContact(handle, ch, hrp.Position, hrp.AssemblyLinearVelocity, cap, now)
					if eta and eta <= cap and (not soonest or eta < soonest) then
						soonest = eta
					end
				end
			end
		end
		return soonest
	end

	-- Seconds until the earliest hit any hostile mob within maxRange could land (math.huge when none is near).
	-- Built from each mob's last telegraph and its MobData recover/cooldown/telegraph, so a long skill is only started
	-- when nothing can reach us before it ends. A mob that has not attacked yet counts as able to strike after its shortest telegraph.
	function PE.quietWindow(maxRange, lookahead)
		local hrp = getHRP()
		if not hrp then return math.huge end
		local now = os.clock()
		local best = math.huge
		local known = PE.getSoonestIncomingEta(tonumber(lookahead) or 3.0)
		if known then best = known end
		for _, m in ipairs(ClientCtx.getAllMobs(tonumber(maxRange) or 36) or {}) do
			if not isFriendlyOrDead(m) then
				local handle = resolveMobHandle(m) or m
				if typeof(handle) == "Instance" then
					local mobId = handle:GetAttribute("MobId")
					local mcf = getActorCF(handle)
					local dist = mcf and Vector3.new(mcf.Position.X - hrp.Position.X, 0, mcf.Position.Z - hrp.Position.Z).Magnitude or nil
					local t = (type(mobId) == "string")
						and PE.earliestNextHit(mobId, handle:GetAttribute("FinalPhase") == true, PE.attackHist[handle], now, dist) or nil
					if t == nil then t = 0.6 end
					if t < best then best = t end
				end
			end
		end
		return best
	end

	-- Expose nearest active EXPLICIT red/unparryable circle AoE containing hrpPos (never run from parryable Stomp/LeapCleave/JumpSlam!)
	function PE.getActiveAoEDanger(hrpPos)
		if not hrpPos then return nil end
		local now = os.clock()
		local bestCenter, bestRad, bestEta, bestSrc = nil, nil, math.huge, nil
		for _, item in ipairs(queue) do
			if not item.handled and item.fixedOriginCF and item.geo then
				local shape = item.geo.shape
				local mustEvade = (item.unparryable == true) or (item.geoSource == "SERVER_AOE" and item.preferDodge == true)
				if (shape == "circle" or shape == "sphere" or shape == "aoe") and mustEvade and (not item.deathblow) then
					local eta = (item.hitAt or 0) - now
					if eta >= 0.08 and eta <= 1.60 then
						local c = item.fixedOriginCF.Position
						local r = (tonumber(item.geo.range) or 12) + 2.5
						local dXZ = Vector3.new(hrpPos.X - c.X, 0, hrpPos.Z - c.Z).Magnitude
						if dXZ <= r and eta < bestEta then
							bestCenter, bestRad, bestEta, bestSrc = c, r, eta, tostring(item.source or "AoE")
						end
					end
				end
			end
		end
		return bestCenter, bestRad, bestEta, bestSrc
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
			notify("AP Telemetry", PE.exportStatus(), 2.5)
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

	-- A toggle is not a new character: preserve cooldowns and live pin/clash state.
	function PE.clearPending()
		PE.clearPendingLogs()
		table.clear(queue)
		table.clear(activeCharges)
		table.clear(activeWhirls)
		table.clear(activeProjectiles)
		table.clear(rawHandleVel)
		table.clear(lastSwingCoverage)
		table.clear(swingChanceRolls)
		table.clear(activeSkillCastKeys)
		table.clear(phantomStepPos)
		PE.defendingUntil, PE.dodgingUntil, PE.jumpingUntil = 0, 0, 0
		clearHitboxes()
		releaseBlock()
	end

	local function resetCharacterState()
		table.clear(observed)
		PE.lastStallAt, PE.lastStallMs = nil, nil
		clashToken = clashToken + 1
		if clashConn then
			pcall(clashConn.Disconnect, clashConn)
			clashConn = nil
		end
		activeClash, PE.activeClash = false, false
		activePin, PE.activePin = false, false
		activeClashFoe, activeClashEndsAt, lastPinPulse = nil, 0, 0
		nextDefense, nextParryAt, nextDodgeAt, relentlessUntil = 0, 0, 0, 0
		lastParryAt, lastParryHitAt, blockReleaseAt = -10, 0, 0
		lastParryAttacker = nil
		localAttackKind, localAttackFeintUntil = nil, 0
		localUnfeintableLockUntil, localHitstunUntil, localGankEscapeUntil = 0, 0, 0
		localSwingEndAt = 0
		nextFeintAt.m1, nextFeintAt.heavy, nextFeintAt.skill = 0, 0, 0
		PE.clearPending()
	end

	regConn(LocalPlayer.CharacterAdded:Connect(function()
		if isAliveEpoch() then resetCharacterState() end
	end))

	regCleanup(function()
		resetCharacterState()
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
