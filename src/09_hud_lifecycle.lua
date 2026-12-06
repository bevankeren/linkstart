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
	-- 1. DISCORD WEBHOOK HELPER (Supports custom URL, rich embed fields & force)
	-- ========================================================================
	local httpRequest = request or http_request or (syn and syn.request) or (fluxus and fluxus.request)
	function ClientCtx.sendWebhook(title, desc, colorDec, opts)
		local opt = type(opts) == "table" and opts or nil
		local url = (opt and type(opt.url) == "string" and opt.url ~= "") and opt.url or tostring(S.guard.webhookUrl or "")
		if not (opt and opt.force) and not S.guard.webhookEnabled then
			return false
		end
		if url == "" or not url:find("^https://discord") then return false end
		if type(httpRequest) ~= "function" then return false end

		local embed = {
			title       = tostring(title or "Event"),
			description = tostring(desc or ""),
			color       = tonumber(colorDec) or 10742325,
			footer      = { text = ("Player: %s | Place: %s"):format(S.ui.hideName and "Hidden" or LocalPlayer.Name, tostring(game.PlaceId)) },
			timestamp   = os.date("!%Y-%m-%dT%H:%M:%SZ"),
		}
		if opt and type(opt.fields) == "table" and #opt.fields > 0 then
			embed.fields = opt.fields
		end
		local bodyTbl = {
			username = (opt and type(opt.username) == "string") and opt.username or "Fluffy · Link Start",
			embeds   = { embed },
		}
		if opt and type(opt.content) == "string" and opt.content ~= "" then
			bodyTbl.content = opt.content
		end
		if opt and type(opt.allowedMentions) == "table" then
			bodyTbl.allowed_mentions = opt.allowedMentions
		end

		local payload = HttpService:JSONEncode(bodyTbl)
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
