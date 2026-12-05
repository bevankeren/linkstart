-- Free Edition entry point for Fluffy (Link Start [BETA]): cache-busted on every run.
local nonce = tostring(os.time()) .. "-" .. tostring(math.random(100000, 999999))
local url = "https://raw.githubusercontent.com/bevankeren/linkstart/refs/heads/main/main_free.lua?cache=" .. nonce
local source = game:HttpGet(url)
assert(type(source) == "string" and source ~= "", "Fluffy LinkStart Free download returned no script")
local run, err = loadstring(source, "@Fluffy/linkstart/main_free.lua")
assert(run, "Fluffy LinkStart Free compile failed: " .. tostring(err))
return run()
