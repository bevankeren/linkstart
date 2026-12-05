-- ============================================================================
-- FLUFFY (LINK START) — 10 UI BUILDER (10-TAB UX, STATUS & SAVEMANAGER)
-- ============================================================================
do
	_G.__ClientPreUIId = type(getthreadidentity) == "function" and getthreadidentity() or -1
	if type(setthreadidentity) == "function" then
		pcall(setthreadidentity, 8)
	end
	_G.__ClientUIErr = nil

	local okUI, errUI = xpcall(function()
		local Players     = game:GetService("Players")
		local RunService  = game:GetService("RunService")
		local LocalPlayer = Players.LocalPlayer

		local Library     = ClientCtx.Library
		local SaveManager = ClientCtx.SaveManager
		local S, LS, PE   = ClientCtx.S, ClientCtx.LS, ClientCtx.PE
		local THEMES      = ClientCtx.THEMES
		local applyTheme  = ClientCtx.applyTheme
		local isAliveEpoch= ClientCtx.isAliveEpoch
		local spawnLoop   = ClientCtx.spawnLoop
		local getPingSec  = ClientCtx.getPingSec
		local notify      = ClientCtx.notify

		local uiReady = false
		local function notifyToggle(title, enabled, onText)
			if not uiReady then return end
			notify(title, enabled and (onText or "Enabled.") or "Disabled.", 2.2)
		end

		local ui = {}

		local curFps = 60
		if ClientCtx.UIFpsConnection then ClientCtx.UIFpsConnection:Disconnect() end
		ClientCtx.UIFpsConnection = ClientCtx.regConn(RunService.RenderStepped:Connect(function(dt)
			if dt > 0.001 then
				curFps = curFps * 0.9 + (1 / dt) * 0.1
			end
		end))

		local isFreeEdition = (ClientCtx.AllowInstaKill == false) or (ClientCtx.Edition == "Free")
		local editionBadge  = isFreeEdition and ("v" .. S.version .. " Free") or ("v" .. S.version)
		local brandLogo = type(ClientCtx.resolveBrandLogo) == "function" and ClientCtx.resolveBrandLogo(false) or nil

		local Window = Library:CreateWindow({
			Title                  = "Fluffy",
			Icon                   = brandLogo,
			IconSize               = UDim2.fromOffset(30, 30),
			Version                = isFreeEdition and "Link Start Free" or "Link Start",
			TabLayout              = "Side",
			Username               = true,
			AdaptiveColumns        = true,
			ScriptStatus           = true,
			ScriptHeartbeatTimeout = 12,
			GlobalSearch           = true,
			Badge                  = editionBadge,
			FooterLeft             = "RightShift · Menu    Ctrl+K · Search",
			FooterRight            = editionBadge,
			Size                   = UDim2.fromOffset(760, 505),
			SideTabsWidth          = 152,
			Center                 = true,
			AutoShow               = true,
			CornerRadius           = 10,
			ToggleButtonIcon       = brandLogo or "layout-grid",
			Resizable              = true,
			NotifySide             = S.ui.notifySide or "Right",
			ToggleKeybind          = Enum.KeyCode.RightShift,
		})
		ClientCtx.Window = Window
		applyTheme(S.ui.theme)
		if type(ClientCtx.styleBrandLogoImages) == "function" then
			if brandLogo then
				ClientCtx.styleBrandLogoImages(brandLogo)
			elseif type(ClientCtx.resolveBrandLogo) == "function" then
				task.spawn(function()
					local fetched = ClientCtx.resolveBrandLogo(true)
					if fetched and isAliveEpoch() then ClientCtx.styleBrandLogoImages(fetched) end
				end)
			end
		end

		if Library.ScreenGui then
			pcall(function() Library.ScreenGui:SetAttribute("FluffyOwner", "LinkStart") end)
		end
		pcall(function() Window:SetScriptStatus("Ready", "LinkStart") end)

		local origNameLabels = {}
		local function applyHideName(on)
			S.ui.hideName = on and true or false
			local gui = Library and Library.ScreenGui
			local pName = type(LocalPlayer.Name) == "string" and LocalPlayer.Name or ""
			local pDisp = type(LocalPlayer.DisplayName) == "string" and LocalPlayer.DisplayName or ""
			if (pName ~= "" or pDisp ~= "") and gui and type(gui.GetDescendants) == "function" then
				local ok, desc = pcall(gui.GetDescendants, gui)
				if ok and type(desc) == "table" then
					for _, obj in ipairs(desc) do
						if obj:IsA("TextLabel") then
							local cur = obj.Text
							if on then
								if (pName ~= "" and cur:find(pName, 1, true)) or (pDisp ~= "" and cur:find(pDisp, 1, true)) then
									if origNameLabels[obj] == nil then origNameLabels[obj] = cur end
									local masked = cur
									if pDisp ~= "" then masked = masked:gsub(pDisp, "Hidden") end
									if pName ~= "" then masked = masked:gsub(pName, "Hidden") end
									obj.Text = masked
								end
							elseif origNameLabels[obj] ~= nil then
								obj.Text = origNameLabels[obj]
								origNameLabels[obj] = nil
							end
						end
					end
				end
			end
		end

		local function bindMulti(box, id, text, tbl, key, keysOrder, tooltip)
			local values, defaults = {}, {}
			for _, k in ipairs(keysOrder) do
				table.insert(values, k)
				if tbl[key][k] == true then table.insert(defaults, k) end
			end
			local ready = false
			local opt = box:AddDropdown(id, {
				Text = text, Values = values, Default = defaults, Multi = true, Tooltip = tooltip,
				Callback = function(selected)
					if not ready or type(selected) ~= "table" then return end
					for _, k in ipairs(keysOrder) do
						tbl[key][k] = (selected[k] == true)
					end
				end,
			})
			ready = true
			return opt
		end

		-- Dynamic Mob & Zone lists from live game
		local zoneNames = ClientCtx.getSpawnZoneNames()
		local mobNames = {}
		do
			local md = LS.shared("MobData")
			if type(md) == "table" then
				for k, v in pairs(md) do
					if type(k) == "string" and type(v) == "table" and v.attacks then
						table.insert(mobNames, k)
					end
				end
			end
			table.sort(mobNames)
			if #mobNames == 0 then mobNames = { "FrenzyBoar", "Wolf", "TruffleMole", "RuinKoboldTrooper" } end
		end

		local catCombat   = Window:AddCategory("Combat")
		local catWorld    = Window:AddCategory("World")
		local catPlayer   = Window:AddCategory("Player")
		local catSettings = Window:AddCategory("Settings")

		-- ====================================================================
		-- 1. COMBAT -> FARM
		-- ====================================================================
		do
			local tab = catCombat:AddTab("Farm", "sword", "Mob targeting, positioning & rotation")
			local gbL = tab:AddLeftGroupbox("Target & Position")
			local gbR = tab:AddRightGroupbox("Combat Rotation")

			local tgFarm = gbL:AddToggle("FarmEnabled", {
				Text = "Auto Farm", Default = S.farm.enabled,
				Tooltip = "Smoothly engages mobs via MobState & CombatRequest",
				Callback = function(v)
					S.farm.enabled = v
					if not v then ClientCtx.cancelMove() end
					notifyToggle("Auto Farm", v)
				end,
			})
			ClientCtx.Toggles.FarmEnabled = tgFarm
			tgFarm:AddKeyPicker("FarmKey", { Default = "None", Mode = "Toggle", Text = "Auto Farm", Callback = function(v) tgFarm:SetValue(v) end })

			local ddMode = gbL:AddDropdown("FarmMode", {
				Text = "Target Mode", Default = S.farm.mode,
				Values = { "Nearest Mob", "Selected Mob", "Spawn Zone", "Boss Priority" },
				Callback = function(v) S.farm.mode = v end,
			})

			local depMob = gbL:AddDependencyBox()
			depMob:AddDropdown("FarmMobFilter", {
				Text = "Select Mobs", Values = mobNames, Multi = true, Default = {},
				Callback = function(sel)
					table.clear(S.farm.selectedMobs)
					if type(sel) == "table" then
						for k, on in pairs(sel) do if on then S.farm.selectedMobs[k] = true end end
					end
				end,
			})
			depMob:SetupDependencies({ { ddMode, "Selected Mob" } })

			local depZone = gbL:AddDependencyBox()
			depZone:AddDropdown("FarmZoneSelect", {
				Text = "Spawn Zone", Values = zoneNames, Default = S.farm.selectedZone,
				Callback = function(v) S.farm.selectedZone = v end,
			})
			depZone:SetupDependencies({ { ddMode, "Spawn Zone" } })

			gbL:AddDropdown("FarmPosMode", {
				Text = "Position Mode", Default = S.farm.positionMode,
				Values = { "Behind", "Orbit", "Front", "Above" },
				Callback = function(v) S.farm.positionMode = v end,
			})
			gbL:AddSlider("FarmDist", { Text = "Attack Distance", Default = S.farm.attackDist, Min = 2, Max = 14, Rounding = 1, Suffix = "m", Callback = function(v) S.farm.attackDist = v end })
			gbL:AddSlider("FarmRange", { Text = "Scan Range", Default = S.farm.maxRange, Min = 40, Max = 450, Rounding = 0, Suffix = "m", Callback = function(v) S.farm.maxRange = v end })

			gbR:AddToggle("FarmAutoAtk", { Text = "Auto Attack", Default = S.farm.autoAttack, Callback = function(v) S.farm.autoAttack = v end })
			gbR:AddToggle("FarmAutoCombo", { Text = "Full Combo Chain", Default = S.farm.autoCombo, Callback = function(v) S.farm.autoCombo = v end })
			gbR:AddToggle("FarmAutoHeavy", { Text = "Heavy Finisher", Default = S.farm.autoHeavy, Callback = function(v) S.farm.autoHeavy = v end })
			gbR:AddToggle("FarmAutoSkills", { Text = "Auto Weapon Skills", Default = S.farm.autoSkills, Callback = function(v) S.farm.autoSkills = v end })
			bindMulti(gbR, "FarmSkillSlots", "Skill Slots", S.farm, "skillSlots", { "1", "2", "3", "4", "5", "6" })
			gbR:AddToggle("FarmAutoUnsheathe", { Text = "Auto Unsheathe", Default = S.farm.autoUnsheathe, Callback = function(v) S.farm.autoUnsheathe = v end })
			gbR:AddToggle("FarmCollectDrops", { Text = "Auto Collect Drops", Default = S.farm.autoCollectDrops, Callback = function(v) S.farm.autoCollectDrops = v end })
			gbR:AddToggle("FarmSmoothGlide", { Text = "Smooth Anti-Detect Glide", Default = S.farm.useSmoothGlide, Callback = function(v) S.farm.useSmoothGlide = v end })
		end

		-- ====================================================================
		-- 2. COMBAT -> PARRY (UNIVERSAL AP + ALL ANIM IDs + HITBOXES)
		-- ====================================================================
		do
			local tab = catCombat:AddTab("Parry", "shield", "Universal Auto Parry, All Anims & Hitboxes")
			local gbL = tab:AddLeftGroupbox("Auto Parry & Dodge")
			local gbR = tab:AddRightGroupbox("Timing, Hitboxes & Telemetry")

			local tgParry = gbL:AddToggle("ParryEnabled", {
				Text = "Auto Parry / Dodge", Default = S.parry.enabled,
				Tooltip = "Supports MobData telegraphs, AoEs, Projectiles, SkillData & ALL Animation IDs",
				Callback = function(v)
					S.parry.enabled = v
					notifyToggle("Auto Parry", v)
				end,
			})
			ClientCtx.Toggles.ParryEnabled = tgParry
			tgParry:AddKeyPicker("ParryKey", { Default = "None", Mode = "Toggle", Text = "Auto Parry", Callback = function(v) tgParry:SetValue(v) end })

			gbL:AddDropdown("ParryMode", {
				Text = "Defense Mode", Default = S.parry.mode,
				Values = { "Smart (Parry+Dodge)", "Parry Only", "Dodge Only", "Block Then Dodge" },
				Callback = function(v) S.parry.mode = v end,
			})
			gbL:AddToggle("ParryAllAnims", { Text = "Support ALL Animation IDs", Default = S.parry.supportAllAnims, Tooltip = "Hooks Animator.AnimationPlayed globally with dynamic timing fallback", Callback = function(v) S.parry.supportAllAnims = v end })
			gbL:AddToggle("ParryAutoLearn", { Text = "Auto-Learn Unknown Anims", Default = S.parry.autoLearn, Callback = function(v) S.parry.autoLearn = v end })
			gbL:AddToggle("ParrySkipFeints", { Text = "Ignore / Cancel Feints", Default = S.parry.skipFeints, Callback = function(v) S.parry.skipFeints = v end })
			gbL:AddToggle("ParrySkipZeroDmg", { Text = "Skip Zero-Damage Roars", Default = S.parry.skipZeroDamage, Tooltip = "Skips non-damaging roars/summons (Roar, LifeforceStalks, Bellow)", Callback = function(v) S.parry.skipZeroDamage = v end })
			gbL:AddToggle("ParryUnblockable", { Text = "Auto Dodge Unblockables", Default = S.parry.dodgeUnblockables, Callback = function(v) S.parry.dodgeUnblockables = v end })
			gbL:AddToggle("ParryAutoClash", { Text = "Auto Clash (Timed)", Default = S.parry.autoClash, Tooltip = "Automatically times ClashPress on Boss & PvP Clashes", Callback = function(v) S.parry.autoClash = v end })
			gbL:AddToggle("ParryAutoPin", { Text = "Auto Pin Escape", Default = S.parry.autoPin, Tooltip = "Automatically mashes ClashPress when pinned", Callback = function(v) S.parry.autoPin = v end })
			gbL:AddToggle("ParryAutoCounter", { Text = "Auto Counter on Parry", Default = S.parry.autoCounter, Callback = function(v) S.parry.autoCounter = v end })
			gbL:AddToggle("ParryFace", { Text = "Face Attacker on Parry", Default = S.parry.faceAttacker, Callback = function(v) S.parry.faceAttacker = v end })
			bindMulti(gbL, "ParrySources", "Threat Sources", S, "parry", { "parryMobs", "parryPlayers", "parryFighters", "parryProjectiles", "parryAoE" })

			gbR:AddSlider("ParryLeadMs", { Text = "Timing Lead", Default = S.parry.leadMs, Min = 0, Max = 160, Rounding = 0, Suffix = "ms", Callback = function(v) S.parry.leadMs = v end })
			gbR:AddSlider("ParryHoldMs", { Text = "Parry Hold", Default = S.parry.holdMs, Min = 120, Max = 350, Rounding = 0, Suffix = "ms", Callback = function(v) S.parry.holdMs = v end })
			gbR:AddSlider("ParryRange", { Text = "Threat Scan Range", Default = S.parry.range, Min = 25, Max = 200, Rounding = 0, Suffix = "m", Callback = function(v) S.parry.range = v end })
			gbR:AddSlider("ParryExtraRange", { Text = "Hitbox Padding", Default = S.parry.extraRange, Min = 0, Max = 12, Rounding = 1, Suffix = "m", Callback = function(v) S.parry.extraRange = v end })
			gbR:AddToggle("ParryPingComp", { Text = "Ping Compensation", Default = S.parry.pingComp, Callback = function(v) S.parry.pingComp = v end })
			gbR:AddToggle("ParryPredictVel", { Text = "Velocity Prediction", Default = S.parry.predictVel, Callback = function(v) S.parry.predictVel = v end })
			gbR:AddToggle("ParryHitboxCheck", { Text = "Hitbox Geometry Check", Default = S.parry.hitboxCheck, Callback = function(v) S.parry.hitboxCheck = v end })
			gbR:AddToggle("ParryShowHitboxes", { Text = "3D Hitbox Visualizer", Default = S.parry.showHitboxes, Callback = function(v) S.parry.showHitboxes = v end })
			gbR:AddToggle("ParryNotify", { Text = "Live Response Notify", Default = S.parry.notifyResponse, Callback = function(v) S.parry.notifyResponse = v end })
			gbR:AddToggle("ParryHud", { Text = "Telemetry HUD Window", Default = S.parry.logHud, Callback = function(v) S.parry.logHud = v end })
			gbR:AddButton({ Text = "Export AP Logs (JSON)", Func = function()
				local ok = PE.saveLogsToFile()
				if type(setclipboard) == "function" then pcall(setclipboard, PE.exportLogsJSON()) end
				notify("AP Telemetry", ok and "Saved JSON + copied to clipboard." or "Copied JSON to clipboard.", 2.5)
			end })
			gbR:AddDivider()
			ui.lblParryStats = gbR:AddLabel("Parry: 0 | Dodge: 0 | Hit: 0 | Ping: 0ms", true)
		end

		-- ====================================================================
		-- 3. COMBAT -> AIM
		-- ====================================================================
		do
			local tab = catCombat:AddTab("Aim", "crosshair", "Target lock & camera assist")
			local gbL = tab:AddLeftGroupbox("Lock & Targeting")
			local gbR = tab:AddRightGroupbox("FOV & Visuals")

			local tgAim = gbL:AddToggle("AimEnabled", { Text = "Aim Lock", Default = S.aim.enabled, Callback = function(v) S.aim.enabled = v; notifyToggle("Aim Lock", v) end })
			tgAim:AddKeyPicker("AimKey", { Default = "RightAlt", Mode = "Toggle", Text = "Aim Lock", Callback = function(v) tgAim:SetValue(v) end })
			gbL:AddDropdown("AimTargetMode", { Text = "Target Filter", Default = S.aim.targetMode, Values = { "Mobs", "Players", "Both" }, Callback = function(v) S.aim.targetMode = v end })
			gbL:AddDropdown("AimMode", { Text = "Lock Mode", Default = S.aim.aimMode, Values = { "Camera + Face", "Face Target", "Camera Lock" }, Callback = function(v) S.aim.aimMode = v end })
			gbL:AddSlider("AimSmooth", { Text = "Smoothness", Default = S.aim.smoothness, Min = 0.05, Max = 1, Rounding = 2, Callback = function(v) S.aim.smoothness = v end })
			gbL:AddSlider("AimMaxDist", { Text = "Max Distance", Default = S.aim.maxDist, Min = 30, Max = 300, Rounding = 0, Suffix = "m", Callback = function(v) S.aim.maxDist = v end })

			gbR:AddSlider("AimFov", { Text = "FOV Radius", Default = S.aim.fov, Min = 40, Max = 600, Rounding = 0, Suffix = "px", Callback = function(v) S.aim.fov = v end })
			gbR:AddToggle("AimShowFov", { Text = "Show FOV Circle", Default = S.aim.showFov, Callback = function(v) S.aim.showFov = v end })
			gbR:AddToggle("AimShowReticle", { Text = "Show Target Reticle", Default = S.aim.showReticle, Callback = function(v) S.aim.showReticle = v end })
			gbR:AddToggle("AimShowTracer", { Text = "Show Tracer", Default = S.aim.showTracer, Callback = function(v) S.aim.showTracer = v end })
		end

		-- ====================================================================
		-- 4. WORLD -> QUESTS
		-- ====================================================================
		do
			local tab = catWorld:AddTab("Quests", "scroll", "Full Auto Quest, objectives & NPC dialogue")
			local gbL = tab:AddLeftGroupbox("Auto Quest Runner")
			local gbR = tab:AddRightGroupbox("Quest Status & Controls")

			local questNames = type(ClientCtx.getQuestDropdownNames) == "function" and ClientCtx.getQuestDropdownNames() or { "Auto (Best Available)" }

			local tgQuest = gbL:AddToggle("QuestEnabled", {
				Text = "Auto Quest", Default = S.quest.enabled,
				Tooltip = "Auto-accepts, glides to objectives (kill/talk/deliver/reach/gather/train), and turns in quests",
				Callback = function(v)
					S.quest.enabled = v
					if not v then ClientCtx.cancelMove() end
					notifyToggle("Auto Quest", v)
				end,
			})
			ClientCtx.Toggles.QuestEnabled = tgQuest
			tgQuest:AddKeyPicker("QuestKey", { Default = "None", Mode = "Toggle", Text = "Auto Quest", Callback = function(v) tgQuest:SetValue(v) end })

			gbL:AddDropdown("QuestSelect", {
				Text = "Target Quest", Default = S.quest.selectedQuest or "Auto (Best Available)",
				Values = questNames,
				Callback = function(v) S.quest.selectedQuest = v end,
			})
			gbL:AddToggle("QuestAutoAccept", { Text = "Auto Accept Quests", Default = S.quest.autoAccept, Callback = function(v) S.quest.autoAccept = v end })
			gbL:AddToggle("QuestAutoTurnIn", { Text = "Auto Turn-In Quests", Default = S.quest.autoTurnIn, Callback = function(v) S.quest.autoTurnIn = v end })
			gbL:AddToggle("QuestAutoDiag", { Text = "Auto Advance Dialogue", Default = S.quest.autoDialogue, Callback = function(v) S.quest.autoDialogue = v end })
			gbL:AddToggle("QuestPreferKill", { Text = "Prefer Kill Quests", Default = S.quest.preferKillQuests, Callback = function(v) S.quest.preferKillQuests = v end })

			ui.lblQuestStatus = gbR:AddLabel("Status: Idle | Active: 0 | Ready: 0", true)
			ui.lblQuestStep   = gbR:AddLabel("Quest: None | Step: -", true)
		end

		-- ====================================================================
		-- 5. WORLD -> GATHER & FISH
		-- ====================================================================
		do
			local tab = catWorld:AddTab("Gather & Fish", "pickaxe", "Perfect-strike gathering & fishing")
			local gbL = tab:AddLeftGroupbox("Gathering")
			local gbR = tab:AddRightGroupbox("Fishing")

			gbL:AddToggle("GatherEnabled", { Text = "Auto Gather", Default = S.gather.enabled, Callback = function(v) S.gather.enabled = v; notifyToggle("Auto Gather", v) end })
			gbL:AddToggle("GatherAutoStrike", { Text = "Perfect Beat Strike", Default = S.gather.autoStrike, Callback = function(v) S.gather.autoStrike = v end })
			gbL:AddToggle("GatherMove", { Text = "Auto Glide to Nodes", Default = S.gather.autoMoveToNode, Callback = function(v) S.gather.autoMoveToNode = v end })
			gbL:AddSlider("GatherBiasMs", { Text = "Strike Timing Bias", Default = S.gather.perfectBiasMs, Min = -80, Max = 80, Rounding = 0, Suffix = "ms", Callback = function(v) S.gather.perfectBiasMs = v end })
			gbL:AddSlider("GatherRange", { Text = "Node Scan Range", Default = S.gather.maxRange, Min = 40, Max = 500, Rounding = 0, Suffix = "m", Callback = function(v) S.gather.maxRange = v end })
			bindMulti(gbL, "GatherSkills", "Gather Skills", S.gather, "selectedSkills", { "Mining", "Lumbering", "Alchemy", "Looting" })
			ui.lblGatherStatus = gbL:AddLabel("Gather: Idle | Nodes: 0 | Strikes: 0", true)

			gbR:AddToggle("FishEnabled", { Text = "Auto Fish", Default = S.fish.enabled, Callback = function(v) S.fish.enabled = v; notifyToggle("Auto Fish", v) end })
			gbR:AddToggle("FishCast", { Text = "Auto Cast", Default = S.fish.autoCast, Callback = function(v) S.fish.autoCast = v end })
			gbR:AddToggle("FishHook", { Text = "Auto Hook on Bite", Default = S.fish.autoHook, Callback = function(v) S.fish.autoHook = v end })
			gbR:AddToggle("FishReel", { Text = "Auto Land Fish", Default = S.fish.autoReel, Callback = function(v) S.fish.autoReel = v end })
			gbR:AddToggle("FishPerfect", { Text = "Perfect Land Flag", Default = S.fish.perfectLand, Callback = function(v) S.fish.perfectLand = v end })
			ui.lblFishStatus = gbR:AddLabel("Fish: Idle | Catches: 0", true)
		end

		-- ====================================================================
		-- 6. WORLD -> TRAVEL
		-- ====================================================================
		do
			local tab = catWorld:AddTab("Travel", "compass", "Smooth glide, zones & floor gates")
			local gbL = tab:AddLeftGroupbox("Zone & Floor Travel")
			local gbR = tab:AddRightGroupbox("Glide & Server")

			gbL:AddDropdown("TravelZone", { Text = "Spawn Zone", Default = S.travel.selectedZone, Values = zoneNames, Callback = function(v) S.travel.selectedZone = v end })
			gbL:AddButton({ Text = "Glide to Spawn Zone", Func = function()
				local zcf = ClientCtx.getSpawnZoneCFrame(S.travel.selectedZone)
				if zcf then
					task.spawn(function() ClientCtx.moveToCFrame(zcf + Vector3.new(0, 4, 0)) end)
					notify("Travel", "Gliding to " .. tostring(S.travel.selectedZone), 2.5)
				end
			end })
			gbL:AddDivider()
			gbL:AddSlider("TravelFloor", { Text = "Floor Number", Default = S.travel.selectedFloor, Min = 1, Max = 10, Rounding = 0, Callback = function(v) S.travel.selectedFloor = v end })
			gbL:AddButton({ Text = "Gate Travel Floor", Func = function() ClientCtx.travelFloor(S.travel.selectedFloor) end })
			gbL:AddDivider()
			gbL:AddButton({ Text = "Glide to Nearest Water", Func = function()
				local cs = game:GetService("CollectionService")
				local hrp = ClientCtx.getHRP()
				if not hrp then return end
				local best, bestD = nil, math.huge
				for _, p in ipairs(cs:GetTagged("Water")) do
					if p:IsA("BasePart") then
						local d = (p.Position - hrp.Position).Magnitude
						if d < bestD then best = p; bestD = d end
					end
				end
				if best then
					task.spawn(function() ClientCtx.moveToCFrame(CFrame.new(best.Position + Vector3.new(0, best.Size.Y * 0.5 + 4, 0))) end)
					notify("Travel", "Gliding to nearest water (" .. math.floor(bestD) .. "m)", 2.5)
				end
			end })
			gbL:AddButton({ Text = "Glide to Daily Board", Func = function()
				local cs = game:GetService("CollectionService")
				local b = cs:GetTagged("DailyBoard")[1]
				if b and b:IsA("PVInstance") then
					task.spawn(function() ClientCtx.moveToCFrame(b:GetPivot() * CFrame.new(0, 2, -5)) end)
					notify("Travel", "Gliding to Daily Board...", 2.5)
				end
			end })

			gbR:AddSlider("GlideSpeed", { Text = "Smooth Glide Speed", Default = S.travel.glideSpeed, Min = 20, Max = 110, Rounding = 0, Suffix = " st/s", Tooltip = "Keep <= 55 st/s to minimize ServerMove rubberbands", Callback = function(v) S.travel.glideSpeed = v; S.ui.glideSpeed = v end })
			gbR:AddToggle("TravelSettle", { Text = "Terrain Ground Clamp", Default = S.travel.autoSettle, Callback = function(v) S.travel.autoSettle = v end })
			gbR:AddButton({ Text = "Stop Active Glide", Func = function() ClientCtx.cancelMove() end })
			gbR:AddDivider()
			gbR:AddButton({ Text = "Server Hop", Func = function() ClientCtx.hopServer() end })
			gbR:AddButton({ Text = "Rejoin Server", Func = function() ClientCtx.rejoinServer() end })
		end

		-- ====================================================================
		-- 7. PLAYER -> CHARACTER
		-- ====================================================================
		do
			local tab = catPlayer:AddTab("Character", "user", "Movement, survival & visuals")
			local gbL = tab:AddLeftGroupbox("Survival & Movement")
			local gbR = tab:AddRightGroupbox("Camera & Lighting")

			gbL:AddToggle("CharAntiAfk", { Text = "Safe Anti-AFK", Default = S.player.antiAfk, Tooltip = "Uses VirtualUser without touching Player.Idled (TamperWatch safe)", Callback = function(v) S.player.antiAfk = v end })
			gbL:AddToggle("CharAutoSprint", { Text = "Auto Sprint (Official)", Default = S.player.autoSprint, Tooltip = "Uses CombatRequest Sprint (never mutates WalkSpeed)", Callback = function(v) S.player.autoSprint = v end })
			gbL:AddToggle("CharNoclip", { Text = "Noclip", Default = S.player.noclip, Callback = function(v) S.player.noclip = v end })
			gbL:AddToggle("CharAutoPot", { Text = "Auto Use Healing Potion", Default = S.player.autoPotion, Callback = function(v) S.player.autoPotion = v end })
			gbL:AddSlider("CharPotHp", { Text = "Potion HP Threshold", Default = S.player.potionHpPct, Min = 15, Max = 90, Rounding = 0, Suffix = "%", Callback = function(v) S.player.potionHpPct = v end })

			gbR:AddToggle("CharFullbright", { Text = "Fullbright", Default = S.player.fullbright, Callback = function(v) S.player.fullbright = v end })
			gbR:AddToggle("CharNoFog", { Text = "No Fog", Default = S.player.noFog, Callback = function(v) S.player.noFog = v end })
			gbR:AddToggle("CharCamUnlock", { Text = "Unlock Max Zoom", Default = S.player.cameraUnlocked, Callback = function(v) S.player.cameraUnlocked = v end })
			gbR:AddSlider("CharFov", { Text = "Camera FOV", Default = S.player.fov, Min = 50, Max = 110, Rounding = 0, Callback = function(v) S.player.fov = v end })
		end

		-- ====================================================================
		-- 8. PLAYER -> SAFETY
		-- ====================================================================
		do
			local tab = catPlayer:AddTab("Safety", "shield-alert", "Anti-detect guards, staff & webhooks")
			local gbL = tab:AddLeftGroupbox("Anti-Detect & Guards")
			local gbR = tab:AddRightGroupbox("Discord Webhook")

			gbL:AddToggle("GuardStaff", { Text = "Staff / GM Guard", Default = S.guard.staffGuard, Tooltip = "Watches ReplicatedStorage.Shared.Admins & GameMaster flags", Callback = function(v) S.guard.staffGuard = v end })
			gbL:AddDropdown("GuardStaffAct", { Text = "On Staff Detected", Default = S.guard.staffAction, Values = { "Pause", "Notify", "Hop" }, Callback = function(v) S.guard.staffAction = v end })
			gbL:AddToggle("GuardProx", { Text = "Player Proximity Pause", Default = S.guard.playerProximity, Callback = function(v) S.guard.playerProximity = v end })
			gbL:AddSlider("GuardProxRng", { Text = "Proximity Radius", Default = S.guard.proximityRange, Min = 20, Max = 200, Rounding = 0, Suffix = "m", Callback = function(v) S.guard.proximityRange = v end })
			gbL:AddToggle("GuardSmBackoff", { Text = "ServerMove Auto-Throttle", Default = S.guard.serverMoveBackoff, Tooltip = "Automatically steps down glide speed if ServerMove fires", Callback = function(v) S.guard.serverMoveBackoff = v end })
			ui.lblGuardStatus = gbL:AddLabel("Anti-Detect: Active | ServerMoves: 0", true)

			gbR:AddToggle("WebhookOn", { Text = "Enable Discord Webhook", Default = S.guard.webhookEnabled, Callback = function(v) S.guard.webhookEnabled = v end })
			gbR:AddInput("WebhookUrl", { Text = "Webhook URL", Default = S.guard.webhookUrl, Placeholder = "https://discord.com/api/webhooks/...", Callback = function(v) S.guard.webhookUrl = tostring(v or "") end })
			gbR:AddButton({ Text = "Test Webhook", Func = function()
				local ok = ClientCtx.sendWebhook("Fluffy Test", "Link Start safety webhook is connected.", 10742325)
				notify("Webhook", ok and "Sent test payload." or "Check webhook toggle & URL.", 2.5)
			end })
		end

		-- ====================================================================
		-- 9. PLAYER -> VISUALS
		-- ====================================================================
		do
			local tab = catPlayer:AddTab("Visuals", "eye", "ESP & 2D minimap radar")
			local gbL = tab:AddLeftGroupbox("World ESP")
			local gbR = tab:AddRightGroupbox("Radar HUD")

			gbL:AddToggle("EspMobs", { Text = "Mob ESP", Default = S.esp.mobs, Callback = function(v) S.esp.mobs = v end })
			gbL:AddToggle("EspBosses", { Text = "Boss ESP", Default = S.esp.bosses, Callback = function(v) S.esp.bosses = v end })
			gbL:AddToggle("EspPlayers", { Text = "Player ESP", Default = S.esp.players, Callback = function(v) S.esp.players = v end })
			gbL:AddToggle("EspGather", { Text = "Gathering Node ESP", Default = S.esp.gathering, Callback = function(v) S.esp.gathering = v end })
			gbL:AddToggle("EspDrops", { Text = "Ground Drop ESP", Default = S.esp.drops, Callback = function(v) S.esp.drops = v end })
			gbL:AddSlider("EspDist", { Text = "ESP Max Distance", Default = S.esp.maxDist, Min = 100, Max = 1200, Rounding = 0, Suffix = "m", Callback = function(v) S.esp.maxDist = v end })

			gbR:AddToggle("EspRadar", { Text = "2D Minimap Radar", Default = S.esp.radar, Callback = function(v) S.esp.radar = v end })
			gbR:AddSlider("EspRadarRng", { Text = "Radar Range", Default = S.esp.radarRange, Min = 60, Max = 500, Rounding = 0, Suffix = "m", Callback = function(v) S.esp.radarRange = v end })
		end

		-- ====================================================================
		-- 10. SETTINGS -> SETTINGS
		-- ====================================================================
		local tabCfg = catSettings:AddTab("Settings", "settings", "Interface & saved profiles")
		do
			local gbUi = tabCfg:AddLeftGroupbox("Interface & Account")
			local themeNames = {}
			for k in pairs(THEMES) do table.insert(themeNames, k) end
			table.sort(themeNames)

			gbUi:AddDropdown("ThemeSelect", { Text = "Theme", Default = S.ui.theme, Values = themeNames, Callback = function(v) applyTheme(v) end })
			gbUi:AddDropdown("NotifySide", { Text = "Notifications", Default = S.ui.notifySide or "Right", Values = { "Right", "Left" }, Callback = function(v)
				S.ui.notifySide = v
				if Library and type(Library.SetNotifySide) == "function" then pcall(Library.SetNotifySide, Library, v) end
			end })
			gbUi:AddToggle("HideName", { Text = "Hide Name", Default = S.ui.hideName, Callback = function(v) applyHideName(v) end })
			gbUi:AddButton({ Text = "Unload Hub", DoubleClick = true, Tooltip = "Double-click to cleanly unload hooks and UI", Func = function() ClientCtx.Unload() end })
			gbUi:AddDivider()
			ui.lblAccount = gbUi:AddLabel("Level: ? | Trait: ? | Weapon: None", true)
			ui.lblStats   = gbUi:AddLabel("Race: ? | SP: 0 | Col: 0 | Ping: 0ms", true)
			ui.lblCatalog = gbUi:AddLabel("Catalog: 0 Anims | 0 MobAtks", true)
		end

		if SaveManager then
			pcall(function()
				SaveManager:SetLibrary(Library)
				SaveManager:IgnoreThemeSettings()
				SaveManager:SetIgnoreIndexes({ "MenuKeybind" })
				SaveManager:SetFolder("Fluffy/LinkStart")
				SaveManager:BuildConfigSection(tabCfg)
				if not ClientCtx.SkipUIAutoload then SaveManager:LoadAutoloadConfig() end
			end)
		end
		applyHideName(S.ui.hideName)
		uiReady = true

		-- ====================================================================
		-- LIVE HEARTBEAT & TELEMETRY REFRESH
		-- ====================================================================
		ClientCtx.UIHeartbeatThread = spawnLoop("UIHeartbeat", function()
			if not isAliveEpoch() then return end
			local lv    = tostring(LocalPlayer:GetAttribute("Level") or 1)
			local trait = tostring(LocalPlayer:GetAttribute("Trait") or "None")
			local wp    = tostring(LocalPlayer:GetAttribute("WeaponKind") or LocalPlayer:GetAttribute("WeaponType") or "None")
			local race  = tostring(LocalPlayer:GetAttribute("Race") or "Human")
			local sp    = tostring(LocalPlayer:GetAttribute("SP") or 0)
			local col   = tostring(LocalPlayer:GetAttribute("Col") or 0)
			local pingMs = math.floor(getPingSec() * 1000)

			pcall(function()
				if ui.lblAccount then ui.lblAccount:SetText(("Level: %s | Trait: %s | Weapon: %s"):format(lv, trait, wp)) end
				if ui.lblStats then ui.lblStats:SetText(("Race: %s | SP: %s | Col: %s | Ping: %dms"):format(race, sp, col, pingMs)) end
				if ui.lblCatalog then ui.lblCatalog:SetText(("Catalog: %d Anims | %d MobAtks | %d Clips"):format(PE.catalogCount, PE.mobAtkCount, PE.mobClipCount)) end
				if ui.lblQuestStatus and ClientCtx.QuestRunner then
					local q = ClientCtx.QuestRunner
					ui.lblQuestStatus:SetText(("Status: %s | Active: %d | Ready: %d"):format(q.status, q.activeCount, q.readyCount))
				end
				if ui.lblQuestStep and ClientCtx.QuestRunner then
					local q = ClientCtx.QuestRunner
					ui.lblQuestStep:SetText(("Quest: %s | Step: %s"):format(q.currentQuest or "None", (q.currentStep ~= "" and q.currentStep) or "-"))
				end
				if ui.lblGatherStatus and ClientCtx.GatherState then
					local g = ClientCtx.GatherState
					ui.lblGatherStatus:SetText(("Gather: %s | Nodes: %d | Strikes: %d"):format(g.status, g.nodesCount, g.strikes))
				end
				if ui.lblFishStatus and ClientCtx.FishState then
					local f = ClientCtx.FishState
					ui.lblFishStatus:SetText(("Fish: %s | Catches: %d"):format(f.status, f.catches))
				end
				if ui.lblGuardStatus and ClientCtx.MovementStatus then
					local ms = ClientCtx.MovementStatus
					ui.lblGuardStatus:SetText(("Anti-Detect: Safe | Speed: %d | Corrections: %d"):format(math.floor(ms.effectiveSpeed or 0), ms.serverCorrections or 0))
				end
				if ui.lblParryStats and PE then
					ui.lblParryStats:SetText(("Parry: %d | Dodge: %d | Hit: %d | Ping: %dms"):format(PE.perfectBlocks or 0, PE.perfectDodges or 0, PE.totalMisses or 0, pingMs))
				end
				Window:SetScriptStatus("Ready", ("FPS %d · %dms"):format(math.floor(curFps), pingMs))
				Window:SetFooterRight(("%s · %dfps"):format(editionBadge, math.floor(curFps)))
			end)
			task.wait(0.45)
		end)
	end, function(err)
		local tb = debug and debug.traceback and debug.traceback(tostring(err), 2) or tostring(err)
		return tb
	end)

	if not okUI then
		_G.__ClientUIErr = errUI
		warn("[Fluffy LinkStart UI ERROR] " .. tostring(errUI))
	end
end
