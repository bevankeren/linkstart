-- ============================================================================
-- FLUFFY (LINK START) — 01 CORE STATE, LOADER, THEMES, GLIDE ENGINE & DATA
-- ============================================================================
if not game:IsLoaded() then
	pcall(function() game.Loaded:Wait() end)
end

if not ((game.GameId == 10773025436) or (game.PlaceId == 126607615038559)) then
	warn(("[Fluffy LinkStart] Unexpected GameId/PlaceId (%s / %s); proceeding cautiously."):format(tostring(game.GameId), tostring(game.PlaceId)))
end

-- Unload previous instance cleanly if re-executed
do
	local e = type(getgenv) == "function" and getgenv() or _G
	local seenPrev = {}
	for _, envTbl in ipairs({ e, _G, shared }) do
		if type(envTbl) == "table" then
			local prev = rawget(envTbl, "ClientCtx")
			if type(prev) == "table" and not seenPrev[prev] then
				seenPrev[prev] = true
				if type(prev.Unload) == "function" and prev.Unloaded ~= true then
					pcall(prev.Unload, { isReexec = true })
					task.wait(0.05)
				end
				if prev.Unloaded ~= true then
					prev.Unloading = true
					prev.Unloaded = true
					prev.InstallLocked = true
					if type(prev.bumpTaskTokens) == "function" then pcall(prev.bumpTaskTokens) end
					for _, th in ipairs(prev.Threads or {}) do pcall(task.cancel, th) end
					for _, th in ipairs(prev.PendingTasks or {}) do pcall(task.cancel, th) end
					for _, fn in ipairs(prev.Cleanups or {}) do pcall(fn) end
					for _, conn in ipairs(prev.Connections or {}) do pcall(function() conn:Disconnect() end) end
				end
			end
		end
	end
end

local EPOCH = ((rawget(_G, "__ClientSessionEpoch") or 0) + 1)
_G.__ClientSessionEpoch = EPOCH
_G.__ClientBootId = type(getthreadidentity) == "function" and getthreadidentity() or -1
if type(setthreadidentity) == "function" then
	pcall(setthreadidentity, 8)
end

local Players               = game:GetService("Players")
local RunService            = game:GetService("RunService")
local Workspace             = game:GetService("Workspace")
local ReplicatedStorage     = game:GetService("ReplicatedStorage")
local UserInputService      = game:GetService("UserInputService")
local TweenService          = game:GetService("TweenService")
local Lighting              = game:GetService("Lighting")
local HttpService           = game:GetService("HttpService")
local CollectionService     = game:GetService("CollectionService")
local TeleportService       = game:GetService("TeleportService")
local PathfindingService    = game:GetService("PathfindingService")
local ProximityPromptService= game:GetService("ProximityPromptService")
local VirtualInputManager   = game:GetService("VirtualInputManager")
local Stats                 = game:GetService("Stats")
local CoreGui               = game:GetService("CoreGui")

local LocalPlayer = Players.LocalPlayer
if not LocalPlayer then
	Players:GetPropertyChangedSignal("LocalPlayer"):Wait()
	LocalPlayer = Players.LocalPlayer
end

-- Auto-execute boot guard: ensure game shared modules & PlayerGui exist before UI init
if (game.GameId == 10773025436) or (game.PlaceId == 126607615038559) then
	if not ReplicatedStorage:FindFirstChild("Shared") then
		pcall(function() ReplicatedStorage:WaitForChild("Shared", 10) end)
	end
end
if not LocalPlayer:FindFirstChild("PlayerGui") then
	pcall(function() LocalPlayer:WaitForChild("PlayerGui", 5) end)
end

