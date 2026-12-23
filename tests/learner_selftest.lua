-- Run in game after main.lua. Checks PE.Learn (hit-time learner) with synthetic attackers; changes nothing else.
-- Result: _G.LS_LEARNER_TEST = { pass = n, fail = n, failed = { names } }
local ctx
for _, t in ipairs({ getgenv(), _G, shared }) do
	if type(t) == "table" and rawget(t, "ClientCtx") then ctx = t.ClientCtx end
end
assert(ctx and ctx.PE and ctx.PE.Learn, "run main.lua first")
local L = ctx.PE.Learn
local A, B = {}, {}
local res = { pass = 0, fail = 0, failed = {} }
local function check(name, cond)
	if cond then res.pass += 1 else res.fail += 1; res.failed[#res.failed + 1] = name end
end
local function near(a, b) return math.abs(a - b) < 1e-6 end

L.reset()
for i = 1, 2 do L.predict("K1", A, 100 * i); L.resolve(A, 100 * i + 0.05) end
check("two agreeing samples give a bias", near(L.bias("K1"), 0.05))

L.predict("K2", A, 10); L.resolve(A, 10.02)
L.predict("K2", A, 20); L.resolve(A, 20.20)
check("two disagreeing samples give none", L.bias("K2") == 0)
L.predict("K2", A, 30); L.resolve(A, 30.04)
check("three samples use the median", near(L.bias("K2"), 0.04))

for i = 1, 3 do L.predict("K3", A, 1000 + i * 10); L.resolve(A, 1000 + i * 10 + 0.30) end
check("bias is clamped to 0.12", near(L.bias("K3"), 0.12))

L.predict("K4", A, 2000)
check("another attacker is not matched", L.resolve(B, 2000.05) == nil)
check("a hit far from the prediction is rejected", L.resolve(A, 2001) == nil)

L.reset()
L.predict("K5", A, 3000); L.predict("K6", A, 3000.05)
check("two close predictions are ambiguous", L.resolve(A, 3000.03) == nil)

L.reset()
L.predict("K7", A, 4000)
check("one prediction answers one hit", L.resolve(A, 4000.02) == "K7" and L.resolve(A, 4000.03) == nil)

L.load({ good = { 0.02, 0.03, 0.04 }, bad = { 5, "x", 0 / 0 }, [1] = { 0.01 } })
check("load keeps valid rings", near(L.bias("good"), 0.03))
check("load drops invalid values", L.bias("bad") == 0)

L.reset()
check("reset clears everything", L.count() == 0 and L.accepted == 0)

_G.LS_LEARNER_TEST = res
print(("[LS_LEARNER_TEST] %d pass, %d fail %s"):format(res.pass, res.fail, table.concat(res.failed, "; ")))
