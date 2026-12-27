--!native
--!optimize 2
--[[
	How the Snaposaurus Rex (level 6) moves: long legs that bend backwards
	like a bird's, and a body that slumps to a head too heavy to lift. The head
	swings over the ground as it walks and the tail wags the other way. In a
	flight the petals stretch into wings. It bites with the vines in its mouth.

	Every row of bones starts from where it stands in the model (`rest`) and
	is moved from there, so with nothing going on it is as Wylie approved it.

	`Motion` is Rules/SeedlingMotion (passed in, as Rules require nothing),
	`config` is Config/Snaposaurus and `model` is Config/SnaposaurusModel.
]]

local SnaposaurusMotion = {}

local v3 = vector.create
local sin, cos, pi, rad = math.sin, math.cos, math.pi, math.rad
local clamp, max, min = math.clamp, math.max, math.min
local dot, cross, len = vector.dot, vector.cross, vector.magnitude
local ORIGIN = v3(0, 0, 0)
local UP = v3(0, 1, 0)
local SIDES = { { "R", 1 }, { "L", -1 } } :: { { any } }
-- Which side each arm and back vine is on, as the model has them.
local SIDE = { -1, 1, -1, 1 }

-- The arms that throw (Rules/SlashLook.throw).
local THROWS_R, THROWS_L = 4, 3

local function vec(list: { number }): vector
	return v3(list[1], list[2], list[3])
end

local function unit(a: vector): vector
	local size = len(a)
	return if size > 1e-9 then a / size else a
end

-- `p` and the directions of `f`, seen from the frame `from`.
local function within(from: any, f: any): any
	local function turn(v: vector): vector
		return v3(dot(from.x, v), dot(from.y, v), dot(from.z, v))
	end
	return { p = turn(f.p - from.p), x = turn(f.x), y = turn(f.y), z = turn(f.z) }
end

-- A row of bones, one at each point: y along the row, and x carried from
-- one bone to the next, starting from `across`.
local function chain(bones: any, names: { string }, points: { vector }, across: vector)
	local n, x = #names, across
	for i = 1, n do
		local k = clamp(i, 2, n - 1)
		local y = unit(points[k + 1] - points[k - 1])
		x = unit(x - y * dot(x, y))
		bones[names[i]] = { p = points[i], x = x, y = y, z = cross(x, y) }
	end
end

