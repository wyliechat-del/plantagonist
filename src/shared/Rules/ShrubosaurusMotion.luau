--!native
--!optimize 2
--[[
	How Shrubosaurus (level 4) moves. Its neck, jaw and front legs are laid as
	the Seedling's are, by Rules/SeedlingMotion. On top of that: a walk on
	four legs like a dog's, a head that weaves with each step, tentacles that
	wave about, and a skirt of petals, two of which are its wings.

	`Motion` is Rules/SeedlingMotion (passed in, as Rules require nothing),
	`config` is Config/Shrubosaurus and `model` is Config/ShrubosaurusModel.
]]

local ShrubosaurusMotion = {}

local v3 = vector.create
local sin, cos, pi, rad = math.sin, math.cos, math.pi, math.rad
local clamp, max, min = math.clamp, math.max, math.min
local ORIGIN = v3(0, 0, 0)
local SIDES = { { "R", 1 }, { "L", -1 } } :: { { any } }
-- Where each foot is in the stride: walking they land one at a time, back
-- then front on one side and then the other. The front foot follows soon
-- after the back one, as an elephant's does, so it is out of the way before
-- the back foot swings past. Running, corner to corner.
ShrubosaurusMotion.STRIDE = table.freeze({
	HindR = table.freeze({ 0, 0 }),
	LegR = table.freeze({ 0.12, 0.5 }),
	HindL = table.freeze({ 0.5, 0.5 }),
	LegL = table.freeze({ 0.62, 1 }),
})

local function vec(list: { number }): vector
	return v3(list[1], list[2], list[3])
end

function ShrubosaurusMotion.new(Motion: any, config: any, model: any): any
	local maths = Motion.maths
	local petals = {}
	for k, petal in model.skirt do
		-- No two flop at quite the same speed.
		petals[k] = {
			spring = maths.newSpring(config.skirt.rate + 0.11 * ((k * 2) % 5), config.skirt.calm),
			names = maths.names(`Skirt{k}_`, model.count.row),
			way = rad(petal.way),
		}
	end
	local body = Motion.new(model)
	body.legAt = { model.hipAt[1], model.hipAt[2], -model.hipAt[3] }
	body.neckTop = maths.newSpring3(config.neck.rate, config.neck.calm)
	return {
		Motion = Motion,
		config = config,
		model = model,
		body = body,
		petals = petals,
		-- 0 hanging, 1 spread in the air.
		spread = maths.newSpring(1.8, 0.7),
		handR = maths.newSpring3(config.arms.rate, config.arms.calm),
		handL = maths.newSpring3(config.arms.rate * 0.92, config.arms.calm),
		armR = maths.names("ArmR", model.count.arm),
		armL = maths.names("ArmL", model.count.arm),
		HindR = maths.names("HindR", model.count.leg),
		HindL = maths.names("HindL", model.count.leg),
	}
end

function ShrubosaurusMotion.drag(sim: any, by: vector, yaw: number)
	sim.Motion.drag(sim.body, by, yaw)
end

--[[
	A foot at `p` (0 to 1) of its stride, from the middle of that stride: how
	far back it is (-1 to 1), how high (0 to 1), and how far its toe lifts and
	curls. It is on the ground for the first `planted` of the stride.
]]
function ShrubosaurusMotion.foot(
	Motion: any,
	p: number,
	planted: number
): (number, number, number, number)
	local lerp, smooth = Motion.maths.lerp, Motion.maths.smooth
	if p < planted then
		local f = p / planted
		local off = clamp((f - 0.8) / 0.2, 0, 1)
		return lerp(-1, 1, f), 0.22 * off * off, -20 * off, lerp(20, 2, f)
	end
	local f = (p - planted) / (1 - planted)
	local arc = sin(pi * f)
	return lerp(1, -1, smooth(f)),
		0.22 * (1 - f) ^ 3 + arc,
		Motion.track(f, { { 0, -20 }, { 0.35, -46 }, { 0.75, 10 }, { 1, 0 } }),
		Motion.track(f, { { 0, 2 }, { 0.35, -30 }, { 0.7, 36 }, { 1, 20 } })
end

