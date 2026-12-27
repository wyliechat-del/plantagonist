--[[
	How the Centipede's dash looks (build 45, Wylie's chart: small yellow
	lightning near the feet): the pieces to draw from the time alone, for the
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

-- A steady "random" number from 0 to 1 for piece `i`.
local function chance(i: number, salt: number): number
	local value = math.sin(i * 127.1 + salt * 311.7) * 43758.5453
	return value - math.floor(value)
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
				local go = to - from
				local far = vector.magnitude(go)
				local thin = thick * (1 - 0.6 * (j - 1) / look.joints)
				table.insert(pieces, {
					kind = "bolt",
					p = (from + to) / 2,
					-- A little longer, so the corners close.
					size = vector.create(thin, thin, far + thin * 0.6),
					along = go / far,
					colour = if j == 1 then look.light else look.colour,
					see = 0,
				})
				from = to
			end
		end
	end
	return pieces
end

return table.freeze(DashLook)
