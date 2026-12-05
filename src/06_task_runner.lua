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
