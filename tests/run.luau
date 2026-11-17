-- Test runner. From the project root:
--   .tools\lune\lune.exe run tests/run            every spec
--   .tools\lune\lune.exe run tests/run Arena      specs / tests whose name contains "Arena"
--   .tools\lune\lune.exe run tests/run -v         also list passing tests
-- Exit code 1 if anything fails. How to write specs: docs/TOOLKIT.md.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local roblox = require("@lune/roblox")

local Env = require("./harness/Env")

local SPEC_DIR = "tests/specs"
local BLOCKED_BUDGET = 3600 -- virtual seconds a test body may stay blocked in a yield

local verbose, filter = false, nil
for _, arg in process.args do
	if arg == "-v" or arg == "--verbose" then
		verbose = true
	elseif arg ~= "--" then
		filter = string.lower(arg)
	end
end

local function describe(value: any, depth: number?): string
	if type(value) == "string" then
		return string.format("%q", value)
	elseif type(value) ~= "table" or (depth or 0) > 3 then
		return tostring(value)
	end
	local keys = {}
	for key in value do
		table.insert(keys, key)
	end
	table.sort(keys, function(a, b)
		return tostring(a) < tostring(b)
	end)
	local parts = {}
	for _, key in keys do
		table.insert(parts, `{tostring(key)}={describe(value[key], (depth or 0) + 1)}`)
	end
	return "{" .. table.concat(parts, ", ") .. "}"
end

local function deepEqual(a: any, b: any): boolean
	if type(a) ~= "table" or type(b) ~= "table" then
		return a == b
	end
	for key, value in a do
		if not deepEqual(value, b[key]) then
			return false
		end
	end
	for key in b do
		if a[key] == nil then
			return false
		end
	end
	return true
end

local function fail(message: string)
	error(message, 3)
end

local currentEnvs = {}
local T = {}
-- The same datatypes the modules under test receive.
T.Vector3 = roblox.Vector3
T.CFrame = roblox.CFrame
T.Enum = roblox.Enum
-- Makes a file outside src/ available to env.runFile. Call at spec load time.
T.preload = Env.preload

-- Fresh fake game for this test.
-- T.cloud() + T.env({ cloud = cloud }) twice = two servers sharing clock and DataStores.
T.cloud = Env.newCloud

function T.env(options: { cloud: any }?)
	local env = Env.new(options)
	table.insert(currentEnvs, env)
	return env
end

function T.eq(actual: any, expected: any, label: string?)
	if not deepEqual(actual, expected) then
		fail(`{label or "values differ"}: expected {describe(expected)}, got {describe(actual)}`)
	end
end

function T.ok(value: any, label: string?)
	if not value then
		fail(`{label or "expected a truthy value"}: got {describe(value)}`)
	end
end

function T.no(value: any, label: string?)
	if value then
		fail(`{label or "expected nil/false"}: got {describe(value)}`)
	end
end

function T.near(actual: number, expected: number, tolerance: number, label: string?)
	if type(actual) ~= "number" or math.abs(actual - expected) > tolerance then
		fail(`{label or "numbers differ"}: expected {expected} (±{tolerance}), got {describe(actual)}`)
	end
end

function T.raises(callback: () -> (), label: string?)
	if pcall(callback) then
		fail(label or "expected an error")
	end
end

local tests = {}
function T.test(name: string, body: () -> ())
	table.insert(tests, { name = name, body = body })
end

local function runTest(body: () -> ()): (boolean, string?)
	table.clear(currentEnvs)
	local outcome
	local thread = coroutine.create(function()
		outcome = table.pack(xpcall(body, debug.traceback))
	end)
	coroutine.resume(thread)
	-- The body yielded inside the code under test: let the virtual clock run until it returns.
	local progressed = true
	while coroutine.status(thread) == "suspended" and progressed do
		progressed = false
		for _, env in currentEnvs do
			progressed = env.scheduler:runUntilResumed(thread, BLOCKED_BUDGET) or progressed
		end
	end
	if coroutine.status(thread) == "suspended" then
		return false, `test body still blocked after {BLOCKED_BUDGET} virtual seconds`
	end
	if not outcome[1] then
		return false, tostring(outcome[2])
	end
	for _, env in currentEnvs do
		local errors = env.takeErrors()
		if #errors > 0 then
			return false, "unhandled error in a spawned thread:\n" .. table.concat(errors, "\n")
		end
	end
	return true, nil
end

local files = {}
for _, entry in fs.readDir(SPEC_DIR) do
	if string.match(entry, "%.spec%.luau$") then
		table.insert(files, entry)
	end
end
table.sort(files)

local passed, failed = 0, 0
local startedAt = os.clock()
for _, file in files do
	local specName = string.gsub(file, "%.spec%.luau$", "")
	table.clear(tests)
	local path = SPEC_DIR .. "/" .. file
	local okLoad, loadError = pcall(function()
		luau.load(fs.readFile(path), { debugName = path })()(T)
	end)
	if not okLoad then
		failed += 1
		print(`FAIL {specName}: could not load spec\n     {tostring(loadError)}`)
		continue
	end
	local fileMatches = filter == nil or string.find(string.lower(specName), filter, 1, true) ~= nil
	local filePassed, fileFailed = 0, 0
	local lines = {}
	for _, test in table.clone(tests) do
		if fileMatches or string.find(string.lower(test.name), filter :: string, 1, true) then
			local ok, message = runTest(test.body)
			if ok then
				filePassed += 1
				if verbose then
					table.insert(lines, `  ok   {test.name}`)
				end
			else
				fileFailed += 1
				local indented = string.gsub(message :: string, "\n", "\n       ")
				table.insert(lines, `  FAIL {test.name}\n       {indented}`)
			end
		end
	end
	if filePassed + fileFailed > 0 then
		print(`{if fileFailed > 0 then "FAIL" else "ok  "} {specName} ({filePassed}/{filePassed + fileFailed})`)
		for _, line in lines do
			print(line)
		end
	end
	passed += filePassed
	failed += fileFailed
end

print(string.format("\n%d passed, %d failed (%.1f s)", passed, failed, os.clock() - startedAt))
if failed > 0 or passed == 0 then
	process.exit(1)
end
