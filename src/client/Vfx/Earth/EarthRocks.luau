-- Earth kit: the rock instances and their pool.
-- The rocks are the 7 meshes of assets/Earth/publish/EarthRocks.glb, imported by the owner into
-- ReplicatedStorage.Assets.Vfx.Earth (Library.mesh), with TextureID = EarthRock: one atlas drawn OVER the
-- part's Color (lit top planes, dark undersides, a contour on every plane edge), so the colour comes from
-- the map and the anime planes from the texture. Lava can reuse the meshes with its own atlas.
--
--   Rocks.NAMES                       the 7 meshes
--   Rocks.missing()                   what is not there yet: mesh names and unpublished texture keys
--   Rocks.ready()                     true when nothing is missing; else logs VFX_EARTH_NOT_READY once and
--                                     the kit draws plain silhouettes (Parts): timing and scale only, never art
--   Rocks.take(name, size, color, parent, textureKey?, surface?) -> BasePart   largest dimension = size studs,
--                                     anchored, no collision; textureKey defaults to EarthRock and surface to
--                                     the mesh's own material (both set on every take: Lava shares the pool)
--   Rocks.give(part)                  back to the shared reserve (unparented), destroyed past the cap
--   Rocks.drain()                     destroys the reserve (the driver calls it when the last play ends)
--   Rocks.stats                       created / reused / reserve / reservePeak, for the cost line
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Log = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Log"))
local Library = require(script.Parent.Parent.Library)
local Presets = require(script.Parent.EarthPresets)

local MODULE = "EarthKit"

local Rocks = {}

Rocks.NAMES = { "RockChunk1", "RockChunk2", "RockChunk3", "RockSpike1", "RockSpike2", "RockPillar", "RockSlab" }
Rocks.TEXTURES = { "EarthRock", "EarthDust", "EarthChips", "EarthCrack" }

-- Proportions of the plain silhouettes drawn while a mesh is missing (largest dimension = 1).
local SILHOUETTE = {
	RockChunk1 = Vector3.new(1, 0.7, 0.62),
	RockChunk2 = Vector3.new(1, 0.66, 0.72),
	RockChunk3 = Vector3.new(1, 0.5, 0.7),
	RockSpike1 = Vector3.new(0.42, 1, 0.42),
	RockSpike2 = Vector3.new(0.4, 1, 0.4),
	RockPillar = Vector3.new(0.55, 1, 0.5),
	RockSlab = Vector3.new(1, 0.3, 0.78),
}

Rocks.stats = { created = 0, reused = 0, reserve = 0, reservePeak = 0 }

local templates: { [string]: any } = {}
local free: { [string]: { BasePart } } = {}
local unit: { [BasePart]: Vector3 } = setmetatable({}, { __mode = "k" }) :: any
local kind: { [BasePart]: string } = setmetatable({}, { __mode = "k" }) :: any
local material: { [BasePart]: Enum.Material } = setmetatable({}, { __mode = "k" }) :: any
local warned = false

local function template(name: string): BasePart?
	if templates[name] == nil then
		templates[name] = Library.mesh("Earth", name) or false
	end
	return templates[name] or nil
end

function Rocks.missing(): { string }
	local list = {}
	for _, name in Rocks.NAMES do
		if not template(name) then
			table.insert(list, name)
		end
	end
	for _, key in Library.missing(Rocks.TEXTURES) do
		table.insert(list, key)
	end
	return list
end

function Rocks.ready(): boolean
	local missing = Rocks.missing()
	if #missing == 0 then
		return true
	end
	if not warned then
		warned = true
		Log.warn("VFX_EARTH_NOT_READY", MODULE, {
			missing = table.concat(missing, ", "),
			drawn = "plain silhouettes for missing meshes, no layer for missing textures: not ready for an art review",
		})
	end
	return false
end

local function texture(key: string?): string
	local id, custom = Library.texture(key or "EarthRock")
	return if custom then id else ""
end

function Rocks.take(name: string, size: number, color: Color3, parent: Instance, textureKey: string?, surface: Enum.Material?): BasePart
	local list = free[name]
	local part = list and table.remove(list)
	if part then
		Rocks.stats.reused += 1
		Rocks.stats.reserve -= 1
	else
		local source = template(name)
		local made: BasePart
		if source then
			made = source:Clone()
			unit[made] = source.Size
		else
			made = Instance.new("Part")
			made.Material = Enum.Material.Slate
			made.TopSurface = Enum.SurfaceType.Smooth
			made.BottomSurface = Enum.SurfaceType.Smooth
			unit[made] = SILHOUETTE[name] or Vector3.one
		end
		made.Name = name
		made.Anchored = true
		made.CanCollide = false
		made.CanQuery = false
		made.CanTouch = false
		made.Massless = true
		kind[made] = name
		material[made] = made.Material
		Rocks.stats.created += 1
		part = made
	end
	local base = unit[part] or Vector3.one
	part.Size = base * (size / math.max(base.X, base.Y, base.Z))
	part.Color = color
	part.Material = surface or material[part] or part.Material
	if part:IsA("MeshPart") then
		(part :: any).TextureID = texture(textureKey)
	end
	part.CastShadow = size >= 1.5
	part.Transparency = 0
	part.Parent = parent
	return part
end

function Rocks.give(part: BasePart)
	local name = kind[part]
	if not name then
		part:Destroy()
		return
	end
	local list = free[name]
	if not list then
		list = {}
		free[name] = list
	end
	if #list >= Presets.Budget.reserveMax then
		part:Destroy()
		return
	end
	part.Parent = nil
	table.insert(list, part)
	Rocks.stats.reserve += 1
	Rocks.stats.reservePeak = math.max(Rocks.stats.reservePeak, Rocks.stats.reserve)
end

function Rocks.drain()
	for name, list in free do
		for _, part in list do
			part:Destroy()
		end
		free[name] = nil
	end
	Rocks.stats.reserve = 0
end

return Rocks
