--[[
	The flying bats' paths (build 27A): each is a closed loop through a few
	points (Config/BatPaths), smoothed as a Catmull-Rom curve and cut into
	points an even step apart, so the server and every client find the
	same place on it from the distance flown. Also the height of a fright,
	the shed tuck and the bank into turns. Pure: takes Config values as
	arguments.
]]

local BatFlight = {}

export type Path = {
	x: { number },
	z: { number },
	count: number,
	-- Studs between points, and round the whole loop.
	step: number,
	length: number,
}

-- How many pieces each curve segment is cut into before it is measured.
local PIECES = 40

-- A point on the Catmull-Rom segment from p1 to p2 (p0 and p3 either side)
-- at `t` (0 to 1).
local function catmull(p0: number, p1: number, p2: number, p3: number, t: number): number
	return 0.5
		* (
			2 * p1
			+ (p2 - p0) * t
			+ (2 * p0 - 5 * p1 + 4 * p2 - p3) * t * t
			+ (3 * p1 - p0 - 3 * p2 + p3) * t * t * t
		)
end

-- The closed loop through `points` ({ x, z }), cut into points about
-- `step` studs apart (evenly: the step is fitted to the loop's length).
-- The first point is points[1].
function BatFlight.sample(points: { { number } }, step: number): Path
	local count = #points
	local denseX, denseZ = {}, {}
	for i = 1, count do
		local p0 = points[(i - 2) % count + 1]
		local p1 = points[i]
		local p2 = points[i % count + 1]
		local p3 = points[(i + 1) % count + 1]
		for k = 0, PIECES - 1 do
			local t = k / PIECES
			table.insert(denseX, catmull(p0[1], p1[1], p2[1], p3[1], t))
			table.insert(denseZ, catmull(p0[2], p1[2], p2[2], p3[2], t))
		end
	end
	-- Distance round the loop to each dense point (the loop closes back
	-- to the first).
	local along = { 0 }
	local dense = #denseX
	for i = 2, dense + 1 do
		local j = (i - 1) % dense + 1
		local gap = math.sqrt((denseX[j] - denseX[i - 1]) ^ 2 + (denseZ[j] - denseZ[i - 1]) ^ 2)
		along[i] = along[i - 1] + gap
	end
	local length = along[dense + 1]
	local samples = math.max(3, math.ceil(length / step))
	local even = length / samples
	local xs, zs = {}, {}
	local i = 1
	for n = 0, samples - 1 do
		local want = n * even
		while along[i + 1] < want do
			i += 1
		end
		local span = along[i + 1] - along[i]
		local f = if span > 0 then (want - along[i]) / span else 0
		local j = i % dense + 1
		xs[n + 1] = denseX[i] + (denseX[j] - denseX[i]) * f
		zs[n + 1] = denseZ[i] + (denseZ[j] - denseZ[i]) * f
	end
	return { x = xs, z = zs, count = samples, step = even, length = length }
end

-- Where along the loop's points `distance` falls: the point before it, the
-- one after (both wrapping round) and the share of the way between.
local function locate(path: Path, distance: number): (number, number, number)
	local at = (distance % path.length) / path.step
	local index = math.floor(at)
	local f = at - index
	local a = index % path.count + 1
	local b = (index + 1) % path.count + 1
	return a, b, f
end

-- The point `distance` studs round the loop from its start, and the way
-- it is heading there (a unit x, z).
function BatFlight.at(path: Path, distance: number): (number, number, number, number)
	local a, b, f = locate(path, distance)
	local x = path.x[a] + (path.x[b] - path.x[a]) * f
	local z = path.z[a] + (path.z[b] - path.z[a]) * f
	local dx, dz = path.x[b] - path.x[a], path.z[b] - path.z[a]
	local size = math.sqrt(dx * dx + dz * dz)
	if size < 1e-6 then
		return x, z, 1, 0
	end
	return x, z, dx / size, dz / size
end

-- A value kept for each of the loop's points (like a height), `distance`
-- studs round, blended between the points either side.
function BatFlight.valueAt(path: Path, values: { number }, distance: number): number
	local a, b, f = locate(path, distance)
	return values[a] + (values[b] - values[a]) * f
end

-- How fast the loop turns at `distance` (radians a stud), from the way
-- it heads `span` studs before to `span` after. Positive turns from +x
-- towards +z.
function BatFlight.turn(path: Path, distance: number, span: number): number
	local _, _, ax, az = BatFlight.at(path, distance - span)
	local _, _, bx, bz = BatFlight.at(path, distance + span)
	local angle = math.atan2(ax * bz - az * bx, ax * bx + az * bz)
	return angle / (2 * span)
end

--[[
	The loop bent round the players' trees at `spots` ({ x, z } each): wherever
	it comes within `clear` studs of one its points move aside, easing out and
	back over one of `blends` studs (the first that works, no steeper than
	`steepest` studs aside a stud), on the side it already passes if it can. One
	bend goes round trees that stand close together. The points keep their
	number, so `distance` round the loop means the same place on both.
	`blocked(x, z)` says where a bat can't be. Also returns how many stretches
	had no way round; those are left as they were.
]]
function BatFlight.bend(
	path: Path,
	spots: { { number } },
	clear: number,
	blends: { number },
	steepest: number,
	blocked: (number, number) -> boolean
): (Path, number)
	local count = path.count
	-- How far a point is from the nearest tree, and which that is.
	local function gap(px: number, pz: number): (number, { number }?)
		local best, nearest = math.huge, nil
		for _, spot in spots do
			local away = math.sqrt((px - spot[1]) ^ 2 + (pz - spot[2]) ^ 2)
			if away < best then
				best, nearest = away, spot
			end
		end
		return best, nearest
	end
	local function index(n: number): number
		return (n - 1) % count + 1
	end
	local near = {}
	for n = 1, count do
		if gap(path.x[n], path.z[n]) < clear then
			table.insert(near, n)
		end
	end
	if #near == 0 then
		return path, 0
	end
	-- The stretches too close to a tree; ones with little between them are one.
	local join = math.ceil(2 * blends[#blends] / path.step)
	local runs = {}
	for _, n in near do
		local last = runs[#runs]
		if last and n - last[2] <= join then
			last[2] = n
		else
			table.insert(runs, { n, n })
		end
	end
	if #runs > 1 and runs[1][1] + count - runs[#runs][2] <= join then
		runs[#runs][2] = runs[1][2] + count
		table.remove(runs, 1)
	end
	local xs, zs = table.clone(path.x), table.clone(path.z)

	local function bendRun(first: number, last: number): boolean
		local closest, best = first, math.huge
		for n = first, last do
			local away = gap(xs[index(n)], zs[index(n)])
			if away < best then
				closest, best = n, away
			end
		end
		local ahead, behind = index(closest + 1), index(closest - 1)
		local dx, dz = xs[ahead] - xs[behind], zs[ahead] - zs[behind]
		local size = math.max(math.sqrt(dx * dx + dz * dz), 1e-6)
		local nx, nz = -dz / size, dx / size
		local at = index(closest)
		local _, spot = gap(xs[at], zs[at])
		if spot and (xs[at] - spot[1]) * nx + (zs[at] - spot[2]) * nz < 0 then
			nx, nz = -nx, -nz
		end
		-- All the way aside from `from` to `to`.
		local shrink = math.min(math.floor((last - first) / 2), math.floor(clear / 2 / path.step))
		local from, to = first + shrink, last - shrink
		for _, blend in blends do
			local reach = shrink + math.ceil(blend / path.step)
			if to - from + reach * 2 >= count then
				continue
			end
			for _, side in { 1, -1 } do
				for tenths = 1, 25 do
					local much = side * clear * tenths / 10
					if math.abs(much) * math.pi / 2 / (reach * path.step) > steepest then
						break
					end
					local ok, wide = true, true
					local newX, newZ = {}, {}
					for n = from - reach, to + reach do
						local i = index(n)
						local off = math.max(from - n, n - to, 0)
						local f = math.cos(math.pi / 2 * off / reach) ^ 2
						local px, pz = xs[i] + nx * much * f, zs[i] + nz * much * f
						newX[i], newZ[i] = px, pz
						if gap(px, pz) < clear - 0.25 then
							ok, wide = false, false
							break
						elseif math.abs(much * f) > 1 and blocked(px, pz) then
							ok = false
							break
						end
					end
					if ok then
						for i, px in newX do
							xs[i], zs[i] = px, newZ[i]
						end
						return true
					elseif wide then
						-- In something else: try the other side.
						break
					end
				end
			end
		end
		return false
	end

	local stuck = 0
	for _, run in runs do
		if not bendRun(run[1], run[2]) then
			stuck += 1
		end
	end
	return { x = xs, z = zs, count = count, step = path.step, length = path.length }, stuck
end

-- How far over the change to a newly bent loop is, eased (0 to 1).
function BatFlight.over(seconds: number, whole: number): number
	local share = math.clamp(seconds / whole, 0, 1)
	return share * share * (3 - 2 * share)
end

-- A list of numbers `share` of the way from `from` to `to`.
function BatFlight.blend(from: { number }, to: { number }, share: number): { number }
	local list = table.create(#to)
	for n, value in to do
		list[n] = from[n] + (value - from[n]) * share
	end
	return list
end

-- The loop `share` of the way from `from` to `to`, to start the next change
-- from if one comes before the last is over.
function BatFlight.mix(from: Path, to: Path, share: number): Path
	return {
		x = BatFlight.blend(from.x, to.x, share),
		z = BatFlight.blend(from.z, to.z, share),
		count = to.count,
		step = to.step,
		length = to.length,
	}
end

-- Where `distance` is on the way from loop `from` to loop `to` (the same loop
-- before and after bending), `share` (0 to 1) of the way over, and the heading.
function BatFlight.between(
	from: Path,
	to: Path,
	share: number,
	distance: number
): (number, number, number, number)
	local bx, bz, bdx, bdz = BatFlight.at(to, distance)
	if share >= 1 or from == to then
		return bx, bz, bdx, bdz
	end
	local f = share
	local ax, az, adx, adz = BatFlight.at(from, distance)
	local dx, dz = adx + (bdx - adx) * f, adz + (bdz - adz) * f
	local size = math.sqrt(dx * dx + dz * dz)
	if size < 1e-6 then
		dx, dz, size = bdx, bdz, 1
	end
	return ax + (bx - ax) * f, az + (bz - az) * f, dx / size, dz / size
end

-- Values round a loop (one a point) eased so they rise before a high
-- point and fall after it: the highest within `reach` points either side,
-- then the mean of those within `reach` either side. The loop wraps.
function BatFlight.ease(values: { number }, reach: number): { number }
	local count = #values
	local highest = {}
	for i = 1, count do
		local top = values[i]
		for k = -reach, reach do
			top = math.max(top, values[(i - 1 + k) % count + 1])
		end
		highest[i] = top
	end
	local eased = {}
	for i = 1, count do
		local sum = 0
		for k = -reach, reach do
			sum += highest[(i - 1 + k) % count + 1]
		end
		eased[i] = sum / (2 * reach + 1)
	end
	return eased
end

-- A fright's height as a share of its climb (0 to 1), `elapsed` seconds
-- in: up over `climb` seconds, then back down over `glide`, eased at both
-- ends. 0 before and after.
function BatFlight.lift(elapsed: number, climb: number, glide: number): number
	if elapsed <= 0 or elapsed >= climb + glide then
		return 0
	end
	local f = if elapsed < climb then elapsed / climb else 1 - (elapsed - climb) / glide
	return f * f * (3 - 2 * f)
end

-- How far into a door tuck a bat at (x, z) is (0 to 1), for a shed box
-- { x0, z0, x1, z1 } with a door in the middle of each end wall (x0 and
-- x1): 1 within `margin` studs of either door, easing to 0 over the next
-- `ease` studs (build 27G, Wylie: folded at each door, a glide inside).
function BatFlight.doorTuck(box: any, margin: number, ease: number, x: number, z: number): number
	local middle = (box.z0 + box.z1) / 2
	local out = math.huge
	for _, doorX in { box.x0, box.x1 } do
		out = math.min(out, math.sqrt((x - doorX) ^ 2 + (z - middle) ^ 2))
	end
	local f = math.clamp((margin + ease - out) / ease, 0, 1)
	return f * f * (3 - 2 * f)
end

-- Whether (x, z) is inside the box { x0, z0, x1, z1 }.
function BatFlight.inBox(box: any, x: number, z: number): boolean
	return x >= box.x0 and x <= box.x1 and z >= box.z0 and z <= box.z1
end

-- The roll into a turn (degrees) for a `turn` of radians a stud:
-- `perTurn` degrees of roll for each degree a stud, up to `most`.
function BatFlight.bank(turn: number, perTurn: number, most: number): number
	return math.clamp(math.deg(turn) * perTurn, -most, most)
end

return BatFlight
