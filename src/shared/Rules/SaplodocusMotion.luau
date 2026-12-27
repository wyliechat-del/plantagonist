--!native
--!optimize 2
--[[
	How Saplodocus (level 3) moves. Its neck and legs move as the Seedling's
	do, so this is Rules/SeedlingMotion with more on top: a bird's walk,
	petals that are its mouth, vine arms with fly traps that take turns to
	open, big chest leaves that flap, a long tail and a yawn.

	`Motion` is Rules/SeedlingMotion (passed in, as Rules require nothing),
	`config` is Config/Saplodocus and `model` is Config/SaplodocusModel.
]]

local SaplodocusMotion = {}

local v3 = vector.create
local sin, cos, pi, rad = math.sin, math.cos, math.pi, math.rad
local clamp, max, min = math.clamp, math.max, math.min
local ORIGIN = v3(0, 0, 0)
local SIDES = { { "R", 1 }, { "L", -1 } } :: { { any } }

function SaplodocusMotion.new(Motion: any, config: any, model: any): any
	local maths = Motion.maths
	local tips, chest = {}, {}
	for k = 1, #model.buds do
		tips[k] = maths.newSpring(config.tips.rate + 0.17 * k, 0.24)
	end
	for k in model.chest do
		-- No two flop at quite the same speed.
		chest[k] = {
			spring = maths.newSpring(config.chest.rate + 0.13 * ((k * 2) % 5), config.chest.calm),
			names = maths.names(`Chest{k}_`, model.count.chest),
		}
	end
	local body = Motion.new(model)
	-- A bird's head bobs faster than the Seedling's floats.
	body.neckTop = maths.newSpring3(config.neck.rate, config.neck.calm)
	return {
		Motion = Motion,
		config = config,
		model = model,
		body = body,
		tips = tips,
		chest = chest,
		tail = maths.newSpring3(config.tail.rate, config.tail.calm),
		handR = maths.newSpring3(config.arms.rate, config.arms.calm),
		handL = maths.newSpring3(config.arms.rate * 0.93, config.arms.calm),
		tailNames = maths.names("Tail", model.count.tail),
		armR = maths.names("ArmR", model.count.arm),
		armL = maths.names("ArmL", model.count.arm),
		headVel = maths.newSpring3(6, 1),
		-- Which hand is open: 0 the right one, 1 the left.
		turn = 0,
		lastHead = nil,
	}
end

function SaplodocusMotion.drag(sim: any, by: vector, yaw: number)
	sim.Motion.drag(sim.body, by, yaw)
	if sim.lastHead then
		sim.lastHead = sim.lastHead - by
	end
end

-- A bird's head at `f` (0 to 1) of a bob: 1 is furthest forward, -1 back. It
-- shoots forward for the first `quick` of it, then the body catches up.
function SaplodocusMotion.bob(f: number, quick: number): number
	if f < quick then
		local g = f / quick
		return -1 + 2 * g * g * (3 - 2 * g)
	end
	return 1 - 2 * (f - quick) / (1 - quick)
end

-- How far open each hand is (0 to 1) as the turn passes from the right (0)
-- to the left (1): one is always shut before the other opens.
function SaplodocusMotion.hands(turn: number): (number, number)
	return clamp(1 - 2 * turn, 0, 1), clamp(2 * turn - 1, 0, 1)
end

