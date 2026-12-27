--[[
	How the Venom family looks (Config/PowerUpLooks.venom): what there is to
	draw at a moment, worked out from the time alone, so every screen shows the
	same and the preview films (scripts/models/preview/attack-clip.mjs) draw what
	the game draws.

	Each function returns a list of pieces, in studs in the world:
	- `ball`: `size` across, which may differ along each axis.
	- `puff`: a ball with no shine, for clouds.
	- `shield`: a clear ball with a bright rim.
	- `rod`: a cylinder `size.x` thick and `size.z` long, along `along`.
	`see` is how see-through it is, from 0 to 1.
]]

local VenomLook = {}

export type Piece = {
	kind: "ball" | "puff" | "rod" | "shield",
	p: vector,
	size: vector,
	along: vector?,
	colour: { number },
	see: number,
}

local UP = vector.create(0, 1, 0)

-- A steady "random" number from 0 to 1 for piece `i`.
local function chance(i: number, salt: number): number
	local value = math.sin(i * 127.1 + salt * 311.7) * 43758.5453
	return value - math.floor(value)
end

local function smooth(f: number): number
	local k = math.clamp(f, 0, 1)
	return k * k * (3 - 2 * k)
end

local function ball(p: vector, size: number, colour: { number }, see: number?): Piece
	return { kind = "ball", p = p, size = vector.one * size, colour = colour, see = see or 0 }
end

-- Two directions square to `along`.
local function across(along: vector): (vector, vector)
	local right = vector.cross(along, UP)
	right = if vector.magnitude(right) > 0.01
		then vector.normalize(right)
		else vector.create(1, 0, 0)
	return right, vector.cross(right, along)
end

-- The stream `travelled` studs from `mouth`, flying `along` (a unit
-- direction). The part of the tail that hasn't left the mouth yet isn't there.
function VenomLook.stream(
	look: any,
	scale: number,
	mouth: vector,
	along: vector,
	travelled: number
): { Piece }
	local S = look.stream
	local k = math.max(scale, look.leastScale)
	local right, up = across(along)
	local pieces: { Piece } = {}
	local function at(back: number, amount: number): vector
		local wave = (travelled - back) * 0.55
		return mouth
			+ along * (travelled - back)
			+ (right * math.sin(wave) + up * math.cos(wave * 0.8)) * (S.sway * k * amount)
	end
	for i = 0, S.beads do
		local share = i / S.beads
		local back = share * S.tailLength * k
		if back > travelled then
			break
		end
		-- Fat behind the front, then thin.
		local size = S.tailEnd + (S.blob * 0.8 - S.tailEnd) * (1 - share) ^ 1.6
		-- Darker toward its end.
		local colour = {}
		for c = 1, 3 do
			colour[c] = math.round(look.colour[c] + (look.dark[c] - look.colour[c]) * share)
		end
		if i > 0 then
			table.insert(pieces, ball(at(back, share), size * k, colour))
		end
	end
	local head = at(0, 0)
	table.insert(
		pieces,
		{
			kind = "ball",
			p = head,
			size = vector.one * (S.blob * k),
			along = along,
			colour = look.colour,
			see = 0,
		} :: Piece
	)
	-- A shine on top of the blob.
	table.insert(
		pieces,
		ball(
			head + (up * 0.36 + along * 0.12 + right * 0.1) * (S.blob * k),
			0.34 * S.blob * k,
			look.light
		)
	)
	for i = 1, S.drops do
		local back = (0.15 + 0.85 * chance(i, 1)) * S.tailLength * k
		if back < travelled then
			local angle = chance(i, 2) * math.pi * 2
			local out = (0.7 + 0.5 * chance(i, 3)) * k
			table.insert(
				pieces,
				ball(
					at(back, 1) + (right * math.cos(angle) + up * math.sin(angle)) * out,
					(0.2 + 0.25 * chance(i, 4)) * k,
					if i % 2 == 0 then look.light else look.colour
				)
			)
		end
	end
	return pieces