-- Where in the walk each of the four feet lands, `run` (0 to 1) of the way
-- from walking to running.
function ShrubosaurusMotion.lands(run: number): { number }
	local lands = {}
	for _, at in ShrubosaurusMotion.STRIDE do
		table.insert(lands, (at[1] + (at[2] - at[1]) * run) % 1)
	end
	return lands
end

-- The controls for standing, walking, running, jumping and flying; the
-- arguments are SeedlingMotion.game's, and how far over the ground it is.
function ShrubosaurusMotion.game(
	Motion: any,
	config: any,
	state: any,
	dt: number,
	speed: number,
	ahead: number,
	inAir: boolean,
	rise: number,
	height: number?,
	over: number?
): any
	local maths = Motion.maths
	local lerp, smooth = maths.lerp, maths.smooth
	local c = Motion.game(config, state, dt, speed, ahead, inAir, rise, height)
	local L, N, A, S = config.legs, config.neck, config.arms, config.skirt
	local move, run, air = smooth(state.move), smooth(state.run), smooth(state.air)
	local flapping, glide, dash = smooth(state.flap), smooth(state.glide), smooth(state.dash)
	local flying = max(flapping, glide, dash)
	local stepping = max(move, dash)
	run = max(run, dash)
	local t, w = state.t, 2 * pi * state.phase

	-- The heavy body: it rolls towards the side whose feet are down, and
	-- sinks a little as each pair of feet lands.
	local weight = lerp(1, 1.5, run) * move
	c.at = v3(
		0.09 * weight * sin(w),
		config.stand + (c.at.y - config.stand) * (1 - move) - L.sink * weight * cos(2 * w - 1),
		0
	)
	if move > 0 and run > 0 then
		c.at += v3(0, 0.1 * run * move * sin(2 * w), 0)
	end
	c.roll = -L.rock * weight * sin(w)
	c.yaw = 2.5 * move * cos(w)
	c.pitch = (c.pitch - move * lerp(-5, -13, run) * ahead) + 1.4 * weight * sin(2 * w)

	-- The head weaves: furthest to the side of the front foot that lands.
	local lands = 2 * pi * ShrubosaurusMotion.STRIDE.LegR[1]
	local side = sin(w - lands + pi / 2)
	local late = sin(w - lands + pi / 2 - 0.7)
	local weave = lerp(N.weave, N.runWeave, run) * move
	c.head = v3(
		weave * side,
		lerp(lerp(N.up, N.walkUp, move), N.airUp, air) + N.nod * move * cos(2 * w),
		lerp(lerp(N.ahead, N.walkAhead, move), N.airAhead, air)
	)
	c.look = v3(
		c.look.x * (1 - move) + N.turn * move * late,
		lerp(N.tip, N.airTip, air) + 3 * move * cos(2 * w),
		c.look.z * (1 - move) - N.roll * move * side
	)
	c.neckLean = v3(-0.25 * move * side, 0, 0.35)
	c.nape = lerp(0.2, 0.1, air)
	c.jaw = lerp(lerp(config.jaw.still, config.jaw.walk, move), config.jaw.air, air * (1 - glide))
	c.gazeYaw *= 1 - move

	-- Four feet.
	local planted = lerp(L.planted, config.gait.runPlanted, run)
	-- A planted foot goes back as fast as the plant goes forwards.
	local reach = lerp(config.gait.walkReach, config.gait.runReach, run)
		* planted
		/ lerp(0.5, config.gait.runPlanted, run)
	local loose = air * (1 - dash)
	local feet = {}
	for name, at in ShrubosaurusMotion.STRIDE do
		local s = if string.sub(name, -1) == "R" then 1 else -1
		local front = string.sub(name, 1, 3) == "Leg"
		local p = (state.phase - lerp(at[1], at[2], run)) % 1
		local back, up, lift, curl = ShrubosaurusMotion.foot(Motion, p, planted)
		local z = if front then L.front else L.hind
		-- Standing, no two feet are quite level.
		local still = v3(s * L.out, 0.03, z + (if front == (s > 0) then -0.22 else 0.16))
		local step = v3(
			s * ((if front then L.walkOut else L.hindOut) + 0.1 * min(up, 1)),
			0.03 + lerp(L.lift, L.runLift, run) * up,
			z + reach * back
		)
		local foot = still + (step - still) * stepping
		lift, curl = lift * stepping, lerp(12, curl, stepping)
		-- In a jump they dangle.
		foot += (v3(s * 1.15, 0.1, z * 0.75 + 0.45) - foot) * loose
		lift = lerp(lift, -58, loose)
		curl = lerp(curl, -10 + 14 * sin(t * 6 + s + z), loose)
		-- On a flight they trail behind, waving.
		local drift = sin(t * config.flight.trailRate + s * 0.8 + z)
		local trail = vec(if front then L.trailFront else L.trailHind)
		foot += (v3(s * trail.x, trail.y + 0.1 * drift, trail.z) - foot) * c.trail
		lift = lerp(lift, -168 - 8 * drift, c.trail)
		curl = lerp(curl, -14 * sin(t * config.flight.trailRate + s - 1.2), c.trail)
		feet[name] = { at = foot, lift = lift, curl = curl }
	end
	c.footR, c.liftR, c.toeR = feet.LegR.at, feet.LegR.lift, feet.LegR.curl
	c.footL, c.liftL, c.toeL = feet.LegL.at, feet.LegL.lift, feet.LegL.curl
	c.hind = { R = feet.HindR, L = feet.HindL }
	c.bow, c.bowAhead = L.bow, L.arch
	c.shin, c.foot = L.shin, L.foot
	c.splay = L.splay
	c.ripple = lerp(0.015, 0.03, max(move, air))
	if over then
		c.floor = -over
	end

	-- Tentacles: each goes round in its own slow loop.
	local wave = lerp(lerp(A.wave, A.walkWave, move), A.airWave, air)
	state.waveAt = (state.waveAt or 0) + 2 * pi * A.waveRate * lerp(1, 1.35, move) * dt
	for _, arm in SIDES do
		local n, s = arm[1], arm[2]
		local at = vec(A.still) + (vec(A.walk) - vec(A.still)) * move
		at += (vec(A.air) - at) * air
		local a = state.waveAt * (if s > 0 then 1 else 0.87) + (if s > 0 then 0 else 2.2)
		at += v3(0.45 * wave * sin(a * 1.31 + 1), wave * sin(a), 0.85 * wave * cos(a))
		c[`arm{n}`] = at
		local snap = (t / A.snapEvery + (if s > 0 then 0 else 0.45)) % 1
		c[`gape{n}`] = (
			A.open
			+ A.snap
				* Motion.track(snap, {
					{ 0, 0 },
					{ 0.12, 1 },
					{ 0.16, -0.35 },
					{ 0.24, 0 },
				})
		) * (1 - 0.5 * air)
		c[`tip{n}`] = 0
	end
	c.waveAt = state.waveAt
	c.armRipple = lerp(A.ripple, A.walkRipple, move)

	-- The skirt.
	c.spread = flying
	c.skirt = S.breathe * (1 - move)
	c.skirtAt = t * 1.7
	c.skirtStep = lerp(S.walk, S.run, run) * move * (1 - air)
	c.skirtStepAt = 2 * w
	c.skirtLift = S.jump * air * (1 - flying)
	c.wing = S.wing * flapping + 3 * glide
	c.others = S.other * max(flapping, 0.5 * glide)
	c.beatAt = state.beatAt
	c.flutter = lerp(lerp(config.leaves.still, config.leaves.walk, move), config.leaves.air, air)
	return c
