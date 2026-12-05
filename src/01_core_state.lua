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
