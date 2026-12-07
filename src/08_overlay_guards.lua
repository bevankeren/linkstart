-- ============================================================================
-- FLUFFY (LINK START) — 08 ANTI-DETECT GUARDS, CHARACTER ENHANCEMENTS & ESP
-- ============================================================================
do (function()
	local Players           = game:GetService("Players")
	local RunService        = game:GetService("RunService")
	local Workspace         = game:GetService("Workspace")
	local Lighting          = game:GetService("Lighting")
	local VirtualUser       = game:GetService("VirtualUser")
	local CollectionService = game:GetService("CollectionService")
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local UserInputService  = game:GetService("UserInputService")
	local CoreGui           = game:GetService("CoreGui")
	local LocalPlayer       = Players.LocalPlayer

	local S, LS             = ClientCtx.S, ClientCtx.LS
	local isAliveEpoch      = ClientCtx.isAliveEpoch
	local regConn           = ClientCtx.regConn
	local regCleanup        = ClientCtx.regCleanup
	local spawnLoop         = ClientCtx.spawnLoop
	local getChar           = ClientCtx.getChar
	local getHRP            = ClientCtx.getHRP
	local getHum            = ClientCtx.getHum
	local isLocalAlive      = ClientCtx.isLocalAlive
	local getMobCF          = ClientCtx.getMobCF
	local getMobHP          = ClientCtx.getMobHP
	local isMobAlive        = ClientCtx.isMobAlive
	local isBossModel       = ClientCtx.isBossModel
	local getMobDisplayName = ClientCtx.getMobDisplayName
	local getAllMobs         = ClientCtx.getAllMobs
	local isNoclipActive    = ClientCtx.isNoclipActive
	local cancelMove        = ClientCtx.cancelMove
	local notify            = ClientCtx.notify

	-- ========================================================================
	-- 1. SAFE ANTI-AFK (TamperWatch monitors Player.Idled connections! NEVER
	--    disable/disconnect LocalPlayer.Idled; use VirtualUser activity only.)
	-- ========================================================================
	local lastAfkPulse = 0
	spawnLoop("SafeAntiAfk", function()
		if S.player.antiAfk and (os.clock() - lastAfkPulse) >= 240 then
			lastAfkPulse = os.clock()
			pcall(function()
				VirtualUser:CaptureController()
				VirtualUser:ClickButton2(Vector2.new(0, 0))
			end)
		end
		task.wait(5)
	end)

	-- ========================================================================
	-- 2. STAFF & PLAYER PROXIMITY GUARDS (Admins, GameMaster, CmdrModerator, Invisible)
	-- ========================================================================
	local function getStaffReason(pl)
		if not pl or pl == LocalPlayer then return nil end
		local adm = LS.shared("Admins")
		if type(adm) == "table" then
			if adm.allowedAttribute and pl:GetAttribute(adm.allowedAttribute) == true then return tostring(adm.allowedAttribute) end
			if adm.moderatorAttribute and pl:GetAttribute(adm.moderatorAttribute) == true then return tostring(adm.moderatorAttribute) end
			if type(adm.Ids) == "table" and table.find(adm.Ids, pl.UserId) then return "Admins.Ids" end
			if type(adm.ModeratorIds) == "table" and table.find(adm.ModeratorIds, pl.UserId) then return "Admins.ModeratorIds" end
			if type(adm.DevItemKeepers) == "table" and table.find(adm.DevItemKeepers, pl.UserId) then return "Admins.DevItemKeepers" end
			if type(adm.Announcers) == "table" and table.find(adm.Announcers, pl.UserId) then return "Admins.Announcers" end
			if type(adm.permitted) == "function" then
				local okP, resP = pcall(adm.permitted, pl)
				if okP and resP == true then return "Admins.permitted" end
			end
			if type(adm.moderator) == "function" then
				local okM, resM = pcall(adm.moderator, pl)
				if okM and resM == true then return "Admins.moderator" end
			end
		end
		if pl:GetAttribute("GameMaster") == true then return "GameMaster" end
		if pl:GetAttribute("CmdrAllowed") == true then return "CmdrAllowed" end
		if pl:GetAttribute("CmdrModerator") == true then return "CmdrModerator" end
		if pl:GetAttribute("Staff") == true then return "Staff" end
		if pl:GetAttribute("ImmortalAllowed") == true then return "ImmortalAllowed" end
		-- NOTE: Do NOT flag HideBody/Invisible — normal players receive HideBody=true during character creation, intro, and cutscenes!
		return nil
	end
	ClientCtx.getStaffReason = getStaffReason

	local lastStaffAlertAt = -20
	local lastStaffHopAt = -20
	local function triggerStaffResponse(staffPl, reason)
		if not S.guard.staffGuard or not staffPl then return end
		local combat = ClientCtx.Combat
		local act = tostring(S.guard.staffAction or "Pause")
		if combat then
			combat.staffGuardPaused = (act == "Pause" or act == "Hop")
		end
		local now = os.clock()
		if (now - lastStaffAlertAt) > 12 then
			lastStaffAlertAt = now
			cancelMove()
			if act == "Hop" or act == "Pause" then
				if type(ClientCtx.releaseUndergroundFish) == "function" then
					pcall(ClientCtx.releaseUndergroundFish, true)
				end
			end
			local staffLabel = ("%s (@%s, id:%d) [%s]"):format(tostring(staffPl.DisplayName), tostring(staffPl.Name), tonumber(staffPl.UserId) or 0, tostring(reason or "Staff"))
			notify("STAFF DETECTED!", staffLabel .. " -> " .. act, 6)
			if type(ClientCtx.sendWebhook) == "function" then
				local whUrl = (tostring(S.guard.webhookUrl or "") ~= "" and S.guard.webhookUrl) or tostring(S.fish.webhookUrl or "")
				if whUrl ~= "" then
					local jobShort = tostring(game.JobId or ""):sub(1, 8)
					ClientCtx.sendWebhook("🚨 STAFF DETECTED IN SERVER!", ("> **%s** terdeteksi di server yang sama dengan **%s**!\n> Aksi otomatis: **%s**"):format(
						staffLabel,
						S.ui.hideName and "Hidden" or LocalPlayer.Name,
						act == "Hop" and "Auto Hop Server" or act
					), 16007990, {
						url = whUrl,
						force = true,
						username = "Fluffy · Staff Guard",
						authorName = "Fluffy Link Start · SAFETY ALERT",
						content = ("@everyone 🚨 **STAFF DETECTED:** `%s` (%s) di server `%s` — **%s**!"):format(
							tostring(staffPl.Name), tostring(reason or "Staff"), jobShort, act == "Hop" and "Auto Hopping" or act
						),
						allowedMentions = { parse = { "everyone" } },
						fields = {
							{ name = "🚨 Staff", value = ("**%s** (`%s`)"):format(tostring(staffPl.Name), tostring(reason or "Staff")), inline = true },
							{ name = "👤 Account", value = S.ui.hideName and "Hidden" or LocalPlayer.Name, inline = true },
							{ name = "⚡ Action", value = act == "Hop" and "**Auto Hop Server**" or ("**" .. act .. "**"), inline = true },
						},
					})
				end
			end
		end
		if act == "Hop" and (now - lastStaffHopAt) > 10 and type(ClientCtx.hopServer) == "function" then
			lastStaffHopAt = now
			ClientCtx.hopServer()
		end
	end

	-- Instant 0ms trigger when a Staff player joins or flips admin attributes
	local function watchPlayerForStaff(pl)
		if not pl or pl == LocalPlayer then return end
		local r = getStaffReason(pl)
		if r then triggerStaffResponse(pl, r) end
		for _, attr in ipairs({ "GameMaster", "CmdrAllowed", "CmdrModerator", "Staff", "Invisible", "HideBody", "ImmortalAllowed" }) do
			regConn(pl:GetAttributeChangedSignal(attr):Connect(function()
				if not isAliveEpoch() then return end
				local rr = getStaffReason(pl)
				if rr then triggerStaffResponse(pl, rr) end
			end))
		end
	end
	ClientCtx.regTask(task.spawn(function()
		task.wait(0.6)
		if not isAliveEpoch() then return end
		for _, pl in ipairs(Players:GetPlayers()) do
			watchPlayerForStaff(pl)
		end
	end))
	regConn(Players.PlayerAdded:Connect(function(pl)
		if not isAliveEpoch() then return end
		watchPlayerForStaff(pl)
	end))

	spawnLoop("SafetyGuards", function()
		local combat = ClientCtx.Combat
		local hrp = getHRP()
		local staffPl, staffReason, nearPlayer = nil, nil, nil

		for _, pl in ipairs(Players:GetPlayers()) do
			if pl ~= LocalPlayer then
				if S.guard.staffGuard and not staffPl then
					local r = getStaffReason(pl)
					if r then staffPl, staffReason = pl, r end
				end
				if S.guard.playerProximity and hrp and pl.Character then
					local ph = pl.Character:FindFirstChild("HumanoidRootPart")
					if ph and (ph.Position - hrp.Position).Magnitude <= (tonumber(S.guard.proximityRange) or 65) then
						nearPlayer = pl.Name
					end
				end
			end
		end

		if combat then
			local act = tostring(S.guard.staffAction or "Pause")
			combat.staffGuardPaused = (staffPl ~= nil and (act == "Pause" or act == "Hop"))
			combat.playerGuardPaused = (nearPlayer ~= nil)
		end

		if staffPl then
			triggerStaffResponse(staffPl, staffReason)
		end

		task.wait(0.45)
	end)

	-- Snapshot original Lighting & Camera properties for clean restore on toggle-off / Unload
	local origLight = {
		Brightness     = Lighting.Brightness,
		Ambient        = Lighting.Ambient,
		OutdoorAmbient = Lighting.OutdoorAmbient,
		FogEnd         = Lighting.FogEnd,
	}
	local origMaxZoom = LocalPlayer.CameraMaxZoomDistance
	local appliedFB, appliedFog, appliedZoom = false, false, false

	regCleanup(function()
		pcall(function()
			if appliedFB then
				Lighting.Brightness     = origLight.Brightness
				Lighting.Ambient        = origLight.Ambient
				Lighting.OutdoorAmbient = origLight.OutdoorAmbient
			end
			if appliedFog then Lighting.FogEnd = origLight.FogEnd end
			if appliedZoom then LocalPlayer.CameraMaxZoomDistance = origMaxZoom end
		end)
	end)

	-- Smart Auto Heal helper (shared by Character Assist & Auto Leveling):
	-- * Out of combat (FamiliarClient check): prioritizes cooked fish/food (0 toxicity, higher HP regen; spares GrilledCarp luck buff!)
	-- * In combat (or if no food): uses Healing Potions (and Healing Crystals only on critical <25% HP; NEVER consumes LifeCrystal!)
	local function isPlayerInCombat()
		local srvNow = Workspace:GetServerTimeNow()
		local enemyUntil = tonumber(LocalPlayer:GetAttribute("EnemyCombatUntil")) or 0
		local playerUntil = tonumber(LocalPlayer:GetAttribute("PlayerCombatUntil")) or 0
		return srvNow < enemyUntil or srvNow < playerUntil or LocalPlayer:GetAttribute("AntiCrystalSince") ~= nil
	end
	ClientCtx.isPlayerInCombat = isPlayerInCombat

	local lastHealConsumableUntil = 0

	function ClientCtx.useBestHealConsumable(hpPct)
		local inv = LS.ps("InventoryState")
		local idata = LS.shared("ItemData")
		local itemsDef = idata and idata.Items or {}
		local rem = LS.getRemotes()
		if not (inv and type(inv.items) == "table" and rem and rem.InventoryRequest) then
			return false, nil
		end

		local now = os.clock()
		local pct = tonumber(hpPct) or 100
		local inCombat = isPlayerInCombat()
		local bestFood, bestFoodDef, bestFoodRegen = nil, nil, -1
		local bestPot, bestPotDef, bestPotRegen = nil, nil, -1
		local bestCrystal, bestCrystalDef, bestCrystalHeal = nil, nil, -1

		for _, item in ipairs(inv.items) do
			if type(item) == "table" and item.uid and item.id ~= "LifeCrystal" then
				local def = itemsDef[item.id]
				if type(def) == "table" and def.life ~= true and def.revive ~= true then
					local regen = tonumber(def.regen) or 0
					local cHeal = tonumber(def.crystalHeal) or 0
					if def.food == true and regen > 0 then
						-- Spare GrilledCarp (+8 FishingLuck buff) for fishing unless no other heal exists
						if item.id ~= "GrilledCarp" and regen > bestFoodRegen then
							bestFood, bestFoodDef, bestFoodRegen = item, def, regen
						end
					elseif def.crystal ~= nil and cHeal > 0 then
						if cHeal > bestCrystalHeal then
							bestCrystal, bestCrystalDef, bestCrystalHeal = item, def, cHeal
						end
					elseif (def.kind == "Consumable" or def.liquid ~= nil) and regen > 0 then
						if regen > bestPotRegen then
							bestPot, bestPotDef, bestPotRegen = item, def, regen
						end
					elseif def.kind == "Consumable" then
						local nameStr = tostring(def.name or item.id or ""):lower()
						if (nameStr:find("heal", 1, true) or nameStr:find("potion", 1, true)) and not nameStr:find("mana", 1, true) and not nameStr:find("stamina", 1, true) then
							if bestPot == nil then
								bestPot, bestPotDef, bestPotRegen = item, def, 1
							end
						end
					end
				end
			end
		end

		-- Emergency instant crystal bypasses HoT cooldown at <=25% HP
		if pct <= 25 and bestCrystal then
			pcall(rem.InventoryRequest.FireServer, rem.InventoryRequest, "Use", bestCrystal.uid)
			lastHealConsumableUntil = now + 2.5
			return true, bestCrystal.id
		end

		-- Respect active HoT regenTime (e.g. 8s for HealingPotion) so we never spam-burn multiple potions back-to-back
		if now < lastHealConsumableUntil then
			return false, nil
		end
		-- Don't start a 1.5s potion drink animation right before an incoming parry window (non-emergency HP > 25%)
		local pe = ClientCtx.PE
		if inCombat and pct > 25 and pe and S.parry and S.parry.enabled and type(pe.nextIncomingThreatEta) == "function" then
			if pe.nextIncomingThreatEta() <= 0.85 then
				return false, nil
			end
		end

		local pick, pickDef = nil, nil
		if not inCombat and bestFood then
			pick, pickDef = bestFood, bestFoodDef
		elseif bestPot then
			pick, pickDef = bestPot, bestPotDef
		end
		if pick then
			pcall(rem.InventoryRequest.FireServer, rem.InventoryRequest, "Use", pick.uid)
			local rTime = tonumber(pickDef and pickDef.regenTime) or 8.0
			lastHealConsumableUntil = now + math.max(3.0, rTime + 0.5)
			return true, pick.id
		end
		return false, nil
	end

	-- ========================================================================
	-- 3. SAFE AUTO SPRINT, AUTO POTION/FOOD & CHARACTER ENHANCEMENTS (NO WALKSPEED WRITE!)
	-- ========================================================================
	local lastSprintAt = 0
	local lastPotionAt = 0
	local function triggerOfficialSprintToggle()
		local pgui = LocalPlayer:FindFirstChild("PlayerGui")
		local hud = pgui and pgui:FindFirstChild("HUD")
		local tb = hud and hud:FindFirstChild("TouchButtons")
		local btn = tb and tb:FindFirstChild("SprintButton")
		if btn then
			if type(firesignal) == "function" then
				local ok = pcall(firesignal, btn.Activated)
				if ok then return true end
			end
			if type(getconnections) == "function" then
				local ok, list = pcall(getconnections, btn.Activated)
				if ok and type(list) == "table" and #list > 0 then
					for _, conn in ipairs(list) do
						pcall(function() conn:Fire() end)
					end
					return true
				end
			end
		end
		return false
	end

	spawnLoop("CharacterAssist", function()
		if not isLocalAlive() then task.wait(0.4); return end
		local ch = getChar()
		local hum = getHum(ch)
		local rem = LS.getRemotes()

		-- Auto Sprint via official HUD SprintButton.Activated (lets CombatClient update flag_10 + state.wsWrote + WalkSpeed=25.6 safely!)
		if S.player.autoSprint and hum then
			local isSprinting = LocalPlayer:GetAttribute("Sprinting") == true
			local busy = ch:GetAttribute("Blocking") == true or ch:GetAttribute("Ragdolled") == true
			local now = os.clock()
			if (not isSprinting) and (not busy) and (now - lastSprintAt) >= 0.35 then
				lastSprintAt = now
				if not triggerOfficialSprintToggle() and rem and rem.CombatRequest then
					pcall(rem.CombatRequest.FireServer, rem.CombatRequest, "Sprint", true)
				end
			end
		end

		-- Auto Heal (Cooked Fish/Food out-of-combat -> Healing Potions in-combat -> Crystal at <25% HP)
		if S.player.autoPotion and hum and hum.MaxHealth > 0 and (os.clock() - lastPotionAt) > 2.5 then
			local pct = (hum.Health / hum.MaxHealth) * 100
			if pct <= (tonumber(S.player.potionHpPct) or 45) then
				local used = ClientCtx.useBestHealConsumable(pct)
				if used then
					lastPotionAt = os.clock()
				end
			end
		end

		-- Camera & Lighting visuals with clean restore when toggled off
		local cam = Workspace.CurrentCamera
		if cam and math.abs(cam.FieldOfView - (tonumber(S.player.fov) or 70)) > 0.5 then
			cam.FieldOfView = tonumber(S.player.fov) or 70
		end
		if S.player.cameraUnlocked then
			appliedZoom = true
			LocalPlayer.CameraMaxZoomDistance = 120
		elseif appliedZoom then
			appliedZoom = false
			LocalPlayer.CameraMaxZoomDistance = origMaxZoom
		end
		if S.player.fullbright then
			appliedFB = true
			Lighting.Brightness = 2.2
			Lighting.Ambient = Color3.fromRGB(160, 160, 160)
			Lighting.OutdoorAmbient = Color3.fromRGB(160, 160, 160)
		elseif appliedFB then
			appliedFB = false
			Lighting.Brightness = origLight.Brightness
			Lighting.Ambient = origLight.Ambient
			Lighting.OutdoorAmbient = origLight.OutdoorAmbient
		end
		if S.player.noFog then
			appliedFog = true
			Lighting.FogEnd = 100000
		elseif appliedFog then
			appliedFog = false
			Lighting.FogEnd = origLight.FogEnd
		end

		task.wait(0.25)
	end)

	-- Safe Noclip loop (Stepped)
	regConn(RunService.Stepped:Connect(function()
		if not isAliveEpoch() then return end
		if not isNoclipActive() then return end
		local ch = getChar()
		if not ch then return end
		for _, p in ipairs(ch:GetDescendants()) do
			if p:IsA("BasePart") and p.CanCollide then
				p.CanCollide = false
			end
		end
	end))

	-- ========================================================================
	-- 4. BILLBOARD ESP (MOBS, BOSSES, PLAYERS, GATHERING, DROPS)
	-- ========================================================================
	local espHolder = nil
	local espMap = {}
	local function ensureEspHolder()
		if espHolder and espHolder.Parent then return espHolder end
		local f = Instance.new("Folder")
		f.Name = "FluffyEspMarkers"
		f.Parent = Workspace
		espHolder = f
		return f
	end
	local function clearAllEsp()
		for k, v in pairs(espMap) do
			if v.part then pcall(function() v.part:Destroy() end) end
			espMap[k] = nil
		end
		if espHolder then pcall(function() espHolder:Destroy() end); espHolder = nil end
	end
	regCleanup(clearAllEsp)

	local function upsertEsp(key, pos, text, col)
		local entry = espMap[key]
		if not entry then
			local p = Instance.new("Part")
			p.Anchored = true; p.CanCollide = false; p.CanQuery = false; p.CanTouch = false
			p.Transparency = 1; p.Size = Vector3.new(0.2, 0.2, 0.2)
			local bb = Instance.new("BillboardGui")
			bb.Size = UDim2.fromOffset(180, 32)
			bb.AlwaysOnTop = true
			bb.Parent = p
			local lbl = Instance.new("TextLabel")
			lbl.Size = UDim2.fromScale(1, 1)
			lbl.BackgroundTransparency = 1
			lbl.Font = Enum.Font.GothamBold
			lbl.TextSize = 12
			lbl.TextStrokeTransparency = 0.25
			lbl.Parent = bb
			p.Parent = ensureEspHolder()
			entry = { part = p, lbl = lbl }
			espMap[key] = entry
		end
		entry.part.Position = pos
		entry.lbl.Text = text
		entry.lbl.TextColor3 = col
	end

	spawnLoop("EspLoop", function()
		local anyOn = S.esp.mobs or S.esp.bosses or S.esp.players or S.esp.gathering or S.esp.drops
		if not anyOn then
			if next(espMap) or espHolder then clearAllEsp() end
			task.wait(0.4)
			return
		end
		local hrp = getHRP()
		local myPos = hrp and hrp.Position
		local maxD = tonumber(S.esp.maxDist) or 450
		local seen = {}

		if (S.esp.mobs or S.esp.bosses) and myPos then
			for _, h in ipairs(getAllMobs(maxD)) do
				if isMobAlive(h) then
					local boss = isBossModel(h)
					if (boss and S.esp.bosses) or ((not boss) and S.esp.mobs) then
						local cf = getMobCF(h)
						if cf then
							local d = math.round((cf.Position - myPos).Magnitude)
							local hp, maxHp = getMobHP(h)
							local col = boss and Color3.fromRGB(251, 191, 36) or Color3.fromRGB(248, 113, 113)
							seen[h] = true
							upsertEsp(h, cf.Position + Vector3.new(0, 4.5, 0),
								string.format("%s [%d/%d] · %dm", getMobDisplayName(h), math.round(hp), math.round(maxHp), d), col)
						end
					end
				end
			end
		end

		if S.esp.players and myPos then
			for _, pl in ipairs(Players:GetPlayers()) do
				if pl ~= LocalPlayer and pl.Character then
					local ph = pl.Character:FindFirstChild("HumanoidRootPart")
					local phum = pl.Character:FindFirstChildOfClass("Humanoid")
					if ph and phum and phum.Health > 0 then
						local d = math.round((ph.Position - myPos).Magnitude)
						if d <= maxD then
							seen[pl] = true
							upsertEsp(pl, ph.Position + Vector3.new(0, 3.8, 0),
								string.format("%s [%d%%] · %dm", pl.Name, math.round(phum.Health / math.max(phum.MaxHealth, 1) * 100), d),
								Color3.fromRGB(56, 189, 248))
						end
					end
				end
			end
		end

		if S.esp.gathering and myPos then
			local shownNodes = 0
			for _, node in ipairs(CollectionService:GetTagged("GatherNode")) do
				if node:IsA("Model") and node.Parent and node:GetAttribute("Depleted") ~= true then
					local pv = node:GetPivot()
					local d = math.round((pv.Position - myPos).Magnitude)
					if d <= maxD then
						shownNodes = shownNodes + 1
						seen[node] = true
						upsertEsp(node, pv.Position + Vector3.new(0, 3.5, 0),
							string.format("%s · %dm", tostring(node:GetAttribute("Node") or node.Name), d),
							Color3.fromRGB(52, 211, 153))
						if shownNodes >= 40 then break end
					end
				end
			end
		end

		if S.esp.drops and myPos then
			for _, fn in ipairs({ "GroundItems", "RareDrops" }) do
				local f = Workspace:FindFirstChild(fn)
				if f then
					for _, it in ipairs(f:GetChildren()) do
						local pos = it:IsA("BasePart") and it.Position or (it:IsA("Model") and it:GetPivot().Position)
						if pos then
							local d = math.round((pos - myPos).Magnitude)
							if d <= maxD then
								seen[it] = true
								upsertEsp(it, pos + Vector3.new(0, 2, 0),
									string.format("%s · %dm", it.Name, d), Color3.fromRGB(190, 242, 100))
							end
						end
					end
				end
			end
		end

		for k, entry in pairs(espMap) do
			if not seen[k] then
				if entry.part then pcall(function() entry.part:Destroy() end) end
				espMap[k] = nil
			end
		end
		task.wait(0.18)
	end)

	-- ========================================================================
	-- 5. MULTI-ACCOUNT LOW-POWER ENGINE (SMART 3D OFF, FPS CAP, POTATO & AFK)
	-- ========================================================================
	local perfState = {
		threeDOff     = false,
		fpsCap        = 0,
		windowFocused = true,
		potatoActive  = false,
	}
	ClientCtx.PerfState = perfState

	if type(iswindowactive) == "function" then
		local okA, act = pcall(iswindowactive)
		if okA and type(act) == "boolean" then
			perfState.windowFocused = act
		end
	end

	local applied3dOff = false
	local appliedFpsCap = nil
	local appliedPotato = false
	local origPotatoLight = nil
	local origPotatoTerrain = nil
	local origPostFx = setmetatable({}, { __mode = "k" })
	local origWorldVfx = setmetatable({}, { __mode = "k" })
	local overlayGui, overlayTitle, overlayBody, overlaySub = nil, nil, nil, nil

	local function ensureLowPowerOverlay()
		if overlayGui and overlayGui.Parent then return overlayGui end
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
		sg.Name = "ClientLowPowerOverlay"
		sg.ResetOnSpawn = false
		sg.IgnoreGuiInset = true
		sg.DisplayOrder = 50
		pcall(function() sg:SetAttribute("FluffyOwner", "LinkStart") end)
		sg.Parent = parent

		local bg = Instance.new("Frame")
		bg.Size = UDim2.fromScale(1, 1)
		bg.BackgroundColor3 = Color3.fromRGB(12, 13, 17)
		bg.BorderSizePixel = 0
		bg.Parent = sg

		local card = Instance.new("Frame")
		card.Size = UDim2.fromOffset(420, 190)
		card.AnchorPoint = Vector2.new(0.5, 0.5)
		card.Position = UDim2.fromScale(0.5, 0.5)
		card.BackgroundColor3 = Color3.fromRGB(20, 22, 28)
		card.BorderSizePixel = 0
		card.Parent = bg
		Instance.new("UICorner", card).CornerRadius = UDim.new(0, 10)
		local stroke = Instance.new("UIStroke", card)
		stroke.Color = Color3.fromRGB(52, 58, 70)

		local title = Instance.new("TextLabel")
		title.Size = UDim2.new(1, -24, 0, 28)
		title.Position = UDim2.fromOffset(12, 14)
		title.BackgroundTransparency = 1
		title.Font = Enum.Font.GothamBold
		title.TextSize = 16
		title.TextColor3 = Color3.fromRGB(163, 230, 53)
		title.Text = "FLUFFY · LOW-POWER AFK"
		title.Parent = card

		local body = Instance.new("TextLabel")
		body.Size = UDim2.new(1, -24, 0, 54)
		body.Position = UDim2.fromOffset(12, 46)
		body.BackgroundTransparency = 1
		body.Font = Enum.Font.GothamMedium
		body.TextSize = 13
		body.TextColor3 = Color3.fromRGB(235, 238, 244)
		body.TextWrapped = true
		body.Text = "3D Rendering paused to save GPU & RAM."
		body.Parent = card

		local sub = Instance.new("TextLabel")
		sub.Size = UDim2.new(1, -24, 0, 36)
		sub.Position = UDim2.fromOffset(12, 102)
		sub.BackgroundTransparency = 1
		sub.Font = Enum.Font.Gotham
		sub.TextSize = 12
		sub.TextColor3 = Color3.fromRGB(154, 160, 174)
		sub.TextWrapped = true
		sub.Text = "Press RightShift for Hub Menu"
		sub.Parent = card

		local btn = Instance.new("TextButton")
		btn.Size = UDim2.fromOffset(170, 30)
		btn.AnchorPoint = Vector2.new(0.5, 1)
		btn.Position = UDim2.new(0.5, 0, 1, -14)
		btn.BackgroundColor3 = Color3.fromRGB(38, 44, 56)
		btn.Font = Enum.Font.GothamBold
		btn.TextSize = 12
		btn.TextColor3 = Color3.fromRGB(240, 242, 246)
		btn.Text = "Restore 3D View"
		btn.AutoButtonColor = true
		btn.BorderSizePixel = 0
		btn.Parent = card
		Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 6)
		btn.MouseButton1Click:Connect(function()
			S.perf.disable3d = false
			local lib = ClientCtx.Library
			if lib and lib.Toggles and lib.Toggles.PerfDisable3d then
				pcall(lib.Toggles.PerfDisable3d.SetValue, lib.Toggles.PerfDisable3d, false)
			end
			if type(ClientCtx.syncLowPower) == "function" then
				ClientCtx.syncLowPower()
			end
		end)

		overlayGui, overlayTitle, overlayBody, overlaySub = sg, title, body, sub
		return sg
	end

	local function isVfxClass(inst)
		return inst:IsA("ParticleEmitter") or inst:IsA("Trail") or inst:IsA("Beam")
			or inst:IsA("Fire") or inst:IsA("Smoke") or inst:IsA("Sparkles")
	end

	local function applyPotatoGraphics(enable)
		if enable and not appliedPotato then
			appliedPotato = true
			perfState.potatoActive = true
			pcall(function()
				origPotatoLight = { GlobalShadows = Lighting.GlobalShadows }
				Lighting.GlobalShadows = false
				for _, ch in ipairs(Lighting:GetChildren()) do
					if ch:IsA("PostEffect") then
						origPostFx[ch] = ch.Enabled
						ch.Enabled = false
					end
				end
				local ter = Workspace:FindFirstChildOfClass("Terrain")
				if ter then
					origPotatoTerrain = {
						WaterWaveSize = ter.WaterWaveSize,
						WaterWaveSpeed = ter.WaterWaveSpeed,
						WaterReflectance = ter.WaterReflectance,
						WaterTransparency = ter.WaterTransparency,
					}
					ter.WaterWaveSize = 0
					ter.WaterWaveSpeed = 0
					ter.WaterReflectance = 0
					ter.WaterTransparency = 0
				end
				local myChar = getChar()
				for _, inst in ipairs(Workspace:GetDescendants()) do
					if isVfxClass(inst) then
						local skip = (myChar and inst:IsDescendantOf(myChar))
							or (espHolder and inst:IsDescendantOf(espHolder))
						if not skip and inst.Enabled == true then
							origWorldVfx[inst] = true
							inst.Enabled = false
						end
					end
				end
			end)
		elseif (not enable) and appliedPotato then
			appliedPotato = false
			perfState.potatoActive = false
			pcall(function()
				if origPotatoLight then
					Lighting.GlobalShadows = origPotatoLight.GlobalShadows
					origPotatoLight = nil
				end
				for fx, wasOn in pairs(origPostFx) do
					if fx and fx.Parent then pcall(function() fx.Enabled = wasOn end) end
					origPostFx[fx] = nil
				end
				if origPotatoTerrain then
					local ter = Workspace:FindFirstChildOfClass("Terrain")
					if ter then
						ter.WaterWaveSize = origPotatoTerrain.WaterWaveSize
						ter.WaterWaveSpeed = origPotatoTerrain.WaterWaveSpeed
						ter.WaterReflectance = origPotatoTerrain.WaterReflectance
						ter.WaterTransparency = origPotatoTerrain.WaterTransparency
					end
					origPotatoTerrain = nil
				end
				for vfx, wasOn in pairs(origWorldVfx) do
					if vfx and vfx.Parent then pcall(function() vfx.Enabled = wasOn end) end
					origWorldVfx[vfx] = nil
				end
			end)
		end
	end

	local function updateLowPowerOverlayText()
		if not (overlayGui and overlayGui.Enabled and overlayTitle and overlayBody and overlaySub) then return end
		local pName = S.ui.hideName and "Hidden" or tostring(LocalPlayer.Name)
		local lv = tonumber(LocalPlayer:GetAttribute("Level")) or 1
		local col = tonumber(LocalPlayer:GetAttribute("Col")) or 0
		local fProf = tonumber(LocalPlayer:GetAttribute("FishingSkill")) or 0
		local cProf = tonumber(LocalPlayer:GetAttribute("CookingSkill")) or 0
		local fs = ClientCtx.FishState
		local line1
		if S.fish.enabled and fs then
			line1 = ("Fish: %s | Catches: %d (%d/hr) | Perf: %d | 2x: %d"):format(
				tostring(fs.status or "Idle"), fs.catches or 0, fs.fishPerHour or 0, fs.perfects or 0, fs.doubles or 0
			)
		elseif S.level.enabled and ClientCtx.Leveler then
			line1 = ("Leveler: %s | Target: %s"):format(tostring(ClientCtx.Leveler.status or "Idle"), tostring(ClientCtx.Leveler.targetText or "-"))
		else
			line1 = "Status: Running in Low-Power Mode (3D Rendering OFF)"
		end
		overlayTitle.Text = ("FLUFFY · %s (Lv.%d · %d Col)"):format(pName, lv, col)
		overlayBody.Text = line1
		overlaySub.Text = ("Fish Lv.%d · Cook Lv.%d · Blue Carp: %d · Hearts: %d · FPS Cap: %s"):format(
			fProf, cProf, (fs and fs.blueCarps) or 0, (fs and fs.cardinals) or 0,
			perfState.fpsCap > 0 and tostring(perfState.fpsCap) or "Default"
		)
	end

	local function syncLowPower()
		if not isAliveEpoch() then return end
		local lp = S.perf
		if type(lp) ~= "table" then return end

		local active = (lp.lowPower == true)
		local want3dOff = active and (lp.disable3d == true) and ((lp.disable3dBgOnly ~= true) or (not perfState.windowFocused))
		if want3dOff ~= applied3dOff then
			applied3dOff = want3dOff
			perfState.threeDOff = want3dOff
			pcall(RunService.Set3dRenderingEnabled, RunService, not want3dOff)
		end

		local wantFps = nil
		if active and lp.fpsCapEnabled == true then
			if perfState.windowFocused then
				wantFps = math.clamp(math.floor(tonumber(lp.fpsFocused) or 60), 15, 240)
			else
				wantFps = math.clamp(math.floor(tonumber(lp.fpsBackground) or 20), 15, 120)
			end
		end
		if type(setfpscap) == "function" then
			if wantFps and wantFps ~= appliedFpsCap then
				appliedFpsCap = wantFps
				perfState.fpsCap = wantFps
				pcall(setfpscap, wantFps)
			elseif (not wantFps) and appliedFpsCap ~= nil then
				local restoreFps = math.max(60, math.floor(tonumber(lp.fpsFocused) or 60))
				appliedFpsCap = nil
				perfState.fpsCap = 0
				pcall(setfpscap, restoreFps)
			end
		else
			perfState.fpsCap = 0
		end

		applyPotatoGraphics(active and lp.potatoGraphics == true)

		local wantOverlay = active and (lp.blackOverlay == true) and applied3dOff
		if wantOverlay then
			local sg = ensureLowPowerOverlay()
			if sg then
				sg.Enabled = true
				updateLowPowerOverlayText()
			end
		elseif overlayGui and overlayGui.Parent then
			overlayGui.Enabled = false
		end
	end
	ClientCtx.syncLowPower = syncLowPower

	regConn(UserInputService.WindowFocused:Connect(function()
		if not isAliveEpoch() then return end
		perfState.windowFocused = true
		syncLowPower()
	end))
	regConn(UserInputService.WindowFocusReleased:Connect(function()
		if not isAliveEpoch() then return end
		perfState.windowFocused = false
		syncLowPower()
	end))

	regCleanup(function()
		if applied3dOff then
			applied3dOff = false
			pcall(RunService.Set3dRenderingEnabled, RunService, true)
		end
		if appliedFpsCap ~= nil and type(setfpscap) == "function" then
			local restoreFps = math.max(60, math.floor(tonumber(S.perf and S.perf.fpsFocused) or 60))
			appliedFpsCap = nil
			pcall(setfpscap, restoreFps)
		end
		applyPotatoGraphics(false)
		if overlayGui then pcall(function() overlayGui:Destroy() end); overlayGui = nil end
	end)

	spawnLoop("PerfSaverLoop", function()
		if type(iswindowactive) == "function" then
			local okA, act = pcall(iswindowactive)
			if okA and type(act) == "boolean" then
				perfState.windowFocused = act
			end
		end
		syncLowPower()
		task.wait(0.75)
	end)
end)() end