end

--[[
	Growing out of a Saplodocus, `t` seconds after the new look appears, on
	top of the standing controls `c`. The skirt starts up on the neck, shut
	round the new head as the old flower was. It peels open backwards, slides
	down to the hips, and the head, tentacles and back legs grow out. `G` is
	Config/Shrubosaurus.grow. Returns nil once it is over.
]]
function ShrubosaurusMotion.grow(Motion: any, G: any, c: any, t: number): any
	if t >= G.stop then
		return nil
	end
	local lerp, track = Motion.maths.lerp, Motion.track
	local slide = track(t, { { G.slideFrom, 0 }, { G.slideUntil, 1 } })
	c.grow = {
		cup = G.cup,
		peel = clamp((t - G.peelFrom) / (G.peelUntil - G.peelFrom), 0, 1),
		late = G.peelLate,
		curl = G.peelCurl,
		ring = G.slideTop * (1 - slide),
		long = lerp(G.petalStart, 1, track(t, { { 0.2, 0 }, { G.slideUntil, 1 } })),
		finAfter = G.finAfter,
		finOver = G.finOver,
		finFlat = G.finFlat,
		hind = lerp(G.hindStart, 1, track(t, { { G.hindFrom, 0 }, { G.hindUntil, 1 } })),
	}
	-- 1 the old flower's colours, 0 the skirt's own.
	c.young = 1 - track(t, { { G.colourFrom, 0 }, { G.colourUntil, 1 } })
	c.skirtLift += G.flop * track(t, {
		{ G.slideUntil - 0.45, 0 },
		{ G.slideUntil - 0.1, 1 },
		{ G.slideUntil + 0.05, 0 },
	})

	local down = track(t, { { G.lookFrom, 0 }, { G.lookUntil, 1 } })
	c.look = v3(c.look.x * down, lerp(G.tip, c.look.y, down), c.look.z * down)
	c.head = v3(c.head.x * down, lerp(G.headUp, c.head.y, down), lerp(0, c.head.z, down))
	c.jaw += G.roar * track(t, {
		{ G.roarFrom, 0 },
		{ G.roarWide, 1 },
		{ G.roarHold, 0.9 },
		{ G.roarShut, 0 },
	})
	local lids = track(t, { { G.eyesFrom, 0 }, { G.eyesFrom + 0.25, 1 }, { G.stop, 0.5 } })
	c.openR, c.openL = lids, lids
	c.gazeYaw *= down

	c.armLong = lerp(G.armsStart, 1, track(t, { { G.armsFrom, 0 }, { G.armsUntil, 1 } }))
	local reach = track(t, {
		{ G.slideUntil - 0.75, 0 },
		{ G.slideUntil - 0.4, 1 },
		{ G.slideUntil - 0.1, 1 },
		{ G.slideUntil + 0.35, 0 },
	})
	for i, n in { "R", "L" } do
		c[`arm{n}`] += v3(G.armsReach[1], G.armsReach[2], 0) * reach
		local s = if n == "R" then 1 else -1
		local from = G.stepFrom + (i - 1) * G.stepSeconds
		local on = track(t, { { from, 0 }, { from + G.stepSeconds, 1 } })
		local start = v3(s * G.feetStart[1], 0.03, G.feetStart[2])
		c[`foot{n}`] = start + (c[`foot{n}`] - start) * on + v3(0, G.stepLift * sin(pi * on), 0)
	end
	c.tremble = G.tremble * (1 - track(t, { { 0, 0 }, { G.peelUntil, 1 } }))
	return c
