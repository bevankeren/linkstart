-- Measures how a mob's facing follows us during a melee telegraph while we strafe. Result in shared.TR.
local ctx = shared.ClientCtx
local lp = game:GetService("Players").LocalPlayer
local T = { rows = {}, done = false, min = 1, onme = {} }
shared.TR = T
local RS = game:GetService("RunService")
local Rm = game:GetService("ReplicatedStorage").Remotes
local function R() return lp.Character and lp.Character:FindFirstChild("HumanoidRootPart") end
local function ang(cf)
	local r = R(); if not r or not cf then return nil end
	local to = Vector3.new(r.Position.X - cf.Position.X, 0, r.Position.Z - cf.Position.Z)
	local f = Vector3.new(cf.LookVector.X, 0, cf.LookVector.Z)
	if to.Magnitude < 0.1 or f.Magnitude < 0.05 then return 0, to.Magnitude end
	return math.deg(math.acos(math.clamp(f.Unit:Dot(to.Unit), -1, 1))), to.Magnitude
end
local cur, strafeOn = nil, false
local con = Rm.CombatEvent.OnClientEvent:Connect(function(n, a, w, _, _, id)
	if n == "Telegraph" and type(id) == "string" then
		local h = ctx.resolveMobHandle(a) or a
		local cf = ctx.getMobCF(h)
		local _, d = ang(cf)
		if d and d < 13 then
			local row = { id = id, t0 = os.clock(), w = w, s = {}, res = "none", mob = h }
			cur = row
			T.rows[#T.rows + 1] = row
			task.spawn(function()
				for k = 0, 9 do
					local g, dd = ang(ctx.getMobCF(h))
					row.s[#row.s + 1] = g and string.format("%.0f/%.0f", g, dd) or "-"
					task.wait(0.1)
				end
			end)
		end
	elseif n == "Hit" and type(a) == "table" and a.target == lp.Character then
		T.onme[tostring(a.result)] = (T.onme[tostring(a.result)] or 0) + 1
		if cur then cur.res = tostring(a.result) .. string.format("@%.2f", os.clock() - cur.t0) end
	end
end)
task.spawn(function()
	ctx.Toggles.ParryEnabled:SetValue(true)
	ctx.Toggles.FarmEnabled:SetValue(true)
	local t0 = os.clock()
	while next(T.onme) == nil and os.clock() - t0 < 50 do task.wait() end
	ctx.Toggles.FarmEnabled:SetValue(false)
	ctx.cancelMove()
	local moveDir = nil
	RS:BindToRenderStep('qctrack', Enum.RenderPriority.Input.Value + 1, function() local hh = lp.Character and lp.Character:FindFirstChildOfClass('Humanoid') if hh and moveDir then hh:Move(moveDir, false) end end)
	local t1 = os.clock()
	while os.clock() - t1 < 45 do
		local dt = RS.Heartbeat:Wait()
		local h = lp.Character and lp.Character:FindFirstChildOfClass("Humanoid")
		if not h then break end
		T.min = math.min(T.min, h.Health / h.MaxHealth)
		if T.min < 0.55 then break end
		local cf = cur and cur.mob and ctx.getMobCF(cur.mob)
		local r = R()
		if cf and r then
			local off = Vector3.new(r.Position.X - cf.Position.X, 0, r.Position.Z - cf.Position.Z)
			if off.Magnitude > 0.5 and off.Magnitude < 25 then
				local tang = Vector3.new(-off.Z, 0, off.X).Unit
				local radial = -off.Unit * math.clamp(off.Magnitude - 6, -1, 1)
				moveDir = (tang + radial * 0.6).Unit
			end
		end
	end
	con:Disconnect()
	RS:UnbindFromRenderStep('qctrack')
	local rt = os.clock()
	while R() and os.clock() - rt < 40 and Vector3.new(R().Position.X, 0, R().Position.Z + 90).Magnitude > 12 do
		ctx.moveToXZ(0, -90, nil, nil, function() return os.clock() - rt > 40 end)
		task.wait(0.2)
	end
	ctx.Toggles.ParryEnabled:SetValue(false)
	T.done = true
end)
