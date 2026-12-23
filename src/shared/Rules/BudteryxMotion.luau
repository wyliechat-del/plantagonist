--!native
--!optimize 2
--[[
	How Budteryx (level 2) moves. Its neck, arms, legs and tongue move as the
	Seedling's do, so this is Rules/SeedlingMotion with more on top: petals
	that open from a shut bud, an inner mouth that shoots out on its own stalk,
	eyes that ride the top petal, a tail, and arms that grow in flight.

	`Motion` is Rules/SeedlingMotion (passed in, as Rules require nothing),
	`config` is Config/Budteryx and `model` is Config/BudteryxModel.
]]

local BudteryxMotion = {}

local v3 = vector.create
local sin, pi, rad = math.sin, math.pi, math.rad
local clamp, max, min = math.clamp, math.max, math.min
local UP = v3(0, 1, 0)

function BudteryxMotion.new(Motion: any, config: any, model: any): any
	local maths = Motion.maths
	local tips = {}
	for k = 1, #model.buds do
		tips[k] = maths.newSpring(config.tips.rate + 0.17 * k, 0.22)
	end
	return {
		Motion = Motion,
		config = config,
		model = model,
		body = Motion.new(model),
		tips = tips,
		tail = maths.newSpring3(1.6, 0.35),
		shards = maths.newSpring(1.9, 0.2),
		roots = maths.newSpring(1.3, 0.18),
		tailNames = maths.names("Tail", model.count.tail),
		stalkNames = maths.names("Stalk", model.count.stalk),
		headVel = maths.newSpring3(6, 1),
		-- How far the flaps are out of the way because it is bored.
		apart = 0,
		lastHead = nil,
	}
end

function BudteryxMotion.drag(sim: any, by: vector, yaw: number)
	sim.Motion.drag(sim.body, by, yaw)
	if sim.lastHead then
		sim.lastHead = sim.lastHead - by
	end
end

