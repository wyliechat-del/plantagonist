--[[
	River fish schools (build 26V): pure motion for one school of fish.

	Fish live on the flat (x, z); `heading` is an angle in radians, with
	(cos heading, sin heading) the way the fish faces. Fish 1 is the lead.
	The lead heads for a target spot inside its stretch of the river and
	picks a new one every few seconds. Each follower steers by the lead
	as it was `delay` seconds ago (its own value) plus a pull towards its
	own drifting spot in the school, and keeps a gap from the others.
	Fish only ever swim forwards, turning at a limited rate, so the turns
	look like fish turning rather than sliding.

	`config` is Config/RiverFish; `random` returns a number in [0, 1).
]]

local FishSchool = {}

export type Line = {
	points: { { number } },
	starts: { number },
	length: number,
}

export type Fish = {
	x: number,
	z: number,
	heading: number,
	speed: number,
	delay: number,
	-- Swims round the edge of the school, further out than the rest.
	outer: boolean,
	-- Spot in the school, in the lead's frame: back (studs behind the
	-- lead) and side (studs to its right), and where it is drifting to.
	back: number,
	side: number,
	driftBack: number,
	driftSide: number,
	driftTimer: number,
}

export type School = {
	line: Line,
	from: number,
	to: number,
	halfWidth: number,
	fish: { Fish },
	time: number,
	-- Lead snapshots, oldest first: { time, x, z, heading, speed }.
	history: { { number } },
	targetX: number,
	targetZ: number,
	retarget: number,
	burst: number,
	-- +1 heading down the line (towards its end), -1 back up it.
	direction: number,
}

local TAU = 2 * math.pi

local function between(random: () -> number, low: number, high: number): number
	return low + (high - low) * random()
end

-- The signed angle from `a` to `b`, in (-pi, pi].
function FishSchool.angleTo(a: number, b: number): number
	local d = (b - a) % TAU
	if d > math.pi then
		d -= TAU
	end
	return d
end

-- Turns `heading` towards `goal` by at most `maxTurn` radians.
function FishSchool.turnTowards(heading: number, goal: number, maxTurn: number): number
	local d = FishSchool.angleTo(heading, goal)
	return heading + math.clamp(d, -maxTurn, maxTurn)
end

function FishSchool.line(points: { { number } }): Line
	local starts, total = {}, 0
	for i = 1, #points do
		starts[i] = total
		if i < #points then
			total += math.sqrt(
				(points[i + 1][1] - points[i][1]) ^ 2 + (points[i + 1][2] - points[i][2]) ^ 2
			)
		end
	end
	return { points = points, starts = starts, length = total }
end

-- The point `along` studs down the line and `across` studs to its right
-- (right of the way the line runs, on the flat), and the line's direction.
function FishSchool.pointAt(
	line: Line,
	along: number,
	across: number
): (number, number, number, number)
	local points = line.points
	local i = 1
	while i < #points - 1 and line.starts[i + 1] < along do
		i += 1
	end
	local ax, az = points[i][1], points[i][2]
	local bx, bz = points[i + 1][1], points[i + 1][2]
	local length = line.starts[i + 1] - line.starts[i]
	local dx, dz = (bx - ax) / length, (bz - az) / length
	local t = along - line.starts[i]
	-- Right of (dx, dz) on the flat is (-dz, dx).
	return ax + dx * t - dz * across, az + dz * t + dx * across, dx, dz
end

-- How far along the line the closest point to (x, z) is, and how far to
-- its right (x, z) is (negative: to its left).
function FishSchool.project(line: Line, x: number, z: number): (number, number)
	local points = line.points
	local best, bestAlong, bestAcross = math.huge, 0, 0
	for i = 1, #points - 1 do
		local ax, az = points[i][1], points[i][2]
		local sx, sz = points[i + 1][1] - ax, points[i + 1][2] - az
		local lengthSquared = sx * sx + sz * sz
		if lengthSquared > 0 then
			local t = math.clamp(((x - ax) * sx + (z - az) * sz) / lengthSquared, 0, 1)
			local px, pz = ax + sx * t, az + sz * t
			local distance = math.sqrt((x - px) ^ 2 + (z - pz) ^ 2)
			if distance < best then
				local length = math.sqrt(lengthSquared)
				-- Right of (dx, dz) is (-dz, dx): across is the dot with that.
				local across = -(sz / length) * (x - px) + (sx / length) * (z - pz)
				best, bestAlong, bestAcross = distance, line.starts[i] + t * length, across
			end
		end
	end
	return bestAlong, bestAcross
end

