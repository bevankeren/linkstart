-- ============================================================================
-- FLUFFY (LINK START) — 09 SESSION, WEBHOOK, RADAR HUD, TRAVEL & CLEANUP
-- ============================================================================
do
	local Players           = game:GetService("Players")
	local HttpService       = game:GetService("HttpService")
	local TeleportService   = game:GetService("TeleportService")
	local Workspace         = game:GetService("Workspace")
	local CoreGui           = game:GetService("CoreGui")
	local UserInputService  = game:GetService("UserInputService")
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local TextChatService   = game:GetService("TextChatService")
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
	local hopInGameCandidates = {}
	local hopTried = {}
	local hopFailHooked = false
	local hopInGameFailHooked = false

	-- Country & continent normalization matching official ServersClient.luau (PlaceVersion 4304)
	local ISO_TO_COUNTRY = {
		SG = "Singapore", ID = "Indonesia", MY = "Malaysia", TH = "Thailand", VN = "Vietnam", PH = "Philippines",
		JP = "Japan", KR = "South Korea", CN = "China", HK = "Hong Kong", TW = "Taiwan", IN = "India",
		AU = "Australia", NZ = "New Zealand",
		US = "USA", CA = "Canada", MX = "Mexico", BR = "Brazil", AR = "Argentina", CL = "Chile",
		GB = "UK", UK = "UK", DE = "Germany", FR = "France", NL = "Netherlands", IE = "Ireland",
		ES = "Spain", PT = "Portugal", IT = "Italy", PL = "Poland", SE = "Sweden", NO = "Norway",
		FI = "Finland", DK = "Denmark", CH = "Switzerland", AT = "Austria", BE = "Belgium", CZ = "Czech Republic",
		RU = "Russia", TR = "Turkey", AE = "UAE", SA = "Saudi Arabia", ZA = "South Africa",
	}
	local COUNTRY_ALIASES = {
		["United States"] = "USA", ["United States of America"] = "USA",
		["United Kingdom"] = "UK", ["Great Britain"] = "UK",
		["The Netherlands"] = "Netherlands", ["Republic of Korea"] = "South Korea",
		Korea = "South Korea", ["Russian Federation"] = "Russia",
		Czechia = "Czech Republic", ["Viet Nam"] = "Vietnam", ["United Arab Emirates"] = "UAE",
	}
	local SEA_COUNTRIES = {
		Singapore = true, Malaysia = true, Indonesia = true, Thailand = true, Vietnam = true, Philippines = true, Cambodia = true,
	}
	local ASIA_COUNTRIES = {
		Singapore = true, Malaysia = true, Indonesia = true, Thailand = true, Vietnam = true, Philippines = true, Cambodia = true,
		Japan = true, ["South Korea"] = true, China = true, ["Hong Kong"] = true, Taiwan = true, India = true,
		Pakistan = true, Bangladesh = true, ["Sri Lanka"] = true, Kazakhstan = true, Mongolia = true,
	}
	local OCEANIA_COUNTRIES = { Australia = true, ["New Zealand"] = true, Fiji = true, Guam = true }
	local EUROPE_COUNTRIES = {
		UK = true, Germany = true, France = true, Netherlands = true, Ireland = true, Spain = true, Portugal = true,
		Italy = true, Poland = true, Sweden = true, Norway = true, Finland = true, Denmark = true, Switzerland = true,
		Austria = true, Belgium = true, ["Czech Republic"] = true, Romania = true, Hungary = true, Greece = true,
		Ukraine = true, Russia = true, Bulgaria = true, Croatia = true, Serbia = true, Slovakia = true, Slovenia = true,
		Estonia = true, Latvia = true, Lithuania = true, Luxembourg = true, Iceland = true,
	}
	local NA_COUNTRIES = {
		USA = true, Canada = true, Mexico = true, ["Costa Rica"] = true, Panama = true, Guatemala = true, ["Puerto Rico"] = true,
	}

	local function parseServerCountry(regionText)
		if type(regionText) ~= "string" then return nil end
		local tail = regionText:match(",%s*([^,]+)$") or regionText
		tail = tail:gsub("^%s+", ""):gsub("%s+$", "")
		if tail == "" or tail == "—" or tail == "-" then return nil end
		if tail:match("^%u%u$") then
			return ISO_TO_COUNTRY[tail] or tail
		end
		return COUNTRY_ALIASES[tail] or tail
	end

	local function getRegionTier(country, regionText, prefRegion)
		local pref = tostring(prefRegion or "Singapore")
		local rLow = type(regionText) == "string" and regionText:lower() or ""
		local isSG = (country == "Singapore") or (rLow:find("singapore", 1, true) ~= nil)
		if pref == "Any Region" then
			return 0
		elseif pref == "Singapore" then
			if isSG then return 0 end
			if country and SEA_COUNTRIES[country] then return 1 end
			if country and ASIA_COUNTRIES[country] then return 2 end
			if country and OCEANIA_COUNTRIES[country] then return 3 end
			return 4
		elseif pref == "Asia (SG Priority)" then
			if isSG then return 0 end
			if country and SEA_COUNTRIES[country] then return 1 end
			if country and ASIA_COUNTRIES[country] then return 2 end
			if country and OCEANIA_COUNTRIES[country] then return 3 end
			return 4
		elseif pref == "Southeast Asia" then
			if isSG then return 0 end
			if country and SEA_COUNTRIES[country] then return 0 end
			if country and ASIA_COUNTRIES[country] then return 1 end
			if country and OCEANIA_COUNTRIES[country] then return 2 end
			return 3
		elseif pref == "Japan" then
			if country == "Japan" or rLow:find("tokyo", 1, true) or rLow:find("japan", 1, true) then return 0 end
			if country and ASIA_COUNTRIES[country] then return 1 end
			return 2
		elseif pref == "Oceania" then
			if country and OCEANIA_COUNTRIES[country] then return 0 end
			if isSG or (country and SEA_COUNTRIES[country]) then return 1 end
			return 2
		elseif pref == "Europe" then
			if country and EUROPE_COUNTRIES[country] then return 0 end
			return 1
		elseif pref == "North America" then
			if country and NA_COUNTRIES[country] then return 0 end
			return 1
		end
		return 0
	end

	-- Pure helper (unit-testable): filter and rank in-game ServerListRequest rows by preferred region + lowest population
	local function rankInGameServers(servers, prefRegion, triedMap)
		local ranked = {}
		if type(servers) ~= "table" then return ranked end
		for _, srv in ipairs(servers) do
			if type(srv) == "table" and srv.id ~= nil and srv.here ~= true then
				local idStr = tostring(srv.id)
				local players = tonumber(srv.players) or 0
				local maxP = tonumber(srv.max) or 0
				local isFull = (maxP > 0 and players >= maxP)
				if not isFull and not (triedMap and triedMap[idStr]) then
					local regionStr = type(srv.region) == "string" and srv.region or ""
					local country = parseServerCountry(regionStr)
					local tier = getRegionTier(country, regionStr, prefRegion)
					ranked[#ranked + 1] = {
						id = srv.id,
						idStr = idStr,
						name = type(srv.name) == "string" and srv.name or ("Server " .. idStr),
						region = regionStr ~= "" and regionStr or "Unknown",
						country = country or "Unknown",
						players = players,
						max = maxP,
						started = tonumber(srv.started) or 0,
						tier = tier,
					}
				end
			end
		end
		table.sort(ranked, function(a, b)
			if a.tier ~= b.tier then return a.tier < b.tier end
			if a.players ~= b.players then return a.players < b.players end
			return a.started > b.started
		end)
		return ranked
	end
	ClientCtx.rankInGameServers = rankInGameServers
	ClientCtx.parseServerCountry = parseServerCountry

	local function tryNextInGameHopTarget()
		local rem = LS.getRemotes()
		local slReq = rem and rem.ServerListRequest
		if not slReq then return false end
		while #hopInGameCandidates > 0 do
			local pick = table.remove(hopInGameCandidates, 1)
			if pick and not hopTried[pick.idStr] then
				hopTried[pick.idStr] = true
				notify("Server Hop", ("Joining %s (%s · %d/%d)..."):format(pick.name, pick.region, pick.players, pick.max), 4)
				local ok, res, msg = pcall(slReq.InvokeServer, slReq, "Join", pick.id)
				if ok and res == true then
					hopInFlightUntil = os.clock() + 18
					return true
				elseif ok and type(msg) == "string" and msg ~= "" then
					notify("Server Hop", ("Join %s refused (%s), trying next..."):format(pick.name, msg), 2.5)
				end
			end
		end
		return false
	end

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
					notify("Server Hop", "Sub-place restricted by Roblox: use Hop Preferred Region (in-game ServerList) for Floor 2/3.", 5)
					return
				end
				hopInFlightUntil = os.clock() + 4
				task.delay(1.0, function()
					if isAliveEpoch() then
						if #hopInGameCandidates > 0 then
							tryNextInGameHopTarget()
						else
							tryNextHopTarget()
						end
					end
				end)
			end))
		end

		if not hopInGameFailHooked then
			local rem = LS.getRemotes()
			local slEv = rem and rem.ServerListEvent
			if slEv and slEv:IsA("RemoteEvent") then
				hopInGameFailHooked = true
				ClientCtx.regConn(slEv.OnClientEvent:Connect(function(evName, reasonMsg, deadId, fullId)
					if not isAliveEpoch() or evName ~= "JoinFailed" then return end
					if deadId ~= nil then hopTried[tostring(deadId)] = true end
					if fullId ~= nil then hopTried[tostring(fullId)] = true end
					if #hopInGameCandidates > 0 then
						hopInFlightUntil = os.clock() + 4
						task.delay(0.8, function()
							if isAliveEpoch() then tryNextInGameHopTarget() end
						end)
					else
						hopInFlightUntil = os.clock() + 1.5
						if type(reasonMsg) == "string" and reasonMsg ~= "" then
							notify("Server Hop", "In-game join failed: " .. reasonMsg, 3.5)
						end
					end
				end))
			end
		end

		-- Nearest Region (Roblox GeoIP Matchmaker fallback)
		if mode == "nearest_region" then
			notify("Server Hop", "Matchmaking via Roblox GeoIP (nearest datacenter)...", 4)
			local thReg = task.spawn(function()
				if not isAliveEpoch() then return end
				local okT, errT = pcall(TeleportService.Teleport, TeleportService, game.PlaceId, LocalPlayer)
				if not okT then
					hopInFlightUntil = os.clock() + 2
					notify("Server Hop", "GeoIP teleport failed: " .. tostring(errT), 4)
				end
			end)
			regTask(thReg)
			return
		end

		local isFloorServerListMode = (mode == "floor_server_list")
		local useInGameFirst = (mode ~= "public_api")
		local prefRegion = (isFloorServerListMode or mode == "ingame_region" or mode == "lowest_ping" or mode == nil)
			and tostring((S.travel and S.travel.hopRegion) or "Singapore")
			or "Any Region"
		local curFloor = (type(ClientCtx.getCurrentFloor) == "function" and ClientCtx.getCurrentFloor()) or 1
		local fdMod = LS.shared("FloorData")
		if type(fdMod) == "table" and type(fdMod.here) == "function" then
			local okF, fHere = pcall(fdMod.here)
			if okF and type(fHere) == "number" and fHere >= 1 then
				curFloor = fHere
			end
		end

		local function isTeleportBlockedByCombat()
			local srvNow = Workspace:GetServerTimeNow()
			for _, attr in ipairs({ "PlayerCombatUntil", "EnemyCombatUntil" }) do
				local v = LocalPlayer:GetAttribute(attr)
				if type(v) == "number" and srvNow < v then
					return true, math.ceil(v - srvNow)
				end
			end
			if LocalPlayer:GetAttribute("AntiCrystalSince") ~= nil or LocalPlayer:GetAttribute("BossFight") ~= nil or LocalPlayer:GetAttribute("BossRoom") ~= nil then
				return true, 3
			end
			return false, 0
		end

		notify("Server Hop", isFloorServerListMode
			and ("Floor %d Server List Hop (%s · lowest pop)..."):format(curFloor, prefRegion)
			or (useInGameFirst
				and ("Querying in-game Server List for %s (lowest pop)..."):format(prefRegion)
				or "Scanning public Roblox server list..."), 3.5)

		local th = task.spawn(function()
			if not isAliveEpoch() then return end
			hopCandidates = {}
			hopInGameCandidates = {}

			-- Wait briefly if server combat-tag blocks ServerListRequest("Join", id) (ServersClient.inCombat)
			if useInGameFirst then
				local blocked, remSec = isTeleportBlockedByCombat()
				if blocked then
					if ClientCtx.FishState and S.fish and S.fish.enabled then
						ClientCtx.FishState.status = ("Waiting Combat (%ds) -> Floor %d Hop"):format(remSec, curFloor)
					end
					local waitDeadline = os.clock() + 14
					while isAliveEpoch() and os.clock() < waitDeadline do
						local stillBlocked = isTeleportBlockedByCombat()
						if not stillBlocked then break end
						hopInFlightUntil = os.clock() + 6
						task.wait(0.35)
					end
				end
			end

			-- 1) PRIMARY: Official in-game ServerListRequest (real Region/Country + authoritative Floor matching across Floor 1, 2, 3, 4 & 35!)
			if useInGameFirst then
				local rem = LS.getRemotes()
				local slReq = rem and rem.ServerListRequest
				if slReq then
					-- Patch 3.3 ServersClient calls InvokeServer("List", friendIds); fall back to legacy no-arg call if needed.
					local okL, resL = pcall(slReq.InvokeServer, slReq, "List", {})
					if (not okL) or type(resL) ~= "table" or type(resL.servers) ~= "table" then
						okL, resL = pcall(slReq.InvokeServer, slReq)
					end
					if not isAliveEpoch() then return end
					if okL and type(resL) == "table" and type(resL.servers) == "table" and #resL.servers > 0 then
						local listFloor = tonumber(resL.floor) or curFloor
						local floorMatched = {}
						for _, srv in ipairs(resL.servers) do
							if type(srv) == "table" then
								local sFloor = tonumber(srv.floor) or listFloor
								if sFloor == curFloor then
									floorMatched[#floorMatched + 1] = srv
								end
							end
						end
						local sourcePool = (#floorMatched > 0) and floorMatched or resL.servers
						local ranked = rankInGameServers(sourcePool, prefRegion, hopTried)
						-- If every server was tried previously, clear tried cache once and re-rank
						if #ranked == 0 and next(hopTried) ~= nil then
							hopTried = {}
							ranked = rankInGameServers(sourcePool, prefRegion, hopTried)
						end
						if #ranked > 0 then
							-- In generic Server Hop with Any Region, shuffle top low-pop tier slightly so multiple alts spread out
							if mode == nil and prefRegion == "Any Region" and #ranked > 2 then
								local poolMax = math.min(#ranked, math.max(4, math.floor(#ranked * 0.35)))
								for i = poolMax, 2, -1 do
									local j = math.random(1, i)
									ranked[i], ranked[j] = ranked[j], ranked[i]
								end
							end
							hopInGameCandidates = ranked
							local top = ranked[1]
							if top.tier > 0 and prefRegion ~= "Any Region" then
								notify("Server Hop", ("No open %s Floor %d server — joining %s (%d/%d)"):format(prefRegion, curFloor, top.region, top.players, top.max), 4)
							end
							if tryNextInGameHopTarget() then
								return
							end
						elseif isFloorServerListMode and curFloor > 1 then
							hopInFlightUntil = os.clock() + 4
							notify("Server Hop", ("No alternate open Floor %d server in Server List right now — retrying shortly."):format(curFloor), 4)
							return
						end
					elseif isFloorServerListMode and curFloor > 1 then
						hopInFlightUntil = os.clock() + 4
						notify("Server Hop", ("Floor %d Server List unavailable right now — retrying shortly."):format(curFloor), 3.5)
						return
					end
				end
			end

			-- 2) FALLBACK: Roblox Public Servers HTTP API (only if in-game ServerListRequest unavailable or returned no open servers)
			local lowestPingMode = (mode == "lowest_ping")
			local list = {}
			local seen = {}
			local cursor = ""
			local maxPages = lowestPingMode and 3 or 1
			for page = 1, maxPages do
				if not isAliveEpoch() then return end
				local url = ("https://games.roblox.com/v1/games/%d/servers/Public?sortOrder=Asc&limit=100%s"):format(
					game.PlaceId,
					(cursor ~= "") and ("&cursor=" .. HttpService:UrlEncode(cursor)) or ""
				)
				local ok, raw = pcall(function() return game:HttpGet(url) end)
				if not isAliveEpoch() then return end
				if not (ok and type(raw) == "string") then break end
				local okJ, data = pcall(HttpService.JSONDecode, HttpService, raw)
				if not (okJ and type(data) == "table" and type(data.data) == "table") then break end
				for _, srv in ipairs(data.data) do
					if type(srv) == "table" and srv.id and srv.id ~= game.JobId and not hopTried[srv.id] and not seen[srv.id] then
						seen[srv.id] = true
						local playing = tonumber(srv.playing) or 0
						local maxP = tonumber(srv.maxPlayers) or 999
						if playing > 0 and playing < (maxP - 1) then
							list[#list + 1] = {
								id = srv.id,
								playing = playing,
								ping = tonumber(srv.ping) or 999999,
								fps = tonumber(srv.fps) or 0,
							}
						end
					end
				end
				cursor = (type(data.nextPageCursor) == "string") and data.nextPageCursor or ""
				if cursor == "" then break end
			end
			if lowestPingMode then
				table.sort(list, function(a, b)
					if a.playing ~= b.playing then return a.playing < b.playing end
					return a.ping < b.ping
				end)
			else
				table.sort(list, function(a, b) return a.playing < b.playing end)
				local poolMax = math.min(#list, math.max(6, math.floor(#list * 0.4)))
				for i = poolMax, 2, -1 do
					local j = math.random(1, i)
					list[i], list[j] = list[j], list[i]
				end
			end
			for i = 1, #list do
				hopCandidates[#hopCandidates + 1] = list[i].id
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
	-- 3B. UNIVERSAL CHAT LOGGER (TextChatService + Legacy Chatted + Floating HUD)
	-- ========================================================================
	-- Reads incoming messages via non-invasive signals (NEVER overwrites TextChatService.OnIncomingMessage).
	do
		local regConn = ClientCtx.regConn
		local CL = {
			entries = {},
			seq = 0,
			seenIds = {},
			seenRecent = {},
			filterText = "",
			channelFilter = "All", -- "All" | "Players" | "System"
			minimized = false,
			nativeOrigEnabled = nil,
		}
		ClientCtx.ChatLogger = CL

		local function escapeRich(str)
			local s = tostring(str or "")
			s = s:gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;")
			return s
		end

		local function stripRich(str)
			local s = tostring(str or "")
			s = s:gsub("</?[fbisu][^>]*>", ""):gsub("</?stroke[^>]*>", ""):gsub("<br%s*/?>", " ")
			return (s:gsub("^%s+", ""):gsub("%s+$", ""))
		end

		local function normalizeChannelName(rawName, isSystem)
			local n = tostring(rawName or "")
			if n == "RBXGeneral" or n == "All" or n == "" then
				return isSystem and "System" or "General"
			elseif n == "RBXSystem" then
				return "System"
			elseif n:sub(1, 10) == "RBXWhisper" then
				return "Whisper"
			elseif n:sub(1, 7) == "RBXTeam" then
				return "Team"
			end
			return n
		end

		local function isStaffUser(pl)
			if not pl then return false end
			local okA, admins = pcall(function() return LS and LS.shared and LS.shared("Admins") end)
			if okA and type(admins) == "table" then
				if admins[pl.UserId] or admins[pl.Name] then return true end
			end
			local okG, gm = pcall(function() return pl:GetAttribute("GameMaster") or pl:GetAttribute("CmdrModerator") end)
			if okG and gm == true then return true end
			return false
		end

		local function resolveSenderDist(pl)
			if not (pl and pl ~= LocalPlayer) then return nil end
			local myH = getHRP()
			local ch = pl.Character
			local pH = ch and ch:FindFirstChild("HumanoidRootPart")
			if myH and pH then
				return math.floor((pH.Position - myH.Position).Magnitude + 0.5)
			end
			return nil
		end

		local function formatEntryPlain(e)
			local parts = {}
			if S.chat.showTimestamps ~= false then
				parts[#parts + 1] = "[" .. tostring(e.ts or "00:00:00") .. "]"
			end
			parts[#parts + 1] = "[" .. tostring(e.channel or "General") .. "]"
			local who = tostring(e.sender or "Unknown")
			if e.displayName and e.displayName ~= "" and e.displayName ~= who then
				who = e.displayName .. " (@" .. who .. ")"
			end
			if e.isStaff then who = "[STAFF] " .. who end
			if S.chat.showDistance ~= false and type(e.dist) == "number" then
				who = who .. " (" .. tostring(e.dist) .. "m)"
			end
			return table.concat(parts, " ") .. " " .. who .. ": " .. tostring(e.text or "")
		end

		local function formatEntryRich(e)
			local segs = {}
			if S.chat.showTimestamps ~= false then
				segs[#segs + 1] = '<font color="#7A8194">[' .. escapeRich(e.ts) .. ']</font>'
			end
			local chCol = "#8EA4C8"
			if e.channel == "System" then chCol = "#F59E0B"
			elseif e.channel == "Whisper" then chCol = "#E879F9"
			elseif e.channel == "Team" then chCol = "#34D399"
			elseif e.channel == "Legacy" then chCol = "#94A3B8"
			end
			segs[#segs + 1] = '<font color="' .. chCol .. '">[' .. escapeRich(e.channel) .. ']</font>'

			local nameCol = "#60A5FA"
			if e.isSystem then nameCol = "#FBBF24"
			elseif e.isStaff then nameCol = "#F87171"
			elseif e.isLocal then nameCol = "#4ADE80"
			end
			local who = escapeRich(e.sender)
			if e.displayName and e.displayName ~= "" and e.displayName ~= e.sender then
				who = escapeRich(e.displayName) .. ' <font color="#8B93A7">(@' .. escapeRich(e.sender) .. ')</font>'
			end
			if e.isStaff then
				who = '<font color="#EF4444"><b>[STAFF]</b></font> ' .. who
			end
			local distTag = ""
			if S.chat.showDistance ~= false and type(e.dist) == "number" then
				distTag = ' <font color="#6B7280">(' .. tostring(e.dist) .. 'm)</font>'
			end
			segs[#segs + 1] = '<font color="' .. nameCol .. '"><b>' .. who .. '</b></font>' .. distTag .. ':'
			local msgCol = e.isSystem and "#FDE68A" or "#E5E7EB"
			segs[#segs + 1] = '<font color="' .. msgCol .. '">' .. escapeRich(e.text) .. '</font>'
			return table.concat(segs, " ")
		end

		local chatGui, chatFrame, chatScroll, chatTitleLbl, chatFilterBtn, chatSearchBox, chatBody = nil, nil, nil, nil, nil, nil, nil
		local rowPool = {}

		local function entryMatchesFilter(e)
			if e.isSystem and not S.chat.showSystem and CL.channelFilter ~= "System" then
				return false
			end
			if CL.channelFilter == "Players" and e.isSystem then
				return false
			elseif CL.channelFilter == "System" and not e.isSystem then
				return false
			end
			local q = (CL.filterText or ""):lower()
			if q ~= "" then
				local hay = (tostring(e.sender) .. " " .. tostring(e.displayName or "") .. " " .. tostring(e.channel) .. " " .. tostring(e.text)):lower()
				if not hay:find(q, 1, true) then
					return false
				end
			end
			return true
		end

		local function refreshChatHud(forceScrollBottom)
			if not (chatGui and chatGui.Parent and chatScroll) then return end
			local atBottom = forceScrollBottom == true
			if not atBottom then
				local maxY = math.max(0, chatScroll.AbsoluteCanvasSize.Y - chatScroll.AbsoluteWindowSize.Y)
				atBottom = (maxY <= 8) or ((maxY - chatScroll.CanvasPosition.Y) <= 44)
			end
			local shown = 0
			for _, e in ipairs(CL.entries) do
				if entryMatchesFilter(e) then
					shown = shown + 1
					local btn = rowPool[shown]
					if not btn then
						btn = Instance.new("TextButton")
						btn.Name = "Row" .. tostring(shown)
						btn.BackgroundTransparency = 1
						btn.BorderSizePixel = 0
						btn.Size = UDim2.new(1, -6, 0, 0)
						btn.AutomaticSize = Enum.AutomaticSize.Y
						btn.Font = Enum.Font.Gotham
						btn.TextSize = 12
						btn.RichText = true
						btn.TextWrapped = true
						btn.TextXAlignment = Enum.TextXAlignment.Left
						btn.TextYAlignment = Enum.TextYAlignment.Top
						btn.TextColor3 = Color3.fromRGB(229, 231, 235)
						btn.AutoButtonColor = false
						btn.Parent = chatScroll
						btn.MouseButton1Click:Connect(function()
							local raw = btn:GetAttribute("PlainLine")
							if type(raw) == "string" and raw ~= "" and type(setclipboard) == "function" then
								pcall(setclipboard, raw)
								notify("Chat Logger", "Copied message to clipboard.", 2)
							end
						end)
						rowPool[shown] = btn
					end
					btn.LayoutOrder = shown
					btn.Text = formatEntryRich(e)
					btn:SetAttribute("PlainLine", formatEntryPlain(e))
					btn.Visible = true
				end
			end
			for i = shown + 1, #rowPool do
				rowPool[i].Visible = false
			end
			if chatTitleLbl then
				chatTitleLbl.Text = ("Chat Logger (%d)"):format(#CL.entries)
			end
			if atBottom then
				task.defer(function()
					if chatScroll and chatScroll.Parent then
						local maxY = math.max(0, chatScroll.AbsoluteCanvasSize.Y - chatScroll.AbsoluteWindowSize.Y)
						chatScroll.CanvasPosition = Vector2.new(0, maxY + 64)
					end
				end)
			end
		end

		local function ensureChatGui()
			if chatGui and chatGui.Parent then return chatGui end
			local parent = nil
			if type(gethui) == "function" then
				local okH, hui = pcall(gethui)
				if okH and hui then parent = hui end
			end
			if not parent then
				parent = pcall(function() return CoreGui.Name end) and CoreGui or LocalPlayer:FindFirstChild("PlayerGui")
			end
			if not parent then return nil end

			local scheme = type(ClientCtx.getSchemeColor) == "function" and ClientCtx.getSchemeColor
				or function(_, fb) return fb end

			local sg = Instance.new("ScreenGui")
			sg.Name = "ClientChatLoggerGui"
			sg.ResetOnSpawn = false
			sg.IgnoreGuiInset = true
			sg.DisplayOrder = 103
			pcall(function() sg:SetAttribute("FluffyOwner", "LinkStart") end)
			sg.Parent = parent

			local frame = Instance.new("Frame")
			frame.Name = "ChatLoggerFrame"
			frame.Size = UDim2.fromOffset(410, 270)
			frame.Position = UDim2.new(0, 18, 1, -296)
			frame.BackgroundColor3 = scheme("BackgroundColor", Color3.fromRGB(11, 12, 16))
			frame.BackgroundTransparency = 0.12
			frame.BorderSizePixel = 0
			frame.Parent = sg
			Instance.new("UICorner", frame).CornerRadius = UDim.new(0, 10)
			local fStroke = Instance.new("UIStroke", frame)
			fStroke.Color = scheme("OutlineColor", Color3.fromRGB(44, 47, 58))
			fStroke.Thickness = 1

			local header = Instance.new("Frame")
			header.Name = "Header"
			header.Size = UDim2.new(1, 0, 0, 30)
			header.BackgroundColor3 = scheme("MainColor", Color3.fromRGB(18, 20, 27))
			header.BackgroundTransparency = 0.08
			header.BorderSizePixel = 0
			header.Parent = frame
			Instance.new("UICorner", header).CornerRadius = UDim.new(0, 10)

			local titleLbl = Instance.new("TextLabel")
			titleLbl.Size = UDim2.new(1, -172, 1, 0)
			titleLbl.Position = UDim2.fromOffset(10, 0)
			titleLbl.BackgroundTransparency = 1
			titleLbl.Font = Enum.Font.GothamBold
			titleLbl.TextSize = 12
			titleLbl.TextXAlignment = Enum.TextXAlignment.Left
			titleLbl.TextColor3 = Color3.fromRGB(232, 236, 245)
			titleLbl.Text = "Chat Logger (0)"
			titleLbl.Parent = header

			local function mkHdrBtn(txt, rightOff, w, cb)
				local b = Instance.new("TextButton")
				b.Size = UDim2.fromOffset(w, 20)
				b.Position = UDim2.new(1, -rightOff, 0, 5)
				b.BackgroundColor3 = Color3.fromRGB(30, 33, 44)
				b.BorderSizePixel = 0
				b.Font = Enum.Font.GothamMedium
				b.TextSize = 11
				b.TextColor3 = Color3.fromRGB(210, 216, 228)
				b.Text = txt
				b.Parent = header
				Instance.new("UICorner", b).CornerRadius = UDim.new(0, 5)
				b.MouseButton1Click:Connect(cb)
				return b
			end

			mkHdrBtn("Copy", 162, 42, function() CL.copyAll() end)
			mkHdrBtn("Clear", 114, 42, function() CL.clear() end)
			mkHdrBtn("_", 66, 26, function()
				CL.minimized = not CL.minimized
				if chatBody then chatBody.Visible = not CL.minimized end
				frame.Size = CL.minimized and UDim2.fromOffset(410, 30) or UDim2.fromOffset(410, 270)
			end)
			mkHdrBtn("X", 34, 26, function()
				CL.setVisible(false)
				if ClientCtx.Toggles and ClientCtx.Toggles.ChatLogEnabled then
					pcall(ClientCtx.Toggles.ChatLogEnabled.SetValue, ClientCtx.Toggles.ChatLogEnabled, false)
				end
			end)

			-- Smooth dragging on header
			local dragging, dragStart, startPos = false, nil, nil
			header.InputBegan:Connect(function(inp)
				if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then
					dragging = true
					dragStart = inp.Position
					startPos = frame.Position
				end
			end)
			regConn(UserInputService.InputChanged:Connect(function(inp)
				if dragging and (inp.UserInputType == Enum.UserInputType.MouseMovement or inp.UserInputType == Enum.UserInputType.Touch) then
					local d = inp.Position - dragStart
					frame.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X, startPos.Y.Scale, startPos.Y.Offset + d.Y)
				end
			end))
			regConn(UserInputService.InputEnded:Connect(function(inp)
				if dragging and (inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch) then
					dragging = false
				end
			end))

			local body = Instance.new("Frame")
			body.Name = "Body"
			body.Size = UDim2.new(1, 0, 1, -30)
			body.Position = UDim2.fromOffset(0, 30)
			body.BackgroundTransparency = 1
			body.Parent = frame

			local bar = Instance.new("Frame")
			bar.Size = UDim2.new(1, -12, 0, 24)
			bar.Position = UDim2.fromOffset(6, 4)
			bar.BackgroundTransparency = 1
			bar.Parent = body

			local search = Instance.new("TextBox")
			search.Size = UDim2.new(1, -76, 1, 0)
			search.BackgroundColor3 = Color3.fromRGB(20, 22, 30)
			search.BorderSizePixel = 0
			search.Font = Enum.Font.Gotham
			search.TextSize = 11
			search.TextXAlignment = Enum.TextXAlignment.Left
			search.TextColor3 = Color3.fromRGB(224, 228, 238)
			search.PlaceholderColor3 = Color3.fromRGB(110, 117, 134)
			search.PlaceholderText = "Filter player or keyword..."
			search.ClearTextOnFocus = false
			search.Text = ""
			search.Parent = bar
			Instance.new("UICorner", search).CornerRadius = UDim.new(0, 6)
			local pad = Instance.new("UIPadding", search)
			pad.PaddingLeft = UDim.new(0, 8)
			pad.PaddingRight = UDim.new(0, 6)
			search:GetPropertyChangedSignal("Text"):Connect(function()
				CL.filterText = search.Text or ""
				refreshChatHud(true)
			end)

			local fBtn = Instance.new("TextButton")
			fBtn.Size = UDim2.fromOffset(70, 24)
			fBtn.Position = UDim2.new(1, -70, 0, 0)
			fBtn.BackgroundColor3 = Color3.fromRGB(30, 34, 46)
			fBtn.BorderSizePixel = 0
			fBtn.Font = Enum.Font.GothamMedium
			fBtn.TextSize = 11
			fBtn.TextColor3 = Color3.fromRGB(190, 205, 232)
			fBtn.Text = "All"
			fBtn.Parent = bar
			Instance.new("UICorner", fBtn).CornerRadius = UDim.new(0, 6)
			fBtn.MouseButton1Click:Connect(function()
				if CL.channelFilter == "All" then
					CL.channelFilter = "Players"
				elseif CL.channelFilter == "Players" then
					CL.channelFilter = "System"
				else
					CL.channelFilter = "All"
				end
				fBtn.Text = CL.channelFilter
				refreshChatHud(true)
			end)

			local scroll = Instance.new("ScrollingFrame")
			scroll.Name = "Messages"
			scroll.Size = UDim2.new(1, -12, 1, -36)
			scroll.Position = UDim2.fromOffset(6, 32)
			scroll.BackgroundColor3 = Color3.fromRGB(15, 16, 22)
			scroll.BackgroundTransparency = 0.3
			scroll.BorderSizePixel = 0
			scroll.ScrollBarThickness = 4
			scroll.ScrollBarImageColor3 = Color3.fromRGB(90, 98, 120)
			scroll.CanvasSize = UDim2.new(0, 0, 0, 0)
			scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
			scroll.Parent = body
			Instance.new("UICorner", scroll).CornerRadius = UDim.new(0, 6)
			local sPad = Instance.new("UIPadding", scroll)
			sPad.PaddingTop = UDim.new(0, 5)
			sPad.PaddingBottom = UDim.new(0, 5)
			sPad.PaddingLeft = UDim.new(0, 6)
			sPad.PaddingRight = UDim.new(0, 6)
			local layout = Instance.new("UIListLayout", scroll)
			layout.SortOrder = Enum.SortOrder.LayoutOrder
			layout.Padding = UDim.new(0, 3)

			chatGui = sg
			chatFrame = frame
			chatScroll = scroll
			chatTitleLbl = titleLbl
			chatFilterBtn = fBtn
			chatSearchBox = search
			chatBody = body
			return sg
		end

		function CL.ingest(msgInfo)
			if type(msgInfo) ~= "table" then return false end
			if not (S.chat and (S.chat.enabled or S.chat.captureAlways)) then return false end
			local text = stripRich(msgInfo.text)
			if text == "" then return false end

			local now = tonumber(msgInfo.clk) or os.clock()
			local msgId = (type(msgInfo.messageId) == "string" and msgInfo.messageId ~= "") and msgInfo.messageId or nil
			if msgId then
				if CL.seenIds[msgId] then return false end
				CL.seenIds[msgId] = now
			end

			local isSystem = msgInfo.isSystem == true
			local sender = tostring(msgInfo.sender or (isSystem and "System" or "Unknown"))
			local dedupeKey = sender .. "|" .. (text:gsub("%s+", " "))
			local prevT = CL.seenRecent[dedupeKey]
			if prevT and (now - prevT) < 1.2 then
				return false
			end
			CL.seenRecent[dedupeKey] = now

			-- Periodic prune of dedupe tables to keep memory bounded
			CL.seq = CL.seq + 1
			if CL.seq % 80 == 0 then
				for k, t in pairs(CL.seenIds) do
					if (now - t) > 120 then CL.seenIds[k] = nil end
				end
				for k, t in pairs(CL.seenRecent) do
					if (now - t) > 15 then CL.seenRecent[k] = nil end
				end
			end

			local entry = {
				seq = CL.seq,
				ts = msgInfo.ts or os.date("%H:%M:%S"),
				channel = normalizeChannelName(msgInfo.channel, isSystem),
				sender = sender,
				displayName = msgInfo.displayName,
				userId = msgInfo.userId,
				text = text,
				isSystem = isSystem,
				isLocal = msgInfo.isLocal == true,
				isStaff = msgInfo.isStaff == true,
				dist = msgInfo.dist,
			}

			local cap = math.clamp(tonumber(S.chat.maxEntries) or 250, 50, 1000)
			CL.entries[#CL.entries + 1] = entry
			while #CL.entries > cap do
				table.remove(CL.entries, 1)
			end

			if S.chat.consoleMirror and ((not isSystem) or S.chat.showSystem) then
				pcall(print, "[ChatLog] " .. formatEntryPlain(entry))
			end
			if chatGui and chatGui.Parent and chatGui.Enabled then
				refreshChatHud(false)
			end
			return true
		end

		function CL.setVisible(show)
			S.chat.enabled = show == true
			if show then
				local sg = ensureChatGui()
				if sg then
					sg.Enabled = true
					refreshChatHud(true)
				end
			elseif chatGui and chatGui.Parent then
				chatGui.Enabled = false
			end
		end

		function CL.setNativeChatUnlocked(unlock)
			S.chat.unlockNativeChat = unlock == true
			local ok, wc = pcall(function() return TextChatService:FindFirstChildOfClass("ChatWindowConfiguration") end)
			if ok and wc then
				if CL.nativeOrigEnabled == nil then
					CL.nativeOrigEnabled = wc.Enabled
				end
				pcall(function()
					wc.Enabled = unlock and true or (CL.nativeOrigEnabled == true)
				end)
			end
		end

		function CL.clear()
			table.clear(CL.entries)
			table.clear(CL.seenIds)
			table.clear(CL.seenRecent)
			refreshChatHud(true)
		end

		function CL.copyAll()
			local lines = {}
			for _, e in ipairs(CL.entries) do
				if entryMatchesFilter(e) then
					lines[#lines + 1] = formatEntryPlain(e)
				end
			end
			if #lines == 0 then
				notify("Chat Logger", "No messages to copy.", 2)
				return false
			end
			if type(setclipboard) == "function" then
				pcall(setclipboard, table.concat(lines, "\n"))
				notify("Chat Logger", ("Copied %d chat lines to clipboard."):format(#lines), 2.5)
				return true
			end
			notify("Chat Logger", "Clipboard unavailable in this executor.", 2.5)
			return false
		end

		function CL.saveToFile()
			if type(writefile) ~= "function" then
				notify("Chat Logger", "writefile unavailable in this executor.", 2.5)
				return false
			end
			local lines = {}
			for _, e in ipairs(CL.entries) do
				if entryMatchesFilter(e) then
					lines[#lines + 1] = formatEntryPlain(e)
				end
			end
			if #lines == 0 then
				notify("Chat Logger", "No messages to save.", 2)
				return false
			end
			local fname = ("Fluffy_ChatLog_%s.txt"):format(os.date("%Y%m%d_%H%M%S"))
			local ok = pcall(writefile, fname, table.concat(lines, "\n"))
			notify("Chat Logger", ok and ("Saved %d lines -> %s"):format(#lines, fname) or "Failed to write log file.", 3)
			return ok
		end

		function CL.refresh()
			refreshChatHud(false)
		end

		-- Hook 1: TextChatService (modern Roblox chat — Link Start uses RBXGeneral & RBXSystem)
		local function handleTextChatMessage(msg, fallbackChannel)
			if not isAliveEpoch() or not msg then return end
			local status = msg.Status
			if status ~= nil and status ~= Enum.TextChatMessageStatus.Success and status ~= Enum.TextChatMessageStatus.Sending then
				return
			end
			local src = msg.TextSource
			local chName = (msg.TextChannel and msg.TextChannel.Name) or fallbackChannel or "RBXGeneral"
			local isSys = (src == nil) or (chName == "RBXSystem")
			local sender, dispName, uid, isLoc, isStf, dist = "System", nil, nil, false, false, nil
			if src then
				uid = src.UserId
				local pl = Players:GetPlayerByUserId(uid)
				if pl then
					sender = pl.Name
					dispName = pl.DisplayName
					isLoc = (pl == LocalPlayer)
					isStf = isStaffUser(pl)
					dist = resolveSenderDist(pl)
				else
					sender = stripRich(msg.PrefixText or ""):gsub(":%s*$", "")
					if sender == "" then sender = "User_" .. tostring(uid) end
				end
			else
				local pfx = stripRich(msg.PrefixText or ""):gsub(":%s*$", "")
				if pfx ~= "" then sender = pfx end
			end
			CL.ingest({
				messageId = msg.MessageId,
				channel = chName,
				sender = sender,
				displayName = dispName,
				userId = uid,
				text = msg.Text,
				isSystem = isSys,
				isLocal = isLoc,
				isStaff = isStf,
				dist = dist,
			})
		end

		pcall(function()
			if TextChatService and TextChatService.MessageReceived then
				regConn(TextChatService.MessageReceived:Connect(function(msg)
					handleTextChatMessage(msg, nil)
				end))
			end
			local hookedChannels = {}
			local function hookChannel(ch)
				if not (ch and ch:IsA("TextChannel") and not hookedChannels[ch]) then return end
				hookedChannels[ch] = true
				regConn(ch.MessageReceived:Connect(function(msg)
					handleTextChatMessage(msg, ch.Name)
				end))
			end
			local chFolder = TextChatService:FindFirstChild("TextChannels")
			if chFolder then
				for _, ch in ipairs(chFolder:GetChildren()) do hookChannel(ch) end
				regConn(chFolder.ChildAdded:Connect(hookChannel))
			end
			regConn(TextChatService.ChildAdded:Connect(function(child)
				if not isAliveEpoch() then return end
				if child.Name == "TextChannels" then
					for _, ch in ipairs(child:GetChildren()) do hookChannel(ch) end
					regConn(child.ChildAdded:Connect(hookChannel))
				elseif child:IsA("ChatWindowConfiguration") and S.chat.unlockNativeChat then
					task.defer(function()
						if isAliveEpoch() and S.chat.unlockNativeChat then
							pcall(function() child.Enabled = true end)
						end
					end)
				end
			end))
		end)

		-- Hook 2: Universal legacy fallback (Player.Chatted + DefaultChatSystemChatEvents)
		local playerChatConns = {}
		local function hookPlayerChatted(pl)
			if not pl or playerChatConns[pl] then return end
			local conn = pl.Chatted:Connect(function(msgText)
				if not isAliveEpoch() then return end
				CL.ingest({
					channel = "Legacy",
					sender = pl.Name,
					displayName = pl.DisplayName,
					userId = pl.UserId,
					text = msgText,
					isSystem = false,
					isLocal = (pl == LocalPlayer),
					isStaff = isStaffUser(pl),
					dist = resolveSenderDist(pl),
				})
			end)
			playerChatConns[pl] = conn
			regConn(conn)
		end
		for _, pl in ipairs(Players:GetPlayers()) do hookPlayerChatted(pl) end
		regConn(Players.PlayerAdded:Connect(hookPlayerChatted))
		regConn(Players.PlayerRemoving:Connect(function(pl)
			local c = playerChatConns[pl]
			if c then
				pcall(function() c:Disconnect() end)
				playerChatConns[pl] = nil
			end
		end))

		pcall(function()
			local dcs = ReplicatedStorage:FindFirstChild("DefaultChatSystemChatEvents")
			local onMsg = dcs and dcs:FindFirstChild("OnMessageDoneFiltering")
			if onMsg and onMsg:IsA("RemoteEvent") then
				regConn(onMsg.OnClientEvent:Connect(function(data)
					if not isAliveEpoch() or type(data) ~= "table" then return end
					local who = tostring(data.FromSpeaker or "Unknown")
					local pl = Players:FindFirstChild(who)
					CL.ingest({
						channel = tostring(data.OriginalChannel or "Legacy"),
						sender = who,
						displayName = pl and pl.DisplayName or nil,
						userId = pl and pl.UserId or nil,
						text = data.Message,
						isSystem = (who == "System" or who == ""),
						isLocal = (pl == LocalPlayer),
						isStaff = isStaffUser(pl),
						dist = resolveSenderDist(pl),
					})
				end))
			end
		end)

		regCleanup(function()
			if CL.nativeOrigEnabled ~= nil then
				pcall(function()
					local wc = TextChatService:FindFirstChildOfClass("ChatWindowConfiguration")
					if wc then wc.Enabled = CL.nativeOrigEnabled end
				end)
			end
			if chatGui then pcall(function() chatGui:Destroy() end) end
		end)
	end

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
