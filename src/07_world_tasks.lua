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
