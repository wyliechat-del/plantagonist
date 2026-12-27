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

-- The way (vx, vz) a plant at (x, z) flies when it must stay out of the
-- safe field in the middle of the map: towards the field it may go no
-- faster than fades out over `turn` studs before `edge` (studs from the
-- middle), and the rest of its speed goes round the edge, to the side it
-- already leans to. Past the edge it goes straight out. Also returns
-- whether it was steered.
function Flight.roundField(
	x: number,
	z: number,
	vx: number,
	vz: number,
	edge: number,
	turn: number
): (number, number, boolean)
	local distance = math.sqrt(x * x + z * z)
	local speed = math.sqrt(vx * vx + vz * vz)
	if speed < 1e-6 or distance < 1e-6 then
		return vx, vz, false
	end
	local outX, outZ = x / distance, z / distance
	local inward = -(vx * outX + vz * outZ)
	local most = speed * math.clamp((distance - edge) / turn, -1, 1)
	if inward <= most then
		return vx, vz, false
	end
	local side = if vz * outX - vx * outZ >= 0 then 1 else -1
	local round = side * math.sqrt(math.max(0, speed * speed - most * most))
	return -most * outX - round * outZ, -most * outZ + round * outX, true
end

-- Where a swoop at a target ends, for a plant now at (x, z) facing (lookX,
-- lookZ): on its side of the target at (atX, atZ), with the target in its bite
-- area (`oval`, one of Config/Combat.biteAreas) and clear of its body.
function Flight.swoopSpot(
	config: any,
	oval: any,
	scale: number,
	x: number,
	z: number,
	lookX: number,
	lookZ: number,
	atX: number,
	atZ: number,
	radius: number
): (number, number)
	local ahead = oval.ahead * scale
	local near = math.max(config.radiusAtScale1 * scale + radius, ahead - oval.behind / 2)
	local far = math.max(near, ahead + oval.front * config.swoopFrontShare + radius)
	local awayX, awayZ = x - atX, z - atZ
	local distance = math.sqrt(awayX * awayX + awayZ * awayZ)
	if distance < 0.01 then
		-- Right over it: come down behind where it faces.
		return atX - lookX * near, atZ - lookZ * near
	end
	local stop = math.clamp(distance, near, far)
	return atX + awayX / distance * stop, atZ + awayZ / distance * stop
end

-- How high a swoop ends: standing on the ground at `groundY`, or for a target
-- high over it, as low as the bite still reaches.
function Flight.swoopHeight(
	config: any,
	biteHeight: number,
	groundY: number,
	standing: number,
	targetY: number
): number
	return math.max(groundY + standing, targetY - biteHeight * config.swoopHeightShare)
end

-- Whether a swoop is over: `left` studs from its end, or out of time.
function Flight.swoopOver(config: any, elapsed: number, left: number): boolean
	return left <= config.swoopArriveStuds or elapsed >= config.swoopMaxSeconds
end

return Flight
