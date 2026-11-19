-- Static scan of src/ (no Studio needed). From the project root:
--   .tools\lune\lune.exe run tools/dev/scan            everything
--   .tools\lune\lune.exe run tools/dev/scan map        module index (lines, requires, public API)
--   .tools\lune\lune.exe run tools/dev/scan remotes    declared remotes vs. where they are used
--   .tools\lune\lune.exe run tools/dev/scan patterns   loops, connections, tasks, logs, risky calls
--   add --quiet to print only problems
-- Exit code 1 when a PROBLEM is found (things that are wrong by the project
-- rules). NOTE lines are facts to review, not errors. See docs/TOOLKIT.md.
local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")

local PROJECT_FILE = "default.project.json"
local SRC = "src"
local LOG_MODULE = "src/shared/Log.luau"

local section, quiet = "all", false
for _, arg in process.args do
	if arg == "--quiet" then
		quiet = true -- only PROBLEM lines and the verdict (used by tools/dev/check)
	else
		section = arg
	end
end
local problems = 0

local say = print
local function print(text: string)
	if not quiet then
		say(text)
	end
end

local function problem(text: string)
	problems += 1
	say("  PROBLEM  " .. text)
end

local function note(text: string)
	print("  note     " .. text)
end

---------------------------------------------------------------- load sources
type File = { path: string, side: string, name: string, lines: { string }, code: { string } }

-- Removes comments and blanks string contents, so patterns only see code.
local function stripLine(line: string, inBlock: boolean): (string, boolean)
	local out = {}
	local index, length = 1, #line
	local quote: string? = nil
	while index <= length do
		local char = string.sub(line, index, index)
		if inBlock then
			local close = string.find(line, "]]", index, true)
			if not close then
				return table.concat(out), true
			end
			index = close + 2
			inBlock = false
		elseif quote then
			if char == "\\" then
				index += 2
			else
				if char == quote then
					quote = nil
					table.insert(out, char)
				end
				index += 1
			end
		elseif char == '"' or char == "'" or char == "`" then
			quote = char
			table.insert(out, char)
			index += 1
		elseif string.sub(line, index, index + 3) == "--[[" then
			inBlock = true
			index += 4
		elseif string.sub(line, index, index + 1) == "--" then
			break
		else
			table.insert(out, char)
			index += 1
		end
	end
	return table.concat(out), inBlock
end

