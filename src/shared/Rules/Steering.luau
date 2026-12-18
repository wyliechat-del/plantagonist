--[[
	Simple movement for creatures and NPC plants, on plain X and Z numbers.
]]

local Steering = {}

-- Moves (x, z) towards (tx, tz) by at most `step` studs. Returns the new
-- point and whether it arrived.
function Steering.moveTowards(
	x: number,
	z: number,
	tx: number,
	tz: number,
	step: number
): (number, number, boolean)
	local dx, dz = tx - x, tz - z
	local distance = math.sqrt(dx * dx + dz * dz)
	if distance <= step or distance < 0.001 then
		return tx, tz, true
	end
	return x + dx / distance * step, z + dz / distance * step, false
end

-- The direction (unit X, Z) away from the nearest threat, or nil when no
-- threat is within `fleeDistance`. Threats are { x, z }.
function Steering.fleeDirection(
	x: number,
	z: number,
	threats: { { x: number, z: number } },
	fleeDistance: number
): (number?, number?)
	local nearest, nearestDistance = nil, fleeDistance
	for _, threat in threats do
		local dx, dz = x - threat.x, z - threat.z
		local distance = math.sqrt(dx * dx + dz * dz)
		if distance < nearestDistance then
			nearest, nearestDistance = threat, distance
		end
	end
	if nearest == nil then
		return nil, nil
	end
	local dx, dz = x - nearest.x, z - nearest.z
	if nearestDistance < 0.001 then
		return 1, 0
	end
	return dx / nearestDistance, dz / nearestDistance
end

-- A last-moment dodge away from a threat at (tx, tz): mostly sideways, a
-- little away. `side` is 1 or -1. Returns a unit X, Z direction.
function Steering.dodgeDirection(
	x: number,
	z: number,
	tx: number,
	tz: number,
	side: number
): (number, number)
	local ax, az = x - tx, z - tz
	local length = math.sqrt(ax * ax + az * az)
	if length < 0.001 then
		ax, az, length = 1, 0, 1
	end
	ax, az = ax / length, az / length
	-- Sideways is the away direction turned a quarter turn.
	local dx, dz = -az * side * 0.8 + ax * 0.6, ax * side * 0.8 + az * 0.6
	local size = math.sqrt(dx * dx + dz * dz)
	return dx / size, dz / size
end

-- A wander target within `radius` of (x, z). `random()` returns [0, 1).
function Steering.wanderTarget(
	x: number,
	z: number,
	radius: number,
	random: () -> number
): (number, number)
	local angle = random() * math.pi * 2
	local distance = radius * (0.3 + 0.7 * random())
	return x + math.cos(angle) * distance, z + math.sin(angle) * distance
end

-- Height of a bobbing creature at time `t`.
function Steering.bob(t: number, phase: number, height: number): number
	return math.abs(math.sin(t * 3 + phase)) * height
end

-- Height of a fright hop `elapsed` seconds after it started: up and back
-- down over `seconds`, 0 before and after.
function Steering.hop(elapsed: number, seconds: number, height: number): number
	if elapsed <= 0 or elapsed >= seconds then
		return 0
	end
	return height * math.sin(math.pi * elapsed / seconds)
end

-- Extra height of a creature that flies up when frightened (the wasp),
-- `elapsed` seconds into a flee of `seconds`: it climbs to `height` by
-- `upShare` of the flee, holds, and comes back down from `downShare` to
-- the end, easing in and out. 0 before and after.
function Steering.rise(
	elapsed: number,
	seconds: number,
	height: number,
	upShare: number,
	downShare: number
): number
	if elapsed <= 0 or elapsed >= seconds then
		return 0
	end
	local share = elapsed / seconds
	local f = if share < upShare
		then share / upShare
		elseif share > downShare then (1 - share) / (1 - downShare)
		else 1
	return height * f * f * (3 - 2 * f)
end

