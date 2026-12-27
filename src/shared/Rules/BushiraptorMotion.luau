--!native
--!optimize 2
--[[
	How Bushiraptor (level 5) moves: a level body balanced on two heavy legs,
	like a T. rex, its tail swinging with each step. Four tentacles with fly
	trap heads weave about, hunting; the closest one bites while the main head
	looks on. The small leaf arms grow into wings in a flight.

	`Motion` is Rules/SeedlingMotion (passed in, as Rules require nothing),
	`config` is Config/Bushiraptor and `model` is Config/BushiraptorModel.
]]

local BushiraptorMotion = {}

local v3 = vector.create
local sin, cos, pi, rad = math.sin, math.cos, math.pi, math.rad
local clamp, max, min = math.clamp, math.max, math.min
local ORIGIN = v3(0, 0, 0)
local SIDES = { { "R", 1 }, { "L", -1 } } :: { { any } }
-- The tentacles: which side each is on, and whether it is an upper one.
local VINES = { { 1, true }, { -1, true }, { 1, false }, { -1, false } } :: { { any } }

-- The ones that throw (Rules/SlashLook.throw).
local THROWS_R, THROWS_L = 3, 4

local function vec(list: { number }): vector
	return v3(list[1], list[2], list[3])
end

function BushiraptorMotion.new(Motion: any, config: any, model: any): any
	local maths = Motion.maths
	local petals, vines = {}, {}
	for k in model.mane do
		petals[k] = {
			-- No two flop at quite the same speed.
			spring = maths.newSpring(config.mane.rate + 0.13 * ((k * 2) % 5), config.mane.calm),
			names = maths.names(`Mane{k}_`, model.count.row),
		}
	end
	for k in VINES do
		vines[k] = {
			spring = maths.newSpring3(config.vines.rate * (1 - 0.05 * k), config.vines.calm),
			names = maths.names(`Vine{k}_`, model.count.vine),
			at = vec(config.vines.home[k]) + v3(0, config.stand, model.spine[#model.spine][2]),
		}
	end
	return {
		Motion = Motion,
		config = config,
		model = model,
		t = 0,
		petals = petals,
		vines = vines,
		spine = maths.names("Spine", model.count.spine),
		neck = maths.names("Neck", model.count.neck),
		tongue = maths.names("Tongue", model.count.tongue),
		LegR = maths.names("LegR", model.count.leg),
		LegL = maths.names("LegL", model.count.leg),
		OldR = maths.names("OldR", model.count.old),
		OldL = maths.names("OldL", model.count.old),
		headTurn = maths.newSpring3(config.head.rate, config.head.calm),
		jaw = maths.newSpring(5, 0.5),
		-- 0 small arms, 1 wings.
		wings = maths.newSpring(config.arms.rate, config.arms.calm),
		tail = maths.newSpring(config.tail.rate, config.tail.calm),
	}
end

-- The whole plant moved by `by` and turned by `yaw` degrees since the last
-- step: the loose parts stay behind.
function BushiraptorMotion.drag(sim: any, by: vector, yaw: number)
	local tail, T = sim.tail, sim.config.tail
	tail.x = clamp((tail.x or 0) + yaw * T.drag, -T.dragMost, T.dragMost)
	for _, vine in sim.vines do
		if vine.spring.x then
			vine.spring.x -= by
		end
	end
	if sim.headTurn.x then
		sim.headTurn.x -= v3(yaw, 0, 0)
	end
end

--[[
	A foot at `p` (0 to 1) of its stride. Returns where the ball of the foot
	is (how far back, -1 to 1, and how high, 0 to 1), then in degrees: how far
	the heel is raised, how far back the ankle leans, and how far the toes
	point up. It is on the ground for the first `planted` of the stride: it
	lands flat, and rolls off over its toes.
]]
function BushiraptorMotion.foot(
	Motion: any,
	p: number,
	planted: number
): (number, number, number, number, number)
	local lerp, smooth, track = Motion.maths.lerp, Motion.maths.smooth, Motion.track
	if p < planted then
		local f = p / planted
		return lerp(-1, 1, f),
			0,
			track(f, { { 0, -8 }, { 0.12, 0 }, { 0.55, 0 }, { 1, 52 } }),
			track(f, { { 0, 44 }, { 0.5, 38 }, { 1, 2 } }),
			track(f, { { 0, 8 }, { 0.12, 0 } })
	end
	local f = (p - planted) / (1 - planted)
	return lerp(1, -1, smooth(f)),
		sin(pi * min(f * 1.04, 1)) ^ 1.2,
		track(f, { { 0, 52 }, { 0.3, 74 }, { 0.8, 4 }, { 1, -8 } }),
		track(f, { { 0, 2 }, { 0.32, -14 }, { 0.8, 40 }, { 1, 44 } }),
		track(f, { { 0, 0 }, { 0.3, -62 }, { 0.75, 14 }, { 1, 8 } })
end

-- The controls for standing, walking, running, jumping and flying; the
-- arguments are SeedlingMotion.game's.
function BushiraptorMotion.game(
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
	local maths, track = Motion.maths, Motion.track
	local lerp, smooth = maths.lerp, maths.smooth
	local base = Motion.game(config, state, dt, speed, ahead, inAir, rise, height)
	local L, T, F, A, H, V, N =
		config.legs, config.tail, config.flight, config.arms, config.head, config.vines, config.mane
	local move, run, air = smooth(state.move), smooth(state.run), smooth(state.air)
	local flapping, glide, dash = smooth(state.flap), smooth(state.glide), smooth(state.dash)
	local flying = max(flapping, glide)
	local stepping = max(move, dash)
	run = max(run, dash)
	local t, w = state.t, 2 * pi * state.phase
	local c: any = { openR = base.openR, openL = base.openL }

	-- The hips: lowest just after each foot lands, and over the foot that is
	-- down.
	local land = track(state.landed, { { 0, 0 }, { 0.1, -0.55 }, { 0.32, 0.1 }, { 0.55, 0 } })
	local sink = lerp(L.sink, L.runSink, run)
	c.at = v3(
		L.shift * move * sin(w - 0.3),
		config.stand
			- L.crouch * stepping
			- sink * stepping * cos(2 * w - 0.9)
			+ land
			+ 0.04 * (1 - stepping) * sin(t * 1.9)
			- F.beatBob * sin(state.beatAt) * flapping,
		0
	)
	c.yaw = -L.twist * move * cos(w)
	c.roll = -L.rock * move * sin(w - 0.3)
	c.pitch = move * (1.6 * cos(2 * w - 0.4) - 3 * run * ahead)
		+ air * (1 - flying) * clamp(rise * 0.9, -9, 12)
		+ F.flapPitch * flapping
		+ F.glidePitch * glide

	-- The tail.
	c.tail = lerp(T.walk, T.run, run) * stepping
	c.tailAt = w
	c.tailStill = T.still * (1 - stepping)
	c.tailStillAt = 2 * pi * T.stillRate * t
	c.tailBounce = T.bounce * stepping
	c.tailAir = T.air * flying
	c.tailAirAt = 2 * pi * T.airRate * t

	-- Two feet.
	local planted = lerp(L.planted, config.gait.runPlanted, run)
	-- A planted foot goes back as fast as the plant goes forwards.
	local reach = lerp(config.gait.walkReach, config.gait.runReach, run)
		* planted
		/ lerp(0.5, config.gait.runPlanted, run)
	local loose = air * (1 - dash)
	c.feet = {}
	for _, side in SIDES do
		local n, s = side[1], side[2]
		local p = (state.phase + (if s > 0 then 0 else 0.5)) % 1
		local back, up, heel, lean, toes = BushiraptorMotion.foot(Motion, p, planted)
		local still = v3(s * L.out, 0, L.ahead - s * L.apart)
		local at = still
			+ (
					v3(
						s * (L.walkOut + 0.12 * up),
						lerp(L.lift, L.runLift, run) * up,
						L.ahead + reach * back
					) - still
				)
				* stepping
		heel, lean, toes = heel * stepping, lerp(38, lean, stepping), toes * stepping
		-- In a jump they hang, and on a flight they trail behind.
		for _, pose in { { L.hang, L.hangTurns, loose }, { L.trail, L.trailTurns, flying } } do
			local place, turns, on = vec(pose[1]), pose[2], pose[3]
			local drift = sin(t * F.trailRate + s * 0.9)
			local to =
				v3(s * place.x, c.at.y + place.y + L.trailWave * drift * flying, place.z + s * 0.16)
			at += (to - at) * on
			heel = lerp(heel, turns[1] + 6 * drift * flying, on)
			lean = lerp(lean, turns[2], on)
			toes = lerp(toes, turns[3] + 10 * drift * flying, on)
		end
		c.feet[n] = { at = at, heel = heel, lean = lean, toes = toes }
	end

	-- Arms, or wings.
	c.wings = flying
	c.swing = A.swing * (0.35 + 0.65 * stepping)
	c.swingAt = if stepping > 0.5 then w else t * 1.6
	c.beat = A.beat * flapping + A.glide * glide
	c.beatAt = state.beatAt

	-- The main head keeps level and looks ahead; standing, it looks about.
	local glance = track((t / H.lookEvery) % 1, {
		{ 0.08, 0 },
		{ 0.16, 1 },
		{ 0.40, 1 },
		{ 0.50, -0.9 },
		{ 0.78, -0.9 },
		{ 0.88, 0 },
	}) * (1 - stepping) * (1 - air)
	c.look = v3(
		H.look * glance + H.turn * stepping * cos(w - 0.6),
		H.tip + H.nod * stepping * sin(2 * w - 0.4),
		-3 * stepping * sin(w) - 4 * glance
	)
	c.headUp = H.bob * stepping * cos(2 * w - 1.6)
	c.gaze = 14 * glance
	c.jaw = lerp(lerp(H.jaw, H.walkJaw * (1 + 0.4 * sin(2 * w)), stepping), H.airJaw, air)

	-- Tentacles: each goes round in its own slow loop, never quite the same
	-- twice.
	state.waveAt = (state.waveAt or 0) + 2 * pi * V.waveRate * lerp(1, 1.3, stepping) * dt
	c.vines = {}
	local wave = vec(V.wave)
	wave += (vec(V.walkWave) - wave) * stepping
	wave += (vec(V.airWave) - wave) * flying
	for k in VINES do
		local a = state.waveAt * ({ 1, 0.86, 0.93, 1.09 })[k] + ({ 0, 2.4, 4.1, 1.2 })[k]
		local home = vec(V.home[k])
		home = v3(
			home.x * (1 - V.airIn * flying),
			home.y * (1 - V.airIn * flying),
			home.z - V.airAhead * flying
		)
		local snap = (t / V.snapEvery + ({ 0, 0.55, 0.3, 0.8 })[k]) % 1
		c.vines[k] = {
			at = home + v3(
				wave.x * (sin(a) + 0.35 * sin(a * 2.3 + 1)),
				wave.y * (cos(a * 1.17) + 0.3 * sin(a * 1.9)),
				wave.z * sin(a * 0.71 + 2)
			),
			-- The mouth looks round after where it is going.
			yaw = V.search * sin(a + 0.9) * 0.9,
			pitch = V.search * 0.6 * cos(a * 1.17 + 0.9),
			gape = V.open + V.snap * track(snap, {
				{ 0, 0 },
				{ 0.1, 1 },
				{ 0.13, -0.5 },
				{ 0.22, 0 },
			}),
			ripple = V.ripple,
			at2 = a,
		}
	end

	-- The mane, and the leaf spines.
	c.mane = N.breathe * (1 - stepping)
	c.maneStep = lerp(N.walk, N.run, run) * stepping
	c.maneStepAt = 2 * w
	c.maneAir = N.air * max(flapping, 0.6 * air)
	c.flutter =
		lerp(lerp(config.fins.still, config.fins.walk, stepping), config.fins.air, max(air, flying))
	return c
end

--[[
	Bored: `t` seconds into the small mouths' squabble, on top of the standing
	controls `c`. `B` is Config/Bushiraptor.bored.
]]
function BushiraptorMotion.bored(Motion: any, B: any, c: any, t: number): any
	local maths, track = Motion.maths, Motion.track
	local lerp, unit = maths.lerp, maths.unit
	local on = track(t, { { 0.1, 0 }, { 0.5, 1 }, { B.ahead, 1 }, { B.stop - 0.5, 0 } })
	local frozen = track(t, { { B.growl + 0.02, 0 }, { B.growl + 0.14, 1 } })
	local places = {}
	for k, place in B.places do
		places[k] = vec(place)
	end
	local darts, gapes, faces = {}, {}, {}
	for k in places do
		darts[k], gapes[k] = ORIGIN, 8
	end
	for _, snap in B.snaps do
		local at, who, whom = snap[1], snap[2], snap[3]
		local gap = places[whom] - places[who]
		local way = unit(gap)
		local out = track(t, { { at - 0.16, 0 }, { at, 1 }, { at + 0.08, 0.95 }, { at + 0.34, 0 } })
		darts[who] += way * ((vector.magnitude(gap) - B.short) * out)
		darts[whom] += way * (B.flinch * track(
			t,
			{ { at - 0.1, 0 }, { at + 0.06, 1 }, { at + 0.4, 0 } }
		))
		gapes[who] = max(
			gapes[who],
			B.wide
				* track(
					t,
					{ { at - 0.24, 0 }, { at - 0.08, 1 }, { at - 0.03, 1 }, { at + 0.02, 0 } }
				)
		)
		-- They look at whoever they last had to do with.
		if t > at - 0.3 then
			faces[who], faces[whom] = whom, who
		end
	end
	for k, vine in c.vines do
		local place = places[k]
		vine.at = vine.at + (place - vine.at) * on
		vine.ripple *= 1 - 0.7 * on
		vine.dart = darts[k] * (1 - frozen)
			+ unit(v3(place.x, place.y * 0.6, 0)) * (B.shrink * frozen * on)
		-- Which way it looks: at the other one, then at the main head, then
		-- ahead, all innocence.
		local shut = B.shutFrom + B.each * ({ 2, 0, 3, 1 })[k]
		local calm = track(t, { { shut, 0 }, { shut + 0.45, 1 } })
		local function toward(at: vector): (number, number)
			local see = at - place
			local flat = math.sqrt(see.x * see.x + see.z * see.z)
			local yaw = clamp(math.deg(math.atan2(see.x, -see.z)), -85, 85)
			return yaw, clamp(math.deg(math.atan2(see.y, flat)), -50, 50)
		end
		local other = faces[k]
		local yaw, pitch = toward(if other then places[other] else ORIGIN)
		local glareYaw, glarePitch = toward(v3(0, 0.2, -3.2))
		local busy = if other then track(t, { { 0.35, 0 }, { 0.7, 1 } }) else 0
		yaw = lerp(lerp(yaw, glareYaw, frozen), 4 * (if place.x > 0 then 1 else -1), calm)
		pitch = lerp(lerp(pitch, glarePitch, frozen), 6, calm)
		vine.yaw = lerp(vine.yaw, yaw, busy * on)
		vine.pitch = lerp(vine.pitch, pitch, busy * on)
		local open = lerp(lerp(gapes[k], B.gape, frozen), 1, calm)
		vine.gape = lerp(vine.gape, open, on)
	end

	-- The main head.
	local glare =
		track(t, { { B.growl - 0.16, 0 }, { B.growl, 1 }, { B.ahead, 1 }, { B.ahead + 0.5, 0 } })
	local side = track(t, {
		{ B.growl - 0.16, 0 },
		{ B.growl + 0.02, -1 },
		{ B.glareLeft, -1 },
		{ B.glareLeft + 0.4, 1 },
		{ B.ahead, 1 },
		{ B.ahead + 0.5, 0 },
	})
	local up =
		track(t, { { B.notice, 0 }, { B.notice + 0.2, 1 }, { B.growl - 0.16, 1 }, { B.growl, 0 } })
	c.look = v3(B.turn * side, lerp(c.look.y * (1 - on), -4, glare) + 5 * up, -7 * side)
	c.quickLook = glare
	c.gaze = 16 * side
	local growl = track(t, {
		{ B.growl - 0.1, 0 },
		{ B.growl + 0.06, 1 },
		{ B.growl + 0.85, 0.7 },
		{ B.growl + 1.15, 0.1 },
	})
	c.jaw = lerp(c.jaw, 1, on) + B.jaw * growl
	c.tremble = growl
	c.mane += 9 * growl
	local lids = lerp(lerp(c.openR, 0.3, up), B.lids, glare)
	-- One lid goes up as it notices.
	c.openR, c.openL = lids + 0.35 * up, lids
	return c
end

--[[
	Growing out of a Shrubosaurus, `t` seconds after the new look appears, on
	top of the standing controls `c` (Wylie's order). It starts as the old
	plant stood: the body upright as its neck, the mane down at the hips as
	its skirt, on four green legs. The neck shortens and pulls the head down
	into the petals; the legs merge into two and turn to brown wood as the
	body tips forward; two more tentacles shoot out ahead and the tail grows
	out behind; and the leaf arms fold out. `G` is Config/Bushiraptor.grow.
	Returns nil once it is over.
]]
function BushiraptorMotion.grow(Motion: any, G: any, c: any, t: number): any
	if t >= G.stop then
		return nil
	end
	local lerp, track = Motion.maths.lerp, Motion.track
	local function over(span: { number }): number
		return track(t, { { span[1], 0 }, { span[2], 1 } })
	end
	local rise, level = over(G.rise), over(G.level)
	c.grow = {
		G = G,
		tip = G.upright * (1 - level),
		-- The neck shortens, then the front of the body takes its own shape.
		short = over(G.short),
		front = level,
		-- The petals fold forwards round the head.
		fold = over(G.fold),
		legs = lerp(G.legsStart, 1, rise),
		merge = over(G.merge),
		tail = lerp(G.tailStart, 1, over(G.tail)),
		-- The leaf spines come up from the neck to the tail's tip.
		spines = lerp(1, -G.spineOver, over(G.spines)),
		-- Shooting out, the new tentacles go a little too far and come back.
		sprout = track(t, {
			{ G.sprout[1], 0 },
			{ G.sprout[2], G.sproutPast },
			{ G.sprout[2] + 0.35, 1 },
		}),
		arms = over(G.arms),
	}
	-- 1 the old legs' green, 0 brown wood.
	c.young = 1 - over(G.colour)
	c.at = v3(c.at.x, lerp(G.hipStart, c.at.y, rise), c.at.z)
	c.look = v3(c.look.x * level, lerp(0, c.look.y, level), c.look.z * level)
	c.tremble = G.tremble * (1 - level)
	c.gaze *= level
	local lids = track(t, { { G.eyesFrom, 0 }, { G.eyesFrom + 0.2, 1 }, { G.stop, 0.4 } })
	c.openR, c.openL = lids, lids
	for i, n in { "R", "L" } do
		-- The back feet step in under it.
		local s = if n == "R" then 1 else -1
		local from = G.stepFrom + (i - 1) * G.stepLate
		local on = track(t, { { from, 0 }, { from + G.stepSeconds, 1 } })
		local start = v3(s * G.hindFoot[1], 0, G.hindFoot[2])
		local foot = c.feet[n]
		foot.at = start + (foot.at - start) * on + v3(0, G.stepLift * sin(pi * on), 0)
	end
	for k, vine in c.vines do
		if k <= 2 then
			local start = vec(G.armsAt) * v3(if k == 1 then 1 else -1, 1, 1)
			vine.at = start + (vine.at - start) * level
		else
			vine.gape += G.gape * track(t, {
				{ G.sprout[1], 0 },
				{ G.sprout[2], 1 },
				{ G.sprout[2] + 0.12, 0 },
			})
		end
	end
	return c
end

-- Growing into a Snaposaurus Rex: `t` seconds into sagging, until the new
-- look takes over at `stop`. `L` is Config/Bushiraptor.leave.
function BushiraptorMotion.leave(Motion: any, L: any, c: any, t: number, stop: number): any
	local track = Motion.track
	local on = track(t, { { L.from, 0 }, { stop, 1 } })
	c.look = v3(c.look.x * (1 - on), c.look.y - L.head * on, c.look.z * (1 - on))
	c.at -= v3(0, L.sink * on, 0)
	c.pitch -= L.pitch * on
	for _, vine in c.vines do
		vine.at -= v3(0, L.tentacles * on, 0)
	end
	local lids = track(t, { { L.eyesFrom, 1 }, { L.eyesFrom + 0.4, 0 } })
	c.openR *= lids
	c.openL *= lids
	c.tremble = L.tremble * t / stop
	return c
end

-- Which small mouth is closest to `target` (the model's own space), going by
-- where they were last drawn: 1 to 4.
function BushiraptorMotion.closest(sim: any, target: vector): number
	local best, least = 1, math.huge
	for k, vine in sim.vines do
		local far = vector.magnitude(target - vine.at)
		if far < least then
			best, least = k, far
		end
	end
	return best
end

--[[
	A bite, `t` seconds in, at `target` (the model's own space), which is
	`radius` across from its middle. Returns nil once it is over. Set `mouth`
	on it to the small mouth that bites (from `closest` as the bite starts).
	`B` is Config/Bushiraptor.bite.
]]
function BushiraptorMotion.bite(Motion: any, B: any, target: vector, radius: number, t: number): any
	if t >= B.stop then
		return nil
	end
	local track = Motion.track
	return {
		mouth = 1,
		target = target,
		short = radius * B.sink + B.jaws,
		reach = track(t, {
			{ 0, -0.0 },
			{ 0.07, -0.07 },
			{ B.out, 1 },
			{ B.shut + B.grip, 1 },
			{ B.back, -0.05 },
			{ B.stop, 0 },
		}),
		gape = track(t, {
			{ 0, 12 },
			{ B.open, B.wide },
			{ B.shutFrom, B.wide },
			{ B.shut, 1 },
			{ B.shut + 0.07, 10 },
			{ B.shut + 0.14, 2 },
			{ B.stop, 12 },
		}),
		hold = track(t, { { 0, 0 }, { 0.08, 1 }, { B.back, 1 }, { B.stop, 0 } }),
		look = track(t, { { 0, 0 }, { 0.2, 1 }, { B.lookUntil, 1 }, { B.stop, 0 } }),
	}
end

-- A line through places, each stretch cut in `n`.
local function cut(points: { vector }, n: number): { vector }
	local out = { points[1] }
	for i = 2, #points do
		for k = 1, n do
			table.insert(out, points[i - 1] + (points[i] - points[i - 1]) * (k / n))
		end
	end
	return out
end

--[[
	Moves everything on by `dt`. Returns the bones ({ name: Frame }), or nil
	if `draw` is false. `bite`, if biting, is from BushiraptorMotion.bite.
]]
function BushiraptorMotion.step(
	sim: any,
	c: any,
	dt: number,
	draw: boolean,
	bite: any
): { [string]: any }?
	local Motion, config, model = sim.Motion, sim.config, sim.model
	local maths = Motion.maths
	local lerp, unit, dir, put, spin = maths.lerp, maths.unit, maths.dir, maths.put, maths.spin
	local facing, turnAbout = maths.facing, maths.turnAbout
	local size, count = model.size, model.count
	sim.t += dt
	local t = sim.t

	-- Loose parts.
	local N = config.mane
	local lifts, lags = {}, {}
	for k, petal in sim.petals do
		local late = k * 1.3
		local to = c.mane * sin(t * 1.7 + late)
			+ c.maneStep * sin(c.maneStepAt - 0.8 + late * 0.25)
			+ c.maneAir * sin(t * 9 + late)
		local spring, most = petal.spring, N.flop[k]
		maths.chase(spring, clamp(to, -most, most), dt)
		if math.abs(spring.x) > most then
			spring.x = clamp(spring.x, -most, most)
			spring.v *= -0.2
		end
		lifts[k] = spring.x
		lags[k] = clamp(spring.v * N.lag, -most, most)
	end
	local hands = {}
	for k, vine in sim.vines do
		hands[k] = maths.chase3(vine.spring, c.vines[k].at, dt) + (c.vines[k].dart or ORIGIN)
	end
	if c.throwR then
		-- A throw (Rules/SlashLook.throw).
		hands[THROWS_R] += c.throwR
	end
	if c.throwL then
		-- The other side: mirrored.
		hands[THROWS_L] += c.throwL * v3(-1, 1, 1)
	end
	local turn = maths.chase3(sim.headTurn, c.look, dt)
	local jaw = max(maths.chase(sim.jaw, c.jaw, dt), 0)
	local grown = clamp(maths.chase(sim.wings, c.wings, dt), 0, 1.1)
	local drag = maths.chase(sim.tail, 0, dt)
	if not draw then
		return nil
	end

	local bones: { [string]: any } = {}
	local at, pitch = c.at, c.pitch
	if bite then
		at += v3(0, 0, -config.bite.reach * bite.reach)
		pitch -= config.bite.lunge * bite.reach
	end
	local body = facing(at, c.yaw, pitch, c.roll)
	bones.Pot = body

	-- The body: the tail swings, and the front turns back to look ahead.
	local T = config.tail
	local grow = c.grow
	local points, last = {}, #model.spine
	local hip = model.hipShare * (last - 1) + 1
	for i, p in model.spine do
		local x, y = 0, p[1]
		if i < hip then
			local s = (hip - i) / (hip - 1)
			local bent = s ^ 1.6
			x = -bent * (c.tail * cos(c.tailAt - T.late * s) + drag)
				+ bent * c.tailStill * sin(c.tailStillAt - 0.8 * s)
			y += s * c.tailBounce * sin(2 * c.tailAt - 1.6 * s) + bent * c.tailAir * sin(
				c.tailAirAt - 1.5 * s
			)
		else
			x = -0.75 * rad(c.yaw) * p[2]
			-- Most of the pitch goes out of it by the neck.
			y += 0.55 * rad(pitch) * p[2] * ((i - hip) / (last - hip))
		end
		local place = v3(x, y, p[2])
		if grow then
			-- Drawn in: the front as the old plant's neck, the tail to a stub.
			if i < hip then
				place *= grow.tail
			else
				local share = (i - 1) / (last - 1)
				local far = lerp(
					Motion.track(share, grow.G.neck),
					Motion.track(share, grow.G.neckShort),
					grow.short
				)
				place = v3(0, 0, -far) + (place - v3(0, 0, -far)) * grow.front
			end
			place = turnAbout(place, v3(1, 0, 0), rad(grow.tip))
		end
		points[i] = put(body, place)
	end
	if grow then
		-- Bone for bone, as some parts are drawn in more than others.
		for i, name in sim.spine do
			-- (Angled as maths.lay does.)
			local k = clamp(i, 2, last - 1)
			local y = unit(points[k + 1] - points[k - 1])
			local x = unit(body.x - y * vector.dot(body.x, y))
			bones[name] = { p = points[i], x = x, y = y, z = vector.cross(x, y) }
		end
	else
		maths.lay(bones, sim.spine, points, body.x, 0)
	end
	-- A place along the body: x to its right, y ahead along it, z up.
	local function on(share: number): any
		local q = share * (last - 1)
		local low = min(math.floor(q), last - 2)
		local a, b, f = bones[sim.spine[low + 1]], bones[sim.spine[low + 2]], q - low
		local along = unit(a.y + (b.y - a.y) * f)
		local x = a.x + (b.x - a.x) * f
		x = unit(x - along * vector.dot(x, along))
		return { p = a.p + (b.p - a.p) * f, x = x, y = along, z = vector.cross(x, along) }
	end

	-- Legs: the hip and the foot are set, and the knee bends to fit.
	local L = config.legs
	local legLong = if grow then grow.legs else 1
	local thigh, shin = L.thigh * legLong, L.shin * legLong
	for _, side in SIDES do
		local n, s = side[1], side[2]
		local foot = c.feet[n]
		local ball = foot.at + v3(0, 0.06, 0)
		local sole = facing(ORIGIN, -s * 4, -foot.heel, 0)
		sole.p = ball - dir(sole, v3(0, 0.06, -size.toesAt))
		bones[`Foot{n}`] = sole
		bones[`Toes{n}`] = facing(ball, -s * 4, foot.toes, 0)
		local start = put(body, v3(model.legAt[1] * s, -0.02, 0))
		local stop = put(sole, v3(0, size.footUp, 0))
		local a = rad(foot.lean)
		local ankle = stop + v3(s * 0.04, cos(a), sin(a)) * (L.ankle * legLong)
		local gap = ankle - start
		local far = clamp(vector.magnitude(gap), 0.4, (thigh + shin) * 0.995)
		local along = unit(gap)
		-- The knee points ahead, and a little out.
		local knee = v3(s * 0.22, 0, -1)
		knee = unit(knee - along * vector.dot(knee, along))
		local part = (far * far + thigh * thigh - shin * shin) / (2 * far)
		local off = math.sqrt(max(thigh * thigh - part * part, 0))
		local joint = start + along * part + knee * off
		local line = cut({ start, joint, ankle, stop }, 8)
		maths.relax(line, 9)
		maths.lay(bones, sim[`Leg{n}`], line, body.x, 0)
		-- The old front legs, which merge into these. Grown up, nobody sees
		-- them, and they wait inside the trunks.
		local names, merge = sim[`Old{n}`], if grow then grow.merge else 1
		local old = line
		if merge < 1 then
			local G = (grow :: any).G
			local hipAt, ground = vec(G.frontHip), vec(G.frontFoot)
			local from = put(body, v3(hipAt.x * s, hipAt.y, hipAt.z))
			local to = v3(ground.x * s, 0.05, ground.z)
			local out = unit(v3(s * 0.8, -0.55, -0.45))
			old = maths.bend(
				from,
				out,
				to,
				unit(v3(s * 0.35, -0.3, -1)),
				vector.magnitude(to - from) * 1.12,
				1,
				#line - 1
			)
			for i, p in old do
				local lift = v3(0, G.stepLift * sin(pi * merge) * (i / #old), 0)
				old[i] = p + (line[i] - p) * merge + lift
			end
		end
		maths.lay(bones, names, old, body.x, 0)
	end

	-- The main head.
	local ring = on(1)
	local H = config.head
	-- Turning on someone, it doesn't wait for its spring.
	local heading = turn + (c.look - turn) * (c.quickLook or 0)
	local shake = c.tremble or 0
	heading += v3(1.1 * shake * sin(t * 88), 0.8 * shake * sin(t * 71), 0)
	local top = ring.p + ring.y * size.neckLength + ring.z * c.headUp
	if grow then
		top += ring.y * (size.neckLength * (grow.G.neckLong - 1) * (1 - grow.short))
		top += dir(body, v3(0, 0, -grow.G.headAhead * sin(rad(grow.tip))))
	end
	if bite then
		local see = bite.target - top
		local flat = math.sqrt(see.x * see.x + see.z * see.z)
		local yaw = clamp(math.deg(math.atan2(-see.x, -see.z)), -H.mostTurn, H.mostTurn)
		local down = clamp(math.deg(math.atan2(see.y, flat)), -H.mostDown, H.mostDown)
		heading += (v3(yaw, down, 0) - heading) * bite.look
	end
	top += v3(-H.lean * sin(rad(heading.x)), if bite then H.rise * bite.look else 0, 0)
	local h = facing(top, heading.x, heading.y + jaw * 0.3, heading.z)
	bones.Head = h
	local jawFrame =
		spin({ p = put(h, vec(model.jawHinge)), x = h.x, y = h.y, z = h.z }, h.x, -rad(jaw))
	bones.Jaw = jawFrame
	local reach = vector.magnitude(top - ring.p) * 1.02
	maths.lay(bones, sim.neck, maths.bend(ring.p, ring.y, top, h.z * -1, reach, 1, 12), ring.x, 0)
	local tongue = {}
	for i = 0, 6 do
		tongue[i + 1] = put(
			jawFrame,
			v3(0, -0.06, -0.42 - size.tongueLength * 0.9 * i / 6) - vec(model.jawHinge)
		)
	end
	maths.lay(bones, sim.tongue, tongue, h.x, 0)
	local open = { R = c.openR, L = c.openL }
	for n, e in model.eyes do
		local f = { p = put(h, v3(e[1], e[2], e[3])), x = h.x, y = h.y, z = h.z }
		local r = v3(e[4], e[5], e[6])
		f = spin(f, dir(h, unit(r)), vector.magnitude(r))
		bones[`Eye{n}`] = spin(f, f.y, rad(c.gaze))
		-- Open 0.4 is the lid as drawn, 0 shut, 1 wide.
		local o = if bite then lerp(open[n], 0.75, bite.look) else open[n]
		local lid = if o < 0.4 then lerp(-46, 0, o / 0.4) else lerp(0, 14, (o - 0.4) / 0.6)
		bones[`Lid{n}`] = spin(f, f.x, rad(lid))
		bones[`Under{n}`] = f
	end

	-- The mane: each petal's slope along its length, then its bones on it.
	-- As it grows, the neck draws in until the head is among them.
	local collar, around, petalLong = ring, size.ring, 1
	if grow then
		local G = grow.G
		around = lerp(G.ringStart, size.ring, grow.short)
		petalLong = lerp(G.petalStart, 1, grow.fold)
	end
	for k, petal in model.mane do
		local a = rad(petal.way)
		local out = collar.z * cos(a) - collar.x * sin(a)
		local side = collar.z * -sin(a) - collar.x * cos(a)
		local p = collar.p + collar.y * petal.up + out * around
		local steps = #petal.slope - 1
		local step = petal.long * petalLong / steps
		local names, row = sim.petals[k].names, 1
		for i = 0, steps do
			local f = i / steps
			local slope = petal.slope[i + 1]
			if grow then
				-- It hangs as the skirt did; the foot of a petal goes first.
				local late = grow.G.foldLate
				local folded = maths.smooth(clamp(grow.fold * (1 + late) - f * late, 0, 1))
				slope = lerp(Motion.track(f, grow.G.hang), slope, folded)
			end
			local e = rad(slope + lifts[k] * (0.3 + 0.7 * f) - lags[k] * f * f)
			local along = out * cos(e) + collar.y * sin(e)
			while model.rows[row] and model.rows[row] * steps < i + 1 do
				bones[names[row]] = {
					p = p + along * (step * (model.rows[row] * steps - i)),
					x = side,
					y = along,
					z = vector.cross(side, along),
				}
				row += 1
			end
			p += along * step
		end
	end

	-- Leaf arms, that grow into wings.
	local A = config.arms
	local shoulder = on(size.wingShare)
	local long = lerp(A.long, size.wingLength, grown)
	local wide = lerp(A.wide, size.wingWide, grown)
	local folded = if grow then 1 - grow.arms else 0
	long *= lerp(1, if grow then grow.G.armsStart else 1, folded)
	for _, side in SIDES do
		local n, s = side[1], side[2]
		local p = shoulder.p
			+ shoulder.x * (s * model.wingAt[1])
			+ shoulder.z * lerp(model.wingAt[2], 0, grown)
		local before = 0
		for i, share in model.wingRows do
			-- Small, the stalk hangs down and the leaf points ahead.
			local swing = rad(c.swing * sin(c.swingAt + (if s > 0 then 0 else pi) - share))
			local small = if share < 0.15
				then v3(0.5 * s, -0.8, -0.25)
				else v3(0.14 * s, -0.66, -0.74)
			small = turnAbout(small, v3(1, 0, 0), swing)
			if grow then
				-- Folded back along the body until it is time.
				small += (v3(s * 0.05, -0.1, 0.98) - small) * folded
			end
			local e = rad(
				A.rise * (1.6 - 2.4 * share)
					+ c.beat * (0.45 + 0.55 * share) * sin(c.beatAt - share * A.late)
			)
			local spread = v3(s * cos(e), sin(e), A.sweep * share)
			local go = unit(dir(body, unit(small) * (1 - grown) + spread * grown))
			local face = dir(body, v3(s, 0.25, 0) * (1 - grown) + v3(0, 1, 0) * grown)
			local x = unit(vector.cross(go, face))
			p += go * (long * (share - before))
			before = share
			for j = 1, 3 do
				bones[`Wing{n}{i}_{j}`] = {
					p = p + x * ((j - 2) * model.wingHalf[i] * (if i < 3 then 0.3 else wide)),
					x = x,
					y = go,
					z = vector.cross(x, go),
				}
			end
		end
	end

	-- Leaf spines, on edge down the back.
	for k, fin in model.fins do
		local f = on(fin[1])
		-- Their own axes at rest: x right, y up, z back.
		local high = fin[2]
		if grow then
			-- Folded forwards inside the body until it is their turn.
			local up = maths.smooth(clamp((fin[1] - grow.spines) / grow.G.spineOver, 0, 1))
			high *= up
			f = spin(f, f.x, rad(grow.G.spineFlat * (1 - up)))
		end
		f = { p = f.p + f.z * high, x = f.x, y = f.z, z = f.y * -1 }
		bones[`Fin{k}`] = spin(f, f.z, rad(c.flutter * sin(t * 4.2 - k * 0.7)))
	end

	-- Tentacles. Each one's end runs straight into the back of its mouth.
	local V, snout = config.vines, size.snout
	local function near(v: vector): vector
		return collar.p + collar.x * v.x + collar.z * v.y - collar.y * v.z
	end
	local function toward(v: vector): vector
		return collar.x * v.x + collar.z * v.y - collar.y * v.z
	end
	for k, vine in VINES do
		local s, upper = vine[1], vine[2]
		local how = c.vines[k]
		local hand = near(hands[k])
		local yaw, down = rad(how.yaw), rad(how.pitch)
		local way = toward(v3(sin(yaw) * cos(down), sin(down), -cos(yaw) * cos(down)))
		local gape, slack, ripple = how.gape, V.slack, how.ripple
		local function flip(list: { number }): vector
			return near(v3(list[1] * s, list[2], list[3]))
		end
		local line, from, leave
		if upper then
			-- Up from the back of the neck, and through the gap.
			local gap = flip(V.gap)
			from, leave = gap + collar.y * V.straight[2], collar.y
			local posts = { flip(V.start), flip(V.behind), gap - collar.y * V.straight[1], from }
			if grow then
				-- At first they leave the body over the skirt.
				for i, post in grow.G.armsFoot do
					local first = flip(post)
					posts[i] = first + (posts[i] - first) * grow.front
				end
				from = posts[4]
				local face = dir(body, v3(s * 0.8, -0.1, -0.6))
				way = unit(face + (way - face) * grow.front)
			end
			line = cut(posts, 5)
		else
			from = flip(V.lowStart)
			leave = unit(toward(v3(V.lowWay[1] * s, V.lowWay[2], V.lowWay[3])))
			if grow then
				-- Curled up inside the body until they sprout.
				local inside = on(grow.G.sproutFrom)
				local deep = inside.p - inside.y * grow.G.sproutDeep
				from = deep + (from - deep) * grow.sprout
				local first = deep + inside.y * 0.3
				hand = first + (hand - first) * grow.sprout
				way = unit(inside.y + (way - inside.y) * grow.sprout)
				leave = unit(inside.y + (leave - inside.y) * grow.sprout)
			end
			line = { from }
		end
		if bite then
			local aim = unit(bite.target - from)
			if k == bite.mouth then
				local off = bite.target - from
				local far = min(vector.magnitude(off) - bite.short, config.bite.longest)
				hand += (from + aim * far - hand) * bite.reach
				local on_ = bite.hold
				way = unit(way + (aim - way) * on_)
				gape = lerp(gape, bite.gape, on_)
				slack = lerp(slack, 1.015, clamp(bite.reach, 0, 1))
				ripple *= 1 - bite.look
			else
				way =
					unit(way + (unit(bite.target - hand) - way) * (config.bite.others * bite.look))
				hand += (bite.target - hand) * (config.bite.othersMove * bite.look)
			end
		end
		local free =
			maths.bend(from, leave, hand, way, vector.magnitude(hand - from) * slack, 1, 18)
		local side = unit(vector.cross(hand - from, collar.z))
		for i, p in free do
			if i > 1 then
				local f = (i - 1) / (#free - 1)
				-- A bend that runs out along it, gone by the mouth.
				local r = ripple * sin(pi * f) ^ 2
				table.insert(
					line,
					p
						+ side * (r * sin(how.at2 * 2.1 - f * 5))
						+ collar.z * (r * 0.8 * cos(how.at2 * 1.7 - f * 4.4))
				)
			end
		end
		maths.relax(line, 5)
		for i = 2, #line - 1 do
			-- Round the main head, not through it.
			local p = line[i]
			local along = clamp(vector.dot(h.p - p, h.z) / snout, 0, 1)
			local off = p - (h.p - h.z * (snout * along))
			local far, clear = vector.magnitude(off), lerp(V.clear[1], V.clear[2], along)
			if far < clear and far > 0.01 then
				line[i] = p + off * ((clear - far) / far) * min((i - 1) / 5, 1)
			end
		end
		maths.lay(bones, sim.vines[k].names, maths.relax(line, 4), collar.x, 0)
		local final = bones[sim.vines[k].names[count.vine]]
		sim.vines[k].at = final.p
		local z = final.y * -1
		local x = unit(vector.cross(collar.z, z))
		local f = { p = final.p, x = x, y = vector.cross(z, x), z = z }
		f = spin(f, f.z, rad(-10 * s))
		bones[`Hand{k}`] = f
		local thrown = if k == THROWS_R
			then c.throwOpenR
			elseif k == THROWS_L then c.throwOpenL
			else nil
		local a = rad(max(gape, 0) + (thrown or 0))
		bones[`Trap{k}1`] = spin(f, f.x, a)
		bones[`Trap{k}2`] = spin(f, f.x, -a)
	end
	return bones
end

return BushiraptorMotion