end

-- The splash `t` seconds after the stream, flying `along`, hit at `hit`.
function VenomLook.splash(
	look: any,
	scale: number,
	hit: vector,
	along: vector,
	t: number
): { Piece }
	local S = look.splash
	local k = math.max(scale, look.leastScale)
	local pieces: { Piece } = {}
	if t < 0 or t >= S.seconds then
		return pieces
	end
	local right, up = across(along)
	-- The blob bursts flat against what it hit.
	local open = t / S.lobeSeconds
	if open < 1 then
		local far = smooth(open * 1.6) * S.spread * k
		for i = 1, S.lobes do
			local angle = (i + 0.4 * chance(i, 5)) / S.lobes * math.pi * 2
			local out = far * (0.7 + 0.5 * chance(i, 6))
			local size = S.lobeSize * k * (1 - smooth(open) * 0.85) * (0.7 + 0.5 * chance(i, 7))
			table.insert(
				pieces,
				ball(
					hit + (right * math.cos(angle) + up * math.sin(angle)) * out - along * (0.4 * k),
					size,
					if i % 3 == 0 then look.light elseif i % 3 == 1 then look.colour else look.dark
				)
			)
		end
	end
	for i = 1, S.drops do
		local angle = chance(i, 8) * math.pi * 2
		local speed = S.speed * (0.45 + 0.55 * chance(i, 9)) * math.sqrt(k)
		local out = (right * math.cos(angle) + up * (math.sin(angle) + 0.45))
			- along * (0.2 + 0.7 * chance(i, 10))
		local p = hit + out * (speed * t) - UP * (0.5 * S.gravity * t * t)
		local size = S.dropSize
			* k
			* (0.45 + 0.7 * chance(i, 11))
			* (1 - smooth(t / S.seconds) * 0.9)
		if p.y > 0.05 or hit.y < 0.05 then
			table.insert(
				pieces,
				ball(
					p,
					size,
					if i % 4 == 0 then look.light elseif i % 2 == 0 then look.dark else look.colour
				)
			)
		end
	end
	return pieces
end

-- What sticks to the plant that a stream hit, `t` seconds into the `lasts` the
-- venom lasts: on the ball of its body round `middle`, `radius` across half, on
-- the side toward `out` (a unit direction).
function VenomLook.stuck(
	look: any,
	scale: number,
	middle: vector,
	radius: number,
	out: vector,
	t: number,
	lasts: number
): { Piece }
	local S = look.stuck
	local pieces: { Piece } = {}
	if t < 0 or t >= lasts then
		return pieces
	end
	local right, up = across(out)
	local left = 1 - smooth((t - (lasts - S.fadeSeconds)) / S.fadeSeconds)
	-- Where the skin is, `turn` round the hit and `open` away from it, and the
	-- way out of it there. It runs down as the time goes.
	local function skin(turn: number, open: number, down: number): (vector, vector)
		local way = out * math.cos(open)
			+ (right * math.cos(turn) + up * math.sin(turn)) * math.sin(open)
		way = vector.normalize(way - UP * (down / radius))
		return middle + way * radius, way
	end
	for i = 0, S.blobs - 1 do
		-- One big blob, and arms of ever smaller ones that reach out of it.
		local arm, step = (i - 1) % S.arms, math.floor((i - 1) / S.arms) + 1
		local share = if i == 0 then 0 else step / math.ceil((S.blobs - 1) / S.arms)
		local open = math.rad(S.spreadDegrees) * share * (0.6 + 0.4 * chance(arm, 16))
		local turn = (arm + 0.5 * chance(arm, 17)) / S.arms * math.pi * 2
		local grown = smooth((t - 0.06 * share) / S.growSeconds)
		local size = S.size * (if i == 0 then 1 else 0.62 - 0.36 * share) * grown * left
		size *= 0.85 + 0.3 * chance(i, 14)
		if size <= 0.01 then
			continue
		end
		local slid = S.slide * (0.4 + 0.6 * chance(i, 15)) * smooth(t / lasts)
		local at, way = skin(turn, open, slid)
		local wide = size * scale
		table.insert(
			pieces,
			{
				kind = "ball",
				p = at,
				size = vector.create(wide, wide, wide * S.flat),
				along = way,
				colour = if arm % 3 == 1 then look.dark else look.colour,
				see = 0,
			} :: Piece
		)
		-- A shine on some.
		if i % 5 == 0 then
			table.insert(
				pieces,
				ball(at + way * (wide * S.flat * 0.42) + UP * (wide * 0.2), wide * 0.2, look.light)
			)
		end
	end
	for i = 1, S.drips do
		local since = t - S.dripSeconds * (0.4 + i / S.drips)
		if since > 0 and t < lasts - S.fadeSeconds then
			local fall = since % S.dripSeconds
			-- From under the splash, on one side or the other.
			local at = skin(-math.pi / 2 + (i - (S.drips + 1) / 2) * 0.6, 0.9, 0)
			local p = at - UP * (0.5 * S.gravity * fall * fall)
			if p.y > middle.y - radius * 6 then
				table.insert(pieces, ball(p, S.dripSize * scale, look.colour))
			end
		end
	end
	return pieces
