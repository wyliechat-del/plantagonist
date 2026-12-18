--[[
	Model motions from the creature previews (scripts/models/preview), so
	the game moves models the way the preview clips showed them.
]]

local Motion = {}

-- A bounce at time `t` (seconds): a smooth hop `height` high, then on
-- landing a squish to `squash` of full height and back over the last
-- `squashShare` of each `seconds`. Returns the hop and the height scale.
function Motion.bounce(
	t: number,
	seconds: number,
	height: number,
	squash: number,
	squashShare: number
): (number, number)
	local cycle = (t / seconds) % 1
	local air = 1 - squashShare
	if cycle < air then
		return height * math.sin(math.pi * cycle / air), 1
	end
	return 0, 1 - (1 - squash) * math.sin(math.pi * (cycle - air) / squashShare)
end

-- A flap at time `t`: back and forth between `from` and `to` degrees once
-- every `seconds`.
function Motion.flap(t: number, seconds: number, from: number, to: number): number
	local cycle = t / seconds
	return from + (to - from) * (1 - math.cos(2 * math.pi * cycle)) / 2
end

-- Keyframes (as in the previews' `keys` mover) at `share` (0 to 1) of an
-- event: each key is { share, offset { x, y, z }, scale { x, y, z }, turn
-- (degrees about up), opacity? }, eased in and out between keys (or
-- blended straight with `linear`, for dense keys like the mantis's legs).
-- Returns the offset, the scale (as { x, y, z }), the turn and the opacity
-- (1 when the keys don't say).
function Motion.keys(
	keys: { any },
	share: number,
	linear: boolean?
): ({ number }, { number }, number, number)
	-- The last key at or before `share` (below the last key), by halves.
	local lo, hi = 1, math.max(1, #keys - 1)
	while lo < hi do
		local mid = (lo + hi + 1) // 2
		if share > keys[mid][1] then
			lo = mid
		else
			hi = mid - 1
		end
	end
	local i = lo
	local a, b = keys[i], keys[i + 1] or keys[i]
	local span = b[1] - a[1]
	local f = if span > 0 then math.clamp((share - a[1]) / span, 0, 1) else 1
	if not linear then
		f = f * f * (3 - 2 * f)
	end
	local function mix(x: number, y: number): number
		return x + (y - x) * f
	end
	local offset = { mix(a[2][1], b[2][1]), mix(a[2][2], b[2][2]), mix(a[2][3], b[2][3]) }
	local scale = { mix(a[3][1], b[3][1]), mix(a[3][2], b[3][2]), mix(a[3][3], b[3][3]) }
	local turn = mix(a[4] or 0, b[4] or 0)
	local opacity = if a[5] ~= nil then mix(a[5], b[5] or a[5]) else 1
	return offset, scale, turn, opacity
end

-- Spherical blend between quaternions `a` and `b` ({ x, y, z, w }) by `f`
-- (0 is `a`, 1 is `b`), the short way round. Returns { x, y, z, w }.
function Motion.slerp(a: { number }, b: { number }, f: number): { number }
	local dot = a[1] * b[1] + a[2] * b[2] + a[3] * b[3] + a[4] * b[4]
	local sign = 1
	if dot < 0 then
		dot, sign = -dot, -1
	end
	local wa, wb
	if dot > 0.9995 then
		-- Nearly the same turn: a straight blend is close enough.
		wa, wb = 1 - f, f
	else
		local angle = math.acos(dot)
		local s = math.sin(angle)
		wa, wb = math.sin((1 - f) * angle) / s, math.sin(f * angle) / s
	end
	wb *= sign
	local q = {
		a[1] * wa + b[1] * wb,
		a[2] * wa + b[2] * wb,
		a[3] * wa + b[3] * wb,
		a[4] * wa + b[4] * wb,
	}
	local length = math.sqrt(q[1] ^ 2 + q[2] ^ 2 + q[3] ^ 2 + q[4] ^ 2)
	return { q[1] / length, q[2] / length, q[3] / length, q[4] / length }
end

-- A pose from flat keys (Config/SnakeMoves: { share, offset x, y, z, scale
-- x, y, z, quaternion x, y, z, w, opacity? }) at `share` (0 to 1). Dense
-- `linear` keys blend straight; others ease in and out. `blend` (0 to 1,
-- default 1) eases the whole pose towards rest (no offset, scale 1, no
-- turn), as the preview's stillBlend does. Returns the offset, the scale,
-- the quaternion and the opacity (1 when the keys don't say).
function Motion.pose(
	keys: { { number } },
	share: number,
	linear: boolean,
	blend: number?
): ({ number }, { number }, { number }, number)
	-- The last key at or before `share` (keys are in order of share).
	local low, high = 1, math.max(#keys - 1, 1)
	while low < high do
		local middle = (low + high + 1) // 2
		if keys[middle][1] <= share then
			low = middle
		else
			high = middle - 1
		end
	end
	local a, b = keys[low], keys[low + 1] or keys[low]
	local span = b[1] - a[1]
	local f = if span > 0 then math.clamp((share - a[1]) / span, 0, 1) else 1
	if not linear then
		f = f * f * (3 - 2 * f)
	end
	local amount = blend or 1
	local function mix(i: number): number
		return a[i] + (b[i] - a[i]) * f
	end
	local offset = { mix(2) * amount, mix(3) * amount, mix(4) * amount }
	local scale = {
		1 + (mix(5) - 1) * amount,
		1 + (mix(6) - 1) * amount,
		1 + (mix(7) - 1) * amount,
	}
	local turn = Motion.slerp({ a[8], a[9], a[10], a[11] }, { b[8], b[9], b[10], b[11] }, f)
	if amount < 1 then
		turn = Motion.slerp({ 0, 0, 0, 1 }, turn, amount)
	end
	local opacity = if a[12] ~= nil then mix(12) else 1
	return offset, scale, turn, opacity
end

-- How much a move that rests during an event (the snake's slither while
-- it is coiled) still shows, `elapsed` seconds into an event `seconds`
-- long: 1 at the start, eased out to 0 over `blendSeconds`, and back in
-- over the event's last `blendSeconds`.
function Motion.stillBlend(elapsed: number, seconds: number, blendSeconds: number): number
	local out = 1 - elapsed / blendSeconds
	local back = (elapsed - (seconds - blendSeconds)) / blendSeconds
	return math.clamp(math.max(out, back), 0, 1)
end

-- The entry spin: the turn (radians) at time `t` of a spin lasting
-- `seconds` that goes round `turns` times, fast at first and slowing to a
-- stop.
function Motion.spin(t: number, seconds: number, turns: number): number
	local share = math.clamp(t / seconds, 0, 1)
	local eased = 1 - (1 - share) ^ 3
	return eased * turns * 2 * math.pi
end

-- A rock at time `t`: `swing` degrees either side of upright, once every
-- `seconds`, shrinking by `shrink` at the ends of the swing and back to
-- full size when upright. Returns the angle (degrees) and the size scale.
function Motion.rock(t: number, seconds: number, swing: number, shrink: number): (number, number)
	local s = math.sin(2 * math.pi * t / seconds)
	return swing * s, 1 - shrink * math.abs(s)
end

-- The tilt of a ring of points { x, y, z } (a cloud's puffs): fits the
-- flat plane y = a x + b z + c through them. Returns the plane's up
-- direction { x, y, z } (unit length, y > 0) and the points' middle. Two
-- or fewer points, or points in a line, give straight up.
function Motion.flatTilt(points: { { number } }): ({ number }, { number })
	local count = #points
	local mx, my, mz = 0, 0, 0
	for _, p in points do
		mx += p[1]
		my += p[2]
		mz += p[3]
	end
	if count == 0 then
		return { 0, 1, 0 }, { 0, 0, 0 }
	end
	mx, my, mz = mx / count, my / count, mz / count
	local sxx, sxz, szz, sxy, szy = 0, 0, 0, 0, 0
	for _, p in points do
		local dx, dy, dz = p[1] - mx, p[2] - my, p[3] - mz
		sxx += dx * dx
		sxz += dx * dz
		szz += dz * dz
		sxy += dx * dy
		szy += dz * dy
	end
	local det = sxx * szz - sxz * sxz
	if count < 3 or math.abs(det) < 1e-9 then
		return { 0, 1, 0 }, { mx, my, mz }
	end
	local a = (sxy * szz - szy * sxz) / det
	local b = (szy * sxx - sxy * sxz) / det
	local length = math.sqrt(a * a + 1 + b * b)
	return { -a / length, 1 / length, -b / length }, { mx, my, mz }
end

-- A gate hit from behind at time `t` (seconds since the hit): it jolts
-- open to `degrees` over `openSeconds` (fast, eased out), is stopped, and
-- swings back shut over `closeSeconds` with one small rebound. Returns
-- the opening in degrees, 0 before the hit and after it settles.
function Motion.jolt(t: number, degrees: number, openSeconds: number, closeSeconds: number): number
	if t <= 0 or t >= openSeconds + closeSeconds then
		return 0
	end
	if t < openSeconds then
		return degrees * math.sin(t / openSeconds * math.pi / 2)
	end
	local share = (t - openSeconds) / closeSeconds
	-- Falls to shut at 1/3 of the way, opens a little and shuts again.
	return degrees * (1 - share) ^ 2 * math.abs(math.cos(share * math.pi * 1.5))
end

-- How far a landing spread has gone at time `t` (0 to 1): nothing while a
-- bounce is in the air, then out and back during the landing squish (the
-- last `squashShare` of each `seconds`), like the previews' `spread` mover.
function Motion.spread(t: number, seconds: number, squashShare: number): number
	local cycle = (t / seconds) % 1
	local air = 1 - squashShare
	if cycle < air then
		return 0
	end
	return math.sin(math.pi * (cycle - air) / squashShare)
end

-- A skunk puff (build 26O), `age` seconds after it was made: how many
-- seconds of its flight it has flown (it stops at `stopAt`), its diameter
-- (from `size` to `sizeEnd` over `grow` seconds, fast at first) and its
-- opacity (`see` until the last `fade` share of its `life`, then down to
-- 0). nil once its life is over.
function Motion.puff(
	age: number,
	puff: {
		stopAt: number,
		size: number,
		sizeEnd: number,
		grow: number,
		life: number,
		fade: number,
	},
	see: number
): (number?, number, number)
	if age < 0 or age > puff.life then
		return nil, 0, 0
	end
	local grown = math.sqrt(math.min(1, age / puff.grow))
	local left = 1 - age / puff.life
	return math.min(age, puff.stopAt),
		puff.size + (puff.sizeEnd - puff.size) * grown,
		see * math.min(1, left / puff.fade)
end

-- Turns `from` towards `to` (both radians about up) by at most `most`
-- radians, the shorter way round.
function Motion.turnToward(from: number, to: number, most: number): number
	local gap = (to - from + math.pi) % (2 * math.pi) - math.pi
	return from + math.clamp(gap, -most, most)
end

-- A bombardier beetle's liquid fire drop (build 26P), `age` seconds after
-- it was squirted: how far it has fallen (studs, from `gravity`), its
-- diameter (from `size` to `sizeEnd` over its `life`) and its opacity (1
-- until the last `fade` share of its life, then down to 0). nil once its
-- life is over.
function Motion.drop(
	age: number,
	drop: {
		gravity: number,
		size: number,
		sizeEnd: number,
		life: number,
		fade: number,
	}
): (number?, number, number)
	if age < 0 or age > drop.life then
		return nil, 0, 0
	end
	local left = 1 - age / drop.life
	return 0.5 * drop.gravity * age * age,
		drop.size + (drop.sizeEnd - drop.size) * (age / drop.life),
		math.min(1, left / drop.fade)
end

return Motion