-- The frame at `share` (0 to 1) of a row of frames.
local function on(row: { any }, share: number): any
	local q = clamp(share, 0, 1) * (#row - 1)
	local low = min(math.floor(q), #row - 2)
	local a, b, f = row[low + 1], row[low + 2], q - low
	local y = unit(a.y + (b.y - a.y) * f)
	local x = a.x + (b.x - a.x) * f
	x = unit(x - y * dot(x, y))
	return { p = a.p + (b.p - a.p) * f, x = x, y = y, z = cross(x, y) }
end

-- The place at `share` of a line of points, evenly by point.
local function along(points: { vector }, share: number): vector
	local q = clamp(share, 0, 1) * (#points - 1)
	local low = min(math.floor(q), #points - 2)
	-- Rounded at the corners.
	local a = points[max(low, 1)]
	local b, c = points[low + 1], points[low + 2]
	local d = points[min(low + 3, #points)]
	local f = q - low
	return (
		b * 2
		+ (c - a) * f
		+ (a * 2 - b * 5 + c * 4 - d) * (f * f)
		+ (b * 3 - a - c * 3 + d) * (f * f * f)
	) * 0.5
end

function SnaposaurusMotion.new(Motion: any, config: any, model: any): any
	local maths = Motion.maths
	local rest: { [string]: any } = {}
	for name, r in model.rest do
		rest[name] = {
			p = v3(r[1], r[2], r[3]),
			x = v3(r[4], r[5], r[6]),
			y = v3(r[7], r[8], r[9]),
			z = v3(r[10], r[11], r[12]),
		}
	end
	local spine, frames = maths.names("Spine", model.count.Spine), {}
	for i, name in spine do
		frames[i] = rest[name]
	end
	-- What sits on the body, seen from the body where it sits.
	local S = model.shares
	local rides = { Pot = S.hip, Chest = (S.chestFrom + S.chestTo) / 2, Bloom = S.bloom, Head = 1 }
	for k, share in model.fins do
		rides[`Fin{k}`] = share
	end
	local seats = {}
	for name, share in rides do
		seats[name] = { share = share, f = within(on(frames, share), rest[name]) }
	end
	-- A row of bones, seen from the bone it hangs from.
	local function row(prefix: string, from: string): any
		local names, points = maths.names(prefix, model.count[prefix]), {}
		for i, name in names do
			points[i] = within(rest[from], rest[name]).p
		end
		return { names = names, points = points }
	end
	local arms, vines, tongues, petals = {}, {}, {}, {}
	for k = 1, 4 do
		local arm, hand = row(`Arm{k}_`, "Bloom"), rest[`Hand{k}`]
		arm.hand = within(rest.Bloom, hand)
		arm.ends = {}
		for i = 0, 1 do
			arm.ends[i] = within(hand, rest[arm.names[#arm.names - i]]).p
		end
		arm.spring = maths.newSpring3(config.arms.rate * (1 - 0.05 * k), config.arms.calm)
		arms[k] = arm
		vines[k] = row(`Vine{k}_`, "Bloom")
		tongues[k] = row(`Tongue{k}_`, "Head")
	end
	-- The petals on each side in order, from the head back, as wings.
	local sides = { [1] = {}, [-1] = {} }
	for _, p in model.petals do
		table.insert(sides[if p.way >= 0 then 1 else -1], math.abs(p.way))
	end
	table.sort(sides[1])
	table.sort(sides[-1])
	local P = config.petals
	for k, p in model.petals do
		local s = if p.way >= 0 then 1 else -1
		local list = sides[s]
		local f = ((table.find(list, math.abs(p.way)) :: number) - 1) / (#list - 1)
		petals[k] = {
			names = maths.names(`Petal{k}_`, p.count),
			spring = maths.newSpring(P.rate + 0.11 * ((k * 2) % 5), P.calm),
			side = s,
			back = f,
			way = s * maths.lerp(P.wingWay[1], P.wingWay[2], f),
			long = p.long * maths.lerp(P.wingLong[1], P.wingLong[2], f),
		}
	end
	local legs = {}
	for _, side in SIDES do
		local n = side[1]
		local names = maths.names(`Leg{n}`, model.count[`Leg{n}`])
		local points = {}
		for i, name in names do
			points[i] = rest[name].p
		end
		local joint, best, least = vec(model.legs[n].joint), 1, math.huge
		for i, p in points do
			if len(p - joint) < least then
				best, least = i, len(p - joint)
			end
		end
		legs[n] = {
			names = names,
			points = points,
			joint = joint,
			jointAt = (best - 1) / (#points - 1),
			hip = within(rest.Pot, { p = points[1], x = ORIGIN, y = ORIGIN, z = ORIGIN }).p,
			foot = vec(model.legs[n].foot),
		}
	end
	return {
		Motion = Motion,
		config = config,
		model = model,
		rest = rest,
		frames = frames,
		spine = spine,
		seats = seats,
		arms = arms,
		vines = vines,
		tongues = tongues,
		petals = petals,
		legs = legs,
		t = 0,
		tail = maths.newSpring(config.body.rate, config.body.calm),
		wings = maths.newSpring(P.openRate, P.openCalm),
		jaw = maths.newSpring(4, 0.6),
		pull = maths.newSpring3(1.2, 0.5),
	}
end

-- The whole plant moved by `by` and turned by `yaw` degrees since the last
-- step: the loose parts stay behind.
function SnaposaurusMotion.drag(sim: any, by: vector, yaw: number)
	local B = sim.config.body
	sim.tail.x = clamp((sim.tail.x or 0) - yaw * B.drag, -B.dragMost, B.dragMost)
	for _, arm in sim.arms do
		if arm.spring.x then
			arm.spring.x -= by
		end
	end
	if sim.pull.x then
		sim.pull.x -= by
	end
end

--[[
	A foot at `p` (0 to 1) of its stride: how far back it is (-1 to 1), how
	high (0 to 1), how far its heel is raised and how far its toes point up, in
	degrees. It is on the ground for the first `planted` of the stride, and its
	toes drag as it leaves.
]]
function SnaposaurusMotion.foot(
	Motion: any,
	p: number,
	planted: number
): (number, number, number, number)
	local track = Motion.track
	if p < planted then
		local f = p / planted
		return Motion.maths.lerp(-1, 1, f),
			0,
			track(f, { { 0, -1 }, { 0.12, 0 }, { 0.62, 0 }, { 1, 40 } }),
			track(f, { { 0, 5 }, { 0.12, 0 } })
	end
	local f = (p - planted) / (1 - planted)
	return Motion.maths.lerp(1, -1, Motion.maths.smooth(f)),
		sin(pi * min(f * 1.03, 1)) ^ 1.3,
		track(f, { { 0, 40 }, { 0.3, 62 }, { 0.8, 6 }, { 1, -1 } }),
		track(f, { { 0, 0 }, { 0.1, -7 }, { 0.3, -27 }, { 0.5, -34 }, { 0.78, 10 }, { 1, 5 } })
end

-- The controls for standing, walking, running, jumping and flying; the
-- arguments are SeedlingMotion.game's.
function SnaposaurusMotion.game(
	Motion: any,
	config: any,
	state: any,
	dt: number,
	speed: number,
	ahead: number,
	inAir: boolean,
	rise: number,
	height: number?
): any
	local track = Motion.track
	local lerp, smooth = Motion.maths.lerp, Motion.maths.smooth
	Motion.game(config, state, dt, speed, ahead, inAir, rise, height)
	local L, B, F, A, V, P =
		config.legs, config.body, config.flight, config.arms, config.vines, config.petals
	local move, run, air = smooth(state.move), smooth(state.run), smooth(state.air)
	local flapping, glide, dash = smooth(state.flap), smooth(state.glide), smooth(state.dash)
	local flying = max(flapping, glide)
	local stepping = max(move, dash)
	run = max(run, dash)
	local t, w = state.t, 2 * pi * state.phase
	local c: any = { stepping = stepping, flying = flying }

	-- The hips.
	local land = track(state.landed, { { 0, 0 }, { 0.12, -0.7 }, { 0.38, 0.12 }, { 0.65, 0 } })
	local breath = sin(2 * pi * B.breathRate * t)
	c.at = v3(
		L.shift * move * sin(w - 0.3),
		-L.crouch * stepping
			- lerp(L.sink, L.runSink, run) * stepping * cos(2 * w - 0.9)
			+ land
			+ 0.05 * (1 - stepping) * breath
			- F.beatBob * sin(state.beatAt) * flapping,
		0
	)
	c.yaw = -L.twist * move * cos(w)
	c.roll = -L.rock * move * sin(w - 0.3)
	c.pitch = air * (1 - flying) * clamp(rise * 0.9, -9, 12)
		+ F.flapPitch * flapping
		+ F.glidePitch * glide

	-- The neck and the tail. The head goes once from side to side in each
	-- stride, and the tail the other way.
	local still = (1 - stepping) * (1 - flying)
	local slow = 2 * pi * B.stillRate * t
	c.scan = B.scan * stepping * cos(w - 0.5) + B.stillScan * still * sin(slow)
	c.headScan = B.headScan * stepping * cos(w - 0.9) + 0.6 * B.stillScan * still * sin(slow - 0.5)
	c.headLean = B.headLean * stepping * sin(w - 0.5)
	c.nod = B.nod * stepping * sin(2 * w - 1.6) + B.breath * still * breath
	c.wag, c.wagAt = B.wag * stepping, w - 0.5
	c.stillWag, c.stillWagAt = B.stillWag * still, slow
	c.tailBounce, c.tailBounceAt = B.tailBounce * stepping, 2 * w
	c.airTail, c.airTailAt = B.airTail * flying, 2 * pi * B.airRate * t
	c.jaw = lerp(
		lerp(B.jaw + 1.5 * breath, B.walkJaw * (1 + 0.6 * sin(2 * w)), stepping),
		B.airJaw,
		air
	)

	-- Two feet, from under where they stand.
	local planted = lerp(L.planted, config.gait.runPlanted, run)
	-- A planted foot goes back as fast as the plant goes forwards.
	local reach = lerp(config.gait.walkReach, config.gait.runReach, run)
		* planted
		/ lerp(0.5, config.gait.runPlanted, run)
	c.feet = {}
	local loose = air * (1 - dash)
	for _, side in SIDES do
		local n, s = side[1], side[2]
		local p = (state.phase + (if s > 0 then 0 else 0.5)) % 1
		local back, up, heel, toes = SnaposaurusMotion.foot(Motion, p, planted)
		local drift = sin(t * F.trailRate + s * 0.9)
		c.feet[n] = {
			stepping = stepping,
			step = v3(-s * L.walkIn, lerp(L.lift, L.runLift, run) * up, L.ahead + reach * back),
			heel = heel * stepping,
			toes = toes * stepping,
			loose = loose,
			flying = flying,
			drift = drift,
		}
	end

	-- Petals, or wings.
	c.wings = flying
	c.beat = P.beat * flapping + P.glide * glide
	c.beatAt = state.beatAt
	c.petals = P.breathe * still
	c.petalStep = lerp(P.walk, P.run, run) * stepping
	c.petalStepAt = 2 * w

	-- The small mouths, each round its own slow loop.
	state.waveAt = (state.waveAt or 0) + 2 * pi * A.waveRate * lerp(1, 1.35, stepping) * dt
	state.vineAt = (state.vineAt or 0)
		+ 2 * pi * lerp(V.rate, V.walkRate, max(stepping, flying)) * dt
	c.arms = {}
	for k = 1, 4 do
		local a = state.waveAt * ({ 1, 0.86, 0.93, 1.09 })[k] + ({ 0, 2.4, 4.1, 1.2 })[k]
		local wave = vec(if k <= 2 then A.wave else A.lowWave)
		local snap = (t / A.snapEvery + ({ 0, 0.55, 0.3, 0.8 })[k]) % 1
		c.arms[k] = {
			at = v3(
				wave.x * (sin(a) + 0.35 * sin(a * 2.3 + 1)),
				wave.y * (cos(a * 1.17) + 0.3 * sin(a * 1.9)),
				wave.z * sin(a * 0.71 + 2)
			),
			yaw = A.search * sin(a + 0.9),
			pitch = A.search * 0.6 * cos(a * 1.17 + 0.9),
			gape = A.open
				+ A.snap * track(snap, { { 0, 0 }, { 0.1, 1 }, { 0.13, -0.5 }, { 0.22, 0 } }),
			at2 = a,
		}
	end
	c.vineWave = lerp(V.wave, V.walkWave, stepping)
	c.vineAt = state.vineAt
	c.flutter =
		lerp(lerp(config.fins.still, config.fins.walk, stepping), config.fins.air, max(air, flying))
	return c
end

--[[
	A bite, `t` seconds in, at `target` (the model's own space), which is
	`radius` across from its middle. Returns nil once it is over. `B` is
	Config/Snaposaurus.bite.
]]
function SnaposaurusMotion.bite(Motion: any, B: any, target: vector, radius: number, t: number): any
	if t >= B.stop then
		return nil
	end
	local track = Motion.track
	local reach = {}
	for k = 1, 4 do
		local from = B.leave + B.after * B.order[k]
		local hit = from + B.hit
		reach[k] = track(t, {
			{ from, 0 },
			{ hit, 1.03 },
			{ hit + 0.07, 0.95 },
			{ hit + B.hold, 0.98 },
			{ hit + B.hold + B.back, 0 },
		})
	end
	return {
		t = t,
		target = target,
		radius = radius,
		reach = reach,
		gape = track(t, {
			{ 0, 0 },
			{ B.open, 1 },
			{ B.shut - 0.14, 0.9 },
			{ B.shut, -0.12 },
			{ B.shut + 0.12, 0.08 },
			{ B.stop, 0 },
		}),
		look = track(t, { { 0, 0 }, { 0.2, 1 }, { B.shut, 1 }, { B.stop, 0 } }),
		strain = track(t, { { 0, 0 }, { 0.12, -0.35 }, { 0.32, 1 }, { 0.9, 0.7 }, { B.stop, 0 } }),
	}
end

--[[
	Asleep, on top of the standing controls `c`: `t` seconds since it started
	to lie down and, once it is waking, `woke` seconds since then. Returns nil
	when it is up again. `Z` is Config/Snaposaurus.sleep and `state` the one
	that made `c`.
]]
function SnaposaurusMotion.sleep(
	Motion: any,
	config: any,
	state: any,
	c: any,
	dt: number,
	t: number,
	woke: number?
): any
	local Z, A, V = config.sleep, config.arms, config.vines
	if woke and woke >= Z.wake then
		return nil
	end
	local lerp, track = Motion.maths.lerp, Motion.track
	local up = if woke then track(woke, { { 0, 1 }, { Z.wake, 0 } }) else 1
	local function over(span: { number }): number
		return track(t, { { span[1], 0 }, { span[2], 1 } }) * up
	end
	local kneel, lay = over(Z.kneel), over(Z.lay)
	local breath = sin(2 * pi * Z.breathRate * t)
	c.sleep = {
		kneel = kneel,
		lay = lay,
		tail = over(Z.tail),
		neck = over(Z.neck),
		eyes = track(t, { { Z.eyes[1], 0 }, { Z.eyes[2], 1 } })
			* (if woke then track(woke, { { 0, 1 }, { Z.wakeEyes, 0 } }) else 1),
		-- One foot shuffles in, then the other.
		feet = {
			R = track(t, { { Z.kneel[1], 0 }, { lerp(Z.kneel[1], Z.kneel[2], 0.55), 1 } }) * up,
			L = track(t, { { lerp(Z.kneel[1], Z.kneel[2], 0.4), 0 }, { Z.kneel[2], 1 } }) * up,
		},
	}
	c.at =
		v3(c.at.x, c.at.y * (1 - kneel) - Z.sink * kneel + Z.heave * lay * (0.5 + 0.5 * breath), 0)
	c.scan *= 1 - lay
	c.headScan *= 1 - lay
	c.nod *= 1 - lay
	c.stillWag *= 1 - lay
	c.jaw *= 1 - lay
	c.petals = lerp(c.petals, Z.petals, lay)
	-- The tentacles go on waving, slower.
	local slower = 2 * pi * (1 - Z.pace) * lay * dt
	state.waveAt -= slower * A.waveRate
	state.vineAt -= slower * V.rate
	c.vineWave = lerp(c.vineWave, Z.vineWave, lay)
	for k, arm in c.arms do
		arm.at *= lerp(1, Z.wave, lay)
		if k > 2 then
			local low = vec(if k == 4 then Z.overHead else Z.low)
			arm.at += v3(low.x * SIDE[k], low.y, low.z) * (if k == 4 then kneel else lay)
		end
		arm.gape = lerp(arm.gape, Z.gape, lay)
	end
	return c
end

--[[
	Growing out of a Bushiraptor: `t` seconds after the new look took over, on
	top of the standing controls `c`. Returns nil once it is done. `G` is
	Config/Snaposaurus.grow.
]]
function SnaposaurusMotion.grow(Motion: any, G: any, c: any, t: number): any
	if t >= G.stop then
		return nil
	end
	local lerp, track = Motion.maths.lerp, Motion.track
	local function over(span: { number }): number
		return track(t, { { span[1], 0 }, { span[2], 1 } })
	end
	-- Something heavy: faster and faster, then a bounce.
	local function drop(span: { number }): number
		local f = clamp((t - span[1]) / (span[2] - span[1]), 0, 1)
		local after = max(t - span[2], 0)
		return f * f * (1 + G.bounce * sin(after * 13) * math.exp(-after * 5) / 0.6)
	end
	local rise = over(G.rise)
	local calm = 1 - over(G.calm)
	local grow: any = {
		G = G,
		neck = drop(G.neck),
		chest = drop(G.chest),
		tail = over(G.tail),
		long = over(G.stretch),
		legs = lerp(G.legs, 1, rise),
		mane = 1 - over(G.mane),
		vines = {},
		whip = G.whip * calm * track(t, { { G.burst[1], 0 }, { G.burst[2], 1 } }),
		whipAt = 2 * pi * G.whipRate * t,
		eyes = 1 - over(G.eyes),
	}
	local early = 1 - rise
	c.grow = grow
	c.at -= v3(0, G.low * early, 0)
	-- The hips take the weight of the falling head.
	local hit = t - G.neck[2]
	if hit > 0 then
		c.at -= v3(0, G.thud * sin(min(hit * 9, pi)) * math.exp(-hit * 2), 0)
	end
	local settled = grow.long
	c.scan *= settled
	c.headScan *= settled
	c.stillWag *= settled
	c.tremble = G.tremble * (1 - over({ G.neck[1], G.neck[2] }))
	-- The feet step out under it, one after the other.
	grow.feet = {
		R = track(t, { { G.rise[1], 0 }, { G.rise[1] + 0.6, 1 } }),
		L = track(t, { { G.rise[1] + 0.45, 0 }, { G.rise[1] + 1.05, 1 } }),
	}
	c.flare = 0
	for k = 1, 4 do
		local from = G.burst[1] + G.burstLate * (k - 1)
		local to = from + G.burst[2] - G.burst[1]
		grow.vines[k] =
			track(t, { { from, 0.03 }, { to, G.burstPast }, { to + 0.3, 0.96 }, { to + 0.55, 1 } })
	end
	-- The petals are blown open as they come.
	c.flare = G.flare
		* track(t, {
			{ G.burst[1] - 0.1, 0 },
			{ G.burst[2], 1 },
			{ G.burst[2] + 0.5, -0.25 },
			{ G.burst[2] + 0.9, 0 },
		})
	for k, arm in c.arms do
		local a = grow.whipAt * 0.8 + k * 2.1
		arm.at += v3(sin(a), 0.7 * cos(a * 1.2), 0.5 * sin(a * 0.7)) * (G.thrown * grow.whip / G.whip)
		arm.gape += G.gape * track(t, {
			{ G.burst[1] + k * 0.12, 0 },
			{ G.burst[2] + k * 0.12, 1 },
			{ G.burst[2] + k * 0.12 + 0.12, 0 },
		})
	end
	return c
end

--[[
	Moves everything on by `dt`. Returns the bones ({ name: Frame }), or nil
	if `draw` is false. `bite`, if biting, is from SnaposaurusMotion.bite.
]]
function SnaposaurusMotion.step(
	sim: any,
	c: any,
	dt: number,
	draw: boolean,
	bite: any
): { [string]: any }?
	local Motion, config, model = sim.Motion, sim.config, sim.model
	local maths, track = Motion.maths, Motion.track
	local lerp, smooth, dir, put, spin = maths.lerp, maths.smooth, maths.dir, maths.put, maths.spin
	local child, turnAbout = maths.child, maths.turnAbout
	local B, F, P, A, V, S =
		config.body, config.flight, config.petals, config.arms, config.vines, model.shares
	sim.t += dt
	local t = sim.t

	-- Loose parts.
	local lifts, lags = {}, {}
	for k, petal in sim.petals do
		local late = k * 1.3
		local to = c.petals * sin(t * 1.7 + late)
			+ c.petalStep * sin(c.petalStepAt - 0.9 + late * 0.2)
			+ (c.flare or 0)
		local spring = petal.spring
		maths.chase(spring, clamp(to, -P.most, P.most), dt)
		lifts[k] = clamp(spring.x, -P.most, P.most)
		lags[k] = clamp(spring.v * P.lag, -P.most, P.most)
	end
	local sways = {}
	for k, arm in sim.arms do
		sways[k] = maths.chase3(arm.spring, c.arms[k].at, dt)
	end
	local wings = clamp(maths.chase(sim.wings, c.wings, dt), 0, 1.06)
	local jaw = maths.chase(sim.jaw, c.jaw, dt)
	local left = maths.chase(sim.tail, 0, dt)
	local pull = maths.chase3(sim.pull, ORIGIN, dt)
	if not draw then
		return nil
	end
	-- The small mouths rise before the petals open, and go back down after
	-- they fold, so the two don't meet.
	local level, raised = clamp(wings, 0, 1), smooth(clamp(wings / A.first, 0, 1))
	wings = max(0, (wings - P.after) / (1 - P.after))

	local sleep, grow, Z = c.sleep, c.grow, config.sleep
	local bones: { [string]: any } = {}
	local at, scan, headScan = c.at, c.scan, c.headScan
	local gape, headUp = jaw, 0
	if bite then
		local K = config.bite
		at += v3(0, 0, -K.strain * bite.strain)
		local see = bite.target - sim.rest.Head.p
		local yaw = clamp(math.deg(math.atan2(-see.x, -see.z)), -K.mostTurn, K.mostTurn)
		scan = lerp(scan, yaw * 0.55, bite.look)
		headScan = lerp(headScan, yaw * 0.45, bite.look)
		gape = lerp(jaw, 0, bite.look) + K.wide * bite.gape
		headUp = K.headUp * bite.look
	end

	-- The body, bone by bone out from the hips: each piece keeps its length
	-- and turns from where it rests.
	local rest, count = sim.frames, #sim.spine
	local hip = math.round(S.hip * (count - 1)) + 1
	local points, across = {}, {}
	local shake = c.tremble or 0
	local function piece(i: number): vector
		local share = (i - 0.5) / (count - 1)
		local d = rest[i + 1].p - rest[i].p
		local up = math.atan2(d.y, -d.z)
		up = lerp(up, rad(track(share, F.level)), level)
		local yaw, pitch, long = c.yaw, c.pitch, len(d)
		if sleep then
			local much = if share > S.chestTo
				then sleep.lay
				elseif share < S.hip then sleep.tail
				else sleep.kneel
			up = lerp(up, rad(track(share, Z.lie)), much)
			local tip = max(S.hip - share, 0) / S.hip
			yaw += Z.curl * tip ^ Z.curlLate * sleep.tail
			yaw += Z.neckCurl * smooth(max(share - Z.neckFrom, 0) / (1 - Z.neckFrom)) * sleep.neck
		end
		if grow then
			local much = if share > S.chestTo
				then grow.neck
				elseif share < S.hip then grow.tail
				else grow.chest
			up = lerp(rad(track(share, grow.G.level)), up, much)
			long *= lerp(track(share, grow.G.long), 1, grow.long)
		end
		pitch += shake * sin(t * 71 + share * 19)
		yaw += shake * sin(t * 83 + share * 23)
		if share > S.chestTo then
			local f = smooth((share - S.chestTo) / (1 - S.chestTo))
			yaw += scan * f
			pitch += c.nod * f
		elseif share < S.hip then
			local f = (S.hip - share) / S.hip
			yaw += c.wag * smooth(f) * cos(c.wagAt - B.tailLate * f) + c.stillWag * f * sin(
				c.stillWagAt - 0.9 * f
			) + left * f
			pitch += c.tailBounce * f * sin(c.tailBounceAt - 1.8 * f) + c.airTail * f * sin(
				c.airTailAt - 1.8 * f
			)
		end
		local a, e = rad(yaw), up + rad(pitch)
		across[i] = turnAbout(v3(cos(a), 0, -sin(a)), v3(-sin(a), 0, -cos(a)), rad(c.roll))
		return v3(-sin(a) * cos(e), sin(e), -cos(a) * cos(e)) * long
	end
	points[hip] = rest[hip].p + at
	for i = hip, count - 1 do
		points[i + 1] = points[i] + piece(i)
	end
	for i = hip - 1, 1, -1 do
		points[i] = points[i + 1] - piece(i)
	end
	across[count] = across[count - 1]
	local body = {}
	for i, name in sim.spine do
		local k = clamp(i, 2, count - 1)
		local y = unit(points[k + 1] - points[k - 1])
		local x = unit(across[i] - y * dot(across[i], y))
		local f = { p = points[i], x = x, y = y, z = cross(x, y) }
		body[i], bones[name] = f, f
	end
	local function seat(name: string): any
		local s = sim.seats[name]
		return child(on(body, s.share), s.f.p, s.f)
	end
	local pot = seat("Pot")
	bones.Pot, bones.Chest = pot, seat("Chest")

	-- Legs: the hip and the foot are set, and the joint behind bends to fit.
	local L = config.legs
	for _, side in SIDES do
		local n, s = side[1], side[2]
		local leg, how = sim.legs[n], c.feet[n]
		local start = put(pot, leg.hip)
		local middle = v3(leg.foot.x, 0, sim.rest.Pot.p.z)
		local ankle = leg.foot + (middle + how.step - leg.foot) * how.stepping
		local heel, toes = how.heel, how.toes
		if sleep or grow then
			-- Each foot steps to where it goes, or from where it was.
			local G = if grow then grow.G else Z
			local f = if grow then 1 - grow.feet[n] else sleep.feet[n]
			local to = v3(s * G.feet[1], leg.foot.y, G.feet[2])
			if sleep and s < 0 then
				to -= v3(0, 0, Z.leftAhead)
			end
			ankle += (to - ankle) * f + v3(0, G.step * sin(pi * f), 0)
		end
		local size = if grow then grow.legs else 1
		for _, pose in { { L.hang, L.hangTurns, how.loose }, { L.trail, L.trailTurns, how.flying } } do
			local place, turns, much = vec(pose[1]), pose[2], pose[3]
			local to = pot.p
				+ v3(
					s * place.x,
					place.y + L.trailWave * how.drift * how.flying,
					place.z + s * 0.25
				)
			ankle += (to - ankle) * much
			heel = lerp(heel, turns[1] + 5 * how.drift * how.flying, much)
			toes = lerp(toes, turns[2] + 8 * how.drift * how.flying, much)
		end
		-- It rolls over its toes.
		local ball = ankle + v3(0, 0.06, -model.toesAt)
		local sole =
			spin({ p = ORIGIN, x = v3(1, 0, 0), y = UP, z = v3(0, 0, 1) }, v3(1, 0, 0), -rad(heel))
		sole.p = ball - dir(sole, v3(0, 0.06, -model.toesAt))
		bones[`Foot{n}`] = sole
		bones[`Toes{n}`] =
			spin({ p = ball, x = v3(1, 0, 0), y = UP, z = v3(0, 0, 1) }, v3(1, 0, 0), rad(toes))
		local stop = put(sole, v3(0, L.ankle, 0))
		local restStart, restStop = leg.points[1], leg.foot + v3(0, L.ankle, 0)
		local upper, lower = len(leg.joint - restStart) * size, len(restStop - leg.joint) * size
		local gap = stop - start
		local far = clamp(len(gap), 0.8, (upper + lower) * 0.998)
		local down = unit(gap)
		-- Which way the joint points: back, as the leg itself turns.
		local function behind(d: vector): vector
			return unit(cross(d, v3(1, 0, 0)))
		end
		local restDown = unit(restStop - restStart)
		local off0 = leg.joint - restStart
		off0 -= restDown * dot(off0, restDown)
		-- Its own small lean to the side stays.
		local lean = dot(unit(off0), v3(1, 0, 0))
		local bend = unit(behind(down) + v3(lean, 0, 0))
		bend = unit(bend - down * dot(bend, down))
		local part = (far * far + upper * upper - lower * lower) / (2 * far)
		local joint = start + down * part + bend * math.sqrt(max(upper * upper - part * part, 0))
		stop = start + down * far
		local function limb(p: vector, d: vector): any
			local x = unit(v3(1, 0, 0) - d * d.x)
			return { p = p, x = x, y = d, z = cross(x, d) }
		end
		local was = {
			limb(restStart, unit(leg.joint - restStart)),
			limb(leg.joint, unit(restStop - leg.joint)),
		}
		local now = { limb(start, unit(joint - start)), limb(joint, unit(stop - joint)) }
		local line = {}
		for i, p in leg.points do
			local f = (i - 1) / (#leg.points - 1)
			local on_ = smooth(clamp((f - leg.jointAt) / (2 * L.soft) + 0.5, 0, 1))
			local thin = v3(1, size, 1)
			local a =
				put(now[1], within(was[1], { p = p, x = ORIGIN, y = ORIGIN, z = ORIGIN }).p * thin)
			local b =
				put(now[2], within(was[2], { p = p, x = ORIGIN, y = ORIGIN, z = ORIGIN }).p * thin)
			line[i] = a + (b - a) * on_
		end
		chain(bones, leg.names, line, v3(1, 0, 0))
	end

	-- The head, its jaw, and the four vines in its mouth.
	local head = seat("Head")
	head = spin(head, UP, rad(headScan))
	head = spin(head, head.x, rad(headUp + F.headTip * level * 0.5 - c.pitch * 0.5))
	head = spin(head, head.z, rad(c.headLean))
	if sleep then
		head = spin(head, head.x, rad(Z.headUp * sleep.lay))
		head = spin(head, head.z, rad(Z.headRoll * sleep.neck))
	end
	bones.Head = head
	-- Eyes that are out are back inside the skull.
	local dark = if sleep then sleep.eyes elseif grow then grow.eyes else 0
	for _, name in { "EyeR", "EyeL" } do
		local eye = within(sim.rest.Head, sim.rest[name])
		bones[name] = child(head, eye.p + v3(0, 0, Z.eyesBack * dark), eye)
	end
	local hinge = within(sim.rest.Head, sim.rest.Jaw)
	bones.Jaw = spin(child(head, hinge.p, hinge), head.x, -rad(max(gape, -9)))
	for k, tongue in sim.tongues do
		local K = config.bite
		local n, line = #tongue.points, {}
		local reach = if bite then max(bite.reach[k], 0) else 0
		-- Each has a way of its own: down the inside of the neck, straight out
		-- between the jaws, past the teeth, and only then to the target. It
		-- slides along that, so it can't come through the face.
		local door = K.doors[k]
		local side = door[1] * K.throat[1]
		local root = put(head, v3(side, K.throat[2], K.throat[3]))
		local deep = on(body, 1 - K.waits).p + head.x * side
		local waits = len(root - deep)
		local out, tip, first, second, inside, free
		if reach > 0 then
			out = put(head, v3(door[1], door[2], K.doorAt))
			inside = len(out - root)
			local bows, go = K.bow[k], bite.target - out
			go -= unit(go) * (bite.radius * 0.75)
			go = unit(go) * min(len(go), K.longest)
			local spot = unit(cross(go, UP)) * bows[1] + UP * bows[2]
			free = len(go)
			tip = out + go + spot * (bite.radius * K.spread)
			first = out + unit(out - root) * (K.straight * free)
			second = out + go * 0.62 + spot * (K.bowed * free)
		end
		for i = 1, n do
			local f = (i - 1) / (n - 1)
			local from = waits * K.pulled * min(reach, 1)
			local far = from
				+ (waits + (if reach > 0 then (inside + free) * reach else 0) - from) * f
			local p
			if far <= waits then
				p = deep + (root - deep) * (far / waits)
			elseif far <= waits + inside then
				p = root + (out - root) * ((far - waits) / inside)
			else
				local g = (far - waits - inside) / free
				local h = 1 - g
				p = out * (h * h * h)
					+ first * (3 * h * h * g)
					+ second * (3 * h * g * g)
					+ tip * (g * g * g)
				-- Holding on, it lashes along its length.
				local lash = K.lash * sin(pi * min(g, 1)) * reach
				p += (head.x * cos(k * 1.9) + UP * sin(k * 1.9)) * (lash * sin(
					2 * pi * K.lashRate * bite.t - 6 * g + k
				))
			end
			line[i] = p
		end
		chain(bones, tongue.names, line, head.x)
	end

	-- Petals.
	local bloom = seat("Bloom")
	local mane = if grow then grow.mane else 0
	if mane > 0 then
		local s = sim.seats.Bloom
		bloom = child(on(body, lerp(s.share, grow.G.maneAt, mane)), s.f.p * (1 - mane), s.f)
	end
	bones.Bloom = bloom
	local ring = { p = put(bloom, vec(model.petalsAt)), x = bloom.x, y = bloom.y, z = bloom.z }
	for k, petal in sim.petals do
		local p = model.petals[k]
		local a = rad(lerp(p.way, petal.way, wings))
		local out, side = v3(sin(a), 0, -cos(a)), v3(cos(a), 0, sin(a))
		local long = lerp(p.long, petal.long, wings)
		local steps = #p.slope
		-- As wings they lie over each other like feathers, front ones on top.
		local far, high = p.ring, lerp(p.up, P.wingHigh * (1 - petal.back), wings)
		local line, row = {}, 1
		-- Which way it goes out, and up from there.
		local rise, stretch = UP, model.stretch
		if mane > 0 then
			-- Round the neck, the ones at the head hang down, and those at the
			-- tail stand up.
			local G, w = grow.G, petal.side
			local b = rad(180 - math.abs(p.way)) * G.part * w
			out = out * (1 - mane)
				+ v3(sin(b), cos(b), 0) * mane
				+ v3(w * G.round * 4 * mane * (1 - mane), 0, 0)
			out = unit(out)
			rise = v3(0, 1 - mane, -mane)
			rise = unit(rise - out * dot(rise, out))
			side = cross(out, rise)
			stretch = lerp(stretch, 1, mane)
			long *= lerp(1, G.maneLong, mane)
			far, high = lerp(far, G.maneRing, mane), high * (1 - mane)
		end
		-- The ring of petals is longer along the back.
		local function place(f: number, h: number): vector
			local q = out * f + rise * h
			return put(ring, v3(q.x, q.y, q.z * stretch))
		end
		local lift = lifts[k] * (1 - level)
		for i = 0, steps do
			while row <= p.count and (row - 1) / (p.count - 1) * steps <= i + 1e-6 do
				line[row] = place(far, high)
				row += 1
			end
			if i < steps then
				local f = (i + 0.5) / steps
				local slope =
					lerp(p.slope[i + 1], track(f, P.wingSlope) - P.wingBack * petal.back, wings)
				if mane > 0 then
					slope = lerp(slope, track(f, grow.G.maneSlope), mane)
				end
				slope += lift * (0.3 + 0.7 * f) - lags[k] * f * f * (1 - level)
				slope += c.beat * wings * (0.45 + 0.55 * f) * sin(
					c.beatAt - f * P.late - petal.back * 0.5
				)
				local e = rad(slope)
				local step = long / steps
				local far0, high0 = far, high
				far += cos(e) * step
				high += sin(e) * step
				-- A bone part of the way along this step.
				while row <= p.count and (row - 1) / (p.count - 1) * steps < i + 1 - 1e-6 do
					local g = (row - 1) / (p.count - 1) * steps - i
					line[row] = place(lerp(far0, far, g), lerp(high0, high, g))
					row += 1
				end
			end
		end
		chain(bones, petal.names, line, dir(ring, v3(side.x, side.y, side.z * stretch)))
	end

	-- The small mouths on their vines.
	local drag = pull * V.drag
	if len(drag) > V.dragMost then
		drag = unit(drag) * V.dragMost
	end
	for k, arm in sim.arms do
		local how, s, n = c.arms[k], SIDE[k], #arm.points
		local sway = sways[k] * (1 - raised)
		local thrown, thrownOpen = ORIGIN, 0
		if k == THROWS_R and c.throwR then
			thrown, thrownOpen = c.throwR, c.throwOpenR or 0
		elseif k == THROWS_L and c.throwL then
			-- The other side: mirrored.
			thrown, thrownOpen = c.throwL * v3(-1, 1, 1), c.throwOpenL or 0
		end
		local trail = {}
		for i, p in A.trail[k] do
			trail[i] = bloom.p + dir(pot, v3(p[1] * s, p[2], p[3]))
		end
		local f = child(bloom, arm.hand.p, arm.hand)
		local yaw, pitch = how.yaw * (1 - 0.6 * raised), how.pitch * (1 - 0.6 * raised)
		local drift = v3(
			sin(t * 2 * pi * A.trailRate + k * 1.7),
			cos(t * 2 * pi * A.trailRate * 0.8 + k),
			0
		) * (A.trailWave * raised)
		-- On its way up or down it swings over the petals' edges.
		local over = v3(s * A.over[1], A.over[2], 0)
				* (4 * raised * (1 - raised) * (if k > 2 then 1 else 0))
			+ UP * (A.clear * raised * (1 - clamp(wings, 0, 1)))
		local line = {}
		for i, p in arm.points do
			local g = (i - 1) / (n - 1)
			local q = put(bloom, p) + sway * smooth(g)
			-- A bend that runs out along it.
			local r = A.ripple * sin(pi * g) ^ 2
			q += bloom.x * (r * sin(how.at2 * 2.1 - g * 5)) + bloom.z * (r * cos(
				how.at2 * 1.7 - g * 4.4
			))
			q += (along(trail, g) + drift * smooth(g) - q) * raised + over * smooth(min(g * 2, 1))
			q += thrown * smooth(g)
			line[i] = q
		end
		-- In a flight each mouth follows the way its vine goes.
		if raised > 0 then
			local much = smooth(min(raised * A.follow, 1))
			local z = unit(line[n - 3] - line[n])
			z = unit(f.z + (z - f.z) * much)
			local x = unit(f.x - z * dot(f.x, z))
			f = { p = f.p, x = x, y = cross(z, x), z = z }
		end
		f = spin(f, UP, rad(yaw))
		f = spin(f, f.x, rad(pitch))
		f.p += sway + (trail[#trail] + drift - f.p) * raised + over + thrown
		bones[`Hand{k}`] = f
		-- The last bones run straight into the back of the mouth.
		local last, before = put(f, arm.ends[0]), put(f, arm.ends[1])
		local shift, shift2 = last - line[n], before - line[n - 1]
		line[n], line[n - 1] = last, before
		for i = 2, n - 2 do
			local g = (i - 1) / (n - 2)
			line[i] += (shift * 0.4 + shift2 * 0.6) * (g * g * g)
		end
		chain(bones, arm.names, line, bloom.x)
		local open = rad(max(how.gape, 0) + thrownOpen)
		bones[`Trap{k}1`] = spin(f, f.x, open)
		bones[`Trap{k}2`] = spin(f, f.x, -open)
	end

	-- The four plain vines over the back.
	for k, vine in sim.vines do
		local s, n = SIDE[k], #vine.points
		local fan = V.trailFan[k]
		local trail = {}
		for i, p in V.trail do
			local g = (i - 1) / (#V.trail - 1)
			trail[i] = bloom.p + dir(pot, v3((p[1] + fan[1] * g * g) * s, p[2] + fan[2] * g, p[3]))
		end
		local line = {}
		local a = c.vineAt * ({ 1, 0.9, 1.08, 0.83 })[k] + k * 1.7
		for i, p in vine.points do
			local g = (i - 1) / (n - 1)
			local much = c.vineWave * g ^ 1.5
			local function sway(turn: number): vector
				return bloom.x * (much * (sin(turn - g * 3) - 0.3 * sin(turn * 0.5)))
					+ bloom.z * (0.7 * much * cos(turn * 0.8 - g * 3.4))
			end
			local wave = sway(a)
			if sleep then
				wave += (sway(c.vineAt - k * Z.vineLate) - wave) * sleep.lay
			end
			if grow then
				-- It bursts out of the middle, and whips about.
				p = vine.points[1] + (p - vine.points[1]) * grow.vines[k]
			end
			local q = put(bloom, p) + drag * (g * g * 6)
			if grow then
				local b = grow.whipAt * ({ 1, 1.13, 0.9, 1.21 })[k] + k * 1.9 - g * 4.2
				q += (bloom.x * sin(b) + bloom.z * (0.8 * cos(b * 0.9))) * (grow.whip * g ^ 1.4)
			end
			q += (along(trail, g) - q) * level
			line[i] = q + wave * lerp(1, 0.55, level)
		end
		chain(bones, vine.names, line, bloom.x)
	end

	-- Leaf spines.
	for k in model.fins do
		local f = seat(`Fin{k}`)
		bones[`Fin{k}`] = spin(f, f.z, rad(c.flutter * sin(t * 4.2 - k * 0.7)))
	end
	return bones
end

return SnaposaurusMotion