local files: { File } = {}
local function walk(dir: string)
	local entries = fs.readDir(dir)
	table.sort(entries)
	for _, entry in entries do
		local path = dir .. "/" .. entry
		if fs.isDir(path) then
			walk(path)
		elseif string.match(entry, "%.luau?$") then
			local lines = string.split(string.gsub(fs.readFile(path), "\r", ""), "\n")
			if lines[#lines] == "" then
				table.remove(lines)
			end
			local code, inBlock = {}, false
			for index, line in lines do
				code[index], inBlock = stripLine(line, inBlock)
			end
			local side = string.match(path, "^src/(%a+)/") or "?"
			local name = string.gsub(string.gsub(entry, "%.luau?$", ""), "%.(%a+)$", "")
			table.insert(files, { path = path, side = side, name = name, lines = lines, code = code })
		end
	end
end
walk(SRC)

local function eachMatch(file: File, pattern: string, callback: (lineNumber: number, ...string) -> ())
	for lineNumber, code in file.code do
		for a, b, c in string.gmatch(code, pattern) do
			callback(lineNumber, a, b, c)
		end
	end
end

local function count(file: File, pattern: string): number
	local total = 0
	eachMatch(file, pattern, function()
		total += 1
	end)
	return total
end

-- String literals are blanked in `code`, so patterns that need them read the raw line.
local function eachRawMatch(file: File, pattern: string, callback: (lineNumber: number, ...string) -> ())
	for lineNumber, line in file.lines do
		if file.code[lineNumber] ~= "" then
			for a, b, c in string.gmatch(line, pattern) do
				callback(lineNumber, a, b, c)
			end
		end
	end
end

---------------------------------------------------------------- map
local function runMap()
	print("\n== MODULE MAP (side, lines, requires -> public API) ==")
	local byName, requires = {}, {}
	for _, file in files do
		byName[file.name] = file
	end
	for _, file in files do
		local list = {}
		eachMatch(file, "require%(([%w_%.:%(%)\"]-)%)", function(_, target)
			local name = string.match(target, "([%w_]+)%)*$")
			if name and name ~= file.name and not table.find(list, name) then
				table.insert(list, name)
			end
		end)
		-- WaitForChild("X") chains lose the name once strings are blanked: read it raw.
		-- Same rule as above: a module named like the file (Looks/Fireball/v2 requiring
		-- Looks/Burn/v2) is another module of the same name, not a cycle; names are the key here.
		eachRawMatch(file, 'require%(.-WaitForChild%("([%w_]+)"%)%)', function(_, name)
			if name ~= file.name and not table.find(list, name) then
				table.insert(list, name)
			end
		end)
		requires[file.name] = list
	end

	for _, file in files do
		local api = {}
		for _, code in file.code do
			local method = string.match(code, "^function%s+[%w_]+[%.:]([%w_]+)%(")
			if method and string.sub(method, 1, 1) ~= "_" then
				table.insert(api, method)
			end
		end
		print(string.format("%-7s %-22s %4d  requires: %s", file.side, file.name, #file.lines, table.concat(requires[file.name], ", ")))
		if #api > 0 then
			print("          api: " .. table.concat(api, ", "))
		end
	end

	-- Layering: shared must not reach into server/client; client must not require server code.
	for _, file in files do
		for _, name in requires[file.name] do
			local target = byName[name]
			if target and file.side == "shared" and target.side ~= "shared" then
				problem(`{file.path} (shared) requires {target.side} module {name}`)
			elseif target and file.side == "client" and target.side == "server" then
				problem(`{file.path} (client) requires server module {name}`)
			end
		end
	end

	-- Require cycles (a cycle is a runtime error in Roblox).
	local visiting, done = {}, {}
	local function visit(name: string, trail: { string })
		if done[name] or not byName[name] then
			return
		end
		if visiting[name] then
			problem("require cycle: " .. table.concat(trail, " -> ") .. " -> " .. name)
			return
		end
		visiting[name] = true
		table.insert(trail, name)
		for _, dependency in requires[name] do
			visit(dependency, trail)
		end
		table.remove(trail)
		visiting[name] = false
		done[name] = true
	end
	for _, file in files do
		visit(file.name, {})
	end
end

---------------------------------------------------------------- remotes
local function runRemotes()
	print("\n== REMOTES (declared in default.project.json vs. used in src/) ==")
	local project = serde.decode("json", fs.readFile(PROJECT_FILE))
	local declared = {}
	for name, node in project.tree.ReplicatedStorage.Remotes do
		if type(node) == "table" then
			declared[name] = node["$className"]
		end
	end

	local usage, unknown = {}, {}
	for name in declared do
		usage[name] = { server = {}, client = {} }
	end
	for _, file in files do
		local seen = {}
		local function use(lineNumber: number, name: string)
			if declared[name] then
				if not seen[name] and usage[name][file.side] then
					seen[name] = true
					table.insert(usage[name][file.side], file.name)
				end
			else
				unknown[`{file.path}:{lineNumber} uses remote "{name}"`] = true
			end
		end
		eachRawMatch(file, 'Remotes"?%)?:WaitForChild%("([%w_]+)"', use) -- also with a timeout argument
		eachRawMatch(file, 'Remotes"?%)?:FindFirstChild%("([%w_]+)"', use)
		eachMatch(file, "Remotes%.([%w_]+)", use)
	end

	-- Remotes whose client side belongs to another stage or session: a note, not a
	-- problem, until the client uses them (then the entry must be removed).
	local AWAITING_CLIENT = {
		GetDaily = "Phase 3 U-A (Desktop): daily window",
		DailyUpdate = "Phase 3 U-A (Desktop): daily window",
		UseConsumable = "Phase 3 U-A (Desktop): potions",
		ShopAction = "Phase 3 U-A (Desktop): merchant window",
		EconomyEvent = "Phase 3 U-A (Desktop): potion timers and merchant notice",
	}
	local names = {}
	for name in declared do
		table.insert(names, name)
	end
	table.sort(names)
	for _, name in names do
		local where = usage[name]
		print(string.format("  %-14s %-15s server: %-28s client: %s", name, declared[name], table.concat(where.server, ", "), table.concat(where.client, ", ")))
		if #where.server == 0 then
			problem(`remote {name} is declared but never used by the server`)
		end
		if AWAITING_CLIENT[name] then
			if #where.client > 0 then
				problem(`remote {name} is used by the client now: remove it from AWAITING_CLIENT in tools/dev/scan`)
			else
				note(`remote {name} awaits its client: {AWAITING_CLIENT[name]}`)
			end
		elseif #where.client == 0 then
			problem(`remote {name} is declared but never used by the client`)
		end
	end
	for text in unknown do
		problem(text .. " that is not declared in " .. PROJECT_FILE)
	end
	for _, file in files do
		eachMatch(file, "[:%.](InvokeClient)%(", function(lineNumber)
			problem(`{file.path}:{lineNumber} InvokeClient: a client can hang or error the server thread`)
		end)
		eachMatch(file, "[:%.](FireAllClients)%(", function(lineNumber)
			note(`{file.path}:{lineNumber} FireAllClients: goes to every player, in the arena or not`)
		end)
	end
	print("  Validation of each client -> server remote is tested in tests/specs/Remotes.spec.luau.")
end

---------------------------------------------------------------- patterns
local function runPatterns()
	print("\n== PATTERNS ==")
	print("  per file: connects / disconnects, task.spawn+delay+defer, pcall, Instance.new, endless loops")
	for _, file in files do
		local connects, disconnects = count(file, ":Connect%("), count(file, ":Disconnect%(")
		local tasks = count(file, "task%.spawn%(") + count(file, "task%.delay%(") + count(file, "task%.defer%(")
		local pcalls, instances = count(file, "pcall%("), count(file, "Instance%.new%(")
		local loops = count(file, "while%s+true%s+do")
		if connects + tasks + pcalls + instances + loops > 0 then
			print(string.format("  %-7s %-20s connect %2d/%-2d  task %2d  pcall %2d  new %2d  loops %d", file.side, file.name, connects, disconnects, tasks, pcalls, instances, loops))
		end
	end

	for _, file in files do
		local function at(lineNumber: number): string
			return `{file.path}:{lineNumber}`
		end
		eachMatch(file, "(while%s+true%s+do)", function(lineNumber)
			note(`{at(lineNumber)} endless loop: confirm it yields and what stops it`)
		end)
		eachMatch(file, "%.(Heartbeat):Connect", function(lineNumber)
			note(`{at(lineNumber)} runs every frame (Heartbeat): keep the body tiny, disconnect when done`)
		end)
		eachMatch(file, "%.(RenderStepped):Connect", function(lineNumber)
			note(`{at(lineNumber)} runs every frame (RenderStepped)`)
		end)
		eachMatch(file, "(BindToRenderStep)%(", function(lineNumber)
			note(`{at(lineNumber)} runs every frame (BindToRenderStep)`)
		end)
		for _, name in { "wait", "spawn", "delay" } do
			eachMatch(file, "%f[%w_%.]" .. name .. "%(", function(lineNumber)
				problem(`{at(lineNumber)} deprecated global {name}(): use task.{name}`)
			end)
		end
		for _, name in { "loadstring", "getfenv", "setfenv" } do
			eachMatch(file, "%f[%w_%.]" .. name .. "%(", function(lineNumber)
				problem(`{at(lineNumber)} {name} must not be used`)
			end)
		end
		eachMatch(file, "require%(%s*(%d+)%s*%)", function(lineNumber, id)
			problem(`{at(lineNumber)} require by asset id {id}: third-party code runs with full access`)
		end)
		eachMatch(file, "%f[%w_](_G)%.", function(lineNumber)
			note(`{at(lineNumber)} uses _G`)
		end)
		if file.path ~= LOG_MODULE then
			for _, name in { "print", "warn" } do
				eachMatch(file, "%f[%w_%.]" .. name .. "%(", function(lineNumber)
					problem(`{at(lineNumber)} {name}(): use Shared/Log with a stable code`)
				end)
			end
		end
		if file.side == "client" then
			for _, service in { "ServerStorage", "ServerScriptService" } do
				eachRawMatch(file, "(" .. service .. ")", function(lineNumber)
					problem(`{at(lineNumber)} client code references {service}`)
				end)
			end
		end
		for lineNumber, line in file.lines do
			if string.find(line, "TODO", 1, true) or string.find(line, "FIXME", 1, true) or string.find(line, "HACK", 1, true) then
				note(`{at(lineNumber)} {string.gsub(line, "^%s+", "")}`)
			end
		end
	end

	-- Log codes: the stable identifiers diagnostics and reports refer to.
	local codes = {}
	for _, file in files do
		eachRawMatch(file, 'Log%.(%l+)%("([%u%d_]+)"', function(_, level, code)
			codes[code] = codes[code] or { level = level, modules = {} }
			if not table.find(codes[code].modules, file.name) then
				table.insert(codes[code].modules, file.name)
			end
		end)
	end
	local names = {}
	for code in codes do
		table.insert(names, code)
	end
	table.sort(names)
	print("\n  Log codes (" .. #names .. "):")
	for _, code in names do
		print(string.format("    %-5s %-28s %s", codes[code].level, code, table.concat(codes[code].modules, ", ")))
	end

	for _, file in files do
		if file.name == "GameConfig" then
			eachMatch(file, "DevMode%s*=%s*(%l+)", function(lineNumber, value)
				note(`{file.path}:{lineNumber} DevMode = {value} (must be false in a public release: DEBUG logs)`)
			end)
		end
	end
end

if section == "all" or section == "map" then
	runMap()
end
if section == "all" or section == "remotes" then
	runRemotes()
end
if section == "all" or section == "patterns" then
	runPatterns()
end

say(if problems > 0 then `{problems} problem(s) found` else "no problems found")
if problems > 0 then
	process.exit(1)
end