-- The controls for standing, walking, running, jumping and flying; the
-- arguments are SeedlingMotion.game's, and how far over the ground it is, so
-- its long legs bend on the ground instead of going into it.
function BudteryxMotion.game(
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
	local A, T = config.air, config.tail
	local move, air = smooth(state.move), smooth(state.air)
	local flying = max(smooth(state.flap), smooth(state.glide), smooth(state.dash))
	-- In the air the head reaches forward and the tail goes up behind.
	c.head = v3(c.head.x, lerp(c.head.y, A.headUp, air), lerp(c.head.z, A.headForward, air))
	c.look = v3(c.look.x, lerp(c.look.y - 6, A.headTip, air), c.look.z)
	c.pitch += A.jumpLean * air * (1 - flying)
	if over then
		c.floor = -over
	end
	c.nape = lerp(c.nape, 0.12, air)
	c.grow = lerp(1, A.wings, flying)
	c.stretch = lerp(c.stretch, A.wings, flying)
	c.tailUp = lerp(lerp(T.up, T.walkUp, move), T.airUp, air)
	c.tailCurl = lerp(lerp(T.curl, T.walkCurl, move), T.airCurl, air)
	-- The leaf wiggles: with each step as it walks.
	local w = 2 * pi * state.phase
	c.tailWag = lerp(T.wiggle, 0, max(move, air)) * sin(state.t * T.wiggleRate)
		+ T.walkWiggle * move * sin(w + 0.6)
	c.tailWave = lerp(T.wiggle, T.airWiggle, air) + T.walkWiggle * 0.5 * move
	c.tailAt = if move > 0.5 then w else state.t * T.wiggleRate * 1.7
	c.flop = 1 + move + air
	return c
end

--[[
	Bored, as in SeedlingMotion.bored (`B` is Config/Budteryx.bored), but it
	is the petal lips that open a little with each smack.
]]
function BudteryxMotion.bored(Motion: any, B: any, c: any, t: number): any
	c.jaw = B.jawShut
	c = Motion.bored(B, c, t)
	c.apart = 1
	c.lips = clamp((c.jaw - B.jawShut) / B.smackWide, 0, 1)
	return c
end

--[[
	Growing out of a Seedling, `t` seconds after the new look appears, on top
	of the controls `c`. It starts low, with short legs, arms and tail and a
	small orange collar round the inner mouth; the collar grows, closes over
	the mouth, and the eyes open. `config` is Config/Budteryx. Returns nil
	once it is over.
]]
function BudteryxMotion.grow(Motion: any, config: any, model: any, c: any, t: number): any
	local G = config.grow
	if t >= G.stop then
		return nil
	end
	local lerp, track = Motion.maths.lerp, Motion.track
	local limbs = track(t, { { G.limbsFrom, 0 }, { G.limbsUntil, 1 } })
	local long = lerp(G.limbsStart, 1, limbs)
	c.legOut = lerp(G.legsStart, 1, limbs)
	-- Short legs, so nearer the ground.
	c.at -= v3(0, (1 - c.legOut) * (config.stand + model.legAt[2]), 0)
	c.stretch *= long
	c.grow *= long
	c.tailLong = lerp(G.tailStart, 1, track(t, { { G.tailFrom, 0 }, { G.tailUntil, 1 } }))
	c.head = v3(c.head.x, c.head.y * lerp(G.neckStart, 1, limbs), c.head.z)
	c.petalLong = lerp(G.petalStart, 1, track(t, { { G.petalsFrom, 0 }, { G.petalsUntil, 1 } }))
	c.bloom = track(t, { { G.closeFrom, 1 }, { G.closeUntil, 0 } })
	-- The mouth gapes as the petals grow, and shuts before they close.
	c.gape = track(t, { { 0, 8 }, { G.petalsUntil * 0.6, G.gape }, { G.closeFrom + 0.1, 4 } })
	-- The eyes open last: wide, then the usual glare.
	local lids = track(t, { { G.eyesFrom, 0 }, { G.eyesFrom + 0.2, 1 }, { G.stop, 0.45 } })
	c.openR, c.openL = lids, lids
	c.tremble = track(t, { { 0, 0.6 }, { G.closeUntil, 0 } })
	return c
end

--[[
	A bite, `t` seconds in, as in SeedlingMotion.bite: `target` is where the
	mouth goes. Part of the way is the neck, the rest the mouth's own stalk.
]]
function BudteryxMotion.bite(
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
	local from = soil + v3(0, B.fromHeight, 0)
	local way = bite.at - from
	local far = max(vector.magnitude(way), 0.01)
	local stalk = clamp(far * B.stalkShare, B.stalkLeast, B.stalkMost)
	stalk = max(min(stalk, far - B.neckLeast), B.stalkLeast)
	bite.mouth = bite.at
	bite.at -= way / far * stalk
	bite.stalk = Motion.track(t, {
		{ B.stalkFrom, 0 },
		{ B.out, 1 },
		{ B.shut + B.grip, 1 },
		{ B.stalkIn, 0 },
	})
	bite.flower = {}
	for k = 1, 8 do
		local late = (k - 1) * B.petalLate
		bite.flower[k] = Motion.track(t, {
			{ late, 0 },
			{ B.open + late, 1.06 },
			{ B.shut, 1 },
			{ B.shut + B.grip + 0.08 + late, 0.96 },
			{ B.back - 0.02 + late, 0 },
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
function BudteryxMotion.step(
	sim: any,
	c: any,
	dt: number,
	draw: boolean,
	bite: any
): ({ [string]: any }?, { [string]: boolean }?)
	local Motion, config, model = sim.Motion, sim.config, sim.model
	local maths = Motion.maths
	local lerp, child, facing = maths.lerp, maths.child, maths.facing
	local dir, put, spin, unit = maths.dir, maths.put, maths.spin, maths.unit
	local ORIGIN = v3(0, 0, 0)

	-- The Seedling's own parts. Its jaw stays shut: here that is the inner
	-- mouth's, below.
	local calm = c.gape or 4 + (c.lips or 0) * config.bored.jawWide
	local jaw = if bite then lerp(calm, bite.jaw, bite.hold) else calm
	c = table.clone(c)
	c.jaw = 0
	if bite then
		-- The body leans into it.
		c.pitch -= config.bite.lunge * bite.reach
		bite = table.clone(bite)
		bite.jaw = 0
	end
	local bones = Motion.step(sim.body, c, dt, true, bite)
	local body, head = bones.Pot, bones.Head
	local t = sim.body.t
	local vel = if sim.lastHead then (head.p - sim.lastHead) / dt else ORIGIN
	sim.lastHead = head.p
	-- A bite moves the head faster than the tips should be thrown.
	if vector.magnitude(vel) > 12 then
		vel = unit(vel) * 12
	end
	local throw = maths.chase3(sim.headVel, vel, dt)

	-- Loose parts, thrown about by the head and the body.
	local P = config.tips
	local flops = {}
	for k, spring in sim.tips do
		local loose = P.flop * c.flop * sin(t * (2.3 + 0.31 * k) + k * 2.1)
		local thrown = (throw.y * (if k == 1 then -1 else 1) + throw.z * 0.4) * P.throw * 0.5
		flops[k] = maths.chase(spring, clamp(loose + thrown, -P.most, P.most), dt)
	end
	local rise = sim.body.bodyVel.v.y * 0.05
	local shard =
		maths.chase(sim.shards, clamp(c.roll * 0.6 + rise, -1.6, 1.6) * config.swing.shards, dt)
	local root =
		maths.chase(sim.roots, clamp(c.roll * 0.25 - rise, -1.4, 1.4) * config.swing.roots, dt)
	local tail = maths.chase3(sim.tail, v3(c.tailUp, c.tailCurl, c.tailWag), dt)
	local more = dt / config.flaps.seconds
	sim.apart += clamp((c.apart or 0) - sim.apart, -more, more)
	if not draw then
		return nil, nil
	end

	local function hung(name: string, pitch: number, roll: number)
		local r = model.rest[name]
		bones[name] = child(body, v3(r[1], r[2], r[3]), facing(ORIGIN, 0, pitch, roll))
	end
	-- The shards only swing outwards, off the body.
	hung("ShardFront", -(math.abs(shard) * 0.7 + 1.5), shard * 0.3)
	hung("ShardBack", math.abs(shard) * 0.7 + 1.5, shard * 0.3)
	hung("Roots", c.pitch * -0.5 + root * 0.5, root)

	-- Arms: edges either side of the middle, further out as they grow.
	for _, n in { "R", "L" } do
		for i, width in model.leafWidth do
			local name = `Leaf{n}{i}`
			local f = bones[name]
			local w = width * c.grow
			bones[name] = nil
			bones[`{name}_1`] = child(f, v3(-w, 0, model.size.leafFold * w))
			bones[`{name}_2`] = f
			bones[`{name}_3`] = child(f, v3(w, 0, model.size.leafFold * w))
		end
	end

	-- Petals: from the bud to the flower, the tips flopping.
	local wide = 0
	local lips, size = c.lips or 0, c.petalLong or 1
	for k, petal in model.buds do
		local open = c.bloom or 0
		if bite then
			open = max(open, bite.flower[k])
		end
		wide = max(wide, open)
		-- A little life in the shut bud: it breathes.
		open += 0.012 * (1 - min(open, 1)) * (1 + sin(t * 2.1 + k))
		local bud = open
		for _, b in petal do
			local a, z = b.shut, b.open
			-- Only the lips part when it smacks them.
			open = bud + lips * config.bored.lips[b.row] * (1 - min(bud, 1))
			local p = v3(lerp(a[1], z[1], open), lerp(a[2], z[2], open), lerp(a[3], z[3], open))
			local r = v3(lerp(a[4], z[4], open), lerp(a[5], z[5], open), lerp(a[6], z[6], open))
			local f = turned(maths, bones[b.parent], p * size, r)
			if b.middle and b.row >= 4 then
				local much = flops[k] * (if b.row == 4 then 0.45 else 1)
				f = spin(f, f.x, rad(much))
				f = spin(f, f.z, rad(much * 0.5))
			end
			bones[b.name] = f
		end
	end

	-- Eyes, riding the top petal. They shut as it opens.
	local shutting = clamp(wide / config.eyesUntil, 0, 1)
	for n, e in model.eyes do
		local q = e.place
		local f = turned(maths, bones[e.follows], v3(q[1], q[2], q[3]), v3(q[4], q[5], q[6]))
		bones[`Eye{n}`] = spin(spin(f, f.y, rad(c.gazeYaw * 0.6)), f.x, rad(c.gazePitch * 0.5))
		local o = (if n == "R" then c.openR else c.openL) * (1 - shutting)
		-- Open 0.4 is the lid as drawn, 0 shut, 1 wide.
		local lid = if o < 0.4 then lerp(-46, 0, o / 0.4) else lerp(0, 14, (o - 0.4) / 0.6)
		bones[`Lid{n}`] = spin(f, f.x, rad(lid))
		bones[`Under{n}`] = f
	end

	-- The flaps behind the lips, hinged at the petals.
	local apart = clamp(max(wide / config.flaps.openBy, sim.apart), 0, 1)
	for name, way in { FlapTop = -1, FlapLow = 1 } do
		local r, h = model.rest[name], model.rest.Head
		local from = v3(r[1] - h[1], r[2] - h[2], r[3] - h[3])
		local swing = facing(ORIGIN, 0, way * apart * config.flaps.swing, 0)
		bones[name] = child(head, from, swing)
	end

	-- The inner mouth, on its stalk.
	local out = if bite then bite.stalk else 0
	-- Bored, it sits further forward, over the backs of the eyes.
	local B = config.bored
	local home = put(head, v3(0, 0.05 + B.mouthUp * sim.apart, 0.12 - B.mouthOut * sim.apart))
	local mouthAt = if bite then home + (bite.mouth - home) * out else home
	local tip = facing(ORIGIN, 0, jaw * 0.42, 0)
	local mouth = child({ p = mouthAt, x = head.x, y = head.y, z = head.z }, ORIGIN, tip)
	bones.Mouth = mouth
	local h = model.jawHinge
	local lower = child(mouth, v3(h[1], h[2], h[3]), facing(ORIGIN, 0, -jaw, 0))
	bones.Jaw = lower
	local base = put(head, v3(0, 0.02, 0.42))
	local neckIn = put(mouth, v3(0, -0.02, 0.05))
	local far = vector.magnitude(neckIn - base)
	-- It sags a little, and whips as it goes.
	local straight = unit(neckIn - base)
	local points = maths.bend(
		base,
		unit(straight - head.z * 0.6),
		neckIn,
		unit(straight - mouth.z * 0.35),
		far * 1.03 + 0.02,
		1,
		16
	)
	for i, p in points do
		local f = (i - 1) / (#points - 1)
		points[i] = p
			- UP * (0.10 * min(far, 3) * sin(pi * f))
			+ head.x * (0.05 * min(far, 3) * sin(2 * pi * f) * sin(t * 21))
	end
	maths.lay(bones, sim.stalkNames, maths.relax(points, 6), head.x, 0)
	local at = model.tongueAt
	local tongue = {}
	local q = v3(at[1], at[2], at[3])
	local open = clamp(jaw / 50, 0, 1)
	for i = 0, 10 do
		local f = i / 10
		tongue[i + 1] = put(lower, q - v3(h[1], h[2], h[3]))
		local a = rad(2 + 20 * open - 42 * f * open + open * 10 * sin(t * 24 - f * 5))
		q += v3(0, sin(a), -math.cos(a)) * (model.size.tongueLength / 10 * lerp(0.86, 1, open))
	end
	maths.lay(bones, sim.body.tongue, tongue, mouth.x, 0)

	-- Tail: back from the body, turning up, with a wave running to the leaf.
	local steps = 16
	local p = put(body, v3(model.tailAt[1], model.tailAt[2], model.tailAt[3]))
	-- It points where it should whichever way the body leans.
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
		p += dir(level, v3(math.cos(e) * sin(a), sin(e), math.cos(e) * math.cos(a))) * (model.size.tailLength * (c.tailLong or 1) / steps)
		line[i + 1] = p
	end
	local twist = rad(c.tailWave * 0.9 * sin(c.tailAt - 2.2))
	maths.lay(bones, sim.tailNames, maths.relax(line, 2), dir(level, v3(1, 0, 0)), twist)

	return bones,
		{
			Eyes = wide < config.eyesUntil,
			Lids = wide < config.eyesUntil,
			Mouth = wide > config.mouthFrom or sim.apart > 0,
			Flaps = apart < 1,
		}
end

return BudteryxMotion
