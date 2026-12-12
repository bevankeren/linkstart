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
	-- Session-only destinations. An explicit invalid URL must never fall back to another channel.
	local httpRequest = request or http_request or (syn and syn.request) or (fluxus and fluxus.request)
	local function validWebhook(url)
		return type(url) == "string" and url:match("^https://discord%.com/api/webhooks/%d+/[%w_%.%-]+$") ~= nil
			and not url:match("/%.%.?$")
	end

	function ClientCtx.sendWebhook(title, desc, colorDec, opts)
		local opt = type(opts) == "table" and opts or nil
		local channel = opt and opt.channel == "fish" and S.fish or S.guard
		local url = channel.webhookUrl
		if channel.webhookEnabled ~= true or not validWebhook(url) then return false end
		if opt and opt.url ~= nil and opt.url ~= url then return false end
		if type(httpRequest) ~= "function" then return false end

		local footerTxt = (opt and type(opt.footerText) == "string" and opt.footerText ~= "")
			and opt.footerText
			or ("Player: %s | Place: %s"):format(S.ui.hideName and "Hidden" or LocalPlayer.Name, tostring(game.PlaceId))
		local embed = {
			title       = tostring(title or "Event"),
			description = tostring(desc or ""),
			color       = tonumber(colorDec) or 10742325,
			footer      = { text = footerTxt },
			timestamp   = os.date("!%Y-%m-%dT%H:%M:%SZ"),
		}
		if opt and type(opt.author) == "table" then
			embed.author = opt.author
		elseif opt and type(opt.authorName) == "string" and opt.authorName ~= "" then
			embed.author = { name = opt.authorName }
		end
		if opt and type(opt.thumbnailUrl) == "string" and opt.thumbnailUrl ~= "" then
			embed.thumbnail = { url = opt.thumbnailUrl }
		end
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
		bodyTbl.allowed_mentions = { parse = {} }
		local encoded, payload = pcall(HttpService.JSONEncode, HttpService, bodyTbl)
		if not encoded then return false end
		local th = task.spawn(function()
			if not isAliveEpoch() or not channel.webhookEnabled or channel.webhookUrl ~= url then return end
			local ok, res = pcall(httpRequest, {
				Url     = url,
				Method  = "POST",
				Headers = { ["Content-Type"] = "application/json" },
				Body    = payload,
			})
			-- No automatic retry or cross-channel fallback. Never display URLs or raw error text.
			if opt and opt.test and isAliveEpoch() then
				local status = ok and type(res) == "table" and tonumber(res.StatusCode or res.status_code)
				local delivered = status and status >= 200 and status < 300
				notify("Webhook", delivered and "Test delivered." or "Test delivery failed or unconfirmed.", 3)
			end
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
		local submitted = pcall(gr.FireServer, gr, "Travel", n)
		return submitted, submitted and "pending" or "failed"
	end

	function ClientCtx.rejoinServer()
		notify("Server", "Rejoining current server...", 3)
		pcall(function()
			TeleportService:TeleportToPlaceInstance(game.PlaceId, game.JobId, LocalPlayer)
		end)
	end

	local hopInFlightUntil = 0
	local hopCandidates = {}
	local hopTried = {}
	local hopFailHooked = false

	local function tryNextHopTarget()
		while #hopCandidates > 0 do
			local pick = table.remove(hopCandidates, 1)
			if pick and pick ~= game.JobId and not hopTried[pick] then
				hopTried[pick] = true
				local okT = pcall(TeleportService.TeleportToPlaceInstance, TeleportService, game.PlaceId, pick, LocalPlayer)
				if okT then return true end
			end
		end
		pcall(TeleportService.Teleport, TeleportService, game.PlaceId, LocalPlayer)
		return false
	end

	function ClientCtx.hopServer(mode)
		local now = os.clock()
		if now < hopInFlightUntil then return end
		hopInFlightUntil = now + 8
		if not hopFailHooked then
			hopFailHooked = true
			ClientCtx.regConn(TeleportService.TeleportInitFailed:Connect(function(pl, teleportResult, errMsg)
				if not isAliveEpoch() or pl ~= LocalPlayer then return end
				if teleportResult == Enum.TeleportResult.Unauthorized or (type(errMsg) == "string" and errMsg:lower():find("restricted", 1, true)) then
					hopCandidates = {}
					hopInFlightUntil = os.clock() + 2
					notify("Server Hop", "Sub-place restricted by Roblox: direct hop only works on Floor 1 (start place).", 5)
					return
				end
				hopInFlightUntil = os.clock() + 4
				task.delay(1.0, function()
					if isAliveEpoch() then tryNextHopTarget() end
				end)
			end))
		end

		local lowestPingMode = (mode == "lowest_ping")
		notify("Server Hop", lowestPingMode and "Searching same-floor lowest-player & lowest-ping server..." or "Searching for a clean low-pop public server...", 3.5)
		local th = task.spawn(function()
			if not isAliveEpoch() then return end
			hopCandidates = {}
			local ok, raw = pcall(function()
				return game:HttpGet(("https://games.roblox.com/v1/games/%d/servers/Public?sortOrder=Asc&limit=100"):format(game.PlaceId))
			end)
			if not isAliveEpoch() then return end
			if ok and type(raw) == "string" then
				local okJ, data = pcall(HttpService.JSONDecode, HttpService, raw)
				if okJ and type(data) == "table" and type(data.data) == "table" then
					local list = {}
					for _, srv in ipairs(data.data) do
						if type(srv) == "table" and srv.id and srv.id ~= game.JobId and not hopTried[srv.id] then
							local playing = tonumber(srv.playing) or 0
							local maxP = tonumber(srv.maxPlayers) or 999
							if playing > 0 and playing < (maxP - 1) then
								list[#list + 1] = {
									id = srv.id,
									playing = playing,
									ping = tonumber(srv.ping) or 999999,
								}
							end
						end
					end
					if lowestPingMode then
						table.sort(list, function(a, b)
							if a.playing ~= b.playing then return a.playing < b.playing end
							return a.ping < b.ping
						end)
					else
						table.sort(list, function(a, b) return a.playing < b.playing end)
						-- Pick from the lower-population half randomly so 5 accounts don't all pile into the exact same server
						local poolMax = math.min(#list, math.max(6, math.floor(#list * 0.4)))
						for i = poolMax, 2, -1 do
							local j = math.random(1, i)
							list[i], list[j] = list[j], list[i]
						end
					end
					for i = 1, #list do
						hopCandidates[#hopCandidates + 1] = list[i].id
					end
				end
			end
			tryNextHopTarget()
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

		local scheme = type(ClientCtx.getSchemeColor) == "function" and ClientCtx.getSchemeColor
			or function(_, fb) return fb end

		local box = Instance.new("Frame")
		box.Size = UDim2.fromOffset(164, 164)
		box.Position = UDim2.new(1, -184, 0, 20)
		box.BackgroundColor3 = scheme("BackgroundColor", Color3.fromRGB(11, 11, 13))
		box.BackgroundTransparency = 0.14
		box.BorderSizePixel = 0
		box.Parent = sg
		Instance.new("UICorner", box).CornerRadius = UDim.new(0, 10)
		local st = Instance.new("UIStroke", box)
		st.Color = scheme("OutlineColor", Color3.fromRGB(40, 41, 47))

		local selfDot = Instance.new("Frame")
		selfDot.Size = UDim2.fromOffset(6, 6)
		selfDot.AnchorPoint = Vector2.new(0.5, 0.5)
		selfDot.Position = UDim2.fromScale(0.5, 0.5)
		selfDot.BackgroundColor3 = scheme("AccentColor", Color3.fromRGB(224, 227, 235))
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
		if (S.esp.ores and type(ClientCtx.ORE_SPECS) == "table") or (S.esp.trees and type(ClientCtx.WOOD_SPECS) == "table") then
			local ores = ClientCtx.ORE_SPECS
			local woods = ClientCtx.WOOD_SPECS
			local CollectionService = game:GetService("CollectionService")
			for _, node in ipairs(CollectionService:GetTagged("GatherNode")) do
				if node:IsA("Model") and node.Parent and node:GetAttribute("Depleted") ~= true then
					local nid = node:GetAttribute("Node")
					local oSpec = S.esp.ores and ores and ores[nid]
					local wSpec = S.esp.trees and woods and woods[nid]
					if oSpec and S.esp.oreTargets[oSpec.key] == true then
						plot(node:GetPivot().Position, oSpec.color, 5)
					elseif wSpec and S.esp.treeTargets[wSpec.key] == true then
						plot(node:GetPivot().Position, wSpec.color, 5)
					end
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
		end
		if ClientCtx.Library and type(ClientCtx.Library.Unload) == "function" then
			pcall(function() ClientCtx.Library:Unload() end)
		elseif ClientCtx.Library and ClientCtx.Library.ScreenGui then
			pcall(function() ClientCtx.Library.ScreenGui:Destroy() end)
			if ClientCtx.Library.OverlayScreenGui then
				pcall(function() ClientCtx.Library.OverlayScreenGui:Destroy() end)
			end
		end
	end
end
