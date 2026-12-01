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

return Motion
