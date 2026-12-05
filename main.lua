-- ============================================================================
-- FLUFFY (LINK START) — 01 CORE STATE, LOADER, THEMES, GLIDE ENGINE & DATA
-- ============================================================================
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
local ProximityPromptService= game:GetService("ProximityPromptService")
local VirtualInputManager   = game:GetService("VirtualInputManager")
local Stats                 = game:GetService("Stats")
local CoreGui               = game:GetService("CoreGui")

local LocalPlayer = Players.LocalPlayer
if not LocalPlayer then
	Players:GetPropertyChangedSignal("LocalPlayer"):Wait()
	LocalPlayer = Players.LocalPlayer
end

-- Clean orphaned Fluffy / ClientUI GUIs across gethui(), CoreGui & PlayerGui
do
	local names = {
		ClientTimingHud = true,
		ClientRadarGui = true,
		ClientLockOverlay = true,
		ClientHitbox3D = true,
		ClientParryHud = true,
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
	Version        = "1.0",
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
		positionMode      = "Behind",          -- "Behind" | "Orbit" | "Front" | "Above"
		attackDist        = 5.5,
		orbitSpeed        = 2.6,
		maxRange          = 180,
		hoverOffset       = 0.0,
		autoAttack        = true,
		autoCombo         = true,
		autoHeavy         = false,
		autoSkills        = false,
		skillSlots        = { ["1"] = true, ["2"] = true, ["3"] = true, ["4"] = true },
		autoUnsheathe     = true,
		autoCollectDrops  = true,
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
		pingWeight        = 0.90,
		predictVel        = true,
		hitboxCheck       = true,
		faceAttacker      = false,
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
		autoDialogue      = true,
		selectedQuest     = "Auto (Best Available)",
		preferKillQuests  = true,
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
	},

	travel = {
		glideSpeed        = 48,                -- Safe default <= 52 studs/s to avoid ServerMove rubberband
		safeStepMax       = 4.5,
		autoSettle        = true,
		selectedZone      = "F1 North Gate",
		selectedFloor     = 1,
	},

	player = {
		antiAfk           = true,              -- Safe VirtualUser anti-AFK (never touches Player.Idled!)
		autoSprint        = false,             -- Uses CombatRequest("Sprint", true), never writes WalkSpeed!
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
		playerProximity   = false,
		proximityRange    = 65,
		staffGuard        = true,              -- Uses ReplicatedStorage.Shared.Admins
		staffAction       = "Pause",           -- "Pause" | "Notify" | "Hop"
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
		radar             = false,
		radarRange        = 220,
		maxDist           = 450,
	},

	ui = {
		theme             = "Fluffy",
		notifySide        = "Right",
		hideName          = false,
		glideSpeed        = 48,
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
	return ch ~= nil and hrp ~= nil and hum ~= nil and hum.Health > 0 and ch:GetAttribute("Dead") ~= true
end

local function getPingSec()
	local ok, np = pcall(function() return LocalPlayer:GetNetworkPing() end)
	if ok and type(np) == "number" and np >= 0 and np < 2 then
		return np
	end
	local ok2, statPing = pcall(function()
		return Stats.Network.ServerStatsItem["Data Ping"]:GetValue() / 1000
	end)
	if ok2 and type(statPing) == "number" and statPing >= 0 and statPing < 2 then
		return statPing
	end
	return 0.06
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

local function isMobAlive(mob)
	if not mob or not mob.Parent then return false end
	local h = resolveMobHandle(mob) or mob
	if h:GetAttribute("Dead") == true then return false end
	if S.farm.skipLurking and (h:GetAttribute("Lurking") == true or h:GetAttribute("Burrowed") == true) then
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

local function getAllMobs(maxDist)
	local out = {}
	local mobsFolder = ReplicatedStorage:FindFirstChild("Mobs")
	if not mobsFolder then return out end
	local hrp = getHRP()
	local origin = hrp and hrp.Position or nil
	for _, h in ipairs(mobsFolder:GetChildren()) do
		if h:IsA("CFrameValue") and isMobAlive(h) then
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

local function setNoclipOwner(owner, on)
	_noclipOwners[owner] = on and true or nil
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

local function findGroundY(x, z, startY)
	local originY = (tonumber(startY) or 50) + 12
	local ignore = {}
	local ch = getChar()
	if ch then ignore[#ignore + 1] = ch end
	for _, fname in ipairs({ "ClientMobs", "ClientFX", "Hitboxes", "ClientVillagers", "ClientFamiliars", "ClientHeldItems", "GroundItems", "TraitFX", "WorldPolishFX" }) do
		local f = Workspace:FindFirstChild(fname)
		if f then ignore[#ignore + 1] = f end
	end
	local rp = RaycastParams.new()
	rp.FilterType = Enum.RaycastFilterType.Exclude
	rp.FilterDescendantsInstances = ignore
	rp.IgnoreWater = false
	local hit = Workspace:Raycast(Vector3.new(x, originY, z), Vector3.new(0, -240, 0), rp)
	if hit then
		return hit.Position.Y
	end
	return tonumber(startY) or 4
end

-- Monitor Remotes.ServerMove so glide backs off smoothly if server rubberbands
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
			local ms = ClientCtx.MovementStatus
			ms.serverCorrections = ms.serverCorrections + 1
			ms.lastCorrectionAt = os.clock()
			ms.lastCorrectionDist = disp
			ms.lastClassification = "server-correction"
			if S.guard.serverMoveBackoff then
				local curCap = ms.speedCap or S.travel.glideSpeed
				local nextCap = math.max(24, math.floor(curCap * 0.78))
				ms.speedCap = nextCap
				ms.effectiveSpeed = nextCap
			end
			-- Cancel active glide leg briefly so we don't fight the server pivot
			_moveToken = _moveToken + 1
		end
	end))
end)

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

