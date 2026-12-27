--!native
--!optimize 2
--[[
	How the Seedling moves. The neck, leaf arms, tentacle legs and tongue are
	smooth curves that the bones are laid along, with springs on the head and
	leaves so they lag, overshoot and wobble.

	Pure maths, in the model's own units and space: feet on y 0, looking
	along -Z. The client controller (Controllers/Seedlings) turns the frames
	into bone poses, and the preview (scripts/models/preview) films this same
	code.

	A frame is { p, x, y, z }: a place and three directions, as vectors.
	`controls` is a table saying what the plant is doing right now (see
	SeedlingMotion.rest); `wake` and `game` make one, `step` turns it into
	bones.
]]

local SeedlingMotion = {}

export type Frame = { p: vector, x: vector, y: vector, z: vector }
type Spring = { w: number, c: number, x: number?, v: number }
type Spring3 = { w: number, c: number, x: vector?, v: vector }
export type Controls = { [string]: any }
export type Sim = { [string]: any }

local v3 = vector.create
local dot, cross, len = vector.dot, vector.cross, vector.magnitude
local sin, cos, pi, rad = math.sin, math.cos, math.pi, math.rad
local clamp, max, min = math.clamp, math.max, math.min
local UP = v3(0, 1, 0)

-- ---- Small maths ----
local function lerp(a: number, b: number, f: number): number
	return a + (b - a) * f
end

local function smooth(f: number): number
	return f * f * (3 - 2 * f)
end

local function unit(a: vector): vector
	local size = len(a)
	return if size > 1e-9 then a / size else a
end

local function turnAbout(v: vector, axis: vector, a: number): vector
	local c = cos(a)
	return v * c + cross(axis, v) * sin(a) + axis * (dot(axis, v) * (1 - c))
end

local function frameAt(p: vector): Frame
	return { p = p, x = v3(1, 0, 0), y = UP, z = v3(0, 0, 1) }
end

local function spin(f: Frame, axis: vector, a: number): Frame
	return {
		p = f.p,
		x = turnAbout(f.x, axis, a),
		y = turnAbout(f.y, axis, a),
		z = turnAbout(f.z, axis, a),
	}
end