-- A spot in the school: anywhere in an oval behind the lead, or for an
-- `outer` fish (build 26X) in the ring round it, out to
-- `config.outerScale` times its size, never ahead of the lead.
-- Spots are measured from the oval's middle.
local function pickSpot(config: any, random: () -> number, outer: boolean?): (number, number)
	local r = math.sqrt(random())
	if outer then
		r = 1 + (config.outerScale - 1) * random()
	end
	local angle = random() * TAU
	local middle = config.schoolFront + config.schoolBack * 0.5
	local back = middle + config.schoolBack * 0.5 * r * math.cos(angle)
	local side = config.schoolWide * 0.5 * r * math.sin(angle)
	if back < config.schoolFront then
		-- Ahead of the lead: take the same spot behind the middle instead.
		back = 2 * middle - back
	end
	return back, side
end

local function pickTarget(school: School, config: any, random: () -> number)
	local lead = school.fish[1]
	local along = FishSchool.project(school.line, lead.x, lead.z)
	if random() < config.uTurnChance then
		school.direction = -school.direction
	end
	local step = between(random, config.targetAlongMin, config.targetAlongMax)
	local goal = along + school.direction * step
	if goal > school.to or goal < school.from then
		-- End of the stretch: turn back.
		school.direction = -school.direction
		goal = along + school.direction * step
	end
	goal = math.clamp(goal, school.from, school.to)
	local across = between(random, -school.halfWidth, school.halfWidth)
	local tx, tz = FishSchool.pointAt(school.line, goal, across)
	local turn = math.abs(FishSchool.angleTo(lead.heading, math.atan2(tz - lead.z, tx - lead.x)))
	if turn >= math.rad(config.burstTurnDegrees) then
		school.burst = config.burstTime
	end
	school.targetX, school.targetZ = tx, tz
	school.retarget = between(random, config.retargetMin, config.retargetMax)
end

-- A new school at `along` studs down `line`, roaming from..to.
function FishSchool.new(
	config: any,
	line: Line,
	from: number,
	to: number,
	halfWidth: number,
	random: () -> number
): School
	local along = between(random, from, to)
	local x, z, dx, dz = FishSchool.pointAt(line, along, 0)
	local direction = if random() < 0.5 then 1 else -1
	local heading = math.atan2(dz * direction, dx * direction)
	local fish = {}
	for i = 1, config.perSchool do
		local back, side = 0, 0
		if i > 1 then
			back, side = pickSpot(config, random, i > config.perSchool - config.outerFish)
		end
		local driftBack, driftSide = back, side
		local c, s = math.cos(heading), math.sin(heading)
		fish[i] = {
			x = x - c * back - s * side,
			z = z - s * back + c * side,
			heading = heading,
			speed = config.cruiseSpeed,
			outer = i > 1 and i > config.perSchool - config.outerFish,
			delay = if i == 1 then 0 else between(random, config.delayMin, config.delayMax),
			back = back,
			side = side,
			driftBack = driftBack,
			driftSide = driftSide,
			driftTimer = between(random, config.driftMin, config.driftMax),
		}
	end
	local school: School = {
		line = line,
		from = from,
		to = to,
		halfWidth = halfWidth,
		fish = fish,
		time = 0,
		history = {},
		targetX = x,
		targetZ = z,
		retarget = 0,
		burst = 0,
		direction = direction,
	}
	pickTarget(school, config, random)
	return school
end

-- The lead as it was at `when`: x, z, heading, speed.
function FishSchool.leadAt(school: School, when: number): (number, number, number, number)
	local history = school.history
	for i = #history, 1, -1 do
		local snap = history[i]
		if snap[1] <= when then
			local after = history[i + 1]
			if after then
				local t = (when - snap[1]) / math.max(after[1] - snap[1], 1e-6)
				return snap[2] + (after[2] - snap[2]) * t,
					snap[3] + (after[3] - snap[3]) * t,
					snap[4] + FishSchool.angleTo(snap[4], after[4]) * t,
					snap[5] + (after[5] - snap[5]) * t
			end
			return snap[2], snap[3], snap[4], snap[5]
		end
	end
	local lead = school.fish[1]
	if history[1] then
		local first = history[1]
		return first[2], first[3], first[4], first[5]
	end
	return lead.x, lead.z, lead.heading, lead.speed
end

-- Pushes (x, z) back towards the middle of the river when it is past
-- the bank margin: a heading to steer for, or nil when inside.
local function bankHeading(school: School, x: number, z: number): number?
	local along, across = FishSchool.project(school.line, x, z)
	if
		math.abs(across) <= school.halfWidth
		and along >= school.from - 2
		and along <= school.to + 2
	then
		return nil
	end
	local ahead = math.clamp(along + school.direction * 6, school.from, school.to)
	local tx, tz = FishSchool.pointAt(school.line, ahead, 0)
	return math.atan2(tz - z, tx - x)
end

