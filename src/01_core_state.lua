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