-- Smooth cubic-ramped CFrame glide within server tolerance (never touches WalkSpeed)
local function moveToCFrame(targetCF, speedOpt, abortFn)
	if not isAliveEpoch() or typeof(targetCF) ~= "CFrame" then return false end
	local ch = getChar()
	local hrp = getHRP(ch)
	local hum = getHum(ch)
	if not ch or not hrp or not hum or hum.Health <= 0 then return false end

	_moveToken = _moveToken + 1
	local tok = _moveToken
	_moveActive = true
	ClientCtx.MovementStatus.active = true

	local baseSpeed = tonumber(speedOpt) or tonumber(S.travel.glideSpeed) or 48
	local cap = ClientCtx.MovementStatus.speedCap
	if type(cap) == "number" and cap > 0 then
		baseSpeed = math.min(baseSpeed, cap)
	end
	baseSpeed = math.clamp(baseSpeed, 16, 120)
	ClientCtx.MovementStatus.effectiveSpeed = baseSpeed

	setPhysicsHold("Glide", true)
	setNoclipOwner("Glide", true)

	local completed = false
	local startPos = hrp.Position
	local lastT = os.clock()
	local traveled = 0
	local totalDist = (targetCF.Position - startPos).Magnitude

	if totalDist <= 2.5 then
		hrp.AssemblyLinearVelocity = Vector3.zero
		ch:PivotTo(targetCF)
		completed = true
	else
		while isAliveEpoch() and tok == _moveToken do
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

			-- Re-read speed cap dynamically in case ServerMove backed off
			local curSpeed = baseSpeed
			if type(ClientCtx.MovementStatus.speedCap) == "number" then
				curSpeed = math.min(curSpeed, ClientCtx.MovementStatus.speedCap)
			end
			-- Smooth ease-in / ease-out ramp
			local curPos = hrp.Position
			local delta = targetCF.Position - curPos
			local rem = delta.Magnitude
			if rem <= 2.2 then
				hrp.AssemblyLinearVelocity = Vector3.zero
				ch:PivotTo(targetCF)
				completed = true
				break
			end

			local rampIn = math.clamp(traveled / 8, 0.35, 1)
			local rampOut = math.clamp(rem / 10, 0.30, 1)
			local effSpeed = curSpeed * math.min(rampIn, rampOut)
			local step = math.min(rem, effSpeed * dt, tonumber(S.travel.safeStepMax) or 4.5)
			local dir = delta.Unit
			local nextPos = curPos + dir * step
			traveled = traveled + step

			-- Keep player reasonably close to terrain when long-gliding
			if S.travel.autoSettle and rem > 12 then
				local gy = findGroundY(nextPos.X, nextPos.Z, nextPos.Y)
				if nextPos.Y < gy + 2.6 then
					nextPos = Vector3.new(nextPos.X, gy + 3.0, nextPos.Z)
				end
			end

			local lookDir = Vector3.new(dir.X, 0, dir.Z)
			local nextCF
			if lookDir.Magnitude > 0.02 then
				nextCF = CFrame.lookAt(nextPos, nextPos + lookDir.Unit)
			else
				nextCF = CFrame.new(nextPos) * hrp.CFrame.Rotation
			end

			hrp.AssemblyLinearVelocity = Vector3.zero
			hrp.AssemblyAngularVelocity = Vector3.zero
			ch:PivotTo(nextCF)
			RunService.Heartbeat:Wait()
		end
	end

	if tok == _moveToken then
		_moveActive = false
		ClientCtx.MovementStatus.active = false
		setPhysicsHold("Glide", false)
		setNoclipOwner("Glide", false)
		local curHrp = getHRP()
		if curHrp then
			curHrp.AssemblyLinearVelocity = Vector3.zero
		end
	end
	return completed and tok == _moveToken and isAliveEpoch()
end

local function moveToXZ(x, z, yHint, speedOpt, abortFn)
	local gy = findGroundY(x, z, yHint or 40)
	return moveToCFrame(CFrame.new(x, gy + 3.2, z), speedOpt, abortFn)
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
ClientCtx.getMobDisplayName = getMobDisplayName
ClientCtx.getMobId          = getMobId
ClientCtx.getAllMobs         = getAllMobs
ClientCtx.getSpawnZoneNames = getSpawnZoneNames
ClientCtx.getSpawnZoneCFrame= getSpawnZoneCFrame
ClientCtx.getSpawnZoneForMob= getSpawnZoneForMob
ClientCtx.setNoclipOwner    = setNoclipOwner
ClientCtx.isNoclipActive    = isNoclipActive
ClientCtx.setPhysicsHold    = setPhysicsHold
ClientCtx.findGroundY       = findGroundY
ClientCtx.cancelMove        = cancelMove
ClientCtx.isMoveActive      = isMoveActive
ClientCtx.moveToCFrame      = moveToCFrame
ClientCtx.moveToXZ          = moveToXZ

