-- ============================================================================
-- FLUFFY (LINK START) — 03 UNIVERSAL ANIMATION CATALOG, AUTO-LEARN & TELEMETRY
-- ============================================================================
-- Indexes ALL game timing sources:
--   1. ReplicatedStorage.Shared.AnimData (28 verified clips with start/finish/hits)
--   2. ReplicatedStorage.Shared.SkillData (35 weapon skills with windup/motion/hits)
--   3. ReplicatedStorage.Shared.CombatConfig (Combos, Moves, Block, Dodge, Tells)
--   4. ReplicatedStorage.Shared.MobData (88 actors / 442 entries with telegraph/tell/feint/geometry)
--   5. ReplicatedStorage.Shared.MobClips (251 procedural mob clips with windup/impact/length)
--   6. ReplicatedStorage.Animations & KeyframeSequence markers
--   7. Universal AnimationPlayed hook + Runtime Auto-Learn for ANY unseen AnimationId
do (function()
	local S  = ClientCtx.S
	local LS = ClientCtx.LS
	local isAliveEpoch = ClientCtx.isAliveEpoch
	local regConn      = ClientCtx.regConn
	local regCleanup   = ClientCtx.regCleanup

	local CAL_PATH = "Fluffy/linkstart/parry_cal_v1.json"
	local LOG_PATH = "Fluffy/linkstart/parry_log_latest.json"
	local MAX_LOGS = 600

	local PE = {
		animDb          = {}, -- [animIdDigits] = { id, name, category, hits={...}, start, finish, range, width, unblockable, verified }
		passiveIds      = {}, -- [animIdDigits] = true
		skillById       = {}, -- [skillId] = normalized skill timing entry
		mobAttackDb     = {}, -- [mobId][attackId] = normalized base/P1 mob attack entry
		mobAttackDbPhase= {}, -- [mobId][attackId] = normalized mid-phase mob attack entry
		mobAttackDbFinal= {}, -- [mobId][attackId] = normalized finalPhase mob attack entry
		mobClipDb       = {}, -- [mobId][clipName] = { windup, impact, length }
		learned         = {}, -- [animIdDigits] = { samples, avgAtFrac, biasSec, hits, parries, lastSeen }
		catalogCount    = 0,
		mobAtkCount     = 0,
		mobClipCount    = 0,
		learnedCount    = 0,
		catalogReady    = false,
		calDirty        = false,
		lastCalSaveAt   = 0,
		activeTracks    = setmetatable({}, { __mode = "k" }),
		boundAnimators  = setmetatable({}, { __mode = "k" }),
		logs            = {},
		logSeq          = 0,
		logDirty        = true,
		hudDirty        = true,
		records         = {},
		recordSeq       = 0,
		lastPingMs      = 0,
		lastActionText  = "Idle",
		lastHitboxInfo  = "",
		totalBlocks     = 0,
		perfectBlocks   = 0,
		totalDodges     = 0,
		perfectDodges   = 0,
		totalMisses     = 0,
		defendingUntil  = 0,
		dodgingUntil    = 0,
		jumpingUntil    = 0,
		activeClash     = false,
		activePin       = false,
		stats = {
			parry = 0, evade = 0, block = 0, hit = 0,
			defBlock = 0, defDodge = 0, skip = 0,
			deltaSumMs = 0, deltaCount = 0,
		},
		skipReasons = {},
		onAnimPlay = nil, -- wired by 04_timing_runtime.lua
	}
	ClientCtx.PE = PE
	S._parryEngine = PE

	local function extractAnimDigits(raw)
		return tostring(raw or ""):match("%d+")
	end
	PE.extractAnimDigits = extractAnimDigits

	local function shortName(model)
		if type(model) == "string" then return model end
		if typeof(model) == "Instance" then
			local d = model:GetAttribute("DisplayName") or model:GetAttribute("MobId")
			if type(d) == "string" and d ~= "" then return d end
			return model.Name
		end
		return "Threat"
	end

	-- ========================================================================
	-- 1. TELEMETRY & LOGGING
	-- ========================================================================
	-- Correlation is an estimate, never a server acknowledgement. Keep no actor in JSON.
	local pending = {}
	function PE.clearPendingLogs()
		table.clear(pending)
	end

	function PE.matchOutcome(actor, now, result)
		local candidate, count = nil, 0
		for i = #pending, 1, -1 do
			local d = pending[i]
			if now - d.t > 0.8 then
				table.remove(pending, i)
			elseif actor and d.actor == actor and now >= d.t
				and (result == "hit" or (result == "dodged" and d.action == "DEF_DDG")
					or ((result == "parried" or result == "blocked") and d.action == "DEF_BLK")) then
				candidate, count = d, count + 1
				table.remove(pending, i)
			end
		end
		if count ~= 1 then return { match = count > 1 and "ambiguous" or "unmatched" } end
		return {
			match = "estimated", defenseSeq = candidate.seq, threatId = candidate.id,
			action = candidate.action, attack = candidate.source, hb = candidate.hb,
			animId = candidate.animId, deltaMs = math.round((now - candidate.t) * 1000),
		}
	end

	local NOISE_SKIP_NOTES = {
		["Outside queue range"] = true,
		["ZeroDmg"] = true,
		["Feint"] = true,
		["Await StormBolt"] = true,
		["Missing or stale deadline"] = true,
	}

	local function normalizeSkipReason(note, stage)
		local s = tostring(note or stage or "skip")
		if s:sub(1, 9) == "Cancelled" then return "Cancelled" end
		return s
	end

	function PE.pushLog(evType, attacker, source, info)
		if type(info) == "string" then info = { note = info } end
		if evType == "SKIP" then
			PE.stats.skip = (PE.stats.skip or 0) + 1
			local reason = normalizeSkipReason(info and info.note, info and info.stage)
			PE.skipReasons = PE.skipReasons or {}
			PE.skipReasons[reason] = (PE.skipReasons[reason] or 0) + 1
			if not S.parry.verboseLog then
				if not S.parry.logSkips then return end
				local rawNote = info and info.note
				local rawStage = info and info.stage
				if NOISE_SKIP_NOTES[rawNote] or rawStage == "superseded" or reason == "Cancelled" then
					return
				end
				if rawNote == "Outside predicted hitbox" then
					local d = (info and tonumber(info.dist)) or (info and info.threat and tonumber(info.threat.dist))
					local recR = tonumber(S.parry.recordRange) or 110
					if d and d > recR then return end
				end
			end
		end

		PE.logSeq = PE.logSeq + 1
		local st = PE.stats
		if evType == "PARRY" or evType == "PERFECT_BLOCK" then st.parry = st.parry + 1
		elseif evType == "EVADE" or evType == "PERFECT_DODGE" then st.evade = st.evade + 1
		elseif evType == "BLOCK" then st.block = st.block + 1
		elseif evType == "HIT" or evType == "GUARD_BREAK" then st.hit = st.hit + 1
		elseif evType == "DEF_BLK" then st.defBlock = st.defBlock + 1
		elseif evType == "DEF_DDG" then st.defDodge = st.defDodge + 1
		end

		local dMs = info and info.deltaMs or nil
		if type(dMs) == "number" and (
			evType == "PARRY" or evType == "PERFECT_BLOCK" or evType == "PERFECT_DODGE"
			or evType == "BLOCK" or evType == "HIT" or evType == "EVADE"
		) then
			st.deltaSumMs = st.deltaSumMs + dMs
			st.deltaCount = st.deltaCount + 1
		end

		local item = info and info.threat
		local g = item and item.geo
		local now = os.clock()
		if item and item.attacker and (evType == "DEF_BLK" or evType == "DEF_DDG") and item.plannedAction ~= "Jump" then
			if #pending >= 64 then table.remove(pending, 1) end
			table.insert(pending, { actor = item.attacker, t = now, seq = PE.logSeq, id = item.seq,
				action = evType, source = item.source, hb = item.geoSource, animId = item.animId })
		end
		local rawDist = (info and info.dist) or (item and item.dist) or nil
		local cleanDist = type(rawDist) == "number" and (math.floor(rawDist * 10 + 0.5) / 10) or nil
		local rec = {
			seq    = PE.logSeq,
			localOk = item and item.localOk,
			threatId = item and item.seq or (info and info.threatId),
			match = info and info.match,
			defenseSeq = info and info.defenseSeq,
			action = info and info.action,
			attack = info and info.attack,
			etaMs = item and math.round((item.hitAt - now) * 1000), windowMs = item and item.windowMs, plannedAction = item and item.plannedAction,
			pingCompMs = (info and info.pingCompMs) or (item and item.pingCompMs),
			leadMs = (info and info.leadMs) or (item and item.leadMs),
			facingDeg = (info and info.facingDeg) or (item and item.facingDeg),
			damage = info and info.damage or nil,
			unblockable = (item and item.unblockable == true) or nil,
			unparryable = (item and item.unparryable == true) or nil,
			deathblow = (item and item.deathblow == true) or nil,
			frameMs = PE.frameMs,
			stage = (info and info.stage) or (info and info.match and "outcome") or (item and "requested" or nil),
			hitIndex = (item and item.hitIndex) or (info and info.hitIndex),
			fallback = item and item.fallback,
			catalogMiss = item and item.catalogMiss or nil,
			phase = item and item.phase,
			shape = g and g.shape, range = g and g.range, width = g and g.width,
			padding = item and S.parry.extraRange,
			ts     = os.date("%H:%M:%S"),
			clk    = math.floor(os.clock() * 1000) / 1000,
			ev     = evType,
			kind   = evType,
			att    = shortName(attacker),
			src    = tostring(source or "-"),
			animId = (info and info.animId) or (item and item.animId) or "-",
			deltaMs= dMs,
			dist   = cleanDist,
			hb     = info and info.hb or "-",
			ping   = PE.lastPingMs,
			note   = info and info.note or nil,
		}
		if PE.lastStallAt and now - PE.lastStallAt <= 1 then
			rec.stallMs = PE.lastStallMs
			rec.stallAgeMs = math.round((now - PE.lastStallAt) * 1000)
		end
		local wantSnap = (S.parry.enabled == true) or (S.parry.recording ~= false)
		if wantSnap and PE.snapshotCombat then
			if item and item.beforeAction then
				rec.state, rec.sample = item.beforeAction, "beforeAction"
			else
				local ok, state = pcall(PE.snapshotCombat, now)
				if ok then rec.state, rec.sample = state, "event" end
			end
		end
		table.insert(PE.logs, rec)
		if #PE.logs > MAX_LOGS then table.remove(PE.logs, 1) end
		PE.logDirty = true
		PE.hudDirty = true
	end

	function PE.formatLogLine(e)
		if not e then return "" end
		local dStr = type(e.deltaMs) == "number" and string.format(" %+dms", math.round(e.deltaMs)) or ""
		local distStr = type(e.dist) == "number" and string.format(" %.1f studs", e.dist) or ""
		local noteStr = e.note and (" [" .. tostring(e.note) .. "]") or ""
		return string.format("[%s] %-9s | %-16s | %-16s%s%s%s",
			tostring(e.ts or ""),
			tostring(e.ev or ""),
			tostring(e.att or "?"):sub(1, 16),
			tostring(e.src or "-"):sub(1, 16),
			dStr, distStr, noteStr
		)
	end

	function PE.clearLogs()
		PE.clearPendingLogs()
		table.clear(PE.logs)
		PE.logSeq = 0
		for k in pairs(PE.stats) do PE.stats[k] = 0 end
		if type(PE.skipReasons) == "table" then table.clear(PE.skipReasons) end
		PE.totalBlocks, PE.perfectBlocks, PE.totalDodges, PE.perfectDodges, PE.totalMisses = 0, 0, 0, 0, 0
		PE.logDirty = true
		PE.hudDirty = true
	end

	function PE.exportLogsJSON()
		local retained = { events = {}, matches = {} }
		local byAttacker, byMove = {}, {}
		local hitBreakdown = {
			total = 0, unmatched = 0, matchedDef = 0, ambiguous = 0, guardBreak = 0,
			whileStunned = 0, whileParalysed = 0, whileSnared = 0, whileBound = 0,
			whileRagdolled = 0, whileSheathed = 0, whilePin = 0, whileClash = 0,
			whileSwingWait = 0, highPing = 0,
		}
		for _, row in ipairs(PE.logs) do
			local ev = row.ev
			retained.events[ev] = (retained.events[ev] or 0) + 1
			if row.match then retained.matches[row.match] = (retained.matches[row.match] or 0) + 1 end
			local att = tostring(row.att or "Unknown")
			local aRec = byAttacker[att]
			if not aRec then
				aRec = { defBlock = 0, defDodge = 0, parry = 0, evade = 0, block = 0, hit = 0, pin = 0, clash = 0, skip = 0 }
				byAttacker[att] = aRec
			end
			local mvName = tostring((row.attack and row.attack ~= "" and row.attack) or row.src or "-")
			local mvKey = att .. ":" .. mvName
			local mRec = byMove[mvKey]
			if not mRec then
				mRec = { def = 0, parry = 0, evade = 0, block = 0, hit = 0, skip = 0, deltaSumMs = 0, deltaCount = 0 }
				byMove[mvKey] = mRec
			end
			if ev == "DEF_BLK" then
				aRec.defBlock = aRec.defBlock + 1; mRec.def = mRec.def + 1
			elseif ev == "DEF_DDG" then
				aRec.defDodge = aRec.defDodge + 1; mRec.def = mRec.def + 1
			elseif ev == "PARRY" or ev == "PERFECT_BLOCK" then
				aRec.parry = aRec.parry + 1; mRec.parry = mRec.parry + 1
			elseif ev == "EVADE" or ev == "PERFECT_DODGE" then
				aRec.evade = aRec.evade + 1; mRec.evade = mRec.evade + 1
			elseif ev == "BLOCK" then
				aRec.block = aRec.block + 1; mRec.block = mRec.block + 1
			elseif ev == "PIN" then
				aRec.pin = aRec.pin + 1
			elseif ev == "CLASH" then
				aRec.clash = aRec.clash + 1
			elseif ev == "SKIP" then
				aRec.skip = aRec.skip + 1; mRec.skip = mRec.skip + 1
			elseif ev == "HIT" or ev == "GUARD_BREAK" then
				aRec.hit = aRec.hit + 1; mRec.hit = mRec.hit + 1
				hitBreakdown.total = hitBreakdown.total + 1
				if row.match == "estimated" then hitBreakdown.matchedDef = hitBreakdown.matchedDef + 1
				elseif row.match == "ambiguous" then hitBreakdown.ambiguous = hitBreakdown.ambiguous + 1
				else hitBreakdown.unmatched = hitBreakdown.unmatched + 1 end
				if ev == "GUARD_BREAK" or row.note == "GuardBreak" then hitBreakdown.guardBreak = hitBreakdown.guardBreak + 1 end
				if type(row.ping) == "number" and row.ping >= 100 then hitBreakdown.highPing = hitBreakdown.highPing + 1 end
				local st = row.state
				if type(st) == "table" then
					if (tonumber(st.stunMs) or 0) > 0 then hitBreakdown.whileStunned = hitBreakdown.whileStunned + 1 end
					if (tonumber(st.paralysisMs) or 0) > 0 then hitBreakdown.whileParalysed = hitBreakdown.whileParalysed + 1 end
					if (tonumber(st.snareMs) or 0) > 0 then hitBreakdown.whileSnared = hitBreakdown.whileSnared + 1 end
					if (tonumber(st.boundMs) or 0) > 0 then hitBreakdown.whileBound = hitBreakdown.whileBound + 1 end
					if st.ragdolled == true then hitBreakdown.whileRagdolled = hitBreakdown.whileRagdolled + 1 end
					if st.sheathed == true then hitBreakdown.whileSheathed = hitBreakdown.whileSheathed + 1 end
					if st.pin == true then hitBreakdown.whilePin = hitBreakdown.whilePin + 1 end
					if st.clash == true then hitBreakdown.whileClash = hitBreakdown.whileClash + 1 end
					if (tonumber(st.swingWaitMs) or 0) > 0 then hitBreakdown.whileSwingWait = hitBreakdown.whileSwingWait + 1 end
				end
			end
			if type(row.deltaMs) == "number" then
				mRec.deltaSumMs = mRec.deltaSumMs + row.deltaMs
				mRec.deltaCount = mRec.deltaCount + 1
			end
		end
		for _, aRec in pairs(byAttacker) do
			local outcomes = aRec.parry + aRec.evade + aRec.block + aRec.hit
			if outcomes > 0 then
				aRec.hitPct = math.floor((aRec.hit / outcomes) * 1000 + 0.5) / 10
			end
		end
		for _, mRec in pairs(byMove) do
			if mRec.deltaCount > 0 then
				mRec.avgDeltaMs = math.floor((mRec.deltaSumMs / mRec.deltaCount) + 0.5)
			end
		end
		local payload = {
			game         = "LinkStart",
			schemaVersion = 5, settingsAtExport = S.parry,
			scriptVersion = ClientCtx.Version,
			firstSeq = PE.logs[1] and PE.logs[1].seq,
			lastSeq = PE.logs[#PE.logs] and PE.logs[#PE.logs].seq,
			exportedUtc = os.date("!%Y-%m-%dT%H:%M:%SZ"),
			retainedStats = retained,
			skipReasons = PE.skipReasons or {},
			summary = {
				byAttacker = byAttacker,
				byMove = byMove,
				hitBreakdown = hitBreakdown,
			},
			statsBasis = "session since reset; skip includes aggregated noise skips (skipReasons); dropped counts evicted rows only",
			retained = #PE.logs, dropped = PE.logSeq - #PE.logs,
			stateBasis = "always-on while Auto Parry is enabled; local observations including snare/hp/sp/speed; stall threshold 100ms",
			deltaBasis = "estimated same-actor local action to outcome, max 800ms",
			placeId      = game.PlaceId,
			placeVersion = game.PlaceVersion,
			exportedAt   = os.date("%Y-%m-%d %H:%M:%S"),
			pingMs       = PE.lastPingMs,
			catalogCount = PE.catalogCount,
			mobAtkCount  = PE.mobAtkCount,
			learnedCount = PE.learnedCount,
			stats        = PE.stats,
			learned      = PE.learned,
			logs         = PE.logs,
		}
		local ok, encoded = pcall(HttpService.JSONEncode, HttpService, payload)
		if not ok or type(encoded) ~= "string" or encoded == "" or encoded == "{}" then return nil end
		return encoded
	end

	function PE.saveLogsToFile(json)
		if type(writefile) ~= "function" then return false, "writefile unavailable" end
		json = json or PE.exportLogsJSON()
		if not json then return false, "could not encode logs" end
		local ok, err = pcall(function()
			if type(makefolder) == "function" and type(isfolder) == "function" then
				if not isfolder("Fluffy") then makefolder("Fluffy") end
				if not isfolder("Fluffy/linkstart") then makefolder("Fluffy/linkstart") end
			end
			writefile(LOG_PATH, json)
		end)
		return ok, ok and LOG_PATH or tostring(err)
	end

	function PE.exportStatus()
		local encoded = PE.exportLogsJSON()
		if not encoded then return "JSON encoding failed; previous export untouched." end
		local saved = PE.saveLogsToFile(encoded)
		local copied, result = false, nil
		if type(setclipboard) == "function" then copied, result = pcall(setclipboard, encoded) end
		if copied and result ~= false then
			return saved and "JSON saved and copied." or "JSON copied; file not saved."
		end
		return saved and "JSON saved; clipboard unavailable." or "Export failed; file and clipboard unavailable."
	end

	-- ========================================================================
	-- 2. AUTO-LEARN CALIBRATION PERSISTENCE
	-- ========================================================================
	-- ========================================================================
	-- 2a. HIT-TIME LEARNER
	-- A telegraph says when a hit should land (windup + hold). The server's Hit event says when it did. Both reach
	-- this client after the same one-way delay, so ping cancels and what is left is the error in the data. The median
	-- of the last samples per attack is added to the next prediction. Positive = the hit came later than predicted.
	-- ========================================================================
	local Learn = { observed = 0, accepted = 0, rejected = 0, lastKey = nil, lastResidual = nil }
	PE.Learn = Learn

	local LEARN_MATCH     = 0.35 -- how far a Hit may be from the prediction it answers
	local LEARN_AMBIGUITY = 0.10 -- two predictions closer than this cannot be told apart
	local LEARN_MAX_BIAS  = 0.12
	local LEARN_RING      = 9
	local LEARN_MIN       = 3    -- samples needed, or two that agree within LEARN_PAIR
	local LEARN_PAIR      = 0.05
	local LEARN_TTL       = 1.5
	local LEARN_LEDGER    = 96
	local LEARN_MAX_KEYS  = 600
	local learnRing, learnBias, learnLedger = {}, {}, {}

	local function medianOf(list)
		local copy = table.clone(list)
		table.sort(copy)
		local n = #copy
		if n % 2 == 1 then return copy[(n + 1) // 2] end
		return (copy[n // 2] + copy[n // 2 + 1]) * 0.5
	end

	local function rebuildBias(key)
		local ring = learnRing[key]
		local pair = ring and #ring == 2 and math.abs(ring[1] - ring[2]) <= LEARN_PAIR
		if not ring or (#ring < LEARN_MIN and not pair) then
			learnBias[key] = nil
			return
		end
		learnBias[key] = math.clamp(medianOf(ring), -LEARN_MAX_BIAS, LEARN_MAX_BIAS)
	end

	function Learn.bias(key)
		return key and learnBias[key] or 0
	end

	function Learn.count()
		local n = 0
		for _ in pairs(learnBias) do n = n + 1 end
		return n
	end

	-- rawAt is the prediction BEFORE the learned bias was added.
	function Learn.predict(key, attacker, rawAt)
		if #learnLedger >= LEARN_LEDGER then table.remove(learnLedger, 1) end
		learnLedger[#learnLedger + 1] = { key = key, attacker = attacker, rawAt = rawAt }
	end

	-- A Hit from `attacker` reached us at `now`. Returns key, residual when it could be matched to one prediction.
	function Learn.resolve(attacker, now)
		Learn.observed = Learn.observed + 1
		local best, bestGap, secondGap = nil, math.huge, math.huge
		for i = #learnLedger, 1, -1 do
			local e = learnLedger[i]
			if now - e.rawAt > LEARN_TTL then
				table.remove(learnLedger, i)
			elseif e.attacker == attacker then
				local gap = math.abs(now - e.rawAt)
				if gap < bestGap then
					best, secondGap, bestGap = e, bestGap, gap
				elseif gap < secondGap then
					secondGap = gap
				end
			end
		end
		if not best or bestGap > LEARN_MATCH or (secondGap <= LEARN_MATCH and secondGap - bestGap < LEARN_AMBIGUITY) then
			Learn.rejected = Learn.rejected + 1
			return nil
		end
		table.remove(learnLedger, table.find(learnLedger, best))
		local residual = now - best.rawAt
		local ring = learnRing[best.key]
		if not ring then
			if Learn.count() >= LEARN_MAX_KEYS then
				Learn.rejected = Learn.rejected + 1
				return nil
			end
			ring = {}
			learnRing[best.key] = ring
		end
		ring[#ring + 1] = residual
		if #ring > LEARN_RING then table.remove(ring, 1) end
		rebuildBias(best.key)
		Learn.accepted, Learn.lastKey, Learn.lastResidual = Learn.accepted + 1, best.key, residual
		PE.calDirty = true
		return best.key, residual
	end

	function Learn.dump()
		return learnRing
	end

	function Learn.load(data)
		table.clear(learnRing)
		table.clear(learnBias)
		if type(data) ~= "table" then return end
		local keys = 0
		for key, ring in pairs(data) do
			if type(key) == "string" and #key <= 120 and type(ring) == "table" and keys < LEARN_MAX_KEYS then
				local clean = {}
				for _, v in ipairs(ring) do
					if type(v) == "number" and v == v and math.abs(v) <= LEARN_MATCH and #clean < LEARN_RING then
						clean[#clean + 1] = v
					end
				end
				if #clean > 0 then
					learnRing[key] = clean
					rebuildBias(key)
					keys = keys + 1
				end
			end
		end
	end

	function Learn.reset()
		table.clear(learnRing)
		table.clear(learnBias)
		table.clear(learnLedger)
		Learn.observed, Learn.accepted, Learn.rejected, Learn.lastKey, Learn.lastResidual = 0, 0, 0, nil, nil
	end

	-- Saved values belong to one game build: a patch changes timings, so a file from another PlaceVersion is ignored.
	function PE.loadCalibrations()
		if type(isfile) ~= "function" or type(readfile) ~= "function" then return end
		if not isfile(CAL_PATH) then return end
		local ok, raw = pcall(readfile, CAL_PATH)
		if not ok or type(raw) ~= "string" or #raw < 2 then return end
		local okJ, decoded = pcall(HttpService.JSONDecode, HttpService, raw)
		if okJ and type(decoded) == "table" and decoded.placeVersion == game.PlaceVersion then
			if type(decoded.learned) == "table" then
				local cnt = 0
				for id, v in pairs(decoded.learned) do
					if type(id) == "string" and type(v) == "table" then
						PE.learned[id] = v
						cnt = cnt + 1
					end
				end
				PE.learnedCount = cnt
			end
			Learn.load(decoded.hitTimes)
		end
	end

	function PE.flushCalibrations(force)
		if not PE.calDirty then return end
		if not force and (os.clock() - PE.lastCalSaveAt) < 8 then return end
		if type(writefile) ~= "function" then return end
		PE.calDirty = false
		PE.lastCalSaveAt = os.clock()
		pcall(function()
			if type(makefolder) == "function" and type(isfolder) == "function" then
				if not isfolder("Fluffy") then makefolder("Fluffy") end
				if not isfolder("Fluffy/linkstart") then makefolder("Fluffy/linkstart") end
			end
			writefile(CAL_PATH, HttpService:JSONEncode({
				version = 2,
				placeVersion = game.PlaceVersion,
				learned = PE.learned,
				hitTimes = Learn.dump(),
			}))
		end)
	end

	function PE.resetCalibrations()
		table.clear(PE.learned)
		PE.learnedCount = 0
		Learn.reset()
		PE.calDirty = true
		PE.flushCalibrations(true)
		PE.hudDirty = true
		ClientCtx.notify("Parry Calibration", "Cleared learned animation offsets.", 2.5)
	end

	-- Record hit outcome & refine unknown or drifted AnimationId timing
	function PE.recordOutcome(animId, outcome, deltaSec, trackLen)
		if not animId or animId == "-" or animId == "" then return end
		local id = extractAnimDigits(animId) or tostring(animId)
		local rec = PE.learned[id]
		if not rec then
			rec = { samples = 0, biasSec = 0, hits = 0, parries = 0, dodges = 0, lastLen = trackLen }
			PE.learned[id] = rec
			PE.learnedCount = PE.learnedCount + 1
		end
		rec.samples = rec.samples + 1
		rec.lastSeen = os.time()
		if type(trackLen) == "number" and trackLen > 0.1 then rec.lastLen = trackLen end
		if outcome == "PARRY" or outcome == "PERFECT_BLOCK" then
			rec.parries = rec.parries + 1
		elseif outcome == "DODGE" or outcome == "PERFECT_DODGE" then
			rec.dodges = rec.dodges + 1
		elseif outcome == "HIT" then
			rec.hits = rec.hits + 1
		end
		-- Timing error is measured by PE.Learn from the server's Hit event. A fixed nudge per outcome moved the press
		-- the same way for early and late hits alike.
		PE.calDirty = true
	end

	-- ========================================================================
	-- 3. PASSIVE / OFFENSIVE CLASSIFICATION & NAME PROFILES (UNIVERSAL FALLBACK)
	-- ========================================================================
	local STRICT_PASSIVE_WORDS = {
		"idle", "walk", "run", "sprint", "jump", "fall", "climb", "swim", "sit",
		"stance", "death", "fidget", "equip", "unequip", "sheathe", "unsheathe",
		"reload", "stagger", "hitreact", "hit_react", "sleep", "dormant", "flinch",
		"emote", "dance", "craft", "ragdoll", "knockdown", "getup", "respawn",
		"guardbreak", "guard_break", "roll", "dashforwards", "dashleft", "dashright",
		"dashback", "swordblock", "swordidle", "swordwalk", "swordsprint", "sheathedsprint",
	}

	local OFFENSIVE_KEYWORDS = {
		"attack", "slash", "strike", "smash", "crush", "bash", "stab", "thrust",
		"shot", "shoot", "toss", "sweep", "cleave", "slam", "bite", "claw", "punch",
		"kick", "stomp", "barrage", "burst", "beam", "rain", "spray", "breath",
		"gust", "lunge", "pounce", "charge", "combo", "skill", "critical", "crit",
		"aerial", "tornado", "counter", "fatal", "uppercut", "shatter", "volley",
		"blast", "reap", "clamp", "dive", "spit", "swing", "pierce", "whirl",
		"quake", "flurry", "grab", "execute", "headbutt", "jab", "hit", "leap",
		"cut", "edge", "arc", "rush", "tempest", "eclipse", "starburst",
	}

	local function isPassiveAnimName(name)
		local lower = tostring(name or ""):lower()
		if lower == "" then return false end
		for _, w in ipairs(STRICT_PASSIVE_WORDS) do
			if lower:find(w, 1, true) then return true end
		end
		for _, w in ipairs(OFFENSIVE_KEYWORDS) do
			if lower:find(w, 1, true) then return false end
		end
		if lower:find("block", 1, true) or lower:find("clash", 1, true) then
			return true
		end
		return false
	end
	PE.isPassiveAnimName = isPassiveAnimName

	local SKILL_NAME_PROFILES = {
		{ words = { "barrage", "flurry", "stream", "eclipse", "octave", "rapid", "multi", "combo" }, atFracs = { 0.25, 0.50, 0.75 }, range = 9.5, width = 9, multiHit = true },
		{ words = { "leap", "jump", "slam", "drop", "smash", "breaker", "heavy" }, atFracs = { 0.52 }, range = 13, width = 11, unblockable = false },
		{ words = { "crit", "decapitat", "fatal", "vorpal", "execution", "pierc" }, atFracs = { 0.48 }, range = 11, width = 7, unblockable = false },
		{ words = { "thrust", "lunge", "rush", "dash", "sting", "linear", "spike" }, atFracs = { 0.40 }, range = 12, width = 6 },
		{ words = { "cleave", "sweep", "horizontal", "cyclone", "whirl", "tempest", "arc" }, atFracs = { 0.44 }, range = 10, width = 12 },
		{ words = { "shot", "shoot", "arrow", "throw", "dart" }, atFracs = { 0.36 }, range = 36, width = 5, isProjectile = true },
	}

	-- ========================================================================
	-- 4. CATALOG BUILDER (LIVE GAME DATA + ANIMATIONS + MOBCLIPS + MOBDATA)
	-- ========================================================================
	local function registerAnimId(rawId, name, category, data)
		local id = extractAnimDigits(rawId)
		if not id or id == "0" then return nil end

		local cleanName = tostring(name or "Anim_" .. id)
		local hits = data and data.hits or {}
		local hasHits = type(hits) == "table" and #hits > 0
		if not hasHits and isPassiveAnimName(cleanName) then
			PE.passiveIds[id] = true
			return nil
		end

		local existing = PE.animDb[id]
		if existing then
			-- AnimData reuses IDs across named clips with different marker sets.
			if category == "AnimData" and existing.verified and hasHits and existing.name ~= cleanName then
				existing.variants = existing.variants or { [existing.name] = existing.hits }
				existing.variants[cleanName] = hits
			end
			if hasHits and not existing.verified then
				existing.hits = hits
				existing.start = data.start or existing.start
				existing.finish = data.finish or existing.finish
				existing.verified = true
			end
			return existing
		end

		local entry = {
			id          = id,
			name        = cleanName,
			category    = category or "Anim",
			start       = (data and data.start) or 0,
			finish      = (data and data.finish) or 0,
			hits        = hasHits and hits or {},
			range       = (data and data.range) or 9.5,
			width       = (data and data.width) or 8.5,
			unblockable = (data and data.unblockable) == true,
			verified    = hasHits,
		}
		PE.animDb[id] = entry
		PE.catalogCount = PE.catalogCount + 1
		return entry
	end

	function PE.buildCatalog()
		PE.loadCalibrations()

		-- A. ReplicatedStorage.Shared.AnimData (28 verified clips)
		local animData = LS.shared("AnimData")
		if type(animData) == "table" then
			for clipName, clip in pairs(animData) do
				if type(clip) == "table" and clip.id then
					registerAnimId(clip.id, clipName, "AnimData", {
						start  = tonumber(clip.start) or 0,
						finish = tonumber(clip.finish) or 0,
						hits   = type(clip.hits) == "table" and clip.hits or {},
					})
				end
			end
		end

		-- RangedData, MemoryArts & RockArc tracks have no victim impact marker on Animator (handled via RangedEvent / MemoryToolEvent / Action).
		local ranged = LS.shared("RangedData")
		if ranged and ranged.Tools then
			for _, weapon in pairs(ranged.Tools) do
				for _, id in pairs(weapon.anims or {}) do
					local d = extractAnimDigits(id)
					if d then PE.passiveIds[d] = true end
					PE.passiveIds[tostring(id)] = true
				end
			end
		end
		local memArts = LS.shared("MemoryArts")
		if type(memArts) == "table" then
			for _, spec in pairs(memArts) do
				if type(spec) == "table" then
					for k, v in pairs(spec) do
						if type(k) == "string" and k:find("ANIM", 1, true) and (type(v) == "string" or type(v) == "number") then
							local d = extractAnimDigits(v)
							if d then PE.passiveIds[d] = true end
						end
					end
				end
			end
		end
		local rockArc = LS.shared("RockArc")
		if type(rockArc) == "table" then
			for k, v in pairs(rockArc) do
				if type(k) == "string" and k:find("ANIM", 1, true) and (type(v) == "string" or type(v) == "number") then
					local d = extractAnimDigits(v)
					if d then PE.passiveIds[d] = true end
				end
			end
		end

		-- B. ReplicatedStorage.Shared.SkillData (57 skills)
		local skillData = LS.shared("SkillData")
		if type(skillData) == "table" then
			for skillKey, sk in pairs(skillData) do
				if type(sk) == "table" then
					local sid = tostring(sk.id or skillKey)
					local wu = tonumber(sk.windup) or 0.5
					local mot = tonumber(sk.motion) or 0.3
					local hitList = {}
					local leapCfg = type(sk.leap) == "table" and sk.leap or nil
					local defaultRng = leapCfg and (tonumber(leapCfg.radius) or 10) or 8
					local maxRng, maxWid = defaultRng, defaultRng
					if type(sk.hits) == "table" then
						for _, h in ipairs(sk.hits) do
							if type(h) == "table" and type(h.at) == "number" then
								local hr = tonumber(h.range)
								local hw = tonumber(h.width)
								if not hr or hr <= 0 then hr = defaultRng end
								if not hw or hw <= 0 then hw = defaultRng end
								maxRng = math.max(maxRng, hr)
								maxWid = math.max(maxWid, hw)
								hitList[#hitList + 1] = {
									at    = h.at,
									range = hr,
									width = hw,
									area  = tonumber(h.area),
									bolt  = h.bolt,
									ring  = h.ring,
									line  = h.line,
									art   = h.art,
									cutAt = tonumber(h.cutAt),
								}
							end
						end
					end
					if #hitList == 0 and sk.hits == nil then
						hitList[1] = { at = math.max(mot * 0.5, 0.1), range = maxRng, width = maxWid }
					end
					local dashReach = 0
					local dashThrough = false
					if type(sk.dash) == "table" then
						dashReach = (tonumber(sk.dash.speed) or 0) * (tonumber(sk.dash.duration) or 0)
						dashThrough = (sk.dash.through == true)
					end
					if type(sk.dashes) == "table" then
						local multiReach = 0
						for _, d in ipairs(sk.dashes) do
							if type(d) == "table" then
								multiReach = multiReach + (tonumber(d.speed) or 0) * (tonumber(d.duration) or 0)
								if d.through == true then dashThrough = true end
							end
						end
						if multiReach > dashReach then
							dashReach = multiReach
						end
					end
					-- Clipped skill animations (clips.windup / clips.attack) are driven by Action/SkillMotion; mark passive on Animator
					if type(sk.clips) == "table" then
						for _, clipVal in pairs(sk.clips) do
							local cid = (type(clipVal) == "table" and clipVal.id) or clipVal
							if type(cid) == "string" or type(cid) == "number" then
								local d = extractAnimDigits(cid)
								if d then PE.passiveIds[d] = true end
							end
						end
					end
					-- SkillParts grab skills (e.g. NeriusSkewer: parts="Skewer", grab={range=7,width=6}, MemoryArts.Skewer.GRAB_AT=1.45, TELL="unblockable")
					local artSpec = (type(sk.parts) == "string" and type(memArts) == "table") and memArts[sk.parts] or nil
					local grabTbl = type(sk.grab) == "table" and sk.grab or nil
					local isGrabSkill = (type(artSpec) == "table" and grabTbl ~= nil and type(artSpec.GRAB_AT) == "number")
					PE.skillById[sid] = {
						id              = sid,
						name            = tostring(sk.name or sid),
						weapon          = sk.weapon,
						windup          = wu,
						motion          = mot,
						postDelay       = tonumber(sk.postDelay) or 0.4,
						hits            = hitList,
						range           = maxRng,
						width           = maxWid,
						leap            = sk.leap ~= nil,
						leapCfg         = leapCfg,
						spin            = sk.spin ~= nil,
						reaim           = sk.reaim == true,
						dashReach       = dashReach,
						dashThrough     = dashThrough,
						isGrabSkill     = isGrabSkill,
						grabAt          = isGrabSkill and tonumber(artSpec.GRAB_AT) or nil,
						grabRange       = isGrabSkill and (tonumber(grabTbl.range) or 7) or nil,
						grabWidth       = isGrabSkill and (tonumber(grabTbl.width) or 6) or nil,
						grabUnblockable = isGrabSkill and (artSpec.TELL == "unblockable" or sk.unblockable == true) or false,
						raw             = sk,
						unblockable     = sk.unblockable == true,
						tell            = sk.tell,
					}
					-- Also register any Animation objects / anim keys inside SkillData
					if type(sk.anims) == "table" and type(animData) == "table" then
						for _, aName in ipairs(sk.anims) do
							local ad = animData[aName]
							if type(ad) == "table" and ad.id then
								registerAnimId(ad.id, sid .. ":" .. tostring(aName), "Skill", {
									start  = ad.start,
									finish = ad.finish,
									hits   = ad.hits,
									range  = maxRng,
									width  = maxWid,
									unblockable = PE.skillById[sid].unblockable,
								})
							end
						end
					end
				end
			end
		end

		-- C. ReplicatedStorage.Animations & KeyframeSequences
		local animFolder = ReplicatedStorage:FindFirstChild("Animations")
		if animFolder then
			for _, desc in ipairs(animFolder:GetDescendants()) do
				if desc:IsA("Animation") then
					registerAnimId(desc.AnimationId, desc.Name, "RS_Animations", nil)
				end
			end
		end

		-- D. ReplicatedStorage.Shared.MobClips (251 procedural clips across 32+ templates)
		local mobClips = LS.shared("MobClips")
		PE.clipTemplates = mobClips and mobClips.templates
		if type(mobClips) == "table" and type(mobClips.templates) == "table" then
			for mobId, tmpl in pairs(mobClips.templates) do
				if type(tmpl) == "table" and type(tmpl.clips) == "table" then
					local map = {}
					for clipName, c in pairs(tmpl.clips) do
						if type(c) == "table" then
							map[clipName] = {
								windup = tonumber(c.windup) or 0,
								impact = type(c.impact) == "table" and c.impact or nil,
								length = tonumber(c.length) or 1.5,
							}
							PE.mobClipCount = PE.mobClipCount + 1
						end
					end
					PE.mobClipDb[mobId] = map
				end
			end
		end

		-- E. ReplicatedStorage.Shared.MobData (88 actors / 442 entries — phase-scoped so finalPhase never overwrites P1!)
		local mobData = LS.shared("MobData")
		if type(mobData) == "table" then
			for mobId, m in pairs(mobData) do
				if type(m) == "table" then
					local baseAtks = {}
					local phaseAtks = {}
					local finalAtks = {}
					local function ingestList(tbl, destMap, phase)
						if type(tbl) ~= "table" then return end
						for _, a in pairs(tbl) do
							if type(a) == "table" and type(a.id) == "string" then
								local tell = a.tell
								local kind = tostring(a.kind or "melee")
								-- BestiaryWindow:1607-1610: tell is display metadata only.
								--   jumpOnly    : MUST jump (cannot parry or dodge)
								--   isDeathblow : MUST parry (cannot dodge)
								--   unparryable : parryable == false -> MUST dodge (cannot parry/block)
								--   unblockable : breaks plain block, STILL parryable unless unparryable or jumpOnly
								local isJumpOnly    = a.jumpOnly == true
								local isDeathblow   = a.deathblow ~= nil
								local isUnparryable = (a.parryable == false)
								local isDodgeable   = (not isJumpOnly) and (a.dodgeable ~= false) and (not isDeathblow)
								local isUnblockable = not isDeathblow and (a.unblockable == true or isUnparryable or kind == "aoe" or kind == "leap")
								local rng = tonumber(a.range) or tonumber(a.maxRange) or tonumber(a.radius) or 10
								local wid = tonumber(a.width) or (tonumber(a.radius) and tonumber(a.radius) * 2) or 8
								local rad = tonumber(a.radius)
								local hitCount = type(a.hits) == "number" and a.hits or (type(a.hits) == "table" and #a.hits) or 1
								local dmg = tonumber(a.damage) or 0
								local hasHazard = (a.bind ~= nil) or (a.feint ~= nil) or (type(a.lifeRings) == "table")
									or (type(a.breath) == "table")
									or (a.id == "LastStand" and type(m.lastStand) == "table")
								local nonDamaging = (dmg <= 0 and not hasHazard) or ((kind == "call" or kind == "stalks") and not hasHazard)
								local atLeftVal  = (type(a.at) == "table" and tonumber(a.at.left)) or tonumber(a.left) or 0
								local atAheadVal = (type(a.at) == "table" and tonumber(a.at.ahead)) or tonumber(a.ahead) or 0
								destMap[a.id] = {
									id             = a.id,
									model          = m.model or mobId,
									phase          = phase,
									kind           = kind,
									damage         = dmg,
									nonDamaging    = nonDamaging,
									telegraph      = tonumber(a.telegraph) or 0.7,
									duration       = tonumber(a.duration) or 0,
									interval       = tonumber(a.interval) or 0.3,
									speed          = tonumber(a.speed) or 0,
									walk           = tonumber(a.walk) or 0,
									defScale       = tonumber(m.scale) or 1,
									hipHeight      = tonumber(m.hipHeight) or 0,
									parryProof     = m.parryProof == true,
									hits           = hitCount,
									hitsTable      = type(a.hits) == "table" and a.hits or nil,
									blows          = type(a.blows) == "table" and a.blows or nil,
									tell           = tell,
									parryable      = (not isJumpOnly) and (not isUnparryable),
									unparryable    = isUnparryable,
									dodgeable      = isDodgeable,
									unblockable    = isUnblockable,
									preferDodge    = isUnparryable,
									jumpOnly       = isJumpOnly,
									isDeathblow    = isDeathblow,
									storm          = type(a.storm) == "table" and a.storm or nil,
									relentless     = a.relentless == true,
									relentlessFree = tonumber(a.relentlessFree) or nil,
									noAutoParry    = a.noAutoParry == true,
									anyFacing      = a.anyFacing == true,
									feint          = a.feint ~= nil,
									feintTarget    = type(a.feint) == "string" and a.feint or nil,
									range          = rng,
									width          = wid,
									radius         = rad,
									near           = tonumber(a.near) or 0,
									behind         = a.behind == true,
									atTarget       = a.atTarget == true,
									deathblow      = tonumber(a.deathblow) or nil,
									hold           = tonumber(a.hold) or 0,
									recover        = tonumber(a.recover),   -- nil = not in MobData (kept distinct from 0)
									cooldown       = tonumber(a.cooldown),
									weight         = tonumber(a.weight),
									quick          = tonumber(a.quick),
									followUp       = a.followUp == true,
									maxRange       = tonumber(a.maxRange),
									runSpeed       = (phase == "finalPhase" and type(m.boss) == "table" and type(m.boss.finalPhase) == "table"
										and tonumber(m.boss.finalPhase.runSpeed)) or tonumber(m.runSpeed),
									first          = tonumber(a.first) or 0,
									perch          = tonumber(a.perch) or 0,
									diveTime       = tonumber(a.diveTime) or 0,
									hop            = tonumber(a.hop) or 0,
									kicks          = type(a.kicks) == "table" and a.kicks or nil,
									withdraw       = type(a.withdraw) == "table" and a.withdraw or nil,
									top            = tonumber(a.top) or 0,
									swing          = type(a.swing) == "table" and a.swing or nil,
									clipAs         = a.clipAs,
									pace           = (tonumber(a.pace) and tonumber(a.pace) > 0) and tonumber(a.pace) or 1,
									autoParry      = tonumber(a.autoParry) or nil,
									lateGrace      = tonumber(a.lateGrace) or 0,
									atLeft         = atLeftVal,
									atAhead        = atAheadVal,
									blowAt         = type(a.at) == "number" and a.at or nil,
									whirl          = type(a.whirl) == "table" and a.whirl or nil,
									vines          = type(a.vines) == "table" and a.vines or nil,
									hammer         = type(a.hammer) == "table" and a.hammer or nil,
									tempest        = type(a.tempest) == "table" and a.tempest or nil,
									rings          = type(a.rings) == "table" and a.rings or nil,
									snore          = type(a.snore) == "table" and a.snore or nil,
									roll           = type(a.roll) == "table" and a.roll or nil,
									lob            = type(a.lob) == "table" and a.lob or nil,
									beats          = type(a.beats) == "table" and a.beats or nil,
									detonate       = type(a.detonate) == "table" and a.detonate or nil,
									lunge          = type(a.lunge) == "table" and a.lunge or nil,
									brand          = type(a.brand) == "table" and a.brand or nil,
									skewer         = type(a.skewer) == "table" and a.skewer or nil,
									stalks         = type(a.stalks) == "table" and a.stalks or nil,
									lifeRings      = type(a.lifeRings) == "table" and a.lifeRings or nil,
									paralyse       = type(a.paralyse) == "table" and a.paralyse or nil,
									roof           = type(a.roof) == "table" and a.roof or nil,
									ensnare        = type(a.ensnare) == "table" and a.ensnare or nil,
									growth         = type(a.growth) == "table" and a.growth or nil,
									wave           = type(a.wave) == "table" and a.wave or nil,
									combo          = type(a.combo) == "table" and a.combo or nil,
									followup       = type(a.followup) == "table" and a.followup or nil,
									sweep          = type(a.sweep) == "table" and a.sweep or nil,
									maul           = type(a.maul) == "table" and a.maul or nil,
									stomps         = type(a.stomps) == "table" and a.stomps or nil,
									toss           = type(a.toss) == "table" and a.toss or nil,
									breath         = type(a.breath) == "table" and a.breath or nil,
									gust           = type(a.gust) == "table" and a.gust or nil,
									grasp          = type(a.grasp) == "table" and a.grasp or nil,
									icicles        = type(a.icicles) == "table" and a.icicles or nil,
									lastStand      = (a.id == "LastStand" and type(m.lastStand) == "table") and m.lastStand or nil,
								}
								PE.mobAtkCount = PE.mobAtkCount + 1
							end
						end
					end
					ingestList(m.attacks, baseAtks, "base")
					if type(m.phase) == "table" then ingestList(m.phase.attacks, phaseAtks, "phase") end
					if type(m.boss) == "table" and type(m.boss.flood) == "table" then
						ingestList(m.boss.flood.attacks, phaseAtks, "flood")
					end
					if type(m.boss) == "table" and type(m.boss.finalPhase) == "table" then
						ingestList(m.boss.finalPhase.attacks, finalAtks, "finalPhase")
					end
					-- Add phase-only attack IDs to baseAtks fallback WITHOUT overwriting P1 shared IDs
					for id, entry in pairs(phaseAtks) do
						if baseAtks[id] == nil then baseAtks[id] = entry end
					end
					for id, entry in pairs(finalAtks) do
						if baseAtks[id] == nil then baseAtks[id] = entry end
					end
					PE.mobAttackDb[mobId] = baseAtks
					if next(phaseAtks) ~= nil then PE.mobAttackDbPhase[mobId] = phaseAtks end
					if next(finalAtks) ~= nil then PE.mobAttackDbFinal[mobId] = finalAtks end
				end
			end
		end

		PE.catalogReady = true
	end

	function PE.getMobAttack(mobId, atkId, isFinalPhase)
		if type(mobId) ~= "string" or type(atkId) ~= "string" then return nil end
		if isFinalPhase == true then
			local fm = PE.mobAttackDbFinal[mobId]
			if fm and fm[atkId] then return fm[atkId] end
			local pm = PE.mobAttackDbPhase[mobId]
			if pm and pm[atkId] then return pm[atkId] end
		end
		local bm = PE.mobAttackDb[mobId]
		if bm and bm[atkId] then return bm[atkId] end
		local pm = PE.mobAttackDbPhase[mobId]
		if pm and pm[atkId] then return pm[atkId] end
		local fm = PE.mobAttackDbFinal[mobId]
		if fm and fm[atkId] then return fm[atkId] end
		return nil
	end

	function PE.getMobAttackMap(mobId, isFinalPhase)
		if type(mobId) ~= "string" then return nil end
		if isFinalPhase == true then
			return PE.mobAttackDbFinal[mobId] or PE.mobAttackDbPhase[mobId] or PE.mobAttackDb[mobId]
		end
		return PE.mobAttackDb[mobId]
	end

	-- Seconds from `now` until a mob could land its next hit, given its last attack (pure: no game calls apart from the DB lookup).
	-- hist = { lastAtk = attackId, lastEndAt = clock the last hit landed, [attackId] = clock that attack last started }.
	-- Returns nil for a mob that is not in the DB. Estimates run early on purpose (a hit that comes later than this costs us nothing).
	-- dist (optional): studs between the mob and us. An attack then also waits for the mob to run into its maxRange
	-- (MobData runSpeed); an attack without maxRange or runSpeed is treated as reaching us at once.
	-- Not modelled: leap/charge travel time after the telegraph, phase changes.
	function PE.earliestNextHit(mobId, isFinalPhase, hist, now, dist)
		local map = PE.getMobAttackMap(mobId, isFinalPhase)
		if type(map) ~= "table" or next(map) == nil then return nil end
		hist = hist or {}
		local last = hist.lastAtk and map[hist.lastAtk] or nil
		local readyAt = now
		if type(hist.lastEndAt) == "number" then
			readyAt = math.max(now, hist.lastEndAt + ((last and last.recover) or 0))
		end
		local best = math.huge
		for id, a in pairs(map) do
			if (a.weight == nil or a.weight > 0) and not a.followUp and not a.nonDamaging then
				local avail = readyAt
				local startedAt = hist[id]
				if type(startedAt) == "number" and a.cooldown then
					avail = math.max(avail, startedAt + a.cooldown)
				end
				if type(dist) == "number" and a.maxRange and a.runSpeed and a.runSpeed > 0 and dist > a.maxRange then
					avail = math.max(avail, now + (dist - a.maxRange) / a.runSpeed)
				end
				local hitAt = avail + (a.telegraph or 0.7) + (a.hold or 0)
				if hitAt < best then best = hitAt end
			end
		end
		-- A combo can chain its next blow straight after the last one lands (AxeChop -> AxeChopAgain after gap + quick).
		if last and type(last.combo) == "table" and type(hist.lastEndAt) == "number" and type(last.combo.next) == "table" then
			local gap = tonumber(last.combo.gap) or 0.3
			for _, nid in ipairs(last.combo.next) do
				local n = map[nid]
				if n then
					local hitAt = hist.lastEndAt + gap + (n.quick or n.telegraph or 0.7) + (n.hold or 0)
					if hitAt < best then best = hitAt end
				end
			end
		end
		if best == math.huge then return nil end
		return math.max(0, best - now)
	end

	-- Remembers when a mob's attack started and when it lands, for PE.earliestNextHit.
	PE.attackHist = setmetatable({}, { __mode = "k" })
	function PE.noteAttackStart(handle, mobId, attackId, startAt, hitAt)
		if typeof(handle) ~= "Instance" or type(attackId) ~= "string" then return end
		local h = PE.attackHist[handle]
		if not h then
			h = {}
			PE.attackHist[handle] = h
		end
		h[attackId] = startAt
		h.lastAtk = attackId
		h.lastEndAt = hitAt
		h.mobId = mobId
	end

	-- ========================================================================
	-- 5. UNIVERSAL ANIMATION ID TIMING RESOLVER (KNOWN + LEARNED + ANY UNSEEN ID)
	-- ========================================================================
	function PE.resolveAnimTrack(track, actor)
		if not track or not track.Animation then return nil end
		local rawId = track.Animation.AnimationId
		local id = extractAnimDigits(rawId)
		if not id or id == "0" then return nil end
		if PE.passiveIds[id] then return nil end

		local animName = (track.Name ~= "" and track.Name ~= "Animation") and track.Name or track.Animation.Name
		local entry = PE.animDb[id]

		-- Filter out locomotion/idle/looped animations unless explicitly verified in AnimData
		if not entry or not entry.verified then
			if track.Looped == true then return nil end
			local prio = track.Priority
			if prio == Enum.AnimationPriority.Core
				or prio == Enum.AnimationPriority.Idle
				or prio == Enum.AnimationPriority.Movement
			then
				return nil
			end
		end

		-- If not in verified AnimData, filter passive names
		if not entry and isPassiveAnimName(animName) then
			PE.passiveIds[id] = true
			return nil
		end

		local speed = math.max(math.abs(tonumber(track.Speed) or 1), 0.25)
		local len = tonumber(track.Length) or 0
		if len <= 0.05 and entry and entry.finish > 0 then
			len = entry.finish
		end
		if len <= 0.05 then
			local lRec = PE.learned[id]
			len = (lRec and lRec.lastLen) or 1.0
		end

		local pos = tonumber(track.TimePosition) or 0
		local bias = 0 -- the learned error is added once, in enqueueThreat (PE.Learn)

		local hitTimes = {}
		local range, width, unblockable, sourceKind = 9.5, 8.5, false, "UNIVERSAL_DYNAMIC"

		if entry and entry.verified and #entry.hits > 0 then
			sourceKind = "ANIMDATA_VERIFIED"
			range = entry.range or 9.5
			width = entry.width or 8.5
			unblockable = entry.unblockable == true
			local markers = entry.hits
			if entry.variants then
				markers = entry.variants[animName]
				if not markers then return nil, "Ambiguous animation ID" end
			end
			for _, hAt in ipairs(markers) do
				local rem = (hAt - pos) / speed + bias
				if rem > -0.05 then
					hitTimes[#hitTimes + 1] = math.max(rem, 0.01)
				end
			end
		else
			-- Never run unverified heuristic fallbacks (NAME_PROFILE / UNIVERSAL_FALLBACK) on real Player characters!
			-- 100% of player combat attacks replicate via CombatEvent / RangedEvent / MemoryToolEvent / InventoryEvent;
			-- player Animator tracks are windup clips, potions, emotes, resting, or locomotion that would otherwise bait early parries.
			if typeof(actor) == "Instance" and actor:IsA("Model") and Players and type(Players.GetPlayerFromCharacter) == "function" and Players:GetPlayerFromCharacter(actor) ~= nil then
				return nil
			end
			-- Try name profile match for unseen IDs
			local lower = tostring(animName or ""):lower()
			local matchedProf = nil
			for _, prof in ipairs(SKILL_NAME_PROFILES) do
				for _, w in ipairs(prof.words) do
					if lower:find(w, 1, true) then
						matchedProf = prof
						break
					end
				end
				if matchedProf then break end
			end

			if matchedProf then
				sourceKind = "NAME_PROFILE"
				range = matchedProf.range or 10
				width = matchedProf.width or 8.5
				unblockable = matchedProf.unblockable == true
				for _, frac in ipairs(matchedProf.atFracs) do
					local hAt = len * frac
					local rem = (hAt - pos) / speed + bias
					if rem > -0.05 then
						hitTimes[#hitTimes + 1] = math.max(rem, 0.01)
					end
				end
			elseif S.parry.supportAllAnims then
				-- Universal fallback for ANY unknown AnimationId
				sourceKind = lRec and "LEARNED_ANIM" or "UNIVERSAL_FALLBACK"
				local targetFrac = 0.42
				local hAt = math.clamp(len * targetFrac, 0.14, 1.45)
				local rem = (hAt - pos) / speed + bias
				if rem > -0.05 then
					hitTimes[1] = math.max(rem, 0.01)
				end
			end
		end

		if #hitTimes == 0 then return nil end

		return {
			animId      = id,
			animName    = tostring(animName or ("Anim_" .. id)),
			sourceKind  = sourceKind,
			hitETAs     = hitTimes,
			length      = len,
			speed       = speed,
			range       = range,
			width       = width,
			unblockable = unblockable,
		}
	end

	-- ========================================================================
	-- 6. UNIVERSAL ANIMATOR HOOK (PLAYERS, FIGHTERS, CLIENTMOBS, WORKSPACE)
	-- ========================================================================
	local function bindAnimator(animator, actor)
		if not animator or PE.boundAnimators[animator] then return end
		PE.boundAnimators[animator] = true
		regConn(animator.AnimationPlayed:Connect(function(track)
			if not isAliveEpoch() or not S.parry.enabled or not S.parry.supportAllAnims then return end
			if not actor or not actor.Parent then return end
			if actor == ClientCtx.getChar() then return end
			if type(PE.onAnimPlay) == "function" then
				pcall(PE.onAnimPlay, track, actor)
			end
		end))
	end

	local function watchActorModel(model)
		if not model or not model:IsA("Model") then return end
		if model == ClientCtx.getChar() then return end
		local hum = model:FindFirstChildOfClass("Humanoid")
		local anim = (hum and hum:FindFirstChildOfClass("Animator")) or model:FindFirstChildOfClass("Animator")
		if anim then
			bindAnimator(anim, model)
		end
		regConn(model.DescendantAdded:Connect(function(desc)
			if not isAliveEpoch() then return end
			if desc:IsA("Animator") then
				bindAnimator(desc, model)
			end
		end))
	end

	function PE.initAnimatorWatchers()
		for _, p in ipairs(Players:GetPlayers()) do
			if p ~= game:GetService("Players").LocalPlayer then
				if p.Character then watchActorModel(p.Character) end
				regConn(p.CharacterAdded:Connect(function(ch)
					if isAliveEpoch() then watchActorModel(ch) end
				end))
			end
		end
		regConn(Players.PlayerAdded:Connect(function(p)
			if p ~= game:GetService("Players").LocalPlayer then
				regConn(p.CharacterAdded:Connect(function(ch)
					if isAliveEpoch() then watchActorModel(ch) end
				end))
			end
		end))

		for _, folderName in ipairs({ "Fighters", "ClientMobs" }) do
			local f = game:GetService("Workspace"):FindFirstChild(folderName)
			if f then
				for _, ch in ipairs(f:GetChildren()) do
					watchActorModel(ch)
				end
				regConn(f.ChildAdded:Connect(function(ch)
					if isAliveEpoch() then watchActorModel(ch) end
				end))
			end
		end

		-- Catch any other Humanoid/Animator spawned directly in Workspace
		regConn(game:GetService("Workspace").ChildAdded:Connect(function(ch)
			if not isAliveEpoch() then return end
			if ch:IsA("Model") and ch:FindFirstChildOfClass("Humanoid") then
				watchActorModel(ch)
			end
		end))
	end

	PE.buildCatalog()
	PE.initAnimatorWatchers()
	regCleanup(function()
		PE.flushCalibrations(true)
	end)
end)() end
