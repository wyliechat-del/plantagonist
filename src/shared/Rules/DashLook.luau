--[[
	How the Centipede's dash looks (build 45, Wylie's chart: small yellow
	lightning near the feet, and a trail of it behind): the pieces to draw from the time alone, for the
	client's AttackLooks and the preview films. Sizes are Config/PowerUpLooks.dash.
]]
local DashLook = {}

export type Piece = {
	kind: string,
	p: vector,
	size: vector,
	along: vector?,
	colour: { number },
	see: number,
}

-- A place the dash went over: where on the ground, when, and its number.
export type Spot = { p: vector, at: number, id: number }

-- A steady "random" number from 0 to 1 for piece `i`.
local function chance(i: number, salt: number): number
	local value = math.sin(i * 127.1 + salt * 311.7) * 43758.5453
	return value - math.floor(value)
end

-- One straight piece of a bolt.
local function rod(from: vector, to: vector, thick: number, colour: { number }): Piece
	local go = to - from
	local far = math.max(vector.magnitude(go), 0.001)
	return {
		kind = "bolt",
		p = (from + to) / 2,
		-- A little longer, so the corners close.
		size = vector.create(thick, thick, far + thick * 0.6),
		along = go / far,
		colour = colour,
		see = 0,
	}
end

-- The bolts round a plant of size `scale`, `t` seconds into the `lasts` its
-- dash lasts. `feet` are where its feet are now, and `ground` how high the
-- ground is there. Each bolt springs from a foot, runs outward in a zigzag
-- and is gone in `boltSeconds`; the next one goes another way.
function DashLook.sparks(
	look: any,
	scale: number,
	feet: { vector },
	ground: number,
	t: number,
	lasts: number
): { Piece }
	local pieces: { Piece } = {}
	if t < 0 or t >= lasts or #feet == 0 then
		return pieces
	end
	-- They die down at the end.
	local left = math.clamp((lasts - t) / look.fadeSeconds, 0, 1)
	for i = 1, look.bolts do
		local turn = t / look.boltSeconds + i / look.bolts
		local age = turn % 1
		local seed = i + math.floor(turn) * look.bolts
		if chance(seed, 1) < left then
			local foot = feet[(seed - 1) % #feet + 1]
			local way = chance(seed, 2) * math.pi * 2
			local out = vector.create(math.cos(way), 0, math.sin(way))
			local side = vector.create(-out.z, 0, out.x)
			local step = look.long * (0.6 + 0.4 * chance(seed, 3)) / look.joints * scale
			local from = vector.create(foot.x, ground + look.low * scale, foot.z)
			-- It shoots out, then goes from thick to thin.
			local shown = math.min(look.joints, math.ceil(age / look.shoot * look.joints))
			local thick = look.thick * (1 - age * 0.7) * scale
			for j = 1, shown do
				local swing = (if j % 2 == 0 then 1 else -1) * look.zigzag * scale
				local across = swing * (0.5 + 0.5 * chance(seed, 10 + j))
				local high = look.low + look.high * chance(seed, 30 + j)
				local base = vector.create(foot.x, ground + high * scale, foot.z)
				local to = base + out * (step * j) + side * across
				local thin = thick * (1 - 0.6 * (j - 1) / look.joints)
				table.insert(
					pieces,
					rod(from, to, thin, if j == 1 then look.light else look.colour)
				)
				from = to
			end
		end
	end
	return pieces
end

-- How long the trail of a plant of size `scale` stays, in seconds.
function DashLook.trailSeconds(look: any, scale: number): number
	return look.trail.seconds + look.trail.secondsPerScale * scale
end

-- Keeps `spots`, the places a dash went over, up to date: forgets the old ones
-- and, while it is `on`, adds `p` (on the ground under the plant) once that
-- is far enough from the last.
function DashLook.follow(
	look: any,
	scale: number,
	spots: { Spot },
	p: vector,
	now: number,
	on: boolean
)
	while spots[1] and now - spots[1].at >= DashLook.trailSeconds(look, scale) do
		table.remove(spots, 1)
	end
	local last = spots[#spots]
	if on and (last == nil or vector.magnitude(p - last.p) >= look.trail.gap * scale) then
		table.insert(spots, { p = p, at = now, id = if last then last.id + 1 else 1 })
	end
end

-- The trail: jagged lines over `spots`, one each side of the way the plant
-- went, that jump about and get thinner and more broken as they get older.
function DashLook.trail(look: any, scale: number, spots: { Spot }, now: number): { Piece }
	local T = look.trail
	local pieces: { Piece } = {}
	local jump = math.floor(now / look.boltSeconds) % 1000
	local lasts = DashLook.trailSeconds(look, scale)
	for line = 1, T.lines do
		local from: vector?
		for i, spot in spots do
			local before, after = spots[math.max(i - 1, 1)], spots[math.min(i + 1, #spots)]
			local go = after.p - before.p
			local far = math.sqrt(go.x * go.x + go.z * go.z)
			if far < 0.001 then
				continue
			end
			local side = vector.create(-go.z / far, 0, go.x / far)
			local seed = spot.id * T.lines + line + jump * 13
			local out = ((line - 1) / math.max(T.lines - 1, 1) - 0.5) * T.wide
			local swing = (chance(seed, 41) - 0.5) * 2 * T.swing
			local high = look.low + T.high * chance(seed, 42)
			local to = spot.p + side * ((out + swing) * scale) + vector.create(0, high * scale, 0)
			local left = 1 - math.clamp((now - spot.at) / lasts, 0, 1)
			if from and chance(seed, 43) < left * 1.5 then
				local thick = look.thick * scale * (0.35 + 0.65 * left)
				table.insert(pieces, rod(from, to, thick, look.colour))
			end
			from = to
		end
	end
	return pieces
end

return table.freeze(DashLook)
