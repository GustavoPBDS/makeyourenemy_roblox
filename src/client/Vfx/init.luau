-- Client VFX registry and player. ONE runtime for every visual effect: Combat.client
-- plays here what the server asks for through CombatFx, and the VFX Lab
-- (tools/vfxlab) plays the same definitions in isolation. Nothing else draws effects.
--
-- One effect = one ModuleScript under Vfx/Effects returning a definition:
--   id                 unique string. A second version of an effect is a new module
--                      with its own id ("Fireball@v2") and `version`; the old one stays.
--   name               text for tools
--   version            string, default "v1"
--   ability            id in Config/Abilities or Config/BossAbilities it belongs to (optional)
--   element            one of Config/Elements (optional; test content has none)
--   phases             { { name = "Cast", at = 0 }, { name = "Impact", at = 0.75 }, ... }
--                      seconds from play, ascending. Informational (capture overlays).
--   duration           seconds after which the effect must have removed everything it made.
--                      play may return a more exact value.
--   components         { "Ball", "Trail", ... } parts that ctx.only can switch off
--   assets             { "rbxassetid://...", ... } textures / meshes it needs (tools preload and check them)
--   variants           { [variantId] = { ...ctx fields } } one definition, several data sets
--                      (boss abilities) or several versions of a look (FireballSkill: one variant
--                      per Looks/<id>/v<n>). `label`, `element` and `version` inside a variant are
--                      shown by tools.
--   supportsTimeScale  true: play honours ctx.timeScale (1 = normal, 2 = twice as fast)
--   play(ctx)          builds the effect. Returns (stop, duration): stop() removes everything
--                      the effect created and may be called more than once or never; duration
--                      in seconds (optional). Every instance goes under ctx.parent.
--
-- Context fields always present: parent (Instance), timeScale (number), only (nil = all
-- components, or { [component] = true }), variant (string or nil). Effect-specific data
-- (origin, direction, model, root, damage, targets...) is documented in each module.
-- A definition that fails validation is reported and left out; a play that errors is
-- reported and returns a finished handle. Playing never raises.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameConfig = require(Shared:WaitForChild("Config"):WaitForChild("GameConfig"))
local Elements = require(Shared.Config:WaitForChild("Elements"))
local Log = require(Shared:WaitForChild("Log"))

local MODULE = "Vfx"
local World = GameConfig.World

export type Handle = {
	id: string,
	variant: string?,
	startedAt: number,
	duration: number?,
	stop: () -> (),
	isDone: () -> boolean,
	failed: boolean,
}

local Vfx = {}
local effects: { [string]: any } = {}
local shipped: { [string]: boolean } = {} -- ids loaded from Vfx/Effects (never unregistered)
local problems: { string } = {} -- definitions refused at load, for tools

local function isList(value: any): boolean
	return type(value) == "table" and #value == 0 and next(value) == nil or (type(value) == "table" and #value > 0)
end

-- Returns nil if the definition is usable, else the reason.
function Vfx.check(def: any): string?
	if type(def) ~= "table" then
		return "definition is not a table"
	end
	if type(def.id) ~= "string" or def.id == "" or string.find(def.id, "/") then
		return "id must be a non-empty string without '/'"
	end
	if type(def.name) ~= "string" or def.name == "" then
		return "name must be a non-empty string"
	end
	if type(def.play) ~= "function" then
		return "play must be a function"
	end
	if def.version ~= nil and type(def.version) ~= "string" then
		return "version must be a string"
	end
	if def.element ~= nil and Elements[def.element] == nil then
		return `unknown element {tostring(def.element)}`
	end
	if def.duration ~= nil and not (type(def.duration) == "number" and def.duration > 0) then
		return "duration must be a positive number"
	end
	if def.phases ~= nil then
		if not isList(def.phases) then
			return "phases must be a list"
		end
		local last = -1
		for _, phase in def.phases do
			if type(phase) ~= "table" or type(phase.name) ~= "string" or type(phase.at) ~= "number" or phase.at < last then
				return "phases must be { name, at } with ascending times"
			end
			last = phase.at
		end
	end
	for _, field in { "components", "assets" } do
		if def[field] ~= nil then
			if not isList(def[field]) then
				return `{field} must be a list of strings`
			end
			for _, item in def[field] do
				if type(item) ~= "string" then
					return `{field} must be a list of strings`
				end
			end
		end
	end
	if def.variants ~= nil then
		if type(def.variants) ~= "table" then
			return "variants must be a table"
		end
		for key, variant in def.variants do
			if type(key) ~= "string" or type(variant) ~= "table" then
				return "variants must map a string id to a table"
			end
			if variant.element ~= nil and Elements[variant.element] == nil then
				return `variant {key}: unknown element {tostring(variant.element)}`
			end
		end
	end
	return nil
end

function Vfx.register(def: any): (boolean, string?)
	local reason = Vfx.check(def)
	if not reason and effects[def.id] then
		reason = `duplicate id {def.id}`
	end
	if reason then
		Log.warn("VFX_REGISTER_REJECTED", MODULE, { effect = type(def) == "table" and tostring(def.id) or "?", reason = reason })
		table.insert(problems, `{type(def) == "table" and tostring(def.id) or "?"}: {reason}`)
		return false, reason
	end
	if def.version == nil then
		def.version = "v1"
	end
	effects[def.id] = def
	return true, nil
end

