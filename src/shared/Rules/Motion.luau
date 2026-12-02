--[[
	Model motions from the creature previews (scripts/models/preview), so
	the game moves models the way the preview clips showed them.
]]

local Motion = {}

-- A bounce at time `t` (seconds): a smooth hop `height` high, then on
-- landing a squish to `squash` of full height and back over the last
-- `squashShare` of each `seconds`. Returns the hop and the height scale.
function Motion.bounce(
	t: number,
	seconds: number,
	height: number,
	squash: number,
	squashShare: number
): (number, number)
	local cycle = (t / seconds) % 1
	local air = 1 - squashShare
	if cycle < air then
		return height * math.sin(math.pi * cycle / air), 1
	end
	return 0, 1 - (1 - squash) * math.sin(math.pi * (cycle - air) / squashShare)
end

-- A flap at time `t`: back and forth between `from` and `to` degrees once
-- every `seconds`.
function Motion.flap(t: number, seconds: number, from: number, to: number): number
	local cycle = t / seconds
	return from + (to - from) * (1 - math.cos(2 * math.pi * cycle)) / 2
end

-- Keyframes (as in the previews' `keys` mover) at `share` (0 to 1) of an
-- event: each key is { share, offset { x, y, z }, scale { x, y, z }, turn
-- (degrees about up), opacity? }, eased in and out between keys. Returns
-- the offset, the scale (as { x, y, z }), the turn and the opacity (1 when
-- the keys don't say).
function Motion.keys(keys: { any }, share: number): ({ number }, { number }, number, number)
	local i = 1
	while i < #keys - 1 and share > keys[i + 1][1] do
		i += 1
	end
	local a, b = keys[i], keys[i + 1] or keys[i]
	local span = b[1] - a[1]
	local f = if span > 0 then math.clamp((share - a[1]) / span, 0, 1) else 1
	f = f * f * (3 - 2 * f)
	local function mix(x: number, y: number): number
		return x + (y - x) * f
	end
	local offset = { mix(a[2][1], b[2][1]), mix(a[2][2], b[2][2]), mix(a[2][3], b[2][3]) }
	local scale = { mix(a[3][1], b[3][1]), mix(a[3][2], b[3][2]), mix(a[3][3], b[3][3]) }
	local turn = mix(a[4] or 0, b[4] or 0)
	local opacity = if a[5] ~= nil then mix(a[5], b[5] or a[5]) else 1
	return offset, scale, turn, opacity
end

-- The entry spin: the turn (radians) at time `t` of a spin lasting
-- `seconds` that goes round `turns` times, fast at first and slowing to a
-- stop.
function Motion.spin(t: number, seconds: number, turns: number): number
	local share = math.clamp(t / seconds, 0, 1)
	local eased = 1 - (1 - share) ^ 3
	return eased * turns * 2 * math.pi
end

-- A rock at time `t`: `swing` degrees either side of upright, once every
-- `seconds`, shrinking by `shrink` at the ends of the swing and back to
-- full size when upright. Returns the angle (degrees) and the size scale.
function Motion.rock(t: number, seconds: number, swing: number, shrink: number): (number, number)
	local s = math.sin(2 * math.pi * t / seconds)
	return swing * s, 1 - shrink * math.abs(s)
end

return Motion
