-- ============================================================================
-- FLUFFY (LINK START) — 07 GATHERING & FISHING AUTOMATION (PERFECT TIMING)
-- ============================================================================
do (function()
	local Players           = game:GetService("Players")
	local RunService        = game:GetService("RunService")
	local Workspace         = game:GetService("Workspace")
	local CollectionService = game:GetService("CollectionService")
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
		status     = "Idle",
		nodesCount = 0,
		strikes    = 0,
		gathered   = 0,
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
	local FS = ClientCtx.FishState

	local function isGuardPaused()
		local c = ClientCtx.Combat
		return c ~= nil and (c.playerGuardPaused == true or c.staffGuardPaused == true)
	end

	local activeGatherNode = nil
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
		local custom = tostring(S.fish.webhookUrl or "")
		if custom ~= "" and custom:find("^https://discord") then
			return custom
		end
		local globalUrl = tostring(S.guard.webhookUrl or "")
		if globalUrl ~= "" and globalUrl:find("^https://discord") then
			return globalUrl
		end
		return ""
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
			force           = true,
			username        = isCardinal and "Fluffy · CARDINAL ALERT" or "Fluffy · Auto Fish",
			authorName      = (ex and ex.authorName) or (("Fluffy Auto Fish · %s (Lv.%d)"):format(pName, lv)),
			footerText      = (ex and ex.footerText) or (("Fluffy Link Start · Anti-Detect %d Corr · Place %s"):format(corr, tostring(game.PlaceId))),
			fields          = fields,
			content         = (type(contentStr) == "string" and contentStr ~= "") and contentStr or (isCardinal and "@everyone" or nil),
			allowedMentions = isCardinal and { parse = { "everyone" } } or nil,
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

			-- Gathering events: ("GatherStart"|"Beat"|"Struck"|"Gathered"|"GatherStop", char, node, beatTime)
			if arg1 == myChar then
				if evName == "GatherStart" then
					activeGatherNode = arg2
					GS.status = "Working"
				elseif evName == "Beat" and type(arg3) == "number" and ((S.gather.enabled and S.gather.autoStrike) or S.level.enabled or S.quest.enabled) then
					-- Perfect strike right at server beat timestamp + optional user bias (works for Auto Gather AND Main Quest mining!)
					local srvNow = Workspace:GetServerTimeNow()
					local bias = (tonumber(S.gather.perfectBiasMs) or 0) / 1000
					local delaySec = math.max((arg3 - srvNow) + bias, 0)
					task.delay(delaySec, function()
						if isAliveEpoch() and ((S.gather.enabled and S.gather.autoStrike) or S.level.enabled or S.quest.enabled) then
							pcall(lsr.FireServer, lsr, "Strike", Workspace:GetServerTimeNow())
							GS.strikes = GS.strikes + 1
						end
					end)
				elseif evName == "Gathered" then
					activeGatherNode = nil
					GS.gathered = GS.gathered + 1
					GS.status = "Gathered"
				elseif evName == "GatherStop" then
					activeGatherNode = nil
					GS.status = "Idle"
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
						local floorN = (type(ClientCtx.getCurrentFloor) == "function") and ClientCtx.getCurrentFloor() or (tonumber(LocalPlayer:GetAttribute("Floor")) or 1)
						local bagItem = countFishInv(itemId)
						local bagCarp = countFishInv("BlueCarp")
						local bagGrilled = countFishInv("GrilledCarp")
						local bagHearts = countFishInv("LifeCrystal")
						local perfPct = FS.catches > 0 and math.floor(((FS.perfects or 0) / FS.catches) * 100) or 0
						local jobShort = tostring(game.JobId or ""):sub(1, 8)
						if jobShort == "" then jobShort = "local" end
						local uptimeStr = formatFishUptime(os.clock() - (FS.startTime > 0 and FS.startTime or now))

						sendFishWebhook(whKind, title, desc, color, {
							{ name = "🎣 Proficiency", value = ("Fish **Lv.%d** · Cook **Lv.%d**"):format(fProf, cProf), inline = true },
							{ name = "💰 Karakter", value = ("Lv.**%d** · **%s Col**"):format(lv, formatFishInt(col)), inline = true },
							{ name = "📈 Sesi & Perfect", value = ("**%d** fish (**%d**/hr) · Perf **%d%%**"):format(FS.catches, FS.fishPerHour, perfPct), inline = true },
							{ name = "🎒 Stok Tas", value = ("%s: **%d** · Carp: **%d** · Grilled: **%d** · ❤️: **%d**"):format(dispName, bagItem, bagCarp, bagGrilled, bagHearts), inline = false },
							{ name = "⏱️ Uptime & Mode", value = ("%s · %s"):format(uptimeStr, getFishModeBadge()), inline = true },
							{ name = "🌐 Server", value = ("Floor **%d** · `%s`"):format(floorN, jobShort), inline = true },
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
							local jobShort = tostring(game.JobId or ""):sub(1, 8)
							if jobShort == "" then jobShort = "local" end
							notify("CARDINAL HEART!", "Fished up a Cardinal Heart (+1 Life Crystal)!", 8)
							sendFishWebhook("cardinal", "❤️ CARDINAL HEART DROPPED! (0.2%)", ("> **%s** (Lv.%d) baru saja mendapatkan **Cardinal Heart (`LifeCrystal` x%d)** (+1 Extra Life)!\n> Segera cek akun atau pindahkan bila perlu."):format(pName, lv, cnt), 15418782, {
								{ name = "👤 Account", value = ("**%s** (Lv.%d · F%d)"):format(pName, lv, floorN), inline = true },
								{ name = "❤️ Drop & Tas", value = ("**+%d** (Total Tas: **%d**)"):format(cnt, bagHearts), inline = true },
								{ name = "💰 Col", value = ("**%s Col**"):format(formatFishInt(col)), inline = true },
								{ name = "🎣 Proficiency", value = ("Fish **Lv.%d** · Cook **Lv.%d**"):format(fProf, cProf), inline = true },
								{ name = "📊 Sesi", value = ("**%d** fish (**%d**/hr) · Perf **%d%%**"):format(FS.catches, FS.fishPerHour, perfPct), inline = true },
								{ name = "🐟 Rare & 2x", value = ("Carp: **%d** · 2x: **%d** · Hearts: **%d**"):format(bagCarp, FS.doubles or 0, FS.cardinals or 0), inline = true },
								{ name = "⏱️ Uptime & Mode", value = ("%s · %s"):format(uptimeStr, getFishModeBadge()), inline = true },
								{ name = "🌐 Server", value = ("`%s`"):format(jobShort), inline = true },
							}, {
								content = ("@everyone ❤️ **CARDINAL HEART (`LifeCrystal` x%d) DROPPED di %s!**"):format(cnt, pName),
								authorName = "Fluffy Link Start · JACKPOT ALERT (0.2%)",
							})
						end
					end
				end
			elseif evName == "GatherRefused" and S.gather.enabled then
				activeGatherNode = nil
				GS.status = tostring(arg1 or "Refused")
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

	local function pickNearestGatherNode()
		local hrp = getHRP()
		if not hrp then return nil end
		local maxR = tonumber(S.gather.maxRange) or 220
		local best, bestD, bestReach = nil, maxR, 7

		for _, node in ipairs(CollectionService:GetTagged("GatherNode")) do
			if node:IsA("Model") and node.Parent and node:GetAttribute("Depleted") ~= true then
				local kind = resolveNodeKind(node)
				local skill = (kind and kind.skill) or tostring(node:GetAttribute("Skill") or "")
				local skillOk = (skill == "") or (S.gather.selectedSkills[skill] ~= false)
				local profOk = true
				if kind and type(kind.proficiency) == "number" and skill ~= "" then
					local myProf = tonumber(LocalPlayer:GetAttribute(skill .. "Skill")) or 0
					profOk = myProf >= kind.proficiency
				end
				if skillOk and profOk then
					local pv = node:GetPivot()
					local d = (pv.Position - hrp.Position).Magnitude
					if d < bestD then
						best = node
						bestD = d
						bestReach = tonumber(node:GetAttribute("Reach")) or (kind and tonumber(kind.reach)) or 7
					end
				end
			end
		end
		return best, bestReach
	end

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

	local function findRodUidInInv()
		local inv = LS.ps("InventoryState")
		if type(inv) == "table" and type(inv.items) == "table" then
			for _, it in ipairs(inv.items) do
				if type(it) == "table" and it.id == "FishingRod" then
					return it.uid
				end
			end
		end
		return nil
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

	local fishStreakClaimed = false
	local savedFishShoreCF = nil
	local fishLastCookCheckAt = 0
	local fishLastJoeCheckAt = 0
	local tryTurnInFreshBait

	-- Fresh-account 0-Col -> 150-Col bootstrap so Auto Fish works out-of-the-box at Lv.1!
	-- 1) Free Daily Streak (+25 Col), 2) Zero-combat LostByTheLake (+160 Col + 800 XP + 3 Heal Potions!),
	-- 3) Zero-combat LunchForTheWoodpile (+32 Col), 4) Fallback: Lv.1 FrenzyBoar outside North Gate.
	local function tryBootstrapRodCol()
		local col = tonumber(LocalPlayer:GetAttribute("Col")) or 0
		if col >= 150 then return true end
		local rem = LS.getRemotes()
		local abortFn = function() return (not S.fish.enabled) or isGuardPaused() end
		releaseUndergroundFish(true)

		-- Step 1: Instant free Daily Streak gift (+25 Col)
		if not fishStreakClaimed and rem and rem.DailyRequest then
			fishStreakClaimed = true
			pcall(rem.DailyRequest.FireServer, rem.DailyRequest, "Streak")
			task.wait(0.35)
			if (tonumber(LocalPlayer:GetAttribute("Col")) or 0) >= 150 then return true end
		end

		local qs = LS.ps("QuestState")
		local qr = ClientCtx.QuestRunner
		local talkNpc = ClientCtx.talkToNPC

		-- Step 2: Zero-combat Lv.1 LostByTheLake (Ada -> LostNell -> Ada = +160 Col!)
		if qs and type(qs.quests) == "table" and type(talkNpc) == "function" then
			local lq = qs.quests.LostByTheLake
			if type(lq) == "table" and lq.state ~= "done" then
				if qr then qr.desiredQuestId = "LostByTheLake" end
				if lq.state == "available" then
					FS.status = "Bootstrap: Accept Lost by Lake (160 Col)"
					talkNpc("Ada", abortFn)
					task.wait(0.6)
					return false
				elseif lq.state == "active" then
					local carrying = LocalPlayer:GetAttribute("Carrying")
					if carrying == "Nell" then
						FS.status = "Bootstrap: Carry Nell -> Ada (160 Col)"
						talkNpc("Ada", abortFn)
					else
						FS.status = "Bootstrap: Pick Up Nell (160 Col)"
						talkNpc("LostNell", abortFn)
					end
					task.wait(0.6)
					return false
				elseif lq.state == "ready" then
					FS.status = "Bootstrap: Turn-In Lost by Lake"
					talkNpc("Ada", abortFn)
					task.wait(0.6)
					return false
				end
			end

			-- Step 3: Zero-combat LunchForTheWoodpile (Cook -> LumberjackRolf = +32 Col)
			local lunch = qs.quests.LunchForTheWoodpile
			if type(lunch) == "table" and lunch.state ~= "done" then
				if qr then qr.desiredQuestId = "LunchForTheWoodpile" end
				if lunch.state == "available" or lunch.state == "ready" then
					FS.status = "Bootstrap: Lunch Delivery (+32 Col)"
					talkNpc("Cook", abortFn)
					task.wait(0.6)
					return false
				elseif lunch.state == "active" then
					FS.status = "Bootstrap: Deliver Stew -> Rolf"
					talkNpc("LumberjackRolf", abortFn)
					task.wait(0.6)
					return false
				end
			end
		end

		-- Step 4: Fallback grind Lv.1 FrenzyBoar at F1 North Gate until Col >= 150
		FS.status = ("Bootstrap Col (%d/150)"):format(col)
		local bestBoar, bestD = nil, math.huge
		local hrp = getHRP()
		local myPos = hrp and hrp.Position or Vector3.zero
		for _, h in ipairs(ClientCtx.getAllMobs and ClientCtx.getAllMobs(nil) or {}) do
			if ClientCtx.getMobId and ClientCtx.getMobId(h) == "FrenzyBoar" and ClientCtx.isMobAlive and ClientCtx.isMobAlive(h) then
				local mcf = ClientCtx.getMobCF and ClientCtx.getMobCF(h)
				if mcf then
					local d = (mcf.Position - myPos).Magnitude
					if d < bestD then bestBoar, bestD = h, d end
				end
			end
		end
		if bestBoar and ClientCtx.Combat and type(ClientCtx.Combat.engageTargetStep) == "function" then
			ClientCtx.Combat.engageTargetStep(bestBoar, 0.05, function() return S.fish.enabled and (tonumber(LocalPlayer:GetAttribute("Col")) or 0) < 150 end)
			return false
		end
		local zcf = ClientCtx.getSpawnZoneCFrame and ClientCtx.getSpawnZoneCFrame("F1 North Gate")
		if zcf and hrp and (zcf.Position - hrp.Position).Magnitude > 25 then
			moveToCFrame(zcf + Vector3.new(0, 2, 0), nil, abortFn)
		end
		task.wait(0.4)
		return false
	end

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
		if not S.fish.autoCookFish then return false end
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
			local before = countFishInv(itemId)
			FS.status = ("Cooking %s x%d (Prof %d)"):format(recipeId, batches, tonumber(LocalPlayer:GetAttribute("CookingSkill")) or 0)
			pcall(rem.LifeSkillRequest.FireServer, rem.LifeSkillRequest, "Craft", recipeId, batches)
			local dl = os.clock() + 3.2
			while os.clock() < dl and isAliveEpoch() and S.fish.enabled do
				if countFishInv(itemId) < before then break end
				task.wait(0.15)
			end
			task.wait(0.25)
			return true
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
		if os.clock() < fishBuyCooldownUntil then return nil end
		local col = tonumber(LocalPlayer:GetAttribute("Col")) or 0
		if col < 150 then
			if not tryBootstrapRodCol() then
				return nil
			end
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
			pcall(rem.InventoryRequest.FireServer, rem.InventoryRequest, "Buy", bestShop, "FishingRod")
			task.wait(0.8)
			local uid = findRodUidInInv()
			if uid then
				notify("Auto Fish", "Purchased Fishing Rod (150 Col).", 3)
				return uid
			end
		end
		fishBuyCooldownUntil = os.clock() + 20
		return nil
	end

	local function ensureFishingRodHeld(rodUid)
		local ch = getChar()
		local rem = LS.getRemotes()
		if not (ch and rodUid and rem and rem.InventoryRequest) then return false end
		if ch:GetAttribute("HeldItem") == "FishingRod" then return true end
		if ch:GetAttribute("Sheathed") ~= true and rem.CombatRequest then
			pcall(rem.CombatRequest.FireServer, rem.CombatRequest, "Sheathe", true)
			task.wait(0.20)
		end
		pcall(rem.InventoryRequest.FireServer, rem.InventoryRequest, "Hold", rodUid)
		local dl = os.clock() + 1.5
		while os.clock() < dl and isAliveEpoch() do
			if ch:GetAttribute("HeldItem") == "FishingRod" then return true end
			task.wait(0.08)
		end
		return ch:GetAttribute("HeldItem") == "FishingRod"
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
		local readyCount = 0
		for _, n in ipairs(allNodes) do
			if n:GetAttribute("Depleted") ~= true then readyCount = readyCount + 1 end
		end
		GS.nodesCount = readyCount

		if not S.gather.enabled or isGuardPaused() or not isLocalAlive() then
			if not S.gather.enabled then GS.status = "Idle" end
			task.wait(0.35)
			return
		end

		if activeGatherNode and activeGatherNode.Parent and activeGatherNode:GetAttribute("Depleted") ~= true then
			task.wait(0.25)
			return
		end

		local node, nodeReach = pickNearestGatherNode()
		if not node then
			GS.status = "No Ready Nodes"
			task.wait(0.6)
			return
		end

		local ch = getChar()
		local hrp = getHRP(ch)
		local rem = LS.getRemotes()
		local lsr = rem and rem.LifeSkillRequest
		if not hrp or not lsr then task.wait(0.5); return end

		local pv = node:GetPivot()
		local approachDist = math.clamp((nodeReach or 7) - 1.5, 4.0, 9.5)
		local d = (pv.Position - hrp.Position).Magnitude
		if d > (approachDist + 2) and S.gather.autoMoveToNode then
			GS.status = "Gliding to " .. tostring(node:GetAttribute("Node") or node.Name)
			local dir = Vector3.new(hrp.Position.X - pv.Position.X, 0, hrp.Position.Z - pv.Position.Z)
			local off = (dir.Magnitude > 0.1 and dir.Unit or Vector3.new(0, 0, 1)) * approachDist
			moveToCFrame(CFrame.lookAt(pv.Position + off + Vector3.new(0, 2, 0), pv.Position), nil, function()
				return (not S.gather.enabled) or isGuardPaused() or (not node.Parent) or (node:GetAttribute("Depleted") == true)
			end)
		end

		hrp = getHRP()
		if hrp and (pv.Position - hrp.Position).Magnitude <= (nodeReach + 4) then
			if ch and ch:GetAttribute("Sheathed") ~= true and rem.CombatRequest then
				pcall(rem.CombatRequest.FireServer, rem.CombatRequest, "Sheathe", true)
				task.wait(0.15)
			end
			GS.status = "Gathering " .. tostring(node:GetAttribute("Node") or node.Name)
			pcall(lsr.FireServer, lsr, "Gather", node)
			task.wait(1.2)
		else
			task.wait(0.4)
		end
	end)

	spawnLoop("AutoFishLoop", function()
		if not S.fish.enabled or isGuardPaused() or not isLocalAlive() then
			if FS.undergroundActive then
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

		local rodUid = findRodUidInInv()
		if not rodUid then
			if S.fish.autoBuyRod then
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