end

--[[
	Growing up into a Bushiraptor: `t` seconds in, on top of the controls `c`,
	until the new look takes over at `stop`: it looks ahead, shuts its eyes
	and shakes harder and harder. `L` is Config/Shrubosaurus.leave.
]]
function ShrubosaurusMotion.leave(Motion: any, L: any, c: any, t: number, stop: number): any
	local track = Motion.track
	local on = track(t, { { L.from, 0 }, { stop, 1 } })
	c.look *= 1 - on
	c.head = v3(c.head.x * (1 - on), c.head.y, c.head.z)
	c.at -= v3(0, L.sink * on, 0)
	c.skirtLift += L.lift * on
	local lids = track(t, { { L.eyesFrom, 1 }, { L.eyesFrom + 0.25, 0 } })
	c.openR *= lids
	c.openL *= lids
	c.tremble = L.tremble * t / stop
	return c
end

--[[
	Bored: `t` seconds into the tentacle mouths' two yawns, on top of the
	standing controls `c`. `B` is Config/Shrubosaurus.bored.
]]
function ShrubosaurusMotion.bored(Motion: any, B: any, c: any, t: number): any
	local lerp, track = Motion.maths.lerp, Motion.track
	local look = 0
	for i, from in B.yawns do
		local n = if i == 1 then "R" else "L"
		local s = if i == 1 then 1 else -1
		-- A breath in, wide open, then shut with a little droop.
		local up = track(t, {
			{ from - 0.1, 0 },
			{ from + B.wide, 1 },
			{ from + B.hold, 1 },
			{ from + B.shut + 0.1, -0.12 },
			{ from + B.shut + 0.6, 0 },
		})
		local open = track(t, {
			{ from + 0.1, 0 },
			{ from + 0.4, 0.2 },
			{ from + B.wide, 1 },
			{ from + B.hold, 0.95 },
			{ from + B.shut, 0 },
		})
		c[`arm{n}`] += (vec(B.reach) - c[`arm{n}`]) * up
		c[`gape{n}`] = lerp(c[`gape{n}`], 0, math.abs(up))
			+ B.gape * open
			+ 1.2 * open * sin(t * 34)
		c[`tip{n}`] = B.tip * up
		look += s * track(t, {
			{ from + B.notice, 0 },
			{ from + B.notice + 0.5, 1 },
			{ from + B.shut + B.leave, 1 },
			{ from + B.shut + B.leave + 0.5, 0 },
		})
	end
	local on = math.abs(look)
	-- Yaw is + to the plant's left.
	c.look = v3(
		lerp(c.look.x, 0, on) - B.turn * look,
		c.look.y + B.down * on,
		lerp(c.look.z, 0, on) + 6 * look
	)
	c.head += v3(-B.lean * look, 0.05 * on, 0.2 * on)
	c.gazeYaw = lerp(c.gazeYaw, 0, on) - B.gaze * look
	c.gazePitch = lerp(c.gazePitch, -4, on)
	-- Unimpressed.
	c.openR, c.openL = lerp(c.openR, 0.36, on), lerp(c.openL, 0.36, on)
	return c
