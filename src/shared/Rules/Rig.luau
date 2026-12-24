--[[
	Works out how an imported model was turned, scaled and placed, from where
	three of its points ended up. Studio's import can tilt a part's own frame
	(see "Known traps" in CLAUDE.md), so nothing trusts the parts' rotation.
]]

local Rig = {}

export type Placing = { scale: number, origin: vector, x: vector, y: vector, z: vector }

local function unit(v: vector): vector
	return v / vector.magnitude(v)
end

--[[
	`right` and `left` are where two points `halfWidth` either side of the
	model's middle at height `low` ended up, `top` one over the middle at
	height `high`. If they aren't straight above the model's zero point,
	`lowBack` and `highBack` say how far behind it they are. Returns the scale, where the model's zero point is and
	which way its right (x), up (y) and back (z) point; nil if the points
	don't fit the model (its width is wrong for its height by over a tenth).
]]
function Rig.solve(
	right: vector,
	left: vector,
	top: vector,
	halfWidth: number,
	low: number,
	high: number,
	lowBack: number?,
	highBack: number?
): Placing?
	local middle = (right + left) / 2
	local height, width = vector.magnitude(top - middle), vector.magnitude(right - left)
	if height < 1e-6 or width < 1e-6 then
		return nil
	end
	local rise, back = high - low, (highBack or 0) - (lowBack or 0)
	local far = math.sqrt(rise * rise + back * back)
	local scale = height / far
	if math.abs(width / (2 * halfWidth * scale) - 1) > 0.1 then
		return nil
	end
	-- `up` goes from the middle to the top, which may lean back.
	local up = unit(top - middle)
	local across = right - left
	local x = unit(across - up * vector.dot(across, up))
	local y = (up * rise - vector.cross(x, up) * back) / far
	local z = vector.cross(x, y)
	return {
		scale = scale,
		origin = middle - (y * low + z * (lowBack or 0)) * scale,
		x = x,
		y = y,
		z = z,
	}
end

return Rig
