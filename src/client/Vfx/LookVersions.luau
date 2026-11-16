-- Versions of a look. Every folder under Vfx/Looks/<id> has an init.luau that
-- returns LookVersions.resolve(script), and one module per version: v1, v2, ...
-- (Looks/Fireball/v1.luau). Which version the game shows is data, in
-- Config/VfxLooks: never decided here or in the looks.
--
--   local set = LookVersions.resolve(folder)
--   set.id              the look id (folder name: ability id or status id)
--   set.versions        { "v1", "v2", ... } version modules present, in order
--   set.active          the version Config/VfxLooks names (may be missing or unapproved)
--   set.get(version?)   -> look?, versionUsed?
--       no version: what the GAME shows. `active`, unless it is not approved and
--       GameConfig.DevMode is off (or it does not exist): then the newest approved
--       version that exists, with a VFX_LOOK_UNAPPROVED / VFX_LOOK_MISSING warning.
--       explicit version: exactly that one, approved or not (VFX Lab A/B). nil if absent.
--   set.state(version)  -> { exists, active, approved, experimental }
--   set.label(version)  -> "v2 [experimental]", "v1 [active, approved]" (for tools)
-- Version modules are required only when first asked for.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local GameConfig = require(Config:WaitForChild("GameConfig"))
local VfxLooks = require(Config:WaitForChild("VfxLooks"))
local Log = require(Shared:WaitForChild("Log"))

local MODULE = "LookVersions"
local DEFAULT_VERSION = "v1"

local LookVersions = {}

-- 2 for "v2"; nil for anything that is not a version name.
function LookVersions.number(name: any): number?
	if type(name) ~= "string" then
		return nil
	end
	local digits = string.match(name, "^v([1-9]%d*)$")
	return if digits then tonumber(digits) else nil
end

-- True for what resolve() returns (SkillEffects tells a version set from a plain look).
function LookVersions.isSet(value: any): boolean
	return type(value) == "table" and value.isVersionSet == true
end

-- Config/VfxLooks entry of an id, with the defaults for ids it does not list.
function LookVersions.entry(id: string): { active: string, approved: { string } }
	local entry = VfxLooks[id]
	if type(entry) ~= "table" then
		return { active = DEFAULT_VERSION, approved = { DEFAULT_VERSION } }
	end
	return { active = entry.active or DEFAULT_VERSION, approved = entry.approved or {} }
end

function LookVersions.resolve(folder: Instance)
	local id = folder.Name
	local modules: { [string]: ModuleScript } = {}
	local versions: { string } = {}
	for _, child in folder:GetChildren() do
		if child:IsA("ModuleScript") and LookVersions.number(child.Name) then
			modules[child.Name] = child
			table.insert(versions, child.Name)
		end
	end
	table.sort(versions, function(a, b)
		return (LookVersions.number(a) :: number) < (LookVersions.number(b) :: number)
	end)

	local loaded: { [string]: any } = {}
	local warned: { [string]: boolean } = {}
	local set = { isVersionSet = true, id = id, versions = versions, active = LookVersions.entry(id).active }

	local function load(version: string): any
		if loaded[version] == nil then
			local module = modules[version]
			loaded[version] = if module then require(module) else false
		end
		return loaded[version] or nil
	end

	local function isApproved(version: string): boolean
		return table.find(LookVersions.entry(id).approved, version) ~= nil
	end

	-- Newest approved version that exists.
	local function newestApproved(): string?
		for index = #versions, 1, -1 do
			if isApproved(versions[index]) then
				return versions[index]
			end
		end
		return nil
	end

	local function warnOnce(code: string, fields: { [string]: any })
		if not warned[code] then
			warned[code] = true
			Log.warn(code, MODULE, fields)
		end
	end

	function set.state(version: string)
		local entry = LookVersions.entry(id)
		local approved = isApproved(version)
		return { exists = modules[version] ~= nil, active = entry.active == version, approved = approved, experimental = not approved }
	end

	function set.label(version: string): string
		local state = set.state(version)
		local tags = {}
		if state.active then
			table.insert(tags, "active")
		end
		table.insert(tags, if state.approved then "approved" else "experimental")
		if not state.exists then
			table.insert(tags, "missing")
		end
		return `{version} [{table.concat(tags, ", ")}]`
	end

	function set.get(version: string?): (any, string?)
		if version ~= nil then
			local look = load(version)
			return look, if look then version else nil
		end
		local active = LookVersions.entry(id).active
		local chosen: string? = active
		if not modules[active] then
			chosen = newestApproved()
			warnOnce("VFX_LOOK_MISSING", { look = id, active = active, shown = tostring(chosen) })
		elseif not isApproved(active) and not GameConfig.DevMode then
			chosen = newestApproved()
			warnOnce("VFX_LOOK_UNAPPROVED", { look = id, active = active, shown = tostring(chosen) })
		end
		if not chosen then
			return nil, nil
		end
		return load(chosen), chosen
	end

	return set
end

return LookVersions