-- Yaw (+ to the plant's left), pitch (+ nose up) and roll, in degrees.
local function facing(p: vector, yaw: number, pitch: number, roll: number): Frame
	local f = spin(frameAt(p), UP, rad(yaw))
	f = spin(f, f.x, rad(pitch))
	return spin(f, f.z, rad(roll))
end

local function dir(f: Frame, v: vector): vector
	return f.x * v.x + f.y * v.y + f.z * v.z
end

local function put(f: Frame, v: vector): vector
	return f.p + dir(f, v)
end

local ORIGIN = v3(0, 0, 0)

local function child(f: Frame, at: vector, turn: Frame?): Frame
	if turn == nil then
		return { p = put(f, at), x = f.x, y = f.y, z = f.z }
	end
	return { p = put(f, at), x = dir(f, turn.x), y = dir(f, turn.y), z = dir(f, turn.z) }
end

-- Keys { { time, value }, ... }, eased between.
local function track(t: number, keys: { { number } }): number
	if t <= keys[1][1] then
		return keys[1][2]
	end
	for i = 2, #keys do
		local key = keys[i]
		if t <= key[1] then
			local last = keys[i - 1]
			return lerp(last[2], key[2], smooth((t - last[1]) / (key[1] - last[1])))
		end
	end
	return keys[#keys][2]
end
SeedlingMotion.track = track

-- A springy number: chases its target, `rate` swings a second, `calm` 1 for
-- no wobble.
local function newSpring(rate: number, calm: number): Spring
	return { w = rate * 2 * pi, c = calm, x = nil, v = 0 }
end

local function chase(s: Spring, to: number, dt: number): number
	local x = s.x or to
	s.v += (s.w * s.w * (to - x) - 2 * s.c * s.w * s.v) * dt
	x += s.v * dt
	s.x = x
	return x
end

local function newSpring3(rate: number, calm: number): Spring3
	return { w = rate * 2 * pi, c = calm, x = nil, v = ORIGIN }
end

local function chase3(s: Spring3, to: vector, dt: number): vector
	local x = s.x or to
	s.v += ((to - x) * (s.w * s.w) - s.v * (2 * s.c * s.w)) * dt
	x += s.v * dt
	s.x = x
	return x
end

-- ---- Curves ----
-- A curve from p0 (leaving along t0) to p1 (arriving along t1) that is
-- `length` long: the slack goes into bigger bends, as in a loose stem.
local function bend(
	p0: vector,
	t0: vector,
	p1: vector,
	t1: vector,
	length: number,
	ease: number,
	steps: number
): { vector }
	local function at(k: number, i: number): vector
		local s = i / steps
		local a = s * s
		local b = a * s
		return p0 * (2 * b - 3 * a + 1)
			+ t0 * ((b - 2 * a + s) * k)
			+ p1 * (-2 * b + 3 * a)
			+ t1 * ((b - a) * k * ease)
	end
	local lo, hi = 0.01, 12
	for _ = 1, 12 do
		local mid = (lo + hi) / 2
		local total, last = 0, p0
		for i = 1, steps do
			local p = at(mid, i)
			total += len(p - last)
			last = p
		end
		if total < length then
			lo = mid
		else
			hi = mid
		end
	end
	local points = table.create(steps + 1)
	for i = 0, steps do
		points[i + 1] = at((lo + hi) / 2, i)
	end
	return points
end

-- Evens out a line of points, `times` over; the ends stay.
local function relax(points: { vector }, times: number): { vector }
	local count = #points
	for _ = 1, times do
		local before = points[1]
		for i = 2, count - 1 do
			local now = points[i]
			points[i] = now * 0.5 + (before + points[i + 1]) * 0.25
			before = now
		end
	end
	return points
end

-- Lays a chain of bones along a line of points. `across` is the way its
-- flat side runs.
local function lay(
	out: { [string]: Frame },
	names: { string },
	points: { vector },
	across: vector,
	twist: number
)
	local count, n = #names, #points
	local at = table.create(n, 0)
	for i = 2, n do
		at[i] = at[i - 1] + len(points[i] - points[i - 1])
	end
	local total = max(at[n], 1e-6)
	local k = 2
	for i = 0, count - 1 do
		local s = total * i / (count - 1)
		while k < n and at[k] < s do
			k += 1
		end
		local f = clamp((s - at[k - 1]) / max(at[k] - at[k - 1], 1e-6), 0, 1)
		local a, b = points[k - 1], points[k]
		local y = unit(points[min(k + 1, n)] - points[max(k - 2, 1)])
		local x = unit(across - y * dot(across, y))
		if twist ~= 0 then
			x = turnAbout(x, y, twist * i / (count - 1))
		end
		out[names[i + 1]] = { p = a + (b - a) * f, x = x, y = y, z = cross(x, y) }
	end
end

-- ---- The plant ----
local SIDES = { { "R", 1 }, { "L", -1 } } :: { { any } }

local function names(prefix: string, count: number): { string }
	local list = {}
	for i = 1, count do
		list[i] = `{prefix}{i}`
	end
	return list
end

-- The maths, for the other plants' motion (Rules/BudteryxMotion).
SeedlingMotion.maths = table.freeze({
	lerp = lerp,
	smooth = smooth,
	unit = unit,
	turnAbout = turnAbout,
	spin = spin,
	facing = facing,
	dir = dir,
	put = put,
	child = child,
	newSpring = newSpring,
	chase = chase,
	newSpring3 = newSpring3,
	chase3 = chase3,
	bend = bend,
	relax = relax,
	lay = lay,
	names = names,
})

-- What the plant does when nothing else is going on.
function SeedlingMotion.rest(): Controls
	return {
		at = ORIGIN, -- where the pot is
		floor = 0, -- how high the ground is
		yaw = 0,
		pitch = 0,
		roll = 0,
		head = v3(0, 1.5, -0.25), -- over the soil
		look = ORIGIN, -- yaw, pitch and roll of the head
		nape = 0.25,
		neckLean = v3(0, 0, 0.35),
		loose = 1,
		tremble = 0,
		jaw = 5,
		petals = 0,
		gazeYaw = 0,
		gazePitch = 0,
		-- open: 1 wide, 0 shut. slant: the inner end of the lid pulled down.
		openR = 0.5,
		openL = 0.5,
		under = 0.5,
		slantR = 12,
		slantL = 12,
		upR = 16,
		upL = 16,
		curlR = 40,
		curlL = 40,
		sweepR = 8,
		sweepL = 8,
		wave = 13,
		waveRate = 3.4,
		stretch = 1,
		-- Wing beats: how far (degrees) and where in the beat (radians).
		beat = 0,
		beatAt = 0,
		-- How much rising and sinking push the leaves down and up.
		pull = 1,
		legOut = 1,
		-- Legs: 0 hang down, 1 stream out behind.
		trail = 0,
		ripple = 0.035,
		footR = v3(0.5, 0.03, -0.02),
		footL = v3(-0.5, 0.03, -0.02),
		splay = 24,
		liftR = 0,
		liftL = 0,
		toeR = 16,
		toeL = 16,
		-- How far the legs bend out to the side and forwards.
		bow = 0.55,
		bowAhead = 0.15,
		-- The shares of a leg down to the heel, and along the ground.
		shin = 0.70,
		foot = 0.34,
	}
end

-- One set of controls part of the way to another.
function SeedlingMotion.blend(a: Controls, b: Controls, f: number): Controls
	if f <= 0 then
		return a
	elseif f >= 1 then
		return b
	end
	local out = {}
	for key, value in a do
		local other = b[key]
		out[key] = if other == nil then value else value + (other - value) * f
	end
	return out
end

-- `model` is Config/SeedlingModel (sizes and where things are).
function SeedlingMotion.new(model: any): Sim
	local petals = {}
	for k, petal in model.petals do
		petals[k] = {
			name = `Petal{k}`,
			at = v3(petal.at[1], petal.at[2], petal.at[3]),
			x = v3(petal.x[1], petal.x[2], petal.x[3]),
			y = v3(petal.y[1], petal.y[2], petal.y[3]),
			z = v3(petal.z[1], petal.z[2], petal.z[3]),
		}
	end
	local function place(list: { number }?): vector?
		return if list then v3(list[1], list[2], list[3]) else nil
	end
	return {
		model = model,
		size = model.size,
		jawHinge = place(model.jawHinge),
		eye = model.eye,
		legAt = model.legAt,
		petals = petals,
		sprigR = place(model.sprigR),
		sprigL = place(model.sprigL),
		neck = names("Neck", model.count.neck),
		tongue = names("Tongue", model.count.tongue),
		LeafR = names("LeafR", model.count.leaf),
		LeafL = names("LeafL", model.count.leaf),
		LegR = names("LegR", model.count.leg),
		LegL = names("LegL", model.count.leg),
		neckTop = newSpring3(2.1, 0.34), -- the head floats after the body
		headTurn = newSpring3(2.6, 0.42),
		leafR = newSpring3(1.7, 0.26),
		leafL = newSpring3(1.55, 0.26),
		petal = newSpring(3.2, 0.3),
		jaw = newSpring(6.5, 0.5),
		sprig = newSpring(2.6, 0.2),
		bodyVel = newSpring3(5, 1),
		lastBody = nil,
		t = 0,
	}
end

-- The whole plant moved by `by` (its own space) and turned by `yaw`
-- degrees since the last step: the loose parts stay behind by that much.
function SeedlingMotion.drag(sim: Sim, by: vector, yaw: number)
	local top = sim.neckTop
	local turn = rad(-yaw)
	if top.x then
		top.x = turnAbout(top.x - by, UP, turn)
	end
	if sim.lastBody then
		sim.lastBody = turnAbout(sim.lastBody - by, UP, turn)
	end
	local head = sim.headTurn
	if head.x then
		head.x -= v3(yaw, 0, 0)
	end
end

--[[
	One leg: from the hip down to the heel, then the leaf foot along the
	ground (or trailing in the air), smoothed into one tentacle. `how` has its
	side (1 right, -1 left), hip (from the body), heel (`at`), how far the toe
	lifts and curls, and how far the leg bends `ahead`.
]]
function SeedlingMotion.leg(
	bones: { [string]: Frame },
	list: { string },
	sim: Sim,
	c: Controls,
	how: any
)
	local body, t, s = bones.Pot, sim.t, how.side
	local hip = put(body, how.hip)
	local out = how.out or c.legOut
	local length = max(sim.size.legLength * out, 0.06)
	local toe = unit(dir(facing(ORIGIN, c.yaw - s * (how.splay or c.splay), 0, 0), v3(0, 0, -1)))
	local heel = dir(facing(ORIGIN, c.yaw * 0.8, 0, 0), how.at)
	if out < 1 then
		heel = hip + (heel - hip) * out
	end
	local trail = c.trail
	local down = unit(
		dir(
			body,
			v3(s * lerp(c.bow, 0.15, trail), lerp(-1, -0.5, trail), lerp(-how.ahead, 1, trail))
		)
	)
	local into = unit(toe * lerp(1, -1, trail) - UP * lerp(0.35, 0.1, trail))
	local points = bend(hip, down, heel, into, length * c.shin, 1, 14)
	local p = heel
	for i = 1, 8 do
		local f = i / 8
		local a = rad(how.lift * (1 - f * 0.4) + how.curl * f * f)
		p += (toe * cos(a) + UP * sin(a)) * (length * c.foot / 8)
		table.insert(points, p)
	end
	relax(points, 20)
	-- A sideways ripple down the leg: loose, no knees.
	local across = unit(cross(UP, toe))
	local low = if out > 0.5 then c.floor + 0.055 else c.floor
	local ripple = c.ripple * out
	local late = if s > 0 then 1 else 4
	local count = #points
	for i = 1, count do
		local f = (i - 1) / (count - 1)
		local bulge = ripple * sin(pi * f)
		local b = points[i]
			+ toe * (0.8 * bulge * sin(t * 9 - f * 7 + late))
			+ across * (bulge * sin(t * 7.5 - f * 6 + (if s > 0 then 0 else pi)))
		points[i] = if b.y < low then v3(b.x, low, b.z) else b
	end
	lay(bones, list, points, across, 0)
end

--[[
	Moves everything on by `dt` and returns the bones ({ name: Frame }), or
	nil if `draw` is false. `bite`, if biting, is from SeedlingMotion.bite.
]]
function SeedlingMotion.step(
	sim: Sim,
	c: Controls,
	dt: number,
	draw: boolean,
	bite: any
): { [string]: Frame }?
	local size = sim.size
	sim.t += dt
	local t = sim.t
	-- The pot leans about its middle.
	local middle = v3(0, 0.9, 0)
	local body = facing(ORIGIN, c.yaw, c.pitch, c.roll)
	body.p = c.at + middle - dir(body, middle)
	local vel = if sim.lastBody then (body.p - sim.lastBody) / dt else ORIGIN
	sim.lastBody = body.p
	local rise = chase3(sim.bodyVel, vel, dt).y

	-- Head: a springy point over the soil.
	local soil = put(body, v3(0, size.soilY - 0.02, 0))
	local heading = facing(ORIGIN, c.yaw * 0.8, 0, 0)
	local sway = c.loose
	-- The head heights were set for a 2.1 stud neck. A longer one lifts the
	-- head when it is up, and still lets it slump on the rim.
	local lift = (size.neckLength - 2.1) * 0.95 * smooth(clamp((c.head.y - 0.75) / 0.7, 0, 1))
	local want = soil
		+ dir(
			heading,
			c.head
				+ v3(
					sway * 0.07 * sin(t * 2.3),
					lift + sway * 0.045 * sin(t * 3.1 + 1),
					sway * 0.05 * sin(t * 1.7 + 2)
				)
		)
	local top = chase3(sim.neckTop, want, dt)
	-- The neck can stretch a little, not more (a bite stretches it below).
	local off = top - soil
	local far = size.neckLength * 1.05
	if len(off) > far then
		top = soil + unit(off) * far
	end
	if top.y < soil.y + 0.25 then
		top = v3(top.x, soil.y + 0.25, top.z)
	end
	local turn = chase3(
		sim.headTurn,
		c.look
			+ v3(
				c.yaw + sway * 3 * sin(t * 1.9),
				sway * 2.5 * sin(t * 2.7 + 0.5) + rise * 3,
				sway * 4 * sin(t * 1.45 + 1)
			),
		dt
	)
	local jaw = max(chase(sim.jaw, c.jaw, dt), 2)
	local petal = chase(sim.petal, c.petals + 6 * sway * sin(t * 2.9) - rise * 5, dt)
	local sprig = chase(sim.sprig, -rise * 14 + 7 * sway * sin(t * 2.1), dt)
	local pull = clamp(rise * 9, -22, 14) * c.pull
	local arms = {
		R = chase3(sim.leafR, v3(c.upR - pull, c.curlR - pull * 0.8, c.sweepR), dt),
		L = chase3(sim.leafL, v3(c.upL - pull, c.curlL - pull * 0.8, c.sweepL), dt),
	}
	if c.throwR then
		-- A throw (Rules/SlashLook.throw) is past the springs, so it is quick.
		-- The other looks add it to their own arm or vine.
		arms.R += c.throwR
	end
	if c.throwL then
		arms.L += c.throwL
	end
	if not draw then
		return nil
	end

	local bones: { [string]: Frame } = {}
	bones.Pot = body
	local open = { R = c.openR, L = c.openL }
	local under = c.under
	if bite then
		-- Straight at the target: past the springs, so it is quick.
		top += (bite.at - top) * bite.reach
		-- The short way round.
		local yaw = turn.x + ((bite.yaw - turn.x + 180) % 360 - 180) * bite.reach
		turn = v3(yaw, lerp(turn.y, bite.pitch, bite.reach), lerp(turn.z, 0, bite.reach))
		jaw = lerp(jaw, bite.jaw, bite.hold)
		petal = lerp(petal, bite.petals, bite.hold)
		open.R = lerp(open.R, bite.eyes, bite.hold)
		open.L = lerp(open.L, bite.eyes, bite.hold)
	end
	local shake = c.tremble * 0.022
	top += v3(shake * sin(t * 130), shake * sin(t * 97), 0)
	local h = facing(
		top,
		turn.x + c.tremble * 1.6 * sin(t * 110),
		turn.y + jaw * 0.30,
		turn.z + c.tremble * 1.5 * sin(t * 83)
	)
	bones.Head = h
	local jawFrame = child(h, sim.jawHinge, facing(ORIGIN, 0, -jaw, 0))
	bones.Jaw = jawFrame
	-- Close to the soil, some of the stem slides back into the pot, so it
	-- bows instead of folding. Biting, it stretches as far as it must.
	local straight = len(top - soil)
	local reach = max(min(size.neckLength, straight * 1.16 + 0.12), straight * 1.02)
	local neckIn = unit(h.y * c.nape - h.z)
	lay(
		bones,
		sim.neck,
		relax(bend(soil, unit(body.y + dir(body, c.neckLean)), top, neckIn, reach, 0.85, 20), 9),
		body.x,
		0
	)

	-- Eyes: gaze, and lids that droop at a slant.
	local eye = sim.eye
	for _, side in if eye then SIDES else {} do
		local n, s = side[1], side[2]
		local at = child(h, v3(eye.at[1] * s, eye.at[2], eye.at[3]))
		bones[`Eye{n}`] =
			child(at, ORIGIN, facing(ORIGIN, c.gazeYaw - s * eye.wide, c.gazePitch, 0))
		-- Open 0.4 is the lid's shape as drawn, 0 shut, 1 wide.
		local slant = if n == "R" then c.slantR else c.slantL
		local tilt =
			child(at, ORIGIN, facing(ORIGIN, -s * eye.wide, 0, s * (eye.tilt + (slant - 12) * 0.4)))
		local o = open[n]
		local lid = if o < 0.4 then lerp(-46, 0, o / 0.4) else lerp(0, 24, (o - 0.4) / 0.6)
		bones[`Lid{n}`] = child(tilt, ORIGIN, facing(ORIGIN, 0, lid, 0))
		bones[`Under{n}`] = child(tilt, ORIGIN, facing(ORIGIN, 0, lerp(-6, 6, under), 0))
	end

	-- Tongue: lies in the jaw, lifts and ripples when the mouth is open.
	local wideOpen = clamp(jaw / 50, 0, 1)
	local tonguePoints = table.create(13)
	local q = v3(0, -0.04, -0.42)
	for i = 0, 12 do
		tonguePoints[i + 1] = put(jawFrame, q - sim.jawHinge)
		local f = i / 12
		local a = rad(
			6
				+ 20 * wideOpen
				- 42 * f * wideOpen
				- 4
				+ wideOpen * 16 * sin(t * 24 - f * 5) * (0.3 + c.tremble)
		)
		q += v3(0, sin(a), -cos(a)) * (size.tongueLength / 12 * lerp(0.86, 1, wideOpen))
	end
	lay(bones, sim.tongue, tonguePoints, h.x, 0)

	-- Collar. It never folds forward into the wide head.
	for k, r in sim.petals do
		local f = child(h, r.at, r)
		local fold = petal + 5 * sway * sin(t * 3.3 + k * 1.9) + 9 * c.tremble * sin(t * 60 + k * 2)
		bones[r.name] = spin(f, f.x, rad(max(fold, -3)))
	end

	-- Leaf arms: each bends along its length, with a wave running to the tip.
	for _, side in SIDES do
		local n, s = side[1], side[2]
		local arm = arms[n]
		local up, curl, sweep = arm.x, arm.y, arm.z
		local p = put(body, v3(0.08 * s, size.soilY, 0))
		local steps = 16
		local points = table.create(steps + 1)
		points[1] = p
		local wave, ph = c.wave, t * c.waveRate + (if n == "R" then 0 else 1.7)
		for i = 1, steps do
			local f = i / steps
			-- Up from the soil, over, and the tip flicks up again.
			local e = rad(
				up
					+ 26 * (1 - f) ^ 2
					+ curl * (2.6 * f * f - 1.2 * f)
					+ wave * (0.25 + 0.9 * f) * sin(ph - f * 3.4)
					-- The tips follow the beat late.
					+ c.beat * (0.75 + 0.25 * f) * sin(c.beatAt - f * 1.3)
			)
			local a = rad(sweep + wave * 0.6 * f * sin(ph * 0.63 - f * 2.4))
			p += dir(body, v3(s * cos(e) * cos(a), sin(e), -cos(e) * sin(a))) * (size.leafLength * c.stretch / steps)
			-- Droop over the rim, not through it.
			local d = p - body.p
			local r, y = math.sqrt(dot(d, body.x) ^ 2 + dot(d, body.z) ^ 2), dot(d, body.y)
			local floor = if r < 0.8
				then size.soilY + 0.04
				elseif r < 1.12 then size.potHeight + 0.09
				else -9
			points[i + 1] = if y < floor then p + body.y * (floor - y) else p
		end
		local a = rad(sweep)
		lay(bones, sim[`Leaf{n}`], relax(points, 3), dir(body, v3(sin(a), 0, s * cos(a))), 0)
		if sim.sprigR then
			bones[`Sprig{n}`] = spin(child(body, sim[`sprig{n}`]), body.x, rad(sprig) * s)
		end
	end

	-- Legs.
	for _, side in SIDES do
		local n, s = side[1], side[2]
		local at, toeLift, toeCurl
		if n == "R" then
			at, toeLift, toeCurl = c.footR, c.liftR, c.toeR
		else
			at, toeLift, toeCurl = c.footL, c.liftL, c.toeL
		end
		SeedlingMotion.leg(bones, sim[`Leg{n}`], sim, c, {
			side = s,
			hip = v3(sim.legAt[1] * s, sim.legAt[2], sim.legAt[3]),
			at = at,
			lift = toeLift,
			curl = toeCurl,
			ahead = c.bowAhead,
		})
	end
	return bones
end

-- ---- The starting animation ----
-- `W` is Config/Seedling.wake (its times), `t` seconds into it. Returns the
-- controls, and which pot parts show.
function SeedlingMotion.wake(W: any, stand: number, t: number): (Controls, { [string]: boolean })
	local S = W.shatter
	local c = SeedlingMotion.rest()
	local function k(keys: { { number } }): number
		return track(t, keys)
	end
	-- Asleep, breathing. The head hangs forward over the rim.
	c.loose = k({ { W.blink, 0.35 }, { W.blink + 0.9, 1 } })
	c.head = v3(
		k({ { 0.8, 0.12 }, { 1.5, 0 } }),
		k({
			{ 0, 0.82 },
			{ 0.4, 0.86 },
			{ 0.8, 0.82 },
			{ 1.35, 1.58 },
			{ W.brace, 1.55 },
			{ S - 0.06, 0.72 },
			{ S + 0.12, 1.75 },
			{ W.land, 1.25 },
			{ W.inhale, 1.5 },
			{ W.roar - 0.12, 1.55 },
			{ W.roar + 0.1, 1.15 },
			{ W.snap, 1.1 },
			{ W.snap + 0.15, 1.6 },
			{ W.snap + 0.6, 1.5 },
		}),
		k({
			{ 0.8, -0.52 },
			{ 1.35, -0.3 },
			{ S - 0.06, -0.3 },
			{ W.inhale, -0.25 },
			{ W.roar - 0.12, 0.75 },
			{ W.roar + 0.12, -1.15 },
			{ W.snap, -1.05 },
			{ W.snap + 0.35, -0.3 },
		})
	)
	c.look = v3(
		k({
			{ 1.35, 0 },
			{ 1.5, 26 },
			{ 1.7, 26 },
			{ 1.86, -22 },
			{ W.brace + 0.1, -22 },
			{ W.brace + 0.25, 0 },
			{ W.snap + 0.1, 0 },
			{ W.snap + 0.6, -6 },
		}),
		k({
			{ 0.8, -30 },
			{ 1.35, 4 },
			{ W.brace, 2 },
			{ S - 0.06, -16 },
			{ S + 0.15, 14 },
			{ W.inhale, 0 },
			{ W.inhale + 0.16, -9 },
			{ W.roar - 0.14, 82 },
			{ W.roar + 0.1, -4 },
			{ W.snap, 2 },
			{ W.snap + 0.4, 3 },
		}),
		k({ { 0.8, 12 }, { 1.35, 0 }, { W.snap + 0.2, 0 }, { W.snap + 0.65, -9 } })
	)
	c.neckLean = v3(
		0,
		0,
		k({
			{ 0.8, 0.2 },
			{ 1.3, 0.35 },
			{ W.inhale, 0.35 },
			{ W.roar - 0.12, -0.1 },
			{ W.roar + 0.1, 0.3 },
			{ W.snap + 0.4, 0.35 },
		})
	)
	c.nape = k({
		{ 0.8, -0.1 },
		{ 1.3, 0.25 },
		{ W.inhale + 0.2, 0.25 },
		{ W.roar - 0.15, -0.15 },
		{ W.roar + 0.1, 0.2 },
	})
	c.jaw = k({
		{ 0, 5 },
		{ 0.4, 8 },
		{ 0.8, 5 },
		{ S - 0.05, 3 },
		{ S + 0.1, 24 },
		{ W.land, 6 },
		{ W.inhale + 0.1, 5 },
		{ W.roar - 0.12, 9 },
		{ W.roar + 0.06, 66 },
		{ W.snap - 0.08, 60 },
		{ W.snap, 0 },
		{ W.snap + 0.3, 5 },
	})
	c.tremble =
		k({ { W.roar, 0 }, { W.roar + 0.12, 1 }, { W.snap - 0.3, 0.9 }, { W.snap - 0.05, 0 } })
	c.petals = k({
		{ 0.8, 18 },
		{ 1.4, 0 },
		{ S, -12 },
		{ S + 0.2, 20 },
		{ W.land, 0 },
		{ W.inhale, 0 },
		{ W.roar - 0.1, -26 },
		{ W.roar + 0.1, 42 },
		{ W.snap - 0.1, 36 },
		{ W.snap + 0.2, -8 },
		{ W.snap + 0.6, 0 },
	})
	-- Eyes: two sleepy blinks, then a sly look each way.
	local B = W.blink
	local function lids(late: number): number
		return k({
			{ B + late, 0 },
			{ B + 0.14 + late, 0.36 },
			{ B + 0.26 + late, 0.3 },
			{ B + 0.36, 0 },
			{ B + 0.44, 0 },
			{ B + 0.58, 0.95 },
			{ B + 0.72, 0.95 },
			{ B + 0.9, 0.38 },
			{ W.brace + 0.1, 0.38 },
			{ S - 0.1, 0.24 },
			{ S + 0.05, 1 },
			{ W.land, 0.9 },
			{ W.land + 0.35, 0.38 },
			{ W.inhale + 0.2, 0.34 },
			{ W.roar - 0.15, 0.05 },
			{ W.roar + 0.1, 0.5 },
			{ W.snap - 0.05, 0.46 },
			{ W.snap + 0.03, 0 },
			{ W.snap + 0.14, 0 },
			{ W.snap + 0.4, 0.42 },
		})
	end
	local slant = k({
		{ 0.8, 0 },
		{ 1.6, 10 },
		{ W.brace + 0.2, 20 },
		{ S + 0.05, -6 },
		{ W.land + 0.3, 12 },
		{ W.roar, 26 },
		{ W.snap, 24 },
		{ W.snap + 0.5, 14 },
	})
	c.under = k({
		{ 0.8, 0.7 },
		{ 1.3, 0.3 },
		{ W.brace, 0.4 },
		{ S, 0.2 },
		{ S + 0.1, 0 },
		{ W.land + 0.3, 0.45 },
		{ W.roar, 0.75 },
		{ W.snap, 0.6 },
		{ W.snap + 0.5, 0.55 },
	})
	-- One brow goes up at the end.
	local cheeky = k({ { W.snap + 0.3, 0 }, { W.snap + 0.55, 1 } })
	c.openR, c.openL = lids(0) + cheeky * 0.10, lids(0.05)
	c.slantR, c.slantL = slant - cheeky * 18, slant
	c.gazeYaw = k({
		{ 1.35, 0 },
		{ 1.45, 24 },
		{ 1.7, 24 },
		{ 1.8, -24 },
		{ W.brace + 0.1, -24 },
		{ W.brace + 0.25, 0 },
		{ W.snap + 0.3, 0 },
		{ W.snap + 0.5, -16 },
	})
	c.gazePitch = k({
		{ W.brace, 0 },
		{ W.brace + 0.2, -14 },
		{ S, -14 },
		{ S + 0.1, 6 },
		{ W.land + 0.2, 0 },
	})
	-- Leaves.
	local function up(d: number): number
		return k({
			{ 0.8 + d, -4 },
			{ 1.5 + d, 24 },
			{ W.brace, 24 },
			{ S - 0.06, -14 },
			{ S + 0.12, 36 },
			{ W.land + 0.05, 8 },
			{ W.land + 0.5, 26 },
			{ W.inhale, 24 },
			{ W.roar - 0.12, 6 },
			{ W.roar + 0.1, 30 },
			{ W.snap, 30 },
			{ W.snap + 0.3, 20 },
			{ W.stop, 24 },
		})
	end
	local function curl(d: number): number
		return k({
			{ 0.8 + d, 14 },
			{ 1.5 + d, 42 },
			{ S - 0.06, 60 },
			{ S + 0.12, 10 },
			{ W.land + 0.3, 42 },
			{ W.inhale, 42 },
			{ W.roar - 0.12, 44 },
			{ W.roar + 0.1, -8 },
			{ W.snap, -4 },
			{ W.snap + 0.4, 44 },
		})
	end
	c.upR, c.upL, c.curlR, c.curlL = up(0), up(0.12), curl(0), curl(0.12)
	c.sweepR = k({
		{ W.inhale, 12 },
		{ W.roar - 0.12, 30 },
		{ W.roar + 0.12, -22 },
		{ W.snap, -22 },
		{ W.snap + 0.4, 12 },
	})
	c.sweepL = c.sweepR
	c.wave =
		k({ { 0.8, 4 }, { 1.6, 13 }, { W.roar, 13 }, { W.roar + 0.1, 10 }, { W.snap + 0.3, 14 } })
	-- The pot: rattles, squashes down, jumps off its own bottom, lands on legs.
	local rattle = k({ { W.brace - 0.35, 0 }, { W.brace, 0.5 }, { S - 0.1, 1.6 }, { S, 0 } })
	c.roll = rattle * 1.7 * sin(t * 62)
		+ k({ { S, 0 }, { S + 0.2, -5 }, { W.land + 0.05, 4 }, { W.land + 0.4, 0 } })
	c.pitch = rattle * 1.1 * sin(t * 47)
		+ k({
			{ S, 0 },
			{ S + 0.25, -6 },
			{ W.land + 0.05, 5 },
			{ W.land + 0.45, 0 },
			{ W.inhale, 0 },
			{ W.roar - 0.1, 11 },
			{ W.roar + 0.1, -9 },
			{ W.snap, -7 },
			{ W.snap + 0.35, 0 },
		})
	c.at = v3(
		0,
		k({
			{ S, 0 },
			{ S + 0.28, 1.45 },
			{ W.land, 0.80 },
			{ W.land + 0.09, 0.42 },
			{ W.land + 0.27, 0.92 },
			{ W.land + 0.45, stand },
			{ W.inhale, stand },
			{ W.roar - 0.12, stand + 0.12 },
			{ W.roar + 0.08, stand - 0.16 },
			{ W.snap, stand - 0.12 },
			{ W.snap + 0.2, stand + 0.06 },
			{ W.snap + 0.45, stand },
		}),
		k({
			{ W.inhale, 0 },
			{ W.roar - 0.12, 0.12 },
			{ W.roar + 0.08, -0.16 },
			{ W.snap, -0.12 },
			{ W.snap + 0.4, 0 },
		})
	)
	c.legOut = k({ { S - 0.02, 0 }, { S + 0.17, 1 } })
	c.ripple = 0.035 + k({ { S, 0 }, { S + 0.1, 0.13 }, { W.land, 0.03 }, { W.land + 0.3, 0 } })
	local air = k({ { S + 0.3, 1 }, { W.land, 0 } })
	local wide = k({
		{ W.land, 0 },
		{ W.land + 0.08, 0.16 },
		{ W.land + 0.45, 0 },
		{ W.roar - 0.05, 0 },
		{ W.roar + 0.1, 0.12 },
		{ W.snap, 0.12 },
		{ W.snap + 0.3, 0 },
	})
	local x, y, z = 0.5 + wide - 0.05 * air, 0.03 + air * max(c.at.y - 0.9, 0), -0.02 - 0.05 * air
	c.footR, c.footL = v3(x, y, z), v3(-x, y, z)
	-- A cheeky foot tap at the end.
	local tap = k({ { W.snap + 0.55, 0 }, { W.snap + 0.65, 1 } })
		* max(0, sin((t - W.snap - 0.6) * 15))
	c.liftR, c.liftL = -58 * air + 24 * tap, -58 * air
	c.toeR = lerp(16, 50, air) + 10 * sin(t * 2.2 + 1) + 14 * tap
	c.toeL = lerp(16, 50, air) + 10 * sin(t * 2.2 - 1)
	local whole = t < W.brace
	return c,
		{
			PotWhole = whole,
			PotBroken = not whole,
			Cracks = not whole,
			Shards = not whole and t < S + W.shardSeconds,
		}
end

--[[
	Where the broken pot pieces are `t` seconds after the pot breaks (before
	that, joined with the cracks opening): thrown out, tumbling, landing flat.
	Adds a frame for each to `bones`.
]]
function SeedlingMotion.shards(model: any, t: number, bones: { [string]: Frame })
	local shard, floor = model.count.shard, model.count.floor
	for i, centre in model.shards do
		local k = i - 1
		local c = v3(centre[1], centre[2], centre[3])
		local name = `Shard{i}`
		local out = unit(v3(c.x + 0.001, 0, c.z))
		if t <= 0 then
			local gap = clamp((t + 0.45) / 0.45, 0, 1) * 0.012
			bones[name] = frameAt(if k < shard then c + out * gap else c)
			continue
		end
		local function random(n: number): number
			local x = sin(k * 12.9898 + n * 78.233) * 43758.5453
			return x - math.floor(x)
		end
		local piece = k < shard + floor
		local slab = piece and k >= shard
		local speed = if piece then 1.7 + 1.5 * random(1) else 1.0 + 2.6 * random(1)
		local up = if piece then 2.2 + 2.2 * random(2) else 2.5 + 3 * random(2)
		local g = 15
		local rest = if slab then 0.04 elseif piece then 0.09 else 0.05
		local fall = (up + math.sqrt(up * up + 2 * g * max(c.y - rest, 0.01))) / g
		-- One flight, a little second hop, then still.
		local hop = fall * 0.45
		local a, b = min(t, fall), clamp(t - fall, 0, hop)
		local y = if t < fall
			then c.y + up * a - g / 2 * a * a
			else rest + (g / 2) * b * (hop - b) * 0.8
		local p = c + out * (speed * (a + b * 0.45))
		local q = clamp(t / (fall + hop), 0, 1)
		local flip = 720
		if slab then
			flip = 360
		elseif piece then
			flip = if k % 2 == 0 then -450 else 450
		end
		bones[name] = spin(
			frameAt(v3(p.x, max(y, rest), p.z)),
			unit(cross(out, UP)),
			rad(flip * (1 - (1 - q) ^ 1.6))
		)
	end
end

-- ---- In the game ----
--[[
	How far under the plant's middle its feet go now: down to the surface
	`under` it if there is one (nil if not), otherwise back to `usual`.
	`rising` plants (a jump) let go of the ground. All in the same units;
	`units` is the size of a model unit in them.
]]
function SeedlingMotion.legs(
	config: any,
	now: number,
	usual: number,
	under: number?,
	rising: boolean,
	units: number,
	dt: number
): number
	local far = config.footSearch * units
	local to = if under and not rising then clamp(under, usual - far, usual + far) else usual
	return now + (to - now) * min(1, dt * config.footRate)
end

-- What the plant is doing, kept between frames for `game`.
function SeedlingMotion.newState(): { [string]: any }
	return {
		t = 0,
		phase = 0,
		move = 0,
		run = 0,
		air = 0,
		landed = 9,
		wasInAir = false,
		-- Flying (the bat power up): how much it flaps, glides, and runs
		-- just over the ground; seconds since it last wasn't sinking.
		flap = 0,
		glide = 0,
		dash = 0,
		beatAt = 0,
		sinking = 0,
		-- The last take-off seen, whether it is still on that flight, and
		-- whether it has left the ground on it.
		flewAt = 0,
		flying = false,
		off = false,
	}
end

--[[
	Whether the plant is on a flight. `flewAt` is when it last took off (nil
	if it hasn't), `now` the time on the same clock and `near` whether there
	is ground right under its feet. `F` is Config/Seedling.flight.
]]
function SeedlingMotion.flying(
	F: any,
	state: { [string]: any },
	flewAt: number?,
	now: number,
	near: boolean
): boolean
	local at = flewAt or 0
	if at ~= state.flewAt then
		state.flewAt = at
		state.flying = at > 0 and now - at < F.longest
		state.off = false
	end
	if state.flying then
		if not near then
			state.off = true
		elseif state.off or now - at > F.leaveWithin then
			state.flying = false
		end
	end
	return state.flying
end

--[[
	The controls for standing, walking, running, jumping and flying. `speed`
	is over the ground in model units a second, `ahead` that speed's share
	forwards (1) or backwards (-1), `inAir` whether its feet are off the
	ground, `rise` its speed upwards. `config` is Config/Seedling. On a flight
	`height` is how far its feet are over the ground, nil otherwise: the
	leaves flap, then the legs stream behind as it glides down, then they run
	just over the ground.
]]
function SeedlingMotion.game(
	config: any,
	state: { [string]: any },
	dt: number,
	speed: number,
	ahead: number,
	inAir: boolean,
	rise: number,
	height: number?
): Controls
	local gait, F = config.gait, config.flight
	state.t += dt
	local t = state.t
	local function towards(key: string, to: number, seconds: number)
		local change = dt / seconds
		state[key] = clamp(to, state[key] - change, state[key] + change)
	end
	local going = speed > gait.still
	towards("move", if going and not inAir then 1 else 0, gait.startSeconds)
	towards(
		"run",
		clamp((speed - gait.walkSpeed) / (gait.runSpeed - gait.walkSpeed), 0, 1),
		gait.startSeconds
	)
	towards("air", if inAir then 1 else 0, if inAir then gait.airSeconds else gait.landSeconds)
	local flying = height ~= nil and inAir
	state.sinking = if flying and rise < -F.glideSink then state.sinking + dt else 0
	local gliding = state.sinking > F.glideAfter
	local low = gliding and (height :: number) < F.runHeight
	towards("flap", if flying and not gliding then 1 else 0, F.easeSeconds)
	towards("glide", if gliding and not low then 1 else 0, F.easeSeconds)
	if state.wasInAir and not inAir then
		state.landed = 0
		-- It lands already running.
		state.move = max(state.move, state.dash)
		state.air *= 1 - state.dash
		state.dash = 0
	end
	towards("dash", if low then 1 else 0, F.runEase)
	state.wasInAir = inAir
	state.landed += dt
	local move, run, air = smooth(state.move), smooth(state.run), smooth(state.air)
	local flapping, glide, dash = smooth(state.flap), smooth(state.glide), smooth(state.dash)
	state.beatAt = (state.beatAt + 2 * pi * F.beats * dt) % (2 * pi)
	-- How much the legs step, on the ground or over it.
	local stepping = max(move, dash)
	run = max(run, dash)

	-- A planted foot slides back as fast as the plant goes forwards, so it
	-- stays put on the ground, up to `maxSteps` steps a second.
	local reach = lerp(gait.walkReach, gait.runReach, run)
	local planted = lerp(0.5, gait.runPlanted, run)
	local steps = min(speed * planted / (2 * reach), gait.maxSteps)
	steps = lerp(steps, max(steps, F.runSteps), dash)
	state.phase = (state.phase + steps * dt * (if ahead < -0.3 then -1 else 1)) % 1
	local w = 2 * pi * state.phase

	local c = SeedlingMotion.rest()
	-- Standing: looks about now and then, and blinks.
	local still = (1 - move) * (1 - air)
	local glance = still
		* track(
			t % 7.3,
			{ { 2, 0 }, { 2.25, 1 }, { 3.4, 1 }, { 3.6, -0.8 }, { 4.8, -0.8 }, { 5.1, 0 } }
		)
	local blink = 1
		- track(t % 3.7, { { 1.3, 0 }, { 1.37, 1 }, { 1.48, 0 } })
		- track(t % 9.1, { { 1.6, 0 }, { 1.67, 1 }, { 1.78, 0 } })
	blink = clamp(blink, 0, 1)
	-- Landing: the pot squashes down on its legs and bounces up.
	local land = track(state.landed, { { 0, 0 }, { 0.09, -0.32 }, { 0.28, 0.08 }, { 0.46, 0 } })
	local bob = move * lerp(0.075, 0.13, run) * cos(2 * w + 0.6)
	c.at = v3(0.10 * move * sin(w), config.stand + bob + land, 0)
	c.roll = -lerp(6, 8, run) * move * sin(w)
	c.yaw = 7 * move * cos(w)
	c.pitch = move * lerp(-5, -13, run) * ahead + air * clamp(rise * 1.1, -10, 16)
	c.head = v3(
		0.10 * move * sin(w - 0.8),
		lerp(lerp(1.5, lerp(1.32, 1.18, run), move), 1.55, air)
			+ 0.07 * move * cos(2 * w - 0.9)
			+ land,
		lerp(lerp(-0.25, lerp(-0.72, -0.98, run), move), -0.7, air)
	)
	c.look = v3(
		-7 * move * cos(w - 0.5) + 20 * glance,
		5 * move * sin(2 * w - 0.6) + air * clamp(rise, -10, 10),
		7 * move * sin(w - 1) - 6 * math.abs(glance)
	)
	c.gazeYaw = 20 * glance
	c.gazePitch = -8 * air * (if rise < 0 then 1 else 0)
	-- On a flight: the pot leans into it, and lifts on each beat down.
	local lean = min(speed / gait.runSpeed, 1) * ahead
	c.pitch += lerp(0, F.flapLean * lean, flapping) + F.glideLean * glide + F.runLean * dash
	c.at += v3(0, -F.beatBob * sin(state.beatAt) * flapping, 0)
	c.beat, c.beatAt = F.beat * flapping, state.beatAt
	c.trail = glide
	c.pull = 1 - max(flapping, glide, dash)
	c.jaw = lerp(5, 6 + lerp(5, 8, run) * (1 + sin(2 * w)), move) + 28 * air
	local sly = 0.38 + 0.06 * sin(t * 1.3)
	c.openR = (sly + 0.12 + 0.33 * air) * blink
	c.openL = (sly + 0.33 * air) * blink
	c.slantR, c.slantL = 7, 13
	c.petals = 6 * move + 20 * air
	-- Arms wave as it walks; in the air they go out flat as wings and flap.
	local flap = air * lerp(10, 0, max(flapping, glide)) * sin(t * gait.flapRate)
	local swing = 20 * move * sin(w)
	local up = lerp(18, 20, move)
	c.upR = lerp(up + 10 * move * sin(w * 2 + 1) + swing * 0.4, 15 + flap, air)
	c.upL = lerp(up + 10 * move * sin(w * 2 - 1) - swing * 0.4, 15 + flap, air)
	c.curlR = lerp(lerp(42, 34, move), -14 - flap * 0.4, air)
	c.curlL = c.curlR
	-- Running, the leaves stream back.
	local back = -30 * run * move
	c.sweepR = lerp(12 + swing + back, 4, air)
	c.sweepL = lerp(12 - swing + back, 4, air)
	c.wave = lerp(lerp(13, 12, move), 3, air)
	c.waveRate = 3.4
	c.stretch = lerp(1, 1.18, air) + F.wingStretch * max(flapping, glide, dash)
	c.ripple = lerp(0.035, 0.055, max(move, air))
	c.floor = -9 * air
	c.splay = lerp(lerp(24, 8, move), 14, air)

	for _, side in SIDES do
		local s = side[2]
		-- Stepping.
		local p = (state.phase + (if s > 0 then 0 else 0.5)) % 1
		local at, lift, toe
		if p < planted then
			local f = p / planted
			local off = clamp((f - 0.72) / 0.28, 0, 1)
			at = v3(s * 0.34, 0.03 + 0.12 * off * off, lerp(-reach, reach, f) - 0.12)
			lift, toe = -22 * off, lerp(26, 0, f)
		else
			-- Whipping forward, tip trailing.
			local f = (p - planted) / (1 - planted)
			local arc = sin(pi * f)
			at = v3(
				s * (0.34 + 0.12 * arc),
				0.03 + 0.12 * (1 - f) ^ 3 + lerp(0.42, 0.6, run) * arc ^ 1.2,
				lerp(reach, -reach, smooth(f)) - 0.12
			)
			lift = track(f, { { 0, -22 }, { 0.35, -52 }, { 0.72, 12 }, { 1, 0 } })
			toe = track(f, { { 0, 0 }, { 0.35, -40 }, { 0.7, 50 }, { 1, 26 } })
		end
		-- Standing.
		at = v3(s * 0.5, 0.03, -0.02) * (1 - stepping) + at * stepping
		lift, toe = lift * stepping, lerp(16, toe, stepping)
		-- In the air: trailing behind. Not while running over the ground.
		local loose = air * (1 - dash)
		at += (v3(s * 0.4, -0.05, 0.36 + s * 0.12) - at) * loose
		lift = lerp(lift, -78, loose)
		toe = lerp(toe, -14 + 26 * sin(t * 9 + s), loose)
		-- Gliding: dragged along behind, waving.
		local drift = sin(t * F.trailRate + s * 0.8)
		at += (v3(s * 0.3, F.trailHeight + 0.1 * drift, F.trailBack) - at) * glide
		lift = lerp(lift, -172 - 10 * drift, glide)
		toe = lerp(toe, -16 * sin(t * F.trailRate + s * 0.8 - 1.2), glide)
		if s > 0 then
			c.footR, c.liftR, c.toeR = at, lift, toe
		else
			c.footL, c.liftL, c.toeL = at, lift, toe
		end
	end
	return c
end

--[[
	Bored: `t` seconds into tapping a foot and smacking its lips, on top of
	the standing controls `c`. `B` is Config/Seedling.bored.
]]
function SeedlingMotion.bored(B: any, c: Controls, t: number): Controls
	local on = track(t, { { 0, 0 }, { 0.35, 1 }, { B.stop - 0.35, 1 }, { B.stop, 0 } })
	if t > B.tapFrom and t < B.tapUntil then
		-- Up slowly, down fast.
		local beat = ((t - B.tapFrom) * B.tapRate) % 1
		local tap = track(beat, { { 0, 0 }, { 0.5, 1 }, { 0.72, 0 } })
		c.liftR += B.tapLift * tap * on
		c.toeR += 12 * tap * on
	end
	local smack = 0
	for _, from in B.smacks do
		local share = (t - from) / B.smackSeconds
		if share > 0 and share < 1 then
			smack = track(share, { { 0, 0 }, { 0.55, 1 }, { 1, 0 } })
		end
	end
	c.jaw = lerp(c.jaw, 3 + B.smackWide * smack, on)
	c.look += v3(0, B.headUp + 5 * smack, B.headTilt) * on
	c.head += v3(0.12, 0.06 * smack, 0.05) * on
	c.gazeYaw, c.gazePitch = lerp(c.gazeYaw, 0, on), lerp(c.gazePitch, 5, on)
	-- Unimpressed: half shut, one brow up.
	c.openR, c.openL = lerp(c.openR, 0.42, on), lerp(c.openL, 0.26, on)
	c.slantR, c.slantL = lerp(c.slantR, 0, on), lerp(c.slantL, 18, on)
	return c
end

--[[
	A bite, `t` seconds in, at `target` (model units, the middle of what is
	bitten) that is `radius` across from its middle: the mouth opens wide as
	the neck shoots out to it, snaps shut on it and the neck springs back.
	Returns nil once it is over. `B` is Config/Seedling.bite. `jaws` is how
	far in front of the head's middle the mouth bites.
]]
function SeedlingMotion.bite(
	B: any,
	soil: vector,
	target: vector,
	radius: number,
	t: number
): { [string]: any }?
	if t >= B.stop then
		return nil
	end
	-- From the neck's foot, no further than the longest neck.
	local from = soil + v3(0, B.fromHeight, 0)
	local way = target - from
	local distance = len(way)
	local aim = if distance > 0.01 then way / distance else v3(0, 0, -1)
	local out = clamp(distance - radius * B.sink - B.jaws, B.shortest, B.longest)
	local at = from + aim * out
	-- The head stays over the ground.
	at = v3(at.x, max(at.y, B.lowest), at.z)
	local flat = math.sqrt(aim.x * aim.x + aim.z * aim.z)
	return {
		at = at,
		yaw = math.deg(math.atan2(-aim.x, -aim.z)),
		pitch = clamp(math.deg(math.atan2(aim.y, flat)), -B.maxPitch, B.maxPitch),
		-- Shoots out, holds while the jaws shut, comes back a bit past home.
		reach = track(t, {
			{ 0, 0 },
			{ B.out, 1 },
			{ B.shut + B.grip, 1 },
			{ B.back, -0.06 },
			{ B.stop, 0 },
		}),
		jaw = track(t, {
			{ 0, 10 },
			{ B.open, B.wide },
			{ B.shutFrom, B.wide },
			{ B.shut, 0 },
			{ B.shut + 0.07, 9 },
			{ B.shut + 0.14, 2 },
		}),
		petals = track(t, { { 0, 0 }, { B.out, 40 }, { B.shut, -3 }, { B.back, 14 } }),
		eyes = track(
			t,
			{ { 0, 0.4 }, { B.open, 1 }, { B.shutFrom, 0.9 }, { B.shut, 0.05 }, { B.back, 0.4 } }
		),
		hold = track(t, { { 0, 0 }, { B.open * 0.5, 1 }, { B.back, 1 }, { B.stop, 0 } }),
	}
end

--[[
	Whether a foot landed as the walk went from phase `before` to `after` (each
	0 to 1, going round). `lands` lists where in the walk each foot comes down.
]]
function SeedlingMotion.footLanded(before: number, after: number, lands: { number }): boolean
	local gone = (after - before) % 1
	-- More than half way round in one frame is a walk going backwards.
	local from = before
	if gone > 0.5 then
		from, gone = after, 1 - gone
	end
	for _, at in lands do
		local ahead = (at - from) % 1
		if ahead > 0 and ahead <= gone then
			return true
		end
	end
	return false
end

-- Two feet: the right one lands as the walk starts, the left half way.
SeedlingMotion.LANDS = table.freeze({ 0, 0.5 })

return SeedlingMotion
