-- Demonstrator (experimental): the Ice kit (Vfx/Ice) in the VFX Lab, to judge the Ice library V1. NOT a skill:
-- no ability, no damage, no freeze, no range; it only draws from the caster toward the lab target (or ahead,
-- the preset's demoRange). Variants = kit presets:
--   A  concentrated lance: forms at the hand, flies, sticks, a crown of spikes, cracks, breaks
--   B  crystals rising along the floor toward the target, ending in a fan of blades that cracks and breaks
--   C  an area freezing: frost spreading in steps, rings of spikes, cracked ground, a break running outward
-- ctx: parent, origin (caster root), direction (unit), anchor / targets (the first target is aimed at), model and
--      ignore (left out of the raycasts), preset (from the variant), ice (overrides merged over the preset),
--      tier ("Low" | "Medium" | "High"), seed. Not supported: timeScale; ctx.only.
local Ice = require(script.Parent.Parent.Ice)

local HAND = Vector3.new(0, 0.6, 0) -- studs above the root where the lance forms
local HAND_AHEAD = 1.6

local variants = {}
for _, name in Ice.order do
	local preset = Ice.preset(name) :: any
	variants[name] = { label = preset.label, preset = name }
end

return {
	id = "IceStudy",
	name = "Ice study (experimental kit)",
	version = "v1",
	element = "Water", -- Ice is a visual branch of Water, not an element
	components = { "Formation", "Crystals", "Break" }, -- informational: ctx.only is not supported
	phases = {
		{ name = "Formation", at = 0 },
		{ name = "Stand", at = Ice.preset("B").formation + Ice.preset("B").run },
		{ name = "Crack and break", at = Ice.duration("B") - 1.6 },
	},
	duration = math.max(Ice.duration("A"), Ice.duration("B"), Ice.duration("C")),
	assets = Ice.published(), -- the lab preloads them (Vfx.preload)
	variants = variants,
	supportsTimeScale = false,
	play = function(ctx)
		local direction: Vector3? = ctx.direction
		if typeof(ctx.origin) ~= "Vector3" or typeof(direction) ~= "Vector3" then
			return nil, 0
		end
		local name = ctx.preset or "B"
		local preset = Ice.preset(name, ctx.ice) :: any
		if not preset then
			return nil, 0
		end
		local origin = if preset.kind == "Lance" then ctx.origin + HAND + direction * HAND_AHEAD else ctx.origin
		local target: BasePart? = if ctx.targets and typeof(ctx.targets[1]) == "Instance" then ctx.targets[1] else nil
		local aim = if target and typeof(ctx.anchor) == "Vector3" then ctx.anchor elseif target then target.Position else origin + direction * preset.demoRange
		local ignore = {}
		for _, item in { ctx.model, table.unpack(ctx.ignore or {}) } do
			table.insert(ignore, item)
		end
		return Ice.play({
			parent = ctx.parent,
			preset = name,
			overrides = ctx.ice,
			tier = ctx.tier,
			seed = ctx.seed,
			origin = origin,
			aim = aim,
			target = target,
			ignore = ignore,
		})
	end,
}
