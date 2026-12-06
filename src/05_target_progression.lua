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
						hrp.CFrame = CFrame.lookAt(hrp.Position, hrp.Position + flat.Unit)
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
