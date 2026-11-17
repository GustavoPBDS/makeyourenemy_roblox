-- Demonstrator (experimental): Water restoration drawn by the Water kit (Vfx/Water), to judge the Water
-- library V1 in the VFX Lab. NOT a skill: it heals nothing and has no number of its own besides the art.
-- Variants = kit presets: H1 soft and translucent (discreet), H2 enveloping (owner's main, closing glint).
--
-- ctx: parent, root (the character root it wraps, for the copy with a caster), origin (where the other
--      copies play), caster, ignore ({ Instance } left out of
--      the floor probe), preset (from the variant), water (overrides merged over the preset), tier, seed.
-- Not supported: timeScale; ctx.only.
local Water = require(script.Parent.Parent.Water)

local variants = {}
for _, name in { "H1", "H2" } do
	local preset = Water.preset(name) :: any
	variants[name] = { label = preset.label, preset = name }
end
local default = Water.preset("H2") :: any

return {
	id = "WaterHeal",
	name = "Water restoration (experimental kit)",
	version = "v1",
	element = "Water",
	components = { "Currents", "Puddle", "Beads", "Glint" }, -- informational: ctx.only is not supported
	phases = {
		{ name = "Arrive", at = 0 },
		{ name = "Wrap", at = 0.7 },
		{ name = "Glint (H2)", at = default.glintAt },
		{ name = "Dissipate", at = default.duration - 0.6 },
	},
	duration = Water.duration("H2"),
	assets = Water.published("Heal"), -- the lab preloads them
	variants = variants,
	supportsTimeScale = false,
	play = function(ctx)
		-- The character for the caster's copy; the lab's other copies (stress) heal at their own origin.
		local root = if typeof(ctx.root) == "Instance" and (ctx.caster ~= nil or typeof(ctx.origin) ~= "Vector3") then ctx.root else nil
		local position = if typeof(ctx.origin) == "Vector3" then ctx.origin else nil
		if not root and not position then
			return nil, 0
		end
		local name = ctx.preset or "H2"
		if not Water.preset(name, ctx.water) then
			return nil, 0
		end
		local ignore = {}
		for _, item in { root and root.Parent or nil, ctx.model, table.unpack(ctx.ignore or {}) } do
			table.insert(ignore, item)
		end
		return Water.heal({
			parent = ctx.parent,
			preset = name,
			overrides = ctx.water,
			tier = ctx.tier,
			seed = ctx.seed,
			root = root,
			position = position,
			ignore = ignore,
		})
	end,
}