-- The controls for standing, walking, running, jumping and flying; the
-- arguments are SeedlingMotion.game's, and how far over the ground it is.
function SaplodocusMotion.game(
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
	local was = state.phase
	local c = Motion.game(config, state, dt, speed, ahead, inAir, rise, height)
	local G, N, T, A = config.bird, config.neck, config.tail, config.arms
	local move, run, air = smooth(state.move), smooth(state.run), smooth(state.air)
	local flapping, glide = smooth(state.flap), smooth(state.glide)
	local flying = max(flapping, glide, smooth(state.dash))
	local w = 2 * pi * state.phase
	-- One bob for each two footsteps, up to so many a second.
	local stepped = math.abs((state.phase - was + 0.5) % 1 - 0.5)
	state.bobAt = ((state.bobAt or 0) + min(stepped, G.mostBobs * dt)) % 1
	local bob = SaplodocusMotion.bob(state.bobAt, G.quick) * move

	-- Neck forward and back, tail up and down, against each other.
	c.head = v3(
		c.head.x,
		lerp(lerp(N.up, N.walkUp, move), N.airUp, air) - G.dip * bob,
		lerp(lerp(N.ahead, N.walkAhead, move), N.airAhead, air) - lerp(G.neck, G.runNeck, run) * bob
	)
	-- The head stays level and looks where it goes.
	c.look =
		v3(c.look.x * lerp(1, 0.3, move), lerp(N.tip, N.airTip, air), c.look.z * lerp(1, 0.4, move))
	c.nape = lerp(0.2, 0.05, air)
	c.pitch = c.pitch * lerp(1, G.lean, move) - G.rock * bob
	c.tailUp = lerp(lerp(T.up, T.walkUp, move), T.airUp, air) + G.tail * bob
	c.tailCurl = lerp(lerp(T.curl, T.walkCurl, move), T.airCurl, air) + G.tail * 0.8 * bob
	c.tailWag = lerp(T.wiggle, 0, max(move, air)) * sin(state.t * T.wiggleRate)
		+ T.walkWiggle * move * sin(w + 0.6)
	c.tailWave = lerp(T.wiggle, T.airWiggle, air)
	c.tailAt = if move > 0.5 then w else state.t * T.wiggleRate * 1.7

	-- Legs bend forwards, in one curve.
	c.bow = G.bow
	c.bowAhead = lerp(G.bend * 0.45, G.bend, max(move, state.dash))
	c.footR = v3(c.footR.x * G.apart, c.footR.y, c.footR.z)
	c.footL = v3(c.footL.x * G.apart, c.footL.y, c.footL.z)
	if over then
		c.floor = -over
	end

	-- Arms: each goes forward with the other side's leg.
	for _, side in SIDES do
		local n, s = side[1], side[2]
		local still, up = A.still, A.air
		local at =
			v3(lerp(still[1], up[1], air), lerp(still[2], up[2], air), lerp(still[3], up[3], air))
		at += v3(0, 0.35 * sin(w * 2 + s), sin(w) * s) * (A.swing * move)
		at += v3(0, A.beat * sin(state.beatAt) * flapping, 0)
		at += v3(
			A.sway * sin(state.t * 1.7 + s),
			A.sway * sin(state.t * 2.3 + s * 2),
			A.sway * sin(state.t * 1.3 - s)
		)
		c[`arm{n}`] = at
	end
	-- The hands swap with each step, or now and then.
	local left = if move > 0.5 then state.phase >= 0.5 else (state.t / config.hands.every) % 2 >= 1
	c.hand = if inAir then 0.5 elseif left then 1 else 0
	c.wings = air

	-- Chest leaves: with each step, with each beat, and up in a jump.
	local C = config.chest
	c.chest = C.breathe * (1 - move)
	c.chestAt = state.t * 1.9
	c.chestFlap = C.walk * move * (1 - air)
	c.chestFlapAt = 2 * w
	c.chestBeat = C.fly * flying
	c.chestBeatAt = state.beatAt
	c.chestLift = C.lift * air * (1 - flying) + C.fly * 1.1 * flying
	c.flop = 1 + move + air
	return c
end

--[[
	Bored: `t` seconds into tapping a foot and having a big yawn, on top of
	the standing controls `c`. `B` is Config/Saplodocus.bored.
]]
function SaplodocusMotion.bored(Motion: any, B: any, c: any, t: number): any
	local lerp, track = Motion.maths.lerp, Motion.track
	c = Motion.bored(B, c, t)
	local yawn = track(t, {
		{ B.yawnFrom, 0 },
		{ B.yawnFrom + 0.45, 0.22 },
		{ B.yawnWide, 1 },
		{ B.yawnHold, 0.94 },
		{ B.yawnShut, 0 },
	})
	-- The breath in, before and as it opens.
	local breath = track(t, {
		{ B.yawnFrom - 0.25, 0 },
		{ B.yawnWide - 0.1, 1 },
		{ B.yawnHold, 1 },
		{ B.yawnShut + 0.1, -0.16 },
		{ B.yawnShut + 0.5, 0 },
	})
	c.yawn = yawn
	c.head += v3(0, B.up * breath, B.back * breath)
	c.look += v3(0, B.tip * breath, 0)
	c.pitch += 5 * breath
	c.tremble = 0.28
		* track(t, {
			{ B.yawnWide - 0.3, 0 },
			{ B.yawnWide, 1 },
			{ B.yawnHold - 0.1, 0.8 },
			{ B.yawnHold + 0.1, 0 },
		})
	-- Squeezed shut, then a sleepy blink.
	local lids = track(t, {
		{ B.yawnFrom, 1 },
		{ B.yawnFrom + 0.4, 0 },
		{ B.yawnShut + 0.05, 0 },
		{ B.yawnShut + 0.35, 1 },
	})
	c.openR *= lids
	c.openL *= lids
	c.armsUp = max(breath, 0)
	c.tailUp += 16 * breath
	c.chestLift += 26 * max(breath, 0)
	c.roll = lerp(c.roll, 0, max(breath, 0))
	return c
end

--[[
	Growing out of a Budteryx, `t` seconds after the new look appears, on top
	of the controls `c`. It starts low, with short legs, arms, neck and tail;
	they grow, the flower bursts open and snaps shut, and the eyes open.
	`config` is Config/Saplodocus. Returns nil once it is over.
]]
function SaplodocusMotion.grow(Motion: any, config: any, model: any, c: any, t: number): any
	local G = config.grow
	if t >= G.stop then
		return nil
	end
	local lerp, track = Motion.maths.lerp, Motion.track
	local limbs = track(t, { { G.limbsFrom, 0 }, { G.limbsUntil, 1 } })
	c.legOut = lerp(G.legsStart, 1, limbs)
	-- Short legs, so nearer the ground.
	c.at -= v3(0, (1 - c.legOut) * (config.stand + model.legAt[2]), 0)
	c.armLong = lerp(G.armsStart, 1, limbs)
	c.tailLong = lerp(G.tailStart, 1, track(t, { { G.tailFrom, 0 }, { G.tailUntil, 1 } }))
	c.head = v3(c.head.x, c.head.y * lerp(G.neckStart, 1, limbs), c.head.z)
	c.bloom = track(t, {
		{ G.bloomFrom, 0 },
		{ G.bloomWide, 1 },
		{ G.bloomUntil, 1 },
		{ G.bloomShut, 0 },
	})
	c.hand = 0.5
	local lids = track(t, { { G.eyesFrom, 0 }, { G.eyesFrom + 0.2, 1 }, { G.stop, 0.45 } })
	c.openR, c.openL = lids, lids
	c.tremble = track(t, { { 0, 0.6 }, { G.bloomShut, 0 } })
	return c
end

--[[
	Growing up into a Shrubosaurus: `t` seconds in, on top of the controls
	`c`, until the new look takes over at `stop`. Its flower ends up facing
	the sky and starting to open, which is where ShrubosaurusMotion.grow
	picks it up. `L` is Config/Saplodocus.leave.
]]
function SaplodocusMotion.leave(Motion: any, L: any, c: any, t: number, stop: number): any
	local lerp, track = Motion.maths.lerp, Motion.track
	local up = track(t, { { L.upFrom, 0 }, { L.upUntil, 1 } })
	c.look = v3(c.look.x * (1 - up), lerp(c.look.y, L.tip, up), c.look.z * (1 - up))
	c.head = v3(c.head.x * (1 - up), lerp(c.head.y, L.headUp, up), lerp(c.head.z, 0, up))
	c.tailLong = lerp(1, L.tailLeft, track(t, { { L.tailFrom, 0 }, { stop, 1 } }))
	c.bloom = L.open * track(t, { { L.openFrom, 0 }, { stop, 1 } })
	local lids = track(t, { { L.eyesFrom, 1 }, { L.eyesFrom + 0.25, 0 } })
	c.openR *= lids
	c.openL *= lids
	c.hand = 0.5
	c.tremble = L.tremble * t / stop
	return c
end

--[[
	A bite, `t` seconds in, as in SeedlingMotion.bite. Its petals are the
	mouth: they are open as the neck shoots out and snap shut on the target.
]]
function SaplodocusMotion.bite(
	Motion: any,
	B: any,
	soil: vector,
	target: vector,
	radius: number,
	t: number
): any
	local bite = Motion.bite(B, soil, target, radius, t)
	if bite == nil then
		return nil
	end
	bite.jaw = 0
	bite.petals = 0
	bite.flower = {}
	for k = 1, 5 do
		local late = (k - 1) * B.petalLate
		bite.flower[k] = Motion.track(t, {
			{ late, 0 },
			{ B.open + late, 1.05 },
			{ B.shutFrom, 1 },
			{ B.shut, 0 },
			{ B.shut + B.grip, 0 },
			{ B.shut + B.grip + 0.09, B.chew },
			{ B.shut + B.grip + 0.18, 0 },
			{ B.shut + B.grip + 0.27, B.chew * 0.7 },
			{ B.shut + B.grip + 0.36, 0 },
		})
	end
	return bite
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
	Moves everything on by `dt`. Returns the bones ({ name: Frame }) and which
	meshes show ({ name: boolean }), or nil if `draw` is false.
]]
function SaplodocusMotion.step(
	sim: any,
	c: any,
	dt: number,
	draw: boolean,
	bite: any
): ({ [string]: any }?, { [string]: boolean }?)
	local Motion, config, model = sim.Motion, sim.config, sim.model
	local maths = Motion.maths
	local lerp, facing = maths.lerp, maths.facing
	local dir, put, spin, unit = maths.dir, maths.put, maths.spin, maths.unit

	c = table.clone(c)
	c.jaw = 0
	local armsUp = c.armsUp or 0
	c.stretch = 1
	if bite then
		-- The body leans into it.
		c.pitch -= config.bite.lunge * bite.reach
	end
	local bones = Motion.step(sim.body, c, dt, true, bite)
	-- It has no jaw: its petals are the mouth.
	bones.Jaw = nil
	local body, head = bones.Pot, bones.Head
	local t = sim.body.t
	local vel = if sim.lastHead then (head.p - sim.lastHead) / dt else ORIGIN
	sim.lastHead = head.p
	if vector.magnitude(vel) > 12 then
		vel = unit(vel) * 12
	end
	local throw = maths.chase3(sim.headVel, vel, dt)

	-- Loose parts.
	local P, A, C = config.tips, config.arms, config.chest
	local flops = {}
	for k, spring in sim.tips do
		local loose = P.flop * c.flop * sin(t * (2.3 + 0.31 * k) + k * 2.1)
		local thrown = (throw.y * (if k == 1 then -1 else 1) + throw.z * 0.4) * P.throw * 0.5
		flops[k] = maths.chase(spring, clamp(loose + thrown, -P.most, P.most), dt)
	end
	local tail = maths.chase3(sim.tail, v3(c.tailUp, c.tailCurl, c.tailWag), dt)
	local hands = {}
	for _, side in SIDES do
		local n = side[1]
		local up = A.stretch
		local to = c[`arm{n}`]
		to += (v3(up[1], up[2], up[3]) - to) * armsUp
		hands[n] = maths.chase3(sim[`hand{n}`], to, dt)
	end
	if c.throwR then
		-- A throw (Rules/SlashLook.throw).
		hands.R += c.throwR
	end
	if c.throwL then
		hands.L += c.throwL
	end
	local more = dt / config.hands.swap
	sim.turn += clamp(c.hand - sim.turn, -more, more)
	local lifts = {}
	for k, leaf in sim.chest do
		local late = k * 1.3
		local to = c.chestLift
			+ c.chest * sin(c.chestAt + late)
			+ c.chestFlap * (1 + sin(c.chestFlapAt + late * 0.5))
			+ c.chestBeat * sin(c.chestBeatAt - late * 0.25)
		local now = maths.chase(leaf.spring, to, dt)
		-- They slap against the body and bounce off it.
		if now < C.least then
			leaf.spring.x = C.least
			leaf.spring.v = math.abs(leaf.spring.v) * 0.35
		elseif now > C.most then
			leaf.spring.x = C.most
			leaf.spring.v = min(leaf.spring.v, 0)
		end
		lifts[k] = leaf.spring.x
	end
	if not draw then
		return nil, nil
	end

	-- Petals: shut, open and yawning, the tips flopping.
	local wide, yawn = 0, c.yawn or 0
	for k, petal in model.buds do
		local open = if bite then bite.flower[k] else (c.bloom or 0)
		wide = max(wide, open)
		-- A little life in the shut bud: it breathes.
		open += 0.012 * (1 - min(open, 1)) * (1 + sin(t * 2.1 + k))
		for _, b in petal do
			local a, z, y = b.shut, b.open, b.yawn
			local function at(i: number): number
				return a[i] + (z[i] - a[i]) * open + (y[i] - a[i]) * yawn
			end
			local f =
				turned(maths, bones[b.parent], v3(at(1), at(2), at(3)), v3(at(4), at(5), at(6)))
			if b.middle and b.row >= 5 then
				f = spin(f, f.x, rad(flops[k] * 0.4))
			end
			bones[b.name] = f
		end
	end

	-- Eyes, riding the top petal: sunk into it, up on top of it in a yawn.
	-- They are on top before the petal has folded back far enough for them to
	-- come through its inside.
	local raised = clamp(yawn * config.bored.eyesFirst, 0, 1)
	local clear = config.bored.eyesClear
		* maths.smooth(clamp(yawn / config.bored.eyesClearBy, 0, 1))
		* maths.smooth(
			clamp((config.bored.eyesClearUntil - yawn) / config.bored.eyesClearFade, 0, 1)
		)
	local shutting = clamp(wide / config.eyesUntil, 0, 1)
	for n, e in model.eyes do
		local a, y = e.place, e.yawn
		local function at(i: number): number
			return a[i] + (y[i] - a[i]) * raised
		end
		local f = turned(
			maths,
			bones[e.follows],
			v3(at(1), at(2), at(3) + math.sign(y[3]) * clear),
			v3(at(4), at(5), at(6))
		)
		bones[`Eye{n}`] = spin(spin(f, f.y, rad(c.gazeYaw * 0.6)), f.x, rad(c.gazePitch * 0.5))
		local o = (if n == "R" then c.openR else c.openL) * (1 - shutting)
		-- Open 0.4 is the lid as drawn, 0 shut, 1 wide.
		local lid = if o < 0.4 then lerp(-50, 0, o / 0.4) else lerp(0, 14, (o - 0.4) / 0.6)
		bones[`Lid{n}`] = spin(f, f.x, rad(lid))
		bones[`Under{n}`] = f
	end

	-- Arms: a vine from the shoulder to the hand, and the fly trap on its end.
	local wings, armLong = c.wings or 0, c.armLong or 1
	local openR, openL = SaplodocusMotion.hands(maths.smooth(sim.turn))
	for _, side in SIDES do
		local n, s = side[1], side[2]
		local a = model.armAt
		local shoulder = put(body, v3(a[1] * s, a[2], a[3]))
		local h = hands[n] * armLong
		local wrist = put(body, v3((a[1] + h.x) * s, a[2] + h.y, a[3] + h.z))
		local far = vector.magnitude(wrist - shoulder)
		-- No further than the arm is long.
		local most = model.size.armLength * 0.97 * armLong
		if far > most then
			wrist = shoulder + (wrist - shoulder) * (most / far)
		end
		local along = unit(wrist - shoulder)
		-- It leaves the body upwards, dips, and comes up to the hand, which
		-- faces ahead. As wings, arm and hand go straight out.
		local first = unit(dir(body, v3(s * 0.8, lerp(0.75, 0.3, wings), -0.1)))
		local way = unit(along * 0.7 + dir(body, v3(s * 0.12, 0.05, -0.85)) * (1 - wings))
		local points = maths.bend(
			shoulder,
			first,
			wrist,
			unit(along + way + body.y * lerp(0.7, 0.1, wings)),
			model.size.armLength * armLong,
			1,
			14
		)
		for i, p in points do
			local f = (i - 1) / (#points - 1)
			points[i] = p + body.z * (0.05 * sin(pi * f) * sin(t * 2.6 - f * 4 + s))
		end
		maths.lay(bones, sim[`arm{n}`], maths.relax(points, 2), body.z * -s, 0)
		local z = way * -1
		local x = unit(vector.cross(body.y, z))
		local hand = { p = wrist + way * 0.04, x = x, y = vector.cross(z, x), z = z }
		hand = spin(hand, hand.z, rad(-14 * s * (1 - wings)))
		bones[`Hand{n}`] = hand
		local H = config.hands
		local gape =
			rad(lerp(H.shut, H.open, if n == "R" then openR else openL) + (c[`throwOpen{n}`] or 0))
		bones[`Trap{n}1`] = spin(hand, hand.x, gape)
		bones[`Trap{n}2`] = spin(hand, hand.x, -gape)
	end

	-- Chest leaves: out from the chest, then hanging down.
	for k, leaf in model.chest do
		local lift = lifts[k]
		local a = rad(leaf.turn)
		local out = dir(body, v3(sin(a), 0, -cos(a)))
		local across = dir(body, v3(cos(a), 0, sin(a)))
		local p = put(body, v3(leaf.at[1], leaf.at[2], leaf.at[3]))
		local line = { p }
		for i = 1, 10 do
			local f = i / 10
			-- The tip follows late, so it bends as it flaps.
			local down = lerp(C.root, C.hang, maths.smooth(min(f * 2.2, 1)))
			local e = rad(min(down + lift * (0.45 + 0.55 * min(f * 2, 1)), 78) + 16 * f * f)
			p += (out * cos(e) + body.y * sin(e)) * (leaf.long / 10)
			line[i + 1] = p
		end
		maths.lay(bones, sim.chest[k].names, line, across, 0)
	end

	-- Tail: back from the body, turning up, with a wave running to the leaf.
	local steps = 18
	local long = model.size.tailLength * (c.tailLong or 1)
	local p = put(body, v3(model.tailAt[1], model.tailAt[2], model.tailAt[3]))
	local level = facing(ORIGIN, c.yaw, c.pitch * 0.3, c.roll * 0.5)
	local line = { p }
	for i = 1, steps do
		local f = i / steps
		local e = rad(
			tail.x
				+ tail.y * (1.9 * f * f - 0.35 * f)
				+ c.tailWave * 0.35 * f * sin(c.tailAt * 2 - f * 3)
		)
		local a = rad(tail.z * f + c.tailWave * f * f * sin(c.tailAt - f * 2.6))
		p += dir(level, v3(cos(e) * sin(a), sin(e), cos(e) * cos(a))) * (long / steps)
		line[i + 1] = p
	end
	maths.lay(bones, sim.tailNames, maths.relax(line, 2), dir(level, v3(1, 0, 0)), 0)

	local gone = wide >= config.eyesUntil
	local mouth = max(wide, yawn) > config.teethFrom
	return bones, { Eyes = not gone, Lids = not gone, Teeth = mouth, Plug = not mouth }
end

return SaplodocusMotion
