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
				) then
					pcall(function() ch:Destroy() end)
				end
			end
		end
	end
end

-- Load BeverlyLIB & SaveManager
local Library, SaveManager
do
	local LIB_URL = "https://raw.githubusercontent.com/bevankeren/BeverlyLIB/main/Library.lua"
	local SM_URL  = "https://raw.githubusercontent.com/bevankeren/BeverlyLIB/main/addons/SaveManager.lua"

	local function safeFetchCode(url, fallbackPath, cacheKey)
		if cacheKey and type(_G[cacheKey]) == "string" and #_G[cacheKey] > 200 then
			return _G[cacheKey]
		end
		local ok, src = pcall(function() return game:HttpGet(url) end)
		if ok and type(src) == "string" and #src > 200 then
			if cacheKey then _G[cacheKey] = src end
			return src
		end
		if type(isfile) == "function" and type(readfile) == "function" and fallbackPath and isfile(fallbackPath) then
			local okF, fsrc = pcall(readfile, fallbackPath)
			if okF and type(fsrc) == "string" and #fsrc > 200 then
				if cacheKey then _G[cacheKey] = fsrc end
				return fsrc
			end
		end
		return nil
	end

	local libSrc = safeFetchCode(LIB_URL, "ClientUI/Library.lua", "__ClientUISrcCache")
	assert(libSrc, "[Fluffy LinkStart] Failed to load UI Library.lua")
	Library = loadstring(libSrc)()
	assert(type(Library) == "table", "[Fluffy LinkStart] UI Library returned invalid table")

	local smSrc = safeFetchCode(SM_URL, "ClientUI/addons/SaveManager.lua", "__ClientSMSrcCache")
	if smSrc then
		local okSm, mod = pcall(function() return loadstring(smSrc)() end)
		if okSm and type(mod) == "table" then
			SaveManager = mod
		end
	end
end

