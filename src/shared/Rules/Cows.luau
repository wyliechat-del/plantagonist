--[[
	How cows walk (build 26Q, Wylie). Pure Luau, no Roblox.

	In a pen: a cow walks straight ahead for `walkSeconds`, then stops for
	`pauseSeconds` (the model swooshes its tail and wiggles its ears), and
	walks on. When it comes within `fenceMargin` of the pen's fence it turns
	`turnMin` to `turnMax` degrees (turning in place at `turnSpeed` degrees
	a second), whichever way points back into the pen, and walks back.

	A cow is { x, z, heading (radians: facing (cos, sin) in x, z), mode
	("walk", "turn" or "pause"), timer (seconds into the walk or pause),
	turnTo (the heading a turn ends on), late (seconds its last stop began
	late) }.

	Each cow keeps its own place in the walk and stop cycle (build 27H,
	Wylie: they all moved and mooed together): a stop held up by a turn at
	the fence is made up on the next walk, so the cows never drift back
	into step.
]]

local Cows = {}

export type Cow = {
	x: number,
	z: number,
	heading: number,
	mode: string,
	timer: number,
	turnTo: number,
	late: number?,
}

-- The smallest turn (radians, -pi to pi) from heading `a` to heading `b`.
function Cows.angleBetween(a: number, b: number): number
	return (b - a + math.pi) % (2 * math.pi) - math.pi
end

-- Whether (x, z) is within `margin` of the fence of pen `field` ({ x, z,
-- size }) and `heading` points further out.
function Cows.nearFence(field: any, x: number, z: number, heading: number, margin: number): boolean
	local half = field.size / 2 - margin
	local dx, dz = math.cos(heading), math.sin(heading)
	return (x - field.x > half and dx > 0)
		or (field.x - x > half and dx < 0)
		or (z - field.z > half and dz > 0)
		or (field.z - z > half and dz < 0)
end

-- The heading after a turn at the fence: `turnMin` to `turnMax` degrees
-- (`random` gives 0 to 1) either way, whichever points more into the pen
-- (towards its middle). Turns again (up to 4 times) while the new heading
-- still points out; then heads for the middle.
function Cows.fenceTurn(cow: any, field: any, config: any, random: () -> number): number
	local inX, inZ = field.x - cow.x, field.z - cow.z
	local length = math.sqrt(inX * inX + inZ * inZ)
	if length < 1e-6 then
		return cow.heading + math.pi
	end
	inX, inZ = inX / length, inZ / length
	local heading = cow.heading
	for _ = 1, 4 do
		local turn = math.rad(config.turnMin + (config.turnMax - config.turnMin) * random())
		local left, right = heading + turn, heading - turn
		local function into(h: number): number
			return math.cos(h) * inX + math.sin(h) * inZ
		end
		heading = if into(left) >= into(right) then left else right
		if into(heading) > config.turnInto then
			return heading
		end
	end
	return math.atan2(inZ, inX)
end

-- The walk timer for cow `index` of `count` starting to walk at clock time
-- `now`, so the cows' stops are spread evenly over the cycle. Below 0 when
-- its place in the cycle is a stop: it walks on until its next one.
function Cows.startTimer(index: number, count: number, now: number, config: any): number
	local cycle = config.walkSeconds + config.pauseSeconds
	local at = (now + (index - 1) * cycle / count) % cycle
	return if at < config.walkSeconds then at else at - cycle
end

-- Moves a cow in pen `field` on by `dt` seconds (see the top).
function Cows.step(cow: any, dt: number, field: any, config: any, random: () -> number)
	if cow.mode == "pause" then
		cow.timer += dt
		if cow.timer >= config.pauseSeconds then
			cow.mode = "walk"
			cow.timer += (cow.late or 0) - config.pauseSeconds
			cow.late = 0
		end
		return
	end
	cow.timer += dt
	if cow.mode == "turn" then
		local left = Cows.angleBetween(cow.heading, cow.turnTo)
		local most = math.rad(config.turnSpeed) * dt
		if math.abs(left) <= most then
			cow.heading = cow.turnTo
			cow.mode = "walk"
		else
			cow.heading += if left > 0 then most else -most
		end
		return
	end
	if cow.timer >= config.walkSeconds then
		cow.late = cow.timer - config.walkSeconds
		cow.mode, cow.timer = "pause", 0
		return
	end
	if Cows.nearFence(field, cow.x, cow.z, cow.heading, config.fenceMargin) then
		cow.mode = "turn"
		cow.turnTo = Cows.fenceTurn(cow, field, config, random)
		return
	end
	local step = config.speed * dt
	cow.x += math.cos(cow.heading) * step
	cow.z += math.sin(cow.heading) * step
end

-- How far back (radians) a cow that landed `elapsed` seconds ago is
-- tipped: sitting, then easing forward onto its hooves. nil when it
-- stands.
function Cows.sitPitch(elapsed: number, config: any): number?
	local standing = (elapsed - config.sitSeconds) / config.standSeconds
	if standing >= 1 then
		return nil
	end
	local share = math.max(0, standing)
	return math.rad(config.sitDegrees) * (1 - share * share * (3 - 2 * share))
end

-- Where the middle of a cow tipped back by `pitch` goes so it rests on the
-- ground: studs forward and studs above the ground (`standHeight` when
-- upright).
function Cows.sitOffset(pitch: number, config: any): (number, number)
	local c, s = math.cos(pitch), math.sin(pitch)
	local lowest = math.huge
	for _, point in config.sitPoints do
		lowest = math.min(lowest, point[1] * s + point[2] * c)
	end
	return -config.standHeight * s, config.standHeight * c - lowest
end

-- Walks a cow towards point { x, z } by `distance` studs, facing it.
-- Returns true when it gets there.
function Cows.walkTo(cow: any, point: { number }, distance: number): boolean
	local dx, dz = point[1] - cow.x, point[2] - cow.z
	local length = math.sqrt(dx * dx + dz * dz)
	if length <= distance then
		cow.x, cow.z = point[1], point[2]
		return true
	end
	cow.heading = math.atan2(dz, dx)
	cow.x += dx / length * distance
	cow.z += dz / length * distance
	return false
end

return Cows