-- ============================================================================
-- FLUFFY (LINK START) — 02 COMBAT ACTION LOOP, AUTO FARM & DROP COLLECTION
-- ============================================================================
do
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
	local getSpawnZoneCFrame= ClientCtx.getSpawnZoneCFrame
	local getSpawnZoneForMob= ClientCtx.getSpawnZoneForMob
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
		nextSkillAt       = 0,
		skillCooldowns    = {},
		orbitAngle        = 0,
		lastLoopT         = os.clock(),
	}
	ClientCtx.Combat = Combat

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

	local function computeFarmTargetCF(mob, dt)
		local cf = getMobCF(mob)
		if not cf then return nil end
		local reach = getMobReach(mob)
		local dist = reach + (tonumber(S.farm.attackDist) or 5.5)
		local yOff = tonumber(S.farm.hoverOffset) or 0
		local mode = S.farm.positionMode or "Behind"

		local pos
		if mode == "Orbit" then
			Combat.orbitAngle = (Combat.orbitAngle + (tonumber(S.farm.orbitSpeed) or 2.6) * dt) % (math.pi * 2)
			pos = cf.Position + Vector3.new(math.cos(Combat.orbitAngle) * dist, yOff, math.sin(Combat.orbitAngle) * dist)
		elseif mode == "Front" then
			pos = (cf * CFrame.new(0, yOff, -dist)).Position
		elseif mode == "Above" then
			pos = cf.Position + Vector3.new(0, math.max(dist + 2, 7) + yOff, 0)
		else -- "Behind"
			pos = (cf * CFrame.new(0, yOff, dist)).Position
		end
		local lookAt = Vector3.new(cf.Position.X, pos.Y, cf.Position.Z)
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

		-- Try Hotbar Skills first if enabled & SP available
		if S.farm.autoSkills and now >= Combat.nextSkillAt then
			local hs = LS.ps("HotbarState")
			local wType = LocalPlayer:GetAttribute("WeaponType")
			local sp = tonumber(LocalPlayer:GetAttribute("SP")) or 0
			if hs and type(hs.skillAt) == "function" and sp >= 1 then
				for slot = 1, 6 do
					if S.farm.skillSlots[tostring(slot)] then
						local sk = hs.skillAt(slot)
						if sk and sk.weapon == wType then
							local cdAt = Combat.skillCooldowns[sk.id] or 0
							if now >= cdAt then
								Combat.attackSeq = Combat.attackSeq + 1
								local seq = Combat.attackSeq
								local wu = tonumber(sk.windup) or 0.5
								local mot = tonumber(sk.motion) or 0.35
								pcall(cr.FireServer, cr, "Skill", slot, aimDir, seq)
								Combat.skillCooldowns[sk.id] = now + (tonumber(sk.cooldown) or 6)
								Combat.nextSkillAt = now + wu + mot + 0.55
								Combat.nextSwingAt = now + wu + mot + 0.15
								task.delay(math.max(wu, 0.15), function()
									if isAliveEpoch() then
										pcall(cr.FireServer, cr, "SkillRelease", nil, slot)
									end
								end)
								return
							end
						end
					end
				end
			end
		end

		-- Basic Combo / Heavy rotation using CombatConfig.Combos timings
		if S.farm.autoAttack and now >= Combat.nextSwingAt then
			local cc = LS.shared("CombatConfig")
			local wType = LocalPlayer:GetAttribute("WeaponType") or "OneHandedSword"
			local comboTbl = cc and cc.Combos and cc.Combos[wType]
			local maxHits = type(comboTbl) == "table" and #comboTbl or 4

			if S.farm.autoCombo then
				Combat.comboIdx = (Combat.comboIdx % maxHits) + 1
			else
				Combat.comboIdx = 1
			end

			local mv = type(comboTbl) == "table" and comboTbl[Combat.comboIdx]
			local wu = (mv and tonumber(mv.windup)) or 0.32
			local mot = (mv and tonumber(mv.motion)) or 0.14
			local endLag = (Combat.comboIdx == maxHits and mv and tonumber(mv.endlag)) or 0.08

			Combat.attackSeq = Combat.attackSeq + 1
			local moveTag = "Combo" .. tostring(Combat.comboIdx)
			if S.farm.autoHeavy and Combat.comboIdx == maxHits then
				moveTag = "Heavy"
			end

			pcall(cr.FireServer, cr, "Attack", moveTag, aimDir, Combat.attackSeq)
			Combat.nextSwingAt = now + wu + mot + endLag
		end
	end

	-- Reusable single-step engagement (shared by Auto Farm & Auto Quest)
	local function engageTargetStep(target, dt, isActiveFn)
		local now = os.clock()
		local pe = ClientCtx.PE
		if pe and type(pe.defendingUntil) == "number" and now < pe.defendingUntil then
			Combat.status = "Defending"
			RunService.Heartbeat:Wait()
			return
		end

		local hrp = getHRP()
		local ch = getChar()
		local desiredCF = computeFarmTargetCF(target, dt)
		if hrp and ch and desiredCF then
			local dist = (desiredCF.Position - hrp.Position).Magnitude
			if dist > 20 and S.farm.useSmoothGlide then
				Combat.status = "Gliding -> " .. getMobDisplayName(target)
				moveToCFrame(desiredCF, nil, function()
					if (type(isActiveFn) == "function" and not isActiveFn()) or isGuardPaused() or (not isMobAlive(target)) then
						return true
					end
					local liveCF = getMobCF(target)
					if liveCF and (liveCF.Position - desiredCF.Position).Magnitude > 24 then
						return true
					end
					return false
				end)
			elseif dist > 2.2 then
				local step = math.min(dist, math.max(S.travel.glideSpeed, 28) * dt)
				local nextPos = hrp.Position + (desiredCF.Position - hrp.Position).Unit * step
				local mcf = getMobCF(target)
				local look = mcf and Vector3.new(mcf.Position.X, nextPos.Y, mcf.Position.Z) or (nextPos + hrp.CFrame.LookVector)
				hrp.AssemblyLinearVelocity = Vector3.zero
				ch:PivotTo(CFrame.lookAt(nextPos, look))
			else
				local mcf = getMobCF(target)
				if mcf then
					local look = Vector3.new(mcf.Position.X, hrp.Position.Y, mcf.Position.Z)
					if (look - hrp.Position).Magnitude > 0.1 then
						ch:PivotTo(CFrame.lookAt(hrp.Position, look))
					end
				end
			end
		end

		local mcf = getMobCF(target)
		if hrp and mcf and (mcf.Position - hrp.Position).Magnitude <= (getMobReach(target) + (tonumber(S.farm.attackDist) or 5.5) + 4) then
			fireCombatRotation(target)
		end
	end
	Combat.engageTargetStep = engageTargetStep
	Combat.fireCombatRotation = fireCombatRotation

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
		if not target or not isMobAlive(target) then
			-- 1) Prefer mobs inside Scan Range
			target = pickFarmTarget(false)
			-- 2) If none in range, search ALL live mobs on the floor & glide to them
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

	-- Auto Collect GroundItems / RareDrops + TakeAllDropped loop
	local lastTakeAllAt = 0
	spawnLoop("AutoCollectDrops", function()
		if not S.farm.autoCollectDrops or isGuardPaused() or not isLocalAlive() then
			task.wait(0.6)
			return
		end
		local hrp = getHRP()
		if not hrp then task.wait(0.5); return end
		local foundNear = false
		for _, folderName in ipairs({ "GroundItems", "RareDrops" }) do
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
end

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
do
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
					local maxRng, maxWid = 8, 8
					if type(sk.hits) == "table" then
						for _, h in ipairs(sk.hits) do
							if type(h) == "table" and type(h.at) == "number" then
								maxRng = math.max(maxRng, tonumber(h.range) or 8)
								maxWid = math.max(maxWid, tonumber(h.width) or 8)
								hitList[#hitList + 1] = {
									at    = h.at,
									range = tonumber(h.range) or 8,
									width = tonumber(h.width) or 8,
									area  = tonumber(h.area),
									cutAt = tonumber(h.cutAt),
								}
							end
						end
					end
					if #hitList == 0 then
						hitList[1] = { at = math.max(mot * 0.5, 0.1), range = maxRng, width = maxWid }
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
									hits        = hitCount,
									hitsTable   = type(a.hits) == "table" and a.hits or nil,
									blows       = type(a.blows) == "table" and a.blows or nil,
									tell        = tell,
									unblockable = isUnblockable,
									relentless  = a.relentless == true,
									noAutoParry = a.noAutoParry == true,
									feint       = a.feint ~= nil,
									feintTarget = type(a.feint) == "string" and a.feint or nil,
									range       = rng,
									width       = wid,
									radius      = rad,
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
end

-- ============================================================================
-- FLUFFY (LINK START) — 04 TIMING RUNTIME, ALL BOSS/PVP MOVES, CLASH & 3D HITBOX
-- ============================================================================
do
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
	local lastParryAttacker = nil
	local lastDefendedAnimId = nil
	local blockSeqToken = 0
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
		if isFriendlyOrDead(actor) then return false end
		local isMob = actor:IsA("CFrameValue") or resolveMobHandle(actor) ~= nil
		if isMob then
			return S.parry.parryMobs == true
		end
		local po = LS.shared("PlayerOf")
		local p = po and type(po.character) == "function" and po.character(actor) or Players:GetPlayerFromCharacter(actor)
		if p then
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
		return math.clamp(p * (tonumber(S.parry.pingWeight) or 0.90), 0, 0.32)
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

	local function isPointInThreatGeo(playerPos, originCF, geo, extraPad)
		if not playerPos or not originCF or not geo then return false end
		local pad = (tonumber(extraPad) or 0) + (tonumber(S.parry.extraRange) or 3.5)
		local shape = geo.shape or "cone"
		local rng = (tonumber(geo.range) or 10) + pad
		local off = tonumber(geo.offset) or 0

		local refCF = applyGeoOffsetCF(originCF, geo)
		local localPt = refCF:PointToObjectSpace(playerPos)
		local horizDist = Vector3.new(localPt.X, 0, localPt.Z).Magnitude
		local halfH = (tonumber(geo.height) or getCombatConsts().hitboxHeight) * 0.5 + 3.5
		if math.abs(localPt.Y) > halfH then return false end

		if shape == "circle" or shape == "sphere" or shape == "aoe" then
			local centerZ = -off
			local d = Vector2.new(localPt.X, localPt.Z - centerZ).Magnitude
			return d <= rng
		elseif shape == "ring" then
			local innerR = math.max((tonumber(geo.innerRadius) or 0) - pad, 0)
			local outerR = (tonumber(geo.outerRadius) or rng) + pad
			return horizDist >= innerR and horizDist <= outerR
		elseif shape == "lane" or shape == "box" then
			local wid = (tonumber(geo.width) or 8) + pad * 1.4
			local zMin = -rng - off
			local zMax = 2.5 + pad * 0.5 - off
			return math.abs(localPt.X) <= wid * 0.5 and localPt.Z >= zMin and localPt.Z <= zMax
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
		local myPos = hrp.Position
		local leadT = math.clamp(eta or 0, 0, 0.55)
		if S.parry.predictVel then
			myPos = myPos + hrp.AssemblyLinearVelocity * (leadT * 0.65)
		end

		local originCF = item.fixedOriginCF
		if not originCF then
			local acf = getActorCF(item.attacker)
			if not acf then return false end
			if S.parry.predictVel then
				local vel = getActorVel(item.attacker)
				acf = acf + vel * (leadT * 0.65)
			end
			originCF = acf
		end

		if item.geo and item.geo.shape == "ring" and item.ringSpeed and item.ringStartAt then
			local elapsed = math.max((os.clock() + leadT) - item.ringStartAt, 0)
			local rNow = elapsed * item.ringSpeed
			local band = (item.ringBand or 5) * 0.5 + (tonumber(S.parry.extraRange) or 3.5)
			local d = (Vector3.new(myPos.X, 0, myPos.Z) - Vector3.new(originCF.Position.X, 0, originCF.Position.Z)).Magnitude
			return math.abs(d - rNow) <= band
		end

		return isPointInThreatGeo(myPos, originCF, item.geo, 0)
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
		local rem = LS.getRemotes()
		local cr = rem and rem.CombatRequest
		if cr and cr:IsA("RemoteEvent") then
			pcall(cr.FireServer, cr, "Block", false)
		end
	end

	local function canParryNow(char, now)
		if not S.parry.parryEnabled then return false end
		if char:GetAttribute("Sheathed") == true then return false end
		if typeof(LocalPlayer:GetAttribute("WeaponId")) ~= "string" then return false end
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
		local isUnblockable = (item.forceDodge == true or item.unblockable == true) and S.parry.dodgeUnblockables
		local action = "Block"

		if S.parry.mode == "Dodge Only" or isUnblockable then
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
			if canParryNow(char, now) then
				action = "Block"
			elseif canDodgeNow(char, now) then
				action = "Dodge"
			else
				return false
			end
		end

		if action == "Block" and not canParryNow(char, now) then
			if char:GetAttribute("Sheathed") == true and S.farm.autoUnsheathe then
				pcall(cr.FireServer, cr, "Sheathe", false)
			end
			if S.parry.mode ~= "Parry Only" and canDodgeNow(char, now) then
				action = "Dodge"
			else
				return false
			end
		end

		if action == "Dodge" and not canDodgeNow(char, now) then
			if not isUnblockable and S.parry.mode ~= "Dodge Only" and canParryNow(char, now) then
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
					char:PivotTo(CFrame.lookAt(hrp.Position, hrp.Position + toAtt.Unit))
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
				if item.hitAt <= blockReleaseAt then
					return true
				end
				return false
			elseif blockingActive and item.noAutoParry then
				-- Fresh parry required (e.g. VenomTempest)
				releaseBlock()
			end

			local stunAttr = char:GetAttribute("StunnedUntil")
			local isStunned = type(stunAttr) == "number" and srvNow < stunAttr
			local blockArg = isStunned and "parry" or true
			local ok = pcall(cr.FireServer, cr, "Block", blockArg)
			if not ok then return false end

			local holdSec = math.clamp((tonumber(S.parry.holdMs) or 210) / 1000, 0.14, cc.parryWindow + cc.tapBlock)
			blockingActive = true
			lastParryAt = now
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

		-- Deduplicate same attacker + source within 0.08s
		for _, q in ipairs(queue) do
			if q.attacker == spec.attacker and q.source == spec.source and math.abs(q.hitAt - hitAt) < 0.08 then
				return q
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

		-- A. Auto Clash & Auto Pin (Bosses & PvP)
		if evName == "ClashStart" then
			local char = getChar()
			local a1, a2 = args[1], args[2]
			if char and (a1 == char or a2 == char) then
				activeClash = true
				if S.parry.enabled and S.parry.autoClash and cr then
					local beats = args[6]
					if type(beats) == "table" then
						for _, bTime in ipairs(beats) do
							if type(bTime) == "number" then
								local d = math.max(bTime - Workspace:GetServerTimeNow(), 0.02)
								task.delay(d, function()
									if isAliveEpoch() and activeClash and S.parry.autoClash then
										pcall(cr.FireServer, cr, "ClashPress", Workspace:GetServerTimeNow())
									end
								end)
							end
						end
					end
					PE.pushLog("CLASH", a1 == char and a2 or a1, "ClashStart", { note = "AutoClash" })
				end
			end
			return
		end
		if evName == "ClashMark" then
			if activeClash and S.parry.enabled and S.parry.autoClash and cr then
				local beatTime = args[3]
				if type(beatTime) == "number" then
					local d = math.max(beatTime - Workspace:GetServerTimeNow(), 0.01)
					task.delay(d, function()
						if isAliveEpoch() and activeClash and S.parry.autoClash then
							pcall(cr.FireServer, cr, "ClashPress", Workspace:GetServerTimeNow())
						end
					end)
				end
			end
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

				if S.parry.enabled and S.parry.autoCounter and not isFriendlyOrDead(att) and cr then
					local hrp = getHRP(char)
					local acf = getActorCF(att)
					if hrp and acf and (acf.Position - hrp.Position).Magnitude <= 14 then
						local dir = Vector3.new(acf.Position.X - hrp.Position.X, 0, acf.Position.Z - hrp.Position.Z)
						if dir.Magnitude > 0.1 then
							task.defer(function()
								pcall(cr.FireServer, cr, "Attack", "Combo1", dir.Unit, 9001 + (nextSeq % 900))
							end)
						end
					end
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

			local isUnblockable = (atk and atk.unblockable)
				or (tellStr == "unblockable" or tellStr == "deathblow")
				or (attackId == "deathblow" or attackId == "unblockable")
			local scale = tonumber(handle:GetAttribute("Scale")) or 1
			local atLeft  = (atk and atk.atLeft or 0) * scale
			local atAhead = (atk and atk.atAhead or 0) * scale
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
						geo         = { shape = "circle", range = (tonumber(tp.crash.radius) or 16) * scale, offset = 0 },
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
							and { shape = "circle", range = (step.leap and tonumber(step.leap.radius) or 16) * scale, offset = 0 }
							or  { shape = "lane", range = (atk.range or 24) * scale, width = (atk.width or 28) * scale, offset = 0 }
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

			-- 2. Continuous Charge / LogRoll (register for real-time swept-capsule TTC!)
			if atk and (atk.kind == "charge" or atk.kind == "logroll") then
				local dur = (atk.duration and atk.duration > 0) and atk.duration or (atk.roll and atk.roll.time) or 0.8
				local spd = (atk.speed and atk.speed > 0) and atk.speed or 42
				local wid = (atk.width or 7) * scale
				activeCharges[handle] = {
					handle      = handle,
					source      = moveLabel,
					width       = wid,
					speed       = spd,
					startsAt    = now + totalWindup,
					endsAt      = now + totalWindup + dur + 0.15,
					unblockable = isUnblockable,
					hitFired    = false,
				}
				-- Also enqueue initial telegraph if already point-blank
				enqueueThreat({
					attacker    = handle,
					source      = moveLabel,
					geoSource   = "MOBDATA_CHARGE",
					geo         = { shape = "lane", range = math.min((atk.range or 18) * scale, 16), width = wid, offset = 0 },
					hitAt       = now + totalWindup,
					forceDodge  = isUnblockable,
					unblockable = isUnblockable,
				})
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
					radius     = rad * scale,
					again      = again,
					nextTickAt = now + totalWindup,
					endsAt     = now + totalWindup + dur,
				}
				enqueueThreat({
					attacker   = handle,
					source     = moveLabel,
					geoSource  = "BOSS_WHIRL",
					geo        = { shape = "circle", range = rad * scale, offset = 0 },
					hitAt      = now + totalWindup,
					relentless = true,
					isMulti    = true,
				})
				return
			end

			-- 4. Leap (telegraph + airborne duration + offset landing radius)
			if atk and atk.kind == "leap" then
				local dur = (atk.duration and atk.duration > 0) and atk.duration or 0.6
				enqueueThreat({
					attacker    = handle,
					source      = moveLabel,
					geoSource   = "MOBDATA_LEAP",
					geo         = { shape = "circle", range = (atk.radius or atk.range or 14) * scale, atLeft = atLeft, atAhead = atAhead, offset = 0 },
					hitAt       = now + totalWindup + dur,
					forceDodge  = isUnblockable,
					unblockable = isUnblockable,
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

			-- 6. HammerThrow / Throw / Growth / Snore / Ensnare / AoE / Melee (with exact atLeft/atAhead!)
			local geo
			if atk then
				if atk.kind == "aoe" or atk.kind == "snore" or atk.kind == "ensnare" then
					local r = (atk.snore and atk.snore.radius) or atk.radius or atk.range or 14
					geo = { shape = "circle", range = r * scale, atLeft = atLeft, atAhead = atAhead, offset = 0 }
				elseif atk.kind == "hammerThrow" or atk.kind == "throw" or atk.kind == "growth" then
					geo = { shape = "lane", range = (atk.range or 30) * scale, width = (atk.width or 9) * scale, atLeft = atLeft, atAhead = atAhead, offset = 0 }
				else
					geo = { shape = "lane", range = (atk.range or 10) * scale, width = (atk.width or 9) * scale, atLeft = atLeft, atAhead = atAhead, offset = 0 }
				end
			else
				geo = { shape = "cone", range = 12 * scale, angle = 155, offset = 0 }
			end

			local clipMap = type(mobId) == "string" and PE.mobClipDb[mobId] or nil
			local clipName = atk and (atk.clipAs or atk.id) or attackId
			local clip = (clipMap and type(clipName) == "string") and clipMap[clipName] or nil

			if clip and type(clip.impact) == "table" and #clip.impact > 1 then
				local wu = clip.windup > 0 and clip.windup or totalWindup
				for hIdx, impT in ipairs(clip.impact) do
					local delta = math.max(impT - wu, 0)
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
				enqueueThreat({
					attacker    = handle,
					source      = moveLabel,
					geoSource   = atk and "MOBDATA" or "TELEGRAPH_GENERIC",
					geo         = geo,
					hitAt       = now + totalWindup,
					forceDodge  = isUnblockable,
					unblockable = isUnblockable,
					relentless  = isRelentless,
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
				activeCharges[handle] = {
					handle = handle, source = "Charge", width = 8, speed = 42,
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
			local pos, radius, duration, tell, srcMob = args[1], args[2], args[3], args[4], args[5]
			if typeof(pos) == "Vector3" and type(radius) == "number" and type(duration) == "number" then
				local isUnblock = (tell == "unblockable" or tell == "deathblow")
				enqueueThreat({
					attacker      = srcMob or "AoE",
					source        = "AoE Zone",
					geoSource     = "SERVER_AOE",
					fixedOriginCF = CFrame.new(pos),
					geo           = { shape = "circle", range = radius, offset = 0 },
					hitAt         = now + math.max(duration, 0.05),
					forceDodge    = isUnblock,
					unblockable   = isUnblock,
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
							geo           = { shape = "ring", range = maxReach or 200 },
							ringSpeed     = speed,
							ringBand      = tonumber(band) or 5,
							ringStartAt   = now,
							hitAt         = now + math.max(d / speed, 0.03),
							forceDodge    = true,
							unblockable   = true,
						})
					end
				end
			end
			return
		end

		-- D. Player PvP Special Events (HammerThrow, DragonLeap, HammerSplash, SkillMotion, Action)
		if evName == "HammerThrow" or evName == "NPCHammerThrow" then
			local actor, fromPos, toPos = args[1], args[2], args[3]
			if actorAllowed(actor) and typeof(fromPos) == "Vector3" and typeof(toPos) == "Vector3" then
				local delta = toPos - fromPos
				local dist = delta.Magnitude
				local spd = (evName == "NPCHammerThrow") and 170 or 120
				if dist > 1 then
					activeProjectiles["ham_" .. tostring(nextSeq + 1)] = {
						shooter = actor, weaponId = "HammerThrow", origin = fromPos,
						vel = delta.Unit * spd, gravity = 0, bornAt = now,
						expiresAt = now + (dist / spd) + 0.6,
						unblockable = (evName == "NPCHammerThrow"),
					}
				end
			end
			return
		end

		if evName == "HammerSplash" and S.parry.parryAoE then
			local pos = args[1]
			if typeof(pos) == "Vector3" then
				enqueueThreat({
					attacker      = "HammerSplash",
					source        = "HammerSplash",
					geoSource     = "PVP_SPLASH",
					fixedOriginCF = CFrame.new(pos),
					geo           = { shape = "circle", range = 10, offset = 0 },
					hitAt         = now + 0.12,
				})
			end
			return
		end

		-- Exact zero-latency Player SkillMotion (replaces windup estimate, feint-proof!)
		if evName == "SkillMotion" then
			local rawActor, skillId = args[1], args[2]
			if not actorAllowed(rawActor) or type(skillId) ~= "string" then return end
			cancelAttackerThreats(rawActor, nil, "SKILL_WINDUP")
			local sk = PE.skillById[skillId]
			if sk then
				for idx, h in ipairs(sk.hits) do
					local geo = h.area
						and { shape = "circle", range = h.area, atAhead = math.max((h.range or 8) - h.area, 0), offset = 0 }
						or  { shape = "lane", range = h.range or sk.range, width = h.width or sk.width, offset = 0 }
					enqueueThreat({
						attacker    = rawActor,
						source      = sk.name,
						geoSource   = "PVP_SKILLMOTION",
						geo         = geo,
						hitAt       = now + (h.at or 0.08),
						forceDodge  = sk.unblockable,
						unblockable = sk.unblockable,
						isMulti     = idx > 1,
					})
				end
			end
			return
		end

		-- Full PvP Player & Bot Actions ("Action", actor, subKind, weaponType, moveKey, speedTag)
		if evName == "Action" then
			local rawActor, subKind, weaponType, moveKey, speedTag = args[1], args[2], args[3], args[4], args[5]
			if not actorAllowed(rawActor) then return end
			local cc = LS.shared("CombatConfig")
			local po = LS.shared("PlayerOf")
			local hs = LS.shared("HolySword")
			local pl = po and type(po.character) == "function" and po.character(rawActor) or Players:GetPlayerFromCharacter(rawActor)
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
							geo         = { shape = "lane", range = h.range or sk.range, width = h.width or sk.width, offset = 0 },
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
							local r = tonumber(g.range) or 10
							p.Size = Vector3.new(2.2, r * 2, r * 2)
						else
							local rng = tonumber(g.range) or 10
							local wid = tonumber(g.width) or 8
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
					else
						local rng = tonumber(g.range) or 10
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

		-- Swept-capsule TTC for active charging mobs (Boar, Bear, Illfang Rush, SkullReaper Charge)
		for handle, ch in pairs(activeCharges) do
			if now >= ch.endsAt or not handle.Parent or isFriendlyOrDead(handle) then
				activeCharges[handle] = nil
			elseif now >= ch.startsAt - 0.05 and not ch.hitFired then
				local acf = getActorCF(handle)
				if acf then
					local vel = getActorVel(handle)
					if vel.Magnitude < 5 then vel = acf.LookVector * ch.speed end
					local ttc = computeProjectileTTC(acf.Position, vel, ch.width * 0.5, hrp.Position, hrp.AssemblyLinearVelocity, 2.6, 0.9)
					if ttc then
						ch.hitFired = true
						enqueueThreat({
							attacker    = handle,
							source      = ch.source,
							geoSource   = "SWEPT_CHARGE_TTC",
							geo         = { shape = "circle", range = ch.width + 6, offset = 0 },
							hitAt       = now + ttc,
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

		local pingComp = effectivePingComp()
		local leadSec = (tonumber(S.parry.leadMs) or 10) / 1000
		local minReact = (tonumber(S.parry.minReactMs) or 15) / 1000
		local cc = getCombatConsts()
		local parryOpenWindow = math.clamp((cc.parryWindow * 0.42) + leadSec + pingComp, 0.08, cc.parryWindow + 0.04)
		local dodgeOpenWindow = math.clamp((cc.dodgePerfect * 0.55) + leadSec + pingComp, 0.08, cc.dodgeIFrames)

		for _, item in ipairs(queue) do
			local eta = item.hitAt - now
			local triggerWin = item.forceDodge and dodgeOpenWindow or parryOpenWindow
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
end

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
						ch:PivotTo(CFrame.lookAt(hrp.Position, hrp.Position + flat.Unit))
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
do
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

	local function getNPCCFrame(npcId)
		local m = findVillagerNPC(npcId)
		if m and m:IsA("PVInstance") then
			return m:GetPivot()
		end
		-- Fallback: resolve static node position from Shared.VillagerData
		local vd = LS.shared("VillagerData")
		if type(vd) == "table" then
			for _, town in pairs(vd) do
				if type(town) == "table" and type(town.villagers) == "table" and type(town.nodes) == "table" then
					for _, v in ipairs(town.villagers) do
						if type(v) == "table" and v.id == npcId then
							local nodeName = nil
							if type(v.home) == "string" and type(town.spots) == "table" and type(town.spots[v.home]) == "table" then
								nodeName = town.spots[v.home].node
							end
							local raw = (nodeName and town.nodes[nodeName]) or town.nodes[v.home]
							local pos = parseVec3(raw)
							if pos then return CFrame.new(pos) end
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

	local function pickDialogueChoice(npc, node, opts)
		local responses = nil
		local nd = LS.shared("NPCData")
		if type(nd) == "table" and type(nd[npc]) == "table" and type(nd[npc].nodes) == "table" then
			local nDef = nd[npc].nodes[node]
			if type(nDef) == "table" and type(nDef.responses) == "table" then
				responses = nDef.responses
			end
		end
		if type(opts) == "table" and #opts > 0 then
			-- Merge/use opts directly if it already contains action metadata
			if type(opts[1]) == "table" and (opts[1].action ~= nil or opts[1].next ~= nil) then
				responses = opts
			elseif not responses then
				responses = opts
			end
		end
		if type(responses) ~= "table" or #responses == 0 then
			return nil
		end

		local wantQ = QR.desiredQuestId
		-- Priority 1: CompleteQuest
		if S.quest.autoTurnIn or S.quest.enabled then
			for i, r in ipairs(responses) do
				if type(r) == "table" and r.action == "CompleteQuest" then
					if not wantQ or r.quest == wantQ then return i end
				end
			end
			for i, r in ipairs(responses) do
				if type(r) == "table" and r.action == "CompleteQuest" then return i end
			end
		end
		-- Priority 2: StartQuest
		if S.quest.autoAccept or S.quest.enabled then
			for i, r in ipairs(responses) do
				if type(r) == "table" and r.action == "StartQuest" then
					if not wantQ or r.quest == wantQ then return i end
				end
			end
			if S.quest.autoAccept then
				for i, r in ipairs(responses) do
					if type(r) == "table" and r.action == "StartQuest" then return i end
				end
			end
		end
		-- Priority 3: Advance dialogue / Talk objective
		for i, r in ipairs(responses) do
			if type(r) == "table" and (r.action == "Talk" or not isClosingChoice(r)) then
				return i
			end
		end
		return nil
	end

	-- Listen to QuestEvent("Dialogue", npc, node, options) to smart-advance quests
	task.spawn(function()
		local rem = LS.getRemotes()
		local qe = rem and rem.QuestEvent
		local qr = rem and rem.QuestRequest
		if not qe or not qr then return end

		regConn(qe.OnClientEvent:Connect(function(evName, npc, node, opts)
			if not isAliveEpoch() then return end
			if not (S.quest.autoDialogue or S.quest.enabled) then return end
			if evName ~= "Dialogue" or type(npc) ~= "string" or type(node) ~= "string" then return end
			QR.lastDialogueAt = os.clock()
			task.delay(0.18, function()
				if not isAliveEpoch() then return end
				local idx = pickDialogueChoice(npc, node, opts)
				if idx then
					pcall(qr.FireServer, qr, "Choose", npc, node, idx)
				else
					pcall(qr.FireServer, qr, "Close")
				end
			end)
		end))
	end)

	function ClientCtx.talkToNPC(npcId, abortFn)
		local cf = getNPCCFrame(npcId)
		local rem = LS.getRemotes()
		local qr = rem and rem.QuestRequest
		if not qr then return false end
		local hrp = getHRP()
		if cf and hrp and (cf.Position - hrp.Position).Magnitude > 9 then
			moveToCFrame(cf * CFrame.new(0, 1.5, -4), nil, function()
				return (not isAliveEpoch()) or isGuardPaused() or (type(abortFn) == "function" and abortFn())
			end)
		end
		hrp = getHRP()
		if cf and hrp and (cf.Position - hrp.Position).Magnitude <= 16 then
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

	local function findMobById(mobId)
		local hrp = getHRP()
		if not hrp or type(mobId) ~= "string" then return nil end
		local mobs = getAllMobs(nil)
		local best, bestD = nil, math.huge
		for _, h in ipairs(mobs) do
			if getMobId(h) == mobId then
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

	local function findGatherNodeForItem(itemId)
		local hrp = getHRP()
		if not hrp then return nil end
		local lsd = LS.shared("LifeSkillData")
		local itemLow = type(itemId) == "string" and itemId:lower() or ""
		local best, bestD = nil, math.huge
		for _, node in ipairs(CollectionService:GetTagged("GatherNode")) do
			if node:IsA("PVInstance") and node:GetAttribute("Depleted") ~= true then
				local info = (lsd and type(lsd.node) == "function") and select(2, pcall(lsd.node, node)) or nil
				local matched = false
				if type(info) == "table" then
					if info.item == itemId or info.drop == itemId or info.id == itemId then
						matched = true
					elseif type(info.drops) == "table" then
						for _, dr in ipairs(info.drops) do
							if dr == itemId or (type(dr) == "table" and dr.item == itemId) then
								matched = true
								break
							end
						end
					end
				end
				if not matched and itemLow ~= "" and node.Name:lower():find(itemLow, 1, true) then
					matched = true
				end
				if matched then
					local d = (node:GetPivot().Position - hrp.Position).Magnitude
					if d < bestD then
						best = node
						bestD = d
					end
				end
			end
		end
		return best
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
			QR.status = ready > 0 and ("Ready: " .. ready) or (active > 0 and ("Active: " .. active) or "Idle")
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
					local mob = findMobById(obj.mob)
					if mob and isMobAlive(mob) then
						local combat = ClientCtx.Combat
						if combat and type(combat.engageTargetStep) == "function" then
							combat.engageTargetStep(mob, dt, function() return S.quest.enabled == true end)
						end
						RunService.Heartbeat:Wait()
						return
					else
						local zcf, zName = getSpawnZoneForMob(obj.mob)
						local hrp = getHRP()
						if zcf and hrp and (hrp.Position - zcf.Position).Magnitude > 24 and not isMoveActive() then
							QR.status = "Gliding -> " .. tostring(zName or obj.mob)
							moveToCFrame(zcf + Vector3.new(0, 3.5, 0), nil, function()
								return (not S.quest.enabled) or isGuardPaused() or (findMobById(obj.mob) ~= nil)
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
							moveToCFrame(CFrame.new(np + Vector3.new(0, 2.5, 4)), nil, function()
								return (not S.quest.enabled) or isGuardPaused() or (node:GetAttribute("Depleted") == true)
							end)
						end
						local rem = LS.getRemotes()
						if rem and rem.LifeSkillRequest then
							pcall(rem.LifeSkillRequest.FireServer, rem.LifeSkillRequest, "Start", node)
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
end

-- ============================================================================
-- FLUFFY (LINK START) — 07 GATHERING & FISHING AUTOMATION (PERFECT TIMING)
-- ============================================================================
do
	local Players           = game:GetService("Players")
	local Workspace         = game:GetService("Workspace")
	local CollectionService = game:GetService("CollectionService")
	local LocalPlayer       = Players.LocalPlayer

	local S, LS         = ClientCtx.S, ClientCtx.LS
	local isAliveEpoch  = ClientCtx.isAliveEpoch
	local regConn       = ClientCtx.regConn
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
		status       = "Idle",
		catches      = 0,
		lastFishName = "None",
		phase        = "idle",
	}
	local GS = ClientCtx.GatherState
	local FS = ClientCtx.FishState

	local function isGuardPaused()
		local c = ClientCtx.Combat
		return c ~= nil and (c.playerGuardPaused == true or c.staffGuardPaused == true)
	end

	local activeGatherNode = nil
	local fishPhase = "idle"
	local fishCastAt = 0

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
				elseif evName == "Beat" and type(arg3) == "number" and S.gather.enabled and S.gather.autoStrike then
					-- Perfect strike right at server beat timestamp + optional user bias
					local srvNow = Workspace:GetServerTimeNow()
					local bias = (tonumber(S.gather.perfectBiasMs) or 0) / 1000
					local delaySec = math.max((arg3 - srvNow) + bias, 0)
					task.delay(delaySec, function()
						if isAliveEpoch() and S.gather.enabled and S.gather.autoStrike then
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
					FS.phase = "wait"
					FS.status = "Waiting Bite"
				elseif evName == "Bite" and S.fish.enabled and S.fish.autoHook then
					fishPhase = "bite"
					FS.phase = "bite"
					FS.status = "Bite! Hooking"
					task.delay(0.06, function()
						if isAliveEpoch() and S.fish.enabled then
							pcall(lsr.FireServer, lsr, "Hook")
						end
					end)
				elseif evName == "Hooked" and S.fish.enabled and S.fish.autoReel then
					fishPhase = "hooked"
					FS.phase = "hooked"
					FS.status = "Reeling"
					local fightSec = (type(arg2) == "table" and tonumber(arg2.fight)) or 3.0
					local reelDelay = math.clamp(fightSec * 0.55, 1.4, 3.8)
					task.delay(reelDelay, function()
						if isAliveEpoch() and S.fish.enabled and fishPhase == "hooked" then
							pcall(lsr.FireServer, lsr, "Land", S.fish.perfectLand == true)
						end
					end)
				elseif evName == "Caught" then
					fishPhase = "idle"
					FS.phase = "idle"
					FS.catches = FS.catches + 1
					FS.lastFishName = tostring(arg2 or "Fish")
					FS.status = "Caught " .. FS.lastFishName
				elseif evName == "Stop" then
					fishPhase = "idle"
					FS.phase = "idle"
					FS.status = "Idle"
				end
			elseif evName == "GatherRefused" and S.gather.enabled then
				activeGatherNode = nil
				GS.status = tostring(arg1 or "Refused")
			elseif evName == "Refused" and S.fish.enabled then
				fishPhase = "idle"
				FS.phase = "idle"
				FS.status = tostring(arg1 or "Refused")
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

	local function findNearestWaterCastPoint(originPos, maxDist)
		if not originPos then return nil end
		local bestPt, bestD = nil, maxDist or 65
		for _, inst in ipairs(CollectionService:GetTagged("Water")) do
			if inst:IsA("BasePart") and inst.Parent then
				local lp = inst.CFrame:PointToObjectSpace(originPos)
				local hs = inst.Size * 0.5
				local cx = math.clamp(lp.X, -hs.X + 1, hs.X - 1)
				local cz = math.clamp(lp.Z, -hs.Z + 1, hs.Z - 1)
				local surfacePt = inst.CFrame:PointToWorldSpace(Vector3.new(cx, hs.Y, cz))
				local d = (surfacePt - originPos).Magnitude
				if d < bestD then
					bestD = d
					bestPt = surfacePt
				end
			end
		end
		return bestPt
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
			if not S.fish.enabled then FS.status = "Idle" end
			task.wait(0.4)
			return
		end

		if S.fish.autoCast and fishPhase == "idle" and (os.clock() - fishCastAt) > 1.8 then
			local hrp = getHRP()
			local rem = LS.getRemotes()
			local lsr = rem and rem.LifeSkillRequest
			if hrp and lsr then
				local waterPt = findNearestWaterCastPoint(hrp.Position, 55)
				local castPt = waterPt or (hrp.Position + hrp.CFrame.LookVector * 14 - Vector3.new(0, 4, 0))
				fishCastAt = os.clock()
				FS.status = waterPt and "Casting (Water)" or "Casting"
				pcall(lsr.FireServer, lsr, "Cast", castPt)
			end
		end
		task.wait(0.35)
	end)
end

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
	-- 1. DISCORD WEBHOOK HELPER
	-- ========================================================================
	local httpRequest = request or http_request or (syn and syn.request) or (fluxus and fluxus.request)
	function ClientCtx.sendWebhook(title, desc, colorDec)
		if not S.guard.webhookEnabled then return false end
		local url = tostring(S.guard.webhookUrl or "")
		if url == "" or not url:find("^https://discord") then return false end
		if type(httpRequest) ~= "function" then return false end

		local payload = HttpService:JSONEncode({
			username = "Fluffy · Link Start",
			embeds = {
				{
					title       = tostring(title or "Event"),
					description = tostring(desc or ""),
					color       = tonumber(colorDec) or 10742325,
					footer      = { text = ("Player: %s | Place: %s"):format(S.ui.hideName and "Hidden" or LocalPlayer.Name, tostring(game.PlaceId)) },
					timestamp   = os.date("!%Y-%m-%dT%H:%M:%SZ"),
				},
			},
		})
		local th = task.spawn(function()
			if not isAliveEpoch() then return end
			pcall(httpRequest, {
				Url     = url,
				Method  = "POST",
				Headers = { ["Content-Type"] = "application/json" },
				Body    = payload,
			})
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

	function ClientCtx.hopServer()
		notify("Server Hop", "Searching for an open public server...", 3.5)
		local th = task.spawn(function()
			if not isAliveEpoch() then return end
			local ok, raw = pcall(function()
				return game:HttpGet(("https://games.roblox.com/v1/games/%d/servers/Public?sortOrder=Asc&limit=100"):format(game.PlaceId))
			end)
			if not isAliveEpoch() then return end
			if ok and type(raw) == "string" then
				local okJ, data = pcall(HttpService.JSONDecode, HttpService, raw)
				if okJ and type(data) == "table" and type(data.data) == "table" then
					local candidates = {}
					for _, srv in ipairs(data.data) do
						if type(srv) == "table" and srv.id and srv.id ~= game.JobId then
							if (tonumber(srv.playing) or 0) < (tonumber(srv.maxPlayers) or 999) then
								candidates[#candidates + 1] = srv.id
							end
						end
					end
					if #candidates > 0 then
						local pick = candidates[math.random(1, #candidates)]
						TeleportService:TeleportToPlaceInstance(game.PlaceId, pick, LocalPlayer)
						return
					end
				end
			end
			pcall(TeleportService.Teleport, TeleportService, game.PlaceId, LocalPlayer)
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
