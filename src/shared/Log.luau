--!strict
-- Central logger. Output: [LEVEL][CODE] module=X key=value ...
-- Identical lines are throttled to avoid flooding the Output.
local GameConfig = require(script.Parent.Config.GameConfig)

local REPEAT_WINDOW = 5 -- seconds

local Log = {}
local lastSeen: { [string]: number } = {}

local function emit(level: string, code: string, module: string, fields: { [string]: any }?, printer: (string) -> ())
	local parts = { `[{level}][{code}] module={module}` }
	if fields then
		local keys = {}
		for key in fields do
			table.insert(keys, key)
		end
		table.sort(keys)
		for _, key in keys do
			table.insert(parts, `{key}={tostring(fields[key])}`)
		end
	end
	local line = table.concat(parts, " ")

	local now = os.clock()
	local last = lastSeen[line]
	if last and now - last < REPEAT_WINDOW then
		return
	end
	lastSeen[line] = now
	printer(line)
end

function Log.debug(code: string, module: string, fields: { [string]: any }?)
	if GameConfig.DevMode then
		emit("DEBUG", code, module, fields, print)
	end
end

function Log.info(code: string, module: string, fields: { [string]: any }?)
	emit("INFO", code, module, fields, print)
end

function Log.warn(code: string, module: string, fields: { [string]: any }?)
	emit("WARN", code, module, fields, warn)
end

function Log.error(code: string, module: string, fields: { [string]: any }?)
	emit("ERROR", code, module, fields, function(line)
		warn(line .. "\n" .. debug.traceback(nil, 3))
	end)
end

return Log
