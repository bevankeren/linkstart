-- Boss fight QC with a safety stop. Result in shared.BQ, stop early with shared.BQStop = true.
-- Runs Auto Floor Boss (ctx.Toggles.BossEnabled) with Auto Parry, and counts every defence outcome per boss attack from PE.logs.
-- Per attack (BQ.per[attackName]): PARRY, DODGE, HIT, BLOCKED (plain block that did not parry), plus BQ.hits with the log around each hit taken.
local MINUTES = shared.BQMinutes or 15
local STOP_HP = shared.BQStopHp or 0.18 -- below this fraction of max HP the run ends and the boss loop is switched off
local ctx = shared.ClientCtx
local PE = ctx.PE
local lp = game:GetService("Players").LocalPlayer
local B = {
	per = {}, hits = {}, why = "time", done = false, minHp = 1, t0 = os.clock(), tl = {},
	xp0 = lp:GetAttribute("XP"), lvl0 = lp:GetAttribute("Level"), lives0 = lp:GetAttribute("Lives"), entered = false, firstLogSeq = nil,
}
shared.BQ, shared.BQStop = B, false

local function per(name)
	local r = B.per[name]
	if not r then
		r = { PARRY = 0, DODGE = 0, HIT = 0, BLOCKED = 0, other = 0, deltaSum = 0, deltaN = 0 }
		B.per[name] = r
	end
	return r
end

local logs = PE.logs
local scanned = #logs
local function scan()
	-- PE.logs is a ring; walk by seq so nothing is counted twice.
	local lastSeq = B.lastSeq or 0
	local top = lastSeq
	for i = #logs, 1, -1 do
		local p = logs[i]
		local sq = tonumber(p.seq) or 0
		if sq <= lastSeq then break end
		if sq > top then top = sq end
		if p.stage == "outcome" then
			local name = tostring(p.attack or p.src or "?")
			local who = tostring(p.att or "?")
			local r = per(who .. "/" .. name)
			local ev = tostring(p.ev)
			if ev == "PARRY" then r.PARRY += 1
			elseif ev == "HIT" then
				r.HIT += 1
				if #B.hits < 40 then
					local s = string.format("%.2f %s/%s HIT dist=%s face=%s act=%s dMs=%s ping=%s hb=%s", tonumber(p.clk) or 0, who, name, tostring(p.dist), tostring(p.facingDeg), tostring(p.action), tostring(p.deltaMs), tostring(p.ping), tostring(p.hb))
					B.hits[#B.hits + 1] = s
				end
			elseif ev == "DODGE" or p.action == "DEF_DDG" then r.DODGE += 1
			elseif ev == "BLOCKED" or ev == "BLOCK" then r.BLOCKED += 1
			else r.other += 1 end
			if tonumber(p.deltaMs) then r.deltaSum += tonumber(p.deltaMs); r.deltaN += 1 end
		end
	end
	B.lastSeq = top
end
B.lastSeq = (logs[#logs] and tonumber(logs[#logs].seq)) or 0

-- Teleport Crystal events for our character (Crush, TeleportCharge, TeleportCancel, Used, Arrived)
B.crystalEv = {}
local invEv = ctx.LS.getRemotes().InventoryEvent
local crystalCon = invEv.OnClientEvent:Connect(function(name, inst)
	if inst == lp.Character and #B.crystalEv < 30 then
		local h = lp.Character and lp.Character:FindFirstChildOfClass("Humanoid")
		B.crystalEv[#B.crystalEv + 1] = string.format("%.2f %s hp=%s", os.clock() - B.t0, tostring(name), h and math.floor(h.Health) or "?")
	end
end)

local function stopBoss()
	pcall(function() crystalCon:Disconnect() end)
	pcall(function() ctx.Toggles.BossEnabled:SetValue(false) end)
	pcall(function() ctx.cancelMove() end)
end

task.spawn(function()
	ctx.Toggles.ParryEnabled:SetValue(true)
	ctx.Toggles.BossEnabled:SetValue(true)
	local lastStatus
	while os.clock() - B.t0 < MINUTES * 60 and not shared.BQStop and ctx.isAliveEpoch() do
		task.wait(0.15)
		scan()
		local ch = lp.Character
		local h = ch and ch:FindFirstChildOfClass("Humanoid")
		if h then
			local r = h.Health / h.MaxHealth
			B.minHp = math.min(B.minHp, r)
			if h.Health <= 0 then B.why = "died"; break end
			if STOP_HP > 0 and r < STOP_HP and lp:GetAttribute("BossFight") ~= nil then B.why = "low hp"; break end
		end
		if lp:GetAttribute("BossFight") ~= nil then B.entered = true end
		if (lp:GetAttribute("Lives") or 0) < (B.lives0 or 0) then B.why = "lost life"; break end
		local BR = ctx.BossRunner
		local st = BR and tostring(BR.status) .. " | " .. tostring(BR.targetText) or "?"
		st = st:gsub("[%d%.]+m", "_m"):gsub("%d+%%", "_%%")
		if st ~= lastStatus then
			lastStatus = st
			if #B.tl < 80 then B.tl[#B.tl + 1] = string.format("%.0f %s xp%+d", os.clock() - B.t0, st:sub(1, 80), (lp:GetAttribute("XP") or 0) - (B.xp0 or 0)) end
		end
		if B.entered and lp:GetAttribute("BossFight") == nil and B.why == "time" and os.clock() - B.t0 > 30 then
			-- fight is over (victory, or thrown out); give the loop a moment to loot, then end
			local t = os.clock()
			while os.clock() - t < 8 and ctx.isAliveEpoch() do task.wait(0.2); scan() end
			B.why = "left boss room"
			break
		end
	end
	scan()
	stopBoss()
	B.endT = os.clock() - B.t0
	B.lvl1, B.xp1, B.lives1 = lp:GetAttribute("Level"), lp:GetAttribute("XP"), lp:GetAttribute("Lives")
	local BR = ctx.BossRunner
	B.escape = BR and string.format("tries=%s cancels=%s refusals=%s gaveUp=%s escapedAt=%s", tostring(BR.crystalTries), tostring(BR.crystalCancels), tostring(BR.crystalRefusals), tostring(BR.escapeGaveUp), tostring(BR.escapedAt)) or "?"
	B.done = true
end)
