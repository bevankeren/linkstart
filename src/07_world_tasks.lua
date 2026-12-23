-- ============================================================================
-- FLUFFY (LINK START) — 07 GATHERING & FISHING AUTOMATION (PERFECT TIMING)
-- ============================================================================
do (function()
	local Players           = game:GetService("Players")
	local RunService        = game:GetService("RunService")
	local Workspace         = game:GetService("Workspace")
	local CollectionService = game:GetService("CollectionService")
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local HttpService       = game:GetService("HttpService")
	local LocalPlayer       = Players.LocalPlayer

	local S, LS         = ClientCtx.S, ClientCtx.LS
	local isAliveEpoch  = ClientCtx.isAliveEpoch
	local regConn       = ClientCtx.regConn
	local regCleanup    = ClientCtx.regCleanup
	local spawnLoop     = ClientCtx.spawnLoop
	local getChar       = ClientCtx.getChar
	local getHRP        = ClientCtx.getHRP
	local isLocalAlive  = ClientCtx.isLocalAlive
	local moveToCFrame  = ClientCtx.moveToCFrame
	local notify        = ClientCtx.notify

	ClientCtx.GatherState = {
		status      = "Idle",
		nodesCount  = 0,
		strikes     = 0,
		perfects    = 0,
		misses      = 0,
		gathered    = 0,
		targetLabel = "-",
		training    = false,
		sessionOres = {},
	}
	ClientCtx.ChopState = {
		status      = "Idle",
		nodesCount  = 0,
		strikes     = 0,
		perfects    = 0,
		misses      = 0,
		gathered    = 0,
		targetLabel = "-",
		training    = false,
		sessionWood = {},
	}
	ClientCtx.FishState = {
		status            = "Idle",
		catches           = 0,
		perfects          = 0,
		doubles           = 0,
		blueCarps         = 0,
		cardinals         = 0,
		joeTurnIns        = 0,
		fishPerHour       = 0,
		lastFishName      = "None",
		lastKg            = 0,
		phase             = "idle",
		undergroundActive = false,
		startTime         = 0,
		lastWebhookAt     = 0,
		lastRefused       = "",
	}
	local GS = ClientCtx.GatherState
	local CS = ClientCtx.ChopState
	local FS = ClientCtx.FishState

	local function getActiveSkillState()
		return (S.chop and S.chop.enabled) and CS or GS
	end

	local function isActiveGatherAvoidDanger()
		if S.chop and S.chop.enabled then return S.chop.avoidDanger ~= false end
		return S.gather.avoidDanger ~= false
	end

	local function isActiveAutoBuyTool()
		if S.chop and S.chop.enabled then return S.chop.autoBuyTool == true end
		return S.gather.autoBuyTool == true
	end

	local function isActiveAutoDismount()
		if S.chop and S.chop.enabled then return S.chop.autoDismount ~= false end
		return S.gather.autoDismount ~= false
	end

	local function isGuardPaused()
		local c = ClientCtx.Combat
		return c ~= nil and (c.playerGuardPaused == true or c.staffGuardPaused == true)
	end

	local activeGatherNode = nil
	local activeGatherSince = 0
	local lastGatherBeatAt = 0
	local lastTriedGatherNode = nil
	local nodeCooldownUntil = setmetatable({}, { __mode = "k" })
	local nodeFailCount = setmetatable({}, { __mode = "k" })
	local treePatrolVisitedAt = {}
	local lastTreePatrolIdx = 0
	local lastChopBazaarAt = 0
	local toolBuyCooldownUntil = 0
	local lastPatrolIdx = 0
	local patrolVisitedAt = {}
	local circuitIdx = nil
	local circuitFloor = nil
	local bazaarBusy = false

	-- Curated hardcoded ore cluster circuits (floor-verified flat ground, zero cliff/aggro overlap).
	-- Floor 1 verified live on place=126607615038559 (PlaceVersion 4304): full lap ~5m matches 300s Iron/Coal respawn.
	local FLOOR_ORE_CIRCUITS = {
		[1] = {
			{ name = "Town Quarry",       pos = Vector3.new(-90, 3, -50),   radius = 105 },
			{ name = "South-West Meadow", pos = Vector3.new(-347, 4, 196),  radius = 120 },
			{ name = "Herbalist West",    pos = Vector3.new(-355, 4, 35),   radius = 135 },
			{ name = "Horunka Trail",     pos = Vector3.new(-325, 5, -215), radius = 145 },
			{ name = "Boar Fields South", pos = Vector3.new(343, 5, -116),  radius = 140 },
			{ name = "East Plains",       pos = Vector3.new(430, 7, 30),    radius = 135 },
			{ name = "Far East Flats",    pos = Vector3.new(595, 5, 25),    radius = 135 },
			{ name = "South-East Basin",  pos = Vector3.new(295, 5, 175),   radius = 125 },
		},
	}

	local function getActiveOreCircuit()
		if tostring(S.gather.routeMode or "Ore Circuit (Recommended)") ~= "Ore Circuit (Recommended)" then
			return nil, nil
		end
		if tostring(S.gather.mineMode or "Smart Ores (Auto Train)") == "All Gathering" then
			return nil, nil
		end
		local fl = type(ClientCtx.getCurrentFloor) == "function" and ClientCtx.getCurrentFloor() or 1
		local c = FLOOR_ORE_CIRCUITS[fl]
		if type(c) == "table" and #c > 0 then
			return c, fl
		end
		return nil, fl
	end

	local function pickNearestCircuitIdx(circuit, refPos)
		if not (circuit and #circuit > 0 and refPos) then return 1 end
		local bestIdx, bestD = 1, math.huge
		for i, wp in ipairs(circuit) do
			local dx, dz = wp.pos.X - refPos.X, wp.pos.Z - refPos.Z
			local d = math.sqrt(dx * dx + dz * dz)
			if d < bestD then
				bestD = d
				bestIdx = i
			end
		end
		return bestIdx
	end
	local lastAutoBazaarAt = 0
	local lastAutoSmeltAt = 0
	local bazaarFullCooldownUntil = 0
	local fishPhase = "idle"
	local fishPhaseAt = 0
	local fishHookedFight = 3.5
	local fishCastAt = 0
	local fishRefusedUntil = 0
	local fishStartCorr = 0
	local fishUgShoreCF = nil
	local fishUgHoldCF = nil
	local fishUgDisabledThisRun = false
	local fishLastEatAt = 0
	local fishBuyCooldownUntil = 0
	local cachedReelState = nil
	local lastReelScanAt = 0
	local lastCaughtMeta = nil -- { itemId, name, kg, perfect, record, count, at }
	local countFishInv

	local function getFishingReelState()
		if cachedReelState then return cachedReelState end
		local now = os.clock()
		if (now - lastReelScanAt) < 1.5 then return nil end
		lastReelScanAt = now
		if type(filtergc) == "function" then
			local ok, tbls = pcall(filtergc, "table", { Keys = { "strength", "fight", "progress", "tension", "perfect", "dartStart" } })
			if ok and type(tbls) == "table" and type(tbls[1]) == "table" then
				cachedReelState = tbls[1]
				return cachedReelState
			end
		end
		return nil
	end

	local function getFishWebhookUrl()
		-- Never redirect fishing details to an unrelated webhook.
		return tostring(S.fish.webhookUrl or "")
	end

	local function formatFishInt(n)
		local s = tostring(math.floor(tonumber(n) or 0))
		local k
		repeat
			s, k = s:gsub("^(-?%d+)(%d%d%d)", "%1,%2")
		until k == 0
		return s
	end

	local function formatFishUptime(sec)
		local t = math.max(0, math.floor(tonumber(sec) or 0))
		local h = math.floor(t / 3600)
		local m = math.floor((t % 3600) / 60)
		local s = t % 60
		if h > 0 then return ("%dh %02dm"):format(h, m) end
		if m > 0 then return ("%dm %02ds"):format(m, s) end
		return ("%ds"):format(s)
	end

	local function getFishModeBadge()
		local parts = {}
		parts[#parts + 1] = FS.undergroundActive and "Underground" or "Surface"
		local ps = ClientCtx.PerfState
		if ps and ps.threeDOff then
			parts[#parts + 1] = (ps.fpsCap and ps.fpsCap > 0) and (tostring(ps.fpsCap) .. "fps · 3D OFF") or "3D OFF"
		elseif ps and ps.fpsCap and ps.fpsCap > 0 then
			parts[#parts + 1] = tostring(ps.fpsCap) .. "fps"
		end
		return table.concat(parts, " · ")
	end

	local function sendFishWebhook(kind, title, desc, colorDec, fields, extra)
		if not S.fish.webhookEnabled then return false end
		local url = getFishWebhookUrl()
		if url == "" or type(ClientCtx.sendWebhook) ~= "function" then return false end
		local mode = tostring(S.fish.webhookMode or "All Catches")
		if kind ~= "cardinal" then
			if mode == "Cardinal Only" then return false end
			if mode == "Rare & Records" and kind ~= "rare" and kind ~= "record" then
				return false
			end
		end
		FS.lastWebhookAt = os.clock()
		local isCardinal = (kind == "cardinal")
		local ex = type(extra) == "table" and extra or nil
		local contentStr = type(extra) == "string" and extra or (ex and ex.content)
		local pName = S.ui.hideName and "Hidden" or tostring(LocalPlayer.Name)
		local lv = tonumber(LocalPlayer:GetAttribute("Level")) or 1
		local corr = (ClientCtx.MovementStatus and ClientCtx.MovementStatus.serverCorrections) or 0
		return ClientCtx.sendWebhook(title, desc, colorDec, {
			url             = url,
			channel         = "fish",
			username        = isCardinal and "Fluffy · CARDINAL ALERT" or "Fluffy · Auto Fish",
			authorName      = (ex and ex.authorName) or (("Fluffy Auto Fish · %s (Lv.%d)"):format(pName, lv)),
			footerText      = (ex and ex.footerText) or (("Fluffy Link Start · Anti-Detect %d Corr · Place %s"):format(corr, tostring(game.PlaceId))),
			fields          = fields,
			content         = contentStr,
		})
	end

	local function resolveItemDisplayName(itemId)
		local idata = LS.shared("ItemData")
		local def = (type(idata) == "table" and type(idata.Items) == "table") and idata.Items[itemId] or nil
		return (type(def) == "table" and type(def.name) == "string" and def.name ~= "") and def.name or tostring(itemId or "Fish")
	end

	local function resolveItemSellPrice(itemId)
		local idata = LS.shared("ItemData")
		local def = (type(idata) == "table" and type(idata.Items) == "table") and idata.Items[itemId] or nil
		return (type(def) == "table" and tonumber(def.sell)) or 0
	end

	local function releaseUndergroundFish(restoreSurface)
		local wasUg = FS.undergroundActive
		local shoreCF = fishUgShoreCF
		FS.undergroundActive = false
		FS.shorePos = nil
		fishUgHoldCF = nil
		ClientCtx.setPhysicsHold("FishUG", false)
		ClientCtx.setNoclipOwner("FishUG", false)
		if restoreSurface and wasUg and shoreCF then
			local ch = getChar()
			local hrp = getHRP(ch)
			if ch and hrp then
				local safeCF = shoreCF + Vector3.new(0, 1.2, 0)
				-- Immediately restore solid character collisions so Roblox grounds us on the shore instead of falling through!
				for _, p in ipairs(ch:GetDescendants()) do
					if p:IsA("BasePart") and (p.Name == "HumanoidRootPart" or p.Name == "Torso" or p.Name == "Head" or p.Name == "UpperTorso" or p.Name == "LowerTorso") then
						p.CanCollide = true
					end
				end
				hrp.AssemblyLinearVelocity = Vector3.zero
				hrp.AssemblyAngularVelocity = Vector3.zero
				ClientCtx.setRootCFrame(ch, safeCF)
				-- Pin gently for a few physics steps while terrain collision catches
				local pinUntil = os.clock() + 0.18
				task.spawn(function()
					while isAliveEpoch() and os.clock() < pinUntil and not FS.undergroundActive do
						local c = getChar()
						local h = getHRP(c)
						if not h then break end
						h.AssemblyLinearVelocity = Vector3.zero
						h.AssemblyAngularVelocity = Vector3.zero
						if h.Position.Y < (shoreCF.Position.Y - 1.5) then
							ClientCtx.setRootCFrame(c, safeCF)
						end
						RunService.Heartbeat:Wait()
					end
				end)
			end
		end
	end
	ClientCtx.releaseUndergroundFish = releaseUndergroundFish
	function ClientCtx.cancelActiveFishCast()
		if fishPhase ~= "idle" then
			fishPhase = "idle"
			FS.phase = "idle"
			local rem = LS.getRemotes()
			local lsr = rem and rem.LifeSkillRequest
			if lsr then
				pcall(lsr.FireServer, lsr, "Cancel")
			end
		end
	end
	-- BindToRenderStep (Priority.First): runs BEFORE FishingClient's RenderStepped so Perfect Catch stays true on 100% of frames!
	_G.__FluffyFishBindSeq = (_G.__FluffyFishBindSeq or 0) + 1
	local fishRenderBindName = "FluffyFishPerfect_" .. tostring(_G.__FluffyFishBindSeq)
	RunService:BindToRenderStep(fishRenderBindName, Enum.RenderPriority.First.Value, function()
		if not isAliveEpoch() then
			pcall(RunService.UnbindFromRenderStep, RunService, fishRenderBindName)
			return
		end
		if not S.fish.enabled then
			if FS.undergroundActive then
				releaseUndergroundFish(true)
			end
			return
		end

		if fishPhase == "hooked" and S.fish.autoReel then
			local rs = getFishingReelState()
			if rs then
				-- Low-FPS / 3D-OFF safe 100% Perfect lock:
				-- 1) width=0.99 (v1=0.495 < v2=0.505) + at=0.50 keeps |fish-at| <= 0.495 on every frame.
				-- 2) Sync progress to wall-clock (ideal + 0.06s) so 20-FPS frame hitches NEVER drift past
				--    the server's Perfect slow ceiling (0.70 * fight * 1.25) while never landing early!
				if S.fish.perfectLand ~= false then
					rs.width = 0.99
					rs.at = 0.50
					local fight = math.max(tonumber(rs.fight) or fishHookedFight or 3, 1)
					-- Server validates Perfect inside [0.70*fight, 0.70*fight*1.25] (LifeSkillData.Perfect.slow = 1.25).
					-- Lock progress strictly to wall-clock target = ideal + 0.16s so neither ping jitter (too early)
					-- nor 20-FPS background hitches (too late) can ever lose Perfect!
					local targetDur = fight * 0.70 + 0.16
					local elapsed = math.max(0, os.clock() - fishPhaseAt)
					if elapsed < targetDur then
						rs.progress = math.min(0.985, 0.30 + 0.685 * (elapsed / targetDur))
					else
						rs.progress = 0.999
					end
				else
					rs.at = rs.fish
				end
				rs.speed = 0
				rs.tension = 0
				rs.perfect = (S.fish.perfectLand ~= false)
			end
		end

		if FS.undergroundActive and (not S.fish.underground or fishUgDisabledThisRun) then
			releaseUndergroundFish(true)
			return
		end

		if FS.undergroundActive and fishUgHoldCF then
			local ch = getChar()
			local hrp = getHRP(ch)
			if ch and hrp then
				local ms = ClientCtx.MovementStatus
				local curCorr = ms and ms.serverCorrections or 0
				if (curCorr - fishStartCorr) >= 2 then
					fishUgDisabledThisRun = true
					releaseUndergroundFish(true)
					FS.status = "UG Fallback (Surface)"
					notify("Auto Fish", "ServerMove detected underground — switched cleanly to surface shore.", 4)
					return
				end
				hrp.AssemblyLinearVelocity = Vector3.zero
				hrp.AssemblyAngularVelocity = Vector3.zero
				hrp.CFrame = fishUgHoldCF
			end
		end
	end)
	regCleanup(function()
		pcall(RunService.UnbindFromRenderStep, RunService, fishRenderBindName)
		releaseUndergroundFish(true)
	end)

	-- Hook LifeSkillEvent for instant server-beat gathering strikes & fishing bites
	task.spawn(function()
		local rem = LS.getRemotes()
		local lse = rem and rem.LifeSkillEvent
		local lsr = rem and rem.LifeSkillRequest
		if not lse or not lsr then return end

		regConn(lse.OnClientEvent:Connect(function(evName, arg1, arg2, arg3, arg4)
			if not isAliveEpoch() then return end
			local myChar = getChar()

			-- Gathering events: ("GatherStart"|"Beat"|"Struck"|"Gathered"|"GatherStop", char, node, beatTime/outcome)
			if arg1 == myChar then
				local st = getActiveSkillState()
				local isChop = (S.chop and S.chop.enabled == true)
				if evName == "GatherStart" then
					activeGatherNode = arg2
					activeGatherSince = os.clock()
					lastGatherBeatAt = activeGatherSince
					local nId = arg2 and arg2:GetAttribute("Node")
					local spec = nId and ((isChop and ClientCtx.WOOD_SPECS and ClientCtx.WOOD_SPECS[nId]) or (ClientCtx.ORE_SPECS and ClientCtx.ORE_SPECS[nId]))
					st.targetLabel = (spec and spec.label) or tostring(nId or (arg2 and arg2.Name) or "-")
					st.status = (isChop and "Chopping " or "Mining ") .. st.targetLabel
				elseif evName == "Beat" and type(arg3) == "number" and ((S.gather.enabled and S.gather.autoStrike) or (S.chop and S.chop.enabled and S.chop.autoStrike) or S.level.enabled or S.quest.enabled) then
					-- Perfect strike right at server beat timestamp + optional user bias (Mining, Lumbering & Quest!)
					lastGatherBeatAt = os.clock()
					local srvNow = Workspace:GetServerTimeNow()
					local bias = (tonumber(isChop and S.chop.perfectBiasMs or S.gather.perfectBiasMs) or 0) / 1000
					local delaySec = math.max((arg3 - srvNow) + bias, 0)
					task.delay(delaySec, function()
						if isAliveEpoch() and ((S.gather.enabled and S.gather.autoStrike) or (S.chop and S.chop.enabled and S.chop.autoStrike) or S.level.enabled or S.quest.enabled) then
							pcall(lsr.FireServer, lsr, "Strike", Workspace:GetServerTimeNow())
							local curSt = getActiveSkillState()
							curSt.strikes = (curSt.strikes or 0) + 1
						end
					end)
				elseif evName == "Struck" and type(arg3) == "string" then
					lastGatherBeatAt = os.clock()
					if arg3 == "perfect" then
						st.perfects = (st.perfects or 0) + 1
					elseif arg3 == "miss" then
						st.misses = (st.misses or 0) + 1
					end
				elseif evName == "Gathered" then
					if activeGatherNode then
						nodeFailCount[activeGatherNode] = nil
					end
					activeGatherNode = nil
					activeGatherSince = 0
					st.gathered = (st.gathered or 0) + 1
					st.status = "Gathered"
				elseif evName == "GatherStop" then
					if tostring(arg2 or "") == "walked" and lastTriedGatherNode then
						nodeCooldownUntil[lastTriedGatherNode] = os.clock() + 5
					end
					activeGatherNode = nil
					activeGatherSince = 0
					st.status = "Idle"
				end

				-- Fishing events: ("Cast"|"Bite"|"Hooked"|"Caught"|"Stop", char, ...)
				if evName == "Cast" then
					fishPhase = "wait"
					fishPhaseAt = os.clock()
					FS.phase = "wait"
					FS.status = FS.undergroundActive and "Waiting (Underground)" or "Waiting Bite"
				elseif evName == "Bite" and S.fish.enabled and S.fish.autoHook then
					fishPhase = "bite"
					fishPhaseAt = os.clock()
					FS.phase = "bite"
					FS.status = "Bite! Hooking"
					task.delay(0.02, function()
						if isAliveEpoch() and S.fish.enabled and fishPhase == "bite" then
							pcall(lsr.FireServer, lsr, "Hook")
						end
					end)
				elseif evName == "Hooked" and S.fish.enabled and S.fish.autoReel then
					fishPhase = "hooked"
					fishPhaseAt = os.clock()
					FS.phase = "hooked"
					local fightSec = (type(arg2) == "table" and tonumber(arg2.fight)) or 3.5
					fishHookedFight = fightSec
					FS.status = ("Reeling (%.1fs)"):format(fightSec * 0.70)
					local rsNow = getFishingReelState()
					if rsNow then
						if S.fish.perfectLand ~= false then
							rsNow.width = 0.99
							rsNow.at = 0.50
						else
							rsNow.at = rsNow.fish
						end
						rsNow.speed = 0
						rsNow.tension = 0
						rsNow.perfect = (S.fish.perfectLand ~= false)
					else
						local myAt = fishPhaseAt
						local reelDelay = math.max(fightSec * 0.72 + 0.15, 1.55)
						task.delay(reelDelay, function()
							if isAliveEpoch() and S.fish.enabled and fishPhase == "hooked" and fishPhaseAt == myAt then
								pcall(lsr.FireServer, lsr, "Land", S.fish.perfectLand == true)
							end
						end)
					end
				elseif evName == "Caught" then
					local now = os.clock()
					fishPhase = "idle"
					fishPhaseAt = now
					fishCastAt = now - 1.55
					FS.phase = "idle"
					if FS.startTime <= 0 then FS.startTime = now end
					FS.catches = FS.catches + 1
					local itemId = tostring(arg2 or "Fish")
					local dispName = resolveItemDisplayName(itemId)
					local info = type(arg3) == "table" and arg3 or {}
					local isPerf = info.perfect == true
					local isRec  = info.record == true
					local kg     = tonumber(info.kg) or 0
					if isPerf then FS.perfects = FS.perfects + 1 end
					if itemId == "BlueCarp" then FS.blueCarps = FS.blueCarps + 1 end
					FS.lastFishName = dispName
					FS.lastKg = kg
					local hrs = math.max((now - FS.startTime) / 3600, 1 / 3600)
					FS.fishPerHour = math.floor(FS.catches / hrs)
					FS.status = ("Caught %s (%.2fkg%s)"):format(dispName, kg, isPerf and " *" or "")
					local meta = { itemId = itemId, name = dispName, kg = kg, perfect = isPerf, record = isRec, count = 1, at = now }
					lastCaughtMeta = meta

					-- Delay 0.16s so LifeSkillEvent("Got") updates double-drop count (x2) & InventoryState before building embed
					task.delay(0.16, function()
						if not isAliveEpoch() then return end
						local qty = math.max(1, tonumber(meta.count) or 1)
						local isDbl = qty >= 2
						local isRare = (itemId == "BlueCarp")
						local isJunk = (itemId == "WaterloggedBoot")
						local whKind = isRec and "record" or (isRare and "rare" or "normal")

						local titlePrefix = isRec and "🏆 NEW RECORD"
							or (isRare and "🐟 RARE CATCH"
							or (isDbl and "✨ DOUBLE CATCH"
							or (isJunk and "🥾 Junk Pull" or "🎣 Fish Caught")))
						local title = ("%s · %s%s"):format(titlePrefix, dispName, isDbl and (" (x" .. tostring(qty) .. "!)") or "")
						local color = isRec and 16096779
							or (isRare and 3718648
							or (isDbl and 10741301
							or (isJunk and 6583435 or 2278750)))

						local sellEach = resolveItemSellPrice(itemId)
						local badges = {}
						if isPerf then badges[#badges + 1] = "⭐ **Perfect (1.5x XP)**" end
						if isDbl then badges[#badges + 1] = ("🔥 **x%d Double Drop**"):format(qty) end
						if isRec then badges[#badges + 1] = "🏆 **Personal Best!**" end
						local badgeLine = (#badges > 0) and ("\n" .. table.concat(badges, "  ·  ")) or ""
						local wtStr = kg > 0 and string.format("**%.2f kg**", kg) or "Junk"
						local sellStr = sellEach > 0 and ("**%s Col**"):format(formatFishInt(sellEach * qty)) or "-"
						local desc = ("> **%s** (`x%d`) · Berat: %s · Nilai Jual: %s%s"):format(dispName, qty, wtStr, sellStr, badgeLine)

						local fProf = tonumber(LocalPlayer:GetAttribute("FishingSkill")) or 0
						local cProf = tonumber(LocalPlayer:GetAttribute("CookingSkill")) or 0
						local lv = tonumber(LocalPlayer:GetAttribute("Level")) or 1
						local col = tonumber(LocalPlayer:GetAttribute("Col")) or 0
						local bagItem = countFishInv(itemId)
						local bagCarp = countFishInv("BlueCarp")
						local bagGrilled = countFishInv("GrilledCarp")
						local bagHearts = countFishInv("LifeCrystal")
						local perfPct = FS.catches > 0 and math.floor(((FS.perfects or 0) / FS.catches) * 100) or 0
						local uptimeStr = formatFishUptime(os.clock() - (FS.startTime > 0 and FS.startTime or now))

						sendFishWebhook(whKind, title, desc, color, {
							{ name = "🎣 Proficiency", value = ("Fish **Lv.%d** · Cook **Lv.%d**"):format(fProf, cProf), inline = true },
							{ name = "💰 Karakter", value = ("Lv.**%d** · **%s Col**"):format(lv, formatFishInt(col)), inline = true },
							{ name = "📈 Sesi & Perfect", value = ("**%d** fish (**%d**/hr) · Perf **%d%%**"):format(FS.catches, FS.fishPerHour, perfPct), inline = true },
							{ name = "🎒 Stok Tas", value = ("%s: **%d** · Carp: **%d** · Grilled: **%d** · ❤️: **%d**"):format(dispName, bagItem, bagCarp, bagGrilled, bagHearts), inline = false },
							{ name = "⏱️ Uptime & Mode", value = ("%s · %s"):format(uptimeStr, getFishModeBadge()), inline = true },
						})
					end)
				elseif evName == "Stop" then
					fishPhase = "idle"
					fishPhaseAt = os.clock()
					FS.phase = "idle"
					FS.status = (arg2 == "escaped" or arg2 == "snap") and ("Lost (" .. tostring(arg2) .. ")") or "Idle"
				end
			elseif evName == "Got" and type(arg1) == "table" and type(arg1.drops) == "table" then
				local now = os.clock()
				local recentFish = lastCaughtMeta and (now - lastCaughtMeta.at) <= 2.0
				for _, dr in ipairs(arg1.drops) do
					if type(dr) == "table" and type(dr.id) == "string" then
						local cnt = tonumber(dr.count) or 1
						if ClientCtx.BAZAAR_ORE_WHITELIST and ClientCtx.BAZAAR_ORE_WHITELIST[dr.id] then
							GS.sessionOres[dr.id] = (GS.sessionOres[dr.id] or 0) + cnt
						end
						if recentFish and dr.id == lastCaughtMeta.itemId then
							lastCaughtMeta.count = cnt
							if cnt >= 2 then
								FS.doubles = FS.doubles + 1
							end
						end
						if dr.id == "LifeCrystal" then
							FS.cardinals = FS.cardinals + 1
							local fProf = tonumber(LocalPlayer:GetAttribute("FishingSkill")) or 0
							local cProf = tonumber(LocalPlayer:GetAttribute("CookingSkill")) or 0
							local lv = tonumber(LocalPlayer:GetAttribute("Level")) or 1
							local col = tonumber(LocalPlayer:GetAttribute("Col")) or 0
							local floorN = (type(ClientCtx.getCurrentFloor) == "function") and ClientCtx.getCurrentFloor() or (tonumber(LocalPlayer:GetAttribute("Floor")) or 1)
							local pName = S.ui.hideName and "Player" or tostring(LocalPlayer.Name)
							local bagHearts = math.max(cnt, countFishInv("LifeCrystal"))
							local bagCarp = countFishInv("BlueCarp")
							local perfPct = FS.catches > 0 and math.floor(((FS.perfects or 0) / FS.catches) * 100) or 0
							local uptimeStr = formatFishUptime(os.clock() - (FS.startTime > 0 and FS.startTime or now))
							notify("CARDINAL HEART!", "Fished up a Cardinal Heart (+1 Life Crystal)!", 8)
							sendFishWebhook("cardinal", "❤️ CARDINAL HEART DROPPED! (0.2%)", ("> **%s** (Lv.%d) baru saja mendapatkan **Cardinal Heart (`LifeCrystal` x%d)** (+1 Extra Life)!\n> Segera cek akun atau pindahkan bila perlu."):format(pName, lv, cnt), 15418782, {
								{ name = "👤 Account", value = ("**%s** (Lv.%d · F%d)"):format(pName, lv, floorN), inline = true },
								{ name = "❤️ Drop & Tas", value = ("**+%d** (Total Tas: **%d**)"):format(cnt, bagHearts), inline = true },
								{ name = "💰 Col", value = ("**%s Col**"):format(formatFishInt(col)), inline = true },
								{ name = "🎣 Proficiency", value = ("Fish **Lv.%d** · Cook **Lv.%d**"):format(fProf, cProf), inline = true },
								{ name = "📊 Sesi", value = ("**%d** fish (**%d**/hr) · Perf **%d%%**"):format(FS.catches, FS.fishPerHour, perfPct), inline = true },
								{ name = "🐟 Rare & 2x", value = ("Carp: **%d** · 2x: **%d** · Hearts: **%d**"):format(bagCarp, FS.doubles or 0, FS.cardinals or 0), inline = true },
								{ name = "⏱️ Uptime & Mode", value = ("%s · %s"):format(uptimeStr, getFishModeBadge()), inline = true },
							}, {
								content = ("❤️ **CARDINAL HEART (`LifeCrystal` x%d) DROPPED di %s!**"):format(cnt, pName),
								authorName = "Fluffy Link Start · JACKPOT ALERT (0.2%)",
							})
						end
					end
				end
			elseif evName == "GatherRefused" and (S.gather.enabled or (S.chop and S.chop.enabled) or (S.level and S.level.enabled)) then
				if ClientCtx.Leveler then
					ClientCtx.Leveler.lastGatherRefusedAt = os.clock()
				end
				if S.gather.enabled or (S.chop and S.chop.enabled) then
					if lastTriedGatherNode then
						local fails = (nodeFailCount[lastTriedGatherNode] or 0) + 1
						nodeFailCount[lastTriedGatherNode] = fails
						nodeCooldownUntil[lastTriedGatherNode] = os.clock() + math.min(60, 14 * fails)
					end
					activeGatherNode = nil
					activeGatherSince = 0
					getActiveSkillState().status = tostring(arg1 or "Refused")
				end
			elseif evName == "Refused" and S.fish.enabled then
				fishPhase = "idle"
				fishPhaseAt = os.clock()
				FS.phase = "idle"
				FS.lastRefused = tostring(arg1 or "Refused")
				FS.status = "Refused: " .. FS.lastRefused
				fishRefusedUntil = os.clock() + 1.5
			end
		end))
	end)

	local function resolveNodeKind(node)
		local nodeId = node:GetAttribute("Node")
		if type(nodeId) ~= "string" or nodeId == "" then return nil end
		local lsd = LS.shared("LifeSkillData")
		if lsd and type(lsd.node) == "function" then
			local ok, kind = pcall(lsd.node, nodeId)
			if ok and type(kind) == "table" then return kind end
		end
		return nil
	end

	local function flatDist(a, b)
		return Vector2.new(a.X - b.X, a.Z - b.Z).Magnitude
	end

	local function hasMiningTool(skill)
		skill = skill or "Mining"
		local lsd = LS.shared("LifeSkillData")
		local inv = LS.ps("InventoryState")
		if not (lsd and inv and type(inv.items) == "table" and next(inv.items)) then return nil end
		local needTool = lsd.Tools and lsd.Tools[skill]
		if not needTool then return true end
		local function hasItem(id)
			for _, it in ipairs(inv.items) do
				if type(it) == "table" and it.id == id then return true end
			end
			return false
		end
		if type(lsd.bestTool) == "function" then
			local ok, res = pcall(lsd.bestTool, skill, hasItem)
			if not ok then return nil end
			return res ~= nil
		end
		if hasItem(needTool) then return true end
		return nil
	end

	local function ensureGatherTool(skill, abortFn)
		skill = skill or "Mining"
		local owned = hasMiningTool(skill)
		if owned == nil then return false end
		if owned then return true end
		local lsd = LS.shared("LifeSkillData")
		local idata = LS.shared("ItemData")
		local sdata = LS.shared("ShopData")
		local rem = LS.getRemotes()
		local toolId = (lsd and lsd.Tools and lsd.Tools[skill]) or "Pickaxe"
		local toolDef = idata and type(idata.Items) == "table" and idata.Items[toolId]
		local price = (toolDef and (tonumber(toolDef.price) or tonumber(toolDef.cost))) or 200
		local st = getActiveSkillState()
		if not isActiveAutoBuyTool() then
			st.status = "Missing " .. toolId
			return false
		end
		if os.clock() < toolBuyCooldownUntil then
			st.status = "Need " .. toolId
			return false
		end
		local col = tonumber(LocalPlayer:GetAttribute("Col")) or 0
		if col < price then
			st.status = ("Need %d Col (%s)"):format(price, toolId)
			return false
		end
		if not (rem and rem.InventoryRequest and type(sdata) == "table" and type(ClientCtx.findNearestFloorNPC) == "function" and type(ClientCtx.glideToNPC) == "function") then
			return false
		end
		local npcId, _, npcDef = ClientCtx.findNearestFloorNPC(function(_, nDef)
			local sh = type(nDef.shop) == "string" and sdata[nDef.shop]
			if type(sh) ~= "table" or type(sh.stock) ~= "table" then return false end
			for _, ent in ipairs(sh.stock) do
				local eid = type(ent) == "table" and (ent.id or ent.itemId) or ent
				if eid == toolId then return true end
			end
			return false
		end)
		if not (npcId and npcDef and npcDef.shop) then
			toolBuyCooldownUntil = os.clock() + 30
			return false
		end
		st.status = "Buying " .. toolId
		if not ClientCtx.glideToNPC(npcId, abortFn) then
			toolBuyCooldownUntil = os.clock() + 20
			return false
		end
		if not isAliveEpoch() or (not S.gather.enabled and not (S.chop and S.chop.enabled)) or (not isActiveAutoBuyTool())
			or (abortFn and abortFn()) or hasMiningTool(skill) ~= false then return false end
		-- Never retry an unconfirmed purchase automatically.
		toolBuyCooldownUntil = math.huge
		pcall(rem.InventoryRequest.FireServer, rem.InventoryRequest, "Buy", npcDef.shop, toolId)
		local dl = os.clock() + 1.8
		while os.clock() < dl and isAliveEpoch() do
			if hasMiningTool(skill) then break end
			task.wait(0.15)
		end
		if hasMiningTool(skill) then
			toolBuyCooldownUntil = 0
			notify(skill == "Lumbering" and "Auto Chop" or "Auto Mine", "Tool in inventory: " .. tostring(toolId), 3.5)
			return true
		end
		st.status = "Tool purchase unconfirmed; check bag"
		return false
	end

	local function ensureGatherMountReady(skill)
		if LocalPlayer:GetAttribute("Riding") == nil then return true end
		local md = LS.shared("MountData")
		local ch = getChar()
		if md and type(md.abilityOf) == "function" and ch then
			local ok, ab = pcall(md.abilityOf, ch)
			if ok and type(ab) == "table" and ab.skill == skill then
				return true
			end
		end
		if not isActiveAutoDismount() then return false end
		local rem = LS.getRemotes()
		if rem and rem.MountRequest then
			pcall(rem.MountRequest.FireServer, rem.MountRequest, "Ride")
			local dl = os.clock() + 1.2
			while os.clock() < dl and isAliveEpoch() do
				if LocalPlayer:GetAttribute("Riding") == nil then break end
				task.wait(0.08)
			end
		end
		return LocalPlayer:GetAttribute("Riding") == nil
	end

	local dangerEspCache = setmetatable({}, { __mode = "k" }) -- [node] = { tag = string?, updatedAt = number }

	local function parseZoneLvRange(levelsAttr, fb)
		if type(ClientCtx.parseZoneLevelRange) == "function" then
			return ClientCtx.parseZoneLevelRange(levelsAttr, fb)
		end
		local n = tonumber(levelsAttr) or tonumber(fb) or 1
		return n, n
	end

	local function buildThreatSnapshot()
		local md = LS.shared("MobData") or {}
		local mobs = {}
		if type(ClientCtx.getAllMobs) == "function" then
			for _, m in ipairs(ClientCtx.getAllMobs(nil)) do
				if ClientCtx.isMobAlive(m) and not (ClientCtx.isInertMob and ClientCtx.isInertMob(m)) then
					local mcf = ClientCtx.getMobCF(m)
					if mcf then
						local mobId = ClientCtx.getMobId and ClientCtx.getMobId(m)
						local def = mobId and md[mobId]
						local isBoss = (m:GetAttribute("Miniboss") == true) or (m:GetAttribute("Boss") == true) or (type(def) == "table" and (def.miniboss == true or def.boss ~= nil))
						local isAggro = isBoss or (type(def) ~= "table") or (def.aggressive ~= false)
						if isAggro then
							local aggroR = (type(def) == "table" and tonumber(def.aggroRange)) or 24
							local lv = tonumber(m:GetAttribute("Level") or (type(def) == "table" and def.level)) or 1
							local name = ClientCtx.getMobDisplayName and ClientCtx.getMobDisplayName(m) or tostring(mobId or "Mob")
							mobs[#mobs + 1] = { pos = mcf.Position, aggroR = aggroR, level = lv, isBoss = isBoss, name = name }
						end
					end
				end
			end
		end
		local zones = {}
		local sz = Workspace:FindFirstChild("SpawnZones")
		if sz then
			for _, z in ipairs(sz:GetChildren()) do
				if z:IsA("BasePart") then
					local zMob = z:GetAttribute("Mob")
					local def = zMob and md[zMob]
					local isBoss = type(def) == "table" and (def.miniboss or def.boss) == true
					local isAggro = isBoss or (type(def) ~= "table") or (def.aggressive ~= false)
					if isAggro then
						local aggroR = (type(def) == "table" and tonumber(def.aggroRange)) or 24
						local lo, hi = parseZoneLvRange(z:GetAttribute("Levels"), type(def) == "table" and def.level or 1)
						local rad = math.max(z.Size.X, z.Size.Z) * 0.5 + math.min(aggroR, 34)
						zones[#zones + 1] = { pos = z.Position, dangerRad = rad, hiLv = hi, isBoss = isBoss, mob = tostring(zMob or z.Name) }
					end
				end
			end
		end
		return mobs, zones
	end

	local function assessPosDanger(pos, snapMobs, snapZones)
		local myLv = tonumber(LocalPlayer:GetAttribute("Level")) or 1
		local mobs = snapMobs
		local zones = snapZones
		if not mobs or not zones then
			mobs, zones = buildThreatSnapshot()
		end
		local unsafe = false
		local penalty = 0
		local reason = nil
		local threatPos = nil
		local closestMobD = math.huge
		local aggroCluster = 0

		for _, m in ipairs(mobs) do
			if math.abs(m.pos.Y - pos.Y) <= 45 then
				local d = flatDist(m.pos, pos)
				local pullR = m.isBoss and math.max(m.aggroR + 14, 42) or (m.aggroR + 10)
				local outerR = pullR + 16
				if d <= pullR then
					if d < closestMobD then
						closestMobD = d
						threatPos = m.pos
					end
					unsafe = true
					reason = m.isBoss and ("Boss/Mini: " .. m.name) or ("Lv." .. tostring(m.level) .. " " .. m.name)
					penalty = penalty - 3200
					aggroCluster = aggroCluster + 1
				elseif d <= outerR then
					penalty = penalty - 450
				end
			end
		end

		for _, z in ipairs(zones) do
			if math.abs(z.pos.Y - pos.Y) <= 55 then
				local d = flatDist(z.pos, pos)
				if d <= z.dangerRad then
					unsafe = true
					if not reason then
						reason = z.isBoss and ("Danger Zone: " .. z.mob) or ("Zone Lv." .. tostring(z.hiLv) .. " " .. z.mob)
					end
					if not threatPos then threatPos = z.pos end
					penalty = penalty - 3000
				end
			end
		end

		if aggroCluster >= 2 then
			unsafe = true
			penalty = penalty - 1500
		end
		return { unsafe = unsafe, penalty = penalty, reason = reason, threatPos = threatPos, mobDist = closestMobD }
	end

	local lastSnapAt, cachedSnapMobs, cachedSnapZones = 0, nil, nil
	local function getNodeDangerTag(node)
		if not node or not node.Parent then return nil end
		local now = os.clock()
		local c = dangerEspCache[node]
		if c and (now - c.updatedAt) < 0.75 then
			return c.tag
		end
		if (now - lastSnapAt) >= 0.45 or not cachedSnapMobs then
			lastSnapAt = now
			cachedSnapMobs, cachedSnapZones = buildThreatSnapshot()
		end
		local info = assessPosDanger(node:GetPivot().Position, cachedSnapMobs, cachedSnapZones)
		local tag = info.unsafe and (info.reason or "DANGER") or nil
		dangerEspCache[node] = { tag = tag, updatedAt = now }
		return tag
	end
	ClientCtx.getNodeDangerTag = getNodeDangerTag

	local function isPlayerUnderMobThreat()
		if not isActiveGatherAvoidDanger() then return false, nil end
		local hrp = getHRP()
		local snapMobs = buildThreatSnapshot()
		local nearestMobPos, nearestMobD = nil, math.huge
		if hrp then
			for _, m in ipairs(snapMobs) do
				if math.abs(m.pos.Y - hrp.Position.Y) <= 35 then
					local d = flatDist(m.pos, hrp.Position)
					if d < nearestMobD then
						nearestMobD = d
						nearestMobPos = m.pos
					end
					local dangerNow = m.isBoss and math.max(m.aggroR + 4, 36) or math.max(m.aggroR + 4, 28)
					if d <= dangerNow then
						return true, ("Mob Aggro: Lv.%d %s"):format(m.level, m.name), m.pos
					end
				end
			end
		end
		local srvNow = Workspace:GetServerTimeNow()
		local enemyUntil = tonumber(LocalPlayer:GetAttribute("EnemyCombatUntil")) or 0
		if enemyUntil > srvNow then
			return true, "In Combat Danger!", nearestMobPos
		end
		local hum = ClientCtx.getHum and ClientCtx.getHum()
		if hum and hum.MaxHealth > 0 and ((hum.Health / hum.MaxHealth) * 100) < 35 then
			return true, ("Low HP (%d%%)"):format(math.floor((hum.Health / hum.MaxHealth) * 100)), nearestMobPos
		end
		return false, nil
	end

	local function evadeMobDanger(fromPos, threatPos, snapMobs, snapZones)
		local bestCF, bestEvadeScore = nil, -math.huge
		local awayBase = (threatPos and Vector3.new(fromPos.X - threatPos.X, 0, fromPos.Z - threatPos.Z).Magnitude > 0.5)
			and Vector3.new(fromPos.X - threatPos.X, 0, fromPos.Z - threatPos.Z).Unit
			or Vector3.new(0, 0, -1)
		local baseAng = math.atan2(awayBase.Z, awayBase.X)
		local mobs, zones = snapMobs, snapZones
		if not mobs then mobs, zones = buildThreatSnapshot() end
		local fl = type(ClientCtx.getCurrentFloor) == "function" and ClientCtx.getCurrentFloor() or 1
		for _, distStep in ipairs({ 220, 170, 120 }) do
			for _, angOff in ipairs({ 0, 0.55, -0.55, 1.1, -1.1, 1.8, -1.8, 3.14 }) do
				local ang = baseAng + angOff
				local cand = fromPos + Vector3.new(math.cos(ang) * distStep, 0, math.sin(ang) * distStep)
				local gy = ClientCtx.findGroundY and ClientCtx.findGroundY(cand.X, cand.Z, fromPos.Y + 24)
				if gy then
					local sh = ClientCtx.getStandHeight and ClientCtx.getStandHeight(getChar()) or 2.8
					local p = Vector3.new(cand.X, gy + sh, cand.Z)
					local dInfo = assessPosDanger(p, mobs, zones)
					if not dInfo.unsafe then
						local minZoneEdge = 400
						for _, z in ipairs(zones) do
							local edge = flatDist(z.pos, p) - z.dangerRad
							if edge < minZoneEdge then minZoneEdge = edge end
						end
						local sc = math.min(minZoneEdge, 260) + dInfo.penalty + (distStep * 0.25)
						if fl == 2 then
							if p.Y >= 50 then sc = sc + 150 end
							if p.X >= 450 and p.Z >= 550 then sc = sc + 80 end
						end
						if sc > bestEvadeScore then
							bestEvadeScore = sc
							bestCF = CFrame.new(p)
						end
					end
				end
			end
		end
		if not bestCF and type(ClientCtx.findNearestFloorNPC) == "function" then
			local _, ncf = ClientCtx.findNearestFloorNPC(function() return true end)
			if ncf then bestCF = ncf + Vector3.new(0, 2, 0) end
		end
		if bestCF then
			local rem = LS.getRemotes()
			local cr = rem and rem.CombatRequest
			local toggledSprint = false
			if cr and not S.player.autoSprint then
				toggledSprint = pcall(cr.FireServer, cr, "Sprint", true)
				if toggledSprint then task.wait(0.05) end
			end
			moveToCFrame(bestCF, 25.2, function()
				return (not isAliveEpoch()) or (not S.gather.enabled and not (S.chop and S.chop.enabled)) or isGuardPaused()
			end)
			if cr and toggledSprint and not S.player.autoSprint then
				pcall(cr.FireServer, cr, "Sprint", false)
			end
		end
	end

	local function isTargetOreWanted(spec)
		if not spec then return false end
		return S.gather.selectedOres[spec.key] == true
	end

	local function pickBestGatherNode(anchorPosOpt, anchorRadiusOpt)
		local hrp = getHRP()
		if not hrp then return nil end
		local now = os.clock()
		local maxR = tonumber(S.gather.maxRange) or 800
		local oreSpecs = ClientCtx.ORE_SPECS or {}
		local myMining = tonumber(LocalPlayer:GetAttribute("MiningSkill")) or 0
		local prio = tostring(S.gather.priorityMode or "High-Value Ores")
		local mMode = tostring(S.gather.mineMode or "Smart Ores (Auto Train)")
		local mineOnly = (mMode ~= "All Gathering")
		local allowTrain = (mMode ~= "Target Ores Only")
		local avoidDanger = (S.gather.avoidDanger ~= false)
		local clusterMode = (anchorPosOpt ~= nil and type(anchorRadiusOpt) == "number")

		local allNodes = CollectionService:GetTagged("GatherNode")
		local snapMobs, snapZones = buildThreatSnapshot()
		lastSnapAt, cachedSnapMobs, cachedSnapZones = now, snapMobs, snapZones
		local needHigherMining = nil
		local skippedUnsafe = 0

		local function scanPass(trainMode)
			local best, bestScore, bestReach, bestSpec = nil, -math.huge, 7, nil
			for _, node in ipairs(allNodes) do
				if node:IsA("Model") and node.Parent and node:GetAttribute("Depleted") ~= true
					and now >= (nodeCooldownUntil[node] or 0) then
					local kind = resolveNodeKind(node)
					local nodeId = tostring(node:GetAttribute("Node") or "")
					local spec = oreSpecs[nodeId]
					local skill = (kind and kind.skill) or tostring(node:GetAttribute("Skill") or (spec and "Mining") or "")
					local skillAllowed = mineOnly and (skill == "Mining") or (skill == "" or S.gather.selectedSkills[skill] ~= false)
					if skillAllowed then
						local reqProf = (kind and tonumber(kind.proficiency)) or (spec and spec.reqProf) or 0
						local myProf = (skill == "Mining") and myMining or (skill ~= "" and (tonumber(LocalPlayer:GetAttribute(skill .. "Skill")) or 0) or 0)
						local profOk = myProf >= reqProf
						local typeOk = true
						if spec then
							if trainMode then
								typeOk = (nodeId == "Stone" or nodeId == "CoalVein" or nodeId == "IronVein" or nodeId == "CrystalVein" or nodeId == "MistCrystalVein" or nodeId == "SilverVein")
							else
								typeOk = isTargetOreWanted(spec)
								if typeOk and not profOk then
									if not needHigherMining or reqProf < needHigherMining then
										needHigherMining = reqProf
									end
								end
							end
						end
						if typeOk and profOk then
							local pv = node:GetPivot().Position
							local d = (pv - hrp.Position).Magnitude
							local inScope = (d <= maxR)
							if clusterMode then
								local dAnchor = flatDist(pv, anchorPosOpt)
								inScope = (dAnchor <= anchorRadiusOpt) and (math.abs(pv.Y - anchorPosOpt.Y) <= 32)
							end
							if inScope then
								local dInfo = assessPosDanger(pv, snapMobs, snapZones)
								dangerEspCache[node] = { tag = dInfo.unsafe and (dInfo.reason or "DANGER") or nil, updatedAt = now }
								if avoidDanger and dInfo.unsafe then
									skippedUnsafe = skippedUnsafe + 1
								else
									local sc
									if clusterMode then
										-- Inside a circuit cluster: sweep nearest veins first with mild tier tie-breaker
										local tier = spec and spec.tier or 2
										local tie = (prio == "Nearest Node") and 0 or ((tier - 1) * 18)
										sc = -d + tie + dInfo.penalty
									else
										local localBonus = (d <= 120 and 360 or (d <= 220 and 160 or 0)) + (pv.Y >= 50 and 90 or 0)
										if prio == "Nearest Node" then
											sc = -d + dInfo.penalty + (pv.Y >= 50 and 60 or 0)
										elseif prio == "Best Mining XP" then
											local gain = (spec and spec.gain) or (kind and tonumber(kind.gain)) or 1
											local hits = math.max((spec and spec.hits) or (kind and tonumber(kind.hits)) or 4, 1)
											local valBonus = spec and (spec.tier * 30) or 0
											sc = (gain / hits) * 420 + valBonus - d * 0.9 + localBonus + dInfo.penalty
										else -- "High-Value Ores"
											local tier = spec and spec.tier or 2
											sc = (tier * 110) - d + localBonus + dInfo.penalty
										end
									end
									if sc > bestScore then
										bestScore = sc
										best = node
										bestSpec = spec
										bestReach = tonumber(node:GetAttribute("Reach")) or (kind and tonumber(kind.reach)) or 7
									end
								end
							end
						end
					end
				end
			end
			return best, bestReach, bestSpec
		end

		local node, reach, spec = scanPass(false)
		if node then
			GS.training = false
			return node, reach, spec, nil, skippedUnsafe
		end
		if allowTrain and needHigherMining and myMining < needHigherMining then
			local tNode, tReach, tSpec = scanPass(true)
			if tNode then
				GS.training = true
				return tNode, tReach, tSpec, needHigherMining, skippedUnsafe
			end
		end
		GS.training = false
		return nil, 7, nil, needHigherMining, skippedUnsafe
	end

	local function computeRockStandCFrame(node, reach, hrpPos, angleOffsetOpt)
		local pv = node:GetPivot().Position
		local bbCF, bbSize = node:GetBoundingBox()
		local dir = Vector3.new(hrpPos.X - pv.X, 0, hrpPos.Z - pv.Z)
		local baseAng = (dir.Magnitude > 0.1) and math.atan2(dir.Z, dir.X) or 0
		local sh = type(ClientCtx.getStandHeight) == "function" and ClientCtx.getStandHeight(getChar()) or 2.8

		local parts = {}
		for _, d in ipairs(node:GetDescendants()) do
			if d:IsA("BasePart") then parts[#parts + 1] = d end
		end
		local baseStandOff = math.clamp(math.min(bbSize.X, bbSize.Z) * 0.5 + 2.8, 2.5, math.max(3.0, reach - 1.1))
		local angles = angleOffsetOpt and { angleOffsetOpt } or { 0, 0.85, -0.85, 1.7, -1.7, 3.14 }

		local bestCF, bestScore = nil, -math.huge
		for idx, off in ipairs(angles) do
			local ang = baseAng + off
			local unit = Vector3.new(math.cos(ang), 0, math.sin(ang))
			local standOff = baseStandOff
			if #parts > 0 then
				local rp = RaycastParams.new()
				rp.FilterType = Enum.RaycastFilterType.Include
				rp.FilterDescendantsInstances = parts
				local probeDist = math.max(16, reach + 6)
				local res = Workspace:Raycast(pv + Vector3.new(0, 1.7, 0) + unit * probeDist, -unit * probeDist, rp)
				if res then
					local surfR = Vector2.new(res.Position.X - pv.X, res.Position.Z - pv.Z).Magnitude
					standOff = math.clamp(surfR + 2.7, 2.4, math.max(3.0, reach - 0.9))
				end
			end
			local sx, sz = pv.X + unit.X * standOff, pv.Z + unit.Z * standOff
			local gy = type(ClientCtx.findGroundY) == "function" and ClientCtx.findGroundY(sx, sz, math.max(hrpPos.Y, bbCF.Position.Y) + 5) or nil
			local sy = gy and (gy + sh) or (pv.Y + sh)
			local yGap = math.abs(sy - (pv.Y + sh))
			local sc = -yGap * 12 - (idx - 1) * 4 - (gy and 0 or 50)
			if sc > bestScore then
				bestScore = sc
				bestCF = CFrame.lookAt(Vector3.new(sx, sy, sz), Vector3.new(pv.X, sy, pv.Z))
			end
			if gy and yGap <= 3.0 and idx == 1 then
				break
			end
		end
		return bestCF or CFrame.lookAt(Vector3.new(pv.X + math.cos(baseAng) * baseStandOff, pv.Y + sh, pv.Z + math.sin(baseAng) * baseStandOff), pv)
	end

	local function buildOrePatrolSpots(targetHigherLv)
		if S.gather.patrolSpots == false or type(ClientCtx.getQuestPlaceSpots) ~= "function" then
			return {}
		end
		local list = {}
		local wantedAttrs = {}
		local sel = S.gather.selectedOres
		local myMining = tonumber(LocalPlayer:GetAttribute("MiningSkill")) or 0
		if sel["Silver Ore"] and (myMining >= 90 or targetHigherLv == nil) then
			wantedAttrs[#wantedAttrs + 1] = "collect_SilverOre"
		end
		if sel["Thunderstone"] and (myMining >= 70 or targetHigherLv == nil) then
			wantedAttrs[#wantedAttrs + 1] = "collect_Thunderstone"
		end
		if sel["Red Iron Ore"] and (myMining >= 45 or targetHigherLv == nil) then
			wantedAttrs[#wantedAttrs + 1] = "collect_RedIronOre"
		end
		if sel["Iron Ore"] or GS.training then
			wantedAttrs[#wantedAttrs + 1] = "collect_IronOre"
		end
		if sel["Coal Seam"] or GS.training then
			wantedAttrs[#wantedAttrs + 1] = "collect_Coal"
		end
		if sel["Crystal Vein"] or sel["Mist Crystal"] then
			wantedAttrs[#wantedAttrs + 1] = "collect_LesserCrystalFragment"
		end
		if #wantedAttrs == 0 or (#list == 0 and targetHigherLv) then
			wantedAttrs = { "collect_Coal", "collect_IronOre", "collect_RedIronOre" }
		end
		for _, attrKey in ipairs(wantedAttrs) do
			local spots = ClientCtx.getQuestPlaceSpots(attrKey)
			if type(spots) == "table" then
				for _, sp in ipairs(spots) do
					if type(sp) == "table" and tonumber(sp[1]) and tonumber(sp[2]) and tonumber(sp[3]) then
						list[#list + 1] = Vector3.new(tonumber(sp[1]), tonumber(sp[2]) + 3, tonumber(sp[3]))
					end
				end
			end
		end
		-- Fallback: floor-verified safe ore patrol spots if QuestPlaces returned no ore keys
		if #list == 0 then
			local fl = type(ClientCtx.getCurrentFloor) == "function" and ClientCtx.getCurrentFloor() or 1
			if fl == 2 then
				list[1] = Vector3.new(1059, 64, 637)
			elseif fl == 3 then
				-- Verified live MistCrystalVein clusters on Floor 3 (place=95274786237968, v2502)
				list = {
					Vector3.new(-732, 2, -730),
					Vector3.new(-1025, 2, -803),
					Vector3.new(-616, 2, -332),
				}
			end
		end
		return list
	end

	local function getNextOrePatrolSpot(targetHigherLv)
		local spots = buildOrePatrolSpots(targetHigherLv)
		if #spots == 0 then return nil end
		local now = os.clock()
		local hrp = getHRP()
		local avoidDanger = (S.gather.avoidDanger ~= false)
		local snapMobs, snapZones = buildThreatSnapshot()
		local bestScore, bestPos = math.huge, nil
		for _, pos in ipairs(spots) do
			local key = ("%d_%d"):format(math.round(pos.X / 15), math.round(pos.Z / 15))
			local lastV = patrolVisitedAt[key] or 0
			if (now - lastV) > 45 then
				local dInfo = assessPosDanger(pos, snapMobs, snapZones)
				if (not avoidDanger) or (not dInfo.unsafe) then
					local d = hrp and (pos - hrp.Position).Magnitude or 0
					local sc = d - dInfo.penalty * 0.5
					if d > 40 and sc < bestScore then
						bestScore = sc
						bestPos = pos
					end
				end
			end
		end
		if not bestPos then
			for _ = 1, #spots do
				lastPatrolIdx = (lastPatrolIdx % #spots) + 1
				local cand = spots[lastPatrolIdx]
				if not avoidDanger or not assessPosDanger(cand, snapMobs, snapZones).unsafe then
					bestPos = cand
					break
				end
			end
		end
		if bestPos then
			local key = ("%d_%d"):format(math.round(bestPos.X / 15), math.round(bestPos.Z / 15))
			patrolVisitedAt[key] = now
		end
		return bestPos
	end

	-- ========================================================================
	-- BAZAAR MATERIAL MARKET HELPERS (ORES & WOOD — SHARED PATH)
	-- ========================================================================
	local function getBagMaterialSummary(whitelist, cfg)
		local inv = LS.ps("InventoryState")
		local mp = ClientCtx.MarketPrices and ClientCtx.MarketPrices.items or {}
		local undercut = math.max(0, math.floor(tonumber(cfg and cfg.bazaarUndercut) or 1))
		local sellWhitelist = (cfg and cfg.bazaarItems) or {}
		local counts = {}
		local sellCounts = {}
		local sellEstCol = 0
		if inv and type(inv.items) == "table" and type(whitelist) == "table" then
			for _, it in ipairs(inv.items) do
				if type(it) == "table" and whitelist[it.id] then
					local q = tonumber(it.count) or 1
					counts[it.id] = (counts[it.id] or 0) + q
					if sellWhitelist[it.id] == true and not it.locked and it.mark == nil then
						sellCounts[it.id] = (sellCounts[it.id] or 0) + q
						local mLow = mp[it.id] and tonumber(mp[it.id].lowest)
						if mLow and mLow > 0 then
							local estEach = math.max(1, mLow - undercut)
							sellEstCol = sellEstCol + (estEach * q)
						end
					end
				end
			end
		end
		return counts, sellEstCol, sellCounts
	end

	local function getBagOreSummary()
		return getBagMaterialSummary(ClientCtx.BAZAAR_ORE_WHITELIST, S.gather)
	end
	ClientCtx.getBagOreSummary = getBagOreSummary

	local function getBagWoodSummary()
		return getBagMaterialSummary(ClientCtx.BAZAAR_WOOD_WHITELIST, S.chop)
	end
	ClientCtx.getBagWoodSummary = getBagWoodSummary

	local function isBazaarBrokerNPC(_, nDef)
		if type(nDef) ~= "table" then return false end
		if type(nDef.title) == "string" and nDef.title:lower():find("bazaar", 1, true) then
			return true
		end
		if type(nDef.nodes) == "table" and type(nDef.nodes.Start) == "table" and type(nDef.nodes.Start.responses) == "table" then
			for _, r in ipairs(nDef.nodes.Start.responses) do
				if type(r) == "table" and r.action == "OpenBazaar" then return true end
			end
		end
		return false
	end

	local function findBazaarBoardPos()
		if type(ClientCtx.findNearestFloorNPC) == "function" then
			local npcId, npcCF = ClientCtx.findNearestFloorNPC(isBazaarBrokerNPC)
			if npcId and npcCF then
				return npcId, npcCF
			end
		end
		for _, s in ipairs(CollectionService:GetTagged("ShopSign")) do
			for _, d in ipairs(s:GetDescendants()) do
				if d:IsA("TextLabel") and tostring(d.Text):lower():find("bazaar", 1, true) then
					local mod = s:FindFirstAncestorWhichIsA("Model")
					if mod then return nil, mod:GetPivot() end
				end
			end
		end
		return nil, nil
	end

	local function glideToBazaar(abortFn)
		local hrp = getHRP()
		local npcId, bCF = findBazaarBoardPos()
		if not (bCF and hrp) then return false end
		if flatDist(hrp.Position, bCF.Position) <= 18 then return true end
		if npcId and type(ClientCtx.glideToNPC) == "function" then
			return ClientCtx.glideToNPC(npcId, abortFn)
		end
		moveToCFrame(bCF + Vector3.new(0, 2, 4), nil, abortFn)
		hrp = getHRP()
		return hrp ~= nil and flatDist(hrp.Position, bCF.Position) <= 22
	end

	local refreshRevision = 0
	local function refreshBazaarPrices(allowTravel)
		refreshRevision = refreshRevision + 1
		local revision = refreshRevision
		local bs = ClientCtx.BazaarState
		bs.slotsFresh = false
		local rem = LS.getRemotes()
		local baz = rem and rem.BazaarRequest
		if not baz then return false, "No BazaarRequest remote" end
		local hrp = getHRP()
		local _, bCF = findBazaarBoardPos()
		if allowTravel and bCF and hrp and flatDist(hrp.Position, bCF.Position) > 20 then
			if not glideToBazaar(function() return not isAliveEpoch() or isGuardPaused() end) then
				return false, "Could not reach Bazaar"
			end
		end
		local mp = ClientCtx.MarketPrices
		local okB, bRes = pcall(baz.InvokeServer, baz, "Browse", mp.version or 0)
		if revision ~= refreshRevision then return false, "Refresh superseded" end
		if not (okB and type(bRes) == "table" and bRes.ok and (bRes.same or type(bRes.groups) == "table")) then
			local msg = (type(bRes) == "table" and bRes.message) or "Stand near Bazaar Broker (<=24m)"
			ClientCtx.BazaarState.status = msg
			return false, msg
		end
		if not bRes.same and type(bRes.groups) == "table" then
			mp.version = tonumber(bRes.version) or mp.version
			table.clear(mp.items)
			for _, g in ipairs(bRes.groups) do
				if type(g) == "table" and type(g.i) == "string" then
					mp.items[g.i] = {
						lowest = tonumber(g.p) or 0,
						offers = tonumber(g.c) or 0,
						total  = tonumber(g.n) or 0,
					}
				end
			end
		end
		mp.updatedAt = os.clock()
		local okM, mRes = pcall(baz.InvokeServer, baz, "Mine")
		if revision ~= refreshRevision then return false, "Refresh superseded" end
		if not (okM and type(mRes) == "table" and mRes.ok and type(mRes.listings) == "table"
			and tonumber(mRes.max) and tonumber(mRes.max) > 0) then
			bs.status = "Listing slots unavailable"
			return false, bs.status
		end
		bs.activeListings, bs.maxListings = #mRes.listings, tonumber(mRes.max)
		bs.slotsFresh = true
		local stNow = tostring(ClientCtx.BazaarState.status or "")
		if stNow == "" or stNow == "Idle" or stNow == "Syncing" or stNow:find("Synced", 1, true) or stNow:find("Stand near", 1, true) then
			ClientCtx.BazaarState.status = "Ready"
		end
		return true
	end
	ClientCtx.refreshBazaarPrices = refreshBazaarPrices

	-- Passive background Bazaar price cache sync (Browse works globally; never moves character)
	task.spawn(function()
		task.wait(1.8)
		while isAliveEpoch() do
			pcall(refreshBazaarPrices, false)
			local w = 0
			while w < 90 and isAliveEpoch() do
				task.wait(2)
				w = w + 2
			end
		end
	end)

	local function getEligibleBazaarOreStacks(forceAll, whitelistOpt, cfgOpt)
		local inv = LS.ps("InventoryState")
		local idata = LS.shared("ItemData")
		local bazCfg = LS.shared("BazaarConfig")
		local itemsTbl = idata and type(idata.Items) == "table" and idata.Items or {}
		local whitelist = whitelistOpt or ClientCtx.BAZAAR_ORE_WHITELIST
		local cfg = cfgOpt or S.gather
		if not (inv and type(inv.items) == "table" and type(whitelist) == "table" and type(cfg) == "table") then return {} end

		local sellCfg = cfg.bazaarItems or {}
		local byItem = {}
		local eligible = {}
		for _, it in ipairs(inv.items) do
			if type(it) == "table" and type(it.id) == "string" and it.uid
				and whitelist[it.id]
				and sellCfg[it.id] == true
				and not it.locked and not it.favorite and not it.bound and not it.equipped and it.mark == nil then
				local def = itemsTbl[it.id]
				if type(def) == "table" and def.kind == "Material" and not def.memoryId and not def.slot then
					local q = tonumber(it.count)
					if q and q > 0 and q % 1 == 0 and (it.qty == nil or tonumber(it.qty) == q)
						and not def.bound and bazCfg and type(bazCfg.whyNot) == "function" then
						local ok, why = pcall(bazCfg.whyNot, def, false, nil, false, false)
						if ok and why == nil then
							byItem[it.id] = (byItem[it.id] or 0) + q
							eligible[#eligible + 1] = { id = it.id, uid = it.uid, def = def, count = q }
						end
					end
				end
			end
		end
		if forceAll then return eligible end
		local minStack = math.clamp(math.floor(tonumber(cfg.bazaarTriggerCnt) or 15), 10, 100)
		local hasReadyItem = false
		for _, totalCnt in pairs(byItem) do
			if totalCnt >= minStack then hasReadyItem = true; break end
		end
		if not hasReadyItem then return {} end
		local filtered = {}
		for _, e in ipairs(eligible) do
			if (byItem[e.id] or 0) >= minStack then
				filtered[#filtered + 1] = e
			end
		end
		return filtered
	end

	local function stillEligible(entry, fresh)
		for _, other in ipairs(fresh) do
			if entry.uid == other.uid and entry.id == other.id and entry.count == other.count then return true end
		end
		return false
	end

	local function listingQuote(price, qty, config)
		local floor = math.max(300, tonumber(config and config.MinListPrice) or 300)
		if price < floor or price > (tonumber(config and config.MaxPrice) or 9999999)
			or price % 1 ~= 0 or qty < 1 or qty % 1 ~= 0 then return nil end
		local gross = price * qty
		local fee = math.max(tonumber(config and config.FeeMin) or 25,
			math.ceil(gross * (tonumber(config and config.FeeShare) or 0.03)))
		return gross, fee
	end

	local function runBazaarMaterialSell(manual, whitelist, cfg, skillState, emptyMsg)
		if bazaarBusy then return false, "Bazaar task already active" end
		bazaarBusy = true
		local bs = ClientCtx.BazaarState
		local okRun, resA, resB = pcall(function()
			local stacks = getEligibleBazaarOreStacks(manual == true, whitelist, cfg)
			if #stacks == 0 then
				bs.status = manual and emptyMsg or "Idle"
				return false, bs.status
			end
			local rem = LS.getRemotes()
			local baz = rem and rem.BazaarRequest
			local bazCfg = LS.shared("BazaarConfig")
			if not baz then return false, "No BazaarRequest" end

			bs.status = "Gliding -> Bazaar"
			skillState.status = "Bazaar: Going to Broker"
			local abortFn = function()
				if not isAliveEpoch() or isGuardPaused() then return true end
				if (not manual) and (not cfg.enabled or not cfg.autoBazaarSell) then return true end
				return false
			end
			if not glideToBazaar(abortFn) then
				bs.status = "Bazaar Travel Failed"
				return false, bs.status
			end
			task.wait(0.2)

			local okSync, syncErr = refreshBazaarPrices(false)
			if not okSync then
				return false, syncErr
			end
			if bs.activeListings >= bs.maxListings then
				bs.status = ("Slots Full (%d/%d)"):format(bs.activeListings, bs.maxListings)
				bazaarFullCooldownUntil = os.clock() + 120
				notify("Bazaar", bs.status .. " — clear sold slots at Bazaar!", 4)
				return false, bs.status
			end

			local mp = ClientCtx.MarketPrices.items
			local undercut = math.max(0, math.floor(tonumber(cfg.bazaarUndercut) or 1))
			local minPriceCfg = math.max(0, math.floor(tonumber(cfg.bazaarMinFloor) or 0))
			local revision = refreshRevision
			local slotsLeft = bs.maxListings - bs.activeListings
			local listedStacks, listedQty, estTotal, fees = 0, 0, 0, 0
			local warning
			for _, entry in ipairs(stacks) do
				if slotsLeft <= 0 or abortFn() then break end
				if not bs.slotsFresh or revision ~= refreshRevision then break end
				if stillEligible(entry, getEligibleBazaarOreStacks(manual == true, whitelist, cfg)) then
					local id = entry.id
					local npcSell = tonumber(entry.def.sell) or 1
					local safeFloor = minPriceCfg > 0 and minPriceCfg or math.max(npcSell * 4, 25)
					local mLow = mp[id] and tonumber(mp[id].lowest)
					local unitPrice
					if mLow and mLow > 0 then
						unitPrice = math.max(safeFloor, mLow - undercut)
					else
						unitPrice = math.max(safeFloor, npcSell * 25)
					end
					unitPrice = math.floor(unitPrice)
					local gross, fee = listingQuote(unitPrice, entry.count, bazCfg)
					if not gross then
						warning = "Price outside listing limits; price unchanged"
						break
					end
					if abortFn() or not bs.slotsFresh or revision ~= refreshRevision then break end

					bs.status = ("Listing %dx %s @ %dc"):format(entry.count, tostring(entry.def.name or id), unitPrice)
					local okL, lRes = pcall(baz.InvokeServer, baz, "List", entry.uid, entry.count, unitPrice)
					if okL and type(lRes) == "table" and lRes.ok then
						listedStacks = listedStacks + 1
						listedQty = listedQty + entry.count
						estTotal, fees = estTotal + gross, fees + fee
						slotsLeft = slotsLeft - 1
						bs.activeListings = bs.activeListings + 1
						task.wait(0.28)
					else
						if not okL or type(lRes) ~= "table" or lRes.ok == nil then
							warning = "Listing unconfirmed; review manually"
							bazaarFullCooldownUntil = math.huge
							break
						end
						bs.status = (type(lRes) == "table" and lRes.message) or "List Failed"
						if tostring(bs.status):lower():find("max", 1, true) or tostring(bs.status):lower():find("full", 1, true) then
							bazaarFullCooldownUntil = os.clock() + 120
							break
						end
					end
				end
			end

			pcall(refreshBazaarPrices, false)
			bs.lastTripAt = os.clock()
			lastAutoBazaarAt = bs.lastTripAt
			lastChopBazaarAt = bs.lastTripAt
			if warning then bs.status = warning end
			if listedStacks > 0 then
				bs.lastTripCol = estTotal
				bs.totalListedCol = (bs.totalListedCol or 0) + estTotal
				bs.status = ("Listed %d stacks (%d items): gross %d, fee %d, net %d if sold"):format(
					listedStacks, listedQty, estTotal, fees, estTotal - fees)
				if warning then bs.status = bs.status .. " | " .. warning end
				notify("Bazaar Auto Sell", bs.status, 4.5)
				return true, bs.status
			end
			return false, bs.status
		end)
		bazaarBusy = false
		if not okRun then
			bs.status = "Error"
			return false, tostring(resA)
		end
		return resA, resB
	end

	local function runBazaarOreSell(manual)
		return runBazaarMaterialSell(manual, ClientCtx.BAZAAR_ORE_WHITELIST, S.gather, GS, "No checked ores in bag")
	end
	ClientCtx.runBazaarOreSell = runBazaarOreSell

	local function runBazaarWoodSell(manual)
		return runBazaarMaterialSell(manual, ClientCtx.BAZAAR_WOOD_WHITELIST, S.chop, CS, "No checked wood in bag")
	end
	ClientCtx.runBazaarWoodSell = runBazaarWoodSell

	-- ========================================================================
	-- AUTO FORGE / SMELT (ORES -> INGOTS & STEEL PICKAXE)
	-- ========================================================================
	local SMELT_ORDER = {
		"ForgeSteelPickaxe",
		"SmeltStormsteel",
		"SmeltSilver",
		"SmeltRedsteel",
		"SmeltSteel",
		"SmeltIronOre",
	}

	local function getForgeRecipePlan(mode, manual, ignoreThreshold)
		local inv = LS.ps("InventoryState")
		local lsd = LS.shared("LifeSkillData")
		if not (inv and type(inv.items) == "table" and lsd and type(lsd.recipesFor) == "function") then
			return nil, 0, "Modules unavailable"
		end
		local hasSteelPick = false
		local bagCnt = {}
		for _, it in ipairs(inv.items) do
			if type(it) == "table" and type(it.id) == "string" then
				if it.id == "SteelPickaxe" then hasSteelPick = true end
				if not it.locked then
					local q = math.max(1, tonumber(it.count) or 1)
					bagCnt[it.id] = (bagCnt[it.id] or 0) + q
				end
			end
		end
		if mode == "Craft Steel Pickaxe" and hasSteelPick then
			return nil, 0, "Steel Pickaxe already owned"
		end

		local okR, recs = pcall(lsd.recipesFor, "Smithing")
		if not (okR and type(recs) == "table") then return nil, 0, "No recipes" end
		local byId = {}
		for _, r in ipairs(recs) do
			if type(r) == "table" and type(r.id) == "string" then byId[r.id] = r end
		end

		local mySmith = tonumber(LocalPlayer:GetAttribute("SmithingSkill")) or 0
		local mp = ClientCtx.MarketPrices and ClientCtx.MarketPrices.items or {}
		local fuelCfg = type(lsd.Fuel) == "table" and lsd.Fuel or {}
		local perMake = tonumber(fuelCfg.perMake) or 5
		local maxFuelCap = tonumber(fuelCfg.max) or 100
		local maxBatch = math.max(1, math.min(math.floor(maxFuelCap / perMake), tonumber(lsd.MaxBatch) or 10))
		local forgeMinStack = math.clamp(math.floor(tonumber(S.gather.forgeTriggerCnt) or 15), 10, 100)
		local furnace = ReplicatedStorage:FindFirstChild("Furnace")
		local curFuel = (furnace and tonumber(furnace:GetAttribute("Fuel"))) or 0

		local candidates
		if mode == "Craft Steel Pickaxe" then
			candidates = { "ForgeSteelPickaxe", "SmeltSteel", "SmeltIronOre" }
		elseif manual or mode == "Smelt Ores -> Ingots" or mode == "Smelt Profitable Only" then
			candidates = { "SmeltStormsteel", "SmeltSilver", "SmeltRedsteel", "SmeltSteel", "SmeltIronOre" }
		else
			return nil, 0, "Off"
		end

		local shortageReason, profitDenyReason, lockOrLevelReason = nil, nil, nil
		for _, rId in ipairs(candidates) do
			local r = byId[rId]
			if r and type(r.inputs) == "table" then
				local reqProf = tonumber(r.proficiency) or 0
				if mySmith < reqProf then
					lockOrLevelReason = ("Need Smithing Lv.%d (%s)"):format(reqProf, tostring(r.item))
				else
					local knownOk = true
					if type(lsd.known) == "function" then
						local okK, kRes = pcall(lsd.known, r, inv.materials)
						if okK and kRes ~= true then knownOk = false end
					end
					if not knownOk then
						lockOrLevelReason = "Recipe not unlocked: " .. tostring(r.item)
					else
						local profitOk = true
						if mode == "Smelt Profitable Only" then
							local outP = mp[r.item] and tonumber(mp[r.item].lowest) or 0
							local inSum = 0
							local allPriced = (outP > 0)
							for _, inp in ipairs(r.inputs) do
								local ip = mp[inp.item] and tonumber(mp[inp.item].lowest) or 0
								if ip <= 0 then allPriced = false; break end
								inSum = inSum + ip * (tonumber(inp.count) or 1)
							end
							profitOk = allPriced and (outP > inSum)
							if not profitOk then profitDenyReason = "No profitable smelt vs raw ores" end
						end
						if profitOk then
							local maxQty = maxBatch
							if rId == "ForgeSteelPickaxe" then
								maxQty = 1
							elseif mode == "Craft Steel Pickaxe" and rId == "SmeltSteel" then
								maxQty = math.min(maxBatch, math.max(1, 3 - (bagCnt.SteelIngot or 0)))
							elseif mode == "Craft Steel Pickaxe" and rId == "SmeltIronOre" then
								local needSteel = math.max(0, 3 - (bagCnt.SteelIngot or 0))
								local needIronIngot = math.max(0, needSteel * 2 - (bagCnt.IronIngot or 0))
								maxQty = math.min(maxBatch, math.max(needIronIngot, 1))
								-- While Smithing < 35, batch-smelt full stack to level Smithing toward Lv.35 too
								if mySmith < 35 then maxQty = maxBatch end
							end

							local thresholdOk = true
							if (not manual) and (not ignoreThreshold) and rId ~= "ForgeSteelPickaxe" then
								local bypassForReadyPick = (mode == "Craft Steel Pickaxe" and mySmith >= 35)
								if not bypassForReadyPick then
									local pInp = r.inputs[1]
									local pHave = pInp and (bagCnt[pInp.item] or 0) or 0
									if pInp and pHave < forgeMinStack then
										thresholdOk = false
										shortageReason = ("Waiting %d/%d %s for Forge"):format(pHave, forgeMinStack, tostring(pInp.item))
									end
								end
							end

							local coalReqPerCraft = 0
							local craftable = thresholdOk and maxQty or 0
							local firstMissStr = nil
							if thresholdOk then
								for _, inp in ipairs(r.inputs) do
									local req = math.max(1, tonumber(inp.count) or 1)
									local have = bagCnt[inp.item] or 0
									if inp.item == "Coal" then coalReqPerCraft = req end
									if have < req and not firstMissStr then
										firstMissStr = ("Need %dx %s for %s (have %d)"):format(req, tostring(inp.item), tostring(r.item), have)
									end
									craftable = math.min(craftable, math.floor(have / req))
								end
							end
							if craftable >= 1 then
								-- Ensure enough non-ingredient logs or leftover Coal exist to cover furnace fuel
								local spareCoal = math.max(0, (bagCnt.Coal or 0) - coalReqPerCraft * craftable)
								local logFuel = ((bagCnt.PineLog or 0) + (bagCnt.OakLog or 0) + (bagCnt.BirchLog or 0) + (bagCnt.AcaciaLog or 0)) * 5
								local totalFuelAvail = curFuel + logFuel + spareCoal * 10
								while craftable > 0 and totalFuelAvail < (craftable * perMake) do
									craftable = craftable - 1
									spareCoal = math.max(0, (bagCnt.Coal or 0) - coalReqPerCraft * craftable)
									totalFuelAvail = curFuel + logFuel + spareCoal * 10
								end
								if craftable >= 1 then
									return r, craftable, nil, coalReqPerCraft
								else
									shortageReason = "Need Fuel (Coal/Logs) for Furnace"
								end
							elseif firstMissStr then
								shortageReason = firstMissStr
							end
						end
					end
				end
			end
		end
		return nil, 0, shortageReason or profitDenyReason or lockOrLevelReason or "Need more ores/ingots"
	end
	ClientCtx.getForgeRecipePlan = getForgeRecipePlan

	local function runAutoSmelt(manual)
		if bazaarBusy then return false, "Busy with Bazaar" end
		local mode = tostring(S.gather.autoSmeltMode or "Off")
		if (not manual) and mode == "Off" then return false, "Off" end
		if manual and mode == "Off" then mode = "Smelt Ores -> Ingots" end

		local recipe, qty, errReason, coalReservedPer = getForgeRecipePlan(mode, manual, false)
		if not recipe or qty < 1 then
			return false, errReason or "Nothing to smelt"
		end

		local rem = LS.getRemotes()
		local lsr = rem and rem.LifeSkillRequest
		local lsd = LS.shared("LifeSkillData")
		local fdata = LS.shared("ForgeData")
		local inv = LS.ps("InventoryState")
		if not (lsr and lsd and inv) then return false, "Remotes unavailable" end

		local abortFn = function()
			if not isAliveEpoch() or isGuardPaused() then return true end
			if (not manual) and (not S.gather.enabled or tostring(S.gather.autoSmeltMode or "Off") == "Off") then return true end
			return false
		end

		GS.status = ("Forge: Going (%dx %s)"):format(qty, tostring(recipe.item))
		local forge, forgeCF = type(ClientCtx.findNearestForge) == "function" and ClientCtx.findNearestForge() or nil, nil
		if not (forge and forgeCF) and type(ClientCtx.findNearestFloorNPC) == "function" and type(ClientCtx.glideToNPC) == "function" then
			local smithNpcId = ClientCtx.findNearestFloorNPC(function(_, nDef) return nDef.smith == true end)
			if smithNpcId then
				ClientCtx.glideToNPC(smithNpcId, abortFn)
				task.wait(0.25)
				forge, forgeCF = ClientCtx.findNearestForge()
			end
		end
		if not (forge and forgeCF) then
			return false, "No Smithing Forge found"
		end

		local hrp = getHRP()
		if hrp and flatDist(forgeCF.Position, hrp.Position) > 10 then
			moveToCFrame(forgeCF + Vector3.new(0, 1.5, 4), nil, abortFn)
		end
		hrp = getHRP()
		if not hrp or flatDist(forgeCF.Position, hrp.Position) > 18 then
			return false, "Could not reach Forge"
		end

		ensureGatherMountReady("Mining")
		local ch = getChar()
		local shMod = LS.shared("Sheathe")
		if ch and rem.CombatRequest and shMod and type(shMod.isSheathed) == "function" then
			local okSh, isSh = pcall(shMod.isSheathed, ch)
			if okSh and isSh == false then
				pcall(rem.CombatRequest.FireServer, rem.CombatRequest, "Sheathe", true)
				task.wait(0.25)
			end
		end

		local function countItem(id)
			local c = 0
			for _, it in ipairs(inv.items or {}) do
				if type(it) == "table" and it.id == id then c = c + (tonumber(it.count) or 1) end
			end
			return c
		end

		local furnace = ReplicatedStorage:FindFirstChild("Furnace")
		local fuelCfg = type(lsd.Fuel) == "table" and lsd.Fuel or {}
		local perMake = tonumber(fuelCfg.perMake) or 5
		local fuelItems = type(fuelCfg.items) == "table" and fuelCfg.items or { Coal = 10, PineLog = 5, OakLog = 5, BirchLog = 5, AcaciaLog = 5 }
		local logFirstOrder = { "PineLog", "OakLog", "BirchLog", "AcaciaLog", "Coal" }
		local batchWaitSec = (fdata and tonumber(fdata.Length) or 6.5) + 0.35

		local totalGained, gainedOrder = {}, {}
		local lastCraftSentAt = 0

		for batch = 1, 12 do
			if abortFn() then break end
			if batch > 1 then
				while (os.clock() - lastCraftSentAt) < batchWaitSec and isAliveEpoch() and not abortFn() do
					task.wait(0.2)
				end
				if abortFn() then break end
				recipe, qty, errReason, coalReservedPer = getForgeRecipePlan(mode, manual, true)
				if not recipe or qty < 1 then break end
			end

			-- Refuel Furnace cleanly without burning Coal reserved as recipe ingredient
			local needFuel = qty * perMake
			local curFuel = (furnace and tonumber(furnace:GetAttribute("Fuel"))) or 0
			if curFuel < needFuel then
				local invCounts = {}
				for _, it in ipairs(inv.items or {}) do
					if type(it) == "table" and type(it.id) == "string" and not it.locked then
						invCounts[it.id] = (invCounts[it.id] or 0) + (tonumber(it.count) or 1)
					end
				end
				local sentFuel = false
				for _, fId in ipairs(logFirstOrder) do
					curFuel = (furnace and tonumber(furnace:GetAttribute("Fuel"))) or curFuel
					if curFuel >= needFuel then break end
					local avail = invCounts[fId] or 0
					if fId == "Coal" then
						avail = math.max(0, avail - (coalReservedPer or 0) * qty)
					end
					local val = tonumber(fuelItems[fId]) or 5
					if avail > 0 and val > 0 then
						local cnt = math.min(avail, math.ceil((needFuel - curFuel) / val))
						if cnt > 0 then
							pcall(lsr.FireServer, lsr, "AddFuel", fId, cnt)
							curFuel = curFuel + cnt * val
							sentFuel = true
							task.wait(0.25)
						end
					end
				end
				if sentFuel and furnace then
					local fDl = os.clock() + 1.5
					while os.clock() < fDl and ((tonumber(furnace:GetAttribute("Fuel")) or 0) < needFuel) and isAliveEpoch() do
						task.wait(0.12)
					end
				end
			end

			hrp = getHRP()
			local barCF = nil
			if fdata and type(fdata.barFor) == "function" and hrp then
				local okB, b = pcall(fdata.barFor, forge, hrp.Position)
				if okB then barCF = b end
			end

			local beforeCnt = countItem(recipe.item)
			GS.status = ("Forging %dx %s"):format(qty, tostring(recipe.item))
			lastCraftSentAt = os.clock()
			pcall(lsr.FireServer, lsr, "Craft", recipe.id, qty, barCF)
			local dl = os.clock() + 9.0
			while os.clock() < dl and isAliveEpoch() and not abortFn() do
				if countItem(recipe.item) > beforeCnt then break end
				task.wait(0.25)
			end
			local gained = countItem(recipe.item) - beforeCnt
			if gained <= 0 then break end
			if not totalGained[recipe.item] then gainedOrder[#gainedOrder + 1] = recipe.item end
			totalGained[recipe.item] = (totalGained[recipe.item] or 0) + gained
		end

		lastAutoSmeltAt = os.clock()
		if #gainedOrder > 0 then
			local parts = {}
			for _, id in ipairs(gainedOrder) do
				parts[#parts + 1] = ("%dx %s"):format(totalGained[id], tostring(id))
			end
			local msg = "Forged " .. table.concat(parts, ", ") .. "!"
			GS.status = msg
			notify("Auto Forge", msg, 3.5)
			return true, msg
		end
		return false, "Forge did not complete in time"
	end
	ClientCtx.runAutoSmelt = runAutoSmelt

	local function glideToNearestOre()
		local prevMode = S.gather.mineMode
		if prevMode == "All Gathering" then S.gather.mineMode = "Smart Ores (Auto Train)" end
		local node, reach, spec = pickBestGatherNode()
		S.gather.mineMode = prevMode
		local hrp = getHRP()
		if not hrp then return false, "Character not alive" end
		if node then
			local lbl = (spec and spec.label) or tostring(node:GetAttribute("Node") or node.Name)
			local dist = (node:GetPivot().Position - hrp.Position).Magnitude
			local cf = computeRockStandCFrame(node, reach, hrp.Position)
			task.spawn(function()
				moveToCFrame(cf, nil, function()
					return (not isAliveEpoch()) or isGuardPaused() or (not node.Parent) or (node:GetAttribute("Depleted") == true)
				end)
			end)
			return true, ("Gliding -> %s (%dm)"):format(lbl, math.floor(dist))
		end
		local spot = getNextOrePatrolSpot(nil)
		if spot then
			local d = (spot - hrp.Position).Magnitude
			task.spawn(function()
				moveToCFrame(CFrame.new(spot), nil, function()
					if (not isAliveEpoch()) or isGuardPaused() then return true end
					local n2 = pickBestGatherNode()
					return n2 ~= nil
				end)
			end)
			return true, ("Patrolling -> Ore Spot (%dm)"):format(math.floor(d))
		end
		return false, "No ore veins or spots found on this floor"
	end
	ClientCtx.glideToNearestOre = glideToNearestOre

	local function matchesWaterFilter(inst, filterMode)
		if not inst or not inst:IsA("BasePart") then return false end
		local m = tostring(filterMode or "Any")
		if m == "Any" then return true end
		local tag = tostring(inst:GetAttribute("Water") or inst:GetAttribute("Kind") or inst.Name):lower()
		if m == "Lake / Pond" then
			return tag:find("lake", 1, true) ~= nil or tag:find("pond", 1, true) ~= nil
		elseif m == "River / Stream" then
			return tag:find("river", 1, true) ~= nil or tag:find("stream", 1, true) ~= nil
		end
		return true
	end

	local function clampPointOnWater(inst, refPos)
		local lpos = inst.CFrame:PointToObjectSpace(refPos)
		local hs = inst.Size * 0.5
		local px = math.min(0.5, hs.X * 0.4)
		local pz = math.min(0.5, hs.Z * 0.4)
		local cx = math.clamp(lpos.X, -hs.X + px, hs.X - px)
		local cz = math.clamp(lpos.Z, -hs.Z + pz, hs.Z - pz)
		return inst.CFrame:PointToWorldSpace(Vector3.new(cx, hs.Y, cz))
	end

	local function findWaterCastInRange(originPos, filterMode)
		if not originPos then return nil, nil end
		local bestPt, bestPart, bestScore = nil, nil, math.huge
		for _, inst in ipairs(CollectionService:GetTagged("Water")) do
			if inst.Parent and matchesWaterFilter(inst, filterMode) then
				local pt = clampPointOnWater(inst, originPos)
				local d = (pt - originPos).Magnitude
				if d >= 7.0 and d <= 25.5 then
					local sc = math.abs(d - 14.5)
					if sc < bestScore then
						bestScore = sc
						bestPt = pt
						bestPart = inst
					end
				end
			end
		end
		return bestPt, bestPart
	end

	local function findNearestShoreSpot(originPos, filterMode)
		if not originPos then return nil, nil end
		local bestWater, bestPt, bestD = nil, nil, math.huge
		for _, inst in ipairs(CollectionService:GetTagged("Water")) do
			if inst.Parent and matchesWaterFilter(inst, filterMode) then
				local pt = clampPointOnWater(inst, originPos)
				local d = (pt - originPos).Magnitude
				if d < bestD then
					bestD = d
					bestPt = pt
					bestWater = inst
				end
			end
		end
		if not bestPt then return nil, nil end

		local baseAng = math.atan2(originPos.Z - bestPt.Z, originPos.X - bestPt.X)
		local waterY = bestPt.Y
		local findGy = ClientCtx.findGroundY
		local standH = ClientCtx.getStandHeight and ClientCtx.getStandHeight() or 2.8
		for _, dist in ipairs({ 12, 16, 9, 20 }) do
			for _, off in ipairs({ 0, 0.5, -0.5, 1.05, -1.05, 1.6, -1.6, 2.2, -2.2, 3.14 }) do
				local ang = baseAng + off
				local sx = bestPt.X + math.cos(ang) * dist
				local sz = bestPt.Z + math.sin(ang) * dist
				local gy = findGy and findGy(sx, sz, waterY + 14, true) or nil
				if gy and gy > (waterY + 1.2) and gy <= (waterY + 18) then
					return Vector3.new(sx, gy + standH, sz), bestPt
				end
			end
		end
		return Vector3.new(bestPt.X + math.cos(baseAng) * 12, bestPt.Y + 4, bestPt.Z + math.sin(baseAng) * 12), bestPt
	end
	ClientCtx.findNearestShoreSpot = findNearestShoreSpot

	local rodIds = {
		FishingRod = true, OakRod = true, SteelReelRod = true, MistwoodRod = true,
		OxhornRod = true, MoonwakeRod = true, WorldboughRod = true,
	}

	-- Only explicit absence can authorize buying. Resolve the held rod before any other one.
	local function findRodUidInInv()
		local inv = LS.ps("InventoryState")
		if not (inv and type(inv.items) == "table" and next(inv.items)) then return nil, "loading" end
		local ch = getChar()
		local held = ch and ch:GetAttribute("HeldItem")
		local heldUid = ch and ch:GetAttribute("HeldUid")
		local first
		for _, it in pairs(inv.items) do
			if type(it) ~= "table" or type(it.id) ~= "string" or it.id == "" or not it.uid then
				return nil, "unknown"
			end
			if rodIds[it.id] then
				if it.uid == heldUid or (not heldUid and it.id == held) then return it.uid, "held" end
				first = first or it.uid
			elseif it.id:match("Rod$") then
				return nil, "unknown"
			end
		end
		if first then return first, "owned" end
		if not ch or rodIds[held] then return nil, "unknown" end
		return nil, "none"
	end

	function countFishInv(itemId)
		local inv = LS.ps("InventoryState")
		local total = 0
		if type(inv) == "table" and type(inv.items) == "table" then
			for _, it in ipairs(inv.items) do
				if type(it) == "table" and it.id == itemId then
					total = total + (tonumber(it.count) or 1)
				end
			end
		end
		return total
	end

	local savedFishShoreCF = nil
	local fishLastCookCheckAt = 0
	local fishLastJoeCheckAt = 0
	local tryTurnInFreshBait

	local function findNearestCookStationPos(myPos)
		local bestPos, bestD = nil, math.huge
		for _, inst in ipairs(CollectionService:GetTagged("CraftStation")) do
			if inst:GetAttribute("Skill") == "Cooking" and inst:IsA("PVInstance") then
				local p = inst:GetPivot().Position
				local d = (p - myPos).Magnitude
				if d < bestD then bestPos, bestD = p, d end
			end
		end
		if bestPos then return bestPos end
		local lsd = LS.shared("LifeSkillData")
		if type(lsd) == "table" and type(lsd.Stations) == "table" then
			for _, st in ipairs(lsd.Stations) do
				if type(st) == "table" and st.skill == "Cooking" then
					local p = typeof(st.position) == "Vector3" and st.position or nil
					if p then
						local d = (p - myPos).Magnitude
						if d < bestD then bestPos, bestD = p, d end
					end
				end
			end
		end
		if bestPos then return bestPos end
		local vs = LS.ps("VillagerState")
		local cp = type(vs) == "table" and type(vs.positions) == "table" and vs.positions.Cook or nil
		if typeof(cp) == "Vector3" then return cp end
		return nil
	end

	-- Auto Cook Fish:
	-- * While CookingSkill < 40: when >= 12 cookable fish batches sit in bag, visit nearest Campfire (e.g. Lake Campfire 447,-1,-575)
	--   and batch-cook up to 10 at a time until Cooking 40 is reached!
	-- * Once CookingSkill >= 40: when GrilledCarp == 0 and BlueCarp >= 1 (or BlueCarp >= 5), batch-cook BlueCarp -> GrilledCarp (+8 FishingLuck)!
	local function tryAutoCookFish()
		if not S.fish.autoCookFish or FS.cookUnconfirmed then return false end
		local now = os.clock()
		if (now - fishLastCookCheckAt) < 4.0 then return false end
		fishLastCookCheckAt = now

		local cookProf = tonumber(LocalPlayer:GetAttribute("CookingSkill")) or 0
		local troutCnt = countFishInv("RiverTrout")
		local perchCnt = countFishInv("LakePerch")
		local minnowBatches = math.floor(countFishInv("SilverfinMinnow") / 2)
		local carpCnt = countFishInv("BlueCarp")
		local grilledCarpCnt = countFishInv("GrilledCarp")

		local wantCookLevel = (cookProf < 40) and (((cookProf >= 15 and troutCnt or 0) + perchCnt + minnowBatches) >= 12)
		local wantCookCarp  = (cookProf >= 40) and (carpCnt >= 1) and (grilledCarpCnt == 0 or carpCnt >= 5)
		if not wantCookLevel and not wantCookCarp then
			return false
		end

		local hrp = getHRP()
		local rem = LS.getRemotes()
		if not (hrp and rem and rem.LifeSkillRequest) then return false end

		local curShore = (FS.undergroundActive and fishUgShoreCF) or hrp.CFrame
		if curShore then savedFishShoreCF = curShore end

		local stationPos = findNearestCookStationPos(curShore and curShore.Position or hrp.Position)
		if not stationPos then return false end

		local abortFn = function() return (not S.fish.enabled) or isGuardPaused() end
		releaseUndergroundFish(true)
		FS.status = "Gliding -> Campfire (Cook)"
		moveToCFrame(CFrame.new(stationPos + Vector3.new(0, 1.5, 4)), nil, abortFn)
		if not S.fish.enabled or isGuardPaused() then return true end

		hrp = getHRP()
		if not hrp or (hrp.Position - stationPos).Magnitude > 22 then
			return true
		end

		-- Unhold rod & sheathe weapon before crafting
		local ch = getChar()
		if ch and ch:GetAttribute("HeldUid") and rem.InventoryRequest then
			pcall(rem.InventoryRequest.FireServer, rem.InventoryRequest, "Hold", nil)
			task.wait(0.2)
		end
		if ch and ch:GetAttribute("Sheathed") ~= true and rem.CombatRequest then
			pcall(rem.CombatRequest.FireServer, rem.CombatRequest, "Sheathe", true)
			task.wait(0.2)
		end

		local lsd = LS.shared("LifeSkillData")
		local maxBatch = (type(lsd) == "table" and tonumber(lsd.MaxBatch)) or 10

		local function cookBatch(recipeId, itemId, perMake, maxBatches)
			local batches = math.min(math.floor(countFishInv(itemId) / perMake), maxBatches or maxBatch, maxBatch)
			if batches < 1 then return false end
			if not S.fish.autoCookFish or not S.fish.enabled or isGuardPaused() then return false end
			local before = countFishInv(itemId)
			local outputBefore = countFishInv(recipeId)
			FS.status = ("Cooking %s x%d (Prof %d)"):format(recipeId, batches, tonumber(LocalPlayer:GetAttribute("CookingSkill")) or 0)
			local ok = pcall(rem.LifeSkillRequest.FireServer, rem.LifeSkillRequest, "Craft", recipeId, batches)
			local dl = os.clock() + 3.2
			while ok and os.clock() < dl and isAliveEpoch() and S.fish.enabled and S.fish.autoCookFish do
				if countFishInv(itemId) <= before - batches * perMake and countFishInv(recipeId) > outputBefore then
					task.wait(0.25)
					return true
				end
				task.wait(0.15)
			end
			-- No acknowledgement: don't let the next polling cycle submit another batch.
			FS.cookUnconfirmed = true
			notify("Cooking", "Batch unconfirmed. Check inventory before re-enabling cooking.", 5)
			return false
		end

		local safetyLoops = 0
		while isAliveEpoch() and S.fish.enabled and not isGuardPaused() and safetyLoops < 16 do
			safetyLoops = safetyLoops + 1
			cookProf = tonumber(LocalPlayer:GetAttribute("CookingSkill")) or 0
			if cookProf < 40 then
				if cookProf >= 15 and countFishInv("RiverTrout") >= 1 then
					if not cookBatch("HerbTrout", "RiverTrout", 1) then break end
				elseif countFishInv("LakePerch") >= 1 then
					if not cookBatch("GrilledPerch", "LakePerch", 1) then break end
				elseif countFishInv("SilverfinMinnow") >= 2 then
					if not cookBatch("GrilledMinnow", "SilverfinMinnow", 2) then break end
				else
					break
				end
			else
				if countFishInv("BlueCarp") >= 1 then
					if not cookBatch("GrilledCarp", "BlueCarp", 1) then break end
				else
					break
				end
			end
		end

		if FS.cookUnconfirmed then return true end

		-- FishermanJoe sits right next to the Lake Campfire (~14 studs away): cash in JoesSupper/FreshBait before returning!
		if S.fish.autoFreshBait and S.fish.enabled and not isGuardPaused() then
			tryTurnInFreshBait(true)
		end

		-- Return cleanly to our saved fishing shoreline spot!
		if savedFishShoreCF and S.fish.enabled and not isGuardPaused() then
			FS.status = "Returning -> Water"
			moveToCFrame(savedFishShoreCF, nil, abortFn)
			task.wait(0.2)
		end
		return true
	end

	-- Auto Turn-In FishermanJoe's zero-combat quest loop (Floor 1, next to Lake Campfire 446,-2,-589):
	-- 1) JoesSupper (3x LakePerch -> +100 XP, +24 Col, 2x HealingPotion, unlocks FreshBait)
	-- 2) FreshBait (repeatable, 5x SilverfinMinnow -> +50 XP, +16 Col) once Cooking >= 40 (or Auto Cook OFF)
	function tryTurnInFreshBait(alreadyAtCampfire)
		if not S.fish.autoFreshBait then return false end
		if ((type(ClientCtx.getCurrentFloor) == "function") and ClientCtx.getCurrentFloor() or (tonumber(LocalPlayer:GetAttribute("Floor")) or 1)) ~= 1 then return false end
		local now = os.clock()
		if (not alreadyAtCampfire) and (now - fishLastJoeCheckAt) < 5.0 then return false end
		fishLastJoeCheckAt = now

		local qs = LS.ps("QuestState")
		local qr = ClientCtx.QuestRunner
		local talkNpc = ClientCtx.talkToNPC
		if not (qs and type(qs.quests) == "table" and type(talkNpc) == "function") then return false end

		local supper = qs.quests.JoesSupper
		local bait = qs.quests.FreshBait
		local cookProf = tonumber(LocalPlayer:GetAttribute("CookingSkill")) or 0
		local perchCnt = countFishInv("LakePerch")
		local minnowCnt = countFishInv("SilverfinMinnow")

		local wantSupper = type(supper) == "table" and supper.state ~= "done" and supper.state ~= "locked"
			and (perchCnt >= 3 or supper.state == "ready")
		local cookReady = (not S.fish.autoCookFish) or (cookProf >= 40)
		local minnowThresh = alreadyAtCampfire and 5 or 15
		local canBaitNow = cookReady and type(supper) == "table" and supper.state == "done"
			and type(bait) == "table" and bait.state ~= "locked"
			and (minnowCnt >= minnowThresh or bait.state == "ready")

		if not wantSupper and not canBaitNow then
			return false
		end

		local hrp = getHRP()
		if not hrp then return false end
		if not alreadyAtCampfire then
			local curShore = (FS.undergroundActive and fishUgShoreCF) or hrp.CFrame
			if curShore then savedFishShoreCF = curShore end
			releaseUndergroundFish(true)
		end

		local abortFn = function() return (not S.fish.enabled) or isGuardPaused() end
		local prevDesired = qr and qr.desiredQuestId or nil

		local function talkJoeStep(questId, waitFn)
			if qr then qr.desiredQuestId = questId end
			local ok = talkNpc("FishermanJoe", abortFn)
			if not ok then return false end
			local dl = os.clock() + 2.4
			while os.clock() < dl and isAliveEpoch() and S.fish.enabled and not isGuardPaused() do
				if waitFn() then
					task.wait(0.18)
					return true
				end
				task.wait(0.12)
			end
			return waitFn()
		end

		-- Step 1: Unlock FreshBait via JoesSupper (3x LakePerch)
		supper = qs.quests.JoesSupper
		if type(supper) == "table" and supper.state ~= "done" and supper.state ~= "locked" and (countFishInv("LakePerch") >= 3 or supper.state == "ready") then
			if supper.state == "available" then
				FS.status = "Joe: Accept Supper for Joe"
				talkJoeStep("JoesSupper", function()
					local s = qs.quests.JoesSupper
					return type(s) == "table" and s.state ~= "available"
				end)
			end
			supper = qs.quests.JoesSupper
			if type(supper) == "table" and supper.state == "ready" then
				FS.status = "Joe: Turn-In Supper (+100 XP)"
				if talkJoeStep("JoesSupper", function()
					local s = qs.quests.JoesSupper
					return type(s) == "table" and s.state == "done"
				end) then
					FS.joeTurnIns = (FS.joeTurnIns or 0) + 1
				end
			end
		end

		-- Step 2: Batch repeatable FreshBait turn-ins (5x SilverfinMinnow -> +50 XP + 16 Col each)
		local turns = 0
		local stalls = 0
		while isAliveEpoch() and S.fish.enabled and not isGuardPaused() and turns < 12 and stalls < 2 do
			cookProf = tonumber(LocalPlayer:GetAttribute("CookingSkill")) or 0
			if S.fish.autoCookFish and cookProf < 40 then break end
			supper = qs.quests.JoesSupper
			bait = qs.quests.FreshBait
			if not (type(supper) == "table" and supper.state == "done" and type(bait) == "table" and bait.state ~= "locked") then
				break
			end
			if bait.state ~= "ready" and countFishInv("SilverfinMinnow") < 5 then
				break
			end

			local progressed = false
			if bait.state == "available" or bait.state == "hidden" or bait.state == "done" then
				FS.status = ("Joe: Accept Fresh Bait (%d Minnow)"):format(countFishInv("SilverfinMinnow"))
				if talkJoeStep("FreshBait", function()
					local b = qs.quests.FreshBait
					return type(b) == "table" and (b.state == "ready" or b.state == "active")
				end) then
					progressed = true
				end
			end

			bait = qs.quests.FreshBait
			if type(bait) == "table" and bait.state == "ready" then
				local prevComp = tonumber(bait.completions) or 0
				local prevMin = countFishInv("SilverfinMinnow")
				FS.status = ("Joe: Turn-In Fresh Bait (+50 XP, +16 Col)")
				if talkJoeStep("FreshBait", function()
					local b = qs.quests.FreshBait
					local curComp = type(b) == "table" and (tonumber(b.completions) or 0) or 0
					return curComp > prevComp or countFishInv("SilverfinMinnow") < prevMin or (type(b) == "table" and b.state ~= "ready")
				end) then
					turns = turns + 1
					FS.joeTurnIns = (FS.joeTurnIns or 0) + 1
					progressed = true
				end
			end

			if progressed then
				stalls = 0
			else
				stalls = stalls + 1
				task.wait(0.35)
			end
		end

		if qr then qr.desiredQuestId = prevDesired end

		if (not alreadyAtCampfire) and savedFishShoreCF and S.fish.enabled and not isGuardPaused() then
			FS.status = "Returning -> Water"
			moveToCFrame(savedFishShoreCF, nil, abortFn)
			task.wait(0.2)
		end
		return true
	end

	local function tryAutoBuyFishingRod()
		if S.fish.autoBuyRod ~= true or os.clock() < fishBuyCooldownUntil then return nil end
		local col = tonumber(LocalPlayer:GetAttribute("Col")) or 0
		if col < 150 then
			FS.status = "Rod requires 150 Col; no purchase"
			return nil
		end
		local rem = LS.getRemotes()
		if not (rem and rem.InventoryRequest) then return nil end
		FS.status = "Buying Fishing Rod"
		local nd = LS.shared("NPCData") or {}
		local vd = LS.shared("VillagerData") or {}
		local sd = LS.shared("ShopData") or {}
		local vs = LS.ps("VillagerState")
		local qp = game:GetService("ReplicatedStorage"):FindFirstChild("QuestPlaces")
		local curFloor = (type(ClientCtx.getCurrentFloor) == "function") and ClientCtx.getCurrentFloor() or (tonumber(LocalPlayer:GetAttribute("Floor")) or 1)
		local hrp = getHRP()
		local myPos = hrp and hrp.Position or Vector3.zero
		local bestNpc, bestShop, bestPos, bestD = nil, nil, nil, math.huge
		for townName, town in pairs(vd) do
			if type(town) == "table" and (tonumber(town.floor) or 1) == curFloor and type(town.villagers) == "table" then
				if not tostring(townName):lower():find("outlaw", 1, true) then
					for _, v in ipairs(town.villagers) do
						local nid = type(v) == "table" and v.id or nil
						local shId = nid and nd[nid] and nd[nid].shop
						local sh = shId and sd[shId]
						if type(sh) == "table" and type(sh.stock) == "table" then
							for _, ent in ipairs(sh.stock) do
								local iid = type(ent) == "table" and (ent.id or ent.itemId) or ent
								if iid == "FishingRod" then
									local p = (type(vs) == "table" and type(vs.positions) == "table" and vs.positions[nid])
										or (qp and qp:GetAttribute("npc_" .. tostring(nid)))
									if typeof(p) == "Vector3" then
										local d = (p - myPos).Magnitude
										if d < bestD then
											bestD, bestNpc, bestShop, bestPos = d, nid, shId, p
										end
									end
									break
								end
							end
						end
					end
				end
			end
		end
		if bestNpc and bestShop and bestPos then
			releaseUndergroundFish(true)
			moveToCFrame(CFrame.new(bestPos + Vector3.new(0, 2, 3)), nil, function()
				return (not S.fish.enabled) or isGuardPaused()
			end)
			task.wait(0.25)
			if not isAliveEpoch() or not S.fish.enabled or S.fish.autoBuyRod ~= true or isGuardPaused() then return nil end
			local existing, state = findRodUidInInv()
			if state ~= "none" then return existing end
			if (tonumber(LocalPlayer:GetAttribute("Col")) or 0) < 150 then return nil end
			fishBuyCooldownUntil = math.huge
			pcall(rem.InventoryRequest.FireServer, rem.InventoryRequest, "Buy", bestShop, "FishingRod")
			task.wait(0.8)
			local uid = findRodUidInInv()
			if uid then
				fishBuyCooldownUntil = 0
				notify("Auto Fish", "Rod found in inventory.", 3)
				return uid
			end
			FS.status = "Purchase unconfirmed; check bag"
			return nil
		end
		fishBuyCooldownUntil = os.clock() + 20
		return nil
	end

	local function ensureFishingRodHeld(rodUid)
		local ch = getChar()
		local rem = LS.getRemotes()
		if not (ch and rodUid and rem and rem.InventoryRequest) then return false end
		if rodIds[ch:GetAttribute("HeldItem")] == true then return true end
		if ch:GetAttribute("Sheathed") ~= true and rem.CombatRequest then
			pcall(rem.CombatRequest.FireServer, rem.CombatRequest, "Sheathe", true)
			task.wait(0.20)
		end
		pcall(rem.InventoryRequest.FireServer, rem.InventoryRequest, "Hold", rodUid)
		local dl = os.clock() + 1.5
		while os.clock() < dl and isAliveEpoch() do
			if rodIds[ch:GetAttribute("HeldItem")] == true then return true end
			task.wait(0.08)
		end
		return rodIds[ch:GetAttribute("HeldItem")] == true
	end

	local function tryEatFishingLuckFood()
		if not S.fish.autoEatLuckFood then return end
		local now = os.clock()
		if (now - fishLastEatAt) < 870 then return end
		local inv = LS.ps("InventoryState")
		local rem = LS.getRemotes()
		if not (inv and type(inv.items) == "table" and rem and rem.InventoryRequest) then return end
		for _, it in ipairs(inv.items) do
			if type(it) == "table" and it.id == "GrilledCarp" then
				fishLastEatAt = now
				pcall(rem.InventoryRequest.FireServer, rem.InventoryRequest, "Use", it.uid)
				notify("Auto Fish", "Ate Grilled Blue Carp (+8 Fishing Luck for 15m)!", 3)
				task.wait(0.4)
				return
			end
		end
	end

	spawnLoop("AutoGatherLoop", function()
		local allNodes = CollectionService:GetTagged("GatherNode")
		local readyCount, readyOreCount = 0, 0
		local oresTbl = ClientCtx.ORE_SPECS or {}
		for _, n in ipairs(allNodes) do
			if n:GetAttribute("Depleted") ~= true then
				readyCount = readyCount + 1
				if oresTbl[n:GetAttribute("Node")] then
					readyOreCount = readyOreCount + 1
				end
			end
		end
		GS.nodesCount = (tostring(S.gather.mineMode or "Smart Ores (Auto Train)") ~= "All Gathering") and readyOreCount or readyCount

		if not S.gather.enabled or isGuardPaused() or not isLocalAlive() then
			if not S.gather.enabled then
				GS.status = "Idle"
				GS.targetLabel = "-"
				circuitIdx = nil
			end
			task.wait(0.35)
			return
		end

		if bazaarBusy then
			task.wait(0.3)
			return
		end

		-- Real-time danger/aggro check: abort active node & evade if mob aggroes or YOU'RE IN DANGER triggers!
		local inDanger, dangerReason, threatPos = isPlayerUnderMobThreat()
		if inDanger then
			if activeGatherNode then
				nodeCooldownUntil[activeGatherNode] = os.clock() + 40
				activeGatherNode = nil
				activeGatherSince = 0
			elseif lastTriedGatherNode then
				nodeCooldownUntil[lastTriedGatherNode] = os.clock() + 40
			end
			GS.status = "Evading: " .. tostring(dangerReason or "Danger")
			local hrpD = getHRP()
			if hrpD then
				evadeMobDanger(hrpD.Position, threatPos)
			end
			task.wait(1.0)
			return
		end

		-- Watchdog: never stall forever if GatherStart / Gathered / GatherStop gets interrupted
		if activeGatherNode then
			local now = os.clock()
			local nodeInvalid = (not activeGatherNode.Parent) or (activeGatherNode:GetAttribute("Depleted") == true)
			local timedOut = (now - math.max(activeGatherSince, lastGatherBeatAt)) > 5.0
			if not (nodeInvalid or timedOut) then
				task.wait(0.2)
				return
			end
			if timedOut and activeGatherNode then
				nodeCooldownUntil[activeGatherNode] = now + 12
			end
			activeGatherNode = nil
			activeGatherSince = 0
		end

		-- Auto Forge / Smelt (Ingots or Steel Pickaxe) before Bazaar trip when materials allow
		if tostring(S.gather.autoSmeltMode or "Off") ~= "Off" and (os.clock() - lastAutoSmeltAt) >= 40 then
			local rPlan, qPlan = getForgeRecipePlan(S.gather.autoSmeltMode, false)
			if rPlan and qPlan >= 1 then
				runAutoSmelt(false)
				task.wait(0.3)
				return
			end
		end

		-- Auto-Sell at Bazaar when checked ore stack meets threshold
		if S.gather.autoBazaarSell and (os.clock() - lastAutoBazaarAt) >= 25 and os.clock() >= bazaarFullCooldownUntil then
			local readyStacks = getEligibleBazaarOreStacks(false)
			if #readyStacks > 0 then
				runBazaarOreSell(false)
				task.wait(0.35)
				return
			end
		end

		local node, nodeReach, spec, needHigherLv, skippedUnsafe
		local circuit, curFl = getActiveOreCircuit()
		if circuit then
			local hrpC = getHRP()
			if circuitFloor ~= curFl or circuitIdx == nil or circuitIdx < 1 or circuitIdx > #circuit then
				circuitFloor = curFl
				circuitIdx = pickNearestCircuitIdx(circuit, hrpC and hrpC.Position)
			end
			local wp = circuit[circuitIdx]
			-- First look for ready safe veins inside the active cluster waypoint
			node, nodeReach, spec, needHigherLv, skippedUnsafe = pickBestGatherNode(wp.pos, wp.radius)
			if not node then
				local distToWp = hrpC and flatDist(hrpC.Position, wp.pos) or 0
				if distToWp > 35 and S.gather.autoMoveToNode then
					-- Not yet at cluster center (veins may still be streaming in): glide directly to waypoint
					GS.status = ("Circuit [%d/%d] -> %s (%dm)"):format(circuitIdx, #circuit, wp.name, math.floor(distToWp))
					GS.targetLabel = wp.name
					moveToCFrame(CFrame.new(wp.pos), nil, function()
						if (not S.gather.enabled) or isGuardPaused() or not isLocalAlive() then return true end
						if S.gather.avoidDanger ~= false and isPlayerUnderMobThreat() then return true end
						local hNow = getHRP()
						if hNow and flatDist(hNow.Position, wp.pos) <= wp.radius then
							local streamed = pickBestGatherNode(wp.pos, wp.radius)
							if streamed ~= nil then return true end
						end
						return false
					end)
					task.wait(0.18)
					-- Re-scan once arrived so we mine immediately without skipping this cluster
					node, nodeReach, spec, needHigherLv, skippedUnsafe = pickBestGatherNode(wp.pos, wp.radius)
				end
				if not node then
					-- Cluster is clear: immediately advance to next hardcoded waypoint in the loop
					circuitIdx = (circuitIdx % #circuit) + 1
					local nextWp = circuit[circuitIdx]
					local hrpN = getHRP()
					local dNext = hrpN and math.floor(flatDist(hrpN.Position, nextWp.pos)) or 0
					GS.status = ("Circuit [%d/%d] -> %s (%dm)"):format(circuitIdx, #circuit, nextWp.name, dNext)
					GS.targetLabel = nextWp.name
					if S.gather.autoMoveToNode then
						moveToCFrame(CFrame.new(nextWp.pos), nil, function()
							if (not S.gather.enabled) or isGuardPaused() or not isLocalAlive() then return true end
							if S.gather.avoidDanger ~= false and isPlayerUnderMobThreat() then return true end
							local hNow = getHRP()
							if hNow and flatDist(hNow.Position, nextWp.pos) <= nextWp.radius then
								local streamed = pickBestGatherNode(nextWp.pos, nextWp.radius)
								if streamed ~= nil then return true end
							end
							return false
						end)
					end
					task.wait(0.2)
					return
				end
			end
		else
			node, nodeReach, spec, needHigherLv, skippedUnsafe = pickBestGatherNode()
			if not node then
				local spot = getNextOrePatrolSpot(needHigherLv)
				if spot and S.gather.autoMoveToNode then
					local hrpP = getHRP()
					local distSpot = hrpP and math.floor((spot - hrpP.Position).Magnitude) or 0
					GS.status = ("Patrol Safe Spot (%dm)"):format(distSpot)
					GS.targetLabel = "Streaming..."
					moveToCFrame(CFrame.new(spot), nil, function()
						if (not S.gather.enabled) or isGuardPaused() or not isLocalAlive() then return true end
						local thr = isPlayerUnderMobThreat()
						if thr then return true end
						local streamed = pickBestGatherNode()
						return streamed ~= nil
					end)
					task.wait(0.25)
					return
				end
				if (skippedUnsafe or 0) > 0 then
					GS.status = ("Only Dangerous Veins (%d Skipped)"):format(skippedUnsafe)
				else
					GS.status = needHigherLv and ("Need Mining Lv." .. tostring(needHigherLv)) or "No Safe Nodes"
				end
				GS.targetLabel = "-"
				task.wait(0.8)
				return
			end
		end

		local needSkill = (spec and "Mining") or tostring((resolveNodeKind(node) and resolveNodeKind(node).skill) or node:GetAttribute("Skill") or "Mining")
		if not ensureGatherTool(needSkill, function() return (not S.gather.enabled) or isGuardPaused() end) then
			task.wait(1.0)
			return
		end

		local ch = getChar()
		local hrp = getHRP(ch)
		local rem = LS.getRemotes()
		local lsr = rem and rem.LifeSkillRequest
		if not hrp or not lsr then task.wait(0.5); return end

		local pv = node:GetPivot().Position
		local approachCF = computeRockStandCFrame(node, nodeReach, hrp.Position)
		local xzDist = flatDist(pv, hrp.Position)
		local yDiff = math.abs(hrp.Position.Y - pv.Y)
		if (xzDist > (nodeReach - 0.5) or yDiff > 11) and S.gather.autoMoveToNode then
			local lbl = (spec and spec.label) or tostring(node:GetAttribute("Node") or node.Name)
			GS.targetLabel = lbl
			GS.status = GS.training and ("Train Lv -> " .. lbl) or ("Gliding -> " .. lbl)
			moveToCFrame(approachCF, nil, function()
				if (not S.gather.enabled) or isGuardPaused() or (not node.Parent) or (node:GetAttribute("Depleted") == true) then
					return true
				end
				if S.gather.avoidDanger ~= false and isPlayerUnderMobThreat() then
					nodeCooldownUntil[node] = os.clock() + 30
					return true
				end
				return false
			end)
		end

		if isPlayerUnderMobThreat() then
			return
		end

		hrp = getHRP()
		ch = getChar()
		-- Anti-stuck micro-nudge: if glide stopped just outside reach (e.g. clipped rock edge), try one alternate side
		if hrp and ch and S.gather.autoMoveToNode and node.Parent and node:GetAttribute("Depleted") ~= true
			and (flatDist(pv, hrp.Position) > (nodeReach + 0.5) or math.abs(hrp.Position.Y - pv.Y) > 13.5)
			and flatDist(pv, hrp.Position) <= (nodeReach + 12) then
			local altCF = computeRockStandCFrame(node, nodeReach, hrp.Position, 1.35)
			moveToCFrame(altCF, nil, function()
				return (not S.gather.enabled) or isGuardPaused() or (not node.Parent) or (node:GetAttribute("Depleted") == true)
			end)
			hrp = getHRP()
			ch = getChar()
		end
		if hrp and ch and flatDist(pv, hrp.Position) <= (nodeReach + 0.5) and math.abs(hrp.Position.Y - pv.Y) <= 13.5 then
			ensureGatherMountReady(needSkill)
			ch = getChar()
			hrp = getHRP(ch)
			if not (ch and hrp) then task.wait(0.2); return end
			if ClientCtx.setFlatFacing then
				ClientCtx.setFlatFacing(ch, pv)
			end
			if ch:GetAttribute("Sheathed") ~= true and rem.CombatRequest then
				pcall(rem.CombatRequest.FireServer, rem.CombatRequest, "Sheathe", true)
				task.wait(0.16)
			end
			if ch:GetAttribute("SpawnShield") == true and type(ClientCtx.clearSpawnShieldIfActive) == "function" then
				ClientCtx.clearSpawnShieldIfActive(ch, nil, function() return (not S.gather.enabled) or isPlayerUnderMobThreat() end)
			end
			local lbl = (spec and spec.label) or tostring(node:GetAttribute("Node") or node.Name)
			GS.targetLabel = lbl
			GS.status = "Mining " .. lbl
			lastTriedGatherNode = node
			pcall(lsr.FireServer, lsr, "Gather", node)
			local dl = os.clock() + 1.4
			while os.clock() < dl and isAliveEpoch() and S.gather.enabled do
				if activeGatherNode == node or (not node.Parent) or node:GetAttribute("Depleted") == true or os.clock() < (nodeCooldownUntil[node] or 0) or isPlayerUnderMobThreat() then
					break
				end
				task.wait(0.08)
			end
			if activeGatherNode ~= node and node:GetAttribute("Depleted") ~= true then
				nodeCooldownUntil[node] = os.clock() + 10
			end
		else
			nodeCooldownUntil[node] = os.clock() + 8
			task.wait(0.35)
		end
	end)

	-- ========================================================================
	-- AUTO CHOP / LUMBERING (ADAPTIVE TREE SELECTION & NEVER-STUCK PATROL)
	-- ========================================================================
	local function pickBestTreeNode()
		local hrp = getHRP()
		if not hrp then return nil end
		local now = os.clock()
		local maxR = tonumber(S.chop and S.chop.maxRange) or 800
		local woodSpecs = ClientCtx.WOOD_SPECS or {}
		local myLumber = tonumber(LocalPlayer:GetAttribute("LumberingSkill")) or 0
		local prio = tostring((S.chop and S.chop.priorityMode) or "High-Value Trees")
		local cMode = tostring((S.chop and S.chop.chopMode) or "Smart Trees (Auto Train)")
		local allowTrain = (cMode ~= "Target Trees Only")
		local avoidDanger = (not S.chop) or (S.chop.avoidDanger ~= false)
		local selTrees = (S.chop and S.chop.selectedTrees) or {}

		local allNodes = CollectionService:GetTagged("GatherNode")
		local snapMobs, snapZones = buildThreatSnapshot()
		lastSnapAt, cachedSnapMobs, cachedSnapZones = now, snapMobs, snapZones
		local needHigherLumber = nil
		local skippedUnsafe = 0

		local function scanPass(trainMode)
			local best, bestScore, bestReach, bestSpec = nil, -math.huge, 7.5, nil
			for _, node in ipairs(allNodes) do
				if node:IsA("Model") and node.Parent and node:GetAttribute("Depleted") ~= true
					and now >= (nodeCooldownUntil[node] or 0) then
					local nodeId = tostring(node:GetAttribute("Node") or "")
					if nodeId ~= "SpiritTree" then
						local kind = resolveNodeKind(node)
						local spec = woodSpecs[nodeId]
						local skill = (kind and kind.skill) or tostring(node:GetAttribute("Skill") or (spec and "Lumbering") or "")
						local hits = (spec and spec.hits) or (kind and tonumber(kind.hits)) or 4
						local gain = (spec and spec.gain) or (kind and tonumber(kind.gain)) or 2
						if skill == "Lumbering" and hits <= 50 and gain > 0 then
							local reqProf = (kind and tonumber(kind.proficiency)) or (spec and spec.reqProf) or 0
							local profOk = myLumber >= reqProf
							local typeOk = true
							if not trainMode and spec then
								typeOk = (selTrees[spec.key] == true)
								if typeOk and not profOk then
									if not needHigherLumber or reqProf < needHigherLumber then
										needHigherLumber = reqProf
									end
								end
							end
							if typeOk and profOk then
								local pv = node:GetPivot().Position
								local d = (pv - hrp.Position).Magnitude
								if d <= maxR then
									local dInfo = assessPosDanger(pv, snapMobs, snapZones)
									dangerEspCache[node] = { tag = dInfo.unsafe and (dInfo.reason or "DANGER") or nil, updatedAt = now }
									if avoidDanger and dInfo.unsafe then
										skippedUnsafe = skippedUnsafe + 1
									else
										local sc
										if prio == "Nearest Tree" then
											sc = -d + dInfo.penalty
										elseif prio == "Best Lumbering XP" then
											local valBonus = spec and (spec.tier * 35) or 0
											sc = (gain / math.max(hits, 1)) * 520 + valBonus - d * 0.9 + dInfo.penalty
										else -- "High-Value Trees"
											local tier = spec and spec.tier or 1
											sc = (tier * 280) - d + dInfo.penalty
										end
										if sc > bestScore then
											bestScore = sc
											best = node
											bestSpec = spec
											bestReach = tonumber(node:GetAttribute("Reach")) or (kind and tonumber(kind.reach)) or 8.5
										end
									end
								end
							end
						end
					end
				end
			end
			return best, bestReach, bestSpec
		end

		local node, reach, spec = scanPass(false)
		if node then
			CS.training = false
			return node, reach, spec, nil, skippedUnsafe
		end
		if allowTrain then
			local tNode, tReach, tSpec = scanPass(true)
			if tNode then
				CS.training = true
				return tNode, tReach, tSpec, needHigherLumber, skippedUnsafe
			end
		end
		CS.training = false
		return nil, 8.5, nil, needHigherLumber, skippedUnsafe
	end

	local function buildTreePatrolSpots()
		if (S.chop and S.chop.patrolSpots == false) or type(ClientCtx.getQuestPlaceSpots) ~= "function" then
			return {}
		end
		local list = {}
		local myLumber = tonumber(LocalPlayer:GetAttribute("LumberingSkill")) or 0
		local sel = (S.chop and S.chop.selectedTrees) or {}
		local cMode = tostring((S.chop and S.chop.chopMode) or "Smart Trees (Auto Train)")
		local allowAdapt = (cMode ~= "Target Trees Only")
		local wantedAttrs = {}
		if (sel["Ancient Branch"] and myLumber >= 100) then wantedAttrs[#wantedAttrs + 1] = "collect_AncientBark" end
		if ((sel["Elder Sapling"] or sel["Elder Stump"]) and myLumber >= 85) then wantedAttrs[#wantedAttrs + 1] = "collect_ElderBark" end
		if (sel["Acacia"] and myLumber >= 45) then wantedAttrs[#wantedAttrs + 1] = "collect_AcaciaLog" end
		if (sel["Birch"] and myLumber >= 35) then wantedAttrs[#wantedAttrs + 1] = "collect_BirchLog" end
		if (sel["Oak"] and myLumber >= 20) then wantedAttrs[#wantedAttrs + 1] = "collect_OakLog" end
		if sel["Pine"] or allowAdapt then wantedAttrs[#wantedAttrs + 1] = "collect_PineLog" end
		if allowAdapt and #wantedAttrs == 0 then
			wantedAttrs = { "collect_PineLog", "collect_OakLog", "collect_BirchLog", "collect_AcaciaLog" }
		end
		for _, attrKey in ipairs(wantedAttrs) do
			local spots = ClientCtx.getQuestPlaceSpots(attrKey)
			if type(spots) == "table" then
				for _, sp in ipairs(spots) do
					if type(sp) == "table" and tonumber(sp[1]) and tonumber(sp[2]) and tonumber(sp[3]) then
						list[#list + 1] = Vector3.new(tonumber(sp[1]), tonumber(sp[2]) + 3, tonumber(sp[3]))
					end
				end
			end
		end
		if #list == 0 then
			local fl = type(ClientCtx.getCurrentFloor) == "function" and ClientCtx.getCurrentFloor() or 1
			if fl == 2 then
				list = {
					Vector3.new(1059, 64, 637),
					Vector3.new(475, 62, 751),
					Vector3.new(0, 10, 35),
				}
			elseif fl == 1 then
				list = {
					Vector3.new(120, 8, -220),
					Vector3.new(-260, 10, 180),
					Vector3.new(260, 12, 220),
				}
			end
		end
		return list
	end

	local function getNextTreePatrolSpot()
		local spots = buildTreePatrolSpots()
		if #spots == 0 then return nil end
		local now = os.clock()
		local hrp = getHRP()
		local avoidDanger = (not S.chop) or (S.chop.avoidDanger ~= false)
		local snapMobs, snapZones = buildThreatSnapshot()
		local bestScore, bestPos = math.huge, nil
		for _, pos in ipairs(spots) do
			local key = ("%d_%d"):format(math.round(pos.X / 20), math.round(pos.Z / 20))
			local lastV = treePatrolVisitedAt[key] or 0
			if (now - lastV) > 45 then
				local dInfo = assessPosDanger(pos, snapMobs, snapZones)
				if (not avoidDanger) or (not dInfo.unsafe) then
					local d = hrp and (pos - hrp.Position).Magnitude or 0
					local sc = d - dInfo.penalty * 0.5
					if d > 40 and sc < bestScore then
						bestScore = sc
						bestPos = pos
					end
				end
			end
		end
		if not bestPos then
			for _ = 1, #spots do
				lastTreePatrolIdx = (lastTreePatrolIdx % #spots) + 1
				local cand = spots[lastTreePatrolIdx]
				if not avoidDanger or not assessPosDanger(cand, snapMobs, snapZones).unsafe then
					bestPos = cand
					break
				end
			end
		end
		if bestPos then
			local key = ("%d_%d"):format(math.round(bestPos.X / 20), math.round(bestPos.Z / 20))
			treePatrolVisitedAt[key] = now
		end
		return bestPos
	end

	spawnLoop("AutoChopLoop", function()
		if not (S.chop and S.chop.enabled) or isGuardPaused() or not isLocalAlive() then
			if not (S.chop and S.chop.enabled) then
				CS.status = "Idle"
				CS.targetLabel = "-"
			end
			task.wait(0.35)
			return
		end

		if bazaarBusy then
			task.wait(0.3)
			return
		end

		local inDanger, dangerReason, threatPos = isPlayerUnderMobThreat()
		if inDanger then
			if activeGatherNode then
				nodeCooldownUntil[activeGatherNode] = os.clock() + 40
				activeGatherNode = nil
				activeGatherSince = 0
			elseif lastTriedGatherNode then
				nodeCooldownUntil[lastTriedGatherNode] = os.clock() + 40
			end
			CS.status = "Evading: " .. tostring(dangerReason or "Danger")
			local hrpD = getHRP()
			if hrpD then
				evadeMobDanger(hrpD.Position, threatPos)
			end
			task.wait(1.0)
			return
		end

		if activeGatherNode then
			local now = os.clock()
			local nodeInvalid = (not activeGatherNode.Parent) or (activeGatherNode:GetAttribute("Depleted") == true)
			local timedOut = (now - math.max(activeGatherSince, lastGatherBeatAt)) > 5.0
			if not (nodeInvalid or timedOut) then
				task.wait(0.2)
				return
			end
			if timedOut and activeGatherNode then
				local fails = (nodeFailCount[activeGatherNode] or 0) + 1
				nodeFailCount[activeGatherNode] = fails
				nodeCooldownUntil[activeGatherNode] = now + math.min(90, 15 * fails)
			end
			activeGatherNode = nil
			activeGatherSince = 0
		end

		if S.chop.autoBazaarSell and (os.clock() - lastChopBazaarAt) >= 25 and os.clock() >= bazaarFullCooldownUntil then
			local readyStacks = getEligibleBazaarStacks(ClientCtx.BAZAAR_WOOD_WHITELIST, S.chop, false)
			if #readyStacks > 0 then
				runBazaarWoodSell(false)
				task.wait(0.35)
				return
			end
		end

		local node, nodeReach, spec, needHigherLv, skippedUnsafe = pickBestTreeNode()
		if not node then
			local spot = getNextTreePatrolSpot()
			if spot and S.chop.autoMoveToNode ~= false then
				local hrpP = getHRP()
				local distSpot = hrpP and math.floor((spot - hrpP.Position).Magnitude) or 0
				CS.status = ("Patrol Tree Spot (%dm)"):format(distSpot)
				CS.targetLabel = "Streaming..."
				moveToCFrame(CFrame.new(spot), nil, function()
					if (not S.chop.enabled) or isGuardPaused() or not isLocalAlive() then return true end
					if isPlayerUnderMobThreat() then return true end
					return pickBestTreeNode() ~= nil
				end)
				task.wait(0.25)
				return
			end
			if (skippedUnsafe or 0) > 0 then
				CS.status = ("Only Dangerous Trees (%d Skipped)"):format(skippedUnsafe)
			else
				CS.status = needHigherLv and ("Need Lumbering Lv." .. tostring(needHigherLv)) or "No Safe Trees"
			end
			CS.targetLabel = "-"
			task.wait(0.8)
			return
		end

		if not ensureGatherTool("Lumbering", function() return (not S.chop.enabled) or isGuardPaused() end) then
			task.wait(1.0)
			return
		end

		local ch = getChar()
		local hrp = getHRP(ch)
		local rem = LS.getRemotes()
		local lsr = rem and rem.LifeSkillRequest
		if not hrp or not lsr then task.wait(0.5); return end

		local pv = node:GetPivot().Position
		local approachCF = computeRockStandCFrame(node, nodeReach, hrp.Position)
		local xzDist = flatDist(pv, hrp.Position)
		local yDiff = math.abs(hrp.Position.Y - pv.Y)
		if (xzDist > (nodeReach - 0.5) or yDiff > 11) and S.chop.autoMoveToNode ~= false then
			local lbl = (spec and spec.label) or tostring(node:GetAttribute("Node") or node.Name)
			CS.targetLabel = lbl
			CS.status = CS.training and ("Adapt -> " .. lbl) or ("Gliding -> " .. lbl)
			moveToCFrame(approachCF, nil, function()
				if (not S.chop.enabled) or isGuardPaused() or (not node.Parent) or (node:GetAttribute("Depleted") == true) then
					return true
				end
				if S.chop.avoidDanger ~= false and isPlayerUnderMobThreat() then
					nodeCooldownUntil[node] = os.clock() + 30
					return true
				end
				return false
			end)
		end

		if isPlayerUnderMobThreat() then
			return
		end

		hrp = getHRP()
		ch = getChar()
		-- Anti-stuck micro-nudge: if glide stopped just outside reach (e.g. clipped rock edge), try one alternate side
		if hrp and ch and S.gather.autoMoveToNode and node.Parent and node:GetAttribute("Depleted") ~= true
			and (flatDist(pv, hrp.Position) > (nodeReach + 0.5) or math.abs(hrp.Position.Y - pv.Y) > 13.5)
			and flatDist(pv, hrp.Position) <= (nodeReach + 12) then
			local altCF = computeRockStandCFrame(node, nodeReach, hrp.Position, 1.35)
			moveToCFrame(altCF, nil, function()
				return (not S.gather.enabled) or isGuardPaused() or (not node.Parent) or (node:GetAttribute("Depleted") == true)
			end)
			hrp = getHRP()
			ch = getChar()
		end
		if hrp and ch and flatDist(pv, hrp.Position) <= (nodeReach + 0.5) and math.abs(hrp.Position.Y - pv.Y) <= 13.5 then
			ensureGatherMountReady("Lumbering")
			ch = getChar()
			hrp = getHRP(ch)
			if not (ch and hrp) then task.wait(0.2); return end
			if ClientCtx.setFlatFacing then
				ClientCtx.setFlatFacing(ch, pv)
			end
			if ch:GetAttribute("Sheathed") ~= true and rem.CombatRequest then
				pcall(rem.CombatRequest.FireServer, rem.CombatRequest, "Sheathe", true)
				task.wait(0.16)
			end
			if ch:GetAttribute("SpawnShield") == true and type(ClientCtx.clearSpawnShieldIfActive) == "function" then
				ClientCtx.clearSpawnShieldIfActive(ch, nil, function() return (not S.chop.enabled) or isPlayerUnderMobThreat() end)
			end
			local lbl = (spec and spec.label) or tostring(node:GetAttribute("Node") or node.Name)
			CS.targetLabel = lbl
			CS.status = "Chopping " .. lbl
			lastTriedGatherNode = node
			pcall(lsr.FireServer, lsr, "Gather", node)
			local dl = os.clock() + 1.4
			while os.clock() < dl and isAliveEpoch() and S.chop.enabled do
				if activeGatherNode == node or (not node.Parent) or node:GetAttribute("Depleted") == true or os.clock() < (nodeCooldownUntil[node] or 0) or isPlayerUnderMobThreat() then
					break
				end
				task.wait(0.08)
			end
			if activeGatherNode ~= node and node:GetAttribute("Depleted") ~= true then
				local fails = (nodeFailCount[node] or 0) + 1
				nodeFailCount[node] = fails
				nodeCooldownUntil[node] = os.clock() + math.min(90, 15 * fails)
			end
		else
			local fails = (nodeFailCount[node] or 0) + 1
			nodeFailCount[node] = fails
			nodeCooldownUntil[node] = os.clock() + math.min(90, 15 * fails)
			task.wait(0.25)
		end
	end)

	spawnLoop("AutoFishLoop", function()
		if not S.fish.enabled or isGuardPaused() or not isLocalAlive() then
			-- Stay concealed underground while a Player Proximity Server Hop is teleporting us out
			local keepHiddenForHop = S.fish.enabled and isLocalAlive()
				and ClientCtx.Combat and ClientCtx.Combat.playerGuardHopping == true
			if FS.undergroundActive and not keepHiddenForHop then
				releaseUndergroundFish(true)
			end
			if not S.fish.enabled then
				FS.status = "Idle"
				FS.phase = "idle"
				fishPhase = "idle"
				fishUgDisabledThisRun = false
			end
			task.wait(0.35)
			return
		end

		local now = os.clock()
		if FS.startTime <= 0 then FS.startTime = now end

		if fishPhase == "wait" and (now - fishPhaseAt) > 22 then
			fishPhase = "idle"
			FS.phase = "idle"
		elseif fishPhase == "bite" and (now - fishPhaseAt) > 3.5 then
			fishPhase = "idle"
			FS.phase = "idle"
		elseif fishPhase == "hooked" and (now - fishPhaseAt) > 15 then
			fishPhase = "idle"
			FS.phase = "idle"
		end

		if fishPhase ~= "idle" then
			task.wait(0.15)
			return
		end

		if now < fishRefusedUntil then
			task.wait(0.25)
			return
		end

		local rodUid, rodState = findRodUidInInv()
		if not rodUid then
			if rodState ~= "none" then
				FS.status = "Checking rod inventory"
				task.wait(0.6)
				return
			end
			if S.fish.autoBuyRod == true then
				rodUid = tryAutoBuyFishingRod()
			end
			if not rodUid then
				if FS.status == "Idle" or FS.status == "" then
					FS.status = "No Fishing Rod"
				end
				task.wait(0.6)
				return
			end
		end

		if tryAutoCookFish() then
			return
		end

		if tryTurnInFreshBait(false) then
			return
		end

		tryEatFishingLuckFood()

		local ch = getChar()
		local hrp = getHRP(ch)
		local rem = LS.getRemotes()
		local lsr = rem and rem.LifeSkillRequest
		if not (ch and hrp and lsr) then task.wait(0.4); return end

		local probePos = (FS.undergroundActive and fishUgShoreCF) and fishUgShoreCF.Position or hrp.Position
		local waterPt = findWaterCastInRange(probePos, S.fish.waterFilter)
		if not waterPt then
			if S.fish.autoMoveToWater then
				releaseUndergroundFish(true)
				local shorePos, targetWater = findNearestShoreSpot(hrp.Position, S.fish.waterFilter)
				if shorePos and targetWater then
					FS.status = "Gliding -> Water"
					moveToCFrame(CFrame.lookAt(shorePos, Vector3.new(targetWater.X, shorePos.Y, targetWater.Z)), nil, function()
						return (not S.fish.enabled) or isGuardPaused()
					end)
					task.wait(0.2)
					hrp = getHRP()
					waterPt = hrp and findWaterCastInRange(hrp.Position, S.fish.waterFilter) or nil
				end
			end
			if not waterPt then
				FS.status = "No Water in Range"
				task.wait(0.8)
				return
			end
		end

		if S.fish.underground and not fishUgDisabledThisRun then
			if not FS.undergroundActive then
				local standH = ClientCtx.getStandHeight and ClientCtx.getStandHeight(ch) or 2.8
				local shoreGy = ClientCtx.findGroundY and ClientCtx.findGroundY(hrp.Position.X, hrp.Position.Z, hrp.Position.Y)
				local surfY = shoreGy and (shoreGy + standH) or hrp.Position.Y
				local depth = math.clamp(tonumber(S.fish.undergroundDepth) or 6.5, 4.5, 9.5)
				local surfPos = Vector3.new(hrp.Position.X, surfY, hrp.Position.Z)
				fishUgShoreCF = CFrame.lookAt(surfPos, Vector3.new(waterPt.X, surfY, waterPt.Z))
				FS.shorePos = surfPos
				local ugPos = Vector3.new(surfPos.X, surfY - depth, surfPos.Z)
				fishUgHoldCF = CFrame.lookAt(ugPos, Vector3.new(waterPt.X, ugPos.Y, waterPt.Z))
				fishStartCorr = (ClientCtx.MovementStatus and ClientCtx.MovementStatus.serverCorrections) or 0
				ClientCtx.setNoclipOwner("FishUG", true)
				ClientCtx.setPhysicsHold("FishUG", true)
				hrp.AssemblyLinearVelocity = Vector3.zero
				hrp.AssemblyAngularVelocity = Vector3.zero
				hrp.CFrame = fishUgHoldCF
				FS.undergroundActive = true
				task.wait(0.22)
			end
			local ugWater = findWaterCastInRange(fishUgHoldCF.Position, S.fish.waterFilter)
			if ugWater then waterPt = ugWater end
		elseif FS.undergroundActive then
			releaseUndergroundFish(true)
			task.wait(0.2)
		end

		if S.fish.autoHoldRod then
			if not ensureFishingRodHeld(rodUid) then
				FS.status = "Holding Rod..."
				task.wait(0.5)
				return
			end
		end

		if S.fish.autoCast and (os.clock() - fishCastAt) >= 1.75 then
			hrp = getHRP()
			if hrp then
				if ch and ch:GetAttribute("SpawnShield") == true and type(ClientCtx.clearSpawnShieldIfActive) == "function" then
					ClientCtx.clearSpawnShieldIfActive(ch, nil, function() return not S.fish.enabled end)
				end
				if not FS.undergroundActive then
					ClientCtx.setFlatFacing(ch, waterPt)
				end
				fishCastAt = os.clock()
				fishPhase = "casting"
				fishPhaseAt = fishCastAt
				FS.phase = "casting"
				FS.status = FS.undergroundActive and "Casting (Underground)" or "Casting"
				pcall(lsr.FireServer, lsr, "Cast", waterPt)
				task.delay(2.2, function()
					if isAliveEpoch() and fishPhase == "casting" and (os.clock() - fishPhaseAt) >= 2.0 then
						fishPhase = "idle"
						FS.phase = "idle"
					end
				end)
			end
		end
		task.wait(0.18)
	end)
end)() end
