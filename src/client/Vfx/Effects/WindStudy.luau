-- Demonstrator (experimental): the Wind kit (Vfx/Wind) in the VFX Lab, to judge the Wind library V1. NOT a skill:
-- no ability, no damage, no knockback, no range; it only draws from the caster toward the lab target (or ahead,
-- the preset's demoRange). Variants = kit presets:
--   A  wind blade: a thin crescent opening in 2 drawings, echoes, tip streaks, splits and pressure at the contact
--   B  wind current: a broad band and curved strands winding around it, dragged streaks, a stronger pressure
--   C  vortex: strands and bands wound at different heights, spun dust, rising debris, dissipating by stretching
-- ctx: parent, origin (caster root), direction (unit), anchor / targets (the first target is aimed at), model and
--      ignore (left out of the raycasts), preset (from the variant), wind (overrides merged over the preset),
--      tier ("Low" | "Medium" | "High"), seed. Not supported: timeScale; ctx.only.
local Wind = require(script.Parent.Parent.Wind)

local HAND = Vector3.new(0, 0.8, 0) -- studs above the root where A and B leave the caster
local HAND_AHEAD = 1.4

local variants = {}
for _, name in Wind.order do
	local preset = Wind.preset(name) :: any
	variants[name] = { label = preset.label, preset = name }
end

return {
	id = "WindStudy",
	name = "Wind study (experimental kit)",
	version = "v1",
	element = "Wind",
	components = { "Blade", "Current", "Vortex" }, -- informational: ctx.only is not supported
	phases = {
		{ name = "Open", at = 0 },
		{ name = "Contact", at = Wind.preset("A").demoRange / Wind.preset("A").speed },
		{ name = "Dissipate", at = Wind.preset("C").formation + Wind.preset("C").hold },
	},
	duration = math.max(Wind.duration("A"), Wind.duration("B"), Wind.duration("C")),
	assets = Wind.published(), -- the lab preloads them (Vfx.preload)
	variants = variants,
	supportsTimeScale = false,
	play = function(ctx)
		local direction: Vector3? = ctx.direction
		if typeof(ctx.origin) ~= "Vector3" or typeof(direction) ~= "Vector3" then
			return nil, 0
		end
		local name = ctx.preset or "A"
		local preset = Wind.preset(name, ctx.wind) :: any
		if not preset then
			return nil, 0
		end
		local origin = if preset.kind == "Vortex" then ctx.origin else ctx.origin + HAND + direction * HAND_AHEAD
		local target: BasePart? = if ctx.targets and typeof(ctx.targets[1]) == "Instance" then ctx.targets[1] else nil
		local aim = if target and typeof(ctx.anchor) == "Vector3" then ctx.anchor elseif target then target.Position else origin + direction * preset.demoRange
		local ignore = {}
		for _, item in { ctx.model, table.unpack(ctx.ignore or {}) } do
			table.insert(ignore, item)
		end
		return Wind.play({
			parent = ctx.parent,
			preset = name,
			overrides = ctx.wind,
			tier = ctx.tier,
			seed = ctx.seed,
			origin = origin,
			aim = aim,
			target = target,
			ignore = ignore,
		})
	end,
}