-- Direction of a creature flying in a circle: its first direction
-- (`dx`, `dz`) turned round by the share of the circle done after
-- `elapsed` of `seconds` (a full turn at the end), anticlockwise seen from
-- above when `side` is 1.
function Steering.circleDirection(
	dx: number,
	dz: number,
	elapsed: number,
	seconds: number,
	side: number
): (number, number)
	local angle = side * 2 * math.pi * math.clamp(elapsed / seconds, 0, 1)
	local c, s = math.cos(angle), math.sin(angle)
	return dx * c - dz * s, dx * s + dz * c
end

-- Forward speed (studs per second) of a creature that moves in hops (the
-- toad), `elapsed` seconds into a run of `count` hops of `seconds` each:
-- `forward` studs a hop, covered only while it is in the air (between
-- shares `airFrom` and `airTo` of each hop), and 0 on the ground and
-- after the last hop.
function Steering.hopSpeed(
	elapsed: number,
	seconds: number,
	count: number,
	forward: number,
	airFrom: number,
	airTo: number
): number
	if elapsed < 0 or elapsed >= seconds * count then
		return 0
	end
	local share = (elapsed % seconds) / seconds
	if share < airFrom or share >= airTo then
		return 0
	end
	return forward / ((airTo - airFrom) * seconds)
end

-- Forward speed (studs per second) of a fleeing eel, `elapsed` seconds
-- into its flee: `leapSpeed` during the leap (its first `leapSeconds`),
-- then `swimSpeed`.
function Steering.leapSwimSpeed(
	elapsed: number,
	leapSeconds: number,
	leapSpeed: number,
	swimSpeed: number
): number
	return if elapsed < leapSeconds then leapSpeed else swimSpeed
end

