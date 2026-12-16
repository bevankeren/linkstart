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
do
	local SUPPORTED_PLACE_VERSIONS = {
		[126607615038559] = { floor = "Floor 1", version = 4472, updated = "2026-12-15T03:37:43.488Z" }, -- Verified live on Link Start [RELEASE!] (Patch 3.2)
		[79696697291467]  = { floor = "Floor 2", version = nil,  updated = "2026-12-15T03:39:25.233Z" }, -- Verified Patch 3.2 publish timestamp via MarketplaceService
		[95274786237968]  = { floor = "Floor 3", version = nil,  updated = "2026-12-15T03:40:10.046Z" }, -- Verified Patch 3.2 publish timestamp via MarketplaceService
		[79592993776638]  = { floor = "Floor 4", version = nil,  updated = nil },                        -- Unverified PlaceVersion
	}

	local curPlaceId = game.PlaceId
	local curVersion = game.PlaceVersion
	local entry = SUPPORTED_PLACE_VERSIONS[curPlaceId]
	local versionOk = (entry ~= nil and entry.version ~= nil and curVersion == entry.version)
	if not versionOk and entry ~= nil and entry.version == nil and entry.updated ~= nil then
		local okMs, ms = pcall(game.GetService, game, "MarketplaceService")
		if okMs and ms then
			local okInfo, info = pcall(ms.GetProductInfo, ms, curPlaceId)
			if okInfo and type(info) == "table" and info.Updated == entry.updated then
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
		elseif entry.version == nil and entry.updated == nil then
			titleStr  = "Whoa! " .. entry.floor .. " Is Unchecked"
			placeVal  = entry.floor
			testedVal = "Unchecked"
			curVal    = "v" .. tostring(curVersion)
			badgeStr  = "UNTESTED!"
			bodyStr   = "Nobody has playtested this floor yet. Bugs might pop up — enter at your own risk!"
		else
			titleStr  = "Whoa! " .. entry.floor .. " Just Updated"
			placeVal  = entry.floor
			testedVal = entry.version ~= nil and ("v" .. tostring(entry.version)) or "Patch 3.2"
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

-- Load BeverlyLIB (Obsidian-Platinum overhaul), ThemeManager & SaveManager
local Library, ThemeManager, SaveManager
do
	local LIB_REPO = "https://raw.githubusercontent.com/bevankeren/BeverlyLIB/refs/heads/main/"
	local LIB_PIN  = "https://raw.githubusercontent.com/bevankeren/BeverlyLIB/b2dc65c/"
	local LIB_REV  = "b2dc65c"
	local LIB_URL  = LIB_REPO .. "Library.lua?v=" .. LIB_REV
	local TM_URL   = LIB_REPO .. "addons/ThemeManager.lua?v=" .. LIB_REV
	local SM_URL   = LIB_REPO .. "addons/SaveManager.lua?v=" .. LIB_REV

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
	Version        = "2.5",
	Edition        = "Premium", -- "Premium" (main.lua) | "Free" (main_free.lua)
	Epoch          = EPOCH,
	Unloading      = false,
	Unloaded       = false,
	InstallLocked  = false,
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
			local ok, err = pcall(fn)
			if not ok and err then
				-- Keep silent to ClientErrors by trapping inside pcall; warn only in debug mode
				if ClientCtx.S and ClientCtx.S.parry and ClientCtx.S.parry.verboseLog then
					warn(("[Fluffy:%s] %s"):format(tostring(name), tostring(err)))
				end
				task.wait(0.25)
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
		attachSpeed       = 30,                -- Short-range combat attach speed (separate from 24 st/s travel glide; auto-throttled on ServerMove)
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
		autoLearn         = true,              -- Learn & refine unknown AnimationId hit offsets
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
		attachSpeed       = 30,                      -- Independent combat attach speed for Auto Leveling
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
		antiAfk           = true,              -- Safe VirtualUser anti-AFK (never touches Player.Idled!)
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
		theme             = "Default",
		tabLayout         = "Top",
		notifySide        = "Right",
		hideName          = false,
		showIsland        = true,              -- Show minimized "Fluffy · Idle" top island pill when UI is hidden
		glideSpeed        = 24,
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
		if S.level then S.level.enabled = false; S.level.autoRestock = false; S.level.autoSell = false; S.level.includeBoss = false end
		if S.boss then S.boss.enabled = false end
		if S.quest then S.quest.enabled = false end
		if S.parry then S.parry.enabled = false; S.parry.showHitboxes = false; S.parry.debugMenu = false end
		if S.gather then S.gather.enabled = false; S.gather.autoBuyTool = false; S.gather.bazaarAutoSell = false end
		if S.chop then S.chop.enabled = false; S.chop.autoBuyTool = false; S.chop.bazaarAutoSell = false end
		if S.fish then S.fish.enabled = false; S.fish.underground = false; S.fish.autoBuyRod = false; S.fish.autoCook = false; S.fish.autoEatLuck = false; S.fish.autoFreshBait = false; S.fish.webhookOn = false end
		if S.tame then S.tame.enabled = false; S.tame.autoPatrol = false; S.tame.autoApproach = false; S.tame.autoFeed = false; S.tame.autoMountTame = false end
		if S.player then S.player.autoSprint = false; S.player.autoPickup = false; S.player.noclip = false; S.player.autoPot = false end
		if S.guard then S.guard.staffGuard = false; S.guard.proxGuard = false; S.guard.webhookEnabled = false end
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

-- Verified against StarterPlayer.StarterPlayerScripts.CombatClient state.unseen (PlaceVersion 3682):
-- CombatService Phantom spawns an invisible non-player character copy with Torso/UpperTorso & Head Transparency >= 0.99.
local function isPhantomModel(model)
	if typeof(model) ~= "Instance" or not model:IsA("Model") then
		return false
	end
	if Players:GetPlayerFromCharacter(model) ~= nil then
		return false
	end
	local po = LS.shared("PlayerOf")
	if po and type(po.character) == "function" then
		local ok, pl = pcall(po.character, model)
		if ok and pl ~= nil then
			return false
		end
	end
	local torso = model:FindFirstChild("Torso") or model:FindFirstChild("UpperTorso")
	local head = model:FindFirstChild("Head")
	if torso and head and torso:IsA("BasePart") and head:IsA("BasePart") then
		local torsoInvis = (torso.Transparency >= 0.99) or (torso.LocalTransparencyModifier >= 0.99)
		local headInvis  = (head.Transparency  >= 0.99) or (head.LocalTransparencyModifier  >= 0.99)
		if torsoInvis and headInvis then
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
	local sz = Workspace:FindFirstChild("SpawnZones")
	if sz then
		for _, p in ipairs(sz:GetChildren()) do
			if p:IsA("BasePart") then
				table.insert(names, p.Name)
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
-- Humanoid.WalkSpeed or disconnect LocalPlayer.Idled (TamperWatch).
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
		probeOrigin = Vector3.new(x, hit.Position.Y - 0.25, z)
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

local function setTravelSprint(on)
	local rem = LS.getRemotes()
	local cr = rem and rem.CombatRequest
	if not cr then return end
	local ch = getChar()
	if not ch then return end
	local isSprinting = ch:GetAttribute("Sprinting") == true
	if on and not isSprinting then
		pcall(cr.FireServer, cr, "Sprint", true)
	elseif (not on) and isSprinting then
		pcall(cr.FireServer, cr, "Sprint", false)
	end
end

local function cancelMove()
	_moveToken = _moveToken + 1
	_moveActive = false
	ClientCtx.MovementStatus.active = false
	setPhysicsHold("Glide", false)
	setNoclipOwner("Glide", false)
	setTravelSprint(false)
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
	for _, chunkD in ipairs({ 310, 240, 175 }) do
		for _, off in ipairs({ 0, 0.35, -0.35, 0.75, -0.75, 1.20, -1.20, 1.70, -1.70 }) do
			local ang = baseAng + off
			local cx = fromPos.X + math.cos(ang) * chunkD
			local cz = fromPos.Z + math.sin(ang) * chunkD
			local cgy = findGroundY(cx, cz, fromPos.Y, true)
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

	local baseSpeed = tonumber(speedOpt) or tonumber(S.travel.glideSpeed) or 24
	local maxAllowed = (type(speedOpt) == "number" and speedOpt > 24) and 26 or 24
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
ClientCtx.setRootCFrame     = setRootCFrame
ClientCtx.setFlatFacing     = setFlatFacing
ClientCtx.setTravelSprint   = setTravelSprint
ClientCtx.cancelMove        = cancelMove
ClientCtx.isMoveActive      = isMoveActive
ClientCtx.moveToCFrame      = moveToCFrame
ClientCtx.moveToXZ          = moveToXZ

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
	local floorParts = Workspace:FindFirstChild("Floor" .. tostring(floorNum) .. "Parts")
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

-- ============================================================================
-- FLUFFY (LINK START) — 02 COMBAT ACTION LOOP, AUTO FARM & DROP COLLECTION
-- ============================================================================
do (function()
	local Players           = game:GetService("Players")
	local RunService        = game:GetService("RunService")
	local Workspace         = game:GetService("Workspace")
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local LocalPlayer       = Players.LocalPlayer

	local S, LS             = ClientCtx.S, ClientCtx.LS
	local isAliveEpoch      = ClientCtx.isAliveEpoch
	local spawnLoop         = ClientCtx.spawnLoop
	local getChar           = ClientCtx.getChar
	local getHRP            = ClientCtx.getHRP
	local getHum            = ClientCtx.getHum
	local isLocalAlive      = ClientCtx.isLocalAlive
	local getMobCF          = ClientCtx.getMobCF
	local isMobAlive        = ClientCtx.isMobAlive
	local isBossModel       = ClientCtx.isBossModel
	local getMobId          = ClientCtx.getMobId
	local isMobWarded       = ClientCtx.isMobWarded
	local isInertMob        = ClientCtx.isInertMob
	local getMobDisplayName = ClientCtx.getMobDisplayName
	local getAllMobs         = ClientCtx.getAllMobs
	local getSpawnZoneCFrame= ClientCtx.getSpawnZoneCFrame
	local getSpawnZoneForMob= ClientCtx.getSpawnZoneForMob
	local setNoclipOwner    = ClientCtx.setNoclipOwner
	local hasWallAhead      = ClientCtx.hasWallAhead
	local findGroundY       = ClientCtx.findGroundY
	local getStandHeight    = ClientCtx.getStandHeight
	local setRootCFrame     = ClientCtx.setRootCFrame
	local setFlatFacing     = ClientCtx.setFlatFacing
	local cancelMove        = ClientCtx.cancelMove
	local moveToCFrame      = ClientCtx.moveToCFrame
	local isMoveActive      = ClientCtx.isMoveActive

	local Combat = {
		currentTarget     = nil,
		targetName        = "None",
		status            = "Idle",
		playerGuardPaused = false,
		staffGuardPaused  = false,
		comboIdx          = 0,
		attackSeq         = 100,
		nextSwingAt       = 0,
		comboCooldownUntil= 0,
		nextHeavyAt       = 0,
		lastSwingEndAt    = 0,
		nextSkillAt       = 0,
		skillSeqIdx       = 0,
		skillCooldowns    = {},
		orbitAngle        = 0,
		lastLoopT         = os.clock(),
		swingsTotal       = 0,
		hitsLanded        = 0,
		refusedCount      = 0,
		farmBlacklist     = {},
		farmStuckMob      = nil,
		farmStuckSince    = 0,
		farmStuckHp       = 0,
		farmGroundFailAt  = 0,
		lastGroundOk      = true,
	}
	ClientCtx.Combat = Combat

	function Combat.nextAttackSeq()
		Combat.attackSeq = Combat.attackSeq + 1
		return Combat.attackSeq
	end

	function Combat.getNetMargin()
		local okP, ping = pcall(function() return LocalPlayer:GetNetworkPing() end)
		local p = (okP and type(ping) == "number" and ping > 0) and ping or 0.08
		return math.clamp(p * 0.55 + 0.08, 0.16, 0.28)
	end

	function Combat.notifyExternalSwing(durationSec, newComboIdx)
		local now = os.clock()
		local dur = tonumber(durationSec) or (0.57 + Combat.getNetMargin())
		Combat.nextSwingAt = math.max(Combat.nextSwingAt, now + dur)
		Combat.lastSwingEndAt = math.max(Combat.lastSwingEndAt, now + dur)
		if type(newComboIdx) == "number" then
			Combat.comboIdx = newComboIdx
		end
	end

	-- Listen to official CombatEvent("Refused" / "Hit") so comboIdx & swing lockout never desync from server
	task.spawn(function()
		local rem = LS.getRemotes()
		local ce = rem and rem.CombatEvent
		if not ce then return end
		ClientCtx.regConn(ce.OnClientEvent:Connect(function(evName, a1, a2, a3)
			if not isAliveEpoch() then return end
			if evName == "Refused" then
				if a1 == "Attack" then
					Combat.refusedCount = Combat.refusedCount + 1
					if type(a3) == "number" then
						Combat.comboIdx = a3
					end
					local now = os.clock()
					Combat.nextSwingAt = math.max(Combat.nextSwingAt, now + 0.35)
				end
			elseif (evName == "Stagger" or evName == "Break" or evName == "Cancel" or evName == "Guard") then
				local ch = getChar()
				if ch and (a1 == ch or (type(a1) == "table" and a1.target == ch)) then
					local lockDur = (evName == "Break") and 0.90 or ((evName == "Stagger") and 0.70 or 0.35)
					Combat.nextSwingAt = math.max(Combat.nextSwingAt, os.clock() + lockDur)
				end
			elseif evName == "Hit" and type(a1) == "table" then
				local ch = getChar()
				if ch and a1.attacker == ch then
					Combat.hitsLanded = Combat.hitsLanded + 1
				elseif ch and a1.target == ch then
					-- Hitstun lockout when we take damage so next swing is never sent during server stagger
					Combat.nextSwingAt = math.max(Combat.nextSwingAt, os.clock() + 0.65)
				end
			end
		end))
	end)

	local function isGuardPaused()
		return Combat.playerGuardPaused == true or Combat.staffGuardPaused == true
	end

	local function getMobReach(mob)
		local ms = LS.ps("MobState")
		if ms and type(ms.boxOf) == "function" then
			local ok, _, sz = pcall(ms.boxOf, mob)
			if ok and typeof(sz) == "Vector3" then
				return math.max(sz.X, sz.Z) * 0.5
			end
		end
		return 2.5
	end

	local function isFarmMobBlacklisted(mob, now)
		if not mob then return true end
		local exp = Combat.farmBlacklist[mob]
		if exp and now < exp then return true end
		if exp then Combat.farmBlacklist[mob] = nil end
		return false
	end

	local function matchesFarmFilter(h, pos, zoneCF)
		local mId = getMobId(h) or ""
		local mName = getMobDisplayName(h)
		if S.farm.mode == "Selected Mob" then
			local sel = S.farm.selectedMobs or {}
			return sel[mId] == true or sel[mName] == true
		elseif S.farm.mode == "Spawn Zone" and zoneCF then
			return (pos - zoneCF.Position).Magnitude <= 160
		end
		return true
	end

	local function pickFarmTarget(ignoreRange, includeLurking)
		local hrp = getHRP()
		if not hrp then return nil end
		local now = os.clock()
		local myPos = hrp.Position
		local maxR = ignoreRange and nil or (tonumber(S.farm.maxRange) or 180)
		local mobs = getAllMobs(maxR, includeLurking == true)

		local zoneCF = (S.farm.mode == "Spawn Zone") and getSpawnZoneCFrame(S.farm.selectedZone) or nil
		local mobPositions = {}
		for _, m in ipairs(mobs) do
			local mcf = getMobCF(m)
			if mcf then mobPositions[m] = mcf.Position end
		end
		local best, bestScore = nil, math.huge

		for _, h in ipairs(mobs) do
			if isInertMob(h) or isFarmMobBlacklisted(h, now)
				or (S.farm.skipShelled and h:GetAttribute("Shelled") == true)
				or ((not isBossModel(h)) and isMobWarded(h)) then
				-- Skip inert obstacles, blacklisted stuck mobs, shelled crabs, or warded non-bosses
			else
				local pos = mobPositions[h]
				if pos and matchesFarmFilter(h, pos, zoneCF) then
					local dPlayer = (pos - myPos).Magnitude
					local isBoss = isBossModel(h)
					local crowd = 0
					if not isBoss then
						for om, opos in pairs(mobPositions) do
							if om ~= h and (opos - pos).Magnitude <= 24 then
								crowd = crowd + 1
							end
						end
					end
					-- Gentle capped crowd tie-breaker so nearby mobs inside radius ALWAYS beat distant edge mobs
					local score = dPlayer + math.min(crowd * 18, 45)
					if h:GetAttribute("Lurking") == true or h:GetAttribute("Burrowed") == true then
						score = score + 30
					end
					if S.farm.mode == "Boss Priority" and isBoss then
						score = dPlayer * 0.25
					end
					if score < bestScore then
						best = h
						bestScore = score
					end
				end
			end
		end
		return best
	end

	local function getFallbackFarmCFrame()
		-- Inside an instanced Boss Room (BossFight attribute or X > 4000), never glide back to overworld SpawnZones
		local hrp = getHRP()
		if hrp and (LocalPlayer:GetAttribute("BossFight") ~= nil or hrp.Position.X > 4000) then
			-- Walk straight toward the Throne / Arena trigger ahead (-Z) to wake the boss cleanly
			local bestPart, bestD = nil, math.huge
			for _, d in ipairs(Workspace:GetDescendants()) do
				if d:IsA("BasePart") and (d.Name:lower():find("throne") or d.Name:lower():find("bosstrigger")) then
					local dist = (d.Position - hrp.Position).Magnitude
					if dist < 500 and dist < bestD then
						bestD = dist
						bestPart = d
					end
				end
			end
			if bestPart then
				return CFrame.new(bestPart.Position + Vector3.new(0, 3, 18)), "Boss Throne"
			end
			return CFrame.new(hrp.Position.X, hrp.Position.Y, hrp.Position.Z - 140), "Boss Arena"
		end
		if S.farm.mode == "Spawn Zone" then
			return getSpawnZoneCFrame(S.farm.selectedZone), tostring(S.farm.selectedZone)
		elseif S.farm.mode == "Selected Mob" then
			local sel = S.farm.selectedMobs
			if type(sel) == "table" and next(sel) ~= nil then
				local zcf, zName = getSpawnZoneForMob(sel)
				if zcf then return zcf, zName end
			end
		end
		-- Fallback for Nearest Mob / Boss Priority / unmapped mob: nearest SpawnZone on floor
		return getSpawnZoneForMob(nil)
	end

	-- Find nearby non-boss adds (e.g. Illfang's Ruin Kobold Sentinels, Nerius's NeriusVineStalk) so we clear adds & break Ward first
	local function findNearbyBossAdd(maxDist, boss)
		local hrp = getHRP()
		if not hrp then return nil end
		local allMobs = getAllMobs(nil, false)
		local bossWarded = (boss ~= nil and isMobWarded(boss))
		if not bossWarded then
			for _, h in ipairs(allMobs) do
				if isBossModel(h) and isMobWarded(h) then
					bossWarded = true
					break
				end
			end
		end
		local limit = tonumber(maxDist) or 75
		if bossWarded and limit < 220 then
			limit = 220
		end
		local bestStalk, bestStalkD = nil, limit
		local best, bestD = nil, limit
		for _, h in ipairs(allMobs) do
			if isMobAlive(h) and (not isBossModel(h)) and (not isInertMob(h)) then
				local cf = getMobCF(h)
				if cf then
					local d = (cf.Position - hrp.Position).Magnitude
					if d < limit then
						if getMobId(h) == "NeriusVineStalk" then
							if d < bestStalkD then
								bestStalk = h
								bestStalkD = d
							end
						elseif d < bestD then
							best = h
							bestD = d
						end
					end
				end
			end
		end
		return bestStalk or best
	end

	local function getMobHorizVel(mob)
		if not mob then return Vector3.zero end
		local part = mob:IsA("BasePart") and mob or (mob:IsA("Model") and (mob.PrimaryPart or mob:FindFirstChild("HumanoidRootPart") or mob:FindFirstChildWhichIsA("BasePart")))
		if not part then return Vector3.zero end
		local ok, v = pcall(function() return part.AssemblyLinearVelocity end)
		if ok and typeof(v) == "Vector3" then
			return Vector3.new(v.X, 0, v.Z)
		end
		return Vector3.zero
	end

	local _awayMob = nil
	local _awayAt = 0
	local _awayDir = nil

	local function computeFarmTargetCF(mob, dt, posOpts)
		local cf = getMobCF(mob)
		if not cf then return nil end
		local rawReach = getMobReach(mob)
		-- Direct Boss Distance (0-8m from boss center) inside Boss Room when targeting a giant boss; standard reach+dist for normal mobs
		local inBoss = LocalPlayer:GetAttribute("BossFight") ~= nil
		local isGiantBoss = inBoss and (rawReach > 5.0 or isBossModel(mob))
		local userDist = math.max(tonumber(posOpts and posOpts.attackDist) or tonumber(S.farm.attackDist) or 2.0, 0.5)
		local dist
		if isGiantBoss then
			dist = math.clamp(tonumber(S.boss and S.boss.bossDist) or 5.5, 0, 8)
		else
			local attachReach = (rawReach > 5.0) and (rawReach * 0.85) or (rawReach + 0.45)
			dist = attachReach + userDist
		end
		local mode = (posOpts and posOpts.positionMode) or S.farm.positionMode or "Front"
		if mode == "Above" then mode = "Behind" end -- Grounded-only for anti-cheat safety
		local orbitSpd = tonumber(posOpts and posOpts.orbitSpeed) or tonumber(S.farm.orbitSpeed) or 2.6
		local packAvoid = (posOpts and posOpts.packAvoid == true)

		-- Horizontal velocity feedforward (tighter in Boss Room so Behind locks 1:1 to boss facing without overshooting)
		local mVel = getMobHorizVel(mob)
		local lead = mVel * (inBoss and 0.03 or 0.08)
		local maxLead = inBoss and 1.0 or 2.5
		if lead.Magnitude > maxLead then
			lead = lead.Unit * maxLead
		end

		local basePos = cf.Position + lead
		local flatLook = Vector3.new(cf.LookVector.X, 0, cf.LookVector.Z)
		local yawCF = (flatLook.Magnitude > 0.05) and CFrame.lookAt(basePos, basePos + flatLook.Unit) or CFrame.new(basePos)

		local pos
		if mode == "Orbit" then
			Combat.orbitAngle = (Combat.orbitAngle + orbitSpd * dt) % (math.pi * 2)
			pos = basePos + Vector3.new(math.cos(Combat.orbitAngle) * dist, 0, math.sin(Combat.orbitAngle) * dist)
		else
			-- Pack-safe flank adjustment during Auto Leveling: respects chosen mode!
			-- When mode == "Behind", strictly clamps awayDir to the REAR hemisphere so we NEVER walk into the mob's face!
			local awayDir = nil
			if packAvoid and mode == "Behind" then
				local now = os.clock()
				if mob ~= _awayMob or (now - _awayAt) >= 0.22 then
					_awayMob = mob
					_awayAt = now
					_awayDir = nil
					local neighborSum, nCnt = Vector3.zero, 0
					local ms = LS.ps("MobState")
					local mobList = nil
					if ms and type(ms.handles) == "function" then
						local okH, hList = pcall(ms.handles)
						if okH and type(hList) == "table" and #hList > 0 then
							mobList = hList
						end
					end
					if not mobList then
						mobList = getAllMobs(70, false)
					end
					for _, om in ipairs(mobList) do
						if om ~= mob and isMobAlive(om, false) then
							local ocf = getMobCF(om)
							if ocf then
								local dVec = Vector3.new(ocf.Position.X - basePos.X, 0, ocf.Position.Z - basePos.Z)
								local od = dVec.Magnitude
								if od > 0.5 and od <= 26 then
									neighborSum = neighborSum + dVec.Unit * (1 / math.max(od, 4))
									nCnt = nCnt + 1
								end
							end
						end
					end
					if nCnt > 0 and neighborSum.Magnitude > 0.01 then
						local candAway = (-neighborSum).Unit
						-- Clamp strictly to the rear hemisphere behind the mob (-fwdUnit ± flank), NEVER into the mob's front arc!
						if flatLook.Magnitude > 0.05 then
							local fwdUnit = flatLook.Unit
							if candAway:Dot(fwdUnit) > -0.30 then
								local side = candAway - fwdUnit * candAway:Dot(fwdUnit)
								if side.Magnitude > 0.05 then
									candAway = (-fwdUnit * 0.85 + side.Unit * 0.52).Unit
								else
									candAway = -fwdUnit
								end
							end
						end
						_awayDir = candAway
					end
				end
				awayDir = _awayDir
			end
			if awayDir then
				pos = basePos + awayDir * dist
			elseif mode == "Front" then
				pos = (yawCF * CFrame.new(0, 0, -dist)).Position
			else -- "Behind"
				pos = (yawCF * CFrame.new(0, 0, dist)).Position
			end
		end

		local lookAt = Vector3.new(basePos.X, pos.Y, basePos.Z)
		if (lookAt - pos).Magnitude < 0.1 then
			return CFrame.new(pos)
		end
		return CFrame.lookAt(pos, lookAt)
	end

	local function ensureUnsheathed(cr, char)
		if not S.farm.autoUnsheathe then return true end
		if char:GetAttribute("Sheathed") == true then
			pcall(cr.FireServer, cr, "Sheathe", false)
			return false
		end
		return true
	end

	local function readOpenSkill(hs, slot)
		if type(hs) ~= "table" or type(hs.skillAt) ~= "function" then return nil end
		local ok, sk = pcall(hs.skillAt, slot)
		if not ok or type(sk) ~= "table" or type(sk.id) ~= "string" or sk.id == "" then return nil end
		-- Module denial takes precedence. Unknown availability is not permission.
		if hs.skillOpen ~= nil then
			if type(hs.skillOpen) ~= "function" then return nil end
			local checked, open = pcall(hs.skillOpen, sk)
			if not checked or open ~= true then return nil end
		elseif sk.skillOpen == nil then
			return nil
		end
		if type(sk.skillOpen) == "function" then
			local checked, open = pcall(sk.skillOpen, sk)
			if not checked or open ~= true then return nil end
		elseif sk.skillOpen ~= nil and sk.skillOpen ~= true then
			return nil
		end
		return sk
	end

	local function fireCombatRotation(target)
		local now = os.clock()
		local char = getChar()
		local hrp = getHRP(char)
		local rem = LS.getRemotes()
		local cr = rem and rem.CombatRequest
		if not char or not hrp or not cr then return end
		if isMobWarded(target) or isInertMob(target) then return end

		local mcf = getMobCF(target)
		if not mcf then return end
		local flat = Vector3.new(mcf.Position.X - hrp.Position.X, 0, mcf.Position.Z - hrp.Position.Z)
		local aimDir = flat.Magnitude > 0.05 and flat.Unit or hrp.CFrame.LookVector

		if not ensureUnsheathed(cr, char) then return end

		-- Skip swinging while blocking, clashing, pinned, jumping, stunned, ragdolled, bound, paralysed, or drinking potion
		if char:GetAttribute("Ragdolled") == true or char:GetAttribute("Blocking") == true then return end
		local pe = ClientCtx.PE
		if pe and (pe.activeClash == true or pe.activePin == true) then return end
		if pe and type(pe.jumpingUntil) == "number" and now < pe.jumpingUntil then return end
		local inBoss = LocalPlayer:GetAttribute("BossFight") ~= nil
		local defTail = inBoss and 0.0 or 0.20
		if pe and type(pe.defendingUntil) == "number" and now < (pe.defendingUntil + defTail) then
			return
		end
		if pe and S.parry and S.parry.enabled then
			if type(pe.getSoonestIncomingEta) == "function" then
				local wt = tostring(LocalPlayer:GetAttribute("WeaponType") or "")
				-- Weapon-speed-aware M1 hold: slow Greatsword/Greathammer (0.83-0.91s total swing) lock out Block(true)/Dodge if started right before an attack!
				if inBoss then
					local bossHold = (wt == "Greatsword" or wt == "Greathammer") and 0.58
						or ((wt == "Spear" or wt == "Katana") and 0.30 or 0.16)
					if pe.getSoonestIncomingEta(bossHold) ~= nil then
						return
					end
				else
					local ovHold = (wt == "Greatsword" or wt == "Greathammer") and 0.85
						or ((wt == "Spear" or wt == "Katana") and 0.65 or 0.56)
					local pingPad = (type(pe.getPingCompSec) == "function" and math.clamp(pe.getPingCompSec() * 0.65, 0, 0.30)) or 0
					if pe.getSoonestIncomingEta(ovHold + pingPad) ~= nil then
						return
					end
				end
			elseif type(pe.nextIncomingThreatEta) == "function" then
				local nextEta = pe.nextIncomingThreatEta()
				if type(nextEta) == "number" and nextEta <= 0.62 then
					return
				end
			end
		end
		local srvNow = Workspace:GetServerTimeNow()
		for _, attrName in ipairs({ "StunnedUntil", "ParalysedUntil", "BoundUntil", "DrinkingUntil" }) do
			local untilT = char:GetAttribute(attrName)
			if type(untilT) == "number" and srvNow < untilT then
				return
			end
		end

		local mobReach = getMobReach(target)
		local horizDist = flat.Magnitude

		-- Try Hotbar Skills first if enabled (or Auto Leveling with autoSkills) & SP available
		local wantSkills = S.farm.autoSkills or (S.level and S.level.enabled and S.level.autoSkills ~= false)
		if wantSkills and now >= Combat.nextSkillAt then
			local hs = LS.ps("HotbarState")
			local cc = LS.shared("CombatConfig")
			local wType = LocalPlayer:GetAttribute("WeaponType")
			local sp = tonumber(LocalPlayer:GetAttribute("SP")) or 0
			local baseSpCost = (cc and type(cc.SP) == "table" and tonumber(cc.SP.skillCost)) or 25
			if hs and type(hs.skillAt) == "function" and sp >= 1 then
				local order = {}
				local seen = {}
				for tok in tostring(S.farm.skillOrder or "1,2,3,4,5,6"):gmatch("%d+") do
					local sl = tonumber(tok)
					if sl and sl >= 1 and sl <= 6 and not seen[sl] then
						seen[sl] = true
						order[#order + 1] = sl
					end
				end
				for sl = 1, 6 do
					if not seen[sl] then order[#order + 1] = sl end
				end

				local chosenSlot, chosenSk = nil, nil
				local isSeq = S.farm.skillMode == "Sequence"
				local startIdx = isSeq and ((Combat.skillSeqIdx % #order) + 1) or 1
				local allowAllSlots = (not S.farm.autoSkills) and (S.level and S.level.enabled)
				for step = 0, #order - 1 do
					local idx = ((startIdx + step - 1) % #order) + 1
					local slot = order[idx]
					if allowAllSlots or S.farm.skillSlots[tostring(slot)] then
						local sk = readOpenSkill(hs, slot)
						local spCost = baseSpCost
						if sk then
							if cc and type(cc.skillCost) == "function" then
								local okC, cVal = pcall(cc.skillCost, LocalPlayer, sk)
								if okC and type(cVal) == "number" and cVal > 0 then
									spCost = cVal
								end
							elseif tonumber(sk.sp) or tonumber(sk.cost) then
								spCost = tonumber(sk.sp) or tonumber(sk.cost)
							end
						end
						if sk and sk.weapon == wType and sp >= spCost then
							local cdAt = Combat.skillCooldowns[sk.id] or 0
							if now >= cdAt then
								chosenSlot = slot
								chosenSk = sk
								if isSeq then Combat.skillSeqIdx = idx end
								break
							end
						end
					end
				end

				if chosenSlot and chosenSk then
					local wu = tonumber(chosenSk.windup) or 0.45
					local mot = tonumber(chosenSk.motion) or 0.25
					local postD = tonumber(chosenSk.postDelay) or 0.1
					local endL = tonumber(chosenSk.endlag) or 0
					local skillTotal = wu + mot + postD + endL
					-- Hold skill if an incoming parryable attack will land during skill animation
					if S.parry.enabled and pe and type(pe.getSoonestIncomingEta) == "function" then
						if pe.getSoonestIncomingEta(wu + mot + postD + 0.08) ~= nil then
							return
						end
					end
					local seq = Combat.nextAttackSeq()
					setFlatFacing(char, mcf.Position)
					LS.playSkillWindupAnim(char, chosenSk)
					pcall(cr.FireServer, cr, "Skill", chosenSlot, aimDir, seq)
					Combat.skillCooldowns[chosenSk.id] = now + (tonumber(chosenSk.cooldown) or 6)
					Combat.nextSkillAt = now + skillTotal + 0.35
					Combat.nextSwingAt = now + skillTotal + 0.06 + Combat.getNetMargin()
					Combat.lastSwingEndAt = Combat.nextSwingAt
					Combat.comboIdx = 0
					task.delay(math.max(wu, 0.08), function()
						if not isAliveEpoch() or not isLocalAlive() then return end
						local curChar = getChar()
						if not curChar then return end
						if curChar:GetAttribute("Ragdolled") == true or curChar:GetAttribute("Blocking") == true then return end
						local curPe = ClientCtx.PE
						local curNow = os.clock()
						if curPe and (
							curPe.activeClash == true
							or curPe.activePin == true
							or (type(curPe.defendingUntil) == "number" and curPe.defendingUntil > curNow)
							or (type(curPe.jumpingUntil) == "number" and curPe.jumpingUntil > curNow)
						) then
							return
						end
						local curHrp = getHRP(curChar)
						local curMcf = getMobCF(target)
						local relDir = aimDir
						if curHrp and curMcf then
							local d = Vector3.new(curMcf.Position.X - curHrp.Position.X, 0, curMcf.Position.Z - curHrp.Position.Z)
							if d.Magnitude > 0.05 then
								relDir = d.Unit
							end
							setFlatFacing(curChar, curMcf.Position)
						end
						pcall(cr.FireServer, cr, "SkillRelease", nil, relDir)
						LS.playSkillReleaseAnim(curChar, chosenSk)
					end)
					return
				end
			end
		end

		-- Basic Combo / Heavy rotation using exact live CombatConfig.comboFor + comboCooldownFor timings
		if S.farm.autoAttack and now >= Combat.nextSwingAt then
			local cc = LS.shared("CombatConfig")
			local wType = LocalPlayer:GetAttribute("WeaponType") or "OneHandedSword"
			local wId = LocalPlayer:GetAttribute("WeaponId")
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
			if Combat.lastSwingEndAt > 0 and (now - Combat.lastSwingEndAt) > resetTime then
				Combat.comboIdx = 0
			end

			local nextIdx = S.farm.autoCombo and ((Combat.comboIdx % maxHits) + 1) or 1
			-- Respect server's post-Combo4 cooldown (v35 in CombatClient) so Combo1 is never sent early & refused
			if nextIdx == 1 and now < Combat.comboCooldownUntil then
				return
			end
			local useHeavy = false
			local heavyMv = nil
			if S.farm.autoHeavy and nextIdx == maxHits and now >= Combat.nextHeavyAt then
				if cc and type(cc.movesFor) == "function" then
					local hs = LS.shared("HolySword")
					local holy = hs and type(hs.active) == "function" and select(2, pcall(hs.active, LocalPlayer)) == true
					local okM, mvTbl = pcall(cc.movesFor, wType, wId, holy, shield)
					if okM and type(mvTbl) == "table" and type(mvTbl.Heavy) == "table" then
						useHeavy = true
						heavyMv = mvTbl.Heavy
					end
				end
			end

			local mv = useHeavy and heavyMv or (type(comboTbl) == "table" and comboTbl[nextIdx])
			local hitRange = (mv and type(mv.hits) == "table" and mv.hits[1] and tonumber(mv.hits[1].range)) or 8.0
			-- Never burn an attack/cooldown if the mob is currently outside weapon hit range
			if horizDist > (mobReach + hitRange - 0.35) then
				return
			end

			local wu = (mv and tonumber(mv.windup)) or 0.37
			local mot = (mv and tonumber(mv.motion)) or 0.14
			local postD = (mv and tonumber(mv.postDelay)) or 0.06
			local endLag = (mv and tonumber(mv.endlag)) or 0
			local moveTotal = wu + mot + postD + endLag

			-- Hold new swing if an incoming attack lands before this swing finishes (prevents server rejecting Block/Dodge mid-swing)
			local pe = ClientCtx.PE
			if S.parry.enabled and pe and type(pe.getSoonestIncomingEta) == "function" then
				if pe.getSoonestIncomingEta(moveTotal + 0.22) ~= nil then
					return
				end
			end

			local moveTag
			local extraComboCd = 0
			if useHeavy then
				moveTag = "Heavy"
				Combat.comboIdx = 0
				local berserkFree = cc and type(cc.berserkFree) == "function" and select(2, pcall(cc.berserkFree, LocalPlayer)) == true
				local heavyCd = (heavyMv and tonumber(heavyMv.cooldown)) or (cc and cc.Charge and tonumber(cc.Charge.cooldown)) or 2.8
				Combat.nextHeavyAt = berserkFree and now or (now + heavyCd)
			else
				Combat.comboIdx = nextIdx
				moveTag = "Combo" .. tostring(nextIdx)
				if nextIdx == maxHits and cc and type(cc.comboCooldownFor) == "function" then
					local okCd, cdVal = pcall(cc.comboCooldownFor, wType, haste)
					if okCd and type(cdVal) == "number" then
						extraComboCd = cdVal + 0.08
					end
				end
			end

			local seq = Combat.nextAttackSeq()
			Combat.swingsTotal = Combat.swingsTotal + 1
			if LocalPlayer:GetAttribute("Sprinting") == true then
				pcall(cr.FireServer, cr, "Sprint", false)
			end
			setFlatFacing(char, mcf.Position)
			pcall(cr.FireServer, cr, "Attack", moveTag, aimDir, seq)
			LS.playAttackAnim(char, moveTag, nextIdx)

			-- Exact server-matched lockout (+ping-scaled jitter margin) so every swing registers cleanly without Refused
			local margin = Combat.getNetMargin()
			Combat.lastSwingEndAt = now + moveTotal
			Combat.nextSwingAt = now + moveTotal + extraComboCd + margin
			if extraComboCd > 0 then
				Combat.comboCooldownUntil = now + moveTotal + extraComboCd + margin
			end
		end
	end

	-- Reusable terrain-hugging Smooth Glide engagement (shared by Auto Farm, Auto Leveling & Auto Quest).
	-- Direct HRP CFrame (no R6 Head sink), verified ground Y only (nil-safe, <= 1.2 stud/frame Y clamp -> impossible to rocket!).
	-- Keeps Combat noclip owner active while attached so Behind/Orbit never snags on ruin pillars, rocks, or fences.
	local lastCombatAttachAt = 0
	local _bossFloorY = nil
	local function engageTargetStep(target, dt, isActiveFn, allowLurking, posOpts)
		local now = os.clock()
		lastCombatAttachAt = now
		Combat.lastGroundOk = true
		local effPosMode = (posOpts and posOpts.positionMode) or S.farm.positionMode or "Front"
		if effPosMode == "Above" then effPosMode = "Behind" end
		local effAttackDist = math.max(tonumber(posOpts and posOpts.attackDist) or tonumber(S.farm.attackDist) or 2.0, 0.5)
		local effAttachSpd = math.clamp(tonumber(posOpts and posOpts.attachSpeed) or tonumber(S.farm.attachSpeed) or 30, 14, 80)

		local pe = ClientCtx.PE
		local inBoss = LocalPlayer:GetAttribute("BossFight") ~= nil
		local apJumping = pe and type(pe.jumpingUntil) == "number" and now < pe.jumpingUntil
		local apDodging = pe and type(pe.dodgingUntil) == "number" and now < pe.dodgingUntil
		local moveDefTail = inBoss and 0.03 or 0.14
		local apDefending = pe and type(pe.defendingUntil) == "number" and now < (pe.defendingUntil + moveDefTail)
		if apDodging then
			setNoclipOwner("Combat", false)
		end
		if pe and (pe.activeClash == true or pe.activePin == true or apJumping or apDodging or apDefending) then
			Combat.status = (pe.activeClash and "Clashing") or (pe.activePin and "Pinned") or (apJumping and "Jumping") or (apDodging and "Dodging") or "Defending"
			return
		end

		local ch = getChar()
		local hrp = getHRP(ch)
		local hum = getHum(ch)
		if not (ch and hrp and hum and hum.Health > 0) then return end

		-- Safety Guard #1: Never CFrame-fly in mid-air after a boss knockback/ragdoll! Let gravity land cleanly on the floor first.
		local standH = getStandHeight(ch)
		local underGy = findGroundY(hrp.Position.X, hrp.Position.Z, hrp.Position.Y + 2.0)
		local hState = hum:GetState()
		local isRagdolled = ch:GetAttribute("Ragdolled") == true
			or hState == Enum.HumanoidStateType.Ragdoll
			or hState == Enum.HumanoidStateType.FallingDown
			or hState == Enum.HumanoidStateType.Physics
		if underGy ~= nil and (not isRagdolled) and math.abs((underGy + standH) - hrp.Position.Y) <= 4.0 then
			if inBoss then _bossFloorY = underGy end
		end
		local refFloorY = underGy or _bossFloorY
		local heightAboveFloor = refFloorY and (hrp.Position.Y - (refFloorY + standH)) or 0
		if isRagdolled or (heightAboveFloor > 4.5 and (hState == Enum.HumanoidStateType.Freefall or hrp.AssemblyLinearVelocity.Y > 4 or hrp.AssemblyLinearVelocity.Y < -4)) then
			setNoclipOwner("Combat", false)
			Combat.status = isRagdolled and "Recovering Knockback..." or "Landing..."
			return
		end

		-- Safety Guard #2: Hold ground (just face boss for Parry) when boss is ACTUALLY airborne/perched high on pillars (subtract boss RootHeight, e.g. Illfang RootHeight=18.9!)
		local liveMobCF = getMobCF(target)
		if inBoss and liveMobCF and refFloorY then
			local bossRootH = (typeof(target) == "Instance" and tonumber(target:GetAttribute("RootHeight"))) or 3.0
			if (liveMobCF.Position.Y - (refFloorY + bossRootH)) > 12.0 then
				setNoclipOwner("Combat", false)
				setFlatFacing(ch, liveMobCF.Position)
				Combat.status = "Holding Ground (Boss Airborne)"
				return
			end
		end

		setNoclipOwner("Combat", true)
		local desiredCF = computeFarmTargetCF(target, dt, posOpts)
		if hrp and ch and desiredCF then
			local flatToGoal = Vector3.new(desiredCF.Position.X - hrp.Position.X, 0, desiredCF.Position.Z - hrp.Position.Z)
			local horizDist = flatToGoal.Magnitude
			local mobR = getMobReach(target)
			-- Inside flat Boss Rooms, stick directly at 24 st/s instead of triggering slow overworld moveToCFrame pathfinding on boss dashes!
			local glideThresh = inBoss and 220 or math.max(24, mobR * 2.2 + effAttackDist + 8)
			if horizDist > glideThresh then
				Combat.status = "Gliding -> " .. getMobDisplayName(target)
				moveToCFrame(desiredCF, nil, function()
					if (type(isActiveFn) == "function" and not isActiveFn()) or isGuardPaused() or (not isMobAlive(target, allowLurking)) then
						return true
					end
					local curPe = ClientCtx.PE
					if curPe then
						local curNow = os.clock()
						if curPe.activeClash == true or curPe.activePin == true
							or (type(curPe.jumpingUntil) == "number" and curNow < curPe.jumpingUntil)
							or (type(curPe.defendingUntil) == "number" and curNow < curPe.defendingUntil) then
							return true
						end
					end
					local liveCF = getMobCF(target)
					local curH = getHRP()
					if liveCF and curH then
						local dGoal = Vector3.new(desiredCF.Position.X - curH.Position.X, 0, desiredCF.Position.Z - curH.Position.Z).Magnitude
						if dGoal <= 4.5 then
							return true
						end
						if (liveCF.Position - desiredCF.Position).Magnitude > (mobR + 24) then
							return true
						end
					end
					return false
				end)
			elseif horizDist > 0.35 then
				Combat.status = "Fighting -> " .. getMobDisplayName(target)
				local safeLongSpd = math.clamp(tonumber(S.travel.glideSpeed) or 24, 14, 34)
				local followSpd = (horizDist > 75) and safeLongSpd or effAttachSpd
				local ms = ClientCtx.MovementStatus
				if ms and type(ms.speedCap) == "number" and (now - (ms.lastCorrectionAt or 0)) < 6 then
					followSpd = math.min(followSpd, math.max(22, ms.speedCap))
				end
				local attachStepMax = (horizDist > 75) and (tonumber(S.travel.safeStepMax) or 1.4) or math.max(tonumber(S.travel.safeStepMax) or 1.4, followSpd * 0.065)
				local step = math.min(horizDist, followSpd * dt, attachStepMax)
				local nextX, nextZ
				local mcf = getMobCF(target)
				local usedArc = false
				if mcf and (effPosMode == "Behind") then
					local curOff = Vector3.new(hrp.Position.X - mcf.Position.X, 0, hrp.Position.Z - mcf.Position.Z)
					local tgtOff = Vector3.new(desiredCF.Position.X - mcf.Position.X, 0, desiredCF.Position.Z - mcf.Position.Z)
					local curR = curOff.Magnitude
					local tgtR = tgtOff.Magnitude
					if curR > 0.4 and tgtR > 0.4 and curR <= (tgtR + 18) then
						local curAng = math.atan2(curOff.Z, curOff.X)
						local tgtAng = math.atan2(tgtOff.Z, tgtOff.X)
						local diff = ((tgtAng - curAng + math.pi) % (math.pi * 2)) - math.pi
						if math.abs(diff) > 0.42 then
							local flankR = math.max(tgtR, (inBoss and mobR > 5.0) and (mobR * 0.65) or tgtR)
							local effR = curR + math.clamp(flankR - curR, -step * 0.65, step * 0.65)
							local angStep = step / math.max(effR, 2.5)
							local newAng = curAng + math.clamp(diff, -angStep, angStep)
							nextX = mcf.Position.X + math.cos(newAng) * effR
							nextZ = mcf.Position.Z + math.sin(newAng) * effR
							usedArc = true
						end
					end
				end
				if not usedArc then
					local flatDir = flatToGoal.Unit
					nextX = hrp.Position.X + flatDir.X * step
					nextZ = hrp.Position.Z + flatDir.Z * step
				end
				local gy = findGroundY(nextX, nextZ, hrp.Position.Y)
				if inBoss then
					local floorRef = refFloorY or (hrp.Position.Y - standH)
					if gy == nil or math.abs(gy - floorRef) > 4.5 then
						gy = floorRef
					end
				elseif gy == nil or (gy + standH - hrp.Position.Y) > 7 then
					local foundSafe = false
					if mcf then
						local dist = math.max(getMobReach(target) + effAttackDist, 2.5)
						local fwd = mcf.LookVector
						local baseAng = math.atan2(fwd.Z, fwd.X)
						for _, off in ipairs({ 1.57, -1.57, 0.78, -0.78, 0 }) do
							local ang = baseAng + off
							local ax = mcf.Position.X + math.cos(ang) * dist
							local az = mcf.Position.Z + math.sin(ang) * dist
							local agy = findGroundY(ax, az, mcf.Position.Y)
							if agy ~= nil and math.abs((agy + standH) - hrp.Position.Y) <= 8 then
								local aDelta = Vector3.new(ax - hrp.Position.X, 0, az - hrp.Position.Z)
								if aDelta.Magnitude > 0.1 then
									local aStep = math.min(aDelta.Magnitude, step)
									local sx = hrp.Position.X + aDelta.Unit.X * aStep
									local sz = hrp.Position.Z + aDelta.Unit.Z * aStep
									local sgy = findGroundY(sx, sz, hrp.Position.Y)
									if sgy ~= nil then
										nextX, nextZ, gy = sx, sz, sgy
										foundSafe = true
										break
									end
								end
							end
						end
					end
					if not foundSafe then
						Combat.lastGroundOk = false
						if mcf then setFlatFacing(ch, mcf.Position) end
						gy = nil
					end
				end
				if gy ~= nil then
					local dy = math.clamp((gy + standH) - hrp.Position.Y, -1.6, 1.2)
					local nextY = hrp.Position.Y + dy
					local nextPos = Vector3.new(nextX, nextY, nextZ)
					local look = mcf and Vector3.new(mcf.Position.X, nextPos.Y, mcf.Position.Z) or (nextPos + hrp.CFrame.LookVector)
					if inBoss then
						for _, bp in ipairs(ch:GetDescendants()) do
							if bp:IsA("BasePart") and bp.CanCollide then bp.CanCollide = false end
						end
					end
					hrp.AssemblyLinearVelocity = Vector3.zero
					setRootCFrame(ch, CFrame.lookAt(nextPos, look))
				end
			else
				Combat.status = "Fighting -> " .. getMobDisplayName(target)
				local mcf = getMobCF(target)
				if mcf then
					setFlatFacing(ch, mcf.Position)
				end
			end
		end

		local mcf = getMobCF(target)
		if hrp and mcf then
			local flatD = Vector3.new(mcf.Position.X - hrp.Position.X, 0, mcf.Position.Z - hrp.Position.Z).Magnitude
			if flatD <= (getMobReach(target) + 8.5) then
				fireCombatRotation(target)
			end
		end
	end
	Combat.engageTargetStep = engageTargetStep
	Combat.fireCombatRotation = fireCombatRotation

	-- Release Combat noclip automatically whenever not actively attached to a mob
	spawnLoop("CombatNoclipRelease", function()
		if (os.clock() - lastCombatAttachAt) > 0.45 then
			setNoclipOwner("Combat", false)
		end
		task.wait(0.25)
	end)

	-- Reworked Auto Farm loop: instant post-kill re-acquisition, strict target validation, lurking fallback inside radius & stuck-mob guard
	local farmAllowLurkingTarget = false
	spawnLoop("AutoFarm", function()
		local now = os.clock()
		local dt = math.clamp(now - Combat.lastLoopT, 0.01, 0.25)
		Combat.lastLoopT = now

		if not S.farm.enabled or isGuardPaused() or not isLocalAlive() then
			Combat.currentTarget = nil
			Combat.farmStuckMob = nil
			Combat.farmGroundFailAt = 0
			farmAllowLurkingTarget = false
			-- Never overwrite Combat.status/targetName when another combat runner (Leveling/Boss/Quest) owns engagement
			local otherCombatActive = (S.level and S.level.enabled) or (S.boss and S.boss.enabled) or (S.quest and S.quest.enabled)
			if not otherCombatActive then
				Combat.targetName = "None"
				Combat.status = isGuardPaused() and "Guard Paused" or "Idle"
			end
			task.wait(0.15)
			return
		end

		local hrp = getHRP()
		local zoneCF = (S.farm.mode == "Spawn Zone") and getSpawnZoneCFrame(S.farm.selectedZone) or nil
		local target = Combat.currentTarget

		-- Validate current target every frame (never get stuck on dead, shelled, warded, blacklisted, or filter-mismatched mobs)
		local targetValid = false
		if target and target.Parent and isMobAlive(target, farmAllowLurkingTarget)
			and (not isInertMob(target))
			and (not isFarmMobBlacklisted(target, now))
			and not (S.farm.skipShelled and target:GetAttribute("Shelled") == true)
			and (isBossModel(target) or not isMobWarded(target)) then
			local tcf = getMobCF(target)
			if tcf and matchesFarmFilter(target, tcf.Position, zoneCF) then
				targetValid = true
				-- If chasing a distant target (>45m), immediately switch if a fresh mob is much closer inside Scan Range
				if hrp then
					local curD = (tcf.Position - hrp.Position).Magnitude
					if curD > 45 then
						local closer = pickFarmTarget(false, false)
						if closer and closer ~= target then
							local ccf = getMobCF(closer)
							if ccf and (ccf.Position - hrp.Position).Magnitude < (curD * 0.55) then
								target = closer
								Combat.currentTarget = closer
								farmAllowLurkingTarget = false
								if type(cancelMove) == "function" then cancelMove() end
							end
						end
					end
				end
			end
		end

		-- If fighting a Boss (e.g. Illfang or Warded Nerius) and adds/stalks spawn nearby, clear adds first!
		if targetValid and target and isBossModel(target) then
			local addMob = findNearbyBossAdd(75, target)
			if addMob then
				target = addMob
				Combat.currentTarget = addMob
				farmAllowLurkingTarget = false
			end
		end

		if not targetValid then
			-- Cancel any stale glide from the previous (dead/dropped) mob so isMoveActive() never stalls next acquisition
			if Combat.currentTarget ~= nil then
				Combat.currentTarget = nil
				Combat.farmStuckMob = nil
				Combat.farmGroundFailAt = 0
				if type(cancelMove) == "function" then cancelMove() end
			end
			target = nil
			farmAllowLurkingTarget = false

			-- 1) Prefer nearby boss adds if inside a Boss Room
			if hrp and (LocalPlayer:GetAttribute("BossFight") ~= nil or hrp.Position.X > 4000) then
				target = findNearbyBossAdd(75)
			end
			-- 2) Scan non-lurking mobs strictly inside Scan Range first
			if not target then
				target = pickFarmTarget(false, false)
			end
			-- 3) Also check lurking/burrowed mobs inside Scan Range so mobs right next to player are never ignored
			if not target then
				target = pickFarmTarget(false, true)
				if target then farmAllowLurkingTarget = true end
			end
			-- 4) Only if ZERO mobs exist inside Scan Range, search floor-wide (non-lurking, then lurking)
			if not target then
				target = pickFarmTarget(true, false)
			end
			if not target then
				target = pickFarmTarget(true, true)
				if target then farmAllowLurkingTarget = true end
			end
			Combat.currentTarget = target
		end

		if not target then
			Combat.targetName = "None"
			Combat.status = "Searching"
			if S.farm.useSmoothGlide then
				local zcf, zName = getFallbackFarmCFrame()
				if zcf and hrp and (hrp.Position - zcf.Position).Magnitude > 28 and not isMoveActive() then
					Combat.status = "Gliding -> " .. tostring(zName or "Spawn Zone")
					moveToCFrame(zcf + Vector3.new(0, 3.5, 0), nil, function()
						return (not S.farm.enabled) or isGuardPaused()
							or (pickFarmTarget(false, false) ~= nil)
							or (pickFarmTarget(false, true) ~= nil)
					end)
				end
			end
			task.wait(0.2)
			return
		end

		-- Stuck / unreachable guard for AutoFarm (blacklists mob if undamaged for 8s at close range or wall/cliff blocked for 2.2s)
		local curHp = (type(ClientCtx.getMobHP) == "function" and ClientCtx.getMobHP(target)) or 0
		local mcf = getMobCF(target)
		local distToMob = (hrp and mcf) and (mcf.Position - hrp.Position).Magnitude or math.huge
		local pe = ClientCtx.PE
		local isDefending = pe and type(pe.defendingUntil) == "number" and now < pe.defendingUntil
		if Combat.farmStuckMob ~= target then
			Combat.farmStuckMob = target
			Combat.farmStuckSince = now
			Combat.farmStuckHp = curHp
			Combat.farmGroundFailAt = 0
		else
			if curHp < (Combat.farmStuckHp - 0.1) or distToMob > 28 or isMoveActive() or isDefending then
				Combat.farmStuckSince = now
				Combat.farmStuckHp = curHp
			elseif (now - Combat.farmStuckSince) >= 8.0 then
				Combat.farmBlacklist[target] = now + 15
				Combat.currentTarget = nil
				Combat.farmStuckMob = nil
				Combat.farmGroundFailAt = 0
				if type(cancelMove) == "function" then cancelMove() end
				RunService.Heartbeat:Wait()
				return
			end
		end

		Combat.targetName = getMobDisplayName(target)
		Combat.status = "Engaging"
		engageTargetStep(target, dt, function() return S.farm.enabled == true end, farmAllowLurkingTarget, {
			positionMode = S.farm.positionMode,
			attackDist   = S.farm.attackDist,
			orbitSpeed   = S.farm.orbitSpeed,
			attachSpeed  = S.farm.attachSpeed,
			packAvoid    = false,
		})

		if not Combat.lastGroundOk then
			if Combat.farmGroundFailAt <= 0 then
				Combat.farmGroundFailAt = now
			elseif (now - Combat.farmGroundFailAt) >= 2.2 then
				Combat.farmBlacklist[target] = now + 15
				Combat.currentTarget = nil
				Combat.farmStuckMob = nil
				Combat.farmGroundFailAt = 0
				if type(cancelMove) == "function" then cancelMove() end
			end
		else
			Combat.farmGroundFailAt = 0
		end

		RunService.Heartbeat:Wait()
	end)

	-- Auto-take DeathBag items when DeathBagEvent opens a bag
	task.spawn(function()
		local rem = LS.getRemotes()
		local dbe = rem and rem.DeathBagEvent
		local dbr = rem and rem.DeathBagRequest
		if not dbe or not dbr then return end
		ClientCtx.regConn(dbe.OnClientEvent:Connect(function(evName, payload)
			if not isAliveEpoch() or not S.farm.autoCollectDrops then return end
			if evName == "Open" and type(payload) == "table" and payload.id ~= nil then
				task.delay(0.15, function()
					if isAliveEpoch() and S.farm.autoCollectDrops then
						pcall(dbr.FireServer, dbr, "TakeAll", payload.id)
					end
				end)
			end
		end))
	end)

	-- Auto Collect GroundItems / RareDrops / DeathBags + TakeAllDropped loop
	local lastTakeAllAt = 0
	spawnLoop("AutoCollectDrops", function()
		if not S.farm.autoCollectDrops or isGuardPaused() or not isLocalAlive() then
			task.wait(0.6)
			return
		end
		local hrp = getHRP()
		if not hrp then task.wait(0.5); return end
		local foundNear = false
		for _, folderName in ipairs({ "GroundItems", "RareDrops", "DeathBags" }) do
			local f = Workspace:FindFirstChild(folderName)
			if f then
				for _, item in ipairs(f:GetChildren()) do
					local pPos = item:IsA("BasePart") and item.Position or (item:IsA("Model") and item:GetPivot().Position)
					if pPos and (pPos - hrp.Position).Magnitude <= 16 then
						foundNear = true
						local prompt = item:FindFirstChildWhichIsA("ProximityPrompt", true)
						if prompt and prompt.Enabled and (pPos - hrp.Position).Magnitude <= (prompt.MaxActivationDistance + 4) then
							pcall(fireproximityprompt, prompt)
						end
					end
				end
			end
		end
		if foundNear and (os.clock() - lastTakeAllAt) >= 1.5 then
			local rem = LS.getRemotes()
			if rem and rem.InventoryRequest then
				lastTakeAllAt = os.clock()
				pcall(rem.InventoryRequest.FireServer, rem.InventoryRequest, "TakeAllDropped")
			end
		end
		task.wait(0.35)
	end)
end)() end

-- ============================================================================
-- FLUFFY (LINK START) — 03 UNIVERSAL ANIMATION CATALOG, AUTO-LEARN & TELEMETRY
-- ============================================================================
-- Indexes ALL game timing sources:
--   1. ReplicatedStorage.Shared.AnimData (28 verified clips with start/finish/hits)
--   2. ReplicatedStorage.Shared.SkillData (35 weapon skills with windup/motion/hits)
--   3. ReplicatedStorage.Shared.CombatConfig (Combos, Moves, Block, Dodge, Tells)
--   4. ReplicatedStorage.Shared.MobData (88 actors / 442 entries with telegraph/tell/feint/geometry)
--   5. ReplicatedStorage.Shared.MobClips (251 procedural mob clips with windup/impact/length)
--   6. ReplicatedStorage.Animations & KeyframeSequence markers
--   7. Universal AnimationPlayed hook + Runtime Auto-Learn for ANY unseen AnimationId
do (function()
	local S  = ClientCtx.S
	local LS = ClientCtx.LS
	local isAliveEpoch = ClientCtx.isAliveEpoch
	local regConn      = ClientCtx.regConn
	local regCleanup   = ClientCtx.regCleanup

	local CAL_PATH = "Fluffy/linkstart/parry_cal_v1.json"
	local LOG_PATH = "Fluffy/linkstart/parry_log_latest.json"
	local MAX_LOGS = 600

	local PE = {
		animDb          = {}, -- [animIdDigits] = { id, name, category, hits={...}, start, finish, range, width, unblockable, verified }
		passiveIds      = {}, -- [animIdDigits] = true
		skillById       = {}, -- [skillId] = normalized skill timing entry
		mobAttackDb     = {}, -- [mobId][attackId] = normalized base/P1 mob attack entry
		mobAttackDbPhase= {}, -- [mobId][attackId] = normalized mid-phase mob attack entry
		mobAttackDbFinal= {}, -- [mobId][attackId] = normalized finalPhase mob attack entry
		mobClipDb       = {}, -- [mobId][clipName] = { windup, impact, length }
		learned         = {}, -- [animIdDigits] = { samples, avgAtFrac, biasSec, hits, parries, lastSeen }
		catalogCount    = 0,
		mobAtkCount     = 0,
		mobClipCount    = 0,
		learnedCount    = 0,
		catalogReady    = false,
		calDirty        = false,
		lastCalSaveAt   = 0,
		activeTracks    = setmetatable({}, { __mode = "k" }),
		boundAnimators  = setmetatable({}, { __mode = "k" }),
		logs            = {},
		logSeq          = 0,
		logDirty        = true,
		hudDirty        = true,
		records         = {},
		recordSeq       = 0,
		lastPingMs      = 0,
		lastActionText  = "Idle",
		lastHitboxInfo  = "",
		totalBlocks     = 0,
		perfectBlocks   = 0,
		totalDodges     = 0,
		perfectDodges   = 0,
		totalMisses     = 0,
		defendingUntil  = 0,
		dodgingUntil    = 0,
		jumpingUntil    = 0,
		activeClash     = false,
		activePin       = false,
		stats = {
			parry = 0, evade = 0, block = 0, hit = 0,
			defBlock = 0, defDodge = 0, skip = 0,
			deltaSumMs = 0, deltaCount = 0,
		},
		skipReasons = {},
		onAnimPlay = nil, -- wired by 04_timing_runtime.lua
	}
	ClientCtx.PE = PE
	S._parryEngine = PE

	local function extractAnimDigits(raw)
		return tostring(raw or ""):match("%d+")
	end
	PE.extractAnimDigits = extractAnimDigits

	local function shortName(model)
		if type(model) == "string" then return model end
		if typeof(model) == "Instance" then
			local d = model:GetAttribute("DisplayName") or model:GetAttribute("MobId")
			if type(d) == "string" and d ~= "" then return d end
			return model.Name
		end
		return "Threat"
	end

	-- ========================================================================
	-- 1. TELEMETRY & LOGGING
	-- ========================================================================
	-- Correlation is an estimate, never a server acknowledgement. Keep no actor in JSON.
	local pending = {}
	function PE.clearPendingLogs()
		table.clear(pending)
	end

	function PE.matchOutcome(actor, now, result)
		local candidate, count = nil, 0
		for i = #pending, 1, -1 do
			local d = pending[i]
			if now - d.t > 0.8 then
				table.remove(pending, i)
			elseif actor and d.actor == actor and now >= d.t
				and (result == "hit" or (result == "dodged" and d.action == "DEF_DDG")
					or ((result == "parried" or result == "blocked") and d.action == "DEF_BLK")) then
				candidate, count = d, count + 1
				table.remove(pending, i)
			end
		end
		if count ~= 1 then return { match = count > 1 and "ambiguous" or "unmatched" } end
		return {
			match = "estimated", defenseSeq = candidate.seq, threatId = candidate.id,
			action = candidate.action, attack = candidate.source, hb = candidate.hb,
			animId = candidate.animId, deltaMs = math.round((now - candidate.t) * 1000),
		}
	end

	local NOISE_SKIP_NOTES = {
		["Outside queue range"] = true,
		["ZeroDmg"] = true,
		["Feint"] = true,
		["Await StormBolt"] = true,
		["Missing or stale deadline"] = true,
	}

	local function normalizeSkipReason(note, stage)
		local s = tostring(note or stage or "skip")
		if s:sub(1, 9) == "Cancelled" then return "Cancelled" end
		return s
	end

	function PE.pushLog(evType, attacker, source, info)
		if type(info) == "string" then info = { note = info } end
		if evType == "SKIP" then
			PE.stats.skip = (PE.stats.skip or 0) + 1
			local reason = normalizeSkipReason(info and info.note, info and info.stage)
			PE.skipReasons = PE.skipReasons or {}
			PE.skipReasons[reason] = (PE.skipReasons[reason] or 0) + 1
			if not S.parry.verboseLog then
				if not S.parry.logSkips then return end
				local rawNote = info and info.note
				local rawStage = info and info.stage
				if NOISE_SKIP_NOTES[rawNote] or rawStage == "superseded" or reason == "Cancelled" then
					return
				end
				if rawNote == "Outside predicted hitbox" then
					local d = (info and tonumber(info.dist)) or (info and info.threat and tonumber(info.threat.dist))
					local recR = tonumber(S.parry.recordRange) or 110
					if d and d > recR then return end
				end
			end
		end

		PE.logSeq = PE.logSeq + 1
		local st = PE.stats
		if evType == "PARRY" or evType == "PERFECT_BLOCK" then st.parry = st.parry + 1
		elseif evType == "EVADE" or evType == "PERFECT_DODGE" then st.evade = st.evade + 1
		elseif evType == "BLOCK" then st.block = st.block + 1
		elseif evType == "HIT" or evType == "GUARD_BREAK" then st.hit = st.hit + 1
		elseif evType == "DEF_BLK" then st.defBlock = st.defBlock + 1
		elseif evType == "DEF_DDG" then st.defDodge = st.defDodge + 1
		end

		local dMs = info and info.deltaMs or nil
		if type(dMs) == "number" and (
			evType == "PARRY" or evType == "PERFECT_BLOCK" or evType == "PERFECT_DODGE"
			or evType == "BLOCK" or evType == "HIT" or evType == "EVADE"
		) then
			st.deltaSumMs = st.deltaSumMs + dMs
			st.deltaCount = st.deltaCount + 1
		end

		local item = info and info.threat
		local g = item and item.geo
		local now = os.clock()
		if item and item.attacker and (evType == "DEF_BLK" or evType == "DEF_DDG") and item.plannedAction ~= "Jump" then
			if #pending >= 64 then table.remove(pending, 1) end
			table.insert(pending, { actor = item.attacker, t = now, seq = PE.logSeq, id = item.seq,
				action = evType, source = item.source, hb = item.geoSource, animId = item.animId })
		end
		local rawDist = (info and info.dist) or (item and item.dist) or nil
		local cleanDist = type(rawDist) == "number" and (math.floor(rawDist * 10 + 0.5) / 10) or nil
		local rec = {
			seq    = PE.logSeq,
			localOk = item and item.localOk,
			threatId = item and item.seq or (info and info.threatId),
			match = info and info.match,
			defenseSeq = info and info.defenseSeq,
			action = info and info.action,
			attack = info and info.attack,
			etaMs = item and math.round((item.hitAt - now) * 1000), windowMs = item and item.windowMs, plannedAction = item and item.plannedAction,
			pingCompMs = (info and info.pingCompMs) or (item and item.pingCompMs),
			leadMs = (info and info.leadMs) or (item and item.leadMs),
			facingDeg = (info and info.facingDeg) or (item and item.facingDeg),
			damage = info and info.damage or nil,
			unblockable = (item and item.unblockable == true) or nil,
			unparryable = (item and item.unparryable == true) or nil,
			deathblow = (item and item.deathblow == true) or nil,
			frameMs = PE.frameMs,
			stage = (info and info.stage) or (info and info.match and "outcome") or (item and "requested" or nil),
			hitIndex = (item and item.hitIndex) or (info and info.hitIndex),
			fallback = item and item.fallback,
			catalogMiss = item and item.catalogMiss or nil,
			phase = item and item.phase,
			shape = g and g.shape, range = g and g.range, width = g and g.width,
			padding = item and S.parry.extraRange,
			ts     = os.date("%H:%M:%S"),
			clk    = math.floor(os.clock() * 1000) / 1000,
			ev     = evType,
			kind   = evType,
			att    = shortName(attacker),
			src    = tostring(source or "-"),
			animId = (info and info.animId) or (item and item.animId) or "-",
			deltaMs= dMs,
			dist   = cleanDist,
			hb     = info and info.hb or "-",
			ping   = PE.lastPingMs,
			note   = info and info.note or nil,
		}
		if PE.lastStallAt and now - PE.lastStallAt <= 1 then
			rec.stallMs = PE.lastStallMs
			rec.stallAgeMs = math.round((now - PE.lastStallAt) * 1000)
		end
		local wantSnap = (S.parry.enabled == true) or (S.parry.recording ~= false)
		if wantSnap and PE.snapshotCombat then
			if item and item.beforeAction then
				rec.state, rec.sample = item.beforeAction, "beforeAction"
			else
				local ok, state = pcall(PE.snapshotCombat, now)
				if ok then rec.state, rec.sample = state, "event" end
			end
		end
		table.insert(PE.logs, rec)
		if #PE.logs > MAX_LOGS then table.remove(PE.logs, 1) end
		PE.logDirty = true
		PE.hudDirty = true
	end

	function PE.formatLogLine(e)
		if not e then return "" end
		local dStr = type(e.deltaMs) == "number" and string.format(" %+dms", math.round(e.deltaMs)) or ""
		local distStr = type(e.dist) == "number" and string.format(" %.1f studs", e.dist) or ""
		local noteStr = e.note and (" [" .. tostring(e.note) .. "]") or ""
		return string.format("[%s] %-9s | %-16s | %-16s%s%s%s",
			tostring(e.ts or ""),
			tostring(e.ev or ""),
			tostring(e.att or "?"):sub(1, 16),
			tostring(e.src or "-"):sub(1, 16),
			dStr, distStr, noteStr
		)
	end

	function PE.clearLogs()
		PE.clearPendingLogs()
		table.clear(PE.logs)
		PE.logSeq = 0
		for k in pairs(PE.stats) do PE.stats[k] = 0 end
		if type(PE.skipReasons) == "table" then table.clear(PE.skipReasons) end
		PE.totalBlocks, PE.perfectBlocks, PE.totalDodges, PE.perfectDodges, PE.totalMisses = 0, 0, 0, 0, 0
		PE.logDirty = true
		PE.hudDirty = true
	end

	function PE.exportLogsJSON()
		local retained = { events = {}, matches = {} }
		local byAttacker, byMove = {}, {}
		local hitBreakdown = {
			total = 0, unmatched = 0, matchedDef = 0, ambiguous = 0, guardBreak = 0,
			whileStunned = 0, whileParalysed = 0, whileSnared = 0, whileBound = 0,
			whileRagdolled = 0, whileSheathed = 0, whilePin = 0, whileClash = 0,
			whileSwingWait = 0, highPing = 0,
		}
		for _, row in ipairs(PE.logs) do
			local ev = row.ev
			retained.events[ev] = (retained.events[ev] or 0) + 1
			if row.match then retained.matches[row.match] = (retained.matches[row.match] or 0) + 1 end
			local att = tostring(row.att or "Unknown")
			local aRec = byAttacker[att]
			if not aRec then
				aRec = { defBlock = 0, defDodge = 0, parry = 0, evade = 0, block = 0, hit = 0, pin = 0, clash = 0, skip = 0 }
				byAttacker[att] = aRec
			end
			local mvName = tostring((row.attack and row.attack ~= "" and row.attack) or row.src or "-")
			local mvKey = att .. ":" .. mvName
			local mRec = byMove[mvKey]
			if not mRec then
				mRec = { def = 0, parry = 0, evade = 0, block = 0, hit = 0, skip = 0, deltaSumMs = 0, deltaCount = 0 }
				byMove[mvKey] = mRec
			end
			if ev == "DEF_BLK" then
				aRec.defBlock = aRec.defBlock + 1; mRec.def = mRec.def + 1
			elseif ev == "DEF_DDG" then
				aRec.defDodge = aRec.defDodge + 1; mRec.def = mRec.def + 1
			elseif ev == "PARRY" or ev == "PERFECT_BLOCK" then
				aRec.parry = aRec.parry + 1; mRec.parry = mRec.parry + 1
			elseif ev == "EVADE" or ev == "PERFECT_DODGE" then
				aRec.evade = aRec.evade + 1; mRec.evade = mRec.evade + 1
			elseif ev == "BLOCK" then
				aRec.block = aRec.block + 1; mRec.block = mRec.block + 1
			elseif ev == "PIN" then
				aRec.pin = aRec.pin + 1
			elseif ev == "CLASH" then
				aRec.clash = aRec.clash + 1
			elseif ev == "SKIP" then
				aRec.skip = aRec.skip + 1; mRec.skip = mRec.skip + 1
			elseif ev == "HIT" or ev == "GUARD_BREAK" then
				aRec.hit = aRec.hit + 1; mRec.hit = mRec.hit + 1
				hitBreakdown.total = hitBreakdown.total + 1
				if row.match == "estimated" then hitBreakdown.matchedDef = hitBreakdown.matchedDef + 1
				elseif row.match == "ambiguous" then hitBreakdown.ambiguous = hitBreakdown.ambiguous + 1
				else hitBreakdown.unmatched = hitBreakdown.unmatched + 1 end
				if ev == "GUARD_BREAK" or row.note == "GuardBreak" then hitBreakdown.guardBreak = hitBreakdown.guardBreak + 1 end
				if type(row.ping) == "number" and row.ping >= 100 then hitBreakdown.highPing = hitBreakdown.highPing + 1 end
				local st = row.state
				if type(st) == "table" then
					if (tonumber(st.stunMs) or 0) > 0 then hitBreakdown.whileStunned = hitBreakdown.whileStunned + 1 end
					if (tonumber(st.paralysisMs) or 0) > 0 then hitBreakdown.whileParalysed = hitBreakdown.whileParalysed + 1 end
					if (tonumber(st.snareMs) or 0) > 0 then hitBreakdown.whileSnared = hitBreakdown.whileSnared + 1 end
					if (tonumber(st.boundMs) or 0) > 0 then hitBreakdown.whileBound = hitBreakdown.whileBound + 1 end
					if st.ragdolled == true then hitBreakdown.whileRagdolled = hitBreakdown.whileRagdolled + 1 end
					if st.sheathed == true then hitBreakdown.whileSheathed = hitBreakdown.whileSheathed + 1 end
					if st.pin == true then hitBreakdown.whilePin = hitBreakdown.whilePin + 1 end
					if st.clash == true then hitBreakdown.whileClash = hitBreakdown.whileClash + 1 end
					if (tonumber(st.swingWaitMs) or 0) > 0 then hitBreakdown.whileSwingWait = hitBreakdown.whileSwingWait + 1 end
				end
			end
			if type(row.deltaMs) == "number" then
				mRec.deltaSumMs = mRec.deltaSumMs + row.deltaMs
				mRec.deltaCount = mRec.deltaCount + 1
			end
		end
		for _, aRec in pairs(byAttacker) do
			local outcomes = aRec.parry + aRec.evade + aRec.block + aRec.hit
			if outcomes > 0 then
				aRec.hitPct = math.floor((aRec.hit / outcomes) * 1000 + 0.5) / 10
			end
		end
		for _, mRec in pairs(byMove) do
			if mRec.deltaCount > 0 then
				mRec.avgDeltaMs = math.floor((mRec.deltaSumMs / mRec.deltaCount) + 0.5)
			end
		end
		local payload = {
			game         = "LinkStart",
			schemaVersion = 5, settingsAtExport = S.parry,
			scriptVersion = ClientCtx.Version,
			firstSeq = PE.logs[1] and PE.logs[1].seq,
			lastSeq = PE.logs[#PE.logs] and PE.logs[#PE.logs].seq,
			exportedUtc = os.date("!%Y-%m-%dT%H:%M:%SZ"),
			retainedStats = retained,
			skipReasons = PE.skipReasons or {},
			summary = {
				byAttacker = byAttacker,
				byMove = byMove,
				hitBreakdown = hitBreakdown,
			},
			statsBasis = "session since reset; skip includes aggregated noise skips (skipReasons); dropped counts evicted rows only",
			retained = #PE.logs, dropped = PE.logSeq - #PE.logs,
			stateBasis = "always-on while Auto Parry is enabled; local observations including snare/hp/sp/speed; stall threshold 100ms",
			deltaBasis = "estimated same-actor local action to outcome, max 800ms",
			placeId      = game.PlaceId,
			placeVersion = game.PlaceVersion,
			exportedAt   = os.date("%Y-%m-%d %H:%M:%S"),
			pingMs       = PE.lastPingMs,
			catalogCount = PE.catalogCount,
			mobAtkCount  = PE.mobAtkCount,
			learnedCount = PE.learnedCount,
			stats        = PE.stats,
			learned      = PE.learned,
			logs         = PE.logs,
		}
		local ok, encoded = pcall(HttpService.JSONEncode, HttpService, payload)
		if not ok or type(encoded) ~= "string" or encoded == "" or encoded == "{}" then return nil end
		return encoded
	end

	function PE.saveLogsToFile(json)
		if type(writefile) ~= "function" then return false, "writefile unavailable" end
		json = json or PE.exportLogsJSON()
		if not json then return false, "could not encode logs" end
		local ok, err = pcall(function()
			if type(makefolder) == "function" and type(isfolder) == "function" then
				if not isfolder("Fluffy") then makefolder("Fluffy") end
				if not isfolder("Fluffy/linkstart") then makefolder("Fluffy/linkstart") end
			end
			writefile(LOG_PATH, json)
		end)
		return ok, ok and LOG_PATH or tostring(err)
	end

	function PE.exportStatus()
		local encoded = PE.exportLogsJSON()
		if not encoded then return "JSON encoding failed; previous export untouched." end
		local saved = PE.saveLogsToFile(encoded)
		local copied, result = false, nil
		if type(setclipboard) == "function" then copied, result = pcall(setclipboard, encoded) end
		if copied and result ~= false then
			return saved and "JSON saved and copied." or "JSON copied; file not saved."
		end
		return saved and "JSON saved; clipboard unavailable." or "Export failed; file and clipboard unavailable."
	end

	-- ========================================================================
	-- 2. AUTO-LEARN CALIBRATION PERSISTENCE
	-- ========================================================================
	function PE.loadCalibrations()
		if type(isfile) ~= "function" or type(readfile) ~= "function" then return end
		if not isfile(CAL_PATH) then return end
		local ok, raw = pcall(readfile, CAL_PATH)
		if not ok or type(raw) ~= "string" or #raw < 2 then return end
		local okJ, decoded = pcall(HttpService.JSONDecode, HttpService, raw)
		if okJ and type(decoded) == "table" and type(decoded.learned) == "table" then
			local cnt = 0
			for id, v in pairs(decoded.learned) do
				if type(id) == "string" and type(v) == "table" then
					PE.learned[id] = v
					cnt = cnt + 1
				end
			end
			PE.learnedCount = cnt
		end
	end

	function PE.flushCalibrations(force)
		if not PE.calDirty then return end
		if not force and (os.clock() - PE.lastCalSaveAt) < 8 then return end
		if type(writefile) ~= "function" then return end
		PE.calDirty = false
		PE.lastCalSaveAt = os.clock()
		pcall(function()
			if type(makefolder) == "function" and type(isfolder) == "function" then
				if not isfolder("Fluffy") then makefolder("Fluffy") end
				if not isfolder("Fluffy/linkstart") then makefolder("Fluffy/linkstart") end
			end
			writefile(CAL_PATH, HttpService:JSONEncode({
				version = 1,
				placeVersion = game.PlaceVersion,
				learned = PE.learned,
			}))
		end)
	end

	function PE.resetCalibrations()
		table.clear(PE.learned)
		PE.learnedCount = 0
		PE.calDirty = true
		PE.flushCalibrations(true)
		PE.hudDirty = true
		ClientCtx.notify("Parry Calibration", "Cleared learned animation offsets.", 2.5)
	end

	-- Record hit outcome & refine unknown or drifted AnimationId timing
	function PE.recordOutcome(animId, outcome, deltaSec, trackLen)
		if not animId or animId == "-" or animId == "" then return end
		local id = extractAnimDigits(animId) or tostring(animId)
		local rec = PE.learned[id]
		if not rec then
			rec = { samples = 0, biasSec = 0, hits = 0, parries = 0, dodges = 0, lastLen = trackLen }
			PE.learned[id] = rec
			PE.learnedCount = PE.learnedCount + 1
		end
		rec.samples = rec.samples + 1
		rec.lastSeen = os.time()
		if type(trackLen) == "number" and trackLen > 0.1 then rec.lastLen = trackLen end
		if outcome == "PARRY" or outcome == "PERFECT_BLOCK" then
			rec.parries = rec.parries + 1
		elseif outcome == "DODGE" or outcome == "PERFECT_DODGE" then
			rec.dodges = rec.dodges + 1
		elseif outcome == "HIT" then
			rec.hits = rec.hits + 1
		end
		-- If we took a hit or blocked late/early, nudge bias smoothly when S.parry.autoLearn is on
		if S.parry.autoLearn and type(deltaSec) == "number" and math.abs(deltaSec) < 0.6 then
			local step = math.clamp(deltaSec * 0.35, -0.06, 0.06)
			rec.biasSec = math.clamp((rec.biasSec or 0) + step, -0.25, 0.25)
			PE.calDirty = true
		end
	end

	-- ========================================================================
	-- 3. PASSIVE / OFFENSIVE CLASSIFICATION & NAME PROFILES (UNIVERSAL FALLBACK)
	-- ========================================================================
	local STRICT_PASSIVE_WORDS = {
		"idle", "walk", "run", "sprint", "jump", "fall", "climb", "swim", "sit",
		"stance", "death", "fidget", "equip", "unequip", "sheathe", "unsheathe",
		"reload", "stagger", "hitreact", "hit_react", "sleep", "dormant", "flinch",
		"emote", "dance", "craft", "ragdoll", "knockdown", "getup", "respawn",
		"guardbreak", "guard_break", "roll", "dashforwards", "dashleft", "dashright",
		"dashback", "swordblock", "swordidle", "swordwalk", "swordsprint", "sheathedsprint",
	}

	local OFFENSIVE_KEYWORDS = {
		"attack", "slash", "strike", "smash", "crush", "bash", "stab", "thrust",
		"shot", "shoot", "toss", "sweep", "cleave", "slam", "bite", "claw", "punch",
		"kick", "stomp", "barrage", "burst", "beam", "rain", "spray", "breath",
		"gust", "lunge", "pounce", "charge", "combo", "skill", "critical", "crit",
		"aerial", "tornado", "counter", "fatal", "uppercut", "shatter", "volley",
		"blast", "reap", "clamp", "dive", "spit", "swing", "pierce", "whirl",
		"quake", "flurry", "grab", "execute", "headbutt", "jab", "hit", "leap",
		"cut", "edge", "arc", "rush", "tempest", "eclipse", "starburst",
	}

	local function isPassiveAnimName(name)
		local lower = tostring(name or ""):lower()
		if lower == "" then return false end
		for _, w in ipairs(STRICT_PASSIVE_WORDS) do
			if lower:find(w, 1, true) then return true end
		end
		for _, w in ipairs(OFFENSIVE_KEYWORDS) do
			if lower:find(w, 1, true) then return false end
		end
		if lower:find("block", 1, true) or lower:find("clash", 1, true) then
			return true
		end
		return false
	end
	PE.isPassiveAnimName = isPassiveAnimName

	local SKILL_NAME_PROFILES = {
		{ words = { "barrage", "flurry", "stream", "eclipse", "octave", "rapid", "multi", "combo" }, atFracs = { 0.25, 0.50, 0.75 }, range = 9.5, width = 9, multiHit = true },
		{ words = { "leap", "jump", "slam", "drop", "smash", "breaker", "heavy" }, atFracs = { 0.52 }, range = 13, width = 11, unblockable = false },
		{ words = { "crit", "decapitat", "fatal", "vorpal", "execution", "pierc" }, atFracs = { 0.48 }, range = 11, width = 7, unblockable = false },
		{ words = { "thrust", "lunge", "rush", "dash", "sting", "linear", "spike" }, atFracs = { 0.40 }, range = 12, width = 6 },
		{ words = { "cleave", "sweep", "horizontal", "cyclone", "whirl", "tempest", "arc" }, atFracs = { 0.44 }, range = 10, width = 12 },
		{ words = { "shot", "shoot", "arrow", "throw", "dart" }, atFracs = { 0.36 }, range = 36, width = 5, isProjectile = true },
	}

	-- ========================================================================
	-- 4. CATALOG BUILDER (LIVE GAME DATA + ANIMATIONS + MOBCLIPS + MOBDATA)
	-- ========================================================================
	local function registerAnimId(rawId, name, category, data)
		local id = extractAnimDigits(rawId)
		if not id or id == "0" then return nil end

		local cleanName = tostring(name or "Anim_" .. id)
		local hits = data and data.hits or {}
		local hasHits = type(hits) == "table" and #hits > 0
		if not hasHits and isPassiveAnimName(cleanName) then
			PE.passiveIds[id] = true
			return nil
		end

		local existing = PE.animDb[id]
		if existing then
			-- AnimData reuses IDs across named clips with different marker sets.
			if category == "AnimData" and existing.verified and hasHits and existing.name ~= cleanName then
				existing.variants = existing.variants or { [existing.name] = existing.hits }
				existing.variants[cleanName] = hits
			end
			if hasHits and not existing.verified then
				existing.hits = hits
				existing.start = data.start or existing.start
				existing.finish = data.finish or existing.finish
				existing.verified = true
			end
			return existing
		end

		local entry = {
			id          = id,
			name        = cleanName,
			category    = category or "Anim",
			start       = (data and data.start) or 0,
			finish      = (data and data.finish) or 0,
			hits        = hasHits and hits or {},
			range       = (data and data.range) or 9.5,
			width       = (data and data.width) or 8.5,
			unblockable = (data and data.unblockable) == true,
			verified    = hasHits,
		}
		PE.animDb[id] = entry
		PE.catalogCount = PE.catalogCount + 1
		return entry
	end

	function PE.buildCatalog()
		PE.loadCalibrations()

		-- A. ReplicatedStorage.Shared.AnimData (28 verified clips)
		local animData = LS.shared("AnimData")
		if type(animData) == "table" then
			for clipName, clip in pairs(animData) do
				if type(clip) == "table" and clip.id then
					registerAnimId(clip.id, clipName, "AnimData", {
						start  = tonumber(clip.start) or 0,
						finish = tonumber(clip.finish) or 0,
						hits   = type(clip.hits) == "table" and clip.hits or {},
					})
				end
			end
		end

		-- RangedData tracks have no victim impact marker. Only Shot supplies the trajectory.
		local ranged = LS.shared("RangedData")
		if ranged and ranged.Tools then
			for _, weapon in pairs(ranged.Tools) do
				for _, id in pairs(weapon.anims or {}) do
					PE.passiveIds[tostring(id)] = true
				end
			end
		end

		-- B. ReplicatedStorage.Shared.SkillData (57 skills)
		local skillData = LS.shared("SkillData")
		if type(skillData) == "table" then
			for skillKey, sk in pairs(skillData) do
				if type(sk) == "table" then
					local sid = tostring(sk.id or skillKey)
					local wu = tonumber(sk.windup) or 0.5
					local mot = tonumber(sk.motion) or 0.3
					local hitList = {}
					local leapCfg = type(sk.leap) == "table" and sk.leap or nil
					local defaultRng = leapCfg and (tonumber(leapCfg.radius) or 10) or 8
					local maxRng, maxWid = defaultRng, defaultRng
					if type(sk.hits) == "table" then
						for _, h in ipairs(sk.hits) do
							if type(h) == "table" and type(h.at) == "number" then
								local hr = tonumber(h.range)
								local hw = tonumber(h.width)
								if not hr or hr <= 0 then hr = defaultRng end
								if not hw or hw <= 0 then hw = defaultRng end
								maxRng = math.max(maxRng, hr)
								maxWid = math.max(maxWid, hw)
								hitList[#hitList + 1] = {
									at    = h.at,
									range = hr,
									width = hw,
									area  = tonumber(h.area),
									bolt  = h.bolt,
									cutAt = tonumber(h.cutAt),
								}
							end
						end
					end
					if #hitList == 0 and sk.hits == nil then
						hitList[1] = { at = math.max(mot * 0.5, 0.1), range = maxRng, width = maxWid }
					end
					local dashReach = 0
					if type(sk.dash) == "table" then
						dashReach = (tonumber(sk.dash.speed) or 0) * (tonumber(sk.dash.duration) or 0)
					end
					PE.skillById[sid] = {
						id          = sid,
						name        = tostring(sk.name or sid),
						weapon      = sk.weapon,
						windup      = wu,
						motion      = mot,
						postDelay   = tonumber(sk.postDelay) or 0.4,
						hits        = hitList,
						range       = maxRng,
						width       = maxWid,
						leap        = sk.leap ~= nil,
						leapCfg     = leapCfg,
						spin        = sk.spin ~= nil,
						dashReach   = dashReach,
						raw         = sk,
						unblockable = sk.unblockable == true,
						tell        = sk.tell,
					}
					-- Also register any Animation objects / anim keys inside SkillData
					if type(sk.anims) == "table" and type(animData) == "table" then
						for _, aName in ipairs(sk.anims) do
							local ad = animData[aName]
							if type(ad) == "table" and ad.id then
								registerAnimId(ad.id, sid .. ":" .. tostring(aName), "Skill", {
									start  = ad.start,
									finish = ad.finish,
									hits   = ad.hits,
									range  = maxRng,
									width  = maxWid,
									unblockable = PE.skillById[sid].unblockable,
								})
							end
						end
					end
				end
			end
		end

		-- C. ReplicatedStorage.Animations & KeyframeSequences
		local animFolder = ReplicatedStorage:FindFirstChild("Animations")
		if animFolder then
			for _, desc in ipairs(animFolder:GetDescendants()) do
				if desc:IsA("Animation") then
					registerAnimId(desc.AnimationId, desc.Name, "RS_Animations", nil)
				end
			end
		end

		-- D. ReplicatedStorage.Shared.MobClips (251 procedural clips across 32+ templates)
		local mobClips = LS.shared("MobClips")
		PE.clipTemplates = mobClips and mobClips.templates
		if type(mobClips) == "table" and type(mobClips.templates) == "table" then
			for mobId, tmpl in pairs(mobClips.templates) do
				if type(tmpl) == "table" and type(tmpl.clips) == "table" then
					local map = {}
					for clipName, c in pairs(tmpl.clips) do
						if type(c) == "table" then
							map[clipName] = {
								windup = tonumber(c.windup) or 0,
								impact = type(c.impact) == "table" and c.impact or nil,
								length = tonumber(c.length) or 1.5,
							}
							PE.mobClipCount = PE.mobClipCount + 1
						end
					end
					PE.mobClipDb[mobId] = map
				end
			end
		end

		-- E. ReplicatedStorage.Shared.MobData (88 actors / 442 entries — phase-scoped so finalPhase never overwrites P1!)
		local mobData = LS.shared("MobData")
		if type(mobData) == "table" then
			for mobId, m in pairs(mobData) do
				if type(m) == "table" then
					local baseAtks = {}
					local phaseAtks = {}
					local finalAtks = {}
					local function ingestList(tbl, destMap, phase)
						if type(tbl) ~= "table" then return end
						for _, a in pairs(tbl) do
							if type(a) == "table" and type(a.id) == "string" then
								local tell = a.tell
								local kind = tostring(a.kind or "melee")
								-- BestiaryWindow:1607-1610: tell is display metadata only.
								--   jumpOnly    : MUST jump (cannot parry or dodge)
								--   isDeathblow : MUST parry (cannot dodge)
								--   unparryable : parryable == false -> MUST dodge (cannot parry/block)
								--   unblockable : breaks plain block, STILL parryable unless unparryable or jumpOnly
								local isJumpOnly    = a.jumpOnly == true
								local isDeathblow   = a.deathblow ~= nil
								local isUnparryable = (a.parryable == false)
								local isDodgeable   = (not isJumpOnly) and (a.dodgeable ~= false) and (not isDeathblow)
								local isUnblockable = not isDeathblow and (a.unblockable == true or isUnparryable or kind == "aoe" or kind == "leap")
								local rng = tonumber(a.range) or tonumber(a.maxRange) or tonumber(a.radius) or 10
								local wid = tonumber(a.width) or (tonumber(a.radius) and tonumber(a.radius) * 2) or 8
								local rad = tonumber(a.radius)
								local hitCount = type(a.hits) == "number" and a.hits or (type(a.hits) == "table" and #a.hits) or 1
								local dmg = tonumber(a.damage) or 0
								local hasHazard = (a.bind ~= nil) or (a.feint ~= nil) or (type(a.lifeRings) == "table")
									or (a.id == "LastStand" and type(m.lastStand) == "table")
								local nonDamaging = (dmg <= 0 and not hasHazard) or ((kind == "call" or kind == "stalks") and not hasHazard)
								local atLeftVal  = (type(a.at) == "table" and tonumber(a.at.left)) or tonumber(a.left) or 0
								local atAheadVal = (type(a.at) == "table" and tonumber(a.at.ahead)) or tonumber(a.ahead) or 0
								destMap[a.id] = {
									id             = a.id,
									model          = m.model or mobId,
									phase          = phase,
									kind           = kind,
									damage         = dmg,
									nonDamaging    = nonDamaging,
									telegraph      = tonumber(a.telegraph) or 0.7,
									duration       = tonumber(a.duration) or 0,
									interval       = tonumber(a.interval) or 0.3,
									speed          = tonumber(a.speed) or 0,
									walk           = tonumber(a.walk) or 0,
									defScale       = tonumber(m.scale) or 1,
									hits           = hitCount,
									hitsTable      = type(a.hits) == "table" and a.hits or nil,
									blows          = type(a.blows) == "table" and a.blows or nil,
									tell           = tell,
									parryable      = (not isJumpOnly) and (not isUnparryable),
									unparryable    = isUnparryable,
									dodgeable      = isDodgeable,
									unblockable    = isUnblockable,
									preferDodge    = isUnparryable,
									jumpOnly       = isJumpOnly,
									isDeathblow    = isDeathblow,
									storm          = type(a.storm) == "table" and a.storm or nil,
									relentless     = a.relentless == true,
									relentlessFree = tonumber(a.relentlessFree) or nil,
									noAutoParry    = a.noAutoParry == true,
									anyFacing      = a.anyFacing == true,
									feint          = a.feint ~= nil,
									feintTarget    = type(a.feint) == "string" and a.feint or nil,
									range          = rng,
									width          = wid,
									radius         = rad,
									near           = tonumber(a.near) or 0,
									behind         = a.behind == true,
									atTarget       = a.atTarget == true,
									deathblow      = tonumber(a.deathblow) or nil,
									hold           = tonumber(a.hold) or 0,
									first          = tonumber(a.first) or 0,
									perch          = tonumber(a.perch) or 0,
									diveTime       = tonumber(a.diveTime) or 0,
									hop            = tonumber(a.hop) or 0,
									kicks          = type(a.kicks) == "table" and a.kicks or nil,
									withdraw       = type(a.withdraw) == "table" and a.withdraw or nil,
									top            = tonumber(a.top) or 0,
									swing          = type(a.swing) == "table" and a.swing or nil,
									clipAs         = a.clipAs,
									autoParry      = tonumber(a.autoParry) or nil,
									lateGrace      = tonumber(a.lateGrace) or 0,
									atLeft         = atLeftVal,
									atAhead        = atAheadVal,
									blowAt         = type(a.at) == "number" and a.at or nil,
									whirl          = type(a.whirl) == "table" and a.whirl or nil,
									vines          = type(a.vines) == "table" and a.vines or nil,
									hammer         = type(a.hammer) == "table" and a.hammer or nil,
									tempest        = type(a.tempest) == "table" and a.tempest or nil,
									rings          = type(a.rings) == "table" and a.rings or nil,
									snore          = type(a.snore) == "table" and a.snore or nil,
									roll           = type(a.roll) == "table" and a.roll or nil,
									lob            = type(a.lob) == "table" and a.lob or nil,
									beats          = type(a.beats) == "table" and a.beats or nil,
									detonate       = type(a.detonate) == "table" and a.detonate or nil,
									lunge          = type(a.lunge) == "table" and a.lunge or nil,
									brand          = type(a.brand) == "table" and a.brand or nil,
									skewer         = type(a.skewer) == "table" and a.skewer or nil,
									stalks         = type(a.stalks) == "table" and a.stalks or nil,
									lifeRings      = type(a.lifeRings) == "table" and a.lifeRings or nil,
									paralyse       = type(a.paralyse) == "table" and a.paralyse or nil,
									roof           = type(a.roof) == "table" and a.roof or nil,
									ensnare        = type(a.ensnare) == "table" and a.ensnare or nil,
									growth         = type(a.growth) == "table" and a.growth or nil,
									wave           = type(a.wave) == "table" and a.wave or nil,
									combo          = type(a.combo) == "table" and a.combo or nil,
									followup       = type(a.followup) == "table" and a.followup or nil,
									lastStand      = (a.id == "LastStand" and type(m.lastStand) == "table") and m.lastStand or nil,
								}
								PE.mobAtkCount = PE.mobAtkCount + 1
							end
						end
					end
					ingestList(m.attacks, baseAtks, "base")
					if type(m.phase) == "table" then ingestList(m.phase.attacks, phaseAtks, "phase") end
					if type(m.boss) == "table" and type(m.boss.flood) == "table" then
						ingestList(m.boss.flood.attacks, phaseAtks, "flood")
					end
					if type(m.boss) == "table" and type(m.boss.finalPhase) == "table" then
						ingestList(m.boss.finalPhase.attacks, finalAtks, "finalPhase")
					end
					-- Add phase-only attack IDs to baseAtks fallback WITHOUT overwriting P1 shared IDs
					for id, entry in pairs(phaseAtks) do
						if baseAtks[id] == nil then baseAtks[id] = entry end
					end
					for id, entry in pairs(finalAtks) do
						if baseAtks[id] == nil then baseAtks[id] = entry end
					end
					PE.mobAttackDb[mobId] = baseAtks
					if next(phaseAtks) ~= nil then PE.mobAttackDbPhase[mobId] = phaseAtks end
					if next(finalAtks) ~= nil then PE.mobAttackDbFinal[mobId] = finalAtks end
				end
			end
		end

		PE.catalogReady = true
	end

	function PE.getMobAttack(mobId, atkId, isFinalPhase)
		if type(mobId) ~= "string" or type(atkId) ~= "string" then return nil end
		if isFinalPhase == true then
			local fm = PE.mobAttackDbFinal[mobId]
			if fm and fm[atkId] then return fm[atkId] end
			local pm = PE.mobAttackDbPhase[mobId]
			if pm and pm[atkId] then return pm[atkId] end
		end
		local bm = PE.mobAttackDb[mobId]
		if bm and bm[atkId] then return bm[atkId] end
		local pm = PE.mobAttackDbPhase[mobId]
		if pm and pm[atkId] then return pm[atkId] end
		local fm = PE.mobAttackDbFinal[mobId]
		if fm and fm[atkId] then return fm[atkId] end
		return nil
	end

	function PE.getMobAttackMap(mobId, isFinalPhase)
		if type(mobId) ~= "string" then return nil end
		if isFinalPhase == true then
			return PE.mobAttackDbFinal[mobId] or PE.mobAttackDbPhase[mobId] or PE.mobAttackDb[mobId]
		end
		return PE.mobAttackDb[mobId]
	end

	-- ========================================================================
	-- 5. UNIVERSAL ANIMATION ID TIMING RESOLVER (KNOWN + LEARNED + ANY UNSEEN ID)
	-- ========================================================================
	function PE.resolveAnimTrack(track, actor)
		if not track or not track.Animation then return nil end
		local rawId = track.Animation.AnimationId
		local id = extractAnimDigits(rawId)
		if not id or id == "0" then return nil end
		if PE.passiveIds[id] then return nil end

		local animName = (track.Name ~= "" and track.Name ~= "Animation") and track.Name or track.Animation.Name
		local entry = PE.animDb[id]

		-- Filter out locomotion/idle/looped animations unless explicitly verified in AnimData
		if not entry or not entry.verified then
			if track.Looped == true then return nil end
			local prio = track.Priority
			if prio == Enum.AnimationPriority.Core
				or prio == Enum.AnimationPriority.Idle
				or prio == Enum.AnimationPriority.Movement
			then
				return nil
			end
		end

		-- If not in verified AnimData, filter passive names
		if not entry and isPassiveAnimName(animName) then
			PE.passiveIds[id] = true
			return nil
		end

		local speed = math.max(math.abs(tonumber(track.Speed) or 1), 0.25)
		local len = tonumber(track.Length) or 0
		if len <= 0.05 and entry and entry.finish > 0 then
			len = entry.finish
		end
		if len <= 0.05 then
			local lRec = PE.learned[id]
			len = (lRec and lRec.lastLen) or 1.0
		end

		local pos = tonumber(track.TimePosition) or 0
		local bias = 0
		local lRec = PE.learned[id]
		if lRec and type(lRec.biasSec) == "number" then
			bias = lRec.biasSec
		end

		local hitTimes = {}
		local range, width, unblockable, sourceKind = 9.5, 8.5, false, "UNIVERSAL_DYNAMIC"

		if entry and entry.verified and #entry.hits > 0 then
			sourceKind = "ANIMDATA_VERIFIED"
			range = entry.range or 9.5
			width = entry.width or 8.5
			unblockable = entry.unblockable == true
			local markers = entry.hits
			if entry.variants then
				markers = entry.variants[animName]
				if not markers then return nil, "Ambiguous animation ID" end
			end
			for _, hAt in ipairs(markers) do
				local rem = (hAt - pos) / speed + bias
				if rem > -0.05 then
					hitTimes[#hitTimes + 1] = math.max(rem, 0.01)
				end
			end
		else
			-- Try name profile match for unseen IDs
			local lower = tostring(animName or ""):lower()
			local matchedProf = nil
			for _, prof in ipairs(SKILL_NAME_PROFILES) do
				for _, w in ipairs(prof.words) do
					if lower:find(w, 1, true) then
						matchedProf = prof
						break
					end
				end
				if matchedProf then break end
			end

			if matchedProf then
				sourceKind = "NAME_PROFILE"
				range = matchedProf.range or 10
				width = matchedProf.width or 8.5
				unblockable = matchedProf.unblockable == true
				for _, frac in ipairs(matchedProf.atFracs) do
					local hAt = len * frac
					local rem = (hAt - pos) / speed + bias
					if rem > -0.05 then
						hitTimes[#hitTimes + 1] = math.max(rem, 0.01)
					end
				end
			elseif S.parry.supportAllAnims then
				-- Universal fallback for ANY unknown AnimationId
				sourceKind = lRec and "LEARNED_ANIM" or "UNIVERSAL_FALLBACK"
				local targetFrac = 0.42
				local hAt = math.clamp(len * targetFrac, 0.14, 1.45)
				local rem = (hAt - pos) / speed + bias
				if rem > -0.05 then
					hitTimes[1] = math.max(rem, 0.01)
				end
			end
		end

		if #hitTimes == 0 then return nil end

		return {
			animId      = id,
			animName    = tostring(animName or ("Anim_" .. id)),
			sourceKind  = sourceKind,
			hitETAs     = hitTimes,
			length      = len,
			speed       = speed,
			range       = range,
			width       = width,
			unblockable = unblockable,
		}
	end

	-- ========================================================================
	-- 6. UNIVERSAL ANIMATOR HOOK (PLAYERS, FIGHTERS, CLIENTMOBS, WORKSPACE)
	-- ========================================================================
	local function bindAnimator(animator, actor)
		if not animator or PE.boundAnimators[animator] then return end
		PE.boundAnimators[animator] = true
		regConn(animator.AnimationPlayed:Connect(function(track)
			if not isAliveEpoch() or not S.parry.enabled or not S.parry.supportAllAnims then return end
			if not actor or not actor.Parent then return end
			if actor == ClientCtx.getChar() then return end
			if type(PE.onAnimPlay) == "function" then
				pcall(PE.onAnimPlay, track, actor)
			end
		end))
	end

	local function watchActorModel(model)
		if not model or not model:IsA("Model") then return end
		if model == ClientCtx.getChar() then return end
		local hum = model:FindFirstChildOfClass("Humanoid")
		local anim = (hum and hum:FindFirstChildOfClass("Animator")) or model:FindFirstChildOfClass("Animator")
		if anim then
			bindAnimator(anim, model)
		end
		regConn(model.DescendantAdded:Connect(function(desc)
			if not isAliveEpoch() then return end
			if desc:IsA("Animator") then
				bindAnimator(desc, model)
			end
		end))
	end

	function PE.initAnimatorWatchers()
		for _, p in ipairs(Players:GetPlayers()) do
			if p ~= game:GetService("Players").LocalPlayer then
				if p.Character then watchActorModel(p.Character) end
				regConn(p.CharacterAdded:Connect(function(ch)
					if isAliveEpoch() then watchActorModel(ch) end
				end))
			end
		end
		regConn(Players.PlayerAdded:Connect(function(p)
			if p ~= game:GetService("Players").LocalPlayer then
				regConn(p.CharacterAdded:Connect(function(ch)
					if isAliveEpoch() then watchActorModel(ch) end
				end))
			end
		end))

		for _, folderName in ipairs({ "Fighters", "ClientMobs" }) do
			local f = game:GetService("Workspace"):FindFirstChild(folderName)
			if f then
				for _, ch in ipairs(f:GetChildren()) do
					watchActorModel(ch)
				end
				regConn(f.ChildAdded:Connect(function(ch)
					if isAliveEpoch() then watchActorModel(ch) end
				end))
			end
		end

		-- Catch any other Humanoid/Animator spawned directly in Workspace
		regConn(game:GetService("Workspace").ChildAdded:Connect(function(ch)
			if not isAliveEpoch() then return end
			if ch:IsA("Model") and ch:FindFirstChildOfClass("Humanoid") then
				watchActorModel(ch)
			end
		end))
	end

	PE.buildCatalog()
	PE.initAnimatorWatchers()
	regCleanup(function()
		PE.flushCalibrations(true)
	end)
end)() end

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
	local lastParrySuccessAt = -10
	local lastParryHitAt = 0
	local lastParryAttacker = nil
	local blockSeqToken = 0

	-- Built-in Auto Feint-Cancel state (tracks both manual CombatClient & bot M1/Heavy/Skill windups!)
	local localAttackKind = nil          -- "m1" | "heavy" | "skill"
	local localAttackFeintUntil = 0
	local observed = {}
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
					observed.at, observed.move = nowT, tostring(mv.id or mv.name or "action")
					observed.kind = (type(sd) == "table" and mv.id and sd[mv.id]) and "skill" or (mv.m2 ~= nil and "heavy" or "m1")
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
					observed.at, observed.move, observed.kind = nowT, tostring(sk.id or sk.name or "windup"), "skill"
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
	local lastSwingCoverage = setmetatable({}, { __mode = "k" })
	local rawHandleVel            = setmetatable({}, { __mode = "k" }) -- zero-lag handle.Value velocity samples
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
			-- Inside a PvE Boss Room (BossFight attribute or X > 4000 fallback), never waste parry cooldowns on raid teammates!
			local myHrp = getHRP()
			if LocalPlayer:GetAttribute("BossFight") ~= nil or (myHrp and myHrp.Position.X > 4000) then
				return false
			end
			return S.parry.parryPlayers == true
		end
		return S.parry.parryFighters == true
	end

	-- Zero-lag server CFrame: prefer raw CFrameValue.Value over MobState.cframeOf (which lags 160ms via segment(now - 0.16))
	local function getActorCF(actor)
		if not actor then return nil end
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
			if hrp and hrp:IsA("BasePart") then return hrp.AssemblyLinearVelocity end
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
		if geo.behind == true then
			zMin = -2.5
			zMax = effRng + off
		else
			zMin = -effRng - off
			if nearDead > 0 then
				zMax = math.min(-(nearDead - effPad * 0.5) - off, (geo.tightMelee and 3.5 or 4.0) - off)
			else
				zMax = (geo.tightMelee and 3.5 or 4.0) - off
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

	local function threatInside(item, eta)
		if item.sweep then return item.sweep.onPath == true end
		if not S.parry.hitboxCheck and not item.lifePath then return true end
		local hrp = getHRP()
		if not hrp then return false end
		if item.geo and item.geo.shape == "target" then return true end
		if item.projectile then return item.onTrajectory == true end
		if item.geoSource == "SWEPT_CHARGE_TTC" and item.chargeRec ~= nil then
			return item.chargeOnCourse == true
		end
		local curPos = hrp.Position
		local leadT = math.clamp(eta or 0, 0, 0.55)

		local rawCF = item.fixedOriginCF
		local predCF = rawCF
		local leapExtraPad = 0
		if not rawCF then
			local acf = getActorCF(item.attacker)
			if not acf then return false end
			rawCF = acf
			predCF = acf
			if S.parry.predictVel then
				local vel = getActorVel(item.attacker)
				local velScale = (item.leapOriginPredict and (math.abs(vel.Y) > 5 or vel.Magnitude > 35)) and 1.0 or 0.70
				if item.leapOriginPredict and vel.Magnitude > 40 then
					leapExtraPad = 6.0
				end
				local shift = vel * (leadT * velScale)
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

		-- Expanding (outward) or Contracting (inward, e.g. NeriusLifeRing) shockwave rings
		if item.geo and item.geo.shape == "ring" and item.ringSpeed and item.ringStartAt then
			local myPos = S.parry.predictVel and (curPos + hrp.AssemblyLinearVelocity * (leadT * 0.65)) or curPos
			local elapsed = math.max((os.clock() + leadT) - item.ringStartAt, 0)
			local band = (item.ringBand or 5) * 0.5 + (tonumber(S.parry.extraRange) or 3.5)
			local d = (Vector3.new(myPos.X, 0, myPos.Z) - Vector3.new(predCF.Position.X, 0, predCF.Position.Z)).Magnitude
			if item.lifePath then
				local path = item.lifePath
				if os.clock() > path.finish then return false end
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
			local elapsed = math.max((os.clock() + leadT) - item.waveStartAt, 0)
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

		-- Check BOTH current positions AND velocity-predicted positions so lunging/moving mobs never falsely report [OUT]
		if isPointInThreatGeo(curPos, rawCF, item.geo, leapExtraPad) then
			return true
		end
		if S.parry.predictVel and leadT > 0.01 then
			local predPos = curPos + hrp.AssemblyLinearVelocity * (leadT * 0.65)
			if isPointInThreatGeo(predPos, predCF, item.geo, leapExtraPad) then
				return true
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

	local function guardOrigin(item)
		if item.geoSource == "SERVER_AOE" and (item.source == "RightJab" or item.source == "LeftJab")
			and not item.deathblow and not item.jumpOnly and item.phase == "base" and neriusF3(item.attacker) then
			return getActorCF(item.attacker) or item.fixedOriginCF
		end
		return item.fixedOriginCF or getActorCF(item.attacker)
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
		local urgentBypass = (item.jumpOnly == true) or (item.unparryable == true) or (item.deathblow == true)
		if (not urgentBypass) and now < nextDefense then
			item.skipReason = "Defense cooldown"
			return false
		end

		local rem = LS.getRemotes()
		local cr = rem and rem.CombatRequest
		if not cr or not cr:IsA("RemoteEvent") then return false end

		local eta = item.hitAt - now
		-- 1) Jump-only expanding shockwave rings (Asterius Kingquake / KingsWrath): CANNOT be parried or dodged -> MUST JUMP!
		if item.jumpOnly == true then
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

		if isDeathblow or ((not isUnparryable) and (not overlapUnparryable) and (not isPreferDodge) and S.parry.mode == "Parry Only") then
			action = "Block"
		elseif isUnparryable or overlapUnparryable or S.parry.mode == "Dodge Only" or isPreferDodge then
			action = "Dodge"
		elseif S.parry.mode == "Block Then Dodge" then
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
			if (not isDeathblow) and S.parry.mode ~= "Parry Only" and canDodgeNow(char, now) and (not (blockingActive and now < blockReleaseAt) or item.attacker ~= lastParryAttacker or isUnblockable) then
				action = "Dodge"
				item.fallback = "Block unavailable"
			else
				item.skipReason = "Block unavailable"
				return false
			end
		end

		if action == "Dodge" and not canDodgeNow(char, now) then
			-- Unparryable (parryable==false) can NEVER fall back to Block; parryable unblockables CAN fall back to Parry!
			if (not isUnparryable) and S.parry.mode ~= "Dodge Only" and canParryNow(char, now, item) then
				action = "Block"
				item.fallback = "Dodge unavailable"
			else
				item.skipReason = "Dodge unavailable"
				return false
			end
		end

		local window = action == "Dodge" and dWin or pWin
		if waitForDefenseWindow(item, eta, window, action) then return false end
		local etaLeft = math.max(0, eta)
		local attLabel = getMobDisplayName(item.attacker)

		if action == "Dodge" then
			captureDefenseState(item, now, dWin, "Dodge")
			releaseBlock()
			-- Do NOT fire Feint right before Dodge: Dodge cancels swings natively, whereas Feint adds recovery/desync
			local isCircleAoe = item.geo and (item.geo.shape == "circle" or item.geo.shape == "ring" or item.geo.shape == "sphere")
			local dDir = computeDodgeDir(char, item.attacker, item.fixedOriginCF, isCircleAoe)
			local usedNative = (type(LS.tryNativeDodge) == "function") and LS.tryNativeDodge(char, dDir) or false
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
			nextDodgeAt = now + cc.dodgeCooldown
			nextDefense = now + 0.20
			PE.dodgingUntil   = math.max(PE.dodgingUntil or 0, now + cc.dodgeDuration + 0.05)
			PE.defendingUntil = math.max(PE.defendingUntil or 0, now + cc.dodgeDuration + 0.05)

			PE.totalDodges = PE.totalDodges + 1
			PE.pushLog("DEF_DDG", attLabel, item.source, { threat = item,
				animId = item.animId,
				hb = item.geoSource,
				dist = item.dist,
				note = isUnparryable and "Unparryable" or (overlapUnparryable and "OverlapDodge" or (isUnblockable and "Unblockable" or "Dodge")),
			})
			notifyAP("Dodge", attLabel, item.source, etaLeft, isUnparryable and "Unparryable" or (isUnblockable and "Unblockable" or nil))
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
			local isStunned = type(stunAttr) == "number" and srvNow < stunAttr
			local feinted = (not isStunned) and tryFeintCancelBeforeParry(char, cr, now) or false
			local blockArg = isStunned and "parry" or true
			local ok = pcall(cr.FireServer, cr, "Block", blockArg)
			item.localOk = ok
			if not ok then
				item.skipReason = "Block request failed"
				return false
			end
			LS.playParryAnim(char, isStunned, cc.parryWindow)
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
			PE.defendingUntil = math.max(PE.defendingUntil or 0, blockReleaseAt)
			nextParryAt = (now <= relentlessUntil or item.relentless) and now or (now + (isStunned and cc.stunnedCd or cc.parryCooldown))
			nextDefense = now + 0.12
			blockSeqToken = blockSeqToken + 1
			local myTok = blockSeqToken

			PE.totalBlocks = PE.totalBlocks + 1
			PE.pushLog("DEF_BLK", attLabel, item.source, { threat = item,
				animId = item.animId,
				hb = item.geoSource,
				dist = item.dist,
				note = item.isMulti and "MultiParry" or (isStunned and "StunParry" or (isDeathblow and "DeathblowParry" or "Parry")),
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

		-- Deduplicate same attacker + source within 0.08s; also absorb duplicate SERVER_AOE when authoritative MOBDATA/LEAP/RICOCHET arrives
		for i = #queue, 1, -1 do
			local q = queue[i]
			if q.attacker == spec.attacker then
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
			dist              = dist,
			handled           = false,
		}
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
				hitIndex     = idx,
				isMulti     = #resolved.hitETAs > 1 or idx > 1,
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
			local attLabel = getMobDisplayName(att)
			local outcome = PE.matchOutcome(att, now, res)
			local dHit, fDeg = measureActorGeometry(att, nil)
			if dHit then outcome.dist = dHit end
			if fDeg then outcome.facingDeg = fDeg end
			if tonumber(info.damage) then outcome.damage = math.floor(tonumber(info.damage) * 10 + 0.5) / 10 end
			local lastDefendedAnimId = outcome.animId ~= "-" and outcome.animId or nil

			if res == "parried" then
				PE.perfectBlocks = PE.perfectBlocks + 1
				lastParrySuccessAt = now
				nextParryAt = 0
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
				end
				if lastDefendedAnimId then PE.recordOutcome(lastDefendedAnimId, "PARRY", 0) end
				PE.pushLog("PARRY", att, info.skill or "Melee", outcome)

				if (not hasChain) and S.parry.enabled and S.parry.autoCounter and not isFriendlyOrDead(att) and cr then
					local attHandle = resolveMobHandle(att) or att
					if typeof(attHandle) == "Instance" and (attHandle:GetAttribute("Warded") == true or attHandle:GetAttribute("Burrowed") == true) then
						return
					end
					local pSec = (PE.lastPingMs or 50) / 1000
					local counterDelay = math.clamp(pSec * 0.65 + 0.06, 0.095, 0.45)
					task.delay(counterDelay, function()
						if (not isAliveEpoch()) or (not S.parry.enabled) or (not S.parry.autoCounter) then return end
						if activeClash or activePin or blockingActive then return end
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
				if info.perfect then
					PE.perfectDodges = PE.perfectDodges + 1
					PE.pushLog("PERFECT_DODGE", att, info.skill or "Dodge", outcome)
				else
					PE.pushLog("EVADE", att, info.skill or "Dodge", outcome)
				end
				if lastDefendedAnimId then PE.recordOutcome(lastDefendedAnimId, "DODGE", 0) end
			elseif res == "blocked" then
				PE.pushLog("BLOCK", att, info.skill or "Block", outcome)
			elseif res == "hit" then
				PE.totalMisses = PE.totalMisses + 1
				if lastDefendedAnimId then PE.recordOutcome(lastDefendedAnimId, "HIT", -0.04) end
				outcome.note = info.guardBreak and "GuardBreak" or nil
				PE.pushLog("HIT", att, info.skill or "Hit", outcome)
			end
			return
		end

		if not S.parry.enabled or not isLocalAlive() then return end

		if evName == "NPCFeint" or evName == "Feint" or evName == "Cancel" then
			local actor = resolveMobHandle(args[1]) or args[1]
			if S.parry.skipFeints or (evName == "Cancel" and activeWhirls[actor] and activeWhirls[actor].vines) then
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

			-- Cancel any superseded non-detached windup/combo hits from this attacker (e.g. SwordTempest/VenomTempest reprisal!)
			cancelWindupThreats(handle)
			if activeCharges[handle] and floorOneChargeActor(mobId) then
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
			-- StormCall (AoE bolts), ThornVolley (per-thorn AoE events, 31b:658), RoofClimb (RoofVine/RoofDrop/NeriusRing),
			-- BlightBrand (BrandVeins), Ensnare (EnsnareChase), HeartwoodGrowth (GrowthStart), SwordWhirl (PoisonWave),
			-- LifeforceStalks (NeriusLifeRing), FruitNepenthes Lob (AoE).
			if atk and (
				atk.kind == "storm"
				or atk.kind == "roof"
				or atk.kind == "brand"
				or atk.kind == "ensnare"
				or atk.kind == "growth"
				or atk.kind == "stalks"
				or atk.id == "ThornVolley"
				or (atk.wave ~= nil)
				or (atk.lob ~= nil)
			) then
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
				for hIdx, impT in ipairs(clip.impact) do
					local delta = math.max((tonumber(impT) or firstImp) - firstImp, 0)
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
					})
				end
			else
				enqueueThreat({
					phase = atk and atk.phase,
					attacker     = handle,
					source       = moveLabel,
					geoSource    = atk and "MOBDATA" or "TELEGRAPH_GENERIC",
					catalogMiss  = not atk,
					attackKind   = atk and atk.kind,
					geo          = geo,
					hitAt        = now + totalWindup,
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
							q.hitAt = aoeHitAt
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
								if isUnparryable then q.unparryable = true; q.forceDodge = true end
								if isPreferDodge then q.preferDodge = true end
								if isUnblock then q.unblockable = true end
							end
							return
						end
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
					hitAt         = aoeHitAt,
					forceDodge    = (not isDeathblow) and isUnparryable,
					preferDodge   = (not isDeathblow) and isPreferDodge,
					unblockable   = (not isDeathblow) and isUnblock,
					unparryable   = (not isDeathblow) and isUnparryable,
					jumpOnly      = isJumpOnly,
					deathblow     = isDeathblow,
					relentless    = isDeathblow,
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

		-- D. Player PvP Special Events (HammerThrow, HammerSplash, DragonLeap, Trait Hammer, Afterimage, SkillMotion, Action)
		if evName == "HammerThrow" or evName == "NPCHammerThrow" then
			-- Verified CombatClient L5466: (model, fromPos, toPos, flight, ripAt, catchAt, blast, sentAt)
			local actor, fromPos, toPos, flight, _, _, blast, sentAt = args[1], args[2], args[3], args[4], args[5], args[6], args[7], args[8]
			if actorAllowed(actor) and typeof(fromPos) == "Vector3" and typeof(toPos) == "Vector3" then
				local delta = toPos - fromPos
				local dist = delta.Magnitude
				local hasSrvTime = (typeof(sentAt) == "number")
				local elapsed = hasSrvTime and math.max(Workspace:GetServerTimeNow() - sentAt, 0) or 0
				local flightSec = tonumber(flight)
				local remFlight = (flightSec and flightSec > 0.05) and math.max(flightSec - elapsed, 0.05) or nil
				local spd = remFlight and (dist / remFlight) or ((evName == "NPCHammerThrow") and 170 or 120)
				if dist > 1 then
					local flyDur = remFlight or (dist / spd)
					-- Local entries have no shot ID; use a unique identity per event.
					activeProjectiles[{}] = {
						shooter = actor, weaponId = "HammerThrow", origin = fromPos,
						vel = delta.Unit * spd, gravity = 0, bornAt = now,
						expiresAt = now + flyDur + 0.45,
						unblockable = (evName == "NPCHammerThrow"),
						serverSynced = hasSrvTime,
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
							preferDodge   = (evName == "NPCHammerThrow"),
							unblockable   = (evName == "NPCHammerThrow"),
							serverSynced  = hasSrvTime,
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
			local hRng = (tonumber(h.range) or 0) > 0 and tonumber(h.range) or nil
			local hWid = (tonumber(h.width) or 0) > 0 and tonumber(h.width) or nil
			if sk.leapCfg then
				local rMin = tonumber(sk.leapCfg.radius) or 10
				local rMax = tonumber(sk.leapCfg.radiusMax) or rMin
				local c = math.clamp(tonumber(charge) or 0, 0, 1)
				return { shape = "circle", range = rMin + c * (rMax - rMin), offset = 0 }
			elseif sk.spin then
				-- Maelstrom (walkScale=3.125) closes distance rapidly during spin; add 3.5-stud movement pad
				return { shape = "circle", range = math.max(hRng or 8, (hWid or 16) * 0.5) + 3.5, offset = 0 }
			elseif h.area then
				return { shape = "circle", range = h.area, atAhead = math.max((hRng or 8) - h.area, 0), offset = 0 }
			else
				local rng = hRng or ((tonumber(sk.range) or 0) > 0 and tonumber(sk.range) or 8)
				if (sk.dashReach or 0) > 0 then
					rng = rng + math.min(sk.dashReach * 0.65, 22)
				end
				return { shape = "lane", range = rng, width = hWid or ((tonumber(sk.width) or 0) > 0 and tonumber(sk.width) or 8), offset = 0 }
			end
		end

		local function isRapidMultiChain(hitsList, autoWin)
			if type(hitsList) ~= "table" or #hitsList < 2 then return false end
			local a1 = tonumber(hitsList[1] and hitsList[1].at)
			local a2 = tonumber(hitsList[2] and hitsList[2].at)
			return (a1 ~= nil and a2 ~= nil and (a2 - a1) > 0 and (a2 - a1) <= (autoWin or 0.45))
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
			local windup = evName == "Countered" and 0 or part.windup
			for index, hit in ipairs(part.hits) do
				if hit.bolt then
					-- Await StormBolt for the aim point; the caster is not the impact center.
					PE.pushLog("SKIP", actor, id, { stage = "deferred", hitIndex = index, note = "Await StormBolt" })
				else
					enqueueThreat({
						attacker = actor, source = id .. ":" .. evName .. (evName == "SkillChain" and tostring(step) or ""),
						geoSource = "PVP_FOLLOWUP", geo = buildSkillGeo(part, hit, 0),
						hitAt = now + windup + hit.at, hitIndex = index, isMulti = index > 1,
						unblockable = part.unblockable == true, deathblow = part.deathblow ~= nil,
					})
				end
			end
			return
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
				local ccConsts = getCombatConsts()
				local rapidChain = isRapidMultiChain(hitsToUse, ccConsts.autoParry)
				for idx, h in ipairs(hitsToUse) do
					if h.bolt then
						PE.pushLog("SKIP", rawActor, sk.id, { stage = "deferred", hitIndex = idx, note = "Await StormBolt" })
					else
						enqueueThreat({
							attacker     = rawActor,
							source       = sk.name,
							geoSource    = "PVP_SKILLMOTION",
							geo          = buildSkillGeo(sk, h, charge),
							hitAt        = now + (tonumber(h.at) or 0.08),
							forceDodge   = sk.unblockable,
							unblockable  = sk.unblockable,
							hitIndex     = idx,
							isMulti      = idx > 1,
							chainMulti   = rapidChain and idx > 1,
							autoParryWin = rapidChain and ccConsts.autoParry or nil,
						})
					end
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
					local ccConsts = getCombatConsts()
					local rapidChain = isRapidMultiChain(sk.hits, ccConsts.autoParry)
					for idx, h in ipairs(sk.hits) do
						if h.bolt then
							PE.pushLog("SKIP", rawActor, sk.id, { stage = "deferred", hitIndex = idx, note = "Await StormBolt" })
						else
							enqueueThreat({
								attacker     = rawActor,
								source       = sk.name,
								geoSource    = "SKILL_WINDUP",
								geo          = buildSkillGeo(sk, h, 0),
								hitAt        = now + sk.windup + (h.at or 0.1),
								forceDodge   = sk.unblockable,
								unblockable  = sk.unblockable,
								hitIndex     = idx,
								isMulti      = idx > 1,
								chainMulti   = rapidChain and idx > 1,
								autoParryWin = rapidChain and ccConsts.autoParry or nil,
							})
						end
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
					local stepPad = math.max(0, tonumber(mv.step) or 0)
					for idx, h in ipairs(mv.hits or { { at = 0.05, range = 8.5, width = 8.5 } }) do
						local hRng = (tonumber(h.range) or 0) > 0 and tonumber(h.range) or 8.5
						local hWid = (tonumber(h.width) or 0) > 0 and tonumber(h.width) or 8.5
						enqueueThreat({
							attacker  = rawActor,
							source    = tostring(weaponType) .. ":C" .. tostring(moveKey),
							geoSource = "PVP_COMBO",
							geo       = { shape = "lane", range = hRng + stepPad, width = hWid, offset = 0 },
							hitAt     = now + wu + (tonumber(h.at) or 0.05),
							hitIndex  = idx,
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
					local stepPad = math.max(0, tonumber(mv.step) or 0)
					local isCharged = (type(cc.isCharged) == "function" and cc.isCharged(moveKey)) or moveKey == "Charged" or moveKey == "ChargedAlt"
					local isLeapMove = type(mv.leap) == "table"
					for idx, h in ipairs(mv.hits or { { at = 0.10, range = 9.5, width = 10 } }) do
						local rawRng = tonumber(h.range) or 0
						local rawWid = tonumber(h.width) or 0
						local geo
						if isLeapMove and rawRng <= 0 and rawWid <= 0 then
							-- Leap moves (e.g. Dragonslayer.Charged with range=0,width=0): use leap radius circle instead of broken 0x0 lane
							geo = { shape = "circle", range = tonumber(mv.leap.radius) or 16, offset = 0 }
						else
							local hRng = rawRng > 0 and rawRng or 9.5
							local hWid = rawWid > 0 and rawWid or 10
							geo = h.area
								and { shape = "circle", range = h.area, atAhead = math.max(hRng - h.area, 0), offset = 0 }
								or  { shape = "lane", range = hRng + stepPad, width = hWid, offset = 0 }
						end
						enqueueThreat({
							attacker    = rawActor,
							source      = tostring(weaponType) .. ":" .. tostring(moveKey),
							geoSource   = isCharged and "PVP_CHARGED" or "PVP_MOVE",
							geo         = geo,
							hitAt       = now + wu + (tonumber(h.at) or 0.10),
							deathblow   = mv.deathblow ~= nil,
							unblockable = mv.unblockable == true,
							hitIndex    = idx,
							isMulti     = idx > 1,
						})
					end
				end
			end
			return
		end
	end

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
					id        = shotId,
					shooter   = shooter,
					weaponId  = tostring(weaponId or "Projectile"),
					origin    = origin,
					vel       = dir * spd,
					gravity   = tonumber(gravity) or 0,
					bornAt    = born,
					serverSynced = synced,
					expiresAt = born + ((rd and rd.LIFE) or ((tonumber(range) or 220) / math.max(spd, 20))),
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
			releaseBlock()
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
				activeCharges[handle] = nil
			elseif now >= ch.startsAt - math.max(0.30, parryOpenWindow + 0.12) and not ch.hitFired then
				local chargeLookahead = math.max(getChargeLookahead(parryOpenWindow), 1.40)
				local effTtc, _, chargeVel, effRad = computeSweptChargeContact(handle, ch, hrp.Position, hrp.AssemblyLinearVelocity, chargeLookahead, now)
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
					-- enqueueThreat does not copy the live trace. Keep it only for Floor 1.
					if queued and floorOneChargeActor(handle:GetAttribute("MobId")) then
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
				enqueueThreat({
					attacker     = handle,
					source       = wh.source,
					geoSource    = "BOSS_WHIRL_TICK",
					geo          = { shape = "circle", range = wh.radius, offset = 0, ignoreY = true },
					hitAt        = tickAt,
					serverSynced = wh.serverSynced,
					relentless   = true,
					isMulti      = true,
					autoParryWin = wh.autoParryWin,
					anyFacing    = wh.anyFacing == true,
				})
			end
		end

		-- Active ranged projectiles & hammer throws via analytical TTC (re-evaluated with live gravity until within trigger horizon!)
		local projCommitWin = math.max(parryOpenWindow, dodgeOpenWindow) + 0.18
		for id, proj in pairs(activeProjectiles) do
			if now >= proj.expiresAt then
				activeProjectiles[id] = nil
			else
				local elapsed = math.max(0, now - proj.bornAt)
				local pNow = proj.origin + proj.vel * elapsed + Vector3.new(0, -0.5 * proj.gravity * elapsed * elapsed, 0)
				local vNow = proj.vel + Vector3.new(0, -proj.gravity * elapsed, 0)
				local ttc = computeProjectileTTC(pNow, vNow, 2.0, hrp.Position, hrp.AssemblyLinearVelocity, 2.6, 1.8)
				if ttc and ttc <= projCommitWin and now + ttc <= proj.expiresAt then
					enqueueThreat({
						attacker      = proj.shooter,
						source        = proj.weaponId,
						shotId        = proj.id,
						projectile    = proj,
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

		-- Prune expired queue entries
		for i = #queue, 1, -1 do
			local old = queue[i]
			if old.sweep and not old.handled then
				local hit = now <= old.sweep.finish and sweepDeadline(old.sweep, hrp.Position, now)
				old.sweep.onPath = not not hit
				old.hitAt = hit or old.sweep.finish
			end
			if old.handled or old.hitAt < (now - 0.12) then
				if not old.handled then
					PE.pushLog("SKIP", old.attacker, old.source, { threat = old, hb = old.geoSource, stage = "expired", note = old.skipReason or "Expired before evaluation" })
				end
				table.remove(queue, i)
			end
		end

		-- Refresh dynamic ring, wave & swept-charge arrival times BEFORE table.sort so queue priority is never stale!
		for i = #queue, 1, -1 do
			local item = queue[i]
			if item.ringSpeed and item.ringStartAt and item.fixedOriginCF then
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
				local t = math.max(0, now - proj.bornAt)
				local pos = proj.origin + proj.vel * t + Vector3.new(0, -0.5 * proj.gravity * t * t, 0)
				local vel = proj.vel + Vector3.new(0, -proj.gravity * t, 0)
				local remaining = computeProjectileTTC(pos, vel, 2.0, hrp.Position, hrp.AssemblyLinearVelocity, 2.6, proj.expiresAt - now)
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

-- ============================================================================
-- FLUFFY (LINK START) — 05 TARGET PROGRESSION (AIM TAB REMOVED IN QOL UPDATE)
-- ============================================================================
do
	ClientCtx.LockState = nil
	if ClientCtx.S and ClientCtx.S.aim then
		ClientCtx.S.aim.enabled = false
	end
end

-- ============================================================================
-- FLUFFY (LINK START) — 06 AUTO QUEST RUNNER & SMART DIALOGUE AUTOMATION
-- ============================================================================
do (function()
	local Players           = game:GetService("Players")
	local RunService        = game:GetService("RunService")
	local Workspace         = game:GetService("Workspace")
	local CollectionService = game:GetService("CollectionService")
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local HttpService       = game:GetService("HttpService")
	local LocalPlayer       = Players.LocalPlayer

	local S, LS             = ClientCtx.S, ClientCtx.LS
	local isAliveEpoch      = ClientCtx.isAliveEpoch
	local regConn           = ClientCtx.regConn
	local spawnLoop         = ClientCtx.spawnLoop
	local getChar           = ClientCtx.getChar
	local getHRP            = ClientCtx.getHRP
	local isLocalAlive      = ClientCtx.isLocalAlive
	local getAllMobs        = ClientCtx.getAllMobs
	local getMobId          = ClientCtx.getMobId
	local getMobCF          = ClientCtx.getMobCF
	local isMobAlive        = ClientCtx.isMobAlive
	local isBossModel       = ClientCtx.isBossModel
	local getMobDisplayName = ClientCtx.getMobDisplayName
	local getSpawnZoneForMob= ClientCtx.getSpawnZoneForMob
	local moveToCFrame      = ClientCtx.moveToCFrame
	local isMoveActive      = ClientCtx.isMoveActive
	local notify            = ClientCtx.notify

	ClientCtx.QuestRunner = {
		status         = "Idle",
		currentQuest   = "None",
		currentStep    = "",
		activeCount    = 0,
		readyCount     = 0,
		pinnedId       = "",
		desiredQuestId = nil,
		desiredAction  = nil,
		lastTalkAt     = 0,
		lastDialogueAt = 0,
		lastLoopT      = os.clock(),
	}
	local QR = ClientCtx.QuestRunner

	local AUTOMATABLE_KINDS = {
		kill    = true,
		talk    = true,
		deliver = true,
		reach   = true,
		gather  = true,
		train   = true,
	}

	local function isGuardPaused()
		local c = ClientCtx.Combat
		return c ~= nil and (c.playerGuardPaused == true or c.staffGuardPaused == true)
	end

	local function getCurrentFloor()
		if type(ClientCtx.getCurrentFloor) == "function" then
			return ClientCtx.getCurrentFloor()
		end
		return tonumber(LocalPlayer:GetAttribute("Floor")) or 1
	end

	local function getPlayerLevel()
		return tonumber(LocalPlayer:GetAttribute("Level")) or 1
	end

	local function isFullBossInfo(info)
		return type(info) == "table" and info.boss ~= nil and info.boss ~= false
	end

	local function isMiniBossInfo(info)
		return type(info) == "table" and info.miniboss == true
	end

	local function isAnyBossInfo(info)
		return isFullBossInfo(info) or isMiniBossInfo(info)
	end

	local function parseZoneLevelRange(levelsAttr, fallbackLvl)
		if type(ClientCtx.parseZoneLevelRange) == "function" then
			return ClientCtx.parseZoneLevelRange(levelsAttr, fallbackLvl)
		end
		local fb = tonumber(fallbackLvl) or 1
		if type(levelsAttr) == "number" then return levelsAttr, levelsAttr end
		if type(levelsAttr) == "string" then
			local a, b = levelsAttr:match("(%d+)%s*%-%s*(%d+)")
			if a and b then return math.min(tonumber(a), tonumber(b)), math.max(tonumber(a), tonumber(b)) end
			local s = levelsAttr:match("(%d+)")
			if s then local n = tonumber(s); return n, n end
		end
		return fb, fb
	end

	local function getLiveMobLevel(h, info)
		if h then
			local attrLvl = tonumber(h:GetAttribute("Level"))
			if attrLvl and attrLvl > 0 then return attrLvl end
		end
		return (type(info) == "table" and tonumber(info.level)) or 1
	end

	-- ReplicatedStorage.QuestPlaces resolver (mirrors official QuestWaypoint keyOf/spotsFor so unstreamed & area-scoped quests resolve reliably on F1/F2/F3!)
	local _qpSpotCache = {}
	local _qpWatched = nil
	local function ensureQuestPlacesWatch()
		local qp = ReplicatedStorage:FindFirstChild("QuestPlaces")
		if qp and qp ~= _qpWatched then
			_qpWatched = qp
			table.clear(_qpSpotCache)
			regConn(qp.AttributeChanged:Connect(function(attr)
				_qpSpotCache[attr] = nil
			end))
		end
		return qp
	end

	local function getQuestPlaceSpots(attrKey)
		if type(attrKey) ~= "string" or attrKey == "" then return nil end
		local cached = _qpSpotCache[attrKey]
		if cached ~= nil then
			return cached ~= false and cached or nil
		end
		local qp = ensureQuestPlacesWatch()
		local raw = qp and qp:GetAttribute(attrKey)
		if type(raw) ~= "string" or raw == "" or raw == "[]" then
			_qpSpotCache[attrKey] = false
			return nil
		end
		local ok, decoded = pcall(HttpService.JSONDecode, HttpService, raw)
		if ok and type(decoded) == "table" and #decoded > 0 then
			_qpSpotCache[attrKey] = decoded
			return decoded
		end
		_qpSpotCache[attrKey] = false
		return nil
	end

	local function getQuestPlaceKey(obj)
		if type(obj) ~= "table" then return nil end
		local kind = obj.kind
		if kind == "reach" or (kind == "gather" and type(obj.area) == "string" and obj.area ~= "") then
			local text = obj.area or obj.marker
			if not text and typeof(obj.at) == "Vector3" then
				text = string.format("%d_%d_%d", math.round(obj.at.X), math.round(obj.at.Y), math.round(obj.at.Z))
			end
			if type(text) == "string" and text ~= "" then
				return "reach_" .. string.gsub(text, "[^%w]", "_")
			end
		elseif kind == "kill" and type(obj.mob) == "string" and obj.mob ~= "" then
			if type(obj.area) == "string" and obj.area ~= "" then
				return "kill_" .. obj.mob .. "_in_" .. string.gsub(obj.area, "[^%w]", "_")
			end
			return "kill_" .. obj.mob
		elseif (kind == "collect" or kind == "gather") and type(obj.item) == "string" and obj.item ~= "" then
			return "collect_" .. obj.item
		elseif kind == "train" and type(obj.move) == "string" and obj.move ~= "" then
			return "train_" .. obj.move
		elseif kind == "craft" then
			local item = obj.item or (type(obj.items) == "table" and obj.items[1])
			if type(item) == "string" and item ~= "" then
				return "craft_" .. item
			end
		end
		return nil
	end

	local function findNearestQuestPlace(attrKey, refPos)
		local spots = getQuestPlaceSpots(attrKey)
		if not spots then return nil, 0 end
		local origin = refPos
		if not origin then
			local hrp = getHRP()
			origin = hrp and hrp.Position or Vector3.zero
		end
		local bestPos, bestRad, bestD = nil, 0, math.huge
		for _, sp in ipairs(spots) do
			if type(sp) == "table" and tonumber(sp[1]) and tonumber(sp[2]) and tonumber(sp[3]) then
				local sx, sy, sz = tonumber(sp[1]), tonumber(sp[2]), tonumber(sp[3])
				local rad = tonumber(sp[4]) or 0
				local d = Vector2.new(sx - origin.X, sz - origin.Z).Magnitude - rad
				if d < bestD then
					bestD = d
					bestPos = Vector3.new(sx, sy, sz)
					bestRad = rad
				end
			end
		end
		return bestPos, bestRad
	end

	local function isPosWithinArea(pos, areaCenter, areaRadius)
		if not (pos and areaCenter and areaRadius) then return true end
		return Vector2.new(pos.X - areaCenter.X, pos.Z - areaCenter.Z).Magnitude <= areaRadius
	end

	local function getObjectiveAreaConstraint(obj, refPos)
		if type(obj) ~= "table" or type(obj.area) ~= "string" or obj.area == "" then
			return nil, nil, 0
		end
		local key = getQuestPlaceKey(obj)
		local pos, rad = findNearestQuestPlace(key, refPos)
		if pos then
			return pos, math.max((rad or 0) + 35, 65), rad or 0
		end
		return nil, nil, 0
	end

	local MAZE_MOB_FLOOR = {
		TaurusIronguard  = 2,
		TaurusRinghurler = 2,
	}

	local _questFloorMemo = setmetatable({}, { __mode = "k" })
	local _questMainMemo  = setmetatable({}, { __mode = "k" })

	local function getQuestFloor(qs, qId, def)
		if type(qs) == "table" and qId ~= nil then
			local bucket = _questFloorMemo[qs]
			if bucket then
				local cached = bucket[qId]
				if cached ~= nil then return cached end
			else
				bucket = {}
				_questFloorMemo[qs] = bucket
			end
			local fl = nil
			if type(qs.floorOf) == "function" then
				local ok, res = pcall(qs.floorOf, qId)
				if ok and type(res) == "number" then fl = res end
			end
			if fl == nil then
				fl = (def and tonumber(def.floor)) or 1
			end
			bucket[qId] = fl
			return fl
		end
		return (def and tonumber(def.floor)) or 1
	end

	local function isQuestMain(qs, qId, def)
		if type(qs) == "table" and qId ~= nil then
			local bucket = _questMainMemo[qs]
			if bucket then
				local cached = bucket[qId]
				if cached ~= nil then return cached end
			else
				bucket = {}
				_questMainMemo[qs] = bucket
			end
			local res = (type(qs.isMain) == "function" and qs.isMain(qId) == true) or (type(def) == "table" and def.main == true)
			bucket[qId] = res
			return res
		end
		return type(def) == "table" and def.main == true
	end

	local function parseVec3(v)
		if typeof(v) == "Vector3" then return v end
		if type(v) == "table" and tonumber(v[1]) and tonumber(v[2]) and tonumber(v[3]) then
			return Vector3.new(tonumber(v[1]), tonumber(v[2]), tonumber(v[3]))
		end
		if type(v) == "string" then
			local x, y, z = v:match("([%-%.%d]+)%s*,%s*([%-%.%d]+)%s*,%s*([%-%.%d]+)")
			if x and y and z then
				return Vector3.new(tonumber(x), tonumber(y), tonumber(z))
			end
		end
		return nil
	end

	local _npcAttrIdx = {}
	local _npcAttrIdxAt = 0
	local _npcStaticCache = {}
	local _npcStaticFloor = nil

	local function refreshVillagerIndex(now)
		_npcAttrIdxAt = now
		table.clear(_npcAttrIdx)
		local cv = Workspace:FindFirstChild("ClientVillagers")
		if cv then
			for _, c in ipairs(cv:GetChildren()) do
				_npcAttrIdx[c.Name] = c
				local id = c:GetAttribute("NPCId")
				if type(id) == "string" and id ~= "" then
					_npcAttrIdx[id] = c
				end
			end
		end
		local fg = Workspace:FindFirstChild("Fighters")
		if fg then
			for _, c in ipairs(fg:GetChildren()) do
				if not _npcAttrIdx[c.Name] then
					_npcAttrIdx[c.Name] = c
				end
			end
		end
		for _, inst in ipairs(CollectionService:GetTagged("NPC")) do
			if not _npcAttrIdx[inst.Name] then
				_npcAttrIdx[inst.Name] = inst
			end
			local id = inst:GetAttribute("NPCId")
			if type(id) == "string" and id ~= "" and not _npcAttrIdx[id] then
				_npcAttrIdx[id] = inst
			end
		end
	end

	local function findVillagerNPC(npcId)
		if type(npcId) ~= "string" or npcId == "" then return nil end
		-- Fast O(1) direct child lookup catches freshly streamed-in NPCs immediately
		local cv = Workspace:FindFirstChild("ClientVillagers")
		if cv then
			local m = cv:FindFirstChild(npcId)
			if m then return m end
		end
		local fg = Workspace:FindFirstChild("Fighters")
		if fg then
			local m = fg:FindFirstChild(npcId)
			if m then return m end
		end
		local now = os.clock()
		if (now - _npcAttrIdxAt) >= 1.5 then
			refreshVillagerIndex(now)
		end
		local cached = _npcAttrIdx[npcId]
		if cached and cached.Parent then
			return cached
		end
		return nil
	end

	local function resolveTownAnchorPos(town)
		if type(town) ~= "table" then return Vector3.zero end
		local anc = town.anchor
		if typeof(anc) == "Vector3" then return anc end
		if type(anc) == "table" and #anc > 0 then
			local cur = Workspace
			for _, seg in ipairs(anc) do
				cur = cur and cur:FindFirstChild(tostring(seg))
			end
			if cur and cur:IsA("PVInstance") then
				return cur:GetPivot().Position
			elseif cur and cur:IsA("BasePart") then
				return cur.Position
			end
		end
		return Vector3.zero
	end

	local function toVillagerWorldPos(town, localPos)
		if not localPos then return nil end
		local anchorPos = resolveTownAnchorPos(town)
		local vp = LS.shared("VillagerPath")
		if vp and type(vp.world) == "function" then
			local ok, w = pcall(vp.world, anchorPos, localPos)
			if ok and typeof(w) == "Vector3" then return w end
		end
		return anchorPos + Vector3.new(localPos.X, localPos.Y, -localPos.Z)
	end

	local function resolveSpotPos(town, spotName)
		if type(town) ~= "table" or type(spotName) ~= "string" then return nil end
		local spots = town.spots
		local nodes = town.nodes
		if type(spots) == "table" and type(spots[spotName]) == "table" then
			local sp = spots[spotName]
			if type(sp.places) == "table" and sp.places[1] then
				local p = parseVec3(sp.places[1])
				if p then return toVillagerWorldPos(town, p) end
			end
			if type(sp.node) == "string" and type(nodes) == "table" then
				local p = parseVec3(nodes[sp.node])
				if p then return toVillagerWorldPos(town, p) end
			end
		end
		if type(nodes) == "table" and nodes[spotName] then
			local p = parseVec3(nodes[spotName])
			if p then return toVillagerWorldPos(town, p) end
		end
		return nil
	end

	local function getNPCCFrame(npcId)
		local m = findVillagerNPC(npcId)
		if m and m:IsA("PVInstance") then
			return m:GetPivot()
		end
		-- Live server position cache (matches QuestWaypoint: VillagerState.positions + ReplicatedStorage.QuestPlaces)
		local vs = LS.ps("VillagerState")
		if type(vs) == "table" and type(vs.positions) == "table" and typeof(vs.positions[npcId]) == "Vector3" then
			return CFrame.new(vs.positions[npcId])
		end
		local qp = ReplicatedStorage:FindFirstChild("QuestPlaces")
		if qp then
			local qpPos = qp:GetAttribute("npc_" .. tostring(npcId))
			if typeof(qpPos) == "Vector3" then
				return CFrame.new(qpPos)
			end
		end
		-- Fallback: resolve static spot/node position from Shared.VillagerData (cached per floor)
		local fl = getCurrentFloor()
		if _npcStaticFloor ~= fl then
			_npcStaticFloor = fl
			table.clear(_npcStaticCache)
		end
		local cachedStatic = _npcStaticCache[npcId]
		if cachedStatic ~= nil then
			return cachedStatic ~= false and cachedStatic or nil
		end
		local vd = LS.shared("VillagerData")
		if type(vd) == "table" then
			for _, town in pairs(vd) do
				if type(town) == "table" and type(town.villagers) == "table" then
					for _, v in ipairs(town.villagers) do
						if type(v) == "table" and v.id == npcId then
							-- 1) Prefer active daytime schedule spots (e.g. FarmerHob, AgathasMother)
							if type(v.day) == "table" then
								for _, seg in ipairs(v.day) do
									if type(seg) == "table" then
										if type(seg.spot) == "string" then
											local p = resolveSpotPos(town, seg.spot)
											if p then
												local cf = CFrame.new(p)
												_npcStaticCache[npcId] = cf
												return cf
											end
										end
										if type(seg.spots) == "table" then
											for _, spName in ipairs(seg.spots) do
												local p = resolveSpotPos(town, spName)
												if p then
													local cf = CFrame.new(p)
													_npcStaticCache[npcId] = cf
													return cf
												end
											end
										end
									end
								end
							end
							-- 2) Fallback to v.home
							if type(v.home) == "string" then
								local p = resolveSpotPos(town, v.home)
								if p then
									local cf = CFrame.new(p)
									_npcStaticCache[npcId] = cf
									return cf
								end
							end
						end
					end
				end
			end
		end
		_npcStaticCache[npcId] = false
		return nil
	end

	local function isClosingChoice(r)
		if type(r) ~= "table" then return true end
		if r.next == "End" and not r.action then return true end
		local txt = type(r.text) == "string" and r.text:lower() or ""
		if txt:find("goodbye", 1, true) or txt:find("not right now", 1, true) or txt:find("not yet", 1, true) or txt:find("never mind", 1, true) then
			return true
		end
		return false
	end

	local function pickDialogueChoice(npc, node, opts, questList)
		local qList = type(questList) == "table" and questList or {}
		local qCount = #qList
		local wantQ = QR.desiredQuestId

		-- 0) Multi-quest NPC hub (arg5 questList sits at choice indices 1..#qList before node.responses!)
		if qCount > 0 then
			-- 0A) Exact desired quest (ready or available)
			if wantQ then
				for i, entry in ipairs(qList) do
					if type(entry) == "table" and entry.id == wantQ and entry.state ~= "locked" then
						return i
					end
				end
				return nil
			end
			-- 0B) Any ready quest to turn in
			if S.quest.autoTurnIn or S.quest.enabled or S.level.enabled then
				for i, entry in ipairs(qList) do
					if type(entry) == "table" and entry.state == "ready" then
						return i
					end
				end
			end
			-- 0C) Any available quest when not restricted by Auto Leveling desiredQuestId
			if not S.level.enabled and (S.quest.autoAccept or S.quest.enabled) then
				for i, entry in ipairs(qList) do
					if type(entry) == "table" and entry.state == "available" then
						return i
					end
				end
			end
		end

		local responses = nil
		local nd = LS.shared("NPCData")
		if type(nd) == "table" and type(nd[npc]) == "table" and type(nd[npc].nodes) == "table" then
			local nDef = nd[npc].nodes[node]
			if type(nDef) == "table" and type(nDef.responses) == "table" then
				responses = nDef.responses
			end
		end
		if type(opts) == "table" and #opts > 0 then
			if type(opts[1]) == "table" and (opts[1].action ~= nil or opts[1].next ~= nil) then
				responses = opts
			elseif not responses then
				responses = opts
			end
		end
		if type(responses) ~= "table" or #responses == 0 then
			return nil
		end

		-- Priority 0: Explicit dialogue action requested by Auto Repair / Auto Buy (OpenSmith / OpenShop)
		local wantAct = QR.desiredAction
		if type(wantAct) == "string" and wantAct ~= "" then
			for i, r in ipairs(responses) do
				if type(r) == "table" and r.action == wantAct then
					return qCount + i
				end
			end
			return nil
		end

		-- Priority 1: CompleteQuest (offset by qCount; when desiredQuestId is set, NEVER turn in an unrelated quest!)
		if S.quest.autoTurnIn or S.quest.enabled or S.level.enabled then
			for i, r in ipairs(responses) do
				if type(r) == "table" and r.action == "CompleteQuest" then
					if (not wantQ) or r.quest == wantQ then return qCount + i end
				end
			end
		end
		-- Priority 2: StartQuest (when desiredQuestId is set or Auto Leveling is on, ONLY accept that exact quest!)
		if S.quest.autoAccept or S.quest.enabled or S.level.enabled then
			for i, r in ipairs(responses) do
				if type(r) == "table" and r.action == "StartQuest" then
					if wantQ and r.quest == wantQ then return qCount + i end
				end
			end
			if not S.level.enabled and not wantQ and S.quest.autoAccept then
				for i, r in ipairs(responses) do
					if type(r) == "table" and r.action == "StartQuest" then return qCount + i end
				end
			end
		end
		-- Priority 3: Advance dialogue / Talk / Deliver / PickUp ONLY (strict allowlist: NEVER click StartQuest, CompleteQuest, JoinFaction, AcceptContract, or shop/smith/bank/boat UI actions!)
		local SAFE_ADVANCE_ACTIONS = { Talk = true, Deliver = true, PickUp = true }
		for i, r in ipairs(responses) do
			if type(r) == "table" then
				local act = r.action
				if act == nil then
					if not isClosingChoice(r) then
						return qCount + i
					end
				elseif SAFE_ADVANCE_ACTIONS[act] then
					return qCount + i
				end
			end
		end
		return nil
	end

	-- Listen to QuestEvent("Dialogue", npc, node, vars, questList) to smart-advance quests & multi-quest NPC hubs
	task.spawn(function()
		local rem = LS.getRemotes()
		local qe = rem and rem.QuestEvent
		local qr = rem and rem.QuestRequest
		if not qe or not qr then return end

		regConn(qe.OnClientEvent:Connect(function(evName, npc, node, opts, questList)
			if not isAliveEpoch() then return end
			if evName ~= "Dialogue" or type(npc) ~= "string" or type(node) ~= "string" then return end
			if node == "End" then return end
			local now = os.clock()
			local scriptInitiated = (QR.desiredAction ~= nil) or ((S.quest.enabled or S.level.enabled) and (now - (QR.lastTalkAt or 0)) <= 4.5)
			if not (scriptInitiated or S.quest.autoDialogue) then
				-- Manual NPC interaction by the user: never hijack or close their dialogue!
				return
			end
			QR.lastDialogueAt = now
			task.delay(0.18, function()
				if not isAliveEpoch() then return end
				if not (S.quest.enabled or S.level.enabled or S.quest.autoDialogue or QR.desiredAction) then return end
				local idx = pickDialogueChoice(npc, node, opts, questList)
				if idx then
					pcall(qr.FireServer, qr, "Choose", npc, node, idx)
				elseif scriptInitiated then
					pcall(qr.FireServer, qr, "Close")
				end
			end)
		end))
	end)

	function ClientCtx.talkToNPC(npcId, abortFn)
		local cf = getNPCCFrame(npcId)
		local rem = LS.getRemotes()
		local qr = rem and rem.QuestRequest
		if not qr or not cf then return false end
		local hrp = getHRP()
		if hrp and (cf.Position - hrp.Position).Magnitude > 10 then
			moveToCFrame(cf, nil, function()
				if (not isAliveEpoch()) or isGuardPaused() or (type(abortFn) == "function" and abortFn()) then
					return true
				end
				-- Once the live NPC streams into ClientVillagers and is close, break early to lock onto live model
				local liveM = findVillagerNPC(npcId)
				local curH = getHRP()
				if liveM and liveM:IsA("PVInstance") and curH and (liveM:GetPivot().Position - curH.Position).Magnitude <= 12 then
					return true
				end
				return false
			end)
		end
		-- Re-check live NPC model after arriving near village/spot (NPC may have wandered within the village)
		local liveM = findVillagerNPC(npcId)
		if liveM and liveM:IsA("PVInstance") then
			cf = liveM:GetPivot()
			hrp = getHRP()
			if hrp and (cf.Position - hrp.Position).Magnitude > 10 then
				moveToCFrame(cf, nil, function()
					return (not isAliveEpoch()) or isGuardPaused() or (type(abortFn) == "function" and abortFn())
				end)
			end
		end
		hrp = getHRP()
		if cf and hrp and (cf.Position - hrp.Position).Magnitude <= 18 then
			QR.lastTalkAt = os.clock()
			pcall(qr.FireServer, qr, "Talk", npcId)
			return true
		end
		return false
	end

	local function getIncompleteObjective(qState, def)
		if type(def) ~= "table" or type(def.objectives) ~= "table" then return nil, 0 end
		local counts = (type(qState) == "table" and type(qState.counts) == "table") and qState.counts or {}
		for i, obj in ipairs(def.objectives) do
			if type(obj) == "table" then
				local need = tonumber(obj.count) or 1
				local cur = tonumber(counts[i]) or 0
				if cur < need then
					return obj, i
				end
			end
		end
		return nil, 0
	end

	local function isQuestAutomatable(def)
		if type(def) ~= "table" or type(def.objectives) ~= "table" or #def.objectives == 0 then
			return false
		end
		for _, obj in ipairs(def.objectives) do
			if type(obj) ~= "table" or not AUTOMATABLE_KINDS[obj.kind] then
				return false
			end
		end
		return true
	end

	function ClientCtx.getQuestDropdownNames()
		local names = { "Auto (Best Available)" }
		local qd = LS.shared("QuestData")
		local qs = LS.ps("QuestState")
		local curFloor = getCurrentFloor()
		local list = {}
		if type(qd) == "table" then
			for qId, def in pairs(qd) do
				if type(def) == "table" and type(def.name) == "string" and isQuestAutomatable(def) then
					if getQuestFloor(qs, qId, def) == curFloor then
						table.insert(list, def.name)
					end
				end
			end
		end
		table.sort(list)
		for _, n in ipairs(list) do
			table.insert(names, n)
		end
		return names
	end

	local function findMobById(mobId, includeLurking, areaCenter, areaRadius)
		local hrp = getHRP()
		if not hrp or type(mobId) ~= "string" then return nil end
		local mobs = getAllMobs(nil, includeLurking)
		local best, bestScore = nil, math.huge
		for _, h in ipairs(mobs) do
			if getMobId(h) == mobId then
				local cf = getMobCF(h)
				if cf and isPosWithinArea(cf.Position, areaCenter, areaRadius) then
					local d = (cf.Position - hrp.Position).Magnitude
					local isLurk = (h:GetAttribute("Lurking") == true or h:GetAttribute("Burrowed") == true)
					local score = d + (isLurk and 60 or 0)
					if score < bestScore then
						best = h
						bestScore = score
					end
				end
			end
		end
		return best
	end

	local function findGatherNodeForItem(itemId)
		local hrp = getHRP()
		if not hrp then return nil end
		local lsd = LS.shared("LifeSkillData")
		local itemLow = type(itemId) == "string" and itemId:lower() or ""
		local best, bestScore, bestReach = nil, -math.huge, 7
		for _, node in ipairs(CollectionService:GetTagged("GatherNode")) do
			if node:IsA("PVInstance") and node.Parent and node:GetAttribute("Depleted") ~= true then
				local nodeId = node:GetAttribute("Node")
				local info = (type(nodeId) == "string" and lsd and type(lsd.node) == "function") and select(2, pcall(lsd.node, nodeId)) or nil
				local weight = 0
				if type(info) == "table" then
					local skill = tostring(info.skill or "")
					local reqProf = tonumber(info.proficiency) or 0
					local myProf = (skill ~= "") and (tonumber(LocalPlayer:GetAttribute(skill .. "Skill")) or 0) or 0
					if myProf >= reqProf then
						if info.item == itemId or info.drop == itemId or info.id == itemId then
							weight = 100
						elseif type(info.yields) == "table" then
							for _, yl in ipairs(info.yields) do
								if type(yl) == "table" and yl.item == itemId then
									local yProf = tonumber(yl.proficiency) or 0
									if myProf >= yProf then
										weight = math.max(weight, tonumber(yl.weight) or 50)
									end
								end
							end
						elseif type(info.drops) == "table" then
							for _, dr in ipairs(info.drops) do
								if dr == itemId or (type(dr) == "table" and dr.item == itemId) then
									weight = math.max(weight, 50)
								end
							end
						end
					end
				end
				if weight <= 0 and itemLow ~= "" and node.Name:lower():find(itemLow, 1, true) then
					weight = 10
				end
				if weight > 0 then
					local d = (node:GetPivot().Position - hrp.Position).Magnitude
					local sc = (weight * 10) - d
					if sc > bestScore then
						best = node
						bestScore = sc
						bestReach = tonumber(node:GetAttribute("Reach")) or (type(info) == "table" and tonumber(info.reach)) or 7
					end
				end
			end
		end
		return best, bestReach
	end

	local function findTrainingDummy()
		local hrp = getHRP()
		if not hrp then return nil end
		for _, h in ipairs(getAllMobs(nil)) do
			local id = (getMobId(h) or ""):lower()
			if id:find("dummy", 1, true) or h.Name:lower():find("dummy", 1, true) then
				return h
			end
		end
		return nil
	end

	-- Read-only tracker. Quest interactions belong to an explicitly active task.
	spawnLoop("QuestTrackerSync", function()
		local qs = LS.ps("QuestState")
		local active, ready = 0, 0
		if qs and type(qs.quests) == "table" then
			for qId, q in pairs(qs.quests) do
				if type(q) == "table" then
					if q.state == "active" then
						active = active + 1
					elseif q.state == "ready" then
						ready = ready + 1
					end
				end
			end
		end
		QR.activeCount = active
		QR.readyCount = ready
		QR.pinnedId = tostring(LocalPlayer:GetAttribute("PinnedQuest") or "")
		if not S.quest.enabled then
			QR.currentQuest = "None"
			QR.currentStep = ""
			QR.status = ready > 0 and "Turn-In Ready" or (active > 0 and "Tracking" or "Idle")
		end
		task.wait(0.8)
	end)

	-- Full Auto Quest Runner loop
	spawnLoop("AutoQuestRunner", function()
		local now = os.clock()
		local dt = math.clamp(now - QR.lastLoopT, 0.01, 0.25)
		QR.lastLoopT = now

		if not S.quest.enabled or isGuardPaused() or not isLocalAlive() then
			task.wait(0.25)
			return
		end

		local qs = LS.ps("QuestState")
		local qd = LS.shared("QuestData")
		if not (qs and type(qs.quests) == "table" and type(qd) == "table") then
			QR.status = "Waiting QuestState"
			task.wait(0.5)
			return
		end

		local curFloor = getCurrentFloor()
		local myLevel = getPlayerLevel()
		local selName = S.quest.selectedQuest

		-- 1) Turn in any READY quest on current floor
		if S.quest.autoTurnIn then
			for qId, q in pairs(qs.quests) do
				local def = qd[qId]
				if type(q) == "table" and q.state == "ready" and type(def) == "table" and getQuestFloor(qs, qId, def) == curFloor then
					local npcId = def.turnIn or def.giver
					if type(npcId) == "string" and getNPCCFrame(npcId) then
						QR.desiredQuestId = qId
						QR.currentQuest = def.name or qId
						QR.currentStep = "Turn-in -> " .. npcId
						QR.status = "Turn-in: " .. (def.name or qId)
						if (now - QR.lastTalkAt) >= 1.2 then
							ClientCtx.talkToNPC(npcId, function() return not S.quest.enabled end)
						end
						task.wait(0.5)
						return
					end
				end
			end
		end

		-- 2) Execute an ACTIVE quest on current floor
		local activeId, activeDef, activeState = nil, nil, nil
		local function tryPickActive(qId)
			local q = qs.quests[qId]
			local def = qd[qId]
			if type(q) == "table" and q.state == "active" and type(def) == "table" and getQuestFloor(qs, qId, def) == curFloor then
				local obj = getIncompleteObjective(q, def)
				if obj and AUTOMATABLE_KINDS[obj.kind] then
					activeId, activeDef, activeState = qId, def, q
					return true
				end
			end
			return false
		end

		-- Prefer selected quest, then pinned quest, then any active automatable quest
		if selName and selName ~= "Auto (Best Available)" then
			for qId, def in pairs(qd) do
				if type(def) == "table" and def.name == selName and tryPickActive(qId) then break end
			end
		end
		if not activeId and QR.pinnedId ~= "" then
			tryPickActive(QR.pinnedId)
		end
		if not activeId then
			for qId in pairs(qs.quests) do
				if tryPickActive(qId) then break end
			end
		end

		if activeId and activeDef then
			local obj = getIncompleteObjective(activeState, activeDef)
			if obj then
				QR.desiredQuestId = activeId
				QR.currentQuest = activeDef.name or activeId
				QR.currentStep = tostring(obj.text or obj.kind)
				QR.status = (activeDef.name or activeId) .. " (" .. tostring(obj.kind) .. ")"

				if obj.kind == "kill" and type(obj.mob) == "string" then
					local hrp = getHRP()
					local areaCenter, areaRadius = getObjectiveAreaConstraint(obj, hrp and hrp.Position)
					local mob = findMobById(obj.mob, true, areaCenter, areaRadius)
					if mob and isMobAlive(mob, true) then
						local combat = ClientCtx.Combat
						if combat and type(combat.engageTargetStep) == "function" then
							combat.engageTargetStep(mob, dt, function() return S.quest.enabled == true end, true)
						end
						RunService.Heartbeat:Wait()
						return
					else
						local zcf, zName = nil, nil
						if areaCenter then
							zcf = CFrame.new(areaCenter)
							zName = tostring(obj.area)
						else
							zcf, zName = getSpawnZoneForMob(obj.mob, getPlayerLevel() + 2)
							if not zcf then
								local qpPos = findNearestQuestPlace(getQuestPlaceKey(obj), hrp and hrp.Position)
								if qpPos then
									zcf = CFrame.new(qpPos)
									zName = obj.mob .. " Area"
								elseif MAZE_MOB_FLOOR[obj.mob] and type(ClientCtx.getLabyrinthEntrancePos) == "function" then
									local mPos = ClientCtx.getLabyrinthEntrancePos(MAZE_MOB_FLOOR[obj.mob], -35)
									if mPos then zcf = CFrame.new(mPos); zName = "Labyrinth Maze" end
								end
							end
						end
						if zcf and hrp and (hrp.Position - zcf.Position).Magnitude > 24 and not isMoveActive() then
							QR.status = "Gliding -> " .. tostring(zName or obj.mob)
							moveToCFrame(zcf + Vector3.new(0, 3.5, 0), nil, function()
								return (not S.quest.enabled) or isGuardPaused() or (findMobById(obj.mob, true, areaCenter, areaRadius) ~= nil)
							end)
						end
						task.wait(0.25)
						return
					end
				elseif (obj.kind == "talk" or obj.kind == "deliver") and type(obj.who) == "string" then
					if (now - QR.lastTalkAt) >= 1.2 then
						ClientCtx.talkToNPC(obj.who, function() return not S.quest.enabled end)
					end
					task.wait(0.5)
					return
				elseif obj.kind == "reach" then
					local hrp = getHRP()
					local pos = parseVec3(obj.at) or findNearestQuestPlace(getQuestPlaceKey(obj), hrp and hrp.Position)
					if pos and hrp and (hrp.Position - pos).Magnitude > 6 then
						moveToCFrame(CFrame.new(pos + Vector3.new(0, 2.5, 0)), nil, function()
							return (not S.quest.enabled) or isGuardPaused()
						end)
					end
					task.wait(0.4)
					return
				elseif obj.kind == "gather" then
					local node = findGatherNodeForItem(obj.item)
					if node then
						local hrp = getHRP()
						local np = node:GetPivot().Position
						if hrp and (hrp.Position - np).Magnitude > 8 then
							moveToCFrame(CFrame.new(np + Vector3.new(0, 2.5, 4)), nil, function()
								return (not S.quest.enabled) or isGuardPaused() or (node:GetAttribute("Depleted") == true)
							end)
						end
						local rem = LS.getRemotes()
						local chG = getChar()
						if chG and chG:GetAttribute("SpawnShield") == true and type(ClientCtx.clearSpawnShieldIfActive) == "function" then
							ClientCtx.clearSpawnShieldIfActive(chG, nil, function() return (not S.quest.enabled) or isGuardPaused() end)
						end
						if rem and rem.LifeSkillRequest then
							pcall(rem.LifeSkillRequest.FireServer, rem.LifeSkillRequest, "Gather", node)
						end
					end
					task.wait(0.5)
					return
				elseif obj.kind == "train" then
					local dummy = findTrainingDummy()
					if dummy and ClientCtx.Combat and type(ClientCtx.Combat.engageTargetStep) == "function" then
						ClientCtx.Combat.engageTargetStep(dummy, dt, function() return S.quest.enabled == true end)
						RunService.Heartbeat:Wait()
						return
					end
					task.wait(0.4)
					return
				end
			end
		end

		-- 3) Auto Accept best AVAILABLE quest on current floor
		if S.quest.autoAccept then
			local bestId, bestDef, bestScore = nil, nil, -1
			for qId, q in pairs(qs.quests) do
				local def = qd[qId]
				if type(q) == "table" and q.state == "available" and type(def) == "table" then
					if getQuestFloor(qs, qId, def) == curFloor and (tonumber(def.minLevel) or 1) <= myLevel then
						if type(def.giver) == "string" and isQuestAutomatable(def) and getNPCCFrame(def.giver) then
							local isSelected = (selName and selName ~= "Auto (Best Available)" and def.name == selName)
							if selName == "Auto (Best Available)" or isSelected then
								local score = (tonumber(def.minLevel) or 1) * 10
								if isSelected then score = score + 10000 end
								if S.quest.preferKillQuests and def.objectives[1] and def.objectives[1].kind == "kill" then
									score = score + 50
								end
								if def.repeatable then score = score + 5 end
								if score > bestScore then
									bestScore = score
									bestId = qId
									bestDef = def
								end
							end
						end
					end
				end
			end

			if bestId and bestDef then
				QR.desiredQuestId = bestId
				QR.currentQuest = bestDef.name or bestId
				QR.currentStep = "Accept -> " .. tostring(bestDef.giver)
				QR.status = "Accepting: " .. (bestDef.name or bestId)
				if (now - QR.lastTalkAt) >= 1.2 then
					ClientCtx.talkToNPC(bestDef.giver, function() return not S.quest.enabled end)
				end
				task.wait(0.6)
				return
			end
		end

		QR.currentQuest = "None"
		QR.currentStep = ""
		QR.status = "No Automatable Quests"
		task.wait(0.6)
	end)

	-- ========================================================================
	-- AUTO LEVELING ENGINE (SMART QUESTS + LEVEL-MATCHED XP MOB GRIND + DAILY + STATS)
	-- ========================================================================
	local LEVEL_QUEST_KINDS = {
		kill    = true,
		collect = true, -- Supported automatically when item drops from a safe floor mob in MobData.drops
		talk    = true,
		deliver = true,
		reach   = true,
		carry   = true, -- Supported for Main Quest carry objectives (e.g. LostByTheLake: LostNell -> Ada)
		gather  = true, -- Supported for Main Quest gather objectives (e.g. CoalAndIron: Coal/IronOre)
		craft   = true, -- Supported for Main Quest craft objectives (e.g. FirstIngots, ADaggerOfYourOwn)
	}

	ClientCtx.Leveler = {
		status           = "Idle",
		targetText       = "-",
		startLevel       = getPlayerLevel(),
		startTime        = 0,
		totalXpGained    = 0,
		xpPerHour        = 0,
		levelsGained     = 0,
		lastLoopT        = os.clock(),
		retreating       = false,
		lastStatAt       = 0,
		lastPotAt        = 0,
		lastEquipAt      = 0,
		lastRepairAt     = 0,
		repairFailUntil  = 0,
		lastUpgradeAt    = 0,
		upgradeFailUntil = 0,
		lastPotBuyAt     = 0,
		potBuyFailUntil  = 0,
		lastSellAt       = 0,
		lastSmithResult  = nil,
		lastFloorCheckAt = 0,
		lastDailyAt      = 0,
		lastDailyReq     = 0,
		dailyState       = nil,
		mobBlacklist     = {}, -- [mobHandle] = expireClock
		questBlacklist   = {}, -- [qId] = expireClock
		questFailCount   = {}, -- [qId] = count
		questNoMobSince  = {}, -- [qId] = clock when 0 live mobs + no spawn zone
		lastSeenMobPos   = {}, -- [mobId] = Vector3 last known spawn/fight pos
		committedQuestId = nil, -- Sticky active quest ID (prevents mid-quest thrashing)
		committedIsMain  = false,
		committedSince   = 0,
		minibossCheckAt  = {}, -- [mobId] = last clock miniboss zone was confirmed empty
		stuckMob         = nil,
		stuckSince       = 0,
		stuckStartHp     = 0,
	}
	local LV = ClientCtx.Leveler

	-- Build cached itemId -> list of { mobId, chance } from Shared.MobData.drops for collect quests
	local _itemDropMap = nil
	local function getItemDropMobs(itemId)
		if type(itemId) ~= "string" or itemId == "" then return nil end
		if not _itemDropMap then
			_itemDropMap = {}
			local md = LS.shared("MobData")
			if type(md) == "table" then
				for mId, info in pairs(md) do
					if type(info) == "table" and type(info.drops) == "table" then
						for _, dr in ipairs(info.drops) do
							if type(dr) == "table" and type(dr.item) == "string" then
								local list = _itemDropMap[dr.item]
								if not list then list = {}; _itemDropMap[dr.item] = list end
								list[#list + 1] = { mobId = mId, chance = tonumber(dr.chance) or 0.05 }
							end
						end
					end
				end
			end
		end
		return _itemDropMap[itemId]
	end

	-- Resolve a mob on the current floor (has SpawnZone or live spawn) that drops `itemId` within safe level cap
	-- Hard permanent blacklist: NEVER hunted, collected from, accepted, or daily-taken (not even inside Main Quests).
	-- Includes dangerous Bears and steep-slope Sheep (MountainRam) per user requirement.
	local SKIP_DANGEROUS_LEVEL_MOBS = {
		ForestBear  = true,
		MotherBear  = true,
		GrizzlyBear = true,
		BlackBear   = true,
		MountainRam = true,
	}
	-- Non-main blacklist (slow/disruptive F2 RedSpottedBeetle & TremblingOx): allowed ONLY inside active Main Quest chains; skipped for side/repeat/daily/grind.
	local SKIP_NONMAIN_LEVEL_MOBS = {
		RedSpottedBeetle = true,
		TremblingOx      = true,
	}
	-- Quests permanently blacklisted from being accepted or hunted (sheep quests); free turn-in still allowed if already `ready`.
	local HARD_BLACKLIST_QUESTS = {
		WoolForTheWinter = true,
		RamsOnTheRidge   = true,
	}

	-- Ground-truth XP & TTK math matching ReplicatedStorage.Shared.ProgressionConfig (verified v4304):
	-- xpScale = clamp((targetLvl - myLvl) * 0.2 + 1, 0.2, 1.5), RepeatXP = 0.75, QuestGrace = 2, RepeatRunsOut = 10.
	local LEVEL_GLIDE_SPEED = 52
	local LEVEL_TALK_SEC    = 2.5
	local MAX_ACTIVE_SIDE_QUESTS = 2

	local function calcXpScale(targetLvl, playerLvl)
		return math.clamp(((tonumber(targetLvl) or 1) - (tonumber(playerLvl) or 1)) * 0.2 + 1, 0.2, 1.5)
	end

	local function calcQuestPayLevel(def, md)
		local payLvl = tonumber(def and (def.payLevel or def.minLevel)) or 1
		if type(def) == "table" and type(def.objectives) == "table" and type(md) == "table" then
			for _, obj in ipairs(def.objectives) do
				if type(obj) == "table" and type(obj.mob) == "string" then
					local m = md[obj.mob]
					if type(m) == "table" then
						local mHi = (type(m.levels) == "table" and tonumber(m.levels[2])) or tonumber(m.level) or 1
						if mHi > payLvl then payLvl = mHi end
					end
				end
			end
		end
		return payLvl + 2
	end

	local function calcEffectiveQuestXP(def, qEntry, playerLvl, md)
		local rawXp = (type(def) == "table" and type(def.reward) == "table" and tonumber(def.reward.xp)) or 0
		if rawXp <= 0 then return 0 end
		local qLvl = calcQuestPayLevel(def, md)
		local scale = math.min(1, calcXpScale(qLvl, playerLvl))
		local completions = (type(qEntry) == "table" and tonumber(qEntry.completions)) or 0
		if completions <= 0 then
			return math.floor(rawXp * scale + 0.5)
		end
		local repeatDecay = math.max(0, 1 - ((tonumber(playerLvl) or 1) - qLvl) / 10)
		local effScale = math.min(scale, repeatDecay)
		return math.floor(rawXp * 0.75 * effScale + 0.5)
	end

	local function calcEffectiveMobXP(mInfo, playerLvl)
		if type(mInfo) ~= "table" then return 0 end
		local baseXp = tonumber(mInfo.xp) or 0
		if baseXp <= 0 then return 0 end
		local mLvl = tonumber(mInfo.level) or (tonumber(playerLvl) or 1)
		return baseXp * calcXpScale(mLvl, playerLvl)
	end

	local function estimateMobKillSec(mInfo, playerLvl)
		local estDps = 22 + (tonumber(playerLvl) or 1) * 5.8
		local hp = (type(mInfo) == "table" and (tonumber(mInfo.maxHealth) or tonumber(mInfo.hp))) or 120
		local sec = math.max(2.0, hp / estDps) + 3.2
		if isMiniBossInfo(mInfo) then
			sec = sec + 12.0
		elseif isFullBossInfo(mInfo) then
			sec = sec + 40.0
		end
		return sec
	end

	-- Unified collect-item dropper resolver: ranks safe droppers by expected drop rate per second (chance / killSec)
	local function findBestCollectDropper(itemId, myLevel, maxMobDelta, includeBosses, allowMainSub, isActiveQuest, mdOpt, hasHereFn)
		local droppers = getItemDropMobs(itemId)
		if type(droppers) ~= "table" or #droppers == 0 then return nil, 0 end
		local md = mdOpt or LS.shared("MobData") or {}
		local maxLvl = (tonumber(myLevel) or 1) + (tonumber(maxMobDelta) or 1)
		local bestMobId, bestChance, bestRate = nil, 0, -1
		for _, dr in ipairs(droppers) do
			local mInfo = md[dr.mobId]
			local mLvl = (type(mInfo) == "table" and tonumber(mInfo.level)) or 1
			local isBoss = isAnyBossInfo(mInfo)
			local skipNonMain = (not allowMainSub) and SKIP_NONMAIN_LEVEL_MOBS[dr.mobId]
			if (not SKIP_DANGEROUS_LEVEL_MOBS[dr.mobId]) and (not skipNonMain) and mLvl <= maxLvl and ((not isBoss) or includeBosses) then
				local hasHere
				if type(hasHereFn) == "function" then
					hasHere = hasHereFn(dr.mobId)
				else
					hasHere = (getSpawnZoneForMob(dr.mobId) ~= nil)
						or (findMobById(dr.mobId) ~= nil)
						or (LV.lastSeenMobPos[dr.mobId] ~= nil)
						or (findNearestQuestPlace("kill_" .. dr.mobId) ~= nil)
						or (isActiveQuest == true)
				end
				if hasHere then
					local ch = math.clamp(tonumber(dr.chance) or 0, 0.01, 1.0)
					local rate = ch / estimateMobKillSec(mInfo, myLevel)
					if rate > bestRate or (math.abs(rate - bestRate) < 1e-6 and (not bestMobId or dr.mobId < bestMobId)) then
						bestRate = rate
						bestMobId = dr.mobId
						bestChance = ch
					end
				end
			end
		end
		return bestMobId, bestChance
	end

	local function resolveCollectQuestMob(itemId, myLevel, allowMainSub, isActiveQuest)
		return findBestCollectDropper(itemId, myLevel, S.level.maxMobDelta, S.level.includeBosses == true, allowMainSub, isActiveQuest)
	end

	local function isMobBlacklisted(mob, now)
		if not mob then return true end
		local exp = LV.mobBlacklist[mob]
		if exp and now < exp then return true end
		if exp then LV.mobBlacklist[mob] = nil end
		return false
	end

	local function findFreshMobById(mobId, now, includeLurking, areaCenter, areaRadius, maxLvlOpt)
		local hrp = getHRP()
		if not hrp or type(mobId) ~= "string" then return nil end
		local md = LS.shared("MobData") or {}
		local mInfo = md[mobId]
		local maxLvl = tonumber(maxLvlOpt)
		-- Target stickiness: stay locked on current target until it dies (prevents dropping 16 HP mobs & pulling 3v1!)
		local cur = LV.stuckMob
		if cur and isMobAlive(cur, includeLurking) and getMobId(cur) == mobId and not isMobBlacklisted(cur, now) then
			if not (S.farm.skipShelled and cur:GetAttribute("Shelled") == true) then
				local curCF = getMobCF(cur)
				if curCF and (curCF.Position - hrp.Position).Magnitude <= 80 and isPosWithinArea(curCF.Position, areaCenter, areaRadius) then
					return cur
				end
			end
		end
		local allMobs = getAllMobs(nil, includeLurking)
		local mobPositions = {}
		for _, m in ipairs(allMobs) do
			local mcf = getMobCF(m)
			if mcf then mobPositions[m] = mcf.Position end
		end
		local best, bestScore = nil, math.huge
		for _, h in ipairs(allMobs) do
			if getMobId(h) == mobId and not isMobBlacklisted(h, now) then
				if not (S.farm.skipShelled and h:GetAttribute("Shelled") == true) then
					local pos = mobPositions[h]
					if pos and isPosWithinArea(pos, areaCenter, areaRadius) then
						local d = (pos - hrp.Position).Magnitude
						-- Count nearby non-target mobs within 28 studs (gentle capped penalty so nearby level-matched mobs ALWAYS beat distant 300m camps!)
						local crowd = 0
						for om, opos in pairs(mobPositions) do
							if om ~= h and (opos - pos).Magnitude <= 28 then
								crowd = crowd + 1
							end
						end
						local hp = ClientCtx.getMobHP(h)
						local maxHp = tonumber(h:GetAttribute("MaxHealth")) or tonumber(h:GetAttribute("MaxHP")) or 0
						local hpPct = (maxHp > 0 and hp > 0) and math.clamp(hp / maxHp, 0, 1) or 1
						local isLurk = (h:GetAttribute("Lurking") == true or h:GetAttribute("Burrowed") == true)
						local liveLvl = getLiveMobLevel(h, mInfo)
						local myLvlNow = getPlayerLevel()
						local overLvlPen = (maxLvl and liveLvl > maxLvl) and (500 + (liveLvl - maxLvl) * 150) or 0
						local aboveMePen = (liveLvl > myLvlNow and (not maxLvl or liveLvl <= maxLvl)) and ((liveLvl - myLvlNow) * 35) or 0
						local damagedBonus = (d <= 30 and hpPct < 0.92) and -80 or 0
						local crowdPenalty = (d <= 25 and hpPct < 0.92) and math.min(crowd * 12, 30) or math.min(crowd * 28, 70)
						local score = d + (d <= 45 and (hpPct * 35) or 0) + (isLurk and 60 or 0) + crowdPenalty + damagedBonus + overLvlPen + aboveMePen
						if score < bestScore then best = h; bestScore = score end
					end
				end
			end
		end
		return best
	end

	-- Track engagement progress & blacklist mobs stuck unreachable/undamaged for >15s at close range (never while gliding from afar or defending!)
	local function engageWithStuckGuard(mob, dt, now, allowLurking)
		local curHp = ClientCtx.getMobHP(mob)
		local hrp = getHRP()
		local mcf = getMobCF(mob)
		local dist = (hrp and mcf) and (mcf.Position - hrp.Position).Magnitude or math.huge
		local pe = ClientCtx.PE
		local isDefending = pe and type(pe.defendingUntil) == "number" and now < pe.defendingUntil
		if LV.stuckMob ~= mob then
			LV.stuckMob = mob
			LV.stuckSince = now
			LV.stuckStartHp = curHp
		else
			if curHp < (LV.stuckStartHp - 0.1) or dist > 28 or isMoveActive() or isDefending then
				LV.stuckSince = now
				LV.stuckStartHp = curHp
			elseif (now - LV.stuckSince) >= 15 then
				LV.mobBlacklist[mob] = now + 12
				LV.stuckMob = nil
				ClientCtx.cancelMove()
				return false
			end
		end
		if ClientCtx.Combat and type(ClientCtx.Combat.engageTargetStep) == "function" then
			ClientCtx.Combat.engageTargetStep(mob, dt, function() return S.level.enabled == true end, allowLurking, {
				positionMode = S.level.positionMode or "Behind",
				attackDist   = S.level.attackDist or 2.5,
				orbitSpeed   = S.level.orbitSpeed or 2.6,
				attachSpeed  = S.level.attachSpeed or 30,
				packAvoid    = true,
			})
		end
		return true
	end

	-- Require a known non-limited tier; never trust just the displayed tier.
	local function ordinaryGear(item, def, tiers)
		if not item.uid or item.locked or item.favorite or item.bound or item.mark ~= nil then return false end
		if item.tier == "Z" or def.tier == "Z" or item.rolled == "Z" then return false end
		if def.kind ~= "Weapon" and def.slot ~= "Weapon" then return def.kind == "Armor" end
		if not (tiers and type(tiers.of) == "function" and type(tiers.ItemTier) == "table") then return false end
		local ok, tier = pcall(tiers.of, item)
		if not ok or type(tier) ~= "string" or not tier:match("^[DCBAS]$") then return false end
		local fixed = tiers.ItemTier[item.id]
		return (not fixed or fixed == tier) and (not item.tier or item.tier == tier)
			and (not def.tier or def.tier == tier) and (not item.rolled or item.rolled == tier)
	end

	local function tryAutoEquipBetterGear(now, myLevel, force)
		if S.level.allowGearChanges ~= true then return end
		local tiers = LS.shared("WeaponTiers")
		if not force and (now - LV.lastEquipAt) < 4.5 then return end
		LV.lastEquipAt = now
		local inv = LS.ps("InventoryState")
		local idata = LS.shared("ItemData")
		local scfg = LS.shared("SmithConfig")
		local rem = LS.getRemotes()
		if not (inv and type(inv.items) == "table" and idata and type(idata.Items) == "table" and rem and rem.InventoryRequest) then
			return
		end

		local equipMap = type(inv.equipment) == "table" and inv.equipment or {}
		local curWepType = LocalPlayer:GetAttribute("WeaponType")
		local curWepId = LocalPlayer:GetAttribute("WeaponId")
		local brokenMult = (scfg and tonumber(scfg.BrokenPower)) or 0.3

		local function itemScore(item, def)
			if def.kind == "Weapon" or def.slot == "Weapon" then
				local base = nil
				if type(inv.attack) == "function" then
					local okA, atk = pcall(inv.attack, def, item and item.up)
					if okA and type(atk) == "number" and atk > 0 then base = atk end
				end
				if not base then
					base = (tonumber(def.damage) or tonumber(def.power) or 0) * 10 + (tonumber(def.level) or 0)
				end
				local dur = item and tonumber(item.durability)
				if dur ~= nil and dur <= 0 then
					base = base * brokenMult
				end
				return base
			else
				local st = type(def.stats) == "table" and def.stats or {}
				return (tonumber(st.MaxHP) or 0) + (tonumber(st.Resist) or 0) * 6 + (tonumber(st.Defense) or 0) * 3 + (tonumber(def.level) or 0) * 0.5
			end
		end

		local equippedBySlot = {}
		for _, item in ipairs(inv.items) do
			local def = idata.Items[item.id]
			if type(def) == "table" and type(def.slot) == "string" then
				local isEq = (type(inv.isEquipped) == "function" and select(2, pcall(inv.isEquipped, item.uid)) == true) or (equipMap[def.slot] == item.uid)
				if isEq then
					equippedBySlot[def.slot] = { item = item, def = def, score = itemScore(item, def) }
				end
			end
		end

		local bestUpgradeSlot, bestUpgradeItem, bestUpgradeDef = nil, nil, nil
		for _, item in ipairs(inv.items) do
			local def = idata.Items[item.id]
			if type(def) == "table" and type(def.slot) == "string" and def.slot ~= "Shield" and ordinaryGear(item, def, tiers) then
				local reqLvl = tonumber(def.level) or tonumber(def.minLevel) or 1
				local dur = tonumber(item.durability)
				if reqLvl <= myLevel and (dur == nil or dur > 0) then
					local isEq = (type(inv.isEquipped) == "function" and select(2, pcall(inv.isEquipped, item.uid)) == true) or (equipMap[def.slot] == item.uid)
					if not isEq then
						local okSlot = (def.kind == "Armor")
						if def.kind == "Weapon" or def.slot == "Weapon" then
							-- Upgrade same weapon type, or replace starter BrokenSword with any stronger weapon
							okSlot = (curWepId == "BrokenSword") or (curWepType == nil) or (def.weaponType == curWepType)
						end
						if okSlot then
							local sc = itemScore(item, def)
							local cur = equippedBySlot[def.slot]
							local curSc = cur and cur.score or -1
							if sc > curSc + 0.05 then
								bestUpgradeSlot = def.slot
								bestUpgradeItem = item
								bestUpgradeDef = def
								equippedBySlot[def.slot] = { item = item, def = def, score = sc }
							end
						end
					end
				end
			end
		end

		if bestUpgradeItem and bestUpgradeDef and S.level.enabled and S.level.allowGearChanges == true
			and ordinaryGear(bestUpgradeItem, bestUpgradeDef, tiers) then
			local uid = bestUpgradeItem.uid
			local ok = pcall(rem.InventoryRequest.FireServer, rem.InventoryRequest, "Equip", uid)
			if ok and inv.equipment and inv.equipment[bestUpgradeSlot] == uid then
				notify("Auto Leveling", "Equipped " .. tostring(bestUpgradeDef.name or bestUpgradeItem.id), 3)
			end
		end
	end

	-- Built-in: Gear Maintenance (Auto Upgrade Weapon via Forge Craft or Shop Buy + Auto Repair at Blacksmith)
	local GearMaint = {}
	do
		local function getWeaponBaseAttack(inv, def, up)
			if inv and type(inv.attack) == "function" then
				local okA, atk = pcall(inv.attack, def, up)
				if okA and type(atk) == "number" and atk > 0 then return atk end
			end
			return (tonumber(def and def.power) or tonumber(def and def.damage) or 1) * 10
		end

		local function getEquippedWeapon()
			local inv = LS.ps("InventoryState")
			local idata = LS.shared("ItemData")
			local scfg = LS.shared("SmithConfig")
			if not (inv and type(inv.items) == "table" and idata and type(idata.Items) == "table") then
				return nil
			end
			local equipMap = type(inv.equipment) == "table" and inv.equipment or {}
			for _, item in ipairs(inv.items) do
				local def = idata.Items[item.id]
				if type(def) == "table" and (def.kind == "Weapon" or def.slot == "Weapon") then
					local isEq = (type(inv.isEquipped) == "function" and select(2, pcall(inv.isEquipped, item.uid)) == true)
						or (equipMap.Weapon == item.uid)
					if isEq then
						local maxDur = tonumber(def.durability) or 0
						if scfg and type(scfg.maxDurability) == "function" then
							local okM, md = pcall(scfg.maxDurability, maxDur, item.up)
							if okM and type(md) == "number" then maxDur = md end
						end
						local curDur = math.min(tonumber(item.durability) or maxDur, maxDur)
						local ratio = (maxDur > 0) and (curDur / maxDur) or 1
						return {
							item = item,
							def = def,
							baseAtk = getWeaponBaseAttack(inv, def, item.up),
							wType = def.weaponType or LocalPlayer:GetAttribute("WeaponType") or "OneHandedSword",
							curDur = curDur,
							maxDur = maxDur,
							ratio = ratio,
						}
					end
				end
			end
			return nil
		end

		local function countInvItem(inv, itemId)
			local total = 0
			if inv and type(inv.items) == "table" then
				for _, it in ipairs(inv.items) do
					if type(it) == "table" and it.id == itemId then
						total = total + (tonumber(it.count) or tonumber(it.qty) or 1)
					end
				end
			end
			return total
		end

		local function hasItemIdInInv(inv, itemId)
			return countInvItem(inv, itemId) > 0
		end

		local function findNearestFloorNPC(predicateFn)
			local nd = LS.shared("NPCData")
			local vd = LS.shared("VillagerData")
			if type(nd) ~= "table" or type(vd) ~= "table" then return nil end
			local curFloor = getCurrentFloor()
			local myFaction = tostring(LocalPlayer:GetAttribute("Faction") or "")
			local hrp = getHRP()
			local myPos = hrp and hrp.Position or Vector3.zero
			local bestSafeId, bestSafeCF, bestSafeD = nil, nil, math.huge
			local bestAnyId, bestAnyCF, bestAnyD = nil, nil, math.huge

			for townName, town in pairs(vd) do
				if type(town) == "table" and type(town.villagers) == "table" then
					local fl = tonumber(town.floor) or 1
					local townFaction = type(town.faction) == "string" and town.faction or ""
					local isHostileFaction = (myFaction ~= "" and townFaction ~= "" and townFaction ~= myFaction)
					if fl == curFloor and not isHostileFaction then
						local isOutlaw = (myFaction ~= "FallenElves") and (tostring(townName):lower():find("outlaw", 1, true) ~= nil)
						for _, v in ipairs(town.villagers) do
							local npcId = type(v) == "table" and v.id or nil
							local npcDef = npcId and nd[npcId]
							if type(npcDef) == "table" and predicateFn(npcId, npcDef, townName) then
								local cf = getNPCCFrame(npcId)
								if cf then
									local d = (cf.Position - myPos).Magnitude
									if (not isOutlaw) and d < bestSafeD then
										bestSafeId, bestSafeCF, bestSafeD = npcId, cf, d
									end
									if d < bestAnyD then
										bestAnyId, bestAnyCF, bestAnyD = npcId, cf, d
									end
								end
							end
						end
					end
				end
			end
			if bestSafeId then return bestSafeId, bestSafeCF, nd[bestSafeId] end
			if bestAnyId then return bestAnyId, bestAnyCF, nd[bestAnyId] end
			return nil
		end

		local function glideToNPC(npcId, abortFn)
			local cf = getNPCCFrame(npcId)
			if not cf then return false end
			local hrp = getHRP()
			if hrp and (cf.Position - hrp.Position).Magnitude > 10 then
				moveToCFrame(cf, nil, function()
					if (not isAliveEpoch()) or isGuardPaused() or (type(abortFn) == "function" and abortFn()) then
						return true
					end
					local liveM = findVillagerNPC(npcId)
					local curH = getHRP()
					if liveM and liveM:IsA("PVInstance") and curH and (liveM:GetPivot().Position - curH.Position).Magnitude <= 12 then
						return true
					end
					return false
				end)
			end
			local liveM = findVillagerNPC(npcId)
			if liveM and liveM:IsA("PVInstance") then
				cf = liveM:GetPivot()
				hrp = getHRP()
				if hrp and (cf.Position - hrp.Position).Magnitude > 10 then
					moveToCFrame(cf, nil, function()
						return (not isAliveEpoch()) or isGuardPaused() or (type(abortFn) == "function" and abortFn())
					end)
				end
			end
			hrp = getHRP()
			local finalCF = (liveM and liveM:IsA("PVInstance") and liveM:GetPivot()) or getNPCCFrame(npcId)
			return (hrp ~= nil and finalCF ~= nil and (finalCF.Position - hrp.Position).Magnitude <= 15)
		end

		local function findNearestForge()
			local hrp = getHRP()
			local myPos = hrp and hrp.Position or Vector3.zero
			local best, bestCF, bestD = nil, nil, math.huge
			for _, inst in ipairs(CollectionService:GetTagged("CraftStation")) do
				if inst:GetAttribute("Skill") == "Smithing" and inst:IsA("PVInstance") then
					local cf = inst:GetPivot()
					local d = (cf.Position - myPos).Magnitude
					if d < bestD then
						best, bestCF, bestD = inst, cf, d
					end
				end
			end
			return best, bestCF
		end

		GearMaint.countInvItem        = countInvItem
		GearMaint.findNearestForge    = findNearestForge
		GearMaint.glideToNPC          = glideToNPC
		ClientCtx.findNearestForge    = findNearestForge
		ClientCtx.getQuestPlaceSpots  = getQuestPlaceSpots
		ClientCtx.getNPCCFrame        = getNPCCFrame
		ClientCtx.findNearestFloorNPC = findNearestFloorNPC
		ClientCtx.glideToNPC          = glideToNPC

		-- Craft an item from `targetItems` (list of itemIds) at a Smithing forge for Main Quest objectives (e.g. FirstIngots, ADaggerOfYourOwn).
		-- Returns: ("crafted") | ("need_gather", itemId) | ("busy") | ("fail")
		function GearMaint.tryCraftQuestItem(targetItems, giverNpc, abortFn, depth)
			depth = depth or 0
			if depth > 2 then return "fail" end
			local inv = LS.ps("InventoryState")
			local ldata = LS.shared("LifeSkillData")
			local rem = LS.getRemotes()
			if not (inv and ldata and type(ldata.recipesFor) == "function" and rem and rem.LifeSkillRequest) then
				return "fail"
			end
			local wantSet = {}
			for _, id in ipairs(targetItems or {}) do
				if type(id) == "string" and id ~= "" then wantSet[id] = true end
			end
			if not next(wantSet) then return "fail" end

			local smithLvl = tonumber(LocalPlayer:GetAttribute("SmithingSkill")) or 0
			local okR, recs = pcall(ldata.recipesFor, "Smithing")
			if not (okR and type(recs) == "table") then return "fail" end

			-- Pick best matching recipe: prefer recipes where we already have all inputs, then fewest missing inputs
			local bestRec, bestMissing, bestScore = nil, nil, math.huge
			for _, r in ipairs(recs) do
				if type(r) == "table" and wantSet[r.item] and smithLvl >= (tonumber(r.proficiency) or 0) then
					local missItem, missTotal, totalIn = nil, 0, 0
					for _, inp in ipairs(r.inputs or {}) do
						local req = tonumber(inp.count) or 1
						local have = countInvItem(inv, inp.item)
						totalIn = totalIn + req
						if have < req then
							missTotal = missTotal + (req - have)
							if not missItem then missItem = inp.item end
						end
					end
					local sc = (missTotal * 100) + totalIn
					if sc < bestScore then
						bestScore = sc
						bestRec = r
						bestMissing = missItem
					end
				end
			end
			if not bestRec then return "fail" end

			-- Missing an input: either recursively smelt/craft it (e.g. IronIngot for IronDagger) or ask caller to mine/gather it!
			if bestMissing then
				for _, r2 in ipairs(recs) do
					if type(r2) == "table" and r2.item == bestMissing and smithLvl >= (tonumber(r2.proficiency) or 0) then
						return GearMaint.tryCraftQuestItem({ bestMissing }, giverNpc, abortFn, depth + 1)
					end
				end
				return "need_gather", bestMissing
			end

			-- Stream forge if needed by gliding to giverNpc (e.g. Blacksmith Hagen)
			local forge, forgeCF = findNearestForge()
			if not (forge and forgeCF) and type(giverNpc) == "string" then
				glideToNPC(giverNpc, abortFn)
				task.wait(0.25)
				forge, forgeCF = findNearestForge()
			end
			if not (forge and forgeCF) then return "fail" end

			-- Ensure furnace has fuel
			local furnace = ReplicatedStorage:FindFirstChild("Furnace")
			local curFuel = (furnace and tonumber(furnace:GetAttribute("Fuel"))) or 0
			local fuelCfg = type(ldata.Fuel) == "table" and ldata.Fuel or nil
			local perMake = (fuelCfg and tonumber(fuelCfg.perMake)) or 5
			local fuelItem = nil
			if curFuel < perMake then
				local order = (fuelCfg and type(fuelCfg.order) == "table") and fuelCfg.order or { "Coal", "PineLog", "OakLog" }
				for _, fId in ipairs(order) do
					if countInvItem(inv, fId) >= 1 then
						fuelItem = fId
						break
					end
				end
				if not fuelItem then
					return "need_gather", "Coal"
				end
			end

			local hrp = getHRP()
			if hrp and (forgeCF.Position - hrp.Position).Magnitude > 10 then
				moveToCFrame(forgeCF + Vector3.new(0, 1.5, 4), nil, abortFn)
			end
			hrp = getHRP()
			if not hrp or (forgeCF.Position - hrp.Position).Magnitude > 16 then
				return "busy"
			end
			if fuelItem then
				pcall(rem.LifeSkillRequest.FireServer, rem.LifeSkillRequest, "AddFuel", fuelItem, 1)
				task.wait(0.35)
			end
			local ch = getChar()
			local shMod = LS.shared("Sheathe")
			if ch and rem.CombatRequest and shMod and type(shMod.isSheathed) == "function" then
				local okSh, isSh = pcall(shMod.isSheathed, ch)
				if okSh and isSh == false then
					pcall(rem.CombatRequest.FireServer, rem.CombatRequest, "Sheathe", true)
					task.wait(0.30)
				end
			end
			local fdata = LS.shared("ForgeData")
			local barCF = nil
			if fdata and type(fdata.barFor) == "function" then
				local okB, b = pcall(fdata.barFor, forge, hrp.Position)
				if okB then barCF = b end
			end
			local beforeCnt = countInvItem(inv, bestRec.item)
			pcall(rem.LifeSkillRequest.FireServer, rem.LifeSkillRequest, "Craft", bestRec.id, 1, barCF)
			local deadline = os.clock() + 4.5
			while os.clock() < deadline and isAliveEpoch() and S.level.enabled do
				if countInvItem(inv, bestRec.item) > beforeCnt then
					return "crafted"
				end
				task.wait(0.2)
			end
			return "busy"
		end

		local function pickBestWeaponUpgrade(eq, myLevel)
			local inv = LS.ps("InventoryState")
			local idata = LS.shared("ItemData")
			local sdata = LS.shared("ShopData")
			local ldata = LS.shared("LifeSkillData")
			local ndata = LS.shared("NPCData")
			local vdata = LS.shared("VillagerData")
			if not (inv and idata and type(idata.Items) == "table") then return nil end

			local curAtk = eq.baseAtk
			local wType = eq.wType
			local col = tonumber(LocalPlayer:GetAttribute("Col")) or 0
			local smithLvl = tonumber(LocalPlayer:GetAttribute("SmithingSkill")) or 0
			local best = nil

			local function consider(cand)
				if not best
					or cand.atk > best.atk + 0.05
					or (math.abs(cand.atk - best.atk) <= 0.05 and cand.mode == "craft" and best.mode ~= "craft") then
					best = cand
				end
			end

			-- 1) Craftable Smithing weapon upgrade (0 Col + chance to roll higher WeaponTier)
			if ldata and type(ldata.recipesFor) == "function" then
				local forge, forgeCF = findNearestForge()
				if forge and forgeCF then
					local furnace = game:GetService("ReplicatedStorage"):FindFirstChild("Furnace")
					local curFuel = (furnace and tonumber(furnace:GetAttribute("Fuel"))) or 0
					local fuelCfg = type(ldata.Fuel) == "table" and ldata.Fuel or nil
					local perMake = (fuelCfg and tonumber(fuelCfg.perMake)) or 5
					local fuelItem = nil
					if curFuel < perMake and fuelCfg and type(fuelCfg.order) == "table" then
						for _, fId in ipairs(fuelCfg.order) do
							if countInvItem(inv, fId) >= 1 then
								fuelItem = fId
								break
							end
						end
					end
					if curFuel >= perMake or fuelItem ~= nil then
						local okR, recs = pcall(ldata.recipesFor, "Smithing")
						if okR and type(recs) == "table" then
							for _, r in ipairs(recs) do
								if type(r) == "table" and type(r.item) == "string" then
									local def = idata.Items[r.item]
									if type(def) == "table" and (def.kind == "Weapon" or def.slot == "Weapon") and def.weaponType == wType then
										local reqLvl = tonumber(def.level) or tonumber(def.minLevel) or 1
										local profReq = tonumber(r.proficiency) or 0
										if reqLvl <= myLevel and smithLvl >= profReq and not hasItemIdInInv(inv, r.item) then
											local atk = getWeaponBaseAttack(inv, def, nil)
											if atk > curAtk + 0.05 then
												local isKnown = true
												if type(ldata.known) == "function" then
													local okK, resK = pcall(ldata.known, r, inv.materials)
													isKnown = (okK and resK == true)
												end
												if isKnown and type(r.inputs) == "table" then
													local hasAll = true
													for _, inp in ipairs(r.inputs) do
														if countInvItem(inv, inp.item) < (tonumber(inp.count) or 1) then
															hasAll = false
															break
														end
													end
													if hasAll then
														consider({
															mode = "craft",
															recipe = r,
															itemId = r.item,
															def = def,
															atk = atk,
															forge = forge,
															forgeCF = forgeCF,
															fuelItem = fuelItem,
														})
													end
												end
											end
										end
									end
								end
							end
						end
					end
				end
			end

			-- 2) Buyable Shop weapon upgrade on current floor (safe town shops preferred)
			if type(sdata) == "table" and type(ndata) == "table" and type(vdata) == "table" then
				local curFloor = getCurrentFloor()
				local seenShops = {}
				for townName, town in pairs(vdata) do
					if type(town) == "table" and type(town.villagers) == "table" and (tonumber(town.floor) or 1) == curFloor then
						local isOutlaw = tostring(townName):lower():find("outlaw", 1, true) ~= nil
						for _, v in ipairs(town.villagers) do
							local npcId = type(v) == "table" and v.id or nil
							local npcDef = npcId and ndata[npcId]
							local shopId = npcDef and npcDef.shop
							local shopDef = shopId and sdata[shopId]
							if type(shopDef) == "table" and type(shopDef.stock) == "table" and (not isOutlaw or not seenShops[shopId]) then
								if not isOutlaw then seenShops[shopId] = npcId end
								if getNPCCFrame(npcId) then
									for _, entry in ipairs(shopDef.stock) do
										local itemId = type(entry) == "table" and (entry.id or entry.itemId) or entry
										local def = type(itemId) == "string" and idata.Items[itemId]
										if type(def) == "table" and (def.kind == "Weapon" or def.slot == "Weapon") and def.weaponType == wType then
											local reqLvl = tonumber(def.level) or tonumber(def.minLevel) or 1
											local price = (type(entry) == "table" and tonumber(entry.price)) or tonumber(def.price) or 0
											if reqLvl <= myLevel and price > 0 and col >= price and not hasItemIdInInv(inv, itemId) then
												local atk = getWeaponBaseAttack(inv, def, nil)
												if atk > curAtk + 0.05 then
													consider({
														mode = "buy",
														npcId = npcId,
														shopId = shopId,
														itemId = itemId,
														def = def,
														atk = atk,
														price = price,
													})
												end
											end
										end
									end
								end
							end
						end
					end
				end
			end

			return best
		end

		function GearMaint.tryUpgradeWeapon(now, myLevel)
			if S.level.allowGearChanges ~= true then return false end
			if now < (LV.upgradeFailUntil or 0) then return false end
			if (now - (LV.lastUpgradeAt or 0)) < 4.5 then return false end
			if (now - (LV.lastUpgradeCheckAt or 0)) < 2.0 then return false end
			LV.lastUpgradeCheckAt = now
			local eq = getEquippedWeapon()
			if not eq then return false end
			local cooldown = (eq.ratio <= 0.20) and 4.5 or 12.0
			if (now - (LV.lastUpgradeAt or 0)) < cooldown then return false end
			LV.lastUpgradeAt = now

			local cand = pickBestWeaponUpgrade(eq, myLevel)
			if not cand then return false end

			local rem = LS.getRemotes()
			local inv = LS.ps("InventoryState")
			if not (rem and inv) then return false end
			local abortFn = function() return (not S.level.enabled) or isGuardPaused() end

			if cand.mode == "craft" and rem.LifeSkillRequest then
				LV.status = "Auto Craft Weapon"
				LV.targetText = tostring(cand.def.name or cand.itemId)
				local hrp = getHRP()
				if hrp and (cand.forgeCF.Position - hrp.Position).Magnitude > 10 then
					moveToCFrame(cand.forgeCF + Vector3.new(0, 1.5, 4), nil, abortFn)
				end
				hrp = getHRP()
				if not hrp or (cand.forgeCF.Position - hrp.Position).Magnitude > 16 then
					LV.upgradeFailUntil = os.clock() + 30
					return false
				end
				if abortFn() or not isAliveEpoch() or not S.level.allowGearChanges or hasItemIdInInv(inv, cand.itemId) then return false end
				if cand.fuelItem then
					pcall(rem.LifeSkillRequest.FireServer, rem.LifeSkillRequest, "AddFuel", cand.fuelItem, 1)
					task.wait(0.35)
				end
				local ch = getChar()
				local shMod = LS.shared("Sheathe")
				if ch and rem.CombatRequest and shMod and type(shMod.isSheathed) == "function" then
					local okSh, isSh = pcall(shMod.isSheathed, ch)
					if okSh and isSh == false then
						pcall(rem.CombatRequest.FireServer, rem.CombatRequest, "Sheathe", true)
						task.wait(0.35)
					end
				end
				local fdata = LS.shared("ForgeData")
				local barCF = nil
				if fdata and type(fdata.barFor) == "function" then
					local okB, b = pcall(fdata.barFor, cand.forge, hrp.Position)
					if okB then barCF = b end
				end
				if abortFn() or not isAliveEpoch() or not S.level.allowGearChanges or hasItemIdInInv(inv, cand.itemId) then return false end
				pcall(rem.LifeSkillRequest.FireServer, rem.LifeSkillRequest, "Craft", cand.recipe.id, 1, barCF)
				local deadline = os.clock() + 6.5
				while os.clock() < deadline and isAliveEpoch() and S.level.enabled do
					if hasItemIdInInv(inv, cand.itemId) then break end
					task.wait(0.25)
				end
				if hasItemIdInInv(inv, cand.itemId) then
					tryAutoEquipBetterGear(os.clock(), myLevel, true)
					local eqWait = os.clock() + 1.2
					while os.clock() < eqWait and isAliveEpoch() do
						local curEq = getEquippedWeapon()
						if curEq and curEq.item.id == cand.itemId then break end
						task.wait(0.08)
					end
					local equipped = getEquippedWeapon()
					local label = equipped and equipped.item.id == cand.itemId and "Equipped: " or "In inventory: "
					notify("Auto Upgrade", label .. tostring(cand.def.name or cand.itemId), 3.5)
					return true
				end
				LV.upgradeFailUntil = math.huge
				notify("Gear", "Upgrade unconfirmed; check inventory. No automatic retry.", 4)
				return false
			elseif cand.mode == "buy" and rem.InventoryRequest then
				LV.status = "Auto Buy Weapon"
				LV.targetText = ("%s (%d Col)"):format(tostring(cand.def.name or cand.itemId), cand.price)
				if not glideToNPC(cand.npcId, abortFn) then
					LV.upgradeFailUntil = os.clock() + 30
					return false
				end
				if abortFn() or not isAliveEpoch() or not S.level.allowGearChanges or hasItemIdInInv(inv, cand.itemId) then return false end
				pcall(rem.InventoryRequest.FireServer, rem.InventoryRequest, "Buy", cand.shopId, cand.itemId)
				local deadline = os.clock() + 2.2
				while os.clock() < deadline and isAliveEpoch() and S.level.enabled do
					if hasItemIdInInv(inv, cand.itemId) then break end
					task.wait(0.15)
				end
				if hasItemIdInInv(inv, cand.itemId) then
					tryAutoEquipBetterGear(os.clock(), myLevel, true)
					local eqWait = os.clock() + 1.2
					while os.clock() < eqWait and isAliveEpoch() do
						local curEq = getEquippedWeapon()
						if curEq and curEq.item.id == cand.itemId then break end
						task.wait(0.08)
					end
					local equipped = getEquippedWeapon()
					local label = equipped and equipped.item.id == cand.itemId and "Equipped: " or "In inventory: "
					notify("Auto Upgrade", label .. tostring(cand.def.name or cand.itemId), 3.5)
					return true
				end
				LV.upgradeFailUntil = math.huge
				notify("Gear", "Upgrade unconfirmed; check inventory. No automatic retry.", 4)
				return false
			end
			return false
		end

		local NEVER_SELL_IDS = {
			GrilledCarp = true,
			LifeCrystal = true,
			HealingCrystal = true,
			HealingPotion = true,
			HealingPotion2 = true,
			PotentHealingPotion = true,
			PotentHealingPotion2 = true,
			Coal = true,
			-- Tame foods & rare drops
			BoarSkewer = true,
			Marigold = true,
			Peanuts = true,
			Aloe = true,
			TrembleShortcake = true,
			MothWings = true,
			HoardedAcorns = true,
			TreeSap = true,
			RagoutRabbitMeat = true,
		}
		local MAX_JUNK_UNIT_SELL = 35 -- Never auto-sell rare/boss materials worth > 35 Col each

		local function buildQuestKeepSet()
			local keep = {}
			local qs = LS.ps("QuestState")
			local qd = LS.shared("QuestData")
			if not (qs and type(qs.quests) == "table" and type(qd) == "table") then return nil end
			for qId, q in pairs(qs.quests) do
				if type(q) ~= "table" or type(q.state) ~= "string" then return nil end
				if q.state == "active" or q.state == "ready" or q.state == "available" then
					local def = qd[qId]
					if type(def) ~= "table" or type(def.objectives) ~= "table" then return nil end
					for _, objective in pairs(def.objectives) do
						if type(objective) ~= "table" then return nil end
						if objective.item then keep[objective.item] = true end
					end
				end
			end
			return keep
		end

		local function isRawFishItem(itemId, def)
			if type(def) == "table" and (def.kind == "Fish" or def.icon == "fish" or def.fish == true or def.cookable == true) then
				return true
			end
			local low = tostring(itemId or ""):lower()
			return low:find("perch", 1, true) ~= nil
				or low:find("minnow", 1, true) ~= nil
				or low:find("trout", 1, true) ~= nil
				or low:find("salmon", 1, true) ~= nil
				or low:find("carp", 1, true) ~= nil
				or low:find("bass", 1, true) ~= nil
		end

		local function isProtectedMaterial(itemId, def)
			if NEVER_SELL_IDS[itemId] or type(def) ~= "table" then return true end
			if def.bound or def.memory or def.memoryId or def.skillId or def.tier == "Z" or def.slot == "Cape" then return true end
			if def.kind ~= "Material" and def.kind ~= "Fish" and def.kind ~= "Junk" then return true end
			local label = (itemId .. " " .. tostring(def.name or "")):lower()
			if label:find("memor", 1, true) or label:find("draught", 1, true)
				or label:find("pouch", 1, true) or label:find("cape", 1, true) then return true end
			local low = tostring(itemId or ""):lower()
			if low:find("ore", 1, true) or low:find("ingot", 1, true) or low:find("crystal", 1, true)
				or low:find("potion", 1, true) or low:find("shard", 1, true) or low:find("essence", 1, true)
				or low:find("scroll", 1, true) or low:find("key", 1, true) or low:find("recipe", 1, true)
				or low:find("blueprint", 1, true) or low:find("pickaxe", 1, true) or low:find("rod", 1, true)
				or low:find("memory", 1, true) or low:find("tome", 1, true) or low:find("relic", 1, true)
				or low:find("trophy", 1, true) or low:find("heart", 1, true) then
				return true
			end
			if type(def) == "table" then
				local k = tostring(def.kind or "")
				if k == "Tool" or k == "Armor" or k == "Accessory" or k == "Potion" or k == "Crystal" or k == "Key"
					or k == "Familiar" or k == "Mount" then
					return true
				end
				if def.soulbound == true then
					return true
				end
				local rar = tostring(def.rarity or ""):lower()
				if rar ~= "" and rar ~= "common" then
					return true
				end
				if (k == "Weapon" or def.slot == "Weapon") and itemId ~= "BrokenSword" then
					return true
				end
				if def.life or def.revive or def.crystal then
					return true
				end
				-- Keep real healing food/consumables, but allow selling CharredMess junk
				if itemId ~= "CharredMess" and (def.heal or def.hp or def.restore or def.buff or k == "Food" or k == "Consumable") then
					return true
				end
				-- Protect high-value rare/boss materials (ItemData has no rarity field; rare drops have high sell prices)
				local unitVal = tonumber(def.sell) or tonumber(def.sellPrice) or math.floor((tonumber(def.value) or tonumber(def.price) or 0) * 0.5)
				if unitVal > MAX_JUNK_UNIT_SELL then
					return true
				end
			end
			return false
		end

		local function countHealingPotions(inv)
			if not (inv and type(inv.items) == "table") then return 0 end
			local idata = LS.shared("ItemData")
			local itemsDef = idata and idata.Items or {}
			local total = 0
			for _, it in ipairs(inv.items) do
				if type(it) == "table" and type(it.id) == "string" then
					local id = it.id
					local def = itemsDef[id]
					local isPot = (id == "HealingPotion" or id == "HealingPotion2" or id == "PotentHealingPotion" or id == "PotentHealingPotion2")
					if (not isPot) and type(def) == "table" and def.kind == "Potion" and (tonumber(def.heal) or tonumber(def.hp) or 0) > 0 then
						isPot = true
					end
					if isPot then
						total = total + (tonumber(it.count) or tonumber(it.qty) or 1)
					end
				end
			end
			return total
		end

		local function isSingleItem(item)
			return (item.count == nil or tonumber(item.count) == 1)
				and (item.qty == nil or tonumber(item.qty) == 1)
				and (item.count ~= nil or item.qty ~= nil)
		end

		-- Low sell value alone is not evidence of junk. Never expand this list for a shortfall.
		local disposable = { WaterloggedBoot = true, CharredMess = true }
		function GearMaint.getSafeSellables(inv)
			local list, total = {}, 0
			local idata = LS.shared("ItemData")
			if not (inv and type(inv.items) == "table" and type(inv.isEquipped) == "function"
				and idata and type(idata.Items) == "table") then return list, 0 end
			local keep = buildQuestKeepSet()
			if not keep then return list, 0 end
			for _, item in ipairs(inv.items) do
				if type(item) == "table" and disposable[item.id] and item.uid and not keep[item.id]
					and not item.locked and not item.favorite and not item.bound and not item.equipped
					and not item.memoryId and not item.tier and item.mark == nil and isSingleItem(item) then
					local def = idata.Items[item.id]
					local value = type(def) == "table" and tonumber(def.sell)
					if value and value > 0 and value <= MAX_JUNK_UNIT_SELL and not def.slot
						and not isRawFishItem(item.id, def) and not isProtectedMaterial(item.id, def) then
						local checked, equipped = pcall(inv.isEquipped, item.uid)
						if checked and equipped == false then
							-- Copy primitive values, not the mutable inventory entry.
							list[#list + 1] = { uid = item.uid, id = item.id, unitVal = value }
							total = total + value
						end
					end
				end
			end
			table.sort(list, function(a, b) return a.unitVal < b.unitVal end)
			return list, total
		end

		function GearMaint.sellAtShop(shopId, npcId, targetCol, abortFn)
			local rem = LS.getRemotes()
			local inv = LS.ps("InventoryState")
			if not (rem and rem.InventoryRequest and inv) then
				return false, tonumber(LocalPlayer:GetAttribute("Col")) or 0
			end
			local curCol = tonumber(LocalPlayer:GetAttribute("Col")) or 0
			if curCol >= targetCol then
				return true, curCol
			end

			if LV.sellUnconfirmed or S.level.autoSellForRestock ~= true or S.level.autoRestock ~= true then return false, curCol end
			local list = GearMaint.getSafeSellables(inv)
			if #list == 0 then
				return false, curCol
			end

			LV.status = "Auto Sell Junk"
			local startCol = curCol
			local soldStacks = 0
			-- Revalidate after every yield. Never resend an unconfirmed sale.
			for _, entry in ipairs(list) do
				if not isAliveEpoch() or not S.level.enabled or not S.level.autoRestock or S.level.autoSellForRestock ~= true
					or (type(abortFn) == "function" and abortFn()) then break end
				curCol = tonumber(LocalPlayer:GetAttribute("Col"))
				if not curCol or curCol >= targetCol then break end
				local eligible = false
				for _, fresh in ipairs(GearMaint.getSafeSellables(inv)) do
					if fresh.uid == entry.uid and fresh.id == entry.id and fresh.unitVal == entry.unitVal then
						eligible = true
						break
					end
				end
				if eligible then
					local ok = pcall(rem.InventoryRequest.FireServer, rem.InventoryRequest, "Sell", shopId, entry.uid)
					if not ok then break end
					local deadline = os.clock() + 1.5
					local confirmed = false
					repeat
						task.wait(0.12)
						if not isAliveEpoch() or not S.level.enabled or not S.level.autoRestock or S.level.autoSellForRestock ~= true then break end
						local present = false
						if type(inv.items) ~= "table" then break end
						for _, it in ipairs(inv.items) do
							if it.uid == entry.uid then present = true; break end
						end
						confirmed = not present and (tonumber(LocalPlayer:GetAttribute("Col")) or 0) > curCol
					until confirmed or os.clock() >= deadline
					if not confirmed then
						LV.sellUnconfirmed = true
						notify("Auto Sell", "Sale unconfirmed. Further sales paused for this session.", 4)
						break
					end
					soldStacks = soldStacks + 1
				end
			end

			local finalCol = tonumber(LocalPlayer:GetAttribute("Col")) or 0
			local earned = math.max(0, finalCol - startCol)
			if soldStacks > 0 then
				LV.lastSellAt = os.clock()
				notify("Auto Sell", ("Sold %d junk stacks (+%d Col)"):format(soldStacks, earned), 3.0)
			end
			return soldStacks > 0, finalCol
		end

		local function findNearestPotionShop()
			local sdata = LS.shared("ShopData")
			local idata = LS.shared("ItemData")
			if type(sdata) ~= "table" then return nil end
			local defPot = idata and type(idata.Items) == "table" and idata.Items.HealingPotion
			local defaultPrice = (defPot and (tonumber(defPot.price) or tonumber(defPot.cost))) or 80

			local foundShopId, foundPrice = nil, defaultPrice
			local npcId, _, npcDef = findNearestFloorNPC(function(_, nDef)
				local sid = nDef.shop
				if type(sid) ~= "string" then return false end
				local shop = sdata[sid]
				if type(shop) ~= "table" or type(shop.stock) ~= "table" then return false end
				for _, entry in ipairs(shop.stock) do
					local eid = type(entry) == "table" and entry.id or entry
					if eid == "HealingPotion" then
						return true
					end
				end
				return false
			end)
			if not (npcId and npcDef and type(npcDef.shop) == "string") then
				return nil
			end
			foundShopId = npcDef.shop
			local shop = sdata[foundShopId]
			if type(shop) == "table" and type(shop.stock) == "table" then
				for _, entry in ipairs(shop.stock) do
					if type(entry) == "table" and entry.id == "HealingPotion" and tonumber(entry.price) then
						foundPrice = tonumber(entry.price)
						break
					end
				end
			end
			return npcId, foundShopId, foundPrice
		end

		function GearMaint.tryRestockPotions(now)
			if S.level.autoRestock ~= true then
				return false
			end
			if now < (LV.potBuyFailUntil or 0) or (now - (LV.lastPotBuyAt or 0)) < 10.0 then
				return false
			end
			if (now - (LV.lastPotCheckAt or 0)) < 2.0 then
				return false
			end
			LV.lastPotCheckAt = now
			if ClientCtx.isPlayerInCombat and ClientCtx.isPlayerInCombat() then
				return false
			end
			local inv = LS.ps("InventoryState")
			local rem = LS.getRemotes()
			if not (inv and rem and rem.InventoryRequest) then
				return false
			end

			local curPots = countHealingPotions(inv)
			local triggerAt = math.max(0, math.floor(tonumber(S.level.restockWhen) or 1))
			local TARGET_POTS = math.max(triggerAt + 1, math.floor(tonumber(S.level.restockTarget) or 5))
			if curPots > triggerAt then
				return false
			end
			local needPots = math.max(1, TARGET_POTS - curPots)

			local npcId, shopId, price = findNearestPotionShop()
			if not (npcId and shopId and price and price > 0) then
				LV.potBuyFailUntil = now + 60
				return false
			end

			local col = tonumber(LocalPlayer:GetAttribute("Col")) or 0
			if col < price then
				if S.level.autoSellForRestock ~= true then
					LV.potBuyFailUntil = now + 45
					return false
				end
				local _, estTotal = GearMaint.getSafeSellables(inv)
				if (col + estTotal) < price then
					LV.potBuyFailUntil = now + 45
					return false
				end
			end

			LV.lastPotBuyAt = now
			LV.status = "Auto Restock"
			LV.targetText = ("Healing Potion (%d/%d)"):format(curPots, TARGET_POTS)
			local abortFn = function() return (not S.level.enabled) or isGuardPaused() end
			if not glideToNPC(npcId, abortFn) then
				LV.potBuyFailUntil = os.clock() + 25
				return false
			end

			-- If Col is short for full restock, liquidate safe junk/drops at this shop first
			col = tonumber(LocalPlayer:GetAttribute("Col")) or 0
			local desiredCol = needPots * price
			if col < desiredCol and S.level.autoSellForRestock == true then
				_, col = GearMaint.sellAtShop(shopId, npcId, desiredCol, abortFn)
			end

			local canBuy = math.min(needPots, math.floor(col / price))
			if canBuy <= 0 then
				LV.potBuyFailUntil = os.clock() + 45
				return false
			end

			LV.status = "Auto Restock"
			local bought = 0
			for i = 1, canBuy do
				if (not isAliveEpoch()) or (not S.level.enabled) or isGuardPaused() then break end
				if not S.level.autoRestock then break end
				local before = countHealingPotions(inv)
				LV.targetText = ("Buying Potion %d/%d (%d Col)"):format(i, canBuy, price)
				pcall(rem.InventoryRequest.FireServer, rem.InventoryRequest, "Buy", shopId, "HealingPotion")
				local d1 = os.clock() + 1.4
				while os.clock() < d1 and isAliveEpoch() and S.level.enabled do
					if countHealingPotions(inv) > before then break end
					task.wait(0.12)
				end
				if countHealingPotions(inv) > before then
					bought = bought + 1
					task.wait(0.16)
				else
					LV.potBuyFailUntil = math.huge
					notify("Restock", "Purchase unconfirmed; check inventory. No automatic retry.", 4)
					return false
				end
			end

			if bought > 0 then
				notify("Auto Restock", ("Bought %dx Healing Potion (stock: %d)"):format(bought, countHealingPotions(inv)), 3.5)
				return true
			end
			LV.potBuyFailUntil = os.clock() + 45
			return false
		end

		function GearMaint.tryRepairWeapon(now)
			if S.level.allowGearChanges ~= true then return false end
			if now < (LV.repairFailUntil or 0) or (now - (LV.lastRepairAt or 0)) < 8.0 then
				return false
			end
			if (now - (LV.lastRepairCheckAt or 0)) < 2.0 then
				return false
			end
			LV.lastRepairCheckAt = now
			local eq = getEquippedWeapon()
			if not eq or eq.maxDur <= 0 then return false end
			local scfg = LS.shared("SmithConfig")
			local warnRatio = (scfg and tonumber(scfg.WornWarning)) or 0.20
			if eq.ratio > warnRatio then return false end

			local missing = math.max(0, eq.maxDur - eq.curDur)
			if missing <= 0 then return false end
			local cost = missing
			if scfg and type(scfg.repairCost) == "function" then
				local okC, c = pcall(scfg.repairCost, missing)
				if okC and type(c) == "number" then cost = c end
			end
			local sskills = LS.shared("StatSkills")
			if cost > 0 and sskills and type(sskills.has) == "function" then
				local okT, hasThrift = pcall(sskills.has, LocalPlayer, "Thrift")
				if okT and hasThrift and type(sskills.Thrift) == "table" and tonumber(sskills.Thrift.repair) then
					cost = math.max(1, math.ceil(cost * tonumber(sskills.Thrift.repair)))
				end
			end
			local col = tonumber(LocalPlayer:GetAttribute("Col")) or 0
			local abortFn = function() return (not S.level.enabled) or isGuardPaused() end
			if cost <= 0 then return false end
			-- Restock permission never authorizes selling items to fund repairs.
			if col < cost then return false end

			local rem = LS.getRemotes()
			if not (rem and rem.SmithRequest) then return false end
			local npcId = findNearestFloorNPC(function(_, npcDef)
				return npcDef.smith == true
			end)
			if not npcId then return false end

			LV.lastRepairAt = now
			LV.status = "Auto Repair"
			LV.targetText = ("%s (%d/%d)"):format(tostring(eq.def.name or eq.item.id), eq.curDur, eq.maxDur)
			if not glideToNPC(npcId, abortFn) then
				LV.repairFailUntil = os.clock() + 30
				return false
			end

			local current = getEquippedWeapon()
			if abortFn() or not isAliveEpoch() or not S.level.allowGearChanges or not current
				or current.item.uid ~= eq.item.uid or current.curDur ~= eq.curDur then return false end
			local oldDur = eq.curDur
			pcall(rem.SmithRequest.FireServer, rem.SmithRequest, "Repair", eq.item.uid)
			local function isRepaired()
				local nowEq = getEquippedWeapon()
				return nowEq ~= nil and nowEq.item.uid == eq.item.uid and nowEq.curDur > oldDur
			end
			local deadline = os.clock() + 2.2
			while os.clock() < deadline and isAliveEpoch() and S.level.enabled do
				if isRepaired() then break end
				task.wait(0.15)
			end
			if isRepaired() then
				notify("Auto Repair", ("Repaired %s (%d Col)"):format(tostring(eq.def.name or eq.item.id), cost), 3.5)
				return true
			end
			LV.repairFailUntil = math.huge
			notify("Repair", "Repair unconfirmed; check weapon. No automatic retry.", 4)
			return false
		end
	end

	-- Built-in: Auto travel to next unlocked floor when current floor mobs are outleveled by >= 3 levels
	local function tryAutoAdvanceFloor(now, myLevel, maxFloorMobLvl)
		if (now - LV.lastFloorCheckAt) < 15 then return false end
		LV.lastFloorCheckAt = now
		if type(maxFloorMobLvl) ~= "number" or myLevel < (maxFloorMobLvl + 3) then return false end

		local curFloor = getCurrentFloor()
		local nextFloor = curFloor + 1
		local visitedStr = tostring(LocalPlayer:GetAttribute("VisitedFloors") or "")
		local unlocked = false
		for tok in visitedStr:gmatch("%d+") do
			if tonumber(tok) == nextFloor then unlocked = true; break end
		end
		if not unlocked then return false end

		local fd = LS.shared("FloorData")
		if fd and type(fd.Floors) == "table" then
			local fDef = fd.Floors[nextFloor] or fd.Floors[tostring(nextFloor)]
			if not fDef or fDef.closed == true or fDef.hidden == true then return false end
		end

		local rem = LS.getRemotes()
		if rem and rem.GateRequest then
			LV.status = "Traveling -> Floor " .. tostring(nextFloor)
			LV.targetText = "Outleveled Floor " .. tostring(curFloor)
			notify("Auto Leveling", "Outleveled Floor " .. curFloor .. " — traveling to Floor " .. nextFloor .. "...", 3.5)
			pcall(rem.GateRequest.FireServer, rem.GateRequest, "Travel", nextFloor)
			task.wait(2)
			return true
		end
		return false
	end

	-- Find an active uncompleted Daily Board combat contract whose target mob is safe on this floor
	local function pickActiveDailyMob(myLevel)
		local ds = LV.dailyState
		if type(ds) ~= "table" or type(ds.offers) ~= "table" then return nil end
		local md = LS.shared("MobData") or {}
		local maxLvl = myLevel + (tonumber(S.level.maxMobDelta) or 1)
		for _, offer in ipairs(ds.offers) do
			if type(offer) == "table" and offer.taken and not offer.claimed and (tonumber(offer.have) or 0) < (tonumber(offer.count) or 1) then
				if offer.kind == "kill" and type(offer.mob) == "string"
					and (not SKIP_DANGEROUS_LEVEL_MOBS[offer.mob])
					and (not SKIP_NONMAIN_LEVEL_MOBS[offer.mob]) then
					local mInfo = md[offer.mob]
					local mLvl = (mInfo and tonumber(mInfo.level)) or 1
					local isBoss = isAnyBossInfo(mInfo)
					if mLvl <= maxLvl and ((not isBoss) or S.level.includeBosses) then
						local zcf, zName = getSpawnZoneForMob(offer.mob, maxLvl)
						local live = findFreshMobById(offer.mob, os.clock(), true, nil, nil, maxLvl)
						if zcf or live then
							return offer.mob, offer.have, offer.count, zcf, zName, live
						end
					end
				end
			end
		end
		return nil
	end

	-- Net XP is measured against one baseline. Split Level/XP updates cannot double-count.
	local function cumulativeXp(level, xp)
		if not level or level % 1 ~= 0 or level < 1 or level > 40 then return nil end
		if not xp or xp < 0 or xp % 1 ~= 0 or xp >= 144 * level * level then return nil end
		local n = level - 1
		return 24 * n * (n + 1) * (2 * n + 1) + xp
	end

	local function syncXpTelemetry(now)
		if not S.level.enabled or LV.startTime <= 0 then return end
		local level = tonumber(LocalPlayer:GetAttribute("Level"))
		local absolute = cumulativeXp(level, tonumber(LocalPlayer:GetAttribute("XP")))
		if not absolute then return end
		if LV.xpBaseline == nil or level < LV.startLevel + LV.levelsGained then
			LV.startLevel, LV.startTime, LV.xpBaseline = level, now, absolute
		end
		LV.totalXpGained = absolute - LV.xpBaseline
		LV.levelsGained = level - LV.startLevel
		LV.xpPerHour = math.floor(LV.totalXpGained * 3600 / math.max(1, now - LV.startTime))
	end

	-- Listen to DailyEvent for built-in Daily Board streak & contract auto-claim
	task.spawn(function()
		local rem = LS.getRemotes()
		local de = rem and rem.DailyEvent
		if not de then return end
		regConn(de.OnClientEvent:Connect(function(_, payload)
			if not isAliveEpoch() or type(payload) ~= "table" then return end
			LV.dailyState = payload
		end))
	end)

	local function resetLevelSession()
		LV.startLevel = getPlayerLevel()
		LV.startTime = os.clock()
		LV.totalXpGained = 0
		LV.xpPerHour = 0
		LV.levelsGained = 0
		LV.xpBaseline = nil
		syncXpTelemetry(LV.startTime)
		LV.retreating = false
		LV.committedQuestId = nil
		LV.committedIsMain = false
		LV.committedSince = 0
		LV._decCache = nil
		table.clear(LV.minibossCheckAt)
		local rem = LS.getRemotes()
		if rem and rem.DailyRequest then
			pcall(rem.DailyRequest.FireServer, rem.DailyRequest, "State")
		end
	end
	ClientCtx.resetLevelSession = resetLevelSession

	local function tryAutoSpendStats(now)
		local build = S.level.statBuild
		if not build or build == "Off" then return end
		if (now - LV.lastStatAt) < 1.5 then return end
		local pts = tonumber(LocalPlayer:GetAttribute("StatPoints")) or 0
		if pts <= 0 then return end

		local rem = LS.getRemotes()
		local pr = rem and rem.ProfileRequest
		if not pr then return end

		local sd = LS.shared("StatData")
		local trait = LocalPlayer:GetAttribute("Trait")
		local openAll = LocalPlayer:GetAttribute("StatsOpen") == true
		local function getCap(statId)
			if sd and type(sd.capOf) == "function" then
				local ok, c = pcall(sd.capOf, statId, trait, openAll)
				if ok and type(c) == "number" then return c end
			end
			return (sd and tonumber(sd.Cap)) or 75
		end
		local function getRoom(statId)
			local cur = tonumber(LocalPlayer:GetAttribute("Stat" .. statId)) or 0
			return math.max(0, getCap(statId) - cur), cur
		end

		local TRAIT_STAT_PLANS = {
			Warrior         = { { "Prowess", 50 }, { "Agility", 25 }, { "Prowess", 100 }, { "Survival", 25 }, { "Intelligence", 75 } },
			Rogue           = { { "Agility", 25 }, { "Prowess", 25 }, { "Agility", 50 }, { "Prowess", 50 }, { "Agility", 100 }, { "Prowess", 75 } },
			Survivalist     = { { "Prowess", 25 }, { "Survival", 25 }, { "Prowess", 50 }, { "Survival", 100 }, { "Agility", 25 } },
			Leader          = { { "Prowess", 25 }, { "Command", 25 }, { "Command", 50 }, { "Prowess", 50 }, { "Command", 100 } },
			Scholar         = { { "Prowess", 25 }, { "Intelligence", 25 }, { "Prowess", 50 }, { "Intelligence", 75 }, { "Intelligence", 100 } },
			Blacksmith      = { { "Prowess", 25 }, { "Smithing", 25 }, { "Smithing", 50 }, { "Smithing", 100 }, { "Prowess", 50 } },
			Alchemist       = { { "Prowess", 25 }, { "Brewing", 25 }, { "Brewing", 75 }, { "Brewing", 100 }, { "Prowess", 50 } },
			Beasttamer      = { { "Taming", 25 }, { "Prowess", 25 }, { "Taming", 50 }, { "Taming", 100 }, { "Prowess", 50 } },
			JackOfAllTrades = { { "Prowess", 25 }, { "Agility", 25 }, { "Prowess", 50 }, { "Survival", 25 }, { "Prowess", 75 }, { "Agility", 50 }, { "Intelligence", 50 } },
		}

		local alloc = {}
		if build == "Smart (Auto Trait)" then
			local plan = TRAIT_STAT_PLANS[tostring(trait or "")] or TRAIT_STAT_PLANS.JackOfAllTrades
			local remPts = pts
			local spent = {}
			for _, step in ipairs(plan) do
				if remPts <= 0 then break end
				local stId, goal = step[1], step[2]
				local room, cur = getRoom(stId)
				local curEff = cur + (spent[stId] or 0)
				local roomEff = math.max(0, room - (spent[stId] or 0))
				local need = math.max(0, math.min(goal, cur + room) - curEff)
				local give = math.min(remPts, roomEff, need)
				if give > 0 then
					alloc[stId] = (alloc[stId] or 0) + give
					spent[stId] = (spent[stId] or 0) + give
					remPts = remPts - give
				end
			end
			-- Spillover after plan complete: invest into trait's primary stat or Prowess
			if remPts > 0 then
				local fallbackOrder = { "Prowess", "Agility", "Survival", "Intelligence" }
				for _, stId in ipairs(fallbackOrder) do
					if remPts <= 0 then break end
					local room = math.max(0, (select(1, getRoom(stId))) - (spent[stId] or 0))
					local give = math.min(remPts, room)
					if give > 0 then
						alloc[stId] = (alloc[stId] or 0) + give
						spent[stId] = (spent[stId] or 0) + give
						remPts = remPts - give
					end
				end
			end
		elseif build == "Balanced (Prowess+Survival)" then
			local rP, cP = getRoom("Prowess")
			local rS, cS = getRoom("Survival")
			local remPts = pts
			while remPts > 0 and (rP > 0 or rS > 0) do
				if rP > 0 and (rS <= 0 or cP <= cS) then
					alloc.Prowess = (alloc.Prowess or 0) + 1
					rP, cP, remPts = rP - 1, cP + 1, remPts - 1
				elseif rS > 0 then
					alloc.Survival = (alloc.Survival or 0) + 1
					rS, cS, remPts = rS - 1, cS + 1, remPts - 1
				else
					break
				end
			end
		else
			local room = getRoom(build)
			local give = math.min(pts, room)
			if give > 0 then alloc[build] = give end
		end

		if next(alloc) then
			LV.lastStatAt = now
			pcall(pr.FireServer, pr, "Stats", alloc)
		end
	end

	local function tryUseHealPotionNow(now)
		if (now - LV.lastPotAt) < 2.2 then return false end
		if type(ClientCtx.useBestHealConsumable) == "function" then
			local ch = getChar()
			local hum = getHum(ch)
			local hpPct = (hum and hum.MaxHealth > 0) and ((hum.Health / hum.MaxHealth) * 100) or 50
			local used = ClientCtx.useBestHealConsumable(hpPct)
			if used then
				LV.lastPotAt = now
				return true
			end
			return false
		end
		return false
	end

	local function tryProcessDailyBoard(now, myLevel)
		local rem = LS.getRemotes()
		local dr = rem and rem.DailyRequest
		if not dr then return false end
		if not LV.dailyState then
			if (now - LV.lastDailyReq) >= 8 then
				LV.lastDailyReq = now
				pcall(dr.FireServer, dr, "State")
			end
			return false
		end
		if (now - LV.lastDailyAt) < 3.0 then return false end

		local ds = LV.dailyState
		if ds.streakClaimed == false then
			LV.lastDailyAt = now
			pcall(dr.FireServer, dr, "Streak")
			return false
		end
		if type(ds.offers) == "table" then
			for idx, offer in ipairs(ds.offers) do
				if type(offer) == "table" and offer.taken and not offer.claimed and (tonumber(offer.have) or 0) >= (tonumber(offer.count) or 1) then
					LV.lastDailyAt = now
					pcall(dr.FireServer, dr, "Claim", idx)
					return false
				end
			end
			-- If player has free daily slots and a DailyBoard is on this floor, take matching combat contracts
			local taken = tonumber(ds.taken) or 0
			local perDay = tonumber(ds.perDay) or 3
			if taken < perDay then
				local md = LS.shared("MobData") or {}
				local maxLvl = myLevel + (tonumber(S.level.maxMobDelta) or 1)
				local wantIdx = nil
				for idx, offer in ipairs(ds.offers) do
					if type(offer) == "table" and not offer.taken and not offer.claimed then
						local mobId = offer.mob
						local mInfo = mobId and md[mobId]
						local mobBlocked = type(mobId) == "string" and (SKIP_DANGEROUS_LEVEL_MOBS[mobId] or SKIP_NONMAIN_LEVEL_MOBS[mobId])
						local lbl = tostring(offer.label or offer.text or ""):lower()
						if (not mobBlocked) and (lbl:find("beetle", 1, true) or lbl:find("trembling ox", 1, true) or lbl:find("bear", 1, true) or lbl:find("mountain ram", 1, true) or lbl:find("rams", 1, true) or lbl:find("sheep", 1, true) or lbl:find("wool", 1, true)) then
							mobBlocked = true
						end
						local isBoss = isAnyBossInfo(mInfo)
						local okKind = (not mobBlocked) and ((not isBoss) or S.level.includeBosses) and (
							(offer.kind == "hunt") or (offer.kind == "kill" and (not mInfo or (tonumber(mInfo.level) or 1) <= maxLvl))
						)
						if okKind then
							wantIdx = idx
							break
						end
					end
				end
				if wantIdx then
					local board = CollectionService:GetTagged("DailyBoard")[1]
					local hrp = getHRP()
					if board and board:IsA("PVInstance") and hrp then
						local bcf = board:GetPivot()
						local bDist = (bcf.Position - hrp.Position).Magnitude
						-- Do not yank the player across the map mid-quest; detour to DailyBoard when nearby (<=160m) or between quests
						if bDist <= 160 or not LV.committedQuestId then
							if bDist > 14 then
								LV.status = "Daily Board"
								LV.targetText = "Taking Daily Contract"
								moveToCFrame(bcf * CFrame.new(0, 2, -5), nil, function()
									return (not S.level.enabled) or isGuardPaused()
								end)
							end
							hrp = getHRP()
							if hrp and (bcf.Position - hrp.Position).Magnitude <= 18 then
								LV.lastDailyAt = now
								pcall(dr.FireServer, dr, "Take", wantIdx)
								task.wait(0.35)
								return true
							end
						end
					end
				end
			end
		end
		return false
	end

	local function countQuestItemInInv(itemId, invOpt)
		local inv = invOpt or LS.ps("InventoryState")
		local have = 0
		if type(inv) == "table" and type(inv.items) == "table" then
			for _, it in ipairs(inv.items) do
				if type(it) == "table" and (it.id == itemId or it.item == itemId) then
					have = have + (tonumber(it.count) or tonumber(it.qty) or 1)
				end
			end
		elseif type(inv) == "table" and type(inv[itemId]) == "number" then
			have = inv[itemId]
		end
		return have
	end

	local function getObjectiveProgress(qState, def)
		local obj, idx = getIncompleteObjective(qState, def)
		if not obj then return nil, 0, 0, 1 end
		local counts = (type(qState) == "table" and type(qState.counts) == "table") and qState.counts or {}
		local cur = tonumber(counts[idx]) or 0
		local need = math.max(1, tonumber(obj.count) or 1)
		return obj, idx, cur, need
	end

	-- Pure deterministic XP/min Auto Leveling planner (zero magic additive hacks, ProgressionConfig-accurate XP, strict active-quest cap)
	local function selectLevelQuestDecision(ctx)
		local qs = ctx.qs
		local qd = ctx.qd
		local md = ctx.md or {}
		local curFloor = ctx.curFloor or 1
		local myLevel = ctx.myLevel or 1
		local now = ctx.now or os.clock()
		local maxMobDelta = tonumber(ctx.maxMobDelta) or 1
		local includeBosses = ctx.includeBosses == true
		local maxLvl = myLevel + maxMobDelta
		local blacklist = ctx.blacklist or {}
		local minibossCheckAt = ctx.minibossCheckAt or {}
		local myPos = ctx.myPos or Vector3.zero
		local committedId = ctx.committedQuestId
		local committedIsMain = ctx.committedIsMain == true
		local playerFaction = (type(ctx.playerFaction) == "string" and ctx.playerFaction ~= "") and ctx.playerFaction or nil

		if not (type(qs) == "table" and type(qs.quests) == "table" and type(qd) == "table") then
			return { action = "grind" }
		end

		-- Single-pass world snapshot (eliminates redundant getAllMobs/SpawnZones scans per decision tick)
		local livePosByMobId = nil
		local zonePosByMobId = nil
		local function ensureWorldMobSnapshot()
			if livePosByMobId then return end
			livePosByMobId = {}
			zonePosByMobId = {}
			local liveBestD = {}
			local skipShell = S.farm and S.farm.skipShelled
			for _, h in ipairs(getAllMobs(nil, true)) do
				if not isMobBlacklisted(h, now) and not (skipShell and h:GetAttribute("Shelled") == true) then
					local mId = getMobId(h)
					if type(mId) == "string" and mId ~= "" then
						local mcf = getMobCF(h)
						if mcf then
							local pos = mcf.Position
							local d = (pos - myPos).Magnitude
							local prevD = liveBestD[mId]
							if (not prevD) or d < prevD then
								liveBestD[mId] = d
								livePosByMobId[mId] = pos
							end
						end
					end
				end
			end
			local sz = Workspace:FindFirstChild("SpawnZones")
			if sz then
				local zoneBestD = {}
				for _, p in ipairs(sz:GetChildren()) do
					if p:IsA("BasePart") then
						local zMob = p:GetAttribute("Mob")
						if type(zMob) == "string" and zMob ~= "" then
							local pos = p.Position
							local d = (pos - myPos).Magnitude
							local prevD = zoneBestD[zMob]
							if (not prevD) or d < prevD then
								zoneBestD[zMob] = d
								zonePosByMobId[zMob] = pos
							end
						end
					end
				end
			end
		end

		local qFloorCache = {}
		local rawGetQFloor = ctx.getQuestFloor or function(qId, def) return getQuestFloor(qs, qId, def) end
		local function getQFloor(qId, def)
			local cached = qFloorCache[qId]
			if cached ~= nil then return cached end
			local fl = rawGetQFloor(qId, def)
			qFloorCache[qId] = fl
			return fl
		end

		local npcCFCache = {}
		local rawGetNpcCF = ctx.getNPCCFrame or getNPCCFrame
		local function getNpcCF(npcId)
			if type(npcId) ~= "string" then return nil end
			local cached = npcCFCache[npcId]
			if cached ~= nil then
				return cached ~= false and cached or nil
			end
			local cf = rawGetNpcCF(npcId)
			npcCFCache[npcId] = cf or false
			return cf
		end

		local invCountCache = {}
		local rawCountInvItem = ctx.countInvItem or function(itemId)
			return countQuestItemInInv(itemId, ctx.inv)
		end
		local function countInvItemFn(itemId)
			local cached = invCountCache[itemId]
			if cached ~= nil then return cached end
			local n = rawCountInvItem(itemId)
			invCountCache[itemId] = n
			return n
		end

		local isMobAliveHere
		if ctx.isMobAliveHere then
			local aliveCache = {}
			isMobAliveHere = function(mobId)
				local cached = aliveCache[mobId]
				if cached ~= nil then return cached end
				local ok = ctx.isMobAliveHere(mobId) == true
				aliveCache[mobId] = ok
				return ok
			end
		else
			isMobAliveHere = function(mobId)
				ensureWorldMobSnapshot()
				return livePosByMobId[mobId] ~= nil
			end
		end

		local getMobPosHint
		if ctx.getMobPosHint then
			local posCache = {}
			getMobPosHint = function(mobId, objOpt)
				local ak = (type(objOpt) == "table" and type(objOpt.area) == "string" and objOpt.area ~= "")
					and (tostring(mobId) .. "@" .. objOpt.area) or tostring(mobId)
				local cached = posCache[ak]
				if cached ~= nil then
					return cached ~= false and cached or nil
				end
				local p = ctx.getMobPosHint(mobId, objOpt)
				posCache[ak] = p or false
				return p
			end
		else
			getMobPosHint = function(mobId, objOpt)
				if type(objOpt) == "table" and type(objOpt.area) == "string" and objOpt.area ~= "" then
					local aPos = findNearestQuestPlace(getQuestPlaceKey(objOpt), myPos)
					if aPos then return aPos end
				end
				ensureWorldMobSnapshot()
				local pos = livePosByMobId[mobId] or zonePosByMobId[mobId] or LV.lastSeenMobPos[mobId]
				if pos then return pos end
				local qpPos = findNearestQuestPlace("kill_" .. tostring(mobId), myPos)
				if qpPos then return qpPos end
				if MAZE_MOB_FLOOR[mobId] == curFloor and type(ClientCtx.getLabyrinthEntrancePos) == "function" then
					return ClientCtx.getLabyrinthEntrancePos(curFloor, -35)
				end
				return nil
			end
		end

		local collectCache = {}
		local function resolveCollect(itemId, allowMainSub, isActive)
			local ck = tostring(itemId) .. (allowMainSub and ":1" or ":0") .. (isActive and ":1" or ":0")
			local cached = collectCache[ck]
			if cached ~= nil then
				if cached == false then return nil, 0 end
				return cached[1], cached[2]
			end
			local mId, chance
			if ctx.resolveCollectQuestMob then
				mId, chance = ctx.resolveCollectQuestMob(itemId, allowMainSub, isActive)
				if mId and (SKIP_DANGEROUS_LEVEL_MOBS[mId] or ((not allowMainSub) and SKIP_NONMAIN_LEVEL_MOBS[mId])) then
					mId, chance = nil, 0
				end
			else
				ensureWorldMobSnapshot()
				mId, chance = findBestCollectDropper(itemId, myLevel, maxMobDelta, includeBosses, allowMainSub, isActive, md, function(candMobId)
					return (zonePosByMobId[candMobId] ~= nil)
						or (livePosByMobId[candMobId] ~= nil)
						or (LV.lastSeenMobPos[candMobId] ~= nil)
						or (findNearestQuestPlace("kill_" .. tostring(candMobId), myPos) ~= nil)
						or (isActive == true)
				end)
			end
			if mId then
				collectCache[ck] = { mId, chance or 0 }
				return mId, chance or 0
			else
				collectCache[ck] = false
				return nil, 0
			end
		end

		local function toVec3(pos)
			if pos == nil then return nil end
			if type(pos) == "table" and pos.Position then pos = pos.Position end
			if typeof and typeof(pos) == "CFrame" then pos = pos.Position end
			return pos
		end

		local function distBetween(a, b, fallback)
			local va, vb = toVec3(a), toVec3(b)
			if not (va and vb) then return fallback or 240 end
			local ok, d = pcall(function() return (va - vb).Magnitude end)
			if ok and type(d) == "number" then return d end
			return fallback or 240
		end

		local function distToNpc(npcId)
			if type(npcId) ~= "string" then return 450 end
			local cf = getNpcCF(npcId)
			if not cf then return 450 end
			return distBetween(myPos, cf, 450)
		end

		local function isBlacklisted(qId)
			return qId ~= nil and blacklist[qId] ~= nil and now < blacklist[qId]
		end

		local function isKillMobSafe(mobId, def, allowMainSub, obj)
			if type(mobId) ~= "string" or mobId == "" then return false end
			if SKIP_DANGEROUS_LEVEL_MOBS[mobId] then return false end
			if (not allowMainSub) and SKIP_NONMAIN_LEVEL_MOBS[mobId] then return false end
			if (not allowMainSub) and (not isMobAliveHere(mobId)) and (getMobPosHint(mobId, obj) == nil) then
				return false
			end
			local mInfo = md[mobId]
			if type(mInfo) == "table" then
				local mLvl = tonumber(mInfo.level) or 1
				if isFullBossInfo(mInfo) then
					if not includeBosses then return false end
				elseif isMiniBossInfo(mInfo) then
					if not includeBosses then
						if not (allowMainSub and myLevel >= (tonumber(def.minLevel) or 1) and mLvl <= maxLvl) then
							return false
						end
					end
				end
				if mLvl > maxLvl then return false end
			end
			return true
		end

		local function pickSafeKillMob(obj, def, allowMainSub)
			if type(obj) ~= "table" then return nil end
			if type(obj.mob) == "string" and obj.mob ~= "" then
				return isKillMobSafe(obj.mob, def, allowMainSub, obj) and obj.mob or nil
			end
			if type(obj.mobs) == "table" then
				for _, mId in ipairs(obj.mobs) do
					if isKillMobSafe(mId, def, allowMainSub, obj) then
						return mId
					end
				end
			end
			return nil
		end

		local function isQuestSafe(def, qId, allowMainSub, qEntryOpt)
			if type(def) ~= "table" or type(def.objectives) ~= "table" or #def.objectives == 0 then
				return false
			end
			if HARD_BLACKLIST_QUESTS[qId] then return false end
			if isBlacklisted(qId) then return false end

			local qEntry = qEntryOpt or (qId and qs.quests[qId])
			local isActive = type(qEntry) == "table" and qEntry.state == "active"

			-- Floor 3 faction safety: never auto-accept opposing-faction or unpledged faction quests
			if type(def.faction) == "string" and def.faction ~= "" then
				if playerFaction then
					if def.faction ~= playerFaction then return false end
				elseif not isActive then
					return false
				end
			end

			local counts = (isActive and type(qEntry.counts) == "table") and qEntry.counts or nil
			for idx, obj in ipairs(def.objectives) do
				if type(obj) ~= "table" then return false end
				local need = math.max(1, tonumber(obj.count) or 1)
				local cur = (counts and tonumber(counts[idx])) or 0
				if not (isActive and cur >= need) then
					if not LEVEL_QUEST_KINDS[obj.kind] then
						return false
					end
					if obj.kind == "kill" then
						if not pickSafeKillMob(obj, def, allowMainSub) then
							return false
						end
					elseif obj.kind == "collect" then
						if type(obj.item) ~= "string" then
							return false
						end
						local remNeed = math.max(1, need - (isActive and cur or 0))
						if countInvItemFn(obj.item) < remNeed then
							if not resolveCollect(obj.item, allowMainSub, isActive) then
								return false
							end
						end
					elseif obj.kind == "deliver" and type(obj.item) == "string" then
						local remNeed = math.max(1, need - (isActive and cur or 0))
						local have = countInvItemFn(obj.item)
						if obj.given == true then
							if isActive and have <= 0 then
								return false
							end
						elseif have < remNeed then
							return false
						end
					elseif obj.kind == "gather" or obj.kind == "craft" or obj.kind == "carry" then
						if not allowMainSub then
							return false
						end
					end
				end
			end
			return true
		end

		local function getPrimaryMobForQuest(def, qState, allowMainSub)
			local isActive = type(qState) == "table" and qState.state == "active"
			local obj = isActive and getIncompleteObjective(qState, def) or (def.objectives and def.objectives[1])
			if type(obj) ~= "table" then return nil, 1.0, obj end
			if obj.kind == "kill" then
				local mId = pickSafeKillMob(obj, def, allowMainSub)
					or (type(obj.mob) == "string" and obj.mob ~= "" and obj.mob)
					or (type(obj.mobs) == "table" and obj.mobs[1])
					or nil
				return mId, 1.0, obj
			elseif obj.kind == "collect" and type(obj.item) == "string" then
				local mId, chance = resolveCollect(obj.item, allowMainSub, isActive)
				return mId, math.clamp(tonumber(chance) or 0.15, 0.03, 1.0), obj
			end
			return nil, 1.0, obj
		end

		-- Step A: Instant Turn-In for any READY quest on current floor (Main first, then highest effective XP/dist)
		local readyList = {}
		for qId, q in pairs(qs.quests) do
			local def = qd[qId]
			if type(q) == "table" and q.state == "ready" and type(def) == "table"
				and getQFloor(qId, def) == curFloor and not isBlacklisted(qId) then
				local npcId = def.turnIn or def.giver
				if type(npcId) == "string" and getNpcCF(npcId) then
					local isMain = isQuestMain(qs, qId, def)
					local effXp = calcEffectiveQuestXP(def, q, myLevel, md)
					readyList[#readyList + 1] = {
						action = "turnin",
						qId = qId,
						def = def,
						npcId = npcId,
						isMain = isMain,
						effQuestXp = effXp,
						dist = distToNpc(npcId),
					}
				end
			end
		end
		if #readyList > 0 then
			table.sort(readyList, function(a, b)
				if a.isMain ~= b.isMain then return a.isMain end
				if math.abs(a.dist - b.dist) > 15.0 then return a.dist < b.dist end
				if a.effQuestXp ~= b.effQuestXp then return a.effQuestXp > b.effQuestXp end
				return a.qId < b.qId
			end)
			return readyList[1]
		end

		-- Step B: Deterministic Main Quest chain resolver (honors HARD_BLACKLIST_QUESTS, sheep blacklist, & faction choice)
		local function resolveSubQuest(subId, mainName, depth)
			if depth > 4 or type(subId) ~= "string" then return nil end
			if HARD_BLACKLIST_QUESTS[subId] then return nil end
			local subQ = qs.quests[subId]
			local subDef = qd[subId]
			if type(subQ) ~= "table" or type(subDef) ~= "table" then return nil end
			if subQ.state == "done" or isBlacklisted(subId) then return nil end

			if subQ.state == "ready" then
				local npcId = subDef.turnIn or subDef.giver
				if type(npcId) == "string" and getNpcCF(npcId) then
					return { action = "turnin", qId = subId, def = subDef, npcId = npcId, mainName = mainName, isMain = true, prio = 3 }
				end
				return nil
			elseif subQ.state == "active" then
				if isQuestSafe(subDef, subId, true, subQ) then
					local subObj = getIncompleteObjective(subQ, subDef)
					if subObj and LEVEL_QUEST_KINDS[subObj.kind] then
						local mId = getPrimaryMobForQuest(subDef, subQ, true)
						local isMini = mId ~= nil and type(md[mId]) == "table" and md[mId].miniboss == true
						return { action = "do", qId = subId, def = subDef, qState = subQ, mainName = mainName, isMain = true, prio = 2, isMiniboss = isMini, huntMobId = mId }
					end
				end
				return nil
			elseif subQ.state == "available" then
				if (tonumber(subDef.minLevel) or 1) <= myLevel
					and isQuestSafe(subDef, subId, true, subQ)
					and type(subDef.giver) == "string" and getNpcCF(subDef.giver) then
					local mId = getPrimaryMobForQuest(subDef, subQ, true)
					local isMini = mId ~= nil and type(md[mId]) == "table" and md[mId].miniboss == true
					return { action = "accept", qId = subId, def = subDef, npcId = subDef.giver, mainName = mainName, isMain = true, prio = 1, isMiniboss = isMini, huntMobId = mId }
				end
				return nil
			elseif subQ.state == "hidden" and type(subDef.after) == "string" then
				return resolveSubQuest(subDef.after, mainName, depth + 1)
			end
			return nil
		end

		local mainQuests = {}
		for qId, q in pairs(qs.quests) do
			if type(q) == "table" and q.state == "active" then
				local def = qd[qId]
				if type(def) == "table" and isQuestMain(qs, qId, def) and getQFloor(qId, def) == curFloor then
					mainQuests[#mainQuests + 1] = { qId = qId, q = q, def = def, minLevel = tonumber(def.minLevel) or 1 }
				end
			end
		end
		table.sort(mainQuests, function(a, b)
			if a.minLevel ~= b.minLevel then return a.minLevel < b.minLevel end
			return a.qId < b.qId
		end)

		local mainStep = nil
		for _, mq in ipairs(mainQuests) do
			local qId, q, def = mq.qId, mq.q, mq.def
			local counts = (type(q.counts) == "table") and q.counts or {}
			for idx, obj in ipairs(def.objectives or {}) do
				if type(obj) == "table" then
					local need = tonumber(obj.count) or 1
					local cur = tonumber(counts[idx]) or 0
					if cur < need then
						if obj.kind == "quest" then
							local branchIds = {}
							if type(obj.quest) == "string" then branchIds[#branchIds + 1] = obj.quest end
							if type(obj.orQuest) == "string" then branchIds[#branchIds + 1] = obj.orQuest end
							if type(obj.orQuests) == "table" then
								for _, altQ in ipairs(obj.orQuests) do
									if type(altQ) == "string" then branchIds[#branchIds + 1] = altQ end
								end
							end
							local bestBranch = nil
							for _, bId in ipairs(branchIds) do
								local step = resolveSubQuest(bId, def.name or qId, 0)
								if step then
									if not bestBranch or step.prio > bestBranch.prio or (step.prio == bestBranch.prio and step.qId < bestBranch.qId) then
										bestBranch = step
									end
								end
							end
							if bestBranch then
								mainStep = bestBranch
								break
							end
						elseif obj.kind == "level" then
							if def.inOrder then break end
						elseif LEVEL_QUEST_KINDS[obj.kind] then
							if isQuestSafe(def, qId, true, q) then
								local mId = getPrimaryMobForQuest(def, q, true)
								local isMini = mId ~= nil and type(md[mId]) == "table" and md[mId].miniboss == true
								mainStep = { action = "do", qId = qId, def = def, qState = q, mainName = def.name or qId, isMain = true, isMiniboss = isMini, huntMobId = mId }
								break
							end
						end
						if def.inOrder then break end
					end
				end
			end
			if mainStep then break end
		end

		-- Step C: Active side-quest count & ground-truth per-kill synergy map (overlapping active quests + taken Daily contracts)
		local activeSideCount = 0
		local activeMobQuests = {} -- [mobId] = { { qId, perKillXp, remKills }, ... }
		local dailyPerKillByMob = {} -- [mobId] = perKillDailyXp
		local effCommittedMain = committedIsMain and (mainStep ~= nil and mainStep.qId == committedId)

		for qId, q in pairs(qs.quests) do
			local def = qd[qId]
			if type(q) == "table" and q.state == "active" and type(def) == "table"
				and getQFloor(qId, def) == curFloor and not isQuestMain(qs, qId, def) then
				local allowM = (qId == committedId and effCommittedMain)
				if not isBlacklisted(qId) and isQuestSafe(def, qId, allowM, q) then
					activeSideCount = activeSideCount + 1
					local mId, dropCh, obj = getPrimaryMobForQuest(def, q, allowM)
					if mId and type(obj) == "table" then
						local _, _, cur, need = getObjectiveProgress(q, def)
						local rem = math.max(1, need - cur)
						local expKills = (obj.kind == "collect") and (rem / math.clamp(dropCh or 0.15, 0.03, 1.0)) or rem
						local effXp = calcEffectiveQuestXP(def, q, myLevel, md)
						if effXp > 0 and expKills > 0 then
							local list = activeMobQuests[mId]
							if not list then list = {}; activeMobQuests[mId] = list end
							list[#list + 1] = { qId = qId, perKillXp = effXp / expKills, remKills = expKills }
						end
					end
				end
			end
		end

		if type(ctx.dailyOffers) == "table" then
			-- DailyData.Reward.xp = 0.30 of xpToNext(myLevel) = 0.30 * 144 * myLevel^2
			local dailyXp = 0.30 * 144 * myLevel * myLevel
			for _, offer in ipairs(ctx.dailyOffers) do
				if type(offer) == "table" and offer.taken and not offer.claimed and type(offer.mob) == "string" then
					local cnt = math.max(1, tonumber(offer.count) or 1)
					local have = tonumber(offer.have) or 0
					if have < cnt then
						dailyPerKillByMob[offer.mob] = (dailyPerKillByMob[offer.mob] or 0) + (dailyXp / cnt)
					end
				end
			end
		end

		-- Step D: True Multi-Objective XP/Minute Evaluator (accounts for EVERY incomplete objective, real drop rates, HP/TTK, travel, & ProgressionConfig XP decay)
		local function evaluateQuest(qId, def, qState, isActive, allowMainSub)
			local effQuestXp = calcEffectiveQuestXP(def, qState, myLevel, md)
			if effQuestXp <= 0 then
				return nil
			end

			local counts = (isActive and type(qState) == "table" and type(qState.counts) == "table") and qState.counts or {}
			local cursor = myPos
			local travelSec = 0
			local combatSec = 0
			local talkSec = 0
			local mobKillXp = 0
			local synergyXp = 0
			local totalRemKills = 0
			local totalCur = 0
			local totalNeed = 0
			local primaryMobId = nil
			local firstLegDist = 250

			if not isActive then
				local gcf = getNpcCF(def.giver)
				firstLegDist = distBetween(myPos, gcf, 350)
				travelSec = travelSec + (firstLegDist / LEVEL_GLIDE_SPEED)
				talkSec = talkSec + LEVEL_TALK_SEC
				if gcf then cursor = gcf end
			end

			local hadFirstActiveLeg = false
			for idx, obj in ipairs(def.objectives or {}) do
				if type(obj) == "table" then
					local need = math.max(1, tonumber(obj.count) or 1)
					local cur = (isActive and tonumber(counts[idx])) or 0
					totalNeed = totalNeed + need
					totalCur = totalCur + math.min(cur, need)
					local rem = isActive and math.max(0, need - cur) or need
					if rem > 0 then
						if obj.kind == "kill" then
							local mId = pickSafeKillMob(obj, def, allowMainSub)
							if not mId then return nil end
							if not primaryMobId then primaryMobId = mId end
							local mPos = getMobPosHint(mId, obj)
							local legD = distBetween(cursor, mPos, 240)
							if isActive and not hadFirstActiveLeg then
								firstLegDist = legD
								hadFirstActiveLeg = true
							end
							travelSec = travelSec + (legD / LEVEL_GLIDE_SPEED)
							if mPos then cursor = mPos end
							local mInfo = md[mId]
							combatSec = combatSec + rem * estimateMobKillSec(mInfo, myLevel)
							mobKillXp = mobKillXp + rem * calcEffectiveMobXP(mInfo, myLevel)
							totalRemKills = totalRemKills + rem
							if dailyPerKillByMob[mId] then
								synergyXp = synergyXp + rem * dailyPerKillByMob[mId]
							end
							if activeMobQuests[mId] then
								for _, ov in ipairs(activeMobQuests[mId]) do
									if ov.qId ~= qId then
										synergyXp = synergyXp + math.min(rem, ov.remKills) * ov.perKillXp
									end
								end
							end
						elseif obj.kind == "collect" and type(obj.item) == "string" then
							local have = countInvItemFn(obj.item)
							local needMore = math.max(0, rem - have)
							if needMore > 0 then
								local mId, chance = resolveCollect(obj.item, allowMainSub, isActive)
								if not mId then return nil end
								if not primaryMobId then primaryMobId = mId end
								local mPos = getMobPosHint(mId, obj)
								local legD = distBetween(cursor, mPos, 240)
								if isActive and not hadFirstActiveLeg then
									firstLegDist = legD
									hadFirstActiveLeg = true
								end
								travelSec = travelSec + (legD / LEVEL_GLIDE_SPEED)
								if mPos then cursor = mPos end
								local realChance = math.clamp(tonumber(chance) or 0.10, 0.03, 1.0)
								local expKills = needMore / realChance
								local mInfo = md[mId]
								combatSec = combatSec + expKills * estimateMobKillSec(mInfo, myLevel)
								mobKillXp = mobKillXp + expKills * calcEffectiveMobXP(mInfo, myLevel)
								totalRemKills = totalRemKills + expKills
								if dailyPerKillByMob[mId] then
									synergyXp = synergyXp + expKills * dailyPerKillByMob[mId]
								end
								if activeMobQuests[mId] then
									for _, ov in ipairs(activeMobQuests[mId]) do
										if ov.qId ~= qId then
											synergyXp = synergyXp + math.min(expKills, ov.remKills) * ov.perKillXp
										end
									end
								end
							end
						elseif obj.kind == "talk" or obj.kind == "deliver" or obj.kind == "carry" then
							local targetNpc = (obj.kind == "carry") and (obj.from or obj.who) or obj.who
							local tcf = type(targetNpc) == "string" and getNpcCF(targetNpc) or nil
							local legD = distBetween(cursor, tcf, 220)
							if isActive and not hadFirstActiveLeg then
								firstLegDist = legD
								hadFirstActiveLeg = true
							end
							travelSec = travelSec + (legD / LEVEL_GLIDE_SPEED)
							talkSec = talkSec + LEVEL_TALK_SEC
							if tcf then cursor = tcf end
						elseif obj.kind == "reach" then
							local rPos = parseVec3(obj.at) or findNearestQuestPlace(getQuestPlaceKey(obj), myPos)
							local legD = distBetween(cursor, rPos, 240)
							if isActive and not hadFirstActiveLeg then
								firstLegDist = legD
								hadFirstActiveLeg = true
							end
							travelSec = travelSec + (legD / LEVEL_GLIDE_SPEED) + 1.5
							if rPos then cursor = rPos end
						elseif obj.kind == "gather" or obj.kind == "craft" then
							combatSec = combatSec + rem * 6.5
						end
					end
				end
			end

			local turnInNpc = def.turnIn or def.giver
			local turnInCF = type(turnInNpc) == "string" and getNpcCF(turnInNpc) or nil
			local turnInD = distBetween(cursor, turnInCF, 220)
			travelSec = travelSec + (turnInD / LEVEL_GLIDE_SPEED)
			talkSec = talkSec + LEVEL_TALK_SEC

			local totalSec = math.max(4.0, travelSec + combatSec + talkSec)
			local totalXp = effQuestXp + mobKillXp + synergyXp
			local xpPerMin = (totalXp / totalSec) * 60
			local progressRatio = totalNeed > 0 and math.clamp(totalCur / totalNeed, 0, 1) or 0

			return {
				qId = qId,
				def = def,
				qState = qState,
				xpPerMin = xpPerMin,
				score = xpPerMin,
				effQuestXp = effQuestXp,
				totalXp = totalXp,
				totalSec = totalSec,
				dist = firstLegDist,
				cur = totalCur,
				need = math.max(1, totalNeed),
				remaining = math.max(1, math.ceil(totalRemKills > 0 and totalRemKills or (totalNeed - totalCur))),
				progressRatio = progressRatio,
				primaryMobId = primaryMobId,
			}
		end

		-- Step E: Direct Mob Grind Baseline XP/min so the bot NEVER accepts junk quests slower than grinding
		local bestGrindXpm = tonumber(ctx.bestGrindXpm) or 0
		if bestGrindXpm <= 0 then
			local mobPool = ctx.grindMobs
			if type(mobPool) ~= "table" then
				ensureWorldMobSnapshot()
				mobPool = {}
				for mId, pos in pairs(livePosByMobId) do mobPool[mId] = pos end
				for mId, pos in pairs(zonePosByMobId) do
					if not mobPool[mId] then mobPool[mId] = pos end
				end
			end
			for mId, pos in pairs(mobPool) do
				if not SKIP_DANGEROUS_LEVEL_MOBS[mId] and not SKIP_NONMAIN_LEVEL_MOBS[mId] then
					local mInfo = md[mId]
					if type(mInfo) == "table" and not isAnyBossInfo(mInfo) then
						local mLvl = tonumber(mInfo.level) or 1
						if mLvl <= maxLvl then
							local mXp = calcEffectiveMobXP(mInfo, myLevel) + (dailyPerKillByMob[mId] or 0)
							local d = distBetween(myPos, pos, 200)
							local mSec = estimateMobKillSec(mInfo, myLevel) + (math.min(d, 400) / (LEVEL_GLIDE_SPEED * 10))
							local xpm = (mXp / math.max(2.0, mSec)) * 60
							if xpm > bestGrindXpm then
								bestGrindXpm = xpm
							end
						end
					end
				end
			end
		end

		local function isBetterCand(a, b)
			if not b then return true end
			if math.abs(a.xpPerMin - b.xpPerMin) > 1.0 then return a.xpPerMin > b.xpPerMin end
			if math.abs(a.dist - b.dist) > 5.0 then return a.dist < b.dist end
			return a.qId < b.qId
		end

		-- Evaluate committed quest, best active quest, best available quest, and best nearby same-mob synergy stack
		local committedCand = nil
		if type(committedId) == "string" then
			local cq = qs.quests[committedId]
			local cdef = qd[committedId]
			if type(cq) == "table" and cq.state == "active" and type(cdef) == "table"
				and getQFloor(committedId, cdef) == curFloor and isQuestSafe(cdef, committedId, effCommittedMain, cq) then
				local cObj = getIncompleteObjective(cq, cdef)
				if cObj and LEVEL_QUEST_KINDS[cObj.kind] then
					local ev = evaluateQuest(committedId, cdef, cq, true, effCommittedMain)
					if ev then
						ev.action = "do"
						ev.isMain = effCommittedMain
						committedCand = ev
					end
				end
			end
		end

		local bestAct = nil
		local bestAvail = nil
		local availList = {}
		local minAcceptXpm = bestGrindXpm * 0.92

		for qId, q in pairs(qs.quests) do
			local def = qd[qId]
			if type(q) == "table" and type(def) == "table" and getQFloor(qId, def) == curFloor then
				if q.state == "active" and not isQuestMain(qs, qId, def) then
					local allowM = (qId == committedId and effCommittedMain)
					if isQuestSafe(def, qId, allowM, q) then
						local obj = getIncompleteObjective(q, def)
						if obj and LEVEL_QUEST_KINDS[obj.kind] then
							local ev = evaluateQuest(qId, def, q, true, allowM)
							if ev then
								ev.action = "do"
								ev.isMain = allowM
								if isBetterCand(ev, bestAct) then bestAct = ev end
							end
						end
					end
				elseif q.state == "available" and not isQuestMain(qs, qId, def) and (tonumber(def.minLevel) or 1) <= myLevel then
					if (not HARD_BLACKLIST_QUESTS[qId]) and type(def.giver) == "string"
						and isQuestSafe(def, qId, false, q) and getNpcCF(def.giver) then
						local ev = evaluateQuest(qId, def, q, false, false)
						if ev and ev.xpPerMin >= minAcceptXpm then
							ev.action = "accept"
							ev.npcId = def.giver
							availList[#availList + 1] = ev
							if isBetterCand(ev, bestAvail) then bestAvail = ev end
						end
					end
				end
			end
		end

		local function findNearbySynergyAccept(focus)
			if activeSideCount >= MAX_ACTIVE_SIDE_QUESTS or type(focus) ~= "table" or type(focus.primaryMobId) ~= "string" then
				return nil
			end
			-- If already mid-hunt (cur > 0), only grab a same-mob stack if standing right next to NPC (<=80m) with >=3 kills left
			local maxDetour = (focus.cur > 0) and 80 or 220
			if focus.cur > 0 and (focus.remaining or 0) < 3 then
				return nil
			end
			local bestStack = nil
			for _, av in ipairs(availList) do
				if av.primaryMobId == focus.primaryMobId and av.dist <= maxDetour then
					if isBetterCand(av, bestStack) then bestStack = av end
				end
			end
			return bestStack
		end

		-- Step F: Main Quest arbitration with Anti-Ping-Pong Miniboss Guard & Finish-Almost-Done Guard
		if mainStep then
			if mainStep.action == "turnin" then
				return mainStep
			end
			local deferMain = false
			if mainStep.isMiniboss and type(mainStep.huntMobId) == "string" then
				local liveMini = isMobAliveHere(mainStep.huntMobId)
				if not liveMini then
					if committedCand and committedCand.qId ~= mainStep.qId then
						deferMain = true
					elseif (bestAct or bestAvail) and (now - (minibossCheckAt[mainStep.huntMobId] or -999)) < 180 then
						deferMain = true
					end
				end
			end
			if (not deferMain) and committedCand and committedCand.qId ~= mainStep.qId and committedCand.cur > 0 then
				local almostDone = (committedCand.remaining <= 2) or (committedCand.progressRatio >= 0.5)
				if almostDone and not (mainStep.isMiniboss and mainStep.huntMobId and isMobAliveHere(mainStep.huntMobId) and committedCand.remaining > 1) then
					deferMain = true
				end
			end
			if not deferMain then
				return mainStep
			end
		end

		-- Step G: Strict Anti-Over-Accepting & XP/min Commitment Arbitration
		local focusAct = committedCand or bestAct
		if focusAct then
			-- Allow switching to a significantly better ALREADY-ACTIVE quest (no extra pickup!)
			if bestAct and bestAct.qId ~= focusAct.qId then
				local switchMult = (focusAct.cur > 0) and 1.35 or 1.25
				if bestAct.xpPerMin >= focusAct.xpPerMin * switchMult then
					focusAct = bestAct
				end
			end

			-- If below active side-quest cap, allow a nearby zero-detour same-mob stack before running out to farm
			local stackAccept = findNearbySynergyAccept(focusAct)
			if stackAccept then
				return stackAccept
			end

			-- If focus quest has 0 progress and active count < cap, only accept a decisively stronger new quest (+45% XP/min)
			if focusAct.cur == 0 and activeSideCount < MAX_ACTIVE_SIDE_QUESTS
				and bestAvail and bestAvail.xpPerMin >= focusAct.xpPerMin * 1.45 then
				return bestAvail
			end

			-- If focus quest is vastly worse than direct mob grinding (e.g. stale low-level active quest), fall back to grind
			if bestGrindXpm > 0 then
				local minKeepRatio = (focusAct.cur > 0) and 0.70 or 0.85
				if focusAct.xpPerMin < bestGrindXpm * minKeepRatio then
					return { action = "grind", grindXpm = bestGrindXpm }
				end
			end

			return focusAct
		end

		if bestAvail and activeSideCount < MAX_ACTIVE_SIDE_QUESTS then
			return bestAvail
		end

		return { action = "grind", grindXpm = bestGrindXpm }
	end
	ClientCtx.selectLevelQuestDecision = selectLevelQuestDecision
	ClientCtx.getQuestPlaceKey = getQuestPlaceKey
	ClientCtx.findNearestQuestPlace = findNearestQuestPlace

	-- Shared helper to mine/gather an item node (e.g. Coal / IronOre / RedIronOre / Aloe) with QuestPlaces & giverNpc streaming fallback
	local function doGatherItemStep(itemId, giverNpc, abortFn)
		local node, reach = findGatherNodeForItem(itemId)
		if not node then
			local hrp = getHRP()
			local qpPos = findNearestQuestPlace("collect_" .. tostring(itemId), hrp and hrp.Position)
			if qpPos and hrp and (qpPos - hrp.Position).Magnitude > 30 then
				LV.status = "Glide -> " .. tostring(itemId)
				LV.targetText = "Stream " .. tostring(itemId) .. " nodes"
				moveToCFrame(CFrame.new(qpPos + Vector3.new(0, 2, 0)), nil, abortFn)
				task.wait(0.35)
				node, reach = findGatherNodeForItem(itemId)
			end
		end
		if not node then
			if type(giverNpc) == "string" then
				local ncf = getNPCCFrame(giverNpc)
				local hrp = getHRP()
				if ncf and hrp and (ncf.Position - hrp.Position).Magnitude > 45 then
					LV.status = "Glide -> " .. tostring(giverNpc)
					LV.targetText = "Stream " .. tostring(itemId) .. " nodes"
					moveToCFrame(ncf + Vector3.new(0, 1.5, 4), nil, abortFn)
					task.wait(0.35)
					node, reach = findGatherNodeForItem(itemId)
				end
			end
		end
		if not node then return false end

		local np = node:GetPivot().Position
		local hrp = getHRP()
		if hrp and (np - hrp.Position).Magnitude > math.max((reach or 7) - 1.5, 4.5) then
			moveToCFrame(CFrame.new(np + Vector3.new(0, 2, 3.5)), nil, abortFn)
		end
		hrp = getHRP()
		if not hrp or (np - hrp.Position).Magnitude > (reach or 7) + 4 then
			return false
		end
		local rem = LS.getRemotes()
		local ch = getChar()
		local shMod = LS.shared("Sheathe")
		if ch and rem and rem.CombatRequest and shMod and type(shMod.isSheathed) == "function" then
			local okSh, isSh = pcall(shMod.isSheathed, ch)
			if okSh and isSh == false then
				pcall(rem.CombatRequest.FireServer, rem.CombatRequest, "Sheathe", true)
				task.wait(0.25)
			end
		end
		if rem and rem.LifeSkillRequest then
			if ch and ch:GetAttribute("SpawnShield") == true and type(ClientCtx.clearSpawnShieldIfActive) == "function" then
				ClientCtx.clearSpawnShieldIfActive(ch, nil, function() return (not S.level.enabled) or isGuardPaused() end)
			end
			setFlatFacing(ch, np)
			pcall(rem.LifeSkillRequest.FireServer, rem.LifeSkillRequest, "Gather", node)
			local deadline = os.clock() + 8.0
			while os.clock() < deadline and isAliveEpoch() and S.level.enabled and not isGuardPaused() do
				if not node.Parent or node:GetAttribute("Depleted") == true then
					break
				end
				task.wait(0.2)
			end
			return true
		end
		return false
	end

	local function getQuestProgressSig(qId)
		local qs = LS.ps("QuestState")
		local q = qs and type(qs.quests) == "table" and qs.quests[qId]
		if type(q) ~= "table" then return "", 0 end
		local sum = 0
		if type(q.counts) == "table" then
			for _, v in ipairs(q.counts) do
				sum = sum + (tonumber(v) or 0)
			end
		end
		return tostring(q.state or ""), sum
	end

	-- Verifies actual quest state/count transition after talking to NPC so silent dialogue refusals never cause infinite loops
	local function talkWithFailGuard(qId, npcId, now)
		local prevState, prevSum = getQuestProgressSig(qId)
		local ok = ClientCtx.talkToNPC(npcId, function() return not S.level.enabled end)
		local progressed = false
		if ok then
			-- Dynamic ping-aware wait (exits immediately on first state/count change; tolerates 3-hop NPC dialogues at 250-350ms ping)
			local pingPad = (type(ClientCtx.getPingSec) == "function") and math.clamp(ClientCtx.getPingSec() * 3.0, 0, 1.5) or 0.4
			local deadline = os.clock() + 1.8 + pingPad
			while os.clock() < deadline and isAliveEpoch() and S.level.enabled do
				local curState, curSum = getQuestProgressSig(qId)
				if curState ~= prevState or curSum ~= prevSum then
					progressed = true
					break
				end
				task.wait(0.12)
			end
		end
		if not progressed then
			LV.questFailCount[qId] = (LV.questFailCount[qId] or 0) + 1
			if LV.questFailCount[qId] >= 3 then
				LV.questBlacklist[qId] = os.clock() + 120
				LV.questFailCount[qId] = 0
				if LV.committedQuestId == qId then
					LV.committedQuestId = nil
					LV.committedIsMain = false
				end
			end
		else
			LV.questFailCount[qId] = 0
		end
		return progressed
	end

	-- Dynamically pick the highest-XP level-safe mob zone on the current floor using Workspace.SpawnZones (`Levels` attr) + MobData
	local function pickBestLevelingMob(myLevel, now)
		local md = LS.shared("MobData") or {}
		local maxLvl = myLevel + (tonumber(S.level.maxMobDelta) or 1)
		local hrp = getHRP()
		local myPos = hrp and hrp.Position or Vector3.zero

		-- Gather candidate mob zones keyed by (mobId, zoneLevelTier) so multi-tier F2/F3 mobs never drag low-level players into high-level nests
		local candidates = {} -- [bucketKey] = { mobId, level, maxLevel, xp, hp, boss, zoneCF, zoneName, zoneDist, liveMob, liveDist }
		local maxNonBossLvl = 1
		local sz = Workspace:FindFirstChild("SpawnZones")
		if sz then
			for _, p in ipairs(sz:GetChildren()) do
				if p:IsA("BasePart") then
					local mId = p:GetAttribute("Mob")
					if type(mId) == "string" and mId ~= "" then
						local info = md[mId]
						local baseLvl = (info and tonumber(info.level)) or 1
						local zMin, zMax = parseZoneLevelRange(p:GetAttribute("Levels"), baseLvl)
						local isBoss = isAnyBossInfo(info)
						if not isBoss then
							local capLvl = zMax
							if info and type(info.levels) == "table" and tonumber(info.levels[2]) then
								capLvl = math.max(capLvl, tonumber(info.levels[2]))
							end
							if capLvl > maxNonBossLvl then maxNonBossLvl = capLvl end
						end
						local bucketKey = ("%s@%d-%d"):format(mId, zMin, zMax)
						local entry = candidates[bucketKey]
						local dZone = (p.Position - myPos).Magnitude
						if not entry then
							entry = {
								mobId = mId,
								level = zMin,
								maxLevel = zMax,
								xp    = (info and tonumber(info.xp)) or 10,
								hp    = (info and (tonumber(info.maxHealth) or tonumber(info.hp))) or 100,
								boss  = isBoss,
								zoneCF = p.CFrame,
								zoneName = p.Name,
								zoneDist = dZone,
								liveMob = nil,
								liveDist = math.huge,
							}
							candidates[bucketKey] = entry
						elseif dZone < entry.zoneDist then
							entry.zoneCF = p.CFrame
							entry.zoneName = p.Name
							entry.zoneDist = dZone
						end
					end
				end
			end
		end

		for _, h in ipairs(getAllMobs(nil)) do
			if not isMobBlacklisted(h, now) and not (S.farm.skipShelled and h:GetAttribute("Shelled") == true) then
				local mId = getMobId(h)
				if type(mId) == "string" and mId ~= "" then
					local cf = getMobCF(h)
					if cf then
						local d = (cf.Position - myPos).Magnitude
						local info = md[mId]
						local liveLvl = getLiveMobLevel(h, info)
						local isBoss = isBossModel(h) or isAnyBossInfo(info)
						if (not isBoss) and liveLvl > maxNonBossLvl then maxNonBossLvl = liveLvl end
						-- Match live mob to its corresponding level-bracket SpawnZone candidate if one exists nearby
						local bestBucket, bestBD = nil, math.huge
						for _, entry in pairs(candidates) do
							if entry.mobId == mId and liveLvl >= entry.level and liveLvl <= entry.maxLevel then
								local bd = (cf.Position - entry.zoneCF.Position).Magnitude
								if bd < bestBD then
									bestBD = bd
									bestBucket = entry
								end
							end
						end
						if bestBucket then
							if d < bestBucket.liveDist then
								bestBucket.liveMob = h
								bestBucket.liveDist = d
							end
						else
							local liveKey = ("%s@live:%d"):format(mId, liveLvl)
							local entry = candidates[liveKey]
							if not entry then
								candidates[liveKey] = {
									mobId = mId,
									level = liveLvl,
									maxLevel = liveLvl,
									xp    = (info and tonumber(info.xp)) or 10,
									hp    = (info and (tonumber(info.maxHealth) or tonumber(info.hp))) or 100,
									boss  = isBoss,
									zoneCF = cf,
									zoneName = getMobDisplayName(h),
									zoneDist = d,
									liveMob = h,
									liveDist = d,
								}
							elseif d < entry.liveDist then
								entry.liveMob = h
								entry.liveDist = d
								entry.zoneCF = cf
								entry.zoneDist = d
							end
						end
					end
				end
			end
		end

		-- Rank safe mob zones by real XP/min (ProgressionConfig xpScale + HP-based TTK + mild travel/over-cap penalty)
		local bestSafe, bestSafeScore = nil, -math.huge
		local bestFallback, lowestLvl = nil, math.huge

		for _, c in pairs(candidates) do
			if (not SKIP_DANGEROUS_LEVEL_MOBS[c.mobId]) and (not SKIP_NONMAIN_LEVEL_MOBS[c.mobId]) and ((not c.boss) or S.level.includeBosses) then
				if c.level < lowestLvl or (c.level == lowestLvl and bestFallback and c.xp > bestFallback.xp) then
					lowestLvl = c.level
					bestFallback = c
				end
				if c.level <= maxLvl then
					local effLvl = math.min(c.maxLevel or c.level, maxLvl)
					local mInfo = md[c.mobId]
					local scaledXp = (tonumber(c.xp) or 10) * calcXpScale(effLvl, myLevel)
					local killSec = estimateMobKillSec(mInfo or { maxHealth = c.hp, level = effLvl }, myLevel)
					local d = c.liveMob and c.liveDist or c.zoneDist
					local amortSec = math.min(d, 450) / (LEVEL_GLIDE_SPEED * 10)
					local xpm = (scaledXp / math.max(2.0, killSec + amortSec)) * 60
					local overMaxMult = ((c.maxLevel or c.level) > maxLvl) and math.max(0.55, 1 - ((c.maxLevel - maxLvl) * 0.15)) or 1.0
					local liveMult = (c.liveMob and c.liveDist <= 140) and 1.06 or 1.0
					local score = xpm * overMaxMult * liveMult
					if score > bestSafeScore then
						bestSafeScore = score
						bestSafe = c
					end
				end
			end
		end

		return bestSafe or bestFallback, maxNonBossLvl
	end
	ClientCtx.pickBestLevelingMob = pickBestLevelingMob

	-- Count occupied stacks, not units. Full bags may still accept compatible stacks.
	local function occupiedSlots(items, defs)
		local used = 0
		for _, item in pairs(items) do
			local def = type(item) == "table" and defs[item.id]
			local kind = type(def) == "table" and def.kind
			if kind ~= "Familiar" and kind ~= "Mount" then used = used + 1 end
		end
		return used
	end

	spawnLoop("BagCapacity", function()
		task.wait(5)
		if not isAliveEpoch() then return end
		local bag = LS.ps("InventoryState")
		local data = LS.shared("ItemData")
		if not (bag and type(bag.items) == "table" and data and type(data.Items) == "table") then return end
		local config = LS.shared("ProgressionConfig")
		local limit = tonumber(config and config.BagSpaces) or 120
		local used = occupiedSlots(bag.items, data.Items)
		if used >= limit and not LV.bagWarned then
			notify("Inventory", ("%d/%d slots occupied. Drops needing a new slot may be lost."):format(used, limit), 5)
		end
		LV.bagWarned = used >= limit
	end)

	spawnLoop("AutoLeveler", function()
		local now = os.clock()
		local dt = math.clamp(now - LV.lastLoopT, 0.01, 0.25)
		LV.lastLoopT = now

		if not S.level.enabled or isGuardPaused() or not isLocalAlive() then
			if not S.level.enabled then
				LV.status = "Idle"
				LV.targetText = "-"
				LV.retreating = false
				LV._decCache = nil
				LV.questNoMobSince = {}
			else
				LV.status = isGuardPaused() and "Guard Paused" or "Waiting Respawn"
			end
			task.wait(0.25)
			return
		end

		if LV.startTime <= 0 then
			resetLevelSession()
		end

		-- Auto Parry ALWAYS ON whenever Auto Leveling is active (prevents eating hits & constant retreating)
		if S.parry and not S.parry.enabled then
			S.parry.enabled = true
			S.parry.recording = true
			S.parry.logSkips = true
			if ClientCtx.Toggles and ClientCtx.Toggles.ParryEnabled then
				pcall(ClientCtx.Toggles.ParryEnabled.SetValue, ClientCtx.Toggles.ParryEnabled, true)
			end
		end

		local myLevel = getPlayerLevel()
		syncXpTelemetry(now)
		local requested = tonumber(S.level.targetLevel) or 0
		local targetLvl = requested > 0 and math.min(requested, 40) or 40
		if myLevel >= targetLvl then
			LV.status = "Reached Lv." .. tostring(myLevel)
			LV.targetText = "Target Complete"
			S.level.enabled = false
			ClientCtx.cancelMove()
			if ClientCtx.Toggles and ClientCtx.Toggles.LevelEnabled then
				pcall(ClientCtx.Toggles.LevelEnabled.SetValue, ClientCtx.Toggles.LevelEnabled, false)
			end
			notify("Auto Leveling", "Reached Target Level " .. tostring(myLevel) .. "!", 4)
			task.wait(0.5)
			return
		end

		-- Built-in: Auto-spend StatPoints & equip stronger gear drops
		tryAutoSpendStats(now)
		tryAutoEquipBetterGear(now, myLevel)

		-- Built-in: Safe low-HP retreat (<38% HP -> heal back to >=75%) to avoid -10% DeathXPLoss
		local ch = getChar()
		local hum = ch and ch:FindFirstChildOfClass("Humanoid")
		local hrp = getHRP(ch)
		if hum and hum.MaxHealth > 0 and hrp then
			local hpPct = (hum.Health / hum.MaxHealth) * 100
			-- Proactively drink HealingPotion mid-combat (<=62% HP) to avoid unnecessary retreats & deaths
			if hpPct <= 62 then
				tryUseHealPotionNow(now)
			end
			if hpPct <= 38 then
				-- Finish-off guard: if player still has >20% HP and the current mob right next to us is 1-hit away (<=15% HP), finish the kill instead of letting it regen to 100%
				local finishingLowMob = false
				if hpPct > 20 and LV.stuckMob and isMobAlive(LV.stuckMob, true) then
					local mcfF = getMobCF(LV.stuckMob)
					if mcfF and (mcfF.Position - hrp.Position).Magnitude <= 18 then
						local mHpF = ClientCtx.getMobHP(LV.stuckMob)
						local mMaxF = tonumber(LV.stuckMob:GetAttribute("MaxHealth")) or tonumber(LV.stuckMob:GetAttribute("MaxHP")) or 0
						if mMaxF > 0 and mHpF > 0 and (mHpF / mMaxF) <= 0.15 then
							finishingLowMob = true
						end
					end
				end
				if not finishingLowMob then
					LV.retreating = true
				end
			elseif hpPct >= 75 then
				LV.retreating = false
			end
			if LV.retreating then
				tryUseHealPotionNow(now)
				if not (ClientCtx.isPlayerInCombat and ClientCtx.isPlayerInCombat()) then
					if GearMaint.tryRestockPotions(now) then
						return
					end
				end
				LV.status = ("Healing (%.0f%% HP)"):format(hpPct)
				LV.targetText = "Disengaging to regen"
				local nearMobs = {}
				local sumPos, cnt = Vector3.zero, 0
				for _, m in ipairs(getAllMobs(90)) do
					local mcf = getMobCF(m)
					if mcf then
						local mMaxHp = tonumber(m:GetAttribute("MaxHealth")) or tonumber(m:GetAttribute("MaxHP")) or 0
						local isHeavy = isBossModel(m) or mMaxHp >= 600
						local distToMe = (mcf.Position - hrp.Position).Magnitude
						nearMobs[#nearMobs + 1] = { pos = mcf.Position, heavy = isHeavy }
						if distToMe <= 55 or isHeavy then
							local w = isHeavy and 2.5 or 1.0
							sumPos = sumPos + mcf.Position * w
							cnt = cnt + w
						end
					end
				end
				if cnt > 0 then
					-- Sample 12 radial escape directions & verify SOLID ground + wall-free path (NEVER retreat into hollow cliffs/void or bosses!)
					local standH = ClientCtx.getStandHeight and ClientCtx.getStandHeight(ch) or 2.8
					local centroid = sumPos / cnt
					local awayVec = Vector3.new(hrp.Position.X - centroid.X, 0, hrp.Position.Z - centroid.Z)
					local baseAng = awayVec.Magnitude > 0.2 and math.atan2(awayVec.Z, awayVec.X) or 0
					local bestPos, bestScore = nil, -math.huge

					local function evalRetreatPath(dir, dist)
						local prevY = hrp.Position.Y
						local endPos = nil
						for stepIdx = 1, 4 do
							local d = dist * (stepIdx / 4)
							local prevP = hrp.Position + dir * (dist * ((stepIdx - 1) / 4))
							if ClientCtx.hasWallAhead and ClientCtx.hasWallAhead(Vector3.new(prevP.X, prevY, prevP.Z), dir, (dist / 4) + 2.0) then
								return nil
							end
							local wx = hrp.Position.X + dir.X * d
							local wz = hrp.Position.Z + dir.Z * d
							local wy = ClientCtx.findGroundY and ClientCtx.findGroundY(wx, wz, prevY) or nil
							if wy == nil then
								return nil
							end
							local targetY = wy + standH
							-- Reject steep uphill cliff walls (+9) or deep abyss drops (-22)
							if (targetY - prevY) > 9 or (prevY - targetY) > 22 then
								return nil
							end
							prevY = targetY
							endPos = Vector3.new(wx, targetY, wz)
						end
						if not endPos then return nil end
						local minMobD = math.huge
						local bossPenalty = 0
						for _, mo in ipairs(nearMobs) do
							local md = Vector3.new(endPos.X - mo.pos.X, 0, endPos.Z - mo.pos.Z).Magnitude
							if md < minMobD then minMobD = md end
							if mo.heavy then
								if md < 40 then
									bossPenalty = bossPenalty + 60
								elseif md < 58 then
									bossPenalty = bossPenalty + 25
								end
							end
						end
						-- Prefer maximizing distance from mobs + avoiding Boss/High-HP zones + slightly preferring flat/downhill open ground
						local hillBonus = math.clamp((hrp.Position.Y - endPos.Y) * 0.4, -6, 8)
						return endPos, minMobD + hillBonus - bossPenalty
					end

					for _, dist in ipairs({ 36, 22 }) do
						for k = 0, 11 do
							local ang = baseAng + (k * math.pi / 6)
							local candDir = Vector3.new(math.cos(ang), 0, math.sin(ang))
							local pos, sc = evalRetreatPath(candDir, dist)
							if pos and sc > bestScore then
								bestPos, bestScore = pos, sc
							end
						end
						if bestPos then break end
					end

					if bestPos then
						moveToCFrame(CFrame.new(bestPos), nil, function()
							return (not S.level.enabled) or isGuardPaused() or (not LV.retreating)
						end)
					else
						-- Cornered near cliff: drop noclip so character stays solidly planted on terrain while healing
						ClientCtx.setNoclipOwner("Combat", false)
					end
				end
				task.wait(0.35)
				return
			end
		end

		-- Built-in: Auto upgrade next-tier weapon (Craft/Buy), Auto Repair (<=20% dur), & Auto Restock Healing Potions (+Auto Sell junk if low Col)
		if GearMaint.tryUpgradeWeapon(now, myLevel) then
			return
		end
		if GearMaint.tryRepairWeapon(now) then
			return
		end
		if GearMaint.tryRestockPotions(now) then
			return
		end

		-- Built-in: Daily Board streak / claim / contract pick
		if tryProcessDailyBoard(now, myLevel) then
			return
		end

		-- Phase 1 (Smart Mode): Deterministic Quest Decision Engine (Turn-In -> Main Chain w/ Miniboss Guard -> Committed Sticky Quest -> Best Efficiency Quest)
		if S.level.mode ~= "Mobs Only" then
			local qs = LS.ps("QuestState")
			local qd = LS.shared("QuestData")
			if qs and type(qs.quests) == "table" and type(qd) == "table" then
				local curFloor = getCurrentFloor()
				-- Fast combat-frame cache (0.5s TTL) while actively fighting a live quest target whose quest state/counts haven't changed
				local decision = nil
				local dc = LV._decCache
				if dc and dc.decision and dc.decision.action == "do" and (now - dc.at) < 0.50
					and dc.floor == curFloor and dc.level == myLevel
					and dc.committedId == LV.committedQuestId and dc.mode == S.level.mode
					and dc.maxMobDelta == S.level.maxMobDelta and dc.includeBosses == S.level.includeBosses
					and LV.stuckMob and isMobAlive(LV.stuckMob, true) then
					local qId = dc.decision.qId
					local blExp = qId and LV.questBlacklist[qId]
					if qId and not (blExp and now < blExp) then
						local qSt = qs.quests[qId]
						if type(qSt) == "table" and qSt.state == "active" then
							local cSum = 0
							if type(qSt.counts) == "table" then
								for _, cv in ipairs(qSt.counts) do cSum = cSum + (tonumber(cv) or 0) end
							end
							if cSum == dc.countSum then
								decision = dc.decision
							end
						end
					end
				end
				if not decision then
					decision = selectLevelQuestDecision({
						qs               = qs,
						qd               = qd,
						md               = LS.shared("MobData") or {},
						curFloor         = curFloor,
						myLevel          = myLevel,
						now              = now,
						maxMobDelta      = S.level.maxMobDelta,
						includeBosses    = S.level.includeBosses,
						blacklist        = LV.questBlacklist,
						minibossCheckAt  = LV.minibossCheckAt,
						myPos            = hrp and hrp.Position or Vector3.zero,
						committedQuestId = LV.committedQuestId,
						committedIsMain  = LV.committedIsMain,
						dailyOffers      = LV.dailyState and LV.dailyState.offers or nil,
						playerFaction    = LocalPlayer:GetAttribute("Faction"),
					})
					if decision and decision.action == "do" and decision.qId then
						local qSt = decision.qState or qs.quests[decision.qId]
						local cSum = 0
						if type(qSt) == "table" and type(qSt.counts) == "table" then
							for _, cv in ipairs(qSt.counts) do cSum = cSum + (tonumber(cv) or 0) end
						end
						LV._decCache = {
							at            = now,
							decision      = decision,
							floor         = curFloor,
							level         = myLevel,
							committedId   = LV.committedQuestId,
							mode          = S.level.mode,
							maxMobDelta   = S.level.maxMobDelta,
							includeBosses = S.level.includeBosses,
							countSum      = cSum,
						}
					else
						LV._decCache = nil
					end
				end

				if decision.action == "turnin" and decision.qId and decision.def and decision.npcId then
					LV._decCache = nil
					QR.desiredQuestId = decision.qId
					LV.status = decision.isMain and "Main Turn-In" or "Quest Turn-In"
					LV.targetText = tostring(decision.def.name or decision.qId)
					if (now - QR.lastTalkAt) >= 1.2 then
						if talkWithFailGuard(decision.qId, decision.npcId, now) and LV.committedQuestId == decision.qId then
							LV.committedQuestId = nil
							LV.committedIsMain = false
						end
					end
					task.wait(0.35)
					return
				elseif decision.action == "accept" and decision.qId and decision.def and decision.npcId then
					LV._decCache = nil
					QR.desiredQuestId = decision.qId
					LV.status = decision.isMain and "Main Accept" or "Accept Quest"
					local xpmTag = (type(decision.xpPerMin) == "number" and decision.xpPerMin > 0)
						and (" (~" .. tostring(math.floor(decision.xpPerMin + 0.5)) .. " XP/m)") or ""
					LV.targetText = decision.mainName
						and (tostring(decision.def.name or decision.qId) .. " (" .. tostring(decision.mainName) .. ")")
						or (tostring(decision.def.name or decision.qId) .. xpmTag)
					if (now - QR.lastTalkAt) >= 1.2 then
						if talkWithFailGuard(decision.qId, decision.npcId, now) then
							LV.committedQuestId = decision.qId
							LV.committedIsMain = decision.isMain == true
							LV.committedSince = os.clock()
						end
					end
					task.wait(0.35)
					return
				elseif decision.action == "do" and decision.qId and decision.def then
					local actId = decision.qId
					local actDef = decision.def
					local actState = decision.qState or qs.quests[actId]
					local actPrefix = decision.isMain and "Main: " or "Quest: "
					if LV.committedQuestId ~= actId then
						LV.committedQuestId = actId
						LV.committedIsMain = decision.isMain == true
						LV.committedSince = now
					end

					local obj = getIncompleteObjective(actState, actDef)
					if obj then
						QR.desiredQuestId = actId
						LV.status = actPrefix .. tostring(actDef.name or actId)
						LV.targetText = tostring(obj.text or obj.kind)

						local huntMobId = nil
						if obj.kind == "kill" and type(obj.mob) == "string" then
							huntMobId = obj.mob
						elseif obj.kind == "kill" and type(obj.mobs) == "table" and type(obj.mobs[1]) == "string" then
							huntMobId = obj.mobs[1]
						elseif obj.kind == "collect" and type(obj.item) == "string" then
							huntMobId = resolveCollectQuestMob(obj.item, myLevel, decision.isMain == true, true)
						end

						if huntMobId then
							-- Respect obj.area constraints (e.g. Floor 2 Overgrown Shrine / Streamside Cave) and level-safe target preference
							local areaCenter, areaRadius = getObjectiveAreaConstraint(obj, hrp and hrp.Position)
							local questMaxLvl = myLevel + (tonumber(S.level.maxMobDelta) or 1)
							local mob = findFreshMobById(huntMobId, now, true, areaCenter, areaRadius, questMaxLvl)
							if not mob and type(obj.mobs) == "table" then
								for _, altId in ipairs(obj.mobs) do
									mob = findFreshMobById(altId, now, true, areaCenter, areaRadius, questMaxLvl)
									if mob then huntMobId = altId; break end
								end
							end
							if not mob and huntMobId == "RuinKoboldSentinel" and tostring(obj.text or ""):lower():find("trooper", 1, true) then
								local alt = findFreshMobById("RuinKoboldTrooper", now, true, areaCenter, areaRadius, questMaxLvl)
								if alt then mob = alt; huntMobId = "RuinKoboldTrooper" end
							end
							if mob and isMobAlive(mob, true) then
								LV.questNoMobSince[actId] = nil
								local mcf = getMobCF(mob)
								if mcf then LV.lastSeenMobPos[huntMobId] = mcf.Position end
								engageWithStuckGuard(mob, dt, now, true)
								RunService.Heartbeat:Wait()
								return
							else
								local zcf, zName = nil, nil
								if areaCenter then
									zcf = CFrame.new(areaCenter)
									zName = tostring(obj.area)
								else
									LV.zoneBlacklist = LV.zoneBlacklist or {}
									zcf, zName = getSpawnZoneForMob(huntMobId, questMaxLvl, hrp and hrp.Position, LV.zoneBlacklist)
									if not zcf then
										zcf, zName = getSpawnZoneForMob(huntMobId, questMaxLvl, hrp and hrp.Position)
									end
									if not zcf then
										local qpPos = findNearestQuestPlace(getQuestPlaceKey(obj) or ("kill_" .. tostring(huntMobId)), hrp and hrp.Position)
										if qpPos then
											zcf = CFrame.new(qpPos)
											zName = huntMobId .. " Area"
										end
									end
									if (not zcf) and LV.lastSeenMobPos[huntMobId] then
										zcf = CFrame.new(LV.lastSeenMobPos[huntMobId])
										zName = huntMobId .. " Area"
									end
									if (not zcf) and MAZE_MOB_FLOOR[huntMobId] == curFloor and type(ClientCtx.getLabyrinthEntrancePos) == "function" then
										local mPos = ClientCtx.getLabyrinthEntrancePos(curFloor, -35)
										if mPos then
											zcf = CFrame.new(mPos)
											zName = "F" .. tostring(curFloor) .. " Labyrinth"
										end
									end
									if (not zcf) and type(actDef.giver) == "string" then
										local gcf = getNPCCFrame(actDef.giver)
										if gcf and hrp and (gcf.Position - hrp.Position).Magnitude > 80 then
											zcf = gcf
											zName = tostring(actDef.giver) .. " Region"
										end
									end
								end
								if zcf and hrp and (hrp.Position - zcf.Position).Magnitude > 24 and not isMoveActive() then
									LV.status = "Running -> " .. tostring(zName or huntMobId)
									local okMove = moveToCFrame(zcf + Vector3.new(0, 2, 0), nil, function()
										return (not S.level.enabled) or isGuardPaused() or (findFreshMobById(huntMobId, os.clock(), true, areaCenter, areaRadius, questMaxLvl) ~= nil)
									end)
									if (not okMove) and zName and (not areaCenter) and (findFreshMobById(huntMobId, os.clock(), true, areaCenter, areaRadius, questMaxLvl) == nil) then
										LV.zoneBlacklist = LV.zoneBlacklist or {}
										LV.zoneBlacklist[zName] = os.clock() + 45
									end
									LV.questNoMobSince[actId] = nil
									task.wait(0.25)
									return
								end
								-- Anti-stall: if no live target exists (and we're already at zone or zone is unknown), rotate to other quests/mobs!
								-- Minibosses (e.g. RazorbackBoar, TremblingCow, BullbousBow) have multi-minute respawns: wait 6s and mark minibossCheckAt!
								local mdNow = LS.shared("MobData") or {}
								local isMiniHunt = isAnyBossInfo(mdNow[huntMobId])
								local stallLimit = (not zcf) and 2.0 or (isMiniHunt and 6 or 12)
								local blDur = (isMiniHunt or not zcf) and 180 or 45
								if not LV.questNoMobSince[actId] then
									LV.questNoMobSince[actId] = now
								elseif (now - LV.questNoMobSince[actId]) >= stallLimit then
									LV.questBlacklist[actId] = now + blDur
									LV.questNoMobSince[actId] = nil
									if isMiniHunt then
										LV.minibossCheckAt[huntMobId] = now
									end
									if LV.committedQuestId == actId then
										LV.committedQuestId = nil
										LV.committedIsMain = false
									end
									return
								end
								task.wait(0.2)
								return
							end
						elseif obj.kind == "carry" and type(obj.who) == "string" then
							local carrying = LocalPlayer:GetAttribute("Carrying")
							local npcTarget = (carrying == obj.who) and (actDef.turnIn or actDef.giver) or (obj.from or obj.who)
							LV.status = (carrying == obj.who) and ("Carry -> " .. tostring(npcTarget)) or ("Pick Up " .. tostring(obj.who))
							if type(npcTarget) == "string" and (now - QR.lastTalkAt) >= 1.2 then
								talkWithFailGuard(actId, npcTarget, now)
							end
							task.wait(0.45)
							return
						elseif obj.kind == "gather" and type(obj.item) == "string" then
							local abortFn = function() return (not S.level.enabled) or isGuardPaused() end
							if not doGatherItemStep(obj.item, actDef.giver, abortFn) then
								LV.questFailCount[actId] = (LV.questFailCount[actId] or 0) + 1
								if LV.questFailCount[actId] >= 4 then
									LV.questBlacklist[actId] = now + 90
									LV.questFailCount[actId] = 0
									if LV.committedQuestId == actId then LV.committedQuestId = nil end
								end
								task.wait(0.5)
							end
							return
						elseif obj.kind == "craft" then
							local abortFn = function() return (not S.level.enabled) or isGuardPaused() end
							local targets = (type(obj.items) == "table" and #obj.items > 0) and obj.items or { obj.item }
							local res, extra = GearMaint.tryCraftQuestItem(targets, actDef.giver, abortFn)
							if res == "need_gather" and type(extra) == "string" then
								LV.status = "Mine " .. extra .. " (Main)"
								doGatherItemStep(extra, actDef.giver or "MinerBrock", abortFn)
							elseif res == "fail" then
								LV.questFailCount[actId] = (LV.questFailCount[actId] or 0) + 1
								if LV.questFailCount[actId] >= 3 then
									LV.questBlacklist[actId] = now + 90
									LV.questFailCount[actId] = 0
									if LV.committedQuestId == actId then LV.committedQuestId = nil end
								end
								task.wait(0.5)
							else
								task.wait(0.35)
							end
							return
						elseif (obj.kind == "talk" or obj.kind == "deliver") and type(obj.who) == "string" then
							if (now - QR.lastTalkAt) >= 1.2 then
								talkWithFailGuard(actId, obj.who, now)
							end
							task.wait(0.45)
							return
						elseif obj.kind == "reach" then
							local pos = parseVec3(obj.at) or findNearestQuestPlace(getQuestPlaceKey(obj), hrp and hrp.Position)
							if pos and hrp and (hrp.Position - pos).Magnitude > 6 then
								moveToCFrame(CFrame.new(pos + Vector3.new(0, 2, 0)), nil, function()
									return (not S.level.enabled) or isGuardPaused()
								end)
							end
							task.wait(0.35)
							return
						elseif obj.kind == "train" then
							local dummy = findTrainingDummy()
							if dummy then
								engageWithStuckGuard(dummy, dt, now)
								RunService.Heartbeat:Wait()
								return
							end
						end
					end
				end
			end
		end

		-- Phase 1D: Prioritize active Daily Board combat contract target before generic mob grind
		local dMobId, dHave, dCount, dZoneCF, dZoneName, dLive = pickActiveDailyMob(myLevel)
		if dMobId then
			LV.targetText = ("Daily: %s (%d/%d)"):format(dMobId, tonumber(dHave) or 0, tonumber(dCount) or 1)
			local dTarget = (dLive and isMobAlive(dLive, true)) and dLive or findFreshMobById(dMobId, now, true)
			if dTarget and isMobAlive(dTarget, true) then
				LV.status = "Daily Grind: " .. getMobDisplayName(dTarget)
				engageWithStuckGuard(dTarget, dt, now, true)
				RunService.Heartbeat:Wait()
				return
			elseif dZoneCF and hrp and (hrp.Position - dZoneCF.Position).Magnitude > 24 and not isMoveActive() then
				LV.status = "Daily Glide -> " .. tostring(dZoneName or dMobId)
				moveToCFrame(dZoneCF + Vector3.new(0, 3.5, 0), nil, function()
					return (not S.level.enabled) or isGuardPaused() or (findFreshMobById(dMobId, os.clock()) ~= nil)
				end)
				return
			end
		end

		-- Phase 2: Grind highest-XP level-matched mob on current floor (or auto-advance floor if outleveled)
		local pick, maxNonBossLvl = pickBestLevelingMob(myLevel, now)
		if tryAutoAdvanceFloor(now, myLevel, maxNonBossLvl) then
			return
		end
		if not pick then
			LV.status = "No Mobs Found"
			LV.targetText = "-"
			task.wait(0.5)
			return
		end

		local grindMaxLvl = myLevel + (tonumber(S.level.maxMobDelta) or 1)
		local grindCenter = pick.zoneCF and pick.zoneCF.Position or nil
		LV.targetText = ("%s (Lv.%d · %d XP)"):format(pick.mobId, pick.level, pick.xp)
		local targetMob = (pick.liveMob and isMobAlive(pick.liveMob) and not isMobBlacklisted(pick.liveMob, now)) and pick.liveMob
			or findFreshMobById(pick.mobId, now, false, grindCenter, grindCenter and 140 or nil, grindMaxLvl)

		if targetMob and isMobAlive(targetMob) then
			LV.status = "Grinding " .. getMobDisplayName(targetMob)
			engageWithStuckGuard(targetMob, dt, now)
			RunService.Heartbeat:Wait()
		elseif pick.zoneCF and hrp then
			if (hrp.Position - pick.zoneCF.Position).Magnitude > 24 and not isMoveActive() then
				LV.status = "Gliding -> " .. tostring(pick.zoneName or pick.mobId)
				moveToCFrame(pick.zoneCF + Vector3.new(0, 3.5, 0), nil, function()
					return (not S.level.enabled) or isGuardPaused()
						or (findFreshMobById(pick.mobId, os.clock(), false, grindCenter, 140, grindMaxLvl) ~= nil)
				end)
			else
				LV.status = "Waiting Spawn (" .. pick.mobId .. ")"
				task.wait(0.25)
			end
		else
			task.wait(0.25)
		end
	end)

	-- ========================================================================
	-- AUTO FLOOR BOSS (TRAVEL -> ENTER -> BEHIND ATTACH + AOE EVADE + BACK OFF + LOOP)
	-- ========================================================================
	local BR = {
		status       = "Idle",
		targetText   = "-",
		estimatedClears = 0,
		floor        = 1,
		backingOff   = false,
		sawBossAlive = false,
		bossClearAt  = 0,
		lastPromptAt = 0,
		lastTravelAt = 0,
		lastLootAt   = 0,
		prevPosMode  = nil,
		prevAutoSkills = nil,
		kiteUntil    = 0,
		kiteCooldownUntil = 0,
		kiteGoal     = nil,
	}
	ClientCtx.BossRunner = BR

	-- Auto-respond to BossEvent("Choose", choices) when AutoFloorBoss is active so room selection never stalls
	task.spawn(function()
		local rem = LS.getRemotes()
		local be = rem and rem.BossEvent
		local brReq = rem and rem.BossRequest
		if not (be and be:IsA("RemoteEvent") and brReq and brReq:IsA("RemoteEvent")) then return end
		regConn(be.OnClientEvent:Connect(function(evName, payload)
			if not isAliveEpoch() or not (S.boss and S.boss.enabled and S.boss.autoEnter) then return end
			if evName == "Choose" and type(payload) == "table" then
				local pickId = nil
				for _, entry in ipairs(payload) do
					if type(entry) == "table" and entry.id ~= nil and entry.open ~= false then
						pickId = entry.id
						break
					end
				end
				if pickId ~= nil then
					task.delay(0.15, function()
						if isAliveEpoch() and S.boss and S.boss.enabled then
							pcall(brReq.FireServer, brReq, "Enter", pickId)
						end
					end)
				end
			end
		end))
	end)

	local function isInBossRoomNow(hrp)
		if LocalPlayer:GetAttribute("BossFight") ~= nil then return true end
		if hrp and hrp.Position.X > 4000 then return true end
		return false
	end

	local function findBossRoomTargets(hrp)
		if not hrp then return nil, nil, {} end
		local md = LS.shared("MobData") or {}
		local mobsTbl = (type(md.mobs) == "table") and md.mobs or md
		local bestBoss, bestBossD = nil, math.huge
		local bestAdd, bestAddD = nil, math.huge
		local addsList = {}
		local myPos = hrp.Position

		for _, h in ipairs(getAllMobs()) do
			if isMobAlive(h) then
				local cf = getMobCF(h)
				if cf then
					local d = (cf.Position - myPos).Magnitude
					if d <= 360 then
						local mId = getMobId(h)
						local mDef = (type(mId) == "string") and mobsTbl[mId] or nil
						local isMainBoss = (type(mDef) == "table" and mDef.boss ~= nil) or isBossModel(h)
						if isMainBoss then
							if d < bestBossD then bestBoss, bestBossD = h, d end
						else
							table.insert(addsList, { handle = h, pos = cf.Position, dist = d })
							if d < bestAddD then bestAdd, bestAddD = h, d end
						end
					end
				end
			end
		end
		return bestBoss, bestAdd, addsList
	end

	local function stepTowardSafePoint(ch, hrp, goalPos, dt)
		local hum = type(ClientCtx.getHum) == "function" and ClientCtx.getHum(ch) or (ch and ch:FindFirstChildOfClass("Humanoid"))
		if ch:GetAttribute("Ragdolled") == true or (hum and (hum:GetState() == Enum.HumanoidStateType.Ragdoll or hum:GetState() == Enum.HumanoidStateType.FallingDown)) then
			return false
		end
		local delta = Vector3.new(goalPos.X - hrp.Position.X, 0, goalPos.Z - hrp.Position.Z)
		local dist = delta.Magnitude
		if dist <= 0.6 then return true end
		local inRoom = isInBossRoomNow(hrp)
		local safeLongSpd = math.clamp(tonumber(S.travel.glideSpeed) or 24, 14, 34)
		local spd = (inRoom and dist <= 75) and math.clamp(tonumber(S.farm.attachSpeed) or 30, 14, 80) or safeLongSpd
		local ms = ClientCtx.MovementStatus
		if inRoom and ms and type(ms.speedCap) == "number" and (os.clock() - (ms.lastCorrectionAt or 0)) < 6 then
			spd = math.min(spd, math.max(22, ms.speedCap))
		end
		local stepMax = (inRoom and dist <= 75) and math.max(tonumber(S.travel.safeStepMax) or 1.4, spd * 0.065) or (tonumber(S.travel.safeStepMax) or 1.4)
		local step = math.min(dist, spd * dt, stepMax)
		local dir = delta.Unit
		local nx = hrp.Position.X + dir.X * step
		local nz = hrp.Position.Z + dir.Z * step
		local standH = type(ClientCtx.getStandHeight) == "function" and ClientCtx.getStandHeight(ch) or 3.0
		local gy = type(ClientCtx.findGroundY) == "function" and ClientCtx.findGroundY(nx, nz, hrp.Position.Y) or nil
		if gy == nil then return false end
		local dy = math.clamp((gy + standH) - hrp.Position.Y, -1.6, 1.2)
		local nextPos = Vector3.new(nx, hrp.Position.Y + dy, nz)
		if type(ClientCtx.setRootCFrame) == "function" then
			ClientCtx.setRootCFrame(ch, CFrame.lookAt(nextPos, nextPos + dir))
		else
			hrp.CFrame = CFrame.lookAt(nextPos, nextPos + dir)
		end
		hrp.AssemblyLinearVelocity = Vector3.zero
		hrp.AssemblyAngularVelocity = Vector3.zero
		return false
	end

	local function findSafeEscapePoint(hrp, dangerCenter, desiredDist)
		local cur = hrp.Position
		local away = Vector3.new(cur.X - dangerCenter.X, 0, cur.Z - dangerCenter.Z)
		local baseAng = away.Magnitude > 0.2 and math.atan2(away.Z, away.X) or 0
		for _, off in ipairs({ 0, 0.55, -0.55, 1.1, -1.1, 1.65, -1.65, 2.2, -2.2 }) do
			local ang = baseAng + off
			local tx = dangerCenter.X + math.cos(ang) * desiredDist
			local tz = dangerCenter.Z + math.sin(ang) * desiredDist
			local gy = type(ClientCtx.findGroundY) == "function" and ClientCtx.findGroundY(tx, tz, cur.Y + 4.0) or nil
			if gy ~= nil and math.abs(gy - cur.Y) <= 10 then
				return Vector3.new(tx, gy + 3.0, tz)
			end
		end
		return nil
	end

	local function tryClickBossConfirmButton()
		local pgui = LocalPlayer:FindFirstChild("PlayerGui")
		if not pgui then return false end
		for _, d in ipairs(pgui:GetDescendants()) do
			if (d:IsA("TextButton") or d:IsA("ImageButton")) and d.Visible then
				local txt = d:IsA("TextButton") and tostring(d.Text or ""):lower() or ""
				local nm = tostring(d.Name or ""):lower()
				if txt == "enter" or txt == "start" or txt == "enter solo" or txt == "solo" or txt == "begin" or nm == "enterboss" or nm == "startraid" then
					if type(firesignal) == "function" then
						local ok = pcall(firesignal, d.Activated)
						if ok then return true end
					end
					if type(getconnections) == "function" then
						local ok, list = pcall(getconnections, d.Activated)
						if ok and type(list) == "table" and #list > 0 then
							for _, c in ipairs(list) do pcall(function() c:Fire() end) end
							return true
						end
					end
				end
			end
		end
		return false
	end

	local bossLastT = os.clock()
	spawnLoop("AutoFloorBoss", function()
		if not S.boss or not S.boss.enabled then
			if BR.status ~= "Idle" then
				BR.status = "Idle"
				BR.targetText = "-"
				BR.backingOff = false
				if BR.prevPosMode then
					S.farm.positionMode = BR.prevPosMode
					BR.prevPosMode = nil
				end
				if BR.prevAutoSkills ~= nil then
					S.farm.autoSkills = BR.prevAutoSkills
					BR.prevAutoSkills = nil
				end
				BR.kiteUntil = 0
				BR.kiteGoal = nil
				if type(ClientCtx.setNoclipOwner) == "function" then ClientCtx.setNoclipOwner("Combat", false) end
			end
			task.wait(0.25)
			return
		end

		if isGuardPaused() then
			BR.status = "Paused (Safety Guard)"
			task.wait(0.4)
			return
		end

		if S.boss.autoEnableParry then
			if not S.parry.enabled then S.parry.enabled = true end
			if not S.parry.parryMobs then S.parry.parryMobs = true end
			if not S.parry.dodgeEnabled then S.parry.dodgeEnabled = true end
			if not S.parry.autoClash then S.parry.autoClash = true end
		end
		if not BR.prevPosMode then
			BR.prevPosMode = S.farm.positionMode
		end
		if S.farm.positionMode ~= "Behind" then
			S.farm.positionMode = "Behind"
		end
		if S.boss.autoSkills then
			if BR.prevAutoSkills == nil then
				BR.prevAutoSkills = S.farm.autoSkills
			end
			S.farm.autoSkills = true
		end

		local ch = getChar()
		local hrp = getHRP(ch)
		local hum = type(ClientCtx.getHum) == "function" and ClientCtx.getHum(ch) or (ch and ch:FindFirstChildOfClass("Humanoid"))
		if not (ch and hrp and hum and hum.Health > 0) then
			BR.status = "Waiting Respawn..."
			BR.backingOff = false
			task.wait(0.5)
			return
		end

		local now = os.clock()
		local dt = math.clamp(now - bossLastT, 0.005, 0.06)
		bossLastT = now
		local curFloor = ClientCtx.getCurrentFloor()
		BR.floor = curFloor
		local myLvl = tonumber(LocalPlayer:GetAttribute("Level")) or 1
		local inRoom = isInBossRoomNow(hrp)

		-- State A: Outside Boss Room -> Check Min Level, Travel to BossDoor, Enter
		if not inRoom then
			BR.backingOff = false
			BR.sawBossAlive = false
			BR.countedRoom = false
			BR.bossClearAt = 0
			BR.targetText = "-"
			if myLvl < (tonumber(S.boss.minLevel) or 12) then
				BR.status = ("Waiting Lv.%d (cur Lv.%d)"):format(tonumber(S.boss.minLevel) or 12, myLvl)
				task.wait(0.6)
				return
			end
			if not S.boss.autoEnter then
				BR.status = "Ready (Auto Enter OFF)"
				task.wait(0.5)
				return
			end

			local doorPos = type(ClientCtx.findLiveBossDoorTarget) == "function" and ClientCtx.findLiveBossDoorTarget(curFloor) or nil
			local distToDoor = doorPos and (Vector3.new(hrp.Position.X, 0, hrp.Position.Z) - Vector3.new(doorPos.X, 0, doorPos.Z)).Magnitude or 9999
			if distToDoor > 11 then
				if distToDoor <= 30 then
					-- Step smoothly right into EnterPrompt range (<= 10m) instead of restarting full travelToBossDoor
					BR.status = ("Approaching F%d BossDoor (%.0fm)"):format(curFloor, distToDoor)
					stepTowardSafePoint(ch, hrp, doorPos, dt)
					RunService.Heartbeat:Wait()
					return
				end
				if (not isMoveActive()) and (now - BR.lastTravelAt) >= 4.0 then
					BR.lastTravelAt = now
					BR.status = ("Traveling -> F%d BossDoor"):format(curFloor)
					if type(ClientCtx.travelToBossDoor) == "function" then
						ClientCtx.travelToBossDoor(curFloor)
					end
				else
					BR.status = ("Gliding -> F%d BossDoor (%.0fm)"):format(curFloor, distToDoor)
				end
				task.wait(0.35)
				return
			end

			-- Within 18m of BossDoor: trigger prompt & any confirmation button
			BR.status = ("Entering F%d BossDoor..."):format(curFloor)
			if (now - BR.lastPromptAt) >= 1.2 then
				BR.lastPromptAt = now
				if type(ClientCtx.triggerNearestPrompt) == "function" then
					ClientCtx.triggerNearestPrompt(hrp.Position, 24)
				end
				tryClickBossConfirmButton()
			end
			task.wait(0.35)
			return
		end

		-- State B: Inside Boss Room
		local mainBoss, addMob, addsList = findBossRoomTargets(hrp)
		local target = nil
		if S.boss.clearAddsFirst and addMob then
			target = addMob
		else
			target = mainBoss or addMob
		end

		if not target then
			BR.targetText = "-"
			BR.backingOff = false
			if type(ClientCtx.setNoclipOwner) == "function" then ClientCtx.setNoclipOwner("Combat", false) end
			if (now - BR.lastLootAt) >= 1.2 then
				BR.lastLootAt = now
				if type(ClientCtx.triggerNearestPrompt) == "function" then
					ClientCtx.triggerNearestPrompt(hrp.Position, 18)
				end
			end
			if BR.sawBossAlive then
				if BR.bossClearAt == 0 then
					BR.bossClearAt = now
				end
				local clearElapsed = now - BR.bossClearAt
				-- A lost target is not a reward acknowledgement. Count at most once per room.
				if clearElapsed >= 8 and not BR.countedRoom then
					BR.estimatedClears = BR.estimatedClears + 1
					BR.countedRoom = true
				end
				if clearElapsed >= 8.0 and S.boss.autoLoop then
					BR.status = "Possible clear; reward unconfirmed"
					if (now - BR.lastPromptAt) >= 1.5 then
						BR.lastPromptAt = now
						if type(ClientCtx.triggerNearestPrompt) == "function" then
							ClientCtx.triggerNearestPrompt(hrp.Position, 60)
						end
					end
				else
					BR.status = ("Target missing (%.0fs)"):format(clearElapsed)
				end
			else
				BR.status = "Waiting Boss / Cutscene..."
			end
			task.wait(0.3)
			return
		end

		BR.sawBossAlive = true
		BR.bossClearAt = 0
		local tName = getMobDisplayName(target)
		local tHp = tonumber(target:GetAttribute("Health")) or 0
		local tMax = tonumber(target:GetAttribute("MaxHealth")) or 1
		local tPct = math.clamp(math.floor((tHp / math.max(tMax, 1)) * 100), 0, 100)
		BR.targetText = ("%s (%d%%)"):format(tName, tPct)

		-- 1) Health & Potion / Back-off Survival
		local hpPct = (hum.MaxHealth > 0) and ((hum.Health / hum.MaxHealth) * 100) or 100
		if hpPct <= (tonumber(S.boss.potionPct) or 65) then
			if type(ClientCtx.useBestHealConsumable) == "function" then
				pcall(ClientCtx.useBestHealConsumable, hpPct)
			end
		end
		if S.boss.backOffLowHp then
			if hpPct <= (tonumber(S.boss.backOffPct) or 28) then
				BR.backingOff = true
			elseif BR.backingOff and hpPct >= (tonumber(S.boss.resumePct) or 55) then
				BR.backingOff = false
			end
		else
			BR.backingOff = false
		end

		local pe = ClientCtx.PE
		local apBusy = pe and (
			pe.activeClash == true
			or pe.activePin == true
			or (type(pe.jumpingUntil) == "number" and now < pe.jumpingUntil)
			or (type(pe.defendingUntil) == "number" and now < pe.defendingUntil)
		)

		if BR.backingOff then
			BR.status = ("Back Off (HP %d%% -> %d%%)"):format(math.floor(hpPct), tonumber(S.boss.resumePct) or 75)
			if not apBusy then
				local mcf = getMobCF(target)
				if mcf then
					local safePt = findSafeEscapePoint(hrp, mcf.Position, 30)
					if safePt then
						if type(ClientCtx.setNoclipOwner) == "function" then ClientCtx.setNoclipOwner("Combat", true) end
						stepTowardSafePoint(ch, hrp, safePt, dt)
					end
				end
			end
			RunService.Heartbeat:Wait()
			return
		end

		-- 2) Red AoE Circle Evasion (step smoothly outside big red SERVER_AOE circles, then re-attach behind!)
		if S.boss.evadeAoE and (not apBusy) and pe and type(pe.getActiveAoEDanger) == "function" then
			local aoeCenter, aoeRad, _, aoeSrc = pe.getActiveAoEDanger(hrp.Position)
			if aoeCenter and aoeRad then
				local safePt = findSafeEscapePoint(hrp, aoeCenter, aoeRad + 3.5)
				if safePt then
					BR.status = "Evading AoE (" .. tostring(aoeSrc) .. ")"
					if type(ClientCtx.setNoclipOwner) == "function" then ClientCtx.setNoclipOwner("Combat", true) end
					stepTowardSafePoint(ch, hrp, safePt, dt)
					RunService.Heartbeat:Wait()
					return
				end
			end
		end

		-- 2B) Smart Add-Kiting: pull fast Boss ~56m away from slow adds (e.g. 9 st/s Sentinels) for clean 1v1 windows!
		if S.boss.kiteAdds and (not S.boss.clearAddsFirst) and mainBoss and target == mainBoss and #addsList > 0 and (not apBusy) then
			local closeSum, closeCnt = Vector3.zero, 0
			local minAddDist = math.huge
			for _, a in ipairs(addsList) do
				if a.dist < minAddDist then minAddDist = a.dist end
				-- Trigger add-kiting BEFORE slow Sentinels enter halberd swing range (28m instead of 22m)
				if a.dist <= 28 then
					closeSum = closeSum + a.pos
					closeCnt = closeCnt + 1
				end
			end
			if now < BR.kiteUntil and BR.kiteGoal then
				local dGoal = Vector3.new(BR.kiteGoal.X - hrp.Position.X, 0, BR.kiteGoal.Z - hrp.Position.Z).Magnitude
				if dGoal <= 5.0 or minAddDist >= 40 then
					BR.kiteUntil = 0
					BR.kiteGoal = nil
				else
					BR.status = "Kiting Adds (Pulling Boss 1v1)"
					if type(ClientCtx.setNoclipOwner) == "function" then ClientCtx.setNoclipOwner("Combat", true) end
					stepTowardSafePoint(ch, hrp, BR.kiteGoal, dt)
					RunService.Heartbeat:Wait()
					return
				end
			elseif closeCnt > 0 and now >= BR.kiteCooldownUntil then
				local bossCF = getMobCF(mainBoss)
				local bossDist = bossCF and (bossCF.Position - hrp.Position).Magnitude or 999
				if bossDist <= 38 then
					local avgAddPos = closeSum / closeCnt
					local escapePt = findSafeEscapePoint(hrp, avgAddPos, 60)
					if escapePt then
						BR.kiteGoal = escapePt
						BR.kiteUntil = now + 1.85
						BR.kiteCooldownUntil = now + 4.5
						BR.status = "Kiting Adds (Pulling Boss 1v1)"
						if type(ClientCtx.setNoclipOwner) == "function" then ClientCtx.setNoclipOwner("Combat", true) end
						stepTowardSafePoint(ch, hrp, BR.kiteGoal, dt)
						RunService.Heartbeat:Wait()
						return
					end
				end
			end
		end

		-- 3) Engage Behind + M1/Skills (yields cleanly to Auto Parry / Dodge / Jump / Clash)
		BR.status = "Fighting " .. tName
		local engageFn = ClientCtx.Combat and ClientCtx.Combat.engageTargetStep
		if type(engageFn) == "function" then
			engageFn(target, dt, function()
				return S.boss.enabled and not isGuardPaused() and not BR.backingOff
			end, false)
		end
		RunService.Heartbeat:Wait()
	end)
end)() end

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
			elseif evName == "GatherRefused" and (S.gather.enabled or (S.chop and S.chop.enabled)) then
				if lastTriedGatherNode then
					local fails = (nodeFailCount[lastTriedGatherNode] or 0) + 1
					nodeFailCount[lastTriedGatherNode] = fails
					nodeCooldownUntil[lastTriedGatherNode] = os.clock() + math.min(60, 14 * fails)
				end
				activeGatherNode = nil
				activeGatherSince = 0
				getActiveSkillState().status = tostring(arg1 or "Refused")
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
						local isBoss = (m:GetAttribute("Miniboss") == true) or (m:GetAttribute("Boss") == true) or (type(def) == "table" and (def.miniboss or def.boss) == true)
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

-- ============================================================================
-- FLUFFY (LINK START) — 07B AUTO TAMING (PATROL, TRUST APPROACH & PERFECT FEED)
-- ============================================================================
do (function()
	local Players    = game:GetService("Players")
	local RunService = game:GetService("RunService")
	local Workspace  = game:GetService("Workspace")
	local LocalPlayer = Players.LocalPlayer

	local S, LS         = ClientCtx.S, ClientCtx.LS
	local isAliveEpoch  = ClientCtx.isAliveEpoch
	local regConn       = ClientCtx.regConn
	local regCleanup    = ClientCtx.regCleanup
	local regTask       = ClientCtx.regTask
	local spawnLoop     = ClientCtx.spawnLoop
	local getHRP        = ClientCtx.getHRP
	local isLocalAlive  = ClientCtx.isLocalAlive
	local getMobCF      = ClientCtx.getMobCF
	local getMobId      = ClientCtx.getMobId
	local isMobAlive    = ClientCtx.isMobAlive
	local getAllMobs    = ClientCtx.getAllMobs
	local resolveMobHandle = ClientCtx.resolveMobHandle
	local getSpawnZoneForMob = ClientCtx.getSpawnZoneForMob
	local moveToCFrame  = ClientCtx.moveToCFrame
	local cancelMove    = ClientCtx.cancelMove
	local notify        = ClientCtx.notify

	-- Verified against ReplicatedStorage.Shared.FamiliarData & MountData (place=126607615038559)
	local TAME_CATALOG = {
		{ label = "Wolf (Wolf Cub)",             mobId = "Wolf",             species = "WolfCub",      taming = 0,  isMount = false, food = "Boar Skewer" },
		{ label = "Ragout Rabbit",               mobId = "RagoutRabbit",     species = "RagoutRabbit", taming = 0,  isMount = false, food = "Marigold" },
		{ label = "Snow Rabbit",                 mobId = "SnowRabbit",       species = "SnowRabbit",   taming = 0,  isMount = false, food = "Marigold" },
		{ label = "Truffle Mole",                mobId = "TruffleMole",      species = "TruffleMole",  taming = 0,  isMount = false, food = "Peanuts" },
		{ label = "Trembling Ox (Ox Calf)",      mobId = "TremblingOx",      species = "OxCalf",       taming = 10, isMount = false, food = "Aloe" },
		{ label = "Storm Hornet (Hornet)",       mobId = "StormHornet",      species = "Hornet",       taming = 10, isMount = false, food = "Tremble Shortcake" },
		{ label = "Whip Spider (Silkling)",      mobId = "WhipSpider",       species = "Silkling",     taming = 20, isMount = false, food = "Moth Wings" },
		{ label = "Hollow Owl (Owlet)",          mobId = "HollowOwl",        species = "Owlet",        taming = 20, isMount = false, food = "Moth Wings" },
		{ label = "Mistwood Squirrel (Nutkin)",  mobId = "AcornHoarder",     species = "Nutkin",       taming = 20, isMount = false, food = "Hoarded Acorns" },
		{ label = "Burl Lurker (Burlkin)",       mobId = "BurlLurker",       species = "Burlkin",      taming = 20, isMount = false, food = "Tree Sap" },
		{ label = "Giant Truffle Mole (Mount)",  mobId = "GiantTruffleMole", species = "GiantMole",    taming = 75, isMount = true,  food = "Rodeo / Dig" },
		{ label = "Mistbough Leo (Mount)",       mobId = "MistboughLeo",     species = "MistLeo",      taming = 75, isMount = true,  food = "Parry 4x" },
	}

	local BY_LABEL = {}
	local BY_MOBID = {}
	local TAME_DROPDOWN_VALUES = { "All Tameable" }
	for _, entry in ipairs(TAME_CATALOG) do
		BY_LABEL[entry.label] = entry
		BY_MOBID[entry.mobId] = entry
		table.insert(TAME_DROPDOWN_VALUES, entry.label)
	end
	ClientCtx.TameCatalog = TAME_CATALOG
	ClientCtx.TameDropdownValues = TAME_DROPDOWN_VALUES

	ClientCtx.TameState = {
		status        = "Idle",
		activeMob     = "None",
		phase         = "idle",
		trust         = 0,
		trustNeed     = 0,
		requiredFood  = "-",
		rolledCount   = 0,
		killedCount   = 0,
		friendlyFound = 0,
		tamedCount    = 0,
		nearbyCount   = 0,
	}
	local TS = ClientCtx.TameState

	local visitedHandles = {} -- [handle] = expireClock (os.clock() + 605)
	local activeFeedHandle = nil
	local lastFeedFireAt = 0
	local lastMountTameAt = 0
	local lastZoneGlideAt = 0
	local lastHopAt = 0

	local function isGuardPaused()
		local c = ClientCtx.Combat
		return c ~= nil and (c.playerGuardPaused == true or c.staffGuardPaused == true)
	end

	local function getPlayerTamingStat()
		local v = LocalPlayer:GetAttribute("StatTaming")
			or LocalPlayer:GetAttribute("Taming")
			or LocalPlayer:GetAttribute("Stat_Taming")
			or LocalPlayer:GetAttribute("TamingSkill")
		return tonumber(v) or 0
	end

	local function isMobPassive(mobId)
		local md = LS.shared("MobData")
		local def = md and mobId and md[mobId]
		if type(def) == "table" then
			return def.attacks == nil or #def.attacks == 0
		end
		return mobId == "RagoutRabbit" or mobId == "SnowRabbit" or mobId == "TruffleMole"
	end

	local function getFoodLabelForHandle(handle)
		local mobId = handle and handle:GetAttribute("MobId")
		local cat = mobId and BY_MOBID[mobId]
		if cat then return cat.food end
		local fd = LS.shared("FamiliarData")
		if fd and type(fd.forMob) == "function" and mobId then
			local sp = fd.forMob(mobId)
			if sp and type(fd.tameFoodOf) == "function" then
				local foodId = fd.tameFoodOf(sp)
				local idMod = LS.shared("ItemData")
				local item = idMod and idMod.Items and foodId and idMod.Items[foodId]
				return (item and item.name) or tostring(foodId or "-")
			end
		end
		return "-"
	end

	local function getAllMobHandles()
		local ms = LS.ps("MobState")
		if ms and type(ms.handles) == "function" then
			local ok, list = pcall(ms.handles)
			if ok and type(list) == "table" then
				return list
			end
		end
		-- Fallback to getAllMobs if MobState is unavailable
		local out = {}
		local mobs = getAllMobs(S.tame.maxRange or 1200, false)
		for _, m in ipairs(mobs) do
			local h = resolveMobHandle(m)
			if h then table.insert(out, h) end
		end
		return out
	end

	local function getHandlePos(handle)
		if not handle or not handle.Parent then return nil end
		local cf = getMobCF(handle)
		if cf then return cf.Position end
		if handle:IsA("CFrameValue") then
			return handle.Value.Position
		end
		return nil
	end

	local function findActiveFriendlyHandle()
		local nowServer = Workspace:GetServerTimeNow()
		local uid = LocalPlayer.UserId
		local handles = getAllMobHandles()
		for _, h in ipairs(handles) do
			if h and h.Parent then
				if h:GetAttribute("FriendlyTo") == uid then
					local untilT = tonumber(h:GetAttribute("FriendlyUntil")) or 0
					if untilT > nowServer then
						return h, "familiar"
					end
				end
				if h:GetAttribute("MountTamer") == uid then
					return h, "mount"
				end
			end
		end
		return nil, nil
	end

	local function isTargetAllowed(mobId)
		local cat = BY_MOBID[mobId]
		if not cat then return false end
		local sel = tostring(S.tame.targetMob or "All Tameable")
		if sel == "All Tameable" then
			if cat.isMount and not S.tame.includeMounts then
				return false
			end
			-- If player's Taming stat is readable and lower than required, skip un-tameable high-floor mobs in All mode
			local tStat = getPlayerTamingStat()
			if cat.taming > 0 and tStat < cat.taming then
				return false
			end
			return true
		end
		local chosen = BY_LABEL[sel]
		if chosen then
			return chosen.mobId == mobId
		end
		return mobId == sel
	end

	local function pruneVisited()
		local now = os.clock()
		for h, exp in pairs(visitedHandles) do
			if not h or not h.Parent or exp <= now then
				visitedHandles[h] = nil
			end
		end
	end

	local function findNearestPatrolTarget(ignoreVisited)
		local hrp = getHRP()
		if not hrp then return nil, 0 end
		local myPos = hrp.Position
		local maxRange = tonumber(S.tame.maxRange) or 1200
		local now = os.clock()
		local handles = getAllMobHandles()
		local bestH, bestDist = nil, math.huge
		local totalMatching = 0

		for _, h in ipairs(handles) do
			if h and h.Parent then
				local mobId = h:GetAttribute("MobId")
				if mobId and isTargetAllowed(mobId) then
					local hp = tonumber(h:GetAttribute("Health"))
					if hp == nil or hp > 0 then
						local pos = getHandlePos(h)
						if pos then
							local d = (pos - myPos).Magnitude
							if d <= maxRange then
								totalMatching += 1
								local exp = visitedHandles[h]
								if ignoreVisited or not exp or exp <= now then
									if d < bestDist then
										bestDist = d
										bestH = h
									end
								end
							end
						end
					end
				end
			end
		end
		return bestH, bestDist, totalMatching
	end

	local function safeApproachPos(mobPos, desiredRadius)
		local hrp = getHRP()
		if not hrp then return CFrame.new(mobPos) end
		local flat = Vector3.new(hrp.Position.X - mobPos.X, 0, hrp.Position.Z - mobPos.Z)
		local dir = flat.Magnitude > 0.25 and flat.Unit or Vector3.new(1, 0, 0)
		local targetPos = mobPos + dir * desiredRadius
		return CFrame.lookAt(targetPos, Vector3.new(mobPos.X, targetPos.Y, mobPos.Z))
	end

	-- Hook FamiliarEvent & MountEvent for instant Friendly detection & Auto Perfect Feed
	local function bindTameRemotes()
		local rem = LS.getRemotes()
		if not rem then return end

		if rem.FamiliarEvent then
			regConn(rem.FamiliarEvent.OnClientEvent:Connect(function(kind, handle, a, b, c, d)
				if not isAliveEpoch() then return end

				if kind == "Befriend" and typeof(handle) == "Instance" then
					TS.friendlyFound += 1
					local mobId = handle:GetAttribute("MobId") or tostring(a or "Pet")
					local food = getFoodLabelForHandle(handle)
					TS.activeMob = tostring(handle:GetAttribute("DisplayName") or mobId)
					TS.requiredFood = food
					if S.tame.enabled then
						cancelMove()
						notify("Auto Tame", ("Friendly %s ditemukan! Makanan: %s"):format(TS.activeMob, food), 4.5)
					end

				elseif kind == "Feed" and typeof(handle) == "Instance" and typeof(a) == "number" and typeof(b) == "number" and typeof(c) == "number" then
					activeFeedHandle = handle
					TS.phase = "feed"
					TS.status = "Feeding (Perfect)..."
					if S.tame.autoPerfectFeed then
						local startTime = a
						local duration = b
						local centre = c
						local biasSec = (tonumber(S.tame.feedBiasMs) or 0) / 1000
						local targetServerTime = startTime + (centre * duration) + biasSec
						local deadline = os.clock() + math.max(duration + 0.5, 2.0)

						regTask(task.spawn(function()
							while isAliveEpoch() and activeFeedHandle == handle and os.clock() < deadline do
								local nowSrv = Workspace:GetServerTimeNow()
								local remSec = targetServerTime - nowSrv
								if remSec <= 0.012 then
									local r = LS.getRemotes()
									if r and r.FamiliarRequest then
										pcall(r.FamiliarRequest.FireServer, r.FamiliarRequest, "FeedPress", Workspace:GetServerTimeNow())
									end
									activeFeedHandle = nil
									break
								end
								if remSec > 0.06 then
									task.wait(math.min(remSec - 0.03, 0.05))
								else
									task.wait()
								end
							end
						end))
					end

				elseif kind == "FeedResult" then
					if activeFeedHandle == handle then
						activeFeedHandle = nil
					end

				elseif kind == "Tamed" then
					activeFeedHandle = nil
					TS.tamedCount += 1
					TS.phase = "tamed"
					TS.status = "Tamed!"
					notify("Auto Tame", "Pet berhasil di-tame!", 4.5)

				elseif kind == "TameOver" then
					if activeFeedHandle == handle then
						activeFeedHandle = nil
					end
				end
			end))
		end

		if rem.MountEvent then
			regConn(rem.MountEvent.OnClientEvent:Connect(function(kind, handle)
				if not isAliveEpoch() then return end
				if kind == "ChaseStart" and typeof(handle) == "Instance" then
					TS.friendlyFound += 1
					if S.tame.enabled then
						cancelMove()
						notify("Auto Tame", "Mount chase dimulai! Parry sampai tired.", 4.5)
					end
				elseif kind == "Tamed" then
					TS.tamedCount += 1
					TS.status = "Mount Tamed!"
					notify("Auto Tame", "Mount berhasil di-tame!", 4.5)
				end
			end))
		end
	end

	bindTameRemotes()

	-- Exposed helper actions for UI buttons
	function ClientCtx.resetTameCooldowns()
		table.clear(visitedHandles)
		notify("Auto Tame", "Cooldown patrol mob di-reset.", 2.0)
	end

	function ClientCtx.glideToNearestTameable()
		local h, dist = findNearestPatrolTarget(true)
		if not h then
			notify("Auto Tame", "Tidak ada mob tameable yang cocok di sekitar.", 2.5)
			return
		end
		local pos = getHandlePos(h)
		if not pos then return end
		local name = tostring(h:GetAttribute("DisplayName") or h:GetAttribute("MobId") or "Mob")
		notify("Auto Tame", ("Gliding ke %s (%dm)..."):format(name, math.floor(dist)), 2.5)
		task.spawn(function()
			moveToCFrame(safeApproachPos(pos, 24), nil, function()
				return not isAliveEpoch() or not h.Parent
			end)
		end)
	end

	regCleanup(function()
		activeFeedHandle = nil
		table.clear(visitedHandles)
	end)

	-- Main Auto Tame loop
	spawnLoop("AutoTame", function()
		if not isAliveEpoch() then return end
		if not S.tame.enabled then
			TS.status = "Idle"
			TS.phase = "idle"
			task.wait(0.4)
			return
		end
		if isGuardPaused() then
			TS.status = "Paused (Guard)"
			task.wait(0.4)
			return
		end
		if not isLocalAlive() then
			TS.status = "Waiting Respawn"
			task.wait(0.5)
			return
		end

		pruneVisited()
		local hrp = getHRP()
		if not hrp then
			task.wait(0.3)
			return
		end

		-- Priority 1: Handle active Friendly Familiar or Mount Chase
		local friendlyH, friendlyKind = findActiveFriendlyHandle()
		if friendlyH then
			local fPos = getHandlePos(friendlyH)
			local fName = tostring(friendlyH:GetAttribute("DisplayName") or friendlyH:GetAttribute("MobId") or "Pet")
			local mobId = tostring(friendlyH:GetAttribute("MobId") or "")
			TS.activeMob = fName
			TS.requiredFood = getFoodLabelForHandle(friendlyH)

			if friendlyKind == "mount" then
				TS.phase = "mount"
				local mPhase = tostring(friendlyH:GetAttribute("MountPhase") or "")
				local parries = tonumber(friendlyH:GetAttribute("MountParries")) or 0
				local need = tonumber(friendlyH:GetAttribute("MountNeed")) or 4
				TS.trust = parries
				TS.trustNeed = need
				if mPhase == "tired" then
					TS.status = ("Mount Tired: %s"):format(fName)
					if fPos and S.tame.autoApproach and (fPos - hrp.Position).Magnitude > 10 then
						moveToCFrame(safeApproachPos(fPos, 7), nil, function()
							return not S.tame.enabled or not friendlyH.Parent or friendlyH:GetAttribute("MountPhase") ~= "tired"
						end)
					end
					if S.tame.autoMountTame and (os.clock() - lastMountTameAt) > 1.2 then
						local r = LS.getRemotes()
						if r and r.MountRequest then
							lastMountTameAt = os.clock()
							pcall(r.MountRequest.FireServer, r.MountRequest, "Tame", friendlyH)
						end
					end
				else
					TS.status = ("Mount Chase: %s (%d/%d)"):format(fName, parries, need)
				end
				task.wait(0.2)
				return
			end

			-- Familiar handling
			local tamePhase = tostring(friendlyH:GetAttribute("TamePhase") or "")
			local trust = tonumber(friendlyH:GetAttribute("TameTrust")) or 0
			local need = tonumber(friendlyH:GetAttribute("TameNeed")) or 5
			TS.trust = trust
			TS.trustNeed = need

			if S.tame.stopOnFriendly and tamePhase ~= "ready" then
				TS.phase = "friendly"
				TS.status = ("Friendly Found: %s (Manual)"):format(fName)
				task.wait(0.3)
				return
			end

			if tamePhase == "ready" then
				TS.phase = "ready"
				TS.status = ("Ready to Feed: %s (%s)"):format(fName, TS.requiredFood)
				if fPos then
					local d = (fPos - hrp.Position).Magnitude
					if d > 8.0 and S.tame.autoApproach then
						moveToCFrame(safeApproachPos(fPos, 5.5), nil, function()
							return not S.tame.enabled or not friendlyH.Parent or friendlyH:GetAttribute("TamePhase") ~= "ready"
						end)
					elseif d <= 9.2 and S.tame.autoFeed and activeFeedHandle ~= friendlyH and (os.clock() - lastFeedFireAt) > 1.8 then
						local r = LS.getRemotes()
						if r and r.FamiliarRequest then
							lastFeedFireAt = os.clock()
							pcall(r.FamiliarRequest.FireServer, r.FamiliarRequest, "Feed", friendlyH)
						end
					end
				end
				task.wait(0.2)
				return
			elseif tamePhase == "test" then
				TS.phase = "test"
				local passive = isMobPassive(mobId)
				TS.status = ("Trust Test: %s (%d/%d %s)"):format(fName, math.floor(trust), math.floor(need), passive and "Stand Still" or "Parry/Dodge")
				if fPos and S.tame.autoApproach then
					local d = (fPos - hrp.Position).Magnitude
					if passive then
						-- Passive mobs require standing still within 9 studs
						if d > 7.5 then
							moveToCFrame(safeApproachPos(fPos, 5.0), nil, function()
								return not S.tame.enabled or not friendlyH.Parent or friendlyH:GetAttribute("TamePhase") ~= "test"
							end)
						end
					else
						-- Aggressive mobs: stay within test range (~8-11 studs), let Auto Parry handle attacks
						if d > 12.5 then
							moveToCFrame(safeApproachPos(fPos, 8.5), nil, function()
								return not S.tame.enabled or not friendlyH.Parent or friendlyH:GetAttribute("TamePhase") ~= "test"
							end)
						end
					end
				end
				task.wait(0.25)
				return
			else
				TS.phase = "friendly"
				TS.status = ("Friendly! Approaching %s"):format(fName)
				if fPos and S.tame.autoApproach then
					local d = (fPos - hrp.Position).Magnitude
					if d > 11.0 then
						moveToCFrame(safeApproachPos(fPos, 8.0), nil, function()
							return not S.tame.enabled or not friendlyH.Parent
								or friendlyH:GetAttribute("FriendlyTo") ~= LocalPlayer.UserId
								or friendlyH:GetAttribute("TamePhase") == "test"
						end)
					end
				end
				task.wait(0.25)
				return
			end
		end

		-- Priority 2: Patrol tameable mobs to trigger Befriend roll (<= 40 studs)
		TS.activeMob = "None"
		TS.phase = "patrol"
		if not S.tame.autoPatrol then
			TS.status = "Watching (Patrol Off)"
			task.wait(0.4)
			return
		end

		local targetH, targetDist, totalMatching = findNearestPatrolTarget(false)
		TS.nearbyCount = totalMatching or 0

		if not targetH then
			-- Try gliding to a known SpawnZone for the specifically chosen mob if none streamed nearby
			local sel = tostring(S.tame.targetMob or "All Tameable")
			local chosen = BY_LABEL[sel]
			if chosen and type(getSpawnZoneForMob) == "function" and (os.clock() - lastZoneGlideAt) > 15 then
				local zcf = getSpawnZoneForMob(chosen.mobId)
				if zcf and (zcf.Position - hrp.Position).Magnitude > 60 then
					lastZoneGlideAt = os.clock()
					TS.status = ("Moving to %s zone..."):format(chosen.mobId)
					moveToCFrame(zcf, nil, function()
						if not S.tame.enabled or not S.tame.autoPatrol then return true end
						local fh = findActiveFriendlyHandle()
						return fh ~= nil
					end)
					task.wait(0.3)
					return
				end
			end

			if tostring(S.tame.onFailedRoll or "") == "Server Hop" and TS.rolledCount > 0 and (os.clock() - lastHopAt) > 12 and type(ClientCtx.hopServer) == "function" then
				lastHopAt = os.clock()
				TS.status = "All rolled -> Server Hopping..."
				notify("Auto Tame", "Semua mob sudah di-roll. Server hopping untuk mob fresh...", 3.5)
				ClientCtx.hopServer()
				task.wait(2.0)
				return
			end

			TS.status = ("Waiting respawn/CD (Nearby: %d)"):format(TS.nearbyCount)
			task.wait(0.8)
			return
		end

		local tPos = getHandlePos(targetH)
		if not tPos then
			task.wait(0.2)
			return
		end

		local tName = tostring(targetH:GetAttribute("DisplayName") or targetH:GetAttribute("MobId") or "Mob")
		TS.status = ("Patrol: %s (%dm)"):format(tName, math.floor(targetDist))

		if targetDist > 30 then
			moveToCFrame(safeApproachPos(tPos, 24), nil, function()
				if not S.tame.enabled or not S.tame.autoPatrol then return true end
				if not targetH.Parent then return true end
				local fh = findActiveFriendlyHandle()
				return fh ~= nil
			end)
		end

		if not S.tame.enabled or not isAliveEpoch() then return end

		-- Dwell briefly inside 40 studs so server runs Befriend roll
		local dwellEnd = os.clock() + 1.15
		local becameFriendly = false
		while os.clock() < dwellEnd and S.tame.enabled and isAliveEpoch() and targetH.Parent do
			local fh = findActiveFriendlyHandle()
			if fh then
				becameFriendly = true
				break
			end
			task.wait(0.15)
		end

		if not becameFriendly and targetH.Parent then
			TS.rolledCount += 1
			local mode = tostring(S.tame.onFailedRoll or "Wait Cooldown")
			local combat = ClientCtx.Combat
			if mode == "Kill Failed Mob" and combat and type(combat.engageTargetStep) == "function" then
				TS.phase = "kill"
				TS.status = ("Killing Failed: %s"):format(tName)
				local killDeadline = os.clock() + 35
				local lastStepT = os.clock()
				local killed = false
				local abortedFriendly = false

				while os.clock() < killDeadline and S.tame.enabled and isAliveEpoch() and not isGuardPaused() and isLocalAlive() do
					if tostring(S.tame.onFailedRoll or "") ~= "Kill Failed Mob" then break end
					if findActiveFriendlyHandle() ~= nil then
						abortedFriendly = true
						break
					end
					if not targetH.Parent or not isMobAlive(targetH, false) then
						killed = true
						break
					end
					-- Never hit a mob that just became friendly
					if targetH:GetAttribute("FriendlyTo") == LocalPlayer.UserId then
						abortedFriendly = true
						break
					end
					local nowT = os.clock()
					local dt = math.clamp(nowT - lastStepT, 0.005, 0.08)
					lastStepT = nowT
					combat.engageTargetStep(targetH, dt, function()
						return S.tame.enabled and isAliveEpoch() and not isGuardPaused() and findActiveFriendlyHandle() == nil
					end, false)
					RunService.Heartbeat:Wait()
				end

				if killed then
					TS.killedCount += 1
				elseif not abortedFriendly and targetH.Parent then
					-- Timed out or stopped before kill; put on cooldown so we don't loop forever
					visitedHandles[targetH] = os.clock() + 605
				end
			else
				-- Server Befriend.rollsBack = 600s; mark visited so we move to the next mob immediately
				visitedHandles[targetH] = os.clock() + 605
			end
		end
		task.wait(0.1)
	end)
end)() end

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
	local TextService       = game:GetService("TextService")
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

	-- Suppress annoying "Join Link Start?" Roblox GroupService:PromptJoinAsync popup (DailyClient/ThanksClient)
	-- Safe single-install hookfunction in getgenv() (zero __namecall hook, zero C stack overflow)
	pcall(function()
		if type(hookfunction) ~= "function" then return end
		local gs = game:GetService("GroupService")
		if not gs or type(gs.PromptJoinAsync) ~= "function" then return end
		local genv = (type(getgenv) == "function" and getgenv()) or _G
		genv._FluffyGroupBlock = genv._FluffyGroupBlock or {}
		local gb = genv._FluffyGroupBlock
		gb.active = true
		if not gb.installed then
			local origPrompt
			origPrompt = hookfunction(gs.PromptJoinAsync, function(selfArg, groupId, ...)
				if gb.active then
					return Enum.GroupMembershipStatus.None
				end
				return origPrompt(selfArg, groupId, ...)
			end)
			gb.installed = true
		end
		regCleanup(function()
			gb.active = false
		end)
	end)

	-- ========================================================================
	-- 1B. TAMPERWATCH, NAMECALLWATCH, RENDERWATCH & CLIENTERROR TELEMETRY BYPASS
	-- ========================================================================
	-- Game builds >= PlaceVersion 4221 (F1) / 2613 (F2) monitor:
	--   1) Torso/Head CanCollide=false held >=3s while onFeet OR toggled 20+ times in 5s (TamperWatch)
	--   2) LocalPlayer.Idled connection cut (TamperWatch - NEVER touch LocalPlayer.Idled!)
	--   3) Humanoid.WalkSpeed / MoveSpeed deviation (CombatClient)
	--   4) C stack overflow on workspace:GetAttribute("NamecallProbe") (NamecallWatch)
	--   5) Stalled BindToRenderStep while RenderStepped runs (RenderWatch)
	-- Layer 1: Single-install zero-reentrancy RemoteEvent.FireServer hook blocking anti-cheat/watch telemetry on Remotes.ClientError.
	-- Layer 2: Disable ONLY TamperWatch's watchNoclip listeners via getconnections (keep Idled intact).
	local getCharBaseParts = ClientCtx.getCharBaseParts
	local function restoreSolidTorsoAndHead(ch, partsOpt)
		local parts = partsOpt or (type(getCharBaseParts) == "function" and getCharBaseParts(ch) or ch:GetDescendants())
		for _, p in ipairs(parts) do
			if p.Parent and p:IsA("BasePart") and (p.Name == "Torso" or p.Name == "UpperTorso" or p.Name == "LowerTorso" or p.Name == "Head") then
				p.CanCollide = true
			end
		end
	end

	local tamperBypassState = {
		namecallInstalled = false,
		connsDisarmed = 0,
		ceRefReady = false,
		suppressedCount = function()
			local genv = (type(getgenv) == "function" and getgenv()) or _G
			local tg = genv._FluffyTamperGuard
			return tg and tg.suppressed or 0
		end,
	}
	ClientCtx.TamperBypass = tamperBypassState

	pcall(function()
		local genv = (type(getgenv) == "function" and getgenv()) or _G
		genv._FluffyTamperGuard = genv._FluffyTamperGuard or {}
		local tg = genv._FluffyTamperGuard
		tg.active = true
		tg.suppressed = tg.suppressed or 0

		local remotesWatched = setmetatable({}, { __mode = "k" })
		local function watchRemotesFolder(rf)
			if not rf or remotesWatched[rf] then return end
			remotesWatched[rf] = true
			regConn(rf.ChildAdded:Connect(function(child)
				if not isAliveEpoch() then return end
				if child and child.Name == "ClientError" and child:IsA("RemoteEvent") then
					tg.ceRef = child
					tamperBypassState.ceRefReady = true
				end
			end))
		end

		local function refreshClientErrorRef()
			local remotes = ReplicatedStorage:FindFirstChild("Remotes")
			if remotes then
				watchRemotesFolder(remotes)
			end
			local ce = remotes and remotes:FindFirstChild("ClientError")
			if ce and ce:IsA("RemoteEvent") then
				tg.ceRef = ce
				tamperBypassState.ceRefReady = true
				return ce
			end
			tamperBypassState.ceRefReady = (tg.ceRef ~= nil and tg.ceRef.Parent ~= nil)
			return tg.ceRef
		end
		tamperBypassState.refreshCeRef = refreshClientErrorRef
		refreshClientErrorRef()

		-- Keep ceRef updated outside __namecall so the hook never invokes Instance methods.
		regConn(ReplicatedStorage.ChildAdded:Connect(function(child)
			if not isAliveEpoch() then return end
			if child and child.Name == "Remotes" then
				refreshClientErrorRef()
			end
		end))

		tg.shouldSuppress = function(msg, _stack, src)
			-- TamperWatch fires an empty ClientError:FireServer() follow-up right after a noclip report
			if msg == nil or msg == "" then return true end
			if type(msg) == "string" then
				local low = string.lower(msg)
				if string.find(low, "[tamper]", 1, true) ~= nil
					or string.find(low, "over the anticheat's top", 1, true) ~= nil
					or string.find(low, "bound render steps", 1, true) ~= nil then
					return true
				end
			end
			if type(src) == "string" then
				local lowSrc = string.lower(src)
				if lowSrc == "tamperwatch"
					or lowSrc == "namecallwatch"
					or string.find(lowSrc, "renderwatch", 1, true) ~= nil then
					return true
				end
			end
			return false
		end

		-- Safe single-install hookfunction on RemoteEvent.FireServer (zero global __namecall hook -> zero C stack overflow in NamecallWatch/HUDController)
		local function installFireServerGuard()
			if type(hookfunction) ~= "function" then return end
			local ce = tg.ceRef
			if not (ce and type(ce.FireServer) == "function") then return end
			if not tg.fireServerHooked then
				local checkCallerFn = checkcaller
				if type(checkCallerFn) ~= "function" then
					checkCallerFn = function() return false end
				end
				local wrapClosure = newcclosure
				if type(wrapClosure) ~= "function" then
					wrapClosure = function(f) return f end
				end
				local rawEqFn = rawequal
				local origFireServer
				local function fireServerFilter(self, ...)
					if tg.active and not checkCallerFn() then
						local targetCe = tg.ceRef
						if targetCe ~= nil and rawEqFn(self, targetCe) then
							local pred = tg.shouldSuppress
							if select("#", ...) == 0 or (type(pred) == "function" and pred(...)) then
								tg.suppressed = (tg.suppressed or 0) + 1
								tg.lastMsg = select(1, ...) or "<empty>"
								tg.lastAt = os.clock()
								return
							end
						end
					end
					return origFireServer(self, ...)
				end
				origFireServer = hookfunction(ce.FireServer, wrapClosure(fireServerFilter))
				tg.origFireServer = origFireServer
				tg.fireServerHooked = true
				tg.hookVer = 4
			end
			tamperBypassState.namecallInstalled = true
		end
		installFireServerGuard()
		local _origRefreshCeRef = refreshClientErrorRef
		refreshClientErrorRef = function()
			local res = _origRefreshCeRef()
			installFireServerGuard()
			return res
		end
		tamperBypassState.refreshCeRef = refreshClientErrorRef

		regCleanup(function()
			-- Restore solid Torso/Head collision before disabling the tamper hook so Unload cannot strand non-solid parts.
			S.player.noclip = false
			if type(ClientCtx.clearNoclipOwners) == "function" then
				pcall(ClientCtx.clearNoclipOwners)
			elseif type(ClientCtx.setNoclipOwner) == "function" then
				for _, owner in ipairs({ "Glide", "Combat", "FishUG" }) do
					pcall(ClientCtx.setNoclipOwner, owner, false)
				end
			end
			ClientCtx._noclipDirty = false
			local chNow = getChar()
			local overlapping = chNow and type(ClientCtx.isCharOverlappingSolid) == "function"
				and ClientCtx.isCharOverlappingSolid(chNow)
			if chNow and not overlapping then
				restoreSolidTorsoAndHead(chNow)
			end
			tg.active = false
		end)
	end)

	local function readConnProp(conn, prop)
		local ok, val = pcall(function()
			return conn[prop]
		end)
		if ok then
			return val
		end
		return nil
	end

	local function isTamperWatchConn(conn)
		if readConnProp(conn, "ForeignState") == true then return false end
		local fn = readConnProp(conn, "Function")
		if type(fn) ~= "function" then return false end
		if type(debug) ~= "table" or type(debug.info) ~= "function" then return false end
		local okInfo, src = pcall(debug.info, fn, "s")
		if not okInfo or type(src) ~= "string" then return false end
		return string.find(src, "TamperWatch", 1, true) ~= nil
	end

	local function disarmSignalTamperWatch(sig)
		if type(getconnections) ~= "function" or not sig then return 0 end
		local disabled = 0
		local okList, list = pcall(getconnections, sig)
		if not okList or type(list) ~= "table" then return 0 end
		for _, conn in ipairs(list) do
			if readConnProp(conn, "Enabled") ~= false and isTamperWatchConn(conn) then
				local okDis = pcall(function()
					conn:Disable()
				end)
				if okDis then
					disabled = disabled + 1
				end
			end
		end
		return disabled
	end

	local function disarmTamperWatch(ch)
		if not isAliveEpoch() or type(getconnections) ~= "function" then return end
		-- Never touch LocalPlayer.Idled! Only disable watchNoclip CharacterAdded & CanCollide listeners.
		local count = disarmSignalTamperWatch(LocalPlayer.CharacterAdded)
		local targetChar = ch or getChar()
		if targetChar then
			for _, partName in ipairs({ "Torso", "Head", "UpperTorso", "LowerTorso" }) do
				local part = targetChar:FindFirstChild(partName)
				if part and part:IsA("BasePart") then
					local okSig, sig = pcall(part.GetPropertyChangedSignal, part, "CanCollide")
					if okSig and sig then
						count = count + disarmSignalTamperWatch(sig)
					end
				end
			end
		end
		if count > 0 then
			tamperBypassState.connsDisarmed = tamperBypassState.connsDisarmed + count
		end
	end

	disarmTamperWatch(getChar())
	regConn(LocalPlayer.CharacterAdded:Connect(function(newCh)
		if not isAliveEpoch() then return end
		disarmTamperWatch(newCh)
		task.delay(0.35, function()
			if isAliveEpoch() and getChar() == newCh then
				disarmTamperWatch(newCh)
			end
		end)
	end))
	spawnLoop("TamperWatchDisarmSync", function()
		if type(tamperBypassState.refreshCeRef) == "function" then
			local genv = (type(getgenv) == "function" and getgenv()) or _G
			local tg = genv._FluffyTamperGuard
			if not tg or not tg.ceRef or not tg.ceRef.Parent then
				tamperBypassState.refreshCeRef()
			end
		end
		disarmTamperWatch(getChar())
		task.wait(2.5)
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

	local friendCache = {} -- [userId] = { isFriend = bool, at = os.clock() }
	local function isFriendlyPlayer(pl)
		if not pl or pl == LocalPlayer then return true end
		local ps = LS.ps("PartyState")
		if type(ps) == "table" and type(ps.members) == "table" then
			for _, m in ipairs(ps.members) do
				if m == pl or (type(m) == "table" and (m.player == pl or m.userId == pl.UserId)) then
					return true
				end
			end
		end
		local uid = tonumber(pl.UserId)
		if uid and uid > 0 then
			local now = os.clock()
			local rec = friendCache[uid]
			if not rec or (now - rec.at) > 120 then
				local okF, isF = pcall(LocalPlayer.IsFriendsWith, LocalPlayer, uid)
				rec = { isFriend = (okF and isF == true), at = now }
				friendCache[uid] = rec
			end
			if rec.isFriend then return true end
		end
		return false
	end

	local lastProxAlertAt = -20
	local lastProxHopAt = -20
	spawnLoop("SafetyGuards", function()
		local combat = ClientCtx.Combat
		local hrp = getHRP()
		local staffPl, staffReason = nil, nil
		local nearPlayer, nearPlayerDist = nil, math.huge
		local proxRange = tonumber(S.guard.proximityRange) or 65
		local ignoreFriends = (S.guard.proximityIgnoreFriends ~= false)

		for _, pl in ipairs(Players:GetPlayers()) do
			if pl ~= LocalPlayer then
				if S.guard.staffGuard and not staffPl then
					local r = getStaffReason(pl)
					if r then staffPl, staffReason = pl, r end
				end
				if S.guard.playerProximity and hrp and pl.Character then
					if not (ignoreFriends and isFriendlyPlayer(pl)) then
						local ph = pl.Character:FindFirstChild("HumanoidRootPart")
						if ph then
							local d = (ph.Position - hrp.Position).Magnitude
							if d <= proxRange and d < nearPlayerDist then
								nearPlayer = pl
								nearPlayerDist = d
							end
						end
					end
				end
			end
		end

		local proxAct = tostring(S.guard.proximityAction or "Pause")
		if combat then
			local act = tostring(S.guard.staffAction or "Pause")
			combat.staffGuardPaused = (staffPl ~= nil and (act == "Pause" or act == "Hop"))
			combat.playerGuardPaused = (nearPlayer ~= nil and (proxAct == "Pause" or proxAct == "Server Hop"))
			combat.playerGuardHopping = (nearPlayer ~= nil and proxAct == "Server Hop")
		end

		if staffPl then
			triggerStaffResponse(staffPl, staffReason)
		elseif nearPlayer then
			local now = os.clock()
			local pLbl = ("%s (%dm)"):format(tostring(nearPlayer.DisplayName or nearPlayer.Name), math.floor(nearPlayerDist))
			if proxAct == "Server Hop" then
				cancelMove()
				if (now - lastProxAlertAt) > 10 then
					lastProxAlertAt = now
					notify("Player Proximity", pLbl .. " nearby -> Server Hopping!", 5)
					if type(ClientCtx.sendWebhook) == "function" then
						local whUrl = (tostring(S.guard.webhookUrl or "") ~= "" and S.guard.webhookUrl) or tostring(S.fish.webhookUrl or "")
						if whUrl ~= "" then
							ClientCtx.sendWebhook("Player Proximity Hop", ("> **%s** mendekat (**%dm** <= %dm) ke **%s** — auto Server Hop aktif."):format(
								tostring(nearPlayer.Name), math.floor(nearPlayerDist), math.floor(proxRange), S.ui.hideName and "Hidden" or LocalPlayer.Name
							), 16753920, { url = whUrl, username = "Fluffy · Proximity Guard" })
						end
					end
				end
				if (now - lastProxHopAt) > 12 and type(ClientCtx.hopServer) == "function" then
					lastProxHopAt = now
					ClientCtx.hopServer()
				end
			elseif proxAct == "Notify" and (now - lastProxAlertAt) > 10 then
				lastProxAlertAt = now
				notify("Player Proximity", pLbl .. " within " .. math.floor(proxRange) .. "m", 3.5)
			end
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

	-- Strict HP-heal-only consumable selector with Toxicity-aware Crystal support:
	-- Only uses verified HP-regen potions/tonics (def.liquid ~= nil and def.regen > 0, no buff/food/cure/Tainted*)
	-- and Healing Crystals (def.crystal ~= nil and def.crystalHeal > 0; NEVER consumes LifeCrystal/Cardinal Heart!).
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
		local inAntiCrystal = (LocalPlayer:GetAttribute("AntiCrystalSince") ~= nil)
		local ch = getChar()
		local curTox = tonumber(LocalPlayer:GetAttribute("Toxicity") or (ch and ch:GetAttribute("Toxicity"))) or 0
		local maxTox = tonumber(idata and idata.MaxToxicity) or 100
		local ss = LS.shared("StatSkills")
		if type(ss) == "table" and type(ss.maxToxicity) == "function" then
			local okMT, mt = pcall(ss.maxToxicity, LocalPlayer, maxTox)
			if okMT and type(mt) == "number" and mt > 0 then
				maxTox = mt
			end
		end

		local bestPot, bestPotDef, bestPotRegen = nil, nil, -1
		local bestCrystal, bestCrystalDef, bestCrystalHeal = nil, nil, -1

		for _, item in ipairs(inv.items) do
			if type(item) == "table" and item.uid and type(item.id) == "string" and item.id ~= "LifeCrystal" then
				local def = itemsDef[item.id]
				if type(def) == "table"
					and def.kind == "Consumable"
					and def.food ~= true
					and def.buff == nil
					and def.cure ~= true
					and def.life ~= true
					and def.revive ~= true
					and not item.id:match("^Tainted")
				then
					local regen = tonumber(def.regen) or 0
					local cHeal = tonumber(def.crystalHeal) or 0
					if def.crystal ~= nil and cHeal > 0 then
						if cHeal > bestCrystalHeal then
							bestCrystal, bestCrystalDef, bestCrystalHeal = item, def, cHeal
						end
					elseif def.liquid ~= nil and regen > 0 then
						if regen > bestPotRegen then
							bestPot, bestPotDef, bestPotRegen = item, def, regen
						end
					end
				end
			end
		end

		local potTox = bestPotDef and (tonumber(bestPotDef.toxicity) or 20) or 20
		local potBlockedByToxic = (bestPot ~= nil) and (curTox >= maxTox or (curTox + potTox) > maxTox)
		local canUseCrystal = (bestCrystal ~= nil) and (not inAntiCrystal)
		local canUsePot = (bestPot ~= nil) and (not potBlockedByToxic)

		local function useCrystalNow()
			pcall(rem.InventoryRequest.FireServer, rem.InventoryRequest, "Use", bestCrystal.uid)
			lastHealConsumableUntil = now + 2.5
			return true, bestCrystal.id
		end

		local function canStartDrinkNow()
			if now < lastHealConsumableUntil then return false end
			-- Don't start a 1.5s potion drink animation right before an incoming parry window (non-emergency HP > 25%)
			local pe = ClientCtx.PE
			if inCombat and pct > 25 and pe and S.parry and S.parry.enabled then
				if type(pe.getSoonestIncomingEta) == "function" then
					if pe.getSoonestIncomingEta(0.85) ~= nil then return false end
				elseif type(pe.nextIncomingThreatEta) == "function" then
					local nextEta = pe.nextIncomingThreatEta()
					if type(nextEta) == "number" and nextEta <= 0.85 then return false end
				end
			end
			return true
		end

		local function usePotNow()
			if not canStartDrinkNow() then return false, nil end
			pcall(rem.InventoryRequest.FireServer, rem.InventoryRequest, "Use", bestPot.uid)
			local rTime = tonumber(bestPotDef and bestPotDef.regenTime) or 8.0
			lastHealConsumableUntil = now + math.max(3.0, rTime + 0.5)
			return true, bestPot.id
		end

		local mode = tostring(S.player.healMode or "Potions -> Crystals (Max Toxic)")

		if mode == "Crystals Only" then
			if canUseCrystal and (pct <= 25 or now >= lastHealConsumableUntil) then
				return useCrystalNow()
			end
			return false, nil
		elseif mode == "Crystals First" then
			if canUseCrystal and (pct <= 25 or now >= lastHealConsumableUntil) then
				return useCrystalNow()
			end
			if canUsePot then
				return usePotNow()
			end
			return false, nil
		elseif mode == "Potions Only (Crystal <=25%)" then
			if pct <= 25 and canUseCrystal then
				return useCrystalNow()
			end
			if canUsePot then
				return usePotNow()
			end
			return false, nil
		else
			-- Default: "Potions -> Crystals (Max Toxic)"
			-- Emergency instant Healing Crystal bypasses HoT cooldown at <=25% HP
			if pct <= 25 and canUseCrystal then
				return useCrystalNow()
			end
			if canUsePot then
				return usePotNow()
			end
			-- Toxicity maxed (or out of potions): seamlessly fall back to Healing Crystals!
			if canUseCrystal and now >= lastHealConsumableUntil then
				return useCrystalNow()
			end
			return false, nil
		end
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

	-- Zero-Fling Safe Noclip loop (Stepped) — never restores CanCollide=true while overlapping solid parts
	local wasNoclipOn = false
	local postRestoreClampUntil = 0
	regConn(RunService.Stepped:Connect(function()
		if not isAliveEpoch() then return end
		local active = isNoclipActive()
		local ch = getChar()
		if not ch then
			wasNoclipOn = false
			ClientCtx._noclipDirty = false
			return
		end
		local hrp = getHRP(ch)
		local hum = getHum(ch)
		local now = os.clock()
		local pe = ClientCtx.PE
		local apJumping = pe and type(pe.jumpingUntil) == "number" and now < pe.jumpingUntil
		if active then
			wasNoclipOn = true
			ClientCtx._noclipDirty = false
			local parts = type(getCharBaseParts) == "function" and getCharBaseParts(ch) or ch:GetDescendants()
			for _, p in ipairs(parts) do
				if p.Parent and p:IsA("BasePart") and p.CanCollide then
					p.CanCollide = false
				end
			end
			if hrp and hum and (not apJumping) and (not hum.Jump) and hum:GetState() ~= Enum.HumanoidStateType.Jumping then
				local vel = hrp.AssemblyLinearVelocity
				if vel.Y > 48 then
					hrp.AssemblyLinearVelocity = Vector3.new(vel.X, 10, vel.Z)
				end
			end
		elseif wasNoclipOn or ClientCtx._noclipDirty then
			local overlapping = type(ClientCtx.isCharOverlappingSolid) == "function"
				and ClientCtx.isCharOverlappingSolid(ch)
			local parts = type(getCharBaseParts) == "function" and getCharBaseParts(ch) or ch:GetDescendants()
			if overlapping then
				for _, p in ipairs(parts) do
					if p.Parent and p:IsA("BasePart") and p.CanCollide then
						p.CanCollide = false
					end
				end
				return
			end
			wasNoclipOn = false
			ClientCtx._noclipDirty = false
			restoreSolidTorsoAndHead(ch, parts)
			postRestoreClampUntil = now + 0.35
		end
		if hrp and now < postRestoreClampUntil and not apJumping then
			local vel = hrp.AssemblyLinearVelocity
			if vel.Y > 22 and (not hum or ((not hum.Jump) and hum:GetState() ~= Enum.HumanoidStateType.Jumping)) then
				hrp.AssemblyLinearVelocity = Vector3.new(vel.X, 0, vel.Z)
			end
		end
	end))

	-- ========================================================================
	-- 4. OPTIMIZED NATIVE SCREENGUI 2D ESP + 3D HIGHLIGHT CHAMS (ZERO AutomaticSize LOOP!)
	-- ========================================================================
	local espGui = nil
	local espPool = {}   -- [key] = { ..., last* dirty-check cache }
	local chamPool = {}  -- [model] = Highlight
	local chamCols = {}  -- [model] = Color3 (dirty-check FillColor)
	local MAX_CHAMS = 28 -- Stay safely under Roblox's ~31 simultaneous Highlight ceiling

	local textWidthCache = {}
	local textWidthCount = 0
	local function measurePillWidth(txt)
		local cached = textWidthCache[txt]
		if cached then return cached end
		local ok, sz = pcall(TextService.GetTextSize, TextService, txt, 12, Enum.Font.GothamSemibold, Vector2.new(400, 20))
		local w = math.clamp(math.ceil((ok and sz and sz.X or (#txt * 6.5)) + 18), 48, 320)
		if textWidthCount >= 256 then
			table.clear(textWidthCache)
			textWidthCount = 0
		end
		textWidthCache[txt] = w
		textWidthCount = textWidthCount + 1
		return w
	end

	local function getEspGui()
		if espGui and espGui.Parent then return espGui end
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
		sg.Name = "FluffyLinkStartEspGui"
		sg.ResetOnSpawn = false
		sg.IgnoreGuiInset = true
		sg.DisplayOrder = 100
		sg.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
		pcall(function() sg:SetAttribute("FluffyOwner", "LinkStart") end)
		sg.Parent = parent
		espGui = sg
		return sg
	end

	local function getOrAllocSlot(key)
		if espPool[key] then return espPool[key] end
		local parent = getEspGui()
		if not parent then return nil end

		local box = Instance.new("Frame")
		box.BackgroundTransparency = 1
		box.BorderSizePixel = 0
		box.Visible = false
		box.Parent = parent
		local stroke = Instance.new("UIStroke")
		stroke.Thickness = 1.4
		stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		stroke.Parent = box

		-- Explicit pixel-sized dark pill card (NO AutomaticSize.X -> fixes full-screen HP bar stretch bug & eliminates C++ layout passes!)
		local pill = Instance.new("Frame")
		pill.BackgroundColor3 = Color3.fromRGB(14, 17, 24)
		pill.BackgroundTransparency = 0.22
		pill.BorderSizePixel = 0
		pill.AnchorPoint = Vector2.new(0.5, 1)
		pill.ClipsDescendants = true
		pill.Size = UDim2.fromOffset(96, 21)
		pill.Visible = false
		pill.Parent = parent
		local pillCorner = Instance.new("UICorner")
		pillCorner.CornerRadius = UDim.new(0, 5)
		pillCorner.Parent = pill
		local pillStroke = Instance.new("UIStroke")
		pillStroke.Thickness = 1
		pillStroke.Transparency = 0.35
		pillStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		pillStroke.Parent = pill
		local accent = Instance.new("Frame")
		accent.BorderSizePixel = 0
		accent.Size = UDim2.new(0, 3, 1, 0)
		accent.Position = UDim2.fromOffset(0, 0)
		accent.Parent = pill
		local accentCorner = Instance.new("UICorner")
		accentCorner.CornerRadius = UDim.new(0, 4)
		accentCorner.Parent = accent

		local pillText = Instance.new("TextLabel")
		pillText.BackgroundTransparency = 1
		pillText.BorderSizePixel = 0
		pillText.Font = Enum.Font.GothamSemibold
		pillText.TextSize = 12
		pillText.TextColor3 = Color3.fromRGB(244, 246, 250)
		pillText.TextStrokeTransparency = 0.65
		pillText.TextStrokeColor3 = Color3.new(0, 0, 0)
		pillText.TextXAlignment = Enum.TextXAlignment.Left
		pillText.TextTruncate = Enum.TextTruncate.AtEnd
		pillText.Size = UDim2.fromOffset(86, 18)
		pillText.Position = UDim2.fromOffset(7, 0)
		pillText.Parent = pill

		local pillHpBg = Instance.new("Frame")
		pillHpBg.BackgroundColor3 = Color3.fromRGB(25, 29, 38)
		pillHpBg.BorderSizePixel = 0
		pillHpBg.Position = UDim2.new(0, 3, 1, -3)
		pillHpBg.Size = UDim2.fromOffset(90, 3)
		pillHpBg.Visible = false
		pillHpBg.Parent = pill
		local pillHpFill = Instance.new("Frame")
		pillHpFill.BackgroundColor3 = Color3.fromRGB(74, 222, 128)
		pillHpFill.BorderSizePixel = 0
		pillHpFill.Size = UDim2.fromScale(1, 1)
		pillHpFill.Parent = pillHpBg

		-- Fallback plain floating text when Pill Cards style is turned off
		local name = Instance.new("TextLabel")
		name.BackgroundTransparency = 1
		name.BorderSizePixel = 0
		name.Font = Enum.Font.GothamSemibold
		name.TextSize = 13
		name.TextStrokeTransparency = 0.25
		name.TextStrokeColor3 = Color3.new(0, 0, 0)
		name.AnchorPoint = Vector2.new(0.5, 1)
		name.Size = UDim2.fromOffset(260, 18)
		name.Visible = false
		name.Parent = parent

		local hpBg = Instance.new("Frame")
		hpBg.BackgroundColor3 = Color3.new(0, 0, 0)
		hpBg.BorderSizePixel = 0
		hpBg.Visible = false
		hpBg.Parent = parent

		local hpFill = Instance.new("Frame")
		hpFill.BackgroundColor3 = Color3.fromRGB(74, 222, 128)
		hpFill.BorderSizePixel = 0
		hpFill.AnchorPoint = Vector2.new(0, 1)
		hpFill.Position = UDim2.fromScale(0, 1)
		hpFill.Size = UDim2.fromScale(1, 1)
		hpFill.Parent = hpBg

		local tracer = Instance.new("Frame")
		tracer.BorderSizePixel = 0
		tracer.BackgroundTransparency = 0.38
		tracer.AnchorPoint = Vector2.new(0.5, 0.5)
		tracer.Visible = false
		tracer.Parent = parent

		local slot = {
			box        = box,
			boxStroke  = stroke,
			pill       = pill,
			pillStroke = pillStroke,
			accent     = accent,
			pillText   = pillText,
			pillHpBg   = pillHpBg,
			pillHpFill = pillHpFill,
			name       = name,
			hpBg       = hpBg,
			hpFill     = hpFill,
			tracer     = tracer,
			active     = false,
			-- Dirty-check cache (skips redundant GuiObject property writes)
			lastBoxVis    = false,
			lastPillVis   = false,
			lastNameVis   = false,
			lastPillHpVis = false,
			lastHpVis     = false,
			lastTracerVis = false,
		}
		espPool[key] = slot
		return slot
	end

	local function destroySlot(slot)
		if not slot then return end
		for _, obj in ipairs({ slot.box, slot.pill, slot.name, slot.hpBg, slot.tracer }) do
			if obj then pcall(function() obj:Destroy() end) end
		end
	end

	local function hideSlot(slot)
		if slot.lastBoxVis then slot.box.Visible = false; slot.lastBoxVis = false end
		if slot.lastPillVis then slot.pill.Visible = false; slot.lastPillVis = false end
		if slot.lastNameVis then slot.name.Visible = false; slot.lastNameVis = false end
		if slot.lastHpVis then slot.hpBg.Visible = false; slot.lastHpVis = false end
		if slot.lastTracerVis then slot.tracer.Visible = false; slot.lastTracerVis = false end
	end

	local function hideAllESP()
		for _, slot in pairs(espPool) do
			hideSlot(slot)
		end
		for m, hl in pairs(chamPool) do
			pcall(function() hl:Destroy() end)
			chamPool[m] = nil
			chamCols[m] = nil
		end
	end

	local BIND_ESP = "FluffyLSEsp_" .. tostring(ClientCtx.Epoch)
	regCleanup(function()
		pcall(function() RunService:UnbindFromRenderStep(BIND_ESP) end)
		for _, slot in pairs(espPool) do destroySlot(slot) end
		table.clear(espPool)
		table.clear(textWidthCache)
		hideAllESP()
		if espGui then pcall(function() espGui:Destroy() end); espGui = nil end
	end)

	local activeChams = {}
	local activeChamCount = 0

	local function drawEntitySlot(cam, key, worldPos, labelText, col, hpFrac, modelForCham, dist, frameNow, forceCham, hideBox, maxD)
		if not cam or not worldPos then return end
		if dist > maxD then return end

		if modelForCham and (S.esp.chams or forceCham) then
			local existing = chamPool[modelForCham]
			if existing and existing.Parent then
				activeChams[modelForCham] = true
				activeChamCount = activeChamCount + 1
				if chamCols[modelForCham] ~= col then
					existing.FillColor = col
					chamCols[modelForCham] = col
				end
			elseif activeChamCount < MAX_CHAMS then
				local hl = Instance.new("Highlight")
				hl.Name = "FluffyHighlight"
				hl.FillColor = col
				hl.OutlineColor = Color3.new(1, 1, 1)
				hl.FillTransparency = forceCham and 0.60 or 0.72
				hl.OutlineTransparency = 0.15
				hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
				hl.Parent = modelForCham
				chamPool[modelForCham] = hl
				chamCols[modelForCham] = col
				activeChams[modelForCham] = true
				activeChamCount = activeChamCount + 1
			end
		end

		local sp, onScr = cam:WorldToViewportPoint(worldPos + Vector3.new(0, 2, 0))
		if not onScr or sp.Z <= 0 then return end
		local slot = getOrAllocSlot(key)
		if not slot then return end
		slot.active = true
		slot.lastSeen = frameNow

		local spX = math.floor(sp.X + 0.5)
		local spY = math.floor(sp.Y + 0.5)
		local scaleH = math.floor(math.clamp(1600 / math.max(sp.Z, 4), 16, 110) + 0.5)
		local boxW = math.floor(scaleH * 0.65 + 0.5)
		local leftX = math.floor(spX - boxW * 0.5 + 0.5)
		local topY = math.floor(spY - scaleH * 0.4 + 0.5)
		local showBox = (S.esp.boxes == true) and (not hideBox)

		if showBox then
			if slot.lastBoxW ~= boxW or slot.lastBoxH ~= scaleH then
				slot.box.Size = UDim2.fromOffset(boxW, scaleH)
				slot.lastBoxW, slot.lastBoxH = boxW, scaleH
			end
			if slot.lastBoxX ~= leftX or slot.lastBoxY ~= topY then
				slot.box.Position = UDim2.fromOffset(leftX, topY)
				slot.lastBoxX, slot.lastBoxY = leftX, topY
			end
			if slot.lastBoxCol ~= col then
				slot.boxStroke.Color = col
				slot.lastBoxCol = col
			end
			if not slot.lastBoxVis then
				slot.box.Visible = true
				slot.lastBoxVis = true
			end
		elseif slot.lastBoxVis then
			slot.box.Visible = false
			slot.lastBoxVis = false
		end

		local distInt = math.floor(dist)
		local fullText = S.esp.distance and (labelText .. " · " .. distInt .. "m") or labelText
		local anchorY = showBox and (topY - 4) or (spY - 6)
		local usePill = (S.esp.pillStyle ~= false)

		if S.esp.names then
			if usePill then
				if slot.lastText ~= fullText then
					slot.pillText.Text = fullText
					slot.lastText = fullText
					local w = measurePillWidth(fullText)
					if slot.lastPillW ~= w then
						slot.pill.Size = UDim2.fromOffset(w, 21)
						slot.pillText.Size = UDim2.fromOffset(w - 10, 18)
						slot.pillHpBg.Size = UDim2.fromOffset(w - 6, 3)
						slot.lastPillW = w
					end
				end
				if slot.lastPillCol ~= col then
					slot.pillStroke.Color = col
					slot.accent.BackgroundColor3 = col
					slot.lastPillCol = col
				end
				if slot.lastPillX ~= spX or slot.lastPillY ~= anchorY then
					slot.pill.Position = UDim2.fromOffset(spX, anchorY)
					slot.lastPillX, slot.lastPillY = spX, anchorY
				end
				if hpFrac and S.esp.healthBar then
					local f = math.floor(math.clamp(hpFrac, 0, 1) * 100 + 0.5) / 100
					if slot.lastPillHpF ~= f then
						slot.pillHpFill.Size = UDim2.fromScale(f, 1)
						slot.pillHpFill.BackgroundColor3 = Color3.fromRGB(math.floor(245 * (1 - f)), math.floor(215 * f), 85)
						slot.lastPillHpF = f
					end
					if not slot.lastPillHpVis then
						slot.pillHpBg.Visible = true
						slot.lastPillHpVis = true
					end
				elseif slot.lastPillHpVis then
					slot.pillHpBg.Visible = false
					slot.lastPillHpVis = false
				end
				if not slot.lastPillVis then
					slot.pill.Visible = true
					slot.lastPillVis = true
				end
				if slot.lastNameVis then
					slot.name.Visible = false
					slot.lastNameVis = false
				end
			else
				if slot.lastNameText ~= fullText then
					slot.name.Text = fullText
					slot.lastNameText = fullText
				end
				if slot.lastNameCol ~= col then
					slot.name.TextColor3 = col
					slot.lastNameCol = col
				end
				if slot.lastNameX ~= spX or slot.lastNameY ~= anchorY then
					slot.name.Position = UDim2.fromOffset(spX, anchorY)
					slot.lastNameX, slot.lastNameY = spX, anchorY
				end
				if not slot.lastNameVis then
					slot.name.Visible = true
					slot.lastNameVis = true
				end
				if slot.lastPillVis then
					slot.pill.Visible = false
					slot.lastPillVis = false
				end
			end
		else
			if slot.lastPillVis then slot.pill.Visible = false; slot.lastPillVis = false end
			if slot.lastNameVis then slot.name.Visible = false; slot.lastNameVis = false end
		end

		if hpFrac and S.esp.healthBar and showBox then
			local f = math.floor(math.clamp(hpFrac, 0, 1) * 100 + 0.5) / 100
			local hx = leftX - 6
			if slot.lastHpX ~= hx or slot.lastHpY ~= topY then
				slot.hpBg.Position = UDim2.fromOffset(hx, topY)
				slot.lastHpX, slot.lastHpY = hx, topY
			end
			if slot.lastHpH ~= scaleH then
				slot.hpBg.Size = UDim2.fromOffset(3, scaleH)
				slot.lastHpH = scaleH
			end
			if slot.lastHpF ~= f then
				slot.hpFill.Size = UDim2.fromScale(1, f)
				slot.hpFill.BackgroundColor3 = Color3.fromRGB(math.floor(245 * (1 - f)), math.floor(215 * f), 85)
				slot.lastHpF = f
			end
			if not slot.lastHpVis then
				slot.hpBg.Visible = true
				slot.lastHpVis = true
			end
		elseif slot.lastHpVis then
			slot.hpBg.Visible = false
			slot.lastHpVis = false
		end

		if S.esp.tracers then
			local fx, fy = cam.ViewportSize.X * 0.5, cam.ViewportSize.Y - 12
			local dx, dy = spX - fx, spY - fy
			local len = math.floor(math.sqrt(dx * dx + dy * dy) + 0.5)
			local mx = math.floor((fx + spX) * 0.5 + 0.5)
			local my = math.floor((fy + spY) * 0.5 + 0.5)
			local rot = math.floor(math.deg(math.atan2(dy, dx)) * 10 + 0.5) / 10
			if slot.lastTrX ~= mx or slot.lastTrY ~= my then
				slot.tracer.Position = UDim2.fromOffset(mx, my)
				slot.lastTrX, slot.lastTrY = mx, my
			end
			if slot.lastTrLen ~= len then
				slot.tracer.Size = UDim2.fromOffset(len, 1.2)
				slot.lastTrLen = len
			end
			if slot.lastTrRot ~= rot then
				slot.tracer.Rotation = rot
				slot.lastTrRot = rot
			end
			if slot.lastTrCol ~= col then
				slot.tracer.BackgroundColor3 = col
				slot.lastTrCol = col
			end
			if not slot.lastTracerVis then
				slot.tracer.Visible = true
				slot.lastTracerVis = true
			end
		elseif slot.lastTracerVis then
			slot.tracer.Visible = false
			slot.lastTracerVis = false
		end
	end

	-- Throttled caches for static world markers (NPCs & BossDoors) and Tameable mob lookup
	local cachedNpcMarkers = {}
	local lastNpcScanAt = 0
	local cachedBossDoors = {}
	local lastBossDoorScanAt = 0
	local tameMobSet = nil

	local function getTameMobSet()
		if tameMobSet then return tameMobSet end
		local cat = ClientCtx.TameCatalog
		if type(cat) == "table" and #cat > 0 then
			tameMobSet = {}
			for _, e in ipairs(cat) do
				if type(e) == "table" and type(e.mobId) == "string" then
					tameMobSet[e.mobId] = e
				end
			end
		end
		return tameMobSet
	end

	local function refreshNpcMarkers(now)
		if (now - lastNpcScanAt) < 0.75 then return cachedNpcMarkers end
		lastNpcScanAt = now
		table.clear(cachedNpcMarkers)
		local nd = LS.shared("NPCData")
		local vd = LS.shared("VillagerData")
		if type(nd) ~= "table" or type(vd) ~= "table" then return cachedNpcMarkers end
		local curFloor = type(ClientCtx.getCurrentFloor) == "function" and ClientCtx.getCurrentFloor() or 1
		local myFaction = tostring(LocalPlayer:GetAttribute("Faction") or "")
		local vs = LS.ps("VillagerState")
		local vPosTbl = type(vs) == "table" and type(vs.positions) == "table" and vs.positions or nil
		for townName, town in pairs(vd) do
			if type(town) == "table" and type(town.villagers) == "table" and (tonumber(town.floor) or 1) == curFloor then
				local tFac = type(town.faction) == "string" and town.faction or ""
				local hostile = (myFaction ~= "" and tFac ~= "" and tFac ~= myFaction)
				if not hostile then
					for _, v in ipairs(town.villagers) do
						local nId = type(v) == "table" and v.id or nil
						local def = nId and nd[nId]
						if type(def) == "table" then
							local isSmith = def.smith == true
							local isBazaar = type(def.title) == "string" and def.title:lower():find("bazaar", 1, true) ~= nil
							if isSmith or isBazaar then
								local pos = vPosTbl and vPosTbl[nId]
								if typeof(pos) ~= "Vector3" then
									local cv = Workspace:FindFirstChild("ClientVillagers")
									local m = cv and cv:FindFirstChild(nId)
									if m and m:IsA("PVInstance") then pos = m:GetPivot().Position end
								end
								if typeof(pos) == "Vector3" then
									cachedNpcMarkers[#cachedNpcMarkers + 1] = {
										id = nId,
										pos = pos,
										label = isBazaar and ("[BAZAAR] " .. tostring(def.name or nId)) or ("[SMITH] " .. tostring(def.name or nId)),
										col = isBazaar and Color3.fromRGB(45, 212, 191) or Color3.fromRGB(251, 146, 60),
									}
								end
							end
						end
					end
				end
			end
		end
		return cachedNpcMarkers
	end

	local function refreshBossDoorMarkers(now)
		if (now - lastBossDoorScanAt) < 0.75 then return cachedBossDoors end
		lastBossDoorScanAt = now
		table.clear(cachedBossDoors)
		for _, bd in ipairs(CollectionService:GetTagged("BossDoor")) do
			if bd:IsA("PVInstance") and bd.Parent then
				local okP, cf = pcall(function() return bd:GetPivot() end)
				if okP and typeof(cf) == "CFrame" then
					cachedBossDoors[#cachedBossDoors + 1] = { inst = bd, pos = cf.Position, label = "[BOSS DOOR]" }
				end
			end
		end
		return cachedBossDoors
	end

	-- Decoupled ~5Hz entity snapshot cache (avoids scanning workspace, attributes & strings 240x/sec!)
	local espSnapshot = {}
	local lastSnapshotAt = 0
	local lastSnapshotSig = ""
	local espHidden = true
	local lastEspPrune = 0
	local lastEspRenderAt = 0

	local function computeEspSig()
		local e = S.esp
		return table.concat({
			e.mobs and "1" or "0", e.bosses and "1" or "0", e.players and "1" or "0", e.tameables and "1" or "0",
			e.ores and "1" or "0", e.trees and "1" or "0", e.herbs and "1" or "0", e.chests and "1" or "0",
			e.gathering and "1" or "0", e.drops and "1" or "0", e.deathBags and "1" or "0", e.npcs and "1" or "0",
			e.bossDoors and "1" or "0", e.compactMode and "1" or "0", e.chams and "1" or "0",
			tostring(tonumber(e.maxDist) or 600), tostring(tonumber(e.maxEntities) or 40),
		})
	end

	local function rebuildEspSnapshot(frameNow, refPos, maxD, compact)
		table.clear(espSnapshot)
		local maxMobs = math.clamp(math.floor(tonumber(S.esp.maxEntities) or 40), 10, 120)

		-- 1. Bosses, Tameables & Mobs (sorted nearest-first & capped to maxEntities to keep 200+ FPS!)
		if S.esp.mobs or S.esp.bosses or S.esp.tameables then
			local tSet = S.esp.tameables and getTameMobSet() or nil
			local allMobs = getAllMobs(maxD)
			local prioCands, regCands = {}, {}
			for _, h in ipairs(allMobs) do
				if isMobAlive(h) then
					local cf = getMobCF(h)
					if cf then
						local dist = (cf.Position - refPos).Magnitude
						if dist <= maxD then
							local boss = isBossModel(h)
							local mId = type(ClientCtx.getMobId) == "function" and ClientCtx.getMobId(h) or h:GetAttribute("MobId")
							local isTame = (tSet ~= nil and type(mId) == "string" and tSet[mId] ~= nil)
							local showAsBoss = boss and S.esp.bosses
							local showAsTame = (not showAsBoss) and isTame and S.esp.tameables
							local showAsMob = (not showAsBoss) and (not showAsTame) and (not boss) and S.esp.mobs
							if showAsBoss or showAsTame or showAsMob then
								local entry = { h = h, dist = dist, showAsBoss = showAsBoss, showAsTame = showAsTame }
								if showAsBoss or showAsTame then
									prioCands[#prioCands + 1] = entry
								else
									regCands[#regCands + 1] = entry
								end
							end
						end
					end
				end
			end
			if #regCands > maxMobs then
				table.sort(regCands, function(a, b) return a.dist < b.dist end)
			end
			local function appendMobEntry(c)
				local h = c.h
				local hp, maxHp = getMobHP(h)
				local frac = (maxHp > 0) and (hp / maxHp) or 1
				local lv = h:GetAttribute("Level") or h:GetAttribute("MobLevel")
				local dName = getMobDisplayName(h)
				local lbl, col, chamM, forceC
				if c.showAsBoss then
					local tag = (h:GetAttribute("Miniboss") == true) and "[MINI] " or "[BOSS] "
					lbl = tag .. (lv and ("Lv." .. tostring(lv) .. " ") or "") .. dName
					col = Color3.fromRGB(251, 191, 36)
					chamM = h:IsA("Model") and h or nil
					forceC = S.esp.chams
				elseif c.showAsTame then
					local isFriendly = h:GetAttribute("Friendly") == true
					local tag = isFriendly and "[FRIENDLY] " or "[TAME] "
					lbl = tag .. dName
					col = isFriendly and Color3.fromRGB(244, 114, 182) or Color3.fromRGB(56, 189, 248)
					chamM = (isFriendly and h:IsA("Model")) and h or nil
					forceC = isFriendly and S.esp.chams
				else
					lbl = (lv and ("Lv." .. tostring(lv) .. " ") or "") .. dName
					col = Color3.fromRGB(248, 113, 113)
					chamM = nil
					forceC = false
				end
				espSnapshot[#espSnapshot + 1] = {
					kind = "mob", key = h, inst = h, label = lbl, col = col,
					hpFrac = frac, chamM = chamM, forceC = forceC, hideBox = false,
				}
			end
			for i = 1, #prioCands do appendMobEntry(prioCands[i]) end
			for i = 1, math.min(#regCands, maxMobs) do appendMobEntry(regCands[i]) end
		end

		-- 2. Players (blue + 3D Chams + HP Bar)
		if S.esp.players then
			local colPlr = Color3.fromRGB(96, 165, 250)
			for _, pl in ipairs(Players:GetPlayers()) do
				if pl ~= LocalPlayer and pl.Character then
					local ph = pl.Character:FindFirstChild("HumanoidRootPart")
					local phum = pl.Character:FindFirstChildOfClass("Humanoid")
					if ph and phum and phum.Health > 0 then
						local dist = (ph.Position - refPos).Magnitude
						if dist <= maxD then
							local frac = (phum.MaxHealth > 0) and (phum.Health / phum.MaxHealth) or 1
							local lv = pl:GetAttribute("Level")
							local lbl = "[PLR] " .. (lv and ("Lv." .. tostring(lv) .. " ") or "") .. pl.DisplayName
							espSnapshot[#espSnapshot + 1] = {
								kind = "player", key = "P_" .. pl.UserId, inst = ph, label = lbl, col = colPlr,
								hpFrac = frac, chamM = pl.Character, forceC = false, hideBox = false,
							}
						end
					end
				end
			end
		end

		-- 3. Death Bags
		if S.esp.deathBags then
			local db = Workspace:FindFirstChild("DeathBags")
			if db then
				local colBag = Color3.fromRGB(244, 63, 94)
				for _, bag in ipairs(db:GetChildren()) do
					local pos = bag:IsA("BasePart") and bag.Position or (bag:IsA("PVInstance") and bag:GetPivot().Position)
					if pos and (pos - refPos).Magnitude <= maxD then
						espSnapshot[#espSnapshot + 1] = {
							kind = "static", key = bag, pos = pos, label = "[DEATH BAG] " .. bag.Name, col = colBag,
							chamM = bag:IsA("Model") and bag or nil, forceC = S.esp.chams, hideBox = true,
						}
					end
				end
			end
		end

		-- 4A. Dedicated Ore & Tree ESP
		local gatherEspLayers = {
			{ enabled = S.esp.ores,  prefix = "[ORE] ",  specs = ClientCtx.ORE_SPECS,  targets = S.esp.oreTargets,  showPrice = S.esp.oreShowPrice,  showChams = S.esp.oreShowChams,  limit = 32 },
			{ enabled = S.esp.trees, prefix = "[TREE] ", specs = ClientCtx.WOOD_SPECS, targets = S.esp.treeTargets, showPrice = S.esp.treeShowPrice, showChams = S.esp.treeShowChams, limit = 28 },
		}
		local gatherDrawn = nil
		local taggedGather = nil
		local lsd = (S.esp.herbs or S.esp.chests or S.esp.gathering) and LS.shared("LifeSkillData") or nil
		local lsdNodes = lsd and (lsd.Nodes or lsd.nodes or lsd) or nil
		for _, layer in ipairs(gatherEspLayers) do
			if layer.enabled and type(layer.specs) == "table" then
				gatherDrawn = gatherDrawn or {}
				taggedGather = taggedGather or CollectionService:GetTagged("GatherNode")
				local mySkillLv = tonumber(LocalPlayer:GetAttribute((layer.specs == ClientCtx.WOOD_SPECS) and "LumberingSkill" or "MiningSkill")) or 0
				local mp = ClientCtx.MarketPrices and ClientCtx.MarketPrices.items
				local idata = (not compact) and layer.showPrice and LS.shared("ItemData") or nil
				local itemsTbl = idata and type(idata.Items) == "table" and idata.Items or nil
				local cands = {}
				for _, node in ipairs(taggedGather) do
					if node:IsA("Model") and node.Parent and node:GetAttribute("Depleted") ~= true then
						local nodeId = node:GetAttribute("Node")
						local spec = nodeId and layer.specs[nodeId]
						if spec and layer.targets and layer.targets[spec.key] == true then
							local pv = node:GetPivot()
							local dist = (pv.Position - refPos).Magnitude
							if dist <= maxD then
								cands[#cands + 1] = { node = node, pos = pv.Position, dist = dist, spec = spec }
							end
						end
					end
				end
				table.sort(cands, function(a, b)
					if math.abs(a.dist - b.dist) > 2 then return a.dist < b.dist end
					return a.spec.tier > b.spec.tier
				end)
				for i = 1, math.min(#cands, layer.limit) do
					local c = cands[i]
					gatherDrawn[c.node] = true
					local spec = c.spec
					local suffix = ""
					if (not compact) and layer.showPrice ~= false then
						local mInfo = mp and mp[spec.itemId]
						if mInfo and tonumber(mInfo.lowest) and mInfo.lowest > 0 then
							suffix = (" · ~%dc"):format(math.floor(mInfo.lowest))
						elseif itemsTbl and itemsTbl[spec.itemId] and tonumber(itemsTbl[spec.itemId].sell) then
							suffix = (" · %dc"):format(itemsTbl[spec.itemId].sell)
						end
					end
					if (not compact) and (spec.reqProf or 0) > mySkillLv then
						suffix = suffix .. (" [Lv.%d]"):format(spec.reqProf)
					end
					local dangerTag = type(ClientCtx.getNodeDangerTag) == "function" and ClientCtx.getNodeDangerTag(c.node) or nil
					if dangerTag then
						suffix = suffix .. (compact and " [!]" or (" [! " .. dangerTag .. "]"))
					end
					local wantCham = (S.esp.chams ~= false) and (layer.showChams ~= false)
					local drawCol = dangerTag and Color3.fromRGB(250, 204, 21) or spec.color
					espSnapshot[#espSnapshot + 1] = {
						kind = "static", key = c.node, pos = c.pos, label = (compact and "" or layer.prefix) .. spec.label .. suffix,
						col = drawCol, chamM = wantCham and c.node or nil, forceC = wantCham, hideBox = true,
					}
				end
			end
		end

		-- 4B. Herbs, Chests & Other Gather Nodes
		if S.esp.herbs or S.esp.chests or S.esp.gathering then
			taggedGather = taggedGather or CollectionService:GetTagged("GatherNode")
			local myAlch = tonumber(LocalPlayer:GetAttribute("AlchemySkill")) or 0
			local myLoot = tonumber(LocalPlayer:GetAttribute("LootingSkill")) or 0
			local hCands, cCands, gCands = {}, {}, {}
			for _, node in ipairs(taggedGather) do
				if node:IsA("Model") and node.Parent and node:GetAttribute("Depleted") ~= true and not (gatherDrawn and gatherDrawn[node]) then
					local nid = tostring(node:GetAttribute("Node") or node.Name)
					local def = type(lsdNodes) == "table" and lsdNodes[nid] or nil
					local sk = (type(def) == "table" and def.skill) or tostring(node:GetAttribute("Skill") or "")
					local pv = node:GetPivot()
					local dist = (pv.Position - refPos).Magnitude
					if dist <= maxD then
						if S.esp.chests and (sk == "Looting" or nid:find("Chest", 1, true)) then
							cCands[#cCands + 1] = { node = node, pos = pv.Position, dist = dist, nid = nid, prof = (type(def) == "table" and tonumber(def.proficiency)) or 0 }
						elseif S.esp.herbs and sk == "Alchemy" then
							hCands[#hCands + 1] = { node = node, pos = pv.Position, dist = dist, nid = nid, prof = (type(def) == "table" and tonumber(def.proficiency)) or 0 }
						elseif S.esp.gathering and sk ~= "Mining" and sk ~= "Lumbering" then
							gCands[#gCands + 1] = { node = node, pos = pv.Position, dist = dist, nid = nid }
						end
					end
				end
			end
			if #cCands > 0 then
				table.sort(cCands, function(a, b) return a.dist < b.dist end)
				local colC = Color3.fromRGB(245, 158, 11)
				for i = 1, math.min(#cCands, 20) do
					local c = cCands[i]
					local req = ((not compact) and c.prof > myLoot) and (" [Lv." .. c.prof .. "]") or ""
					espSnapshot[#espSnapshot + 1] = {
						kind = "static", key = c.node, pos = c.pos, label = "[CHEST] " .. c.nid .. req,
						col = colC, chamM = S.esp.chams and c.node or nil, forceC = S.esp.chams, hideBox = true,
					}
				end
			end
			if #hCands > 0 then
				table.sort(hCands, function(a, b) return a.dist < b.dist end)
				for i = 1, math.min(#hCands, 28) do
					local c = hCands[i]
					local req = ((not compact) and c.prof > myAlch) and (" [Lv." .. c.prof .. "]") or ""
					local col = (c.prof >= 70) and Color3.fromRGB(192, 132, 252) or Color3.fromRGB(52, 211, 153)
					espSnapshot[#espSnapshot + 1] = {
						kind = "static", key = c.node, pos = c.pos, label = (compact and "" or "[HERB] ") .. c.nid .. req,
						col = col, hideBox = true,
					}
				end
			end
			if #gCands > 0 then
				table.sort(gCands, function(a, b) return a.dist < b.dist end)
				local colG = Color3.fromRGB(52, 211, 153)
				for i = 1, math.min(#gCands, 25) do
					local c = gCands[i]
					espSnapshot[#espSnapshot + 1] = {
						kind = "static", key = c.node, pos = c.pos, label = c.nid, col = colG, hideBox = true,
					}
				end
			end
		end

		-- 5. Ground Drops & RareDrops
		if S.esp.drops then
			local colRare, colDrop = Color3.fromRGB(250, 204, 21), Color3.fromRGB(190, 242, 100)
			for _, fn in ipairs({ "GroundItems", "RareDrops" }) do
				local f = Workspace:FindFirstChild(fn)
				if f then
					local isRare = (fn == "RareDrops")
					for _, it in ipairs(f:GetChildren()) do
						local pos = it:IsA("BasePart") and it.Position or (it:IsA("PVInstance") and it:GetPivot().Position)
						if pos and (pos - refPos).Magnitude <= maxD then
							espSnapshot[#espSnapshot + 1] = {
								kind = "static", key = it, pos = pos, label = (isRare and "[RARE] " or "[DROP] ") .. it.Name,
								col = isRare and colRare or colDrop,
								chamM = (isRare and S.esp.chams and it:IsA("Model")) and it or nil,
								forceC = isRare and S.esp.chams, hideBox = true,
							}
						end
					end
				end
			end
		end

		-- 6. Smiths & Bazaar Brokers
		if S.esp.npcs then
			for _, m in ipairs(refreshNpcMarkers(frameNow)) do
				if (m.pos - refPos).Magnitude <= maxD then
					espSnapshot[#espSnapshot + 1] = {
						kind = "static", key = "NPC_" .. m.id, pos = m.pos, label = m.label, col = m.col, hideBox = true,
					}
				end
			end
		end

		-- 7. BossDoors
		if S.esp.bossDoors then
			local colBD = Color3.fromRGB(253, 224, 71)
			for _, b in ipairs(refreshBossDoorMarkers(frameNow)) do
				if (b.pos - refPos).Magnitude <= maxD then
					espSnapshot[#espSnapshot + 1] = {
						kind = "static", key = b.inst, pos = b.pos, label = b.label, col = colBD, hideBox = true,
					}
				end
			end
		end
	end

	RunService:BindToRenderStep(BIND_ESP, Enum.RenderPriority.Last.Value, function()
		if not isAliveEpoch() then return end
		local anyOn = (S.esp.enabled ~= false) and (
			S.esp.mobs or S.esp.bosses or S.esp.players or S.esp.tameables
			or S.esp.ores or S.esp.trees or S.esp.herbs or S.esp.chests or S.esp.gathering
			or S.esp.drops or S.esp.deathBags or S.esp.npcs or S.esp.bossDoors
		)
		if not anyOn then
			if not espHidden then
				hideAllESP()
				table.clear(espSnapshot)
				espHidden = true
			end
			return
		end

		local frameNow = os.clock()
		local hz = tonumber(S.esp.refreshHz)
		if hz == nil then hz = 60 end
		if hz > 0 and (frameNow - lastEspRenderAt) < (1 / hz) then
			return
		end
		lastEspRenderAt = frameNow
		espHidden = false

		local cam = Workspace.CurrentCamera
		if not cam then return end
		local hrp = getHRP()
		local refPos = (hrp and hrp.Position) or cam.CFrame.Position
		local maxD = tonumber(S.esp.maxDist) or 600
		local compact = (S.esp.compactMode == true)

		local sig = computeEspSig()
		if sig ~= lastSnapshotSig or (frameNow - lastSnapshotAt) >= 0.20 then
			lastSnapshotSig = sig
			lastSnapshotAt = frameNow
			rebuildEspSnapshot(frameNow, refPos, maxD, compact)
		end

		table.clear(activeChams)
		activeChamCount = 0
		for _, slot in pairs(espPool) do
			slot.active = false
		end

		for i = 1, #espSnapshot do
			local e = espSnapshot[i]
			local pos = e.pos
			if e.kind == "mob" then
				local inst = e.inst
				if inst and inst.Parent then
					local cf = getMobCF(inst)
					pos = cf and cf.Position or nil
				else
					pos = nil
				end
			elseif e.kind == "player" then
				local inst = e.inst
				pos = (inst and inst.Parent) and inst.Position or nil
			end
			if pos then
				local dist = (pos - refPos).Magnitude
				if dist <= maxD then
					drawEntitySlot(cam, e.key, pos, e.label, e.col, e.hpFrac, e.chamM, dist, frameNow, e.forceC, e.hideBox, maxD)
				end
			end
		end

		-- Prune stale/disabled 3D chams
		local anyChams = S.esp.chams or (S.esp.ores and S.esp.oreShowChams ~= false) or (S.esp.trees and S.esp.treeShowChams ~= false)
		for m, hl in pairs(chamPool) do
			if (not anyChams) or (not activeChams[m]) or (not m.Parent) or (not hl.Parent) then
				pcall(function() hl:Destroy() end)
				chamPool[m] = nil
				chamCols[m] = nil
			end
		end

		-- Hide inactive slots & periodically prune stale ScreenGui elements
		local doPrune = (frameNow - lastEspPrune) >= 5
		if doPrune then lastEspPrune = frameNow end
		for key, slot in pairs(espPool) do
			if not slot.active then
				if doPrune and (frameNow - (slot.lastSeen or 0)) > 15 then
					destroySlot(slot)
					espPool[key] = nil
				else
					hideSlot(slot)
				end
			end
		end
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

		local scheme = type(ClientCtx.getSchemeColor) == "function" and ClientCtx.getSchemeColor
			or function(_, fb) return fb end

		local bg = Instance.new("Frame")
		bg.Size = UDim2.fromScale(1, 1)
		bg.BackgroundColor3 = scheme("BackgroundColor", Color3.fromRGB(11, 11, 13))
		bg.BorderSizePixel = 0
		bg.Parent = sg

		local card = Instance.new("Frame")
		card.Size = UDim2.fromOffset(420, 190)
		card.AnchorPoint = Vector2.new(0.5, 0.5)
		card.Position = UDim2.fromScale(0.5, 0.5)
		card.BackgroundColor3 = scheme("MainColor", Color3.fromRGB(20, 21, 24))
		card.BorderSizePixel = 0
		card.Parent = bg
		Instance.new("UICorner", card).CornerRadius = UDim.new(0, 10)
		local stroke = Instance.new("UIStroke", card)
		stroke.Color = scheme("OutlineColor", Color3.fromRGB(40, 41, 47))

		local title = Instance.new("TextLabel")
		title.Size = UDim2.new(1, -24, 0, 28)
		title.Position = UDim2.fromOffset(12, 14)
		title.BackgroundTransparency = 1
		title.Font = Enum.Font.GothamBold
		title.TextSize = 16
		title.TextColor3 = scheme("AccentColor", Color3.fromRGB(224, 227, 235))
		title.Text = "FLUFFY · LOW-POWER AFK"
		title.Parent = card

		local body = Instance.new("TextLabel")
		body.Size = UDim2.new(1, -24, 0, 54)
		body.Position = UDim2.fromOffset(12, 46)
		body.BackgroundTransparency = 1
		body.Font = Enum.Font.GothamMedium
		body.TextSize = 13
		body.TextColor3 = scheme("FontColor", Color3.fromRGB(240, 241, 245))
		body.TextWrapped = true
		body.Text = "3D Rendering paused to save GPU & RAM."
		body.Parent = card

		local sub = Instance.new("TextLabel")
		sub.Size = UDim2.new(1, -24, 0, 36)
		sub.Position = UDim2.fromOffset(12, 102)
		sub.BackgroundTransparency = 1
		sub.Font = Enum.Font.Gotham
		sub.TextSize = 12
		sub.TextColor3 = scheme("MutedFontColor", Color3.fromRGB(154, 158, 168))
		sub.TextWrapped = true
		sub.Text = "Press RightShift for Hub Menu"
		sub.Parent = card

		local btn = Instance.new("TextButton")
		btn.Size = UDim2.fromOffset(170, 30)
		btn.AnchorPoint = Vector2.new(0.5, 1)
		btn.Position = UDim2.new(0.5, 0, 1, -14)
		btn.BackgroundColor3 = scheme("SurfaceColor", Color3.fromRGB(28, 29, 34))
		btn.Font = Enum.Font.GothamBold
		btn.TextSize = 12
		btn.TextColor3 = scheme("FontColor", Color3.fromRGB(240, 241, 245))
		btn.Text = "Restore 3D View"
		btn.AutoButtonColor = true
		btn.BorderSizePixel = 0
		btn.Parent = card
		Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 6)
		local btnStroke = Instance.new("UIStroke", btn)
		btnStroke.Color = scheme("OutlineColor", Color3.fromRGB(40, 41, 47))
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

-- ============================================================================
-- FLUFFY (LINK START) — 09 SESSION, WEBHOOK, RADAR HUD, TRAVEL & CLEANUP
-- ============================================================================
do
	local Players           = game:GetService("Players")
	local HttpService       = game:GetService("HttpService")
	local TeleportService   = game:GetService("TeleportService")
	local Workspace         = game:GetService("Workspace")
	local CoreGui           = game:GetService("CoreGui")
	local UserInputService  = game:GetService("UserInputService")
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local TextChatService   = game:GetService("TextChatService")
	local LocalPlayer       = Players.LocalPlayer

	local S, LS             = ClientCtx.S, ClientCtx.LS
	local isAliveEpoch      = ClientCtx.isAliveEpoch
	local regCleanup        = ClientCtx.regCleanup
	local regTask           = ClientCtx.regTask
	local spawnLoop         = ClientCtx.spawnLoop
	local getHRP            = ClientCtx.getHRP
	local getMobCF          = ClientCtx.getMobCF
	local isMobAlive        = ClientCtx.isMobAlive
	local isBossModel       = ClientCtx.isBossModel
	local getAllMobs         = ClientCtx.getAllMobs
	local cancelMove        = ClientCtx.cancelMove
	local notify            = ClientCtx.notify

	-- ========================================================================
	-- Session-only destinations. An explicit invalid URL must never fall back to another channel.
	local httpRequest = request or http_request or (syn and syn.request) or (fluxus and fluxus.request)
	local function validWebhook(url)
		return type(url) == "string" and url:match("^https://discord%.com/api/webhooks/%d+/[%w_%.%-]+$") ~= nil
			and not url:match("/%.%.?$")
	end

	function ClientCtx.sendWebhook(title, desc, colorDec, opts)
		local opt = type(opts) == "table" and opts or nil
		local channel = opt and opt.channel == "fish" and S.fish or S.guard
		local url = channel.webhookUrl
		if channel.webhookEnabled ~= true or not validWebhook(url) then return false end
		if opt and opt.url ~= nil and opt.url ~= url then return false end
		if type(httpRequest) ~= "function" then return false end

		local footerTxt = (opt and type(opt.footerText) == "string" and opt.footerText ~= "")
			and opt.footerText
			or ("Player: %s | Place: %s"):format(S.ui.hideName and "Hidden" or LocalPlayer.Name, tostring(game.PlaceId))
		local embed = {
			title       = tostring(title or "Event"),
			description = tostring(desc or ""),
			color       = tonumber(colorDec) or 10742325,
			footer      = { text = footerTxt },
			timestamp   = os.date("!%Y-%m-%dT%H:%M:%SZ"),
		}
		if opt and type(opt.author) == "table" then
			embed.author = opt.author
		elseif opt and type(opt.authorName) == "string" and opt.authorName ~= "" then
			embed.author = { name = opt.authorName }
		end
		if opt and type(opt.thumbnailUrl) == "string" and opt.thumbnailUrl ~= "" then
			embed.thumbnail = { url = opt.thumbnailUrl }
		end
		if opt and type(opt.fields) == "table" and #opt.fields > 0 then
			embed.fields = opt.fields
		end
		local bodyTbl = {
			username = (opt and type(opt.username) == "string") and opt.username or "Fluffy · Link Start",
			embeds   = { embed },
		}
		if opt and type(opt.content) == "string" and opt.content ~= "" then
			bodyTbl.content = opt.content
		end
		bodyTbl.allowed_mentions = { parse = {} }
		local encoded, payload = pcall(HttpService.JSONEncode, HttpService, bodyTbl)
		if not encoded then return false end
		local th = task.spawn(function()
			if not isAliveEpoch() or not channel.webhookEnabled or channel.webhookUrl ~= url then return end
			local ok, res = pcall(httpRequest, {
				Url     = url,
				Method  = "POST",
				Headers = { ["Content-Type"] = "application/json" },
				Body    = payload,
			})
			-- No automatic retry or cross-channel fallback. Never display URLs or raw error text.
			if opt and opt.test and isAliveEpoch() then
				local status = ok and type(res) == "table" and tonumber(res.StatusCode or res.status_code)
				local delivered = status and status >= 200 and status < 300
				notify("Webhook", delivered and "Test delivered." or "Test delivery failed or unconfirmed.", 3)
			end
		end)
		regTask(th)
		return true
	end

	-- ========================================================================
	-- 2. FLOOR TRAVEL (GateRequest) & SERVER HOP / REJOIN
	-- ========================================================================
	function ClientCtx.travelFloor(floorNum)
		local rem = LS.getRemotes()
		local gr = rem and rem.GateRequest
		if not gr then return false end
		local n = tonumber(floorNum) or 1
		notify("Floor Travel", "Requesting travel to Floor " .. tostring(n) .. "...", 3)
		local submitted = pcall(gr.FireServer, gr, "Travel", n)
		return submitted, submitted and "pending" or "failed"
	end

	function ClientCtx.rejoinServer()
		notify("Server", "Rejoining current server...", 3)
		pcall(function()
			TeleportService:TeleportToPlaceInstance(game.PlaceId, game.JobId, LocalPlayer)
		end)
	end

	local hopInFlightUntil = 0
	local hopCandidates = {}
	local hopInGameCandidates = {}
	local hopTried = {}
	local hopFailHooked = false
	local hopInGameFailHooked = false

	-- Country & continent normalization matching official ServersClient.luau (PlaceVersion 4304)
	local ISO_TO_COUNTRY = {
		SG = "Singapore", ID = "Indonesia", MY = "Malaysia", TH = "Thailand", VN = "Vietnam", PH = "Philippines",
		JP = "Japan", KR = "South Korea", CN = "China", HK = "Hong Kong", TW = "Taiwan", IN = "India",
		AU = "Australia", NZ = "New Zealand",
		US = "USA", CA = "Canada", MX = "Mexico", BR = "Brazil", AR = "Argentina", CL = "Chile",
		GB = "UK", UK = "UK", DE = "Germany", FR = "France", NL = "Netherlands", IE = "Ireland",
		ES = "Spain", PT = "Portugal", IT = "Italy", PL = "Poland", SE = "Sweden", NO = "Norway",
		FI = "Finland", DK = "Denmark", CH = "Switzerland", AT = "Austria", BE = "Belgium", CZ = "Czech Republic",
		RU = "Russia", TR = "Turkey", AE = "UAE", SA = "Saudi Arabia", ZA = "South Africa",
	}
	local COUNTRY_ALIASES = {
		["United States"] = "USA", ["United States of America"] = "USA",
		["United Kingdom"] = "UK", ["Great Britain"] = "UK",
		["The Netherlands"] = "Netherlands", ["Republic of Korea"] = "South Korea",
		Korea = "South Korea", ["Russian Federation"] = "Russia",
		Czechia = "Czech Republic", ["Viet Nam"] = "Vietnam", ["United Arab Emirates"] = "UAE",
	}
	local SEA_COUNTRIES = {
		Singapore = true, Malaysia = true, Indonesia = true, Thailand = true, Vietnam = true, Philippines = true, Cambodia = true,
	}
	local ASIA_COUNTRIES = {
		Singapore = true, Malaysia = true, Indonesia = true, Thailand = true, Vietnam = true, Philippines = true, Cambodia = true,
		Japan = true, ["South Korea"] = true, China = true, ["Hong Kong"] = true, Taiwan = true, India = true,
		Pakistan = true, Bangladesh = true, ["Sri Lanka"] = true, Kazakhstan = true, Mongolia = true,
	}
	local OCEANIA_COUNTRIES = { Australia = true, ["New Zealand"] = true, Fiji = true, Guam = true }
	local EUROPE_COUNTRIES = {
		UK = true, Germany = true, France = true, Netherlands = true, Ireland = true, Spain = true, Portugal = true,
		Italy = true, Poland = true, Sweden = true, Norway = true, Finland = true, Denmark = true, Switzerland = true,
		Austria = true, Belgium = true, ["Czech Republic"] = true, Romania = true, Hungary = true, Greece = true,
		Ukraine = true, Russia = true, Bulgaria = true, Croatia = true, Serbia = true, Slovakia = true, Slovenia = true,
		Estonia = true, Latvia = true, Lithuania = true, Luxembourg = true, Iceland = true,
	}
	local NA_COUNTRIES = {
		USA = true, Canada = true, Mexico = true, ["Costa Rica"] = true, Panama = true, Guatemala = true, ["Puerto Rico"] = true,
	}

	local function parseServerCountry(regionText)
		if type(regionText) ~= "string" then return nil end
		local tail = regionText:match(",%s*([^,]+)$") or regionText
		tail = tail:gsub("^%s+", ""):gsub("%s+$", "")
		if tail == "" or tail == "—" or tail == "-" then return nil end
		if tail:match("^%u%u$") then
			return ISO_TO_COUNTRY[tail] or tail
		end
		return COUNTRY_ALIASES[tail] or tail
	end

	local function getRegionTier(country, regionText, prefRegion)
		local pref = tostring(prefRegion or "Singapore")
		local rLow = type(regionText) == "string" and regionText:lower() or ""
		local isSG = (country == "Singapore") or (rLow:find("singapore", 1, true) ~= nil)
		if pref == "Any Region" then
			return 0
		elseif pref == "Singapore" then
			if isSG then return 0 end
			if country and SEA_COUNTRIES[country] then return 1 end
			if country and ASIA_COUNTRIES[country] then return 2 end
			if country and OCEANIA_COUNTRIES[country] then return 3 end
			return 4
		elseif pref == "Asia (SG Priority)" then
			if isSG then return 0 end
			if country and SEA_COUNTRIES[country] then return 1 end
			if country and ASIA_COUNTRIES[country] then return 2 end
			if country and OCEANIA_COUNTRIES[country] then return 3 end
			return 4
		elseif pref == "Southeast Asia" then
			if isSG then return 0 end
			if country and SEA_COUNTRIES[country] then return 0 end
			if country and ASIA_COUNTRIES[country] then return 1 end
			if country and OCEANIA_COUNTRIES[country] then return 2 end
			return 3
		elseif pref == "Japan" then
			if country == "Japan" or rLow:find("tokyo", 1, true) or rLow:find("japan", 1, true) then return 0 end
			if country and ASIA_COUNTRIES[country] then return 1 end
			return 2
		elseif pref == "Oceania" then
			if country and OCEANIA_COUNTRIES[country] then return 0 end
			if isSG or (country and SEA_COUNTRIES[country]) then return 1 end
			return 2
		elseif pref == "Europe" then
			if country and EUROPE_COUNTRIES[country] then return 0 end
			return 1
		elseif pref == "North America" then
			if country and NA_COUNTRIES[country] then return 0 end
			return 1
		end
		return 0
	end

	-- Pure helper (unit-testable): filter and rank in-game ServerListRequest rows by preferred region + lowest population
	local function rankInGameServers(servers, prefRegion, triedMap)
		local ranked = {}
		if type(servers) ~= "table" then return ranked end
		for _, srv in ipairs(servers) do
			if type(srv) == "table" and srv.id ~= nil and srv.here ~= true then
				local idStr = tostring(srv.id)
				local players = tonumber(srv.players) or 0
				local maxP = tonumber(srv.max) or 0
				local isFull = (maxP > 0 and players >= maxP)
				if not isFull and not (triedMap and triedMap[idStr]) then
					local regionStr = type(srv.region) == "string" and srv.region or ""
					local country = parseServerCountry(regionStr)
					local tier = getRegionTier(country, regionStr, prefRegion)
					ranked[#ranked + 1] = {
						id = srv.id,
						idStr = idStr,
						name = type(srv.name) == "string" and srv.name or ("Server " .. idStr),
						region = regionStr ~= "" and regionStr or "Unknown",
						country = country or "Unknown",
						players = players,
						max = maxP,
						started = tonumber(srv.started) or 0,
						tier = tier,
					}
				end
			end
		end
		table.sort(ranked, function(a, b)
			if a.tier ~= b.tier then return a.tier < b.tier end
			if a.players ~= b.players then return a.players < b.players end
			return a.started > b.started
		end)
		return ranked
	end
	ClientCtx.rankInGameServers = rankInGameServers
	ClientCtx.parseServerCountry = parseServerCountry

	local function tryNextInGameHopTarget()
		local rem = LS.getRemotes()
		local slReq = rem and rem.ServerListRequest
		if not slReq then return false end
		while #hopInGameCandidates > 0 do
			local pick = table.remove(hopInGameCandidates, 1)
			if pick and not hopTried[pick.idStr] then
				hopTried[pick.idStr] = true
				notify("Server Hop", ("Joining %s (%s · %d/%d)..."):format(pick.name, pick.region, pick.players, pick.max), 4)
				local ok, res, msg = pcall(slReq.InvokeServer, slReq, "Join", pick.id)
				if ok and res == true then
					hopInFlightUntil = os.clock() + 18
					return true
				elseif ok and type(msg) == "string" and msg ~= "" then
					notify("Server Hop", ("Join %s refused (%s), trying next..."):format(pick.name, msg), 2.5)
				end
			end
		end
		return false
	end

	local function tryNextHopTarget()
		while #hopCandidates > 0 do
			local pick = table.remove(hopCandidates, 1)
			if pick and pick ~= game.JobId and not hopTried[pick] then
				hopTried[pick] = true
				local okT = pcall(TeleportService.TeleportToPlaceInstance, TeleportService, game.PlaceId, pick, LocalPlayer)
				if okT then return true end
			end
		end
		pcall(TeleportService.Teleport, TeleportService, game.PlaceId, LocalPlayer)
		return false
	end

	function ClientCtx.hopServer(mode)
		local now = os.clock()
		if now < hopInFlightUntil then return end
		hopInFlightUntil = now + 8
		if not hopFailHooked then
			hopFailHooked = true
			ClientCtx.regConn(TeleportService.TeleportInitFailed:Connect(function(pl, teleportResult, errMsg)
				if not isAliveEpoch() or pl ~= LocalPlayer then return end
				if teleportResult == Enum.TeleportResult.Unauthorized or (type(errMsg) == "string" and errMsg:lower():find("restricted", 1, true)) then
					hopCandidates = {}
					hopInFlightUntil = os.clock() + 2
					notify("Server Hop", "Sub-place restricted by Roblox: use Hop Preferred Region (in-game ServerList) for Floor 2/3.", 5)
					return
				end
				hopInFlightUntil = os.clock() + 4
				task.delay(1.0, function()
					if isAliveEpoch() then
						if #hopInGameCandidates > 0 then
							tryNextInGameHopTarget()
						else
							tryNextHopTarget()
						end
					end
				end)
			end))
		end

		if not hopInGameFailHooked then
			local rem = LS.getRemotes()
			local slEv = rem and rem.ServerListEvent
			if slEv and slEv:IsA("RemoteEvent") then
				hopInGameFailHooked = true
				ClientCtx.regConn(slEv.OnClientEvent:Connect(function(evName, reasonMsg, deadId, fullId)
					if not isAliveEpoch() or evName ~= "JoinFailed" then return end
					if deadId ~= nil then hopTried[tostring(deadId)] = true end
					if fullId ~= nil then hopTried[tostring(fullId)] = true end
					if #hopInGameCandidates > 0 then
						hopInFlightUntil = os.clock() + 4
						task.delay(0.8, function()
							if isAliveEpoch() then tryNextInGameHopTarget() end
						end)
					else
						hopInFlightUntil = os.clock() + 1.5
						if type(reasonMsg) == "string" and reasonMsg ~= "" then
							notify("Server Hop", "In-game join failed: " .. reasonMsg, 3.5)
						end
					end
				end))
			end
		end

		-- Nearest Region (Roblox GeoIP Matchmaker fallback)
		if mode == "nearest_region" then
			notify("Server Hop", "Matchmaking via Roblox GeoIP (nearest datacenter)...", 4)
			local thReg = task.spawn(function()
				if not isAliveEpoch() then return end
				local okT, errT = pcall(TeleportService.Teleport, TeleportService, game.PlaceId, LocalPlayer)
				if not okT then
					hopInFlightUntil = os.clock() + 2
					notify("Server Hop", "GeoIP teleport failed: " .. tostring(errT), 4)
				end
			end)
			regTask(thReg)
			return
		end

		local useInGameFirst = (mode ~= "public_api")
		local prefRegion = (mode == "ingame_region" or mode == "lowest_ping" or mode == nil)
			and tostring((S.travel and S.travel.hopRegion) or "Singapore")
			or "Any Region"

		notify("Server Hop", useInGameFirst
			and ("Querying in-game Server List for %s (lowest pop)..."):format(prefRegion)
			or "Scanning public Roblox server list...", 3.5)

		local th = task.spawn(function()
			if not isAliveEpoch() then return end
			hopCandidates = {}
			hopInGameCandidates = {}

			-- 1) PRIMARY: Official in-game ServerListRequest (real Region/Country e.g. Singapore, SG + works on Floor 1, 2 & 3!)
			if useInGameFirst then
				local rem = LS.getRemotes()
				local slReq = rem and rem.ServerListRequest
				if slReq then
					local okL, resL = pcall(slReq.InvokeServer, slReq)
					if not isAliveEpoch() then return end
					if okL and type(resL) == "table" and type(resL.servers) == "table" and #resL.servers > 0 then
						local ranked = rankInGameServers(resL.servers, prefRegion, hopTried)
						-- If every server was tried previously, clear tried cache once and re-rank
						if #ranked == 0 and next(hopTried) ~= nil then
							hopTried = {}
							ranked = rankInGameServers(resL.servers, prefRegion, hopTried)
						end
						if #ranked > 0 then
							-- In generic Server Hop with Any Region, shuffle top low-pop tier slightly so multiple alts spread out
							if mode == nil and prefRegion == "Any Region" and #ranked > 2 then
								local poolMax = math.min(#ranked, math.max(4, math.floor(#ranked * 0.35)))
								for i = poolMax, 2, -1 do
									local j = math.random(1, i)
									ranked[i], ranked[j] = ranked[j], ranked[i]
								end
							end
							hopInGameCandidates = ranked
							local top = ranked[1]
							if top.tier > 0 and prefRegion ~= "Any Region" then
								notify("Server Hop", ("No open %s server right now — picking nearest fallback: %s (%d/%d)"):format(prefRegion, top.region, top.players, top.max), 4)
							end
							if tryNextInGameHopTarget() then
								return
							end
						end
					end
				end
			end

			-- 2) FALLBACK: Roblox Public Servers HTTP API (only if in-game ServerListRequest unavailable or returned no open servers)
			local lowestPingMode = (mode == "lowest_ping")
			local list = {}
			local seen = {}
			local cursor = ""
			local maxPages = lowestPingMode and 3 or 1
			for page = 1, maxPages do
				if not isAliveEpoch() then return end
				local url = ("https://games.roblox.com/v1/games/%d/servers/Public?sortOrder=Asc&limit=100%s"):format(
					game.PlaceId,
					(cursor ~= "") and ("&cursor=" .. HttpService:UrlEncode(cursor)) or ""
				)
				local ok, raw = pcall(function() return game:HttpGet(url) end)
				if not isAliveEpoch() then return end
				if not (ok and type(raw) == "string") then break end
				local okJ, data = pcall(HttpService.JSONDecode, HttpService, raw)
				if not (okJ and type(data) == "table" and type(data.data) == "table") then break end
				for _, srv in ipairs(data.data) do
					if type(srv) == "table" and srv.id and srv.id ~= game.JobId and not hopTried[srv.id] and not seen[srv.id] then
						seen[srv.id] = true
						local playing = tonumber(srv.playing) or 0
						local maxP = tonumber(srv.maxPlayers) or 999
						if playing > 0 and playing < (maxP - 1) then
							list[#list + 1] = {
								id = srv.id,
								playing = playing,
								ping = tonumber(srv.ping) or 999999,
								fps = tonumber(srv.fps) or 0,
							}
						end
					end
				end
				cursor = (type(data.nextPageCursor) == "string") and data.nextPageCursor or ""
				if cursor == "" then break end
			end
			if lowestPingMode then
				table.sort(list, function(a, b)
					if a.playing ~= b.playing then return a.playing < b.playing end
					return a.ping < b.ping
				end)
			else
				table.sort(list, function(a, b) return a.playing < b.playing end)
				local poolMax = math.min(#list, math.max(6, math.floor(#list * 0.4)))
				for i = poolMax, 2, -1 do
					local j = math.random(1, i)
					list[i], list[j] = list[j], list[i]
				end
			end
			for i = 1, #list do
				hopCandidates[#hopCandidates + 1] = list[i].id
			end
			tryNextHopTarget()
		end)
		regTask(th)
	end

	-- ========================================================================
	-- 3. 2D MINIMAP RADAR HUD
	-- ========================================================================
	local radarGui, radarCanvas, radarDots = nil, nil, {}
	local function ensureRadar()
		if radarGui and radarGui.Parent then return radarGui end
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
		sg.Name = "ClientRadarGui"
		sg.ResetOnSpawn = false
		sg.IgnoreGuiInset = true
		sg.DisplayOrder = 102
		pcall(function() sg:SetAttribute("FluffyOwner", "LinkStart") end)
		sg.Parent = parent

		local scheme = type(ClientCtx.getSchemeColor) == "function" and ClientCtx.getSchemeColor
			or function(_, fb) return fb end

		local box = Instance.new("Frame")
		box.Size = UDim2.fromOffset(164, 164)
		box.Position = UDim2.new(1, -184, 0, 20)
		box.BackgroundColor3 = scheme("BackgroundColor", Color3.fromRGB(11, 11, 13))
		box.BackgroundTransparency = 0.14
		box.BorderSizePixel = 0
		box.Parent = sg
		Instance.new("UICorner", box).CornerRadius = UDim.new(0, 10)
		local st = Instance.new("UIStroke", box)
		st.Color = scheme("OutlineColor", Color3.fromRGB(40, 41, 47))

		local selfDot = Instance.new("Frame")
		selfDot.Size = UDim2.fromOffset(6, 6)
		selfDot.AnchorPoint = Vector2.new(0.5, 0.5)
		selfDot.Position = UDim2.fromScale(0.5, 0.5)
		selfDot.BackgroundColor3 = scheme("AccentColor", Color3.fromRGB(224, 227, 235))
		selfDot.BorderSizePixel = 0
		selfDot.ZIndex = 4
		selfDot.Parent = box
		Instance.new("UICorner", selfDot).CornerRadius = UDim.new(1, 0)

		radarCanvas = box
		radarGui = sg
		return sg
	end

	regCleanup(function()
		if radarGui then pcall(function() radarGui:Destroy() end) end
	end)

	spawnLoop("RadarSync", function()
		if not S.esp.radar then
			if radarGui and radarGui.Parent then radarGui.Enabled = false end
			task.wait(0.3)
			return
		end
		local sg = ensureRadar()
		if not sg or not radarCanvas then task.wait(0.3); return end
		sg.Enabled = true

		local hrp = getHRP()
		local cam = Workspace.CurrentCamera
		if not hrp or not cam then task.wait(0.2); return end

		local myPos = hrp.Position
		local rng = math.max(tonumber(S.esp.radarRange) or 220, 40)
		local yaw = math.atan2(-cam.CFrame.LookVector.X, -cam.CFrame.LookVector.Z)
		local c, s = math.cos(-yaw), math.sin(-yaw)

		local idx = 0
		local function plot(worldPos, col, sz)
			local dx = worldPos.X - myPos.X
			local dz = worldPos.Z - myPos.Z
			local rx = (dx * c - dz * s) / rng
			local rz = (dx * s + dz * c) / rng
			if math.abs(rx) > 0.95 or math.abs(rz) > 0.95 then return end
			idx = idx + 1
			local dot = radarDots[idx]
			if not dot then
				dot = Instance.new("Frame")
				dot.AnchorPoint = Vector2.new(0.5, 0.5)
				dot.BorderSizePixel = 0
				dot.Parent = radarCanvas
				Instance.new("UICorner", dot).CornerRadius = UDim.new(1, 0)
				radarDots[idx] = dot
			end
			dot.Size = UDim2.fromOffset(sz, sz)
			dot.BackgroundColor3 = col
			dot.Position = UDim2.fromScale(0.5 + rx * 0.48, 0.5 + rz * 0.48)
			dot.Visible = true
		end

		for _, h in ipairs(getAllMobs(rng)) do
			if isMobAlive(h) then
				local cf = getMobCF(h)
				if cf then
					plot(cf.Position, isBossModel(h) and Color3.fromRGB(251, 191, 36) or Color3.fromRGB(248, 113, 113), isBossModel(h) and 6 or 4)
				end
			end
		end
		if (S.esp.ores and type(ClientCtx.ORE_SPECS) == "table") or (S.esp.trees and type(ClientCtx.WOOD_SPECS) == "table") then
			local ores = ClientCtx.ORE_SPECS
			local woods = ClientCtx.WOOD_SPECS
			local CollectionService = game:GetService("CollectionService")
			for _, node in ipairs(CollectionService:GetTagged("GatherNode")) do
				if node:IsA("Model") and node.Parent and node:GetAttribute("Depleted") ~= true then
					local nid = node:GetAttribute("Node")
					local oSpec = S.esp.ores and ores and ores[nid]
					local wSpec = S.esp.trees and woods and woods[nid]
					if oSpec and S.esp.oreTargets[oSpec.key] == true then
						plot(node:GetPivot().Position, oSpec.color, 5)
					elseif wSpec and S.esp.treeTargets[wSpec.key] == true then
						plot(node:GetPivot().Position, wSpec.color, 5)
					end
				end
			end
		end
		for _, pl in ipairs(Players:GetPlayers()) do
			if pl ~= LocalPlayer and pl.Character then
				local ph = pl.Character:FindFirstChild("HumanoidRootPart")
				if ph then plot(ph.Position, Color3.fromRGB(56, 189, 248), 5) end
			end
		end
		for i = idx + 1, #radarDots do
			radarDots[i].Visible = false
		end
		task.wait(0.08)
	end)

	-- ========================================================================
	-- 3B. UNIVERSAL CHAT LOGGER (TextChatService + Legacy Chatted + Floating HUD)
	-- ========================================================================
	-- Reads incoming messages via non-invasive signals (NEVER overwrites TextChatService.OnIncomingMessage).
	do
		local regConn = ClientCtx.regConn
		local CL = {
			entries = {},
			seq = 0,
			seenIds = {},
			seenRecent = {},
			filterText = "",
			channelFilter = "All", -- "All" | "Players" | "System"
			minimized = false,
			nativeOrigEnabled = nil,
		}
		ClientCtx.ChatLogger = CL

		local function escapeRich(str)
			local s = tostring(str or "")
			s = s:gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;")
			return s
		end

		local function stripRich(str)
			local s = tostring(str or "")
			s = s:gsub("</?[fbisu][^>]*>", ""):gsub("</?stroke[^>]*>", ""):gsub("<br%s*/?>", " ")
			return (s:gsub("^%s+", ""):gsub("%s+$", ""))
		end

		local function normalizeChannelName(rawName, isSystem)
			local n = tostring(rawName or "")
			if n == "RBXGeneral" or n == "All" or n == "" then
				return isSystem and "System" or "General"
			elseif n == "RBXSystem" then
				return "System"
			elseif n:sub(1, 10) == "RBXWhisper" then
				return "Whisper"
			elseif n:sub(1, 7) == "RBXTeam" then
				return "Team"
			end
			return n
		end

		local function isStaffUser(pl)
			if not pl then return false end
			local okA, admins = pcall(function() return LS and LS.shared and LS.shared("Admins") end)
			if okA and type(admins) == "table" then
				if admins[pl.UserId] or admins[pl.Name] then return true end
			end
			local okG, gm = pcall(function() return pl:GetAttribute("GameMaster") or pl:GetAttribute("CmdrModerator") end)
			if okG and gm == true then return true end
			return false
		end

		local function resolveSenderDist(pl)
			if not (pl and pl ~= LocalPlayer) then return nil end
			local myH = getHRP()
			local ch = pl.Character
			local pH = ch and ch:FindFirstChild("HumanoidRootPart")
			if myH and pH then
				return math.floor((pH.Position - myH.Position).Magnitude + 0.5)
			end
			return nil
		end

		local function formatEntryPlain(e)
			local parts = {}
			if S.chat.showTimestamps ~= false then
				parts[#parts + 1] = "[" .. tostring(e.ts or "00:00:00") .. "]"
			end
			parts[#parts + 1] = "[" .. tostring(e.channel or "General") .. "]"
			local who = tostring(e.sender or "Unknown")
			if e.displayName and e.displayName ~= "" and e.displayName ~= who then
				who = e.displayName .. " (@" .. who .. ")"
			end
			if e.isStaff then who = "[STAFF] " .. who end
			if S.chat.showDistance ~= false and type(e.dist) == "number" then
				who = who .. " (" .. tostring(e.dist) .. "m)"
			end
			return table.concat(parts, " ") .. " " .. who .. ": " .. tostring(e.text or "")
		end

		local function formatEntryRich(e)
			local segs = {}
			if S.chat.showTimestamps ~= false then
				segs[#segs + 1] = '<font color="#7A8194">[' .. escapeRich(e.ts) .. ']</font>'
			end
			local chCol = "#8EA4C8"
			if e.channel == "System" then chCol = "#F59E0B"
			elseif e.channel == "Whisper" then chCol = "#E879F9"
			elseif e.channel == "Team" then chCol = "#34D399"
			elseif e.channel == "Legacy" then chCol = "#94A3B8"
			end
			segs[#segs + 1] = '<font color="' .. chCol .. '">[' .. escapeRich(e.channel) .. ']</font>'

			local nameCol = "#60A5FA"
			if e.isSystem then nameCol = "#FBBF24"
			elseif e.isStaff then nameCol = "#F87171"
			elseif e.isLocal then nameCol = "#4ADE80"
			end
			local who = escapeRich(e.sender)
			if e.displayName and e.displayName ~= "" and e.displayName ~= e.sender then
				who = escapeRich(e.displayName) .. ' <font color="#8B93A7">(@' .. escapeRich(e.sender) .. ')</font>'
			end
			if e.isStaff then
				who = '<font color="#EF4444"><b>[STAFF]</b></font> ' .. who
			end
			local distTag = ""
			if S.chat.showDistance ~= false and type(e.dist) == "number" then
				distTag = ' <font color="#6B7280">(' .. tostring(e.dist) .. 'm)</font>'
			end
			segs[#segs + 1] = '<font color="' .. nameCol .. '"><b>' .. who .. '</b></font>' .. distTag .. ':'
			local msgCol = e.isSystem and "#FDE68A" or "#E5E7EB"
			segs[#segs + 1] = '<font color="' .. msgCol .. '">' .. escapeRich(e.text) .. '</font>'
			return table.concat(segs, " ")
		end

		local chatGui, chatFrame, chatScroll, chatTitleLbl, chatFilterBtn, chatSearchBox, chatBody = nil, nil, nil, nil, nil, nil, nil
		local rowPool = {}

		local function entryMatchesFilter(e)
			if e.isSystem and not S.chat.showSystem and CL.channelFilter ~= "System" then
				return false
			end
			if CL.channelFilter == "Players" and e.isSystem then
				return false
			elseif CL.channelFilter == "System" and not e.isSystem then
				return false
			end
			local q = (CL.filterText or ""):lower()
			if q ~= "" then
				local hay = (tostring(e.sender) .. " " .. tostring(e.displayName or "") .. " " .. tostring(e.channel) .. " " .. tostring(e.text)):lower()
				if not hay:find(q, 1, true) then
					return false
				end
			end
			return true
		end

		local function refreshChatHud(forceScrollBottom)
			if not (chatGui and chatGui.Parent and chatScroll) then return end
			local atBottom = forceScrollBottom == true
			if not atBottom then
				local maxY = math.max(0, chatScroll.AbsoluteCanvasSize.Y - chatScroll.AbsoluteWindowSize.Y)
				atBottom = (maxY <= 8) or ((maxY - chatScroll.CanvasPosition.Y) <= 44)
			end
			local shown = 0
			for _, e in ipairs(CL.entries) do
				if entryMatchesFilter(e) then
					shown = shown + 1
					local btn = rowPool[shown]
					if not btn then
						btn = Instance.new("TextButton")
						btn.Name = "Row" .. tostring(shown)
						btn.BackgroundTransparency = 1
						btn.BorderSizePixel = 0
						btn.Size = UDim2.new(1, -6, 0, 0)
						btn.AutomaticSize = Enum.AutomaticSize.Y
						btn.Font = Enum.Font.Gotham
						btn.TextSize = 12
						btn.RichText = true
						btn.TextWrapped = true
						btn.TextXAlignment = Enum.TextXAlignment.Left
						btn.TextYAlignment = Enum.TextYAlignment.Top
						btn.TextColor3 = Color3.fromRGB(229, 231, 235)
						btn.AutoButtonColor = false
						btn.Parent = chatScroll
						btn.MouseButton1Click:Connect(function()
							local raw = btn:GetAttribute("PlainLine")
							if type(raw) == "string" and raw ~= "" and type(setclipboard) == "function" then
								pcall(setclipboard, raw)
								notify("Chat Logger", "Copied message to clipboard.", 2)
							end
						end)
						rowPool[shown] = btn
					end
					btn.LayoutOrder = shown
					btn.Text = formatEntryRich(e)
					btn:SetAttribute("PlainLine", formatEntryPlain(e))
					btn.Visible = true
				end
			end
			for i = shown + 1, #rowPool do
				rowPool[i].Visible = false
			end
			if chatTitleLbl then
				chatTitleLbl.Text = ("Chat Logger (%d)"):format(#CL.entries)
			end
			if atBottom then
				task.defer(function()
					if chatScroll and chatScroll.Parent then
						local maxY = math.max(0, chatScroll.AbsoluteCanvasSize.Y - chatScroll.AbsoluteWindowSize.Y)
						chatScroll.CanvasPosition = Vector2.new(0, maxY + 64)
					end
				end)
			end
		end

		local function ensureChatGui()
			if chatGui and chatGui.Parent then return chatGui end
			local parent = nil
			if type(gethui) == "function" then
				local okH, hui = pcall(gethui)
				if okH and hui then parent = hui end
			end
			if not parent then
				parent = pcall(function() return CoreGui.Name end) and CoreGui or LocalPlayer:FindFirstChild("PlayerGui")
			end
			if not parent then return nil end

			local scheme = type(ClientCtx.getSchemeColor) == "function" and ClientCtx.getSchemeColor
				or function(_, fb) return fb end

			local sg = Instance.new("ScreenGui")
			sg.Name = "ClientChatLoggerGui"
			sg.ResetOnSpawn = false
			sg.IgnoreGuiInset = true
			sg.DisplayOrder = 103
			pcall(function() sg:SetAttribute("FluffyOwner", "LinkStart") end)
			sg.Parent = parent

			local frame = Instance.new("Frame")
			frame.Name = "ChatLoggerFrame"
			frame.Size = UDim2.fromOffset(410, 270)
			frame.Position = UDim2.new(0, 18, 1, -296)
			frame.BackgroundColor3 = scheme("BackgroundColor", Color3.fromRGB(11, 12, 16))
			frame.BackgroundTransparency = 0.12
			frame.BorderSizePixel = 0
			frame.Parent = sg
			Instance.new("UICorner", frame).CornerRadius = UDim.new(0, 10)
			local fStroke = Instance.new("UIStroke", frame)
			fStroke.Color = scheme("OutlineColor", Color3.fromRGB(44, 47, 58))
			fStroke.Thickness = 1

			local header = Instance.new("Frame")
			header.Name = "Header"
			header.Size = UDim2.new(1, 0, 0, 30)
			header.BackgroundColor3 = scheme("MainColor", Color3.fromRGB(18, 20, 27))
			header.BackgroundTransparency = 0.08
			header.BorderSizePixel = 0
			header.Parent = frame
			Instance.new("UICorner", header).CornerRadius = UDim.new(0, 10)

			local titleLbl = Instance.new("TextLabel")
			titleLbl.Size = UDim2.new(1, -172, 1, 0)
			titleLbl.Position = UDim2.fromOffset(10, 0)
			titleLbl.BackgroundTransparency = 1
			titleLbl.Font = Enum.Font.GothamBold
			titleLbl.TextSize = 12
			titleLbl.TextXAlignment = Enum.TextXAlignment.Left
			titleLbl.TextColor3 = Color3.fromRGB(232, 236, 245)
			titleLbl.Text = "Chat Logger (0)"
			titleLbl.Parent = header

			local function mkHdrBtn(txt, rightOff, w, cb)
				local b = Instance.new("TextButton")
				b.Size = UDim2.fromOffset(w, 20)
				b.Position = UDim2.new(1, -rightOff, 0, 5)
				b.BackgroundColor3 = Color3.fromRGB(30, 33, 44)
				b.BorderSizePixel = 0
				b.Font = Enum.Font.GothamMedium
				b.TextSize = 11
				b.TextColor3 = Color3.fromRGB(210, 216, 228)
				b.Text = txt
				b.Parent = header
				Instance.new("UICorner", b).CornerRadius = UDim.new(0, 5)
				b.MouseButton1Click:Connect(cb)
				return b
			end

			mkHdrBtn("Copy", 162, 42, function() CL.copyAll() end)
			mkHdrBtn("Clear", 114, 42, function() CL.clear() end)
			mkHdrBtn("_", 66, 26, function()
				CL.minimized = not CL.minimized
				if chatBody then chatBody.Visible = not CL.minimized end
				frame.Size = CL.minimized and UDim2.fromOffset(410, 30) or UDim2.fromOffset(410, 270)
			end)
			mkHdrBtn("X", 34, 26, function()
				CL.setVisible(false)
				if ClientCtx.Toggles and ClientCtx.Toggles.ChatLogEnabled then
					pcall(ClientCtx.Toggles.ChatLogEnabled.SetValue, ClientCtx.Toggles.ChatLogEnabled, false)
				end
			end)

			-- Smooth dragging on header
			local dragging, dragStart, startPos = false, nil, nil
			header.InputBegan:Connect(function(inp)
				if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then
					dragging = true
					dragStart = inp.Position
					startPos = frame.Position
				end
			end)
			regConn(UserInputService.InputChanged:Connect(function(inp)
				if dragging and (inp.UserInputType == Enum.UserInputType.MouseMovement or inp.UserInputType == Enum.UserInputType.Touch) then
					local d = inp.Position - dragStart
					frame.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X, startPos.Y.Scale, startPos.Y.Offset + d.Y)
				end
			end))
			regConn(UserInputService.InputEnded:Connect(function(inp)
				if dragging and (inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch) then
					dragging = false
				end
			end))

			local body = Instance.new("Frame")
			body.Name = "Body"
			body.Size = UDim2.new(1, 0, 1, -30)
			body.Position = UDim2.fromOffset(0, 30)
			body.BackgroundTransparency = 1
			body.Parent = frame

			local bar = Instance.new("Frame")
			bar.Size = UDim2.new(1, -12, 0, 24)
			bar.Position = UDim2.fromOffset(6, 4)
			bar.BackgroundTransparency = 1
			bar.Parent = body

			local search = Instance.new("TextBox")
			search.Size = UDim2.new(1, -76, 1, 0)
			search.BackgroundColor3 = Color3.fromRGB(20, 22, 30)
			search.BorderSizePixel = 0
			search.Font = Enum.Font.Gotham
			search.TextSize = 11
			search.TextXAlignment = Enum.TextXAlignment.Left
			search.TextColor3 = Color3.fromRGB(224, 228, 238)
			search.PlaceholderColor3 = Color3.fromRGB(110, 117, 134)
			search.PlaceholderText = "Filter player or keyword..."
			search.ClearTextOnFocus = false
			search.Text = ""
			search.Parent = bar
			Instance.new("UICorner", search).CornerRadius = UDim.new(0, 6)
			local pad = Instance.new("UIPadding", search)
			pad.PaddingLeft = UDim.new(0, 8)
			pad.PaddingRight = UDim.new(0, 6)
			search:GetPropertyChangedSignal("Text"):Connect(function()
				CL.filterText = search.Text or ""
				refreshChatHud(true)
			end)

			local fBtn = Instance.new("TextButton")
			fBtn.Size = UDim2.fromOffset(70, 24)
			fBtn.Position = UDim2.new(1, -70, 0, 0)
			fBtn.BackgroundColor3 = Color3.fromRGB(30, 34, 46)
			fBtn.BorderSizePixel = 0
			fBtn.Font = Enum.Font.GothamMedium
			fBtn.TextSize = 11
			fBtn.TextColor3 = Color3.fromRGB(190, 205, 232)
			fBtn.Text = "All"
			fBtn.Parent = bar
			Instance.new("UICorner", fBtn).CornerRadius = UDim.new(0, 6)
			fBtn.MouseButton1Click:Connect(function()
				if CL.channelFilter == "All" then
					CL.channelFilter = "Players"
				elseif CL.channelFilter == "Players" then
					CL.channelFilter = "System"
				else
					CL.channelFilter = "All"
				end
				fBtn.Text = CL.channelFilter
				refreshChatHud(true)
			end)

			local scroll = Instance.new("ScrollingFrame")
			scroll.Name = "Messages"
			scroll.Size = UDim2.new(1, -12, 1, -36)
			scroll.Position = UDim2.fromOffset(6, 32)
			scroll.BackgroundColor3 = Color3.fromRGB(15, 16, 22)
			scroll.BackgroundTransparency = 0.3
			scroll.BorderSizePixel = 0
			scroll.ScrollBarThickness = 4
			scroll.ScrollBarImageColor3 = Color3.fromRGB(90, 98, 120)
			scroll.CanvasSize = UDim2.new(0, 0, 0, 0)
			scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
			scroll.Parent = body
			Instance.new("UICorner", scroll).CornerRadius = UDim.new(0, 6)
			local sPad = Instance.new("UIPadding", scroll)
			sPad.PaddingTop = UDim.new(0, 5)
			sPad.PaddingBottom = UDim.new(0, 5)
			sPad.PaddingLeft = UDim.new(0, 6)
			sPad.PaddingRight = UDim.new(0, 6)
			local layout = Instance.new("UIListLayout", scroll)
			layout.SortOrder = Enum.SortOrder.LayoutOrder
			layout.Padding = UDim.new(0, 3)

			chatGui = sg
			chatFrame = frame
			chatScroll = scroll
			chatTitleLbl = titleLbl
			chatFilterBtn = fBtn
			chatSearchBox = search
			chatBody = body
			return sg
		end

		function CL.ingest(msgInfo)
			if type(msgInfo) ~= "table" then return false end
			if not (S.chat and (S.chat.enabled or S.chat.captureAlways)) then return false end
			local text = stripRich(msgInfo.text)
			if text == "" then return false end

			local now = tonumber(msgInfo.clk) or os.clock()
			local msgId = (type(msgInfo.messageId) == "string" and msgInfo.messageId ~= "") and msgInfo.messageId or nil
			if msgId then
				if CL.seenIds[msgId] then return false end
				CL.seenIds[msgId] = now
			end

			local isSystem = msgInfo.isSystem == true
			local sender = tostring(msgInfo.sender or (isSystem and "System" or "Unknown"))
			local dedupeKey = sender .. "|" .. (text:gsub("%s+", " "))
			local prevT = CL.seenRecent[dedupeKey]
			if prevT and (now - prevT) < 1.2 then
				return false
			end
			CL.seenRecent[dedupeKey] = now

			-- Periodic prune of dedupe tables to keep memory bounded
			CL.seq = CL.seq + 1
			if CL.seq % 80 == 0 then
				for k, t in pairs(CL.seenIds) do
					if (now - t) > 120 then CL.seenIds[k] = nil end
				end
				for k, t in pairs(CL.seenRecent) do
					if (now - t) > 15 then CL.seenRecent[k] = nil end
				end
			end

			local entry = {
				seq = CL.seq,
				ts = msgInfo.ts or os.date("%H:%M:%S"),
				channel = normalizeChannelName(msgInfo.channel, isSystem),
				sender = sender,
				displayName = msgInfo.displayName,
				userId = msgInfo.userId,
				text = text,
				isSystem = isSystem,
				isLocal = msgInfo.isLocal == true,
				isStaff = msgInfo.isStaff == true,
				dist = msgInfo.dist,
			}

			local cap = math.clamp(tonumber(S.chat.maxEntries) or 250, 50, 1000)
			CL.entries[#CL.entries + 1] = entry
			while #CL.entries > cap do
				table.remove(CL.entries, 1)
			end

			if S.chat.consoleMirror and ((not isSystem) or S.chat.showSystem) then
				pcall(print, "[ChatLog] " .. formatEntryPlain(entry))
			end
			if chatGui and chatGui.Parent and chatGui.Enabled then
				refreshChatHud(false)
			end
			return true
		end

		function CL.setVisible(show)
			S.chat.enabled = show == true
			if show then
				local sg = ensureChatGui()
				if sg then
					sg.Enabled = true
					refreshChatHud(true)
				end
			elseif chatGui and chatGui.Parent then
				chatGui.Enabled = false
			end
		end

		function CL.setNativeChatUnlocked(unlock)
			S.chat.unlockNativeChat = unlock == true
			local ok, wc = pcall(function() return TextChatService:FindFirstChildOfClass("ChatWindowConfiguration") end)
			if ok and wc then
				if CL.nativeOrigEnabled == nil then
					CL.nativeOrigEnabled = wc.Enabled
				end
				pcall(function()
					wc.Enabled = unlock and true or (CL.nativeOrigEnabled == true)
				end)
			end
		end

		function CL.clear()
			table.clear(CL.entries)
			table.clear(CL.seenIds)
			table.clear(CL.seenRecent)
			refreshChatHud(true)
		end

		function CL.copyAll()
			local lines = {}
			for _, e in ipairs(CL.entries) do
				if entryMatchesFilter(e) then
					lines[#lines + 1] = formatEntryPlain(e)
				end
			end
			if #lines == 0 then
				notify("Chat Logger", "No messages to copy.", 2)
				return false
			end
			if type(setclipboard) == "function" then
				pcall(setclipboard, table.concat(lines, "\n"))
				notify("Chat Logger", ("Copied %d chat lines to clipboard."):format(#lines), 2.5)
				return true
			end
			notify("Chat Logger", "Clipboard unavailable in this executor.", 2.5)
			return false
		end

		function CL.saveToFile()
			if type(writefile) ~= "function" then
				notify("Chat Logger", "writefile unavailable in this executor.", 2.5)
				return false
			end
			local lines = {}
			for _, e in ipairs(CL.entries) do
				if entryMatchesFilter(e) then
					lines[#lines + 1] = formatEntryPlain(e)
				end
			end
			if #lines == 0 then
				notify("Chat Logger", "No messages to save.", 2)
				return false
			end
			local fname = ("Fluffy_ChatLog_%s.txt"):format(os.date("%Y%m%d_%H%M%S"))
			local ok = pcall(writefile, fname, table.concat(lines, "\n"))
			notify("Chat Logger", ok and ("Saved %d lines -> %s"):format(#lines, fname) or "Failed to write log file.", 3)
			return ok
		end

		function CL.refresh()
			refreshChatHud(false)
		end

		-- Hook 1: TextChatService (modern Roblox chat — Link Start uses RBXGeneral & RBXSystem)
		local function handleTextChatMessage(msg, fallbackChannel)
			if not isAliveEpoch() or not msg then return end
			local status = msg.Status
			if status ~= nil and status ~= Enum.TextChatMessageStatus.Success and status ~= Enum.TextChatMessageStatus.Sending then
				return
			end
			local src = msg.TextSource
			local chName = (msg.TextChannel and msg.TextChannel.Name) or fallbackChannel or "RBXGeneral"
			local isSys = (src == nil) or (chName == "RBXSystem")
			local sender, dispName, uid, isLoc, isStf, dist = "System", nil, nil, false, false, nil
			if src then
				uid = src.UserId
				local pl = Players:GetPlayerByUserId(uid)
				if pl then
					sender = pl.Name
					dispName = pl.DisplayName
					isLoc = (pl == LocalPlayer)
					isStf = isStaffUser(pl)
					dist = resolveSenderDist(pl)
				else
					sender = stripRich(msg.PrefixText or ""):gsub(":%s*$", "")
					if sender == "" then sender = "User_" .. tostring(uid) end
				end
			else
				local pfx = stripRich(msg.PrefixText or ""):gsub(":%s*$", "")
				if pfx ~= "" then sender = pfx end
			end
			CL.ingest({
				messageId = msg.MessageId,
				channel = chName,
				sender = sender,
				displayName = dispName,
				userId = uid,
				text = msg.Text,
				isSystem = isSys,
				isLocal = isLoc,
				isStaff = isStf,
				dist = dist,
			})
		end

		pcall(function()
			if TextChatService and TextChatService.MessageReceived then
				regConn(TextChatService.MessageReceived:Connect(function(msg)
					handleTextChatMessage(msg, nil)
				end))
			end
			local hookedChannels = {}
			local function hookChannel(ch)
				if not (ch and ch:IsA("TextChannel") and not hookedChannels[ch]) then return end
				hookedChannels[ch] = true
				regConn(ch.MessageReceived:Connect(function(msg)
					handleTextChatMessage(msg, ch.Name)
				end))
			end
			local chFolder = TextChatService:FindFirstChild("TextChannels")
			if chFolder then
				for _, ch in ipairs(chFolder:GetChildren()) do hookChannel(ch) end
				regConn(chFolder.ChildAdded:Connect(hookChannel))
			end
			regConn(TextChatService.ChildAdded:Connect(function(child)
				if not isAliveEpoch() then return end
				if child.Name == "TextChannels" then
					for _, ch in ipairs(child:GetChildren()) do hookChannel(ch) end
					regConn(child.ChildAdded:Connect(hookChannel))
				elseif child:IsA("ChatWindowConfiguration") and S.chat.unlockNativeChat then
					task.defer(function()
						if isAliveEpoch() and S.chat.unlockNativeChat then
							pcall(function() child.Enabled = true end)
						end
					end)
				end
			end))
		end)

		-- Hook 2: Universal legacy fallback (Player.Chatted + DefaultChatSystemChatEvents)
		local playerChatConns = {}
		local function hookPlayerChatted(pl)
			if not pl or playerChatConns[pl] then return end
			local conn = pl.Chatted:Connect(function(msgText)
				if not isAliveEpoch() then return end
				CL.ingest({
					channel = "Legacy",
					sender = pl.Name,
					displayName = pl.DisplayName,
					userId = pl.UserId,
					text = msgText,
					isSystem = false,
					isLocal = (pl == LocalPlayer),
					isStaff = isStaffUser(pl),
					dist = resolveSenderDist(pl),
				})
			end)
			playerChatConns[pl] = conn
			regConn(conn)
		end
		for _, pl in ipairs(Players:GetPlayers()) do hookPlayerChatted(pl) end
		regConn(Players.PlayerAdded:Connect(hookPlayerChatted))
		regConn(Players.PlayerRemoving:Connect(function(pl)
			local c = playerChatConns[pl]
			if c then
				pcall(function() c:Disconnect() end)
				playerChatConns[pl] = nil
			end
		end))

		pcall(function()
			local dcs = ReplicatedStorage:FindFirstChild("DefaultChatSystemChatEvents")
			local onMsg = dcs and dcs:FindFirstChild("OnMessageDoneFiltering")
			if onMsg and onMsg:IsA("RemoteEvent") then
				regConn(onMsg.OnClientEvent:Connect(function(data)
					if not isAliveEpoch() or type(data) ~= "table" then return end
					local who = tostring(data.FromSpeaker or "Unknown")
					local pl = Players:FindFirstChild(who)
					CL.ingest({
						channel = tostring(data.OriginalChannel or "Legacy"),
						sender = who,
						displayName = pl and pl.DisplayName or nil,
						userId = pl and pl.UserId or nil,
						text = data.Message,
						isSystem = (who == "System" or who == ""),
						isLocal = (pl == LocalPlayer),
						isStaff = isStaffUser(pl),
						dist = resolveSenderDist(pl),
					})
				end))
			end
		end)

		regCleanup(function()
			if CL.nativeOrigEnabled ~= nil then
				pcall(function()
					local wc = TextChatService:FindFirstChildOfClass("ChatWindowConfiguration")
					if wc then wc.Enabled = CL.nativeOrigEnabled end
				end)
			end
			if chatGui then pcall(function() chatGui:Destroy() end) end
		end)
	end

	-- ========================================================================
	-- 4. CLEAN UNLOAD
	-- ========================================================================
	function ClientCtx.Unload(opts)
		if ClientCtx.Unloaded then return end
		ClientCtx.Unloading = true
		ClientCtx.Unloaded = true
		ClientCtx.InstallLocked = true
		if type(ClientCtx.bumpTaskTokens) == "function" then pcall(ClientCtx.bumpTaskTokens) end
		pcall(cancelMove)

		for _, th in ipairs(ClientCtx.Threads or {}) do pcall(task.cancel, th) end
		for _, th in ipairs(ClientCtx.PendingTasks or {}) do pcall(task.cancel, th) end
		for _, fn in ipairs(ClientCtx.Cleanups or {}) do pcall(fn) end
		for _, conn in ipairs(ClientCtx.Connections or {}) do pcall(function() conn:Disconnect() end) end
		if ClientCtx.Window and type(ClientCtx.Window.Unload) == "function" then
			pcall(function() ClientCtx.Window:Unload() end)
		end
		if ClientCtx.Library and type(ClientCtx.Library.Unload) == "function" then
			pcall(function() ClientCtx.Library:Unload() end)
		elseif ClientCtx.Library and ClientCtx.Library.ScreenGui then
			pcall(function() ClientCtx.Library.ScreenGui:Destroy() end)
			if ClientCtx.Library.OverlayScreenGui then
				pcall(function() ClientCtx.Library.OverlayScreenGui:Destroy() end)
			end
		end
	end
end

-- ============================================================================
-- FLUFFY (LINK START) — 09 BRAND LOGO ASSET LOADER
-- ============================================================================
do
	local branding = {
		asset    = "assets/fluffy-logo-ui.png",
		url      = "https://raw.githubusercontent.com/bevankeren/eldforge/refs/heads/main/assets/fluffy-logo-ui.png",
		cache    = "ClientBrandLogo-a15c144f340e.png",
		bytes    = 49117,
		state    = "UNRESOLVED",
	}
	ClientCtx.Branding = branding

	local function validLogo(data)
		return type(data) == "string" and #data == branding.bytes
			and data:sub(1, 8) == "\137PNG\r\n\26\n"
	end

	function ClientCtx.resolveBrandLogo(allowNetwork)
		if branding.image then return branding.image end
		local register = getcustomasset or getsynasset
		if type(register) ~= "function" then
			branding.state = "UNSUPPORTED_CUSTOM_ASSETS"
			return nil
		end
		local function loadFile(path)
			if type(isfile) == "function" then
				local ok, exists = pcall(isfile, path)
				if not ok or not exists then return nil end
			elseif type(readfile) ~= "function" then
				return nil
			end
			if type(readfile) == "function" then
				local okR, data = pcall(readfile, path)
				if not okR or not validLogo(data) then return nil end
			end
			local pub = path
			if path ~= branding.cache and type(readfile) == "function" and type(writefile) == "function" then
				local copied = pcall(function() writefile(branding.cache, readfile(path)) end)
				if copied then pub = branding.cache end
			end
			local okReg, img = pcall(register, pub)
			if okReg and type(img) == "string" and img ~= "" then
				branding.image, branding.state = img, "REGISTERED"
				return img
			end
			return nil
		end

		for _, path in ipairs({ branding.cache, branding.asset, "linkstart/" .. branding.asset, "eldforge/" .. branding.asset }) do
			local img = loadFile(path)
			if img then return img end
		end
		if allowNetwork == false or type(writefile) ~= "function" then return nil end

		local okNet, data = pcall(function() return game:HttpGet(branding.url) end)
		if okNet and validLogo(data) then
			pcall(writefile, branding.cache, data)
			return loadFile(branding.cache)
		end
		return nil
	end

	function ClientCtx.styleBrandLogoImages(img)
		if not img or not ClientCtx.Library or not ClientCtx.Library.ScreenGui then return end
		pcall(function()
			for _, desc in ipairs(ClientCtx.Library.ScreenGui:GetDescendants()) do
				if desc:IsA("ImageLabel") and desc.Image == img then
					desc.ScaleType = Enum.ScaleType.Fit
				end
			end
		end)
	end
end

-- ============================================================================
-- FLUFFY (LINK START) — 10 UI BUILDER (OVERHAULED ICONRAIL + SUBTABS + MANAGERS)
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
			TabLayout              = S.ui.tabLayout or "Top",
			IconRail               = true,
			ExpandIconRail         = true,
			ModuleAccents          = true,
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
			Size                   = UDim2.fromOffset(900, 520),
			SideTabsWidth          = 180,
			Center                 = true,
			AutoShow               = true,
			CornerRadius           = 10,
			ToggleButtonIcon       = brandLogo or "layout-grid",
			Resizable              = true,
			NotifySide             = S.ui.notifySide or "Right",
			ToggleKeybind          = Enum.KeyCode.RightShift,
			Animations             = {
				ToggleWindow = false,
				TabSwitch    = false,
				Groupbox     = false,
				Dropdown     = true,
				KeyPicker    = false,
				ScriptPulse  = true,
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
			S.travel.selectedFloor = ClientCtx.getCurrentFloor()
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
		local modCombat   = Window:AddTab({ Name = "Combat",   Icon = "swords",   Description = "Farm, leveling, floor boss & auto parry" })
		local modWorld    = Window:AddTab({ Name = "World",    Icon = "globe",    Description = "Mining, lumbering, fishing, taming & travel" })
		local modPlayer   = Window:AddTab({ Name = "Player",   Icon = "user",     Description = "Character, safety guards & ESP visuals" })
		local modSettings = Window:AddTab({ Name = "Settings", Icon = "settings", Description = "Interface, low-power, themes & configs" })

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
			modCombat   = wrapFreeFloorModule(modCombat,   { Farm = true })
			modWorld    = wrapFreeFloorModule(modWorld,    {})
			modPlayer   = wrapFreeFloorModule(modPlayer,   {})
			modSettings = wrapFreeFloorModule(modSettings, { General = true, ["Themes & Configs"] = true })
		end

		-- ====================================================================
		-- 1. COMBAT -> FARM
		-- ====================================================================
		do
			local tab = modCombat:AddSubTab("Farm", "sword", "Mob targeting, positioning & rotation")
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
			local tab = modCombat:AddSubTab("Leveling", "trending-up", "Auto leveling: smart quests, XP mobs & stats")
			local gbL = tab:AddGroupbox({ Side = "Left",  Name = "Auto Leveling", IconName = "sparkles", Description = "Quests, XP mobs, stat allocation & restock" })
			local gbR = tab:AddGroupbox({ Side = "Right", Name = "Live Progress", IconName = "activity", Description = "Current task, XP/hr & milestone points" })

			local tgLevel = gbL:AddToggle("LevelEnabled", {
				Text = "Auto Leveling", Default = S.level.enabled,
				Tooltip = "Built-in: Auto Parry always ON, independent Behind/Orbit/Front positioning, Daily Board, safe HP retreat, auto heal & XP/min quests",
				Callback = function(v)
					S.level.enabled = v
					if v then
						if S.farm.enabled and ClientCtx.Toggles.FarmEnabled then
							pcall(ClientCtx.Toggles.FarmEnabled.SetValue, ClientCtx.Toggles.FarmEnabled, false)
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
			local tab = modCombat:AddSubTab("Boss", "skull", "Auto floor boss: travel, enter, behind-attach, AoE evade & survival")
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
			local tab = modCombat:AddSubTab("Parry", "shield", "Auto parry, dodge & hitboxes")
			local gbL = tab:AddGroupbox({ Side = "Left",  Name = "Defense",        IconName = "shield-check",       Description = "Smart parry, unblockable dodge & clash" })
			local gbR = tab:AddGroupbox({ Side = "Right", Name = "Timing & Debug", IconName = "sliders-horizontal", Description = "Detection radius, timing lead & telemetry" })

			local tgParry = gbL:AddToggle("ParryEnabled", {
				Text = "Auto Parry", Default = S.parry.enabled,
				Tooltip = "Built-in: feint cancel, zero-dmg roar skip, unblockable dodge, clash/pin, ping comp, all anims & always-on v5 telemetry (forced ON during Auto Leveling)",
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
		-- 5. WORLD -> MINING & MARKET (CLEAN AUTO MINE, ORE ESP & BAZAAR)
		-- ====================================================================
		do
			local tab = modWorld:AddSubTab("Mining & Market", "pickaxe", "Danger-aware Auto Mine, Ore ESP & Bazaar selling")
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
			local tab = modWorld:AddSubTab("Lumbering", "axe", "Adaptive Auto Chop, Tree ESP & Bazaar wood selling")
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
		-- 5A. WORLD -> FISHING (100% PERFECT CATCH, COOKING & DISCORD WEBHOOK)
		-- ====================================================================
		do
			local tab = modWorld:AddSubTab("Fishing", "fish", "100% Perfect Catch, underground safe fish, cooking & webhook")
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
			local tab = modWorld:AddSubTab("Taming", "heart", "Auto patrol tameable mobs & perfect feed")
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
		-- 6. WORLD -> TRAVEL (HARDENED TERRAIN-HUGGING SMOOTH GLIDE)
		-- ====================================================================
		do
			local tab = modWorld:AddSubTab("Travel", "compass", "Zones, floor gates & server")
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
			gbL:AddDivider("Landmarks")
			local curFloorNum = type(ClientCtx.getCurrentFloor) == "function" and ClientCtx.getCurrentFloor() or (tonumber(LocalPlayer:GetAttribute("Floor")) or 1)
			gbL:AddLabel(("Detected Floor: F%d (F1-F3 Supported)"):format(curFloorNum))
			gbL:AddButton({ Text = "Glide to Daily Board", Func = function()
				local cs = game:GetService("CollectionService")
				local b = cs:GetTagged("DailyBoard")[1]
				if b and b:IsA("PVInstance") then
					task.spawn(function() ClientCtx.moveToCFrame(b:GetPivot() * CFrame.new(0, 0, -5)) end)
					notify("Travel", "Gliding to Daily Board...", 2.5)
				end
			end })
			gbL:AddButton({ Text = ("F%d Labyrinth"):format(curFloorNum), Tooltip = "Glide grounded to current floor Labyrinth entrance (supports F1, F2 & F3)", Func = function()
				if type(ClientCtx.travelToLabyrinth) == "function" then
					ClientCtx.travelToLabyrinth()
				end
			end }):AddButton({ Text = ("F%d BossDoor"):format(curFloorNum), Tooltip = "Travel safely through Labyrinth to current floor BossDoor (supports F1, F2 & F3)", Func = function()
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
				Tooltip = "Uses the game's built-in ServerListRequest (real country/region, works on Floor 1/2/3)",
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
			local tab = modPlayer:AddSubTab("Character", "user", "Movement, survival & camera")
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
			local tab = modPlayer:AddSubTab("Safety", "shield-alert", "Staff guard, proximity & webhook")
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
			local tab = modPlayer:AddSubTab("Visuals", "eye", "Modern pill ESP, resource highlights & 2D radar")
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
				Tooltip = "Caps background windows to save CPU while keeping >= 15 FPS for 100% Perfect fishing",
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
					"MenuKeybind", "KeybindMenuOpen", "TabLayoutSelect", "DPIScaleSelect", "QuickOreEsp",
					"SessionGearChanges", "SessionBuyTool", "SessionLevelAutoSell", "SessionLevelStatBuild",
					"SessionLevelAutoRestock", "SessionBazaarAutoSell", "SessionFishAutoBuyRod", "SessionFishAutoCook",
					"SessionFishAutoEatLuck", "SessionFishAutoFreshBait", "SessionFishWebhookOn", "SessionWebhookOn",
					"SessionFishWebhookUrl", "SessionWebhookUrl", "FishWebhookUrl", "WebhookUrl",
				})
				SaveManager:SetFolder("Fluffy/LinkStart")
				SaveManager:BuildConfigSection(subAppear, "folder-cog")
				if not ClientCtx.SkipUIAutoload then SaveManager:LoadAutoloadConfig() end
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
						setLbl(ui.lblLevelRate, ("Net: %d XP/hr | Gained: +%d Lv"):format(lvState.xpPerHour or 0, lvState.levelsGained or 0))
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
				if S.farm.enabled then activeTags[#activeTags + 1] = "Farm" end
				if S.quest.enabled then activeTags[#activeTags + 1] = "Quest" end
				if S.parry.enabled then activeTags[#activeTags + 1] = "Parry" end
				if S.gather.enabled then activeTags[#activeTags + 1] = (tostring(S.gather.mineMode or "") == "All Gathering") and "Gather" or "Mine" end
				if S.chop.enabled then activeTags[#activeTags + 1] = "Chop" end
				if S.fish.enabled then activeTags[#activeTags + 1] = "Fish" end
				if S.tame.enabled then activeTags[#activeTags + 1] = "Tame" end

				local now = os.clock()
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
