-- Demonstrator (experimental): an offensive Water current drawn by the Water kit (Vfx/Water), to judge the
-- Water library V1 in the VFX Lab. NOT a skill: no ability, no damage, no range; it only throws water from
-- the caster toward the lab target (or ahead, presets' demoRange) and splashes on what it meets.
-- Variants = kit presets: A fine and concentrated, B voluminous (owner's main), C wide, wave-like.
-- Front of the mass to compare in the Studio (2026-11-17): "<preset>-head-off" (no front, the first version),
-- "<preset>-head-reduced" (nose ribbons) and "<preset>-head-mid" (ribbons + 2 small drops; = the plain preset,
-- approved by the owner on 2026-11-17).
--
-- ctx: parent, origin (caster root), direction (unit), anchor (point to throw at when there is a target),
--      targets ({ BasePart }: the first one is the target; none = thrown ahead to the preset's demoRange), model (target model, left out of the raycasts: reaching the target is
--      the "Hit"), ignore ({ Instance }), preset (from the variant), water (overrides merged over the
--      preset, e.g. { width = 3, impact = { sheets = 8 } }), tier ("Low" | "Medium" | "High"), seed.
-- Not supported: timeScale; ctx.only.
local Water = require(script.Parent.Parent.Water)

local HAND = Vector3.new(0, 0.6, 0) -- studs above the root where the water leaves
local HAND_AHEAD = 1.6 -- studs ahead of the root

local HEADS = { off = "off", reduced = "reduced", mid = "intermediate" }

local variants = {}
for _, name in { "A", "B", "C" } do
	local preset = Water.preset(name) :: any
	variants[name] = { label = preset.label, preset = name }
	for suffix, mode in HEADS do
		variants[name .. "-head-" .. suffix] = { label = preset.label .. ", front " .. mode, preset = name, water = { head = { mode = mode } } }
	end
end
local default = Water.preset("B") :: any

return {
	id = "WaterStream",
	name = "Water current (experimental kit)",
	version = "v1",
	element = "Water",
	components = { "Formation", "Current", "Impact" }, -- informational: ctx.only is not supported
	phases = {
		{ name = "Formation", at = 0 },
		{ name = "Travel", at = default.formation },
		{ name = "Impact (demo range)", at = default.formation + default.demoRange / default.speed },
		{ name = "Dissipate", at = default.formation + default.demoRange / default.speed + default.lag },
	},
	duration = Water.duration("B"),
	assets = Water.published("Stream"), -- the lab preloads them
	variants = variants,
	supportsTimeScale = false,
	play = function(ctx)
		local direction: Vector3? = ctx.direction
		if typeof(ctx.origin) ~= "Vector3" or typeof(direction) ~= "Vector3" then
			return nil, 0
		end
		local name = ctx.preset or "B"
		local preset = Water.preset(name, ctx.water) :: any
		if not preset then
			return nil, 0
		end
		local origin = ctx.origin + HAND + direction * HAND_AHEAD
		local target: BasePart? = if ctx.targets and typeof(ctx.targets[1]) == "Instance" then ctx.targets[1] else nil
		-- With a target, at it (the anchor keeps side-by-side copies apart); without one, as far as the
		-- demonstrator throws, so it can reach a wall (scenario "Closed") or the floor (pitch).
		local aim = if target and typeof(ctx.anchor) == "Vector3" then ctx.anchor elseif target then target.Position else origin + direction * preset.demoRange
		local ignore = {}
		for _, item in { ctx.model, table.unpack(ctx.ignore or {}) } do
			table.insert(ignore, item)
		end
		return Water.current({
			parent = ctx.parent,
			preset = name,
			overrides = ctx.water,
			tier = ctx.tier,
			seed = ctx.seed,
			origin = origin,
			aim = aim,
			target = target,
			ignore = ignore,
		})
	end,
}
