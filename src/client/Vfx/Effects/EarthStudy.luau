-- Demonstrator (experimental): the Earth kit (Vfx/Earth) in the VFX Lab, study V1. NOT a skill: no ability,
-- damage, hitbox, range or cooldown. Variants = kit presets: A concentrated rock projectile, B rocks rise
-- and come down (ground impact), C wide ground eruption. Art: docs/art-production/earth/STUDY_V1.md.
--
-- ctx: parent, origin (caster root), direction (unit), anchor (point on the target) or targets ({ BasePart },
--      the first is the target), model (the target model: A breaks ON it, so it is left out of the rays),
--      ignore ({ Instance }), caster (Player: the local player's own play is drawn first), preset (from the
--      variant), earth (overrides merged over the preset, e.g. { size = 2.4 }), tier ("Low" | "Medium" |
--      "High"), seed, lod (false = always the tier's full detail, to compare).
-- Not supported: timeScale; ctx.only.
local Players = game:GetService("Players")

local Earth = require(script.Parent.Parent.Earth)

local HAND = Vector3.new(0, 0.6, 0) -- studs above the root where a thrown rock is held
local HAND_AHEAD = 1.6

local variants = {}
local longest = 0
for _, name in Earth.order do
	local preset = Earth.preset(name) :: any
	variants[name] = { label = preset.label, preset = name }
	longest = math.max(longest, Earth.duration(name))
end

return {
	id = "EarthStudy",
	name = "Earth kit (experimental study)",
	version = "v1",
	element = "Earth",
	components = { "Rocks", "Cracks", "Dust", "Chips" }, -- informational: ctx.only is not supported
	phases = {
		{ name = "Formation", at = 0 },
		{ name = "Release", at = 0.3 },
		{ name = "Impact", at = 1.0 },
		{ name = "Dissipate", at = 1.6 },
	},
	duration = longest,
	assets = Earth.published(), -- the lab preloads them
	variants = variants,
	supportsTimeScale = false,
	play = function(ctx)
		local direction: Vector3? = ctx.direction
		if typeof(ctx.origin) ~= "Vector3" or typeof(direction) ~= "Vector3" then
			return nil, 0
		end
		local name = ctx.preset or "B"
		local preset = Earth.preset(name, ctx.earth) :: any
		if not preset then
			return nil, 0
		end
		local hand = ctx.origin + HAND + direction * HAND_AHEAD
		local target: BasePart? = if ctx.targets and typeof(ctx.targets[1]) == "Instance" then ctx.targets[1] else nil
		local aim = if typeof(ctx.anchor) == "Vector3" then ctx.anchor elseif target then target.Position else ctx.origin + direction * preset.demoRange
		if not target and typeof(ctx.anchor) ~= "Vector3" and preset.kind == "Projectile" then
			aim -= Vector3.new(0, 3, 0) -- no target: thrown at the floor at the end of the range
		end
		local ignore = {}
		for _, item in { ctx.model, table.unpack(ctx.ignore or {}) } do
			table.insert(ignore, item)
		end
		return Earth.play({
			parent = ctx.parent,
			preset = name,
			overrides = ctx.earth,
			tier = ctx.tier,
			seed = ctx.seed,
			origin = ctx.origin,
			direction = direction,
			hand = hand,
			aim = aim,
			target = target,
			ignore = ignore,
			own = typeof(ctx.caster) == "Instance" and ctx.caster == Players.LocalPlayer,
			lod = ctx.lod,
		})
	end,
}
