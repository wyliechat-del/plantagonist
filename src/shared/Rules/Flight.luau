--[[
	Bat flight's up and down speed (build 26Y). Normal flight holds the
	plant `flyHeight` above whatever is under it. A flight that starts
	higher than that (from the tall tree's top platform) keeps its take-off
	height instead, then glides down until it lands, with no glide time
	limit. Pure: takes Config/Plants values as `config`.
]]

local Flight = {}

-- Whether a flight that starts `startHeight` above what is under the plant
-- keeps its take-off height.
function Flight.startsHigh(config: any, startHeight: number): boolean
	return startHeight > config.flyHeight
end

-- The plant's up speed (negative is down). `height` is how far above what
-- is under it the plant is now, `y` its height in the world, `holdY` its
-- take-off height in the world (used when `high`).
function Flight.vertical(
	config: any,
	gliding: boolean,
	high: boolean,
	height: number,
	y: number,
	holdY: number
): number
	if gliding then
		return -config.flyGlideSpeed
	end
	local gap = if high then holdY - y else config.flyHeight - height
	return math.clamp(gap * config.flyHeightGain, -config.flyLiftSpeed, config.flyLiftSpeed)
end

-- Whether the flight is over by time alone: `seconds` of flight then the
-- glide limit, or never for a high start (it ends on landing).
function Flight.timeUp(config: any, high: boolean, elapsed: number, seconds: number): boolean
	return not high and elapsed >= seconds + config.flyGlideMaxSeconds
end

return Flight