local ClientCtx = {
	Version        = "1.2",
	Edition        = "Premium", -- "Premium" (main.lua) | "Free" (main_free.lua)
	AllowInstaKill = true,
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
		positionMode      = "Front",           -- "Front" | "Behind" | "Orbit"
		attackDist        = 3.5,
		orbitSpeed        = 2.6,
		maxRange          = 180,
		hoverOffset       = 0.0,
		autoAttack        = true,
		autoCombo         = true,
		autoHeavy         = false,
		autoSkills        = false,
		skillMode         = "Priority",        -- "Priority" | "Sequence"
		skillOrder        = "1,2,3,4",         -- Slot order for Priority / Sequence rotation
		skillSlots        = { ["1"] = true, ["2"] = true, ["3"] = true, ["4"] = true },
		autoUnsheathe     = true,
		autoCollectDrops  = true,
		prefer1v1         = true,
		skipShelled       = true,
		skipLurking       = true,
		useSmoothGlide    = true,
	},

	parry = {
		enabled           = false,
		mode              = "Smart (Parry+Dodge)", -- "Smart (Parry+Dodge)" | "Parry Only" | "Dodge Only" | "Block Then Dodge"
		parryEnabled      = true,
		dodgeEnabled      = true,
		autoCounter       = true,              -- Auto follow-up attack/skill after parry/flash counter
		range             = 95,
		extraRange        = 3.5,
		leadMs            = 10,                -- Extra timing lead in ms (dead-center in 200ms parry window)
		holdMs            = 210,               -- Guard hold duration ms before release
		minReactMs        = 15,                -- Ignore impacts below minReactMs unless instant reactive
		pingComp          = true,
		pingWeight        = 0.88,
		predictVel        = true,
		hitboxCheck       = true,
		faceAttacker      = true,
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
		logSkips          = false,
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
		targetLevel       = 0,                       -- 0 = No limit
		maxMobDelta       = 1,                       -- Max mob level above player level
		includeBosses     = false,
		statBuild         = "Smart (Auto Trait)",    -- "Smart (Auto Trait)" | "Off" | "Balanced (Prowess+Survival)" | "Prowess" | "Survival" | "Agility" | "Intelligence" | ...
	},

	gather = {
		enabled           = false,
		autoStrike        = true,              -- Perfect server-time strike timing
		perfectBiasMs     = 0,
		autoMoveToNode    = true,
		maxRange          = 220,
		selectedSkills    = { Mining = true, Lumbering = true, Alchemy = true, Looting = true },
	},

	fish = {
		enabled           = false,
		autoCast          = true,
		autoHook          = true,
		autoReel          = true,
		perfectLand       = true,
		autoBuyRod        = true,
		autoHoldRod       = true,
		autoMoveToWater   = true,
		waterFilter       = "Any",             -- "Any" | "Lake / Pond" | "River / Stream"
		underground       = false,             -- Tuck beneath solid shoreline (verified 0 ServerMove at 6.5m)
		undergroundDepth  = 6.5,
		autoCookFish      = true,              -- Auto-cook fish at nearest Campfire until Cooking 40, then cook BlueCarp -> GrilledCarp
		autoEatLuckFood   = true,              -- Auto-eat GrilledCarp (+8 FishingLuck / 15m) if in bag
		autoFreshBait     = false,             -- Optional: auto unlock JoesSupper (3 Lake Perch) & turn in repeatable FreshBait (5 Minnows = +50 XP + 16 Col) at FishermanJoe
		webhookEnabled    = true,
		webhookUrl        = "",                -- Dedicated Fish Discord webhook (falls back to Safety Webhook URL)
		webhookMode       = "All Catches",     -- "All Catches" | "Rare & Records" | "Cardinal Only"
	},

	travel = {
		safeMove          = true,              -- Physics Humanoid:MoveTo + NavMesh + WalkSpeed Bypass (zero CFrame-TP)
		noclipTravel      = true,              -- Enable anti-snag noclip during travel & combat chase (auto-restores when idle)
		glideSpeed        = 25,                -- Legal-range Sprint speed (25 <= 25.6 MoveSpeed.top), backed off if ServerMove fires
		safeStepMax       = 1.4,
		autoSettle        = true,
		wallAvoid         = true,              -- Horizontal raycast obstacle avoidance with sticky lateral detour
		selectedZone      = "F1 North Gate",
		selectedFloor     = 1,
	},

	player = {
		antiAfk           = true,              -- Safe VirtualUser anti-AFK (never touches Player.Idled!)
		autoSprint        = false,             -- Uses CombatRequest("Sprint", true), never writes WalkSpeed directly
		speedBoost        = false,             -- Always-on manual WalkSpeed bypass (uses hooked CombatClient.updateWalkSpeed)
		walkSpeed         = 42,                -- Manual WalkSpeed bypass target (st/s)
		autoRodeo         = true,              -- Auto-steer (A/D) & auto-brace during Giant Truffle Mole rodeo taming
		autoPotion        = false,
		potionHpPct       = 45,
		autoUnstuck       = true,
		noclip            = false,
		fullbright        = false,
		noFog             = false,
		fov               = 70,
		cameraUnlocked    = false,
	},

	guard = {
		antiDetect        = true,              -- Strict anti-tamper & ServerMove protection
		blockServerMove   = false,             -- Optional: disable MoveClient ServerMove rollback handler
		blockGroupPrompt  = true,              -- Suppress DailyClient/ThanksClient GroupService:PromptJoinAsync spam
		playerProximity   = false,
		proximityRange    = 65,
		staffGuard        = true,              -- Uses ReplicatedStorage.Shared.Admins, GameMaster & CmdrModerator flags
		staffAction       = "Pause",           -- "Pause" (Stop Farm) | "Hop" | "Notify"
		webhookEnabled    = false,
		webhookUrl        = "",
		serverMoveBackoff = true,              -- Auto throttle glide speed if ServerMove fires
	},

	esp = {
		mobs              = false,
		bosses            = false,
		players           = false,
		gathering         = false,
		drops             = false,
		boxes             = true,
		names             = true,
		distance          = true,
		healthBar         = true,
		tracers           = false,
		chams             = true,
		radar             = false,
		radarRange        = 220,
		maxDist           = 600,
	},

	ui = {
		theme             = "Fluffy",
		notifySide        = "Right",
		hideName          = false,
		glideSpeed        = 25,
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

-- ============================================================================
-- THEMES & NOTIFY
-- ============================================================================
local THEMES = {
	Fluffy = {
		Background = Color3.fromRGB(16, 17, 20),
		Surface    = Color3.fromRGB(23, 25, 30),
		Elevated   = Color3.fromRGB(30, 32, 39),
		Accent     = Color3.fromRGB(163, 230, 53),
		AccentSoft = Color3.fromRGB(190, 242, 100),
		Text       = Color3.fromRGB(240, 242, 246),
		SubText    = Color3.fromRGB(154, 160, 174),
		Border     = Color3.fromRGB(48, 52, 62),
	},
	Crimson = {
		Background = Color3.fromRGB(18, 14, 16),
		Surface    = Color3.fromRGB(26, 20, 23),
		Elevated   = Color3.fromRGB(36, 27, 31),
		Accent     = Color3.fromRGB(244, 63, 94),
		AccentSoft = Color3.fromRGB(251, 113, 133),
		Text       = Color3.fromRGB(244, 240, 242),
		SubText    = Color3.fromRGB(168, 154, 160),
		Border     = Color3.fromRGB(60, 44, 50),
	},
	Midnight = {
		Background = Color3.fromRGB(13, 16, 24),
		Surface    = Color3.fromRGB(20, 24, 35),
		Elevated   = Color3.fromRGB(27, 33, 48),
		Accent     = Color3.fromRGB(56, 189, 248),
		AccentSoft = Color3.fromRGB(125, 211, 252),
		Text       = Color3.fromRGB(238, 242, 248),
		SubText    = Color3.fromRGB(148, 163, 184),
		Border     = Color3.fromRGB(45, 55, 76),
	},
	Emerald = {
		Background = Color3.fromRGB(13, 19, 17),
		Surface    = Color3.fromRGB(19, 28, 24),
		Elevated   = Color3.fromRGB(26, 38, 33),
		Accent     = Color3.fromRGB(52, 211, 153),
		AccentSoft = Color3.fromRGB(110, 231, 183),
		Text       = Color3.fromRGB(238, 245, 242),
		SubText    = Color3.fromRGB(150, 170, 162),
		Border     = Color3.fromRGB(42, 62, 54),
	},
	Rose = {
		Background = Color3.fromRGB(19, 15, 19),
		Surface    = Color3.fromRGB(27, 21, 27),
		Elevated   = Color3.fromRGB(36, 28, 36),
		Accent     = Color3.fromRGB(236, 72, 153),
		AccentSoft = Color3.fromRGB(244, 114, 182),
		Text       = Color3.fromRGB(245, 240, 245),
		SubText    = Color3.fromRGB(172, 156, 172),
		Border     = Color3.fromRGB(62, 46, 62),
	},
}
ClientCtx.THEMES = THEMES

local function applyTheme(themeName)
	local t = THEMES[themeName] or THEMES.Fluffy
	S.ui.theme = THEMES[themeName] and themeName or "Fluffy"
	if Library and type(Library.SetTheme) == "function" then
		pcall(function() Library:SetTheme(t) end)
	elseif Library and type(Library.Theme) == "table" then
		for k, v in pairs(t) do Library.Theme[k] = v end
	end
end
ClientCtx.applyTheme = applyTheme

local function notify(title, text, dur)
	if not isAliveEpoch() then return end
	pcall(function()
		Library:Notify({
			Title = tostring(title or "Fluffy"),
			Description = tostring(text or ""),
			Duration = tonumber(dur) or 3,
		})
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

function LS.playDodgeAnim(char, dir, duration)
	if not char or not char.Parent then return end
	local hrp = char:FindFirstChild("HumanoidRootPart") or char.PrimaryPart
	local mods = LS.ccMod("Modules")
	local fb = LS.ccMod("Feedback")
	local dur = tonumber(duration) or 0.35
	if mods and type(mods.DodgeFX) == "table" and type(mods.DodgeFX.play) == "function" then
		pcall(mods.DodgeFX.play, char, dir, dur)
	end
	if fb and type(fb.sound) == "function" and hrp then
		pcall(fb.sound, "Dodge", hrp.Position)
	end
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

local _pingEma, _pingJitter, _pingLastSampleAt = 0.06, 0.0, 0
local function getPingSec()
	local raw = 0
	local ok, np = pcall(function() return LocalPlayer:GetNetworkPing() end)
	if ok and type(np) == "number" and np > 0 and np < 2 then
		raw = math.max(raw, np)
	end
	local ok2, statPing = pcall(function()
		return Stats.Network.ServerStatsItem["Data Ping"]:GetValue() / 1000
	end)
	if ok2 and type(statPing) == "number" and statPing > 0 and statPing < 2 then
		raw = math.max(raw, statPing)
	end
	if raw <= 0 then return _pingEma end
	local now = os.clock()
	if _pingLastSampleAt == 0 or (now - _pingLastSampleAt) > 5.0 then
		_pingEma = raw
		_pingJitter = 0
	else
		local diff = math.abs(raw - _pingEma)
		_pingJitter = _pingJitter * 0.80 + math.min(diff, 0.12) * 0.20
		-- Smooth EMA: reacts to genuine ping shifts without over-biasing parries early on transient spikes
		local alpha = (raw > _pingEma) and 0.30 or 0.18
		_pingEma = _pingEma + (raw - _pingEma) * alpha
	end
	_pingLastSampleAt = now
	return _pingEma
end

local function getPingJitterSec()
	return math.clamp(_pingJitter or 0, 0, 0.06)
end

local function getMobCF(handleOrModel)
	if not handleOrModel then return nil end
	local ms = LS.ps("MobState")
	if ms and type(ms.cframeOf) == "function" then
		local ok, cf = pcall(ms.cframeOf, handleOrModel)
		if ok and typeof(cf) == "CFrame" then return cf end
	end
	if handleOrModel:IsA("CFrameValue") then
		return handleOrModel.Value
	end
	if handleOrModel:IsA("Model") then
		local hrp = handleOrModel:FindFirstChild("HumanoidRootPart") or handleOrModel.PrimaryPart
		return hrp and hrp.CFrame or handleOrModel:GetPivot()
	end
	if handleOrModel:IsA("BasePart") then
		return handleOrModel.CFrame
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

-- Exact MobData aggro profile (verified against ReplicatedStorage.Shared.MobData on PlaceVersion 3682)
local function getMobAggroInfo(mob)
	local mId = getMobId(mob)
	local md = LS.shared("MobData")
	local mobsTbl = (type(md) == "table" and (md.Mobs or md)) or nil
	local info = (mobsTbl and mId and type(mobsTbl[mId]) == "table") and mobsTbl[mId] or nil
	local aggressive = (info and info.aggressive == true) or false
	local aggroRange = (info and tonumber(info.aggroRange)) or (aggressive and 20 or 0)
	local maxHp = (info and tonumber(info.maxHealth)) or tonumber(mob and mob:GetAttribute("MaxHealth")) or tonumber(mob and mob:GetAttribute("MaxHP")) or 0
	local isHeavy = isBossModel(mob) or (info and (info.boss == true or type(info.boss) == "table" or info.miniboss == true)) or (maxHp >= 600)
	if isHeavy and aggroRange < 26 then
		aggroRange = 28
		aggressive = true
	end
	return {
		aggressive = aggressive,
		aggroRange = aggroRange,
		leashRange = (info and tonumber(info.leashRange)) or 100,
		runSpeed   = (info and tonumber(info.runSpeed)) or 14,
		isHeavy    = isHeavy,
		maxHp      = maxHp,
	}
end

-- Point-to-segment horizontal distance (XZ plane) for checking if an approach line cuts through another mob's aggro circle
local function pointToSegmentDistXZ(px, pz, ax, az, bx, bz)
	local abx, abz = bx - ax, bz - az
	local lenSq = abx * abx + abz * abz
	if lenSq < 1e-4 then
		return math.sqrt((px - ax) * (px - ax) + (pz - az) * (pz - az))
	end
	local t = math.clamp(((px - ax) * abx + (pz - az) * abz) / lenSq, 0, 1)
	local cx, cz = ax + abx * t, az + abz * t
	return math.sqrt((px - cx) * (px - cx) + (pz - cz) * (pz - cz))
end

-- Score how isolated a candidate mob is for clean 1v1 combat:
-- Penalizes neighboring aggressive mobs within their real MobData aggroRange + fight margin,
-- heavily penalizes nearby bosses/minibosses, penalizes approach lines cutting through a pack,
-- and computes the safest outward repulsion vector (awayDir) to keep target between us and neighbors.
local function evaluateMobIsolation(mob, allMobs, myPos)
	local res = {
		crowdCount      = 0,
		heavyNear       = 0,
		pathPackCount   = 0,
		penalty         = 0,
		awayDir         = nil,
		minNeighborDist = math.huge,
		packCentroid    = nil,
	}
	local mcf = getMobCF(mob)
	if not mcf then return res end
	local mPos = mcf.Position
	local list = allMobs or getAllMobs(nil)
	local myUid = LocalPlayer and LocalPlayer.UserId or 0

	local repX, repZ = 0, 0
	local sumX, sumZ, sumW = 0, 0, 0

	for _, o in ipairs(list) do
		if o ~= mob and isMobAlive(o) then
			local ocf = getMobCF(o)
			if ocf then
				local oPos = ocf.Position
				local dx = mPos.X - oPos.X
				local dz = mPos.Z - oPos.Z
				local dMob = math.sqrt(dx * dx + dz * dz)
				local oInfo = getMobAggroInfo(o)
				local engagedWithUs = (o:GetAttribute("LastHitBy") == myUid)
				if oInfo.aggressive or oInfo.isHeavy or engagedWithUs then
					local effAggro = math.max(oInfo.aggroRange, oInfo.isHeavy and 28 or 16)
					local pullRad = effAggro + (oInfo.isHeavy and 10.0 or 6.5)
					if dMob < res.minNeighborDist then
						res.minNeighborDist = dMob
					end
					if dMob <= pullRad then
						res.crowdCount = res.crowdCount + 1
						local prox = 1.0 - math.clamp(dMob / math.max(pullRad, 1), 0, 1)
						if oInfo.isHeavy then
							res.heavyNear = res.heavyNear + 1
							res.penalty = res.penalty + 165 + prox * 85
						else
							res.penalty = res.penalty + 48 + prox * 42
						end
					end
					-- Repulsion field extends slightly beyond pullRad so safe-side positioning stays comfortably outside aggro circles
					if dMob <= (effAggro + 14.0) then
						local w = (oInfo.isHeavy and 2.8 or 1.0) / math.max(dMob, 4.0)
						if dMob > 0.2 then
							repX = repX + (dx / dMob) * w
							repZ = repZ + (dz / dMob) * w
						end
						sumX = sumX + oPos.X * w
						sumZ = sumZ + oPos.Z * w
						sumW = sumW + w
					end
					-- Penalize targets whose straight approach from player crosses another aggressive mob's aggro circle
					if myPos and dMob > 6 then
						local dMy = math.sqrt((oPos.X - myPos.X) ^ 2 + (oPos.Z - myPos.Z) ^ 2)
						if dMy > effAggro + 2 then
							local segD = pointToSegmentDistXZ(oPos.X, oPos.Z, myPos.X, myPos.Z, mPos.X, mPos.Z)
							if segD <= (effAggro + 2.5) then
								res.pathPackCount = res.pathPackCount + 1
								res.penalty = res.penalty + (oInfo.isHeavy and 90 or 34)
							end
						end
					end
				end
			end
		end
	end

	local repLen = math.sqrt(repX * repX + repZ * repZ)
	if repLen > 1e-4 then
		res.awayDir = Vector3.new(repX / repLen, 0, repZ / repLen)
	end
	if sumW > 0 then
		res.packCentroid = Vector3.new(sumX / sumW, mPos.Y, sumZ / sumW)
	end
	return res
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

local function getSpawnZoneForMob(mobIdOrSet)
	local sz = Workspace:FindFirstChild("SpawnZones")
	if not sz then return nil, nil end
	local hrp = getHRP()
	local origin = hrp and hrp.Position or Vector3.zero
	local bestCF, bestName, bestD = nil, nil, math.huge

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

	for _, p in ipairs(sz:GetChildren()) do
		if p:IsA("BasePart") then
			local zMob = p:GetAttribute("Mob")
			if mobIdOrSet == nil or matches(zMob) then
				local d = (p.Position - origin).Magnitude
				if d < bestD then
					bestD = d
					bestCF = p.CFrame
					bestName = p.Name
				end
			end
		end
	end
	return bestCF, bestName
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

local function getLegalMaxSpeed()
	local sp = game:GetService("StarterPlayer")
	local baseWS = tonumber(sp and sp.CharacterWalkSpeed) or 16
	local ms = LS.shared("MoveSpeed")
	local ss = LS.shared("StatSkills")
	local gearSpd = tonumber(LocalPlayer:GetAttribute("GearSpeed")) or 0
	local memSpd = tonumber(LocalPlayer:GetAttribute("MemTravelSpeed")) or 0
	local race = LocalPlayer:GetAttribute("Race")
	local inCombat = (Workspace:GetServerTimeNow() < (tonumber(LocalPlayer:GetAttribute("EnemyCombatUntil")) or 0))
		or (Workspace:GetServerTimeNow() < (tonumber(LocalPlayer:GetAttribute("PlayerCombatUntil")) or 0))
		or (LocalPlayer:GetAttribute("AntiCrystalSince") ~= nil)
	local bonus = gearSpd + (inCombat and 0 or memSpd)
	local hasWind = false
	if ss and type(ss.has) == "function" then
		local okW, resW = pcall(ss.has, LocalPlayer, "Windrunner")
		hasWind = okW and resW == true
	end
	if type(ms) == "table" and type(ms.walk) == "function" and type(ms.top) == "function" then
		local okWalk, walkSpd = pcall(ms.walk, baseWS, bonus)
		local okTop, topSpd = pcall(ms.top, baseWS, bonus, race, hasWind)
		local w = (okWalk and type(walkSpd) == "number" and walkSpd > 0) and walkSpd or baseWS
		local t = (okTop and type(topSpd) == "number" and topSpd > 0) and topSpd or (w * 1.6)
		local isSprint = (LocalPlayer:GetAttribute("Sprinting") == true)
		return w, t, isSprint and t or w
	end
	local isSprint = (LocalPlayer:GetAttribute("Sprinting") == true)
	return baseWS, baseWS * 1.6, isSprint and (baseWS * 1.6) or baseWS
end

local _origCollide = setmetatable({}, { __mode = "k" })

local function restoreCharCollision(ch)
	ch = ch or getChar()
	if not ch then return end
	local hum = getHum(ch)
	local isR6 = hum and hum.RigType == Enum.HumanoidRigType.R6
	for _, p in ipairs(ch:GetDescendants()) do
		if p:IsA("BasePart") then
			local orig = _origCollide[p]
			if orig ~= nil then
				p.CanCollide = orig
				_origCollide[p] = nil
			elseif p.Name == "Torso" or p.Name == "UpperTorso" or p.Name == "LowerTorso" or p.Name == "Head" then
				p.CanCollide = true
			elseif p.Name == "HumanoidRootPart" and isR6 then
				p.CanCollide = false
			end
		end
	end
end

local function recordAndDisableCollision(ch)
	if not ch then return end
	for _, p in ipairs(ch:GetDescendants()) do
		if p:IsA("BasePart") and p.CanCollide then
			if _origCollide[p] == nil then
				_origCollide[p] = true
			end
			p.CanCollide = false
		end
	end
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
	-- Check torso/head volume slightly above feet so normal ground floor does not count as overlap
	local checkCF = CFrame.new(hrp.Position + Vector3.new(0, 0.35, 0))
	local ok, parts = pcall(Workspace.GetPartBoundsInBox, Workspace, checkCF, Vector3.new(2.0, 2.8, 2.0), op)
	if not ok or type(parts) ~= "table" then return false end
	for _, p in ipairs(parts) do
		if p:IsA("BasePart") and p.CanCollide and not isFoliageOrDecor(p) then
			return true
		end
	end
	return false
end

local function setNoclipOwner(owner, on)
	if on and S.travel.safeMove and (S.travel.noclipTravel == false) and (owner == "Glide" or owner == "Combat") then
		_noclipOwners[owner] = nil
		return
	end
	_noclipOwners[owner] = on and true or nil
	local ch = getChar()
	if not ch then return end
	if on then
		recordAndDisableCollision(ch)
	elseif (not S.player.noclip) and next(_noclipOwners) == nil then
		-- Defer collision restore to Stepped loop if torso is still overlapping a solid part (prevents sky-fling!)
		if not isCharOverlappingSolid(ch) then
			restoreCharCollision(ch)
		end
	end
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

local function buildWorldRaycastParams()
	local ignore = {}
	local ch = getChar()
	if ch then ignore[#ignore + 1] = ch end
	for _, fname in ipairs({ "ClientMobs", "ClientFX", "Hitboxes", "ClientVillagers", "ClientFamiliars", "ClientHeldItems", "GroundItems", "RareDrops", "DeathBags", "TraitFX", "WorldPolishFX", "FluffyEspMarkers" }) do
		local f = Workspace:FindFirstChild(fname)
		if f then ignore[#ignore + 1] = f end
	end
	local rp = RaycastParams.new()
	rp.FilterType = Enum.RaycastFilterType.Exclude
	rp.FilterDescendantsInstances = ignore
	rp.IgnoreWater = true
	return rp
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

local function hasWallAhead(pos, flatDir, probeDist, physicalMode)
	if not pos or not flatDir or flatDir.Magnitude < 0.05 then return false end
	local rp = buildWorldRaycastParams()
	local unit = Vector3.new(flatDir.X, 0, flatDir.Z)
	if unit.Magnitude < 0.05 then return false end
	unit = unit.Unit
	local right = Vector3.new(-unit.Z, 0, unit.X)
	local dist = probeDist or 7.5
	local dir = unit * dist
	local checkAllSolid = (physicalMode == nil) and (S.travel.safeMove ~= false) or (physicalMode == true)
	-- Ankle (-1.5), waist (-0.2), chest (+0.8), head (+1.5), and wide shoulder whiskers (±1.45)
	-- so corner lookahead and direct-clear never clip doorframes, porch pillars, or tree trunks.
	local offsets = {
		Vector3.new(0, -1.5, 0),
		Vector3.new(0, -0.2, 0),
		Vector3.new(0, 0.8, 0),
		Vector3.new(0, 1.5, 0),
		right * 1.45 + Vector3.new(0, -0.8, 0),
		-right * 1.45 + Vector3.new(0, -0.8, 0),
		right * 1.35 + Vector3.new(0, 0.5, 0),
		-right * 1.35 + Vector3.new(0, 0.5, 0),
	}
	for _, off in ipairs(offsets) do
		local hit = Workspace:Raycast(pos + off, dir, rp)
		if hit and hit.Instance and hit.Material ~= Enum.Material.Water then
			local inst = hit.Instance
			local isSolid = inst:IsA("Terrain") or (inst:IsA("BasePart") and inst.CanCollide)
			if isSolid and (checkAllSolid or not isFoliageOrDecor(inst)) and math.abs(hit.Normal.Y) < 0.48 then
				return true, hit
			end
		end
	end
	return false
end

-- Distinguishes thick solid buildings / town walls / terrain cliffs from thin snag obstacles
-- (trees, fences, counters, pillars, small rocks) so noclip travel glides through clutter
-- without ever walking inside solid filled building blocks like TailorShop.Stone.
local function isThickSolidPart(inst)
	if not inst then return false end
	if inst:IsA("Terrain") then return true end
	if inst:IsA("BasePart") and inst.CanCollide then
		local sz = inst.Size
		if math.min(sz.X, sz.Z) >= 7.0 and sz.Y >= 7.5 then
			return true
		end
	end
	return false
end

local function hasThickObstacleAhead(pos, flatDir, probeDist)
	if not pos or not flatDir or flatDir.Magnitude < 0.05 then return false end
	local unit = Vector3.new(flatDir.X, 0, flatDir.Z)
	if unit.Magnitude < 0.05 then return false end
	unit = unit.Unit
	local right = Vector3.new(-unit.Z, 0, unit.X)
	local dist = probeDist or 8.0
	local dir = unit * dist
	local rp = buildWorldRaycastParams()
	local offsets = {
		Vector3.new(0, -0.3, 0),
		Vector3.new(0, 1.0, 0),
		right * 1.2 + Vector3.new(0, 0.3, 0),
		-right * 1.2 + Vector3.new(0, 0.3, 0),
	}
	for _, off in ipairs(offsets) do
		local hit = Workspace:Raycast(pos + off, dir, rp)
		if hit and hit.Instance and hit.Material ~= Enum.Material.Water then
			if math.abs(hit.Normal.Y) < 0.48 and isThickSolidPart(hit.Instance) then
				return true, hit
			end
		end
	end
	return false
end

local function isPosInsideSolidBox(pos)
	if not pos then return false end
	local op = OverlapParams.new()
	op.FilterType = Enum.RaycastFilterType.Exclude
	local ex = {}
	local ch = getChar()
	if ch then table.insert(ex, ch) end
	op.FilterDescendantsInstances = ex
	local ok, parts = pcall(Workspace.GetPartBoundsInBox, Workspace, CFrame.new(pos), Vector3.new(2.2, 3.8, 2.2), op)
	if not ok or type(parts) ~= "table" then return false end
	for _, p in ipairs(parts) do
		if isThickSolidPart(p) then
			return true
		end
	end
	return false
end

local function isLowJumpableAhead(pos, flatDir, probeDist)
	if not pos or not flatDir or flatDir.Magnitude < 0.05 then return false end
	local unit = Vector3.new(flatDir.X, 0, flatDir.Z)
	if unit.Magnitude < 0.05 then return false end
	unit = unit.Unit
	local rp = buildWorldRaycastParams()
	local dir = unit * (probeDist or 4.5)
	local lowHit = Workspace:Raycast(pos + Vector3.new(0, -1.5, 0), dir, rp)
	if not lowHit or not lowHit.Instance or lowHit.Material == Enum.Material.Water then return false end
	local lowSolid = lowHit.Instance:IsA("Terrain") or (lowHit.Instance:IsA("BasePart") and lowHit.Instance.CanCollide)
	if not lowSolid or math.abs(lowHit.Normal.Y) >= 0.48 then return false end
	-- Only jumpable if upper body (chest & head) is completely unobstructed
	for _, yOff in ipairs({ 0.7, 1.8 }) do
		local hi = Workspace:Raycast(pos + Vector3.new(0, yOff, 0), dir, rp)
		if hi and hi.Instance and hi.Material ~= Enum.Material.Water then
			local hiSolid = hi.Instance:IsA("Terrain") or (hi.Instance:IsA("BasePart") and hi.Instance.CanCollide)
			if hiSolid and math.abs(hi.Normal.Y) < 0.55 then
				return false
			end
		end
	end
	return true
end

local function hasWallBetween(posA, posB)
	if not posA or not posB then return false end
	local flat = Vector3.new(posB.X - posA.X, 0, posB.Z - posA.Z)
	local d = flat.Magnitude
	if d < 0.35 then return false end
	local rp = buildWorldRaycastParams()
	local baseY = math.max(posA.Y, posB.Y)
	for _, yOff in ipairs({ 1.2, 2.6 }) do
		local a = Vector3.new(posA.X, baseY + yOff, posA.Z)
		local b = Vector3.new(posB.X, baseY + yOff, posB.Z)
		local seg = b - a
		local hit = Workspace:Raycast(a, seg, rp)
		if hit and hit.Instance and hit.Material ~= Enum.Material.Water then
			local inst = hit.Instance
			local isSolid = inst:IsA("Terrain") or (inst:IsA("BasePart") and inst.CanCollide)
			if isSolid and math.abs(hit.Normal.Y) < 0.55 then
				return true, hit
			end
		end
	end
	return false
end

local function findGroundY(x, z, startY, allowHighRoof, allowWater)
	local refY = tonumber(startY)
	-- Normal mode starts just above head (+5.8) so roofs/overhangs/arches overhead never mask the floor below.
	-- Distant chunk-horizon probing sets allowHighRoof=true to find hilltops/valleys 250 studs away.
	local originY = allowHighRoof and ((refY or 50) + 120) or (refY and (refY + 5.8) or 62)
	local maxStepUpY = (not allowHighRoof and refY) and (refY + 5.2) or math.huge
	local rp = buildWorldRaycastParams()
	rp.IgnoreWater = (allowWater ~= true)
	local excluded = rp.FilterDescendantsInstances
	local probeOrigin = Vector3.new(x, originY, z)
	local remaining = allowHighRoof and 420 or 260

	for _ = 1, 8 do
		local hit = Workspace:Raycast(probeOrigin, Vector3.new(0, -remaining, 0), rp)
		if not hit then break end
		local inst = hit.Instance
		local isWater = (hit.Material == Enum.Material.Water)
		local isOverheadRoof = hit.Position.Y > maxStepUpY
		local isValidFloor = (not isOverheadRoof)
			and (allowWater == true or not isWater)
			and ((inst:IsA("Terrain") and hit.Normal.Y >= 0.35) or (inst:IsA("BasePart") and inst.CanCollide and not isFoliageOrDecor(inst) and hit.Normal.Y >= 0.35))
		if isValidFloor then
			return hit.Position.Y
		end
		-- Skip leaves, tree trunks, non-collidable decor, water, overhead roofs, or steep vertical walls
		local drop = (probeOrigin.Y - hit.Position.Y) + 0.25
		remaining = remaining - drop
		if remaining <= 1 then break end
		probeOrigin = Vector3.new(x, hit.Position.Y - 0.25, z)
		table.insert(excluded, inst)
		rp.FilterDescendantsInstances = excluded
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
		if type(deadlineArg) == "number" and deadlineArg < Workspace:GetServerTimeNow() then return end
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
				local curCap = ms.speedCap or tonumber(S.travel.glideSpeed) or 25
				local nextCap = math.max(20, math.floor(curCap * 0.80))
				ms.speedCap = nextCap
				ms.effectiveSpeed = nextCap
			end
			if type(ClientCtx.setTravelSpeedBypass) == "function" then
				ClientCtx.setTravelSpeedBypass(nil)
			end
			table.insert(_recentCorrections, now)
			while #_recentCorrections > 0 and (now - _recentCorrections[1]) > 8 do
				table.remove(_recentCorrections, 1)
			end
			_moveToken = _moveToken + 1
			local hum = getHum()
			if hum then
				pcall(hum.MoveTo, hum, cfArg.Position)
			end
			if #_recentCorrections >= 3 then
				_movePausedUntil = now + 2.5
				ms.quarantineState = "COOLDOWN"
				setPhysicsHold("Glide", false)
				setNoclipOwner("Glide", false)
				setNoclipOwner("Combat", false)
			else
				_movePausedUntil = now + 0.65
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

-- Position directly via HumanoidRootPart.CFrame (NEVER ch:PivotTo — Link Start R6 PrimaryPart is Head +1.25y)
local function setRootCFrame(ch, cf)
	ch = ch or getChar()
	local hrp = getHRP(ch)
	if not hrp or typeof(cf) ~= "CFrame" then return false end
	hrp.CFrame = cf
	return true
end

-- Yaw-only facing helper (NEVER alters HRP Position or fights knockback/ragdoll physics)
local function setFlatFacing(ch, targetPos)
	ch = ch or getChar()
	local hrp = getHRP(ch)
	local hum = getHum(ch)
	if not hrp or typeof(targetPos) ~= "Vector3" then return false end
	if ch:GetAttribute("Ragdolled") == true then return false end
	if hum then
		local st = hum:GetState()
		if st == Enum.HumanoidStateType.Ragdoll
			or st == Enum.HumanoidStateType.FallingDown
			or st == Enum.HumanoidStateType.Physics
			or st == Enum.HumanoidStateType.Freefall then
			return false
		end
	end
	if hrp.AssemblyLinearVelocity.Magnitude > 26 then return false end
	local flat = Vector3.new(targetPos.X - hrp.Position.X, 0, targetPos.Z - hrp.Position.Z)
	if flat.Magnitude < 0.08 then return false end
	hrp.CFrame = CFrame.lookAt(hrp.Position, hrp.Position + flat.Unit)
	return true
end

local _lastSprintToggleAt = 0
local function setTravelSprint(on)
	local ch = getChar()
	if not ch then return end
	local want = (on == true)
	local isSprinting = (LocalPlayer:GetAttribute("Sprinting") == true)
	if isSprinting == want then return end
	local now = os.clock()
	if (now - _lastSprintToggleAt) < 0.18 then return end
	_lastSprintToggleAt = now

	-- Trigger CombatClient.state.toggleSprint directly via SprintButton.Activated connection
	-- so CombatClient's local flag_10 flips (required by CombatClient.updateRun to play SheathedSprint/SwordSprint).
	local pgui = LocalPlayer:FindFirstChild("PlayerGui")
	local hud = pgui and pgui:FindFirstChild("HUD")
	local tb = hud and hud:FindFirstChild("TouchButtons")
	local btn = tb and tb:FindFirstChild("SprintButton")
	if btn then
		if type(getconnections) == "function" then
			local ok, list = pcall(getconnections, btn.Activated)
			if ok and type(list) == "table" and #list > 0 then
				for _, conn in ipairs(list) do
					if type(conn.Function) == "function" then
						pcall(conn.Function)
					else
						pcall(function() conn:Fire() end)
					end
					if (LocalPlayer:GetAttribute("Sprinting") == true) == want then
						return
					end
				end
				for _, conn in ipairs(list) do
					pcall(function() conn:Fire() end)
					if (LocalPlayer:GetAttribute("Sprinting") == true) == want then
						return
					end
				end
			end
		end
		if type(firesignal) == "function" then
			pcall(firesignal, btn.Activated)
			if (LocalPlayer:GetAttribute("Sprinting") == true) == want then
				return
			end
		end
	end

	-- Last-resort fallback only if SprintButton connection is unavailable
	if not btn then
		local rem = LS.getRemotes()
		local cr = rem and rem.CombatRequest
		if cr then
			pcall(cr.FireServer, cr, "Sprint", want)
		end
	end
end

local function cancelMove()
	_moveToken = _moveToken + 1
	_moveActive = false
	ClientCtx.MovementStatus.active = false
	if type(ClientCtx.setTravelSpeedBypass) == "function" then
		ClientCtx.setTravelSpeedBypass(nil)
	end
	setPhysicsHold("Glide", false)
	setNoclipOwner("Glide", false)
	setTravelSprint(false)
	local hum = getHum()
	local hrp = getHRP()
	if hum and hrp then
		pcall(hum.MoveTo, hum, hrp.Position)
	end
end

local function isMoveActive()
	return _moveActive
end

-- 360-degree open-space scanner used both to unstick a wedged NavMesh start point (porch/corner/fence)
-- and to back out cleanly into open ground during stuck recovery.
local function findOpenEscapePoint(curPos, preferDir, stepDist, standH)
	if not curPos then return nil end
	local rp = buildWorldRaycastParams()
	local probeD = math.max((stepDist or 7.0) + 5.0, 12.0)
	local wantStep = stepDist or 7.0
	local prefUnit = (preferDir and Vector3.new(preferDir.X, 0, preferDir.Z).Magnitude > 0.05)
		and Vector3.new(preferDir.X, 0, preferDir.Z).Unit or nil
	local bestPt, bestScore = nil, -1e9
	for i = 0, 11 do
		local ang = (i * math.pi * 2) / 12
		local cDir = Vector3.new(math.cos(ang), 0, math.sin(ang))
		local freeD = probeD
		for _, yOff in ipairs({ -1.2, 0.2, 1.3 }) do
			local hit = Workspace:Raycast(curPos + Vector3.new(0, yOff, 0), cDir * probeD, rp)
			if hit and hit.Instance and hit.Material ~= Enum.Material.Water then
				local inst = hit.Instance
				local solid = inst:IsA("Terrain") or (inst:IsA("BasePart") and inst.CanCollide)
				if solid and math.abs(hit.Normal.Y) < 0.48 then
					local hd = (hit.Position - (curPos + Vector3.new(0, yOff, 0))).Magnitude
					if hd < freeD then freeD = hd end
				end
			end
		end
		if freeD >= 4.0 then
			local actualStep = math.min(wantStep, math.max(3.2, freeD - 2.0))
			local px = curPos.X + cDir.X * actualStep
			local pz = curPos.Z + cDir.Z * actualStep
			local pgy = findGroundY(px, pz, curPos.Y, false, false)
			if pgy ~= nil then
				local stepY = math.abs((pgy + (standH or 2.75)) - curPos.Y)
				if stepY <= 3.8 then
					local midGy = findGroundY(curPos.X + cDir.X * (actualStep * 0.5), curPos.Z + cDir.Z * (actualStep * 0.5), curPos.Y, false, false)
					if midGy ~= nil and math.abs((midGy + (standH or 2.75)) - curPos.Y) <= 3.8 then
						local align = prefUnit and (cDir:Dot(prefUnit) * 3.5) or 0
						local sc = freeD + align - (stepY * 0.6)
						if sc > bestScore then
							bestScore = sc
							bestPt = Vector3.new(px, pgy + (standH or 2.75), pz)
						end
					end
				end
			end
		end
	end
	if not bestPt then
		-- Outside-in ring escape: if embedded inside a solid building block (e.g. TailorShop.Stone),
		-- outward rays hit walls at 0.2 studs. Sample rings outside the building for empty street ground.
		local op = OverlapParams.new()
		op.FilterType = Enum.RaycastFilterType.Exclude
		local ex = {}
		local ch = getChar()
		if ch then table.insert(ex, ch) end
		op.FilterDescendantsInstances = ex
		for _, ringR in ipairs({ 10, 16, 23, 30 }) do
			for i = 0, 11 do
				local ang = (i * math.pi * 2) / 12
				local cDir = Vector3.new(math.cos(ang), 0, math.sin(ang))
				local px = curPos.X + cDir.X * ringR
				local pz = curPos.Z + cDir.Z * ringR
				local pgy = findGroundY(px, pz, curPos.Y + 4.5, false, false)
				if pgy ~= nil then
					local candPos = Vector3.new(px, pgy + (standH or 2.75), pz)
					if math.abs(candPos.Y - curPos.Y) <= 5.5 then
						local okB, parts = pcall(Workspace.GetPartBoundsInBox, Workspace, CFrame.new(candPos), Vector3.new(2.4, 4.0, 2.4), op)
						local blocked = false
						if okB and type(parts) == "table" then
							for _, p in ipairs(parts) do
								if p:IsA("BasePart") and p.CanCollide then
									blocked = true
									break
								end
							end
						end
						if not blocked then
							local align = prefUnit and (cDir:Dot(prefUnit) * 4.0) or 0
							local sc = 40 - ringR + align - (math.abs(candPos.Y - curPos.Y) * 0.5)
							if sc > bestScore then
								bestScore = sc
								bestPt = candPos
							end
						end
					end
				end
			end
			if bestPt then break end
		end
	end
	return bestPt
end

-- Pure waypoint simplifier: collapses redundant collinear straight-line waypoints while strictly
-- preserving every Jump waypoint, sharp turn (>~10 deg), and maximum segment length (26 studs).
local function simplifyNavWaypoints(rawWps, rawJumps, rawOrigIdxs, fromPos)
	if not rawWps or #rawWps == 0 then return nil, nil, nil end
	local filt, fJumps, fOrig = {}, {}, {}
	for i = 1, #rawWps do
		local wp = rawWps[i]
		local isJump = rawJumps and rawJumps[i] == true
		local dFrom = Vector3.new(wp.X - fromPos.X, 0, wp.Z - fromPos.Z).Magnitude
		if dFrom >= 1.8 or isJump or i == #rawWps then
			local k = #filt + 1
			filt[k] = wp
			if isJump then fJumps[k] = true end
			fOrig[k] = rawOrigIdxs and rawOrigIdxs[i] or i
		end
	end
	if #filt <= 2 then return filt, fJumps, fOrig end

	local out = { filt[1] }
	local outJ = {}
	if fJumps[1] then outJ[1] = true end
	local outO = { fOrig[1] }

	for i = 2, #filt - 1 do
		local prev = out[#out]
		local cur = filt[i]
		local nxt = filt[i + 1]
		local keep = (fJumps[i] == true) or (fJumps[i + 1] == true)
		if not keep then
			local v1 = Vector3.new(cur.X - prev.X, 0, cur.Z - prev.Z)
			local v2 = Vector3.new(nxt.X - cur.X, 0, nxt.Z - cur.Z)
			local segTotal = Vector3.new(nxt.X - prev.X, 0, nxt.Z - prev.Z)
			local dy = math.abs(cur.Y - ((prev.Y + nxt.Y) * 0.5))
			if v1.Magnitude < 0.2 or v2.Magnitude < 0.2 or segTotal.Magnitude > 26 or dy > 1.0 then
				keep = true
			else
				local dot = v1.Unit:Dot(v2.Unit)
				if dot < 0.985 then
					keep = true
				else
					local segUnit = segTotal.Unit
					local proj = v1:Dot(segUnit)
					local perp = (v1 - segUnit * proj).Magnitude
					if perp > 0.45 then
						keep = true
					end
				end
			end
		end
		if keep then
			local k = #out + 1
			out[k] = cur
			if fJumps[i] then outJ[k] = true end
			outO[k] = fOrig[i]
		end
	end

	local lastK = #out + 1
	out[lastK] = filt[#filt]
	if fJumps[#filt] then outJ[lastK] = true end
	outO[lastK] = fOrig[#filt]
	return out, outJ, outO
end

-- Cached official VillagerData street graph router (TownOfBeginnings 189 nodes, Urbus 89 nodes)
-- Used as a macro street anchor when direct NavMesh struggles across dense town interiors.
local _townGraphCache = {}
local function getTownStreetAnchor(fromPos, goalPos)
	local fl = (type(ClientCtx.getCurrentFloor) == "function") and ClientCtx.getCurrentFloor() or 1
	local graphKey = (fl == 1 and "TownOfBeginnings") or (fl == 2 and "Urbus") or nil
	if not graphKey then return nil end
	local vp = LS.shared("VillagerPath")
	local vd = LS.shared("VillagerData")
	if type(vp) ~= "table" or type(vd) ~= "table" or type(vd[graphKey]) ~= "table" then return nil end
	local entry = _townGraphCache[graphKey]
	if entry == nil then
		local okG, g = pcall(vp.graph, vd[graphKey])
		if okG and type(g) == "table" and type(g.nodes) == "table" then
			local orig = vd[graphKey].origin
			if not orig and type(vd[graphKey].anchor) == "table" then
				local cur = Workspace
				for _, seg in ipairs(vd[graphKey].anchor) do
					cur = cur and cur:FindFirstChild(seg)
				end
				if cur and cur:IsA("PVInstance") then
					orig = cur:GetPivot().Position
				end
			end
			entry = { graph = g, origin = orig or Vector3.zero }
		else
			entry = false
		end
		_townGraphCache[graphKey] = entry
	end
	if not entry then return nil end
	local g, orig = entry.graph, entry.origin
	local okS, sKey = pcall(vp.nearest, g, vp.localOf(orig, fromPos))
	local okE, eKey = pcall(vp.nearest, g, vp.localOf(orig, goalPos))
	if not (okS and okE and sKey and eKey and sKey ~= eKey) then return nil end
	local sWorld = vp.world(orig, g.nodes[sKey])
	local eWorld = vp.world(orig, g.nodes[eKey])
	if Vector3.new(sWorld.X - fromPos.X, 0, sWorld.Z - fromPos.Z).Magnitude > 65 then return nil end
	if Vector3.new(eWorld.X - goalPos.X, 0, eWorld.Z - goalPos.Z).Magnitude > 95 then return nil end
	local okR, routeKeys = pcall(vp.route, g, sKey, eKey)
	if not okR or type(routeKeys) ~= "table" or #routeKeys < 2 then return nil end
	local accum = 0
	local chosen = nil
	local prevW = sWorld
	for i = 2, #routeKeys do
		local w = vp.world(orig, g.nodes[routeKeys[i]])
		accum = accum + Vector3.new(w.X - prevW.X, 0, w.Z - prevW.Z).Magnitude
		prevW = w
		if accum >= 95 or i == #routeKeys then
			chosen = w
			if accum >= 110 then break end
		end
	end
	if not chosen then return nil end
	local cgy = findGroundY(chosen.X, chosen.Z, chosen.Y + 6, false, false)
	return cgy and Vector3.new(chosen.X, cgy + 0.5, chosen.Z) or chosen
end

-- Verified Floor 1 Town of Beginnings boundary & gates (measured on PlaceVersion 3682 from
-- Workspace.Floor1Parts.Town.Wall, SafeZones.F1TownOfBeginnings @ (0,60,70), and VillagerData.TownOfBeginnings).
local F1_TOWN_CENTER_X, F1_TOWN_CENTER_Z, F1_TOWN_RADIUS_SQ = 0, 70, 248 * 248
local F1_TOWN_GATES = {
	{ mid = Vector3.new(0, 1.0, -190),    outP = Vector3.new(0, 1.0, -226),    inP = Vector3.new(0, 1.0, -168) },
	{ mid = Vector3.new(250.4, 1.0, 0),   outP = Vector3.new(278, 1.0, 0),     inP = Vector3.new(224, 1.0, 0) },
	{ mid = Vector3.new(-250.4, 1.0, 0),  outP = Vector3.new(-278, 1.0, 0),    inP = Vector3.new(-224, 1.0, 0) },
}

local function isInsideF1Town(p)
	local dx = p.X - F1_TOWN_CENTER_X
	local dz = p.Z - F1_TOWN_CENTER_Z
	return (dx * dx + dz * dz) < F1_TOWN_RADIUS_SQ
end

-- Compute smart streaming-aware NavMesh waypoints via PathfindingService:
-- * Dedicated per-tier budgets (direct streamed path, real F1 Town gates, LOS-safe indoor snap,
--   official VillagerData street anchor, and streaming-radius chunked horizon probe) so no stage starves another.
-- * Accepts Enum.PathStatus.ClosestNoPath when it makes genuine progress, penalizes Water, disables unnecessary Climb,
--   snaps wedged start points into open space, and simplifies redundant collinear points without losing corners/jumps.
-- * Returns out, isFinal, snapPt, jumps, pathObj, origIdxs
local function computeNavSegment(fromPos, goalPos, agentRad)
	if not fromPos or not goalPos then return nil, false end
	local flat = Vector3.new(goalPos.X - fromPos.X, 0, goalPos.Z - fromPos.Z)
	local dist = flat.Magnitude
	if dist < 4 then return nil, true end

	local startGy = findGroundY(fromPos.X, fromPos.Z, fromPos.Y, false, false)
	local startPt = startGy and Vector3.new(fromPos.X, startGy + 0.5, fromPos.Z) or fromPos
	local dyGoal = math.abs(goalPos.Y - fromPos.Y)
	local allowClimb = (dyGoal > 12)
	local deadline = os.clock() + ((dist > 160) and 1.25 or 0.65)
	local function timeOk()
		return os.clock() < deadline
	end

	local function tryPathFrom(src, dst, rad, prependPt, acceptPartial)
		if not timeOk() then return nil, nil, nil, nil, false end
		local path = PathfindingService:CreatePath({
			AgentRadius = rad or agentRad or 2.2,
			AgentHeight = 5.0,
			AgentCanJump = true,
			AgentCanClimb = allowClimb,
			WaypointSpacing = 7,
			Costs = {
				Water = 80,
			},
		})
		local ok = pcall(function() path:ComputeAsync(src, dst) end)
		if not ok then return nil, nil, nil, nil, false end
		local isExact = (path.Status == Enum.PathStatus.Success)
		local isPartial = (acceptPartial ~= false) and (path.Status == Enum.PathStatus.ClosestNoPath)
		if not isExact and not isPartial then return nil, nil, nil, nil, false end

		local raw = path:GetWaypoints()
		if #raw < 2 then return nil, nil, nil, nil, false end

		if isPartial then
			local lastP = raw[#raw].Position
			local sD = Vector3.new(dst.X - src.X, 0, dst.Z - src.Z).Magnitude
			local eD = Vector3.new(dst.X - lastP.X, 0, dst.Z - lastP.Z).Magnitude
			local gained = sD - eD
			local nearClear = (eD <= 8.5) and (not hasWallBetween(lastP, dst))
			if (not nearClear) and (gained < 20 or eD > sD * 0.75) then
				return nil, nil, nil, nil, false
			end
		end

		local rawWps, rawJumps, rawOrig = {}, {}, {}
		if prependPt then
			rawWps[1] = prependPt
			rawOrig[1] = 1
		end
		for i = 2, #raw do
			local k = #rawWps + 1
			rawWps[k] = raw[i].Position
			if raw[i].Action == Enum.PathWaypointAction.Jump then
				rawJumps[k] = true
			end
			rawOrig[k] = i
		end
		local out, jumps, origIdxs = simplifyNavWaypoints(rawWps, rawJumps, rawOrig, fromPos)
		if out and #out > 0 then
			local reachedEnd = isExact
			if isPartial then
				local lp = out[#out]
				if Vector3.new(dst.X - lp.X, 0, dst.Z - lp.Z).Magnitude <= 8.5 and not hasWallBetween(lp, dst) then
					reachedEnd = true
				end
			end
			return out, jumps, path, origIdxs, reachedEnd
		end
		return nil, nil, nil, nil, false
	end

	-- Lazy open-space start unstick point (computed only if primary startPt fails)
	local altStartChecked, altStartPt = false, nil
	local function getAltStartPt()
		if not altStartChecked then
			altStartChecked = true
			local esc = findOpenEscapePoint(fromPos, flat, 4.5, 2.75)
			if esc then
				local egy = findGroundY(esc.X, esc.Z, esc.Y, false, false)
				altStartPt = egy and Vector3.new(esc.X, egy + 0.5, esc.Z) or esc
			end
		end
		return altStartPt
	end

	local streamLimit = Workspace.StreamingEnabled
		and math.clamp((Workspace.StreamingTargetRadius or 512) - 40, 280, 520)
		or 1000
	local endGy = findGroundY(goalPos.X, goalPos.Z, goalPos.Y + 6, true, false)
	local endPt = endGy and Vector3.new(goalPos.X, endGy + 0.5, goalPos.Z) or goalPos
	local goalStreamed = (dist <= streamLimit) and (endGy ~= nil or dist <= 220)

	local isFloor1 = (type(ClientCtx.getCurrentFloor) == "function" and ClientCtx.getCurrentFloor() == 1)
	local crossesF1Town = isFloor1 and (isInsideF1Town(fromPos) ~= isInsideF1Town(goalPos))

	-- TIER 1: Direct streamed NavMesh path (skipped immediately if goal is beyond StreamingTargetRadius!)
	if goalStreamed then
		local primaryRad = agentRad or 2.2
		local wps, jumps, pObj, oIdx, isExact = tryPathFrom(startPt, endPt, primaryRad, nil, true)
		if wps then return wps, isExact, nil, jumps, pObj, oIdx end

		if timeOk() then
			wps, jumps, pObj, oIdx, isExact = tryPathFrom(startPt, endPt, math.min(primaryRad, 1.35), nil, true)
			if wps then return wps, isExact, nil, jumps, pObj, oIdx end
		end

		if endPt ~= goalPos and timeOk() then
			wps, jumps, pObj, oIdx, isExact = tryPathFrom(startPt, goalPos, 1.6, nil, true)
			if wps then return wps, isExact, nil, jumps, pObj, oIdx end
		end

		-- If player is wedged in a porch/corner voxel, step out to open space first and retry direct path
		if timeOk() then
			local alt = getAltStartPt()
			if alt then
				wps, jumps, pObj, oIdx, isExact = tryPathFrom(alt, endPt, 1.6, alt, true)
				if wps then return wps, isExact, nil, jumps, pObj, oIdx end
			end
		end
	end

	-- TIER 2: Real Floor 1 Town Gate router (always gets dedicated budget when crossing Town Wall!)
	if crossesF1Town and timeOk() then
		local sIn = isInsideF1Town(fromPos)
		local bestGate, bestScore = nil, math.huge
		for _, g in ipairs(F1_TOWN_GATES) do
			local sc = Vector3.new(fromPos.X - g.mid.X, 0, fromPos.Z - g.mid.Z).Magnitude
				+ Vector3.new(goalPos.X - g.mid.X, 0, goalPos.Z - g.mid.Z).Magnitude
			if sc < bestScore then bestScore = sc; bestGate = g end
		end
		if bestGate then
			local gateTarget = sIn and bestGate.outP or bestGate.inP
			if Vector3.new(gateTarget.X - fromPos.X, 0, gateTarget.Z - fromPos.Z).Magnitude > 10 then
				local ggy = findGroundY(gateTarget.X, gateTarget.Z, gateTarget.Y + 8, true, false)
				local gPt = ggy and Vector3.new(gateTarget.X, ggy + 0.5, gateTarget.Z) or gateTarget
				local gwps, gjumps, gpath, goIdx = tryPathFrom(startPt, gPt, 2.2, nil, true)
				if not gwps and timeOk() then
					gwps, gjumps, gpath, goIdx = tryPathFrom(startPt, gPt, 1.4, nil, true)
				end
				if not gwps and timeOk() then
					local alt = getAltStartPt()
					if alt then
						gwps, gjumps, gpath, goIdx = tryPathFrom(alt, gPt, 1.6, alt, true)
					end
				end
				if gwps and #gwps > 0 then
					return gwps, false, nil, gjumps, gpath, goIdx
				end
			end
		end
	end

	-- TIER 3: LOS-safe goal radial snap (ONLY for streamed nearby blocked/counter NPCs; NEVER snaps across a wall!)
	if goalStreamed and dist <= 320 and timeOk() then
		local wSlim, jSlim, pSlim, oSlim, exSlim = tryPathFrom(startPt, endPt, 1.05, nil, false)
		if wSlim then return wSlim, exSlim, nil, jSlim, pSlim, oSlim end

		local toStartAng = math.atan2(fromPos.Z - goalPos.Z, fromPos.X - goalPos.X)
		local snapTried = 0
		for _, r in ipairs({ 4.0, 7.0 }) do
			for _, off in ipairs({ 0, 1.57, -1.57, 3.14, 0.78, -0.78, 2.35, -2.35 }) do
				if snapTried >= 6 or not timeOk() then break end
				local ang = toStartAng + off
				local px = goalPos.X + math.cos(ang) * r
				local pz = goalPos.Z + math.sin(ang) * r
				local pgy = findGroundY(px, pz, goalPos.Y + 4, false, false)
				if pgy ~= nil then
					local snapPt = Vector3.new(px, pgy + 0.5, pz)
					if not hasWallBetween(endPt, snapPt) then
						snapTried = snapTried + 1
						local w2, j2, p2, o2, ex2 = tryPathFrom(startPt, snapPt, 1.5, nil, false)
						if w2 then return w2, ex2, snapPt, j2, p2, o2 end
					end
				end
			end
			if snapTried >= 6 or not timeOk() then break end
		end
	end

	-- TIER 4: Official VillagerData street graph macro-anchor inside towns (TownOfBeginnings / Urbus)
	if dist > 40 and timeOk() then
		local streetAnchor = getTownStreetAnchor(fromPos, goalPos)
		if streetAnchor and Vector3.new(streetAnchor.X - fromPos.X, 0, streetAnchor.Z - fromPos.Z).Magnitude > 14 then
			local sw, sj, sp, so = tryPathFrom(startPt, streetAnchor, 2.0, nil, true)
			if not sw and timeOk() then
				local alt = getAltStartPt()
				if alt then
					sw, sj, sp, so = tryPathFrom(alt, streetAnchor, 1.6, alt, true)
				end
			end
			if sw and #sw > 0 then
				return sw, false, nil, sj, sp, so
			end
		end
	end

	-- TIER 5: Streaming-aware chunked horizon probe (guaranteed budget for cross-map > StreamingTargetRadius!)
	if dist > 45 and timeOk() then
		local baseAng = math.atan2(flat.Z, flat.X)
		local srcForChunk = startPt
		local prependChunk = nil
		local chunkTried = 0
		local c1 = math.min(math.floor(dist * 0.72), 300)
		local chunkRadii = (c1 > 220) and { c1, 200, 120 } or { math.max(c1, 140), 95 }
		for _, chunkD in ipairs(chunkRadii) do
			for _, off in ipairs({ 0, 0.35, -0.35, 0.78, -0.78, 1.25, -1.25 }) do
				if chunkTried >= 7 or not timeOk() then break end
				local ang = baseAng + off
				local cx = fromPos.X + math.cos(ang) * chunkD
				local cz = fromPos.Z + math.sin(ang) * chunkD
				local cgy = findGroundY(cx, cz, fromPos.Y + 45, true, false)
				if cgy ~= nil then
					chunkTried = chunkTried + 1
					local wps, jumps, pObj, oIdx = tryPathFrom(srcForChunk, Vector3.new(cx, cgy + 0.5, cz), 2.1, prependChunk, true)
					if wps then
						return wps, false, nil, jumps, pObj, oIdx
					end
					if chunkTried == 1 and not prependChunk then
						local alt = getAltStartPt()
						if alt then
							srcForChunk = alt
							prependChunk = alt
						end
					end
				end
			end
			if chunkTried >= 7 or not timeOk() then break end
		end
	end

	return nil, false, nil, nil, nil, nil
end

-- NavGlide v3 — Physics-First Safe Movement (Humanoid:MoveTo + NavMesh + Legal Sprint)
-- Default safeMove=true avoids CFrame-teleportation, noclip, and speed flags on MoveWatch.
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
	ms.lastMode = "INIT"
	ms.navReplans = 0

	local startPos = hrp.Position
	local standH = getStandHeight(ch)
	local startClock = os.clock()
	local finalPos = targetCF.Position
	local tgy = findGroundY(finalPos.X, finalPos.Z, finalPos.Y + 4, false)
	if tgy == nil then
		tgy = findGroundY(finalPos.X, finalPos.Z, finalPos.Y + 12, false)
	end
	if tgy ~= nil then
		finalPos = Vector3.new(finalPos.X, tgy + standH, finalPos.Z)
	end
	local finalCF = CFrame.new(finalPos) * targetCF.Rotation
	local startFlatDist = Vector3.new(finalPos.X - startPos.X, 0, finalPos.Z - startPos.Z).Magnitude
	local completed = false
	local abortedByFn = false

	-- ========================================================================
	-- SAFE PHYSICS + WALKSPEED BYPASS MODE (DEFAULT):
	-- Real Humanoid:MoveTo + NavMesh + CombatClient.updateWalkSpeed bypass
	-- Zero noclip, zero CFrame teleporting, zero velocity spoofing!
	-- ========================================================================
	if S.travel.safeMove ~= false then
		ms.quarantineState = "WALK"
		setPhysicsHold("Glide", false)
		local useNoclip = (S.travel.noclipTravel ~= false) or (S.player.noclip == true)
		if useNoclip then
			setNoclipOwner("Glide", true)
		else
			setNoclipOwner("Glide", false)
			restoreCharCollision(ch)
		end

		local targetMoveSpeed = tonumber(speedOpt) or tonumber(S.travel.glideSpeed) or 25
		if type(ms.speedCap) == "number" and ms.speedCap > 0 then
			targetMoveSpeed = math.min(targetMoveSpeed, ms.speedCap)
		end
		targetMoveSpeed = math.clamp(targetMoveSpeed, 16, 65)
		ms.effectiveSpeed = targetMoveSpeed
		if type(ClientCtx.setTravelSpeedBypass) == "function" then
			ClientCtx.setTravelSpeedBypass(targetMoveSpeed)
		end

		if startFlatDist <= 2.8 and math.abs(finalPos.Y - startPos.Y) <= 8.5 then
			pcall(hum.MoveTo, hum, hrp.Position)
			setTravelSprint(false)
			completed = true
			ms.lastMode = "DIRECT"
		else
			local navWps, navJumps, navOrigIdxs, navIdx, navIsFinal = nil, nil, nil, 1, false
			local nextChunkWps, nextChunkJumps, nextChunkOrig, nextChunkFinal, nextChunkPath, preplanBusy = nil, nil, nil, false, nil, false
			local lastNavRetryAt = 0
			local blockedConn = nil
			local replanRequested = false
			local lastBlockedReplanAt = 0

			local function bindPathBlocked(pObj)
				if blockedConn then
					pcall(function() blockedConn:Disconnect() end)
					blockedConn = nil
				end
				if pObj and pObj.Blocked then
					blockedConn = pObj.Blocked:Connect(function(blockedIdx)
						local curOrig = (navOrigIdxs and navOrigIdxs[navIdx]) or navIdx
						if blockedIdx >= curOrig and (os.clock() - lastBlockedReplanAt) >= 0.55 then
							replanRequested = true
						end
					end)
				end
			end

			local function directClear(fromP, toP, d)
				local maxDirect = useNoclip and 45 or 22
				if d > maxDirect then return false end
				local flatD = Vector3.new(toP.X - fromP.X, 0, toP.Z - fromP.Z)
				if flatD.Magnitude < 0.1 then return true end
				if useNoclip then
					if hasThickObstacleAhead(fromP, flatD.Unit, d) then return false end
				elseif hasWallAhead(fromP, flatD.Unit, d, true) then
					return false
				end
				local prevY = fromP.Y
				local steps = useNoclip and { 0.25, 0.50, 0.75, 1.0 } or { 0.35, 0.70, 1.0 }
				for _, frac in ipairs(steps) do
					local sx = fromP.X + flatD.X * frac
					local sz = fromP.Z + flatD.Z * frac
					local sgy = findGroundY(sx, sz, prevY, false, false)
					if sgy == nil or math.abs((sgy + standH) - prevY) > (useNoclip and 3.8 or 3.4) then
						return false
					end
					prevY = sgy + standH
				end
				return true
			end

			if directClear(startPos, finalPos, startFlatDist) then
				ms.lastMode = "DIRECT"
			else
				local wps, isFin, snapPt, jumps, pObj, oIdx = computeNavSegment(startPos, finalPos, 2.2)
				if wps and #wps > 0 then
					navWps, navJumps, navOrigIdxs, navIdx, navIsFinal = wps, jumps, oIdx, 1, isFin
					bindPathBlocked(pObj)
					if snapPt then
						finalPos = Vector3.new(snapPt.X, snapPt.Y + standH, snapPt.Z)
					end
					ms.lastMode = "NAVMESH"
					ms.navReplans = 1
				else
					ms.lastMode = "FALLBACK"
					lastNavRetryAt = os.clock()
				end
			end

			local function kickAsyncPreplanSafe(anchorPos, radOverride)
				if preplanBusy or nextChunkWps ~= nil then return end
				preplanBusy = true
				local myTok = tok
				task.spawn(function()
					local wps, isFin, snapPt, jumps, pObj, oIdx = computeNavSegment(anchorPos, finalPos, radOverride or 2.2)
					if isAliveEpoch() and myTok == _moveToken and wps and #wps > 0 then
						nextChunkWps = wps
						nextChunkJumps = jumps
						nextChunkOrig = oIdx
						nextChunkFinal = isFin
						nextChunkPath = pObj
						if snapPt then
							finalPos = Vector3.new(snapPt.X, snapPt.Y + standH, snapPt.Z)
						end
					end
					preplanBusy = false
				end)
			end

			local lastProgressAt = os.clock()
			local lastProgressPos = startPos
			local windowAnchorAt = os.clock()
			local windowAnchorPos = startPos
			local windowAnchorDist = startFlatDist
			local stuckSec = 0
			local lastJumpedWp = -1
			local lastJumpAt = 0
			local detourGoalUntil = 0
			local detourGoalPos = nil
			local lastMoveTarget = nil
			local lastMoveIssuedAt = 0

			while isAliveEpoch() and tok == _moveToken do
				if os.clock() < _movePausedUntil then break end
				if type(abortFn) == "function" and abortFn() then
					abortedByFn = true
					break
				end
				ch = getChar()
				hrp = getHRP(ch)
				hum = getHum(ch)
				if not ch or not hrp or not hum or hum.Health <= 0 then break end

				local now = os.clock()
				local curPos = hrp.Position
				local liveMoveSpeed = tonumber(speedOpt) or tonumber(S.travel.glideSpeed) or 25
				if type(ms.speedCap) == "number" and ms.speedCap > 0 then
					liveMoveSpeed = math.min(liveMoveSpeed, ms.speedCap)
				end
				liveMoveSpeed = math.clamp(liveMoveSpeed, 16, 65)
				ms.effectiveSpeed = liveMoveSpeed
				if type(ClientCtx.setTravelSpeedBypass) == "function" then
					ClientCtx.setTravelSpeedBypass(liveMoveSpeed)
				end

				local horizRemFinal = Vector3.new(finalPos.X - curPos.X, 0, finalPos.Z - curPos.Z).Magnitude
				local vertRemFinal = math.abs(finalPos.Y - curPos.Y)
				if horizRemFinal <= 3.1 and vertRemFinal <= 9.0 then
					pcall(hum.MoveTo, hum, curPos)
					completed = true
					break
				end

				-- Engage official Sprint whenever moving above walk speed so CombatClient.updateRun plays SheathedSprint/SwordSprint
				if horizRemFinal > 4.0 and ch:GetAttribute("Blocking") ~= true and ch:GetAttribute("Ragdolled") ~= true then
					setTravelSprint(true)
				elseif horizRemFinal <= 3.5 then
					setTravelSprint(false)
				end

				-- Dynamic Path.Blocked replan (async so character never freezes mid-stride)
				if replanRequested then
					replanRequested = false
					lastBlockedReplanAt = now
					kickAsyncPreplanSafe(curPos, 1.6)
				end

				-- Corner-aware NavMesh waypoint advancement (early straight switch avoids MoveTo deceleration stutter)
				local wpTarget = finalPos
				local wpShouldJump = false
				local straightReachR = math.clamp((liveMoveSpeed / 16) * 2.2, 3.2, 5.2)
				if navWps then
					while navIdx <= #navWps do
						local wp = navWps[navIdx]
						local flatCurToWp = Vector3.new(wp.X - curPos.X, 0, wp.Z - curPos.Z)
						local dWp = flatCurToWp.Magnitude
						local dyWp = math.abs(wp.Y - (curPos.Y - standH))
						local isLast = (navIdx == #navWps and navIsFinal)
						local isJumpWp = (navJumps and navJumps[navIdx] == true)
						local turnDot = 1.0
						if not isLast and navIdx < #navWps then
							local prevP = (navIdx > 1) and navWps[navIdx - 1] or startPos
							local vIn = Vector3.new(wp.X - prevP.X, 0, wp.Z - prevP.Z)
							local vOut = Vector3.new(navWps[navIdx + 1].X - wp.X, 0, navWps[navIdx + 1].Z - wp.Z)
							if vIn.Magnitude > 0.25 and vOut.Magnitude > 0.25 then
								turnDot = vIn.Unit:Dot(vOut.Unit)
							end
						end
						local isCorner = (turnDot < 0.85)
						local r = (isLast or isCorner or isJumpWp) and 2.15 or straightReachR
						local passed = false
						if (not isLast) and (not isCorner) and (not isJumpWp) and navIdx < #navWps and dWp <= (r * 1.65) and dyWp <= 5.5 then
							local nwp = navWps[navIdx + 1]
							local seg = Vector3.new(nwp.X - wp.X, 0, nwp.Z - wp.Z)
							if seg.Magnitude > 0.3 then
								local pastVec = Vector3.new(curPos.X - wp.X, 0, curPos.Z - wp.Z)
								if pastVec:Dot(seg.Unit) > 0.35 then
									passed = true
								end
							end
						end
						if (dWp <= r and dyWp <= 5.8) or passed then
							navIdx = navIdx + 1
							lastJumpedWp = -1
						else
							break
						end
					end

					-- Kick seamless async preplan early before finishing a non-final chunk
					if (not navIsFinal) and #navWps >= 1 then
						local lastChunkWp = navWps[#navWps]
						local remChunkD = Vector3.new(lastChunkWp.X - curPos.X, 0, lastChunkWp.Z - curPos.Z).Magnitude
						if (#navWps - navIdx) <= 8 or remChunkD <= 55 then
							kickAsyncPreplanSafe(lastChunkWp, 2.2)
						end
					end

					if navIdx <= #navWps then
						wpTarget = navWps[navIdx]
						wpShouldJump = navJumps and navJumps[navIdx] == true
						-- Gentle-curve lookahead ONLY (never cuts sharp corners, jumps, or tree trunks!)
						if (not wpShouldJump) and navIdx < #navWps and not (navJumps and navJumps[navIdx + 1]) then
							local prevP = (navIdx > 1) and navWps[navIdx - 1] or curPos
							local nextWp = navWps[navIdx + 1]
							local vIn = Vector3.new(wpTarget.X - prevP.X, 0, wpTarget.Z - prevP.Z)
							local vOut = Vector3.new(nextWp.X - wpTarget.X, 0, nextWp.Z - wpTarget.Z)
							local gentleTurn = (vIn.Magnitude > 0.25 and vOut.Magnitude > 0.25) and (vIn.Unit:Dot(vOut.Unit) >= 0.72) or false
							if gentleTurn then
								local dCur = Vector3.new(wpTarget.X - curPos.X, 0, wpTarget.Z - curPos.Z).Magnitude
								local dNextVec = Vector3.new(nextWp.X - curPos.X, 0, nextWp.Z - curPos.Z)
								if dCur <= (straightReachR * 1.2) and dNextVec.Magnitude > 0.5 and dNextVec.Magnitude <= 16 then
									local lookBlocked = useNoclip
										and hasThickObstacleAhead(curPos, dNextVec.Unit, dNextVec.Magnitude)
										or ((not useNoclip) and hasWallAhead(curPos, dNextVec.Unit, dNextVec.Magnitude, true))
									if not lookBlocked then
										local mgy = findGroundY((curPos.X + nextWp.X) * 0.5, (curPos.Z + nextWp.Z) * 0.5, curPos.Y, false, false)
										if mgy ~= nil and math.abs((mgy + standH) - curPos.Y) <= 3.2 then
											wpTarget = nextWp
										end
									end
								end
							end
						end
					elseif nextChunkWps and #nextChunkWps > 0 then
						navWps, navJumps, navOrigIdxs, navIdx, navIsFinal = nextChunkWps, nextChunkJumps, nextChunkOrig, 1, nextChunkFinal
						bindPathBlocked(nextChunkPath)
						nextChunkWps, nextChunkJumps, nextChunkOrig, nextChunkPath = nil, nil, nil, nil
						lastJumpedWp = -1
						ms.navReplans = (ms.navReplans or 0) + 1
						wpTarget = navWps[1]
						wpShouldJump = navJumps and navJumps[1] == true
					elseif horizRemFinal > 6 then
						navWps, navJumps, navOrigIdxs = nil, nil, nil
						bindPathBlocked(nil)
						lastNavRetryAt = now
						ms.lastMode = "FALLBACK"
						kickAsyncPreplanSafe(curPos, 2.0)
					else
						navWps, navJumps, navOrigIdxs = nil, nil, nil
						bindPathBlocked(nil)
					end
				elseif nextChunkWps and #nextChunkWps > 0 then
					navWps, navJumps, navOrigIdxs, navIdx, navIsFinal = nextChunkWps, nextChunkJumps, nextChunkOrig, 1, nextChunkFinal
					bindPathBlocked(nextChunkPath)
					nextChunkWps, nextChunkJumps, nextChunkOrig, nextChunkPath = nil, nil, nil, nil
					lastJumpedWp = -1
					ms.lastMode = "NAVMESH"
					ms.navReplans = (ms.navReplans or 0) + 1
					wpTarget = navWps[1]
					wpShouldJump = navJumps and navJumps[1] == true
				elseif ms.lastMode == "FALLBACK" and horizRemFinal > 12 and (now - lastNavRetryAt) >= 1.35 then
					lastNavRetryAt = now
					kickAsyncPreplanSafe(curPos, 2.0)
				end

				-- Active escape detour (clears immediately once reached, then replans from open ground)
				if now < detourGoalUntil and detourGoalPos then
					local dDetour = Vector3.new(detourGoalPos.X - curPos.X, 0, detourGoalPos.Z - curPos.Z).Magnitude
					if dDetour <= 2.2 then
						detourGoalUntil = 0
						detourGoalPos = nil
					else
						wpTarget = detourGoalPos
					end
				elseif not navWps then
					local flatDir = Vector3.new(wpTarget.X - curPos.X, 0, wpTarget.Z - curPos.Z)
					if flatDir.Magnitude > 0.2 then
						local needFallbackDetour = false
						if useNoclip then
							local probeStep = math.min(flatDir.Magnitude, 6.5)
							local ax, az = curPos.X + flatDir.Unit.X * probeStep, curPos.Z + flatDir.Unit.Z * probeStep
							local agy = findGroundY(ax, az, curPos.Y, false, false)
							needFallbackDetour = (agy == nil) or ((agy + standH - curPos.Y) > 4.2)
								or hasThickObstacleAhead(curPos, flatDir.Unit, math.min(flatDir.Magnitude, 8.5))
								or isPosInsideSolidBox(curPos)
						else
							needFallbackDetour = hasWallAhead(curPos, flatDir.Unit, math.min(flatDir.Magnitude, 7.5), true)
						end
						if needFallbackDetour then
							local esc = findOpenEscapePoint(curPos, flatDir.Unit, 9.0, standH)
							if esc then
								detourGoalPos = esc
								detourGoalUntil = now + 1.05
								wpTarget = esc
								if (now - lastNavRetryAt) >= 0.8 then
									lastNavRetryAt = now
									kickAsyncPreplanSafe(esc, 1.8)
								end
							end
						end
					end
				end

				-- Dual-window stuck + oscillation detector & intelligent 360-degree escape recovery
				local didStall = false
				if (now - lastProgressAt) >= 0.50 then
					local movedH = Vector3.new(curPos.X - lastProgressPos.X, 0, curPos.Z - lastProgressPos.Z).Magnitude
					lastProgressAt = now
					lastProgressPos = curPos
					if movedH < 1.1 then
						stuckSec = stuckSec + 0.50
						didStall = true
					else
						stuckSec = math.max(0, stuckSec - 0.25)
					end
				end
				-- Catch oscillation loops (bouncing left/right against a wall where 0.5s movedH >= 1.1)
				if (now - windowAnchorAt) >= 2.4 then
					local netDisp = Vector3.new(curPos.X - windowAnchorPos.X, 0, curPos.Z - windowAnchorPos.Z).Magnitude
					local goalGain = windowAnchorDist - horizRemFinal
					windowAnchorAt = now
					windowAnchorPos = curPos
					windowAnchorDist = horizRemFinal
					if netDisp < 4.0 and goalGain < 2.5 and horizRemFinal > 5.0 then
						stuckSec = math.max(stuckSec + 1.2, 1.2)
						didStall = true
					end
				end

				if didStall then
					local flatToWp = Vector3.new(wpTarget.X - curPos.X, 0, wpTarget.Z - curPos.Z)
					if stuckSec >= 0.50 and stuckSec < 1.0 then
						if isLowJumpableAhead(curPos, flatToWp, 5.0) then
							hum.Jump = true
							lastJumpAt = now
						else
							-- Full-height wall / porch / tree trunk: skip useless hopping, back out to open ground now
							stuckSec = 1.0
						end
					end
					if stuckSec >= 1.0 and stuckSec < 2.2 then
						local awayPref = (flatToWp.Magnitude > 0.2) and (-flatToWp.Unit) or nil
						local esc = findOpenEscapePoint(curPos, awayPref, 8.0, standH)
						if esc then
							detourGoalPos = esc
							detourGoalUntil = now + 1.15
							wpTarget = esc
							kickAsyncPreplanSafe(esc, 1.5)
						else
							hum.Jump = true
							lastJumpAt = now
						end
					elseif stuckSec >= 2.2 and stuckSec < 3.6 then
						kickAsyncPreplanSafe(curPos, 1.35)
						local awayPref = Vector3.new(curPos.X - finalPos.X, 0, curPos.Z - finalPos.Z)
						local esc = findOpenEscapePoint(curPos, awayPref, 11.0, standH)
						if esc then
							detourGoalPos = esc
							detourGoalUntil = now + 1.25
							wpTarget = esc
						end
					elseif stuckSec >= 4.0 and stuckSec < 5.5 then
						local awayPref = Vector3.new(curPos.X - finalPos.X, 0, curPos.Z - finalPos.Z)
						local esc = findOpenEscapePoint(curPos, awayPref, 13.0, standH)
						if esc then
							detourGoalPos = esc
							detourGoalUntil = now + 1.35
							wpTarget = esc
							kickAsyncPreplanSafe(esc, 1.3)
						end
					elseif stuckSec >= 6.5 then
						pcall(hum.MoveTo, hum, curPos)
						break
					end
				end

				-- Timed Jump execution: only jump when approaching the Jump waypoint (<= 5.5 studs), never 20 studs early!
				if wpShouldJump then
					local dToJumpWp = Vector3.new(wpTarget.X - curPos.X, 0, wpTarget.Z - curPos.Z).Magnitude
					if dToJumpWp <= 5.5 and (navIdx ~= lastJumpedWp or (now - lastJumpAt) >= 0.70) then
						lastJumpedWp = navIdx
						lastJumpAt = now
						hum.Jump = true
					end
				end

				-- Issue Humanoid:MoveTo smoothly (avoid redundant resets unless target moved or WalkToPoint nearing 8s expiry)
				if (not lastMoveTarget) or (wpTarget - lastMoveTarget).Magnitude > 0.55 or (now - lastMoveIssuedAt) >= 0.45 then
					lastMoveTarget = wpTarget
					lastMoveIssuedAt = now
					pcall(hum.MoveTo, hum, wpTarget)
				end

				RunService.Heartbeat:Wait()
			end
			bindPathBlocked(nil)
		end

		ms.lastElapsedSec = math.floor((os.clock() - startClock) * 100) / 100
		local endHrp = getHRP()
		local endHum = getHum()
		ms.lastEndDist = endHrp and math.floor((Vector3.new(finalPos.X - endHrp.Position.X, 0, finalPos.Z - endHrp.Position.Z).Magnitude) * 10) / 10 or -1
		if tok == _moveToken then
			_moveActive = false
			ms.active = false
			setNoclipOwner("Glide", false)
			if type(ClientCtx.setTravelSpeedBypass) == "function" then
				ClientCtx.setTravelSpeedBypass(nil)
			end
			if not abortedByFn then
				setTravelSprint(false)
				if endHum and endHrp then
					pcall(endHum.MoveTo, endHum, endHrp.Position)
				end
			end
		end
		return completed and tok == _moveToken and isAliveEpoch()
	end

	ms.quarantineState = "GLIDE"

	local baseSpeed = tonumber(speedOpt) or tonumber(S.travel.glideSpeed) or 24
	local cap = ms.speedCap
	if type(cap) == "number" and cap > 0 then
		baseSpeed = math.min(baseSpeed, cap)
	end
	if S.guard.antiDetect then
		local _, legalTop = getLegalMaxSpeed()
		local safeCap = math.max(15, legalTop * 0.94)
		baseSpeed = math.min(baseSpeed, safeCap)
	end
	baseSpeed = math.clamp(baseSpeed, 14, 90)
	ms.effectiveSpeed = baseSpeed

	if baseSpeed > 17 then
		setTravelSprint(true)
	end
	setPhysicsHold("Glide", true)
	setNoclipOwner("Glide", true)

	local lastSafePos = startPos
	local voidFrames = 0
	local lastT = startClock
	local lastRecoverAt = startClock
	local lastProgressAt = startClock
	local lastProgressPos = startPos
	local stuckTotalSec = 0
	local detourSign = 0
	local detourUntil = 0
	local traveled = 0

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
				break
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
				local targetCap = tonumber(S.travel.glideSpeed) or 42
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
			if S.guard.antiDetect then
				local _, legalTop = getLegalMaxSpeed()
				curSpeed = math.min(curSpeed, math.max(15, legalTop * 0.94))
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
				local liveTgy = findGroundY(finalPos.X, finalPos.Z, finalPos.Y, true)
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
			local stepCap = tonumber(S.travel.safeStepMax) or 1.4
			if S.guard.antiDetect then
				stepCap = math.min(stepCap, 1.4)
			end
			local step = math.min(wpDist, effSpeed * dt, stepCap)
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
			endHrp.AssemblyLinearVelocity = Vector3.zero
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
ClientCtx.getAllMobs         = getAllMobs
ClientCtx.getMobAggroInfo   = getMobAggroInfo
ClientCtx.evaluateMobIsolation = evaluateMobIsolation
ClientCtx.getSpawnZoneNames = getSpawnZoneNames
ClientCtx.getSpawnZoneCFrame= getSpawnZoneCFrame
ClientCtx.getSpawnZoneForMob= getSpawnZoneForMob
ClientCtx.setNoclipOwner    = setNoclipOwner
ClientCtx.isNoclipActive    = isNoclipActive
ClientCtx.recordAndDisableCollision = recordAndDisableCollision
ClientCtx.restoreCharCollision = restoreCharCollision
ClientCtx.isCharOverlappingSolid = isCharOverlappingSolid
ClientCtx.getLegalMaxSpeed  = getLegalMaxSpeed
ClientCtx.setPhysicsHold    = setPhysicsHold
ClientCtx.hasWallAhead      = hasWallAhead
ClientCtx.hasThickObstacleAhead = hasThickObstacleAhead
ClientCtx.hasWallBetween    = hasWallBetween
ClientCtx.findGroundY       = findGroundY
ClientCtx.findOpenEscapePoint = findOpenEscapePoint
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
-- Only external ClientCtx.cancelMove (Stop button / new travel) bumps _bossTravelSeq,
-- so internal moveToCFrame() calls during Step 1 never self-cancel Step 2!
ClientCtx.cancelMove = function()
	_bossTravelSeq = _bossTravelSeq + 1
	return _origCancelMove()
end

function ClientCtx.getFloorMobIds()
	local fl = ClientCtx.getCurrentFloor()
	local md = LS.shared("MobData") or {}
	local bd = LS.shared("BestiaryData")
	local seen = {}
	local list = {}

	local function addMob(id)
		if type(id) ~= "string" or id == "" or seen[id] then return end
		local info = md[id]
		if type(info) == "table" and info.attacks then
			seen[id] = true
			table.insert(list, { id = id, level = tonumber(info.level) or 0 })
		end
	end

	-- 1) Official BestiaryData.Floors[fl].groups + variants
	if type(bd) == "table" and type(bd.Floors) == "table" then
		local fEntry = bd.Floors[fl]
		if type(fEntry) ~= "table" then
			for _, fe in ipairs(bd.Floors) do
				if type(fe) == "table" and (fe.id == ("Floor" .. tostring(fl)) or fe.name == ("Floor " .. tostring(fl))) then
					fEntry = fe
					break
				end
			end
		end
		if type(fEntry) == "table" and type(fEntry.groups) == "table" then
			for _, g in ipairs(fEntry.groups) do
				if type(g) == "table" and type(g.mobs) == "table" then
					for _, mId in ipairs(g.mobs) do
						addMob(mId)
						-- Include known variants of this mob (e.g. TruffleMole / GiantTruffleMole for BurrowMole)
						if type(bd.Variants) == "table" and type(bd.Variants[mId]) == "table" then
							for _, vId in ipairs(bd.Variants[mId]) do addMob(vId) end
						end
					end
				end
			end
		end
	end

	-- 2) Live mobs currently spawned on this floor (catches all variants & minibosses)
	local mobsFolder = ReplicatedStorage:FindFirstChild("Mobs")
	if mobsFolder then
		for _, h in ipairs(mobsFolder:GetChildren()) do
			addMob(h:GetAttribute("MobId"))
		end
	end

	-- 3) SpawnZones on this floor
	local sz = Workspace:FindFirstChild("SpawnZones")
	if sz then
		for _, p in ipairs(sz:GetChildren()) do
			addMob(p:GetAttribute("Mob"))
		end
	end

	-- 4) Triggered minibosses (e.g. GiantTruffleMole whose .after.mobs are on this floor)
	for id, info in pairs(md) do
		if type(info) == "table" and type(info.after) == "table" and type(info.after.mobs) == "table" then
			for _, reqMob in ipairs(info.after.mobs) do
				if seen[reqMob] then
					addMob(id)
					break
				end
			end
		end
	end

	table.sort(list, function(a, b)
		if a.level ~= b.level then return a.level < b.level end
		return a.id < b.id
	end)
	local out = {}
	for _, e in ipairs(list) do out[#out + 1] = e.id end
	if #out == 0 then
		out = { "FrenzyBoar", "Wolf", "TruffleMole", "RuinKoboldTrooper", "CragLizard" }
	end
	return out
end

-- Safe multi-floor grounded travel to current Floor's Labyrinth entrance (F1 BaseCamp Aldric / F2 Labyrinth)
function ClientCtx.travelToLabyrinth()
	local hrpCheck = getHRP()
	if hrpCheck and hrpCheck.Position.X > 4000 then
		notify("Travel", "Inside Boss Room — defeat boss or Rejoin/Server Hop to exit!", 4.0)
		return
	end
	ClientCtx.cancelMove()
	local mySeq = _bossTravelSeq
	local fl = ClientCtx.getCurrentFloor()
	task.spawn(function()
		if fl == 2 then
			notify("Travel", "Gliding grounded to F2 Labyrinth gate...", 3.0)
			moveToCFrame(CFrame.new(135, 5, 2150))
			if isAliveEpoch() and _bossTravelSeq == mySeq then
				notify("Travel", "Arrived at F2 Labyrinth gate.", 3.0)
			end
			return
		end
		notify("Travel", "Gliding grounded to F1 Labyrinth (BaseCamp)...", 3.0)
		if type(ClientCtx.talkToNPC) == "function" then
			ClientCtx.talkToNPC("Aldric")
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
ClientCtx.travelToF1Labyrinth = ClientCtx.travelToLabyrinth

-- Safe 2-step multi-floor travel to BossDoor (F1 Illfang & F2 Asterius/Taurus):
-- Step 1: 100% grounded glide to Labyrinth entrance (prevents anti-fly kick).
-- Step 2: Grounded-floor Noclip (<=46 st/s) straight through Labyrinth walls to BossDoor.
function ClientCtx.travelToBossDoor()
	local hrpCheck = getHRP()
	if hrpCheck and hrpCheck.Position.X > 4000 then
		notify("Travel", "Already inside Boss Room — defeat boss or Rejoin/Server Hop to exit!", 4.0)
		return
	end
	ClientCtx.cancelMove()
	local mySeq = _bossTravelSeq
	local fl = ClientCtx.getCurrentFloor()
	task.spawn(function()
		local ch = getChar()
		local hrp = getHRP(ch)
		local hum = getHum(ch)
		if not (hrp and hum and hum.Health > 0) then return end

		local targetPos = (fl == 2) and Vector3.new(123, 16.5, 3032) or Vector3.new(0, 48.5, -2152)
		local useGroundY = (fl == 2)

		if fl == 2 then
			-- Floor 2 is flat/grounded from Urbus (Y~1) all the way to BossDoor (Y~16),
			-- so grounded-floor Noclip (findGroundY + <=46 st/s) works directly from anywhere without snagging on Labyrinth outer walls!
		else
			if hrp.Position.Y < 42 or hrp.Position.Z > -1450 then
				notify("Travel", "Step 1/2: Grounded glide -> BaseCamp (Aldric)...", 3.0)
				if type(ClientCtx.talkToNPC) == "function" then
					ClientCtx.talkToNPC("Aldric")
				end
				if not isAliveEpoch() or _bossTravelSeq ~= mySeq then return end
				task.wait(0.35)
				local rem = LS.getRemotes()
				if rem and rem.QuestRequest then
					pcall(rem.QuestRequest.FireServer, rem.QuestRequest, "Close")
				end
			end
		end

		ch = getChar()
		hrp = getHRP(ch)
		hum = getHum(ch)
		if not (isAliveEpoch() and _bossTravelSeq == mySeq and hrp and hum and hum.Health > 0) then return end

		notify("Travel", string.format("Step 2/2: F%d Labyrinth floor -> BossDoor...", fl), 3.0)
		local arrived = false
		if S.travel.safeMove ~= false then
			arrived = moveToCFrame(CFrame.new(targetPos), nil, function()
				return (not isAliveEpoch()) or (_bossTravelSeq ~= mySeq)
			end)
		else
			local _, legalTop = getLegalMaxSpeed()
			local speed = math.clamp(tonumber(S.travel.glideSpeed) or 24, 14, S.guard.antiDetect and math.max(16, legalTop * 0.94) or 46)
			setNoclipOwner("Glide", true)
			_moveActive = true
			ClientCtx.MovementStatus.active = true
			local lastT = os.clock()

			while isAliveEpoch() and _bossTravelSeq == mySeq and hrp.Parent and hum.Parent and hum.Health > 0 do
				local dt = math.clamp(os.clock() - lastT, 0.005, 0.08)
				lastT = os.clock()
				local cur = hrp.Position
				local deltaXZ = Vector3.new(targetPos.X - cur.X, 0, targetPos.Z - cur.Z)
				local distXZ = deltaXZ.Magnitude
				if distXZ <= 3.0 then
					arrived = true
					break
				end
				local stepDist = math.min(speed * dt, distXZ, 1.4)
				local nx = cur.X + deltaXZ.Unit.X * stepDist
				local nz = cur.Z + deltaXZ.Unit.Z * stepDist
				local ny = cur.Y + math.clamp(targetPos.Y - cur.Y, -1.5, 1.5)
				if useGroundY then
					local gy = findGroundY(nx, nz, cur.Y)
					if gy then ny = gy + 3.0 end
				end
				local nextPos = Vector3.new(nx, ny, nz)
				hrp.CFrame = CFrame.new(nextPos, nextPos + deltaXZ.Unit)
				hrp.AssemblyLinearVelocity = Vector3.zero
				RunService.Heartbeat:Wait()
			end

			setNoclipOwner("Glide", false)
			_moveActive = false
			ClientCtx.MovementStatus.active = false
		end
		if arrived and _bossTravelSeq == mySeq then
			notify("Travel", string.format("Arrived at F%d BossDoor!", fl), 3.5)
		end
	end)
end
ClientCtx.travelToF1BossDoor = ClientCtx.travelToBossDoor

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
	local getMobDisplayName = ClientCtx.getMobDisplayName
	local getAllMobs         = ClientCtx.getAllMobs
	local getMobAggroInfo   = ClientCtx.getMobAggroInfo
	local evaluateMobIsolation = ClientCtx.evaluateMobIsolation
	local getSpawnZoneCFrame= ClientCtx.getSpawnZoneCFrame
	local getSpawnZoneForMob= ClientCtx.getSpawnZoneForMob
	local setNoclipOwner    = ClientCtx.setNoclipOwner
	local hasWallAhead      = ClientCtx.hasWallAhead
	local hasWallBetween    = ClientCtx.hasWallBetween
	local findGroundY       = ClientCtx.findGroundY
	local findOpenEscapePoint = ClientCtx.findOpenEscapePoint
	local getStandHeight    = ClientCtx.getStandHeight
	local setRootCFrame     = ClientCtx.setRootCFrame
	local setFlatFacing     = ClientCtx.setFlatFacing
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
	}
	ClientCtx.Combat = Combat

	function Combat.nextAttackSeq()
		Combat.attackSeq = Combat.attackSeq + 1
		return Combat.attackSeq
	end

	function Combat.getNetMargin()
		local okP, ping = pcall(function() return LocalPlayer:GetNetworkPing() end)
		local p = (okP and type(ping) == "number" and ping > 0) and ping or 0.08
		return math.clamp(p * 0.38, 0.09, 0.16)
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
					Combat.nextSwingAt = math.max(Combat.nextSwingAt, now + 0.18)
				end
			elseif evName == "Hit" and type(a1) == "table" then
				local ch = getChar()
				if ch and a1.attacker == ch then
					Combat.hitsLanded = Combat.hitsLanded + 1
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

	local function pickFarmTarget(ignoreRange)
		local hrp = getHRP()
		if not hrp then return nil end
		local myPos = hrp.Position
		local maxR = ignoreRange and nil or (tonumber(S.farm.maxRange) or 180)
		local mobs = getAllMobs(maxR)
		local allFloorMobs = (S.farm.prefer1v1 ~= false) and getAllMobs(nil) or nil
		local myUid = LocalPlayer and LocalPlayer.UserId or 0

		local zoneCF = (S.farm.mode == "Spawn Zone") and getSpawnZoneCFrame(S.farm.selectedZone) or nil
		local best, bestScore = nil, math.huge

		for _, h in ipairs(mobs) do
			if S.farm.skipShelled and h:GetAttribute("Shelled") == true then
				-- Skip shelled crabs/mobs when requested
			else
				local cf = getMobCF(h)
				if cf then
					local dPlayer = (cf.Position - myPos).Magnitude
					local mId = getMobId(h) or ""
					local mName = getMobDisplayName(h)
					local okMode = true
					if S.farm.mode == "Selected Mob" then
						local sel = S.farm.selectedMobs or {}
						okMode = sel[mId] == true or sel[mName] == true
					elseif S.farm.mode == "Spawn Zone" and zoneCF then
						okMode = (cf.Position - zoneCF.Position).Magnitude <= 160
					end
					if okMode then
						local score = dPlayer
						if S.farm.prefer1v1 ~= false and evaluateMobIsolation and not isBossModel(h) then
							local hp = ClientCtx.getMobHP(h)
							local maxHp = tonumber(h:GetAttribute("MaxHealth")) or tonumber(h:GetAttribute("MaxHP")) or 0
							local hpPct = (maxHp > 0 and hp > 0) and math.clamp(hp / maxHp, 0, 1) or 1
							local engaged = (h:GetAttribute("LastHitBy") == myUid) or (hpPct < 0.98)
							if engaged and dPlayer <= 34 then
								-- Finish already-aggroed/damaged attackers first to shrink 1vMany -> 1v1 fast
								score = dPlayer - 60 - (1 - hpPct) * 55
							else
								local iso = evaluateMobIsolation(h, allFloorMobs, myPos)
								score = dPlayer + iso.penalty
							end
						end
						if S.farm.mode == "Boss Priority" and isBossModel(h) then
							score = score * 0.25
						end
						if score < bestScore then
							best = h
							bestScore = score
						end
					end
				end
			end
		end
		return best
	end

	local function getFallbackFarmCFrame()
		-- Inside an instanced Boss Room (X > 4000), never glide back to Floor 1 overworld SpawnZones (which slams into the left wall!)
		local hrp = getHRP()
		if hrp and hrp.Position.X > 4000 then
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
				-- 1) Prefer any live or lurking mob matching the selection on this floor (handles mobs without SpawnZones like CragLizard!)
				local bestCF, bestName, bestD = nil, nil, math.huge
				local myPos = hrp and hrp.Position or Vector3.zero
				for _, h in ipairs(getAllMobs(nil, true)) do
					local mId = getMobId(h) or ""
					local mName = getMobDisplayName(h)
					if sel[mId] == true or sel[mName] == true then
						local cf = getMobCF(h)
						if cf then
							local d = (cf.Position - myPos).Magnitude
							if d < bestD then
								bestD = d
								bestCF = cf
								bestName = mName
							end
						end
					end
				end
				if bestCF then return bestCF, bestName end
				-- 2) Fallback to SpawnZones part matching the mob
				local zcf, zName = getSpawnZoneForMob(sel)
				if zcf then return zcf, zName end
			end
		end
		-- Fallback for Nearest Mob / Boss Priority / unmapped mob: nearest SpawnZone on floor
		return getSpawnZoneForMob(nil)
	end

	-- Find nearby non-boss adds (e.g. Illfang's Ruin Kobold Sentinels) so we clear kroco first & never get 4v1 dogpiled
	local function findNearbyBossAdd(maxDist)
		local hrp = getHRP()
		if not hrp then return nil end
		local limit = tonumber(maxDist) or 75
		local best, bestD = nil, limit
		for _, h in ipairs(getAllMobs(nil, false)) do
			if isMobAlive(h) and not isBossModel(h) then
				local cf = getMobCF(h)
				if cf then
					local d = (cf.Position - hrp.Position).Magnitude
					if d < bestD then
						best = h
						bestD = d
					end
				end
			end
		end
		return best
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

	local function computeFarmTargetCF(mob, dt)
		local cf = getMobCF(mob)
		if not cf then return nil end
		local rawReach = getMobReach(mob)
		-- Cap effective Behind offset on huge bosses (e.g. Razorback Boar Z=16.1 -> reach=8.05) so we hug hindquarters cleanly inside weapon hitRange
		local attachReach = (rawReach > 5.0) and (rawReach * 0.72) or rawReach
		local dist = attachReach + (tonumber(S.farm.attackDist) or 3.5)
		local mode = S.farm.positionMode or "Front"
		if mode == "Above" then mode = "Front" end -- Grounded-only for anti-cheat safety

		-- Horizontal velocity feedforward (clamped to 2.5 studs)
		local mVel = getMobHorizVel(mob)
		local lead = mVel * 0.08
		if lead.Magnitude > 2.5 then
			lead = lead.Unit * 2.5
		end

		local basePos = cf.Position + lead
		local flatLook = Vector3.new(cf.LookVector.X, 0, cf.LookVector.Z)
		local yawCF = (flatLook.Magnitude > 0.05) and CFrame.lookAt(basePos, basePos + flatLook.Unit) or CFrame.new(basePos)

		local pos
		if mode == "Orbit" then
			Combat.orbitAngle = (Combat.orbitAngle + (tonumber(S.farm.orbitSpeed) or 2.6) * dt) % (math.pi * 2)
			pos = basePos + Vector3.new(math.cos(Combat.orbitAngle) * dist, 0, math.sin(Combat.orbitAngle) * dist)
		else
			-- 1v1 safe-side standoff: if other aggressive/heavy mobs are near target, stand on the outward side
			-- so target stays between us and the neighboring pack (maximizing clearance from neighbors' aggro circles)
			local safePos = nil
			if S.farm.prefer1v1 ~= false and evaluateMobIsolation and not isBossModel(mob) then
				local nearAll = getAllMobs(95)
				local iso = evaluateMobIsolation(mob, nearAll, nil)
				if iso.awayDir then
					local baseAng = math.atan2(iso.awayDir.Z, iso.awayDir.X)
					for _, off in ipairs({ 0, 0.55, -0.55, 1.15, -1.15 }) do
						local ang = baseAng + off
						local cand = Vector3.new(basePos.X + math.cos(ang) * dist, basePos.Y, basePos.Z + math.sin(ang) * dist)
						local cgy = findGroundY(cand.X, cand.Z, basePos.Y + 4, false)
						if cgy ~= nil and math.abs(cgy - basePos.Y) <= 8 then
							local grounded = Vector3.new(cand.X, cgy + 1.5, cand.Z)
							if (not hasWallBetween) or not hasWallBetween(basePos, grounded) then
								safePos = Vector3.new(cand.X, basePos.Y, cand.Z)
								break
							end
						end
					end
				end
			end
			if safePos then
				pos = safePos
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

	local function fireCombatRotation(target)
		local now = os.clock()
		local char = getChar()
		local hrp = getHRP(char)
		local rem = LS.getRemotes()
		local cr = rem and rem.CombatRequest
		if not char or not hrp or not cr then return end

		local mcf = getMobCF(target)
		if not mcf then return end
		local flat = Vector3.new(mcf.Position.X - hrp.Position.X, 0, mcf.Position.Z - hrp.Position.Z)
		local aimDir = flat.Magnitude > 0.05 and flat.Unit or hrp.CFrame.LookVector

		if not ensureUnsheathed(cr, char) then return end

		-- Skip swinging while blocking, stunned, ragdolled, bound, paralysed, or drinking potion
		if char:GetAttribute("Ragdolled") == true or char:GetAttribute("Blocking") == true then return end
		local pe = ClientCtx.PE
		if pe and S.parry and S.parry.enabled and type(pe.nextIncomingThreatEta) == "function" then
			local pComp = (type(pe.getPingCompSec) == "function") and pe.getPingCompSec() or 0
			local nextEta = pe.nextIncomingThreatEta()
			if nextEta <= (0.48 + math.min(pComp, 0.25)) then
				return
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

		-- Try Hotbar Skills first if enabled & SP available (respects Priority / Sequence order)
		if S.farm.autoSkills and now >= Combat.nextSkillAt then
			local hs = LS.ps("HotbarState")
			local wType = LocalPlayer:GetAttribute("WeaponType")
			local sp = tonumber(LocalPlayer:GetAttribute("SP")) or 0
			if hs and type(hs.skillAt) == "function" and sp >= 1 then
				local order = {}
				local seen = {}
				for tok in tostring(S.farm.skillOrder or "1,2,3,4"):gmatch("%d+") do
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
				for step = 0, #order - 1 do
					local idx = ((startIdx + step - 1) % #order) + 1
					local slot = order[idx]
					if S.farm.skillSlots[tostring(slot)] then
						local sk = hs.skillAt(slot)
						if sk and sk.weapon == wType then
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
					local wu = tonumber(chosenSk.windup) or 0.5
					local mot = tonumber(chosenSk.motion) or 0.35
					local postD = tonumber(chosenSk.postDelay) or 0.1
					local endL = tonumber(chosenSk.endlag) or 0.15
					-- Hold skill if an incoming parryable attack will land during skill animation
					local pe = ClientCtx.PE
					if S.parry.enabled and pe and type(pe.getSoonestIncomingEta) == "function" then
						if pe.getSoonestIncomingEta(wu + mot + postD + 0.10) ~= nil then
							return
						end
					end
					local seq = Combat.nextAttackSeq()
					setFlatFacing(char, mcf.Position)
					LS.playSkillWindupAnim(char, chosenSk)
					pcall(cr.FireServer, cr, "Skill", chosenSlot, aimDir, seq)
					Combat.skillCooldowns[chosenSk.id] = now + (tonumber(chosenSk.cooldown) or 6)
					Combat.nextSkillAt = now + wu + mot + postD + endL + 0.45
					Combat.nextSwingAt = now + wu + mot + postD + endL + Combat.getNetMargin()
					Combat.lastSwingEndAt = Combat.nextSwingAt
					Combat.comboIdx = 0
					task.delay(math.max(wu, 0.15), function()
						if isAliveEpoch() then
							pcall(cr.FireServer, cr, "SkillRelease", nil, chosenSlot)
							LS.playSkillReleaseAnim(getChar(), chosenSk)
						end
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

			-- Hold new swing if an incoming attack lands before this swing finishes (prevents server rejecting Block mid-swing)
			local pe = ClientCtx.PE
			if S.parry.enabled and pe and type(pe.getSoonestIncomingEta) == "function" then
				if pe.getSoonestIncomingEta(moveTotal + 0.08) ~= nil then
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
						extraComboCd = cdVal
					end
				end
			end

			local seq = Combat.nextAttackSeq()
			Combat.swingsTotal = Combat.swingsTotal + 1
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
	local lastCombatMoveAt = 0
	local combatLastPos = nil
	local combatProgressAt = 0
	local combatChasing = false
	local pullTargetRef = nil
	local pullCountForTarget = 0
	local lastPullOutAt = 0
	local pullOutGoal = nil
	local pullOutUntil = 0
	local lastRepositionAt = 0

	local function pickSafePullPoint(curPos, awayVec, stepDist, nearMobs, ignoreTarget, standH)
		if not curPos or not awayVec then return nil end
		local flat = Vector3.new(awayVec.X, 0, awayVec.Z)
		if flat.Magnitude < 0.05 then return nil end
		local baseAng = math.atan2(flat.Z, flat.X)
		local bestPt, bestScore = nil, -math.huge
		for _, off in ipairs({ 0, 0.45, -0.45, 0.90, -0.90, 1.35, -1.35 }) do
			local ang = baseAng + off
			local dir = Vector3.new(math.cos(ang), 0, math.sin(ang))
			if not hasWallAhead(curPos, dir, stepDist + 1.5, true) then
				local px = curPos.X + dir.X * stepDist
				local pz = curPos.Z + dir.Z * stepDist
				local pgy = findGroundY(px, pz, curPos.Y, false)
				local mgy = findGroundY(curPos.X + dir.X * (stepDist * 0.5), curPos.Z + dir.Z * (stepDist * 0.5), curPos.Y, false)
				if pgy ~= nil and mgy ~= nil and math.abs((pgy + standH) - curPos.Y) <= 4.0 and math.abs((mgy + standH) - curPos.Y) <= 4.0 then
					local minOtherD = math.huge
					local aggroViolations = 0
					for _, o in ipairs(nearMobs) do
						if o ~= ignoreTarget and isMobAlive(o) then
							local ocf = getMobCF(o)
							if ocf then
								local oInfo = getMobAggroInfo and getMobAggroInfo(o) or nil
								if (not oInfo) or oInfo.aggressive or oInfo.isHeavy then
									local od = Vector3.new(px - ocf.Position.X, 0, pz - ocf.Position.Z).Magnitude
									if od < minOtherD then minOtherD = od end
									local effR = oInfo and math.max(oInfo.aggroRange, oInfo.isHeavy and 28 or 16) or 18
									if od <= (effR + 2.0) then
										aggroViolations = aggroViolations + (oInfo and oInfo.isHeavy and 3 or 1)
									end
								end
							end
						end
					end
					local score = math.min(minOtherD, 50) - (aggroViolations * 35) - (math.abs(off) * 4)
					if score > bestScore then
						bestScore = score
						bestPt = Vector3.new(px, pgy + standH, pz)
					end
				end
			end
		end
		return bestPt
	end

	local function engageTargetStep(target, dt, isActiveFn, allowLurking)
		if not isMobAlive(target, allowLurking) then return end
		local now = os.clock()
		lastCombatAttachAt = now
		if pullTargetRef ~= target then
			pullTargetRef = target
			pullCountForTarget = 0
			pullOutGoal = nil
			pullOutUntil = 0
			combatChasing = false
		end
		local useSafeMove = (S.travel.safeMove ~= false)
		local noclipEnabled = (S.travel.noclipTravel ~= false) or (S.player.noclip == true)
		if (not useSafeMove) then
			setNoclipOwner("Combat", true)
		elseif not noclipEnabled then
			setNoclipOwner("Combat", false)
		end
		local pe = ClientCtx.PE
		if pe and type(pe.defendingUntil) == "number" and now < pe.defendingUntil then
			Combat.status = "Defending"
			RunService.Heartbeat:Wait()
			return
		end

		local ch = getChar()
		local hrp = getHRP(ch)
		local hum = getHum(ch)

		-- Active 1v1 edge-pull (lure engaged mob out of neighbors' aggro border) & anti-surround cone spacing
		if useSafeMove and ch and hrp and hum and S.farm.prefer1v1 ~= false and not isBossModel(target) then
			if pullOutGoal and now < pullOutUntil then
				local dPull = Vector3.new(pullOutGoal.X - hrp.Position.X, 0, pullOutGoal.Z - hrp.Position.Z).Magnitude
				if dPull <= 2.4 then
					pullOutGoal = nil
					pullOutUntil = 0
				else
					Combat.status = "Luring 1v1 -> " .. getMobDisplayName(target)
					if noclipEnabled then
						setNoclipOwner("Combat", true)
					end
					if type(ClientCtx.setTravelSpeedBypass) == "function" then
						ClientCtx.setTravelSpeedBypass(math.clamp(tonumber(S.travel.glideSpeed) or 25, 16, 48))
					end
					if type(ClientCtx.setTravelSprint) == "function" then
						ClientCtx.setTravelSprint(true)
					end
					if (now - lastCombatMoveAt) >= 0.08 then
						lastCombatMoveAt = now
						pcall(hum.MoveTo, hum, pullOutGoal)
					end
					local mcfPull = getMobCF(target)
					if mcfPull and Vector3.new(mcfPull.Position.X - hrp.Position.X, 0, mcfPull.Position.Z - hrp.Position.Z).Magnitude <= (getMobReach(target) + 7.5) then
						fireCombatRotation(target)
					end
					return
				end
			else
				pullOutGoal = nil
				local mcfChk = getMobCF(target)
				if mcfChk then
					local dToTgt = Vector3.new(mcfChk.Position.X - hrp.Position.X, 0, mcfChk.Position.Z - hrp.Position.Z)
					if dToTgt.Magnitude <= (getMobReach(target) + 12) then
						local myUid = LocalPlayer and LocalPlayer.UserId or 0
						local tHp = ClientCtx.getMobHP(target)
						local tMaxHp = tonumber(target:GetAttribute("MaxHealth")) or tonumber(target:GetAttribute("MaxHP")) or 0
						local tgtEngaged = (target:GetAttribute("LastHitBy") == myUid) or (tMaxHp > 0 and tHp > 0 and tHp < tMaxHp)
						local nearMobs = getAllMobs(52)
						local borderCount, flanked = 0, false
						local borderAwayX, borderAwayZ = 0, 0
						local closeAwayX, closeAwayZ = 0, 0
						local tgtDir = dToTgt.Magnitude > 0.2 and dToTgt.Unit or nil
						for _, o in ipairs(nearMobs) do
							if o ~= target and isMobAlive(o) then
								local ocf = getMobCF(o)
								if ocf then
									local oInfo = getMobAggroInfo and getMobAggroInfo(o) or nil
									if (not oInfo) or oInfo.aggressive or oInfo.isHeavy or o:GetAttribute("LastHitBy") == myUid then
										local vx = hrp.Position.X - ocf.Position.X
										local vz = hrp.Position.Z - ocf.Position.Z
										local od = math.sqrt(vx * vx + vz * vz)
										local effAggro = oInfo and math.max(oInfo.aggroRange, oInfo.isHeavy and 28 or 16) or 18
										if od <= 14.5 then
											local w = 1 / math.max(od, 3)
											closeAwayX = closeAwayX + (vx / math.max(od, 0.2)) * w
											closeAwayZ = closeAwayZ + (vz / math.max(od, 0.2)) * w
											if tgtDir and od > 0.5 then
												local toOther = Vector3.new(-vx / od, 0, -vz / od)
												if tgtDir:Dot(toOther) < 0.20 then
													flanked = true
												end
											end
										elseif od <= (effAggro + 6.5) then
											borderCount = borderCount + 1
											local w = (oInfo and oInfo.isHeavy and 2.5 or 1.0) / math.max(od, 4)
											borderAwayX = borderAwayX + (vx / math.max(od, 0.2)) * w
											borderAwayZ = borderAwayZ + (vz / math.max(od, 0.2)) * w
										end
									end
								end
							end
						end
						local standH = getStandHeight(ch)
						if flanked and (now - lastRepositionAt) >= 2.1 then
							local allAway = Vector3.new(closeAwayX - (tgtDir and tgtDir.X * 0.4 or 0), 0, closeAwayZ - (tgtDir and tgtDir.Z * 0.4 or 0))
							local stepPt = pickSafePullPoint(hrp.Position, allAway, 9.5, nearMobs, nil, standH)
							if stepPt then
								lastRepositionAt = now
								pullOutGoal = stepPt
								pullOutUntil = now + 0.55
								pcall(hum.MoveTo, hum, stepPt)
								return
							end
						elseif tgtEngaged and borderCount > 0 and pullCountForTarget < 2 and (now - lastPullOutAt) >= 3.2 then
							local bAway = Vector3.new(borderAwayX, 0, borderAwayZ)
							local lurePt = pickSafePullPoint(hrp.Position, bAway, 15.0, nearMobs, target, standH)
							if lurePt then
								lastPullOutAt = now
								pullCountForTarget = pullCountForTarget + 1
								pullOutGoal = lurePt
								pullOutUntil = now + 1.05
								Combat.status = "Luring 1v1 -> " .. getMobDisplayName(target)
								pcall(hum.MoveTo, hum, lurePt)
								return
							end
						end
					end
				end
			end
		end

		local desiredCF = computeFarmTargetCF(target, dt)
		if hrp and ch and desiredCF then
			local flatToGoal = Vector3.new(desiredCF.Position.X - hrp.Position.X, 0, desiredCF.Position.Z - hrp.Position.Z)
			local horizDist = flatToGoal.Magnitude
			local mobR = getMobReach(target)
			local mcfNow = getMobCF(target)
			local posMode = S.farm.positionMode or "Front"
			local flatToMob = mcfNow and Vector3.new(mcfNow.Position.X - hrp.Position.X, 0, mcfNow.Position.Z - hrp.Position.Z).Magnitude or horizDist
			local minSafeDist = math.max(mobR + 1.0, 2.2)
			local maxMeleeDist = mobR + math.max(tonumber(S.farm.attackDist) or 3.5, 3.0) + 1.2
			local inFrontStand = (posMode == "Front" or posMode == "Above") and (flatToMob <= maxMeleeDist) and (flatToMob >= minSafeDist)
			local tooCloseToMob = (flatToMob < minSafeDist)
			local holdingMelee = useSafeMove and (inFrontStand or tooCloseToMob)

			local noclipChase = (S.travel.noclipTravel ~= false) or (S.player.noclip == true)
			local blockedDirect = (not holdingMelee) and (not noclipChase) and (horizDist > 4.5) and hasWallAhead(hrp.Position, flatToGoal, math.min(horizDist, 16))
			local combatStuck = false
			if useSafeMove and (not holdingMelee) and horizDist > 3.5 then
				if (not combatLastPos) or (hrp.Position - combatLastPos).Magnitude > 1.2 then
					combatLastPos = hrp.Position
					combatProgressAt = now
				elseif (now - combatProgressAt) >= 0.70 then
					combatStuck = true
					combatProgressAt = now
				end
			else
				combatLastPos = hrp.Position
				combatProgressAt = now
			end
			local glideThresh = useSafeMove
				and ((blockedDirect or combatStuck) and 4 or math.max(18, mobR * 2.0 + 8))
				or (blockedDirect and math.max(24, mobR * 2.2 + (tonumber(S.farm.attackDist) or 3.5) + 8) or math.max(52, mobR * 2.5 + 16))
			if (not holdingMelee) and horizDist > glideThresh then
				Combat.status = (useSafeMove and "Moving -> " or "Gliding -> ") .. getMobDisplayName(target)
				moveToCFrame(desiredCF, nil, function()
					if (type(isActiveFn) == "function" and not isActiveFn()) or isGuardPaused() or (not isMobAlive(target, allowLurking)) then
						return true
					end
					local liveCF = getMobCF(target)
					local curH = getHRP()
					if liveCF and curH then
						-- Cancel long-range move early ONLY when close AND line-of-sight is actually clear (no fence/wall ping-pong!)
						local toGoal = Vector3.new(desiredCF.Position.X - curH.Position.X, 0, desiredCF.Position.Z - curH.Position.Z)
						local dGoal = toGoal.Magnitude
						if dGoal <= 9.0 and (dGoal < 2.5 or not hasWallAhead(curH.Position, toGoal, dGoal)) then
							return true
						end
						if (liveCF.Position - desiredCF.Position).Magnitude > (mobR + 24) then
							return true
						end
					end
					return false
				end)
			elseif useSafeMove and hum then
				local mcf = mcfNow or getMobCF(target)
				-- Hysteresis deadband prevents Chasing <-> Fighting flicker & Sprint/WalkSpeed stutter
				local isFrontOrAbove = (posMode == "Front" or posMode == "Above")
				local startChaseD = isFrontOrAbove and (maxMeleeDist + 1.0) or 3.4
				local stopChaseD = isFrontOrAbove and math.max(minSafeDist, maxMeleeDist - 0.9) or 1.9
				local measDist = isFrontOrAbove and flatToMob or horizDist
				local wasChasing = combatChasing
				if tooCloseToMob then
					combatChasing = false
				elseif not combatChasing and measDist > startChaseD then
					combatChasing = true
				elseif combatChasing and measDist <= stopChaseD then
					combatChasing = false
				end
				if combatChasing then
					Combat.status = "Chasing -> " .. getMobDisplayName(target)
					if noclipChase then
						setNoclipOwner("Combat", true)
					end
					local chaseSpd = math.clamp(tonumber(S.travel.glideSpeed) or 25, 16, 65)
					if ClientCtx.MovementStatus and type(ClientCtx.MovementStatus.speedCap) == "number" then
						chaseSpd = math.min(chaseSpd, ClientCtx.MovementStatus.speedCap)
					end
					if type(ClientCtx.setTravelSpeedBypass) == "function" then
						ClientCtx.setTravelSpeedBypass(chaseSpd)
					end
					if type(ClientCtx.setTravelSprint) == "function" then
						ClientCtx.setTravelSprint(horizDist > 4.0 or chaseSpd > 17.5)
					end
					local moveGoal = desiredCF.Position
					local gy = findGroundY(moveGoal.X, moveGoal.Z, hrp.Position.Y)
					local wallBlk = noclipChase
						and (type(ClientCtx.hasThickObstacleAhead) == "function" and ClientCtx.hasThickObstacleAhead(hrp.Position, flatToGoal.Unit, math.min(horizDist, 7.5)) or false)
						or hasWallAhead(hrp.Position, flatToGoal.Unit, math.min(horizDist, 7.5))
					if gy == nil or wallBlk then
						if mcf then
							local dist = math.max(mobR + (tonumber(S.farm.attackDist) or 3.5), 2.5)
							local fwd = mcf.LookVector
							local baseAng = math.atan2(fwd.Z, fwd.X)
							for _, off in ipairs({ 1.57, -1.57, 0.78, -0.78, 0 }) do
								local ang = baseAng + off
								local ax = mcf.Position.X + math.cos(ang) * dist
								local az = mcf.Position.Z + math.sin(ang) * dist
								local agy = findGroundY(ax, az, math.max(hrp.Position.Y, mcf.Position.Y) + 8, true)
								if agy ~= nil then
									local dVec = Vector3.new(ax - hrp.Position.X, 0, az - hrp.Position.Z)
									local candBlk = dVec.Magnitude >= 0.2 and (
										noclipChase
										and (type(ClientCtx.hasThickObstacleAhead) == "function" and ClientCtx.hasThickObstacleAhead(hrp.Position, dVec.Unit, math.min(dVec.Magnitude, 6.5)) or false)
										or hasWallAhead(hrp.Position, dVec.Unit, math.min(dVec.Magnitude, 6.5))
									)
									if not candBlk then
										moveGoal = Vector3.new(ax, agy + getStandHeight(ch), az)
										break
									end
								end
							end
						end
					end
					if (now - lastCombatMoveAt) >= 0.10 then
						lastCombatMoveAt = now
						pcall(hum.MoveTo, hum, moveGoal)
					end
				else
					Combat.status = "Fighting -> " .. getMobDisplayName(target)
					-- Release Combat noclip while standing in melee so taking hits/knockback NEVER causes depenetration sky-flings!
					setNoclipOwner("Combat", false)
					if wasChasing then
						if type(ClientCtx.setTravelSpeedBypass) == "function" then
							ClientCtx.setTravelSpeedBypass(nil)
						end
						if type(ClientCtx.setTravelSprint) == "function" then
							ClientCtx.setTravelSprint(false)
						end
						pcall(hum.MoveTo, hum, hrp.Position)
					end
					if mcf then
						setFlatFacing(ch, mcf.Position)
					end
				end
			elseif horizDist > 0.55 then
				Combat.status = "Fighting -> " .. getMobDisplayName(target)
				local followSpd = math.clamp(tonumber(S.travel.glideSpeed) or 24, 14, 48)
				if S.guard.antiDetect and type(ClientCtx.getLegalMaxSpeed) == "function" then
					local _, legalTop = ClientCtx.getLegalMaxSpeed()
					followSpd = math.min(followSpd, math.max(15, legalTop * 0.94))
				end
				local stepCap = tonumber(S.travel.safeStepMax) or 1.4
				if S.guard.antiDetect then
					stepCap = math.min(stepCap, 1.4)
				end
				local step = math.min(horizDist, followSpd * dt, stepCap)
				local flatDir = flatToGoal.Unit
				local nextX = hrp.Position.X + flatDir.X * step
				local nextZ = hrp.Position.Z + flatDir.Z * step
				local standH = getStandHeight(ch)
				local mcf = getMobCF(target)
				local gy = findGroundY(nextX, nextZ, hrp.Position.Y)
				-- On steep hills (e.g. Crag Lizard slopes in The Withered Grove), retry using mob's Y as reference!
				if gy == nil and mcf then
					gy = findGroundY(nextX, nextZ, math.max(hrp.Position.Y, mcf.Position.Y) + 8, true)
				end
				-- Never let attachBehind clip through a hollow mountain wall or step over void (gy == nil)!
				if gy == nil or (gy + standH - hrp.Position.Y) > 12 then
					local foundSafe = false
					if mcf then
						local dist = math.max(getMobReach(target) + (tonumber(S.farm.attackDist) or 3.5), 2.5)
						local fwd = mcf.LookVector
						local baseAng = math.atan2(fwd.Z, fwd.X)
						-- Try right flank, left flank, front-right, front-left, front over verified solid ground
						for _, off in ipairs({ 1.57, -1.57, 0.78, -0.78, 0 }) do
							local ang = baseAng + off
							local ax = mcf.Position.X + math.cos(ang) * dist
							local az = mcf.Position.Z + math.sin(ang) * dist
							local agy = findGroundY(ax, az, math.max(hrp.Position.Y, mcf.Position.Y) + 8, true)
							if agy ~= nil and math.abs((agy + standH) - hrp.Position.Y) <= 14 then
								local aDelta = Vector3.new(ax - hrp.Position.X, 0, az - hrp.Position.Z)
								if aDelta.Magnitude > 0.1 then
									local aStep = math.min(aDelta.Magnitude, step)
									local sx = hrp.Position.X + aDelta.Unit.X * aStep
									local sz = hrp.Position.Z + aDelta.Unit.Z * aStep
									local sgy = findGroundY(sx, sz, math.max(hrp.Position.Y, mcf.Position.Y) + 8, true)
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
						-- Stay safely on current solid ground & face the mob rather than clipping into void/mountain
						if mcf then setFlatFacing(ch, mcf.Position) end
						gy = nil
					end
				end
				if gy ~= nil then
					local dy = math.clamp((gy + standH) - hrp.Position.Y, -2.0, 1.8)
					local nextY = hrp.Position.Y + dy
					local nextPos = Vector3.new(nextX, nextY, nextZ)
					local look = mcf and Vector3.new(mcf.Position.X, nextPos.Y, mcf.Position.Z) or (nextPos + hrp.CFrame.LookVector)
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

	-- Main Auto Farm loop
	spawnLoop("AutoFarm", function()
		local now = os.clock()
		local dt = math.clamp(now - Combat.lastLoopT, 0.01, 0.25)
		Combat.lastLoopT = now

		if not S.farm.enabled or isGuardPaused() or not isLocalAlive() then
			Combat.currentTarget = nil
			Combat.targetName = "None"
			Combat.status = isGuardPaused() and "Guard Paused" or "Idle"
			task.wait(0.15)
			return
		end

		local target = Combat.currentTarget
		-- If fighting a Boss (e.g. Illfang) and adds/kroco (Ruin Kobold Sentinel) spawn nearby, clear adds first!
		if target and isMobAlive(target) and isBossModel(target) then
			local addMob = findNearbyBossAdd(75)
			if addMob then
				target = addMob
				Combat.currentTarget = addMob
			end
		elseif target and isMobAlive(target) and S.farm.prefer1v1 ~= false and not isBossModel(target) then
			-- If multiple mobs are crowding us, focus-fire the weakest close attacker first to shrink 1vMany -> 1v1
			local curHrp = getHRP()
			if curHrp then
				local curHp = ClientCtx.getMobHP(target)
				local bestWeak, bestWeakHp = nil, curHp * 0.65
				for _, h in ipairs(getAllMobs(18)) do
					if h ~= target and not isBossModel(h) then
						local ohp = ClientCtx.getMobHP(h)
						local oMax = tonumber(h:GetAttribute("MaxHealth")) or tonumber(h:GetAttribute("MaxHP")) or 0
						if ohp > 0 and oMax > 0 and ohp < oMax and ohp <= 95 and ohp < bestWeakHp then
							bestWeak = h
							bestWeakHp = ohp
						end
					end
				end
				if bestWeak then
					target = bestWeak
					Combat.currentTarget = bestWeak
				end
			end
		end
		if not target or not isMobAlive(target) then
			target = nil
			-- 1) Prefer nearby boss adds if inside a Boss Room (X > 4000)
			local curHrp = getHRP()
			if curHrp and curHrp.Position.X > 4000 then
				target = findNearbyBossAdd(75)
			end
			-- 2) Prefer mobs inside Scan Range
			if not target then
				target = pickFarmTarget(false)
			end
			-- 3) If none in range, search ALL live mobs on the floor & glide to them
			if not target then
				target = pickFarmTarget(true)
			end
			Combat.currentTarget = target
		end

		if not target then
			Combat.targetName = "None"
			Combat.status = "Searching"
			-- Even if no mob is alive right now, always glide to the mob's spawn zone to wait for respawn
			if S.farm.useSmoothGlide then
				local zcf, zName = getFallbackFarmCFrame()
				local hrp = getHRP()
				if zcf and hrp and (hrp.Position - zcf.Position).Magnitude > 28 and not isMoveActive() then
					Combat.status = "Gliding -> " .. tostring(zName or "Spawn Zone")
					moveToCFrame(zcf + Vector3.new(0, 3.5, 0), nil, function()
						return (not S.farm.enabled) or isGuardPaused() or (pickFarmTarget(false) ~= nil) or (pickFarmTarget(true) ~= nil)
					end)
				end
			end
			task.wait(0.25)
			return
		end

		Combat.targetName = getMobDisplayName(target)
		Combat.status = "Engaging"
		engageTargetStep(target, dt, function() return S.farm.enabled == true end)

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
--   4. ReplicatedStorage.Shared.MobData (77 mobs / 287 attacks with telegraph/tell/feint/geometry)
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
	local MAX_LOGS = 200

	local PE = {
		animDb        = {}, -- [animIdDigits] = { id, name, category, hits={...}, start, finish, range, width, unblockable, verified }
		passiveIds    = {}, -- [animIdDigits] = true
		skillById     = {}, -- [skillId] = normalized skill timing entry
		mobAttackDb   = {}, -- [mobId][attackId] = normalized mob attack entry
		mobClipDb     = {}, -- [mobId][clipName] = { windup, impact, length }
		learned       = {}, -- [animIdDigits] = { samples, avgAtFrac, biasSec, hits, parries, lastSeen }
		catalogCount  = 0,
		mobAtkCount   = 0,
		mobClipCount  = 0,
		learnedCount  = 0,
		catalogReady  = false,
		calDirty      = false,
		lastCalSaveAt = 0,
		activeTracks  = setmetatable({}, { __mode = "k" }),
		boundAnimators= setmetatable({}, { __mode = "k" }),
		logs          = {},
		logSeq        = 0,
		logDirty      = true,
		hudDirty      = true,
		records       = {},
		recordSeq     = 0,
		lastPingMs    = 0,
		lastActionText= "Idle",
		lastHitboxInfo= "",
		totalBlocks   = 0,
		perfectBlocks = 0,
		totalDodges   = 0,
		perfectDodges = 0,
		totalMisses   = 0,
		stats = {
			parry = 0, evade = 0, block = 0, hit = 0,
			defBlock = 0, defDodge = 0, skip = 0,
			deltaSumMs = 0, deltaCount = 0,
		},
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
	function PE.pushLog(evType, attacker, source, info)
		if type(info) == "string" then info = { note = info } end
		if evType == "SKIP" and not (S.parry.logSkips or S.parry.verboseLog) then return end

		PE.logSeq = PE.logSeq + 1
		local st = PE.stats
		if evType == "PARRY" or evType == "PERFECT_BLOCK" then st.parry = st.parry + 1
		elseif evType == "EVADE" or evType == "PERFECT_DODGE" then st.evade = st.evade + 1
		elseif evType == "BLOCK" then st.block = st.block + 1
		elseif evType == "HIT" or evType == "GUARD_BREAK" then st.hit = st.hit + 1
		elseif evType == "DEF_BLK" then st.defBlock = st.defBlock + 1
		elseif evType == "DEF_DDG" then st.defDodge = st.defDodge + 1
		elseif evType == "SKIP" then st.skip = st.skip + 1
		end

		local dMs = info and info.deltaMs or nil
		if type(dMs) == "number" and (
			evType == "PARRY" or evType == "PERFECT_BLOCK" or evType == "PERFECT_DODGE"
			or evType == "BLOCK" or evType == "HIT"
		) then
			st.deltaSumMs = st.deltaSumMs + dMs
			st.deltaCount = st.deltaCount + 1
		end

		local rec = {
			seq    = PE.logSeq,
			ts     = os.date("%H:%M:%S"),
			clk    = math.floor(os.clock() * 1000) / 1000,
			ev     = evType,
			kind   = evType,
			att    = shortName(attacker),
			src    = tostring(source or "-"),
			animId = info and info.animId or "-",
			deltaMs= dMs,
			dist   = info and info.dist or nil,
			hb     = info and info.hb or "-",
			ping   = PE.lastPingMs,
			note   = info and info.note or nil,
		}
		table.insert(PE.logs, rec)
		if #PE.logs > MAX_LOGS then table.remove(PE.logs, 1) end
		PE.logDirty = true
		PE.hudDirty = true
	end

	function PE.formatLogLine(e)
		if not e then return "" end
		local dStr = type(e.deltaMs) == "number" and string.format(" %+dms", math.round(e.deltaMs)) or ""
		local distStr = type(e.dist) == "number" and string.format(" %.1fm", e.dist) or ""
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
		table.clear(PE.logs)
		PE.logSeq = 0
		for k in pairs(PE.stats) do PE.stats[k] = 0 end
		PE.totalBlocks, PE.perfectBlocks, PE.totalDodges, PE.perfectDodges, PE.totalMisses = 0, 0, 0, 0, 0
		PE.logDirty = true
		PE.hudDirty = true
	end

	function PE.exportLogsJSON()
		local payload = {
			game         = "LinkStartBeta",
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
		return ok and encoded or "{}"
	end

	function PE.saveLogsToFile()
		if type(writefile) ~= "function" then return false, "writefile unavailable" end
		local json = PE.exportLogsJSON()
		local ok, err = pcall(function()
			if type(makefolder) == "function" and type(isfolder) == "function" then
				if not isfolder("Fluffy") then makefolder("Fluffy") end
				if not isfolder("Fluffy/linkstart") then makefolder("Fluffy/linkstart") end
			end
			writefile(LOG_PATH, json)
		end)
		return ok, ok and LOG_PATH or tostring(err)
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

		-- B. ReplicatedStorage.Shared.SkillData (35 weapon skills)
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
									cutAt = tonumber(h.cutAt),
								}
							end
						end
					end
					if #hitList == 0 then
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
						unblockable = sk.unblockable == true or sk.tell == "unblockable",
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

		-- E. ReplicatedStorage.Shared.MobData (77 mobs / 287 attacks)
		local mobData = LS.shared("MobData")
		if type(mobData) == "table" then
			for mobId, m in pairs(mobData) do
				if type(m) == "table" then
					local atks = {}
					local function ingestList(tbl)
						if type(tbl) ~= "table" then return end
						for _, a in pairs(tbl) do
							if type(a) == "table" and type(a.id) == "string" then
								local tell = a.tell
								local isUnblockable = (tell == "unblockable" or tell == "deathblow" or a.unblockable == true or a.parryable == false)
								local kind = tostring(a.kind or "melee")
								local rng = tonumber(a.range) or tonumber(a.maxRange) or tonumber(a.radius) or 10
								local wid = tonumber(a.width) or (tonumber(a.radius) and tonumber(a.radius) * 2) or 8
								local rad = tonumber(a.radius)
								local hitCount = type(a.hits) == "number" and a.hits or (type(a.hits) == "table" and #a.hits) or 1
								local dmg = tonumber(a.damage) or 0
								local nonDamaging = (dmg <= 0 and a.bind == nil and a.feint == nil) or (kind == "call" or kind == "stalks")
								atks[a.id] = {
									id          = a.id,
									kind        = kind,
									damage      = dmg,
									nonDamaging = nonDamaging,
									telegraph   = tonumber(a.telegraph) or 0.7,
									duration    = tonumber(a.duration) or 0,
									interval    = tonumber(a.interval) or 0.3,
									speed       = tonumber(a.speed) or 0,
									walk        = tonumber(a.walk) or 0,
									defScale    = tonumber(m.scale) or 1,
									hits        = hitCount,
									hitsTable   = type(a.hits) == "table" and a.hits or nil,
									blows       = type(a.blows) == "table" and a.blows or nil,
									tell        = tell,
									unblockable = isUnblockable,
									jumpOnly    = a.jumpOnly == true,
									storm       = type(a.storm) == "table" and a.storm or nil,
									relentless  = a.relentless == true,
									noAutoParry = a.noAutoParry == true,
									feint       = a.feint ~= nil,
									feintTarget = type(a.feint) == "string" and a.feint or nil,
									range       = rng,
									width       = wid,
									radius      = rad,
									behind      = a.behind == true,
									atTarget    = a.atTarget == true,
									deathblow   = tonumber(a.deathblow) or nil,
									hold        = tonumber(a.hold) or 0,
									first       = tonumber(a.first) or 0,
									perch       = tonumber(a.perch) or 0,
									diveTime    = tonumber(a.diveTime) or 0,
									hop         = tonumber(a.hop) or 0,
									kicks       = type(a.kicks) == "table" and a.kicks or nil,
									withdraw    = type(a.withdraw) == "table" and a.withdraw or nil,
									top         = tonumber(a.top) or 0,
									swing       = type(a.swing) == "table" and a.swing or nil,
									clipAs      = a.clipAs,
									autoParry   = a.autoParry,
									lateGrace   = tonumber(a.lateGrace) or 0,
									atLeft      = (type(a.at) == "table" and tonumber(a.at.left)) or 0,
									atAhead     = (type(a.at) == "table" and tonumber(a.at.ahead)) or 0,
									blowAt      = type(a.at) == "number" and a.at or nil,
									whirl       = type(a.whirl) == "table" and a.whirl or nil,
									vines       = type(a.vines) == "table" and a.vines or nil,
									hammer      = type(a.hammer) == "table" and a.hammer or nil,
									tempest     = type(a.tempest) == "table" and a.tempest or nil,
									rings       = type(a.rings) == "table" and a.rings or nil,
									snore       = type(a.snore) == "table" and a.snore or nil,
								}
								PE.mobAtkCount = PE.mobAtkCount + 1
							end
						end
					end
					ingestList(m.attacks)
					if type(m.phase) == "table" then ingestList(m.phase.attacks) end
					if type(m.boss) == "table" and type(m.boss.finalPhase) == "table" then
						ingestList(m.boss.finalPhase.attacks)
					end
					PE.mobAttackDb[mobId] = atks
				end
			end
		end

		PE.catalogReady = true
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
			for _, hAt in ipairs(entry.hits) do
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

	local function computeDodgeDir(char, attacker, fixedOriginCF)
		local hrp = getHRP(char)
		if not hrp then return Vector3.new(0, 0, -1) end
		local threatPos = (fixedOriginCF and fixedOriginCF.Position) or (attacker and getActorCF(attacker) and getActorCF(attacker).Position)
		if threatPos then
			local away = Vector3.new(hrp.Position.X - threatPos.X, 0, hrp.Position.Z - threatPos.Z)
			if away.Magnitude > 0.1 then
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
			local dDir = computeDodgeDir(char, item.attacker, item.fixedOriginCF)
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
			blockingActive = true
			lastParryAt = now
			lastParryHitAt = item.hitAt or now
			lastParryAttacker = item.attacker
			lastDefendedAnimId = (item.animId and item.animId ~= "-") and item.animId or nil
			if item.attacker and typeof(item.attacker) == "Instance" then
				lastHandledByAttacker[item.attacker] = now
			end
			blockReleaseAt = math.max(now + holdSec, (item.hitAt or now) + 0.08)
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
				local isDeathblow = (args[5] == true)
				if (not isDeathblow) and S.parry.enabled and S.parry.autoClash and cr then
					local ringData = args[6]
					if type(ringData) == "table" and type(ringData.arcs) == "table" then
						-- Ring QTE Clash: arcs[i] = { passServerTime, halfWindow, width }
						local fromIdx = (isMe1 and type(ringData.from) == "number") and ringData.from or 1
						for i = fromIdx, #ringData.arcs do
							local arc = ringData.arcs[i]
							local passTime = type(arc) == "table" and tonumber(arc[1]) or nil
							if passTime then
								local d = math.max(passTime - Workspace:GetServerTimeNow(), 0.01)
								task.delay(d, function()
									if isAliveEpoch() and activeClash and S.parry.enabled and S.parry.autoClash then
										pcall(cr.FireServer, cr, "ClashPress", Workspace:GetServerTimeNow())
									end
								end)
							end
						end
					elseif type(ringData) == "table" and #ringData > 0 then
						-- Legacy beat array fallback
						for _, bTime in ipairs(ringData) do
							if type(bTime) == "number" then
								local d = math.max(bTime - Workspace:GetServerTimeNow(), 0.01)
								task.delay(d, function()
									if isAliveEpoch() and activeClash and S.parry.enabled and S.parry.autoClash then
										pcall(cr.FireServer, cr, "ClashPress", Workspace:GetServerTimeNow())
									end
								end)
							end
						end
					else
						-- Classic Mash Clash (CombatHUD.ringOn() == false): fire ClashPress every 0.06s until ClashEnd
						local clashDur = math.clamp(tonumber(args[3]) or 4.0, 0.5, 10.0)
						task.spawn(function()
							local endT = os.clock() + clashDur + 0.3
							while isAliveEpoch() and activeClash and S.parry.enabled and S.parry.autoClash and os.clock() < endT do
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
						hitAt       = now + totalWindup,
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
		local parryOpenWindow = math.clamp((cc.parryWindow * 0.42) + leadSec + pingComp, 0.08, pingComp + cc.parryWindow * 0.85)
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
							hitAt       = now + effTtc,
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

-- ============================================================================
-- FLUFFY (LINK START) — 05 TARGET LOCK, AIM ASSIST & OVERLAY
-- ============================================================================
do
	local Players          = game:GetService("Players")
	local RunService       = game:GetService("RunService")
	local Workspace        = game:GetService("Workspace")
	local UserInputService = game:GetService("UserInputService")
	local CoreGui          = game:GetService("CoreGui")
	local LocalPlayer      = Players.LocalPlayer

	local S             = ClientCtx.S
	local isAliveEpoch  = ClientCtx.isAliveEpoch
	local regConn       = ClientCtx.regConn
	local regCleanup    = ClientCtx.regCleanup
	local getChar       = ClientCtx.getChar
	local getHRP        = ClientCtx.getHRP
	local isLocalAlive  = ClientCtx.isLocalAlive
	local getMobCF      = ClientCtx.getMobCF
	local getMobHP      = ClientCtx.getMobHP
	local isMobAlive    = ClientCtx.isMobAlive
	local getMobDisplayName = ClientCtx.getMobDisplayName
	local getAllMobs     = ClientCtx.getAllMobs

	local LockState = {
		target     = nil,
		targetName = "None",
		aimPos     = nil,
		dist       = 0,
		hpPct      = 0,
	}
	ClientCtx.LockState = LockState

	local lockGui, fovFrame, reticleFrame, tracerFrame = nil, nil, nil, nil
	local function ensureLockOverlay()
		if lockGui and lockGui.Parent then return lockGui end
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
		sg.Name = "ClientLockOverlay"
		sg.ResetOnSpawn = false
		sg.IgnoreGuiInset = true
		sg.DisplayOrder = 105
		pcall(function() sg:SetAttribute("FluffyOwner", "LinkStart") end)
		sg.Parent = parent
		lockGui = sg

		fovFrame = Instance.new("Frame")
		fovFrame.AnchorPoint = Vector2.new(0.5, 0.5)
		fovFrame.BackgroundTransparency = 1
		fovFrame.Visible = false
		fovFrame.Parent = sg
		Instance.new("UICorner", fovFrame).CornerRadius = UDim.new(1, 0)
		local fs = Instance.new("UIStroke", fovFrame)
		fs.Thickness = 1.4
		fs.Color = Color3.fromRGB(163, 230, 53)
		fs.Transparency = 0.35

		reticleFrame = Instance.new("Frame")
		reticleFrame.AnchorPoint = Vector2.new(0.5, 0.5)
		reticleFrame.Size = UDim2.fromOffset(10, 10)
		reticleFrame.BackgroundColor3 = Color3.fromRGB(244, 63, 94)
		reticleFrame.BorderSizePixel = 0
		reticleFrame.Visible = false
		reticleFrame.Parent = sg
		Instance.new("UICorner", reticleFrame).CornerRadius = UDim.new(1, 0)

		tracerFrame = Instance.new("Frame")
		tracerFrame.AnchorPoint = Vector2.new(0.5, 0.5)
		tracerFrame.BorderSizePixel = 0
		tracerFrame.BackgroundColor3 = Color3.fromRGB(163, 230, 53)
		tracerFrame.BackgroundTransparency = 0.35
		tracerFrame.Visible = false
		tracerFrame.Parent = sg

		return sg
	end

	regCleanup(function()
		if lockGui then pcall(function() lockGui:Destroy() end) end
	end)

	local function findBestAimTarget()
		local cam = Workspace.CurrentCamera
		local hrp = getHRP()
		if not cam or not hrp then return nil end

		local vpCenter = cam.ViewportSize * 0.5
		local maxFov = tonumber(S.aim.fov) or 240
		local maxDist = tonumber(S.aim.maxDist) or 150
		local mode = S.aim.targetMode or "Mobs"

		local bestTarget, bestAimPos, bestDist, bestHpPct, bestScore = nil, nil, 0, 0, math.huge

		if mode == "Mobs" or mode == "Both" then
			for _, h in ipairs(getAllMobs(maxDist)) do
				if isMobAlive(h) then
					local cf = getMobCF(h)
					if cf then
						local p = cf.Position + Vector3.new(0, 1.5, 0)
						local sp, onScr = cam:WorldToViewportPoint(p)
						if onScr and sp.Z > 0 then
							local fovD = (Vector2.new(sp.X, sp.Y) - vpCenter).Magnitude
							local wD = (p - hrp.Position).Magnitude
							if fovD <= maxFov and wD <= maxDist then
								local sc = fovD + wD * 0.35
								if sc < bestScore then
									local hp, maxHp = getMobHP(h)
									bestTarget = h
									bestAimPos = p
									bestDist = wD
									bestHpPct = (maxHp > 0) and math.clamp(hp / maxHp * 100, 0, 100) or 100
									bestScore = sc
								end
							end
						end
					end
				end
			end
		end

		if mode == "Players" or mode == "Both" then
			for _, pl in ipairs(Players:GetPlayers()) do
				if pl ~= LocalPlayer and pl.Character then
					local ph = pl.Character:FindFirstChild("HumanoidRootPart")
					local phum = pl.Character:FindFirstChildOfClass("Humanoid")
					if ph and phum and phum.Health > 0 then
						local p = ph.Position + Vector3.new(0, 1.2, 0)
						local sp, onScr = cam:WorldToViewportPoint(p)
						if onScr and sp.Z > 0 then
							local fovD = (Vector2.new(sp.X, sp.Y) - vpCenter).Magnitude
							local wD = (p - hrp.Position).Magnitude
							if fovD <= maxFov and wD <= maxDist then
								local sc = fovD + wD * 0.35
								if sc < bestScore then
									bestTarget = pl.Character
									bestAimPos = p
									bestDist = wD
									bestHpPct = math.clamp(phum.Health / math.max(phum.MaxHealth, 1) * 100, 0, 100)
									bestScore = sc
								end
							end
						end
					end
				end
			end
		end

		return bestTarget, bestAimPos, bestDist, bestHpPct
	end

	regConn(RunService.RenderStepped:Connect(function()
		if not isAliveEpoch() then return end
		local cam = Workspace.CurrentCamera
		if not cam then return end

		if S.aim.showFov or S.aim.showReticle or S.aim.showTracer then
			ensureLockOverlay()
		end

		if fovFrame then
			if S.aim.enabled and S.aim.showFov then
				local d = (tonumber(S.aim.fov) or 240) * 2
				fovFrame.Size = UDim2.fromOffset(d, d)
				fovFrame.Position = UDim2.fromOffset(cam.ViewportSize.X * 0.5, cam.ViewportSize.Y * 0.5)
				fovFrame.Visible = true
			else
				fovFrame.Visible = false
			end
		end

		if not S.aim.enabled or not isLocalAlive() then
			LockState.target = nil
			LockState.targetName = "None"
			LockState.aimPos = nil
			if reticleFrame then reticleFrame.Visible = false end
			if tracerFrame then tracerFrame.Visible = false end
			return
		end

		local t, aimPos, dist, hpPct = findBestAimTarget()
		LockState.target = t
		LockState.aimPos = aimPos
		LockState.dist = dist or 0
		LockState.hpPct = hpPct or 0
		LockState.targetName = t and getMobDisplayName(t) or "None"

		if t and aimPos then
			local aimMode = S.aim.aimMode or "Camera + Face"
			local smooth = math.clamp(tonumber(S.aim.smoothness) or 0.35, 0.05, 1)

			if aimMode == "Camera + Face" or aimMode == "Camera Lock" then
				local goalCF = CFrame.lookAt(cam.CFrame.Position, aimPos)
				cam.CFrame = cam.CFrame:Lerp(goalCF, smooth)
			end
			if aimMode == "Camera + Face" or aimMode == "Face Target" then
				local ch = getChar()
				local hrp = getHRP(ch)
				if ch and hrp then
					local flat = Vector3.new(aimPos.X - hrp.Position.X, 0, aimPos.Z - hrp.Position.Z)
					if flat.Magnitude > 0.2 then
						hrp.CFrame = CFrame.lookAt(hrp.Position, hrp.Position + flat.Unit)
					end
				end
			end

			local sp, onScr = cam:WorldToViewportPoint(aimPos)
			if reticleFrame then
				if S.aim.showReticle and onScr and sp.Z > 0 then
					reticleFrame.Position = UDim2.fromOffset(sp.X, sp.Y)
					reticleFrame.Visible = true
				else
					reticleFrame.Visible = false
				end
			end
			if tracerFrame then
				if S.aim.showTracer and onScr and sp.Z > 0 then
					local p1 = Vector2.new(cam.ViewportSize.X * 0.5, cam.ViewportSize.Y)
					local p2 = Vector2.new(sp.X, sp.Y)
					local mid = (p1 + p2) * 0.5
					local diff = p2 - p1
					tracerFrame.Size = UDim2.fromOffset(diff.Magnitude, 2)
					tracerFrame.Position = UDim2.fromOffset(mid.X, mid.Y)
					tracerFrame.Rotation = math.deg(math.atan2(diff.Y, diff.X))
					tracerFrame.Visible = true
				else
					tracerFrame.Visible = false
				end
			end
		else
			if reticleFrame then reticleFrame.Visible = false end
			if tracerFrame then tracerFrame.Visible = false end
		end
	end))
end

-- ============================================================================
-- FLUFFY (LINK START) — 06 AUTO QUEST RUNNER & SMART DIALOGUE AUTOMATION
-- ============================================================================
do (function()
	local Players           = game:GetService("Players")
	local RunService        = game:GetService("RunService")
	local Workspace         = game:GetService("Workspace")
	local CollectionService = game:GetService("CollectionService")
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

	local function getQuestFloor(qs, qId, def)
		if qs and type(qs.floorOf) == "function" then
			local ok, fl = pcall(qs.floorOf, qId)
			if ok and type(fl) == "number" then return fl end
		end
		return (def and tonumber(def.floor)) or 1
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

	local function findVillagerNPC(npcId)
		if type(npcId) ~= "string" or npcId == "" then return nil end
		local cv = Workspace:FindFirstChild("ClientVillagers")
		if cv then
			local m = cv:FindFirstChild(npcId)
			if m then return m end
			for _, c in ipairs(cv:GetChildren()) do
				if c:GetAttribute("NPCId") == npcId then return c end
			end
		end
		local fg = Workspace:FindFirstChild("Fighters")
		if fg then
			local m = fg:FindFirstChild(npcId)
			if m then return m end
		end
		for _, inst in ipairs(CollectionService:GetTagged("NPC")) do
			if inst.Name == npcId or inst:GetAttribute("NPCId") == npcId then
				return inst
			end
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
		-- Fallback: resolve static spot/node position from Shared.VillagerData (supports both v.home and v.day schedules!)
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
											if p then return CFrame.new(p) end
										end
										if type(seg.spots) == "table" then
											for _, spName in ipairs(seg.spots) do
												local p = resolveSpotPos(town, spName)
												if p then return CFrame.new(p) end
											end
										end
									end
								end
							end
							-- 2) Fallback to v.home
							if type(v.home) == "string" then
								local p = resolveSpotPos(town, v.home)
								if p then return CFrame.new(p) end
							end
						end
					end
				end
			end
		end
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

		-- Priority 1: CompleteQuest (offset by qCount!)
		if S.quest.autoTurnIn or S.quest.enabled or S.level.enabled then
			for i, r in ipairs(responses) do
				if type(r) == "table" and r.action == "CompleteQuest" then
					if not wantQ or r.quest == wantQ then return qCount + i end
				end
			end
			if not wantQ then
				for i, r in ipairs(responses) do
					if type(r) == "table" and r.action == "CompleteQuest" then return qCount + i end
				end
			end
		end
		-- Priority 2: StartQuest (when desiredQuestId is set, ONLY accept that exact quest!)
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
		-- Priority 3: Advance dialogue / Talk / Deliver objective (skip shop/smith/bank/bazaar menus during quests)
		local UI_ACTIONS = { OpenShop = true, OpenSmith = true, OpenBank = true, OpenBazaar = true }
		for i, r in ipairs(responses) do
			if type(r) == "table" and not UI_ACTIONS[r.action] and (r.action == "Talk" or r.action == "Deliver" or r.action == "PickUp" or not isClosingChoice(r)) then
				return qCount + i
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
			if node == "End" then
				QR.dialogueEndedAt = os.clock()
				return
			end
			local now = os.clock()
			local scriptInitiated = (QR.desiredAction ~= nil) or ((S.quest.enabled or S.level.enabled) and (now - (QR.lastTalkAt or 0)) <= 4.5)
			if not (scriptInitiated or S.quest.autoDialogue) then
				-- Manual NPC interaction by the user: never hijack or close their dialogue!
				return
			end
			QR.lastDialogueAt = now
			task.delay(0.18, function()
				if not isAliveEpoch() then return end
				local idx = pickDialogueChoice(npc, node, opts, questList)
				if idx then
					pcall(qr.FireServer, qr, "Choose", npc, node, idx)
				elseif scriptInitiated then
					pcall(qr.FireServer, qr, "Close")
				end
			end)
		end))
	end)

	-- Computes an unobstructed, grounded radial standoff CFrame toward `fromPos` (default fallback = +Z)
	-- so rotated forges and cliffside ore veins never send the player into a wall or rock behind them.
	local function findOpenApproachCF(targetPos, fromPos, standoff)
		local r = tonumber(standoff) or 4.0
		local flat = fromPos and Vector3.new(fromPos.X - targetPos.X, 0, fromPos.Z - targetPos.Z) or Vector3.zero
		local baseAng = (flat.Magnitude > 0.2) and math.atan2(flat.Z, flat.X) or (math.pi * 0.5)
		local rp = RaycastParams.new()
		rp.FilterType = Enum.RaycastFilterType.Exclude
		local ex = {}
		local ch = getChar()
		if ch then table.insert(ex, ch) end
		rp.FilterDescendantsInstances = ex

		for _, off in ipairs({ 0, 0.65, -0.65, 1.3, -1.3, 2.1, -2.1, 3.14 }) do
			local ang = baseAng + off
			local cx = targetPos.X + math.cos(ang) * r
			local cz = targetPos.Z + math.sin(ang) * r
			local gHit = Workspace:Raycast(Vector3.new(cx, targetPos.Y + 6.0, cz), Vector3.new(0, -14.0, 0), rp)
			if gHit and gHit.Material ~= Enum.Material.Water and math.abs(gHit.Position.Y - targetPos.Y) <= 5.5 then
				local cand = Vector3.new(cx, gHit.Position.Y + 2.75, cz)
				local wallHit = Workspace:Raycast(cand + Vector3.new(0, 0.5, 0), Vector3.new(targetPos.X - cx, 0, targetPos.Z - cz), rp)
				local blocked = false
				if wallHit and wallHit.Instance and wallHit.Instance:IsA("BasePart") and wallHit.Instance.CanCollide then
					local sz = wallHit.Instance.Size
					if math.min(sz.X, sz.Z) >= 7.0 and sz.Y >= 7.5 then
						blocked = true
					end
				end
				if not blocked then
					return CFrame.new(cand)
				end
			end
		end
		return CFrame.new(targetPos.X + math.cos(baseAng) * r, targetPos.Y + 2.0, targetPos.Z + math.sin(baseAng) * r)
	end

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
				local curH = getHRP()
				if curH and (cf.Position - curH.Position).Magnitude <= 10.0 then
					return true
				end
				-- Once the live NPC streams into ClientVillagers and is close, break early to lock onto live model
				local liveM = findVillagerNPC(npcId)
				if liveM and liveM:IsA("PVInstance") and curH and (liveM:GetPivot().Position - curH.Position).Magnitude <= 11.0 then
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
					if (not isAliveEpoch()) or isGuardPaused() or (type(abortFn) == "function" and abortFn()) then
						return true
					end
					local curH = getHRP()
					return curH ~= nil and (cf.Position - curH.Position).Magnitude <= 10.0
				end)
			end
		end
		hrp = getHRP()
		if cf and hrp and (cf.Position - hrp.Position).Magnitude <= 18 then
			local talkStartedAt = os.clock()
			QR.lastTalkAt = talkStartedAt
			pcall(qr.FireServer, qr, "Talk", npcId)
			-- Wait for server Dialogue nodes + 0.18s choice steps to finish before returning
			-- so talkWithFailGuard does not falsely count 0ms latency as a quest failure.
			local waitUntil = talkStartedAt + 2.6
			while os.clock() < waitUntil and isAliveEpoch() do
				if isGuardPaused() or (type(abortFn) == "function" and abortFn()) then break end
				if (QR.dialogueEndedAt or 0) >= talkStartedAt then
					task.wait(0.12)
					break
				end
				local nowT = os.clock()
				local waitingFirst = (nowT - talkStartedAt) < 0.65 and (QR.lastDialogueAt or 0) < talkStartedAt
				local activeDlg = (nowT - (QR.lastDialogueAt or 0)) < 0.85
				if not waitingFirst and not activeDlg then break end
				task.wait(0.15)
			end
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

	local function findMobById(mobId, includeLurking)
		local hrp = getHRP()
		if not hrp or type(mobId) ~= "string" then return nil end
		local mobs = getAllMobs(nil, includeLurking)
		local evalIso = ClientCtx.evaluateMobIsolation
		local prefer1v1 = (S.farm.prefer1v1 ~= false) and type(evalIso) == "function"
		local myUid = LocalPlayer and LocalPlayer.UserId or 0
		local best, bestScore = nil, math.huge
		for _, h in ipairs(mobs) do
			if getMobId(h) == mobId then
				local cf = getMobCF(h)
				if cf then
					local d = (cf.Position - hrp.Position).Magnitude
					local isLurk = (h:GetAttribute("Lurking") == true or h:GetAttribute("Burrowed") == true)
					local hp = ClientCtx.getMobHP(h)
					local maxHp = tonumber(h:GetAttribute("MaxHealth")) or tonumber(h:GetAttribute("MaxHP")) or 0
					local hpPct = (maxHp > 0 and hp > 0) and math.clamp(hp / maxHp, 0, 1) or 1
					local score = d + (isLurk and 60 or 0)
					if prefer1v1 and not isBossModel(h) then
						local engaged = (h:GetAttribute("LastHitBy") == myUid) or (hpPct < 0.98)
						if engaged and d <= 34 then
							score = d - 55 - (1 - hpPct) * 50
						else
							score = score + evalIso(h, mobs, hrp.Position).penalty
						end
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

	-- Background tracker & nearby turn-in (even when full Auto Quest is off)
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
						if S.quest.autoTurnIn and not S.quest.enabled and not isGuardPaused() and isLocalAlive() then
							local qd = LS.shared("QuestData")
							local def = qd and qd[qId]
							local giver = def and (def.turnIn or def.giver)
							if type(giver) == "string" then
								local m = findVillagerNPC(giver)
								local hrp = getHRP()
								if m and hrp and (m:GetPivot().Position - hrp.Position).Magnitude <= 14 then
									local rem = LS.getRemotes()
									if rem and rem.QuestRequest then
										QR.desiredQuestId = qId
										pcall(rem.QuestRequest.FireServer, rem.QuestRequest, "Talk", giver)
										task.wait(0.8)
									end
								end
							end
						end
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
					local mob = findMobById(obj.mob, true)
					if mob and isMobAlive(mob, true) then
						local combat = ClientCtx.Combat
						if combat and type(combat.engageTargetStep) == "function" then
							combat.engageTargetStep(mob, dt, function() return S.quest.enabled == true end, true)
						end
						RunService.Heartbeat:Wait()
						return
					else
						local zcf, zName = getSpawnZoneForMob(obj.mob)
						local hrp = getHRP()
						if zcf and hrp and (hrp.Position - zcf.Position).Magnitude > 24 and not isMoveActive() then
							QR.status = "Gliding -> " .. tostring(zName or obj.mob)
							moveToCFrame(zcf + Vector3.new(0, 3.5, 0), nil, function()
								return (not S.quest.enabled) or isGuardPaused() or (findMobById(obj.mob, true) ~= nil)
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
					local pos = parseVec3(obj.at)
					local hrp = getHRP()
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
							moveToCFrame(findOpenApproachCF(np, hrp.Position, 3.8), nil, function()
								return (not S.quest.enabled) or isGuardPaused() or (node:GetAttribute("Depleted") == true)
							end)
						end
						local rem = LS.getRemotes()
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
	-- High-risk mobs (Bears hit hard / summon adds / grab) always skipped during Auto Leveling
	local SKIP_DANGEROUS_LEVEL_MOBS = {
		ForestBear  = true,
		MotherBear  = true,
		GrizzlyBear = true,
		BlackBear   = true,
	}
	-- Steep-slope mobs (MountainRam) allowed ONLY when required by Main Quest chain (BigGame); skipped for all repeatables/collect/grind
	local SKIP_NONMAIN_LEVEL_MOBS = {
		MountainRam = true,
	}

	local function resolveCollectQuestMob(itemId, myLevel)
		local droppers = getItemDropMobs(itemId)
		if type(droppers) ~= "table" or #droppers == 0 then return nil end
		local md = LS.shared("MobData") or {}
		local maxLvl = myLevel + (tonumber(S.level.maxMobDelta) or 1)
		local bestMobId, bestScore = nil, -1
		for _, dr in ipairs(droppers) do
			local mInfo = md[dr.mobId]
			local mLvl = (mInfo and tonumber(mInfo.level)) or 1
			local isBoss = mInfo and (mInfo.boss == true or type(mInfo.boss) == "table" or mInfo.miniboss == true)
			if (not SKIP_DANGEROUS_LEVEL_MOBS[dr.mobId]) and (not SKIP_NONMAIN_LEVEL_MOBS[dr.mobId]) and mLvl <= maxLvl and ((not isBoss) or S.level.includeBosses) then
				local hasHere = (getSpawnZoneForMob(dr.mobId) ~= nil) or (findMobById(dr.mobId) ~= nil)
				if hasHere then
					local score = dr.chance * 100 + mLvl
					if score > bestScore then
						bestScore = score
						bestMobId = dr.mobId
					end
				end
			end
		end
		return bestMobId
	end

	local function isMobBlacklisted(mob, now)
		if not mob then return true end
		local exp = LV.mobBlacklist[mob]
		if exp and now < exp then return true end
		if exp then LV.mobBlacklist[mob] = nil end
		return false
	end

	local function findFreshMobById(mobId, now, includeLurking)
		local hrp = getHRP()
		if not hrp or type(mobId) ~= "string" then return nil end
		local allMobs = getAllMobs(nil, includeLurking)
		local evalIso = ClientCtx.evaluateMobIsolation
		local prefer1v1 = (S.farm.prefer1v1 ~= false) and type(evalIso) == "function"
		local myUid = LocalPlayer and LocalPlayer.UserId or 0

		-- Target stickiness: stay locked on current target until it dies (prevents dropping 16 HP mobs & pulling 3v1!)
		-- Exception in 1v1 mode: if another same-id attacker within 16 studs is nearly dead (<65% of current HP), finish it first!
		local cur = LV.stuckMob
		if cur and isMobAlive(cur, includeLurking) and getMobId(cur) == mobId and not isMobBlacklisted(cur, now) then
			if not (S.farm.skipShelled and cur:GetAttribute("Shelled") == true) then
				local curCF = getMobCF(cur)
				if curCF and (curCF.Position - hrp.Position).Magnitude <= 80 then
					if prefer1v1 and not isBossModel(cur) then
						local curHp = ClientCtx.getMobHP(cur)
						local bestFin, bestFinHp = nil, curHp * 0.65
						for _, h in ipairs(allMobs) do
							if h ~= cur and getMobId(h) == mobId and not isMobBlacklisted(h, now) then
								local hcf = getMobCF(h)
								if hcf and (hcf.Position - hrp.Position).Magnitude <= 16 then
									local ohp = ClientCtx.getMobHP(h)
									local oMax = tonumber(h:GetAttribute("MaxHealth")) or tonumber(h:GetAttribute("MaxHP")) or 0
									if ohp > 0 and oMax > 0 and ohp < (oMax * 0.55) and ohp < bestFinHp then
										bestFin = h
										bestFinHp = ohp
									end
								end
							end
						end
						if bestFin then return bestFin end
					end
					return cur
				end
			end
		end
		local best, bestScore = nil, math.huge
		for _, h in ipairs(allMobs) do
			if getMobId(h) == mobId and not isMobBlacklisted(h, now) then
				if not (S.farm.skipShelled and h:GetAttribute("Shelled") == true) then
					local cf = getMobCF(h)
					if cf then
						local d = (cf.Position - hrp.Position).Magnitude
						-- Strongly prefer finishing already-damaged nearby awake mobs; otherwise prefer isolated 1v1 edge mobs
						local hp = ClientCtx.getMobHP(h)
						local maxHp = tonumber(h:GetAttribute("MaxHealth")) or tonumber(h:GetAttribute("MaxHP")) or 0
						local hpPct = (maxHp > 0 and hp > 0) and math.clamp(hp / maxHp, 0, 1) or 1
						local isLurk = (h:GetAttribute("Lurking") == true or h:GetAttribute("Burrowed") == true)
						local score = d + (d <= 45 and (hpPct * 35) or 0) + (isLurk and 60 or 0)
						if prefer1v1 and not isBossModel(h) then
							local engaged = (h:GetAttribute("LastHitBy") == myUid) or (hpPct < 0.98)
							if engaged and d <= 34 then
								score = d - 55 - (1 - hpPct) * 50
							else
								score = score + evalIso(h, allMobs, hrp.Position).penalty
							end
						end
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
			ClientCtx.Combat.engageTargetStep(mob, dt, function() return S.level.enabled == true end, allowLurking)
		end
		return true
	end

	-- Built-in: Auto-equip strictly stronger usable weapon & armor drops from InventoryState
	local function tryAutoEquipBetterGear(now, myLevel, force)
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
			if type(def) == "table" and type(def.slot) == "string" and def.slot ~= "Shield" then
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

		if bestUpgradeItem and bestUpgradeDef then
			pcall(rem.InventoryRequest.FireServer, rem.InventoryRequest, "Equip", bestUpgradeItem.uid)
			notify("Auto Leveling", "Equipped better " .. tostring(bestUpgradeSlot) .. ": " .. tostring(bestUpgradeDef.name or bestUpgradeItem.id), 3)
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
			local hrp = getHRP()
			local myPos = hrp and hrp.Position or Vector3.zero
			local bestSafeId, bestSafeCF, bestSafeD = nil, nil, math.huge
			local bestAnyId, bestAnyCF, bestAnyD = nil, nil, math.huge

			for townName, town in pairs(vd) do
				if type(town) == "table" and type(town.villagers) == "table" then
					local fl = tonumber(town.floor) or 1
					if fl == curFloor then
						local isOutlaw = tostring(townName):lower():find("outlaw", 1, true) ~= nil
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
					local curH = getHRP()
					if curH and (cf.Position - curH.Position).Magnitude <= 10.0 then
						return true
					end
					local liveM = findVillagerNPC(npcId)
					if liveM and liveM:IsA("PVInstance") and curH and (liveM:GetPivot().Position - curH.Position).Magnitude <= 11.0 then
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
						if (not isAliveEpoch()) or isGuardPaused() or (type(abortFn) == "function" and abortFn()) then
							return true
						end
						local curH = getHRP()
						return curH ~= nil and (cf.Position - curH.Position).Magnitude <= 10.0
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

		GearMaint.countInvItem = countInvItem
		GearMaint.findNearestForge = findNearestForge
		GearMaint.glideToNPC = glideToNPC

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

			-- Stream forge if needed by gliding to giverNpc or Blacksmith
			local forge, forgeCF = findNearestForge()
			if not (forge and forgeCF) then
				local streamNpc = (type(giverNpc) == "string" and getNPCCFrame(giverNpc)) and giverNpc or "Blacksmith"
				if getNPCCFrame(streamNpc) then
					glideToNPC(streamNpc, abortFn)
					task.wait(0.25)
					forge, forgeCF = findNearestForge()
				end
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
			local fdata = LS.shared("ForgeData")
			local barCF = nil
			if hrp and fdata and type(fdata.barFor) == "function" then
				local okB, b = pcall(fdata.barFor, forge, hrp.Position)
				if okB and typeof(b) == "CFrame" then barCF = b end
			end
			if hrp and (forgeCF.Position - hrp.Position).Magnitude > 10 then
				local approachCF = barCF or findOpenApproachCF(forgeCF.Position, hrp.Position, 4.5)
				moveToCFrame(approachCF, nil, abortFn)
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
			if not barCF and fdata and type(fdata.barFor) == "function" then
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
			if now < (LV.upgradeFailUntil or 0) then return false end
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
				local fdata = LS.shared("ForgeData")
				local barCF = nil
				if hrp and fdata and type(fdata.barFor) == "function" then
					local okB, b = pcall(fdata.barFor, cand.forge, hrp.Position)
					if okB and typeof(b) == "CFrame" then barCF = b end
				end
				if hrp and (cand.forgeCF.Position - hrp.Position).Magnitude > 10 then
					moveToCFrame(barCF or findOpenApproachCF(cand.forgeCF.Position, hrp.Position, 4.5), nil, abortFn)
				end
				hrp = getHRP()
				if not hrp or (cand.forgeCF.Position - hrp.Position).Magnitude > 16 then
					LV.upgradeFailUntil = os.clock() + 30
					return false
				end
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
					notify("Auto Upgrade", "Crafted & equipped " .. tostring(cand.def.name or cand.itemId), 3.5)
					return true
				end
				LV.upgradeFailUntil = os.clock() + 45
				return false
			elseif cand.mode == "buy" and rem.InventoryRequest then
				LV.status = "Auto Buy Weapon"
				LV.targetText = ("%s (%d Col)"):format(tostring(cand.def.name or cand.itemId), cand.price)
				if not glideToNPC(cand.npcId, abortFn) then
					LV.upgradeFailUntil = os.clock() + 30
					return false
				end
				pcall(rem.InventoryRequest.FireServer, rem.InventoryRequest, "Buy", cand.shopId, cand.itemId)
				local deadline = os.clock() + 2.2
				while os.clock() < deadline and isAliveEpoch() and S.level.enabled do
					if hasItemIdInInv(inv, cand.itemId) then break end
					task.wait(0.15)
				end
				-- Fallback: if server requires opening shop dialogue first, talk + OpenShop + retry once
				if not hasItemIdInInv(inv, cand.itemId) and rem.QuestRequest then
					QR.desiredAction = "OpenShop"
					pcall(rem.QuestRequest.FireServer, rem.QuestRequest, "Talk", cand.npcId)
					task.wait(0.65)
					QR.desiredAction = nil
					pcall(rem.InventoryRequest.FireServer, rem.InventoryRequest, "Buy", cand.shopId, cand.itemId)
					local d2 = os.clock() + 2.0
					while os.clock() < d2 and isAliveEpoch() and S.level.enabled do
						if hasItemIdInInv(inv, cand.itemId) then break end
						task.wait(0.15)
					end
					pcall(rem.QuestRequest.FireServer, rem.QuestRequest, "Close")
				end
				if hasItemIdInInv(inv, cand.itemId) then
					tryAutoEquipBetterGear(os.clock(), myLevel, true)
					local eqWait = os.clock() + 1.2
					while os.clock() < eqWait and isAliveEpoch() do
						local curEq = getEquippedWeapon()
						if curEq and curEq.item.id == cand.itemId then break end
						task.wait(0.08)
					end
					notify("Auto Upgrade", ("Bought & equipped %s (%d Col)"):format(tostring(cand.def.name or cand.itemId), cand.price), 3.5)
					return true
				end
				LV.upgradeFailUntil = os.clock() + 45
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
		}

		local function buildQuestKeepSet()
			local keep = {}
			local qs = LS.ps("QuestState")
			local qd = LS.shared("QuestData")
			if qs and type(qs.quests) == "table" and type(qd) == "table" then
				for qId, q in pairs(qs.quests) do
					if type(q) == "table" and (q.state == "active" or q.state == "ready" or q.state == "available") then
						local def = qd[qId]
						if type(def) == "table" and type(def.objectives) == "table" then
							for _, o in ipairs(def.objectives) do
								if type(o) == "table" and type(o.item) == "string" and o.item ~= "" then
									keep[o.item] = true
								end
							end
						end
					end
				end
			end
			return keep
		end

		local function isRawFishItem(itemId, def)
			if type(def) == "table" and (def.kind == "Fish" or def.fish == true or def.cookable == true) then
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
			if NEVER_SELL_IDS[itemId] then return true end
			local low = tostring(itemId or ""):lower()
			if low:find("ore", 1, true) or low:find("ingot", 1, true) or low:find("crystal", 1, true)
				or low:find("potion", 1, true) or low:find("shard", 1, true) or low:find("essence", 1, true)
				or low:find("scroll", 1, true) or low:find("key", 1, true) or low:find("recipe", 1, true)
				or low:find("blueprint", 1, true) or low:find("pickaxe", 1, true) or low:find("rod", 1, true) then
				return true
			end
			if type(def) == "table" then
				local k = tostring(def.kind or "")
				if k == "Tool" or k == "Armor" or k == "Accessory" or k == "Potion" or k == "Crystal" or k == "Key" then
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

		function GearMaint.getSafeSellables(inv, allowRawFish)
			local list = {}
			local totalEst = 0
			local idata = LS.shared("ItemData")
			if not (inv and type(inv.items) == "table" and idata and type(idata.Items) == "table") then
				return list, 0
			end
			local equipMap = type(inv.equipment) == "table" and inv.equipment or {}
			local questKeep = buildQuestKeepSet()

			for _, item in ipairs(inv.items) do
				if type(item) == "table" and type(item.id) == "string" and item.uid ~= nil then
					local def = idata.Items[item.id]
					if type(def) == "table" and not questKeep[item.id] then
						local isEq = (type(inv.isEquipped) == "function" and select(2, pcall(inv.isEquipped, item.uid)) == true)
						if not isEq and type(def.slot) == "string" and equipMap[def.slot] == item.uid then
							isEq = true
						end
						if not isEq and not isProtectedMaterial(item.id, def) then
							local rawFish = isRawFishItem(item.id, def)
							if (not rawFish) or allowRawFish then
								local unitVal = tonumber(def.sell) or tonumber(def.sellPrice) or math.floor((tonumber(def.value) or tonumber(def.price) or 0) * 0.5)
								local cnt = math.max(1, tonumber(item.count) or tonumber(item.qty) or 1)
								if unitVal > 0 then
									local stackVal = unitVal * cnt
									totalEst = totalEst + stackVal
									list[#list + 1] = {
										item = item,
										def = def,
										count = cnt,
										unitVal = unitVal,
										stackVal = stackVal,
										isRawFish = rawFish,
									}
								end
							end
						end
					end
				end
			end

			table.sort(list, function(a, b)
				if a.isRawFish ~= b.isRawFish then
					return (not a.isRawFish)
				end
				return a.stackVal > b.stackVal
			end)
			return list, totalEst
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

			local list, estJunk = GearMaint.getSafeSellables(inv, false)
			if (curCol + estJunk) < targetCol then
				list = GearMaint.getSafeSellables(inv, true)
			end
			if #list == 0 then
				return false, curCol
			end

			LV.status = "Auto Sell Junk"
			local startCol = curCol
			local soldStacks = 0
			local shopOpened = false

			local function hasUid(uid)
				if not (inv and type(inv.items) == "table") then return false end
				for _, it in ipairs(inv.items) do
					if type(it) == "table" and it.uid == uid then return true end
				end
				return false
			end

			for _, entry in ipairs(list) do
				curCol = tonumber(LocalPlayer:GetAttribute("Col")) or 0
				if curCol >= targetCol then break end
				if (not isAliveEpoch()) or (not S.level.enabled) or (type(abortFn) == "function" and abortFn()) then
					break
				end
				if hasUid(entry.item.uid) then
					LV.targetText = ("%s x%d (+%d Col)"):format(tostring(entry.def.name or entry.item.id), entry.count, entry.stackVal)
					local beforeCol = curCol
					local function sendSell()
						if entry.count > 1 then
							pcall(rem.InventoryRequest.FireServer, rem.InventoryRequest, "Sell", shopId, entry.item.uid, "All")
						else
							pcall(rem.InventoryRequest.FireServer, rem.InventoryRequest, "Sell", shopId, entry.item.uid)
						end
					end
					sendSell()
					local d1 = os.clock() + 1.2
					while os.clock() < d1 and isAliveEpoch() and S.level.enabled do
						if (tonumber(LocalPlayer:GetAttribute("Col")) or 0) > beforeCol or (not hasUid(entry.item.uid)) then
							break
						end
						task.wait(0.12)
					end
					if (tonumber(LocalPlayer:GetAttribute("Col")) or 0) <= beforeCol and hasUid(entry.item.uid) and (not shopOpened) and rem.QuestRequest and npcId then
						QR.desiredAction = "OpenShop"
						pcall(rem.QuestRequest.FireServer, rem.QuestRequest, "Talk", npcId)
						task.wait(0.65)
						QR.desiredAction = nil
						shopOpened = true
						sendSell()
						local d2 = os.clock() + 1.4
						while os.clock() < d2 and isAliveEpoch() and S.level.enabled do
							if (tonumber(LocalPlayer:GetAttribute("Col")) or 0) > beforeCol or (not hasUid(entry.item.uid)) then
								break
							end
							task.wait(0.12)
						end
					end
					if (tonumber(LocalPlayer:GetAttribute("Col")) or 0) > beforeCol or (not hasUid(entry.item.uid)) then
						soldStacks = soldStacks + 1
						task.wait(0.12)
					end
				end
			end

			if shopOpened and rem.QuestRequest then
				pcall(rem.QuestRequest.FireServer, rem.QuestRequest, "Close")
			end

			local finalCol = tonumber(LocalPlayer:GetAttribute("Col")) or 0
			local earned = math.max(0, finalCol - startCol)
			if soldStacks > 0 then
				LV.lastSellAt = os.clock()
				notify("Auto Sell", ("Sold %d junk stacks (+%d Col)"):format(soldStacks, earned), 3.0)
			end
			return earned > 0, finalCol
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
			if now < (LV.potBuyFailUntil or 0) or (now - (LV.lastPotBuyAt or 0)) < 10.0 then
				return false
			end
			if ClientCtx.isPlayerInCombat and ClientCtx.isPlayerInCombat() then
				return false
			end
			local inv = LS.ps("InventoryState")
			local rem = LS.getRemotes()
			if not (inv and rem and rem.InventoryRequest) then
				return false
			end

			local curPots = countHealingPotions(inv)
			local TARGET_POTS = 5
			if curPots >= 2 then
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
				local _, estTotal = GearMaint.getSafeSellables(inv, true)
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
			if col < desiredCol then
				_, col = GearMaint.sellAtShop(shopId, npcId, desiredCol, abortFn)
			end

			local canBuy = math.min(needPots, math.floor(col / price))
			if canBuy <= 0 then
				LV.potBuyFailUntil = os.clock() + 45
				return false
			end

			LV.status = "Auto Restock"
			local bought = 0
			local shopOpened = false
			for i = 1, canBuy do
				if (not isAliveEpoch()) or (not S.level.enabled) or isGuardPaused() then break end
				local before = countHealingPotions(inv)
				LV.targetText = ("Buying Potion %d/%d (%d Col)"):format(i, canBuy, price)
				pcall(rem.InventoryRequest.FireServer, rem.InventoryRequest, "Buy", shopId, "HealingPotion")
				local d1 = os.clock() + 1.4
				while os.clock() < d1 and isAliveEpoch() and S.level.enabled do
					if countHealingPotions(inv) > before then break end
					task.wait(0.12)
				end
				if countHealingPotions(inv) <= before and (not shopOpened) and rem.QuestRequest then
					QR.desiredAction = "OpenShop"
					pcall(rem.QuestRequest.FireServer, rem.QuestRequest, "Talk", npcId)
					task.wait(0.65)
					QR.desiredAction = nil
					shopOpened = true
					pcall(rem.InventoryRequest.FireServer, rem.InventoryRequest, "Buy", shopId, "HealingPotion")
					local d2 = os.clock() + 1.5
					while os.clock() < d2 and isAliveEpoch() and S.level.enabled do
						if countHealingPotions(inv) > before then break end
						task.wait(0.12)
					end
				end
				if countHealingPotions(inv) > before then
					bought = bought + 1
					task.wait(0.16)
				else
					break
				end
			end

			if shopOpened and rem.QuestRequest then
				pcall(rem.QuestRequest.FireServer, rem.QuestRequest, "Close")
			end

			if bought > 0 then
				notify("Auto Restock", ("Bought %dx Healing Potion (stock: %d)"):format(bought, countHealingPotions(inv)), 3.5)
				return true
			end
			LV.potBuyFailUntil = os.clock() + 45
			return false
		end

		function GearMaint.tryRepairWeapon(now)
			if now < (LV.repairFailUntil or 0) or (now - (LV.lastRepairAt or 0)) < 8.0 then
				return false
			end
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
			if col < cost then
				local inv = LS.ps("InventoryState")
				local _, estTotal = GearMaint.getSafeSellables(inv, true)
				if (col + estTotal) < cost then
					LV.repairFailUntil = now + 45
					return false
				end
				local shopNpcId, _, shopNpcDef = findNearestFloorNPC(function(_, nDef)
					return type(nDef.shop) == "string"
				end)
				if not (shopNpcId and shopNpcDef) then return false end
				if not glideToNPC(shopNpcId, abortFn) then
					LV.repairFailUntil = os.clock() + 30
					return false
				end
				_, col = GearMaint.sellAtShop(shopNpcDef.shop, shopNpcId, cost, abortFn)
				if col < cost then
					LV.repairFailUntil = os.clock() + 45
					return false
				end
			end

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
			if not isRepaired() and rem.QuestRequest then
				QR.desiredAction = "OpenSmith"
				pcall(rem.QuestRequest.FireServer, rem.QuestRequest, "Talk", npcId)
				task.wait(0.65)
				QR.desiredAction = nil
				pcall(rem.SmithRequest.FireServer, rem.SmithRequest, "Repair", eq.item.uid)
				local d2 = os.clock() + 2.0
				while os.clock() < d2 and isAliveEpoch() and S.level.enabled do
					if isRepaired() then break end
					task.wait(0.15)
				end
				pcall(rem.QuestRequest.FireServer, rem.QuestRequest, "Close")
			end
			if isRepaired() then
				notify("Auto Repair", ("Repaired %s (%d Col)"):format(tostring(eq.def.name or eq.item.id), cost), 3.5)
				return true
			end
			LV.repairFailUntil = os.clock() + 45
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
				if offer.kind == "kill" and type(offer.mob) == "string" then
					local mInfo = md[offer.mob]
					local mLvl = (mInfo and tonumber(mInfo.level)) or 1
					local isBoss = mInfo and (mInfo.boss == true or type(mInfo.boss) == "table" or mInfo.miniboss == true)
					if mLvl <= maxLvl and ((not isBoss) or S.level.includeBosses) then
						local zcf, zName = getSpawnZoneForMob(offer.mob)
						local live = findFreshMobById(offer.mob, os.clock())
						if zcf or live then
							return offer.mob, offer.have, offer.count, zcf, zName, live
						end
					end
				end
			end
		end
		return nil
	end

	-- Track XP & Level gains cleanly for live XP/hr telemetry
	do
		local prevLvl = getPlayerLevel()
		local prevXp = tonumber(LocalPlayer:GetAttribute("XP")) or 0
		local prevXpNext = tonumber(LocalPlayer:GetAttribute("XPToNext")) or 100

		local function syncXpTelemetry()
			local curLvl = getPlayerLevel()
			local curXp = tonumber(LocalPlayer:GetAttribute("XP")) or 0
			local curNext = tonumber(LocalPlayer:GetAttribute("XPToNext")) or prevXpNext
			if S.level.enabled and LV.startTime > 0 then
				if curLvl > prevLvl then
					LV.totalXpGained = LV.totalXpGained + math.max(0, prevXpNext - prevXp) + curXp
					LV.levelsGained = math.max(0, curLvl - LV.startLevel)
				elseif curLvl == prevLvl and curXp > prevXp then
					LV.totalXpGained = LV.totalXpGained + (curXp - prevXp)
				end
				local elapsed = math.max(1, os.clock() - LV.startTime)
				LV.xpPerHour = math.floor((LV.totalXpGained / elapsed) * 3600)
			end
			prevLvl, prevXp, prevXpNext = curLvl, curXp, curNext
		end

		regConn(LocalPlayer:GetAttributeChangedSignal("XP"):Connect(syncXpTelemetry))
		regConn(LocalPlayer:GetAttributeChangedSignal("Level"):Connect(syncXpTelemetry))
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
		LV.retreating = false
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
			if LV.isInGroup == nil then
				local okGrp, inGrp = pcall(LocalPlayer.IsInGroup, LocalPlayer, game.CreatorId)
				LV.isInGroup = okGrp and inGrp == true
			end
			if LV.isInGroup then
				LV.lastDailyAt = now
				pcall(dr.FireServer, dr, "Streak")
				return false
			end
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
						local okKind = (offer.kind == "hunt") or (offer.kind == "kill" and (not mInfo or (tonumber(mInfo.level) or 1) <= maxLvl))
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
						if (bcf.Position - hrp.Position).Magnitude > 14 then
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
		return false
	end

	local function isLevelQuestSafe(def, myLevel, qId, now, allowMainSub)
		if type(def) ~= "table" or type(def.objectives) ~= "table" or #def.objectives == 0 then
			return false
		end
		if qId and LV.questBlacklist[qId] and now and now < LV.questBlacklist[qId] then
			return false
		end
		local md = LS.shared("MobData") or {}
		local maxLvl = myLevel + (tonumber(S.level.maxMobDelta) or 1)
		for _, obj in ipairs(def.objectives) do
			if type(obj) ~= "table" or not LEVEL_QUEST_KINDS[obj.kind] then
				return false
			end
			if obj.kind == "kill" and type(obj.mob) == "string" then
				if SKIP_DANGEROUS_LEVEL_MOBS[obj.mob] then return false end
				if (not allowMainSub) and SKIP_NONMAIN_LEVEL_MOBS[obj.mob] then return false end
				local mInfo = md[obj.mob]
				if type(mInfo) == "table" then
					local mLvl = tonumber(mInfo.level) or 1
					local isFullBoss = (mInfo.boss == true or type(mInfo.boss) == "table")
					local isMini = mInfo.miniboss == true
					if isFullBoss then
						-- Instanced Floor Bosses (e.g. Illfang behind BossDoor) cannot be farmed in overworld unless includeBosses is explicitly enabled
						if not S.level.includeBosses then return false end
					elseif isMini then
						-- Allow Main Quest minibosses (e.g. RazorbackBoar Lv.7 for TheRazorback / BigGame) once player meets quest level!
						if not S.level.includeBosses then
							if not (allowMainSub and myLevel >= (tonumber(def.minLevel) or 1) and mLvl <= maxLvl) then
								return false
							end
						end
					end
					if mLvl > maxLvl then return false end
				end
			elseif obj.kind == "collect" then
				-- Only accept collect quests whose item drops from a safe mob on the current floor
				if not resolveCollectQuestMob(obj.item, myLevel) then
					return false
				end
			elseif obj.kind == "gather" or obj.kind == "craft" or obj.kind == "carry" then
				-- Only auto-run gather/craft/carry when driven by Main Quest chain (prevents detouring into random side crafts)
				if not allowMainSub then
					return false
				end
			end
		end
		return true
	end

	-- Resolve the highest-priority actionable Main Quest (or its required prerequisite sub-quest) on the current floor.
	-- Ensures Auto Leveling clears all doable Main Quests first before falling back to one-time/repeatable quests!
	local function resolveMainQuestStep(qs, qd, curFloor, myLevel, now)
		if not (qs and type(qs.quests) == "table" and type(qd) == "table") then return nil end

		local function resolveSubQuest(subId, mainName, depth)
			if depth > 4 or type(subId) ~= "string" then return nil end
			local subQ = qs.quests[subId]
			local subDef = qd[subId]
			if type(subQ) ~= "table" or type(subDef) ~= "table" then return nil end
			if subQ.state == "done" then return nil end
			if LV.questBlacklist[subId] and now < LV.questBlacklist[subId] then return nil end

			if subQ.state == "ready" then
				local npcId = subDef.turnIn or subDef.giver
				if type(npcId) == "string" and getNPCCFrame(npcId) then
					return { action = "turnin", qId = subId, def = subDef, npcId = npcId, mainName = mainName }
				end
				return nil
			elseif subQ.state == "active" then
				if isLevelQuestSafe(subDef, myLevel, subId, now, true) then
					local subObj = getIncompleteObjective(subQ, subDef)
					if subObj and LEVEL_QUEST_KINDS[subObj.kind] then
						return { action = "do", qId = subId, def = subDef, qState = subQ, mainName = mainName }
					end
				end
				return nil
			elseif subQ.state == "available" then
				if (tonumber(subDef.minLevel) or 1) <= myLevel
					and isLevelQuestSafe(subDef, myLevel, subId, now, true)
					and type(subDef.giver) == "string" and getNPCCFrame(subDef.giver) then
					return { action = "accept", qId = subId, def = subDef, npcId = subDef.giver, mainName = mainName }
				end
				return nil
			elseif subQ.state == "hidden" and type(subDef.after) == "string" then
				return resolveSubQuest(subDef.after, mainName, depth + 1)
			end
			return nil
		end

		for qId, q in pairs(qs.quests) do
			local def = qd[qId]
			if type(q) == "table" and type(def) == "table" then
				local isMain = (type(qs.isMain) == "function" and qs.isMain(qId)) or def.main == true
				if isMain and getQuestFloor(qs, qId, def) == curFloor then
					if q.state == "ready" then
						local npcId = def.turnIn or def.giver
						if type(npcId) == "string" and getNPCCFrame(npcId) then
							return { action = "turnin", qId = qId, def = def, npcId = npcId, mainName = def.name or qId }
						end
					elseif q.state == "active" then
						local counts = (type(q.counts) == "table") and q.counts or {}
						for idx, obj in ipairs(def.objectives or {}) do
							if type(obj) == "table" then
								local need = tonumber(obj.count) or 1
								local cur = tonumber(counts[idx]) or 0
								if cur < need then
									if obj.kind == "quest" and type(obj.quest) == "string" then
										local step = resolveSubQuest(obj.quest, def.name or qId, 0)
										if step then return step end
									elseif obj.kind == "level" then
										-- Level gate not yet reached: stop walking if inOrder, fall back to XP quests/mobs!
										if def.inOrder then break end
									elseif LEVEL_QUEST_KINDS[obj.kind] then
										if isLevelQuestSafe(def, myLevel, qId, now, true) then
											return { action = "do", qId = qId, def = def, qState = q, mainName = def.name or qId }
										end
									end
									if def.inOrder then break end
								end
							end
						end
					end
				end
			end
		end
		return nil
	end

	-- Shared helper to mine/gather an item node (e.g. Coal / IronOre) with StreamingEnabled fallback to giverNpc
	local function doGatherItemStep(itemId, giverNpc, abortFn)
		local node, reach = findGatherNodeForItem(itemId)
		if not node then
			if type(giverNpc) == "string" then
				local ncf = getNPCCFrame(giverNpc)
				local hrp = getHRP()
				if ncf and hrp and (ncf.Position - hrp.Position).Magnitude > 45 then
					LV.status = "Glide -> " .. tostring(giverNpc)
					LV.targetText = "Stream " .. tostring(itemId) .. " nodes"
					moveToCFrame(findOpenApproachCF(ncf.Position, hrp.Position, 5.0), nil, abortFn)
					task.wait(0.35)
					node, reach = findGatherNodeForItem(itemId)
				end
			end
		end
		if not node then
			-- If matching gather nodes exist nearby in Depleted state, wait for respawn instead of failing/blacklisting
			local hrp = getHRP()
			local myPos = hrp and hrp.Position or Vector3.zero
			local ldata = LS.shared("LifeSkillData")
			local gTable = ldata and type(ldata.Gathering) == "table" and ldata.Gathering or {}
			for _, g in ipairs(CollectionService:GetTagged("GatherNode")) do
				if g:IsA("PVInstance") and g:GetAttribute("Depleted") == true then
					local cfg = gTable[g:GetAttribute("NodeType")]
					local match = (type(cfg) == "table" and cfg.item == itemId)
					if not match and type(cfg) == "table" and type(cfg.drops) == "table" then
						for _, dr in ipairs(cfg.drops) do
							if type(dr) == "table" and dr.item == itemId then match = true; break end
						end
					end
					if match and (g:GetPivot().Position - myPos).Magnitude <= 85 then
						LV.status = "Wait Ore Respawn"
						LV.targetText = tostring(itemId)
						task.wait(0.75)
						return true
					end
				end
			end
			return false
		end

		local np = node:GetPivot().Position
		local hrp = getHRP()
		if hrp and (np - hrp.Position).Magnitude > math.max((reach or 7) - 1.5, 4.5) then
			moveToCFrame(findOpenApproachCF(np, hrp.Position, 3.8), nil, abortFn)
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

	local function talkWithFailGuard(qId, npcId, now)
		local qs = LS.ps("QuestState")
		local qd = LS.shared("QuestData")
		local beforeState = qs and type(qs.quests) == "table" and type(qs.quests[qId]) == "table" and qs.quests[qId].state or nil
		local ok = ClientCtx.talkToNPC(npcId, function() return not S.level.enabled end)
		local afterState = qs and type(qs.quests) == "table" and type(qs.quests[qId]) == "table" and qs.quests[qId].state or nil
		if ok and beforeState ~= nil and afterState == beforeState then
			local syncWait = os.clock() + 0.9
			while os.clock() < syncWait and isAliveEpoch() do
				afterState = qs and type(qs.quests) == "table" and type(qs.quests[qId]) == "table" and qs.quests[qId].state or nil
				if afterState ~= beforeState then break end
				task.wait(0.15)
			end
		end
		local progressed = ok and (beforeState == nil or afterState ~= beforeState)
		if not progressed then
			LV.questFailCount[qId] = (LV.questFailCount[qId] or 0) + 1
			if LV.questFailCount[qId] >= 5 then
				local isMain = (qs and type(qs.isMain) == "function" and qs.isMain(qId))
					or (qd and type(qd[qId]) == "table" and qd[qId].main == true)
				LV.questBlacklist[qId] = os.clock() + (isMain and 25 or 45)
				LV.questFailCount[qId] = 0
			end
		else
			LV.questFailCount[qId] = 0
		end
		return ok
	end

	-- Dynamically pick the highest-XP safe mob on the current floor using Workspace.SpawnZones + MobData
	local function pickBestLevelingMob(myLevel, now)
		local md = LS.shared("MobData") or {}
		local maxLvl = myLevel + (tonumber(S.level.maxMobDelta) or 1)
		local hrp = getHRP()
		local myPos = hrp and hrp.Position or Vector3.zero

		-- Gather candidate mob types from SpawnZones + live mobs on current floor
		local candidates = {} -- [mobId] = { mobId, level, xp, hp, boss, zoneCF, zoneName, liveMob, liveDist }
		local maxNonBossLvl = 1
		local sz = Workspace:FindFirstChild("SpawnZones")
		if sz then
			for _, p in ipairs(sz:GetChildren()) do
				if p:IsA("BasePart") then
					local mId = p:GetAttribute("Mob")
					if type(mId) == "string" and mId ~= "" then
						local info = md[mId]
						local mLvl = (info and tonumber(info.level)) or 1
						local isBoss = (info and (info.boss == true or type(info.boss) == "table" or info.miniboss == true)) or false
						if (not isBoss) and mLvl > maxNonBossLvl then maxNonBossLvl = mLvl end
						local entry = candidates[mId]
						local dZone = (p.Position - myPos).Magnitude
						if not entry then
							entry = {
								mobId = mId,
								level = mLvl,
								xp    = (info and tonumber(info.xp)) or 10,
								hp    = (info and tonumber(info.hp)) or 100,
								boss  = isBoss,
								zoneCF = p.CFrame,
								zoneName = p.Name,
								zoneDist = dZone,
								liveMob = nil,
								liveDist = math.huge,
							}
							candidates[mId] = entry
						elseif dZone < entry.zoneDist then
							entry.zoneCF = p.CFrame
							entry.zoneName = p.Name
							entry.zoneDist = dZone
						end
					end
				end
			end
		end

		local liveSnapshot = getAllMobs(nil)
		local evalIso = ClientCtx.evaluateMobIsolation
		local prefer1v1 = (S.farm.prefer1v1 ~= false) and type(evalIso) == "function"
		for _, h in ipairs(liveSnapshot) do
			if not isMobBlacklisted(h, now) and not (S.farm.skipShelled and h:GetAttribute("Shelled") == true) then
				local mId = getMobId(h)
				if type(mId) == "string" and mId ~= "" then
					local cf = getMobCF(h)
					if cf then
						local d = (cf.Position - myPos).Magnitude
						local info = md[mId]
						local mLvl = (info and tonumber(info.level)) or 1
						local isBoss = isBossModel(h) or (info and (info.boss == true or type(info.boss) == "table" or info.miniboss == true)) or false
						if (not isBoss) and mLvl > maxNonBossLvl then maxNonBossLvl = mLvl end
						local effLiveScore = d + ((prefer1v1 and not isBoss) and evalIso(h, liveSnapshot, myPos).penalty or 0)
						local entry = candidates[mId]
						if not entry then
							entry = {
								mobId = mId,
								level = mLvl,
								xp    = (info and tonumber(info.xp)) or 10,
								hp    = (info and tonumber(info.hp)) or 100,
								boss  = isBoss,
								zoneCF = cf,
								zoneName = getMobDisplayName(h),
								zoneDist = d,
								liveMob = h,
								liveDist = d,
								liveIsoScore = effLiveScore,
							}
							candidates[mId] = entry
						elseif effLiveScore < (entry.liveIsoScore or entry.liveDist) then
							entry.liveMob = h
							entry.liveDist = d
							entry.liveIsoScore = effLiveScore
						end
					end
				end
			end
		end

		-- Prefer highest-XP safe mobs (level <= maxLvl); fallback to lowest-level non-boss mob if player is underleveled for floor
		local bestSafe, bestSafeScore = nil, -math.huge
		local bestFallback, lowestLvl = nil, math.huge

		for _, c in pairs(candidates) do
			if (not SKIP_DANGEROUS_LEVEL_MOBS[c.mobId]) and (not SKIP_NONMAIN_LEVEL_MOBS[c.mobId]) and ((not c.boss) or S.level.includeBosses) then
				if c.level < lowestLvl or (c.level == lowestLvl and bestFallback and c.xp > bestFallback.xp) then
					lowestLvl = c.level
					bestFallback = c
				end
				if c.level <= maxLvl then
					-- Score favors high XP per mob + matching level + slight bonus if already alive nearby
					local xpScore = c.xp * 10 + c.level * 15
					local liveBonus = c.liveMob and (c.liveDist <= 140 and 35 or 10) or 0
					local distPen = math.min((c.liveMob and c.liveDist or c.zoneDist) * 0.04, 25)
					local score = xpScore + liveBonus - distPen
					if score > bestSafeScore then
						bestSafeScore = score
						bestSafe = c
					end
				end
			end
		end

		return bestSafe or bestFallback, maxNonBossLvl
	end

	spawnLoop("AutoLeveler", function()
		local now = os.clock()
		local dt = math.clamp(now - LV.lastLoopT, 0.01, 0.25)
		LV.lastLoopT = now

		if not S.level.enabled or isGuardPaused() or not isLocalAlive() then
			if not S.level.enabled then
				LV.status = "Idle"
				LV.targetText = "-"
				LV.retreating = false
			else
				LV.status = isGuardPaused() and "Guard Paused" or "Waiting Respawn"
			end
			task.wait(0.25)
			return
		end

		if LV.startTime <= 0 then
			resetLevelSession()
		end

		local myLevel = getPlayerLevel()
		local targetLvl = tonumber(S.level.targetLevel) or 0
		if targetLvl > 0 and myLevel >= targetLvl then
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
			-- Early tactical disengage if actively dogpiled by >=3 close mobs while <=55% HP (prevents burst deaths!)
			local closeHostiles = 0
			if S.farm.prefer1v1 ~= false and hpPct <= 55 then
				local myUid = LocalPlayer and LocalPlayer.UserId or 0
				for _, m in ipairs(getAllMobs(16)) do
					local oInfo = ClientCtx.getMobAggroInfo and ClientCtx.getMobAggroInfo(m) or nil
					if (not oInfo) or oInfo.aggressive or oInfo.isHeavy or m:GetAttribute("LastHitBy") == myUid then
						closeHostiles = closeHostiles + 1
					end
				end
			end
			if hpPct <= 38 or (closeHostiles >= 3 and hpPct <= 55) then
				LV.retreating = true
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

		-- Phase 1 (Smart Mode): Turn-in READY quests, finish ACTIVE safe quests, or accept highest-XP AVAILABLE safe quest
		if S.level.mode ~= "Mobs Only" then
			local qs = LS.ps("QuestState")
			local qd = LS.shared("QuestData")
			if qs and type(qs.quests) == "table" and type(qd) == "table" then
				local curFloor = getCurrentFloor()

				-- 1A) Turn in READY quests immediately
				for qId, q in pairs(qs.quests) do
					local def = qd[qId]
					if type(q) == "table" and q.state == "ready" and type(def) == "table" and getQuestFloor(qs, qId, def) == curFloor then
						if not (LV.questBlacklist[qId] and now < LV.questBlacklist[qId]) then
							local npcId = def.turnIn or def.giver
							if type(npcId) == "string" and getNPCCFrame(npcId) then
								QR.desiredQuestId = qId
								LV.status = "Quest Turn-In"
								LV.targetText = tostring(def.name or qId)
								if (now - QR.lastTalkAt) >= 1.2 then
									talkWithFailGuard(qId, npcId, now)
								end
								task.wait(0.45)
								return
							end
						end
					end
				end

				-- 1A.5) PRIORITY #1: Active Main Quest chain on current floor!
				-- Always progress/complete Main Quest prerequisites first (unlocking huge Main Quest XP chains),
				-- then smoothly fall back to one-time & repeatable quests once all doable Main Quest steps are depleted.
				local mainStep = resolveMainQuestStep(qs, qd, curFloor, myLevel, now)
				if mainStep then
					if mainStep.action == "turnin" then
						QR.desiredQuestId = mainStep.qId
						LV.status = "Main Turn-In"
						LV.targetText = tostring(mainStep.def.name or mainStep.qId)
						if (now - QR.lastTalkAt) >= 1.2 then
							talkWithFailGuard(mainStep.qId, mainStep.npcId, now)
						end
						task.wait(0.45)
						return
					elseif mainStep.action == "accept" then
						QR.desiredQuestId = mainStep.qId
						LV.status = "Main Accept"
						LV.targetText = tostring(mainStep.def.name or mainStep.qId) .. " (" .. tostring(mainStep.mainName) .. ")"
						if (now - QR.lastTalkAt) >= 1.2 then
							talkWithFailGuard(mainStep.qId, mainStep.npcId, now)
						end
						task.wait(0.5)
						return
					end
				end

				-- Pre-scan best AVAILABLE safe leveling quest (prefer one-time quests & guaranteed kill quests over RNG repeatable collect quests)
				local bestQId, bestQDef, bestQScore = nil, nil, -1
				if not mainStep then
					for qId, q in pairs(qs.quests) do
						local def = qd[qId]
						if type(q) == "table" and q.state == "available" and type(def) == "table" then
							if getQuestFloor(qs, qId, def) == curFloor and (tonumber(def.minLevel) or 1) <= myLevel then
								if type(def.giver) == "string" and isLevelQuestSafe(def, myLevel, qId, now, false) and getNPCCFrame(def.giver) then
									local qScore = (type(def.reward) == "table" and tonumber(def.reward.xp)) or 50
									local firstKind = def.objectives and def.objectives[1] and def.objectives[1].kind
									if def.repeatable and firstKind == "collect" then
										-- RNG drop repeatables (e.g. WoolForTheWinter 20% drop) are much slower XP/hr than guaranteed kill repeatables
										qScore = qScore * 0.40
									elseif firstKind == "kill" then
										qScore = qScore + 200
									end
									if qId == "TheWitheredGrove" then
										-- CragLizard repeatable (3000 XP / 400 Col, very clean parries & flat ground): prioritize once unlocked!
										qScore = qScore + 1500
									end
									if not def.repeatable then
										qScore = qScore + 5000
									end
									if qScore > bestQScore then
										bestQScore = qScore
										bestQId = qId
										bestQDef = def
									end
								end
							end
						end
					end
				end

				-- 1B) Pick Main Quest active sub-quest FIRST; otherwise pick highest-priority ACTIVE safe quest
				local actId, actDef, actState, actScore, actPrefix = nil, nil, nil, -1, "Quest: "
				if mainStep and mainStep.action == "do" then
					actId, actDef, actState, actScore = mainStep.qId, mainStep.def, mainStep.qState, 1000000
					actPrefix = "Main: "
				else
					for qId, q in pairs(qs.quests) do
						local def = qd[qId]
						if type(q) == "table" and q.state == "active" and type(def) == "table" and getQuestFloor(qs, qId, def) == curFloor then
							if isLevelQuestSafe(def, myLevel, qId, now, false) then
								local obj = getIncompleteObjective(q, def)
								if obj and LEVEL_QUEST_KINDS[obj.kind] then
									local qScore = (type(def.reward) == "table" and tonumber(def.reward.xp)) or 50
									if def.repeatable and obj.kind == "collect" then
										qScore = qScore * 0.40
									elseif obj.kind == "kill" then
										qScore = qScore + 200
									end
									if qId == "TheWitheredGrove" then
										qScore = qScore + 1500
									end
									if not def.repeatable then
										qScore = qScore + 5000
									end
									if qScore > actScore then
										actId, actDef, actState, actScore = qId, def, q, qScore
									end
								end
							end
						end
					end
				end

				-- If no Main Quest step is active and an available quest outranks our active repeatable/low-XP quest, grab it first
				if (not mainStep) and bestQId and bestQDef and (not actId or bestQScore >= math.max(actScore * 1.5, actScore + 150)) then
					QR.desiredQuestId = bestQId
					LV.status = "Accept Quest"
					LV.targetText = tostring(bestQDef.name or bestQId)
					if (now - QR.lastTalkAt) >= 1.2 then
						talkWithFailGuard(bestQId, bestQDef.giver, now)
					end
					task.wait(0.5)
					return
				end

				if actId and actDef then
					local obj = getIncompleteObjective(actState, actDef)
					if obj then
						QR.desiredQuestId = actId
						LV.status = actPrefix .. tostring(actDef.name or actId)
						LV.targetText = tostring(obj.text or obj.kind)

						local huntMobId = nil
						if obj.kind == "kill" and type(obj.mob) == "string" then
							huntMobId = obj.mob
						elseif obj.kind == "collect" and type(obj.item) == "string" then
							huntMobId = resolveCollectQuestMob(obj.item, myLevel)
						end

						if huntMobId then
							-- Support multi-mob quest objectives (e.g. "Kobold Troopers or Sentinels defeated")
							local mob = findFreshMobById(huntMobId, now, true)
							if not mob and type(obj.mobs) == "table" then
								for _, altId in ipairs(obj.mobs) do
									mob = findFreshMobById(altId, now, true)
									if mob then huntMobId = altId; break end
								end
							end
							if not mob and huntMobId == "RuinKoboldSentinel" and tostring(obj.text or ""):lower():find("trooper", 1, true) then
								local alt = findFreshMobById("RuinKoboldTrooper", now, true)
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
								local zcf, zName = getSpawnZoneForMob(huntMobId)
								if (not zcf) and LV.lastSeenMobPos[huntMobId] then
									zcf = CFrame.new(LV.lastSeenMobPos[huntMobId])
									zName = huntMobId .. " Area"
								end
								if zcf and hrp and (hrp.Position - zcf.Position).Magnitude > 24 and not isMoveActive() then
									LV.status = "Running -> " .. tostring(zName or huntMobId)
									moveToCFrame(zcf + Vector3.new(0, 2, 0), nil, function()
										return (not S.level.enabled) or isGuardPaused() or (findFreshMobById(huntMobId, os.clock(), true) ~= nil)
									end)
									LV.questNoMobSince[actId] = nil
									task.wait(0.2)
									return
								end
								-- Anti-stall: if no live target exists (and we're already at zone or zone is unknown) for >12s, rotate to other quests/mobs instead of sitting idle forever!
								if not LV.questNoMobSince[actId] then
									LV.questNoMobSince[actId] = now
								elseif (now - LV.questNoMobSince[actId]) >= 12 then
									LV.questBlacklist[actId] = now + 45
									LV.questNoMobSince[actId] = nil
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
								doGatherItemStep(extra, "MinerBrock", abortFn)
							elseif res == "fail" then
								LV.questFailCount[actId] = (LV.questFailCount[actId] or 0) + 1
								if LV.questFailCount[actId] >= 3 then
									LV.questBlacklist[actId] = now + 90
									LV.questFailCount[actId] = 0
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
							local pos = parseVec3(obj.at)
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

				-- 1C) Fallback accept if no active quest
				if bestQId and bestQDef then
					QR.desiredQuestId = bestQId
					LV.status = "Accept Quest"
					LV.targetText = tostring(bestQDef.name or bestQId)
					if (now - QR.lastTalkAt) >= 1.2 then
						talkWithFailGuard(bestQId, bestQDef.giver, now)
					end
					task.wait(0.5)
					return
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

		LV.targetText = ("%s (Lv.%d · %d XP)"):format(pick.mobId, pick.level, pick.xp)
		local targetMob = (pick.liveMob and isMobAlive(pick.liveMob) and not isMobBlacklisted(pick.liveMob, now)) and pick.liveMob or findFreshMobById(pick.mobId, now)

		if targetMob and isMobAlive(targetMob) then
			LV.status = "Grinding " .. getMobDisplayName(targetMob)
			engageWithStuckGuard(targetMob, dt, now)
			RunService.Heartbeat:Wait()
		elseif pick.zoneCF and hrp then
			if (hrp.Position - pick.zoneCF.Position).Magnitude > 24 and not isMoveActive() then
				LV.status = "Gliding -> " .. tostring(pick.zoneName or pick.mobId)
				moveToCFrame(pick.zoneCF + Vector3.new(0, 3.5, 0), nil, function()
					return (not S.level.enabled) or isGuardPaused() or (findFreshMobById(pick.mobId, os.clock()) ~= nil)
				end)
			else
				LV.status = "Waiting Spawn (" .. pick.mobId .. ")"
				task.wait(0.25)
			end
		else
			task.wait(0.25)
		end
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

	-- Append-only Idled listener (never disconnects TamperWatch's own Idled hook)
	regConn(LocalPlayer.Idled:Connect(function()
		if not isAliveEpoch() or not S.player.antiAfk then return end
		lastAfkPulse = os.clock()
		pcall(function()
			VirtualUser:CaptureController()
			VirtualUser:ClickButton2(Vector2.new(0, 0))
		end)
	end))

	-- ========================================================================
	-- 1B. MULTI-LAYER AC BYPASS (ClientError, ClientErrors, CombatClient, MoveClient)
	-- ========================================================================
	if type(rawget(_G, "__LinkStartBypass")) == "table" and type(_G.__LinkStartBypass.unload) == "function" then
		pcall(_G.__LinkStartBypass.unload)
	end

	local acState = {
		patchedUpvalues = {},
		hookedClosures = {},
		wrappedClosures = setmetatable({}, { __mode = "k" }),
		disabledConns = {},
		origFireServer = nil,
		origPromptJoin = nil,
		fireHookOk = false,
		travelSpeedOverride = nil,
		combatWsState = nil,
		stats = {
			clientErrorsBlocked = 0,
			clientErrorsForwarded = 0,
			upvaluesPatched = 0,
			combatSpeedHooks = 0,
			walkSpeedHooks = 0,
			groupPromptsBlocked = 0,
			serverMoveBlocked = 0,
			lastBlockedMsg = "",
		},
	}
	local clientErrorProxyCache = {}

	local function getClientErrorRemote()
		local rem = ReplicatedStorage:FindFirstChild("Remotes")
		local ev = rem and rem:FindFirstChild("ClientError")
		if ev and ev:IsA("RemoteEvent") then
			return ev
		end
		return nil
	end

	local function isTamperPayload(msg, stack, src)
		local msgStr = type(msg) == "string" and msg or tostring(msg or "")
		local stackStr = type(stack) == "string" and stack or ""
		local srcStr = type(src) == "string" and src or ""
		if srcStr == "TamperWatch" or srcStr == "CombatClient" then
			return true
		end
		if msgStr:find("^%[tamper%]") or msgStr:find("^MoveSpeed:") or msgStr:find("^%[note%]") then
			return true
		end
		local low = msgStr:lower()
		if low:find("tamper", 1, true) or low:find("walkspeed", 1, true) or low:find("animationtrack limit", 1, true) then
			return true
		end
		local combined = (msgStr .. "\n" .. stackStr .. "\n" .. srcStr):lower()
		if combined:find("clientctx", 1, true) or combined:find("fluffy", 1, true) or combined:find("hookfunction", 1, true) or combined:find("hookmetamethod", 1, true) or combined:find("newcclosure", 1, true) or combined:find("getgenv", 1, true) then
			return true
		end
		return false
	end

	local function makeClientErrorProxy(realRemote)
		if clientErrorProxyCache[realRemote] then
			return clientErrorProxyCache[realRemote]
		end
		local proxy
		proxy = {
			Name = realRemote.Name,
			ClassName = realRemote.ClassName,
			Parent = realRemote.Parent,
			IsA = function(_, cls)
				return realRemote:IsA(cls)
			end,
			FireServer = function(selfArg, ...)
				local args = { ... }
				if isAliveEpoch() and S.guard.antiDetect and isTamperPayload(args[1], args[2], args[3]) then
					acState.stats.clientErrorsBlocked = acState.stats.clientErrorsBlocked + 1
					acState.stats.lastBlockedMsg = tostring(args[1] or "")
					return nil
				end
				acState.stats.clientErrorsForwarded = acState.stats.clientErrorsForwarded + 1
				if selfArg == nil or selfArg == proxy then
					return realRemote:FireServer(...)
				end
				return realRemote.FireServer(selfArg, ...)
			end,
		}
		setmetatable(proxy, {
			__index = realRemote,
			__tostring = function()
				return tostring(realRemote)
			end,
		})
		clientErrorProxyCache[realRemote] = proxy
		return proxy
	end

	-- Persistent single-install hook table in getgenv() so re-executing loader.lua swaps callbacks
	-- cleanly instead of re-calling hookmetamethod/hookfunction on unload (which causes C stack overflow).
	local _genv = (type(getgenv) == "function" and getgenv()) or _G
	_genv._FluffyHooks = _genv._FluffyHooks or { closures = {}, handlers = {} }
	local FH = _genv._FluffyHooks
	FH.closures = FH.closures or {}
	FH.handlers = FH.handlers or {}
	local _myFireServerCb = nil
	local _myNamecallCb = nil
	local _myPromptJoinCb = nil
	local _myClosureCbs = {}

	local function installFireServerHook()
		if type(hookfunction) ~= "function" then
			return false
		end
		local clientError = getClientErrorRemote()
		if not clientError then
			return false
		end
		local cachedCE = clientError
		_myFireServerCb = function(origFn, selfArg, ...)
			if isAliveEpoch() and S.guard.antiDetect and typeof(selfArg) == "Instance" and selfArg == cachedCE then
				local args = { ... }
				if isTamperPayload(args[1], args[2], args[3]) then
					acState.stats.clientErrorsBlocked = acState.stats.clientErrorsBlocked + 1
					acState.stats.lastBlockedMsg = tostring(args[1] or "")
					return nil
				end
				local isExternal = type(checkcaller) == "function" and checkcaller()
				if not isExternal then
					acState.stats.clientErrorsForwarded = acState.stats.clientErrorsForwarded + 1
				end
			end
			return origFn(selfArg, ...)
		end
		FH.onFireServer = _myFireServerCb
		if FH.fireServerInstalled then
			acState.origFireServer = FH.origFireServer
			return true
		end
		local targetFn = clientError.FireServer
		if type(targetFn) ~= "function" then
			return false
		end
		local origFn
		origFn = hookfunction(targetFn, function(selfArg, ...)
			local cb = FH.onFireServer
			if cb then
				return cb(origFn, selfArg, ...)
			end
			return origFn(selfArg, ...)
		end)
		if type(origFn) == "function" then
			FH.fireServerInstalled = true
			FH.origFireServer = origFn
			acState.origFireServer = origFn
			return true
		end
		return false
	end

	local function installNamecallHook()
		if type(hookmetamethod) ~= "function" or type(getnamecallmethod) ~= "function" then
			return false
		end
		local cachedCE = getClientErrorRemote()
		_myNamecallCb = function(origNc, selfArg, method, ...)
			if isAliveEpoch() and S.guard.antiDetect then
				if method == "FireServer" and cachedCE and selfArg == cachedCE then
					local args = { ... }
					if isTamperPayload(args[1], args[2], args[3]) then
						acState.stats.clientErrorsBlocked = acState.stats.clientErrorsBlocked + 1
						acState.stats.lastBlockedMsg = tostring(args[1] or "")
						return nil
					end
				elseif method == "PromptJoinAsync" and typeof(selfArg) == "Instance" and selfArg.ClassName == "GroupService" then
					if S.guard.blockGroupPrompt ~= false then
						return Enum.GroupMembershipStatus.None
					end
				end
			end
			return origNc(selfArg, ...)
		end
		FH.onNamecall = _myNamecallCb
		if FH.namecallInstalled then
			acState.origNamecall = FH.origNamecall
			return true
		end
		local wrap = type(newcclosure) == "function" and newcclosure or function(f) return f end
		local origNc
		local okH, res = pcall(function()
			origNc = hookmetamethod(game, "__namecall", wrap(function(selfArg, ...)
				local cb = FH.onNamecall
				if cb then
					local method = getnamecallmethod()
					return cb(origNc, selfArg, method, ...)
				end
				return origNc(selfArg, ...)
			end))
			return origNc
		end)
		if okH and type(res) == "function" then
			FH.namecallInstalled = true
			FH.origNamecall = res
			acState.origNamecall = res
			return true
		end
		return false
	end

	local function installGroupPromptHook()
		if type(hookfunction) ~= "function" then
			return false
		end
		_myPromptJoinCb = function(origFn, selfArg, groupId, ...)
			if isAliveEpoch() and S.guard.blockGroupPrompt ~= false then
				local isExternal = type(checkcaller) == "function" and checkcaller()
				if not isExternal then
					acState.stats.groupPromptsBlocked = acState.stats.groupPromptsBlocked + 1
					return Enum.GroupMembershipStatus.None
				end
			end
			return origFn(selfArg, groupId, ...)
		end
		FH.onPromptJoin = _myPromptJoinCb
		if FH.promptJoinInstalled then
			acState.origPromptJoin = FH.origPromptJoin
			return true
		end
		local gs = game:GetService("GroupService")
		if not gs or type(gs.PromptJoinAsync) ~= "function" then
			return false
		end
		local origFn
		local repFn
		repFn = function(selfArg, groupId, ...)
			local cb = FH.onPromptJoin
			if cb then
				return cb(origFn, selfArg, groupId, ...)
			end
			return origFn(selfArg, groupId, ...)
		end
		acState.wrappedClosures[repFn] = true
		origFn = hookfunction(gs.PromptJoinAsync, repFn)
		if type(origFn) == "function" then
			FH.promptJoinInstalled = true
			FH.origPromptJoin = origFn
			acState.origPromptJoin = origFn
			return true
		end
		return false
	end

	local function patchClientErrorUpvaluesOnFn(fn, getUps, setUp)
		if type(fn) ~= "function" or type(getUps) ~= "function" or type(setUp) ~= "function" then
			return
		end
		local okU, ups = pcall(getUps, fn)
		if not okU or type(ups) ~= "table" then return end
		for upIdx, val in pairs(ups) do
			if typeof(val) == "Instance" and val:IsA("RemoteEvent") and val.Name == "ClientError" then
				local key = tostring(fn) .. "#" .. tostring(upIdx)
				if not acState.patchedUpvalues[key] then
					local proxy = makeClientErrorProxy(val)
					if pcall(setUp, fn, upIdx, proxy) then
						acState.patchedUpvalues[key] = { fn = fn, idx = upIdx, orig = val }
						acState.stats.upvaluesPatched = acState.stats.upvaluesPatched + 1
					end
				end
			elseif type(val) == "function" then
				local fnInfo = debug and debug.info
				local okS, s = fnInfo and pcall(fnInfo, val, "s")
				if okS and type(s) == "string" and s:find("ClientErrors", 1, true) then
					local okU2, ups2 = pcall(getUps, val)
					if okU2 and type(ups2) == "table" then
						for upIdx2, val2 in pairs(ups2) do
							if typeof(val2) == "Instance" and val2:IsA("RemoteEvent") and val2.Name == "ClientError" then
								local key2 = tostring(val) .. "#" .. tostring(upIdx2)
								if not acState.patchedUpvalues[key2] then
									local proxy = makeClientErrorProxy(val2)
									if pcall(setUp, val, upIdx2, proxy) then
										acState.patchedUpvalues[key2] = { fn = val, idx = upIdx2, orig = val2 }
										acState.stats.upvaluesPatched = acState.stats.upvaluesPatched + 1
									end
								end
							end
						end
					end
				end
			end
		end
	end

	local function patchInstantSignals()
		local getUps = getupvalues or (debug and debug.getupvalues)
		local setUp = setupvalue or (debug and debug.setupvalue)
		local fnInfo = debug and debug.info
		if type(getconnections) ~= "function" or type(fnInfo) ~= "function" then return end
		local sigs = { game:GetService("ScriptContext").Error, game:GetService("LogService").MessageOut }
		for _, sig in ipairs(sigs) do
			local okC, conns = pcall(getconnections, sig)
			if okC and type(conns) == "table" then
				for _, conn in ipairs(conns) do
					local fn = conn.Function
					if type(fn) == "function" then
						local okS, src = pcall(fnInfo, fn, "s")
						if okS and type(src) == "string" and src:find("ClientErrors", 1, true) then
							patchClientErrorUpvaluesOnFn(fn, getUps, setUp)
						end
					end
				end
			end
		end
	end

	local function scanAndPatchGC()
		if not isAliveEpoch() or not S.guard.antiDetect then
			return
		end
		patchInstantSignals()
		if type(getgc) ~= "function" then
			return
		end
		local getUps = getupvalues or (debug and debug.getupvalues)
		local setUp = setupvalue or (debug and debug.setupvalue)
		local fnInfo = debug and debug.info
		local okGc, objs = pcall(getgc, false)
		if not okGc or type(objs) ~= "table" then
			return
		end

		local playerName = LocalPlayer.Name
		local clientErrorsPath = "Players." .. playerName .. ".PlayerScripts.ClientErrors"
		local combatClientPath = "Players." .. playerName .. ".PlayerScripts.CombatClient"
		local sliceStart = os.clock()

		for idx, fn in ipairs(objs) do
			if idx % 12000 == 0 and (os.clock() - sliceStart) >= 0.008 then
				task.wait()
				if not isAliveEpoch() then return end
				sliceStart = os.clock()
			end
			if type(fn) == "function" and not acState.wrappedClosures[fn] and type(fnInfo) == "function" then
				local okS, src, fnName = pcall(fnInfo, fn, "sn")
				if okS and type(src) == "string" then
					if src == clientErrorsPath then
						patchClientErrorUpvaluesOnFn(fn, getUps, setUp)
					end

					if src == combatClientPath and fnName == "speedSelfCheck" and type(hookfunction) == "function" then
						if not _myClosureCbs[fn] then
							local cb = function(origFn, ...)
								if isAliveEpoch() and S.guard.antiDetect then
									return nil
								end
								return origFn(...)
							end
							_myClosureCbs[fn] = cb
							FH.handlers[fn] = cb
							if not FH.closures[fn] then
								local origFn
								local repFn
								repFn = function(...)
									local h = FH.handlers[fn]
									if h then return h(origFn, ...) end
									return origFn(...)
								end
								acState.wrappedClosures[repFn] = true
								origFn = hookfunction(fn, repFn)
								if type(origFn) == "function" then
									FH.closures[fn] = origFn
								end
							end
							if FH.closures[fn] then
								acState.hookedClosures[fn] = FH.closures[fn]
								acState.stats.combatSpeedHooks = acState.stats.combatSpeedHooks + 1
							end
						end
					end

					if src == combatClientPath and fnName == "updateWalkSpeed" and type(hookfunction) == "function" then
						if not _myClosureCbs[fn] then
							local wsStateTbl = nil
							if type(getUps) == "function" then
								local okU, ups = pcall(getUps, fn)
								if okU and type(ups) == "table" then
									for _, uv in pairs(ups) do
										if type(uv) == "table" and (rawget(uv, "wsWrote") ~= nil or rawget(uv, "wsHumanoid") ~= nil or rawget(uv, "legalTop") ~= nil) then
											wsStateTbl = uv
											acState.combatWsState = uv
											break
										end
									end
								end
							end

							local cb = function(origFn, wsHum, nowT, ...)
								if wsHum and typeof(wsHum) == "Instance" and wsStateTbl then
									local prevWrote = rawget(wsStateTbl, "wsWrote")
									if type(prevWrote) == "number" and prevWrote >= 0 and prevWrote < 500 then
										pcall(function() wsHum.WalkSpeed = prevWrote end)
									end
								end
								local res = origFn(wsHum, nowT, ...)
								if isAliveEpoch() and S.guard.antiDetect and wsHum and typeof(wsHum) == "Instance" then
									local ch = getChar()
									local myHum = ch and getHum(ch)
									if myHum and wsHum == myHum and wsHum.WalkSpeed > 0 then
										local wantSpd = acState.travelSpeedOverride
										if not wantSpd and S.player.speedBoost then
											wantSpd = math.clamp(tonumber(S.player.walkSpeed) or 42, 16, 65)
										end
										if type(wantSpd) == "number" and wantSpd > 0 then
											-- Respect CombatClient hit/block/gather slowdowns if base WalkSpeed dropped < 15
											if wsHum.WalkSpeed >= 15 then
												wsHum.WalkSpeed = wantSpd
												if wsStateTbl then
													wsStateTbl.wsWrote = wantSpd
												end
											end
										end
									end
								end
								return res
							end
							_myClosureCbs[fn] = cb
							FH.handlers[fn] = cb
							if not FH.closures[fn] then
								local origFn
								local repFn
								repFn = function(wsHum, nowT, ...)
									local h = FH.handlers[fn]
									if h then return h(origFn, wsHum, nowT, ...) end
									return origFn(wsHum, nowT, ...)
								end
								acState.wrappedClosures[repFn] = true
								origFn = hookfunction(fn, repFn)
								if type(origFn) == "function" then
									FH.closures[fn] = origFn
								end
							end
							if FH.closures[fn] then
								acState.hookedClosures[fn] = FH.closures[fn]
								acState.stats.walkSpeedHooks = acState.stats.walkSpeedHooks + 1
							end
						end
					end
				end
			end
		end
	end

	local function applyServerMoveGuard(shouldBlock)
		S.guard.blockServerMove = shouldBlock == true
		if type(getconnections) ~= "function" then
			return false
		end
		local rem = ReplicatedStorage:FindFirstChild("Remotes")
		local serverMove = rem and rem:FindFirstChild("ServerMove")
		if not serverMove or not serverMove:IsA("RemoteEvent") then
			return false
		end
		local okC, conns = pcall(getconnections, serverMove.OnClientEvent)
		if not okC or type(conns) ~= "table" then
			return false
		end

		local fnInfo = debug and debug.info
		local targetPath = "Players." .. LocalPlayer.Name .. ".PlayerScripts.MoveClient"
		for _, conn in ipairs(conns) do
			local fn = conn.Function
			if type(fn) == "function" and type(fnInfo) == "function" then
				local okS, src = pcall(fnInfo, fn, "s")
				if okS and src == targetPath then
					if S.guard.blockServerMove then
						if conn.Enabled then
							pcall(function() conn:Disable() end)
							acState.disabledConns[conn] = true
							acState.stats.serverMoveBlocked = acState.stats.serverMoveBlocked + 1
						end
					elseif acState.disabledConns[conn] then
						pcall(function() conn:Enable() end)
						acState.disabledConns[conn] = nil
					end
				end
			end
		end
		return true
	end

	acState.fireHookOk = installFireServerHook()
	acState.namecallHookOk = installNamecallHook()
	installGroupPromptHook()
	ClientCtx.regTask(task.spawn(scanAndPatchGC))
	if S.guard.blockServerMove then
		applyServerMoveGuard(true)
	end

	regConn(LocalPlayer.CharacterAdded:Connect(function()
		task.defer(function()
			if isAliveEpoch() then
				ClientCtx.regTask(task.spawn(scanAndPatchGC))
				if S.guard.blockServerMove then
					applyServerMoveGuard(true)
				end
			end
		end)
	end))

	regCleanup(function()
		for conn in pairs(acState.disabledConns) do
			pcall(function() conn:Enable() end)
		end
		table.clear(acState.disabledConns)

		local setUp = setupvalue or (debug and debug.setupvalue)
		if type(setUp) == "function" then
			for _, rec in pairs(acState.patchedUpvalues) do
				pcall(setUp, rec.fn, rec.idx, rec.orig)
			end
		end
		table.clear(acState.patchedUpvalues)

		-- Detach only our active callbacks from the persistent single-install dispatchers
		-- (NEVER re-call hookmetamethod/hookfunction on unload -> prevents C stack overflow!)
		if _myFireServerCb and FH.onFireServer == _myFireServerCb then
			FH.onFireServer = nil
		end
		if _myNamecallCb and FH.onNamecall == _myNamecallCb then
			FH.onNamecall = nil
		end
		if _myPromptJoinCb and FH.onPromptJoin == _myPromptJoinCb then
			FH.onPromptJoin = nil
		end
		for fn, cb in pairs(_myClosureCbs) do
			if FH.handlers[fn] == cb then
				FH.handlers[fn] = nil
			end
		end
		table.clear(_myClosureCbs)
		table.clear(acState.hookedClosures)
	end)

	ClientCtx.setTravelSpeedBypass = function(spd)
		if type(spd) == "number" and spd > 0 then
			acState.travelSpeedOverride = math.clamp(spd, 16, 65)
		else
			acState.travelSpeedOverride = nil
		end
	end
	ClientCtx.setBlockServerMove = applyServerMoveGuard
	ClientCtx.AcBypass = {
		setBlockServerMove = applyServerMoveGuard,
		rescan = function()
			return ClientCtx.regTask(task.spawn(scanAndPatchGC))
		end,
		getStats = function()
			return {
				antiDetect = S.guard.antiDetect,
				fireHookOk = acState.fireHookOk,
				namecallHookOk = acState.namecallHookOk,
				blockServerMove = S.guard.blockServerMove,
				stats = acState.stats,
			}
		end,
	}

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
		-- GroupId 708463589 (Link Start?) rank/role check
		local okRank, rank = pcall(function() return pl:GetRankInGroup(708463589) end)
		if okRank and type(rank) == "number" and rank >= 50 then
			return "GroupRank:" .. tostring(rank)
		end
		local okRole, role = pcall(function() return pl:GetRoleInGroup(708463589) end)
		if okRole and type(role) == "string" and role ~= "" then
			local low = role:lower()
			for _, kw in ipairs({ "owner", "dev", "admin", "mod", "staff", "manager", "tester", "creator" }) do
				if low:find(kw, 1, true) then
					return "GroupRole:" .. role
				end
			end
		end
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
			local pComp = (type(pe.getPingCompSec) == "function") and pe.getPingCompSec() or 0
			if pe.nextIncomingThreatEta() <= (0.85 + pComp) then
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
	local function triggerOfficialSprintToggle(wantState)
		local pgui = LocalPlayer:FindFirstChild("PlayerGui")
		local hud = pgui and pgui:FindFirstChild("HUD")
		local tb = hud and hud:FindFirstChild("TouchButtons")
		local btn = tb and tb:FindFirstChild("SprintButton")
		if btn then
			if type(getconnections) == "function" then
				local ok, list = pcall(getconnections, btn.Activated)
				if ok and type(list) == "table" and #list > 0 then
					for _, conn in ipairs(list) do
						if type(conn.Function) == "function" then
							pcall(conn.Function)
						else
							pcall(function() conn:Fire() end)
						end
						if wantState == nil or (LocalPlayer:GetAttribute("Sprinting") == true) == wantState then
							return true
						end
					end
					for _, conn in ipairs(list) do
						pcall(function() conn:Fire() end)
						if wantState == nil or (LocalPlayer:GetAttribute("Sprinting") == true) == wantState then
							return true
						end
					end
				end
			end
			if type(firesignal) == "function" then
				pcall(firesignal, btn.Activated)
				if wantState == nil or (LocalPlayer:GetAttribute("Sprinting") == true) == wantState then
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

		-- Auto Sprint (or WalkSpeed Bypass > 17.5 while moving) via official toggleSprint so CombatClient plays SheathedSprint/SwordSprint!
		local wantSprintAnim = S.player.autoSprint or (S.player.speedBoost and hum and hum.MoveDirection.Magnitude > 0.1 and (tonumber(S.player.walkSpeed) or 42) > 17.5)
		if wantSprintAnim and hum then
			local isSprinting = LocalPlayer:GetAttribute("Sprinting") == true
			local busy = ch:GetAttribute("Blocking") == true or ch:GetAttribute("Ragdolled") == true
			local now = os.clock()
			if (not isSprinting) and (not busy) and (now - lastSprintAt) >= 0.22 then
				lastSprintAt = now
				triggerOfficialSprintToggle(true)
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

	-- Zero-Fling Safe Noclip loop (Stepped) — pauses on ragdoll/hitstun, defers collision restore
	-- while overlapping solid parts, and clamps involuntary upward depenetration velocity spikes.
	local wasNoclipOn = false
	local deferRestoreUntil = 0
	local postRestoreClampUntil = 0
	regConn(RunService.Stepped:Connect(function()
		if not isAliveEpoch() then return end
		local active = isNoclipActive()
		local ch = getChar()
		if not ch then
			wasNoclipOn = false
			deferRestoreUntil = 0
			return
		end
		local hrp = getHRP(ch)
		local hum = getHum(ch)
		local now = os.clock()
		local humSt = hum and hum:GetState() or nil
		local isRagdollOrHit = (ch:GetAttribute("Ragdolled") == true)
			or (humSt == Enum.HumanoidStateType.Ragdoll)
			or (humSt == Enum.HumanoidStateType.FallingDown)
			or (humSt == Enum.HumanoidStateType.Physics)

		if active and not isRagdollOrHit then
			wasNoclipOn = true
			deferRestoreUntil = 0
			if type(ClientCtx.recordAndDisableCollision) == "function" then
				ClientCtx.recordAndDisableCollision(ch)
			else
				for _, p in ipairs(ch:GetDescendants()) do
					if p:IsA("BasePart") and p.CanCollide then
						p.CanCollide = false
					end
				end
			end
			-- Clamp abnormal upward physics-seam fling while noclipping (never interferes with normal Jump)
			if hrp and hum and not hum.Jump then
				local vel = hrp.AssemblyLinearVelocity
				if vel.Y > 52 then
					hrp.AssemblyLinearVelocity = Vector3.new(vel.X, 12, vel.Z)
				end
			end
		elseif wasNoclipOn then
			local overlapping = (not isRagdollOrHit)
				and type(ClientCtx.isCharOverlappingSolid) == "function"
				and ClientCtx.isCharOverlappingSolid(ch)
			if overlapping then
				if deferRestoreUntil == 0 then
					deferRestoreUntil = now + 1.25
				end
				if now < deferRestoreUntil then
					if type(ClientCtx.recordAndDisableCollision) == "function" then
						ClientCtx.recordAndDisableCollision(ch)
					end
					return
				end
			end
			wasNoclipOn = false
			deferRestoreUntil = 0
			if type(ClientCtx.restoreCharCollision) == "function" then
				ClientCtx.restoreCharCollision(ch)
			end
			postRestoreClampUntil = now + 0.18
		end

		if hrp and now < postRestoreClampUntil then
			local vel = hrp.AssemblyLinearVelocity
			if vel.Y > 24 and (not hum or not hum.Jump) then
				hrp.AssemblyLinearVelocity = Vector3.new(vel.X, 0, vel.Z)
			end
		end
	end))

	-- ========================================================================
	-- 3B. AUTO RODEO (GIANT TRUFFLE MOLE MOUNT TAMING — 100% GREEN + AUTO BRACE)
	-- ========================================================================
	local rodeoKeyA, rodeoKeyD = false, false
	local rodeoBracedIdx = {}
	local rodeoLastRig = nil
	local function releaseRodeoKeys()
		if rodeoKeyA then
			rodeoKeyA = false
			pcall(VirtualInputManager.SendKeyEvent, VirtualInputManager, false, Enum.KeyCode.A, false, game)
		end
		if rodeoKeyD then
			rodeoKeyD = false
			pcall(VirtualInputManager.SendKeyEvent, VirtualInputManager, false, Enum.KeyCode.D, false, game)
		end
	end
	regCleanup(releaseRodeoKeys)

	regConn(RunService.RenderStepped:Connect(function()
		if not isAliveEpoch() then return end
		if not (S.player and S.player.autoRodeo) then
			if rodeoKeyA or rodeoKeyD then releaseRodeoKeys() end
			return
		end
		local rsMod = LS.ps("RodeoState")
		local cur = type(rsMod) == "table" and rsMod.current or nil
		local st = cur and cur.state or nil
		if not (cur and st and not st.result and type(cur.at) == "number") then
			if rodeoKeyA or rodeoKeyD then releaseRodeoKeys() end
			if rodeoLastRig ~= nil then
				rodeoLastRig = nil
				table.clear(rodeoBracedIdx)
			end
			return
		end
		if rodeoLastRig ~= cur.rig then
			rodeoLastRig = cur.rig
			table.clear(rodeoBracedIdx)
		end

		local tNow = Workspace:GetServerTimeNow() - cur.at
		-- 1. PD balance steering: keep |x| dead-center inside green zone (< 0.38)
		local pred = (tonumber(st.x) or 0) + (tonumber(st.v) or 0) * 0.14
		local wantA = pred > 0.06
		local wantD = pred < -0.06
		if wantA ~= rodeoKeyA then
			rodeoKeyA = wantA
			pcall(VirtualInputManager.SendKeyEvent, VirtualInputManager, wantA, Enum.KeyCode.A, false, game)
		end
		if wantD ~= rodeoKeyD then
			rodeoKeyD = wantD
			pcall(VirtualInputManager.SendKeyEvent, VirtualInputManager, wantD, Enum.KeyCode.D, false, game)
		end

		-- 2. Auto-Brace: fire RodeoState.brace() exactly once per upcoming dive inside [-0.55, +0.08]
		if type(st.events) == "table" and type(rsMod.brace) == "function" then
			for idx, ev in ipairs(st.events) do
				if ev.kind == "dive" and not rodeoBracedIdx[idx] and not (st.braced and st.braced[idx]) then
					if tNow >= (ev.t - 0.55) and tNow <= (ev.t + 0.08) then
						rodeoBracedIdx[idx] = true
						pcall(rsMod.brace)
						break
					end
				end
			end
		end
	end))

	-- ========================================================================
	-- 4. ELDFORGE-STYLE 60-FPS NATIVE SCREENGUI 2D ESP + 3D HIGHLIGHT CHAMS
	-- ========================================================================
	local CoreGui = game:GetService("CoreGui")
	local espGui = nil
	local espPool = {}  -- [key] = { box, boxStroke, name, hpBg, hpFill, tracer, active, lastSeen }
	local chamPool = {} -- [model] = Highlight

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

		local name = Instance.new("TextLabel")
		name.BackgroundTransparency = 1
		name.BorderSizePixel = 0
		name.Font = Enum.Font.GothamSemibold
		name.TextSize = 13
		name.TextStrokeTransparency = 0.25
		name.TextStrokeColor3 = Color3.new(0, 0, 0)
		name.AnchorPoint = Vector2.new(0.5, 1)
		name.Size = UDim2.fromOffset(240, 18)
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
		tracer.AnchorPoint = Vector2.new(0.5, 0.5)
		tracer.Visible = false
		tracer.Parent = parent

		local slot = {
			box       = box,
			boxStroke = stroke,
			name      = name,
			hpBg      = hpBg,
			hpFill    = hpFill,
			tracer    = tracer,
			active    = false,
		}
		espPool[key] = slot
		return slot
	end

	local function destroySlot(slot)
		if not slot then return end
		for _, obj in ipairs({ slot.box, slot.name, slot.hpBg, slot.tracer }) do
			if obj then pcall(function() obj:Destroy() end) end
		end
	end

	local function hideAllESP()
		for _, slot in pairs(espPool) do
			if slot.box then slot.box.Visible = false end
			if slot.name then slot.name.Visible = false end
			if slot.hpBg then slot.hpBg.Visible = false end
			if slot.tracer then slot.tracer.Visible = false end
		end
		for m, hl in pairs(chamPool) do
			pcall(function() hl:Destroy() end)
			chamPool[m] = nil
		end
	end

	local BIND_ESP = "FluffyLSEsp_" .. tostring(ClientCtx.Epoch)
	regCleanup(function()
		pcall(function() RunService:UnbindFromRenderStep(BIND_ESP) end)
		for _, slot in pairs(espPool) do destroySlot(slot) end
		table.clear(espPool)
		hideAllESP()
		if espGui then pcall(function() espGui:Destroy() end); espGui = nil end
	end)

	local activeChams = {}

	local function drawEntitySlot(key, worldPos, labelText, col, hpFrac, modelForCham, dist, frameNow)
		local cam = Workspace.CurrentCamera
		if not cam or not worldPos then return end
		local maxD = tonumber(S.esp.maxDist) or 600
		if dist > maxD then return end

		if modelForCham and S.esp.chams then
			activeChams[modelForCham] = true
			if not chamPool[modelForCham] or not chamPool[modelForCham].Parent then
				local chamCount = 0
				for _ in pairs(chamPool) do chamCount = chamCount + 1 end
				if chamCount < 25 then
					local hl = Instance.new("Highlight")
					hl.Name = "FluffyHighlight"
					hl.FillColor = col
					hl.OutlineColor = Color3.new(1, 1, 1)
					hl.FillTransparency = 0.72
					hl.OutlineTransparency = 0.2
					hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
					hl.Parent = modelForCham
					chamPool[modelForCham] = hl
				end
			end
		end

		local sp, onScr = cam:WorldToViewportPoint(worldPos + Vector3.new(0, 2, 0))
		if not onScr or sp.Z <= 0 then return end
		local slot = getOrAllocSlot(key)
		if not slot then return end
		slot.active = true
		slot.lastSeen = frameNow or os.clock()

		local scaleH = math.clamp(1600 / math.max(sp.Z, 4), 16, 110)
		local boxW = scaleH * 0.65
		local leftX = sp.X - boxW * 0.5
		local topY = sp.Y - scaleH * 0.4

		if slot.box then
			if S.esp.boxes then
				slot.box.Size = UDim2.fromOffset(boxW, scaleH)
				slot.box.Position = UDim2.fromOffset(leftX, topY)
				if slot.boxStroke then slot.boxStroke.Color = col end
				slot.box.Visible = true
			else
				slot.box.Visible = false
			end
		end

		if slot.name then
			if S.esp.names then
				local dTxt = S.esp.distance and (" [" .. math.floor(dist) .. "m]") or ""
				slot.name.Text = labelText .. dTxt
				slot.name.TextColor3 = col
				slot.name.Position = UDim2.fromOffset(sp.X, topY - 2)
				slot.name.Visible = true
			else
				slot.name.Visible = false
			end
		end

		if slot.hpBg and slot.hpFill then
			if hpFrac and S.esp.healthBar then
				local f = math.clamp(hpFrac, 0, 1)
				slot.hpBg.Position = UDim2.fromOffset(leftX - 6, topY)
				slot.hpBg.Size = UDim2.fromOffset(3, scaleH)
				slot.hpFill.Size = UDim2.fromScale(1, f)
				slot.hpFill.BackgroundColor3 = Color3.fromRGB(math.floor(255 * (1 - f)), math.floor(220 * f), 80)
				slot.hpBg.Visible = true
			else
				slot.hpBg.Visible = false
			end
		end

		if slot.tracer then
			if S.esp.tracers then
				local fx, fy = cam.ViewportSize.X * 0.5, cam.ViewportSize.Y - 12
				local dx, dy = sp.X - fx, sp.Y - fy
				local len = math.sqrt(dx * dx + dy * dy)
				slot.tracer.Position = UDim2.fromOffset((fx + sp.X) * 0.5, (fy + sp.Y) * 0.5)
				slot.tracer.Size = UDim2.fromOffset(len, 1.5)
				slot.tracer.Rotation = math.deg(math.atan2(dy, dx))
				slot.tracer.BackgroundColor3 = col
				slot.tracer.Visible = true
			else
				slot.tracer.Visible = false
			end
		end
	end

	local espHidden = true
	local lastEspPrune = 0
	RunService:BindToRenderStep(BIND_ESP, Enum.RenderPriority.Last.Value, function()
		if not isAliveEpoch() then return end
		local anyOn = S.esp.mobs or S.esp.bosses or S.esp.players or S.esp.gathering or S.esp.drops
		if not anyOn then
			if not espHidden then
				hideAllESP()
				espHidden = true
			end
			return
		end
		espHidden = false
		local frameNow = os.clock()
		table.clear(activeChams)
		for _, slot in pairs(espPool) do
			slot.active = false
		end

		local hrp = getHRP()
		local cam = Workspace.CurrentCamera
		local refPos = (hrp and hrp.Position) or (cam and cam.CFrame.Position) or Vector3.zero
		local maxD = tonumber(S.esp.maxDist) or 600

		-- 1. Players (blue + 3D Chams + HP Bar)
		if S.esp.players then
			for _, pl in ipairs(Players:GetPlayers()) do
				if pl ~= LocalPlayer and pl.Character then
					local ph = pl.Character:FindFirstChild("HumanoidRootPart")
					local phum = pl.Character:FindFirstChildOfClass("Humanoid")
					if ph and phum and phum.Health > 0 then
						local dist = (ph.Position - refPos).Magnitude
						if dist <= maxD then
							local frac = (phum.MaxHealth > 0) and (phum.Health / phum.MaxHealth) or 1
							local lv = pl:GetAttribute("Level")
							local lbl = (lv and ("Lv." .. tostring(lv) .. " ") or "") .. pl.DisplayName
							drawEntitySlot("P_" .. pl.UserId, ph.Position, lbl, Color3.fromRGB(96, 165, 250), frac, pl.Character, dist, frameNow)
						end
					end
				end
			end
		end

		-- 2. Mobs & Bosses (gold + Chams for Bosses, red for Mobs, Level + HP Bar)
		if S.esp.mobs or S.esp.bosses then
			for _, h in ipairs(getAllMobs(maxD)) do
				if isMobAlive(h) then
					local boss = isBossModel(h)
					if (boss and S.esp.bosses) or ((not boss) and S.esp.mobs) then
						local cf = getMobCF(h)
						if cf then
							local dist = (cf.Position - refPos).Magnitude
							local hp, maxHp = getMobHP(h)
							local frac = (maxHp > 0) and (hp / maxHp) or 1
							local lv = h:GetAttribute("Level") or h:GetAttribute("MobLevel")
							local lbl = (lv and ("Lv." .. tostring(lv) .. " ") or "") .. getMobDisplayName(h)
							local col = boss and Color3.fromRGB(251, 191, 36) or Color3.fromRGB(248, 113, 113)
							local chamModel = (boss and h:IsA("Model")) and h or nil
							drawEntitySlot(h, cf.Position, lbl, col, frac, chamModel, dist, frameNow)
						end
					end
				end
			end
		end

		-- 3. Gathering Nodes (emerald)
		if S.esp.gathering then
			local shownNodes = 0
			for _, node in ipairs(CollectionService:GetTagged("GatherNode")) do
				if node:IsA("Model") and node.Parent and node:GetAttribute("Depleted") ~= true then
					local pv = node:GetPivot()
					local dist = (pv.Position - refPos).Magnitude
					if dist <= maxD then
						shownNodes = shownNodes + 1
						drawEntitySlot(node, pv.Position, tostring(node:GetAttribute("Node") or node.Name), Color3.fromRGB(52, 211, 153), nil, nil, dist, frameNow)
						if shownNodes >= 40 then break end
					end
				end
			end
		end

		-- 4. Ground Drops & RareDrops (lime)
		if S.esp.drops then
			for _, fn in ipairs({ "GroundItems", "RareDrops" }) do
				local f = Workspace:FindFirstChild(fn)
				if f then
					for _, it in ipairs(f:GetChildren()) do
						local pos = it:IsA("BasePart") and it.Position or (it:IsA("Model") and it:GetPivot().Position)
						if pos then
							local dist = (pos - refPos).Magnitude
							if dist <= maxD then
								drawEntitySlot(it, pos, it.Name, Color3.fromRGB(190, 242, 100), nil, nil, dist, frameNow)
							end
						end
					end
				end
			end
		end

		-- Prune stale/disabled 3D chams
		for m, hl in pairs(chamPool) do
			if (not S.esp.chams) or (not activeChams[m]) or (not m.Parent) or (not hl.Parent) then
				pcall(function() hl:Destroy() end)
				chamPool[m] = nil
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
					if slot.box then slot.box.Visible = false end
					if slot.name then slot.name.Visible = false end
					if slot.hpBg then slot.hpBg.Visible = false end
					if slot.tracer then slot.tracer.Visible = false end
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

-- ============================================================================
-- FLUFFY (LINK START) — 09 SESSION, WEBHOOK, RADAR HUD, TRAVEL & CLEANUP
-- ============================================================================
do
	local Players           = game:GetService("Players")
	local HttpService       = game:GetService("HttpService")
	local TeleportService   = game:GetService("TeleportService")
	local Workspace         = game:GetService("Workspace")
	local CoreGui           = game:GetService("CoreGui")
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
	-- 1. DISCORD WEBHOOK HELPER (Supports custom URL, rich embed fields & force)
	-- ========================================================================
	local httpRequest = request or http_request or (syn and syn.request) or (fluxus and fluxus.request)
	function ClientCtx.sendWebhook(title, desc, colorDec, opts)
		local opt = type(opts) == "table" and opts or nil
		local url = (opt and type(opt.url) == "string" and opt.url ~= "") and opt.url or tostring(S.guard.webhookUrl or "")
		if not (opt and opt.force) and not S.guard.webhookEnabled then
			return false
		end
		if url == "" or not url:find("^https://discord") then return false end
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
		if opt and type(opt.allowedMentions) == "table" then
			bodyTbl.allowed_mentions = opt.allowedMentions
		end

		local payload = HttpService:JSONEncode(bodyTbl)
		local th = task.spawn(function()
			if not isAliveEpoch() then return end
			local ok, res = pcall(httpRequest, {
				Url     = url,
				Method  = "POST",
				Headers = { ["Content-Type"] = "application/json" },
				Body    = payload,
			})
			-- Auto-retry once on Discord 429 rate-limit (multi-account safety)
			if ok and type(res) == "table" and (res.StatusCode == 429 or res.status_code == 429) then
				local waitSec = 1.5
				if type(res.Body) == "string" then
					local okJ, d = pcall(HttpService.JSONDecode, HttpService, res.Body)
					if okJ and type(d) == "table" and tonumber(d.retry_after) then
						waitSec = math.clamp(tonumber(d.retry_after) + 0.15, 0.5, 5.0)
					end
				end
				task.wait(waitSec)
				if not isAliveEpoch() then return end
				pcall(httpRequest, {
					Url     = url,
					Method  = "POST",
					Headers = { ["Content-Type"] = "application/json" },
					Body    = payload,
				})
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
		pcall(gr.FireServer, gr, "Travel", n)
		return true
	end

	function ClientCtx.rejoinServer()
		notify("Server", "Rejoining current server...", 3)
		pcall(function()
			TeleportService:TeleportToPlaceInstance(game.PlaceId, game.JobId, LocalPlayer)
		end)
	end

	local hopInFlightUntil = 0
	local hopCandidates = {}
	local hopTried = {}
	local hopFailHooked = false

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

	function ClientCtx.hopServer()
		local now = os.clock()
		if now < hopInFlightUntil then return end
		hopInFlightUntil = now + 8
		if not hopFailHooked then
			hopFailHooked = true
			ClientCtx.regConn(TeleportService.TeleportInitFailed:Connect(function(pl)
				if not isAliveEpoch() or pl ~= LocalPlayer then return end
				hopInFlightUntil = os.clock() + 4
				task.delay(1.0, function()
					if isAliveEpoch() then tryNextHopTarget() end
				end)
			end))
		end

		notify("Server Hop", "Searching for a clean low-pop public server...", 3.5)
		local th = task.spawn(function()
			if not isAliveEpoch() then return end
			hopCandidates = {}
			local ok, raw = pcall(function()
				return game:HttpGet(("https://games.roblox.com/v1/games/%d/servers/Public?sortOrder=Asc&limit=100"):format(game.PlaceId))
			end)
			if not isAliveEpoch() then return end
			if ok and type(raw) == "string" then
				local okJ, data = pcall(HttpService.JSONDecode, HttpService, raw)
				if okJ and type(data) == "table" and type(data.data) == "table" then
					local list = {}
					for _, srv in ipairs(data.data) do
						if type(srv) == "table" and srv.id and srv.id ~= game.JobId and not hopTried[srv.id] then
							local playing = tonumber(srv.playing) or 0
							local maxP = tonumber(srv.maxPlayers) or 999
							if playing > 0 and playing < (maxP - 1) then
								list[#list + 1] = { id = srv.id, playing = playing }
							end
						end
					end
					table.sort(list, function(a, b) return a.playing < b.playing end)
					-- Pick from the lower-population half randomly so 5 accounts don't all pile into the exact same server
					local poolMax = math.min(#list, math.max(6, math.floor(#list * 0.4)))
					for i = poolMax, 2, -1 do
						local j = math.random(1, i)
						list[i], list[j] = list[j], list[i]
					end
					for i = 1, #list do
						hopCandidates[#hopCandidates + 1] = list[i].id
					end
				end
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

		local box = Instance.new("Frame")
		box.Size = UDim2.fromOffset(164, 164)
		box.Position = UDim2.new(1, -184, 0, 20)
		box.BackgroundColor3 = Color3.fromRGB(16, 17, 20)
		box.BackgroundTransparency = 0.15
		box.BorderSizePixel = 0
		box.Parent = sg
		Instance.new("UICorner", box).CornerRadius = UDim.new(0, 8)
		local st = Instance.new("UIStroke", box)
		st.Color = Color3.fromRGB(48, 52, 62)

		local selfDot = Instance.new("Frame")
		selfDot.Size = UDim2.fromOffset(6, 6)
		selfDot.AnchorPoint = Vector2.new(0.5, 0.5)
		selfDot.Position = UDim2.fromScale(0.5, 0.5)
		selfDot.BackgroundColor3 = Color3.fromRGB(163, 230, 53)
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
		elseif ClientCtx.Library and ClientCtx.Library.ScreenGui then
			pcall(function() ClientCtx.Library.ScreenGui:Destroy() end)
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
-- FLUFFY (LINK START) — 10 UI BUILDER (CLEAN 10-TAB UX, BUILT-INS & SAVEMANAGER)
-- ============================================================================
do (function()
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
		S.quest.autoAccept        = true
		S.quest.autoTurnIn        = true
		S.quest.autoDialogue      = false
		S.gather.autoStrike       = true
		S.gather.autoMoveToNode   = true
		S.fish.autoCast           = true
		S.fish.autoHook           = true
		S.fish.autoReel           = true
		S.fish.perfectLand        = true
		S.travel.autoSettle       = true
		S.travel.wallAvoid        = true
		S.player.antiAfk          = true
		S.guard.serverMoveBackoff = true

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

		-- Clean multi-dropdown bound to a map table of string keys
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

		-- Human-labeled multi-dropdown bound to boolean fields: { { "Label", "fieldKey" }, ... }
		local function bindFlags(box, id, text, targetTbl, specs, tooltip)
			local values, defaults = {}, {}
			for _, sp in ipairs(specs) do
				local label, field = sp[1], sp[2]
				table.insert(values, label)
				if targetTbl[field] == true then table.insert(defaults, label) end
			end
			local ready = false
			local opt = box:AddDropdown(id, {
				Text = text, Values = values, Default = defaults, Multi = true, Tooltip = tooltip,
				Callback = function(selected)
					if not ready or type(selected) ~= "table" then return end
					for _, sp in ipairs(specs) do
						targetTbl[sp[2]] = (selected[sp[1]] == true)
					end
				end,
			})
			ready = true
			return opt
		end

		-- Dynamic Mob & Zone lists filtered strictly to the CURRENT floor (clean, level-sorted, zero cross-floor clutter)
		local zoneNames = ClientCtx.getSpawnZoneNames()
		local mobNames = (type(ClientCtx.getFloorMobIds) == "function") and ClientCtx.getFloorMobIds() or { "FrenzyBoar", "Wolf", "TruffleMole", "RuinKoboldTrooper" }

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
			local gbR = tab:AddRightGroupbox("Attack & Skills")

			local tgFarm = gbL:AddToggle("FarmEnabled", {
				Text = "Auto Farm", Default = S.farm.enabled,
				Tooltip = "Engages mobs with built-in unsheathe, combo chain & smooth glide",
				Callback = function(v)
					S.farm.enabled = v
					if v and S.level.enabled and ClientCtx.Toggles.LevelEnabled then
						pcall(ClientCtx.Toggles.LevelEnabled.SetValue, ClientCtx.Toggles.LevelEnabled, false)
					end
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
				Text = "Position", Default = (S.farm.positionMode == "Above") and "Front" or S.farm.positionMode,
				Values = { "Front", "Behind", "Orbit" },
				Callback = function(v) S.farm.positionMode = v end,
			})
			gbL:AddSlider("FarmDist", { Text = "Distance", Default = S.farm.attackDist, Min = 2, Max = 14, Rounding = 1, Suffix = "m", Callback = function(v) S.farm.attackDist = v end })
			gbL:AddSlider("FarmRange", { Text = "Scan Range", Default = S.farm.maxRange, Min = 40, Max = 450, Rounding = 0, Suffix = "m", Callback = function(v) S.farm.maxRange = v end })

			bindFlags(gbR, "FarmCombatOpts", "Combat & Loot", S.farm, {
				{ "Auto Attack", "autoAttack" },
				{ "Heavy Finisher", "autoHeavy" },
				{ "Prefer 1v1 (Isolate)", "prefer1v1" },
				{ "Auto Collect Drops", "autoCollectDrops" },
			}, "Unsheathe, full combo chain & smooth glide are built in")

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
				Text = "Slot Order", Default = S.farm.skillOrder, Placeholder = "1,2,3,4",
				Callback = function(v) S.farm.skillOrder = tostring(v or "1,2,3,4") end,
			})
			bindMulti(depSkills, "FarmSkillSlots", "Active Slots", S.farm, "skillSlots", { "1", "2", "3", "4", "5", "6" })
		end

		-- ====================================================================
		-- 1B. COMBAT -> LEVELING (SMART QUESTS + LEVEL-MATCHED MOBS + DAILY + STATS)
		-- ====================================================================
		do
			local tab = catCombat:AddTab("Leveling", "trending-up", "Auto leveling: smart quests, XP mobs & stats")
			local gbL = tab:AddLeftGroupbox("Auto Leveling")
			local gbR = tab:AddRightGroupbox("Live Progress")

			local tgLevel = gbL:AddToggle("LevelEnabled", {
				Text = "Auto Leveling", Default = S.level.enabled,
				Tooltip = "Built-in: Daily Board auto-claim/take, safe HP retreat (<25%), auto heal potion, quests & level-matched XP mobs",
				Callback = function(v)
					S.level.enabled = v
					if v then
						if S.farm.enabled and ClientCtx.Toggles.FarmEnabled then
							pcall(ClientCtx.Toggles.FarmEnabled.SetValue, ClientCtx.Toggles.FarmEnabled, false)
						end
						if S.quest.enabled and ClientCtx.Toggles.QuestEnabled then
							pcall(ClientCtx.Toggles.QuestEnabled.SetValue, ClientCtx.Toggles.QuestEnabled, false)
						end
						if type(ClientCtx.resetLevelSession) == "function" then
							ClientCtx.resetLevelSession()
						end
					else
						ClientCtx.cancelMove()
					end
					notifyToggle("Auto Leveling", v)
				end,
			})
			ClientCtx.Toggles.LevelEnabled = tgLevel
			tgLevel:AddKeyPicker("LevelKey", { Default = "None", Mode = "Toggle", Text = "Auto Leveling", Callback = function(v) tgLevel:SetValue(v) end })

			gbL:AddDropdown("LevelMode", {
				Text = "Mode", Default = S.level.mode,
				Values = { "Smart (Quests + Mobs)", "Mobs Only" },
				Callback = function(v) S.level.mode = v end,
			})
			gbL:AddSlider("LevelTarget", {
				Text = "Target Level (0 = ∞)", Default = S.level.targetLevel, Min = 0, Max = 100, Rounding = 0,
				Callback = function(v) S.level.targetLevel = v end,
			})
			gbL:AddSlider("LevelMobDelta", {
				Text = "Max Mob Level (+)", Default = S.level.maxMobDelta, Min = -2, Max = 5, Rounding = 0,
				Tooltip = "Maximum mob level above your current level",
				Callback = function(v) S.level.maxMobDelta = v end,
			})
			gbL:AddDropdown("LevelStatBuild", {
				Text = "Auto Stat Build", Default = S.level.statBuild,
				Values = { "Smart (Auto Trait)", "Off", "Balanced (Prowess+Survival)", "Prowess", "Survival", "Agility", "Intelligence", "Smithing", "Brewing", "Command", "Taming" },
				Tooltip = "Smart (Auto Trait) allocates milestone stats matching your character's Trait automatically",
				Callback = function(v) S.level.statBuild = v end,
			})
			gbL:AddToggle("LevelIncludeBoss", {
				Text = "Include Floor Bosses", Default = S.level.includeBosses,
				Callback = function(v) S.level.includeBosses = v end,
			})

			ui.lblLevelStatus = gbR:AddLabel("Status: Idle", true)
			ui.lblLevelTarget = gbR:AddLabel("Target: -", true)
			gbR:AddDivider()
			ui.lblLevelXp     = gbR:AddLabel("Level: 1 | XP: 0 / 0 (0%)", true)
			ui.lblLevelRate   = gbR:AddLabel("Rate: 0 XP/hr | Gained: +0 Lv", true)
			ui.lblLevelStats  = gbR:AddLabel("Stat Points: 0 | Build: Off", true)
		end

		-- ====================================================================
		-- 2. COMBAT -> PARRY (CLEAN UX — ALL SMART ENGINE DEFENSES BUILT IN)
		-- ====================================================================
		do
			local tab = catCombat:AddTab("Parry", "shield", "Auto parry, dodge & hitboxes")
			local gbL = tab:AddLeftGroupbox("Defense")
			local gbR = tab:AddRightGroupbox("Timing & Debug")

			local tgParry = gbL:AddToggle("ParryEnabled", {
				Text = "Auto Parry", Default = S.parry.enabled,
				Tooltip = "Built-in: feint cancel, zero-dmg roar skip, unblockable dodge, clash/pin, ping comp & all anims",
				Callback = function(v)
					S.parry.enabled = v
					notifyToggle("Auto Parry", v)
				end,
			})
			ClientCtx.Toggles.ParryEnabled = tgParry
			tgParry:AddKeyPicker("ParryKey", { Default = "None", Mode = "Toggle", Text = "Auto Parry", Callback = function(v) tgParry:SetValue(v) end })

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
				{ "Face Attacker", "faceAttacker" },
			})

			gbL:AddToggle("ParryShowHitboxes", {
				Text = "3D Hitbox Visualizer", Default = S.parry.showHitboxes,
				Callback = function(v) S.parry.showHitboxes = v end,
			})
			ui.lblParryStats = gbL:AddLabel("Parry: 0 | Dodge: 0 | Hit: 0 | Ping: 0ms", true)

			gbR:AddSlider("ParryRange", {
				Text = "Detect Range", Default = S.parry.range, Min = 25, Max = 200, Rounding = 0, Suffix = "m",
				Callback = function(v) S.parry.range = v end,
			})

			local tgAdvTiming = gbR:AddToggle("ParryAdvTiming", {
				Text = "Advanced Timing", Default = false,
				Tooltip = "Fine-tune parry lead, guard hold & hitbox padding",
			})
			local depAdv = gbR:AddDependencyBox()
			depAdv:SetupDependencies({ { tgAdvTiming, true } })
			depAdv:AddSlider("ParryLeadMs", { Text = "Timing Lead", Default = S.parry.leadMs, Min = 0, Max = 160, Rounding = 0, Suffix = "ms", Callback = function(v) S.parry.leadMs = v end })
			depAdv:AddSlider("ParryHoldMs", { Text = "Guard Hold", Default = S.parry.holdMs, Min = 120, Max = 350, Rounding = 0, Suffix = "ms", Callback = function(v) S.parry.holdMs = v end })
			depAdv:AddSlider("ParryExtraRange", { Text = "Hitbox Padding", Default = S.parry.extraRange, Min = 0, Max = 12, Rounding = 1, Suffix = "m", Callback = function(v) S.parry.extraRange = v end })

			local tgDebug = gbR:AddToggle("ParryDebugMenu", {
				Text = "Telemetry & Logs", Default = false,
				Tooltip = "Response alerts, telemetry HUD & JSON export",
			})
			local depDebug = gbR:AddDependencyBox()
			depDebug:SetupDependencies({ { tgDebug, true } })
			bindFlags(depDebug, "ParryDebugOpts", "Display", S.parry, {
				{ "Response Alerts", "notifyResponse" },
				{ "Telemetry HUD", "logHud" },
			})
			depDebug:AddButton({ Text = "Export Logs (JSON)", Func = function()
				local ok = PE.saveLogsToFile()
				if type(setclipboard) == "function" then pcall(setclipboard, PE.exportLogsJSON()) end
				notify("AP Telemetry", ok and "Saved JSON + copied to clipboard." or "Copied JSON to clipboard.", 2.5)
			end })
		end

		-- ====================================================================
		-- 3. COMBAT -> AIM
		-- ====================================================================
		do
			local tab = catCombat:AddTab("Aim", "crosshair", "Target lock & camera assist")
			local gbL = tab:AddLeftGroupbox("Lock & Targeting")
			local gbR = tab:AddRightGroupbox("FOV & Overlays")

			local tgAim = gbL:AddToggle("AimEnabled", { Text = "Aim Lock", Default = S.aim.enabled, Callback = function(v) S.aim.enabled = v; notifyToggle("Aim Lock", v) end })
			tgAim:AddKeyPicker("AimKey", { Default = "RightAlt", Mode = "Toggle", Text = "Aim Lock", Callback = function(v) tgAim:SetValue(v) end })
			gbL:AddDropdown("AimTargetMode", { Text = "Target", Default = S.aim.targetMode, Values = { "Mobs", "Players", "Both" }, Callback = function(v) S.aim.targetMode = v end })
			gbL:AddDropdown("AimMode", { Text = "Mode", Default = S.aim.aimMode, Values = { "Camera + Face", "Face Target", "Camera Lock" }, Callback = function(v) S.aim.aimMode = v end })
			gbL:AddSlider("AimSmooth", { Text = "Smoothness", Default = S.aim.smoothness, Min = 0.05, Max = 1, Rounding = 2, Callback = function(v) S.aim.smoothness = v end })
			gbL:AddSlider("AimMaxDist", { Text = "Max Distance", Default = S.aim.maxDist, Min = 30, Max = 300, Rounding = 0, Suffix = "m", Callback = function(v) S.aim.maxDist = v end })

			gbR:AddSlider("AimFov", { Text = "FOV Radius", Default = S.aim.fov, Min = 40, Max = 600, Rounding = 0, Suffix = "px", Callback = function(v) S.aim.fov = v end })
			bindFlags(gbR, "AimOverlays", "Overlays", S.aim, {
				{ "FOV Circle", "showFov" },
				{ "Target Reticle", "showReticle" },
				{ "Tracer", "showTracer" },
			})
		end

		-- ====================================================================
		-- 4. WORLD -> QUESTS (ACCEPT / DIALOGUE / TURN-IN BUILT IN)
		-- ====================================================================
		do
			local tab = catWorld:AddTab("Quests", "scroll", "Auto quest runner & objectives")
			local gbL = tab:AddLeftGroupbox("Auto Quest")
			local gbR = tab:AddRightGroupbox("Progress")

			local questNames = type(ClientCtx.getQuestDropdownNames) == "function" and ClientCtx.getQuestDropdownNames() or { "Auto (Best Available)" }

			local tgQuest = gbL:AddToggle("QuestEnabled", {
				Text = "Auto Quest", Default = S.quest.enabled,
				Tooltip = "Auto-accepts, advances dialogue, completes objectives & turns in automatically",
				Callback = function(v)
					S.quest.enabled = v
					if v and S.level.enabled and ClientCtx.Toggles.LevelEnabled then
						pcall(ClientCtx.Toggles.LevelEnabled.SetValue, ClientCtx.Toggles.LevelEnabled, false)
					end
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
			gbL:AddToggle("QuestPreferKill", { Text = "Prefer Kill Quests", Default = S.quest.preferKillQuests, Callback = function(v) S.quest.preferKillQuests = v end })

			ui.lblQuestStatus = gbR:AddLabel("Status: Idle | Active: 0 | Ready: 0", true)
			ui.lblQuestStep   = gbR:AddLabel("Quest: None | Step: -", true)
		end

		-- ====================================================================
		-- 5. WORLD -> GATHER & FISH (STRIKE / CAST / HOOK / REEL BUILT IN)
		-- ====================================================================
		do
			local tab = catWorld:AddTab("Gather & Fish", "pickaxe", "Auto gathering & fishing")
			local gbL = tab:AddLeftGroupbox("Gathering")
			local gbR = tab:AddRightGroupbox("Fishing")

			gbL:AddToggle("GatherEnabled", {
				Text = "Auto Gather", Default = S.gather.enabled,
				Tooltip = "Built-in: smooth glide to nodes & perfect server-beat strike timing",
				Callback = function(v) S.gather.enabled = v; notifyToggle("Auto Gather", v) end,
			})
			bindMulti(gbL, "GatherSkills", "Skills", S.gather, "selectedSkills", { "Mining", "Lumbering", "Alchemy", "Looting" })
			gbL:AddSlider("GatherRange", { Text = "Scan Range", Default = S.gather.maxRange, Min = 40, Max = 500, Rounding = 0, Suffix = "m", Callback = function(v) S.gather.maxRange = v end })
			gbL:AddSlider("GatherBiasMs", { Text = "Strike Bias", Default = S.gather.perfectBiasMs, Min = -80, Max = 80, Rounding = 0, Suffix = "ms", Callback = function(v) S.gather.perfectBiasMs = v end })
			ui.lblGatherStatus = gbL:AddLabel("Gather: Idle | Nodes: 0 | Strikes: 0", true)

			gbR:AddToggle("FishEnabled", {
				Text = "Auto Fish", Default = S.fish.enabled,
				Tooltip = "Auto-buy/hold Fishing Rod, glide to water, instant hook & 100% Perfect Catch (1.5x XP + 25% 2x drop)",
				Callback = function(v) S.fish.enabled = v; notifyToggle("Auto Fish", v) end,
			})
			gbR:AddDropdown("FishWaterFilter", {
				Text = "Water Spot", Default = S.fish.waterFilter,
				Values = { "Any", "Lake / Pond", "River / Stream" },
				Tooltip = "Lake/Pond = Lake Perch; River/Stream = River Trout; Any = closest water (Blue Carp & Cardinal Heart everywhere)",
				Callback = function(v) S.fish.waterFilter = v end,
			})
			local tgFishUG = gbR:AddToggle("FishUnderground", {
				Text = "Underground Safe Fish (Risky)", Default = S.fish.underground,
				Tooltip = "WARNING: Underground CFrame hold + noclip can trigger MoveWatch; leave OFF for safety",
				Callback = function(v) S.fish.underground = v; notifyToggle("Underground Fish", v) end,
			})
			local depFishUG = gbR:AddDependencyBox()
			depFishUG:SetupDependencies({ { tgFishUG, true } })
			depFishUG:AddSlider("FishUndergroundDepth", {
				Text = "Underground Depth", Default = S.fish.undergroundDepth, Min = 4.5, Max = 9.5, Rounding = 1, Suffix = "m",
				Callback = function(v) S.fish.undergroundDepth = v end,
			})
			gbR:AddToggle("FishAutoBuyRod", {
				Text = "Auto Buy Rod (0-Col Ready)", Default = S.fish.autoBuyRod,
				Tooltip = "Auto-earns 160 Col on fresh Lv.1 accounts (Lost by the Lake) and buys Fishing Rod (150 Col)",
				Callback = function(v) S.fish.autoBuyRod = v end,
			})
			gbR:AddToggle("FishAutoCook", {
				Text = "Auto Cook Fish (To 40 + Carp)", Default = S.fish.autoCookFish,
				Tooltip = "Auto-visits nearest Campfire to batch-cook fish to Cooking 40, then cooks Blue Carp -> Grilled Blue Carp",
				Callback = function(v) S.fish.autoCookFish = v end,
			})
			gbR:AddToggle("FishAutoEatLuck", {
				Text = "Auto Eat Grilled Carp (+8 Luck)", Default = S.fish.autoEatLuckFood,
				Tooltip = "Automatically eats Grilled Blue Carp every 15m for +8 Fishing Luck if in inventory",
				Callback = function(v) S.fish.autoEatLuckFood = v end,
			})
			gbR:AddToggle("FishAutoFreshBait", {
				Text = "Auto Turn-In Fresh Bait (XP+Col)", Default = S.fish.autoFreshBait,
				Tooltip = "Unlocks Supper for Joe (3 Perch) & turns in repeatable Fresh Bait (5 Minnows -> +50 XP & +16 Col) at Fisherman Joe next to Lake Campfire",
				Callback = function(v) S.fish.autoFreshBait = v end,
			})
			local tgFishWh = gbR:AddToggle("FishWebhookOn", {
				Text = "Fishing Discord Webhook", Default = S.fish.webhookEnabled,
				Tooltip = "Sends Discord alerts for Cardinal Heart (LifeCrystal), Blue Carp, Records, or all catches",
				Callback = function(v) S.fish.webhookEnabled = v end,
			})
			local depFishWh = gbR:AddDependencyBox()
			depFishWh:SetupDependencies({ { tgFishWh, true } })
			depFishWh:AddDropdown("FishWebhookMode", {
				Text = "Alert Mode", Default = S.fish.webhookMode,
				Values = { "All Catches", "Rare & Records", "Cardinal Only" },
				Callback = function(v) S.fish.webhookMode = v end,
			})
			depFishWh:AddInput("FishWebhookUrl", {
				Text = "Fish Webhook URL", Default = S.fish.webhookUrl,
				Placeholder = "Blank = uses Safety Webhook URL",
				Callback = function(v) S.fish.webhookUrl = tostring(v or "") end,
			})
			depFishWh:AddButton({ Text = "Test Fish Webhook", Func = function()
				local url = (tostring(S.fish.webhookUrl or "") ~= "" and S.fish.webhookUrl) or tostring(S.guard.webhookUrl or "")
				local fProf = tonumber(LocalPlayer:GetAttribute("FishingSkill")) or 0
				local cProf = tonumber(LocalPlayer:GetAttribute("CookingSkill")) or 0
				local lv = tonumber(LocalPlayer:GetAttribute("Level")) or 1
				local col = tonumber(LocalPlayer:GetAttribute("Col")) or 0
				local ok = ClientCtx.sendWebhook("🎣 Fluffy Auto Fish · Webhook Test", "> Koneksi webhook aktif! Semua tangkapan akan tampil lengkap dengan berat, Perfect, Double x2, stok tas, dan `@everyone` khusus **Cardinal Heart**.", 3718648, {
					url = url, force = true, username = "Fluffy · Auto Fish",
					authorName = ("Fluffy Auto Fish · %s (Lv.%d)"):format(S.ui.hideName and "Hidden" or LocalPlayer.Name, lv),
					fields = {
						{ name = "🎣 Proficiency", value = ("Fish **Lv.%d** · Cook **Lv.%d**"):format(fProf, cProf), inline = true },
						{ name = "💰 Karakter", value = ("Lv.**%d** · **%d Col**"):format(lv, col), inline = true },
						{ name = "🔔 Alert Mode", value = ("**%s** (`@everyone` on ❤️)"):format(tostring(S.fish.webhookMode)), inline = true },
					},
				})
				notify("Fish Webhook", ok and "Sent detailed test payload." or "Paste a Discord webhook URL first.", 2.5)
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
			ui.lblFishStatus = gbR:AddLabel("Fish: Idle | Catches: 0", true)
			ui.lblFishStats  = gbR:AddLabel("Perf: 0 | 2x: 0 | Carp: 0 | Hearts: 0", true)
		end

		-- ====================================================================
		-- 6. WORLD -> TRAVEL (HARDENED TERRAIN-HUGGING SMOOTH GLIDE)
		-- ====================================================================
		do
			local tab = catWorld:AddTab("Travel", "compass", "Zones, floor gates & server")
			local gbL = tab:AddLeftGroupbox("Destinations")
			local gbR = tab:AddRightGroupbox("Glide & Server")

			gbL:AddDropdown("TravelZone", { Text = "Spawn Zone", Default = S.travel.selectedZone, Values = zoneNames, Callback = function(v) S.travel.selectedZone = v end })
			gbL:AddButton({ Text = "Glide to Spawn Zone", Func = function()
				local zcf = ClientCtx.getSpawnZoneCFrame(S.travel.selectedZone)
				if zcf then
					task.spawn(function() ClientCtx.moveToCFrame(zcf) end)
					notify("Travel", "Gliding to " .. tostring(S.travel.selectedZone), 2.5)
				end
			end })
			gbL:AddDivider()
			gbL:AddSlider("TravelFloor", { Text = "Floor", Default = S.travel.selectedFloor, Min = 1, Max = 10, Rounding = 0, Callback = function(v) S.travel.selectedFloor = v end })
			gbL:AddButton({ Text = "Gate Travel Floor", Func = function() ClientCtx.travelFloor(S.travel.selectedFloor) end })
			gbL:AddDivider()
			gbL:AddButton({ Text = "Glide to Daily Board", Func = function()
				local cs = game:GetService("CollectionService")
				local b = cs:GetTagged("DailyBoard")[1]
				if b and b:IsA("PVInstance") then
					task.spawn(function() ClientCtx.moveToCFrame(b:GetPivot() * CFrame.new(0, 0, -5)) end)
					notify("Travel", "Gliding to Daily Board...", 2.5)
				end
			end })
			gbL:AddDivider()
			gbL:AddButton({ Text = "Glide to Labyrinth (Auto Floor)", Func = function()
				if type(ClientCtx.travelToLabyrinth) == "function" then
					ClientCtx.travelToLabyrinth()
				end
			end })
			gbL:AddButton({ Text = "Glide to BossDoor (Safe Auto Floor)", Func = function()
				if type(ClientCtx.travelToBossDoor) == "function" then
					ClientCtx.travelToBossDoor()
				end
			end })

			gbR:AddToggle("SafeMoveMode", {
				Text = "Physics Speed Bypass (Anti-MoveWatch)", Default = S.travel.safeMove,
				Tooltip = "Grounded Humanoid:MoveTo + NavMesh + CombatClient.updateWalkSpeed bypass (zero CFrame-TP)",
				Callback = function(v) S.travel.safeMove = v end,
			})
			gbR:AddToggle("TravelNoclip", {
				Text = "Travel & Combat Noclip", Default = S.travel.noclipTravel,
				Tooltip = "Anti-snag noclip while moving/chasing over solid ground (auto-restores collision when idle)",
				Callback = function(v) S.travel.noclipTravel = v end,
			})
			gbR:AddSlider("GlideSpeed", {
				Text = "Move / Bypass Speed", Default = S.travel.glideSpeed, Min = 16, Max = 65, Rounding = 0, Suffix = " st/s",
				Tooltip = "Default 25 st/s stays inside legal Sprint cap (25.6 st/s); raises with Windrunner",
				Callback = function(v) S.travel.glideSpeed = v; S.ui.glideSpeed = v end,
			})
			gbR:AddButton({ Text = "Stop Active Glide", Func = function() ClientCtx.cancelMove() end })
			gbR:AddDivider()
			gbR:AddButton({ Text = "Server Hop", Func = function() ClientCtx.hopServer() end })
			gbR:AddButton({ Text = "Rejoin Server", Func = function() ClientCtx.rejoinServer() end })
		end

		-- ====================================================================
		-- 7. PLAYER -> CHARACTER (SAFE ANTI-AFK BUILT IN)
		-- ====================================================================
		do
			local tab = catPlayer:AddTab("Character", "user", "Movement, survival & camera")
			local gbL = tab:AddLeftGroupbox("Survival & Movement")
			local gbR = tab:AddRightGroupbox("Camera & Lighting")

			gbL:AddToggle("CharAutoSprint", { Text = "Auto Sprint", Default = S.player.autoSprint, Tooltip = "Official CombatRequest Sprint (never mutates WalkSpeed)", Callback = function(v) S.player.autoSprint = v end })
			local tgSpeed = gbL:AddToggle("CharSpeedBoost", { Text = "WalkSpeed Bypass", Default = S.player.speedBoost, Tooltip = "Always apply custom WalkSpeed via CombatClient.updateWalkSpeed bypass", Callback = function(v) S.player.speedBoost = v end })
			local depSpeed = gbL:AddDependencyBox()
			depSpeed:SetupDependencies({ { tgSpeed, true } })
			depSpeed:AddSlider("CharWalkSpeed", { Text = "Bypass WalkSpeed", Default = S.player.walkSpeed, Min = 16, Max = 65, Rounding = 0, Suffix = " st/s", Callback = function(v) S.player.walkSpeed = v end })
			gbL:AddToggle("CharAutoRodeo", { Text = "Auto Rodeo (Mole Mount)", Default = S.player.autoRodeo, Tooltip = "Automatically balances inside green zone & braces dives during Giant Truffle Mole rodeo", Callback = function(v) S.player.autoRodeo = v end })
			gbL:AddToggle("CharNoclip", { Text = "Noclip (Risky)", Default = S.player.noclip, Tooltip = "Manual only — leave OFF for maximum anti-cheat safety", Callback = function(v) S.player.noclip = v end })
			local tgPot = gbL:AddToggle("CharAutoPot", {
				Text = "Auto Heal (Food + Potion)", Default = S.player.autoPotion,
				Tooltip = "Eats cooked fish/food (0 toxicity) when out of combat, uses Healing Potions in combat (spares Grilled Carp & Cardinal Heart)",
				Callback = function(v) S.player.autoPotion = v end,
			})
			local depPot = gbL:AddDependencyBox()
			depPot:SetupDependencies({ { tgPot, true } })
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
			local tab = catPlayer:AddTab("Safety", "shield-alert", "Staff guard, proximity & webhook")
			local gbL = tab:AddLeftGroupbox("Guards")
			local gbR = tab:AddRightGroupbox("Discord Webhook")

			local tgStaff = gbL:AddToggle("GuardStaff", { Text = "Staff / GM Guard", Default = S.guard.staffGuard, Tooltip = "Watches ReplicatedStorage.Shared.Admins & GameMaster flags", Callback = function(v) S.guard.staffGuard = v end })
			local depStaff = gbL:AddDependencyBox()
			depStaff:SetupDependencies({ { tgStaff, true } })
			depStaff:AddDropdown("GuardStaffAct", { Text = "On Staff Detected", Default = S.guard.staffAction, Values = { "Pause", "Hop", "Notify" }, Callback = function(v) S.guard.staffAction = v end })

			local tgProx = gbL:AddToggle("GuardProx", { Text = "Player Proximity Pause", Default = S.guard.playerProximity, Callback = function(v) S.guard.playerProximity = v end })
			local depProx = gbL:AddDependencyBox()
			depProx:SetupDependencies({ { tgProx, true } })
			depProx:AddSlider("GuardProxRng", { Text = "Proximity Radius", Default = S.guard.proximityRange, Min = 20, Max = 200, Rounding = 0, Suffix = "m", Callback = function(v) S.guard.proximityRange = v end })
			gbL:AddToggle("GuardBlockGroup", { Text = "Block Group Join Prompts", Default = S.guard.blockGroupPrompt, Tooltip = "Blocks DailyClient/ThanksClient community join modal popups", Callback = function(v) S.guard.blockGroupPrompt = v end })
			gbL:AddToggle("GuardBlockServerMove", { Text = "Block ServerMove Rollback", Default = S.guard.blockServerMove, Tooltip = "Disables MoveClient ServerMove rubberband listener (use carefully)", Callback = function(v)
				if type(ClientCtx.setBlockServerMove) == "function" then
					ClientCtx.setBlockServerMove(v)
				else
					S.guard.blockServerMove = v
				end
			end })
			ui.lblGuardStatus = gbL:AddLabel("Anti-Detect: Safe | Speed: 48 | Corrections: 0", true)

			local tgWh = gbR:AddToggle("WebhookOn", { Text = "Discord Webhook", Default = S.guard.webhookEnabled, Callback = function(v) S.guard.webhookEnabled = v end })
			local depWh = gbR:AddDependencyBox()
			depWh:SetupDependencies({ { tgWh, true } })
			depWh:AddInput("WebhookUrl", { Text = "Webhook URL", Default = S.guard.webhookUrl, Placeholder = "https://discord.com/api/webhooks/...", Callback = function(v) S.guard.webhookUrl = tostring(v or "") end })
			depWh:AddButton({ Text = "Test Webhook", Func = function()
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

			bindFlags(gbL, "EspTargets", "Show ESP", S.esp, {
				{ "Mobs", "mobs" },
				{ "Bosses", "bosses" },
				{ "Players", "players" },
				{ "Gathering Nodes", "gathering" },
				{ "Ground Drops", "drops" },
			})
			bindFlags(gbL, "EspStyle", "ESP Elements", S.esp, {
				{ "2D Boxes", "boxes" },
				{ "Names", "names" },
				{ "Distance", "distance" },
				{ "Health Bar", "healthBar" },
				{ "Tracers", "tracers" },
				{ "3D Chams", "chams" },
			})
			gbL:AddSlider("EspDist", { Text = "Max Distance", Default = S.esp.maxDist, Min = 100, Max = 1500, Rounding = 0, Suffix = "m", Callback = function(v) S.esp.maxDist = v end })

			local tgRadar = gbR:AddToggle("EspRadar", { Text = "2D Minimap Radar", Default = S.esp.radar, Callback = function(v) S.esp.radar = v end })
			local depRadar = gbR:AddDependencyBox()
			depRadar:SetupDependencies({ { tgRadar, true } })
			depRadar:AddSlider("EspRadarRng", { Text = "Radar Range", Default = S.esp.radarRange, Min = 60, Max = 500, Rounding = 0, Suffix = "m", Callback = function(v) S.esp.radarRange = v end })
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

			local gbPerf = tabCfg:AddLeftGroupbox("Multi-Account & Low-Power")
			local function touchPerf()
				if type(ClientCtx.syncLowPower) == "function" then
					ClientCtx.syncLowPower()
				end
			end
			local tgLp = gbPerf:AddToggle("PerfLowPower", {
				Text = "Low-Power Multi-Account Mode", Default = S.perf.lowPower,
				Tooltip = "Cuts GPU/CPU usage across 5+ windows via background 3D off, safe FPS cap & potato graphics",
				Callback = function(v) S.perf.lowPower = v; touchPerf(); notifyToggle("Low-Power Mode", v) end,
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
				Tooltip = "Automatically collapses Fluffy into compact pill after launch/autoload (great for 5-account AFK)",
				Callback = function(v) S.perf.autoMinimizeUi = v end,
			})
			gbPerf:AddDivider()
			gbPerf:AddButton({
				Text = "Save 5-Acc Auto Fish (Autoload All)",
				Tooltip = "Enables Auto Fish + Underground + Auto Cook + Auto Eat + Auto Parry + Low-Power + Auto-Min, then saves 'MultiFish' as Autoload for ALL accounts (preserves your Webhook URL)",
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
					setT("FishAutoBuyRod", true)
					setT("FishAutoCook", true)
					setT("FishAutoEatLuck", true)
					setT("FishAutoFreshBait", false)
					setT("FishWebhookOn", true)
					setO("FishWebhookMode", "All Catches")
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
						local okA, errA = SaveManager:SaveAutoloadConfig("MultiFish", "All")
						if O and O.SaveManager_ConfigList then
							pcall(function()
								O.SaveManager_ConfigList:SetValues(SaveManager:RefreshConfigList())
								O.SaveManager_ConfigList:SetValue("MultiFish")
							end)
						end
						if okA then
							notify("Multi-Account", "Saved 'MultiFish' as Autoload (All Accounts)! All windows will auto-fish on join.", 4.5)
						else
							notify("Multi-Account", "Saved 'MultiFish', but autoload failed: " .. tostring(errA), 4)
						end
					end)
				end,
			})
			gbPerf:AddButton({
				Text = "Clear All-Accounts Autoload",
				Tooltip = "Removes shared autoload so new windows start Idle",
				Func = function()
					if SaveManager and type(SaveManager.DeleteAutoLoadConfig) == "function" then
						local okD, errD = SaveManager:DeleteAutoLoadConfig("All")
						notify("Multi-Account", okD and "Cleared All-Accounts autoload." or tostring(errD), 3)
					end
				end,
			})
			ui.lblPerfStatus = gbPerf:AddLabel("Perf: Normal | 3D: ON | Focus: Yes | Cap: Off", true)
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
					autoBuyRod      = "FishAutoBuyRod",
					autoCook        = "FishAutoCook",
					autoEatLuck     = "FishAutoEatLuck",
					autoFreshBait   = "FishAutoFreshBait",
					autoParry       = "ParryEnabled",
					webhookEnabled  = "FishWebhookOn",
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
					webhookUrl       = "FishWebhookUrl",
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
					if cfg[k] ~= nil and not (k == "webhookUrl" and tostring(cfg[k]) == "") and O and O[id] and type(O[id].SetValue) == "function" then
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
					local fProf = tonumber(LocalPlayer:GetAttribute("FishingSkill")) or 0
					local cProf = tonumber(LocalPlayer:GetAttribute("CookingSkill")) or 0
					ui.lblFishStatus:SetText(("Fish: %s | Catches: %d (%d/hr)"):format(f.status, f.catches, f.fishPerHour or 0))
					if ui.lblFishStats then
						ui.lblFishStats:SetText(("Perf: %d | 2x: %d | Carp: %d | Hearts: %d | Joe:%d | Fish:%d Cook:%d"):format(f.perfects or 0, f.doubles or 0, f.blueCarps or 0, f.cardinals or 0, f.joeTurnIns or 0, fProf, cProf))
					end
				end
				if ui.lblGuardStatus and ClientCtx.MovementStatus then
					local ms = ClientCtx.MovementStatus
					local acBlocked = (ClientCtx.AcBypass and ClientCtx.AcBypass.getStats().stats.clientErrorsBlocked) or 0
					ui.lblGuardStatus:SetText(("Anti-Detect: Safe | Speed: %d | Corr: %d | AC Blocked: %d"):format(math.floor(ms.effectiveSpeed or 0), ms.serverCorrections or 0, acBlocked))
				end
				if ui.lblPerfStatus and ClientCtx.PerfState then
					local ps = ClientCtx.PerfState
					ui.lblPerfStatus:SetText(("Perf: %s | 3D: %s | Focus: %s | Cap: %s"):format(
						S.perf.lowPower and "Low-Power" or "Normal",
						ps.threeDOff and "OFF" or "ON",
						ps.windowFocused and "Yes" or "Bg",
						ps.fpsCap > 0 and (tostring(ps.fpsCap) .. "fps") or "Off"
					))
				end
				if ui.lblParryStats and PE then
					ui.lblParryStats:SetText(("Parry: %d | Dodge: %d | Hit: %d | Ping: %dms"):format(PE.perfectBlocks or 0, PE.perfectDodges or 0, PE.totalMisses or 0, pingMs))
				end
				if ui.lblLevelStatus and ClientCtx.Leveler then
					local lvState = ClientCtx.Leveler
					local curXp = tonumber(LocalPlayer:GetAttribute("XP")) or 0
					local maxXp = math.max(1, tonumber(LocalPlayer:GetAttribute("XPToNext")) or 1)
					local xpPct = math.floor((curXp / maxXp) * 100)
					local statPts = tonumber(LocalPlayer:GetAttribute("StatPoints")) or 0
					ui.lblLevelStatus:SetText("Status: " .. tostring(lvState.status or "Idle"))
					ui.lblLevelTarget:SetText("Target: " .. tostring(lvState.targetText or "-"))
					ui.lblLevelXp:SetText(("Level: %s | XP: %d / %d (%d%%)"):format(lv, curXp, maxXp, xpPct))
					ui.lblLevelRate:SetText(("Rate: %d XP/hr | Gained: +%d Lv"):format(lvState.xpPerHour or 0, lvState.levelsGained or 0))
					ui.lblLevelStats:SetText(("Stat Points: %d | Build: %s"):format(statPts, tostring(S.level.statBuild or "Off")))
				end
				local anyActive = S.level.enabled or S.farm.enabled or S.quest.enabled or S.parry.enabled or S.gather.enabled or S.fish.enabled
				Window:SetScriptStatus(anyActive and "Running" or "Idle", ("FPS %d · %dms"):format(math.floor(curFps), pingMs))
				if anyActive and type(Window.ReportScriptHeartbeat) == "function" then
					Window:ReportScriptHeartbeat()
				end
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
end)() end
