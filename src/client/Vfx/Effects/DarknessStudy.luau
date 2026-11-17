-- Demonstrator (experimental): the Darkness kit (Vfx/Darkness) in the VFX Lab, to judge the Darkness library V1.
-- NOT a skill: no ability, no damage, no pull, no debuff, no range; the absorption is only drawn. It draws from
-- the caster toward the lab target (or ahead, the preset's demoRange). Variants = kit presets:
--   A  shadow projectile: gathers at the hand, flies with a smeared back and tendrils, expands and retracts
--   B  shadow current: tendrils creep over the floor from a stain at the caster and converge on the target
--   C  shadow vortex: streams and small masses swallowed by a core that compresses, bursts and breaks apart
-- ctx: parent, origin (caster root), direction (unit), anchor / targets (the first target is aimed at), model and
--      ignore (left out of the raycasts), preset (from the variant), darkness (overrides merged over the
--      preset), tier ("Low" | "Medium" | "High"), seed. Not supported: timeScale; ctx.only.
local Darkness = require(script.Parent.Parent.Darkness)

local HAND = Vector3.new(0, 0.8, 0) -- studs above the root where A gathers
local HAND_AHEAD = 1.6

local variants = {}
for _, name in Darkness.order do
	local preset = Darkness.preset(name) :: any
	variants[name] = { label = preset.label, preset = name }
end

return {
	id = "DarknessStudy",
	name = "Darkness study (experimental kit)",
	version = "v1",
	element = "Darkness",
	components = { "Masses", "Tendrils", "Flecks" }, -- informational: ctx.only is not supported
	phases = {
		{ name = "Gather", at = 0 },
		{ name = "Contact", at = Darkness.preset("A").charge.time + Darkness.preset("A").pause + Darkness.preset("A").demoRange / Darkness.preset("A").speed },
		{ name = "Burst and fade", at = Darkness.duration("C") - Darkness.preset("C").fade - Darkness.preset("C").particleTail },
	},
	duration = math.max(Darkness.duration("A"), Darkness.duration("B"), Darkness.duration("C")),
	assets = Darkness.published(), -- the lab preloads them (Vfx.preload)
	variants = variants,
	supportsTimeScale = false,
	play = function(ctx)
		local direction: Vector3? = ctx.direction
		if typeof(ctx.origin) ~= "Vector3" or typeof(direction) ~= "Vector3" then
			return nil, 0
		end
		local name = ctx.preset or "A"
		local preset = Darkness.preset(name, ctx.darkness) :: any
		if not preset then
			return nil, 0
		end
		local origin = if preset.kind == "Bolt" then ctx.origin + HAND + direction * HAND_AHEAD else ctx.origin
		local target: BasePart? = if ctx.targets and typeof(ctx.targets[1]) == "Instance" then ctx.targets[1] else nil
		local aim = if target and typeof(ctx.anchor) == "Vector3" then ctx.anchor elseif target then target.Position else origin + direction * preset.demoRange
		local ignore = {}
		for _, item in { ctx.model, table.unpack(ctx.ignore or {}) } do
			table.insert(ignore, item)
		end
		return Darkness.play({
			parent = ctx.parent,
			preset = name,
			overrides = ctx.darkness,
			tier = ctx.tier,
			seed = ctx.seed,
			origin = origin,
			aim = aim,
			target = target,
			ignore = ignore,
		})
	end,
}
