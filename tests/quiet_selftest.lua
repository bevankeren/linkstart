-- Run in game after main.lua. Checks PE.earliestNextHit (when can a mob land its next hit) with a synthetic mob; changes nothing else.
-- Result: _G.LS_QUIET_TEST = { pass = n, fail = n, failed = { names } }
local ctx
for _, t in ipairs({ getgenv(), _G, shared }) do
	if type(t) == "table" and rawget(t, "ClientCtx") then ctx = t.ClientCtx end
end
assert(ctx and ctx.PE and ctx.PE.earliestNextHit, "run main.lua first")
local PE = ctx.PE
local res = { pass = 0, fail = 0, failed = {} }
local function check(name, cond)
	if cond then res.pass += 1 else res.fail += 1; res.failed[#res.failed + 1] = name end
end
local function near(a, b) return a ~= nil and math.abs(a - b) < 1e-6 end

local function atk(id, t)
	t.id = id
	t.telegraph = t.telegraph or 0.7
	t.hold = t.hold or 0
	return t
end

-- Crag Lizard numbers from MobData (Lunge tele 0.7 rec 0.6 cd 2, TailSpin tele 0.9 rec 0.7 cd 6)
PE.mobAttackDb.__QT_Lizard = {
	Lunge    = atk("Lunge",    { telegraph = 0.7, recover = 0.6, cooldown = 2, weight = 3 }),
	TailSpin = atk("TailSpin", { telegraph = 0.9, recover = 0.7, cooldown = 6, weight = 2 }),
}
-- Illfang AxeChop combo: AxeChop -> AxeChopAgain (gap 0.1, quick 0.55), plus AxeCleave
PE.mobAttackDb.__QT_Boss = {
	AxeChop      = atk("AxeChop",      { telegraph = 0.65, recover = 0.9, cooldown = 9, weight = 2, combo = { gap = 0.1, next = { "AxeChopAgain" } } }),
	AxeChopAgain = atk("AxeChopAgain", { telegraph = 0.55, quick = 0.55, recover = 0.9, cooldown = 0, weight = 0, followUp = true }),
	AxeCleave    = atk("AxeCleave",    { telegraph = 1.5, hold = 0.2, recover = 1.3, cooldown = 4.5, weight = 3 }),
}
PE.mobAttackDb.__QT_FollowOnly = {
	Again = atk("Again", { telegraph = 0.5, weight = 0, followUp = true }),
}

local f = PE.earliestNextHit
check("unknown mob gives nil", f("__QT_Nope", false, nil, 10) == nil)
check("mob with only follow-ups gives nil", f("__QT_FollowOnly", false, nil, 10) == nil)
check("fresh mob: shortest telegraph", near(f("__QT_Lizard", false, nil, 10), 0.7))
check("fresh boss: shortest base telegraph", near(f("__QT_Boss", false, nil, 10), 0.65))

-- Lizard just landed Lunge (started 100, hit 100.7). At 100.8: TailSpin ready at 101.3, hits 102.2 -> 1.4 s away. Lunge is on cooldown until 102.
local h = { lastAtk = "Lunge", lastEndAt = 100.7, Lunge = 100 }
check("lizard after Lunge: TailSpin is next", near(f("__QT_Lizard", false, h, 100.8), 1.4))
-- Same lizard if TailSpin was used 1 s ago: both on cooldown, Lunge available 102 -> hit 102.7
local h2 = { lastAtk = "Lunge", lastEndAt = 100.7, Lunge = 100, TailSpin = 99 }
check("lizard with TailSpin on cooldown: Lunge at 102", near(f("__QT_Lizard", false, h2, 100.8), 1.9))
check("a 1.7 s skill does not fit between lizard attacks", f("__QT_Lizard", false, h, 100.8) < 1.7 + 0.2)

-- Boss after AxeChop (started 200, hit 200.65): the combo can land again at 200.65 + 0.1 + 0.55 = 201.3
local hb = { lastAtk = "AxeChop", lastEndAt = 200.65, AxeChop = 200 }
check("combo blow counts as the next hit", near(f("__QT_Boss", false, hb, 200.7), 0.6))
-- Boss after AxeCleave (no combo): recover 1.3 then the shortest ready attack (AxeChop 0.65) -> hit at 300.7+1.3+0.65
local hc = { lastAtk = "AxeCleave", lastEndAt = 300.7, AxeCleave = 299 }
check("boss after AxeCleave: recover then AxeChop", near(f("__QT_Boss", false, hc, 300.8), 1.85))

check("long after the last attack the mob is ready: shortest telegraph", near(f("__QT_Lizard", false, h, 500), 0.7))

-- Distance: a mob first has to run into maxRange (Crag Lizard: maxRange 7, runSpeed 16)
PE.mobAttackDb.__QT_Runner = {
	Lunge = atk("Lunge", { telegraph = 0.7, recover = 0.6, cooldown = 2, weight = 3, maxRange = 7, runSpeed = 16 }),
}
check("in range: no travel", near(f("__QT_Runner", false, nil, 10, 6), 0.7))
check("39 studs away: 2 s run, then the telegraph", near(f("__QT_Runner", false, nil, 10, 39), 2.7))
check("no distance given: no travel", near(f("__QT_Runner", false, nil, 10), 0.7))
-- A long-range attack (HelmSplitter maxRange 120) still reaches from far away
PE.mobAttackDb.__QT_Far = {
	Cleave = atk("Cleave", { telegraph = 1.5, hold = 0.2, recover = 1.3, cooldown = 4.5, weight = 3, maxRange = 22, runSpeed = 30 }),
	Helm   = atk("Helm",   { telegraph = 1.4, recover = 1.5, cooldown = 20, weight = 1.2, maxRange = 120, runSpeed = 30 }),
}
check("far away: the long-range attack decides", near(f("__QT_Far", false, nil, 10, 85), 1.4))
check("long-range attack on cooldown: melee must run (85-22)/30 = 2.1 s first", near(f("__QT_Far", false, { Helm = 5 }, 10, 85), 2.1 + 1.7))
PE.mobAttackDb.__QT_Runner, PE.mobAttackDb.__QT_Far = nil, nil

-- the PE.attackHist recorder
local part = Instance.new("Part")
PE.noteAttackStart(part, "__QT_Lizard", "Lunge", 50, 50.7)
local rec = PE.attackHist[part]
check("noteAttackStart stores start and hit time", rec and rec.Lunge == 50 and rec.lastAtk == "Lunge" and near(rec.lastEndAt, 50.7))
part:Destroy()

PE.mobAttackDb.__QT_Lizard, PE.mobAttackDb.__QT_Boss, PE.mobAttackDb.__QT_FollowOnly = nil, nil, nil
_G.LS_QUIET_TEST = res
print(("[LS_QUIET_TEST] %d pass, %d fail %s"):format(res.pass, res.fail, table.concat(res.failed, "; ")))