end

-- A bite, `t` seconds in, as in SeedlingMotion.bite.
function ShrubosaurusMotion.bite(
	Motion: any,
	B: any,
	soil: vector,
	target: vector,
	radius: number,
	t: number
): any
	return Motion.bite(B, soil, target, radius, t)
end

-- The frame the skirt hangs from as it slides down the neck: `at` is how far
-- up the neck it is, 0 on the body and 1 at the head.
function ShrubosaurusMotion.ring(maths: any, bones: any, body: any, at: number): any
	local pot = bones.Pot
	if at <= 0 then
		return pot
	end
	local names, soil = body.neck, body.size.soilY
	local i = at * (#names - 1) + 1
	local low = min(math.floor(i), #names - 1)
	local a, b = bones[names[low]], bones[names[low + 1]]
	local f = i - low
	local y = maths.unit(a.y + (b.y - a.y) * f)
	local on = maths.smooth(min(at / 0.15, 1))
	y = maths.unit(pot.y + (y - pot.y) * on)
	local x = maths.unit(pot.x - y * vector.dot(pot.x, y))
	-- Petals are placed from the body's middle, so this is as far below.
	local p = a.p + (b.p - a.p) * f - y * soil
	return { p = pot.p + (p - pot.p) * on, x = x, y = y, z = vector.cross(x, y) }
end

local function turned(maths: any, from: any, p: vector, r: vector): any
	local f = { p = maths.put(from, p), x = from.x, y = from.y, z = from.z }
	local angle = vector.magnitude(r)
	if angle < 1e-5 then
		return f
	end
	return maths.spin(f, maths.dir(from, r / angle), angle)
end

--[[
	Moves everything on by `dt`. Returns the bones ({ name: Frame }), or nil
	if `draw` is false. `bite`, if biting, is from ShrubosaurusMotion.bite.
]]
function ShrubosaurusMotion.step(
	sim: any,
	c: any,
	dt: number,
	draw: boolean,
	bite: any
): { [string]: any }?
	local Motion, config, model = sim.Motion, sim.config, sim.model
	local maths = Motion.maths
	local lerp, unit, dir, put, spin = maths.lerp, maths.unit, maths.dir, maths.put, maths.spin
	if bite then
		c = table.clone(c)
		c.pitch -= config.bite.lunge * bite.reach
	end
	local bones = Motion.step(sim.body, c, dt, draw, bite)
	local t = sim.body.t

	-- Loose parts.
	local S = config.skirt
	local spread = maths.chase(sim.spread, c.spread, dt)
	local lifts, lags = {}, {}
	for k, petal in sim.petals do
		local wing = model.skirt[k].wing
		local late = petal.way
		local to = c.skirt * sin(c.skirtAt + k * 1.3)
			+ c.skirtStep * (0.35 + sin(c.skirtStepAt + late))
			+ c.skirtLift
		if not wing then
			to += c.others * sin(c.beatAt - 0.9 - late * 0.4)
		end
		local spring = petal.spring
		maths.chase(spring, to, dt)
		if spring.x < S.least then
			spring.x = S.least
			spring.v = math.abs(spring.v) * 0.3
		elseif spring.x > S.most then
			spring.x = S.most
			spring.v = min(spring.v, 0)
		end
		lifts[k] = spring.x
		lags[k] = clamp(spring.v * S.lag, -22, 22)
	end
	local hands = {}
	for _, side in SIDES do
		local n = side[1]
		hands[n] = maths.chase3(sim[`hand{n}`], c[`arm{n}`], dt)
	end
	if c.throwR then
		-- A throw (Rules/SlashLook.throw).
		hands.R += c.throwR
	end
	if c.throwL then
		hands.L += c.throwL
	end
	if bones == nil then
		return nil
	end
	local body, head = bones.Pot, bones.Head

	local grow = c.grow

	-- Back legs.
	for _, side in SIDES do
		local n, s = side[1], side[2]
		local foot = c.hind[n]
		Motion.leg(bones, sim[`Hind{n}`], sim.body, c, {
			side = s,
			hip = v3(model.hipAt[1] * s, model.hipAt[2], model.hipAt[3]),
			at = foot.at,
			lift = foot.lift,
			curl = foot.curl,
			ahead = -c.bowAhead,
			splay = config.legs.hindSplay,
			out = if grow then grow.hind else nil,
		})
	end

	-- The skirt: each petal's slope along its length, then its bones on it.
	local rows = model.rows
	for k, petal in model.skirt do
		local a = rad(petal.way)
		local ring = if grow
			then ShrubosaurusMotion.ring(maths, bones, sim.body, grow.ring)
			else body
		local out = dir(ring, v3(sin(a), 0, -cos(a)))
		local side = dir(ring, v3(cos(a), 0, sin(a)))
		local p = put(ring, v3(sin(a) * petal.ring, petal.up, -cos(a) * petal.ring))
		local count = #petal.hang - 1
		local long = petal.long * (if grow then grow.long else 1)
		local step = long / count * (if petal.wing then lerp(1, S.wingLong, spread) else 1)
		local lift, lag = lifts[k], lags[k]
		local names, row = sim.petals[k].names, 1
		for i = 0, count do
			local f = i / count
			local e = lerp(petal.hang[i + 1], petal.air[i + 1], spread)
				+ lift * (0.35 + 0.65 * min(f * 2, 1))
				- lag * f
			if petal.wing then
				-- A wing beats from its foot, and its tip follows late.
				e += c.wing * (0.4 + 0.6 * min(f * 2.5, 1)) * sin(c.beatAt - f * 1.1)
			end
			if grow then
				-- Shut, then peeling back from the tip.
				local peel =
					maths.smooth(clamp(grow.peel * (1 + grow.late) - (1 - f) * grow.late, 0, 1))
				local at = f * (#grow.cup - 1) + 1
				local low = min(math.floor(at), #grow.cup - 1)
				local shut = lerp(grow.cup[low], grow.cup[low + 1], at - low)
				e = lerp(shut, e, peel) - grow.curl * f * f * sin(pi * peel)
			end
			e = rad(e)
			local along = out * cos(e) + ring.y * sin(e)
			while rows[row] and rows[row] * count < i + 1 do
				bones[names[row]] = {
					p = p + along * (step * (rows[row] * count - i)),
					x = side,
					y = along,
					z = vector.cross(side, along),
				}
				row += 1
			end
			p += along * step
		end
	end

	-- Leaves round the neck's foot, and down the back of it.
	for k, at in model.sprouts do
		local a = 2 * pi * (k - 0.5) / #model.sprouts
		local f = { p = put(body, vec(at)), x = ORIGIN, y = body.y, z = ORIGIN }
		f.x = dir(body, v3(cos(a), 0, sin(a)))
		f.z = vector.cross(f.x, f.y)
		bones[`Sprout{k}`] = spin(f, f.x, rad(c.flutter * sin(t * 2.6 + k * 1.7)))
	end
	for k, leaf in model.mane do
		local from = bones[leaf.follows]
		local f = { p = put(from, vec(leaf.at)), x = from.x, y = from.y, z = from.z }
		-- They stand on edge as fins, and a ripple from side to side runs
		-- down them.
		if grow then
			-- Flat on the neck until the skirt has slid past.
			local at = 1 - (k - 1) / model.count.neck
			local up = maths.smooth(clamp((at - grow.ring - grow.finAfter) / grow.finOver, 0, 1))
			f = spin(f, f.x, rad(-grow.finFlat * (1 - up)))
		end
		bones[`Mane{k}`] = spin(f, f.y, rad(1.6 * c.flutter * sin(t * 3.6 - k * 0.8)))
	end

	-- Eyes, in their bulbs.
	local open = { R = c.openR, L = c.openL }
	for n, e in model.eyes do
		local f = turned(maths, head, v3(e[1], e[2], e[3]), v3(e[4], e[5], e[6]))
		bones[`Eye{n}`] = spin(spin(f, f.y, rad(c.gazeYaw)), f.x, rad(c.gazePitch))
		local o = if bite then lerp(open[n], bite.eyes, bite.hold) else open[n]
		-- Open 0.4 is the lid as drawn, 0 shut, 1 wide.
		local lid = if o < 0.4 then lerp(-46, 0, o / 0.4) else lerp(0, 14, (o - 0.4) / 0.6)
		bones[`Lid{n}`] = spin(f, f.x, rad(lid))
		bones[`Under{n}`] = f
	end

	-- Tentacles. Each one's end runs straight into the back of its mouth.
	local long = model.size.armLength * (c.armLong or 1)
	for _, side in SIDES do
		local n, s = side[1], side[2]
		local a = model.armAt
		local foot = put(body, v3(a[1] * s, a[2], a[3]))
		local h = hands[n] * (c.armLong or 1)
		local wrist = put(body, v3((a[1] + h.x) * s, a[2] + h.y, a[3] + h.z))
		local far = vector.magnitude(wrist - foot)
		if far > long * 0.95 then
			wrist = foot + (wrist - foot) * (long * 0.95 / far)
		end
		-- Reaching less far, it draws in a little, or it would bend like an
		-- elbow.
		far = vector.magnitude(wrist - foot)
		local curve = clamp(far * config.arms.slack, long * config.arms.shortest, long)
		-- The mouth looks out and ahead, and swings a little as it waves.
		local turn = c.waveAt * (if s > 0 then 1 else 0.87) + s
		local way = unit(
			dir(body, v3(s * 0.8, -0.12 + 0.35 * sin(turn - 0.9), -0.75 + 0.35 * cos(turn * 1.2)))
		)
		local flat = unit(vector.cross(way, body.y))
		way = maths.turnAbout(way, flat, rad(c[`tip{n}`]))
		local points =
			maths.bend(foot, unit(dir(body, v3(s * 0.8, 1, -0.1))), wrist, way, curve, 1, 20)
		local across = unit(vector.cross(wrist - foot, body.y))
		for i, p in points do
			local f = (i - 1) / (#points - 1)
			-- A bend that runs out along it, gone by the time it gets to the mouth.
			local r = c.armRipple * sin(pi * f) ^ 2
			points[i] = p
				+ across * (r * sin(c.waveAt * 1.6 - f * 5 + s))
				+ body.y * (r * 0.7 * sin(c.waveAt * 1.3 - f * 4.4))
		end
		maths.lay(bones, sim[`arm{n}`], maths.relax(points, 10), body.z * -s, 0)
		-- Carried by the last bone, so there is never a gap between them.
		local last = bones[`Arm{n}{model.count.arm}`]
		local z = last.y * -1
		local x = unit(vector.cross(body.y, z))
		local hand = { p = last.p, x = x, y = vector.cross(z, x), z = z }
		hand = spin(hand, hand.z, rad(-14 * s))
		bones[`Hand{n}`] = hand
		local gape = rad(max(c[`gape{n}`], 0) + (c[`throwOpen{n}`] or 0))
		bones[`Trap{n}1`] = spin(hand, hand.x, gape)
		bones[`Trap{n}2`] = spin(hand, hand.x, -gape)
	end
	return bones
end

return ShrubosaurusMotion
