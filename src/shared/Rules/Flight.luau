--[[
	Bat flight's up and down speed. Normal flight holds the plant
	`flyHeight` above whatever is under it. A flight that starts on the tall
	tree's top platform (build 26Z, Map.Forest.tallTree) flies level for
	`flyLevelSeconds`, then drops steadily to the ground over
	`flyDropSeconds`. Pure: takes Config values as arguments.
]]

local Flight = {}

-- Normal flight's up speed (negative is down): `height` is how far above
-- what is under it the plant is now.
function Flight.vertical(config: any, gliding: boolean, height: number): number
	if gliding then
		return -config.flyGlideSpeed
	end
	local gap = config.flyHeight - height
	return math.clamp(gap * config.flyHeightGain, -config.flyLiftSpeed, config.flyLiftSpeed)
end

-- Whether normal flight is over by time: `seconds` of flight, then the
-- glide limit.
function Flight.timeUp(config: any, elapsed: number, seconds: number): boolean
	return elapsed >= seconds + config.flyGlideMaxSeconds
end

-- Where a flight from the top platform should be (its height in the world)
-- `elapsed` seconds in: level at `startY`, then straight down to `groundY`.
function Flight.topTargetY(tall: any, elapsed: number, startY: number, groundY: number): number
	if elapsed <= tall.flyLevelSeconds then
		return startY
	end
	local share = math.min((elapsed - tall.flyLevelSeconds) / tall.flyDropSeconds, 1)
	return startY + (groundY - startY) * share
end

-- The up speed (negative is down) of a flight from the top platform: the
-- steady drop, plus a pull back onto it if the plant is off it.
function Flight.topVertical(
	config: any,
	tall: any,
	elapsed: number,
	startY: number,
	groundY: number,
	y: number
): number
	local target = Flight.topTargetY(tall, elapsed, startY, groundY)
	local rate = if elapsed > tall.flyLevelSeconds
		then (groundY - startY) / tall.flyDropSeconds
		else 0
	return math.clamp(
		rate + (target - y) * config.flyHeightGain,
		-config.flyLiftSpeed,
		config.flyLiftSpeed
	)
end

-- Whether a flight from the top platform is over: landed once it is
-- `flyLandBelow` under its start, or at the latest the drop time plus the
-- glide limit.
function Flight.topOver(
	config: any,
	tall: any,
	elapsed: number,
	startY: number,
	y: number,
	nearGround: boolean
): boolean
	if elapsed >= tall.flyLevelSeconds + tall.flyDropSeconds + config.flyGlideMaxSeconds then
		return true
	end
	return elapsed > tall.flyLevelSeconds and nearGround and y < startY - tall.flyLandBelow
end

return Flight
