--!strict
local Geometry = {}

-- Horizontal (XZ) distance from `point` to segment a-b. With a == b it is the distance to a.
function Geometry.segmentDistanceXZ(point: Vector3, a: Vector3, b: Vector3): number
	local ab = Vector3.new(b.X - a.X, 0, b.Z - a.Z)
	local ap = Vector3.new(point.X - a.X, 0, point.Z - a.Z)
	local lengthSquared = ab:Dot(ab)
	local t = if lengthSquared > 0 then math.clamp(ap:Dot(ab) / lengthSquared, 0, 1) else 0
	return (ap - ab * t).Magnitude
end

return Geometry