-- Removes a definition registered at run time (a VFX Lab probe). Shipped effects stay.
function Vfx.unregister(id: string): boolean
	if effects[id] == nil or shipped[id] then
		return false
	end
	effects[id] = nil
	return true
end

function Vfx.get(id: string): any
	return effects[id]
end

-- Every definition, sorted by id.
function Vfx.list(): { any }
	local list = {}
	for _, def in effects do
		table.insert(list, def)
	end
	table.sort(list, function(a, b)
		return a.id < b.id
	end)
	return list
end

-- Everything a tool can play: one entry per definition, or one per variant.
-- key = "id" or "id/variant"; element and label come from the variant when it has them.
function Vfx.entries(): { any }
	local list = {}
	for _, def in Vfx.list() do
		if def.variants then
			local keys = {}
			for key in def.variants do
				table.insert(keys, key)
			end
			table.sort(keys)
			for _, key in keys do
				local variant = def.variants[key]
				table.insert(list, {
					key = def.id .. "/" .. key,
					id = def.id,
					variant = key,
					label = `{def.name} / {variant.label or key}`,
					element = variant.element or def.element,
					ability = variant.ability or def.ability or key,
					version = variant.version or def.version,
					def = def,
				})
			end
		else
			table.insert(list, { key = def.id, id = def.id, variant = nil, label = def.name, element = def.element, ability = def.ability, version = def.version, def = def })
		end
	end
	return list
end

-- Definitions refused at load time (empty when everything is fine).
function Vfx.problems(): { string }
	return table.clone(problems)
end

-- Local-only folder for this client's effects (Workspace.Runtime.Effects).
function Vfx.defaultParent(): Instance
	local runtime = workspace:FindFirstChild(World.RuntimeFolder) or workspace
	local folder = runtime:FindFirstChild(World.EffectsFolder)
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = World.EffectsFolder
		folder.Parent = runtime
	end
	return folder
end

local function finishedHandle(id: string, variant: string?, failed: boolean): Handle
	return {
		id = id,
		variant = variant,
		startedAt = os.clock(),
		duration = 0,
		failed = failed,
		stop = function() end,
		isDone = function()
			return true
		end,
	}
end

-- Plays effect `id` (or `id/variant`) with the given context. Never raises.
function Vfx.play(key: string, context: { [string]: any }?): Handle
	local id, variant = string.match(key, "^([^/]+)/(.+)$")
	if not id then
		id = key
	end
	local def = effects[id]
	if not def then
		Log.warn("VFX_UNKNOWN", MODULE, { effect = tostring(key) })
		return finishedHandle(tostring(key), nil, true)
	end
	local ctx = if context then table.clone(context) else {}
	variant = variant or ctx.variant
	if variant then
		local overrides = def.variants and def.variants[variant]
		if not overrides then
			Log.warn("VFX_UNKNOWN", MODULE, { effect = id, variant = tostring(variant) })
			return finishedHandle(id, variant, true)
		end
		for field, value in overrides do
			if ctx[field] == nil then
				ctx[field] = value
			end
		end
		ctx.variant = variant
	end
	ctx.parent = ctx.parent or Vfx.defaultParent()
	ctx.timeScale = if type(ctx.timeScale) == "number" and ctx.timeScale > 0 then ctx.timeScale else 1

	local ok, stop, duration = pcall(def.play, ctx)
	if not ok then
		Log.warn("VFX_PLAY_FAILED", MODULE, { effect = id, variant = variant, error = tostring(stop) })
		return finishedHandle(id, variant, true)
	end
	if type(duration) ~= "number" then
		-- play returned no duration: the declared one, shortened when the effect honours the scale
		duration = def.duration
		if type(duration) == "number" and def.supportsTimeScale == true then
			duration = duration / ctx.timeScale
		end
	end

	local handle = {
		id = id,
		variant = variant,
		startedAt = os.clock(),
		duration = duration,
		failed = false,
		stopped = false,
		done = false,
	}
	function handle.stop()
		if handle.stopped then
			return
		end
		handle.stopped = true
		handle.done = true
		if type(stop) == "function" then
			local okStop, problem = pcall(stop)
			if not okStop then
				Log.warn("VFX_STOP_FAILED", MODULE, { effect = id, variant = variant, error = tostring(problem) })
			end
		end
	end
	function handle.isDone(): boolean
		if not handle.done and handle.duration and os.clock() - handle.startedAt >= handle.duration then
			handle.done = true
		end
		return handle.done
	end
	return handle :: any
end

-- Fetches the registry `assets` of one effect, or of every registered one (nil), before they are drawn,
-- with limited retries (Vfx/Preload). The VFX Lab calls it at start; returns how many ids were queued.
function Vfx.preload(id: string?): number
	local Preload = require(script.Preload)
	local queued = 0
	for name, def in effects do
		if id == nil or id == name then
			queued += Preload.ids(def.assets or {}, name)
		end
	end
	return queued
end

-- Load every definition shipped with the game.
local folder = script:FindFirstChild("Effects")
if folder then
	local modules = folder:GetChildren()
	table.sort(modules, function(a, b)
		return a.Name < b.Name
	end)
	for _, module in modules do
		if module:IsA("ModuleScript") then
			local ok, def = pcall(require, module)
			if ok then
				if Vfx.register(def) then
					shipped[def.id] = true
				end
			else
				Log.warn("VFX_MODULE_FAILED", MODULE, { module = module.Name, error = tostring(def) })
				table.insert(problems, `{module.Name}: {tostring(def)}`)
			end
		end
	end
end

return Vfx