end

-- How far into its bite a plant is, `t` seconds after it starts to spit: the
-- mouth stays open for `hold` seconds from `open` on.
function VenomLook.spitTime(t: number, open: number, hold: number): number
	return if t < open then t elseif t < open + hold then open else t - hold
end

-- The cloud round a victim's head at `head`, `t` seconds into the `lasts`
-- seconds that the venom lasts.
function VenomLook.cloud(
	look: any,
	scale: number,
	head: vector,
	t: number,
	lasts: number
): { Piece }
	local C = look.cloud
	local pieces: { Piece } = {}
	if t < 0 or t >= lasts then
		return pieces
	end
	local fading = smooth((t - (lasts - C.fadeSeconds)) / C.fadeSeconds)
	local middle = head + UP * (C.up * scale)
	for i = 1, C.puffs do
		-- Each comes in a little after the last, and past its size for a moment.
		local grown = math.clamp((t - 0.012 * i) / C.growSeconds, 0, 1)
		local size = smooth(grown) + 0.25 * math.sin(grown * math.pi)
		if size <= 0 then
			continue
		end
		-- Spread evenly round a flat ball, turning slowly.
		local y = 1 - 2 * (i - 0.5) / C.puffs
		local ring = math.sqrt(1 - y * y)
		local angle = i * 2.39996 + t / C.turnSeconds * math.pi * 2
		local bob = math.sin(t * 2.1 + chance(i, 12) * 6.28) * C.drift
		local far = 0.4 + 0.6 * smooth(grown) + fading * 0.35
		local offset = vector.create(
			math.cos(angle) * ring * C.across / 2,
			y * C.tall / 2 + bob * 0.5,
			math.sin(angle) * ring * C.across / 2
		) * (far * scale)
		local wide = C.puffSize * (0.75 + 0.5 * chance(i, 13)) * scale
		-- Lighter on top.
		local colour = if y > 0.45 then look.light elseif y < -0.35 then look.dark else look.colour
		table.insert(
			pieces,
			{
				kind = "puff",
				p = middle + offset,
				size = vector.one * (wide * size * (1 + fading * 0.25)),
				colour = colour,
				see = C.see + (1 - C.see) * fading,
			} :: Piece
		)
	end
	return pieces
end

