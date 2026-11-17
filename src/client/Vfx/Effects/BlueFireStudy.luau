-- Demonstrator (experimental): the Blue Fire kit (Vfx/BlueFire) in the VFX Lab, to judge the Blue Fire study V1.
-- A visual variation of Fire, NOT a skill: no ability, no damage, no burn, no range; it only draws from the
-- caster toward the lab target (or ahead, the preset's demoRange). Variants = kit presets:
--   A  concentrated shot: squeezed in the hand, fast and small with helix trails, a directional impact
--   B  stream: overlapping masses thrown along the aim, a hot inner layer, combustion where it ends
--   C  eruption: squeezed above the ground, three masses erupt into one, rising tongues, residual combustion
-- ctx: parent, origin (caster root), direction (unit), anchor / targets (the first target is aimed at), model and
--      ignore (left out of the raycasts), preset (from the variant), fire (overrides merged over the preset),
--      tier ("Low" | "Medium" | "High"), seed. Not supported: timeScale; ctx.only.
local BlueFire = require(script.Parent.Parent.BlueFire)

local HAND = Vector3.new(0, 0.8, 0) -- studs above the root where A and B leave the caster
local HAND_AHEAD = 1.4

local variants = {}
for _, name in BlueFire.order do
	local preset = BlueFire.preset(name) :: any
	variants[name] = { label = preset.label, preset = name }
end

local A, B, C = BlueFire.preset("A") :: any, BlueFire.preset("B") :: any, BlueFire.preset("C") :: any

return {
	id = "BlueFireStudy",
	name = "Blue Fire study (experimental kit, Fire variation)",
	version = "v1",
	element = "Fire",
	components = { "Body", "Tongues", "Bursts", "Trails", "Fragments", "Soot", "Light" }, -- informational: ctx.only is not supported
	phases = {
		{ name = "Squeeze", at = 0 },
		{ name = "Release", at = A.charge.seconds },
		{ name = "Erupt", at = C.gather.seconds },
		{ name = "BurnOut", at = B.open + B.hold },
	},
	duration = math.max(BlueFire.duration("A"), BlueFire.duration("B"), BlueFire.duration("C")),
	assets = BlueFire.published(), -- the lab preloads them (Vfx.preload)
	variants = variants,
	supportsTimeScale = false,
	play = function(ctx)
		local direction: Vector3? = ctx.direction
		if typeof(ctx.origin) ~= "Vector3" or typeof(direction) ~= "Vector3" then
			return nil, 0
		end
		local name = ctx.preset or "A"
		local preset = BlueFire.preset(name, ctx.fire) :: any
		if not preset then
			return nil, 0
		end
		local origin = if preset.kind == "Eruption" then ctx.origin else ctx.origin + HAND + direction * HAND_AHEAD
		local target: BasePart? = if ctx.targets and typeof(ctx.targets[1]) == "Instance" then ctx.targets[1] else nil
		local aim = if target and typeof(ctx.anchor) == "Vector3" then ctx.anchor elseif target then target.Position else origin + direction * preset.demoRange
		local ignore = {}
		for _, item in { ctx.model, table.unpack(ctx.ignore or {}) } do
			table.insert(ignore, item)
		end
		return BlueFire.play({
			parent = ctx.parent,
			preset = name,
			overrides = ctx.fire,
			tier = ctx.tier,
			seed = ctx.seed,
			origin = origin,
			aim = aim,
			target = target,
			ignore = ignore,
		})
	end,
}