-- Clean orphaned Fluffy / ClientUI GUIs across gethui(), CoreGui & PlayerGui
do
	local names = {
		ClientTimingHud = true,
		ClientRadarGui = true,
		ClientLockOverlay = true,
		ClientHitbox3D = true,
		ClientParryHud = true,
		ClientLowPowerOverlay = true,
		ClientGuideGui = true,
		FluffyVersionWarning = true,
	}
	local roots = {}
	if type(gethui) == "function" then
		local okH, hui = pcall(gethui)
		if okH and hui then roots[#roots + 1] = hui end
	end
	roots[#roots + 1] = CoreGui
	local pg = LocalPlayer:FindFirstChild("PlayerGui")
	if pg then roots[#roots + 1] = pg end

	for _, root in ipairs(roots) do
		if root then
			for _, ch in ipairs(root:GetChildren()) do
				if names[ch.Name] then
					pcall(function() ch:Destroy() end)
				elseif ch:IsA("ScreenGui") and (
					ch:GetAttribute("FluffyOwner") == "LinkStart"
					or ch:GetAttribute("FluffyOwner") == "Eldforge"
					or ch.Name == "BeverlyLib"
					or ch.Name == "Obsidian"
					or ch.Name == "ObsidianOverlay"
					or ch.Name == "ObsidianLoading"
				) then
					pcall(function() ch:Destroy() end)
				end
			end
		end
	end
end

-- ============================================================================
-- VERSION GUARD (ANTI-CHEAT / GAME UPDATE SAFETY)
-- Checks current game.PlaceVersion against the last verified build per PlaceId
-- before loading BeverlyLIB, hooks, or any automation.
-- ============================================================================
local VERSION_CHECK_FLAG_DIR  = "Fluffy/linkstart"
local VERSION_CHECK_FLAG_PATH = "Fluffy/linkstart/disable_version_check.txt"

local function isVersionCheckDisabled()
	local g = type(getgenv) == "function" and getgenv() or nil
	if (type(g) == "table" and rawget(g, "LS_DISABLE_VERSION_CHECK") == true)
		or rawget(_G, "__LS_DISABLE_VERSION_CHECK") == true
	then
		return true
	end
	if type(isfile) == "function" and type(readfile) == "function" then
		local okHas, exists = pcall(isfile, VERSION_CHECK_FLAG_PATH)
		if okHas and exists then
			local okR, raw = pcall(readfile, VERSION_CHECK_FLAG_PATH)
			if okR and type(raw) == "string" then
				local trimmed = raw:gsub("%s+", "")
				if trimmed == "1" or trimmed:lower() == "true" then
					return true
				end
			end
		end
	end
	return false
end

local function setVersionCheckDisabled(disabled)
	local flag = (disabled == true)
	local g = type(getgenv) == "function" and getgenv() or nil
	if type(g) == "table" then
		g.LS_DISABLE_VERSION_CHECK = flag
	end
	_G.__LS_DISABLE_VERSION_CHECK = flag
	if type(writefile) == "function" then
		pcall(function()
			if type(isfolder) == "function" and type(makefolder) == "function" then
				if not isfolder("Fluffy") then makefolder("Fluffy") end
				if not isfolder(VERSION_CHECK_FLAG_DIR) then makefolder(VERSION_CHECK_FLAG_DIR) end
			end
			writefile(VERSION_CHECK_FLAG_PATH, flag and "1" or "0")
		end)
	end
end

do
	if isVersionCheckDisabled() then
		warn(("[Fluffy LinkStart] Version check disabled by user setting | PlaceId %s | PlaceVersion v%s"):format(tostring(game.PlaceId), tostring(game.PlaceVersion)))
	else
	local SUPPORTED_PLACE_VERSIONS = {
		[126607615038559] = { floor = "Floor 1",  version = 5440, patch = "4.2: Patch" },           -- Verified live on Floor 1 2026-12-25 (PlaceVersion 5440, UpdateLog "4.2: Patch")
		[79696697291467]  = { floor = "Floor 2",  version = nil,  patch = "4.2: Patch" },           -- Verified via UpdateLog.latest() (PlaceVersion not measured live)
		[95274786237968]  = { floor = "Floor 3",  version = nil,  patch = "4.2: Patch" },           -- Verified via UpdateLog.latest() (PlaceVersion not measured live)
		[79592993776638]  = { floor = "Floor 4",  version = nil,  patch = nil },                    -- Closed / unverified PlaceVersion
		[111863299469979] = { floor = "Floor 35", version = nil,  patch = "4.2: Patch" },           -- PlaceVersion not re-measured on 4.2 (was 762 on 3.3); patch inferred via UpdateLog.latest()
	}

	local curPlaceId = game.PlaceId
	local curVersion = game.PlaceVersion
	local entry = SUPPORTED_PLACE_VERSIONS[curPlaceId]
	local versionOk = (entry ~= nil and entry.version ~= nil and curVersion == entry.version)
	if not versionOk and entry ~= nil and entry.version == nil and entry.patch ~= nil then
		-- MarketplaceService:GetProductInfo().Updated drifts with current UTC on active places, so compare UpdateLog.latest() when PlaceVersion isn't pinned.
		local okUl, ulMod = pcall(function()
			local shared = ReplicatedStorage:FindFirstChild("Shared")
			local ul = shared and shared:FindFirstChild("UpdateLog")
			return ul and require(ul) or nil
		end)
		if okUl and type(ulMod) == "table" and type(ulMod.latest) == "function" then
			local okLat, lat = pcall(ulMod.latest)
			if okLat and lat == entry.patch then
				versionOk = true
			end
		end
	end

	if not versionOk then
		local titleStr, placeVal, testedVal, curVal, bodyStr, badgeStr
		if entry == nil then
			titleStr  = "Whoa! Unknown Place"
			placeVal  = tostring(curPlaceId)
			testedVal = "None"
			curVal    = "v" .. tostring(curVersion)
			badgeStr  = "UNKNOWN!"
			bodyStr   = "This place isn't on our tested list yet. Features might act weird or break — enter at your own risk!"
		elseif entry.version == nil and entry.patch == nil then
			titleStr  = "Whoa! " .. entry.floor .. " Is Unchecked"
			placeVal  = entry.floor
			testedVal = "Unchecked"
			curVal    = "v" .. tostring(curVersion)
			badgeStr  = "UNTESTED!"
			bodyStr   = "Nobody has playtested this floor yet. Bugs might pop up — enter at your own risk!"
		else
			titleStr  = "Whoa! " .. entry.floor .. " Just Updated"
			placeVal  = entry.floor
			testedVal = entry.version ~= nil and ("v" .. tostring(entry.version)) or tostring(entry.patch)
			curVal    = "v" .. tostring(curVersion)
			badgeStr  = "UNTESTED!"
			bodyStr   = "The game just pushed a fresh patch and nobody has playtested it yet. Bugs might pop up — enter at your own risk!"
		end

		warn(("[Fluffy LinkStart] Version check | %s (%s) | tested %s, current %s"):format(placeVal, tostring(curPlaceId), testedVal, curVal))

		local guiParent = CoreGui
		if type(gethui) == "function" then
			local okH, hui = pcall(gethui)
			if okH and hui then guiParent = hui end
		elseif LocalPlayer:FindFirstChild("PlayerGui") then
			guiParent = LocalPlayer:FindFirstChild("PlayerGui")
		end

		local INK   = Color3.fromRGB(17, 24, 39)
		local CREAM = Color3.fromRGB(254, 249, 209)
		local PAPER = Color3.fromRGB(255, 253, 244)
		local PEACH = Color3.fromRGB(254, 198, 185)
		local CORAL = Color3.fromRGB(251, 113, 133)
		local MINT  = Color3.fromRGB(45, 212, 160)
		local SLATE = Color3.fromRGB(55, 65, 81)
		local MUTED = Color3.fromRGB(75, 85, 99)

		local sg = Instance.new("ScreenGui")
		sg.Name = "FluffyVersionWarning"
		sg.DisplayOrder = 999
		sg.ResetOnSpawn = false
		sg.IgnoreGuiInset = true
		sg.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
		sg:SetAttribute("FluffyOwner", "LinkStart")

		local scrim = Instance.new("Frame")
		scrim.Size = UDim2.fromScale(1, 1)
		scrim.BackgroundColor3 = Color3.fromRGB(10, 14, 22)
		scrim.BackgroundTransparency = 0.52
		scrim.BorderSizePixel = 0
		scrim.ZIndex = 1
		scrim.Parent = sg

		local cardShadow = Instance.new("Frame")
		cardShadow.Size = UDim2.fromOffset(460, 286)
		cardShadow.Position = UDim2.new(0.5, 7, 0.5, 7)
		cardShadow.AnchorPoint = Vector2.new(0.5, 0.5)
		cardShadow.BackgroundColor3 = INK
		cardShadow.BorderSizePixel = 0
		cardShadow.ZIndex = 2
		cardShadow.Parent = sg
		Instance.new("UICorner", cardShadow).CornerRadius = UDim.new(0, 12)

		local card = Instance.new("Frame")
		card.Size = UDim2.fromOffset(460, 286)
		card.Position = UDim2.fromScale(0.5, 0.5)
		card.AnchorPoint = Vector2.new(0.5, 0.5)
		card.BackgroundColor3 = CREAM
		card.BorderSizePixel = 0
		card.ZIndex = 3
		card.Parent = sg
		Instance.new("UICorner", card).CornerRadius = UDim.new(0, 12)
		local cardStroke = Instance.new("UIStroke", card)
		cardStroke.Color = INK
		cardStroke.Thickness = 2.5
		cardStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border

		-- Top-left brand pill
		local pill = Instance.new("Frame")
		pill.Size = UDim2.fromOffset(0, 24)
		pill.AutomaticSize = Enum.AutomaticSize.X
		pill.Position = UDim2.fromOffset(22, 20)
		pill.BackgroundColor3 = INK
		pill.BorderSizePixel = 0
		pill.ZIndex = 5
		pill.Parent = card
		Instance.new("UICorner", pill).CornerRadius = UDim.new(0, 6)
		local pillPad = Instance.new("UIPadding", pill)
		pillPad.PaddingLeft = UDim.new(0, 10)
		pillPad.PaddingRight = UDim.new(0, 10)

		local brand = Instance.new("TextLabel")
		brand.Size = UDim2.new(0, 0, 1, 0)
		brand.AutomaticSize = Enum.AutomaticSize.X
		brand.BackgroundTransparency = 1
		brand.Font = Enum.Font.GothamBold
		brand.TextSize = 11
		brand.TextColor3 = PAPER
		brand.Text = "FLUFFY  \xE2\x80\xA2  " .. string.upper(placeVal)
		brand.ZIndex = 6
		brand.Parent = pill

		-- Top-right UNTESTED! badge with hard offset shadow
		local badgeShadow = Instance.new("Frame")
		badgeShadow.Size = UDim2.fromOffset(92, 24)
		badgeShadow.Position = UDim2.new(1, -19, 0, 23)
		badgeShadow.AnchorPoint = Vector2.new(1, 0)
		badgeShadow.BackgroundColor3 = INK
		badgeShadow.BorderSizePixel = 0
		badgeShadow.ZIndex = 4
		badgeShadow.Parent = card
		Instance.new("UICorner", badgeShadow).CornerRadius = UDim.new(0, 6)

		local badge = Instance.new("Frame")
		badge.Size = UDim2.fromOffset(92, 24)
		badge.Position = UDim2.new(1, -22, 0, 20)
		badge.AnchorPoint = Vector2.new(1, 0)
		badge.BackgroundColor3 = CORAL
		badge.BorderSizePixel = 0
		badge.ZIndex = 5
		badge.Parent = card
		Instance.new("UICorner", badge).CornerRadius = UDim.new(0, 6)
		local badgeStroke = Instance.new("UIStroke", badge)
		badgeStroke.Color = INK
		badgeStroke.Thickness = 2
		badgeStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border

		local badgeLbl = Instance.new("TextLabel")
		badgeLbl.Size = UDim2.fromScale(1, 1)
		badgeLbl.BackgroundTransparency = 1
		badgeLbl.Font = Enum.Font.GothamBold
		badgeLbl.TextSize = 11
		badgeLbl.TextColor3 = INK
		badgeLbl.Text = badgeStr
		badgeLbl.ZIndex = 6
		badgeLbl.Parent = badge

		local hTitle = Instance.new("TextLabel")
		hTitle.Size = UDim2.new(1, -44, 0, 28)
		hTitle.Position = UDim2.fromOffset(22, 58)
		hTitle.BackgroundTransparency = 1
		hTitle.Font = Enum.Font.GothamBold
		hTitle.TextSize = 21
		hTitle.TextXAlignment = Enum.TextXAlignment.Left
		hTitle.TextTruncate = Enum.TextTruncate.AtEnd
		hTitle.TextColor3 = INK
		hTitle.Text = titleStr
		hTitle.ZIndex = 5
		hTitle.Parent = card

		local bodyLbl = Instance.new("TextLabel")
		bodyLbl.Size = UDim2.new(1, -44, 0, 38)
		bodyLbl.Position = UDim2.fromOffset(22, 92)
		bodyLbl.BackgroundTransparency = 1
		bodyLbl.Font = Enum.Font.GothamMedium
		bodyLbl.TextSize = 12
		bodyLbl.LineHeight = 1.3
		bodyLbl.TextWrapped = true
		bodyLbl.TextXAlignment = Enum.TextXAlignment.Left
		bodyLbl.TextYAlignment = Enum.TextYAlignment.Top
		bodyLbl.TextColor3 = SLATE
		bodyLbl.Text = bodyStr
		bodyLbl.ZIndex = 5
		bodyLbl.Parent = card

		-- 2-column stat boxes (LAST TESTED | LIVE BUILD)
		local statsSpec = {
			{ lbl = "LAST TESTED", val = testedVal, bg = PAPER },
			{ lbl = "LIVE BUILD",  val = curVal,    bg = PEACH },
		}
		for idx, st in ipairs(statsSpec) do
			local bx = 22 + (idx - 1) * 214
			local by = 144

			local bShad = Instance.new("Frame")
			bShad.Size = UDim2.fromOffset(202, 58)
			bShad.Position = UDim2.fromOffset(bx + 4, by + 4)
			bShad.BackgroundColor3 = INK
			bShad.BorderSizePixel = 0
			bShad.ZIndex = 4
			bShad.Parent = card
			Instance.new("UICorner", bShad).CornerRadius = UDim.new(0, 9)

			local box = Instance.new("Frame")
			box.Size = UDim2.fromOffset(202, 58)
			box.Position = UDim2.fromOffset(bx, by)
			box.BackgroundColor3 = st.bg
			box.BorderSizePixel = 0
			box.ZIndex = 5
			box.Parent = card
			Instance.new("UICorner", box).CornerRadius = UDim.new(0, 9)
			local bs = Instance.new("UIStroke", box)
			bs.Color = INK
			bs.Thickness = 2
			bs.ApplyStrokeMode = Enum.ApplyStrokeMode.Border

			local kLbl = Instance.new("TextLabel")
			kLbl.Size = UDim2.new(1, -24, 0, 14)
			kLbl.Position = UDim2.fromOffset(12, 10)
			kLbl.BackgroundTransparency = 1
			kLbl.Font = Enum.Font.GothamBold
			kLbl.TextSize = 10
			kLbl.TextXAlignment = Enum.TextXAlignment.Left
			kLbl.TextColor3 = MUTED
			kLbl.Text = st.lbl
			kLbl.ZIndex = 6
			kLbl.Parent = box

			local vLbl = Instance.new("TextLabel")
			vLbl.Size = UDim2.new(1, -24, 0, 24)
			vLbl.Position = UDim2.fromOffset(12, 26)
			vLbl.BackgroundTransparency = 1
			vLbl.Font = Enum.Font.GothamBold
			vLbl.TextSize = 17
			vLbl.TextXAlignment = Enum.TextXAlignment.Left
			vLbl.TextTruncate = Enum.TextTruncate.AtEnd
			vLbl.TextColor3 = INK
			vLbl.Text = st.val
			vLbl.ZIndex = 6
			vLbl.Parent = box
		end

		local function makeBrutalBtn(x, y, w, h, labelText, bg, bgHover)
			local sh = Instance.new("Frame")
			sh.Size = UDim2.fromOffset(w, h)
			sh.Position = UDim2.fromOffset(x + 4, y + 4)
			sh.BackgroundColor3 = INK
			sh.BorderSizePixel = 0
			sh.ZIndex = 4
			sh.Parent = card
			Instance.new("UICorner", sh).CornerRadius = UDim.new(0, 9)

			local btn = Instance.new("TextButton")
			btn.Size = UDim2.fromOffset(w, h)
			btn.Position = UDim2.fromOffset(x, y)
			btn.BackgroundColor3 = bg
			btn.BorderSizePixel = 0
			btn.Font = Enum.Font.GothamBold
			btn.TextSize = 13
			btn.TextColor3 = INK
			btn.Text = labelText
			btn.AutoButtonColor = false
			btn.ZIndex = 5
			btn.Parent = card
			Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 9)
			local st = Instance.new("UIStroke", btn)
			st.Color = INK
			st.Thickness = 2
			st.ApplyStrokeMode = Enum.ApplyStrokeMode.Border

			btn.MouseEnter:Connect(function()
				btn.BackgroundColor3 = bgHover
				btn.Position = UDim2.fromOffset(x + 1, y + 1)
			end)
			btn.MouseLeave:Connect(function()
				btn.BackgroundColor3 = bg
				btn.Position = UDim2.fromOffset(x, y)
			end)
			btn.MouseButton1Down:Connect(function()
				btn.Position = UDim2.fromOffset(x + 3, y + 3)
			end)
			btn.MouseButton1Up:Connect(function()
				btn.Position = UDim2.fromOffset(x + 1, y + 1)
			end)
			return btn
		end

		local btnProceed = makeBrutalBtn(22, 222, 202, 40, "Load Anyway", PAPER, Color3.fromRGB(246, 241, 222))
		local btnAbort   = makeBrutalBtn(236, 222, 202, 40, "Go Back Safe", MINT, Color3.fromRGB(36, 196, 146))

		sg.Parent = guiParent

		local decision = nil
		local doneEv = Instance.new("BindableEvent")
		btnAbort.MouseButton1Click:Connect(function()
			if decision ~= nil then return end
			decision = false
			doneEv:Fire()
		end)
		btnProceed.MouseButton1Click:Connect(function()
			if decision ~= nil then return end
			decision = true
			doneEv:Fire()
		end)
		doneEv.Event:Wait()
		pcall(function() doneEv:Destroy() end)
		pcall(function() sg:Destroy() end)

		if decision ~= true then
			warn("[Fluffy LinkStart] Cancelled by user due to version mismatch.")
			return
		end
	end
	end
end

-- Load BeverlyLIB (Dusty Rose), ThemeManager & SaveManager
local Library, ThemeManager, SaveManager
do
	local LIB_REPO = "https://raw.githubusercontent.com/bevankeren/BeverlyLIB/refs/heads/main/"
	local LIB_PIN  = "https://raw.githubusercontent.com/bevankeren/BeverlyLIB/326e5a3/"
	local LIB_REV  = "326e5a3"
	local LIB_URL  = LIB_PIN .. "Library.lua"
	local TM_URL   = LIB_PIN .. "addons/ThemeManager.lua"
	local SM_URL   = LIB_PIN .. "addons/SaveManager.lua"

	if type(_G.__ClientUISrcCacheByUrl) ~= "table" then
		_G.__ClientUISrcCacheByUrl = {}
	end
	local urlCache = _G.__ClientUISrcCacheByUrl

	local function safeFetchCode(url, fallbackPath)
		local ok, src = pcall(function() return game:HttpGet(url) end)
		if ok and type(src) == "string" and #src > 200 then
			urlCache[url] = src
			return src
		end
		if type(urlCache[url]) == "string" and #urlCache[url] > 200 then
			return urlCache[url]
		end
		if type(isfile) == "function" and type(readfile) == "function" and fallbackPath and isfile(fallbackPath) then
			local okF, fsrc = pcall(readfile, fallbackPath)
			if okF and type(fsrc) == "string" and #fsrc > 200 then
				urlCache[url] = fsrc
				return fsrc
			end
		end
		return nil
	end

	local libSrc = safeFetchCode(LIB_URL, "ClientUI/Library.lua")
	if type(libSrc) == "string" and not libSrc:find("ObsidianOverlay", 1, true) then
		local pinSrc = safeFetchCode(LIB_PIN .. "Library.lua", nil)
		if type(pinSrc) == "string" and #pinSrc > 200 then
			libSrc = pinSrc
		end
	end
	assert(libSrc, "[Fluffy LinkStart] Failed to load UI Library.lua")
	Library = loadstring(libSrc)()
	assert(type(Library) == "table", "[Fluffy LinkStart] UI Library returned invalid table")

	local tmSrc = safeFetchCode(TM_URL, "ClientUI/addons/ThemeManager.lua")
	if tmSrc then
		local okTm, mod = pcall(function() return loadstring(tmSrc)() end)
		if okTm and type(mod) == "table" then
			ThemeManager = mod
		end
	end

	local smSrc = safeFetchCode(SM_URL, "ClientUI/addons/SaveManager.lua")
	if smSrc then
		local okSm, mod = pcall(function() return loadstring(smSrc)() end)
		if okSm and type(mod) == "table" then
			SaveManager = mod
		end
	end
end

local ClientCtx = {
	Version        = "7.11",
	Edition        = "Premium", -- "Premium" (main.lua) | "Free" (main_free.lua)
	Epoch          = EPOCH,
	Unloading      = false,
	Unloaded       = false,
	InstallLocked  = false,
	isVersionCheckDisabled  = isVersionCheckDisabled,
	setVersionCheckDisabled = setVersionCheckDisabled,
	Connections    = {},
	Threads        = {},
	PendingTasks   = {},
	TaskTokens     = { skill = 0, acAlert = 0, gather = 0, fish = 0, quest = 0, misc = 0 },
	PhaseInstr     = { buf = {}, head = 0, size = 64, count = 0 },
	Cleanups       = {},
	Toggles        = {},
	Library        = Library,
	ThemeManager   = ThemeManager,
	SaveManager    = SaveManager,
	Window         = nil,
}
do
	local e = type(getgenv) == "function" and getgenv() or _G
	if type(e) == "table" then e.ClientCtx = ClientCtx end
end
_G.ClientCtx = ClientCtx
shared.ClientCtx = ClientCtx

local function isAliveEpoch()
	return (not ClientCtx.Unloaded) and (not ClientCtx.Unloading) and (_G.__ClientSessionEpoch == EPOCH)
end

local function regConn(conn)
	if not conn then return nil end
	if not isAliveEpoch() or ClientCtx.InstallLocked then
		pcall(function() conn:Disconnect() end)
		return nil
	end
	local list = ClientCtx.Connections
	if #list >= 120 then
		local w = 0
		for i = 1, #list do
			local c = list[i]
			local alive = false
			if type(c) == "userdata" or type(c) == "table" then
				local ok, connFlag = pcall(function() return c.Connected end)
				alive = ok and (connFlag ~= false)
			end
			if alive then
				w = w + 1
				list[w] = c
			end
		end
		for i = w + 1, #list do list[i] = nil end
	end
	table.insert(list, conn)
	return conn
end

local function regCleanup(fn)
	if type(fn) ~= "function" then return end
	if not isAliveEpoch() or ClientCtx.InstallLocked then return end
	table.insert(ClientCtx.Cleanups, fn)
end

local function regTask(handle)
	if not handle then return handle end
	local list = ClientCtx.PendingTasks
	if #list >= 96 then
		local w = 0
		for i = 1, #list do
			local th = list[i]
			local okS, st = pcall(coroutine.status, th)
			if okS and st ~= "dead" then
				w = w + 1
				list[w] = th
			end
		end
		for i = w + 1, #list do list[i] = nil end
	end
	table.insert(list, handle)
	return handle
end

local function bumpTaskTokens(kindOpt)
	local tt = ClientCtx.TaskTokens
	if type(tt) ~= "table" then return end
	if kindOpt and tt[kindOpt] ~= nil then
		tt[kindOpt] = tt[kindOpt] + 1
		return
	end
	for k, v in pairs(tt) do
		tt[k] = (tonumber(v) or 0) + 1
	end
end

local function spawnLoop(name, fn)
	if not isAliveEpoch() or ClientCtx.InstallLocked then return nil end
	local th = task.spawn(function()
		while isAliveEpoch() do
			if ClientCtx.ShieldHeldLoops[name] and ClientCtx.shieldHoldLeft() > 0 then
				task.wait(0.25)
			else
				local ok, err = pcall(fn)
				if not ok and err then
					-- Keep silent to ClientErrors by trapping inside pcall; warn only in debug mode
					if ClientCtx.S and ClientCtx.S.parry and ClientCtx.S.parry.verboseLog then
						warn(("[Fluffy:%s] %s"):format(tostring(name), tostring(err)))
					end
					task.wait(0.25)
				end
			end
		end
	end)
	table.insert(ClientCtx.Threads, th)
	return th
end

-- ============================================================================
-- CONFIGURATION SCHEMA (S)
-- ============================================================================
local S = {
	version = ClientCtx.Version,

	farm = {
		enabled           = false,
		mode              = "Nearest Mob",     -- "Nearest Mob" | "Selected Mob" | "Spawn Zone" | "Boss Priority"
		selectedMobs      = {},
		selectedZone      = "F1 North Gate",
		positionMode      = "Front",           -- "Front" | "Behind" | "Orbit" | "Above"
		attackDist        = 2.0,
		attachSpeed       = 24,                -- Short-range combat attach speed (default stays under the legal sprint cap ~25.6 st/s; runtime clamps to getStealthSpeedCap; auto-throttled on ServerMove)
		orbitSpeed        = 2.6,
		maxRange          = 180,
		hoverOffset       = 0.0,
		autoAttack        = true,
		autoCombo         = true,
		autoHeavy         = false,
		autoSkills        = false,
		skillMode         = "Priority",        -- "Priority" | "Sequence"
		skillOrder        = "1,2,3,4",         -- Slot order for Priority / Sequence rotation
		skillSlots        = { ["1"] = true, ["2"] = true, ["3"] = true, ["4"] = true, ["5"] = true },
		autoUnsheathe     = true,
		autoCollectDrops  = false,
		skipShelled       = true,
		skipLurking       = true,
		useSmoothGlide    = true,
	},

	parry = {
		enabled           = false,
		mode              = "Smart (Parry+Dodge)", -- "Smart (Parry+Dodge)" | "Parry Only" | "Dodge Only" | "Block Then Dodge"
		parryChance       = 100,               -- 1..100% activation probability per incoming attack for legit/closet PvP
		parryEnabled      = true,
		dodgeEnabled      = true,
		autoCounter       = false,             -- Auto follow-up attack/skill after parry/flash counter (default OFF)
		range             = 95,
		extraRange        = 3.5,
		leadMs            = 10,                -- Extra timing lead in ms (dead-center in 200ms parry window)
		holdMs            = 210,               -- Guard hold duration ms before release
		minReactMs        = 15,                -- Ignore impacts below minReactMs unless instant reactive
		pingComp          = true,
		pingWeight        = 0.90,
		predictVel        = true,
		hitboxCheck       = true,
		parryPlayers      = true,
		parryMobs         = true,
		parryFighters     = true,
		parryProjectiles  = true,
		parryAoE          = true,
		skipFeints        = true,              -- Cancel/ignore MobData feints & NPCFeint
		skipZeroDamage    = true,              -- Skip non-damaging roars/summons (Roar, LifeforceStalks, etc.)
		dodgeUnblockables = true,              -- Auto-dodge red/purple unblockable/deathblow cues
		autoClash         = true,              -- Auto-time ClashPress on ClashStart / ClashMark
		autoPin           = true,              -- Auto-mash ClashPress on PinStart
		autoLearn         = true,              -- Learn the real hit time of each attack from the server's Hit event
		earlyFeint        = true,              -- Cancel our own swing as soon as an attack we must answer is coming
		supportAllAnims   = true,              -- Track ALL Roblox AnimationTracks + MobClips + SkillData
		showHitboxes      = false,             -- 3D threat hitbox visualizer
		hitboxShowLabels  = true,
		notifyResponse    = true,
		logHud            = false,
		recording         = true,
		logSkips          = true,
		verboseLog        = false,
		recordRange       = 110,
	},

	aim = {
		enabled           = false,
		targetMode        = "Mobs",            -- "Mobs" | "Players" | "Both"
		aimMode           = "Camera + Face",   -- "Camera + Face" | "Face Target" | "Camera Lock"
		fov               = 240,
		smoothness        = 0.35,
		maxDist           = 150,
		showFov           = false,
		showReticle       = false,
		showTracer        = false,
		hotkey            = "RightAlt",
	},

	quest = {
		enabled           = false,
		autoAccept        = true,
		autoTurnIn        = true,
		autoDialogue      = false,
		selectedQuest     = "Auto (Best Available)",
		preferKillQuests  = true,
	},

	level = {
		enabled           = false,
		mode              = "Smart (Quests + Mobs)", -- "Smart (Quests + Mobs)" | "Mobs Only"
		positionMode      = "Behind",                -- Independent from S.farm.positionMode ("Behind" | "Orbit" | "Front")
		attackDist        = 2.5,                     -- Independent combat attach distance for Auto Leveling
		attachSpeed       = 24,                      -- Independent combat attach speed for Auto Leveling (runtime-capped to legal sprint)
		orbitSpeed        = 2.6,                     -- Independent orbit speed when positionMode == "Orbit"
		targetLevel       = 0,                       -- 0 = current release cap
		maxMobDelta       = 1,                       -- Max mob level above player level
		includeBosses     = false,
		autoSkills        = true,                    -- Automatically cast equipped hotbar weapon skills during Auto Leveling
		autoRestock       = false,                    -- Auto restock Healing Potions when potions <= restockWhen
		restockWhen       = 1,                       -- Trigger restock when Healing Potions <= X
		restockTarget     = 5,                       -- Buy up to Y Healing Potions on restock
		autoSellForRestock= false,                    -- Auto sell safe junk if Col is short during restock
		allowGearChanges  = false,                    -- Session only: gear equip, craft/buy and repair
		statBuild         = "Off",    -- "Smart (Auto Trait)" | "Off" | "Balanced (Prowess+Survival)" | "Prowess" | "Survival" | "Agility" | "Intelligence" | ...
	},

	gather = {
		enabled           = false,
		autoStrike        = true,              -- Built-in perfect server-time strike timing
		perfectBiasMs     = 0,
		autoMoveToNode    = true,
		mineMode          = "Smart Ores (Auto Train)", -- "Smart Ores (Auto Train)" | "Target Ores Only" | "All Gathering"
		routeMode         = "Ore Circuit (Recommended)", -- "Ore Circuit (Recommended)" | "Dynamic Scan"
		priorityMode      = "High-Value Ores", -- "High-Value Ores" | "Best Mining XP" | "Nearest Node"
		autoSmeltMode     = "Off",             -- "Off" | "Craft Steel Pickaxe" | "Smelt Ores -> Ingots" | "Smelt Profitable Only"
		forgeTriggerCnt   = 15,                -- Minimum primary ore/ingot stack (10..100) before Auto Forge triggers
		maxRange          = 800,
		autoBuyTool       = false,              -- Built-in: auto-buy Pickaxe (200 Col) / Axe when missing
		autoDismount      = true,              -- Built-in: dismount non-mining mounts cleanly
		patrolSpots       = true,              -- Built-in: patrol QuestPlaces ore spots for StreamingEnabled
		avoidDanger       = true,              -- Skip mob aggro zones & evade ambushes ("YOU'RE IN DANGER!")
		selectedSkills    = { Mining = true, Lumbering = false, Alchemy = false, Looting = false },
		selectedOres      = {
			["Red Iron Ore"]    = true,
			["Iron Ore"]        = true,
			["Silver Ore"]      = true,
			["Crystal Vein"]    = true,
			["Mist Crystal"]    = true,
			["Thunderstone"]    = true,
			["Coal Seam"]       = true,
			["Stone (6% Iron)"] = false,
		},
		-- Bazaar Market Ore Seller
		autoBazaarSell    = false,
		bazaarTriggerCnt  = 15,
		bazaarUndercut    = 1,
		bazaarMinFloor    = 0,                 -- Built-in anti-dump safety floor (>= max(4x NPC, 25))
		bazaarItems       = {
			RedIronOre            = true,
			IronOre               = true,
			SilverOre             = true,
			Coal                  = true,
			Stone                 = false,
			Thunderstone          = false,
			LesserCrystalFragment = false,
		},
	},

	chop = {
		enabled           = false,
		autoStrike        = true,              -- Built-in perfect server-time strike timing
		perfectBiasMs     = 0,
		autoMoveToNode    = true,
		chopMode          = "Smart Trees (Auto Train)", -- "Smart Trees (Auto Train)" | "Target Trees Only"
		priorityMode      = "High-Value Trees", -- "High-Value Trees" | "Best Lumbering XP" | "Nearest Tree"
		maxRange          = 800,
		autoBuyTool       = false,             -- Built-in: auto-buy WoodcutterAxe (200 Col) when missing
		autoDismount      = true,              -- Built-in: keep Lumbering mounts (MistLeo), dismount others
		patrolSpots       = true,              -- Built-in: patrol QuestPlaces & floor wood spots for StreamingEnabled
		avoidDanger       = true,              -- Skip mob aggro zones & evade ambushes
		selectedTrees     = {
			["Ancient Branch"] = true,
			["Elder Sapling"]  = true,
			["Elder Stump"]    = true,
			["Acacia"]         = true,
			["Birch"]          = true,
			["Oak"]            = true,
			["Pine"]           = true,
		},
		autoBazaarSell    = false,
		bazaarTriggerCnt  = 15,
		bazaarUndercut    = 1,
		bazaarMinFloor    = 0,
		bazaarItems       = {
			AncientBark = true,
			ElderBark   = true,
			AcaciaLog   = true,
			BirchLog    = true,
			OakLog      = true,
			PineLog     = true,
		},
	},

	fish = {
		enabled           = false,
		autoCast          = true,
		autoHook          = true,
		autoReel          = true,
		perfectLand       = true,
		autoBuyRod        = false,
		autoHoldRod       = true,
		autoMoveToWater   = true,
		waterFilter       = "Any",             -- "Any" | "Lake / Pond" | "River / Stream"
		underground       = false,             -- Tuck beneath solid shoreline (verified 0 ServerMove at 6.5m)
		undergroundDepth  = 6.5,
		autoCookFish      = false,              -- Auto-cook fish at nearest Campfire until Cooking 40, then cook BlueCarp -> GrilledCarp
		autoEatLuckFood   = false,              -- Auto-eat GrilledCarp (+8 FishingLuck / 15m) if in bag
		autoFreshBait     = false,             -- Optional: auto unlock JoesSupper (3 Lake Perch) & turn in repeatable FreshBait (5 Minnows = +50 XP + 16 Col) at FishermanJoe
		webhookEnabled    = false,
		webhookUrl        = "",                -- Dedicated session-only fish webhook
		webhookMode       = "All Catches",     -- "All Catches" | "Rare & Records" | "Cardinal Only"
		proxHop           = false,             -- Auto server-hop via floor-aware in-game Server List when a player enters proxHopDist
		proxHopDist       = 150,               -- Proximity trigger radius in studs (default 150)
	},

	tame = {
		enabled           = false,
		targetMob         = "All Tameable",    -- "All Tameable" | specific MobId display label
		onFailedRoll      = "Kill Failed Mob", -- "Kill Failed Mob" | "Server Hop" | "Wait Cooldown"
		autoPatrol        = true,              -- Auto glide within 40 studs of tameable mobs to roll Befriend
		autoApproach      = true,              -- Auto glide to friendly mob for Trust Test & Feed
		autoFeed          = true,              -- Auto trigger FamiliarRequest("Feed", handle) when TamePhase == "ready"
		autoPerfectFeed   = true,              -- Auto fire FamiliarRequest("FeedPress", t) at exact gold zone centre
		feedBiasMs        = 0,                 -- Timing bias in ms for FeedPress
		autoMountTame     = true,              -- Auto fire MountRequest("Tame", handle) when MountPhase == "tired"
		stopOnFriendly    = false,             -- Stop patrol & alert only when a friendly mob is found
		includeMounts     = false,             -- Include GiantTruffleMole / MistboughLeo in "All Tameable"
		maxRange          = 1200,              -- Max search radius for tameable mobs
	},

	boss = {
		enabled           = false,
		minLevel          = 12,                -- Wait until character reaches this level before entering BossDoor
		bossDist          = 4.0,               -- Direct distance in studs from boss center (0-8m slider, tuned to 4.0m sweet spot)
		autoEnter         = true,              -- Auto travel to current floor BossDoor & trigger entry prompt
		autoLoop          = true,              -- Automatically loop boss runs after victory & loot pickup
		evadeAoE          = true,              -- Step smoothly outside active red SERVER_AOE circles, then re-attach behind
		backOffLowHp      = true,              -- Retreat safely & heal when HP drops below backOffPct
		backOffPct        = 28,
		resumePct         = 55,
		potionPct         = 65,
		kiteAdds          = true,              -- Pull fast boss 55m away from slow adds (e.g. 9 st/s Sentinels) for clean 1v1 windows
		autoSkills        = true,              -- Automatically use weapon skills during boss fights for maximum DPS
		clearAddsFirst    = false,             -- Focus main boss & kite slow adds (vanguard like Baran/Nato still fought automatically)
		autoEnableParry   = true,              -- Ensure Auto Parry, Dodge & Clash are enabled while Auto Floor Boss runs
		escapeCrystal     = true,              -- At or below escapePct, crush a Teleport Crystal in a quiet window (boss room has no exit)
		escapePct         = 40,
	},

	travel = {
		glideSpeed        = 24,                -- Reasonable legal-range glide speed (<= 25.6 MoveSpeed.top) to avoid ServerMove rubberbands
		safeStepMax       = 1.4,
		autoSettle        = true,
		wallAvoid         = true,              -- Horizontal raycast obstacle avoidance with sticky lateral detour
		selectedZone      = "F1 North Gate",
		selectedFloor     = 1,
		hopRegion         = "Singapore",       -- In-game ServerListRequest preferred region ("Singapore", "Asia (SG Priority)", "Southeast Asia", "Japan", "Oceania", "Europe", "North America", "Any Region")
	},

	player = {
		antiAfk           = true,              -- VirtualUser anti-AFK
		autoSprint        = false,             -- Uses CombatRequest("Sprint", true), never writes WalkSpeed!
		autoPotion        = false,
		potionHpPct       = 45,
		healMode          = "Potions -> Crystals (Max Toxic)", -- "Potions -> Crystals (Max Toxic)" | "Crystals First" | "Potions Only (Crystal <=25%)" | "Crystals Only"
		autoUnstuck       = true,
		noclip            = false,
		fullbright        = false,
		noFog             = false,
		fov               = 70,
		cameraUnlocked    = false,
	},

	guard = {
		shieldHoldSec          = 20,           -- Seconds automation leaves SpawnShield up after arriving (0 = off)
		antiDetect             = true,         -- Strict anti-tamper & ServerMove protection
		playerProximity        = false,
		proximityRange         = 65,
		proximityAction        = "Pause",      -- "Pause" | "Server Hop" | "Notify"
		proximityIgnoreFriends = true,         -- Ignore Roblox friends & current party members
		staffGuard             = true,         -- Uses ReplicatedStorage.Shared.Admins, GameMaster & CmdrModerator flags
		staffAction            = "Pause",      -- "Pause" (Stop Farm) | "Hop" | "Notify"
		webhookEnabled         = false,
		webhookUrl             = "",
		serverMoveBackoff      = true,         -- Auto throttle glide speed if ServerMove fires
	},

	esp = {
		enabled           = true,              -- Master ESP switch (one-click ON/OFF without losing selected categories)
		mobs              = false,
		bosses            = false,
		players           = false,
		tameables         = false,             -- Tameable familiars & mounts (highlights Friendly rolls)
		ores              = false,             -- Dedicated Ore ESP (Red Iron Ore, Iron Ore, Silver, Coal, Crystal)
		trees             = false,             -- Dedicated Tree ESP (Pine, Oak, Birch, Acacia, Elder, Ancient)
		herbs             = false,             -- Alchemy herbs (Marigold, Aloe, Mistbell, Moonleaf, Heartroot, etc.)
		chests            = false,             -- Loot chests (Wooden, Iron, Gilded)
		gathering         = false,             -- Other uncategorized GatherNodes
		drops             = false,             -- GroundItems & RareDrops
		deathBags         = false,             -- Player DeathBags
		npcs              = false,             -- Friendly/neutral Smiths & Bazaar Brokers on current floor
		bossDoors         = false,             -- BossDoors & Labyrinth entrances
		pillStyle         = true,              -- Clean translucent dark pill cards with colored accent strip
		compactMode       = false,             -- Shorter labels without secondary price/req suffixes
		boxes             = true,
		names             = true,
		distance          = true,
		healthBar         = true,
		tracers           = false,
		chams             = true,
		oreShowPrice      = true,              -- Show live Bazaar / NPC unit price on Ore ESP label
		oreShowChams      = true,              -- AlwaysOnTop 3D Chams on Ore veins
		treeShowPrice     = true,              -- Show live Bazaar / NPC unit price on Tree ESP label
		treeShowChams     = true,              -- AlwaysOnTop 3D Chams on Trees
		oreTargets        = {
			["Red Iron Ore"]    = true,
			["Iron Ore"]        = true,
			["Silver Ore"]      = true,
			["Crystal Vein"]    = false,
			["Mist Crystal"]    = false,
			["Thunderstone"]    = false,
			["Coal Seam"]       = false,
			["Stone (6% Iron)"] = false,
		},
		treeTargets       = {
			["Ancient Branch"] = true,
			["Elder Sapling"]  = true,
			["Elder Stump"]    = true,
			["Acacia"]         = true,
			["Birch"]          = true,
			["Oak"]            = true,
			["Pine"]           = false,
		},
		radar             = false,
		radarRange        = 220,
		maxDist           = 600,
		maxEntities       = 40,                -- Cap nearest rendered mobs/nodes to keep 200+ FPS in crowded zones
		refreshHz         = 60,                -- 30 | 60 | 120 | 0 (Uncapped)
	},

	ui = {
		theme               = "Default",
		tabLayout           = "Side",
		notifySide          = "Right",
		hideName            = false,
		showIsland          = true,              -- Show minimized "Fluffy · Idle" top island pill when UI is hidden
		disableVersionCheck = isVersionCheckDisabled(),
		glideSpeed          = 24,
	},

	chat = {
		enabled           = false,             -- Show draggable floating Universal Chat Logger overlay
		captureAlways     = true,              -- Keep recording chat in background even while HUD is hidden
		showSystem        = false,             -- Include RBXSystem / NPC system messages
		showDistance      = true,              -- Show sender distance in studs when character is streamed
		showTimestamps    = true,              -- Show [HH:MM:SS] timestamp prefix
		unlockNativeChat  = false,             -- Optionally re-enable Roblox built-in ChatWindowConfiguration
		consoleMirror     = false,             -- Mirror captured messages to executor console
		maxEntries        = 250,               -- Ring-buffer cap
	},

	perf = {
		lowPower          = false,             -- Master Multi-Account Low-Power saver
		disable3d         = true,              -- RunService:Set3dRenderingEnabled(false) when active (~85% less GPU)
		disable3dBgOnly   = true,              -- Only disable 3D when window is unfocused (instant resume on click)
		fpsCapEnabled     = true,              -- Auto-apply setfpscap() when available
		fpsFocused        = 60,                -- FPS cap while looking at this Roblox window
		fpsBackground     = 20,                -- Safe background FPS (>= 15 so Auto Fish BindToRenderStep & NavGlide stay smooth)
		potatoGraphics    = false,             -- Reversible low-VRAM graphics strip (shadows, post-FX, particles, water waves)
		blackOverlay      = false,             -- Sleek dark live AFK stats screen while 3D rendering is off
		autoMinimizeUi    = false,             -- Auto-minimize Fluffy UI to compact pill after boot / autoload
	},

	blatant = {
		attachEnabled     = false,             -- Master 1:1 PvP back-latch toggle (session-only, never autoloaded ON)
		targetMode        = "Nearest Player",  -- "Nearest Player" | "Locked Target" | "Lowest HP" | "Selected Player"
		selectedPlayer    = "",
		stickyTarget      = true,              -- Keep locked onto active PvP target until dead, SafeZone, or >1.35x range
		backOffset        = 8.0,               -- Distance behind target LookVector (studs, 6.0..8.0)
		maxRange          = 55,                -- Maximum target acquisition & chase distance (studs)
		burstSpeed        = 24,                -- Roll / AirDash / Knockback catch-up burst speed (st/s, default within legal sprint cap; runtime-capped to getStealthSpeedCap; ServerMove-aware)
		rollKnockSnap     = true,              -- Zero-latency CombatEvent Dodge/PhantomStep/Shove micro-snap + burst chase
		ignoreFriends     = true,              -- Skip Roblox friends & Party members (unless active 1v1 DuelWith)
		skipSafeZone      = true,              -- Auto-release targets inside SafeArea / TownWall (unless active DuelWith)
		autoAttack        = true,              -- Auto PvP M1 combo chain with server-validated "Attack" + "Claim"
		autoHeavy         = false,             -- Weave Heavy finisher on final combo hit when off cooldown
		autoSkills        = false,             -- Optional hotbar weapon skill weaving with melee "Claim"
		syncAutoParry     = true,              -- Automatically enable Auto Parry when Blatant Player Attach turns ON
	},

	playerLock = {
		enabled           = false,             -- Dedicated Player Target Lock (session-only, works on players unlike native NPC-only LockOn)
		targetMode        = "Nearest to Crosshair", -- "Nearest to Crosshair" | "Nearest Player" | "Lowest HP" | "Selected Player"
		selectedPlayer    = "",
		lockCamera        = true,              -- Frame camera behind local player aimed at locked target
		faceTarget        = true,              -- Rotate local HRP horizontally toward locked player (skipped while Blatant Attach is active)
		showMarker        = true,              -- Rotating red diamond marker matching native LockOnMarker
		stickyTarget      = true,              -- Keep locked until dead, left, out of range, or manually unlocked
		ignoreFriends     = true,              -- Skip Roblox friends & Party members (unless active 1v1 DuelWith)
		skipSafeZone      = false,             -- Optional SafeZone filter (off by default so any player in range can be locked)
		maxRange          = 120,               -- Maximum lock range (studs, 20..250)
		smoothness        = 12,                -- Camera lerp smoothness (4..30, matches native LockOn dt * 12)
		lockHeightOffset  = 1.2,               -- Vertical aim offset on target torso/HRP (studs)
	},

	advEsp = {
		enabled           = false,             -- Dedicated Blatant Advanced Player ESP (independent from regular Visuals ESP)
		showCol           = true,              -- Show live replicated Gold / Col
		showWeapon        = true,              -- Show equipped + Hotbar + sniffed Bag weapon & [Z/S/A/B] tier
		showCardinal      = true,              -- Show Cardinal Heart (LifeCrystal) & low-Lives badge
		showDevice        = false,             -- Optional Mobile / Console platform badge
		showChams         = false,             -- Subtle 3D highlight off by default for pure clean tactical ESP
		showBoxes         = false,             -- Keep 2D box off by default for clean frameless look
		bagSniffer        = true,              -- Passive 80-stud Workspace.WorldMenus open-inventory sniffer
		filterMode        = "All Players",     -- "All Players" | "Rich / A+ Tier Only" | "Z/S Tier & Cardinal Only"
		richCol           = 10000,             -- Gold highlight threshold
		maxDist           = 1200,              -- Independent Advanced ESP range (studs)
	},
}
ClientCtx.S = S

-- Free Edition Floor 2 & Floor 3 restriction: Floor 1 stays 100% untouched; Floor 2 & 3 allow Auto Mob Farm only.
do
	local isFree = (ClientCtx.Edition == "Free")
	local isFloor2Or3 = (game.PlaceId == 79696697291467) or (game.PlaceId == 95274786237968)
	ClientCtx.IsFreeEdition = isFree
	ClientCtx.IsFreeFloorLocked = isFree and isFloor2Or3
	ClientCtx.FreeFloorMsg = "Floor 2 and 3 are premium exclusive"
	if ClientCtx.IsFreeFloorLocked then
		if S.blatant then S.blatant.attachEnabled = false; S.blatant.autoAttack = false; S.blatant.autoHeavy = false; S.blatant.autoSkills = false end
		if S.playerLock then S.playerLock.enabled = false end
		if S.advEsp then S.advEsp.enabled = false; S.advEsp.bagSniffer = false end
		if S.level then S.level.enabled = false; S.level.autoRestock = false; S.level.autoSellForRestock = false; S.level.includeBosses = false end
		if S.boss then S.boss.enabled = false end
		if S.quest then S.quest.enabled = false end
		if S.parry then S.parry.enabled = false; S.parry.showHitboxes = false; S.parry.logHud = false; S.parry.verboseLog = false end
		if S.gather then S.gather.enabled = false; S.gather.autoBuyTool = false; S.gather.autoBazaarSell = false end
		if S.chop then S.chop.enabled = false; S.chop.autoBuyTool = false; S.chop.autoBazaarSell = false end
		if S.fish then S.fish.enabled = false; S.fish.underground = false; S.fish.autoBuyRod = false; S.fish.autoCookFish = false; S.fish.autoEatLuckFood = false; S.fish.autoFreshBait = false; S.fish.webhookEnabled = false; S.fish.proxHop = false end
		if S.tame then S.tame.enabled = false; S.tame.autoPatrol = false; S.tame.autoApproach = false; S.tame.autoFeed = false; S.tame.autoMountTame = false end
		if S.player then S.player.autoSprint = false; S.player.noclip = false; S.player.autoPotion = false end
		if S.guard then S.guard.staffGuard = false; S.guard.playerProximity = false; S.guard.webhookEnabled = false end
		if S.esp then S.esp.enabled = false; S.esp.ores = false; S.esp.trees = false; S.esp.radar = false end
		if S.chat then S.chat.enabled = false; S.chat.consoleMirror = false; S.chat.unlockNativeChat = false end
		if S.perf then S.perf.lowPower = false; S.perf.potatoGraphics = false; S.perf.blackOverlay = false; S.perf.autoMinimizeUi = false end
	end
end

-- Shared Ore Vein & Bazaar Item Definitions (single source of truth for Gathering, ESP, Radar & UI)
ClientCtx.ORE_KEYS_ORDER = {
	"Red Iron Ore",
	"Iron Ore",
	"Silver Ore",
	"Thunderstone",
	"Crystal Vein",
	"Mist Crystal",
	"Coal Seam",
	"Stone (6% Iron)",
}

ClientCtx.ORE_SPECS = {
	RedIronVein      = { key = "Red Iron Ore",    label = "Red Iron Ore",   itemId = "RedIronOre",            reqProf = 45, tier = 4, gain = 6.0, hits = 5, color = Color3.fromRGB(255, 86, 48) },
	IronVein         = { key = "Iron Ore",        label = "Iron Ore",       itemId = "IronOre",               reqProf = 0,  tier = 3, gain = 3.0, hits = 4, color = Color3.fromRGB(96, 210, 255) },
	SilverVein       = { key = "Silver Ore",      label = "Silver Ore",     itemId = "SilverOre",             reqProf = 90, tier = 6, gain = 7.0, hits = 6, color = Color3.fromRGB(244, 244, 252) },
	ThunderstoneVein = { key = "Thunderstone",    label = "Thunderstone",   itemId = "Thunderstone",          reqProf = 70, tier = 5, gain = 6.5, hits = 6, color = Color3.fromRGB(129, 140, 248) },
	MistCrystalVein  = { key = "Mist Crystal",    label = "Mist Crystal",   itemId = "LesserCrystalFragment", reqProf = 90, tier = 5, gain = 7.0, hits = 6, color = Color3.fromRGB(192, 132, 252) },
	CrystalVein      = { key = "Crystal Vein",    label = "Crystal Vein",   itemId = "LesserCrystalFragment", reqProf = 15, tier = 3, gain = 3.5, hits = 5, color = Color3.fromRGB(56, 189, 248) },
	CoalVein         = { key = "Coal Seam",       label = "Coal Seam",      itemId = "Coal",                  reqProf = 0,  tier = 2, gain = 2.0, hits = 3, color = Color3.fromRGB(161, 161, 170) },
	Stone            = { key = "Stone (6% Iron)", label = "Stone (Iron 6%)",itemId = "Stone",                 reqProf = 0,  tier = 1, gain = 1.0, hits = 3, color = Color3.fromRGB(168, 162, 158) },
}

ClientCtx.BAZAAR_ORE_KEYS = {
	"RedIronOre",
	"IronOre",
	"SilverOre",
	"Coal",
	"Stone",
	"Thunderstone",
	"LesserCrystalFragment",
	"IronIngot",
	"SteelIngot",
	"RedsteelIngot",
	"SilverIngot",
	"StormsteelIngot",
}

ClientCtx.BAZAAR_ORE_WHITELIST = {}
for _, k in ipairs(ClientCtx.BAZAAR_ORE_KEYS) do
	ClientCtx.BAZAAR_ORE_WHITELIST[k] = true
end

ClientCtx.WOOD_KEYS_ORDER = {
	"Ancient Branch",
	"Elder Sapling",
	"Elder Stump",
	"Acacia",
	"Birch",
	"Oak",
	"Pine",
}

ClientCtx.WOOD_SPECS = {
	AncientBranch = { key = "Ancient Branch", label = "Ancient Branch", itemId = "AncientBark", reqProf = 100, tier = 7, gain = 6.5, hits = 6, color = Color3.fromRGB(214, 192, 128) },
	ElderSapling  = { key = "Elder Sapling",  label = "Elder Sapling",  itemId = "ElderBark",   reqProf = 85,  tier = 6, gain = 7.0, hits = 6, color = Color3.fromRGB(168, 152, 124) },
	ElderStump    = { key = "Elder Stump",    label = "Elder Stump",    itemId = "ElderBark",   reqProf = 85,  tier = 5, gain = 5.5, hits = 5, color = Color3.fromRGB(140, 126, 102) },
	Acacia        = { key = "Acacia",         label = "Acacia",         itemId = "AcaciaLog",   reqProf = 45,  tier = 4, gain = 4.0, hits = 5, color = Color3.fromRGB(217, 130, 88) },
	Birch         = { key = "Birch",          label = "Birch",          itemId = "BirchLog",    reqProf = 35,  tier = 3, gain = 4.0, hits = 5, color = Color3.fromRGB(232, 226, 210) },
	Oak           = { key = "Oak",            label = "Oak",            itemId = "OakLog",      reqProf = 20,  tier = 2, gain = 3.0, hits = 5, color = Color3.fromRGB(176, 128, 82) },
	Pine          = { key = "Pine",           label = "Pine",           itemId = "PineLog",     reqProf = 0,   tier = 1, gain = 2.0, hits = 4, color = Color3.fromRGB(196, 150, 96) },
}

ClientCtx.BAZAAR_WOOD_KEYS = {
	"AncientBark",
	"ElderBark",
	"AcaciaLog",
	"BirchLog",
	"OakLog",
	"PineLog",
}

ClientCtx.BAZAAR_WOOD_WHITELIST = {}
for _, k in ipairs(ClientCtx.BAZAAR_WOOD_KEYS) do
	ClientCtx.BAZAAR_WOOD_WHITELIST[k] = true
end

ClientCtx.MarketPrices = {
	items     = {}, -- [itemId] = { lowest = n, offers = c, total = n }
	version   = 0,
	updatedAt = 0,
}

ClientCtx.BazaarState = {
	status         = "Syncing",
	activeListings = 0,
	maxListings    = 10,
	lastTripCol    = 0,
	totalListedCol = 0,
	lastTripAt     = 0,
}

-- ============================================================================
-- THEME HELPERS & NOTIFY (BEVERLYLIB SCHEME + THEMEMANAGER)
-- ============================================================================
local function getSchemeColor(key, fallback)
	if Library and type(Library.GetSchemeColor) == "function" then
		local ok, col = pcall(Library.GetSchemeColor, Library, key)
		if ok and typeof(col) == "Color3" then
			return col
		end
	end
	if Library and type(Library.Scheme) == "table" and typeof(Library.Scheme[key]) == "Color3" then
		return Library.Scheme[key]
	end
	return fallback
end
ClientCtx.getSchemeColor = getSchemeColor

local function applyTheme(themeName)
	local name = type(themeName) == "string" and themeName ~= "" and themeName or "Default"
	S.ui.theme = name
	if ThemeManager and type(ThemeManager.ApplyTheme) == "function" then
		pcall(ThemeManager.ApplyTheme, ThemeManager, name)
	elseif Library and type(Library.UpdateColorsUsingRegistry) == "function" then
		pcall(Library.UpdateColorsUsingRegistry, Library)
	end
end
ClientCtx.applyTheme = applyTheme

local function notify(title, text, dur, opts)
	if not isAliveEpoch() then return end
	pcall(function()
		local payload = {
			Title = tostring(title or "Fluffy"),
			Description = tostring(text or ""),
			Time = tonumber(dur) or 3,
		}
		if type(opts) == "table" then
			if opts.Icon ~= nil then payload.Icon = opts.Icon end
			if opts.IconColor ~= nil then payload.IconColor = opts.IconColor end
			if opts.Closable ~= nil then payload.Closable = opts.Closable end
		end
		Library:Notify(payload)
	end)
end
ClientCtx.notify = notify

-- ============================================================================
-- LINK START [BETA] GAME MODULE & REMOTE RESOLVERS
-- ============================================================================
local LS = {
	cache = {},
	remotes = nil,
}
ClientCtx.LS = LS

local function safeRequire(key, inst)
	if LS.cache[key] ~= nil then
		return LS.cache[key] or nil
	end
	if not inst or not inst:IsA("ModuleScript") then return nil end
	local ok, mod = pcall(require, inst)
	if ok and mod ~= nil then
		LS.cache[key] = mod
		return mod
	end
	LS.cache[key] = false
	return nil
end

function LS.shared(name)
	if LS.cache["S:" .. name] ~= nil then
		return LS.cache["S:" .. name] or nil
	end
	local sh = ReplicatedStorage:FindFirstChild("Shared")
	local mod = sh and sh:FindFirstChild(name)
	return safeRequire("S:" .. name, mod)
end

function LS.ps(name)
	if LS.cache["P:" .. name] ~= nil then
		return LS.cache["P:" .. name] or nil
	end
	local ps = LocalPlayer:FindFirstChild("PlayerScripts")
	local mod = ps and ps:FindFirstChild(name)
	return safeRequire("P:" .. name, mod)
end

function LS.ccMod(name)
	if LS.cache["CC:" .. name] ~= nil then
		return LS.cache["CC:" .. name] or nil
	end
	local ps = LocalPlayer:FindFirstChild("PlayerScripts")
	local cc = ps and ps:FindFirstChild("CombatClient")
	local mod = cc and cc:FindFirstChild(name)
	return safeRequire("CC:" .. name, mod)
end

function LS.getRemotes()
	if LS.remotes and LS.remotes._root and LS.remotes._root.Parent then
		return LS.remotes
	end
	local rf = ReplicatedStorage:FindFirstChild("Remotes")
	if not rf then return nil end
	local t = { _root = rf }
	for _, ch in ipairs(rf:GetChildren()) do
		t[ch.Name] = ch
	end
	LS.remotes = t
	return t
end

-- Client-side legit combat visuals (PoseAnimator / SwordFX / Feedback / DodgeFX / SkillFX)
function LS.playParryAnim(char, isStunnedParry, parryWindow)
	if not char or not char.Parent then return end
	local hrp = char:FindFirstChild("HumanoidRootPart") or char.PrimaryPart
	local pa = LS.shared("PoseAnimator")
	local fb = LS.ccMod("Feedback")
	local pw = tonumber(parryWindow) or 0.20
	if fb and type(fb.parryPress) == "function" then
		pcall(fb.parryPress, hrp and hrp.Position or nil)
	end
	if pa then
		if isStunnedParry and type(pa.play) == "function" then
			pcall(pa.play, char, "Parry", 0.03, 0.03, math.max(pw - 0.06, 0.01))
		elseif type(pa.block) == "function" then
			pcall(pa.block, char, pw)
		end
	end
end

function LS.playUnblockAnim(char)
	if not char or not char.Parent then return end
	local pa = LS.shared("PoseAnimator")
	if pa and type(pa.unblock) == "function" then
		pcall(pa.unblock, char, 0.12)
	end
end

function LS.playFeintAnim(char, recoverySec)
	if not char or not char.Parent then return end
	local pa = LS.shared("PoseAnimator")
	local fb = LS.ccMod("Feedback")
	local sfx = LS.shared("SwordFX")
	if sfx and type(sfx.reset) == "function" then
		pcall(sfx.reset, char)
	end
	if pa and type(pa.relax) == "function" then
		pcall(pa.relax, char, tonumber(recoverySec) or 0.20)
	end
	if fb then
		if type(fb.ghost) == "function" then pcall(fb.ghost, char) end
		if type(fb.sound) == "function" then pcall(fb.sound, "Feint") end
	end
end

local activeRollCancel = nil
regCleanup(function()
	if type(activeRollCancel) == "function" then
		pcall(activeRollCancel)
		activeRollCancel = nil
	end
end)

local function resolveFlatDodgeDir(hrp, dir)
	if typeof(dir) == "Vector3" then
		local f = Vector3.new(dir.X, 0, dir.Z)
		if f.Magnitude > 0.01 then
			return f.Unit
		end
	end
	if hrp then
		local lv = -hrp.CFrame.LookVector
		local f = Vector3.new(lv.X, 0, lv.Z)
		if f.Magnitude > 0.01 then
			return f.Unit
		end
	end
	return Vector3.new(0, 0, -1)
end

-- Invoke CombatClient's own bound DodgeFX.dodge(dir) when available: executes authentic tryDodge
-- (PoseAnimator.playDodge + plane LinearVelocity dash + DodgeFX.play + sound + CombatRequest("Dodge", dir)).
function LS.tryNativeDodge(char, dir)
	if not char or not char.Parent then return false end
	local hrp = char:FindFirstChild("HumanoidRootPart") or char.PrimaryPart
	if not hrp then return false end
	local dfx = LS.shared("DodgeFX")
	if not dfx then
		local mods = LS.ccMod("Modules")
		dfx = mods and mods.DodgeFX
	end
	if type(dfx) ~= "table" or type(dfx.dodge) ~= "function" then
		return false
	end
	local flatDir = resolveFlatDodgeDir(hrp, dir)
	local hadLv = {}
	for _, ch in ipairs(hrp:GetChildren()) do
		if ch:IsA("LinearVelocity") then
			hadLv[ch] = true
		end
	end
	local ok = pcall(dfx.dodge, flatDir)
	if not ok then return false end
	for _, ch in ipairs(hrp:GetChildren()) do
		if ch:IsA("LinearVelocity") and not hadLv[ch] then
			return true
		end
	end
	return false
end

function LS.playDodgeAnim(char, dir, duration)
	if not char or not char.Parent then return end
	local hrp = char:FindFirstChild("HumanoidRootPart") or char.PrimaryPart
	if not hrp then return end
	local hum = char:FindFirstChildOfClass("Humanoid")
	local pa = LS.shared("PoseAnimator")
	local cc = LS.shared("CombatConfig")
	local ss = LS.shared("StatSkills")
	local mods = LS.ccMod("Modules")
	local dfx = (mods and type(mods.DodgeFX) == "table" and mods.DodgeFX) or LS.shared("DodgeFX")
	local fb = LS.ccMod("Feedback")
	local dodgeCfg = (type(cc) == "table" and type(cc.Dodge) == "table") and cc.Dodge or nil
	local dur = tonumber(duration) or (dodgeCfg and tonumber(dodgeCfg.duration)) or 0.25
	local flatDir = resolveFlatDodgeDir(hrp, dir)

	if pa and type(pa.playDodge) == "function" then
		pcall(pa.playDodge, char, flatDir, dur)
	end
	if dfx and type(dfx.play) == "function" then
		pcall(dfx.play, char, flatDir, dur)
	end
	if fb and type(fb.sound) == "function" then
		pcall(fb.sound, "Dodge", hrp.Position)
	end

	if hrp.Anchored or (hum and hum.Health <= 0) then return end
	if type(activeRollCancel) == "function" then
		pcall(activeRollCancel)
		activeRollCancel = nil
	end

	local baseSpeed = (dodgeCfg and tonumber(dodgeCfg.speed)) or 57.6
	local dScale = 1
	if ss and type(ss.dodgeScale) == "function" then
		local okS, val = pcall(ss.dodgeScale, LocalPlayer, "DodgeDistance")
		if okS and type(val) == "number" and val > 0 then dScale = val end
	end
	local lScale = 1
	local leapUntil = LocalPlayer:GetAttribute("LeapClearUntil")
	local leapScaleAttr = LocalPlayer:GetAttribute("LeapClearScale")
	if type(leapUntil) == "number" and type(leapScaleAttr) == "number" and Workspace:GetServerTimeNow() <= leapUntil then
		lScale = math.clamp(leapScaleAttr, 1, 2)
	end
	local rollSpeed = baseSpeed * dScale * lScale

	local att = Instance.new("Attachment")
	att.Parent = hrp
	local lv = Instance.new("LinearVelocity")
	lv.Attachment0 = att
	lv.MaxForce = math.huge
	lv.RelativeTo = Enum.ActuatorRelativeTo.World
	lv.VelocityConstraintMode = Enum.VelocityConstraintMode.Plane
	lv.PrimaryTangentAxis = Vector3.new(1, 0, 0)
	lv.SecondaryTangentAxis = Vector3.new(0, 0, 1)
	lv.PlaneVelocity = Vector2.new(flatDir.X * rollSpeed, flatDir.Z * rollSpeed)
	lv.Parent = hrp

	if hum then
		pcall(hum.SetStateEnabled, hum, Enum.HumanoidStateType.Jumping, false)
		task.delay(dur, function()
			if hum and hum.Parent then
				pcall(hum.SetStateEnabled, hum, Enum.HumanoidStateType.Jumping, true)
			end
		end)
	end

	local rp = RaycastParams.new()
	rp.FilterType = Enum.RaycastFilterType.Exclude
	rp.FilterDescendantsInstances = { char }
	rp.RespectCanCollide = false

	local jumpVel = 0
	if hum then
		jumpVel = hum.UseJumpPower and hum.JumpPower or math.sqrt(2 * Workspace.Gravity * hum.JumpHeight)
	end
	local riseCap = math.max(rollSpeed, jumpVel) + 10
	local startY = hrp.Position.Y
	local initUpY = math.max(hrp.AssemblyLinearVelocity.Y, 0)
	local ballisticExtra = (initUpY * initUpY) / (2 * math.max(Workspace.Gravity, 1))
	local prevPos = hrp.Position
	local startAt = os.clock()
	local boatDeck = mods and mods.BoatDeck
	local stopped = false
	local hbConn

	local function finishRoll()
		if stopped then return end
		stopped = true
		if hbConn then
			hbConn:Disconnect()
			hbConn = nil
		end
		pcall(function() lv:Destroy() end)
		pcall(function() att:Destroy() end)
		if activeRollCancel == finishRoll then
			activeRollCancel = nil
		end
		if hrp and hrp.Parent and not hrp.Anchored then
			local settleEnd = os.clock() + 0.35
			local settleConn
			settleConn = regConn(RunService.Heartbeat:Connect(function()
				if not isAliveEpoch() or os.clock() > settleEnd or not hrp.Parent or hrp.Anchored then
					if settleConn then settleConn:Disconnect(); settleConn = nil end
					return
				end
				local av = hrp.AssemblyLinearVelocity
				if av.Y > riseCap then
					hrp.AssemblyLinearVelocity = Vector3.new(av.X, 0, av.Z)
				end
			end))
		end
	end
	activeRollCancel = finishRoll

	hbConn = regConn(RunService.Heartbeat:Connect(function(dt)
		if not isAliveEpoch() then
			finishRoll()
			return
		end
		local elapsed = os.clock() - startAt
		local done = stopped or (elapsed >= dur) or (not hrp.Parent) or hrp.Anchored or (hum ~= nil and hum.Health <= 0)
		if not done and (hrp.Position - prevPos).Magnitude > math.max(rollSpeed * dt * 3, 20) then
			done = true
			hrp.AssemblyLinearVelocity = Vector3.zero
		end
		prevPos = hrp.Position

		local deckVel = Vector3.zero
		if boatDeck and type(boatDeck.deckVelocity) == "function" then
			local okD, dv = pcall(boatDeck.deckVelocity, hrp.Position)
			if okD and typeof(dv) == "Vector3" then deckVel = dv end
		end
		if not done and deckVel.Magnitude > 0.01 then
			lv.PlaneVelocity = Vector2.new(flatDir.X * rollSpeed + deckVel.X, flatDir.Z * rollSpeed + deckVel.Z)
		end

		if not done and hrp.Parent then
			local av = hrp.AssemblyLinearVelocity
			local maxY = startY + ballisticExtra + 2.5 + rollSpeed * elapsed
			if av.Y > riseCap or hrp.Position.Y > maxY then
				done = true
				hrp.AssemblyLinearVelocity = Vector3.new(av.X, math.min(av.Y, 0), av.Z)
			end
		end

		if not done then
			local hit = Workspace:Spherecast(hrp.Position, 1.2, flatDir * 2.5, rp)
			local inst = hit and hit.Instance
			local clientMobs = Workspace:FindFirstChild("ClientMobs")
			local hitObstacle = inst and (
				inst.CanCollide
				or (inst.Parent and inst.Parent:FindFirstChildOfClass("Humanoid") ~= nil)
				or (clientMobs ~= nil and inst:IsDescendantOf(clientMobs))
			)
			if hitObstacle then
				done = true
				hrp.AssemblyLinearVelocity = Vector3.new(deckVel.X, hrp.AssemblyLinearVelocity.Y, deckVel.Z)
			end
		end

		if done then
			finishRoll()
		end
	end))
end

function LS.playAttackAnim(char, moveTag, comboIdx)
	if not char or not char.Parent then return end
	local pa = LS.shared("PoseAnimator")
	local cc = LS.shared("CombatConfig")
	if not pa or type(pa.playAction) ~= "function" or not cc then return end

	local wType = LocalPlayer:GetAttribute("WeaponType") or "OneHandedSword"
	local wId = LocalPlayer:GetAttribute("WeaponId")
	local moveData = nil

	if moveTag == "Heavy" or (type(moveTag) == "string" and not moveTag:match("^Combo%d+$")) then
		if type(cc.movesFor) == "function" then
			local hs = LS.shared("HolySword")
			local holy = hs and type(hs.active) == "function" and select(2, pcall(hs.active, LocalPlayer)) == true
			local shield = type(cc.shieldOf) == "function" and select(2, pcall(cc.shieldOf, LocalPlayer)) or nil
			local okM, mvTbl = pcall(cc.movesFor, wType, wId, holy, shield)
			if okM and type(mvTbl) == "table" then
				moveData = mvTbl[moveTag]
			end
		end
	else
		local idx = tonumber(comboIdx) or tonumber(type(moveTag) == "string" and moveTag:match("^Combo(%d+)$")) or 1
		if type(cc.comboFor) == "function" then
			local haste = type(cc.hasteOf) == "function" and select(2, pcall(cc.hasteOf, LocalPlayer)) or nil
			local shield = type(cc.shieldOf) == "function" and select(2, pcall(cc.shieldOf, LocalPlayer)) or nil
			local okC, cTbl = pcall(cc.comboFor, wType, wId, haste, shield)
			if okC and type(cTbl) == "table" and #cTbl > 0 then
				moveData = cTbl[((idx - 1) % #cTbl) + 1]
			end
		end
		if not moveData and type(cc.Combos) == "table" and type(cc.Combos[wType]) == "table" then
			local cTbl = cc.Combos[wType]
			moveData = cTbl[((idx - 1) % math.max(#cTbl, 1)) + 1]
		end
	end
	if type(moveData) ~= "table" then return end

	pcall(pa.playAction, char, moveData)

	local wu = tonumber(moveData.windup) or 0.18
	local mot = tonumber(moveData.motion) or 0.14
	local trailColor = cc.BasicTrailColor or Color3.new(1, 1, 1)
	local sfx = LS.shared("SwordFX")
	local fb = LS.ccMod("Feedback")
	task.delay(wu, function()
		if not isAliveEpoch() or not char or not char.Parent then return end
		if sfx and type(sfx.setTrail) == "function" then
			pcall(sfx.setTrail, char, trailColor, false, mot, false)
		end
		local hrp = char:FindFirstChild("HumanoidRootPart") or char.PrimaryPart
		if hrp and fb and type(fb.sound) == "function" then
			local swingName = "Swing"
			if type(cc.weaponSoundsFor) == "function" and type(fb.weaponTypeOf) == "function" then
				local okW, wt = pcall(fb.weaponTypeOf, char)
				local okS, ws = okW and pcall(cc.weaponSoundsFor, wt)
				if okS and type(ws) == "table" and type(ws.swing) == "string" then
					swingName = ws.swing
				end
			end
			pcall(fb.sound, swingName, hrp.Position)
		end
	end)
end

function LS.playSkillWindupAnim(char, sk)
	if not char or not char.Parent or type(sk) ~= "table" then return end
	local pa = LS.shared("PoseAnimator")
	local sfx = LS.shared("SwordFX")
	local cc = LS.shared("CombatConfig")
	local hs = LS.shared("HolySword")
	local fb = LS.ccMod("Feedback")
	local wu = tonumber(sk.windup) or 0.45
	local col = (hs and type(hs.active) == "function" and select(2, pcall(hs.active, char)) == true and hs.SkillColor)
		or sk.color
		or (cc and cc.BasicTrailColor)
		or Color3.new(1, 1, 1)

	if pa and type(pa.windup) == "function" then
		pcall(pa.windup, char, sk)
	end
	if sfx then
		if type(sfx.setGlow) == "function" then pcall(sfx.setGlow, char, col, wu) end
		if type(sfx.charge) == "function" then pcall(sfx.charge, char, col, wu) end
	end
	local hrp = char:FindFirstChild("HumanoidRootPart") or char.PrimaryPart
	if hrp and fb and type(fb.sound) == "function" then
		pcall(fb.sound, "SkillCharge", hrp)
	end
end

function LS.playSkillReleaseAnim(char, sk)
	if not char or not char.Parent or type(sk) ~= "table" then return end
	local pa = LS.shared("PoseAnimator")
	local sfx = LS.shared("SwordFX")
	local cc = LS.shared("CombatConfig")
	local hs = LS.shared("HolySword")
	local fb = LS.ccMod("Feedback")
	local mods = LS.ccMod("Modules")

	local skMotion = table.clone(sk)
	skMotion.windup = 0
	local mot = tonumber(sk.motion) or 0.35
	local col = (hs and type(hs.active) == "function" and select(2, pcall(hs.active, char)) == true and hs.SkillColor)
		or sk.color
		or (cc and cc.BasicTrailColor)
		or Color3.new(1, 1, 1)

	if pa and type(pa.playAction) == "function" then
		pcall(pa.playAction, char, skMotion)
	end
	if sfx and type(sfx.setTrail) == "function" then
		local draws = false
		if mods and type(mods.SkillFX) == "table" and type(mods.SkillFX.drawsTrail) == "function" and type(sk.id) == "string" then
			local okD, d = pcall(mods.SkillFX.drawsTrail, char, sk.id)
			if okD then draws = d == true end
		end
		pcall(sfx.setTrail, char, col, true, mot, draws)
	end
	local hrp = char:FindFirstChild("HumanoidRootPart") or char.PrimaryPart
	if hrp and fb and type(fb.sound) == "function" then
		pcall(fb.sound, "SkillSwing", hrp.Position)
	end
	if mods and type(mods.SkillFX) == "table" and type(mods.SkillFX.release) == "function" then
		pcall(mods.SkillFX.release, char, skMotion, function()
			return isAliveEpoch() and char ~= nil and char.Parent ~= nil
		end)
	end
end

-- ============================================================================
-- CHARACTER, MOB & ENTITY HELPERS
-- ============================================================================
local function getChar()
	return LocalPlayer.Character
end
local function getHRP(char)
	char = char or getChar()
	if not char then return nil end
	return char:FindFirstChild("HumanoidRootPart") or char.PrimaryPart
end
local function getHum(char)
	char = char or getChar()
	if not char then return nil end
	return char:FindFirstChildOfClass("Humanoid")
end
local function isLocalAlive()
	local ch = getChar()
	local hrp = getHRP(ch)
	local hum = getHum(ch)
	if not (ch ~= nil and hrp ~= nil and hum ~= nil and hum.Health > 0 and ch:GetAttribute("Dead") ~= true) then
		return false
	end
	if LocalPlayer:GetAttribute("IntroPlaying") == true then return false end
	-- Never treat the (-6000, 3, 6000) Main Menu lobby box as an active Floor world
	if (hrp.Position - Vector3.new(-6000, 3, 6000)).Magnitude < 200 then
		return false
	end
	return true
end

-- Live Roblox verified: Stats.Network.ServerStatsItem["Data Ping"] throws on live clients;
-- LocalPlayer:GetNetworkPing() and Stats.PerformanceStats.Ping both report one-way latency (~0.5 * RTT).
local _lastOneWayPing = 0.04
local function getOneWayPingSec()
	local ok, np = pcall(function() return LocalPlayer:GetNetworkPing() end)
	if ok and type(np) == "number" and np > 0.002 and np < 2 then
		_lastOneWayPing = np
		return np
	end
	local okP, pf = pcall(function()
		local ps = Stats:FindFirstChild("PerformanceStats")
		local item = ps and ps:FindFirstChild("Ping")
		return item and (item:GetValue() / 1000) or nil
	end)
	if okP and type(pf) == "number" and pf > 0.002 and pf < 2 then
		_lastOneWayPing = pf
		return pf
	end
	return _lastOneWayPing
end

local function sampleRawRttSec()
	local oneWay = getOneWayPingSec()
	local rtt = oneWay * 2
	-- If a Roblox build exposes Stats.Network.ServerStatsItem["Data Ping"] as true RTT (> 1.45x oneWay), prefer it directly without doubling
	local okDP, dp = pcall(function()
		local net = Stats:FindFirstChild("Network")
		local ssi = net and net:FindFirstChild("ServerStatsItem")
		local item = ssi and ssi:FindFirstChild("Data Ping")
		return item and (item:GetValue() / 1000) or nil
	end)
	if okDP and type(dp) == "number" and dp > (oneWay * 1.45) and dp < 2 then
		rtt = dp
	end
	return rtt
end

local _recentPingPeak, _recentPingAt = 0.08, 0
local function getPingSec()
	local best = sampleRawRttSec()
	local now = os.clock()
	if best >= _recentPingPeak or (now - _recentPingAt) > 2.5 then
		_recentPingPeak = best > 0 and best or 0.08
		_recentPingAt = now
	elseif best > 0 then
		best = math.max(best, _recentPingPeak * 0.85)
	end
	return best > 0 and best or 0.08
end

local _livePingEma = nil
local function getLivePingSec()
	local raw = sampleRawRttSec()
	if not raw or raw <= 0 then
		return _livePingEma or 0.08
	end
	if not _livePingEma then
		_livePingEma = raw
	elseif raw >= _livePingEma then
		-- Fast attack on ping spikes so high-ping jitter never under-leads Block(true)
		_livePingEma = _livePingEma * 0.35 + raw * 0.65
	else
		-- Smooth decay so transient spikes drop cleanly instead of sticking for 4s
		_livePingEma = _livePingEma * 0.85 + raw * 0.15
	end
	return _livePingEma
end

local function getMobCF(handleOrModel)
	if not handleOrModel then return nil end
	-- Prefer real-time CFrameValue.Value over MobState.cframeOf (which reads os.clock() - 0.16 -> 160ms lag on charging bosses)
	if typeof(handleOrModel) == "Instance" and handleOrModel:IsA("CFrameValue") then
		local val = handleOrModel.Value
		if typeof(val) == "CFrame" then return val end
	end
	local ms = LS.ps("MobState")
	if ms then
		if type(ms.handleOf) == "function" then
			local okH, h = pcall(ms.handleOf, handleOrModel)
			if okH and typeof(h) == "Instance" and h:IsA("CFrameValue") then
				local val = h.Value
				if typeof(val) == "CFrame" then return val end
			end
		end
		if type(ms.cframeOf) == "function" then
			local ok, cf = pcall(ms.cframeOf, handleOrModel)
			if ok and typeof(cf) == "CFrame" then return cf end
		end
	end
	if typeof(handleOrModel) == "Instance" then
		if handleOrModel:IsA("Model") then
			local hrp = handleOrModel:FindFirstChild("HumanoidRootPart") or handleOrModel.PrimaryPart
			return hrp and hrp.CFrame or handleOrModel:GetPivot()
		end
		if handleOrModel:IsA("BasePart") then
			return handleOrModel.CFrame
		end
	end
	return nil
end

local function getModelPos(inst)
	local cf = getMobCF(inst)
	return cf and cf.Position or nil
end

local function resolveMobHandle(inst)
	if not inst then return nil end
	if inst:IsA("CFrameValue") then return inst end
	local ms = LS.ps("MobState")
	if ms and type(ms.handleOf) == "function" then
		local ok, h = pcall(ms.handleOf, inst)
		if ok and h then return h end
	end
	return nil
end

local function resolveMobModel(inst)
	if not inst then return nil end
	if inst:IsA("Model") then return inst end
	local ms = LS.ps("MobState")
	if ms and type(ms.modelOf) == "function" then
		local ok, m = pcall(ms.modelOf, inst)
		if ok and m then return m end
	end
	return nil
end

local function getMobHP(mob)
	if not mob then return 0, 0 end
	local h = resolveMobHandle(mob) or mob
	local hp = h:GetAttribute("Health")
	local maxHp = h:GetAttribute("MaxHealth")
	if type(hp) == "number" then
		return hp, type(maxHp) == "number" and maxHp or hp
	end
	local m = resolveMobModel(mob) or mob
	local hum = m and m:IsA("Model") and m:FindFirstChildOfClass("Humanoid")
	if hum then return hum.Health, hum.MaxHealth end
	return 0, 0
end

local function isMobAlive(mob, includeLurking)
	if not mob or not mob.Parent then return false end
	local h = resolveMobHandle(mob) or mob
	if h:GetAttribute("Dead") == true then return false end
	if (not includeLurking) and S.farm.skipLurking and (h:GetAttribute("Lurking") == true or h:GetAttribute("Burrowed") == true) then
		return false
	end
	local forming = h:GetAttribute("FormingUntil")
	if type(forming) == "number" and Workspace:GetServerTimeNow() < forming then
		return false
	end
	local hp = getMobHP(h)
	return type(hp) == "number" and hp > 0
end

local function isBossModel(mob)
	if not mob then return false end
	local h = resolveMobHandle(mob) or mob
	return h:GetAttribute("Boss") == true or h:GetAttribute("Miniboss") == true
end

-- Verified against StarterPlayer.StarterPlayerScripts.CombatClient state.unseen & StatSkills.hiddenFrom (PlaceVersion 4565):
-- 1) CombatService Phantom ('phantom' cmd) spawns an invisible non-player character copy (Torso/UpperTorso & Head Transparency >= 0.99).
-- 2) Under StreamingEnabled, a freshly spawned non-player Phantom clone (not a CFrameValue mob) can arrive in CombatEvent before visible body parts stream in.
-- 3) Admin '/invisible' (Player Invisible=true) & unrevealed Stealth (HiddenUntil via StatSkills.hiddenFrom) must also never be auto-parried/dodged.
local function isPhantomModel(model)
	if typeof(model) ~= "Instance" or not model:IsA("Model") then
		return false
	end
	if model:GetAttribute("DevHideOwner") ~= nil or (CollectionService and type(CollectionService.HasTag) == "function" and CollectionService:HasTag(model, "DevHideCharacter")) then
		return true
	end
	local pl = Players:GetPlayerFromCharacter(model)
	if not pl then
		local po = LS.shared("PlayerOf")
		if po and type(po.character) == "function" then
			local ok, p2 = pcall(po.character, model)
			if ok and p2 ~= nil then
				pl = p2
			end
		end
	end
	if pl ~= nil then
		if pl:GetAttribute("Invisible") == true or pl:GetAttribute("DevHidden") == true then
			return true
		end
		local ss = LS.shared("StatSkills")
		if ss and type(ss.hiddenFrom) == "function" then
			local okH, hidden = pcall(ss.hiddenFrom, LocalPlayer, model)
			if okH and hidden == true then
				return true
			end
		end
		return false
	end
	local torso = model:FindFirstChild("Torso") or model:FindFirstChild("UpperTorso")
	local head = model:FindFirstChild("Head")
	if torso and head and torso:IsA("BasePart") and head:IsA("BasePart") then
		local torsoInvis = (torso.Transparency >= 0.99) or (torso.LocalTransparencyModifier >= 0.99)
		local headInvis  = (head.Transparency  >= 0.99) or (head.LocalTransparencyModifier  >= 0.99)
		if torsoInvis and headInvis then
			return true
		end
		return false
	end
	-- StreamingEnabled frame-0 guard on real Roblox Instances: reject unstreamed non-player, non-CFrameValue-mob Models with 0 visible body parts!
	if type(model) == "userdata" and resolveMobHandle(model) == nil then
		local hasVisibleBody = false
		for _, ch in ipairs(model:GetChildren()) do
			if ch:IsA("BasePart") and ch.Name ~= "HumanoidRootPart" and ch.Transparency < 0.99 and ch.LocalTransparencyModifier < 0.99 then
				hasVisibleBody = true
				break
			end
		end
		if not hasVisibleBody then
			return true
		end
	end
	return false
end

local function getMobDisplayName(mob)
	if not mob then return "Mob" end
	local h = resolveMobHandle(mob) or mob
	local d = h:GetAttribute("DisplayName") or h:GetAttribute("MobId")
	if type(d) == "string" and d ~= "" then return d end
	return mob.Name
end

local function getMobId(mob)
	if not mob then return nil end
	local h = resolveMobHandle(mob) or mob
	local id = h:GetAttribute("MobId")
	return type(id) == "string" and id or nil
end

local function isMobWarded(mob)
	if not mob then return false end
	local h = resolveMobHandle(mob) or mob
	return typeof(h) == "Instance" and h:GetAttribute("Warded") == true
end

local function isInertMob(mob)
	if not mob then return false end
	return getMobId(mob) == "NeriusVineWall"
end

local function getAllMobs(maxDist, includeLurking)
	local out = {}
	local mobsFolder = ReplicatedStorage:FindFirstChild("Mobs")
	if not mobsFolder then return out end
	local hrp = getHRP()
	local origin = hrp and hrp.Position or nil
	for _, h in ipairs(mobsFolder:GetChildren()) do
		if h:IsA("CFrameValue") and isMobAlive(h, includeLurking) then
			if maxDist and origin then
				local pos = getModelPos(h)
				if pos and (pos - origin).Magnitude <= maxDist then
					out[#out + 1] = h
				end
			else
				out[#out + 1] = h
			end
		end
	end
	return out
end

local function getSpawnZoneNames()
	local names = {}
	local seen = {}
	local sz = Workspace:FindFirstChild("SpawnZones")
	if sz then
		for _, p in ipairs(sz:GetChildren()) do
			if p:IsA("BasePart") and not seen[p.Name] then
				seen[p.Name] = true
				table.insert(names, p.Name)
			end
		end
	end
	local curFl = (type(ClientCtx.getCurrentFloor) == "function" and ClientCtx.getCurrentFloor())
		or (tonumber(LocalPlayer:GetAttribute("Floor")) or 1)
	if #names == 0 or curFl == 35 then
		local wm = LS.shared("WorldMaps")
		if type(wm) == "table" and type(wm.list) == "table" then
			for _, m in ipairs(wm.list) do
				if type(m) == "table" and m.floor == curFl and type(m.labels) == "table" then
					for _, lbl in ipairs(m.labels) do
						if type(lbl) == "table" and type(lbl.name) == "string" and lbl.name ~= "" and not seen[lbl.name] then
							seen[lbl.name] = true
							table.insert(names, lbl.name)
						end
					end
				end
			end
		end
	end
	table.sort(names)
	if #names == 0 then
		names = { "F1 Wolf Plains", "F1 Mole Fields", "F1 Forest Stags", "F1 Kobold Ruins", "F1 North Gate" }
	end
	return names
end

local function getSpawnZoneCFrame(zoneName)
	local sz = Workspace:FindFirstChild("SpawnZones")
	local part = sz and sz:FindFirstChild(zoneName)
	if part and part:IsA("BasePart") then
		return part.CFrame
	end
	local curFl = (type(ClientCtx.getCurrentFloor) == "function" and ClientCtx.getCurrentFloor())
		or (tonumber(LocalPlayer:GetAttribute("Floor")) or 1)
	local wm = LS.shared("WorldMaps")
	if type(wm) == "table" and type(wm.list) == "table" and type(zoneName) == "string" then
		local low = zoneName:lower()
		for _, m in ipairs(wm.list) do
			if type(m) == "table" and m.floor == curFl and type(m.labels) == "table" then
				for _, lbl in ipairs(m.labels) do
					if type(lbl) == "table" and type(lbl.name) == "string" and lbl.name:lower() == low then
						return CFrame.new(tonumber(lbl.x) or 0, 4, tonumber(lbl.z) or 0)
					end
				end
			end
		end
	end
	return nil
end

local function parseZoneLevelRange(levelsAttr, fallbackLvl)
	local fb = tonumber(fallbackLvl) or 1
	if type(levelsAttr) == "number" then
		return levelsAttr, levelsAttr
	elseif type(levelsAttr) == "table" then
		local lo = tonumber(levelsAttr[1]) or fb
		local hi = tonumber(levelsAttr[2]) or lo
		if hi < lo then lo, hi = hi, lo end
		return lo, hi
	elseif type(levelsAttr) == "string" then
		local a, b = levelsAttr:match("(%d+)%s*%-%s*(%d+)")
		if a and b then
			local lo, hi = tonumber(a), tonumber(b)
			if hi < lo then lo, hi = hi, lo end
			return lo, hi
		end
		local single = levelsAttr:match("(%d+)")
		if single then
			local n = tonumber(single)
			return n, n
		end
	end
	return fb, fb
end

local function getSpawnZoneForMob(mobIdOrSet, maxLvlOpt, nearPosOpt, skipZoneNamesOpt)
	local sz = Workspace:FindFirstChild("SpawnZones")
	if not sz then return nil, nil, nil, nil end
	local hrp = getHRP()
	local origin = nearPosOpt or (hrp and hrp.Position) or Vector3.zero
	local maxLvl = tonumber(maxLvlOpt)
	local md = maxLvl and LS.shared("MobData") or nil
	local now = os.clock()

	local function matches(zMob)
		if type(zMob) ~= "string" or zMob == "" then return false end
		if type(mobIdOrSet) == "string" then
			return zMob == mobIdOrSet or zMob:lower() == mobIdOrSet:lower()
		elseif type(mobIdOrSet) == "table" then
			if mobIdOrSet[zMob] == true then return true end
			local zl = zMob:lower()
			for k, on in pairs(mobIdOrSet) do
				if on and type(k) == "string" and k:lower() == zl then
					return true
				end
			end
		end
		return false
	end

	local bestCF, bestName, bestMin, bestMax = nil, nil, nil, nil
	local bestTier, bestKey, bestD = 99, math.huge, math.huge

	for _, p in ipairs(sz:GetChildren()) do
		if p:IsA("BasePart") then
			if skipZoneNamesOpt and (tonumber(skipZoneNamesOpt[p.Name]) or 0) > now then
				-- Blacklisted zone (e.g. unreachable cliff)
			else
				local zMob = p:GetAttribute("Mob")
				if mobIdOrSet == nil or matches(zMob) then
					local info = (md and type(zMob) == "string") and md[zMob] or nil
					local fbLvl = (type(info) == "table" and tonumber(info.level)) or 1
					local zMin, zMax = parseZoneLevelRange(p:GetAttribute("Levels"), fbLvl)
					local d = (p.Position - origin).Magnitude
					local yDiff = math.abs(p.Position.Y - origin.Y)
					local effD = d + (yDiff > 25 and (yDiff * 6) or 0)

					local tier, key = 1, 0
					if maxLvl then
						if zMax <= maxLvl then
							tier = 1
							key = 0
						elseif zMin <= maxLvl then
							tier = 2
							key = zMax
						else
							tier = 3
							key = zMin
						end
					end

					local better = false
					if tier < bestTier then
						better = true
					elseif tier == bestTier then
						if key < bestKey then
							better = true
						elseif key == bestKey and effD < bestD then
							better = true
						end
					end
					if better then
						bestTier, bestKey, bestD = tier, key, effD
						bestCF = p.CFrame
						bestName = p.Name
						bestMin, bestMax = zMin, zMax
					end
				end
			end
		end
	end
	return bestCF, bestName, bestMin, bestMax
end

-- ============================================================================
-- GROUND HEIGHT & ANTI-DETECT SMOOTH GLIDE ENGINE
-- ============================================================================
-- IMPORTANT: CombatClient monitors Humanoid.WalkSpeed against state.wsWrote and
-- fires ClientError("[tamper] walkspeed") if modified. Therefore, we NEVER write
-- Humanoid.WalkSpeed. Movement uses LinearVelocity, never the legacy Body* movers TamperWatch reports.
local _noclipOwners = {}
local _physicsOwners = {}
local _moveActive = false
local _moveToken = 0

ClientCtx.MovementStatus = {
	active = false,
	effectiveSpeed = S.travel.glideSpeed,
	speedCap = nil,
	serverCorrections = 0,
	lastCorrectionAt = 0,
	lastCorrectionDist = 0,
	lastClassification = "normal",
	quarantineState = "READY",
}

-- Stealth speed ceiling. Mirrors the game's own CombatClient state.legalTop (dump PlaceVersion 5152):
--   max(MoveSpeed.course(walkSpeed, true), MoveSpeed.top(walkSpeed, GearSpeed+MemTravelSpeed+ReboundSpeed, Race, Windrunner/RushPreview))
-- walkSpeed = WalkSpeedOverride (if > 0) or StarterPlayer.CharacterWalkSpeed. Falls back to walkSpeed * 1.6 when
-- a shared module is missing. getStealthSpeedCap keeps a 0.4 st/s margin below that ceiling.
local _legalSprintCapCache = { at = 0, cap = nil }
local function getLegalSprintCap()
	local now = os.clock()
	if _legalSprintCapCache.cap and (now - _legalSprintCapCache.at) < 1.0 then
		return _legalSprintCapCache.cap
	end
	local ws = tonumber((game:GetService("StarterPlayer") or {}).CharacterWalkSpeed) or 16
	local ov = tonumber(LocalPlayer:GetAttribute("WalkSpeedOverride")) or 0
	if ov > 0 then ws = ov end
	local cap = ws * 1.6
	local mv = LS.shared("MoveSpeed")
	if mv then
		if type(mv.course) == "function" then
			local okC, c = pcall(mv.course, ws, true)
			if okC and type(c) == "number" and c > 0 and c < 1e6 then cap = c end
		end
		if type(mv.top) == "function" then
			local okT, t = pcall(function()
				local wind = false
				local ss = LS.shared("StatSkills")
				if ss and type(ss.has) == "function" then
					local okH, h = pcall(ss.has, LocalPlayer, "Windrunner")
					wind = okH and h == true
				end
				if not wind then
					wind = (tonumber(LocalPlayer:GetAttribute("RushPreviewUntil")) or 0) > Workspace:GetServerTimeNow()
				end
				local bonus = (tonumber(LocalPlayer:GetAttribute("GearSpeed")) or 0)
					+ (tonumber(LocalPlayer:GetAttribute("MemTravelSpeed")) or 0)
					+ (tonumber(LocalPlayer:GetAttribute("ReboundSpeed")) or 0)
				return mv.top(ws, bonus, LocalPlayer:GetAttribute("Race"), wind)
			end)
			if okT and type(t) == "number" and t > 0 and t < 1e6 then
				cap = math.max(cap, t)
			end
		end
	end
	_legalSprintCapCache.at = now
	_legalSprintCapCache.cap = cap
	return cap
end

local function getStealthSpeedCap()
	return math.max(14, math.floor((getLegalSprintCap() - 0.4) * 10 + 1e-6) / 10)
end

local _charPartsChar = nil
local _charPartsList = {}
local _charPartsAt = 0

local function getCharBaseParts(ch)
	if not ch or not ch.Parent then
		_charPartsChar = nil
		table.clear(_charPartsList)
		return _charPartsList
	end
	local now = os.clock()
	if ch ~= _charPartsChar or (now - _charPartsAt) >= 1.5 then
		_charPartsChar = ch
		_charPartsAt = now
		table.clear(_charPartsList)
		for _, p in ipairs(ch:GetDescendants()) do
			if p:IsA("BasePart") then
				_charPartsList[#_charPartsList + 1] = p
			end
		end
	end
	return _charPartsList
end

local function setNoclipOwner(owner, on)
	local want = on and true or nil
	if _noclipOwners[owner] == want then
		return
	end
	_noclipOwners[owner] = want
	if want then
		ClientCtx._noclipDirty = true
		local ch = getChar()
		if ch then
			for _, p in ipairs(getCharBaseParts(ch)) do
				if p.Parent and p.CanCollide then
					p.CanCollide = false
				end
			end
		end
	end
end

local function clearNoclipOwners()
	table.clear(_noclipOwners)
end

local function isNoclipActive()
	if S.player.noclip then return true end
	for _, v in pairs(_noclipOwners) do
		if v then return true end
	end
	return false
end

local function setPhysicsHold(owner, on)
	_physicsOwners[owner] = on and true or nil
	local ch = getChar()
	local hrp = getHRP(ch)
	if not hrp then return end
	local anyHold = false
	for _, v in pairs(_physicsOwners) do
		if v then anyHold = true; break end
	end
	if anyHold then
		hrp.AssemblyAngularVelocity = Vector3.zero
	end
end

local WORLD_RAYCAST_IGNORE_NAMES = {
	"ClientMobs", "ClientFX", "Hitboxes", "ClientVillagers", "ClientFamiliars",
	"ClientHeldItems", "GroundItems", "RareDrops", "DeathBags", "TraitFX",
	"WorldPolishFX", "FluffyEspMarkers",
}
local _worldIgnoreBase = {}
local _worldIgnoreChar = nil
local _worldIgnoreAt = 0
local _worldRpNoWater = nil
local _worldRpWithWater = nil

local function buildWorldRaycastParams(ignoreWater)
	local ch = getChar()
	local now = os.clock()
	if (not _worldRpNoWater) or ch ~= _worldIgnoreChar or (now - _worldIgnoreAt) >= 2.0 then
		_worldIgnoreChar = ch
		_worldIgnoreAt = now
		table.clear(_worldIgnoreBase)
		if ch then _worldIgnoreBase[#_worldIgnoreBase + 1] = ch end
		for _, fname in ipairs(WORLD_RAYCAST_IGNORE_NAMES) do
			local f = Workspace:FindFirstChild(fname)
			if f then _worldIgnoreBase[#_worldIgnoreBase + 1] = f end
		end
		if not _worldRpNoWater then
			_worldRpNoWater = RaycastParams.new()
			_worldRpNoWater.FilterType = Enum.RaycastFilterType.Exclude
			_worldRpNoWater.IgnoreWater = true
		end
		if not _worldRpWithWater then
			_worldRpWithWater = RaycastParams.new()
			_worldRpWithWater.FilterType = Enum.RaycastFilterType.Exclude
			_worldRpWithWater.IgnoreWater = false
		end
		_worldRpNoWater.FilterDescendantsInstances = _worldIgnoreBase
		_worldRpWithWater.FilterDescendantsInstances = _worldIgnoreBase
	end
	if ignoreWater == false then
		return _worldRpWithWater, _worldIgnoreBase
	end
	return _worldRpNoWater, _worldIgnoreBase
end

local function isFoliageOrDecor(inst)
	if not inst or inst:IsA("Terrain") then return false end
	if inst:IsA("BasePart") and inst.CanCollide == false then
		return true
	end
	local cur = inst
	for _ = 1, 6 do
		if not cur or cur == Workspace then break end
		local n = cur.Name:lower()
		-- Never classify streets, paving, roads, bridges, plazas, or ground tiles as foliage!
		-- (Note: "street" contains substring "tree" — never use raw n:find("tree")!)
		if n == "street" or n == "paving" or n == "ground" or n == "road" or n == "bridge" or n == "plaza" or n == "floor" or n == "stairs" then
			return false
		end
		if n == "scatter" or n == "trees" or n == "treanttrees" or n == "foliage" or n == "decor"
			or n == "leaf" or n == "leaves" or n == "trunk" or n == "branch" or n == "canopy" or n == "bush" or n == "shrub"
			or n:match("^tree") or n:match("tree%d*$") or n:match("trees%d*$")
			or n:find("leaves", 1, true) or n:find("canopy", 1, true) or n:find("foliage", 1, true)
			or n:find("oaktree", 1, true) or n:find("pinetree", 1, true) or n:find("birchtree", 1, true) or n:find("acaciatree", 1, true) then
			return true
		end
		cur = cur.Parent
	end
	return false
end

local function hasWallAhead(pos, flatDir, probeDist)
	if not pos or not flatDir or flatDir.Magnitude < 0.05 then return false end
	local rp = buildWorldRaycastParams()
	local dir = flatDir.Unit * (probeDist or 7.5)
	local hitMid = Workspace:Raycast(pos + Vector3.new(0, 1.5, 0), dir, rp)
	if hitMid and hitMid.Instance and hitMid.Instance.CanCollide and not isFoliageOrDecor(hitMid.Instance) and math.abs(hitMid.Normal.Y) < 0.25 then
		return true, hitMid
	end
	local hitHigh = Workspace:Raycast(pos + Vector3.new(0, 3.4, 0), dir, rp)
	if hitHigh and hitHigh.Instance and hitHigh.Instance.CanCollide and not isFoliageOrDecor(hitHigh.Instance) and math.abs(hitHigh.Normal.Y) < 0.25 then
		return true, hitHigh
	end
	return false
end

local function findGroundY(x, z, startY, allowHighRoof)
	local refY = tonumber(startY)
	-- Normal mode starts just above head (+4.5) so roofs/overhangs/arches overhead never mask the floor below.
	-- Distant chunk-horizon probing sets allowHighRoof=true to find hilltops/valleys 250 studs away.
	local originY = allowHighRoof and ((refY or 50) + 120) or (refY and (refY + 5.8) or 62)
	local maxStepUpY = (not allowHighRoof and refY) and (refY + 5.2) or math.huge
	local rp, baseIgnore = buildWorldRaycastParams(false)
	local extraIgnore = nil
	local probeOrigin = Vector3.new(x, originY, z)
	local remaining = allowHighRoof and 420 or 260

	for _ = 1, 8 do
		local hit = Workspace:Raycast(probeOrigin, Vector3.new(0, -remaining, 0), rp)
		if not hit then break end
		local inst = hit.Instance
		local isOverheadRoof = hit.Position.Y > maxStepUpY
		-- Floor 2 mesa Ground.Mesh walkable ramps reach Normal.Y ~ 0.31; vertical walls sit near 0.0
		local isValidFloor = (not isOverheadRoof) and ((inst:IsA("Terrain")) or (not isFoliageOrDecor(inst) and hit.Normal.Y >= 0.22))
		if isValidFloor then
			return hit.Position.Y
		end
		-- Skip leaves, tree trunks, non-collidable decor, overhead roofs, or steep vertical walls
		local drop = (probeOrigin.Y - hit.Position.Y) + 0.25
		remaining = remaining - drop
		if remaining <= 1 then break end
		probeOrigin = Vector3.new(x, hit.Position.Y + 0.05, z) -- hit is excluded; never step below it (floors sit 0.06 under decor)
		if not extraIgnore then
			extraIgnore = table.clone(baseIgnore)
			local localRp = RaycastParams.new()
			localRp.FilterType = Enum.RaycastFilterType.Exclude
			localRp.IgnoreWater = false
			rp = localRp
		end
		extraIgnore[#extraIgnore + 1] = inst
		rp.FilterDescendantsInstances = extraIgnore
	end
	return nil
end

-- Monitor Remotes.ServerMove: adaptive glide speed backoff + 2.5s cooldown on burst corrections
local _movePausedUntil = 0
local _recentCorrections = {}
task.spawn(function()
	local rem = LS.getRemotes()
	local sm = rem and rem.ServerMove
	if not sm or not sm:IsA("RemoteEvent") then return end
	regConn(sm.OnClientEvent:Connect(function(charArg, cfArg, prevArg, deadlineArg)
		if not isAliveEpoch() then return end
		if charArg ~= getChar() or typeof(cfArg) ~= "CFrame" then return end
		local hrp = getHRP()
		local disp = hrp and (hrp.Position - cfArg.Position).Magnitude or 0
		if disp > 2 then
			local now = os.clock()
			local ms = ClientCtx.MovementStatus
			ms.serverCorrections = ms.serverCorrections + 1
			ms.lastCorrectionAt = now
			ms.lastCorrectionDist = disp
			ms.lastClassification = "server-correction"
			if S.guard.serverMoveBackoff then
				local curCap = math.min(24, ms.speedCap or tonumber(S.travel.glideSpeed) or 24)
				local nextCap = math.max(14, math.floor(curCap * 0.80))
				ms.speedCap = nextCap
				ms.effectiveSpeed = nextCap
			end
			table.insert(_recentCorrections, now)
			while #_recentCorrections > 0 and (now - _recentCorrections[1]) > 8 do
				table.remove(_recentCorrections, 1)
			end
			if #_recentCorrections >= 3 then
				_moveToken = _moveToken + 1
				_movePausedUntil = now + 2.5
				ms.quarantineState = "COOLDOWN"
				-- Immediately drop noclip & physics hold so Roblox settles the character onto real solid terrain
				setPhysicsHold("Glide", false)
				setNoclipOwner("Glide", false)
				setNoclipOwner("Combat", false)
				setNoclipOwner("Blatant", false)
			else
				_movePausedUntil = now + 0.35
			end
		end
	end))
end)

local function getStandHeight(ch)
	ch = ch or getChar()
	local hum = getHum(ch)
	local hrp = getHRP(ch)
	if hum and hrp then
		if hum.RigType == Enum.HumanoidRigType.R6 then
			return math.max(2.65, (hum.HipHeight or 0) + hrp.Size.Y * 0.5 + 1.8)
		end
		return math.max(2.65, (hum.HipHeight or 2.0) + hrp.Size.Y * 0.5 + 0.1)
	end
	return 2.75
end

local _glideAnimLastAt = 0
local _glideAnimStepT = 0
local _glideAnimEstSpd = 24
local _glideAnimTracks = {} -- [key] = { animator, animObj, track, id }
local _glideAnimActiveKey = nil

local function stopGlideRunAnim(fadeSec)
	local fade = tonumber(fadeSec) or 0.12
	for _, rec in pairs(_glideAnimTracks) do
		if rec.track then
			pcall(function()
				if rec.track.IsPlaying then
					rec.track:Stop(fade)
				end
			end)
		end
	end
	_glideAnimActiveKey = nil
end

local function clearGlideRunAnimCache()
	stopGlideRunAnim(0.08)
	for k, rec in pairs(_glideAnimTracks) do
		if rec.track then pcall(function() rec.track:Destroy() end) end
		if rec.animObj then pcall(function() rec.animObj:Destroy() end) end
		_glideAnimTracks[k] = nil
	end
end
regCleanup(clearGlideRunAnimCache)

local function noteScriptGlideMotion(oldPos, newPos)
	local dx = newPos.X - oldPos.X
	local dz = newPos.Z - oldPos.Z
	local hd = math.sqrt(dx * dx + dz * dz)
	if hd >= 0.04 then
		local now = os.clock()
		local dt = now - _glideAnimStepT
		_glideAnimStepT = now
		_glideAnimLastAt = now
		if dt >= 0.008 and dt <= 0.08 then
			_glideAnimEstSpd = math.clamp(hd / dt, 10, 45)
		end
	end
end

local function resolveGlideSprintAnimId(ch, key)
	local ad = LS.shared("AnimData")
	if type(ad) == "table" and type(ad[key]) == "table" and type(ad[key].id) == "string" and ad[key].id ~= "" then
		return ad[key].id
	end
	local animate = ch and ch:FindFirstChild("Animate")
	local runFolder = animate and animate:FindFirstChild("run")
	local runAnim = runFolder and runFolder:FindFirstChildOfClass("Animation")
	if runAnim and type(runAnim.AnimationId) == "string" and runAnim.AnimationId ~= "" then
		return runAnim.AnimationId
	end
	return "http://www.roblox.com/asset/?id=180426354"
end

regConn(RunService.Heartbeat:Connect(function()
	if not isAliveEpoch() then return end
	local ch = getChar()
	local hum = getHum(ch)
	if not (ch and hum and hum.Health > 0) then
		if _glideAnimActiveKey then stopGlideRunAnim(0.08) end
		return
	end

	local now = os.clock()
	local movingByScript = (now - _glideAnimLastAt) <= 0.14
	local hState = hum:GetState()
	local stateBlocked = (
		hState == Enum.HumanoidStateType.Dead
		or hState == Enum.HumanoidStateType.Seated
		or hState == Enum.HumanoidStateType.Swimming
		or hState == Enum.HumanoidStateType.Climbing
		or hState == Enum.HumanoidStateType.Ragdoll
		or hState == Enum.HumanoidStateType.FallingDown
	)
	local pe = ClientCtx.PE
	local peBusy = pe and (pe.activeClash == true or pe.activePin == true)
	local manualWalk = hum.MoveDirection.Magnitude >= 0.08
	local ragdolled = ch:GetAttribute("Ragdolled") == true

	if (not movingByScript) or stateBlocked or peBusy or manualWalk or ragdolled then
		if _glideAnimActiveKey then
			stopGlideRunAnim(0.12)
		end
		return
	end

	local animator = hum:FindFirstChildOfClass("Animator")
	if not animator then return end

	local sheathed = ch:GetAttribute("Sheathed") == true
	local forceSheathedSprint = false
	local st = LS.shared("Stances")
	local wType = LocalPlayer:GetAttribute("WeaponType")
	if not sheathed and type(st) == "table" and type(st.forType) == "function" and wType then
		local okSt, _, sFlag = pcall(st.forType, wType, sheathed)
		if okSt and sFlag == true then
			forceSheathedSprint = true
		end
	end
	local key = (sheathed or forceSheathedSprint) and "SheathedSprint" or "SwordSprint"
	local animId = resolveGlideSprintAnimId(ch, key)

	local rec = _glideAnimTracks[key]
	if (not rec) or rec.animator ~= animator or rec.id ~= animId or not rec.track then
		if rec then
			if rec.track then pcall(function() rec.track:Stop(0.08); rec.track:Destroy() end) end
			if rec.animObj then pcall(function() rec.animObj:Destroy() end) end
		end
		local animObj = Instance.new("Animation")
		animObj.AnimationId = animId
		local okL, tr = pcall(animator.LoadAnimation, animator, animObj)
		if not okL or not tr then
			pcall(function() animObj:Destroy() end)
			return
		end
		tr.Priority = Enum.AnimationPriority.Movement
		tr.Looped = true
		rec = { animator = animator, animObj = animObj, track = tr, id = animId }
		_glideAnimTracks[key] = rec
	end

	if _glideAnimActiveKey and _glideAnimActiveKey ~= key then
		local prevRec = _glideAnimTracks[_glideAnimActiveKey]
		if prevRec and prevRec.track and prevRec.track.IsPlaying then
			pcall(function() prevRec.track:Stop(0.10) end)
		end
	end

	local cc = LS.shared("CombatConfig")
	local clipSpd = (cc and type(cc.Sprint) == "table" and tonumber(cc.Sprint.clipSpeed)) or 26
	local spdScale = math.clamp(_glideAnimEstSpd / math.max(clipSpd, 10), 0.75, 1.45)

	if not rec.track.IsPlaying then
		pcall(function() rec.track:Play(0.10, 1, spdScale) end)
	else
		pcall(function() rec.track:AdjustSpeed(spdScale) end)
	end
	_glideAnimActiveKey = key
end))

-- Position directly via HumanoidRootPart.CFrame (NEVER ch:PivotTo — Link Start R6 PrimaryPart is Head +1.25y)
local function setRootCFrame(ch, cf)
	ch = ch or getChar()
	local hrp = getHRP(ch)
	if not hrp or typeof(cf) ~= "CFrame" then return false end
	local oldPos = hrp.Position
	hrp.CFrame = cf
	noteScriptGlideMotion(oldPos, cf.Position)
	return true
end

-- Yaw-only facing helper (NEVER alters HRP Position, matching CombatClient's exact attack facing)
local function setFlatFacing(ch, targetPos)
	ch = ch or getChar()
	local hrp = getHRP(ch)
	if not hrp or typeof(targetPos) ~= "Vector3" then return false end
	local flat = Vector3.new(targetPos.X - hrp.Position.X, 0, targetPos.Z - hrp.Position.Z)
	if flat.Magnitude < 0.08 then return false end
	hrp.CFrame = CFrame.lookAt(hrp.Position, hrp.Position + flat.Unit)
	return true
end

-- Goes through the HUD button so CombatClient, its WalkSpeed and the server agree. A bare remote call leaves the
-- client sprinting while the server thinks it stopped. Returns true when a change was requested.
function ClientCtx.setSprinting(on)
	if (LocalPlayer:GetAttribute("Sprinting") == true) == on then return false end
	local pgui = LocalPlayer:FindFirstChild("PlayerGui")
	local hud = pgui and pgui:FindFirstChild("HUD")
	local tb = hud and hud:FindFirstChild("TouchButtons")
	local btn = tb and tb:FindFirstChild("SprintButton")
	if btn then
		if type(firesignal) == "function" and pcall(firesignal, btn.Activated) then return true end
		if type(getconnections) == "function" then
			local ok, list = pcall(getconnections, btn.Activated)
			if ok and type(list) == "table" and #list > 0 then
				for _, conn in ipairs(list) do pcall(function() conn:Fire() end) end
				return true
			end
		end
	end
	local rem = LS.getRemotes()
	local cr = rem and rem.CombatRequest
	return cr ~= nil and pcall(cr.FireServer, cr, "Sprint", on)
end

local function cancelMove()
	_moveToken = _moveToken + 1
	_moveActive = false
	ClientCtx.MovementStatus.active = false
	setPhysicsHold("Glide", false)
	setNoclipOwner("Glide", false)
end

local function isMoveActive()
	return _moveActive
end

local function isCharOverlappingSolid(ch)
	ch = ch or getChar()
	local hrp = getHRP(ch)
	if not ch or not hrp then return false end
	local op = OverlapParams.new()
	op.FilterType = Enum.RaycastFilterType.Exclude
	local ex = { ch }
	for _, fname in ipairs({ "ClientMobs", "ClientFX", "Hitboxes", "ClientVillagers", "ClientFamiliars", "ClientHeldItems", "GroundItems", "RareDrops", "DeathBags", "TraitFX", "WorldPolishFX", "FluffyEspMarkers" }) do
		local f = Workspace:FindFirstChild(fname)
		if f then ex[#ex + 1] = f end
	end
	op.FilterDescendantsInstances = ex
	local checkCF = CFrame.new(hrp.Position + Vector3.new(0, 0.35, 0))
	local ok, parts = pcall(Workspace.GetPartBoundsInBox, Workspace, checkCF, Vector3.new(2.2, 3.0, 2.2), op)
	if not ok or type(parts) ~= "table" then return false end
	for _, p in ipairs(parts) do
		if p:IsA("BasePart") and p.CanCollide then
			return true
		end
	end
	return false
end

-- Verified Floor 1 Town of Beginnings boundary & gates (measured on PlaceVersion 3682 from
-- Workspace.Floor1Parts.Town.Wall: minX=-264, maxX=263, minZ=-198, maxZ=310).
local F1_TOWN_GATES = {
	{ mid = Vector3.new(0, 1.0, -190),    outP = Vector3.new(0, 1.0, -226),    inP = Vector3.new(0, 1.0, -168) },
	{ mid = Vector3.new(250.4, 1.0, 0),   outP = Vector3.new(278, 1.0, 0),     inP = Vector3.new(224, 1.0, 0) },
	{ mid = Vector3.new(-250.4, 1.0, 0),  outP = Vector3.new(-278, 1.0, 0),    inP = Vector3.new(-224, 1.0, 0) },
}

local function isInsideF1Town(p)
	return math.abs(p.X) <= 252 and p.Z >= -186 and p.Z <= 302
end

-- Verified Floor 2 Urbus boundary & gates (measured on PlaceVersion 2485 from
-- Workspace.Floor2Parts.Urbus.Rim: minX=-237, maxX=236, minZ=-235, maxZ=234; 4 UrbusGatehouse arches at +-230).
local F2_URBUS_GATES = {
	{ mid = Vector3.new(0, 1.0, -230),   outP = Vector3.new(0, 1.0, -264),    inP = Vector3.new(0, 1.0, -192) },
	{ mid = Vector3.new(0, 1.0, 230),    outP = Vector3.new(0, 1.0, 264),     inP = Vector3.new(0, 1.0, 192) },
	{ mid = Vector3.new(230, 1.0, 0),    outP = Vector3.new(264, 1.0, 0),     inP = Vector3.new(192, 1.0, 0) },
	{ mid = Vector3.new(-230, 1.0, 0),   outP = Vector3.new(-264, 1.0, 0),    inP = Vector3.new(-192, 1.0, 0) },
}

local function isInsideF2Urbus(p)
	return p.Y <= 22 and math.abs(p.X) <= 224 and math.abs(p.Z) <= 224
end

local TOWN_WALL_ROUTERS = {
	[1] = { isInside = isInsideF1Town, gates = F1_TOWN_GATES },
	[2] = { isInside = isInsideF2Urbus, gates = F2_URBUS_GATES },
}

-- Compute smart NavMesh waypoints via PathfindingService:
-- * Direct path up to 480 studs (automatically routes around Town Walls, through Gates, around Windmills & Hollow Mountains!)
-- * 8-direction radial goal/start snap so indoor NPCs (Blacksmith, Tailor, FoodShop) ALWAYS resolve PathStatus.Success
-- * Wide-angle streamed horizon chunking (> 480 studs) for StreamingEnabled cross-map trips (e.g. Medai Ridge <-> Town)
local function computeNavSegment(fromPos, goalPos, agentRad)
	if not fromPos or not goalPos then return nil, false end
	local flat = Vector3.new(goalPos.X - fromPos.X, 0, goalPos.Z - fromPos.Z)
	local dist = flat.Magnitude
	if dist < 4 then return nil, true end

	local startGy = findGroundY(fromPos.X, fromPos.Z, fromPos.Y)
	local startPt = startGy and Vector3.new(fromPos.X, startGy + 0.5, fromPos.Z) or fromPos

	local function tryPathFrom(src, dst, rad)
		local path = PathfindingService:CreatePath({
			AgentRadius = rad or agentRad or 2.6,
			AgentHeight = 5.0,
			AgentCanJump = true,
			AgentCanClimb = false,
			WaypointSpacing = 8,
		})
		local ok = pcall(function() path:ComputeAsync(src, dst) end)
		if ok and path.Status == Enum.PathStatus.Success then
			local raw = path:GetWaypoints()
			if #raw >= 2 then
				local out = {}
				for i = 2, #raw do
					local wp = raw[i].Position
					if (Vector3.new(wp.X - fromPos.X, 0, wp.Z - fromPos.Z)).Magnitude >= 2.2 or i == #raw then
						out[#out + 1] = wp
					end
				end
				if #out > 0 then return out end
			end
		end
		return nil
	end

	local function tryPath(dst)
		local wps = tryPathFrom(startPt, dst, agentRad or 2.6)
		if wps then return wps end
		-- Narrow doorway / tight shop entrance retry with slimmer agent radius
		wps = tryPathFrom(startPt, dst, 1.6)
		if wps then return wps end
		return nil
	end

	-- 0) Mandatory Town Gate router when crossing F1 Town.Wall or F2 Urbus.Rim (prevents NavMesh wall/seam tunneling)
	local curFloorNum = (type(ClientCtx.getCurrentFloor) == "function") and ClientCtx.getCurrentFloor() or (tonumber(LocalPlayer:GetAttribute("Floor")) or 1)
	local wallRouter = TOWN_WALL_ROUTERS[curFloorNum]
	if wallRouter and (wallRouter.isInside(fromPos) ~= wallRouter.isInside(goalPos)) then
		local sIn = wallRouter.isInside(fromPos)
		local bestGate, bestScore = nil, math.huge
		for _, g in ipairs(wallRouter.gates) do
			local sc = Vector3.new(fromPos.X - g.mid.X, 0, fromPos.Z - g.mid.Z).Magnitude
				+ Vector3.new(goalPos.X - g.mid.X, 0, goalPos.Z - g.mid.Z).Magnitude
			if sc < bestScore then bestScore = sc; bestGate = g end
		end
		if bestGate then
			local gateTarget = sIn and bestGate.outP or bestGate.inP
			if Vector3.new(gateTarget.X - fromPos.X, 0, gateTarget.Z - fromPos.Z).Magnitude > 10 then
				-- Probe below gatehouse arches first so overhead stone roofs are never snapped as ground
				local ggy = findGroundY(gateTarget.X, gateTarget.Z, gateTarget.Y + 8, false)
					or findGroundY(gateTarget.X, gateTarget.Z, gateTarget.Y + 8, true)
				local gPt = ggy and Vector3.new(gateTarget.X, ggy + 0.5, gateTarget.Z) or gateTarget
				local gwps = tryPath(gPt)
				if gwps and #gwps > 0 then
					return gwps, false
				end
			end
		end
	end

	-- 1) Direct path up to 480 studs (finds Town Gates even on opposite side of Town Wall!)
	if dist <= 480 then
		-- Probe near goalPos.Y first (preferHigh=false) so indoor NPCs under shop roofs resolve their floor instead of the roof!
		local endGy = findGroundY(goalPos.X, goalPos.Z, goalPos.Y, false)
			or findGroundY(goalPos.X, goalPos.Z, goalPos.Y, true)
		local endPt = endGy and Vector3.new(goalPos.X, endGy + 0.5, goalPos.Z) or goalPos
		local wps = tryPath(endPt)
		if wps then return wps, true end

		-- Indoor NPC / behind-counter / inside-wall target: test 8 radial offsets around goalPos (sorted toward start)
		local toStartAng = math.atan2(fromPos.Z - goalPos.Z, fromPos.X - goalPos.X)
		local radOffs = { 0, 0.78, -0.78, 1.57, -1.57, 2.35, -2.35, 3.14 }
		for _, r in ipairs({ 5.5, 10.5 }) do
			for _, off in ipairs(radOffs) do
				local ang = toStartAng + off
				local px = goalPos.X + math.cos(ang) * r
				local pz = goalPos.Z + math.sin(ang) * r
				local pgy = findGroundY(px, pz, goalPos.Y, false)
					or findGroundY(px, pz, goalPos.Y, true)
				if pgy ~= nil then
					local snapPt = Vector3.new(px, pgy + 0.5, pz)
					local w2 = tryPath(snapPt)
					if w2 then return w2, true, snapPt end
				end
			end
		end
		-- If startPt itself was slightly off-mesh (e.g. squeezed against a wall), try nudging start 5 studs into open space
		for _, off in ipairs(radOffs) do
			local sx = fromPos.X + math.cos(off) * 5.0
			local sz = fromPos.Z + math.sin(off) * 5.0
			local sgy = findGroundY(sx, sz, fromPos.Y)
			if sgy ~= nil then
				local w3 = tryPathFrom(Vector3.new(sx, sgy + 0.5, sz), endPt, 1.8)
				if w3 then return w3, true end
			end
		end
		if dist <= 320 then
			return nil, true
		end
	end

	-- 2) Long cross-map (> 480 studs or unstreamed destination): chunk toward streamed horizon (~300m) with wide gate-finding sweep
	local baseAng = math.atan2(flat.Z, flat.X)
	-- Heading first, then length: a long sideways chunk used to win over a short straight one and ping-pong forever.
	for _, off in ipairs({ 0, 0.35, -0.35, 0.75, -0.75, 1.20, -1.20, 1.70, -1.70 }) do
		for _, chunkD in ipairs({ 310, 240, 175, 110, 60 }) do
			local ang = baseAng + off
			local cx = fromPos.X + math.cos(ang) * chunkD
			local cz = fromPos.Z + math.sin(ang) * chunkD
			local closes = Vector3.new(goalPos.X - cx, 0, goalPos.Z - cz).Magnitude <= dist - 30
			local cgy = closes and findGroundY(cx, cz, fromPos.Y, true) or nil
			if cgy ~= nil then
				local wps = tryPathFrom(startPt, Vector3.new(cx, cgy + 0.5, cz), agentRad or 2.6)
				if wps then
					return wps, false
				end
			end
		end
	end
	return nil, false
end

local _lastSpawnShieldReqAt = 0
local function clearSpawnShieldIfActive(ch, tok, abortFn)
	if not ch or ch:GetAttribute("SpawnShield") ~= true then return true end
	local rem = ReplicatedStorage:FindFirstChild("Remotes")
	local req = rem and rem:FindFirstChild("SpawnShieldRequest")
	if req and req:IsA("RemoteEvent") and (os.clock() - _lastSpawnShieldReqAt) >= 1.2 then
		_lastSpawnShieldReqAt = os.clock()
		pcall(function() req:FireServer("Input") end)
	end
	local deadline = os.clock() + 3.0
	while isAliveEpoch() and (tok == nil or tok == _moveToken) and os.clock() < deadline do
		if type(abortFn) == "function" and abortFn() then return false end
		local curCh = getChar()
		if not curCh or curCh ~= ch or curCh:GetAttribute("SpawnShield") ~= true then
			return true
		end
		if req and req:IsA("RemoteEvent") and (os.clock() - _lastSpawnShieldReqAt) >= 1.5 then
			_lastSpawnShieldReqAt = os.clock()
			pcall(function() req:FireServer("Input") end)
		end
		task.wait(0.1)
	end
	local curCh = getChar()
	return not (curCh and curCh:GetAttribute("SpawnShield") == true)
end
ClientCtx.clearSpawnShieldIfActive = clearSpawnShieldIfActive

-- NavGlide v2 — Smart NavMesh + Smooth Terrain-Hugging Glide Engine
local function moveToCFrame(targetCF, speedOpt, abortFn)
	if not isAliveEpoch() or typeof(targetCF) ~= "CFrame" then return false end
	if os.clock() < _movePausedUntil then
		task.wait(0.25)
		return false
	end
	local ch = getChar()
	local hrp = getHRP(ch)
	local hum = getHum(ch)
	if not ch or not hrp or not hum or hum.Health <= 0 or not isLocalAlive() then return false end

	_moveToken = _moveToken + 1
	local tok = _moveToken
	_moveActive = true
	local ms = ClientCtx.MovementStatus
	ms.active = true
	ms.quarantineState = "GLIDE"
	ms.lastMode = "INIT"
	ms.navReplans = 0

	if ch:GetAttribute("SpawnShield") == true then
		ms.lastMode = "SHIELD_WAIT"
		clearSpawnShieldIfActive(ch, tok, abortFn)
		if not isAliveEpoch() or tok ~= _moveToken or (type(abortFn) == "function" and abortFn()) then
			if tok == _moveToken then
				_moveActive = false
				ms.active = false
			end
			return false
		end
		ch = getChar()
		hrp = getHRP(ch)
		hum = getHum(ch)
		if not ch or not hrp or not hum or hum.Health <= 0 or not isLocalAlive() then
			if tok == _moveToken then
				_moveActive = false
				ms.active = false
			end
			return false
		end
	end

	local legalMax = getStealthSpeedCap()
	local baseSpeed = tonumber(speedOpt) or tonumber(S.travel.glideSpeed) or 24
	local maxAllowed = math.min(legalMax, (type(speedOpt) == "number" and speedOpt > 24) and 26 or 24)
	local cap = ms.speedCap
	if type(cap) == "number" and cap > 0 then
		baseSpeed = math.min(baseSpeed, (maxAllowed > 24 and cap >= 24) and maxAllowed or cap)
	end
	baseSpeed = math.clamp(baseSpeed, 14, maxAllowed)
	ms.effectiveSpeed = baseSpeed

	setPhysicsHold("Glide", true)
	setNoclipOwner("Glide", true)

	local completed = false
	local startPos = hrp.Position
	local lastSafePos = startPos
	local voidFrames = 0
	local standH = getStandHeight(ch)
	local startClock = os.clock()
	local lastT = startClock
	local lastRecoverAt = startClock
	local lastProgressAt = startClock
	local lastProgressPos = startPos
	local stuckTotalSec = 0
	local bestRem, bestRemAt = math.huge, startClock
	local detourSign = 0
	local detourUntil = 0
	local traveled = 0

	local finalPos = targetCF.Position
	local tgy = findGroundY(finalPos.X, finalPos.Z, finalPos.Y, false)
		or findGroundY(finalPos.X, finalPos.Z, finalPos.Y, true)
	if tgy ~= nil then
		finalPos = Vector3.new(finalPos.X, tgy + standH, finalPos.Z)
	end
	local finalCF = CFrame.new(finalPos) * targetCF.Rotation
	local startFlatDist = Vector3.new(finalPos.X - startPos.X, 0, finalPos.Z - startPos.Z).Magnitude

	if startFlatDist <= 2.5 then
		local arrGy = findGroundY(finalPos.X, finalPos.Z, startPos.Y)
		local arrY = arrGy and (arrGy + standH) or startPos.Y
		hrp.AssemblyLinearVelocity = Vector3.zero
		setRootCFrame(ch, CFrame.new(finalPos.X, arrY, finalPos.Z) * finalCF.Rotation)
		completed = true
		ms.lastMode = "DIRECT"
	else
		local navWps, navIdx, navIsFinal = nil, 1, false
		local nextChunkWps, nextChunkFinal, preplanBusy = nil, false, false
		local lastNavRetryAt = 0

		local function canDirectShortHop(fromP, toP, d)
			if d > 26 then return false end
			local dir = Vector3.new(toP.X - fromP.X, 0, toP.Z - fromP.Z).Unit
			if hasWallAhead(fromP, dir, d) then return false end
			local midX, midZ = (fromP.X + toP.X) * 0.5, (fromP.Z + toP.Z) * 0.5
			local mgy = findGroundY(midX, midZ, fromP.Y)
			local egy = findGroundY(toP.X, toP.Z, mgy and (mgy + standH) or fromP.Y)
			if mgy == nil or egy == nil then return false end
			if math.abs((mgy + standH) - fromP.Y) > 7 or math.abs((egy + standH) - (mgy + standH)) > 7 then return false end
			return true
		end

		if canDirectShortHop(startPos, finalPos, startFlatDist) then
			ms.lastMode = "DIRECT"
		else
			local wps, isFin, snapPt = computeNavSegment(startPos, finalPos, 2.6)
			if wps and #wps > 0 then
				navWps, navIdx, navIsFinal = wps, 1, isFin
				if snapPt then
					finalPos = Vector3.new(snapPt.X, snapPt.Y + standH, snapPt.Z)
				end
				ms.lastMode = "NAVMESH"
				ms.navReplans = 1
			else
				ms.lastMode = "FALLBACK"
				lastNavRetryAt = os.clock()
			end
			lastT = os.clock()
		end

		local function kickAsyncPreplan(anchorPos)
			if preplanBusy or nextChunkWps ~= nil then return end
			preplanBusy = true
			local myTok = tok
			task.spawn(function()
				local wps, isFin, snapPt = computeNavSegment(anchorPos, finalPos, 2.6)
				if isAliveEpoch() and myTok == _moveToken and wps and #wps > 0 then
					nextChunkWps = wps
					nextChunkFinal = isFin
					if snapPt then
						finalPos = Vector3.new(snapPt.X, snapPt.Y + standH, snapPt.Z)
					end
				end
				preplanBusy = false
			end)
		end

		while isAliveEpoch() and tok == _moveToken do
			if os.clock() < _movePausedUntil then
				local abortedPause = false
				while os.clock() < _movePausedUntil and isAliveEpoch() and tok == _moveToken do
					if type(abortFn) == "function" and abortFn() then
						abortedPause = true
						break
					end
					local pHrp = getHRP()
					if pHrp then
						pHrp.AssemblyLinearVelocity = Vector3.zero
					end
					RunService.Heartbeat:Wait()
				end
				if abortedPause or not isAliveEpoch() or tok ~= _moveToken then
					break
				end
				lastT = os.clock()
			end
			if type(abortFn) == "function" and abortFn() then
				break
			end
			ch = getChar()
			hrp = getHRP(ch)
			hum = getHum(ch)
			if not ch or not hrp or not hum or hum.Health <= 0 then
				break
			end

			local now = os.clock()
			local dt = math.clamp(now - lastT, 0.001, 0.05)
			lastT = now

			-- Gently recover ServerMove speedCap after 8s clean
			if type(ms.speedCap) == "number" and (now - (ms.lastCorrectionAt or 0)) >= 8 and (now - lastRecoverAt) >= 6 then
				lastRecoverAt = now
				local targetCap = math.clamp(tonumber(S.travel.glideSpeed) or 24, 14, 24)
				if ms.speedCap < targetCap then
					ms.speedCap = math.min(targetCap, ms.speedCap + 2)
					ms.effectiveSpeed = ms.speedCap
				else
					ms.speedCap = nil
				end
			end

			local curSpeed = baseSpeed
			if type(ms.speedCap) == "number" then
				curSpeed = math.min(curSpeed, ms.speedCap)
			end
			local ufScale = (type(ClientCtx.getUnderfootSpeedScale) == "function") and ClientCtx.getUnderfootSpeedScale() or 1.0
			curSpeed = math.max(8, curSpeed * ufScale)
			ms.effectiveSpeed = curSpeed

			local curPos = hrp.Position
			local activeWp = (navWps and navIdx <= #navWps) and navWps[navIdx] or nil
			local curProbeRefY = activeWp and math.max(curPos.Y, activeWp.Y + standH) or curPos.Y
			local curGy = findGroundY(curPos.X, curPos.Z, curProbeRefY)
			if curGy == nil and activeWp then
				curGy = findGroundY(curPos.X, curPos.Z, curProbeRefY + 3.0)
			end
			if curGy ~= nil and math.abs(curPos.Y - (curGy + standH)) <= 12 then
				lastSafePos = Vector3.new(curPos.X, curGy + standH, curPos.Z)
				voidFrames = 0
			elseif curGy == nil then
				voidFrames = voidFrames + 1
				local voidLimit = activeWp and 8 or 3
				if voidFrames >= voidLimit then
					hrp.AssemblyLinearVelocity = Vector3.zero
					setRootCFrame(ch, CFrame.new(lastSafePos) * hrp.CFrame.Rotation)
					ms.quarantineState = "VOID_ABORT"
					break
				end
			end

			local flatToFinal = Vector3.new(finalPos.X - curPos.X, 0, finalPos.Z - curPos.Z)
			local horizRemFinal = flatToFinal.Magnitude
			if horizRemFinal < bestRem - 4 then
				bestRem, bestRemAt = horizRemFinal, now
			elseif now - bestRemAt > 25 then
				ms.quarantineState = "NO_PROGRESS" -- circling: hand the target back to the caller
				break
			end
			if horizRemFinal <= 220 then
				local liveTgy = findGroundY(finalPos.X, finalPos.Z, finalPos.Y, false)
					or findGroundY(finalPos.X, finalPos.Z, finalPos.Y, true)
				if liveTgy ~= nil then
					finalPos = Vector3.new(finalPos.X, liveTgy + standH, finalPos.Z)
				end
			end

			if horizRemFinal <= 2.6 then
				local arrGy = findGroundY(finalPos.X, finalPos.Z, curPos.Y)
					or findGroundY(finalPos.X, finalPos.Z, finalPos.Y)
					or (activeWp and findGroundY(finalPos.X, finalPos.Z, math.max(curPos.Y, finalPos.Y) + 3.0) or nil)
				if arrGy == nil then
					hrp.AssemblyLinearVelocity = Vector3.zero
					setRootCFrame(ch, CFrame.new(lastSafePos) * finalCF.Rotation)
					ms.quarantineState = "VOID_ABORT"
					break
				end
				hrp.AssemblyLinearVelocity = Vector3.zero
				setRootCFrame(ch, CFrame.new(finalPos.X, arrGy + standH, finalPos.Z) * finalCF.Rotation)
				completed = true
				break
			end

			-- Stuck detection with automatic NavMesh replan recovery at 2.0s & 5.0s; hard abort at 8.0s
			if (now - lastProgressAt) >= 1.0 then
				local movedH = Vector3.new(curPos.X - lastProgressPos.X, 0, curPos.Z - lastProgressPos.Z).Magnitude
				lastProgressAt = now
				lastProgressPos = curPos
				if movedH < 1.5 then
					stuckTotalSec = stuckTotalSec + 1.0
					if stuckTotalSec == 2.0 or stuckTotalSec == 5.0 then
						local wps, isFin = computeNavSegment(curPos, finalPos, 1.5)
						if wps and #wps > 0 then
							navWps, navIdx, navIsFinal = wps, 1, isFin
							nextChunkWps = nil
							detourSign = 0
							ms.lastMode = "NAVMESH"
							ms.navReplans = (ms.navReplans or 0) + 1
						end
						lastT = os.clock()
					elseif stuckTotalSec >= 8.0 then
						break
					end
				else
					stuckTotalSec = 0
				end
			end

			local usingNav = false
			local wpTarget = finalPos
			if navWps then
				while navIdx <= #navWps do
					local wp = navWps[navIdx]
					local dWp = Vector3.new(wp.X - curPos.X, 0, wp.Z - curPos.Z).Magnitude
					-- Tight waypoint tracking (2.2m) prevents corner-cutting into shop doorways & Town Walls!
					local reachR = (navIdx == #navWps and navIsFinal) and 2.2 or 2.4
					if dWp <= reachR then
						navIdx = navIdx + 1
					else
						break
					end
				end

				if (not navIsFinal) and (#navWps - navIdx) <= 6 and #navWps >= 1 then
					kickAsyncPreplan(navWps[#navWps])
				end

				if navIdx <= #navWps then
					usingNav = true
					wpTarget = navWps[navIdx]
				else
					if nextChunkWps and #nextChunkWps > 0 then
						navWps, navIdx, navIsFinal = nextChunkWps, 1, nextChunkFinal
						nextChunkWps = nil
						ms.navReplans = (ms.navReplans or 0) + 1
						usingNav = true
						wpTarget = navWps[1]
					elseif horizRemFinal > 6 then
						local wps, isFin, snapPt = computeNavSegment(curPos, finalPos, 2.6)
						lastT = os.clock()
						if wps and #wps > 0 then
							navWps, navIdx, navIsFinal = wps, 1, isFin
							if snapPt then
								finalPos = Vector3.new(snapPt.X, snapPt.Y + standH, snapPt.Z)
							end
							ms.lastMode = "NAVMESH"
							ms.navReplans = (ms.navReplans or 0) + 1
							usingNav = true
							wpTarget = navWps[1]
						else
							navWps = nil
							lastNavRetryAt = now
							ms.lastMode = "FALLBACK"
						end
					else
						navWps = nil
					end
				end
			elseif ms.lastMode == "FALLBACK" and horizRemFinal > 18 and (now - lastNavRetryAt) >= 2.5 then
				lastNavRetryAt = now
				local wps, isFin = computeNavSegment(curPos, finalPos, 2.6)
				lastT = os.clock()
				if wps and #wps > 0 then
					navWps, navIdx, navIsFinal = wps, 1, isFin
					ms.lastMode = "NAVMESH"
					ms.navReplans = (ms.navReplans or 0) + 1
					usingNav = true
					wpTarget = navWps[1]
				end
			end

			-- Keep Glide noclip active during CFrame stepping so R6 legs never snag on terrain/curbs;
			-- NavMesh waypoints + probeRefY=max(curPos.Y, wpTarget.Y+standH) keep us cleanly on top of streets & outside walls!
			setNoclipOwner("Glide", true)

			local flatToWp = Vector3.new(wpTarget.X - curPos.X, 0, wpTarget.Z - curPos.Z)
			local wpDist = flatToWp.Magnitude
			if wpDist < 0.05 then
				RunService.Heartbeat:Wait()
				continue
			end

			local rampIn = math.clamp(traveled / 8, 0.45, 1)
			local rampOut = math.clamp(horizRemFinal / 10, 0.35, 1)
			local effSpeed = curSpeed * math.min(rampIn, rampOut)
			local step = math.min(wpDist, effSpeed * dt, tonumber(S.travel.safeStepMax) or 3.2)
			local goalDir = flatToWp.Unit
			local flatDir = goalDir
			local nextX = curPos.X + goalDir.X * step
			local nextZ = curPos.Z + goalDir.Z * step
			-- On NavMesh, probe from max(curPos.Y, wpTarget.Y + standH) so we NEVER slip under Paving.Street or bridges!
			local probeRefY = usingNav and math.max(curPos.Y, wpTarget.Y + standH) or curPos.Y
			local gy = findGroundY(nextX, nextZ, probeRefY)

			if usingNav then
				if gy == nil then
					-- NavMesh waypoint is already verified walkable surface: fall back to wpTarget.Y rather than false VOID_ABORT
					gy = wpTarget.Y
				end
			else
				local probeD = math.min(wpDist, 6.5)
				local wallHit = (S.travel.wallAvoid and wpDist > 3.5) and hasWallAhead(curPos, goalDir, probeD) or false
				local farGy = wallHit and findGroundY(curPos.X + goalDir.X * (step + 6), curPos.Z + goalDir.Z * (step + 6), curPos.Y) or gy
				local goalHollow = (gy == nil) or ((gy + standH - curPos.Y) > 9) or (wallHit and (farGy == nil or (farGy + standH - curPos.Y) > 10))
				local needSteer = goalHollow or wallHit or (now < detourUntil and detourSign ~= 0)

				if needSteer then
					local baseAng = math.atan2(goalDir.Z, goalDir.X)
					if detourSign == 0 then
						local lDir = Vector3.new(math.cos(baseAng + 1.05), 0, math.sin(baseAng + 1.05))
						local rDir = Vector3.new(math.cos(baseAng - 1.05), 0, math.sin(baseAng - 1.05))
						local lOk = (not hasWallAhead(curPos, lDir, 7.5)) and (findGroundY(curPos.X + lDir.X * 6, curPos.Z + lDir.Z * 6, curPos.Y) ~= nil)
						local rOk = (not hasWallAhead(curPos, rDir, 7.5)) and (findGroundY(curPos.X + rDir.X * 6, curPos.Z + rDir.Z * 6, curPos.Y) ~= nil)
						detourSign = (rOk and not lOk) and -1 or 1
					end

					if not goalHollow and not wallHit and now < detourUntil then
						local blendAng = baseAng + detourSign * 0.45
						local bDir = Vector3.new(math.cos(blendAng), 0, math.sin(blendAng))
						local bx, bz = curPos.X + bDir.X * step, curPos.Z + bDir.Z * step
						local bgy = findGroundY(bx, bz, curPos.Y)
						if bgy ~= nil and ((bgy + standH - curPos.Y) <= 8) and not hasWallAhead(curPos, bDir, probeD) then
							flatDir, nextX, nextZ, gy = bDir, bx, bz, bgy
						else
							detourSign = 0
							detourUntil = 0
						end
					else
						local s = detourSign
						local candAngles = { s * 0.55, s * 1.05, s * 1.50, s * 1.95, -s * 0.65, -s * 1.15, -s * 1.60, -s * 2.05 }
						local foundAlt = false
						for _, off in ipairs(candAngles) do
							local ang = baseAng + off
							local cDir = Vector3.new(math.cos(ang), 0, math.sin(ang))
							local cx = curPos.X + cDir.X * step
							local cz = curPos.Z + cDir.Z * step
							if not hasWallAhead(curPos, cDir, math.min(wpDist, 6.0)) then
								local cgy = findGroundY(cx, cz, curPos.Y)
								if cgy ~= nil and ((cgy + standH - curPos.Y) <= 9) then
									flatDir, nextX, nextZ, gy = cDir, cx, cz, cgy
									detourSign = (off >= 0) and 1 or -1
									detourUntil = now + 0.90
									foundAlt = true
									break
								end
							end
						end
						if not foundAlt and goalHollow then
							hrp.AssemblyLinearVelocity = Vector3.zero
							setRootCFrame(ch, CFrame.new(lastSafePos) * hrp.CFrame.Rotation)
							ms.quarantineState = "VOID_ABORT"
							break
						end
					end
				else
					detourSign = 0
				end
			end

			traveled = traveled + step

			-- Terrain-hugging Y solver: ONLY moves toward REAL verified solid ground, clamped <= 1.2 stud/frame up
			local desiredY = gy + standH
			if (not usingNav) and (curPos.Y - desiredY) > 22 and curPos.Y > (math.max(startPos.Y, finalPos.Y) + 16) then
				ms.quarantineState = "ALT_ABORT"
				break
			end
			local dy = math.clamp(desiredY - curPos.Y, -2.8, usingNav and 2.2 or 1.8)
			local nextY = curPos.Y + dy

			local nextPos = Vector3.new(nextX, nextY, nextZ)
			local nextCF = CFrame.lookAt(nextPos, nextPos + flatDir)
			hrp.AssemblyLinearVelocity = Vector3.zero
			hrp.AssemblyAngularVelocity = Vector3.zero
			setRootCFrame(ch, nextCF)
			RunService.Heartbeat:Wait()
		end
	end

	ms.lastElapsedSec = math.floor((os.clock() - startClock) * 100) / 100
	local endHrp = getHRP()
	ms.lastEndDist = endHrp and math.floor((Vector3.new(finalPos.X - endHrp.Position.X, 0, finalPos.Z - endHrp.Position.Z).Magnitude) * 10) / 10 or -1

	if tok == _moveToken then
		_moveActive = false
		ms.active = false
		setPhysicsHold("Glide", false)
		setNoclipOwner("Glide", false)
		if endHrp then
			local pe = ClientCtx.PE
			local endHum = getHum()
			local nowEnd = os.clock()
			local apJumping = (pe and type(pe.jumpingUntil) == "number" and nowEnd < pe.jumpingUntil)
				or (endHum and (endHum.Jump or endHum:GetState() == Enum.HumanoidStateType.Jumping))
			local apDodging = (pe and type(pe.dodgingUntil) == "number" and nowEnd < pe.dodgingUntil)
			if not apJumping and not apDodging then
				endHrp.AssemblyLinearVelocity = Vector3.zero
			end
		end
	end
	return completed and tok == _moveToken and isAliveEpoch()
end

local function moveToXZ(x, z, yHint, speedOpt, abortFn)
	local gy = findGroundY(x, z, yHint or 40)
	return moveToCFrame(CFrame.new(x, (gy or tonumber(yHint) or 4) + 2.7, z), speedOpt, abortFn)
end

-- Export shared primitives on ClientCtx
ClientCtx.isAliveEpoch      = isAliveEpoch
ClientCtx.regConn           = regConn
ClientCtx.regCleanup        = regCleanup
ClientCtx.regTask           = regTask
ClientCtx.bumpTaskTokens    = bumpTaskTokens
ClientCtx.spawnLoop         = spawnLoop

-- Spawn barrier hold: any move or input drops SpawnShield, so automation waits while it is up,
-- for at most S.guard.shieldHoldSec from the first time this character is seen shielded.
ClientCtx.ShieldHeldLoops = {
	AutoFarm = true, AutoCollectDrops = true, AutoQuestRunner = true, AutoLeveler = true,
	AutoFloorBoss = true, AutoGatherLoop = true, AutoChopLoop = true, AutoFishLoop = true, AutoTame = true,
}
function ClientCtx.shieldHoldLeft()
	local ch = getChar()
	if not ch or ch:GetAttribute("SpawnShield") ~= true then return 0 end
	local hold = tonumber(S.guard.shieldHoldSec) or 20
	if ClientCtx.ShieldHoldChar ~= ch then
		ClientCtx.ShieldHoldChar = ch
		ClientCtx.ShieldHoldSince = os.clock()
		if hold > 0 then
			notify("Spawn Barrier", ("Automation waits up to %ds. Moving ends the barrier."):format(hold), 5)
		end
	end
	return math.max(0, ClientCtx.ShieldHoldSince + hold - os.clock())
end
ClientCtx.getChar           = getChar
ClientCtx.getHRP            = getHRP
ClientCtx.getHum            = getHum
ClientCtx.isLocalAlive      = isLocalAlive
ClientCtx.getPingSec        = getPingSec
ClientCtx.getLivePingSec    = getLivePingSec
ClientCtx.getOneWayPingSec  = getOneWayPingSec
ClientCtx.getMobCF          = getMobCF
ClientCtx.getModelPos       = getModelPos
ClientCtx.resolveMobHandle  = resolveMobHandle
ClientCtx.resolveMobModel   = resolveMobModel
ClientCtx.getMobHP          = getMobHP
ClientCtx.isMobAlive        = isMobAlive
ClientCtx.isBossModel       = isBossModel
ClientCtx.isPhantomModel    = isPhantomModel
ClientCtx.getMobDisplayName = getMobDisplayName
ClientCtx.getMobId          = getMobId
ClientCtx.isMobWarded       = isMobWarded
ClientCtx.isInertMob        = isInertMob
ClientCtx.getAllMobs         = getAllMobs
ClientCtx.getSpawnZoneNames = getSpawnZoneNames
ClientCtx.getSpawnZoneCFrame= getSpawnZoneCFrame
ClientCtx.parseZoneLevelRange = parseZoneLevelRange
ClientCtx.getSpawnZoneForMob= getSpawnZoneForMob
ClientCtx.getCharBaseParts  = getCharBaseParts
ClientCtx.setNoclipOwner    = setNoclipOwner
ClientCtx.clearNoclipOwners = clearNoclipOwners
ClientCtx.isNoclipActive    = isNoclipActive
ClientCtx.isCharOverlappingSolid = isCharOverlappingSolid
ClientCtx.setPhysicsHold    = setPhysicsHold
ClientCtx.hasWallAhead      = hasWallAhead
ClientCtx.findGroundY       = findGroundY
ClientCtx.getStandHeight    = getStandHeight
ClientCtx.getLegalSprintCap = getLegalSprintCap
ClientCtx.getStealthSpeedCap= getStealthSpeedCap
ClientCtx.setRootCFrame     = setRootCFrame
ClientCtx.setFlatFacing     = setFlatFacing
ClientCtx.cancelMove        = cancelMove
ClientCtx.isMoveActive      = isMoveActive
ClientCtx.isMoveQuarantined = function() return os.clock() < _movePausedUntil end
ClientCtx.buildWorldRaycastParams = buildWorldRaycastParams
ClientCtx.moveToCFrame      = moveToCFrame
ClientCtx.moveToXZ          = moveToXZ

function ClientCtx.getUnderfootSpeedScale()
	local frostSlow = LocalPlayer:GetAttribute("FrostSlow")
	local deepSnow = LocalPlayer:GetAttribute("DeepSnow")
	if frostSlow == nil and deepSnow == nil then
		return 1.0
	end
	local msMod = LS.shared("MoveSpeed")
	if type(msMod) == "table" and type(msMod.underfoot) == "function" then
		local okU, mult = pcall(msMod.underfoot, frostSlow, deepSnow)
		if okU and type(mult) == "number" and mult == mult then
			return math.clamp(mult, 0.45, 1.0)
		end
	end
	local fs = (type(frostSlow) == "number" and frostSlow == frostSlow) and math.clamp(frostSlow, 0.45, 1.0) or 1.0
	local ds = (type(deepSnow) == "number" and deepSnow == deepSnow) and math.clamp(deepSnow, 0, 1) or 0
	return math.min(fs, 1 - 0.28 * ds)
end

function ClientCtx.getCurrentFloor()
	local fd = LS.shared("FloorData")
	if type(fd) == "table" then
		if type(fd.here) == "function" then
			local ok, fl = pcall(fd.here)
			if ok and type(fl) == "number" and fl >= 1 then
				return fl
			end
		end
		if type(fd.Floors) == "table" then
			local pid = game.PlaceId
			for _, f in ipairs(fd.Floors) do
				if type(f) == "table" and f.place == pid and type(f.floor) == "number" then
					return f.floor
				end
			end
		end
	end
	return tonumber(LocalPlayer:GetAttribute("Floor")) or 1
end

local _bossTravelSeq = 0
local _origCancelMove = cancelMove
cancelMove = function()
	_bossTravelSeq = _bossTravelSeq + 1
	return _origCancelMove()
end
ClientCtx.cancelMove = cancelMove

local function getLabyrinthEntry(floorNum, levelNum)
	local lm = LS.shared("LabyrinthMaps")
	if type(lm) ~= "table" or type(lm.list) ~= "table" then return nil, nil end
	for _, entry in ipairs(lm.list) do
		if type(entry) == "table" and entry.floor == floorNum then
			if levelNum == nil or entry.level == levelNum then
				return entry, lm
			end
		end
	end
	return nil, lm
end

local function labCellWorldPos(entry, c, r, yOffset)
	if not (entry and entry.origin and entry.cell) then return nil end
	return Vector3.new(
		entry.origin.X + (c + 0.5) * entry.cell,
		entry.origin.Y + (yOffset or 2.5),
		entry.origin.Z + (r + 0.5) * entry.cell
	)
end

local function labApproachPos(entry, outset)
	if not (entry and entry.origin and entry.cell and entry.entrance) then return nil end
	local ent = entry.entrance
	local cx = entry.origin.X + (ent.c + 0.5) * entry.cell
	local cz = entry.origin.Z + (ent.r + 0.5) * entry.cell
	local d = (entry.cell * 0.5) + (outset or 20)
	if ent.side == "N" then
		cz = cz - d
	elseif ent.side == "S" then
		cz = cz + d
	elseif ent.side == "W" then
		cx = cx - d
	elseif ent.side == "E" then
		cx = cx + d
	end
	return Vector3.new(cx, entry.origin.Y + 2.5, cz)
end

function ClientCtx.getLabyrinthEntrancePos(floorNum, outset)
	local fl = tonumber(floorNum) or ClientCtx.getCurrentFloor()
	local entry = getLabyrinthEntry(fl, fl == 3 and 1 or nil)
	return labApproachPos(entry, outset)
end

local function findLiveBossDoorTarget(floorNum)
	for _, bd in ipairs(CollectionService:GetTagged("BossDoor")) do
		if bd:IsA("Model") or bd:IsA("BasePart") then
			local attrFloor = bd:GetAttribute("Floor")
			if attrFloor == nil or tonumber(attrFloor) == floorNum then
				local anchor = bd:FindFirstChild("PromptAnchor", true)
				if anchor and anchor:IsA("Attachment") then
					local look = bd:GetPivot().LookVector
					local flatLook = Vector3.new(look.X, 0, look.Z)
					local offset = flatLook.Magnitude > 0.1 and (flatLook.Unit * 7.0) or Vector3.new(0, 0, -7.0)
					return anchor.WorldPosition + offset, bd
				end
				local trim = bd:FindFirstChild("Trim") or bd:FindFirstChild("Stone") or bd:FindFirstChildWhichIsA("BasePart")
				if trim and trim:IsA("BasePart") then
					return trim.Position, bd
				end
				local okP, cf = pcall(function() return bd:GetPivot() end)
				if okP and typeof(cf) == "CFrame" then
					return cf.Position, bd
				end
			end
		end
	end
	local fd = LS.shared("FloorData")
	local floorParts = nil
	if type(fd) == "table" and type(fd.MapFolders) == "table" and type(fd.MapFolders[floorNum]) == "string" then
		floorParts = Workspace:FindFirstChild(fd.MapFolders[floorNum])
	end
	if not floorParts then
		floorParts = Workspace:FindFirstChild("Floor" .. tostring(floorNum) .. "Parts")
	end
	local markers = floorParts and floorParts:FindFirstChild("Markers")
	local mDoor = markers and markers:FindFirstChild("bossDoor")
	if mDoor and mDoor:IsA("BasePart") then
		return mDoor.Position, mDoor
	end
	return nil, nil
end

local function findWorldMapLabelPos(floorNum, labelName, yHint)
	local wm = LS.shared("WorldMaps")
	if type(wm) ~= "table" or type(wm.list) ~= "table" then return nil end
	local targetLower = tostring(labelName):lower()
	for _, m in ipairs(wm.list) do
		if type(m) == "table" and m.floor == floorNum and type(m.labels) == "table" then
			for _, lbl in ipairs(m.labels) do
				if type(lbl) == "table" and type(lbl.name) == "string" and lbl.name:lower() == targetLower then
					return Vector3.new(tonumber(lbl.x) or 0, tonumber(yHint) or 4, tonumber(lbl.z) or 0)
				end
			end
		end
	end
	return nil
end

local function triggerNearestPrompt(nearPos, maxDist, preferredNames)
	if type(fireproximityprompt) ~= "function" then return false end
	local bestPrompt, bestScore = nil, math.huge
	for _, inst in ipairs(Workspace:GetDescendants()) do
		if inst:IsA("ProximityPrompt") and inst.Enabled then
			local pPos = nil
			local p = inst.Parent
			if p and p:IsA("Attachment") then
				pPos = p.WorldPosition
			elseif p and p:IsA("BasePart") then
				pPos = p.Position
			elseif p and p:IsA("Model") then
				local okP, cf = pcall(function() return p:GetPivot() end)
				if okP and typeof(cf) == "CFrame" then pPos = cf.Position end
			end
			if pPos then
				local d = (pPos - nearPos).Magnitude
				if d <= (maxDist or 24) then
					local bonus = 0
					if type(preferredNames) == "table" then
						for idx, nm in ipairs(preferredNames) do
							if inst.Name == nm or inst.ObjectText == nm then
								bonus = -100 + idx
								break
							end
						end
					end
					local sc = d + bonus
					if sc < bestScore then
						bestScore = sc
						bestPrompt = inst
					end
				end
			end
		end
	end
	if bestPrompt then
		local okF = pcall(fireproximityprompt, bestPrompt)
		return okF
	end
	return false
end

local function glideDirectGroundedNoclip(mySeq, targetPos, speedOpt, faceTargetPos)
	local ch = getChar()
	local hrp = getHRP(ch)
	local hum = getHum(ch)
	if not (ch and hrp and hum and hum.Health > 0) then return false end

	local ms = ClientCtx.MovementStatus
	setPhysicsHold("Glide", true)
	setNoclipOwner("Glide", true)
	_moveActive = true
	ms.active = true
	ms.quarantineState = "GLIDE"
	ms.lastMode = "NOCLIP_PASS"

	local baseSpd = math.clamp(tonumber(speedOpt) or tonumber(S.travel.glideSpeed) or 24, 14, 24)
	local startPos = hrp.Position
	local totalFlat = Vector3.new(targetPos.X - startPos.X, 0, targetPos.Z - startPos.Z).Magnitude
	local lastT = os.clock()
	local deadline = lastT + math.max(15, totalFlat / math.max(14, baseSpd * 0.75) + 12)
	local arrived = false
	local pauseCount = 0

	pcall(function()
		while isAliveEpoch() and _bossTravelSeq == mySeq and os.clock() < deadline do
			ch = getChar()
			hrp = getHRP(ch)
			hum = getHum(ch)
			if not (ch and hrp and hum and hum.Health > 0) then break end
			if os.clock() < _movePausedUntil then
				if ms.quarantineState == "COOLDOWN" or pauseCount >= 6 then
					break
				end
				pauseCount = pauseCount + 1
				local pauseStart = os.clock()
				while os.clock() < _movePausedUntil and isAliveEpoch() and _bossTravelSeq == mySeq do
					if ms.quarantineState == "COOLDOWN" then break end
					local pHrp = getHRP()
					if pHrp then
						pHrp.AssemblyLinearVelocity = Vector3.zero
						pHrp.AssemblyAngularVelocity = Vector3.zero
					end
					RunService.Heartbeat:Wait()
				end
				if ms.quarantineState == "COOLDOWN" or not isAliveEpoch() or _bossTravelSeq ~= mySeq then
					break
				end
				deadline = deadline + (os.clock() - pauseStart) + 0.5
				lastT = os.clock()
				continue
			end

			local now = os.clock()
			local dt = math.clamp(now - lastT, 0.005, 0.05)
			lastT = now
			local cur = hrp.Position
			local delta = Vector3.new(targetPos.X - cur.X, 0, targetPos.Z - cur.Z)
			local dist = delta.Magnitude
			if dist <= 3.0 then
				local lookPt = faceTargetPos or (cur + Vector3.new(0, 0, 1))
				local lookFlat = Vector3.new(lookPt.X - targetPos.X, 0, lookPt.Z - targetPos.Z)
				local arrGy = findGroundY(targetPos.X, targetPos.Z, cur.Y + 3.5, false)
				local arrY = arrGy and (arrGy + getStandHeight(ch)) or targetPos.Y
				local arrPos = Vector3.new(targetPos.X, arrY, targetPos.Z)
				for _, bp in ipairs(getCharBaseParts(ch)) do
					bp.CanCollide = false
				end
				if lookFlat.Magnitude > 0.05 then
					hrp.CFrame = CFrame.lookAt(arrPos, arrPos + lookFlat.Unit)
				else
					hrp.CFrame = CFrame.new(arrPos)
				end
				hrp.AssemblyLinearVelocity = Vector3.zero
				hrp.AssemblyAngularVelocity = Vector3.zero
				arrived = true
				break
			end

			local curSpd = math.clamp(math.min(baseSpd, type(ms.speedCap) == "number" and ms.speedCap or baseSpd), 14, 24)
			local ufScale = (type(ClientCtx.getUnderfootSpeedScale) == "function") and ClientCtx.getUnderfootSpeedScale() or 1.0
			curSpd = math.max(8, curSpd * ufScale)
			local stepMax = tonumber(S.travel.safeStepMax) or 1.4
			local step = math.min(curSpd * dt, dist, stepMax)
			local dir = delta.Unit
			local nx = cur.X + dir.X * step
			local nz = cur.Z + dir.Z * step
			local gy = findGroundY(nx, nz, cur.Y + 3.0, false)
			local standH = getStandHeight(ch)
			local frac = totalFlat > 1 and math.clamp(1 - dist / totalFlat, 0, 1) or 1
			local interpY = startPos.Y + (targetPos.Y - startPos.Y) * frac
			local tgtY = gy and (gy + standH) or interpY
			local dy = math.clamp(tgtY - cur.Y, -2.2, 2.0)
			local nextPos = Vector3.new(nx, cur.Y + dy, nz)
			for _, bp in ipairs(getCharBaseParts(ch)) do
				bp.CanCollide = false
			end
			setRootCFrame(ch, CFrame.lookAt(nextPos, nextPos + dir))
			hrp.AssemblyLinearVelocity = Vector3.zero
			hrp.AssemblyAngularVelocity = Vector3.zero
			ms.effectiveSpeed = curSpd
			RunService.Heartbeat:Wait()
		end
	end)

	_moveActive = false
	ms.active = false
	setNoclipOwner("Glide", false)
	setPhysicsHold("Glide", false)
	return arrived and isAliveEpoch() and _bossTravelSeq == mySeq
end

-- Safe grounded travel to Floor 1 Labyrinth BaseCamp (Aldric, outside Labyrinth entrance)
function ClientCtx.travelToF1Labyrinth(mySeq)
	if not mySeq then
		cancelMove()
		mySeq = _bossTravelSeq
	end
	task.spawn(function()
		notify("Travel", "Gliding grounded to F1 Labyrinth (BaseCamp)...", 3.0)
		if type(ClientCtx.talkToNPC) == "function" then
			ClientCtx.talkToNPC("Aldric", function() return not isAliveEpoch() or _bossTravelSeq ~= mySeq end)
		end
		if not isAliveEpoch() or _bossTravelSeq ~= mySeq then return end
		task.wait(0.3)
		local rem = LS.getRemotes()
		if rem and rem.QuestRequest then
			pcall(rem.QuestRequest.FireServer, rem.QuestRequest, "Close")
		end
		notify("Travel", "Arrived at F1 Labyrinth BaseCamp (Aldric).", 3.0)
	end)
end

-- Safe 2-step travel to Floor 1 BossDoor (Illfang):
-- Step 1: 100% grounded glide to Aldric at BaseCamp (reaches Labyrinth elevation Y~47 without triggering anti-fly).
-- Step 2: Noclip along Labyrinth floor (Y=48.5, <=24 st/s) directly to BossDoor (0, 48.5, -2152).
function ClientCtx.travelToF1BossDoor(mySeq)
	if not mySeq then
		cancelMove()
		mySeq = _bossTravelSeq
	end
	task.spawn(function()
		local ch = getChar()
		local hrp = getHRP(ch)
		local hum = getHum(ch)
		if not (hrp and hum and hum.Health > 0) then return end

		-- Step 1: Reach BaseCamp / Labyrinth elevation grounded first (never lift HRP.Y into open air!)
		if hrp.Position.Y < 42 or hrp.Position.Z > -1450 then
			notify("Travel", "Step 1/2: Grounded glide -> BaseCamp (Aldric)...", 3.0)
			if type(ClientCtx.talkToNPC) == "function" then
				ClientCtx.talkToNPC("Aldric", function() return not isAliveEpoch() or _bossTravelSeq ~= mySeq end)
			end
			if not isAliveEpoch() or _bossTravelSeq ~= mySeq then return end
			task.wait(0.35)
			local rem = LS.getRemotes()
			if rem and rem.QuestRequest then
				pcall(rem.QuestRequest.FireServer, rem.QuestRequest, "Close")
			end
		end

		ch = getChar()
		hrp = getHRP(ch)
		hum = getHum(ch)
		if not (isAliveEpoch() and _bossTravelSeq == mySeq and hrp and hum and hum.Health > 0) then return end

		-- Step 2: Labyrinth floor Noclip along Y = 48.5 straight to BossDoor (0, 48.5, -2152)
		notify("Travel", "Step 2/2: Labyrinth floor -> F1 BossDoor...", 3.0)
		local targetPos = Vector3.new(0, 48.5, -2152)
		local speed = math.clamp(tonumber(S.travel.glideSpeed) or 24, 14, 24)
		setNoclipOwner("Glide", true)
		_moveActive = true
		ClientCtx.MovementStatus.active = true
		local lastT = os.clock()
		local arrived = false

		while isAliveEpoch() and _bossTravelSeq == mySeq and hrp.Parent and hum.Parent and hum.Health > 0 do
			local dt = math.clamp(os.clock() - lastT, 0.005, 0.08)
			lastT = os.clock()
			local cur = hrp.Position
			local delta = targetPos - cur
			local dist = delta.Magnitude
			if dist <= 3.0 then
				hrp.CFrame = CFrame.new(targetPos, targetPos + Vector3.new(0, 0, -1))
				hrp.AssemblyLinearVelocity = Vector3.zero
				arrived = true
				break
			end
			local stepDist = math.min(speed * dt, dist)
			local nextPos = cur + delta.Unit * stepDist
			local look = Vector3.new(delta.X, 0, delta.Z)
			if look.Magnitude > 0.05 then
				setRootCFrame(ch, CFrame.new(nextPos, nextPos + look.Unit))
			else
				setRootCFrame(ch, CFrame.new(nextPos))
			end
			hrp.AssemblyLinearVelocity = Vector3.zero
			RunService.Heartbeat:Wait()
		end

		setNoclipOwner("Glide", false)
		_moveActive = false
		ClientCtx.MovementStatus.active = false
		if arrived and _bossTravelSeq == mySeq then
			notify("Travel", "Arrived at F1 BossDoor!", 3.5)
		end
	end)
end

-- Safe grounded travel to Floor 2 Labyrinth entrance (LabyrinthMaps.Floor2, verified on PlaceVersion 2485)
function ClientCtx.travelToF2Labyrinth(mySeq)
	if not mySeq then
		cancelMove()
		mySeq = _bossTravelSeq
	end
	task.spawn(function()
		local entry = getLabyrinthEntry(2)
		local target = labApproachPos(entry, 18) or Vector3.new(124, 2.5, 2093.3)
		notify("Travel", "Gliding grounded to F2 Labyrinth entrance...", 3.0)
		local ok = moveToCFrame(CFrame.new(target), nil, function()
			return not isAliveEpoch() or _bossTravelSeq ~= mySeq
		end)
		if ok and isAliveEpoch() and _bossTravelSeq == mySeq then
			notify("Travel", "Arrived at F2 Labyrinth entrance!", 3.5)
		elseif isAliveEpoch() and _bossTravelSeq == mySeq then
			notify("Travel", "F2 Labyrinth glide stopped before arrival.", 3.0)
		end
	end)
end

-- Safe 2-step travel to Floor 2 BossDoor (Asterius / Nato / Baran):
-- Step 1: Grounded glide to F2 Labyrinth entrance (124, ~0, 2093.3 -> 2151.3) via Urbus gates.
-- Step 2: Direct grounded noclip straight through Labyrinth to BossDoor PromptAnchor (123.9, 4.6, 3034.6).
function ClientCtx.travelToF2BossDoor(mySeq)
	if not mySeq then
		cancelMove()
		mySeq = _bossTravelSeq
	end
	task.spawn(function()
		local ch = getChar()
		local hrp = getHRP(ch)
		local hum = getHum(ch)
		if not (hrp and hum and hum.Health > 0) then return end

		local entry, lm = getLabyrinthEntry(2)
		local insideLab = (hrp.Position.Z >= 2090 and hrp.Position.X >= -640 and hrp.Position.X <= 885)
			or (entry and lm and type(lm.at) == "function" and select(1, lm.at(2, hrp.Position)) == entry)

		if not insideLab then
			local approach = labApproachPos(entry, 16) or Vector3.new(124, 2.5, 2095.3)
			local entMouth = entry and labCellWorldPos(entry, entry.entrance.c, entry.entrance.r, 2.5) or Vector3.new(124, 2.5, 2151.3)
			notify("Travel", "Step 1/2: Gliding grounded -> F2 Labyrinth entrance...", 3.0)
			if Vector3.new(approach.X - hrp.Position.X, 0, approach.Z - hrp.Position.Z).Magnitude > 14 then
				local ok1 = moveToCFrame(CFrame.new(approach), nil, function()
					return not isAliveEpoch() or _bossTravelSeq ~= mySeq
				end)
				if not ok1 or not isAliveEpoch() or _bossTravelSeq ~= mySeq then return end
			end
			local okMouth = moveToCFrame(CFrame.new(entMouth), nil, function()
				return not isAliveEpoch() or _bossTravelSeq ~= mySeq
			end)
			if not okMouth or not isAliveEpoch() or _bossTravelSeq ~= mySeq then return end
		end

		ch = getChar()
		hrp = getHRP(ch)
		if not (isAliveEpoch() and _bossTravelSeq == mySeq and hrp) then return end

		notify("Travel", "Step 2/2: Noclip straight -> F2 BossDoor...", 3.0)
		local doorTarget, doorModel = findLiveBossDoorTarget(2)
		doorTarget = doorTarget or Vector3.new(123.9, 4.6, 3034.6)
		local facePos = Vector3.new(123.9, 4.6, 3044.1)
		if doorModel then
			local okP, cf = pcall(function() return doorModel:GetPivot() end)
			if okP and typeof(cf) == "CFrame" then facePos = cf.Position end
		end
		local okDoor = glideDirectGroundedNoclip(mySeq, doorTarget, nil, facePos)
		if okDoor and isAliveEpoch() and _bossTravelSeq == mySeq then
			notify("Travel", "Arrived at F2 BossDoor!", 3.5)
		end
	end)
end

-- Safe grounded travel to Floor 3 Labyrinth (overworld labyrinthDoor or HeartwoodLabyrinth entry)
function ClientCtx.travelToF3Labyrinth(mySeq)
	if not mySeq then
		cancelMove()
		mySeq = _bossTravelSeq
	end
	task.spawn(function()
		local ch = getChar()
		local hrp = getHRP(ch)
		if not hrp then return end
		local hd = LS.shared("HeartwoodData")
		local okHw, resHw = pcall(function()
			return type(hd) == "table" and type(hd.inLabyrinth) == "function" and hd.inLabyrinth(hrp.Position)
		end)
		local inHeartwood = okHw and resHw == true
		if inHeartwood then
			local entryPos = (hd.Origin or Vector3.new(-4000, 200, -1300)) + Vector3.new(0, 3.4, 60)
			notify("Travel", "Inside HeartwoodLabyrinth — gliding to Entry...", 3.0)
			local ok = moveToCFrame(CFrame.new(entryPos), nil, function()
				return not isAliveEpoch() or _bossTravelSeq ~= mySeq
			end)
			if ok and isAliveEpoch() and _bossTravelSeq == mySeq then
				notify("Travel", "Arrived at F3 Heartwood Entry.", 3.0)
			end
			return
		end

		local f3Parts = Workspace:FindFirstChild("Floor3Parts")
		local markers = f3Parts and f3Parts:FindFirstChild("Markers")
		local labMarker = markers and (markers:FindFirstChild("labyrinthDoor") or markers:FindFirstChild("labyrinthEntrance"))
		local target = (labMarker and labMarker:IsA("BasePart") and labMarker.Position)
			or findWorldMapLabelPos(3, "Labyrinth", 4)
			or Vector3.new(0, 4, -960)
		notify("Travel", "Gliding grounded to F3 Labyrinth entrance...", 3.0)
		local ok = moveToCFrame(CFrame.new(target), nil, function()
			return not isAliveEpoch() or _bossTravelSeq ~= mySeq
		end)
		if ok and isAliveEpoch() and _bossTravelSeq == mySeq then
			-- Re-snap if streamed labyrinthDoor marker appeared
			local f3p2 = Workspace:FindFirstChild("Floor3Parts")
			local mk2 = f3p2 and f3p2:FindFirstChild("Markers")
			local lm2 = mk2 and (mk2:FindFirstChild("labyrinthDoor") or mk2:FindFirstChild("labyrinthEntrance"))
			if lm2 and lm2:IsA("BasePart") then
				local h2 = getHRP()
				if h2 and (lm2.Position - h2.Position).Magnitude > 10 then
					moveToCFrame(CFrame.new(lm2.Position), nil, function()
						return not isAliveEpoch() or _bossTravelSeq ~= mySeq
					end)
				end
			end
			notify("Travel", "Arrived at F3 Labyrinth entrance!", 3.5)
		end
	end)
end

-- Safe multi-tier travel to Floor 3 BossDoor (HeartwoodLabyrinth: Roots -> Heartwood -> Crown -> Summit):
-- Coordinates verified from ReplicatedStorage.Shared.HeartwoodData, LabyrinthMaps & Cmdr.Destinations.
function ClientCtx.travelToF3BossDoor(mySeq)
	if not mySeq then
		cancelMove()
		mySeq = _bossTravelSeq
	end
	task.spawn(function()
		local ch = getChar()
		local hrp = getHRP(ch)
		local hum = getHum(ch)
		if not (hrp and hum and hum.Health > 0) then return end

		local hd = LS.shared("HeartwoodData")
		local lm = LS.shared("LabyrinthMaps")
		local function isPosInHeartwood(p)
			if not p or type(hd) ~= "table" or type(hd.inLabyrinth) ~= "function" then return false end
			local okH, rH = pcall(hd.inLabyrinth, p)
			return okH and rH == true
		end
		local inHeartwood = isPosInHeartwood(hrp.Position)

		-- Check if already at Summit / overworld BossDoor
		local liveDoor, liveObj = findLiveBossDoorTarget(3)
		if liveDoor and (not inHeartwood) and (hrp.Position.Y >= 480 or (liveDoor - hrp.Position).Magnitude <= 350) then
			notify("Travel", "Gliding to F3 BossDoor...", 3.0)
			if moveToCFrame(CFrame.new(liveDoor), nil, function() return not isAliveEpoch() or _bossTravelSeq ~= mySeq end) then
				notify("Travel", "Arrived at F3 BossDoor!", 3.5)
			end
			return
		end

		-- Step 1: Enter HeartwoodLabyrinth from F3 overworld if outside
		if not inHeartwood then
			local f3Parts = Workspace:FindFirstChild("Floor3Parts")
			local markers = f3Parts and f3Parts:FindFirstChild("Markers")
			local labMarker = markers and (markers:FindFirstChild("labyrinthDoor") or markers:FindFirstChild("labyrinthEntrance"))
			local target = (labMarker and labMarker:IsA("BasePart") and labMarker.Position)
				or findWorldMapLabelPos(3, "Labyrinth", 4)
				or Vector3.new(0, 4, -960)
			notify("Travel", "Step 1: Gliding -> F3 Labyrinth Door...", 3.0)
			local ok = moveToCFrame(CFrame.new(target), nil, function()
				return not isAliveEpoch() or _bossTravelSeq ~= mySeq
			end)
			if not ok or not isAliveEpoch() or _bossTravelSeq ~= mySeq then return end
			local f3p2 = Workspace:FindFirstChild("Floor3Parts")
			local mk2 = f3p2 and f3p2:FindFirstChild("Markers")
			local lm2 = mk2 and (mk2:FindFirstChild("labyrinthDoor") or mk2:FindFirstChild("labyrinthEntrance"))
			local promptPos = (lm2 and lm2:IsA("BasePart") and lm2.Position) or getHRP() and getHRP().Position or target
			if lm2 and lm2:IsA("BasePart") and getHRP() and (lm2.Position - getHRP().Position).Magnitude > 10 then
				moveToCFrame(CFrame.new(lm2.Position), nil, function()
					return not isAliveEpoch() or _bossTravelSeq ~= mySeq
				end)
			end
			triggerNearestPrompt(promptPos, 28)
			local waitEnd = os.clock() + 5.0
			while os.clock() < waitEnd and isAliveEpoch() and _bossTravelSeq == mySeq do
				local h = getHRP()
				if h and isPosInHeartwood(h.Position) then
					inHeartwood = true
					break
				end
				task.wait(0.2)
			end
			if not inHeartwood then
				notify("Travel", "At F3 Labyrinth Door — enter manually to continue through Heartwood.", 4.0)
				return
			end
		end

		if type(hd) ~= "table" or type(lm) ~= "table" then return end
		local stairAnchors = {
			Vector3.new(-3872, 248.3, -152.4),
			Vector3.new(-4000, 340.4, -1231.7),
			Vector3.new(-3872, 429.6, -280.3),
		}

		local function isHallOutGateSealed(hallIdx)
			local hall = type(hd.Halls) == "table" and hd.Halls[hallIdx]
			if not (hall and hall.outGate and hall.outGate.p and hd.Origin) then return false end
			local gatePos = hd.Origin + hall.outGate.p
			for _, fname in ipairs({ "ClientTreeGates", hd.Folder or "HeartwoodLabyrinth" }) do
				local folder = Workspace:FindFirstChild(fname)
				if folder then
					for _, g in ipairs(folder:GetChildren()) do
						local okP, cf = pcall(function() return g:GetPivot() end)
						if okP and typeof(cf) == "CFrame" and (cf.Position - gatePos).Magnitude < 25 then
							if g:GetAttribute("Sealed") == true then return true end
						end
					end
				end
			end
			return false
		end

		-- Step 2: Traverse remaining Heartwood levels (1=Roots -> 2=Heartwood -> 3=Crown)
		local startLvl = (type(hd.levelAt) == "function" and getHRP() and hd.levelAt(getHRP().Position)) or 1
		if type(startLvl) ~= "number" or startLvl < 1 or startLvl > 3 then
			local curY = getHRP() and getHRP().Position.Y or 200
			startLvl = (curY >= 370) and 3 or ((curY >= 280) and 2 or 1)
		end

		for lvl = startLvl, 3 do
			if not isAliveEpoch() or _bossTravelSeq ~= mySeq then return end
			local curH = getHRP()
			if not curH then return end
			local entry = getLabyrinthEntry(3, lvl)
			local levelDef = type(hd.Levels) == "table" and hd.Levels[lvl]
			local tierExit = (levelDef and levelDef.exit and hd.Origin) and (hd.Origin + levelDef.exit)
				or (entry and entry.door and labCellWorldPos(entry, entry.door.c, entry.door.r, 2.5))
			if tierExit then
				notify("Travel", ("F3 Tier %d/3 (%s) -> noclip to stair..."):format(lvl, tostring(entry and entry.levelName or lvl)), 3.0)
				if not glideDirectGroundedNoclip(mySeq, tierExit) then return end
			end

			local hall = type(hd.Halls) == "table" and hd.Halls[lvl]
			if hall and hd.Origin then
				local stairPos = stairAnchors[lvl]
				local landPos = hall.landing and (hd.Origin + hall.landing) or nil
				local doorPos = hall.door and (hd.Origin + hall.door) or nil
				if stairPos then
					if not moveToCFrame(CFrame.new(stairPos), nil, function() return not isAliveEpoch() or _bossTravelSeq ~= mySeq end) then
						if not glideDirectGroundedNoclip(mySeq, stairPos) then return end
					end
				end
				if isHallOutGateSealed(lvl) then
					notify("Travel", ("Hall %d roots sealed — waiting for hall wave clear..."):format(lvl), 4.0)
					while isAliveEpoch() and _bossTravelSeq == mySeq and isHallOutGateSealed(lvl) do
						task.wait(0.4)
					end
					if not isAliveEpoch() or _bossTravelSeq ~= mySeq then return end
				end
				if landPos then
					if not moveToCFrame(CFrame.new(landPos), nil, function() return not isAliveEpoch() or _bossTravelSeq ~= mySeq end) then
						if not glideDirectGroundedNoclip(mySeq, landPos) then return end
					end
				end
				if lvl == 3 and doorPos then
					if not moveToCFrame(CFrame.new(doorPos), nil, function() return not isAliveEpoch() or _bossTravelSeq ~= mySeq end) then
						if not glideDirectGroundedNoclip(mySeq, doorPos) then return end
					end
					triggerNearestPrompt(doorPos, 24)
					local waitSum = os.clock() + 5.0
					while os.clock() < waitSum and isAliveEpoch() and _bossTravelSeq == mySeq do
						local h = getHRP()
						if h and not isPosInHeartwood(h.Position) then break end
						task.wait(0.2)
					end
				end
			end
		end

		if not isAliveEpoch() or _bossTravelSeq ~= mySeq then return end
		local finalDoor = findLiveBossDoorTarget(3)
		if finalDoor then
			notify("Travel", "Gliding to F3 BossDoor...", 3.0)
			if moveToCFrame(CFrame.new(finalDoor), nil, function() return not isAliveEpoch() or _bossTravelSeq ~= mySeq end) then
				notify("Travel", "Arrived at F3 BossDoor!", 3.5)
			end
		else
			notify("Travel", "Reached top of F3 Heartwood Crown!", 3.5)
		end
	end)
end

function ClientCtx.travelToLabyrinth(floorOpt)
	cancelMove()
	local mySeq = _bossTravelSeq
	local fl = tonumber(floorOpt) or (type(ClientCtx.getCurrentFloor) == "function" and ClientCtx.getCurrentFloor()) or 1
	if fl == 1 then
		return ClientCtx.travelToF1Labyrinth(mySeq)
	elseif fl == 2 then
		return ClientCtx.travelToF2Labyrinth(mySeq)
	elseif fl == 3 then
		return ClientCtx.travelToF3Labyrinth(mySeq)
	end
	notify("Travel", ("Labyrinth travel is not mapped for Floor %d yet."):format(fl), 3.5)
end

ClientCtx.findLiveBossDoorTarget = findLiveBossDoorTarget
ClientCtx.triggerNearestPrompt   = triggerNearestPrompt

function ClientCtx.travelToBossDoor(floorOpt)
	cancelMove()
	local mySeq = _bossTravelSeq
	local fl = tonumber(floorOpt) or (type(ClientCtx.getCurrentFloor) == "function" and ClientCtx.getCurrentFloor()) or 1
	if fl == 1 then
		return ClientCtx.travelToF1BossDoor(mySeq)
	elseif fl == 2 then
		return ClientCtx.travelToF2BossDoor(mySeq)
	elseif fl == 3 then
		return ClientCtx.travelToF3BossDoor(mySeq)
	elseif fl == 35 then
		local firPos = findWorldMapLabelPos(35, "The Giant Fir", 4) or Vector3.new(520, 4, -640)
		task.spawn(function()
			notify("Travel", "Gliding to F35 The Giant Fir (Nicholas)...", 3.0)
			if moveToCFrame(CFrame.new(firPos), nil, function() return not isAliveEpoch() or _bossTravelSeq ~= mySeq end) then
				notify("Travel", "Arrived at The Giant Fir!", 3.5)
			end
		end)
		return
	end
	local liveDoor = findLiveBossDoorTarget(fl)
	if liveDoor then
		task.spawn(function()
			notify("Travel", ("Gliding to F%d BossDoor..."):format(fl), 3.0)
			if moveToCFrame(CFrame.new(liveDoor), nil, function() return not isAliveEpoch() or _bossTravelSeq ~= mySeq end) then
				notify("Travel", ("Arrived at F%d BossDoor!"):format(fl), 3.5)
			end
		end)
		return
	end
	notify("Travel", ("BossDoor travel is not mapped for Floor %d yet."):format(fl), 3.5)
end
