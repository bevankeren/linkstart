-- ============================================================================
-- FLUFFY (LINK START) — 10 UI BUILDER
-- ============================================================================
do (function()
	_G.__ClientPreUIId = type(getthreadidentity) == "function" and getthreadidentity() or -1
	if type(setthreadidentity) == "function" then
		pcall(setthreadidentity, 8)
	end
	_G.__ClientUIErr = nil

	local okUI, errUI = xpcall(function()
		local Players      = game:GetService("Players")
		local RunService   = game:GetService("RunService")
		local LocalPlayer  = Players.LocalPlayer

		local Library      = ClientCtx.Library
		local ThemeManager = ClientCtx.ThemeManager
		local SaveManager  = ClientCtx.SaveManager
		local S, LS, PE    = ClientCtx.S, ClientCtx.LS, ClientCtx.PE
		local isAliveEpoch = ClientCtx.isAliveEpoch
		local spawnLoop    = ClientCtx.spawnLoop
		local getPingSec   = ClientCtx.getPingSec
		local notify       = ClientCtx.notify

		-- Enforce built-in engine defaults (always active, no clutter toggles needed)
		S.farm.autoCombo          = true
		S.farm.autoUnsheathe      = true
		S.farm.useSmoothGlide     = true
		S.parry.supportAllAnims   = true
		S.parry.autoLearn         = true
		S.parry.skipFeints        = true
		S.parry.skipZeroDamage    = true
		S.parry.dodgeUnblockables = true
		S.parry.autoClash         = true
		S.parry.autoPin           = true
		S.parry.pingComp          = true
		S.parry.predictVel        = true
		S.parry.hitboxCheck       = true
		S.quest.enabled           = false
		S.quest.autoAccept        = true
		S.quest.autoTurnIn        = true
		S.quest.autoDialogue      = false
		S.aim.enabled             = false
		S.gather.autoStrike       = true
		S.gather.perfectBiasMs    = 0
		S.gather.autoMoveToNode   = true
		S.gather.maxRange         = 800
		S.gather.autoDismount     = true
		S.gather.patrolSpots      = true
		S.gather.bazaarMinFloor   = 0
		S.chop.autoStrike         = true
		S.chop.autoMoveToNode     = true
		S.chop.maxRange           = 800
		S.chop.autoDismount       = true
		S.chop.patrolSpots        = true
		S.chop.bazaarMinFloor     = 0
		S.esp.oreShowPrice        = true
		S.esp.oreShowChams        = true
		S.esp.treeShowPrice       = true
		S.esp.treeShowChams       = true
		S.fish.autoCast           = true
		S.fish.autoHook           = true
		S.fish.autoReel           = true
		S.fish.perfectLand        = true
		S.travel.autoSettle       = true
		S.travel.wallAvoid        = true
		S.player.antiAfk          = true
		S.guard.serverMoveBackoff = true

		local ui = {}

		local curFps = 60
		if ClientCtx.UIFpsConnection then ClientCtx.UIFpsConnection:Disconnect() end
		ClientCtx.UIFpsConnection = ClientCtx.regConn(RunService.RenderStepped:Connect(function(dt)
			if dt > 0.001 then
				curFps = curFps * 0.9 + (1 / dt) * 0.1
			end
		end))

		local isFreeEdition = (ClientCtx.Edition == "Free")
		local editionBadge  = isFreeEdition and ("v" .. S.version .. " Free") or ("v" .. S.version)
		local brandLogo = type(ClientCtx.resolveBrandLogo) == "function" and ClientCtx.resolveBrandLogo(false) or nil

		local Window = Library:CreateWindow({
			Title                  = "Fluffy",
			Icon                   = brandLogo,
			IconSize               = UDim2.fromOffset(22, 22),
			Version                = isFreeEdition and "Link Start Free" or "Link Start",
			TabLayout              = S.ui.tabLayout or "Side",
			IconRail               = false,
			ExpandIconRail         = false,
			ModuleAccents          = false,
			AdaptiveColumns        = true,
			ShowProfile            = true,
			Username               = true,
			Badge                  = editionBadge,
			ScriptStatus           = true,
			ScriptHeartbeatTimeout = 12,
			GlobalSearch           = true,
			Footer                 = "",
			FooterLeft             = isFreeEdition and "Fluffy · Link Start Free" or "Fluffy · Link Start",
			FooterRight            = editionBadge,
			Size                   = UDim2.fromOffset(740, 540),
			SideTabsWidth          = 172,
			Center                 = true,
			AutoShow               = true,
			CornerRadius           = 10,
			ToggleButtonIcon       = brandLogo or "layout-grid",
			Resizable              = true,
			NotifySide             = S.ui.notifySide or "Right",
			ToggleKeybind          = Enum.KeyCode.RightShift,
			Animations             = {
				ToggleWindow = true,
				TabSwitch    = true,
				Groupbox     = true,
				Dropdown     = true,
				KeyPicker    = true,
				ScriptPulse  = false,
			},
		})
		ClientCtx.Window = Window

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
		if Library.OverlayScreenGui then
			pcall(function() Library.OverlayScreenGui:SetAttribute("FluffyOwner", "LinkStart") end)
		end
		if type(Window.SetProfile) == "function" then
			pcall(Window.SetProfile, Window, {
				Name = S.ui.hideName and "Hidden" or LocalPlayer.DisplayName,
				Game = isFreeEdition and "Link Start Free" or "Link Start",
			})
		end
		pcall(function() Window:SetScriptStatus("Idle", "Link Start") end)

		if type(Library.OnUnload) == "function" then
			Library:OnUnload(function()
				if not ClientCtx.Unloaded and not ClientCtx.Unloading then
					pcall(ClientCtx.Unload)
				end
			end)
		end

		local origNameLabels = {}
		local function applyHideName(on)
			S.ui.hideName = on and true or false
			if Window then
				if type(Window.SetUsername) == "function" then
					pcall(Window.SetUsername, Window, S.ui.hideName and "Hidden" or LocalPlayer.Name)
				end
				if type(Window.SetProfile) == "function" then
					pcall(Window.SetProfile, Window, {
						Name = S.ui.hideName and "Hidden" or LocalPlayer.DisplayName,
						Game = isFreeEdition and "Link Start Free" or "Link Start",
					})
				end
			end
			local gui = Library and Library.ScreenGui
			local pName = type(LocalPlayer.Name) == "string" and LocalPlayer.Name or ""
			local pDisp = type(LocalPlayer.DisplayName) == "string" and LocalPlayer.DisplayName or ""
			if (pName ~= "" or pDisp ~= "") and gui and type(gui.GetDescendants) == "function" then
				local ok, desc = pcall(gui.GetDescendants, gui)
				if ok and type(desc) == "table" then
					for _, obj in ipairs(desc) do
						if obj:IsA("TextLabel") then
							local cur = obj.Text
							if S.ui.hideName then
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

		-- Locate & control BeverlyLIB's minimized top Island pill ("Fluffy · Idle") for clean screenshots
		local islandBtnRef = nil
		local islandGuardHooked = false
		local function findIslandButton()
			if islandBtnRef and islandBtnRef.Parent then return islandBtnRef end
			local ov = Library and Library.OverlayScreenGui
			if not (ov and type(ov.GetChildren) == "function") then return nil end
			for _, ch in ipairs(ov:GetChildren()) do
				if ch:IsA("TextButton") and ch.ZIndex == 50 and ch:FindFirstChildOfClass("UICorner") then
					for _, d in ipairs(ch:GetChildren()) do
						if d:IsA("TextLabel") then
							local txt = tostring(d.Text or "")
							if txt:find("Fluffy", 1, true) or txt:find("restore", 1, true) then
								islandBtnRef = ch
								return ch
							end
						end
					end
				end
			end
			return nil
		end

		local function applyIslandVisibility(show)
			S.ui.showIsland = (show ~= false)
			local btn = findIslandButton()
			if not btn then return end
			if not islandGuardHooked then
				islandGuardHooked = true
				ClientCtx.regConn(btn:GetPropertyChangedSignal("Visible"):Connect(function()
					if not isAliveEpoch() then return end
					if S.ui.showIsland == false and btn.Visible then
						btn.Visible = false
					end
				end))
			end
			if S.ui.showIsland == false then
				btn.Visible = false
			elseif Library and Library.Minimized then
				btn.Visible = true
			end
		end
		ClientCtx.applyIslandVisibility = applyIslandVisibility
		task.defer(function()
			if isAliveEpoch() then applyIslandVisibility(S.ui.showIsland ~= false) end
		end)

		local syncingAutoPickup = false
		local ddFarmCombatOpts = nil
		local function setAutoPickupEnabled(val)
			if syncingAutoPickup then return end
			syncingAutoPickup = true
			S.farm.autoCollectDrops = val and true or false
			local T = Library and Library.Toggles
			if T and T.CharAutoPickup and T.CharAutoPickup.Value ~= S.farm.autoCollectDrops then
				pcall(T.CharAutoPickup.SetValue, T.CharAutoPickup, S.farm.autoCollectDrops)
			end
			if ddFarmCombatOpts and type(ddFarmCombatOpts.Value) == "table" and type(ddFarmCombatOpts.SetValue) == "function" then
				local cur = {}
				for k, on in pairs(ddFarmCombatOpts.Value) do
					if on then cur[k] = true end
				end
				cur["Auto Collect Drops"] = S.farm.autoCollectDrops and true or nil
				pcall(ddFarmCombatOpts.SetValue, ddFarmCombatOpts, cur)
			end
			syncingAutoPickup = false
		end

		-- Clean multi-dropdown bound to a map table of string keys (AllowNull = true so all items can be deselected cleanly)
		local function bindMulti(box, id, text, tbl, key, keysOrder, tooltip, extra)
			local values, defaults = {}, {}
			for _, k in ipairs(keysOrder) do
				table.insert(values, k)
				if tbl[key][k] == true then table.insert(defaults, k) end
			end
			local ready = false
			local info = {
				Text = text, Values = values, Default = defaults, Multi = true, AllowNull = true, Tooltip = tooltip,
				Callback = function(selected)
					if not ready then return end
					local sel = type(selected) == "table" and selected or {}
					for _, k in ipairs(keysOrder) do
						tbl[key][k] = (sel[k] == true)
					end
				end,
			}
			if type(extra) == "table" then
				for k, v in pairs(extra) do info[k] = v end
			end
			local opt = box:AddDropdown(id, info)
			ready = true
			return opt
		end

		-- Human-labeled multi-dropdown bound to boolean fields: { { "Label", "fieldKey" }, ... } (AllowNull = true so all flags can be turned off)
		local function bindFlags(box, id, text, targetTbl, specs, tooltip, extra)
			local values, defaults = {}, {}
			for _, sp in ipairs(specs) do
				local label, field = sp[1], sp[2]
				table.insert(values, label)
				if targetTbl[field] == true then table.insert(defaults, label) end
			end
			local ready = false
			local info = {
				Text = text, Values = values, Default = defaults, Multi = true, AllowNull = true, Tooltip = tooltip,
				Callback = function(selected)
					if not ready then return end
					local sel = type(selected) == "table" and selected or {}
					for _, sp in ipairs(specs) do
						targetTbl[sp[2]] = (sel[sp[1]] == true)
					end
				end,
			}
			if type(extra) == "table" then
				for k, v in pairs(extra) do info[k] = v end
			end
			local opt = box:AddDropdown(id, info)
			ready = true
			return opt
		end

		-- Dynamic Mob & Zone lists from live game
		local zoneNames = ClientCtx.getSpawnZoneNames()
		if not table.find(zoneNames, S.travel.selectedZone) then
			S.travel.selectedZone = zoneNames[1]
		end
		if type(ClientCtx.getCurrentFloor) == "function" then
			local curFl = tonumber(ClientCtx.getCurrentFloor()) or 1
			S.travel.selectedFloor = (curFl >= 1 and curFl <= 10) and curFl or 1
		end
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

		-- ====================================================================
		-- ICON RAIL MODULES (CONTEXTUAL SUB-TABS PER MODULE)
		-- ====================================================================
		local catMain  = (type(Window.AddCategory) == "function") and Window:AddCategory({ Name = "Main",  Order = 1 }) or Window
		local catOther = (type(Window.AddCategory) == "function") and Window:AddCategory({ Name = "Other", Order = 2 }) or Window

		if type(Window.AddHomeTemplate) == "function" then
			Window:AddHomeTemplate({
				Name = "Home",
				Icon = "home",
				Order = 0,
				Category = catMain,
				Version = "v" .. tostring(S.version),
				Edition = isFreeEdition and "Free" or "Premium",
				Stats = false,
				Changes = {
					"Dusty Rose warm velvet redesign",
					"36x36 rounded logo badge & gliding nav pill",
					"Gleaming toggle sweep & smooth animations",
					"Clean floating pill with live ping",
					"Quick actions & KPI status tiles",
					"Player Target Lock & Disable Version Check",
					"Floor 35 Auto Parry & Patch 3.4 ready",
				},
			})
		end

		local modFarmRoot  = catMain:AddTab({ Name = "Farm",        Icon = "swords" })
		local modFarm      = (type(modFarmRoot.AddSidebarTab) == "function") and modFarmRoot:AddSidebarTab({ Name = "Farm", Icon = "list" }) or modFarmRoot
		local modBoss      = (type(modFarmRoot.AddSidebarTab) == "function") and modFarmRoot:AddSidebarTab({ Name = "Boss", Icon = "skull" }) or catMain:AddTab({ Name = "Boss", Icon = "skull" })
		local modParry     = catMain:AddTab({ Name = "Parry",       Icon = "shield" })
		local modBlatant   = catMain:AddTab({ Name = "PvP",         Icon = "zap" })
		local modLifeRoot  = catMain:AddTab({ Name = "Life Skills", Icon = "pickaxe" })
		local modMining    = (type(modLifeRoot.AddSidebarTab) == "function") and modLifeRoot:AddSidebarTab({ Name = "Mining",    Icon = "pickaxe" }) or catMain:AddTab({ Name = "Mining",    Icon = "pickaxe" })
		local modLumber    = (type(modLifeRoot.AddSidebarTab) == "function") and modLifeRoot:AddSidebarTab({ Name = "Lumbering", Icon = "axe" })     or catMain:AddTab({ Name = "Lumbering", Icon = "axe" })
		local modFishing   = (type(modLifeRoot.AddSidebarTab) == "function") and modLifeRoot:AddSidebarTab({ Name = "Fishing",   Icon = "fish" })    or catMain:AddTab({ Name = "Fishing",   Icon = "fish" })
		local modTaming    = (type(modLifeRoot.AddSidebarTab) == "function") and modLifeRoot:AddSidebarTab({ Name = "Taming",    Icon = "heart" })   or catMain:AddTab({ Name = "Taming",    Icon = "heart" })
		local modTravel    = catMain:AddTab({ Name = "Travel",      Icon = "compass" })
		local modCharacter = catMain:AddTab({ Name = "Character",   Icon = "user" })
		local modEsp       = catMain:AddTab({ Name = "ESP",         Icon = "eye" })
		local modMisc      = catMain:AddTab({ Name = "Misc",        Icon = "wrench" })
		local modSettings  = catOther:AddTab({ Name = "Settings",   Icon = "settings" })

		local isFreeFloorLocked = (ClientCtx.IsFreeFloorLocked == true)
		local FREE_FLOOR_MSG = ClientCtx.FreeFloorMsg or "Floor 2 and 3 are premium exclusive"
		local lastFreeLockNotifyAt = -10
		local function notifyFreeFloorLocked(force)
			local now = os.clock()
			if force or (now - lastFreeLockNotifyAt) >= 1.2 then
				lastFreeLockNotifyAt = now
				notify("Premium Exclusive", FREE_FLOOR_MSG, 4)
			end
		end

		local function wrapLockedButton(rawBtn)
			if type(rawBtn) ~= "table" then return rawBtn end
			return setmetatable({}, {
				__index = function(_, k)
					if k == "AddButton" then
						return function(_, opts)
							local o = {}
							if type(opts) == "table" then
								for ok, ov in pairs(opts) do o[ok] = ov end
							end
							o.DoubleClick = false
							o.Func = function() notifyFreeFloorLocked() end
							local nextBtn = rawBtn.AddButton(rawBtn, o)
							return wrapLockedButton(nextBtn)
						end
					end
					local v = rawBtn[k]
					if type(v) == "function" then
						return function(_, ...) return v(rawBtn, ...) end
					end
					return v
				end,
			})
		end

		local function lockContainer(raw)
			if type(raw) ~= "table" then return raw end
			return setmetatable({}, {
				__index = function(_, k)
					if k == "AddToggle" or k == "AddCheckbox" then
						return function(_, id, opts)
							local o = {}
							if type(opts) == "table" then
								for ok, ov in pairs(opts) do o[ok] = ov end
							end
							o.Default = false
							o.Tooltip = FREE_FLOOR_MSG
							if type(o.Text) == "string" and not o.Text:find("[Premium]", 1, true) then
								o.Text = o.Text .. " [Premium]"
							end
							local ctrlRef = nil
							local reverting = false
							o.Callback = function(val)
								if val == true and not reverting then
									reverting = true
									notifyFreeFloorLocked()
									task.defer(function()
										if ctrlRef and type(ctrlRef.SetValue) == "function" then
											pcall(ctrlRef.SetValue, ctrlRef, false)
										end
										reverting = false
									end)
								end
							end
							ctrlRef = raw[k](raw, id, o)
							return ctrlRef
						end
					elseif k == "AddButton" then
						return function(_, opts)
							local o = {}
							if type(opts) == "table" then
								for ok, ov in pairs(opts) do o[ok] = ov end
							end
							o.DoubleClick = false
							o.Tooltip = FREE_FLOOR_MSG
							o.Func = function() notifyFreeFloorLocked() end
							local btn = raw.AddButton(raw, o)
							return wrapLockedButton(btn)
						end
					elseif k == "AddDependencyBox" then
						return function(_, ...)
							return lockContainer(raw.AddDependencyBox(raw, ...))
						end
					end
					local v = raw[k]
					if type(v) == "function" then
						return function(_, ...) return v(raw, ...) end
					end
					return v
				end,
			})
		end

		local function wrapFreeFloorModule(rawMod, allowedSubTabs)
			if not isFreeFloorLocked or type(rawMod) ~= "table" then return rawMod end
			return setmetatable({}, {
				__index = function(_, k)
					if k == "AddSubTab" then
						return function(_, name, ...)
							local rawTab = rawMod.AddSubTab(rawMod, name, ...)
							if allowedSubTabs and allowedSubTabs[name] then
								return rawTab
							end
							return setmetatable({}, {
								__index = function(_, tk)
									if tk == "AddGroupbox" then
										return function(_, gOpts)
											local gb = rawTab.AddGroupbox(rawTab, gOpts)
											pcall(gb.AddLabel, gb, FREE_FLOOR_MSG, true)
											return lockContainer(gb)
										end
									end
									local tv = rawTab[tk]
									if type(tv) == "function" then
										return function(_, ...) return tv(rawTab, ...) end
									end
									return tv
								end,
							})
						end
					end
					local v = rawMod[k]
					if type(v) == "function" then
						return function(_, ...) return v(rawMod, ...) end
					end
					return v
				end,
			})
		end

		if isFreeFloorLocked then
			modFarm      = wrapFreeFloorModule(modFarm,      { Farm = true })
			modBoss      = wrapFreeFloorModule(modBoss,      {})
			modParry     = wrapFreeFloorModule(modParry,     {})
			modBlatant   = wrapFreeFloorModule(modBlatant,   {})
			modMining    = wrapFreeFloorModule(modMining,    {})
			modLumber    = wrapFreeFloorModule(modLumber,    {})
			modFishing   = wrapFreeFloorModule(modFishing,   {})
			modTaming    = wrapFreeFloorModule(modTaming,    {})
			modTravel    = wrapFreeFloorModule(modTravel,    {})
			modCharacter = wrapFreeFloorModule(modCharacter, {})
			modEsp       = wrapFreeFloorModule(modEsp,       {})
			modMisc      = wrapFreeFloorModule(modMisc,      {})
			modSettings  = wrapFreeFloorModule(modSettings,  { General = true, ["Themes & Configs"] = true })
		end

		-- ====================================================================
		-- 1. COMBAT -> FARM
		-- ====================================================================
		do
			local tab = modFarm:AddSubTab("Farm", "sword", "Mob targeting, positioning & rotation")
			local gbL = tab:AddGroupbox({ Side = "Left",  Name = "Target & Position", IconName = "crosshair", Description = "Target filter, spawn zones & engage range" })
			local gbR = tab:AddGroupbox({ Side = "Right", Name = "Attack & Skills",   IconName = "flame",     Description = "Combo chain, loot pickup & skill rotation" })

			local tgFarm = gbL:AddToggle("FarmEnabled", {
				Text = "Auto Farm", Default = S.farm.enabled,
				Tooltip = "Engages mobs with built-in unsheathe, combo chain & smooth glide",
				Callback = function(v)
					S.farm.enabled = v
					if v and S.level.enabled and ClientCtx.Toggles.LevelEnabled then
						pcall(ClientCtx.Toggles.LevelEnabled.SetValue, ClientCtx.Toggles.LevelEnabled, false)
					end
					if v and S.blatant and S.blatant.attachEnabled and ClientCtx.Toggles.BlatantAttachEnabled then
						pcall(ClientCtx.Toggles.BlatantAttachEnabled.SetValue, ClientCtx.Toggles.BlatantAttachEnabled, false)
					end
					if not v then ClientCtx.cancelMove() end
				end,
			})
			ClientCtx.Toggles.FarmEnabled = tgFarm
			tgFarm:AddKeyPicker("FarmKey", { Default = "None", Mode = "Toggle", SyncToggleState = true, Text = "Auto Farm" })

			local ddMode = gbL:AddDropdown("FarmMode", {
				Text = "Target Mode", Default = S.farm.mode,
				Values = { "Nearest Mob", "Selected Mob", "Spawn Zone", "Boss Priority" },
				Callback = function(v) S.farm.mode = v end,
			})

			local depMob = gbL:AddDependencyBox()
			depMob:AddDropdown("FarmMobFilter", {
				Text = "Select Mobs", Values = mobNames, Multi = true, Default = {},
				Searchable = true, MaxVisibleDropdownItems = 6,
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
				Searchable = true, MaxVisibleDropdownItems = 6,
				Callback = function(v) S.farm.selectedZone = v end,
			})
			depZone:SetupDependencies({ { ddMode, "Spawn Zone" } })

			gbL:AddDropdown("FarmPosMode", {
				Text = "Position", Default = (S.farm.positionMode == "Above") and "Behind" or S.farm.positionMode,
				Values = { "Behind", "Orbit", "Front" },
				Callback = function(v) S.farm.positionMode = v end,
			})
			gbL:AddSlider("FarmDist", { Text = "Distance", Default = S.farm.attackDist, Min = 0.5, Max = 14, Rounding = 1, Suffix = "m", Callback = function(v) S.farm.attackDist = v end })
			gbL:AddSlider("FarmAttachSpd", { Text = "Attach Speed", Default = S.farm.attachSpeed, Min = 20, Max = 80, Rounding = 0, Suffix = " st/s", Tooltip = "Short-range combat & boss attach speed (separate from 24 st/s travel glide; auto-throttles on ServerMove)", Callback = function(v) S.farm.attachSpeed = v end })
			gbL:AddSlider("FarmRange", { Text = "Scan Range", Default = S.farm.maxRange, Min = 40, Max = 450, Rounding = 0, Suffix = "m", Callback = function(v) S.farm.maxRange = v end })

			ddFarmCombatOpts = bindFlags(gbR, "FarmCombatOpts", "Combat & Loot", S.farm, {
				{ "Auto Attack", "autoAttack" },
				{ "Heavy Finisher", "autoHeavy" },
				{ "Auto Collect Drops", "autoCollectDrops" },
			}, "Unsheathe, full combo chain & smooth glide are built in")
			if ddFarmCombatOpts and type(ddFarmCombatOpts.OnChanged) == "function" then
				ddFarmCombatOpts:OnChanged(function()
					setAutoPickupEnabled(S.farm.autoCollectDrops)
				end)
			end

			local tgSkills = gbR:AddToggle("FarmAutoSkills", {
				Text = "Auto Weapon Skills", Default = S.farm.autoSkills,
				Callback = function(v) S.farm.autoSkills = v end,
			})
			local depSkills = gbR:AddDependencyBox()
			depSkills:SetupDependencies({ { tgSkills, true } })
			depSkills:AddDropdown("FarmSkillMode", {
				Text = "Rotation", Values = { "Priority", "Sequence" }, Default = S.farm.skillMode,
				Callback = function(v) S.farm.skillMode = v end,
			})
			depSkills:AddInput("FarmSkillOrder", {
				Text = "Slot Order", Default = S.farm.skillOrder, Placeholder = "1,2,3,4", ClearTextOnFocus = false,
				Callback = function(v) S.farm.skillOrder = tostring(v or "1,2,3,4") end,
			})
			bindMulti(depSkills, "FarmSkillSlots", "Active Slots", S.farm, "skillSlots", { "1", "2", "3", "4", "5", "6" })
		end

		-- ====================================================================
		-- 1B. COMBAT -> LEVELING (SMART QUESTS + LEVEL-MATCHED MOBS + DAILY + STATS)
		-- ====================================================================
		do
			local tab = modFarm:AddSubTab("Leveling", "trending-up", "Auto leveling: smart quests, XP mobs & stats")
			local gbL = tab:AddGroupbox({ Side = "Left",  Name = "Auto Leveling", IconName = "sparkles", Description = "Quests, XP mobs, stat allocation & restock" })
			local gbR = tab:AddGroupbox({ Side = "Right", Name = "Live Progress", IconName = "activity", Description = "Current task, XP/hr & milestone points" })

			local tgLevel = gbL:AddToggle("LevelEnabled", {
				Text = "Auto Leveling", Default = S.level.enabled,
				Tooltip = "Auto quests, mobs, stats and Daily Board with parry enabled",
				Callback = function(v)
					S.level.enabled = v
					if v then
						if S.farm.enabled and ClientCtx.Toggles.FarmEnabled then
							pcall(ClientCtx.Toggles.FarmEnabled.SetValue, ClientCtx.Toggles.FarmEnabled, false)
						end
						if S.blatant and S.blatant.attachEnabled and ClientCtx.Toggles.BlatantAttachEnabled then
							pcall(ClientCtx.Toggles.BlatantAttachEnabled.SetValue, ClientCtx.Toggles.BlatantAttachEnabled, false)
						end
						if S.quest.enabled and ClientCtx.Toggles.QuestEnabled then
							pcall(ClientCtx.Toggles.QuestEnabled.SetValue, ClientCtx.Toggles.QuestEnabled, false)
						end
						-- Auto Parry ALWAYS ON whenever Auto Leveling is enabled
						S.parry.enabled = true
						S.parry.recording = true
						S.parry.logSkips = true
						if ClientCtx.Toggles.ParryEnabled then
							pcall(ClientCtx.Toggles.ParryEnabled.SetValue, ClientCtx.Toggles.ParryEnabled, true)
						end
						if type(ClientCtx.resetLevelSession) == "function" then
							ClientCtx.resetLevelSession()
						end
					else
						if ClientCtx.GatherState then
							ClientCtx.GatherState.status = "Idle"
							ClientCtx.GatherState.targetLabel = "-"
						end
						ClientCtx.cancelMove()
					end
				end,
			})
			ClientCtx.Toggles.LevelEnabled = tgLevel
			tgLevel:AddKeyPicker("LevelKey", { Default = "None", Mode = "Toggle", SyncToggleState = true, Text = "Auto Leveling" })

			gbL:AddDropdown("LevelMode", {
				Text = "Mode", Default = S.level.mode,
				Values = { "Smart (Quests + Mobs)", "Mobs Only" },
				Callback = function(v) S.level.mode = v end,
			})
			gbL:AddDropdown("LevelPosMode", {
				Text = "Position (Leveling)", Default = S.level.positionMode or "Behind",
				Values = { "Behind", "Orbit", "Front" },
				Tooltip = "Independent from Auto Farm position mode (default: Behind)",
				Callback = function(v) S.level.positionMode = v end,
			})
			gbL:AddSlider("LevelDist", {
				Text = "Distance (Leveling)", Default = S.level.attackDist or 2.5, Min = 0.5, Max = 14, Rounding = 1, Suffix = "m",
				Tooltip = "Independent combat attach distance for Auto Leveling",
				Callback = function(v) S.level.attackDist = v end,
			})
			gbL:AddSlider("LevelAttachSpd", {
				Text = "Attach Speed (Leveling)", Default = S.level.attachSpeed or 30, Min = 20, Max = 80, Rounding = 0, Suffix = " st/s",
				Callback = function(v) S.level.attachSpeed = v end,
			})
			gbL:AddSlider("LevelTarget", {
				Text = "Target Level", Default = S.level.targetLevel, Min = 0, Max = 40, Rounding = 0,
				FormatDisplayValue = function(_, val)
					return val <= 0 and "Release cap (40)" or ("Lv." .. tostring(val))
				end,
				Callback = function(v) S.level.targetLevel = math.clamp(tonumber(v) or 0, 0, 40) end,
			})
			gbL:AddSlider("LevelMobDelta", {
				Text = "Max Mob Level (+)", Default = S.level.maxMobDelta, Min = -2, Max = 5, Rounding = 0,
				Tooltip = "Maximum mob level above your current level",
				Callback = function(v) S.level.maxMobDelta = v end,
			})
			gbL:AddDropdown("SessionLevelStatBuild", {
				Text = "Auto Stat Build", Default = S.level.statBuild,
				Searchable = true, MaxVisibleDropdownItems = 6,
				Values = { "Smart (Auto Trait)", "Off", "Balanced (Prowess+Survival)", "Prowess", "Survival", "Agility", "Intelligence", "Smithing", "Brewing", "Command", "Taming" },
				Tooltip = "Smart (Auto Trait) allocates milestone stats matching your character's Trait automatically",
				Callback = function(v) S.level.statBuild = v end,
			})
			gbL:AddToggle("LevelAutoSkills", {
				Text = "Auto Use Sword Skills", Default = S.level.autoSkills,
				Tooltip = "Automatically casts equipped hotbar weapon skills during Auto Leveling whenever SP and cooldown are ready",
				Callback = function(v) S.level.autoSkills = v end,
			})
			gbL:AddToggle("LevelIncludeBoss", {
				Text = "Include Floor Bosses", Default = S.level.includeBosses,
				Callback = function(v) S.level.includeBosses = v end,
			})
			gbL:AddToggle("SessionGearChanges", {
				Text = "Allow gear changes this session", Default = false,
				Tooltip = "Allows equip, crafting, buying and repairs. Can spend Col and materials.",
				Callback = function(v) S.level.allowGearChanges = v end,
			})
			local tgRestock = gbL:AddToggle("SessionLevelAutoRestock", {
				Text = "Auto Restock Potions", Default = S.level.autoRestock,
				Tooltip = "Automatically glides to the nearest potion shop when Healing Potions drop to or below the threshold",
				Callback = function(v) S.level.autoRestock = v end,
			})
			local depRestock = gbL:AddDependencyBox()
			depRestock:SetupDependencies({ { tgRestock, true } })
			depRestock:AddSlider("LevelRestockWhen", {
				Text = "Restock When <=", Default = S.level.restockWhen, Min = 0, Max = 10, Rounding = 0,
				Tooltip = "Trigger Auto Restock when Healing Potions in bag are at or below this count",
				Callback = function(v) S.level.restockWhen = v end,
			})
			depRestock:AddSlider("LevelRestockTarget", {
				Text = "Restock Up To", Default = S.level.restockTarget, Min = 1, Max = 20, Rounding = 0,
				Tooltip = "Target Healing Potion count to buy up to when restocking",
				Callback = function(v) S.level.restockTarget = v end,
			})
			depRestock:AddToggle("SessionLevelAutoSell", {
				Text = "Auto Sell Junk if Low Col", Default = S.level.autoSellForRestock,
				Tooltip = "Only a single Waterlogged Boot or Charred Mess. No fish or other materials. Restock only.",
				Callback = function(v) S.level.autoSellForRestock = v end,
			})

			ui.lblLevelStatus = gbR:AddLabel("Status: Idle", true)
			ui.lblLevelTarget = gbR:AddLabel("Target: -", true)
			gbR:AddDivider("Session")
			ui.lblLevelXp     = gbR:AddLabel("Level: 1 | XP: 0 / 0 (0%)", true)
			ui.lblLevelRate   = gbR:AddLabel("Net: 0 XP/hr | Gained: +0 Lv", true)
			ui.lblLevelStats  = gbR:AddLabel("Stat Points: 0 | Build: Off", true)
		end

		-- ====================================================================
		-- 1C. COMBAT -> BOSS (AUTO FLOOR BOSS — COURAGE-STYLE CLEAN UX)
		-- ====================================================================
		do
			local tab = modBoss:AddSubTab("Boss", "skull", "Auto floor boss: travel, enter, behind-attach, AoE evade & survival")
			local gbL = tab:AddGroupbox({ Side = "Left",  Name = "Auto Floor Boss",  IconName = "skull",        Description = "Automated floor boss runner & loop" })
			local gbR = tab:AddGroupbox({ Side = "Right", Name = "Survival & Status", IconName = "heart-pulse", Description = "Back-off healing thresholds & live telemetry" })

			local tgBoss = gbL:AddToggle("BossEnabled", {
				Text = "Auto Floor Boss", Default = S.boss.enabled,
				Tooltip = "Travels to floor BossDoor, enters, fights behind boss with Auto Parry + AoE evasion & loops",
				Callback = function(v)
					S.boss.enabled = v
					if v then
						S.farm.enabled = false
						S.level.enabled = false
						if ClientCtx.Toggles.FarmEnabled then ClientCtx.Toggles.FarmEnabled:SetValue(false) end
						if ClientCtx.Toggles.LevelEnabled then ClientCtx.Toggles.LevelEnabled:SetValue(false) end
						if S.boss.autoEnableParry and ClientCtx.Toggles.ParryEnabled then
							ClientCtx.Toggles.ParryEnabled:SetValue(true)
						end
					end
				end,
			})
			ClientCtx.Toggles.BossEnabled = tgBoss
			tgBoss:AddKeyPicker("BossKey", { Default = "None", Mode = "Toggle", SyncToggleState = true, Text = "Auto Floor Boss" })

			gbL:AddSlider("BossMinLevel", {
				Text = "Min Level", Default = S.boss.minLevel, Min = 1, Max = 50, Rounding = 0,
				Tooltip = "Once level reaches this value, travel to BossDoor and enter",
				Callback = function(v) S.boss.minLevel = v end,
			})
			gbL:AddSlider("BossDist", {
				Text = "Boss Distance", Default = S.boss.bossDist, Min = 0, Max = 8, Rounding = 1, Suffix = "m",
				Tooltip = "Direct behind distance in studs from boss center (0-8m, no forced hitbox offset)",
				Callback = function(v) S.boss.bossDist = v end,
			})

			bindFlags(gbL, "BossOpts", "Runner Options", S.boss, {
				{ key = "autoEnter",       label = "Auto Travel & Enter BossDoor" },
				{ key = "autoLoop",        label = "Loop Boss Runs After Victory" },
				{ key = "kiteAdds",        label = "Kite Adds (Pull Boss 1v1)" },
				{ key = "autoSkills",      label = "Auto Weapon Skills" },
				{ key = "evadeAoE",        label = "Evade Red AoE Circles" },
				{ key = "clearAddsFirst",  label = "Clear Adds Before Boss" },
				{ key = "autoEnableParry", label = "Auto-Enable Parry & Clash" },
			})

			local tgBackOff = gbR:AddToggle("BossBackOff", {
				Text = "Back Off When Low", Default = S.boss.backOffLowHp,
				Tooltip = "Step away from boss and drink potion when HP drops low, then re-engage",
				Callback = function(v) S.boss.backOffLowHp = v end,
			})
			local depBack = gbR:AddDependencyBox()
			depBack:SetupDependencies({ { tgBackOff, true } })
			depBack:AddSlider("BossBackOffPct", {
				Text = "Back Off At", Default = S.boss.backOffPct, Min = 15, Max = 70, Rounding = 0, Suffix = "%",
				Callback = function(v) S.boss.backOffPct = v end,
			})
			depBack:AddSlider("BossResumePct", {
				Text = "Resume At", Default = S.boss.resumePct, Min = 50, Max = 95, Rounding = 0, Suffix = "%",
				Callback = function(v) S.boss.resumePct = v end,
			})
			gbR:AddSlider("BossPotionPct", {
				Text = "Drink Potion At", Default = S.boss.potionPct, Min = 20, Max = 85, Rounding = 0, Suffix = "%",
				Callback = function(v) S.boss.potionPct = v end,
			})

			gbR:AddDivider("Live Run")
			ui.lblBossStatus = gbR:AddLabel("Status: Idle", true)
			ui.lblBossTarget = gbR:AddLabel("Target: -", true)
			ui.lblBossKills  = gbR:AddLabel("Estimated clears: 0 | Floor: 1", true)
			gbR:AddButton({ Text = "Travel to BossDoor", Func = function()
				if type(ClientCtx.travelToBossDoor) == "function" then
					ClientCtx.travelToBossDoor()
				end
			end })
		end

		-- ====================================================================
		-- 2. COMBAT -> PARRY (CLEAN UX — ALL SMART ENGINE DEFENSES BUILT IN)
		-- ====================================================================
		do
			local tab = modParry:AddSubTab("Parry", "shield", "Auto parry, dodge & hitboxes")
			local gbL = tab:AddGroupbox({ Side = "Left",  Name = "Defense",        IconName = "shield-check",       Description = "Smart parry, unblockable dodge & clash" })
			local gbR = tab:AddGroupbox({ Side = "Right", Name = "Timing & Debug", IconName = "sliders-horizontal", Description = "Detection radius, timing lead & telemetry" })

			local tgParry = gbL:AddToggle("ParryEnabled", {
				Text = "Auto Parry", Default = S.parry.enabled,
				Tooltip = "Parries, dodges unblockables, handles clashes and ping timing",
				Callback = function(v)
					if (not v) and S.level and S.level.enabled then
						S.parry.enabled = true
						S.parry.recording = true
						S.parry.logSkips = true
						if ClientCtx.Toggles.ParryEnabled then
							task.defer(function()
								if S.level and S.level.enabled and ClientCtx.Toggles.ParryEnabled then
									pcall(ClientCtx.Toggles.ParryEnabled.SetValue, ClientCtx.Toggles.ParryEnabled, true)
								end
							end)
						end
						notify("Auto Parry", "Auto Parry stays ON while Auto Leveling is active.", 2.5)
						return
					end
					local wasEnabled = S.parry.enabled
					S.parry.enabled = v
					if v then
						S.parry.recording = true
						S.parry.logSkips = true
					elseif wasEnabled then
						PE.clearPending()
					end
				end,
			})
			ClientCtx.Toggles.ParryEnabled = tgParry
			tgParry:AddKeyPicker("ParryKey", { Default = "None", Mode = "Toggle", SyncToggleState = true, Text = "Auto Parry" })

			gbL:AddDropdown("ParryMode", {
				Text = "Style", Default = S.parry.mode,
				Values = { "Smart (Parry+Dodge)", "Parry Only", "Dodge Only", "Block Then Dodge" },
				Callback = function(v) S.parry.mode = v end,
			})

			gbL:AddSlider("ParryChance", {
				Text = "Parry Chance", Default = math.clamp(tonumber(S.parry.parryChance) or 100, 1, 100), Min = 1, Max = 100, Rounding = 0, Suffix = "%",
				Tooltip = "Activation chance per incoming attack (1-100%) so Auto Parry looks natural/closet in PvP",
				Callback = function(v)
					S.parry.parryChance = math.clamp(math.floor((tonumber(v) or 100) + 0.5), 1, 100)
				end,
			})

			bindFlags(gbL, "ParryTargets", "Defend Against", S.parry, {
				{ "Mobs", "parryMobs" },
				{ "Players", "parryPlayers" },
				{ "Fighters", "parryFighters" },
				{ "Projectiles", "parryProjectiles" },
				{ "AoE", "parryAoE" },
			})

			bindFlags(gbL, "ParryAssists", "Assists", S.parry, {
				{ "Auto Counter", "autoCounter" },
			})

			gbL:AddToggle("ParryShowHitboxes", {
				Text = "3D Hitbox Visualizer", Default = S.parry.showHitboxes,
				Tooltip = "Local prediction only. Purple bounds show charge sweep; TTC zone is the queued candidate.",
				Callback = function(v) S.parry.showHitboxes = v end,
			})
			gbL:AddLabel("Disclaimer: Backing up (S key) can cause parry/guardbreak failures — stand still, strafe, or use Shift Lock.", true)
			gbL:AddDivider("Telemetry")
			ui.lblParryStats = gbL:AddLabel("Parry: 0 | Dodge: 0 | Hit: 0 | RTT: 0ms", true)

			gbR:AddSlider("ParryRange", {
				Text = "Detection buffer (+125 studs)", Default = S.parry.range, Min = 25, Max = 200, Rounding = 0, Suffix = " studs",
				Callback = function(v) S.parry.range = v end,
			})

			local tgAdvTiming = gbR:AddToggle("ParryAdvTiming", {
				Text = "Advanced Timing", Default = false,
				Tooltip = "Fine-tune ping compensation, parry lead, guard hold & hitbox padding",
			})
			local depAdv = gbR:AddDependencyBox()
			depAdv:SetupDependencies({ { tgAdvTiming, true } })
			depAdv:AddToggle("ParryPingComp", {
				Text = "Ping Compensation (Live RTT)", Default = S.parry.pingComp ~= false,
				Tooltip = "Leads parry/dodge by live full RTT (2x one-way ping) so high-ping servers parry on time",
				Callback = function(v) S.parry.pingComp = v end,
			})
			depAdv:AddSlider("ParryPingWeight", { Text = "Ping Comp Weight", Default = tonumber(S.parry.pingWeight) or 0.90, Min = 0.50, Max = 1.25, Rounding = 2, Suffix = "x", Callback = function(v) S.parry.pingWeight = v end })
			depAdv:AddSlider("ParryLeadMs", { Text = "Timing Lead", Default = S.parry.leadMs, Min = 0, Max = 160, Rounding = 0, Suffix = "ms", Callback = function(v) S.parry.leadMs = v end })
			depAdv:AddSlider("ParryHoldMs", { Text = "Guard Hold", Default = S.parry.holdMs, Min = 140, Max = 350, Rounding = 0, Suffix = "ms", Callback = function(v) S.parry.holdMs = v end })
			depAdv:AddSlider("ParryExtraRange", { Text = "Hitbox Padding", Default = S.parry.extraRange, Min = 0, Max = 12, Rounding = 1, Suffix = " studs", Callback = function(v) S.parry.extraRange = v end })

			local tgDebug = gbR:AddToggle("ParryDebugMenu", {
				Text = "Telemetry & Logs", Default = false,
				Tooltip = "Telemetry v5 records automatically whenever Auto Parry is ON (remote spam filtered)",
			})
			local depDebug = gbR:AddDependencyBox()
			depDebug:SetupDependencies({ { tgDebug, true } })
			bindFlags(depDebug, "ParryDebugOpts", "Display", S.parry, {
				{ "Response Alerts", "notifyResponse" },
				{ "Telemetry HUD", "logHud" },
			})
			depDebug:AddButton({ Text = "Export Logs (JSON)", Func = function()
				notify("AP Telemetry", PE.exportStatus(), 2.5)
			end }):AddButton({ Text = "Clear Logs", Func = function()
				PE.clearLogs()
				notify("AP Telemetry", "Session logs cleared.", 2)
			end })
		end

		local syncingOreEsp = false
		local function setOreEspEnabled(val)
			if syncingOreEsp then return end
			syncingOreEsp = true
			S.esp.ores = val and true or false
			local T = Library and Library.Toggles
			if S.esp.ores and S.esp.enabled == false then
				S.esp.enabled = true
				if T and T.EspMaster and T.EspMaster.Value ~= true then
					pcall(T.EspMaster.SetValue, T.EspMaster, true)
				end
			end
			if T then
				if T.EspOres and T.EspOres.Value ~= S.esp.ores then
					pcall(T.EspOres.SetValue, T.EspOres, S.esp.ores)
				end
				if T.QuickOreEsp and T.QuickOreEsp.Value ~= S.esp.ores then
					pcall(T.QuickOreEsp.SetValue, T.QuickOreEsp, S.esp.ores)
				end
			end
			syncingOreEsp = false
		end

		local syncingTreeEsp = false
		local function setTreeEspEnabled(val)
			if syncingTreeEsp then return end
			syncingTreeEsp = true
			S.esp.trees = val and true or false
			local T = Library and Library.Toggles
			if S.esp.trees and S.esp.enabled == false then
				S.esp.enabled = true
				if T and T.EspMaster and T.EspMaster.Value ~= true then
					pcall(T.EspMaster.SetValue, T.EspMaster, true)
				end
			end
			if T then
				if T.EspTrees and T.EspTrees.Value ~= S.esp.trees then
					pcall(T.EspTrees.SetValue, T.EspTrees, S.esp.trees)
				end
				if T.QuickTreeEsp and T.QuickTreeEsp.Value ~= S.esp.trees then
					pcall(T.QuickTreeEsp.SetValue, T.QuickTreeEsp, S.esp.trees)
				end
			end
			syncingTreeEsp = false
		end

		-- ====================================================================
		-- 4B. BLATANT -> PLAYER ATTACH & ADVANCED ESP (SEPARATED CLEAN LAYOUT)
		-- ====================================================================
		local refreshBlatantPanel = nil
		do
			local tab = modBlatant:AddSubTab("Player Attach", "zap", "1:1 spine lock, richest player guide & advanced ESP")
			local gbL    = tab:AddGroupbox({ Side = "Left",  Name = "Blatant Player Attach", IconName = "zap",   Description = "1:1 zero-gap spine lock & roll/knockback snap" })
			local gbRich = tab:AddGroupbox({ Side = "Left",  Name = "Richest Players",       IconName = "coins", Description = "Live server wealth · click a row to toggle guide arrow" })
			local gbAdv  = tab:AddGroupbox({ Side = "Right", Name = "Advanced ESP",          IconName = "eye",   Description = "Dedicated gold, Z/S weapon tier & open-bag ESP" })

			-- LEFT TOP: BLATANT PLAYER ATTACH
			local tgAttach = gbL:AddToggle("BlatantAttachEnabled", {
				Text = "Blatant Player Attach", Default = false,
				Tooltip = "Locks 1:1 onto enemy spine (-LookVector) outside forward hitboxes, with instant Roll/AirDash/Knockback snap",
				Callback = function(v)
					S.blatant.attachEnabled = v
					if v then
						local T = ClientCtx.Toggles
						for _, otherId in ipairs({ "FarmEnabled", "LevelEnabled", "BossEnabled", "GatherEnabled", "ChopEnabled", "FishEnabled", "TameEnabled" }) do
							if T[otherId] and T[otherId].Value == true then
								pcall(T[otherId].SetValue, T[otherId], false)
							end
						end
						if S.blatant.syncAutoParry ~= false and not S.parry.enabled and T.ParryEnabled then
							pcall(T.ParryEnabled.SetValue, T.ParryEnabled, true)
						end
					else
						ClientCtx.cancelMove()
					end
				end,
			})
			ClientCtx.Toggles.BlatantAttachEnabled = tgAttach
			tgAttach:AddKeyPicker("BlatantAttachKey", { Default = "None", Mode = "Toggle", SyncToggleState = true, Text = "Latch Behind Player" })

			local ddBlatantMode = gbL:AddDropdown("BlatantTargetMode", {
				Text = "Target Mode", Default = S.blatant.targetMode or "Nearest Player",
				Values = { "Nearest Player", "Richest Player (Col)", "Z/S Tier & Cardinal", "Locked Target", "Lowest HP", "Selected Player" },
				Tooltip = "Richest Player targets highest Col in range; Z/S Tier & Cardinal prioritizes rare drops",
				Callback = function(v) S.blatant.targetMode = v end,
			})

			local playerOpts = type(ClientCtx.getPvpPlayerDropdownValues) == "function"
				and ClientCtx.getPvpPlayerDropdownValues()
				or { "(No Other Players)" }
			if S.blatant.selectedPlayer == "" or not table.find(playerOpts, S.blatant.selectedPlayer) then
				S.blatant.selectedPlayer = playerOpts[1]
			end

			local depSelPl = gbL:AddDependencyBox()
			depSelPl:SetupDependencies({ { ddBlatantMode, "Selected Player" } })
			local ddSelPl = depSelPl:AddDropdown("BlatantPlayerSelect", {
				Text = "Select Player", Values = playerOpts, Default = S.blatant.selectedPlayer,
				Searchable = true, MaxVisibleDropdownItems = 6,
				Callback = function(v) S.blatant.selectedPlayer = tostring(v or "") end,
			})
			local function refreshPvpPlayerDropdown()
				if type(ClientCtx.getPvpPlayerDropdownValues) ~= "function" then return end
				local nextList = ClientCtx.getPvpPlayerDropdownValues()
				if ddSelPl and type(ddSelPl.SetValues) == "function" then
					pcall(ddSelPl.SetValues, ddSelPl, nextList)
				end
			end
			depSelPl:AddButton({ Text = "Refresh Player List", Func = refreshPvpPlayerDropdown })
			ClientCtx.regConn(Players.PlayerAdded:Connect(function()
				task.delay(0.2, function() if isAliveEpoch() then refreshPvpPlayerDropdown() end end)
			end))
			ClientCtx.regConn(Players.PlayerRemoving:Connect(function()
				task.delay(0.2, function() if isAliveEpoch() then refreshPvpPlayerDropdown() end end)
			end))

			gbL:AddToggle("BlatantRollSnap", {
				Text = "Roll & Knockback Snap", Default = S.blatant.rollKnockSnap ~= false,
				Tooltip = "Snaps behind target on dodge, dash or knockback",
				Callback = function(v) S.blatant.rollKnockSnap = v end,
			})
			gbL:AddToggle("BlatantAutoAttack", {
				Text = "Auto Attack (Backstab)", Default = S.blatant.autoAttack ~= false,
				Tooltip = "Auto M1 combo with server PvP Claim packets, roll i-frame timing & Auto Parry hold",
				Callback = function(v) S.blatant.autoAttack = v end,
			})
			bindFlags(gbL, "BlatantCombatOpts", "Offense & Filters", S.blatant, {
				{ "Weave Heavy Finisher", "autoHeavy" },
				{ "Weave Weapon Skills", "autoSkills" },
				{ "Auto-Enable Parry", "syncAutoParry" },
				{ "Sticky Target Lock", "stickyTarget" },
				{ "Ignore Friends & Party", "ignoreFriends" },
				{ "Skip SafeZone Players", "skipSafeZone" },
			}, "Consolidated PvP combat & target safety options")

			S.blatant.backOffset = math.clamp(tonumber(S.blatant.backOffset) or 8.0, 6.0, 8.0)
			gbL:AddSlider("BlatantBackDistV4", {
				Text = "Back Distance", Default = S.blatant.backOffset, Min = 6.0, Max = 8.0, Rounding = 1, Suffix = " st",
				Tooltip = "Distance behind target (6.0 to 8.0 studs, default 8.0)",
				Callback = function(v) S.blatant.backOffset = math.clamp(tonumber(v) or 8.0, 6.0, 8.0) end,
			})
			gbL:AddSlider("BlatantMaxRange", {
				Text = "Max Latch Range", Default = S.blatant.maxRange or 55, Min = 15, Max = 120, Rounding = 0, Suffix = " st",
				Tooltip = "Maximum acquisition radius to lock and pull onto an enemy player",
				Callback = function(v) S.blatant.maxRange = v end,
			})
			gbL:AddSlider("BlatantBurstSpdV2", {
				Text = "Snap / Catch-Up Speed", Default = S.blatant.burstSpeed or 55, Min = 28, Max = 65, Rounding = 0, Suffix = " st/s",
				Tooltip = "Burst catch-up speed on enemy rolls & knockbacks (auto-throttled if ServerMove triggers)",
				Callback = function(v) S.blatant.burstSpeed = v end,
			})

			-- LEFT BOTTOM: SLEEK 1-LINE STATUS BAR + CLICKABLE RICHEST PLAYERS TABLE
			local MAX_RICH_ROWS = 6
			local richRowsUi = {}
			local lastRichVisibleCount = -1
			local richContainer = gbRich and gbRich.Container
			local statusDot = nil
			local statusText = nil
			local clearGuideMiniBtn = nil
			local tableWrap = nil
			local emptyLbl = nil

			if typeof(richContainer) == "Instance" then
				local statusBar = Instance.new("Frame")
				statusBar.Name = "StatusPillBar"
				statusBar.Size = UDim2.new(1, 0, 0, 28)
				statusBar.BackgroundColor3 = Color3.fromRGB(16, 18, 24)
				statusBar.BackgroundTransparency = 0.15
				statusBar.BorderSizePixel = 0
				statusBar.Parent = richContainer
				Instance.new("UICorner", statusBar).CornerRadius = UDim.new(0, 6)
				local sbStroke = Instance.new("UIStroke", statusBar)
				sbStroke.Thickness = 1
				sbStroke.Transparency = 0.35
				sbStroke.Color = Color3.fromRGB(46, 50, 62)

				statusDot = Instance.new("Frame")
				statusDot.Size = UDim2.fromOffset(7, 7)
				statusDot.AnchorPoint = Vector2.new(0, 0.5)
				statusDot.Position = UDim2.new(0, 10, 0.5, 0)
				statusDot.BorderSizePixel = 0
				statusDot.BackgroundColor3 = Color3.fromRGB(115, 122, 138)
				statusDot.Parent = statusBar
				Instance.new("UICorner", statusDot).CornerRadius = UDim.new(1, 0)

				statusText = Instance.new("TextLabel")
				statusText.Position = UDim2.fromOffset(24, 0)
				statusText.Size = UDim2.new(1, -76, 1, 0)
				statusText.BackgroundTransparency = 1
				statusText.Font = Enum.Font.GothamMedium
				statusText.TextSize = 11
				statusText.TextColor3 = Color3.fromRGB(228, 232, 242)
				statusText.TextXAlignment = Enum.TextXAlignment.Left
				statusText.TextTruncate = Enum.TextTruncate.AtEnd
				statusText.Text = "Idle · Click a player row to guide"
				statusText.Parent = statusBar

				clearGuideMiniBtn = Instance.new("TextButton")
				clearGuideMiniBtn.Size = UDim2.fromOffset(44, 18)
				clearGuideMiniBtn.AnchorPoint = Vector2.new(1, 0.5)
				clearGuideMiniBtn.Position = UDim2.new(1, -6, 0.5, 0)
				clearGuideMiniBtn.BackgroundColor3 = Color3.fromRGB(36, 40, 52)
				clearGuideMiniBtn.BackgroundTransparency = 0.15
				clearGuideMiniBtn.BorderSizePixel = 0
				clearGuideMiniBtn.Font = Enum.Font.GothamBold
				clearGuideMiniBtn.TextSize = 9
				clearGuideMiniBtn.TextColor3 = Color3.fromRGB(215, 220, 232)
				clearGuideMiniBtn.Text = "CLEAR"
				clearGuideMiniBtn.AutoButtonColor = false
				clearGuideMiniBtn.Visible = false
				clearGuideMiniBtn.Parent = statusBar
				Instance.new("UICorner", clearGuideMiniBtn).CornerRadius = UDim.new(0, 4)
				clearGuideMiniBtn.MouseButton1Click:Connect(function()
					if type(ClientCtx.clearGuideTarget) == "function" then
						ClientCtx.clearGuideTarget()
					end
					if type(refreshBlatantPanel) == "function" then
						pcall(refreshBlatantPanel)
					end
				end)

				tableWrap = Instance.new("Frame")
				tableWrap.Name = "RichestTable"
				tableWrap.Size = UDim2.new(1, 0, 0, 24 + 28)
				tableWrap.BackgroundColor3 = Color3.fromRGB(13, 14, 19)
				tableWrap.BackgroundTransparency = 0.18
				tableWrap.BorderSizePixel = 0
				tableWrap.ClipsDescendants = true
				tableWrap.Parent = richContainer
				Instance.new("UICorner", tableWrap).CornerRadius = UDim.new(0, 7)
				local twStroke = Instance.new("UIStroke", tableWrap)
				twStroke.Thickness = 1
				twStroke.Transparency = 0.32
				twStroke.Color = Color3.fromRGB(46, 50, 62)

				local hdr = Instance.new("Frame")
				hdr.Size = UDim2.new(1, 0, 0, 23)
				hdr.BackgroundColor3 = Color3.fromRGB(22, 24, 32)
				hdr.BackgroundTransparency = 0.10
				hdr.BorderSizePixel = 0
				hdr.Parent = tableWrap

				local function addHdrCol(txt, posX, widthScale, align, padL, padR)
					local l = Instance.new("TextLabel")
					l.Position = UDim2.new(posX, padL or 0, 0, 0)
					l.Size = UDim2.new(widthScale, -((padL or 0) + (padR or 0)), 1, 0)
					l.BackgroundTransparency = 1
					l.Font = Enum.Font.GothamBold
					l.TextSize = 9
					l.TextColor3 = Color3.fromRGB(132, 138, 154)
					l.TextXAlignment = align
					l.Text = txt
					l.Parent = hdr
				end
				addHdrCol("#  PLAYER", 0.00, 0.35, Enum.TextXAlignment.Left,  10, 4)
				addHdrCol("COL",       0.35, 0.19, Enum.TextXAlignment.Right, 2,  6)
				addHdrCol("WEAPON",    0.54, 0.31, Enum.TextXAlignment.Left,  4,  2)
				addHdrCol("DIST",      0.85, 0.15, Enum.TextXAlignment.Right, 0,  10)

				local sep = Instance.new("Frame")
				sep.Position = UDim2.fromOffset(0, 23)
				sep.Size = UDim2.new(1, 0, 0, 1)
				sep.BorderSizePixel = 0
				sep.BackgroundColor3 = Color3.fromRGB(38, 42, 52)
				sep.Parent = tableWrap

				emptyLbl = Instance.new("TextLabel")
				emptyLbl.Position = UDim2.fromOffset(10, 24)
				emptyLbl.Size = UDim2.new(1, -20, 0, 28)
				emptyLbl.BackgroundTransparency = 1
				emptyLbl.Font = Enum.Font.GothamMedium
				emptyLbl.TextSize = 11
				emptyLbl.TextColor3 = Color3.fromRGB(130, 135, 148)
				emptyLbl.TextXAlignment = Enum.TextXAlignment.Left
				emptyLbl.Text = "No active players in world"
				emptyLbl.Visible = true
				emptyLbl.Parent = tableWrap

				local RANK_COLORS = {
					[1] = Color3.fromRGB(250, 204, 21),
					[2] = Color3.fromRGB(203, 213, 225),
					[3] = Color3.fromRGB(217, 149, 88),
				}

				for idx = 1, MAX_RICH_ROWS do
					local rowBtn = Instance.new("TextButton")
					rowBtn.Name = "Row" .. tostring(idx)
					rowBtn.Position = UDim2.fromOffset(0, 24 + (idx - 1) * 28)
					rowBtn.Size = UDim2.new(1, 0, 0, 28)
					rowBtn.BackgroundColor3 = Color3.fromRGB(28, 31, 40)
					rowBtn.BackgroundTransparency = 1
					rowBtn.BorderSizePixel = 0
					rowBtn.AutoButtonColor = false
					rowBtn.Text = ""
					rowBtn.Visible = false
					rowBtn.Parent = tableWrap

					local bar = Instance.new("Frame")
					bar.Size = UDim2.fromOffset(3, 16)
					bar.Position = UDim2.fromOffset(3, 6)
					bar.BorderSizePixel = 0
					bar.BackgroundColor3 = Color3.fromRGB(52, 211, 153)
					bar.Visible = false
					bar.Parent = rowBtn
					Instance.new("UICorner", bar).CornerRadius = UDim.new(1, 0)

					local cRank = Instance.new("TextLabel")
					cRank.Position = UDim2.fromOffset(9, 0)
					cRank.Size = UDim2.new(0, 16, 1, 0)
					cRank.BackgroundTransparency = 1
					cRank.Font = Enum.Font.GothamBold
					cRank.TextSize = 10
					cRank.TextXAlignment = Enum.TextXAlignment.Left
					cRank.TextColor3 = RANK_COLORS[idx] or Color3.fromRGB(122, 128, 144)
					cRank.Text = tostring(idx)
					cRank.Parent = rowBtn

					local function makeCell(posX, widthScale, align, font, padL, padR)
						local c = Instance.new("TextLabel")
						c.Position = UDim2.new(posX, padL or 0, 0, 0)
						c.Size = UDim2.new(widthScale, -((padL or 0) + (padR or 0)), 1, 0)
						c.BackgroundTransparency = 1
						c.Font = font
						c.TextSize = 11
						c.TextTruncate = Enum.TextTruncate.AtEnd
						c.TextXAlignment = align
						c.TextColor3 = Color3.fromRGB(235, 237, 244)
						c.Text = ""
						c.Parent = rowBtn
						return c
					end

					local cName = makeCell(0.00, 0.35, Enum.TextXAlignment.Left,  Enum.Font.GothamMedium, 26, 4)
					local cCol  = makeCell(0.35, 0.19, Enum.TextXAlignment.Right, Enum.Font.GothamBold,   2,  6)

					local tierBadge = Instance.new("TextLabel")
					tierBadge.AnchorPoint = Vector2.new(0, 0.5)
					tierBadge.Position = UDim2.new(0.54, 4, 0.5, 0)
					tierBadge.Size = UDim2.fromOffset(17, 15)
					tierBadge.BackgroundColor3 = Color3.fromRGB(42, 45, 58)
					tierBadge.BackgroundTransparency = 0.15
					tierBadge.BorderSizePixel = 0
					tierBadge.Font = Enum.Font.GothamBold
					tierBadge.TextSize = 9
					tierBadge.TextColor3 = Color3.fromRGB(245, 247, 252)
					tierBadge.Text = "-"
					tierBadge.Visible = false
					tierBadge.Parent = rowBtn
					Instance.new("UICorner", tierBadge).CornerRadius = UDim.new(0, 4)

					local cGear = makeCell(0.54, 0.31, Enum.TextXAlignment.Left,  Enum.Font.GothamMedium, 25, 2)
					cGear.TextSize = 10
					local cDist = makeCell(0.85, 0.15, Enum.TextXAlignment.Right, Enum.Font.GothamMedium, 0,  10)
					cDist.TextColor3 = Color3.fromRGB(152, 158, 173)

					local rec = {
						btn = rowBtn, bar = bar, rank = cRank, baseRankCol = RANK_COLORS[idx] or Color3.fromRGB(122, 128, 144),
						name = cName, col = cCol, badge = tierBadge, gear = cGear, dist = cDist,
						player = nil, hovered = false, guided = false,
					}
					local function syncRowBg()
						if rec.guided then
							rowBtn.BackgroundColor3 = Color3.fromRGB(20, 48, 38)
							rowBtn.BackgroundTransparency = rec.hovered and 0.25 or 0.42
							bar.Visible = true
						elseif rec.hovered then
							rowBtn.BackgroundColor3 = Color3.fromRGB(36, 40, 52)
							rowBtn.BackgroundTransparency = 0.40
							bar.Visible = false
						else
							rowBtn.BackgroundTransparency = (idx % 2 == 0) and 0.84 or 1
							rowBtn.BackgroundColor3 = Color3.fromRGB(24, 26, 34)
							bar.Visible = false
						end
					end
					rec.syncBg = syncRowBg

					rowBtn.MouseEnter:Connect(function() rec.hovered = true; syncRowBg() end)
					rowBtn.MouseLeave:Connect(function() rec.hovered = false; syncRowBg() end)
					rowBtn.MouseButton1Click:Connect(function()
						if isFreeFloorLocked then
							notifyFreeFloorLocked()
							return
						end
						local tpl = rec.player
						if not tpl or type(ClientCtx.setGuideTarget) ~= "function" then return end
						local active = ClientCtx.setGuideTarget(tpl)
						if active then
							local colVal = tonumber(tpl:GetAttribute("Col")) or 0
							local fmtFn = ClientCtx.fmtColCommas
							local cStr = type(fmtFn) == "function" and fmtFn(colVal) or tostring(colVal)
							notify("Guide Arrow", ("Guiding -> %s (%s Col)"):format(tostring(tpl.DisplayName or tpl.Name), cStr), 2.5)
						else
							notify("Guide Arrow", "Guide cleared.", 1.8)
						end
						if type(refreshBlatantPanel) == "function" then
							pcall(refreshBlatantPanel)
						end
					end)

					richRowsUi[idx] = rec
				end
			else
				ui.lblBlatantStatus = gbRich:AddLabel("Idle")
			end

			-- RIGHT: SEPARATE CLEAN ADVANCED ESP
			local tgAdvEsp = gbAdv:AddToggle("AdvEspEnabled", {
				Text = "Advanced Player ESP", Default = S.advEsp.enabled == true,
				Tooltip = "Independent clean Pill Card ESP showing player Gold/Col, Z/S/A Weapon Tiers, Hotbar & Cardinal Heart",
				Callback = function(v) S.advEsp.enabled = v end,
			})
			ClientCtx.Toggles.AdvEspEnabled = tgAdvEsp
			tgAdvEsp:AddKeyPicker("AdvEspKey", { Default = "None", Mode = "Toggle", SyncToggleState = true, Text = "Advanced ESP" })

			bindFlags(gbAdv, "AdvEspDetails", "ESP Elements", S.advEsp, {
				{ "Gold / Col", "showCol" },
				{ "Weapon & Tier (Held + Hotbar)", "showWeapon" },
				{ "Cardinal Heart & Lives", "showCardinal" },
				{ "Device Tag (Mobile)", "showDevice" },
				{ "3D Tier / Wealth Chams", "showChams" },
				{ "2D Bounding Boxes", "showBoxes" },
				{ "Passive 80m Open-Bag Sniffer", "bagSniffer" },
			}, "Choose which wealth & gear details appear on Advanced ESP pills")

			gbAdv:AddDropdown("AdvEspFilter", {
				Text = "Player Filter", Default = S.advEsp.filterMode or "All Players",
				Values = { "All Players", "Rich / A+ Tier Only", "Z/S Tier & Cardinal Only" },
				Tooltip = "Hide low-value players to focus exclusively on rich targets or Z/S weapon holders",
				Callback = function(v) S.advEsp.filterMode = v end,
			})
			gbAdv:AddSlider("AdvEspRichCol", {
				Text = "Rich Gold Threshold", Default = S.advEsp.richCol or 10000, Min = 1000, Max = 100000, Rounding = 0, Suffix = " Col",
				Tooltip = "Players at or above this Col amount receive Gold accent & chams",
				Callback = function(v) S.advEsp.richCol = v end,
			})
			gbAdv:AddSlider("AdvEspMaxDist", {
				Text = "Max Distance", Default = S.advEsp.maxDist or 1200, Min = 150, Max = 3000, Rounding = 0, Suffix = "m",
				Tooltip = "Independent render distance for Advanced Player ESP",
				Callback = function(v) S.advEsp.maxDist = v end,
			})
			gbAdv:AddButton({
				Text = "Clear Active Guide Arrow",
				Tooltip = "Removes the directional guide arrow selected from the Richest Players table",
				Func = function()
					if type(ClientCtx.clearGuideTarget) == "function" then
						ClientCtx.clearGuideTarget()
					end
					if type(refreshBlatantPanel) == "function" then
						pcall(refreshBlatantPanel)
					end
				end,
			})

			refreshBlatantPanel = function()
				if type(setthreadidentity) == "function" then
					pcall(setthreadidentity, 8)
				end
				local bl = ClientCtx.Blatant
				local gs = ClientCtx.GuideState
				local guidedPl = gs and gs.targetPlayer or nil

				-- 1-line crisp Status Pill Bar
				local lineTxt = "Idle · Click a player row to guide"
				local dotCol = Color3.fromRGB(115, 122, 138)
				local hasGuide = (guidedPl ~= nil and guidedPl.Parent == Players)
				if bl and S.blatant.attachEnabled then
					dotCol = Color3.fromRGB(52, 211, 153)
					if bl.targetPlayer and bl.targetMaxHp > 0 then
						local hpPct = math.floor((bl.targetHp / math.max(1, bl.targetMaxHp)) * 100)
						lineTxt = ("%s · %d%% HP · %.1fst"):format(tostring(bl.status or "Active"), hpPct, tonumber(bl.targetDist) or 0)
					else
						lineTxt = tostring(bl.status or "Scanning Players...")
					end
				elseif hasGuide then
					dotCol = Color3.fromRGB(250, 204, 21)
					lineTxt = ("Guiding -> %s"):format(tostring(guidedPl.DisplayName or guidedPl.Name))
				end
				if statusText then
					statusText.Text = lineTxt
					statusText.Size = hasGuide and UDim2.new(1, -80, 1, 0) or UDim2.new(1, -32, 1, 0)
				elseif ui.lblBlatantStatus and ui.lblBlatantStatus.Text ~= lineTxt then
					ui.lblBlatantStatus:SetText(lineTxt)
				end
				if statusDot then statusDot.BackgroundColor3 = dotCol end
				if clearGuideMiniBtn then clearGuideMiniBtn.Visible = hasGuide end

				-- Update Richest Players interactive table
				if not tableWrap or type(ClientCtx.getServerRichestList) ~= "function" then return end
				local list = ClientCtx.getServerRichestList(MAX_RICH_ROWS)
				if type(setthreadidentity) == "function" then
					pcall(setthreadidentity, 8)
				end
				local count = #list
				local richThresh = tonumber(S.advEsp and S.advEsp.richCol) or 10000
				local fmtShort = ClientCtx.fmtColShort

				if emptyLbl then
					emptyLbl.Visible = (count == 0)
				end

				for idx = 1, MAX_RICH_ROWS do
					local rec = richRowsUi[idx]
					local entry = list[idx]
					if rec then
						if entry then
							local intel = entry.intel or {}
							local isGuided = (guidedPl ~= nil and entry.player == guidedPl)
							rec.player = entry.player
							rec.guided = isGuided
							rec.rank.Text = isGuided and "➤" or tostring(idx)
							rec.rank.TextColor3 = isGuided and Color3.fromRGB(52, 211, 153) or rec.baseRankCol
							rec.name.Text = entry.name
							rec.name.TextColor3 = isGuided and Color3.fromRGB(110, 231, 183) or Color3.fromRGB(238, 240, 246)

							rec.col.Text = (type(fmtShort) == "function" and fmtShort(entry.col) or tostring(entry.col)) .. "c"
							rec.col.TextColor3 = (entry.col >= richThresh) and Color3.fromRGB(250, 204, 21) or Color3.fromRGB(210, 215, 226)

							local badgeTag = nil
							local badgeBg = Color3.fromRGB(48, 52, 66)
							local gearTxt = "-"
							local gearCol = Color3.fromRGB(142, 148, 162)

							if intel.hasCardinal and (intel.tier ~= "Z") then
								badgeTag = "♥"
								badgeBg = Color3.fromRGB(225, 30, 95)
								gearTxt = (intel.cardinalCount and intel.cardinalCount > 1) and ("Cardinal x" .. tostring(intel.cardinalCount)) or "Cardinal"
								gearCol = Color3.fromRGB(248, 113, 145)
							elseif intel.weaponName and intel.weaponName ~= "" then
								gearTxt = intel.weaponName
								if intel.tier == "Z" then
									badgeTag = "Z"
									badgeBg = Color3.fromRGB(225, 30, 95)
									gearCol = Color3.fromRGB(248, 113, 145)
								elseif intel.tier == "S" then
									badgeTag = "S"
									badgeBg = Color3.fromRGB(217, 138, 6)
									gearCol = Color3.fromRGB(252, 211, 77)
								elseif intel.tier == "A" then
									badgeTag = "A"
									badgeBg = Color3.fromRGB(139, 72, 218)
									gearCol = Color3.fromRGB(204, 158, 255)
								elseif intel.tier == "B" then
									badgeTag = "B"
									badgeBg = Color3.fromRGB(48, 116, 214)
									gearCol = Color3.fromRGB(147, 197, 253)
								else
									gearCol = Color3.fromRGB(186, 192, 206)
								end
							end

							if badgeTag then
								rec.badge.Text = badgeTag
								rec.badge.BackgroundColor3 = badgeBg
								rec.badge.Visible = true
								rec.gear.Position = UDim2.new(0.54, 25, 0, 0)
								rec.gear.Size = UDim2.new(0.31, -27, 1, 0)
							else
								rec.badge.Visible = false
								rec.gear.Position = UDim2.new(0.54, 4, 0, 0)
								rec.gear.Size = UDim2.new(0.31, -6, 1, 0)
							end
							rec.gear.Text = gearTxt
							rec.gear.TextColor3 = gearCol

							if entry.dist < 0 then
								rec.dist.Text = "-"
							elseif intel.bossRoom and entry.dist > 2500 then
								rec.dist.Text = "Boss"
							elseif entry.approx then
								rec.dist.Text = "~" .. tostring(entry.dist) .. "m"
							else
								rec.dist.Text = tostring(entry.dist) .. "m"
							end

							rec.btn.Visible = true
							rec.syncBg()
						else
							rec.player = nil
							rec.guided = false
							rec.btn.Visible = false
						end
					end
				end

				local effRows = math.max(count, 1)
				local expectedH = 24 + effRows * 28
				local curContainerH = (typeof(richContainer) == "Instance" and richContainer:IsA("GuiObject")) and richContainer.AbsoluteSize.Y or 0
				local needsResize = (effRows ~= lastRichVisibleCount)
					or (tableWrap.Size.Y.Offset ~= expectedH)
					or (curContainerH > 0 and curContainerH < (expectedH + 38))
				if needsResize then
					lastRichVisibleCount = effRows
					tableWrap.Size = UDim2.new(1, 0, 0, expectedH)
					if gbRich and type(gbRich.Resize) == "function" then
						pcall(gbRich.Resize, gbRich, true)
					end
					if tab and type(tab.RefreshSides) == "function" then
						pcall(tab.RefreshSides, tab)
					end
					task.defer(function()
						if not isAliveEpoch() then return end
						if gbRich and type(gbRich.Resize) == "function" then
							pcall(gbRich.Resize, gbRich, true)
						end
						if tab and type(tab.RefreshSides) == "function" then
							pcall(tab.RefreshSides, tab)
						end
					end)
				end
			end

			ClientCtx.refreshBlatantPanel = refreshBlatantPanel
			task.defer(function()
				if isAliveEpoch() and type(refreshBlatantPanel) == "function" then
					local okR, errR = pcall(refreshBlatantPanel)
					if not okR then _G.__ClientRichErr = tostring(errR) end
				end
			end)
			task.delay(0.85, function()
				if isAliveEpoch() and type(refreshBlatantPanel) == "function" then
					pcall(refreshBlatantPanel)
				end
			end)
			ClientCtx.regConn(Players.PlayerAdded:Connect(function()
				task.delay(0.5, function()
					if isAliveEpoch() and type(refreshBlatantPanel) == "function" then
						pcall(refreshBlatantPanel)
					end
				end)
			end))
			ClientCtx.regConn(Players.PlayerRemoving:Connect(function()
				task.delay(0.25, function()
					if isAliveEpoch() and type(refreshBlatantPanel) == "function" then
						pcall(refreshBlatantPanel)
					end
				end)
			end))
		end

		-- ====================================================================
		-- 4C. BLATANT -> TARGET LOCK (DEDICATED PLAYER LOCK-ON)
		-- ====================================================================
		do
			local tabLock = modBlatant:AddSubTab("Target Lock", "crosshair", "Lock camera & facing onto enemy players (native LockOn is NPC-only)")
			local gbLockL = tabLock:AddGroupbox({ Side = "Left",  Name = "Player Target Lock",    IconName = "crosshair", Description = "Target selection, keybind & cycle controls" })
			local gbLockR = tabLock:AddGroupbox({ Side = "Right", Name = "Lock Options & Camera", IconName = "camera",    Description = "Camera framing, facing & marker settings" })

			local tgLock = gbLockL:AddToggle("PlayerLockEnabled", {
				Text = "Enable Player Target Lock", Default = false,
				Tooltip = "Locks camera and/or facing onto another player (native LockOn blocks players)",
				Callback = function(v)
					S.playerLock.enabled = v
					if not v and ClientCtx.PlayerLock and type(ClientCtx.PlayerLock.clear) == "function" then
						ClientCtx.PlayerLock.clear("Idle")
					end
				end,
			})
			ClientCtx.Toggles.PlayerLockEnabled = tgLock
			tgLock:AddKeyPicker("PlayerLockKey", { Default = "None", Mode = "Toggle", SyncToggleState = true, Text = "Player Target Lock" })

			local ddLockMode = gbLockL:AddDropdown("PlayerLockMode", {
				Text = "Target Mode", Default = S.playerLock.targetMode or "Nearest to Crosshair",
				Values = { "Nearest to Crosshair", "Nearest Player", "Lowest HP", "Selected Player" },
				Tooltip = "Choose how Player Target Lock picks its target",
				Callback = function(v) S.playerLock.targetMode = v end,
			})

			local lockOpts = type(ClientCtx.getPvpPlayerDropdownValues) == "function"
				and ClientCtx.getPvpPlayerDropdownValues()
				or { "(No Other Players)" }
			if S.playerLock.selectedPlayer == "" or not table.find(lockOpts, S.playerLock.selectedPlayer) then
				S.playerLock.selectedPlayer = lockOpts[1]
			end

			local depLockSel = gbLockL:AddDependencyBox()
			depLockSel:SetupDependencies({ { ddLockMode, "Selected Player" } })
			local ddLockSel = depLockSel:AddDropdown("PlayerLockSelect", {
				Text = "Select Player", Values = lockOpts, Default = S.playerLock.selectedPlayer,
				Searchable = true, MaxVisibleDropdownItems = 6,
				Callback = function(v) S.playerLock.selectedPlayer = tostring(v or "") end,
			})
			local function refreshLockPlayerDropdown()
				if type(ClientCtx.getPvpPlayerDropdownValues) ~= "function" then return end
				local nextList = ClientCtx.getPvpPlayerDropdownValues()
				if ddLockSel and type(ddLockSel.SetValues) == "function" then
					pcall(ddLockSel.SetValues, ddLockSel, nextList)
				end
			end
			depLockSel:AddButton({ Text = "Refresh Player List", Func = refreshLockPlayerDropdown })
			ClientCtx.regConn(Players.PlayerAdded:Connect(function()
				task.delay(0.2, function() if isAliveEpoch() then refreshLockPlayerDropdown() end end)
			end))
			ClientCtx.regConn(Players.PlayerRemoving:Connect(function()
				task.delay(0.2, function() if isAliveEpoch() then refreshLockPlayerDropdown() end end)
			end))

			gbLockL:AddButton({
				Text = "Cycle Target Left (<)",
				Func = function()
					if ClientCtx.PlayerLock and type(ClientCtx.PlayerLock.cycleTarget) == "function" then
						ClientCtx.PlayerLock.cycleTarget(-1)
					end
				end,
			})
			gbLockL:AddButton({
				Text = "Cycle Target Right (>)",
				Func = function()
					if ClientCtx.PlayerLock and type(ClientCtx.PlayerLock.cycleTarget) == "function" then
						ClientCtx.PlayerLock.cycleTarget(1)
					end
				end,
			})
			gbLockL:AddButton({
				Text = "Unlock Target",
				Func = function()
					if ClientCtx.Toggles.PlayerLockEnabled and ClientCtx.Toggles.PlayerLockEnabled.Value then
						pcall(ClientCtx.Toggles.PlayerLockEnabled.SetValue, ClientCtx.Toggles.PlayerLockEnabled, false)
					elseif ClientCtx.PlayerLock and type(ClientCtx.PlayerLock.clear) == "function" then
						ClientCtx.PlayerLock.clear("Idle")
					end
				end,
			})

			local lblLockStatus = gbLockL:AddLabel("Lock Status: Idle", true)
			ClientCtx.regTask(task.spawn(function()
				while isAliveEpoch() do
					if lblLockStatus and ClientCtx.PlayerLock then
						pcall(lblLockStatus.SetText, lblLockStatus, "Lock Status: " .. tostring(ClientCtx.PlayerLock.status or "Idle"))
					end
					task.wait(0.15)
				end
			end))

			bindFlags(gbLockR, "PlayerLockOpts", "Lock Options", S.playerLock, {
				{ "Lock Camera", "lockCamera" },
				{ "Face Target", "faceTarget" },
				{ "Show Target Marker", "showMarker" },
				{ "Sticky Target", "stickyTarget" },
				{ "Ignore Friends & Party", "ignoreFriends" },
				{ "Skip SafeZone Players", "skipSafeZone" },
			}, "Camera, character facing, marker & safety filters")

			gbLockR:AddSlider("PlayerLockRange", {
				Text = "Max Lock Range", Default = S.playerLock.maxRange or 120, Min = 20, Max = 250, Rounding = 0, Suffix = " st",
				Tooltip = "Maximum distance to acquire and hold lock on a player",
				Callback = function(v) S.playerLock.maxRange = v end,
			})
			gbLockR:AddSlider("PlayerLockSmooth", {
				Text = "Camera Smoothness", Default = S.playerLock.smoothness or 12, Min = 4, Max = 30, Rounding = 0,
				Tooltip = "Higher = snappier camera tracking (default 12 matches native LockOn)",
				Callback = function(v) S.playerLock.smoothness = v end,
			})
			gbLockR:AddSlider("PlayerLockHeight", {
				Text = "Aim Height Offset", Default = S.playerLock.lockHeightOffset or 1.2, Min = -2.0, Max = 4.0, Rounding = 1, Suffix = " st",
				Tooltip = "Vertical offset for camera aim point and diamond marker",
				Callback = function(v) S.playerLock.lockHeightOffset = v end,
			})
		end

		-- ====================================================================
		-- 5. WORLD -> MINING & MARKET (CLEAN AUTO MINE, ORE ESP & BAZAAR)
		-- ====================================================================
		do
			local tab = modMining:AddSubTab("Mining & Market", "pickaxe", "Danger-aware Auto Mine, Ore ESP & Bazaar selling")
			local gbL = tab:AddGroupbox({ Side = "Left",  Name = "Auto Mine",    IconName = "pickaxe", Description = "Smart vein priority, aggro evasion & built-in tool/patrol" })
			local gbR = tab:AddGroupbox({ Side = "Right", Name = "ESP & Market", IconName = "coins",   Description = "Red Iron / Iron Ore ESP & automated Bazaar selling" })

			local tgGather = gbL:AddToggle("GatherEnabled", {
				Text = "Auto Mine", Default = S.gather.enabled,
				Tooltip = "Tool purchases are off unless explicitly allowed for this session.",
				Callback = function(v)
					S.gather.enabled = v
					if v then
						local T = ClientCtx.Toggles
						if S.fish.enabled and T.FishEnabled then pcall(T.FishEnabled.SetValue, T.FishEnabled, false) end
						if S.chop.enabled and T.ChopEnabled then pcall(T.ChopEnabled.SetValue, T.ChopEnabled, false) end
						if S.farm.enabled and T.FarmEnabled then pcall(T.FarmEnabled.SetValue, T.FarmEnabled, false) end
						if S.level.enabled and T.LevelEnabled then pcall(T.LevelEnabled.SetValue, T.LevelEnabled, false) end
						if S.quest.enabled and T.QuestEnabled then pcall(T.QuestEnabled.SetValue, T.QuestEnabled, false) end
					else
						if ClientCtx.GatherState then
							ClientCtx.GatherState.status = "Idle"
							ClientCtx.GatherState.targetLabel = "-"
						end
						ClientCtx.cancelMove()
					end
				end,
			})
			ClientCtx.Toggles.GatherEnabled = tgGather
			tgGather:AddKeyPicker("GatherKey", { Default = "None", Mode = "Toggle", SyncToggleState = true, Text = "Auto Mine" })

			gbL:AddToggle("SessionBuyTool", {
				Text = "Allow tool purchases this session", Default = false,
				Callback = function(v) S.gather.autoBuyTool = v end,
			})
			local ddMineMode = gbL:AddDropdown("MineMode", {
				Text = "Mine Mode", Default = S.gather.mineMode or "Smart Ores (Auto Train)",
				Values = { "Smart Ores (Auto Train)", "Target Ores Only", "All Gathering" },
				Tooltip = "Smart Ores mines Stone/Coal until Mining Lv unlocks target ores; Target Ores skips training; All Gathering adds wood/herbs/chests",
				Callback = function(v) S.gather.mineMode = v end,
			})
			gbL:AddDropdown("MineRouteMode", {
				Text = "Route Mode", Default = S.gather.routeMode or "Ore Circuit (Recommended)",
				Values = { "Ore Circuit (Recommended)", "Dynamic Scan" },
				Tooltip = "Ore Circuit sweeps curated Floor 1 ore clusters in a respawn-timed loop (zero random searching); Dynamic Scan free-roams",
				Callback = function(v) S.gather.routeMode = v end,
			})
			local depSkills = gbL:AddDependencyBox()
			depSkills:SetupDependencies({ { ddMineMode, "All Gathering" } })
			bindMulti(depSkills, "GatherSkills", "All Gather Skills", S.gather, "selectedSkills", { "Mining", "Lumbering", "Alchemy", "Looting" })

			bindMulti(gbL, "MineOresFilter", "Target Ores", S.gather, "selectedOres", ClientCtx.ORE_KEYS_ORDER, "Select which veins Auto Mine targets")
			gbL:AddDropdown("MinePriority", {
				Text = "Priority", Default = S.gather.priorityMode or "High-Value Ores",
				Values = { "High-Value Ores", "Best Mining XP", "Nearest Node" },
				Callback = function(v) S.gather.priorityMode = v end,
			})
			gbL:AddDropdown("MineSmeltMode", {
				Text = "Auto Forge / Smelt", Default = S.gather.autoSmeltMode or "Off",
				Values = { "Off", "Craft Steel Pickaxe", "Smelt Ores -> Ingots", "Smelt Profitable Only" },
				Tooltip = "Off = max Col (raw ores sell higher); Craft Steel Pickaxe forges Pickaxe at Smithing Lv.35; Smelt Ores raises Smithing Lv",
				Callback = function(v) S.gather.autoSmeltMode = v end,
			})
			gbL:AddSlider("ForgeTriggerCount", {
				Text = "Forge at Stack", Default = math.clamp(tonumber(S.gather.forgeTriggerCnt) or 15, 10, 100), Min = 10, Max = 100, Rounding = 0, Suffix = " ores",
				Tooltip = "Minimum ores/ingots in bag before Auto Forge returns to Furnace (Forge / Smelt Now ignores minimum)",
				Callback = function(v) S.gather.forgeTriggerCnt = v end,
			})
			gbL:AddButton({ Text = "Forge / Smelt Now", Tooltip = "Smelts ores / crafts Steel Pickaxe using current mode (defaults to Smelt Ores if Off)", Func = function()
				if type(ClientCtx.runAutoSmelt) == "function" then
					task.spawn(function()
						local ok, msg = ClientCtx.runAutoSmelt(true)
						notify("Auto Forge", tostring(msg or (ok and "Crafted!" or "Nothing crafted")), 3.5)
					end)
				end
			end })
			gbL:AddToggle("MineAvoidDanger", {
				Text = "Avoid Danger Areas (Mobs)", Default = S.gather.avoidDanger ~= false,
				Tooltip = "Skips veins inside mob aggro circles / high-level SpawnZones and retreats if ambushed",
				Callback = function(v) S.gather.avoidDanger = v end,
			})

			gbL:AddDivider("Session")
			ui.lblGatherStatus = gbL:AddLabel("Idle · Mining Lv.0", true)
			ui.lblMineBag      = gbL:AddLabel("Sell Queue: Empty", true)

			-- Right Groupbox: Quick Ore ESP & Clean Bazaar Seller
			gbR:AddToggle("QuickOreEsp", {
				Text = "Ore ESP (Red Iron & Iron)", Default = S.esp.ores,
				Tooltip = "Color-coded 3D Chams, live Bazaar prices & danger tags (synced with Player -> Visuals)",
				Callback = function(v) setOreEspEnabled(v) end,
			})

			gbR:AddDivider("Bazaar Auto Seller")
			local tgBaz = gbR:AddToggle("SessionBazaarAutoSell", {
				Text = "Auto Sell at Bazaar", Default = S.gather.autoBazaarSell,
				Tooltip = "Automatically glides to nearest Bazaar Broker & lists checked ores when stack reaches threshold",
				Callback = function(v) S.gather.autoBazaarSell = v end,
			})
			gbR:AddSlider("BazaarTriggerCount", {
				Text = "Sell at Stack", Default = math.clamp(tonumber(S.gather.bazaarTriggerCnt) or 15, 10, 100), Min = 10, Max = 100, Rounding = 0, Suffix = " ores",
				Tooltip = "Minimum per-ore/ingot bag count (10-100) before Auto Sell goes to Bazaar (Sell Ores Now ignores minimum)",
				Callback = function(v) S.gather.bazaarTriggerCnt = v end,
			})
			local depBaz = gbR:AddDependencyBox()
			depBaz:SetupDependencies({ { tgBaz, true } })
			depBaz:AddSlider("BazaarUndercut", {
				Text = "Undercut Market", Default = S.gather.bazaarUndercut or 1, Min = 0, Max = 25, Rounding = 0, Suffix = " Col",
				Tooltip = "Lists each ore at (lowest Bazaar unit price - undercut), guarded by safe anti-dump floor",
				Callback = function(v) S.gather.bazaarUndercut = v end,
			})
			bindMulti(gbR, "BazaarSellItems", "Market Ores", S.gather, "bazaarItems", ClientCtx.BAZAAR_ORE_KEYS, "Whitelisted ores to list on Bazaar")
			gbR:AddButton({ Text = "Sell Ores Now", Func = function()
				if type(ClientCtx.runBazaarOreSell) == "function" then
					task.spawn(function()
						local ok, msg = ClientCtx.runBazaarOreSell(true)
						notify("Bazaar", tostring(msg or (ok and "Listed ores!" or "Nothing listed")), 3.5)
					end)
				end
			end })

			gbR:AddDivider("Market")
			ui.lblBazaarPrices = gbR:AddLabel("Lowest: Syncing...", true)
			ui.lblBazaarStatus = gbR:AddLabel("Bazaar: Syncing · Slots unknown", true)
		end

		-- ====================================================================
		-- 5L. WORLD -> LUMBERING (ADAPTIVE AUTO CHOP, TREE ESP & BAZAAR WOOD)
		-- ====================================================================
		do
			local tab = modLumber:AddSubTab("Lumbering", "axe", "Adaptive Auto Chop, Tree ESP & Bazaar wood selling")
			local gbL = tab:AddGroupbox({ Side = "Left",  Name = "Auto Chop",        IconName = "axe",   Description = "Smart tree adaptation, SpiritTree skip, anti-stuck patrol & aggro evade" })
			local gbR = tab:AddGroupbox({ Side = "Right", Name = "Tree ESP & Market", IconName = "coins", Description = "Logs/Bark ESP & automated Bazaar wood selling" })

			local tgChop = gbL:AddToggle("ChopEnabled", {
				Text = "Auto Chop", Default = S.chop.enabled,
				Tooltip = "Adapts automatically to choppable trees on your floor and skips stuck/unreachable trees.",
				Callback = function(v)
					S.chop.enabled = v
					if v then
						local T = ClientCtx.Toggles
						if S.gather.enabled and T.GatherEnabled then pcall(T.GatherEnabled.SetValue, T.GatherEnabled, false) end
						if S.fish.enabled and T.FishEnabled then pcall(T.FishEnabled.SetValue, T.FishEnabled, false) end
						if S.farm.enabled and T.FarmEnabled then pcall(T.FarmEnabled.SetValue, T.FarmEnabled, false) end
						if S.level.enabled and T.LevelEnabled then pcall(T.LevelEnabled.SetValue, T.LevelEnabled, false) end
						if S.quest.enabled and T.QuestEnabled then pcall(T.QuestEnabled.SetValue, T.QuestEnabled, false) end
					else
						if ClientCtx.ChopState then
							ClientCtx.ChopState.status = "Idle"
							ClientCtx.ChopState.targetLabel = "-"
						end
						ClientCtx.cancelMove()
					end
				end,
			})
			ClientCtx.Toggles.ChopEnabled = tgChop
			tgChop:AddKeyPicker("ChopKey", { Default = "None", Mode = "Toggle", SyncToggleState = true, Text = "Auto Chop" })

			gbL:AddToggle("ChopBuyTool", {
				Text = "Allow axe purchases this session", Default = false,
				Callback = function(v) S.chop.autoBuyTool = v end,
			})
			gbL:AddDropdown("ChopMode", {
				Text = "Chop Mode", Default = S.chop.chopMode or "Smart Trees (Auto Train)",
				Values = { "Smart Trees (Auto Train)", "Target Trees Only" },
				Tooltip = "Smart Trees adapts down to trainable Pine/Oak/Birch when target trees are locked or missing",
				Callback = function(v) S.chop.chopMode = v end,
			})
			bindMulti(gbL, "ChopTreesFilter", "Target Trees", S.chop, "selectedTrees", ClientCtx.WOOD_KEYS_ORDER, "Select which trees Auto Chop targets")
			gbL:AddDropdown("ChopPriority", {
				Text = "Priority", Default = S.chop.priorityMode or "High-Value Trees",
				Values = { "High-Value Trees", "Best Lumbering XP", "Nearest Tree" },
				Callback = function(v) S.chop.priorityMode = v end,
			})
			gbL:AddToggle("ChopAvoidDanger", {
				Text = "Avoid Danger Areas (Mobs)", Default = S.chop.avoidDanger ~= false,
				Tooltip = "Skips trees inside mob aggro zones and retreats rapidly if ambushed",
				Callback = function(v) S.chop.avoidDanger = v end,
			})

			gbL:AddDivider("Session")
			ui.lblChopStatus = gbL:AddLabel("Idle · Lumbering Lv.0", true)
			ui.lblChopBag    = gbL:AddLabel("Sell Queue: Empty", true)

			gbR:AddToggle("QuickTreeEsp", {
				Text = "Tree ESP (Logs & Barks)", Default = S.esp.trees,
				Tooltip = "Color-coded 3D Chams, live Bazaar prices & danger tags (synced with Player -> Visuals)",
				Callback = function(v) setTreeEspEnabled(v) end,
			})

			gbR:AddDivider("Bazaar Auto Seller")
			local tgChopBaz = gbR:AddToggle("ChopBazaarAutoSell", {
				Text = "Auto Sell Wood at Bazaar", Default = S.chop.autoBazaarSell,
				Tooltip = "Automatically glides to nearest Bazaar Broker & lists checked logs/bark when stack reaches threshold",
				Callback = function(v) S.chop.autoBazaarSell = v end,
			})
			gbR:AddSlider("ChopBazaarTriggerCount", {
				Text = "Sell at Stack", Default = math.clamp(tonumber(S.chop.bazaarTriggerCnt) or 15, 10, 100), Min = 10, Max = 100, Rounding = 0, Suffix = " wood",
				Tooltip = "Minimum per-log/bark bag count (10-100) before Auto Sell goes to Bazaar",
				Callback = function(v) S.chop.bazaarTriggerCnt = v end,
			})
			local depChopBaz = gbR:AddDependencyBox()
			depChopBaz:SetupDependencies({ { tgChopBaz, true } })
			depChopBaz:AddSlider("ChopBazaarUndercut", {
				Text = "Undercut Market", Default = S.chop.bazaarUndercut or 1, Min = 0, Max = 25, Rounding = 0, Suffix = " Col",
				Tooltip = "Lists each log/bark at (lowest Bazaar unit price - undercut), guarded by safe anti-dump floor",
				Callback = function(v) S.chop.bazaarUndercut = v end,
			})
			bindMulti(gbR, "ChopBazaarSellItems", "Market Wood", S.chop, "bazaarItems", ClientCtx.BAZAAR_WOOD_KEYS, "Whitelisted logs/bark to list on Bazaar")
			gbR:AddButton({ Text = "Sell Wood Now", Func = function()
				if type(ClientCtx.runBazaarWoodSell) == "function" then
					task.spawn(function()
						local ok, msg = ClientCtx.runBazaarWoodSell(true)
						notify("Bazaar", tostring(msg or (ok and "Listed wood!" or "Nothing listed")), 3.5)
					end)
				end
			end })

			gbR:AddDivider("Market")
			ui.lblWoodBazaarPrices = gbR:AddLabel("Lowest: Syncing...", true)
			ui.lblWoodBazaarStatus = gbR:AddLabel("Bazaar: Syncing · Slots unknown", true)
		end

		-- ====================================================================
		-- 5A. WORLD -> FISHING
		-- ====================================================================
		do
			local tab = modFishing:AddSubTab("Fishing", "fish", "100% Perfect Catch, underground safe fish, cooking & webhook")
			local gbL = tab:AddGroupbox({ Side = "Left",  Name = "Auto Fish & Prep",    IconName = "fish", Description = "Cast, hook, perfect reel, underground & cooking" })
			local gbR = tab:AddGroupbox({ Side = "Right", Name = "Webhook & Telemetry", IconName = "bell", Description = "Discord catch alerts, water travel & session" })

			local tgFish = gbL:AddToggle("FishEnabled", {
				Text = "Auto Fish", Default = S.fish.enabled,
				Tooltip = "Rod purchases and cooking require separate permission for each session.",
				Callback = function(v)
					S.fish.enabled = v
					if v then
						local T = ClientCtx.Toggles
						if S.gather.enabled and T.GatherEnabled then pcall(T.GatherEnabled.SetValue, T.GatherEnabled, false) end
						if S.chop.enabled and T.ChopEnabled then pcall(T.ChopEnabled.SetValue, T.ChopEnabled, false) end
					end
				end,
			})
			ClientCtx.Toggles.FishEnabled = tgFish
			gbL:AddDropdown("FishWaterFilter", {
				Text = "Water Spot", Default = S.fish.waterFilter,
				Values = { "Any", "Lake / Pond", "River / Stream" },
				Tooltip = "Lake/Pond = Lake Perch; River/Stream = River Trout; Any = closest water (Blue Carp & Cardinal Heart everywhere)",
				Callback = function(v) S.fish.waterFilter = v end,
			})
			local tgFishUG = gbL:AddToggle("FishUnderground", {
				Text = "Underground Safe Fish", Default = S.fish.underground,
				Tooltip = "Tucks beneath solid shoreline while fishing so mobs/players can't hit you (auto-surfaces on ServerMove)",
				Callback = function(v) S.fish.underground = v end,
			})
			local depFishUG = gbL:AddDependencyBox()
			depFishUG:SetupDependencies({ { tgFishUG, true } })
			depFishUG:AddSlider("FishUndergroundDepth", {
				Text = "Underground Depth", Default = S.fish.undergroundDepth, Min = 4.5, Max = 9.5, Rounding = 1, Suffix = "m",
				Callback = function(v) S.fish.undergroundDepth = v end,
			})
			local tgFishHop = gbL:AddToggle("FishProxHop", {
				Text = "Auto Hop When Player Near", Default = S.fish.proxHop == true,
				Tooltip = "Automatically hops to the lowest-population server on your current Floor via the in-game Server List when another player approaches within 150 studs",
				Callback = function(v) S.fish.proxHop = v end,
			})
			local depFishHop = gbL:AddDependencyBox()
			depFishHop:SetupDependencies({ { tgFishHop, true } })
			S.fish.proxHopDist = math.clamp(tonumber(S.fish.proxHopDist) or 150, 50, 300)
			depFishHop:AddSlider("FishProxHopDist", {
				Text = "Hop Trigger Distance", Default = S.fish.proxHopDist, Min = 50, Max = 300, Rounding = 0, Suffix = " st",
				Tooltip = "Trigger Floor Server List hop when an active player enters this radius (default 150 studs)",
				Callback = function(v) S.fish.proxHopDist = math.clamp(tonumber(v) or 150, 50, 300) end,
			})
			gbL:AddToggle("SessionFishAutoBuyRod", {
				Text = "Allow rod purchase this session", Default = S.fish.autoBuyRod,
				Tooltip = "Requires 150 Col already in hand. No automatic quests or repeat purchase on timeout.",
				Callback = function(v) S.fish.autoBuyRod = v end,
			})
			gbL:AddToggle("SessionFishAutoCook", {
				Text = "Auto Cook Fish (To 40 + Carp)", Default = S.fish.autoCookFish,
				Tooltip = "Uses fish from your bag. After an unconfirmed batch, check inventory before toggling back on.",
				Callback = function(v)
					S.fish.autoCookFish = v
					if v and ClientCtx.FishState then ClientCtx.FishState.cookUnconfirmed = false end
				end,
			})
			gbL:AddToggle("SessionFishAutoEatLuck", {
				Text = "Auto Eat Grilled Carp (+8 Luck)", Default = S.fish.autoEatLuckFood,
				Tooltip = "Automatically eats Grilled Blue Carp every 15m for +8 Fishing Luck if in inventory",
				Callback = function(v) S.fish.autoEatLuckFood = v end,
			})
			gbL:AddToggle("SessionFishAutoFreshBait", {
				Text = "Auto Turn-In Fresh Bait (XP+Col)", Default = S.fish.autoFreshBait,
				Tooltip = "Unlocks Supper for Joe (3 Perch) & turns in repeatable Fresh Bait (5 Minnows -> +50 XP & +16 Col) at Fisherman Joe next to Lake Campfire",
				Callback = function(v) S.fish.autoFreshBait = v end,
			})
			local tgFishWh = gbR:AddToggle("SessionFishWebhookOn", {
				Text = "Fishing Discord Webhook", Default = S.fish.webhookEnabled,
				Tooltip = "Sends catch, character, session and bag details to your dedicated URL. No group mentions.",
				Callback = function(v) S.fish.webhookEnabled = v end,
			})
			local depFishWh = gbR:AddDependencyBox()
			depFishWh:SetupDependencies({ { tgFishWh, true } })
			depFishWh:AddDropdown("FishWebhookMode", {
				Text = "Alert Mode", Default = S.fish.webhookMode,
				Values = { "All Catches", "Rare & Records", "Cardinal Only" },
				Callback = function(v) S.fish.webhookMode = v end,
			})
			depFishWh:AddInput("SessionFishWebhookUrl", {
				Text = "Fish Webhook URL", Default = S.fish.webhookUrl, ClearTextOnFocus = false,
				Placeholder = "Dedicated Discord URL (session only)",
				Callback = function(v) S.fish.webhookUrl = tostring(v or "") end,
			})
			depFishWh:AddButton({ Text = "Test Fish Webhook", Func = function()
				local ok = ClientCtx.sendWebhook("Fishing Webhook Test", "Test message; no catch or bag data.", 3718648,
					{ channel = "fish", test = true, footerText = "Link Start" })
				if not ok then notify("Fish Webhook", "Not queued. Check the toggle and dedicated URL.", 3) end
			end })
			gbR:AddButton({ Text = "Glide to Nearest Water", Func = function()
				local hrp = ClientCtx.getHRP()
				if not hrp then return end
				if type(ClientCtx.findNearestShoreSpot) == "function" then
					local shorePos, wPt = ClientCtx.findNearestShoreSpot(hrp.Position, S.fish.waterFilter)
					if shorePos and wPt then
						local d = (shorePos - hrp.Position).Magnitude
						task.spawn(function() ClientCtx.moveToCFrame(CFrame.lookAt(shorePos, Vector3.new(wPt.X, shorePos.Y, wPt.Z))) end)
						notify("Travel", ("Gliding to %s shore (%dm)"):format(tostring(S.fish.waterFilter), math.floor(d)), 2.5)
						return
					end
				end
				notify("Travel", "No matching water streamed nearby.", 2.5)
			end })
			gbR:AddDivider("Session")
			ui.lblFishStatus = gbR:AddLabel("Fish: Idle | Catches: 0", true)
			ui.lblFishStats  = gbR:AddLabel("Perf: 0 | 2x: 0 | Carp: 0 | Hearts: 0", true)
		end

		-- ====================================================================
		-- 5B. WORLD -> TAMING (AUTO PATROL, TRUST APPROACH & PERFECT FEED)
		-- ====================================================================
		do
			local tab = modTaming:AddSubTab("Taming", "heart", "Auto patrol tameable mobs & perfect feed")
			local gbL = tab:AddGroupbox({ Side = "Left",  Name = "Auto Tame Patrol",      IconName = "paw-print", Description = "Patrol mobs, Befriend roll & approach" })
			local gbR = tab:AddGroupbox({ Side = "Right", Name = "Feed, Mounts & Status", IconName = "utensils",  Description = "Perfect feed timing & patrol stats" })

			local tameValues = ClientCtx.TameDropdownValues or { "All Tameable", "Wolf (Wolf Cub)", "Ragout Rabbit", "Snow Rabbit", "Truffle Mole" }
			gbL:AddToggle("TameEnabled", {
				Text = "Enable Auto Tame", Default = S.tame.enabled,
				Tooltip = "Patrols tameable mobs (<40 studs) to trigger Befriend roll, approaches friendly mobs, and auto-feeds",
				Callback = function(v)
					S.tame.enabled = v
					if not v then ClientCtx.cancelMove() end
				end,
			})
			gbL:AddDropdown("TameTargetMob", {
				Text = "Target Mob", Default = S.tame.targetMob, Values = tameValues,
				Searchable = true, MaxVisibleDropdownItems = 6,
				Callback = function(v) S.tame.targetMob = v end,
			})
			gbL:AddDropdown("TameOnFailedRoll", {
				Text = "On Failed Roll", Default = S.tame.onFailedRoll,
				Values = { "Kill Failed Mob", "Server Hop", "Wait Cooldown" },
				Tooltip = "Kill Failed Mob forces fresh respawns (+XP), Server Hop jumps when all mobs are on CD, Wait Cooldown skips for 10m",
				Callback = function(v) S.tame.onFailedRoll = v end,
			})
			gbL:AddToggle("TameAutoPatrol", {
				Text = "Auto Patrol / Glide to Mobs", Default = S.tame.autoPatrol,
				Tooltip = "Automatically glides within 40 studs of eligible mobs (skips failed mobs for 600s server cooldown)",
				Callback = function(v) S.tame.autoPatrol = v end,
			})
			gbL:AddToggle("TameAutoApproach", {
				Text = "Auto Approach Friendly Mob", Default = S.tame.autoApproach,
				Tooltip = "Glides to friendly mob to start Trust Test (stands still for passive mobs, keeps range for aggressive mobs)",
				Callback = function(v) S.tame.autoApproach = v end,
			})
			gbL:AddToggle("TameStopOnFriendly", {
				Text = "Stop on Friendly (Manual Test)", Default = S.tame.stopOnFriendly,
				Tooltip = "Pauses movement and alerts you as soon as a mob becomes friendly",
				Callback = function(v) S.tame.stopOnFriendly = v end,
			})
			gbL:AddToggle("TameIncludeMounts", {
				Text = "Include Mounts in All Mode", Default = S.tame.includeMounts,
				Tooltip = "Also patrol Giant Truffle Mole & Mistbough Leo (requires Taming 75 / Beast Rider)",
				Callback = function(v) S.tame.includeMounts = v end,
			})
			gbL:AddSlider("TameMaxRange", {
				Text = "Patrol Max Range", Default = S.tame.maxRange, Min = 200, Max = 2500, Rounding = 0, Suffix = "m",
				Callback = function(v) S.tame.maxRange = v end,
			})

			gbR:AddToggle("TameAutoFeed", {
				Text = "Auto Trigger Feed Prompt", Default = S.tame.autoFeed,
				Tooltip = "Fires FamiliarRequest('Feed') automatically when Trust reaches ready phase (keep required food in bag)",
				Callback = function(v) S.tame.autoFeed = v end,
			})
			gbR:AddToggle("TameAutoPerfectFeed", {
				Text = "Auto Perfect Feed Timing", Default = S.tame.autoPerfectFeed,
				Tooltip = "Fires FamiliarRequest('FeedPress') at the exact gold-zone centre from server timing",
				Callback = function(v) S.tame.autoPerfectFeed = v end,
			})
			gbR:AddSlider("TameFeedBiasMs", {
				Text = "Feed Timing Bias", Default = S.tame.feedBiasMs, Min = -80, Max = 80, Rounding = 0, Suffix = "ms",
				Callback = function(v) S.tame.feedBiasMs = v end,
			})
			gbR:AddToggle("TameAutoMountTame", {
				Text = "Auto Tame Tired Mount", Default = S.tame.autoMountTame,
				Tooltip = "Automatically triggers MountRequest('Tame') when a chased mount enters the tired phase",
				Callback = function(v) S.tame.autoMountTame = v end,
			})
			gbR:AddButton({ Text = "Nearest Tameable", Func = function()
				if type(ClientCtx.glideToNearestTameable) == "function" then
					ClientCtx.glideToNearestTameable()
				end
			end }):AddButton({ Text = "Reset Cooldowns", Func = function()
				if type(ClientCtx.resetTameCooldowns) == "function" then
					ClientCtx.resetTameCooldowns()
				end
			end })
			gbR:AddDivider("Status")
			ui.lblTameStatus = gbR:AddLabel("Tame: Idle | Target: None", true)
			ui.lblTameStats  = gbR:AddLabel("Rolled: 0 | Friendly: 0 | Tamed: 0 | Food: -", true)
		end

		-- ====================================================================
		-- 6. WORLD -> TRAVEL
		-- ====================================================================
		do
			local tab = modTravel:AddSubTab("Travel", "compass", "Zones, floor gates & server")
			local gbL = tab:AddGroupbox({ Side = "Left",  Name = "Destinations",   IconName = "map-pin",    Description = "Spawn zones, floor gates & landmarks" })
			local gbR = tab:AddGroupbox({ Side = "Right", Name = "Glide & Server", IconName = "navigation", Description = "Terrain glide speed & server hopping" })

			gbL:AddDropdown("TravelZone", {
				Text = "Spawn Zone", Default = S.travel.selectedZone, Values = zoneNames,
				Searchable = true, MaxVisibleDropdownItems = 6,
				Callback = function(v) S.travel.selectedZone = v end,
			})
			gbL:AddButton({ Text = "Glide to Spawn Zone", Func = function()
				local zcf = ClientCtx.getSpawnZoneCFrame(S.travel.selectedZone)
				if zcf then
					task.spawn(function() ClientCtx.moveToCFrame(zcf) end)
					notify("Travel", "Gliding to " .. tostring(S.travel.selectedZone), 2.5)
				end
			end })
			gbL:AddDivider("Floor Gate")
			gbL:AddSlider("TravelFloor", { Text = "Floor", Default = S.travel.selectedFloor, Min = 1, Max = 10, Rounding = 0, Callback = function(v) S.travel.selectedFloor = v end })
			gbL:AddButton({ Text = "Gate Travel Floor", Func = function() ClientCtx.travelFloor(S.travel.selectedFloor) end })
				:AddButton({ Text = "Gate F35 (Myujen)", Tooltip = "Travel to Floor 35 (Myujen Christmas Event)", Func = function() ClientCtx.travelFloor(35) end })
			gbL:AddDivider("Landmarks")
			local curFloorNum = type(ClientCtx.getCurrentFloor) == "function" and ClientCtx.getCurrentFloor() or (tonumber(LocalPlayer:GetAttribute("Floor")) or 1)
			gbL:AddLabel(("Detected Floor: F%d (F1-F3 & F35 Supported)"):format(curFloorNum))
			gbL:AddButton({ Text = "Glide to Daily Board", Func = function()
				local cs = game:GetService("CollectionService")
				local b = cs:GetTagged("DailyBoard")[1]
				if b and b:IsA("PVInstance") then
					task.spawn(function() ClientCtx.moveToCFrame(b:GetPivot() * CFrame.new(0, 0, -5)) end)
					notify("Travel", "Gliding to Daily Board...", 2.5)
				end
			end })
			local bossDoorBtnText = (curFloorNum == 35) and "F35 Giant Fir" or ("F%d BossDoor"):format(curFloorNum)
			local bossDoorBtnTip  = (curFloorNum == 35) and "Glide grounded to The Giant Fir (Nicholas the Renegade clearing)" or "Travel safely through Labyrinth to current floor BossDoor (supports F1, F2 & F3)"
			gbL:AddButton({ Text = ("F%d Labyrinth"):format(curFloorNum), Tooltip = "Glide grounded to current floor Labyrinth entrance (supports F1, F2 & F3)", Func = function()
				if type(ClientCtx.travelToLabyrinth) == "function" then
					ClientCtx.travelToLabyrinth()
				end
			end }):AddButton({ Text = bossDoorBtnText, Tooltip = bossDoorBtnTip, Func = function()
				if type(ClientCtx.travelToBossDoor) == "function" then
					ClientCtx.travelToBossDoor()
				end
			end })

			gbR:AddSlider("GlideSpeed", {
				Text = "Glide Speed", Default = math.clamp(tonumber(S.travel.glideSpeed) or 24, 14, 24), Min = 14, Max = 24, Rounding = 0, Suffix = " st/s",
				Tooltip = "Terrain-hugging safe glide (hard-capped <= 24 st/s)",
				Callback = function(v)
					local spd = math.clamp(tonumber(v) or 24, 14, 24)
					S.travel.glideSpeed = spd
					S.ui.glideSpeed = spd
				end,
			})
			gbR:AddButton({ Text = "Stop Active Glide", Func = function() ClientCtx.cancelMove() end })
			gbR:AddDivider("Server")
			ui.lblServerPing = gbR:AddLabel("Server: Syncing...", true)
			gbR:AddDropdown("HopRegion", {
				Text = "Preferred Region", Default = S.travel.hopRegion or "Singapore",
				Values = { "Singapore", "Asia (SG Priority)", "Southeast Asia", "Japan", "Oceania", "Europe", "North America", "Any Region" },
				Tooltip = "Uses the game's built-in ServerListRequest (real country/region, works on Floor 1/2/3/35)",
				Callback = function(v) S.travel.hopRegion = tostring(v or "Singapore") end,
			})
			gbR:AddButton({
				Text = "Hop Preferred Region (Low Pop)",
				DoubleClick = true,
				Tooltip = "Uses Link Start's in-game Server List to join the lowest-player server in your selected region (default: Singapore, SG -> SEA/Asia fallback)",
				Func = function() ClientCtx.hopServer("ingame_region") end,
			})
			gbR:AddButton({ Text = "Server Hop", DoubleClick = true, Func = function() ClientCtx.hopServer() end })
				:AddButton({ Text = "Rejoin Server", DoubleClick = true, Func = function() ClientCtx.rejoinServer() end })
			gbR:AddButton({
				Text = "Hop Roblox Matchmaker",
				DoubleClick = true,
				Tooltip = "Fallback: native Roblox GeoIP Teleport without picking a specific server",
				Func = function() ClientCtx.hopServer("nearest_region") end,
			})
		end

		-- ====================================================================
		-- 7. PLAYER -> CHARACTER (SAFE ANTI-AFK BUILT IN)
		-- ====================================================================
		do
			local tab = modCharacter:AddSubTab("Character", "user", "Movement, survival & camera")
			local gbL = tab:AddGroupbox({ Side = "Left",  Name = "Survival & Movement", IconName = "footprints", Description = "Sprint, auto-heal & movement helpers" })
			local gbR = tab:AddGroupbox({ Side = "Right", Name = "Camera & Lighting",   IconName = "sun",        Description = "Visibility, zoom unlock & field of view" })

			gbL:AddToggle("CharAutoSprint", { Text = "Auto Sprint", Default = S.player.autoSprint, Tooltip = "Official CombatRequest Sprint (never mutates WalkSpeed)", Callback = function(v) S.player.autoSprint = v end })
			gbL:AddToggle("CharAutoPickup", {
				Text = "Auto Pickup Drops", Default = S.farm.autoCollectDrops == true,
				Tooltip = "Automatically picks up nearby GroundItems, RareDrops & DeathBags (turn OFF to disable all auto-looting)",
				Callback = function(v) setAutoPickupEnabled(v) end,
			})
			gbL:AddToggle("CharNoclip", { Text = "Noclip (Risky)", Default = S.player.noclip, Risky = true, Tooltip = "Manual only — leave OFF for maximum anti-cheat safety", Callback = function(v) S.player.noclip = v end })
			local tgPot = gbL:AddToggle("CharAutoPot", {
				Text = "Auto Heal", Default = S.player.autoPotion,
				Tooltip = "Uses HP-healing potions/tonics and Healing Crystals (never touches Cardinal Heart/LifeCrystal, buffs, draughts, or Tainted items)",
				Callback = function(v) S.player.autoPotion = v end,
			})
			local depPot = gbL:AddDependencyBox()
			depPot:SetupDependencies({ { tgPot, true } })
			depPot:AddDropdown("CharHealMode", {
				Text = "Heal Priority", Default = S.player.healMode or "Potions -> Crystals (Max Toxic)",
				Values = { "Potions -> Crystals (Max Toxic)", "Crystals First", "Potions Only (Crystal <=25%)", "Crystals Only" },
				Tooltip = "Choose whether to use Healing Crystals first or automatically switch to Crystals once Toxicity is maxed (falls back to potions inside Anti-Crystal zones)",
				Callback = function(v) S.player.healMode = v end,
			})
			depPot:AddSlider("CharPotHp", { Text = "HP Threshold", Default = S.player.potionHpPct, Min = 15, Max = 90, Rounding = 0, Suffix = "%", Callback = function(v) S.player.potionHpPct = v end })

			bindFlags(gbR, "CharVisuals", "Environment & Zoom", S.player, {
				{ "Fullbright", "fullbright" },
				{ "No Fog", "noFog" },
				{ "Unlock Max Zoom", "cameraUnlocked" },
			})
			gbR:AddSlider("CharFov", { Text = "Camera FOV", Default = S.player.fov, Min = 50, Max = 110, Rounding = 0, Callback = function(v) S.player.fov = v end })
		end

		-- ====================================================================
		-- 8. PLAYER -> SAFETY (SERVERMOVE BACKOFF BUILT IN)
		-- ====================================================================
		do
			local tab = modMisc:AddSubTab("Safety", "shield-alert", "Staff guard, proximity & webhook")
			local gbL = tab:AddGroupbox({ Side = "Left",  Name = "Guards",          IconName = "shield-alert", Description = "Staff watch, proximity pause & backoff" })
			local gbR = tab:AddGroupbox({ Side = "Right", Name = "Discord Webhook", IconName = "bell",         Description = "Safety & alert Discord notifications" })

			local tgStaff = gbL:AddToggle("GuardStaff", { Text = "Staff / GM Guard", Default = S.guard.staffGuard, Tooltip = "Watches ReplicatedStorage.Shared.Admins & GameMaster flags", Callback = function(v) S.guard.staffGuard = v end })
			local depStaff = gbL:AddDependencyBox()
			depStaff:SetupDependencies({ { tgStaff, true } })
			depStaff:AddDropdown("GuardStaffAct", { Text = "On Staff Detected", Default = S.guard.staffAction, Values = { "Pause", "Hop", "Notify" }, Callback = function(v) S.guard.staffAction = v end })

			local tgProx = gbL:AddToggle("GuardProx", {
				Text = "Player Proximity Guard", Default = S.guard.playerProximity,
				Tooltip = "Pauses automation or hops to another server when another player gets within your radius",
				Callback = function(v) S.guard.playerProximity = v end,
			})
			local depProx = gbL:AddDependencyBox()
			depProx:SetupDependencies({ { tgProx, true } })
			depProx:AddDropdown("GuardProxAct", {
				Text = "On Player Near", Default = S.guard.proximityAction or "Pause",
				Values = { "Pause", "Server Hop", "Notify" },
				Tooltip = "Server Hop uses in-game ServerList regional hop (stays concealed if fishing underground)",
				Callback = function(v) S.guard.proximityAction = v end,
			})
			depProx:AddSlider("GuardProxRng", { Text = "Proximity Radius", Default = S.guard.proximityRange, Min = 20, Max = 250, Rounding = 0, Suffix = "m", Callback = function(v) S.guard.proximityRange = v end })
			depProx:AddToggle("GuardProxIgnoreFriends", {
				Text = "Ignore Friends & Party", Default = S.guard.proximityIgnoreFriends ~= false,
				Tooltip = "Do not pause or server hop for your Roblox friends or current party members",
				Callback = function(v) S.guard.proximityIgnoreFriends = v end,
			})
			gbL:AddDivider("Telemetry")
			ui.lblGuardStatus = gbL:AddLabel("Anti-Detect: Safe | Speed: 24 | Corrections: 0", true)

			local tgWh = gbR:AddToggle("SessionWebhookOn", { Text = "Discord Webhook", Default = S.guard.webhookEnabled, Callback = function(v) S.guard.webhookEnabled = v end })
			local depWh = gbR:AddDependencyBox()
			depWh:SetupDependencies({ { tgWh, true } })
			depWh:AddInput("SessionWebhookUrl", { Text = "Webhook URL", Default = S.guard.webhookUrl, ClearTextOnFocus = false, Placeholder = "https://discord.com/api/webhooks/...", Callback = function(v) S.guard.webhookUrl = tostring(v or "") end })
			depWh:AddButton({ Text = "Test Webhook", Func = function()
				local ok = ClientCtx.sendWebhook("Webhook Test", "Test message.", 10742325, { test = true, footerText = "Link Start" })
				if not ok then notify("Webhook", "Not queued. Check the toggle and URL.", 3) end
			end })
		end

		-- ====================================================================
		-- 9. PLAYER -> VISUALS (REWORKED ESP V2 + RADAR)
		-- ====================================================================
		do
			local tab = modEsp:AddSubTab("Visuals", "eye", "Modern pill ESP, resource highlights & 2D radar")
			local gbL = tab:AddGroupbox({ Side = "Left",  Name = "World ESP",          IconName = "eye",   Description = "Master toggle, combat, resources & world markers" })
			local gbR = tab:AddGroupbox({ Side = "Right", Name = "Appearance & Radar", IconName = "radar", Description = "Visual style, distance, quick reset & minimap" })

			local tgEspMaster = gbL:AddToggle("EspMaster", {
				Text = "ESP Enabled", Default = S.esp.enabled ~= false,
				Tooltip = "Master switch for all ESP overlays & 3D Chams (preserves your selected categories)",
				Callback = function(v) S.esp.enabled = v end,
			})
			tgEspMaster:AddKeyPicker("EspKey", { Default = "None", Mode = "Toggle", SyncToggleState = true, Text = "ESP" })

			local ddCombatEsp = bindFlags(gbL, "EspCombatTargets", "Combat & Players", S.esp, {
				{ "Mobs", "mobs" },
				{ "Bosses & Minibosses", "bosses" },
				{ "Players", "players" },
				{ "Tameables (Familiars/Mounts)", "tameables" },
			}, "Deselect all to turn off combat categories")

			local ddWorldEsp = bindFlags(gbL, "EspWorldTargets", "World & Loot", S.esp, {
				{ "Herbs & Alchemy", "herbs" },
				{ "Loot Chests", "chests" },
				{ "Ground & Rare Drops", "drops" },
				{ "Death Bags", "deathBags" },
				{ "Smith & Bazaar NPCs", "npcs" },
				{ "Boss Doors", "bossDoors" },
				{ "Other Gather Nodes", "gathering" },
			}, "Deselect all to turn off world categories")

			gbL:AddDivider("Ore & Tree ESP")
			local tgOreEsp = gbL:AddToggle("EspOres", {
				Text = "Ore ESP (Veins & Prices)", Default = S.esp.ores,
				Tooltip = "Highlights veins with 3D Chams, live Bazaar prices & danger tags (synced with Mining tab)",
				Callback = function(v) setOreEspEnabled(v) end,
			})
			local depOreEsp = gbL:AddDependencyBox()
			depOreEsp:SetupDependencies({ { tgOreEsp, true } })
			bindMulti(depOreEsp, "EspOreTargets", "Ore Types", S.esp, "oreTargets", ClientCtx.ORE_KEYS_ORDER, "Select which veins Ore ESP highlights")

			local tgTreeEsp = gbL:AddToggle("EspTrees", {
				Text = "Tree ESP (Logs & Barks)", Default = S.esp.trees,
				Tooltip = "Highlights trees with 3D Chams, live Bazaar prices & danger tags (synced with Lumbering tab)",
				Callback = function(v) setTreeEspEnabled(v) end,
			})
			local depTreeEsp = gbL:AddDependencyBox()
			depTreeEsp:SetupDependencies({ { tgTreeEsp, true } })
			bindMulti(depTreeEsp, "EspTreeTargets", "Tree Types", S.esp, "treeTargets", ClientCtx.WOOD_KEYS_ORDER, "Select which trees Tree ESP highlights")

			bindFlags(gbR, "EspStyle", "ESP Elements", S.esp, {
				{ "Pill Cards", "pillStyle" },
				{ "Names", "names" },
				{ "Distance", "distance" },
				{ "Health Bar", "healthBar" },
				{ "2D Boxes", "boxes" },
				{ "3D Chams", "chams" },
				{ "Tracers", "tracers" },
				{ "Compact Labels", "compactMode" },
			}, "Customize ESP look — Pill Cards adds crisp dark backdrop + embedded HP bar")
			gbR:AddSlider("EspDist", { Text = "Max Distance", Default = S.esp.maxDist, Min = 100, Max = 1500, Rounding = 0, Suffix = "m", Callback = function(v) S.esp.maxDist = v end })
			local hzToLabel = { [30] = "30 Hz (Max FPS)", [60] = "60 Hz (Balanced)", [120] = "120 Hz", [0] = "Uncapped" }
			local labelToHz = { ["30 Hz (Max FPS)"] = 30, ["60 Hz (Balanced)"] = 60, ["120 Hz"] = 120, ["Uncapped"] = 0 }
			gbR:AddDropdown("EspRefreshHz", {
				Text = "ESP Refresh Rate", Default = hzToLabel[tonumber(S.esp.refreshHz) or 60] or "60 Hz (Balanced)",
				Values = { "60 Hz (Balanced)", "30 Hz (Max FPS)", "120 Hz", "Uncapped" },
				Tooltip = "Caps ESP redraw rate to preserve 200+ FPS on high-refresh monitors",
				Callback = function(v) S.esp.refreshHz = labelToHz[v] or 60 end,
			})
			gbR:AddSlider("EspMaxEntities", {
				Text = "Max Mob ESP", Default = S.esp.maxEntities or 40, Min = 10, Max = 100, Rounding = 0,
				Tooltip = "Renders the nearest N mobs to keep frame times smooth in crowded areas",
				Callback = function(v) S.esp.maxEntities = v end,
			})
			gbR:AddButton({
				Text = "Clear All ESP Categories",
				Tooltip = "Unchecks all ESP categories at once (keeps your Ore/Tree type filters)",
				Func = function()
					for _, k in ipairs({ "mobs", "bosses", "players", "tameables", "herbs", "chests", "drops", "deathBags", "npcs", "bossDoors", "gathering" }) do
						S.esp[k] = false
					end
					if ddCombatEsp and type(ddCombatEsp.SetValue) == "function" then pcall(ddCombatEsp.SetValue, ddCombatEsp, {}) end
					if ddWorldEsp and type(ddWorldEsp.SetValue) == "function" then pcall(ddWorldEsp.SetValue, ddWorldEsp, {}) end
					setOreEspEnabled(false)
					setTreeEspEnabled(false)
					notify("ESP", "All ESP categories cleared.", 2)
				end,
			})

			gbR:AddDivider("2D Minimap Radar")
			local tgRadar = gbR:AddToggle("EspRadar", { Text = "2D Minimap Radar", Default = S.esp.radar, Callback = function(v) S.esp.radar = v end })
			local depRadar = gbR:AddDependencyBox()
			depRadar:SetupDependencies({ { tgRadar, true } })
			depRadar:AddSlider("EspRadarRng", { Text = "Radar Range", Default = S.esp.radarRange, Min = 60, Max = 500, Rounding = 0, Suffix = "m", Callback = function(v) S.esp.radarRange = v end })

			gbR:AddDivider("Universal Chat Logger")
			local tgChat = gbR:AddToggle("ChatLogEnabled", {
				Text = "Show Chat Logger Overlay", Default = S.chat.enabled,
				Tooltip = "Draggable overlay logging TextChatService + legacy Chatted messages even when the game hides chat history",
				Callback = function(v)
					if ClientCtx.ChatLogger then ClientCtx.ChatLogger.setVisible(v) end
				end,
			})
			tgChat:AddKeyPicker("ChatLogKey", { Default = "None", Mode = "Toggle", SyncToggleState = true, Text = "Chat Logger" })
			gbR:AddToggle("ChatLogCaptureBg", {
				Text = "Capture In Background", Default = S.chat.captureAlways,
				Tooltip = "Keep logging incoming chat while the overlay is hidden",
				Callback = function(v) S.chat.captureAlways = v end,
			})
			gbR:AddToggle("ChatLogShowSystem", {
				Text = "Show System / NPC Messages", Default = S.chat.showSystem,
				Tooltip = "Include RBXSystem and scripted NPC chat messages in the feed",
				Callback = function(v)
					S.chat.showSystem = v
					if ClientCtx.ChatLogger then ClientCtx.ChatLogger.refresh() end
				end,
			})
			gbR:AddToggle("ChatLogShowDist", {
				Text = "Show Sender Distance", Default = S.chat.showDistance,
				Tooltip = "Show live distance in studs next to each player's name",
				Callback = function(v)
					S.chat.showDistance = v
					if ClientCtx.ChatLogger then ClientCtx.ChatLogger.refresh() end
				end,
			})
			gbR:AddToggle("ChatLogUnlockNative", {
				Text = "Unlock Default Roblox Chat Box", Default = S.chat.unlockNativeChat,
				Tooltip = "Also re-enables Roblox's native ChatWindowConfiguration alongside the custom logger",
				Callback = function(v)
					if ClientCtx.ChatLogger then ClientCtx.ChatLogger.setNativeChatUnlocked(v) end
				end,
			})
			gbR:AddToggle("ChatLogConsole", {
				Text = "Mirror To Console", Default = S.chat.consoleMirror,
				Tooltip = "Print captured chat lines to your executor console",
				Callback = function(v) S.chat.consoleMirror = v end,
			})
			gbR:AddButton({ Text = "Copy Chat Log", Func = function()
				if ClientCtx.ChatLogger then ClientCtx.ChatLogger.copyAll() end
			end })
			gbR:AddButton({ Text = "Save Chat Log (.txt)", Func = function()
				if ClientCtx.ChatLogger then ClientCtx.ChatLogger.saveToFile() end
			end })
			gbR:AddButton({ Text = "Clear Chat Log", Func = function()
				if ClientCtx.ChatLogger then ClientCtx.ChatLogger.clear() end
			end })
		end

		-- ====================================================================
		-- 10A. SETTINGS -> GENERAL (SHELL CONTROLS, KEYBIND & ACCOUNT)
		-- ====================================================================
		do
			local subGeneral = modSettings:AddSubTab("General", "sliders-horizontal", "Window controls, keybind & account info")
			local gbMenu = subGeneral:AddGroupbox({ Side = "Left",  Name = "Interface & Shell", IconName = "wrench", Description = "Layout, scale, privacy & menu keybind" })
			local gbInfo = subGeneral:AddGroupbox({ Side = "Right", Name = "Account & Engine",  IconName = "info",   Description = "Live character attributes & parry catalog" })

			gbMenu:AddDropdown("TabLayoutSelect", {
				Text = "Navigation Layout",
				Default = type(Window.GetTabLayout) == "function" and Window:GetTabLayout() or (S.ui.tabLayout or "Top"),
				Values = { "Top", "Side" },
				Tooltip = "Top = expandable Icon Rail + contextual sub-tabs; Side = classic sidebar + profile card",
				Callback = function(v)
					S.ui.tabLayout = v
					if type(Window.SetTabLayout) == "function" then pcall(Window.SetTabLayout, Window, v) end
				end,
			})
			gbMenu:AddDropdown("NotifySide", {
				Text = "Notifications", Default = S.ui.notifySide or "Right", Values = { "Right", "Left" },
				Callback = function(v)
					S.ui.notifySide = v
					if Library and type(Library.SetNotifySide) == "function" then pcall(Library.SetNotifySide, Library, v) end
				end,
			})
			gbMenu:AddDropdown("DPIScaleSelect", {
				Text = "DPI Scale", Values = { "75%", "85%", "100%", "115%", "125%", "150%" }, Default = "100%",
				Callback = function(v)
					local n = tonumber((tostring(v):gsub("%%", "")))
					if n and Library and type(Library.SetDPIScale) == "function" then
						pcall(Library.SetDPIScale, Library, n)
					end
				end,
			})
			gbMenu:AddSlider("CornerRadiusSlider", {
				Text = "Corner Radius", Default = Library.CornerRadius or 10, Min = 0, Max = 20, Rounding = 0, Suffix = "px",
				Callback = function(v)
					if type(Window.SetCornerRadius) == "function" then pcall(Window.SetCornerRadius, Window, v) end
				end,
			})
			gbMenu:AddCheckbox("KeybindMenuOpen", {
				Text = "Show Keybind List", Default = Library.KeybindFrame and Library.KeybindFrame.Visible or false,
				Callback = function(v)
					if Library.KeybindFrame then Library.KeybindFrame.Visible = v end
				end,
			})
			gbMenu:AddCheckbox("AlwaysOnTopToggle", {
				Text = "Always On Top", Default = false,
				Callback = function(v)
					if type(Window.SetAlwaysOnTop) == "function" then pcall(Window.SetAlwaysOnTop, Window, v) end
				end,
			})
			gbMenu:AddToggle("HideName", { Text = "Hide Name", Default = S.ui.hideName, Callback = function(v) applyHideName(v) end })
			gbMenu:AddToggle("ShowIslandPill", {
				Text = "Show Minimized Island Pill", Default = S.ui.showIsland ~= false,
				Tooltip = "Turn OFF to remove the floating 'Fluffy · Idle' pill when minimized (clean screenshots; reopen anytime with Menu Keybind)",
				Callback = function(v) applyIslandVisibility(v) end,
			})
			gbMenu:AddToggle("DisableVersionCheck", {
				Text = "Disable Version Check",
				Default = type(ClientCtx.isVersionCheckDisabled) == "function" and ClientCtx.isVersionCheckDisabled() or (S.ui.disableVersionCheck == true),
				Tooltip = "Skip the startup PlaceVersion mismatch warning popup on re-execution (persisted to Fluffy/linkstart/disable_version_check.txt)",
				Callback = function(v)
					S.ui.disableVersionCheck = (v == true)
					if type(ClientCtx.setVersionCheckDisabled) == "function" then
						ClientCtx.setVersionCheckDisabled(v == true)
					end
				end,
			})
			gbMenu:AddDivider("Controls")
			gbMenu:AddLabel("Menu Keybind"):AddKeyPicker("MenuKeybind", {
				Default = "RightShift", NoUI = true, Text = "Menu Keybind",
			})
			if Library.Options and Library.Options.MenuKeybind then
				Library.ToggleKeybind = Library.Options.MenuKeybind
			end
			gbMenu:AddButton({
				Text = "Unload Hub", Risky = true,
				Tooltip = "Cleanly disconnects all loops, hooks and overlays",
				Func = function()
					if type(Window.AddDialog) == "function" then
						Window:AddDialog("ConfirmUnloadHub", {
							Title = "Unload Fluffy Hub?",
							Description = "All active loops, ESP overlays, parry hooks and UI elements will be cleanly removed.",
							AutoDismiss = false,
							FooterButtons = {
								Cancel = {
									Title = "Cancel", Variant = "Ghost", Order = 1,
									Callback = function(dlg) dlg:Dismiss() end,
								},
								Unload = {
									Title = "Unload", Variant = "Destructive", Order = 2,
									Callback = function(dlg)
										dlg:Dismiss()
										ClientCtx.Unload()
									end,
								},
							},
						})
					else
						ClientCtx.Unload()
					end
				end,
			})

			ui.lblAccount = gbInfo:AddLabel("Level: ? | Trait: ? | Weapon: None", true)
			ui.lblStats   = gbInfo:AddLabel("Race: ? | SP: 0 | Col: 0 | Ping: 0ms", true)
			gbInfo:AddDivider("Parry Catalog")
			ui.lblCatalog = gbInfo:AddLabel("Catalog: 0 Anims | 0 MobAtks", true)
		end

		-- ====================================================================
		-- 10B. SETTINGS -> PERFORMANCE (MULTI-ACCOUNT & LOW-POWER)
		-- ====================================================================
		do
			local subPerf = modSettings:AddSubTab("Performance", "cpu", "Multi-account low-power & AFK presets")
			local gbPerf  = subPerf:AddGroupbox({ Side = "Left",  Name = "Low-Power Multi-Account", IconName = "zap",    Description = "3D render pause, FPS cap & potato mode" })
			local gbMulti = subPerf:AddGroupbox({ Side = "Right", Name = "Multi-Account Presets",   IconName = "layers", Description = "Shared autoload presets & live telemetry" })

			local function touchPerf()
				if type(ClientCtx.syncLowPower) == "function" then
					ClientCtx.syncLowPower()
				end
			end
			local tgLp = gbPerf:AddToggle("PerfLowPower", {
				Text = "Low-Power Multi-Account Mode", Default = S.perf.lowPower,
				Tooltip = "Cuts GPU/CPU usage across 5+ windows via background 3D off, safe FPS cap & potato graphics",
				Callback = function(v) S.perf.lowPower = v; touchPerf() end,
			})
			local depLp = gbPerf:AddDependencyBox()
			depLp:SetupDependencies({ { tgLp, true } })
			depLp:AddToggle("PerfDisable3d", {
				Text = "Disable 3D Rendering", Default = S.perf.disable3d,
				Tooltip = "Calls RunService:Set3dRenderingEnabled(false) — Auto Fish & NavGlide keep running at near-0% GPU",
				Callback = function(v) S.perf.disable3d = v; touchPerf() end,
			})
			depLp:AddToggle("PerfBgOnly", {
				Text = "Background Windows Only", Default = S.perf.disable3dBgOnly,
				Tooltip = "ON = resumes 3D automatically when you click this window; OFF = keeps 3D off even while focused",
				Callback = function(v) S.perf.disable3dBgOnly = v; touchPerf() end,
			})
			depLp:AddToggle("PerfFpsCap", {
				Text = "Auto FPS Cap", Default = S.perf.fpsCapEnabled,
				Tooltip = "Caps unfocused windows while keeping >= 15 FPS for fishing",
				Callback = function(v) S.perf.fpsCapEnabled = v; touchPerf() end,
			})
			depLp:AddSlider("PerfFpsBg", {
				Text = "Background FPS", Default = S.perf.fpsBackground, Min = 15, Max = 60, Rounding = 0, Suffix = " fps",
				Callback = function(v) S.perf.fpsBackground = v; touchPerf() end,
			})
			depLp:AddSlider("PerfFpsFocused", {
				Text = "Focused FPS", Default = S.perf.fpsFocused, Min = 20, Max = 240, Rounding = 0, Suffix = " fps",
				Callback = function(v) S.perf.fpsFocused = v; touchPerf() end,
			})
			depLp:AddToggle("PerfPotato", {
				Text = "Low-VRAM Potato Graphics", Default = S.perf.potatoGraphics,
				Tooltip = "Reversibly strips shadows, post-FX, particles & water waves (restores cleanly on off/Unload)",
				Callback = function(v) S.perf.potatoGraphics = v; touchPerf() end,
			})
			depLp:AddToggle("PerfBlackOverlay", {
				Text = "AFK Stats Screen (When 3D Off)", Default = S.perf.blackOverlay,
				Tooltip = "Covers frozen frame with live Fish/Cook/Col/Hearts overlay + Restore 3D button",
				Callback = function(v) S.perf.blackOverlay = v; touchPerf() end,
			})
			gbPerf:AddToggle("PerfAutoMin", {
				Text = "Auto-Minimize UI on Boot", Default = S.perf.autoMinimizeUi,
				Tooltip = "Automatically collapses Fluffy into compact island pill after launch/autoload (great for 5-account AFK)",
				Callback = function(v) S.perf.autoMinimizeUi = v end,
			})

			gbMulti:AddButton({
				Text = "Save MultiFish preset (no autoload)",
				Tooltip = "Saves MultiFish without changing autoload. Purchases, cooking and webhooks require separate consent.",
				Func = function()
					local T = Library and Library.Toggles
					local O = Library and Library.Options
					local function setT(id, val)
						if T and T[id] and type(T[id].SetValue) == "function" then
							pcall(T[id].SetValue, T[id], val)
						end
					end
					local function setO(id, val)
						if O and O[id] and type(O[id].SetValue) == "function" then
							pcall(O[id].SetValue, O[id], val)
						end
					end
					setT("FarmEnabled", false)
					setT("LevelEnabled", false)
					setT("QuestEnabled", false)
					setT("GatherEnabled", false)
					setT("ParryEnabled", true)
					setT("FishEnabled", true)
					setT("FishUnderground", true)
					setT("GuardStaff", true)
					setO("GuardStaffAct", "Pause")
					setT("PerfLowPower", true)
					setT("PerfDisable3d", true)
					setT("PerfBgOnly", true)
					setT("PerfFpsCap", true)
					setO("PerfFpsBg", 20)
					setT("PerfPotato", true)
					setT("PerfBlackOverlay", true)
					setT("PerfAutoMin", true)
					task.defer(function()
						if not SaveManager then
							notify("Multi-Account", "Preset applied (SaveManager unavailable).", 3.5)
							return
						end
						local okS, errS = SaveManager:Save("MultiFish")
						if not okS then
							notify("Multi-Account", "Save failed: " .. tostring(errS), 4)
							return
						end
						if SaveManager.RefreshConfigUI then
							pcall(SaveManager.RefreshConfigUI)
						elseif O and O.SaveManager_ConfigList then
							pcall(function()
								O.SaveManager_ConfigList:SetValues(SaveManager:RefreshConfigList())
								O.SaveManager_ConfigList:SetValue("MultiFish")
							end)
						end
						notify("Multi-Account", "MultiFish saved. Autoload unchanged.", 4)
					end)
				end,
			})
			gbMulti:AddButton({
				Text = "Clear All-Accounts Autoload", Risky = true, DoubleClick = true,
				Tooltip = "Removes shared autoload so new windows start Idle",
				Func = function()
					if SaveManager and type(SaveManager.DeleteAutoLoadConfig) == "function" then
						local okD, errD = SaveManager:DeleteAutoLoadConfig("All")
						if SaveManager.RefreshConfigUI then pcall(SaveManager.RefreshConfigUI) end
						notify("Multi-Account", okD and "Cleared All-Accounts autoload." or tostring(errD), 3)
					end
				end,
			})
			gbMulti:AddDivider("Live Status")
			ui.lblPerfStatus = gbMulti:AddLabel("Perf: Normal | 3D: ON | Focus: Yes | Cap: Off", true)
		end

		-- ====================================================================
		-- 10C. SETTINGS -> APPEARANCE & CONFIG (THEMEMANAGER + SAVEMANAGER)
		-- ====================================================================
		local subAppear = modSettings:AddSubTab("Themes & Configs", "palette", "Obsidian-Platinum themes, weather & saved configs")
		if ThemeManager then
			pcall(function()
				ThemeManager:SetLibrary(Library)
				ThemeManager:SetFolder("Fluffy")
				ThemeManager:ApplyToTab(subAppear, "palette")
			end)
		end
		if SaveManager then
			pcall(function()
				SaveManager:SetLibrary(Library)
				SaveManager:IgnoreThemeSettings()
				-- New IDs keep older autoload files from granting session-only permissions.
				SaveManager:SetIgnoreIndexes({
					"MenuKeybind", "KeybindMenuOpen", "TabLayoutSelect", "DPIScaleSelect", "QuickOreEsp", "BlatantAttachEnabled",
					"SessionGearChanges", "SessionBuyTool", "SessionLevelAutoSell", "SessionLevelStatBuild",
					"SessionLevelAutoRestock", "SessionBazaarAutoSell", "SessionFishAutoBuyRod", "SessionFishAutoCook",
					"SessionFishAutoEatLuck", "SessionFishAutoFreshBait", "SessionFishWebhookOn", "SessionWebhookOn",
					"SessionFishWebhookUrl", "SessionWebhookUrl", "FishWebhookUrl", "WebhookUrl",
				})
				SaveManager:SetFolder("Fluffy/LinkStart")
				SaveManager:BuildConfigSection(subAppear, "folder-cog")
				if not ClientCtx.SkipUIAutoload then SaveManager:LoadAutoloadConfig() end
				S.blatant.backOffset = math.clamp(tonumber(S.blatant.backOffset) or 8.0, 6.0, 8.0)
				S.blatant.burstSpeed = math.clamp(tonumber(S.blatant.burstSpeed) or 55, 28, 65)
				S.fish.proxHopDist = math.clamp(tonumber(S.fish.proxHopDist) or 150, 50, 300)
				S.travel.glideSpeed = math.clamp(tonumber(S.travel.glideSpeed) or 24, 14, 24)
				S.ui.glideSpeed = S.travel.glideSpeed
			end)
		end

		applyHideName(S.ui.hideName)

		-- Optional auto-exec override table (getgenv().FLUFFY_CONFIG) & Auto-Minimize on boot
		ClientCtx.regTask(task.spawn(function()
			task.wait(0.25)
			if not isAliveEpoch() then return end
			local env = type(getgenv) == "function" and getgenv() or _G
			local cfg = type(env) == "table" and rawget(env, "FLUFFY_CONFIG") or rawget(_G, "FLUFFY_CONFIG")
			if type(cfg) == "table" then
				local T = Library and Library.Toggles
				local O = Library and Library.Options
				local tMap = {
					autoFish        = "FishEnabled",
					underground     = "FishUnderground",
					autoParry       = "ParryEnabled",
					lowPower        = "PerfLowPower",
					disable3d       = "PerfDisable3d",
					disable3dBgOnly = "PerfBgOnly",
					fpsCap          = "PerfFpsCap",
					potatoGraphics  = "PerfPotato",
					blackOverlay    = "PerfBlackOverlay",
					autoMinimize    = "PerfAutoMin",
					hideName        = "HideName",
					staffGuard      = "GuardStaff",
				}
				local oMap = {
					waterFilter      = "FishWaterFilter",
					undergroundDepth = "FishUndergroundDepth",
					webhookMode      = "FishWebhookMode",
					fpsFocused       = "PerfFpsFocused",
					fpsBackground    = "PerfFpsBg",
					staffAction      = "GuardStaffAct",
				}
				for k, id in pairs(tMap) do
					if cfg[k] ~= nil and T and T[id] and type(T[id].SetValue) == "function" then
						pcall(T[id].SetValue, T[id], cfg[k] == true)
					end
				end
				for k, id in pairs(oMap) do
					if cfg[k] ~= nil and O and O[id] and type(O[id].SetValue) == "function" then
						pcall(O[id].SetValue, O[id], cfg[k])
					end
				end
			end
			task.wait(0.35)
			if not isAliveEpoch() then return end
			if S.perf.autoMinimizeUi and Window and type(Window.Minimize) == "function" then
				pcall(Window.Minimize, Window)
			end
			if type(ClientCtx.syncLowPower) == "function" then
				ClientCtx.syncLowPower()
			end
		end))

		if isFreeFloorLocked then
			task.delay(0.4, function()
				if isAliveEpoch() then
					notifyFreeFloorLocked(true)
				end
			end)
		end

		-- ====================================================================
		-- LIVE HEARTBEAT & TELEMETRY REFRESH (ACTIVE-TAB & DIFF-THROTTLED)
		-- ====================================================================
		local lastFooterRight = ""
		local lastPulseState = ""
		local lastPulseDetail = ""
		local lastBeatClock = 0
		local lastRichBgSyncAt = 0
		local function setLbl(lbl, txt)
			if lbl and lbl.Text ~= txt then
				lbl:SetText(txt)
			end
		end

		ClientCtx.UIHeartbeatThread = spawnLoop("UIHeartbeat", function()
			if not isAliveEpoch() then return end
			local uiOpen = Library and Library.Toggled == true
			local pingMs = math.floor(getPingSec() * 1000)
			local fpsInt = math.floor(curFps)

			pcall(function()
				if uiOpen then
					local activeName = Library.ActiveTab and Library.ActiveTab.Name or ""
					if activeName == "General" then
						local lv    = tostring(LocalPlayer:GetAttribute("Level") or 1)
						local trait = tostring(LocalPlayer:GetAttribute("Trait") or "None")
						local wp    = tostring(LocalPlayer:GetAttribute("WeaponKind") or LocalPlayer:GetAttribute("WeaponType") or "None")
						local race  = tostring(LocalPlayer:GetAttribute("Race") or "Human")
						local sp    = tostring(LocalPlayer:GetAttribute("SP") or 0)
						local col   = tostring(LocalPlayer:GetAttribute("Col") or 0)
						setLbl(ui.lblAccount, ("Level: %s | Trait: %s | Weapon: %s"):format(lv, trait, wp))
						setLbl(ui.lblStats, ("Race: %s | SP: %s | Col: %s | Ping: %dms"):format(race, sp, col, pingMs))
						setLbl(ui.lblCatalog, ("Catalog: %d Anims | %d MobAtks | %d Clips"):format(PE.catalogCount, PE.mobAtkCount, PE.mobClipCount))
					elseif activeName == "Mining & Market" then
						local function fmtCol(n)
							local s = tostring(math.floor(tonumber(n) or 0))
							local k
							repeat s, k = s:gsub("^(-?%d+)(%d%d%d)", "%1,%2") until k == 0
							return s
						end
						if ClientCtx.GatherState then
							local g = ClientCtx.GatherState
							local mLv = tonumber(LocalPlayer:GetAttribute("MiningSkill")) or 0
							local totS = (g.perfects or 0) + (g.misses or 0)
							local st = tostring(g.status or "Idle")
							local base = ("%s · Mining Lv.%d · %d mined"):format(st, mLv, g.gathered or 0)
							if totS > 0 then
								base = base .. (" (%d%% perf)"):format(math.floor(((g.perfects or 0) / totS) * 100))
							end
							setLbl(ui.lblGatherStatus, base)
						end
						if type(ClientCtx.getBagOreSummary) == "function" then
							local _, sellEstCol, sellCounts = ClientCtx.getBagOreSummary()
							local shortNames = {
								RedIronOre = "RedIron", IronOre = "Iron", SilverOre = "Silver",
								Coal = "Coal", Stone = "Stone", Thunderstone = "Thunder", LesserCrystalFragment = "Crystal",
								IronIngot = "IronBar", SteelIngot = "SteelBar", RedsteelIngot = "RedBar",
								SilverIngot = "SilverBar", StormsteelIngot = "StormBar",
							}
							local parts = {}
							for _, k in ipairs(ClientCtx.BAZAAR_ORE_KEYS or {}) do
								local q = sellCounts and sellCounts[k] or 0
								if q > 0 then
									parts[#parts + 1] = ("%d %s"):format(q, shortNames[k] or k)
								end
							end
							if #parts > 0 then
								local estTxt = sellEstCol > 0 and (" (~" .. fmtCol(sellEstCol) .. " Col)") or ""
								setLbl(ui.lblMineBag, "Sell Queue: " .. table.concat(parts, ", ") .. estTxt)
							else
								setLbl(ui.lblMineBag, "Sell Queue: Empty (0 Col)")
							end
						end
						local mp = ClientCtx.MarketPrices and ClientCtx.MarketPrices.items or {}
						local function pStr(id)
							local e = mp[id]
							return (e and tonumber(e.lowest) and e.lowest > 0) and (fmtCol(e.lowest) .. "c") or "-"
						end
						if ClientCtx.MarketPrices and (ClientCtx.MarketPrices.updatedAt or 0) > 0 then
							setLbl(ui.lblBazaarPrices, ("Lowest: RedIron %s · Iron %s · Coal %s · Silver %s"):format(pStr("RedIronOre"), pStr("IronOre"), pStr("Coal"), pStr("SilverOre")))
						else
							setLbl(ui.lblBazaarPrices, "Lowest: Syncing live Bazaar...")
						end
						if ClientCtx.BazaarState then
							local b = ClientCtx.BazaarState
							local st = tostring(b.status or "Syncing")
							local listedTxt = (b.totalListedCol or 0) > 0 and (" · Listed " .. fmtCol(b.totalListedCol) .. " Col") or ""
							local slots = b.slotsFresh and ("%d/%d"):format(b.activeListings, b.maxListings) or "unknown"
							setLbl(ui.lblBazaarStatus, ("Bazaar: %s · Slots %s%s"):format(st, slots, listedTxt))
						end
					elseif activeName == "Lumbering" then
						local function fmtCol(n)
							local s = tostring(math.floor(tonumber(n) or 0))
							local k
							repeat s, k = s:gsub("^(-?%d+)(%d%d%d)", "%1,%2") until k == 0
							return s
						end
						if ClientCtx.ChopState then
							local c = ClientCtx.ChopState
							local lLv = tonumber(LocalPlayer:GetAttribute("LumberingSkill")) or 0
							local totS = (c.perfects or 0) + (c.misses or 0)
							local st = tostring(c.status or "Idle")
							local base = ("%s · Lumbering Lv.%d · %d chopped"):format(st, lLv, c.gathered or 0)
							if totS > 0 then
								base = base .. (" (%d%% perf)"):format(math.floor(((c.perfects or 0) / totS) * 100))
							end
							setLbl(ui.lblChopStatus, base)
						end
						if type(ClientCtx.getBagWoodSummary) == "function" then
							local _, sellEstCol, sellCounts = ClientCtx.getBagWoodSummary()
							local shortNames = {
								AncientBark = "Ancient", ElderBark = "Elder", AcaciaLog = "Acacia",
								BirchLog = "Birch", OakLog = "Oak", PineLog = "Pine",
							}
							local parts = {}
							for _, k in ipairs(ClientCtx.BAZAAR_WOOD_KEYS or {}) do
								local q = sellCounts and sellCounts[k] or 0
								if q > 0 then
									parts[#parts + 1] = ("%d %s"):format(q, shortNames[k] or k)
								end
							end
							if #parts > 0 then
								local estTxt = sellEstCol > 0 and (" (~" .. fmtCol(sellEstCol) .. " Col)") or ""
								setLbl(ui.lblChopBag, "Sell Queue: " .. table.concat(parts, ", ") .. estTxt)
							else
								setLbl(ui.lblChopBag, "Sell Queue: Empty (0 Col)")
							end
						end
						local mp = ClientCtx.MarketPrices and ClientCtx.MarketPrices.items or {}
						local function pStr(id)
							local e = mp[id]
							return (e and tonumber(e.lowest) and e.lowest > 0) and (fmtCol(e.lowest) .. "c") or "-"
						end
						if ClientCtx.MarketPrices and (ClientCtx.MarketPrices.updatedAt or 0) > 0 then
							setLbl(ui.lblWoodBazaarPrices, ("Lowest: Acacia %s · Birch %s · Oak %s · Pine %s"):format(pStr("AcaciaLog"), pStr("BirchLog"), pStr("OakLog"), pStr("PineLog")))
						else
							setLbl(ui.lblWoodBazaarPrices, "Lowest: Syncing live Bazaar...")
						end
						if ClientCtx.BazaarState then
							local b = ClientCtx.BazaarState
							local st = tostring(b.status or "Syncing")
							local listedTxt = (b.totalListedCol or 0) > 0 and (" · Listed " .. fmtCol(b.totalListedCol) .. " Col") or ""
							local slots = b.slotsFresh and ("%d/%d"):format(b.activeListings, b.maxListings) or "unknown"
							setLbl(ui.lblWoodBazaarStatus, ("Bazaar: %s · Slots %s%s"):format(st, slots, listedTxt))
						end
					elseif activeName == "Fishing" then
						if ClientCtx.FishState then
							local f = ClientCtx.FishState
							local fProf = tonumber(LocalPlayer:GetAttribute("FishingSkill")) or 0
							local cProf = tonumber(LocalPlayer:GetAttribute("CookingSkill")) or 0
							setLbl(ui.lblFishStatus, ("Fish: %s | Catches: %d (%d/hr)"):format(f.status, f.catches, f.fishPerHour or 0))
							setLbl(ui.lblFishStats, ("Perf: %d | 2x: %d | Carp: %d | Hearts: %d | Joe:%d | Fish:%d Cook:%d"):format(f.perfects or 0, f.doubles or 0, f.blueCarps or 0, f.cardinals or 0, f.joeTurnIns or 0, fProf, cProf))
						end
					elseif activeName == "Taming" and ClientCtx.TameState then
						local tm = ClientCtx.TameState
						setLbl(ui.lblTameStatus, ("Tame: %s | Target: %s"):format(tostring(tm.status or "Idle"), tostring(tm.activeMob or "None")))
						setLbl(ui.lblTameStats, ("Rolled: %d | Kill: %d | Friendly: %d | Tamed: %d | Food: %s"):format(tm.rolledCount or 0, tm.killedCount or 0, tm.friendlyFound or 0, tm.tamedCount or 0, tostring(tm.requiredFood or "-")))
					elseif activeName == "Safety" and ClientCtx.MovementStatus then
						local ms = ClientCtx.MovementStatus
						setLbl(ui.lblGuardStatus, ("Anti-Detect: Safe | Speed: %d | Corrections: %d"):format(math.floor(ms.effectiveSpeed or 0), ms.serverCorrections or 0))
					elseif activeName == "Performance" and ClientCtx.PerfState then
						local ps = ClientCtx.PerfState
						setLbl(ui.lblPerfStatus, ("Perf: %s | 3D: %s | Focus: %s | Cap: %s"):format(
							S.perf.lowPower and "Low-Power" or "Normal",
							ps.threeDOff and "OFF" or "ON",
							ps.windowFocused and "Yes" or "Bg",
							ps.fpsCap > 0 and (tostring(ps.fpsCap) .. "fps") or "Off"
						))
					elseif activeName == "Player Attach" and type(refreshBlatantPanel) == "function" then
						lastRichBgSyncAt = os.clock()
						refreshBlatantPanel()
					elseif activeName == "Parry" and PE then
						setLbl(ui.lblParryStats, ("Parry: %d | Dodge: %d | Hit: %d | RTT: %dms"):format(PE.perfectBlocks or 0, PE.perfectDodges or 0, PE.totalMisses or 0, pingMs))
					elseif activeName == "Leveling" and ClientCtx.Leveler then
						local lvState = ClientCtx.Leveler
						local lv = tostring(LocalPlayer:GetAttribute("Level") or 1)
						local curXp = tonumber(LocalPlayer:GetAttribute("XP")) or 0
						local maxXp = math.max(1, tonumber(LocalPlayer:GetAttribute("XPToNext")) or 1)
						local xpPct = math.floor((curXp / maxXp) * 100)
						local statPts = tonumber(LocalPlayer:GetAttribute("StatPoints")) or 0
						setLbl(ui.lblLevelStatus, "Status: " .. tostring(lvState.status or "Idle"))
						setLbl(ui.lblLevelTarget, "Target: " .. tostring(lvState.targetText or "-"))
						setLbl(ui.lblLevelXp, ("Level: %s | XP: %d / %d (%d%%)"):format(lv, curXp, maxXp, xpPct))
						local rollRate = lvState.rollingXpPerHour or lvState.xpPerHour or 0
						setLbl(ui.lblLevelRate, ("5m: %d XP/hr | Net: %d XP/hr | +%d Lv"):format(rollRate, lvState.xpPerHour or 0, lvState.levelsGained or 0))
						setLbl(ui.lblLevelStats, ("Stat Points: %d | Build: %s"):format(statPts, tostring(S.level.statBuild or "Off")))
					elseif activeName == "Travel" and ui.lblServerPing then
						local sName = tostring(Workspace:GetAttribute("ServerName") or "Aincrad")
						local sReg = tostring(Workspace:GetAttribute("ServerRegion") or "Unknown")
						setLbl(ui.lblServerPing, ("%s · %s · %dms"):format(sName, sReg, pingMs))
					end

					if ui.lblBossStatus then
						local br = ClientCtx.BossRunner or {}
						setLbl(ui.lblBossStatus, "Status: " .. tostring(br.status or "Idle"))
						setLbl(ui.lblBossTarget, "Target: " .. tostring(br.targetText or "-"))
						setLbl(ui.lblBossKills, ("Estimated clears: %d | Floor: %d"):format(br.estimatedClears or 0, br.floor or ClientCtx.getCurrentFloor()))
					end

					local footerStr = ("%s · %dfps"):format(editionBadge, fpsInt)
					if footerStr ~= lastFooterRight then
						lastFooterRight = footerStr
						Window:SetFooterRight(footerStr)
					end
				end

				local activeTags = {}
				if S.level.enabled then activeTags[#activeTags + 1] = "Leveling" end
				if S.boss and S.boss.enabled then activeTags[#activeTags + 1] = "Boss" end
				if S.blatant and S.blatant.attachEnabled then activeTags[#activeTags + 1] = "Attach" end
				if S.farm.enabled then activeTags[#activeTags + 1] = "Farm" end
				if S.quest.enabled then activeTags[#activeTags + 1] = "Quest" end
				if S.parry.enabled then activeTags[#activeTags + 1] = "Parry" end
				if S.gather.enabled then activeTags[#activeTags + 1] = (tostring(S.gather.mineMode or "") == "All Gathering") and "Gather" or "Mine" end
				if S.chop.enabled then activeTags[#activeTags + 1] = "Chop" end
				if S.fish.enabled then activeTags[#activeTags + 1] = "Fish" end
				if S.tame.enabled then activeTags[#activeTags + 1] = "Tame" end

				local now = os.clock()
				if type(refreshBlatantPanel) == "function" and (now - lastRichBgSyncAt) >= 1.5 then
					lastRichBgSyncAt = now
					pcall(refreshBlatantPanel)
				end
				if #activeTags > 0 then
					local summary = table.concat(activeTags, " + ") .. (" · %dfps · %dms"):format(fpsInt, pingMs)
					if lastPulseState ~= "Running" or summary ~= lastPulseDetail or (now - lastBeatClock) >= 1.8 then
						lastPulseState = "Running"
						lastPulseDetail = summary
						lastBeatClock = now
						if type(Window.ReportScriptHeartbeat) == "function" then
							Window:ReportScriptHeartbeat(summary)
						else
							Window:SetScriptStatus("Running", summary)
						end
					end
				else
					local detail = ("%dfps · %dms"):format(fpsInt, pingMs)
					if lastPulseState ~= "Idle" or detail ~= lastPulseDetail then
						lastPulseState = "Idle"
						lastPulseDetail = detail
						Window:SetScriptStatus("Idle", detail)
					end
				end
			end)
			task.wait(uiOpen and 0.5 or 1.0)
		end)
	end, function(err)
		local tb = debug and debug.traceback and debug.traceback(tostring(err), 2) or tostring(err)
		return tb
	end)

	if not okUI then
		_G.__ClientUIErr = errUI
		warn("[Fluffy LinkStart UI ERROR] " .. tostring(errUI))
	end
end)() end
