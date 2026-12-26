--[[
	Targeting: bites go where the player clicks or taps.

	A candidate is { key = any, x, y, z, radius }. Distances to a candidate
	are measured to its edge, so big targets are easier to reach and to hit.
	One with a `body` (a list of balls, see bodyAt) is clicked by any of them,
	and reached from any part of the attacker's own body, `mine` (build 35A:
	from middle to middle, two big plants nose to nose were out of reach).
	Bites and melee power ups reach an oval round the attacker instead, its
	`area` (build 36H, see areaAt).
]]

local Aim = {}

export type Ball = { x: number, y: number, z: number, radius: number }
export type Candidate = {
	key: any,
	x: number,
	y: number,
	z: number,
	radius: number,
	body: { Ball }?,
	-- Always in reach of a bite (the bat over the top platform, for a plant
	-- standing on it).
	close: boolean?,
}
-- Where bites reach, in the world: `front`, `side` and `behind` studs round
-- (x, z), and `height` over and under y.
export type Area = {
	x: number,
	y: number,
	z: number,
	lookX: number,
	lookZ: number,
	front: number,
	side: number,
	behind: number,
	height: number,
}
-- The attacker's own radius and body, and its bite area if it is biting.
export type Mine = { radius: number, body: { Ball }, area: Area? }
export type Point = { x: number, y: number, z: number }

-- Gap from a point to the candidate's edge (0 when inside it).
function Aim.gap(candidate: Candidate, from: Point): number
	local dx, dy, dz = candidate.x - from.x, candidate.y - from.y, candidate.z - from.z
	return math.max(0, math.sqrt(dx * dx + dy * dy + dz * dz) - candidate.radius)
end

-- A plant's body in the world: `balls` (Config/Plants.bodies for its level)
-- at `scale`, with its root part at (x, y, z), `rootHeight` over its feet at
-- scale 1, facing (lookX, lookZ), a flat unit direction.
function Aim.bodyAt(
	balls: { any },
	scale: number,
	rootHeight: number,
	x: number,
	y: number,
	z: number,
	lookX: number,
	lookZ: number
): { Ball }
	local body = {}
	for i, ball in balls do
		local ahead = ball.ahead * scale
		body[i] = {
			x = x + lookX * ahead,
			y = y + (ball.up - rootHeight) * scale,
			z = z + lookZ * ahead,
			radius = ball.radius * scale,
		}
	end
	return body
end

-- The ball of a body whose edge is nearest to a point, and how far away that
-- is (negative inside it).
function Aim.nearestBall(body: { Ball }, from: Point): (Ball, number)
	local best, bestGap = body[1], math.huge
	for _, ball in body do
		local dx, dy, dz = ball.x - from.x, ball.y - from.y, ball.z - from.z
		local gap = math.sqrt(dx * dx + dy * dy + dz * dz) - ball.radius
		if gap < bestGap then
			best, bestGap = ball, gap
		end
	end
	return best, bestGap
end

-- How far apart two bodies are, edge to edge (negative if they touch).
function Aim.bodyGap(a: { Ball }, b: { Ball }): number
	local best = math.huge
	for _, ball in a do
		local _, gap = Aim.nearestBall(b, ball)
		best = math.min(best, gap - ball.radius)
	end
	return best
end

-- A level's bite area (one of Config/Combat.biteAreas) in the world, for a
-- plant of `scale` with its root part at (x, y, z), facing (lookX, lookZ), a
-- flat unit direction. `extra` studs are added all round.
function Aim.areaAt(
	oval: any,
	scale: number,
	height: number,
	x: number,
	y: number,
	z: number,
	lookX: number,
	lookZ: number,
	extra: number?
): Area
	local more = extra or 0
	local ahead = oval.ahead * scale
	return {
		x = x + lookX * ahead,
		y = y,
		z = z + lookZ * ahead,
		lookX = lookX,
		lookZ = lookZ,
		front = oval.front + more,
		side = oval.side + more,
		behind = oval.behind + more,
		height = height + more,
	}
end

