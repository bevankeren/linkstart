-- ============================================================================
-- FLUFFY (LINK START) — 08 ANTI-DETECT GUARDS, CHARACTER ENHANCEMENTS & ESP
-- ============================================================================
do
	local Players           = game:GetService("Players")
	local RunService        = game:GetService("RunService")
	local Workspace         = game:GetService("Workspace")
	local Lighting          = game:GetService("Lighting")
	local VirtualUser       = game:GetService("VirtualUser")
	local CollectionService = game:GetService("CollectionService")
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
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
	-- 2. STAFF & PLAYER PROXIMITY GUARDS (Uses ReplicatedStorage.Shared.Admins)
	-- ========================================================================
	local function isStaffPlayer(pl)
		if not pl or pl == LocalPlayer then return false end
		local adm = LS.shared("Admins")
		if adm then
			if adm.allowedAttribute and pl:GetAttribute(adm.allowedAttribute) == true then return true end
			if type(adm.Ids) == "table" and table.find(adm.Ids, pl.UserId) then return true end
			if type(adm.ModeratorIds) == "table" and table.find(adm.ModeratorIds, pl.UserId) then return true end
		end
		if pl:GetAttribute("GameMaster") == true or pl:GetAttribute("Staff") == true then return true end
		return false
	end

	local lastStaffAlertAt = -10
	spawnLoop("SafetyGuards", function()
		local combat = ClientCtx.Combat
		local hrp = getHRP()
		local staffFound, nearPlayer = nil, nil

		for _, pl in ipairs(Players:GetPlayers()) do
			if pl ~= LocalPlayer then
				if S.guard.staffGuard and isStaffPlayer(pl) then
					staffFound = pl.Name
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
			combat.staffGuardPaused = (staffFound ~= nil and S.guard.staffAction == "Pause")
			combat.playerGuardPaused = (nearPlayer ~= nil)
		end

		if staffFound and (os.clock() - lastStaffAlertAt) > 15 then
			lastStaffAlertAt = os.clock()
			cancelMove()
			notify("Staff Guard", "Staff detected: " .. tostring(staffFound), 5)
			if type(ClientCtx.sendWebhook) == "function" then
				ClientCtx.sendWebhook("Staff Detected", "Player: " .. tostring(staffFound), 16007990)
			end
			if S.guard.staffAction == "Hop" and type(ClientCtx.hopServer) == "function" then
				ClientCtx.hopServer()
			end
		end

		task.wait(0.8)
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

	-- ========================================================================
	-- 3. SAFE AUTO SPRINT, AUTO POTION & CHARACTER ENHANCEMENTS (NO WALKSPEED WRITE!)
	-- ========================================================================
	local lastSprintSent = nil
	local lastPotionAt = 0
	spawnLoop("CharacterAssist", function()
		if not isLocalAlive() then task.wait(0.4); return end
		local ch = getChar()
		local hum = getHum(ch)
		local rem = LS.getRemotes()

		-- Auto Sprint via official CombatRequest("Sprint", true) so WalkSpeed stays synced with state.wsWrote!
		if S.player.autoSprint and rem and rem.CombatRequest then
			local moving = hum and hum.MoveDirection.Magnitude > 0.1
			local want = moving and (ch:GetAttribute("Sprinting") ~= true)
			if want and lastSprintSent ~= true then
				lastSprintSent = true
				pcall(rem.CombatRequest.FireServer, rem.CombatRequest, "Sprint", true)
			elseif (not moving) and lastSprintSent == true then
				lastSprintSent = false
			end
		end

		-- Auto Potion based on Humanoid Health % (uses ItemData.Items for exact Consumable check)
		if S.player.autoPotion and hum and hum.MaxHealth > 0 and (os.clock() - lastPotionAt) > 2.5 then
			local pct = (hum.Health / hum.MaxHealth) * 100
			if pct <= (tonumber(S.player.potionHpPct) or 45) then
				local inv = LS.ps("InventoryState")
				local idata = LS.shared("ItemData")
				local itemsDef = idata and idata.Items or {}
				if inv and type(inv.items) == "table" and rem and rem.InventoryRequest then
					for _, item in ipairs(inv.items) do
						local def = itemsDef[item.id]
						local isConsumable = (def and def.kind == "Consumable") or false
						local nameStr = tostring((def and def.name) or item.id or ""):lower()
						if (isConsumable or nameStr:find("potion", 1, true)) and (nameStr:find("heal", 1, true) or nameStr:find("potion", 1, true) or nameStr:find("hp", 1, true)) then
							lastPotionAt = os.clock()
							pcall(rem.InventoryRequest.FireServer, rem.InventoryRequest, "Use", item.uid)
							break
						end
					end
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
end
