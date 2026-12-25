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
				local id = c:GetAttribute("NPCId")
				if type(id) == "string" and id ~= "" and not _npcAttrIdx[id] then
					_npcAttrIdx[id] = c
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
			for _, c in ipairs(fg:GetChildren()) do
				if c:GetAttribute("NPCId") == npcId then
					local hum = c:FindFirstChildOfClass("Humanoid")
					if not hum or hum.Health > 0 then
						return c
					end
				end
			end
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

	local npcLostUntil = {}
	local function getNPCCFrame(npcId)
		local m = findVillagerNPC(npcId)
		if m and m:IsA("PVInstance") then
			-- Fighter NPCs can fall through the map: the model stays below it without a root, and nobody can talk to it.
			if m:GetPivot().Position.Y > Workspace.FallenPartsDestroyHeight then
				npcLostUntil[npcId] = nil
				return m:GetPivot()
			end
			npcLostUntil[npcId] = os.clock() + 600
		end
		if npcId ~= nil and os.clock() < (npcLostUntil[npcId] or 0) then return nil end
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

	-- Single source of truth for Goat/Ram quest policy:
	-- Hard-block ALL non-MQ ram/wool quests (WoolForTheWinter, CleanLinen, TheTurningKick),
	-- and allow RamsOnTheRidge ONLY 1x (completions == 0) while an active Main Quest (BigGame) literally requires it!
	local HARD_BLACKLIST_QUESTS = {
		WoolForTheWinter = true, -- F1 repeatable: RamWool x2
		CleanLinen       = true, -- F1 memory: RamWool x3 + MotherBear
		TheTurningKick   = true, -- F2 memory: MountainRam x15 + RamHorn x4
	}
	local MAIN_ONCE_QUESTS = {
		RamsOnTheRidge = true, -- F1 repeatable: allowed ONLY 1x while active MQ BigGame requires it
	}

	local function isNeededByActiveMainQuest(qs, qd, targetQId)
		if type(qs) ~= "table" or type(qs.quests) ~= "table" or type(qd) ~= "table" or type(targetQId) ~= "string" then
			return false
		end
		for mqId, mq in pairs(qs.quests) do
			local mDef = qd[mqId]
			if type(mq) == "table" and mq.state == "active" and type(mDef) == "table" and isQuestMain(qs, mqId, mDef) then
				local counts = (type(mq.counts) == "table") and mq.counts or {}
				for idx, obj in ipairs(mDef.objectives or {}) do
					if type(obj) == "table" and obj.kind == "quest" then
						local need = tonumber(obj.count) or 1
						local cur = tonumber(counts[idx]) or 0
						if cur < need then
							if obj.quest == targetQId or obj.orQuest == targetQId then
								return true
							end
							if type(obj.orQuests) == "table" then
								for _, altQ in ipairs(obj.orQuests) do
									if altQ == targetQId then return true end
								end
							end
						end
					end
				end
			end
		end
		return false
	end

	local function isMainOnceAllowed(allowMainSub, qEntry, qsOpt, qdOpt, qIdOpt)
		if not allowMainSub then return false end
		local comps = (type(qEntry) == "table" and tonumber(qEntry.completions)) or 0
		if comps > 0 then return false end
		if type(qIdOpt) == "string" and type(qsOpt) == "table" and type(qdOpt) == "table" then
			return isNeededByActiveMainQuest(qsOpt, qdOpt, qIdOpt)
		end
		return true
	end

	local function isQuestBlockedByRamPolicy(qs, qd, qId, qEntryOpt, allowMainSub)
		if type(qId) ~= "string" then return false end
		if HARD_BLACKLIST_QUESTS[qId] then return true end
		if MAIN_ONCE_QUESTS[qId] then
			local qEntry = qEntryOpt or (type(qs) == "table" and type(qs.quests) == "table" and qs.quests[qId])
			return not isMainOnceAllowed(allowMainSub == true, qEntry, qs, qd, qId)
		end
		return false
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
			-- 0C) Any available quest when not restricted by Auto Leveling desiredQuestId (never auto-accept blocked ram quests!)
			if not S.level.enabled and (S.quest.autoAccept or S.quest.enabled) then
				local qsNow, qdNow = LS.ps("QuestState"), LS.shared("QuestData")
				for i, entry in ipairs(qList) do
					if type(entry) == "table" and entry.state == "available"
						and not isQuestBlockedByRamPolicy(qsNow, qdNow, entry.id, nil, true) then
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
				local qsNow, qdNow = LS.ps("QuestState"), LS.shared("QuestData")
				for i, r in ipairs(responses) do
					if type(r) == "table" and r.action == "StartQuest"
						and not isQuestBlockedByRamPolicy(qsNow, qdNow, r.quest, nil, true) then
						return qCount + i
					end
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
		if hrp and (cf.Position - hrp.Position).Magnitude > 8 then
			moveToCFrame(cf, nil, function()
				if (not isAliveEpoch()) or isGuardPaused() or (type(abortFn) == "function" and abortFn()) then
					return true
				end
				-- Once the live NPC streams into ClientVillagers/Fighters and is close, break early to lock onto live model
				local liveM = findVillagerNPC(npcId)
				local curH = getHRP()
				if liveM and liveM:IsA("PVInstance") and curH and (liveM:GetPivot().Position - curH.Position).Magnitude <= 10 then
					return true
				end
				return false
			end)
		end
		-- Wait briefly for StreamingEnabled to populate the live NPC model so QuestClient does not auto-close dialogue
		local liveM = findVillagerNPC(npcId)
		if not liveM then
			local streamDeadline = os.clock() + 1.2
			while os.clock() < streamDeadline and isAliveEpoch() and not isGuardPaused() and not (type(abortFn) == "function" and abortFn()) do
				task.wait(0.15)
				liveM = findVillagerNPC(npcId)
				if liveM then break end
			end
		end
		if getNPCCFrame(npcId) == nil then return false end
		-- Re-check live NPC model after arriving near village/spot (villagers/fighters wander up to leash distance)
		if liveM and liveM:IsA("PVInstance") then
			if liveM:GetAttribute("Fighter") ~= nil then
				local fs = LS.shared("FighterStanding")
				if fs and type(fs.talks) == "function" then
					local okTalks, canTalk = pcall(fs.talks, liveM, LocalPlayer)
					if okTalks and canTalk == false then
						return false
					end
				end
			end
			cf = liveM:GetPivot()
			hrp = getHRP()
			if hrp and (cf.Position - hrp.Position).Magnitude > 8 then
				moveToCFrame(cf, nil, function()
					return (not isAliveEpoch()) or isGuardPaused() or (type(abortFn) == "function" and abortFn())
				end)
			end
			if liveM.Parent and liveM:IsA("PVInstance") then
				cf = liveM:GetPivot()
			end
		end
		hrp = getHRP()
		-- Stay strictly inside QuestClient's 16-stud auto-close perimeter (13 studs leaves margin for wandering NPCs)
		if cf and hrp and (cf.Position - hrp.Position).Magnitude <= 13 then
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

	local function findGatherNodeForItem(itemId, nodeBlacklist, nowOpt)
		local hrp = getHRP()
		if not hrp then return nil end
		local lsd = LS.shared("LifeSkillData")
		local itemLow = type(itemId) == "string" and itemId:lower() or ""
		local now = nowOpt or os.clock()
		local best, bestScore, bestReach = nil, -math.huge, 7
		for _, node in ipairs(CollectionService:GetTagged("GatherNode")) do
			local blExp = nodeBlacklist and nodeBlacklist[node]
			if node:IsA("PVInstance") and node.Parent and node:GetAttribute("Depleted") ~= true and not (blExp and now < blExp) then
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
		local function tryPickActive(qId, allowExplicit)
			local q = qs.quests[qId]
			local def = qd[qId]
			if type(q) == "table" and q.state == "active" and type(def) == "table" and getQuestFloor(qs, qId, def) == curFloor then
				if (not allowExplicit) and isQuestBlockedByRamPolicy(qs, qd, qId, q, true) then
					return false
				end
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
				if type(def) == "table" and def.name == selName and tryPickActive(qId, true) then break end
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
							if (isSelected or not isQuestBlockedByRamPolicy(qs, qd, qId, q, true))
								and (selName == "Auto (Best Available)" or isSelected) then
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
		rollingXpPerHour = 0,
		xpSamples        = {},
		pausedSec        = 0,
		lastPausedAt     = 0,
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
		gatherNodeBlacklist = {}, -- [nodeInstance] = expireClock
		lastGatherRefusedAt = 0,
		lastSeenMobPos   = {}, -- [mobId] = Vector3 last known spawn/fight pos
		committedQuestId = nil, -- Sticky active quest ID (prevents mid-quest thrashing)
		committedIsMain  = false,
		committedSince   = 0,
		minibossCheckAt  = {}, -- [mobId] = last clock miniboss zone was confirmed empty
		stuckMob         = nil,
		stuckSince       = 0,
		stuckStartHp     = 0,
		stuckBestDist    = math.huge,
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
	-- Includes dangerous Bears + BearCub (spawns inside MotherBear's exact (-800, 8, -700) den!).
	local SKIP_DANGEROUS_LEVEL_MOBS = {
		ForestBear  = true,
		MotherBear  = true,
		GrizzlyBear = true,
		BlackBear   = true,
		BearCub     = true,
	}
	-- 1x Cliff-Safe Main Story Exception: blocked for repeatable, side, daily, collect, and grind,
	-- but permitted ONCE (completions == 0) ONLY while active Main Quest BigGame demands RamsOnTheRidge.
	local SKIP_MAIN_ONCE_MOBS = {
		MountainRam = true,
	}
	-- Non-main blacklist (slow/disruptive F2 RedSpottedBeetle & TremblingOx): allowed ONLY inside active Main Quest chains; skipped for side/repeat/daily/grind.
	local SKIP_NONMAIN_LEVEL_MOBS = {
		RedSpottedBeetle = true,
		TremblingOx      = true,
	}
	-- Verified zero-prerequisite high-ROI non-main carry/gather quests on Floor 1 (unlocked even under live StoryQuests experiment).
	local SAFE_SIDE_SPECIAL_QUESTS = {
		LostByTheLake = true, -- Lv.1 carry (800 XP + unlocks Ada chain: ToadsOnTheShore -> SnappingShellbacks / TheBloatedToad)
		FivePines     = true, -- Lv.1 gather PineLog x5 (gives WoodcutterAxe + unlocks TheStagHunt Lv.5 1,200 XP)
	}

	-- Verified Floor 1 zone catalog (Link Start [RELEASE!] PlaceId=126607615038559 PlaceVersion=4565).
	-- Guards pickBestLevelingMob, bestGrindXpm, and tryAutoAdvanceFloor against Workspace.StreamingEnabled 512-stud culling!
	local STATIC_FLOOR_MAX_NONBOSS_LVL = {
		[1] = 10,
		[35] = 40,
	}
	local STATIC_FLOOR_ZONES = {
		[1] = {
			{ name = "F1 North Road Boars",       mob = "FrenzyBoar",        minLv = 1, maxLv = 3,  pos = Vector3.new(-12, 2, -320) },
			{ name = "F1 Hob's Turnips",          mob = "BurrowMole",        minLv = 2, maxLv = 3,  pos = Vector3.new(420, 5, -300) },
			{ name = "F1 Nepent Patch",           mob = "LittleNepent",      minLv = 2, maxLv = 3,  pos = Vector3.new(-380, 10, -650) },
			{ name = "F1 Lake West Shore",        mob = "LakeToad",          minLv = 3, maxLv = 3,  pos = Vector3.new(250, 0, -745) },
			{ name = "F1 Lake East Shore",        mob = "LakeToad",          minLv = 3, maxLv = 5,  pos = Vector3.new(688, 2, -760) },
			{ name = "F1 Kobold Ruins",           mob = "RuinKoboldTrooper", minLv = 3, maxLv = 4,  pos = Vector3.new(-560, 13, -60) },
			{ name = "F1 Wolf Plains",            mob = "Wolf",              minLv = 3, maxLv = 5,  pos = Vector3.new(600, 9, 60) },
			{ name = "F1 Kobold Kennels",         mob = "KoboldHound",       minLv = 4, maxLv = 5,  pos = Vector3.new(-650, 5, -240) },
			{ name = "F1 Forest Stags",           mob = "ForestStag",        minLv = 5, maxLv = 6,  pos = Vector3.new(-170, 8, -560) },
			{ name = "F1 Mountain Rams",          mob = "MountainRam",       minLv = 6, maxLv = 7,  pos = Vector3.new(-210, 40, -1150) },
			{ name = "F1 Crag Lizards",           mob = "CragLizard",        minLv = 7, maxLv = 7,  pos = Vector3.new(410, 40, -1160) },
			{ name = "F1 Mossback Hollow",        mob = "Mossback",          minLv = 7, maxLv = 7,  pos = Vector3.new(-560, 6, -920) },
			{ name = "F1 LF South Woods",         mob = "RuinKoboldTrooper", minLv = 7, maxLv = 8,  pos = Vector3.new(-180, 21, -1500) },
			{ name = "F1 LF Watch Camp",          mob = "RuinKoboldTrooper", minLv = 8, maxLv = 9,  pos = Vector3.new(-330, 27, -1610) },
			{ name = "F1 LF Watch Camp Hounds",   mob = "KoboldHound",       minLv = 8, maxLv = 8,  pos = Vector3.new(-330, 27, -1610) },
			{ name = "F1 LF Fang Rocks",          mob = "DireWolf",          minLv = 8, maxLv = 9,  pos = Vector3.new(-480, 27, -1585) },
			{ name = "F1 LF Withered Grove",      mob = "CragLizard",        minLv = 8, maxLv = 9,  pos = Vector3.new(-440, 39, -1700) },
			{ name = "F1 LF Old Growth Mossback", mob = "Mossback",          minLv = 9, maxLv = 9,  pos = Vector3.new(460, 28, -1580) },
			{ name = "F1 LF Sentinel Ruins",      mob = "RuinKoboldTrooper", minLv = 9, maxLv = 10, pos = Vector3.new(340, 26, -1610) },
		},
	}

	local function hasStaticFloorMob(curFloor, mobId)
		local list = STATIC_FLOOR_ZONES[curFloor]
		if type(list) ~= "table" then return false end
		for _, z in ipairs(list) do
			if z.mob == mobId then return true end
		end
		return false
	end

	-- Ground-truth XP & TTK math matching ReplicatedStorage.Shared.ProgressionConfig (verified PlaceVersion 4565):
	-- xpScale = clamp((targetLvl - myLvl) * 0.2 + 1, 0.2, 1.5), mobScale: xp=+15%/lv, health=+12%/lv, RepeatXP=0.75, QuestGrace=2, RepeatRunsOut=10.
	local DEFAULT_LEVEL_GLIDE_SPEED = 24
	local LEVEL_TALK_SEC            = 4.0
	local MAX_ACTIVE_SIDE_QUESTS    = 4
	local HARD_MAX_ACTIVE_SIDE      = 6

	local function getLevelGlideSpeed(ctx)
		local spd = (type(ctx) == "table" and tonumber(ctx.glideSpeed))
			or (S.level and tonumber(S.level.glideSpeed))
			or DEFAULT_LEVEL_GLIDE_SPEED
		local cap = (type(ClientCtx.getStealthSpeedCap) == "function" and ClientCtx.getStealthSpeedCap()) or 24
		return math.clamp(spd, 14, math.min(24, cap))
	end

	local function calcXpScale(targetLvl, playerLvl)
		return math.clamp(((tonumber(targetLvl) or 1) - (tonumber(playerLvl) or 1)) * 0.2 + 1, 0.2, 1.5)
	end

	local function calcMobScale(baseLvl, spawnLvl, key)
		local rate = (key == "xp") and 0.15 or ((key == "health") and 0.12 or 0)
		if rate <= 0 then return 1 end
		local b = tonumber(baseLvl) or 1
		local s = tonumber(spawnLvl) or b
		return math.max(0.25, 1 + rate * (s - b))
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
		if type(def) ~= "table" then return 0 end
		local completions = (type(qEntry) == "table" and tonumber(qEntry.completions)) or 0
		if type(def.levelPay) == "number" and def.levelPay > 0 then
			local lvl = math.max(1, math.floor(tonumber(playerLvl) or 1))
			local pc = LS.shared("ProgressionConfig")
			local maxLvl = (type(pc) == "table" and tonumber(pc.MaxLevel)) or 40
			if lvl >= maxLvl then return 0 end
			local xpNext = nil
			if type(pc) == "table" and type(pc.xpToNext) == "function" then
				local okX, v = pcall(pc.xpToNext, lvl)
				if okX and type(v) == "number" then xpNext = v end
			end
			xpNext = xpNext or (144 * lvl * lvl)
			local xp = math.floor(xpNext * def.levelPay / 10 + 0.5) * 10
			if completions <= 0 then
				return xp
			end
			local repRate = (type(pc) == "table" and tonumber(pc.RepeatXP)) or 0.75
			return math.floor(xp * repRate + 0.5)
		end
		local rawXp = (type(def.reward) == "table" and tonumber(def.reward.xp)) or 0
		if rawXp <= 0 then return 0 end
		local qLvl = calcQuestPayLevel(def, md)
		local scale = math.min(1, calcXpScale(qLvl, playerLvl))
		if completions <= 0 then
			return math.floor(rawXp * scale + 0.5)
		end
		local repeatDecay = math.max(0, 1 - ((tonumber(playerLvl) or 1) - qLvl) / 10)
		local effScale = math.min(scale, repeatDecay)
		return math.floor(rawXp * 0.75 * effScale + 0.5)
	end

	local function calcEffectiveMobXP(mInfo, playerLvl, spawnLvlOpt)
		if type(mInfo) ~= "table" then return 0 end
		local baseXp = tonumber(mInfo.xp) or 0
		if baseXp <= 0 then return 0 end
		local baseLvl = tonumber(mInfo.level) or (tonumber(playerLvl) or 1)
		local sLvl = tonumber(spawnLvlOpt) or baseLvl
		return baseXp * calcMobScale(baseLvl, sLvl, "xp") * calcXpScale(sLvl, playerLvl)
	end

	local function estimateMobKillSec(mInfo, playerLvl, spawnLvlOpt)
		local estDps = 22 + (tonumber(playerLvl) or 1) * 5.8
		local baseHp = (type(mInfo) == "table" and (tonumber(mInfo.maxHealth) or tonumber(mInfo.hp))) or 120
		local baseLvl = (type(mInfo) == "table" and tonumber(mInfo.level)) or (tonumber(playerLvl) or 1)
		local sLvl = tonumber(spawnLvlOpt) or baseLvl
		local hp = baseHp * calcMobScale(baseLvl, sLvl, "health")
		local sec = math.max(2.0, hp / estDps) + 3.5
		if isMiniBossInfo(mInfo) then
			sec = sec + 12.0
		elseif isFullBossInfo(mInfo) then
			sec = sec + 40.0
		end
		return sec
	end

	-- Unified collect-item dropper resolver: ranks safe droppers on current floor by expected drop rate per second (chance / killSec)
	local function findBestCollectDropper(itemId, myLevel, maxMobDelta, includeBosses, allowMainSub, isActiveQuest, mdOpt, hasHereFn)
		local droppers = getItemDropMobs(itemId)
		if type(droppers) ~= "table" or #droppers == 0 then return nil, 0 end
		local md = mdOpt or LS.shared("MobData") or {}
		local maxLvl = (tonumber(myLevel) or 1) + (tonumber(maxMobDelta) or 1)
		local curFloor = getCurrentFloor()
		local bestMobId, bestChance, bestRate = nil, 0, -1
		for _, dr in ipairs(droppers) do
			local mInfo = md[dr.mobId]
			local mLvl = (type(mInfo) == "table" and tonumber(mInfo.level)) or 1
			local isBoss = isAnyBossInfo(mInfo)
			local skipNonMain = (not allowMainSub) and SKIP_NONMAIN_LEVEL_MOBS[dr.mobId]
			-- Never hunt MountainRam / dangerous mobs for collect quests (even if active)
			if (not SKIP_DANGEROUS_LEVEL_MOBS[dr.mobId]) and (not SKIP_MAIN_ONCE_MOBS[dr.mobId]) and (not skipNonMain) and mLvl <= maxLvl and ((not isBoss) or includeBosses) then
				local hasHere
				if type(hasHereFn) == "function" then
					hasHere = hasHereFn(dr.mobId)
				else
					hasHere = (getSpawnZoneForMob(dr.mobId) ~= nil)
						or (findMobById(dr.mobId) ~= nil)
						or (LV.lastSeenMobPos[dr.mobId] ~= nil)
						or (findNearestQuestPlace("kill_" .. dr.mobId) ~= nil)
						or hasStaticFloorMob(curFloor, dr.mobId)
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
						-- Cliff-safe MountainRam filter: strongly prefer inland plateau rams near (-210, 42, -1150) over cliff-edge rams
						local cliffPen = 0
						if mobId == "MountainRam" then
							local ridgeD = Vector2.new(pos.X - (-210), pos.Z - (-1150)).Magnitude
							if ridgeD > 42 then
								cliffPen = 120 + (ridgeD - 42) * 3
							end
						end
						local score = d + (d <= 45 and (hpPct * 35) or 0) + (isLurk and 60 or 0) + crowdPenalty + damagedBonus + overLvlPen + aboveMePen + cliffPen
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
			LV.stuckBestDist = dist
		else
			-- Progress is damage or closing in. A glide that keeps aborting is not progress.
			local closing = dist < (LV.stuckBestDist or math.huge) - 4
			if curHp < (LV.stuckStartHp - 0.1) or closing or (isDefending and dist <= 28) then
				LV.stuckSince = now
				LV.stuckStartHp = curHp
				LV.stuckBestDist = math.min(dist, LV.stuckBestDist or dist)
			elseif (now - LV.stuckSince) >= 15 then
				LV.mobBlacklist[mob] = now + 12
				LV.stuckMob = nil
				ClientCtx.cancelMove()
				return false
			end
		end
		if ClientCtx.Combat and type(ClientCtx.Combat.engageTargetStep) == "function" then
			local mId = getMobId(mob)
			local isCliffMob = (mId == "MountainRam")
			local levelSpeedCap = (type(ClientCtx.getStealthSpeedCap) == "function" and ClientCtx.getStealthSpeedCap()) or 24
			local levelAttach = tonumber(S.level.attachSpeed) or 24
			ClientCtx.Combat.engageTargetStep(mob, dt, function() return S.level.enabled == true end, allowLurking, {
				positionMode = isCliffMob and "Level" or (S.level.positionMode or "Behind"),
				attackDist   = isCliffMob and 2.6 or (S.level.attackDist or 2.5),
				orbitSpeed   = S.level.orbitSpeed or 2.6,
				attachSpeed  = math.min(levelSpeedCap, isCliffMob and math.max(levelAttach, 32) or levelAttach),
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
					and (not SKIP_MAIN_ONCE_MOBS[offer.mob])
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
			LV.pausedSec = 0
			LV.xpSamples = { { t = now, abs = absolute } }
		end
		LV.totalXpGained = absolute - LV.xpBaseline
		LV.levelsGained = level - LV.startLevel
		local activeElapsed = math.max(1, (now - LV.startTime) - (LV.pausedSec or 0))
		LV.xpPerHour = math.floor(LV.totalXpGained * 3600 / activeElapsed)
		local samples = LV.xpSamples
		if type(samples) ~= "table" then
			samples = {}
			LV.xpSamples = samples
		end
		local last = samples[#samples]
		if (not last) or (now - last.t) >= 1.0 or last.abs ~= absolute then
			samples[#samples + 1] = { t = now, abs = absolute }
		end
		local cutoff = now - 300
		while #samples > 1 and samples[2].t < cutoff do
			table.remove(samples, 1)
		end
		local oldest = samples[1]
		if oldest and (now - oldest.t) >= 15 then
			local delta = math.max(0, absolute - oldest.abs)
			LV.rollingXpPerHour = math.floor(delta * 3600 / (now - oldest.t))
		else
			LV.rollingXpPerHour = math.max(0, LV.xpPerHour)
		end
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
		LV.rollingXpPerHour = 0
		LV.xpSamples = {}
		LV.pausedSec = 0
		LV.lastPausedAt = 0
		LV.levelsGained = 0
		LV.xpBaseline = nil
		syncXpTelemetry(LV.startTime)
		LV.retreating = false
		LV.committedQuestId = nil
		LV.committedIsMain = false
		LV.committedSince = 0
		LV._decCache = nil
		table.clear(LV.minibossCheckAt)
		table.clear(LV.gatherNodeBlacklist)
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
						local mobBlocked = type(mobId) == "string" and (SKIP_DANGEROUS_LEVEL_MOBS[mobId] or SKIP_MAIN_ONCE_MOBS[mobId] or SKIP_NONMAIN_LEVEL_MOBS[mobId])
						local lbl = tostring(offer.label or offer.text or ""):lower()
						if (not mobBlocked) and (lbl:find("beetle", 1, true) or lbl:find("trembling ox", 1, true) or lbl:find("bear", 1, true) or lbl:find("mountain ram", 1, true) or lbl:find("rams", 1, true) or lbl:find("sheep", 1, true) or lbl:find("goat", 1, true) or lbl:find("wool", 1, true)) then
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
						-- Anti-ping-pong: only detour to DailyBoard when already nearby (<=180 st); NEVER yank across map from Base Camp!
						if bDist <= 180 then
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

	-- Streaming-proof static zone lookup (used when Workspace.SpawnZones is culled beyond 512 studs)
	local function findStaticZoneForMob(curFloor, mobId, maxLvlOpt, refPos)
		local list = STATIC_FLOOR_ZONES[curFloor]
		if type(list) ~= "table" or type(mobId) ~= "string" then return nil, nil, nil end
		local maxL = tonumber(maxLvlOpt)
		local bestSafe, bestSafeScore = nil, -math.huge
		local bestAny, bestAnyDist = nil, math.huge
		for _, z in ipairs(list) do
			if z.mob == mobId and z.pos then
				local d = refPos and (z.pos - refPos).Magnitude or 0
				if d < bestAnyDist then
					bestAnyDist = d
					bestAny = z
				end
				if (not maxL) or z.minLv <= maxL then
					local effLv = maxL and math.min(z.maxLv, maxL) or z.maxLv
					-- Prefer highest safe level tier (for mobScale XP!), breaking ties by proximity
					local sc = (effLv * 120) - (d * 0.25)
					if sc > bestSafeScore then
						bestSafeScore = sc
						bestSafe = z
					end
				end
			end
		end
		local pick = bestSafe or bestAny
		if pick then
			return CFrame.new(pick.pos), pick.name, pick
		end
		return nil, nil, nil
	end

	-- Pure deterministic Masterpiece XP/min Auto Leveling planner:
	-- Real glideSpeed (24 st/s), ProgressionConfig.mobScale (+15% XP/+12% HP), StreamingEnabled-proof static catalog,
	-- Chain-unlock 1-hop lookahead, Parent Main XP credit, 1x cliff-safe Main Story Ram, Same-Giver Cluster Batching & Batch Turn-In Deferral.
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
		local carrying = (type(ctx.carrying) == "string" and ctx.carrying ~= "") and ctx.carrying or nil
		local glideSpeed = getLevelGlideSpeed(ctx)

		if not (type(qs) == "table" and type(qs.quests) == "table" and type(qd) == "table") then
			return { action = "grind" }
		end

		-- Single-pass streaming-proof world snapshot (merges live ClientMobs + SpawnZones + STATIC_FLOOR_ZONES)
		local livePosByMobId = nil
		local zonePosByMobId = nil
		local zoneBestLvlByMobId = nil
		local function ensureWorldMobSnapshot()
			if livePosByMobId then return end
			livePosByMobId = {}
			zonePosByMobId = {}
			zoneBestLvlByMobId = {}
			local liveBestD = {}
			local zoneBestScore = {}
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

			local function considerZone(zMob, zPos, zMin, zMax)
				if type(zMob) ~= "string" or zMob == "" or not zPos then return end
				local d = (zPos - myPos).Magnitude
				local safe = (zMin <= maxLvl)
				local effLv = safe and math.min(zMax, maxLvl) or zMin
				local sc = (safe and 10000 or 0) + (effLv * 80) - (d * 0.35)
				if (not zoneBestScore[zMob]) or sc > zoneBestScore[zMob] then
					zoneBestScore[zMob] = sc
					zonePosByMobId[zMob] = zPos
					zoneBestLvlByMobId[zMob] = (zMin + math.min(zMax, maxLvl)) * 0.5
				end
			end

			local sz = Workspace:FindFirstChild("SpawnZones")
			if sz then
				for _, p in ipairs(sz:GetChildren()) do
					if p:IsA("BasePart") then
						local zMob = p:GetAttribute("Mob")
						if type(zMob) == "string" and zMob ~= "" then
							local info = md[zMob]
							local baseLvl = (info and tonumber(info.level)) or 1
							local zMin, zMax = parseZoneLevelRange(p:GetAttribute("Levels"), baseLvl)
							considerZone(zMob, p.Position, zMin, zMax)
						end
					end
				end
			end
			local staticList = STATIC_FLOOR_ZONES[curFloor]
			if type(staticList) == "table" then
				for _, z in ipairs(staticList) do
					considerZone(z.mob, z.pos, z.minLv, z.maxLv)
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

		local function getMobSpawnLvl(mobId, mInfo)
			if type(ctx.getMobSpawnLvl) == "function" then
				local v = tonumber(ctx.getMobSpawnLvl(mobId))
				if v then return v end
			end
			local baseLvl = (type(mInfo) == "table" and tonumber(mInfo.level)) or 1
			if not ctx.getMobPosHint then
				ensureWorldMobSnapshot()
				if zoneBestLvlByMobId and zoneBestLvlByMobId[mobId] then
					return math.max(baseLvl, zoneBestLvlByMobId[mobId])
				end
			end
			local _, _, stZ = findStaticZoneForMob(curFloor, mobId, maxLvl, myPos)
			if stZ then
				return math.max(baseLvl, (stZ.minLv + math.min(stZ.maxLv, maxLvl)) * 0.5)
			end
			return baseLvl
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
				if mId and (SKIP_DANGEROUS_LEVEL_MOBS[mId] or SKIP_MAIN_ONCE_MOBS[mId] or ((not allowMainSub) and SKIP_NONMAIN_LEVEL_MOBS[mId])) then
					mId, chance = nil, 0
				end
			else
				ensureWorldMobSnapshot()
				-- Closed cross-floor loophole: NEVER blindly force hasHere=true via `or (isActive == true)`!
				mId, chance = findBestCollectDropper(itemId, myLevel, maxMobDelta, includeBosses, allowMainSub, isActive, md, function(candMobId)
					return (zonePosByMobId[candMobId] ~= nil)
						or (livePosByMobId[candMobId] ~= nil)
						or (LV.lastSeenMobPos[candMobId] ~= nil)
						or (findNearestQuestPlace("kill_" .. tostring(candMobId), myPos) ~= nil)
						or hasStaticFloorMob(curFloor, candMobId)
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

		local function isKillMobSafe(mobId, def, allowMainSub, obj, qEntry)
			if type(mobId) ~= "string" or mobId == "" then return false end
			if SKIP_DANGEROUS_LEVEL_MOBS[mobId] then return false end
			if SKIP_MAIN_ONCE_MOBS[mobId] and not isMainOnceAllowed(allowMainSub, qEntry, qs, qd, type(def) == "table" and def.id or nil) then
				return false
			end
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

		local function pickSafeKillMob(obj, def, allowMainSub, qEntry)
			if type(obj) ~= "table" then return nil end
			if type(obj.mob) == "string" and obj.mob ~= "" then
				return isKillMobSafe(obj.mob, def, allowMainSub, obj, qEntry) and obj.mob or nil
			end
			if type(obj.mobs) == "table" then
				for _, mId in ipairs(obj.mobs) do
					if isKillMobSafe(mId, def, allowMainSub, obj, qEntry) then
						return mId
					end
				end
			end
			return nil
		end

		local function isObjectiveSafe(obj, def, qId, allowMainSub, qEntry, isActive, curCount)
			if type(obj) ~= "table" then return false end
			local need = math.max(1, tonumber(obj.count) or 1)
			local cur = tonumber(curCount) or 0
			if isActive and cur >= need then return true end
			if not LEVEL_QUEST_KINDS[obj.kind] then return false end
			if obj.kind == "kill" then
				return pickSafeKillMob(obj, def, allowMainSub, qEntry) ~= nil
			elseif obj.kind == "collect" then
				if type(obj.item) ~= "string" then return false end
				local remNeed = math.max(1, need - (isActive and cur or 0))
				if countInvItemFn(obj.item) >= remNeed then return true end
				return resolveCollect(obj.item, allowMainSub, isActive) ~= nil
			elseif obj.kind == "deliver" and type(obj.item) == "string" then
				local remNeed = math.max(1, need - (isActive and cur or 0))
				local have = countInvItemFn(obj.item)
				if obj.given == true then
					return not (isActive and have <= 0)
				end
				return have >= remNeed
			elseif obj.kind == "gather" or obj.kind == "craft" or obj.kind == "carry" then
				if allowMainSub then return true end
				if SAFE_SIDE_SPECIAL_QUESTS[qId] and (obj.kind == "carry" or obj.kind == "gather") then
					return true
				end
				return false
			end
			return true
		end

		local function isQuestSafe(def, qId, allowMainSub, qEntryOpt)
			if type(def) ~= "table" or type(def.objectives) ~= "table" or #def.objectives == 0 then
				return false
			end
			if HARD_BLACKLIST_QUESTS[qId] then return false end
			if isBlacklisted(qId) then return false end

			local qEntry = qEntryOpt or (qId and qs.quests[qId])
			if MAIN_ONCE_QUESTS[qId] and not isMainOnceAllowed(allowMainSub, qEntry, qs, qd, qId) then
				return false
			end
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
			if def.anyOne == true then
				for idx, obj in ipairs(def.objectives) do
					if isObjectiveSafe(obj, def, qId, allowMainSub, qEntry, isActive, counts and counts[idx] or 0) then
						return true
					end
				end
				return false
			end
			for idx, obj in ipairs(def.objectives) do
				if not isObjectiveSafe(obj, def, qId, allowMainSub, qEntry, isActive, counts and counts[idx] or 0) then
					return false
				end
			end
			return true
		end

		-- Multi-objective aware primary mob resolver (scans ALL incomplete objectives, not just objectives[1])
		local function getPrimaryMobForQuest(def, qState, allowMainSub)
			local isActive = type(qState) == "table" and qState.state == "active"
			local counts = (isActive and type(qState.counts) == "table") and qState.counts or {}
			for idx, obj in ipairs(def.objectives or {}) do
				if type(obj) == "table" then
					local need = math.max(1, tonumber(obj.count) or 1)
					local cur = (isActive and tonumber(counts[idx])) or 0
					if (not isActive) or cur < need then
						if obj.kind == "kill" then
							local mId = pickSafeKillMob(obj, def, allowMainSub, qState)
								or (type(obj.mob) == "string" and obj.mob ~= "" and obj.mob)
								or (type(obj.mobs) == "table" and obj.mobs[1])
								or nil
							if mId then return mId, 1.0, obj end
						elseif obj.kind == "collect" and type(obj.item) == "string" then
							local mId, chance = resolveCollect(obj.item, allowMainSub, isActive)
							if mId then return mId, math.clamp(tonumber(chance) or 0.15, 0.03, 1.0), obj end
						end
					end
				end
			end
			local obj1 = isActive and getIncompleteObjective(qState, def) or (def.objectives and def.objectives[1])
			return nil, 1.0, obj1
		end

		-- Precompute active Main Quests, Main level-gate givers, & 1-hop Chain-Unlock Lookahead bonus
		local mainQuests = {}
		local levelGateGivers = {}
		local unlockBonusXp = {} -- [qId] = discounted future XP unlocked by completing qId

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

		-- Credit 1-hop hidden child quests on current floor (e.g. FivePines -> TheStagHunt, TheWatchCamp -> FangRocks -> TheWitheredGrove, StrawMen -> TheRazorback)
		for childId, childDef in pairs(qd) do
			if type(childDef) == "table" and type(childDef.after) == "string" and childDef.after ~= ""
				and not isQuestMain(qs, childId, childDef)
				and not HARD_BLACKLIST_QUESTS[childId]
				and not MAIN_ONCE_QUESTS[childId]
				and getQFloor(childId, childDef) == curFloor then
				local childQ = qs.quests[childId]
				local childMin = tonumber(childDef.minLevel) or 1
				if type(childQ) == "table" and childQ.state == "hidden" and childMin <= myLevel + 2 then
					-- Quick safety check on child objectives (avoid crediting unreachable craft/boss/dangerous chains)
					local childOk = true
					for _, co in ipairs(childDef.objectives or {}) do
						if type(co) ~= "table" or not LEVEL_QUEST_KINDS[co.kind] then childOk = false; break end
						if co.kind == "craft" or co.kind == "gather" then childOk = false; break end
						if co.kind == "kill" and type(co.mob) == "string" then
							local cm = md[co.mob]
							if SKIP_DANGEROUS_LEVEL_MOBS[co.mob] or SKIP_MAIN_ONCE_MOBS[co.mob] or SKIP_NONMAIN_LEVEL_MOBS[co.mob] or isFullBossInfo(cm) then
								childOk = false; break
							end
						end
					end
					if childOk then
						local childXp = calcEffectiveQuestXP(childDef, childQ, math.max(myLevel, childMin), md)
						if childXp > 0 then
							local parentId = childDef.after
							local bonus = math.min(1500, math.floor(childXp * 0.35 + 0.5))
							unlockBonusXp[parentId] = math.min(1800, (unlockBonusXp[parentId] or 0) + bonus)
						end
					end
				end
			end
		end

		-- Credit Main Quest level-gate givers & unmet future Main Quest subquest prereqs
		for _, mq in ipairs(mainQuests) do
			local counts = (type(mq.q.counts) == "table") and mq.q.counts or {}
			local mqXp = calcEffectiveQuestXP(mq.def, mq.q, myLevel, md)
			for idx, obj in ipairs(mq.def.objectives or {}) do
				if type(obj) == "table" then
					local need = tonumber(obj.count) or 1
					local cur = tonumber(counts[idx]) or 0
					if cur < need then
						if obj.kind == "level" and type(obj.givers) == "table" then
							for _, gv in ipairs(obj.givers) do
								if type(gv) == "string" then levelGateGivers[gv] = true end
							end
						elseif obj.kind == "quest" and type(obj.quest) == "string" then
							local subDef = qd[obj.quest]
							if type(subDef) == "table" and type(subDef.after) == "string" then
								unlockBonusXp[subDef.after] = math.min(2000, (unlockBonusXp[subDef.after] or 0) + math.floor(mqXp * 0.40 + 0.5))
							end
						end
					end
				end
			end
		end
		-- Also look 1 step ahead at the next hidden Main Quest on this floor (e.g. StrawMen for FurtherOut while still on TheFields!)
		for mqId, mqDef in pairs(qd) do
			if type(mqDef) == "table" and isQuestMain(qs, mqId, mqDef) and getQFloor(mqId, mqDef) == curFloor then
				local mqSt = qs.quests[mqId]
				if type(mqSt) == "table" and mqSt.state == "hidden" and (tonumber(mqDef.minLevel) or 1) <= myLevel + 2 then
					local mqXp = calcEffectiveQuestXP(mqDef, mqSt, math.max(myLevel, tonumber(mqDef.minLevel) or 1), md)
					for _, obj in ipairs(mqDef.objectives or {}) do
						if type(obj) == "table" and obj.kind == "quest" and type(obj.quest) == "string" then
							local subQ = qs.quests[obj.quest]
							if type(subQ) == "table" and (subQ.state == "available" or subQ.state == "active") then
								unlockBonusXp[obj.quest] = math.min(2000, (unlockBonusXp[obj.quest] or 0) + math.floor(mqXp * 0.45 + 0.5))
							end
						end
					end
				end
			end
		end

		-- Step C1: Daily per-kill synergy map & active-mob synergy map
		local activeMobQuests = {} -- [mobId] = { { qId, perKillXp, remKills }, ... }
		local dailyPerKillByMob = {} -- [mobId] = perKillDailyXp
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

		-- Step E (early): Streaming-proof Direct Mob Grind Baseline XP/min (with real mobScale + glideSpeed * 15 + 1.5s inter-mob walk)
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
				if (not SKIP_DANGEROUS_LEVEL_MOBS[mId]) and (not SKIP_MAIN_ONCE_MOBS[mId]) and (not SKIP_NONMAIN_LEVEL_MOBS[mId]) then
					local mInfo = md[mId]
					if type(mInfo) == "table" and not isAnyBossInfo(mInfo) then
						local mLvl = tonumber(mInfo.level) or 1
						if mLvl <= maxLvl then
							local spawnLvl = math.min(getMobSpawnLvl(mId, mInfo), maxLvl)
							local mXp = calcEffectiveMobXP(mInfo, myLevel, spawnLvl) + (dailyPerKillByMob[mId] or 0)
							local d = distBetween(myPos, pos, 200)
							local mSec = estimateMobKillSec(mInfo, myLevel, spawnLvl) + 1.5 + (math.min(d, 600) / (glideSpeed * 15))
							local xpm = (mXp / math.max(2.0, mSec)) * 60
							if xpm > bestGrindXpm then
								bestGrindXpm = xpm
							end
						end
					end
				end
			end
		end

		-- Populate activeMobQuests for overlapping kill synergy
		for qId, q in pairs(qs.quests) do
			local def = qd[qId]
			if type(q) == "table" and q.state == "active" and type(def) == "table"
				and getQFloor(qId, def) == curFloor and not isQuestMain(qs, qId, def) then
				local allowM = (qId == committedId and committedIsMain)
				if not isBlacklisted(qId) and isQuestSafe(def, qId, allowM, q) then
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

		-- Step D: True Multi-Objective XP/Minute Evaluator (24 st/s glide, mobScale, carry return-leg, anyOne, collect RNG penalty, & lookahead score)
		local function evaluateQuest(qId, def, qState, isActive, allowMainSub, extraParentXpOpt)
			local effQuestXp = calcEffectiveQuestXP(def, qState, myLevel, md)
			local parentXp = tonumber(extraParentXpOpt) or 0
			if (effQuestXp + parentXp) <= 0 then
				return nil
			end

			local counts = (isActive and type(qState) == "table" and type(qState.counts) == "table") and qState.counts or {}

			local function evalObjectiveIndices(indices)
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
				local objZonePos = nil
				local firstLegDist = 250
				local missingCarryReturn = false

				if not isActive then
					local gcf = getNpcCF(def.giver)
					firstLegDist = distBetween(myPos, gcf, 350)
					travelSec = travelSec + (firstLegDist / glideSpeed)
					talkSec = talkSec + LEVEL_TALK_SEC
					if gcf then cursor = gcf end
				end

				local hadFirstActiveLeg = false
				for _, idx in ipairs(indices) do
					local obj = def.objectives and def.objectives[idx]
					if type(obj) == "table" then
						local need = math.max(1, tonumber(obj.count) or 1)
						local cur = (isActive and tonumber(counts[idx])) or 0
						totalNeed = totalNeed + need
						totalCur = totalCur + math.min(cur, need)
						local rem = isActive and math.max(0, need - cur) or need
						if rem > 0 then
							if obj.kind == "kill" then
								local mId = pickSafeKillMob(obj, def, allowMainSub, qState)
								if not mId then return nil end
								if not primaryMobId then primaryMobId = mId end
								local mPos = getMobPosHint(mId, obj)
								if mPos and not objZonePos then objZonePos = toVec3(mPos) end
								local legD = distBetween(cursor, mPos, 240)
								if isActive and not hadFirstActiveLeg then
									firstLegDist = legD
									hadFirstActiveLeg = true
								end
								travelSec = travelSec + (legD / glideSpeed)
								if mPos then cursor = mPos end
								local mInfo = md[mId]
								local sLvl = math.min(getMobSpawnLvl(mId, mInfo), maxLvl)
								combatSec = combatSec + rem * estimateMobKillSec(mInfo, myLevel, sLvl)
								mobKillXp = mobKillXp + rem * calcEffectiveMobXP(mInfo, myLevel, sLvl)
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
									if mPos and not objZonePos then objZonePos = toVec3(mPos) end
									local legD = distBetween(cursor, mPos, 240)
									if isActive and not hadFirstActiveLeg then
										firstLegDist = legD
										hadFirstActiveLeg = true
									end
									travelSec = travelSec + (legD / glideSpeed)
									if mPos then cursor = mPos end
									local realChance = math.clamp(tonumber(chance) or 0.10, 0.03, 1.0)
									local expKills = needMore / realChance
									-- Account for small-camp respawn waves & RNG drop variance on low-chance collect grinds
									local rngMult = (realChance <= 0.25 and expKills >= 5) and 1.15 or 1.0
									local mInfo = md[mId]
									local sLvl = math.min(getMobSpawnLvl(mId, mInfo), maxLvl)
									combatSec = combatSec + expKills * estimateMobKillSec(mInfo, myLevel, sLvl) * rngMult
									mobKillXp = mobKillXp + expKills * calcEffectiveMobXP(mInfo, myLevel, sLvl)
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
							elseif obj.kind == "carry" then
								-- Already carrying the NPC -> skip pickup leg and travel straight to turn-in NPC!
								if not (isActive and type(obj.who) == "string" and carrying == obj.who) then
									local targetNpc = obj.from or obj.who
									local tcf = type(targetNpc) == "string" and getNpcCF(targetNpc) or nil
									local legD = distBetween(cursor, tcf, 650)
									if isActive and not hadFirstActiveLeg then
										firstLegDist = legD
										hadFirstActiveLeg = true
									end
									travelSec = travelSec + (legD / glideSpeed)
									talkSec = talkSec + LEVEL_TALK_SEC
									if tcf then
										cursor = tcf
										if not objZonePos then objZonePos = toVec3(tcf) end
									else
										missingCarryReturn = true
									end
								end
							elseif obj.kind == "talk" or obj.kind == "deliver" then
								local targetNpc = obj.who
								local tcf = type(targetNpc) == "string" and getNpcCF(targetNpc) or nil
								local legD = distBetween(cursor, tcf, 220)
								if isActive and not hadFirstActiveLeg then
									firstLegDist = legD
									hadFirstActiveLeg = true
								end
								travelSec = travelSec + (legD / glideSpeed)
								talkSec = talkSec + LEVEL_TALK_SEC
								if tcf then
									cursor = tcf
									if not objZonePos then objZonePos = toVec3(tcf) end
								end
							elseif obj.kind == "reach" then
								local rPos = parseVec3(obj.at) or findNearestQuestPlace(getQuestPlaceKey(obj), myPos)
								local legD = distBetween(cursor, rPos, 240)
								if isActive and not hadFirstActiveLeg then
									firstLegDist = legD
									hadFirstActiveLeg = true
								end
								travelSec = travelSec + (legD / glideSpeed) + 1.5
								if rPos then
									cursor = rPos
									if not objZonePos then objZonePos = toVec3(rPos) end
								end
							elseif obj.kind == "gather" then
								local gPos = type(obj.item) == "string" and findNearestQuestPlace("collect_" .. obj.item, toVec3(cursor) or myPos) or nil
								if gPos then
									local legD = distBetween(cursor, gPos, 180)
									if isActive and not hadFirstActiveLeg then
										firstLegDist = legD
										hadFirstActiveLeg = true
									end
									travelSec = travelSec + (legD / glideSpeed)
									cursor = gPos
									if not objZonePos then objZonePos = toVec3(gPos) end
								end
								combatSec = combatSec + rem * 5.2
							elseif obj.kind == "craft" then
								combatSec = combatSec + rem * 6.5
							end
						end
					end
				end

				local turnInNpc = def.turnIn or def.giver
				local turnInCF = type(turnInNpc) == "string" and getNpcCF(turnInNpc) or nil
				local turnInD = distBetween(cursor, turnInCF, 220)
				if missingCarryReturn then
					turnInD = math.max(turnInD, 650)
				end
				travelSec = travelSec + (turnInD / glideSpeed)
				talkSec = talkSec + LEVEL_TALK_SEC

				local totalSec = math.max(4.0, travelSec + combatSec + talkSec)
				local totalXp = effQuestXp + parentXp + mobKillXp + synergyXp
				local xpPerMin = (totalXp / totalSec) * 60
				local bonusXp = (not isActive or totalCur == 0) and (unlockBonusXp[qId] or 0) or (unlockBonusXp[qId] or 0) * 0.5
				local giverMult = (type(def.giver) == "string" and levelGateGivers[def.giver]) and 1.10 or 1.0
				local score = (((totalXp + bonusXp) / totalSec) * 60) * giverMult
				local progressRatio = totalNeed > 0 and math.clamp(totalCur / totalNeed, 0, 1) or 0

				return {
					qId = qId,
					def = def,
					qState = qState,
					xpPerMin = xpPerMin,
					score = score,
					effQuestXp = effQuestXp,
					totalXp = totalXp,
					totalSec = totalSec,
					dist = firstLegDist,
					cur = totalCur,
					need = math.max(1, totalNeed),
					remaining = math.max(1, math.ceil(totalRemKills > 0 and totalRemKills or (totalNeed - totalCur))),
					progressRatio = progressRatio,
					primaryMobId = primaryMobId,
					objZonePos = objZonePos,
					giverNpc = def.giver,
					turnInNpc = turnInNpc,
				}
			end

			if def.anyOne == true then
				local bestBranch = nil
				for idx = 1, #(def.objectives or {}) do
					local ev = evalObjectiveIndices({ idx })
					if ev and ((not bestBranch) or ev.score > bestBranch.score) then
						bestBranch = ev
					end
				end
				return bestBranch
			end
			local allIdx = {}
			for idx = 1, #(def.objectives or {}) do allIdx[idx] = idx end
			return evalObjectiveIndices(allIdx)
		end

		-- Step A: Instant Turn-In for any READY quest on current floor
		-- With Same-Giver Adjacent-Zone Batch Turn-In Deferral (e.g. finish WitheredGrove 123 st away before flying 530 st back to Kade!)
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
			local topReady = readyList[1]
			local deferForCluster = false
			if (not topReady.isMain) and topReady.dist > 220 then
				for sibId, sibQ in pairs(qs.quests) do
					local sibDef = qd[sibId]
					if sibId ~= topReady.qId and type(sibQ) == "table" and sibQ.state == "active"
						and type(sibDef) == "table" and not isQuestMain(qs, sibId, sibDef)
						and getQFloor(sibId, sibDef) == curFloor
						and (sibDef.turnIn or sibDef.giver) == topReady.npcId
						and isQuestSafe(sibDef, sibId, false, sibQ) then
						local sibEv = evaluateQuest(sibId, sibDef, sibQ, true, false)
						if sibEv and sibEv.objZonePos and sibEv.xpPerMin >= bestGrindXpm * 0.85
							and distBetween(myPos, sibEv.objZonePos, 999) <= 280 then
							deferForCluster = true
							break
						end
					end
				end
			end
			if not deferForCluster then
				return topReady
			end
		end

		-- Step B: Deterministic Main Quest chain resolver (1x cliff-safe RamsOnTheRidge, Smart orQuests branch scoring, & Parent Main XP credit)
		local function resolveSubQuest(subId, mainName, parentMainXp, depth)
			if depth > 4 or type(subId) ~= "string" then return nil end
			if HARD_BLACKLIST_QUESTS[subId] then return nil end
			local subQ = qs.quests[subId]
			local subDef = qd[subId]
			if type(subQ) ~= "table" or type(subDef) ~= "table" then return nil end
			if subQ.state == "done" or isBlacklisted(subId) then return nil end
			if MAIN_ONCE_QUESTS[subId] and not isMainOnceAllowed(true, subQ, qs, qd, subId) then return nil end

			if subQ.state == "ready" then
				local npcId = subDef.turnIn or subDef.giver
				if type(npcId) == "string" and getNpcCF(npcId) then
					return { action = "turnin", qId = subId, def = subDef, npcId = npcId, mainName = mainName, isMain = true, prio = 3, score = 1e9 }
				end
				return nil
			elseif subQ.state == "active" then
				if isQuestSafe(subDef, subId, true, subQ) then
					local subObj = getIncompleteObjective(subQ, subDef)
					if subObj and LEVEL_QUEST_KINDS[subObj.kind] then
						local mId = getPrimaryMobForQuest(subDef, subQ, true)
						local isMini = mId ~= nil and type(md[mId]) == "table" and md[mId].miniboss == true
						local ev = evaluateQuest(subId, subDef, subQ, true, true, parentMainXp)
						return {
							action = "do",
							qId = subId,
							def = subDef,
							qState = subQ,
							mainName = mainName,
							isMain = true,
							prio = 2,
							isMiniboss = isMini,
							huntMobId = mId,
							xpPerMin = ev and ev.xpPerMin or 0,
							score = ev and ev.score or 0,
						}
					end
				end
				return nil
			elseif subQ.state == "available" then
				if (tonumber(subDef.minLevel) or 1) <= myLevel
					and isQuestSafe(subDef, subId, true, subQ)
					and type(subDef.giver) == "string" and getNpcCF(subDef.giver) then
					local mId = getPrimaryMobForQuest(subDef, subQ, true)
					local isMini = mId ~= nil and type(md[mId]) == "table" and md[mId].miniboss == true
					local ev = evaluateQuest(subId, subDef, subQ, false, true, parentMainXp)
					return {
						action = "accept",
						qId = subId,
						def = subDef,
						npcId = subDef.giver,
						mainName = mainName,
						isMain = true,
						prio = 1,
						isMiniboss = isMini,
						huntMobId = mId,
						xpPerMin = ev and ev.xpPerMin or 0,
						score = ev and ev.score or 0,
					}
				end
				return nil
			elseif subQ.state == "hidden" and type(subDef.after) == "string" then
				return resolveSubQuest(subDef.after, mainName, parentMainXp, depth + 1)
			end
			return nil
		end

		local mainStep = nil
		for _, mq in ipairs(mainQuests) do
			local qId, q, def = mq.qId, mq.q, mq.def
			local mqXp = calcEffectiveQuestXP(def, q, myLevel, md)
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
								local step = resolveSubQuest(bId, def.name or qId, mqXp, 0)
								if step then
									local better = false
									if not bestBranch then
										better = true
									elseif step.prio ~= bestBranch.prio then
										better = step.prio > bestBranch.prio
									elseif math.abs((step.score or 0) - (bestBranch.score or 0)) > 1.0 then
										better = (step.score or 0) > (bestBranch.score or 0)
									else
										better = step.qId < bestBranch.qId
									end
									if better then bestBranch = step end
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
								local ev = evaluateQuest(qId, def, q, true, true, 0)
								mainStep = {
									action = "do",
									qId = qId,
									def = def,
									qState = q,
									mainName = def.name or qId,
									isMain = true,
									isMiniboss = isMini,
									huntMobId = mId,
									xpPerMin = ev and ev.xpPerMin or 0,
									score = ev and ev.score or 0,
								}
								break
							end
						end
						if def.inOrder then break end
					end
				end
			end
			if mainStep then break end
		end

		local function isBetterCand(a, b)
			if not b then return true end
			if math.abs((a.score or a.xpPerMin) - (b.score or b.xpPerMin)) > 1.0 then
				return (a.score or a.xpPerMin) > (b.score or b.xpPerMin)
			end
			if math.abs(a.dist - b.dist) > 5.0 then return a.dist < b.dist end
			return a.qId < b.qId
		end

		local effCommittedMain = committedIsMain and (mainStep ~= nil and mainStep.qId == committedId)

		-- Evaluate committed quest, viable vs stale active quests (eliminating 2/2 stale lockout!), and available quests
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

		local totalActiveSideCount = 0
		local viableActiveSideCount = 0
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
						totalActiveSideCount = totalActiveSideCount + 1
						local obj = getIncompleteObjective(q, def)
						if obj and LEVEL_QUEST_KINDS[obj.kind] then
							local ev = evaluateQuest(qId, def, q, true, allowM)
							if ev then
								ev.action = "do"
								ev.isMain = allowM
								-- Only count non-obsolete active side quests against MAX_ACTIVE_SIDE_QUESTS so stale low-level quests NEVER lock out new quests!
								if bestGrindXpm <= 0 or ev.xpPerMin >= bestGrindXpm * 0.70 or ev.score >= bestGrindXpm * 0.85 then
									viableActiveSideCount = viableActiveSideCount + 1
								end
								if isBetterCand(ev, bestAct) then bestAct = ev end
							end
						end
					end
				elseif q.state == "available" and not isQuestMain(qs, qId, def) and (tonumber(def.minLevel) or 1) <= myLevel then
					if (not HARD_BLACKLIST_QUESTS[qId]) and (not MAIN_ONCE_QUESTS[qId]) and type(def.giver) == "string"
						and isQuestSafe(def, qId, false, q) and getNpcCF(def.giver) then
						local ev = evaluateQuest(qId, def, q, false, false)
						if ev and (ev.xpPerMin >= minAcceptXpm or ev.score >= bestGrindXpm * 1.10) then
							ev.action = "accept"
							ev.npcId = def.giver
							availList[#availList + 1] = ev
							if isBetterCand(ev, bestAvail) then bestAvail = ev end
						end
					end
				end
			end
		end

		local canAcceptMoreSide = (viableActiveSideCount < MAX_ACTIVE_SIDE_QUESTS) and (totalActiveSideCount < HARD_MAX_ACTIVE_SIDE)

		-- Same-mob stack OR Same-Giver Adjacent-Zone Cluster Batching (e.g. Kade: FangRocks + TheWitheredGrove 123 st apart!)
		local function findNearbySynergyAccept(focus)
			if (not canAcceptMoreSide) or type(focus) ~= "table" then
				return nil
			end
			local maxDetour = (focus.cur > 0) and 80 or 220
			local bestStack = nil
			for _, av in ipairs(availList) do
				if av.qId ~= focus.qId then
					local sameMobOk = (type(focus.primaryMobId) == "string" and av.primaryMobId == focus.primaryMobId)
						and (av.dist <= maxDetour)
						and (focus.cur == 0 or (focus.remaining or 0) >= 3)
					local clusterOk = (focus.cur == 0)
						and (type(focus.giverNpc) == "string" and av.giverNpc == focus.giverNpc)
						and (av.dist <= 160)
						and (av.objZonePos ~= nil and focus.objZonePos ~= nil)
						and (distBetween(av.objZonePos, focus.objZonePos, 999) <= 280)
						and (av.xpPerMin >= bestGrindXpm * 1.15)
					if sameMobOk or clusterOk then
						if isBetterCand(av, bestStack) then bestStack = av end
					end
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
			if not deferMain then
				return mainStep
			end
		end

		-- Step G: Anti-Over-Accepting, Cluster Batching, & Stale-Quest Eviction Arbitration
		local focusAct = committedCand or bestAct
		if focusAct then
			-- Allow switching to a significantly better ALREADY-ACTIVE quest (no extra pickup!)
			if bestAct and bestAct.qId ~= focusAct.qId then
				local switchMult = (focusAct.cur > 0) and 1.35 or 1.25
				if bestAct.score >= focusAct.score * switchMult then
					focusAct = bestAct
				end
			end

			-- If below active side-quest cap, allow a nearby same-mob OR same-giver adjacent-zone cluster stack before leaving NPC
			local stackAccept = findNearbySynergyAccept(focusAct)
			if stackAccept then
				return stackAccept
			end

			-- If focus quest is obsolete/stale vs mob grinding, prefer a fresh better available quest first, otherwise grind!
			if bestGrindXpm > 0 then
				local minKeepRatio = (focusAct.cur > 0) and 0.70 or 0.85
				if focusAct.xpPerMin < bestGrindXpm * minKeepRatio and focusAct.score < bestGrindXpm * 0.95 then
					if bestAvail and canAcceptMoreSide and bestAvail.xpPerMin >= bestGrindXpm * 0.92 then
						return bestAvail
					end
					return { action = "grind", grindXpm = bestGrindXpm }
				end
			end

			-- If focus quest has 0 progress and we have capacity, only accept a decisively stronger new quest (+40% score)
			if focusAct.cur == 0 and canAcceptMoreSide
				and bestAvail and bestAvail.score >= focusAct.score * 1.40 then
				return bestAvail
			end

			return focusAct
		end

		if bestAvail and canAcceptMoreSide then
			return bestAvail
		end

		return { action = "grind", grindXpm = bestGrindXpm }
	end
	ClientCtx.selectLevelQuestDecision = selectLevelQuestDecision
	ClientCtx.getQuestPlaceKey = getQuestPlaceKey
	ClientCtx.findNearestQuestPlace = findNearestQuestPlace

	-- Shared helper to mine/gather an item node (e.g. Coal / IronOre / PineLog / RedIronOre) with real progress verification & node blacklist
	local function doGatherItemStep(itemId, giverNpc, abortFn)
		local now = os.clock()
		local node, reach = findGatherNodeForItem(itemId, LV.gatherNodeBlacklist, now)
		if not node then
			local hrp = getHRP()
			local qpPos = findNearestQuestPlace("collect_" .. tostring(itemId), hrp and hrp.Position)
			if qpPos and hrp and (qpPos - hrp.Position).Magnitude > 30 then
				LV.status = "Glide -> " .. tostring(itemId)
				LV.targetText = "Stream " .. tostring(itemId) .. " nodes"
				moveToCFrame(CFrame.new(qpPos + Vector3.new(0, 2, 0)), nil, abortFn)
				task.wait(0.35)
				node, reach = findGatherNodeForItem(itemId, LV.gatherNodeBlacklist, os.clock())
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
					node, reach = findGatherNodeForItem(itemId, LV.gatherNodeBlacklist, os.clock())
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
			local beforeInv = countQuestItemInInv(itemId)
			local beforeRefusedAt = LV.lastGatherRefusedAt or 0
			setFlatFacing(ch, np)
			pcall(rem.LifeSkillRequest.FireServer, rem.LifeSkillRequest, "Gather", node)
			local deadline = os.clock() + 8.0
			local succeeded = false
			while os.clock() < deadline and isAliveEpoch() and S.level.enabled and not isGuardPaused() do
				if (LV.lastGatherRefusedAt or 0) > beforeRefusedAt then
					LV.gatherNodeBlacklist[node] = os.clock() + 45
					return false
				end
				if (not node.Parent) or node:GetAttribute("Depleted") == true or countQuestItemInInv(itemId) > beforeInv then
					succeeded = true
					break
				end
				task.wait(0.2)
			end
			if not succeeded then
				LV.gatherNodeBlacklist[node] = os.clock() + 30
				return false
			end
			return true
		end
		return false
	end

	local function getQuestProgressSig(qId)
		local qs = LS.ps("QuestState")
		local q = qs and type(qs.quests) == "table" and qs.quests[qId]
		local carry = tostring(LocalPlayer:GetAttribute("Carrying") or "")
		if type(q) ~= "table" then return "", 0, carry end
		local sum = 0
		if type(q.counts) == "table" then
			for _, v in ipairs(q.counts) do
				sum = sum + (tonumber(v) or 0)
			end
		end
		return tostring(q.state or ""), sum, carry
	end

	-- Verifies actual quest state/count/carrying transition after talking to NPC so silent dialogue refusals never cause infinite loops
	local function talkWithFailGuard(qId, npcId, now)
		local prevState, prevSum, prevCarry = getQuestProgressSig(qId)
		local ok = ClientCtx.talkToNPC(npcId, function() return not S.level.enabled end)
		local progressed = false
		if ok then
			-- Dynamic ping-aware wait (exits immediately on first state/count/carry change; tolerates 3-hop NPC dialogues at 250-350ms ping)
			local pingPad = (type(ClientCtx.getPingSec) == "function") and math.clamp(ClientCtx.getPingSec() * 3.0, 0, 1.5) or 0.4
			local deadline = os.clock() + 1.8 + pingPad
			while os.clock() < deadline and isAliveEpoch() and S.level.enabled do
				local curState, curSum, curCarry = getQuestProgressSig(qId)
				if curState ~= prevState or curSum ~= prevSum or curCarry ~= prevCarry then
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

	-- Dynamically pick the highest-XP level-safe mob zone on the current floor (merges live SpawnZones + STATIC_FLOOR_ZONES + real mobScale!)
	local function pickBestLevelingMob(myLevel, now)
		local md = LS.shared("MobData") or {}
		local curFloor = getCurrentFloor()
		local maxLvl = myLevel + (tonumber(S.level.maxMobDelta) or 1)
		local hrp = getHRP()
		local myPos = hrp and hrp.Position or Vector3.zero
		local glideSpeed = getLevelGlideSpeed()

		-- Gather candidate mob zones keyed by (mobId, zoneLevelTier) so multi-tier mobs never drag low-level players into high-level nests
		local candidates = {} -- [bucketKey] = { mobId, level, maxLevel, xp, hp, boss, zoneCF, zoneName, zoneDist, liveMob, liveDist }
		local maxNonBossLvl = STATIC_FLOOR_MAX_NONBOSS_LVL[curFloor] or 1

		local function addZoneCandidate(mId, zMin, zMax, zCF, zName)
			local info = md[mId]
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
			local dZone = (zCF.Position - myPos).Magnitude
			if not entry then
				candidates[bucketKey] = {
					mobId = mId,
					level = zMin,
					maxLevel = zMax,
					xp    = (info and tonumber(info.xp)) or 10,
					hp    = (info and (tonumber(info.maxHealth) or tonumber(info.hp))) or 100,
					boss  = isBoss,
					zoneCF = zCF,
					zoneName = zName,
					zoneDist = dZone,
					liveMob = nil,
					liveDist = math.huge,
				}
			elseif dZone < entry.zoneDist then
				entry.zoneCF = zCF
				entry.zoneName = zName
				entry.zoneDist = dZone
			end
		end

		local sz = Workspace:FindFirstChild("SpawnZones")
		if sz then
			for _, p in ipairs(sz:GetChildren()) do
				if p:IsA("BasePart") then
					local mId = p:GetAttribute("Mob")
					if type(mId) == "string" and mId ~= "" then
						local info = md[mId]
						local baseLvl = (info and tonumber(info.level)) or 1
						local zMin, zMax = parseZoneLevelRange(p:GetAttribute("Levels"), baseLvl)
						addZoneCandidate(mId, zMin, zMax, p.CFrame, p.Name)
					end
				end
			end
		end
		-- Merge streaming-proof static floor zones so standing in Starter Town still knows Lv.7-10 northern zones!
		local staticList = STATIC_FLOOR_ZONES[curFloor]
		if type(staticList) == "table" then
			for _, z in ipairs(staticList) do
				addZoneCandidate(z.mob, z.minLv, z.maxLv, CFrame.new(z.pos), z.name)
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

		-- Rank safe mob zones by real XP/min (ProgressionConfig mobScale + xpScale + HP-based TTK + realistic travel amortization)
		local bestSafe, bestSafeScore = nil, -math.huge
		local bestFallback, lowestLvl = nil, math.huge

		for _, c in pairs(candidates) do
			if (not SKIP_DANGEROUS_LEVEL_MOBS[c.mobId]) and (not SKIP_MAIN_ONCE_MOBS[c.mobId]) and (not SKIP_NONMAIN_LEVEL_MOBS[c.mobId]) and ((not c.boss) or S.level.includeBosses) then
				if c.level < lowestLvl or (c.level == lowestLvl and bestFallback and c.xp > bestFallback.xp) then
					lowestLvl = c.level
					bestFallback = c
				end
				if c.level <= maxLvl then
					local effLvl = (c.level + math.min(c.maxLevel or c.level, maxLvl)) * 0.5
					local mInfo = md[c.mobId]
					local scaledXp = calcEffectiveMobXP(mInfo or { xp = c.xp, level = c.level }, myLevel, effLvl)
					local killSec = estimateMobKillSec(mInfo or { maxHealth = c.hp, level = c.level }, myLevel, effLvl) + 1.5
					local d = c.liveMob and c.liveDist or c.zoneDist
					local amortSec = math.min(d, 600) / (glideSpeed * 15)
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
				LV.lastPausedAt = 0
			else
				if (LV.lastPausedAt or 0) <= 0 and LV.startTime > 0 then
					LV.lastPausedAt = now
				end
				LV.status = isGuardPaused() and "Guard Paused" or "Waiting Respawn"
			end
			task.wait(0.25)
			return
		end

		if (LV.lastPausedAt or 0) > 0 then
			LV.pausedSec = (LV.pausedSec or 0) + math.max(0, now - LV.lastPausedAt)
			LV.lastPausedAt = 0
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

		-- A broken weapon hits for 30%. Repairs spend Col, so without gear permission we only say so.
		if S.level.allowGearChanges ~= true and tonumber(LocalPlayer:GetAttribute("WeaponDurability")) == 0
			and now - (LV.brokenWarnAt or -999) > 300 then
			LV.brokenWarnAt = now
			notify("Auto Leveling", "Weapon is broken (30% damage). Repair it at a smith or turn on Allow Gear Changes.", 8)
		end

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
						carrying         = LocalPlayer:GetAttribute("Carrying"),
						glideSpeed       = S.level.glideSpeed,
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
										zcf, zName = findStaticZoneForMob(curFloor, huntMobId, questMaxLvl, hrp and hrp.Position)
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
				elseif decision.action == "grind" then
					LV.committedQuestId = nil
					LV.committedIsMain = false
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
		local speedCap = (type(ClientCtx.getStealthSpeedCap) == "function" and ClientCtx.getStealthSpeedCap()) or 24
		local safeLongSpd = math.clamp(tonumber(S.travel.glideSpeed) or 24, 14, math.min(24, speedCap))
		local spd = (inRoom and dist <= 75) and math.clamp(tonumber(S.farm.attachSpeed) or 24, 14, speedCap) or safeLongSpd
		local ms = ClientCtx.MovementStatus
		if inRoom and ms and type(ms.speedCap) == "number" and (os.clock() - (ms.lastCorrectionAt or 0)) < 6 then
			spd = math.min(spd, math.max(14, ms.speedCap))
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
			if not S.parry.enabled then
				S.parry.enabled = true
				if ClientCtx.Toggles and ClientCtx.Toggles.ParryEnabled then
					pcall(ClientCtx.Toggles.ParryEnabled.SetValue, ClientCtx.Toggles.ParryEnabled, true)
				end
			end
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
			if BR.escaping then
				-- Out of the room after an escape (or a death during one): do not walk straight back in.
				BR.escaping, BR.crystalSentAt, BR.chargeSeen = false, nil, false
				BR.escapedAt = now
				S.boss.enabled = false
				if ClientCtx.Toggles and ClientCtx.Toggles.BossEnabled then
					pcall(ClientCtx.Toggles.BossEnabled.SetValue, ClientCtx.Toggles.BossEnabled, false)
				end
				BR.status = "Left the boss room (escape). Auto Floor Boss is off"
				notify("Auto Floor Boss", "Left the boss room with a Teleport Crystal. Auto Floor Boss is off.", 6)
				return
			end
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

		-- 1B) Emergency Teleport Crystal. The room has no exit, so at or below escapePct back away from the boss and crush a
		-- Teleport Crystal. It charges for ItemData.TeleportCharge (3 s) with the character frozen and Block, Dodge and attacks
		-- refused, and a hit is expected to cancel it, so it is crushed only when PE.quietWindow says nothing can land a hit
		-- for the whole charge (+ ping + margin). All of our inputs pause while it charges (ClientCtx.isTeleportCharging).
		if S.boss.escapeCrystal and not BR.escapeGaveUp and (BR.escaping or hpPct <= (tonumber(S.boss.escapePct) or 40)) then
			BR.escaping = true
			local srvNow = Workspace:GetServerTimeNow()
			local tcu = ch:GetAttribute("TeleportChargeUntil")
			if type(tcu) == "number" and srvNow < tcu then
				BR.chargeSeen = true
				BR.status = ("Teleport Crystal charging (%.1fs)"):format(tcu - srvNow)
				RunService.Heartbeat:Wait()
				return
			end
			if BR.crystalSentAt then
				if BR.chargeSeen then
					-- The charge ended and we are still in the room: it was cancelled. Try again in the next quiet window.
					BR.crystalCancels = (BR.crystalCancels or 0) + 1
					BR.crystalSentAt, BR.chargeSeen = nil, false
					BR.crystalRetryAt = now + 0.3
				elseif now - BR.crystalSentAt > 1.2 then
					-- No charge ever started: refused (anti crystal area, combat rule or bad item).
					BR.crystalRefusals = (BR.crystalRefusals or 0) + 1
					BR.crystalSentAt = nil
					BR.crystalRetryAt = now + 2.0
					if BR.crystalRefusals >= 3 then
						BR.escapeGaveUp = true
						notify("Auto Floor Boss", "Teleport Crystal was refused 3 times; fighting on with back off.", 6)
					end
				else
					BR.status = "Teleport Crystal sent, waiting for the charge"
					RunService.Heartbeat:Wait()
					return
				end
			end

			local crystalUid = nil
			local inv = LS.ps("InventoryState")
			for _, it in ipairs((inv and inv.items) or {}) do
				if type(it) == "table" and it.id == "TeleportCrystal" and it.uid then crystalUid = it.uid break end
			end
			local idata = LS.shared("ItemData")
			local charge = (idata and tonumber(idata.TeleportCharge)) or 3
			local ping = (type(ClientCtx.getLivePingSec) == "function" and ClientCtx.getLivePingSec()) or 0.1
			local need = charge + ping + 0.35
			local quiet = (pe and type(pe.quietWindow) == "function") and pe.quietWindow(240, need + 0.5) or 0
			local disabled = ch:GetAttribute("Ragdolled") == true
			for _, attrName in ipairs({ "StunnedUntil", "ParalysedUntil", "BoundUntil" }) do
				local u = ch:GetAttribute(attrName)
				if type(u) == "number" and srvNow < u then disabled = true end
			end
			local rem = LS.getRemotes()
			if crystalUid and rem and rem.InventoryRequest and quiet >= need and not apBusy and not disabled and now >= (BR.crystalRetryAt or 0) then
				if type(ClientCtx.cancelMove) == "function" then ClientCtx.cancelMove() end
				if type(ClientCtx.setNoclipOwner) == "function" then ClientCtx.setNoclipOwner("Combat", false) end
				hrp.AssemblyLinearVelocity = Vector3.zero
				ClientCtx.crystalHoldUntil = now + 1.2 -- covers the trip until TeleportChargeUntil replicates
				pcall(rem.InventoryRequest.FireServer, rem.InventoryRequest, "Use", crystalUid)
				BR.crystalSentAt, BR.chargeSeen = now, false
				BR.crystalTries = (BR.crystalTries or 0) + 1
				BR.status = ("Crushing Teleport Crystal (quiet %.1fs)"):format(quiet)
				RunService.Heartbeat:Wait()
				return
			end
			BR.status = crystalUid and ("Escape: waiting for a %.1fs opening (now %.1fs)"):format(need, math.min(quiet, 99)) or "Escape: no Teleport Crystal, backing off"
			-- Until then keep the distance (adds and the boss must walk to us) and leave Auto Parry in charge.
			if not apBusy then
				local mcf = getMobCF(target)
				if mcf then
					local away = Vector3.new(hrp.Position.X - mcf.Position.X, 0, hrp.Position.Z - mcf.Position.Z).Magnitude
					if away < 70 then
						local safePt = findSafeEscapePoint(hrp, mcf.Position, 85)
						if safePt then
							if type(ClientCtx.setNoclipOwner) == "function" then ClientCtx.setNoclipOwner("Combat", true) end
							stepTowardSafePoint(ch, hrp, safePt, dt)
						end
					end
				end
			end
			RunService.Heartbeat:Wait()
			return
		end

		if BR.backingOff then
			BR.status = ("Back Off (HP %d%% -> %d%%)"):format(math.floor(hpPct), tonumber(S.boss.resumePct) or 55)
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
