-- The regression gate: tests + static scan + rojo build, in one command.
-- From the project root:
--   .tools\lune\lune.exe run tools/dev/check
-- Exit code 0 only if all three pass. Nothing here touches Roblox Studio.
local fs = require("@lune/fs")
local process = require("@lune/process")

local LUNE_CANDIDATES = { ".tools/lune/lune.exe", ".tools/lune/lune", "lune" }
local ROJO_CANDIDATES = { process.env.ROJO, "D:\\rojo\\rojo.exe", "rojo" }
local BUILD_OUTPUT = ".tools/build-check.rbxl" -- throwaway; proves the project file and sources are valid

local function firstUsable(candidates: { any }): string?
	for _, candidate in candidates do
		if candidate and (fs.isFile(candidate) or not string.find(candidate, "[/\\]")) then
			return candidate
		end
	end
	return nil
end

local function run(label: string, program: string?, args: { string }): boolean
	print(`\n######## {label}`)
	if not program then
		print("  not found")
		return false
	end
	local ok, result = pcall(process.exec, program, args, { stdio = "inherit" })
	if not ok then
		print(`  could not run {program}: {tostring(result)}`)
		return false
	end
	return result.ok
end

local lune = firstUsable(LUNE_CANDIDATES)
local results = {
	{ "tests", run("TESTS (tests/run)", lune, { "run", "tests/run" }) },
	{ "scan", run("STATIC SCAN (tools/dev/scan)", lune, { "run", "tools/dev/scan", "--quiet" }) },
	{ "rojo build", run("ROJO BUILD", firstUsable(ROJO_CANDIDATES), { "build", "default.project.json", "-o", BUILD_OUTPUT }) },
}
if fs.isFile(BUILD_OUTPUT) then
	fs.removeFile(BUILD_OUTPUT)
end

print("\n######## SUMMARY")
local failed = false
for _, result in results do
	print(string.format("  %-11s %s", result[1], if result[2] then "PASS" else "FAIL"))
	failed = failed or not result[2]
end
print("  Not covered here: anything that needs Roblox Studio (see docs/TOOLKIT.md).")
if failed then
	process.exit(1)
end
