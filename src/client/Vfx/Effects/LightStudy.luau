-- Demonstrator (experimental): the Light kit (Vfx/Light) in the VFX Lab, to judge the Light study V1. NOT a
-- skill: no ability, no damage, no heal, no range; it only draws from the caster toward the lab target (or
-- ahead, the preset's demoRange). Variants = kit presets:
--   A  light projectile: rays and a ring close on the hand, a fast point with a sharp trail, an exact impact
--   B  light beam: converging rays, a structured beam with travelling arcs and pulses, light thrown back
--   C  light expansion: hard gathering above the ground, a short flash, divergent rays, waves, layered ending
-- ctx: parent, origin (caster root), direction (unit), anchor / targets (the first target is aimed at), model and
--      ignore (left out of the raycasts), preset (from the variant), light (overrides merged over the preset),
--      tier ("Low" | "Medium" | "High"), seed. Not supported: timeScale; ctx.only.
local Light = require(script.Parent.Parent.Light)

local HAND = Vector3.new(0, 0.8, 0) -- studs above the root where A and B leave the caster
local HAND_AHEAD = 1.4

local variants = {}
for _, name in Light.order do
	local preset = Light.preset(name) :: any
	variants[name] = { label = preset.label, preset = name }
end

local A, B, C = Light.preset("A") :: any, Light.preset("B") :: any, Light.preset("C") :: any

return {
	id = "LightStudy",
	name = "Light study (experimental kit)",
	version = "v1",
	element = "Light",
	components = { "Stars", "Rays", "Beam", "Rings", "Sparkles", "Light" }, -- informational: ctx.only is not supported
	phases = {
		{ name = "Gather", at = 0 },
		{ name = "Release", at = A.charge.seconds },
		{ name = "Spread", at = C.gather.seconds },
		{ name = "Fade", at = B.prepare.seconds + B.beam.open + B.beam.hold },
	},
	duration = math.max(Light.duration("A"), Light.duration("B"), Light.duration("C")),
	assets = Light.published(), -- the lab preloads them (Vfx.preload)
	variants = variants,
	supportsTimeScale = false,
	play = function(ctx)
		local direction: Vector3? = ctx.direction
		if typeof(ctx.origin) ~= "Vector3" or typeof(direction) ~= "Vector3" then
			return nil, 0
		end
		local name = ctx.preset or "A"
		local preset = Light.preset(name, ctx.light) :: any
		if not preset then
			return nil, 0
		end
		local origin = if preset.kind == "Expansion" then ctx.origin else ctx.origin + HAND + direction * HAND_AHEAD
		local target: BasePart? = if ctx.targets and typeof(ctx.targets[1]) == "Instance" then ctx.targets[1] else nil
		local aim = if target and typeof(ctx.anchor) == "Vector3" then ctx.anchor elseif target then target.Position else origin + direction * preset.demoRange
		local ignore = {}
		for _, item in { ctx.model, table.unpack(ctx.ignore or {}) } do
			table.insert(ignore, item)
		end
		return Light.play({
			parent = ctx.parent,
			preset = name,
			overrides = ctx.light,
			tier = ctx.tier,
			seed = ctx.seed,
			origin = origin,
			aim = aim,
			target = target,
			ignore = ignore,
		})
	end,
}