local function stepLead(school: School, config: any, dt: number, random: () -> number)
	local lead = school.fish[1]
	school.retarget -= dt
	local dx, dz = school.targetX - lead.x, school.targetZ - lead.z
	if school.retarget <= 0 or dx * dx + dz * dz < config.arriveDistance ^ 2 then
		pickTarget(school, config, random)
		dx, dz = school.targetX - lead.x, school.targetZ - lead.z
	end
	local goal = bankHeading(school, lead.x, lead.z) or math.atan2(dz, dx)
	lead.heading = FishSchool.turnTowards(lead.heading, goal, math.rad(config.leadTurnRate) * dt)
	local wanted = config.cruiseSpeed
	if school.burst > 0 then
		school.burst -= dt
		wanted = config.burstSpeed
	end
	-- Ease towards the wanted speed (about a third of a second).
	lead.speed += (wanted - lead.speed) * math.min(1, dt * 3)
	lead.x += math.cos(lead.heading) * lead.speed * dt
	lead.z += math.sin(lead.heading) * lead.speed * dt
end

local function stepFollower(
	school: School,
	fish: Fish,
	config: any,
	dt: number,
	random: () -> number
)
	-- Drift the spot.
	fish.driftTimer -= dt
	if fish.driftTimer <= 0 then
		fish.driftBack, fish.driftSide = pickSpot(config, random, fish.outer)
		fish.driftTimer = between(random, config.driftMin, config.driftMax)
	end
	local db, ds = fish.driftBack - fish.back, fish.driftSide - fish.side
	local dd = math.sqrt(db * db + ds * ds)
	local move = config.driftSpeed * dt
	if dd <= move then
		fish.back, fish.side = fish.driftBack, fish.driftSide
	else
		fish.back += db / dd * move
		fish.side += ds / dd * move
	end

	-- The lead as this fish sees it, a moment ago.
	local lx, lz, lh, ls = FishSchool.leadAt(school, school.time - fish.delay)
	local c, s = math.cos(lh), math.sin(lh)
	-- Right of (c, s) on the flat is (-s, c).
	local spotX = lx - c * fish.back - s * fish.side
	local spotZ = lz - s * fish.back + c * fish.side
	local vx = c * ls + (spotX - fish.x) * config.spotPull
	local vz = s * ls + (spotZ - fish.z) * config.spotPull

	-- Keep a gap.
	for _, other in school.fish do
		if other ~= fish then
			local ox, oz = fish.x - other.x, fish.z - other.z
			local d = math.sqrt(ox * ox + oz * oz)
			if d < config.gap and d > 1e-6 then
				local push = config.gapPush * (1 - d / config.gap)
				vx += ox / d * push
				vz += oz / d * push
			end
		end
	end

	local goal = math.atan2(vz, vx)
	goal = bankHeading(school, fish.x, fish.z) or goal
	fish.heading = FishSchool.turnTowards(fish.heading, goal, math.rad(config.followTurnRate) * dt)
	-- Speed: what the steer asks for, along the way the fish faces.
	local along = vx * math.cos(fish.heading) + vz * math.sin(fish.heading)
	local wanted = math.clamp(along, config.minSpeed, config.maxSpeed)
	fish.speed += (wanted - fish.speed) * math.min(1, dt * 4)
	fish.x += math.cos(fish.heading) * fish.speed * dt
	fish.z += math.sin(fish.heading) * fish.speed * dt
end

function FishSchool.step(school: School, config: any, dt: number, random: () -> number)
	school.time += dt
	stepLead(school, config, dt, random)
	local lead = school.fish[1]
	local history = school.history
	table.insert(history, { school.time, lead.x, lead.z, lead.heading, lead.speed })
	while #history > 2 and history[2][1] < school.time - config.historyTime do
		table.remove(history, 1)
	end
	for i = 2, #school.fish do
		stepFollower(school, school.fish[i], config, dt, random)
	end
end

--[[
	Splits a triangle (three { forward, up } points) into two right
	triangles, each { a, b, c } with the right angle at `a`: the foot of
	the height dropped from the corner opposite the longest side. Each
	becomes one wedge part.
]]
function FishSchool.rightTriangles(p: { number }, q: { number }, r: { number }): { { { number } } }
	local corners = { p, q, r }
	local function lengthSquared(a: { number }, b: { number }): number
		return (a[1] - b[1]) ^ 2 + (a[2] - b[2]) ^ 2
	end
	-- Longest side is opposite corner `top`.
	local top, longest = 1, -1
	for i = 1, 3 do
		local a, b = corners[i % 3 + 1], corners[(i + 1) % 3 + 1]
		local l = lengthSquared(a, b)
		if l > longest then
			top, longest = i, l
		end
	end
	local apex = corners[top]
	local a, b = corners[top % 3 + 1], corners[(top + 1) % 3 + 1]
	local sx, sy = b[1] - a[1], b[2] - a[2]
	local t = ((apex[1] - a[1]) * sx + (apex[2] - a[2]) * sy) / longest
	local foot = { a[1] + sx * t, a[2] + sy * t }
	return { { foot, a, apex }, { foot, b, apex } }
end

return table.freeze(FishSchool)