-- How far a creature with a clockwork walk (the mantis) has gone since the
-- start of its loop, at `share` (0 to 1) of it: `forward` studs for each
-- step in `steps` ({ from, to } shares), eased in and out over the step
-- as its feet are, and none between steps. `linear`: at a steady speed
-- over each step instead (the stick insect's walk, build 26M).
function Steering.stepWalked(
	share: number,
	steps: { { number } },
	forward: number,
	linear: boolean?
): number
	local walked = 0
	for _, step in steps do
		local from, to = step[1], step[2]
		if share >= to then
			walked += forward
		elseif share > from then
			local f = (share - from) / (to - from)
			walked += if linear then forward * f else forward * f * f * (3 - 2 * f)
		end
	end
	return walked
end

-- Forward speed (studs per second) over the last `dt` seconds of a clockwork
-- walk whose loop is `loopSeconds` long, now `loop` seconds into it
-- (`linear` as for stepWalked).
function Steering.stepSpeed(
	loop: number,
	dt: number,
	loopSeconds: number,
	steps: { { number } },
	forward: number,
	linear: boolean?
): number
	if dt <= 0 then
		return 0
	end
	local shareNow = (loop % loopSeconds) / loopSeconds
	local shareBefore = ((loop - dt) % loopSeconds) / loopSeconds
	local gone = Steering.stepWalked(shareNow, steps, forward, linear)
		- Steering.stepWalked(shareBefore, steps, forward, linear)
	if shareNow < shareBefore then
		gone += forward * #steps -- the loop started again in between
	end
	return math.max(0, gone / dt)
end

-- Distance along a track of { share, studs } points (shares rising from
-- 0 to 1) at `share`, straight between points: the stick insect backing
-- away in its flee (StickInsectMoves.fleeTravel, build 26M).
function Steering.alongTrack(track: { { number } }, share: number): number
	if share <= track[1][1] then
		return track[1][2]
	end
	for i = 2, #track do
		local a, b = track[i - 1], track[i]
		if share <= b[1] then
			local f = if b[1] > a[1] then (share - a[1]) / (b[1] - a[1]) else 1
			return a[2] + (b[2] - a[2]) * f
		end
	end
	return track[#track][2]
end

-- Forward speed (studs per second) of a fleeing blowfish, `elapsed`
-- seconds into its flee of `seconds`: `slowSpeed` while it puffs up (the
-- first `puffSeconds`) and shrinks back (the last `puffSeconds`),
-- `speed` while it bounces between.
function Steering.puffSpeed(
	elapsed: number,
	seconds: number,
	puffSeconds: number,
	slowSpeed: number,
	speed: number
): number
	if elapsed < puffSeconds or elapsed > seconds - puffSeconds then
		return slowSpeed
	end
	return speed
end

-- How far up a fleeing blowfish is, `elapsed` seconds into its flee of
-- `seconds`: `share` goes from 0 (at its swimming height) to 1 (floating
-- with the ball just clear of the water) while it puffs up, eased, and
-- back down while it shrinks; `bounce` (studs above floating) is
-- `bounces` hops of `height` between.
function Steering.puffLift(
	elapsed: number,
	seconds: number,
	puffSeconds: number,
	bounces: number,
	height: number
): (number, number)
	local function ease(f: number): number
		f = math.clamp(f, 0, 1)
		return f * f * (3 - 2 * f)
	end
	if elapsed <= 0 or elapsed >= seconds then
		return 0, 0
	end
	if elapsed < puffSeconds then
		return ease(elapsed / puffSeconds), 0
	end
	if elapsed > seconds - puffSeconds then
		return ease((seconds - elapsed) / puffSeconds), 0
	end
	local hop = (elapsed - puffSeconds) / ((seconds - 2 * puffSeconds) / bounces)
	return 1, height * math.abs(math.sin(math.pi * hop))
end

-- Where a blowfish is in its swim cycle at `clock` seconds: `underSeconds`
-- under the water, then `topSeconds` at the surface. Returns how far up it
-- is (0 under, 1 at the top, eased over `easeSeconds` at each change) and
-- which dive it is on (a whole number that goes up by one at each dive).
function Steering.diveCycle(
	clock: number,
	underSeconds: number,
	topSeconds: number,
	easeSeconds: number
): (number, number)
	local cycle = underSeconds + topSeconds
	local dive = math.floor(clock / cycle)
	local at = clock - dive * cycle
	local function ease(f: number): number
		f = math.clamp(f, 0, 1)
		return f * f * (3 - 2 * f)
	end
	local up = if at < underSeconds
		then 1 - ease(at / easeSeconds)
		else ease((at - underSeconds) / easeSeconds)
	return up, dive
end

-- A spot `distance` ahead of (x, z) after turning the heading (dx, dz)
-- by `degrees` (either sign; the two turn opposite ways). Returns x, z.
function Steering.turnedTarget(
	x: number,
	z: number,
	dx: number,
	dz: number,
	degrees: number,
	distance: number
): (number, number)
	local length = math.sqrt(dx * dx + dz * dz)
	if length < 1e-6 then
		dx, dz, length = 0, -1, 1
	end
	dx, dz = dx / length, dz / length
	local a = math.rad(degrees)
	local c, s = math.cos(a), math.sin(a)
	local nx, nz = dx * c + dz * s, -dx * s + dz * c
	return x + nx * distance, z + nz * distance
end

-- A frightened bombardier beetle's flight (Wylie, build 26P), at `share`
-- of its flee: how far along its way away from the plant it is (0 to 1,
-- eased from leaving the ground at `start` to landing at `land`) and how
-- high it is (0 to 1: up by `up`, held, down from `down` to `land`). The
-- same curves as the preview clip (beetle-clip.mjs).
function Steering.flight(
	share: number,
	start: number,
	up: number,
	down: number,
	land: number
): (number, number)
	local function ease(f: number): number
		f = math.clamp(f, 0, 1)
		return f * f * (3 - 2 * f)
	end
	local along = ease((share - start) / (land - start))
	local height = 0
	if share > start and share < land then
		height = if share < up
			then ease((share - start) / (up - start))
			elseif share < down then 1
			else 1 - ease((share - down) / (land - down))
	end
	return along, height
end

return table.freeze(Steering)
