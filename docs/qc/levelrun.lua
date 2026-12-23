-- Background leveling run with HP guard. Result in shared.QC. Stop early with shared.QCStop = true.
local MINUTES = shared.QCMinutes or 8
local ctx = shared.ClientCtx
local LV, Cb, PE = ctx.Leveler, ctx.Combat, ctx.PE
local lp = game:GetService("Players").LocalPlayer
local Q = { cnt = {}, tl = {}, swings = {}, bad = {}, done = false, min = 1, why = "time", retreats = 0, t0 = os.clock(),
	xp0 = lp:GetAttribute("XP"), col0 = lp:GetAttribute("Col"), lives0 = lp:GetAttribute("Lives"), lvl0 = lp:GetAttribute("Level"), sp0 = lp:GetAttribute("StatPoints") }
shared.QC, shared.QCStop = Q, false
local function add(k) Q.cnt[k] = (Q.cnt[k] or 0) + 1 end
local Rm = game:GetService("ReplicatedStorage").Remotes
local cons = {}
cons[1] = Rm.CombatEvent.OnClientEvent:Connect(function(n, x)
	if n == "Refused" then add("REFUSED:" .. tostring(x))
	elseif n == "Hit" and type(x) == "table" then
		if x.attacker == lp.Character then add("MYHIT")
		elseif x.target == lp.Character then
			add("ONME:" .. tostring(x.result))
			if x.result == "hit" then
				local at = os.clock()
				task.delay(0.1, function()
					local s = string.format("%.2f HIT by %s", at, tostring(x.attacker))
					for _, p in ipairs(PE.logs) do
						local c = tonumber(p.clk) or 0
						if c > at - 1.5 and c <= at + 0.05 then
							s = s .. string.format(" || %.2f %s %s eta=%s d=%s f=%s %s", c, tostring(p.ev), tostring(p.src), tostring(p.etaMs), tostring(p.dist), tostring(p.facingDeg), tostring(p.note or ""):sub(1, 45))
						end
					end
					for _, w in ipairs(Q.swings) do if w > at - 1.6 and w < at then s = s .. string.format(" || %.2f SWING", w) end end
					if #Q.bad < 25 then Q.bad[#Q.bad + 1] = s end
				end)
			end
		end
	end
end)
local sm = Rm:FindFirstChild("ServerMove", true)
if sm then cons[2] = sm.OnClientEvent:Connect(function() add("SERVERMOVE") end) end
local sw, sk = Cb.swingsTotal, Cb.nextSkillAt
cons[3] = game:GetService("RunService").Heartbeat:Connect(function()
	if Cb.nextSkillAt ~= sk then sk = Cb.nextSkillAt; add("SKILL"); Q.swings[#Q.swings + 1] = os.clock() end
	if Cb.swingsTotal ~= sw then sw = Cb.swingsTotal; add("SWING"); Q.swings[#Q.swings + 1] = os.clock() end
end)
task.spawn(function()
	ctx.Toggles.ParryEnabled:SetValue(true)
	ctx.Toggles.LevelEnabled:SetValue(true)
	local last
	while os.clock() - Q.t0 < MINUTES * 60 and not shared.QCStop and ctx.isAliveEpoch() do
		task.wait(0.1)
		local ch = lp.Character
		local h = ch and ch:FindFirstChildOfClass("Humanoid")
		if h then
			local r = h.Health / h.MaxHealth
			Q.min = math.min(Q.min, r)
			if r <= 0 then Q.why = "died"; break end
			if r < 0.33 then Q.why = "hp"; break end
		end
		if (lp:GetAttribute("Lives") or 0) < (Q.lives0 or 0) then Q.why = "lost life"; break end
		local s = (tostring(LV.status) .. " | " .. tostring(LV.targetText)):gsub("[%d%.]+m", "_m"):gsub("%d+%%", "_%%"):gsub("%d+/", "_/")
		if s ~= last then
			last = s
			if #Q.tl < 60 then Q.tl[#Q.tl + 1] = string.format("%.0f %s xp%+d", os.clock() - Q.t0, s:sub(1, 80), (lp:GetAttribute("XP") or 0) - (Q.xp0 or 0)) end
		end
	end
	ctx.Toggles.LevelEnabled:SetValue(false)
	ctx.cancelMove()
	Q.endT = os.clock() - Q.t0
	local ch = lp.Character
	local R = ch and ch:FindFirstChild("HumanoidRootPart")
	local rt = os.clock()
	while R and R.Parent and os.clock() - rt < 90 and Vector3.new(R.Position.X, 0, R.Position.Z + 90).Magnitude > 12 do
		ctx.moveToXZ(0, -90, nil, nil, function() return os.clock() - rt > 90 end)
		task.wait(0.2)
	end
	ctx.Toggles.ParryEnabled:SetValue(false)
	for _, c in pairs(cons) do c:Disconnect() end
	Q.done = true
end)