-- The sting in a victim: its point goes in at `at` and it sticks out along
-- `out` (a flat unit direction) and up, `t` seconds into the `lasts` it stays.
function VenomLook.sting(
	look: any,
	scale: number,
	at: vector,
	out: vector,
	t: number,
	lasts: number
): { Piece }
	local S = look.sting
	local pieces: { Piece } = {}
	if t < 0 or t >= lasts then
		return pieces
	end
	local along = vector.normalize(out + UP * S.up)
	-- It strikes in, quivers, and at the end shrinks away.
	local left = 1 - smooth((t - (lasts - S.outSeconds)) / S.outSeconds)
	local back = (1 - smooth(t / S.inSeconds)) * S.length * 0.8
	local side = across(along)
	local quiver = math.sin(t * 38) * math.exp(-t * 5) * 0.12
	along = vector.normalize(along + side * quiver)
	local k = scale * left
	local from = at + along * ((back - S.sunk) * scale)
	local step = S.length / S.rings
	-- The venom runs down from the sack: a bulge that travels to the point.
	local beat = (t % S.pumpSeconds) / S.pumpSeconds
	for i = 1, S.rings do
		local share = (i - 0.5) / S.rings
		local near = math.max(0, 1 - math.abs(share - (1 - beat)) * 6)
		local thick = S.thin + (S.thick - S.thin) * share + near * 0.14
		table.insert(
			pieces,
			{
				kind = "rod",
				p = from + along * (share * S.length * k),
				size = vector.create(thick * k, thick * k, step * 1.08 * k),
				along = along,
				colour = if near > 0.3 then look.colour else look.dark,
				see = 0,
			} :: Piece
		)
	end
	local pump = 1 + S.pump * math.sin(beat * math.pi * 2)
	local sack = from + along * ((S.length + S.sack * 0.4) * k)
	table.insert(
		pieces,
		{
			kind = "ball",
			p = sack,
			size = vector.create(S.sack * pump, S.sack * pump, S.sack * 1.25) * k,
			along = along,
			colour = look.colour,
			see = 0,
		} :: Piece
	)
	local shine = sack + (UP * 0.36 + side * 0.18) * (S.sack * pump * k)
	table.insert(pieces, ball(shine, S.sack * 0.32 * k, look.light))
	return pieces
end

-- A ball round a whole body ({ x, y, z, radius } each): its middle, and how
-- far across it is, at least `least`.
function VenomLook.round(body: { any }, margin: number, least: number): (vector, number)
	local low = vector.one * math.huge
	local high = -low
	for _, part in body do
		local at, out = vector.create(part.x, part.y, part.z), vector.one * part.radius
		low, high = vector.min(low, at - out), vector.max(high, at + out)
	end
	local middle = (low + high) / 2
	local far = 0
	for _, part in body do
		local at = vector.create(part.x, part.y, part.z)
		far = math.max(far, vector.magnitude(at - middle) + part.radius)
	end
	return middle, math.max(least, far * 2 * margin)
end

-- How far from `from`, going `along` (a unit direction), a ball round `middle` is
-- first met, or nil if it isn't in the way (or `from` is inside it).
function VenomLook.meets(from: vector, along: vector, middle: vector, radius: number): number?
	local near = vector.dot(middle - from, along)
	local off = vector.magnitude(from + along * near - middle)
	if off >= radius then
		return nil
	end
	local reach = near - math.sqrt(radius * radius - off * off)
	return if reach > 0 then reach else nil
end

-- A defence's ball (any family's `colour`) round a plant whose middle is
-- `middle`, `size` across, `t` seconds into the `lasts` it stays.
function VenomLook.shield(
	look: any,
	colour: { number },
	middle: vector,
	size: number,
	t: number,
	lasts: number
): { Piece }
	if t < 0 or t >= lasts then
		return {}
	end
	local grown = math.clamp(t / look.popSeconds, 0, 1)
	local wide = smooth(grown) + look.pop * math.sin(grown * math.pi)
	local fading = smooth((t - (lasts - look.fadeSeconds)) / look.fadeSeconds)
	local wobble = 1 + look.wobble * math.sin(t * 30) * math.exp(-t * 5)
	return {
		{
			kind = "shield",
			p = middle,
			size = vector.create(wide * wobble, wide / wobble, wide * wobble) * size,
			colour = colour,
			see = look.see + (1 - look.see) * fading,
		} :: Piece,
	}
end

return table.freeze(VenomLook)