-- A flat spot as seen from the middle of an area's oval: how far ahead and
-- to the side it is, as shares of the oval's size grown by `radius` (the
-- oval's edge is 1 away).
local function inOval(area: Area, x: number, z: number, radius: number): (number, number)
	local dx, dz = x - area.x, z - area.z
	local ahead = dx * area.lookX + dz * area.lookZ - (area.front - area.behind) / 2
	local aside = dz * area.lookX - dx * area.lookZ
	return ahead / ((area.front + area.behind) / 2 + radius), aside / (area.side + radius)
end

-- Whether any part of the candidate is in a bite area.
function Aim.inArea(area: Area, candidate: Candidate): boolean
	if candidate.close then
		return true
	end
	for _, ball in candidate.body or { candidate :: any } do
		local u, v = inOval(area, ball.x, ball.z, ball.radius)
		if u * u + v * v <= 1 and math.abs(ball.y - area.y) - ball.radius <= area.height then
			return true
		end
	end
	return false
end

-- Whether a plant at `from` reaches the candidate: in its bite `area`, or
-- without one `reach` from its middle, or for a candidate with a body `reach`
-- less its own `radius` from edge to edge.
function Aim.reaches(candidate: Candidate, from: Point, reach: number, mine: Mine?): boolean
	if mine and mine.area then
		return Aim.inArea(mine.area, candidate)
	end
	if Aim.gap(candidate, from) <= reach then
		return true
	end
	return mine ~= nil
		and candidate.body ~= nil
		and Aim.bodyGap(mine.body, candidate.body) <= reach - mine.radius
end

-- The candidate under a click: the one closest to the ray from `origin`
-- along the unit vector `direction`, within `slack` studs of the ray, and
-- within `reach` of the plant at `from` (see reaches). Ties go to the nearer
-- one.
function Aim.pickOnRay(
	candidates: { Candidate },
	origin: Point,
	direction: Point,
	from: Point,
	reach: number,
	slack: number,
	mine: Mine?
): Candidate?
	local best: Candidate? = nil
	local bestOff, bestAlong = math.huge, math.huge
	for _, candidate in candidates do
		if not Aim.reaches(candidate, from, reach, mine) then
			continue
		end
		for _, ball in candidate.body or { candidate :: any } do
			local cx, cy, cz = ball.x - origin.x, ball.y - origin.y, ball.z - origin.z
			local along = cx * direction.x + cy * direction.y + cz * direction.z
			if along > 0 then
				local px = cx - direction.x * along
				local py = cy - direction.y * along
				local pz = cz - direction.z * along
				local off = math.max(0, math.sqrt(px * px + py * py + pz * pz) - ball.radius)
				if off <= slack and (off < bestOff or (off == bestOff and along < bestAlong)) then
					best, bestOff, bestAlong = candidate, off, along
				end
			end
		end
	end
	return best
end

-- The nearest candidate within `reach` of `from` (phones highlight this one,
-- since there is no mouse to hover with). With a bite area it is the nearest
-- to what bites, which on big plants is the head.
function Aim.nearest(candidates: { Candidate }, from: Point, reach: number, mine: Mine?): Candidate?
	local best: Candidate? = nil
	local bestGap = math.huge
	local middle = if mine and mine.area then mine.area :: Point else from
	for _, candidate in candidates do
		local gap = Aim.gap(candidate, middle)
		if gap < bestGap and Aim.reaches(candidate, from, reach, mine) then
			best, bestGap = candidate, gap
		end
	end
	return best
end

-- Where a miss lands: the clicked point, pulled in towards the plant to the
-- edge of its bite area, so a snap at the air happens where it could bite.
function Aim.missPoint(area: Area, point: Point): Point
	local u, v = inOval(area, point.x, point.z, 0)
	if u * u + v * v <= 1 then
		return point
	end
	-- Along the line from the area's own point (u0, 0) to the click, how much
	-- of the way the edge is.
	local u0 = inOval(area, area.x, area.z, 0)
	local du = u - u0
	local a, b, c = du * du + v * v, u0 * du, u0 * u0 - 1
	local share = (math.sqrt(b * b - a * c) - b) / a
	return {
		x = area.x + (point.x - area.x) * share,
		y = point.y,
		z = area.z + (point.z - area.z) * share,
	}
end

return table.freeze(Aim)
