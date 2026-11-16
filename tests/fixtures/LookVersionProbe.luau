-- TEST FIXTURE (not art, never shipped): an experimental look version injected by
-- the specs as Looks/<id>/v9 (v2 is the real Fireball V2). It derives from v1 the way a real new version should
-- (docs/VFX_LAB_INTEGRATION.md section 11) and replaces only the impact with a
-- marker the tests can see.
local v1 = require(script.Parent.v1)
local Particles = require(script.Parent.Parent.Parent.Particles)

local probe = { textures = {}, settle = 1 }

function probe.impact(position: Vector3)
	local holder = Particles.holder(position, "ProbeV2Impact")
	Particles.release(holder, 0.5)
end

return setmetatable(probe, { __index = v1 })
