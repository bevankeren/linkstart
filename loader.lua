-- ============================================================================
-- LOADER — Link Start / Fluffy
-- Fetches main.lua from the repository and executes it.
-- Usage: paste into executor and run. Nothing else required.
-- ============================================================================

local BRANCH   = "main"                              -- "main" = latest, or a commit sha for a pinned build
local REPO     = "bevankeren/linkstart"
local FILE     = "main.lua"
local TIMEOUT  = 30

local URL = string.format(
	"https://raw.githubusercontent.com/%s/%s/%s",
	REPO, BRANCH, FILE
)

-- Cache-bust so a re-run always picks up a fresh build.
local bust = string.format("%d", os.time())

if _G.__LS_LOADING then
	warn("[LinkStart] already loading, aborting duplicate run")
	return
end
_G.__LS_LOADING = true

local function fail(msg)
	_G.__LS_LOADING = false
	warn("[LinkStart] load failed: " .. tostring(msg))
end

local okReq, body = pcall(function()
	return game:HttpGet(URL .. "?t=" .. bust, true)
end)

if not okReq or type(body) ~= "string" or #body < 1000 then
	return fail(okReq and ("short response (" .. tostring(body and #body) .. " bytes)") or body)
end

-- Sanity check: refuse to execute something that is not the bundle.
if not body:find("FLUFFY", 1, true) and not body:find("LINK START", 1, true) then
	return fail("response is not the Link Start bundle")
end

local chunk, compileErr = loadstring(body, "@linkstart/main.lua")
if not chunk then
	return fail("compile error: " .. tostring(compileErr))
end

local okRun, runErr = pcall(chunk)
_G.__LS_LOADING = false

if not okRun then
	return fail("runtime error: " .. tostring(runErr))
end

print(string.format("[LinkStart] loaded %s (%d KB, %s)", BRANCH, math.floor(#body / 1024), bust))
