-- Teleport Crystal escape test on normal mobs. Result in shared.ET. Uses one Teleport Crystal.
-- Fights through Auto Leveling until in combat, then stops, backs away from the nearest mob and crushes the crystal
-- once PE.quietWindow covers the charge (same rule as the boss escape). Records the game's crystal events,
-- TeleportChargeUntil, our input gate, hits taken during the charge and whether we arrived or were cancelled.
local ctx = shared.ClientCtx
local PE = ctx.PE
local lp = game:GetService("Players").LocalPlayer
local rem = ctx.LS.getRemotes()
local E = { ev = {}, samples = {}, done = false, why = "?", t0 = os.clock(), hitsDuringCharge = 0 }
shared.ET = E
local function srv() return workspace:GetServerTimeNow() end
local function inCombat()
	for _, a in ipairs({ "EnemyCombatUntil", "PlayerCombatUntil" }) do
		local u = lp:GetAttribute(a)
		if type(u) == "number" and srv() < u then return true end
	end
	return false
end
local cons = {}
cons[1] = rem.InventoryEvent.OnClientEvent:Connect(function(name, inst)
	if inst == lp.Character then E.ev[#E.ev + 1] = string.format("%.2f %s", os.clock() - E.t0, tostring(name)) end
end)
cons[2] = rem.CombatEvent.OnClientEvent:Connect(function(n, x)
	if n == "Hit" and type(x) == "table" and x.target == lp.Character and E.crushedAt then
		E.ev[#E.ev + 1] = string.format("%.2f HIT %s", os.clock() - E.t0, tostring(x.result))
		if x.result == "hit" then E.hitsDuringCharge += 1 end
	end
end)

task.spawn(function()
	ctx.Toggles.ParryEnabled:SetValue(true)
	ctx.Toggles.LevelEnabled:SetValue(true)
	local t = os.clock()
	while os.clock() - t < 300 and not inCombat() do task.wait(0.2) end
	if not inCombat() then E.why = "never in combat"; ctx.Toggles.LevelEnabled:SetValue(false); E.done = true; return end
	-- let a few attacks land on our guard so the mobs have history and the combat tag is fresh
	local seen = 0
	local tw0 = os.clock()
	local hc = rem.CombatEvent.OnClientEvent:Connect(function(n, x)
		if n == "Hit" and type(x) == "table" and x.target == lp.Character then seen += 1 end
	end)
	while seen < (shared.ETAttacks or 2) and os.clock() - tw0 < 40 do task.wait(0.1) end
	hc:Disconnect()
	local u0 = lp:GetAttribute("EnemyCombatUntil")
	E.combatTagAtStop = type(u0) == "number" and (u0 - srv()) or nil
	ctx.Toggles.LevelEnabled:SetValue(false)
	ctx.cancelMove()
	E.combatAtStop = inCombat()
	local ch = lp.Character
	local R = ch.HumanoidRootPart
	local uid
	for _, it in ipairs(ctx.LS.ps("InventoryState").items) do if it.id == "TeleportCrystal" then uid = it.uid break end end
	if not uid then E.why = "no crystal"; E.done = true; return end
	local charge = tonumber(ctx.LS.shared("ItemData").TeleportCharge) or 3
	local tw = os.clock()
	while os.clock() - tw < 60 do
		local ping = ctx.getLivePingSec and ctx.getLivePingSec() or 0.1
		local need = charge + ping + 0.35
		local q = PE.quietWindow(240, need + 0.5)
		if #E.samples < 30 and (os.clock() - tw) % 1 < 0.1 then E.samples[#E.samples + 1] = string.format("%.1f q=%.2f need=%.2f combat=%s", os.clock() - tw, math.min(q, 99), need, tostring(inCombat())) end
		local u = lp:GetAttribute("EnemyCombatUntil")
		E.combatLeft = type(u) == "number" and (u - srv()) or nil
		if shared.ETRequireCombat and not inCombat() then E.why = "combat ended before a quiet window"; break end
		if q >= need and (PE.defendingUntil or 0) <= os.clock() then
			E.quietAtCrush, E.needAtCrush, E.combatAtCrush = q, need, inCombat()
			ctx.cancelMove()
			R.AssemblyLinearVelocity = Vector3.zero
			ctx.crystalHoldUntil = os.clock() + 1.2
			E.crushedAt = os.clock() - E.t0
			E.hp0 = ch:FindFirstChildOfClass("Humanoid").Health
			rem.InventoryRequest:FireServer("Use", uid)
			break
		end
		-- back away from the nearest hostile mob
		local near, nd = nil, math.huge
		for _, m in ipairs(ctx.getAllMobs(120) or {}) do
			local cf = ctx.getMobCF(m)
			if cf then
				local d = (cf.Position - R.Position).Magnitude
				if d < nd then near, nd = cf, d end
			end
		end
		if near and (PE.defendingUntil or 0) <= os.clock() then
			local away = Vector3.new(R.Position.X - near.Position.X, 0, R.Position.Z - near.Position.Z)
			if away.Magnitude > 0.1 then
				local goal = R.Position + away.Unit * 14
				local st = os.clock()
				ctx.moveToXZ(goal.X, goal.Z, nil, nil, function() return os.clock() - st > 0.6 end)
			end
		end
		task.wait(0.1)
	end
	if not E.crushedAt then
		if E.why == "?" then E.why = "no quiet window in 60 s" end
		E.done = true
		for _, c in ipairs(cons) do c:Disconnect() end
		return
	end
	local p0 = R.Position
	local seenCharge = false
	local tc = os.clock()
	while os.clock() - tc < 6 do
		task.wait(0.1)
		local c = lp.Character
		local u = c and c:GetAttribute("TeleportChargeUntil")
		if type(u) == "number" and srv() < u then
			if not seenCharge then E.chargeSeenAt = os.clock() - E.t0; E.chargeLen = u - srv() end
			seenCharge = true
		end
		if #E.samples < 60 then E.samples[#E.samples + 1] = string.format("ch %.1f gate=%s attr=%s", os.clock() - tc, tostring(ctx.isTeleportCharging()), type(u) == "number" and string.format("%.2f", u - srv()) or "nil") end
		local cR = c and c:FindFirstChild("HumanoidRootPart")
		if cR and (cR.Position - p0).Magnitude > 60 then E.arrivedAt = os.clock() - E.t0; break end
	end
	E.why = E.arrivedAt and "arrived" or "not teleported (cancelled or refused)"
	E.done = true
	for _, c in ipairs(cons) do c:Disconnect() end
end)
