-- Entry point for Fluffy (Link Start [BETA]): cache-busted on every run.
local nonce = tostring(os.time()) .. "-" .. tostring(math.random(100000, 999999))
local url = "https://raw.githubusercontent.com/bevankeren/linkstart/refs/heads/main/main.lua?cache=" .. nonce
local source = game:HttpGet(url)
assert(type(source) == "string" and source ~= "", "Fluffy LinkStart download returned no script")
local run, err = loadstring(source, "@Fluffy/linkstart/main.lua")
assert(run, "Fluffy LinkStart compile failed: " .. tostring(err))
return run()
