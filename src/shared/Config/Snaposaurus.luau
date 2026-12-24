--[[
	The Snaposaurus Rex (level 6) in the game (build 36): its imported model
	and how it moves. The motion is Rules/SnaposaurusMotion; bone places are in
	Config/SnaposaurusModel.

	Distances are in the model's own units, times in seconds, angles in
	degrees. Places are { to the right, up, back }, so ahead is less than 0.
	Settings that Config/Seedling has too are explained there.
]]

local Snaposaurus = {}

-- Imported from models/plants/Snaposaurus.glb into ServerStorage under this
-- name. Without it, level 6 keeps the placeholder look.
Snaposaurus.model = "Snaposaurus"
Snaposaurus.bonePrefix = "Bone"
-- The tail's tip, the highest bone in the middle.
Snaposaurus.topBone = "Spine1"
Snaposaurus.unskinned = table.freeze({})
Snaposaurus.levels = table.freeze({ 6 })
Snaposaurus.wakeOnly = table.freeze({})
Snaposaurus.lineEnding = "Line"

Snaposaurus.anchors = table.freeze({
	PlantHead = table.freeze({ bone = "Head", size = 1.9 }),
	PlantPot = table.freeze({ bone = "Pot", size = 1.8 }),
	PlantChest = table.freeze({ bone = "Chest", size = 1 }),
})
Snaposaurus.points = table.freeze({
	Head = table.freeze({ anchor = "PlantHead", at = { 0, 1.2, -0.8 } }),
	Jaw = table.freeze({ anchor = "PlantHead", at = { 0, -0.7, -2.2 } }),
	Back = table.freeze({ anchor = "PlantPot", at = { 0, 1.2, 0.5 } }),
	Tail = table.freeze({ anchor = "PlantPot", at = { 0, 3.3, 3.2 } }),
	Hands = table.freeze({ anchor = "PlantChest", at = { 1.9, -0.8, 0 } }),
	Feet = table.freeze({ anchor = "PlantPot", at = { 0, -6.2, 0 } }),
})
-- The burning heart in its ribs lights them. `range` is in studs.
Snaposaurus.lights = table.freeze({
	Heart = table.freeze({
		anchor = "PlantChest",
		at = { 0, -0.97, 0.65 },
		colour = { 255, 138, 32 },
		brightness = 2,
		range = 10,
	}),
})
Snaposaurus.footSearch = 1
Snaposaurus.footRate = 18
Snaposaurus.terrainLift = 0.25

-- Level 6 is character scale 2.6, so this makes it 1.1 times as long as the
-- Bushiraptor, nose to tail (Wylie), at 32 studs.
Snaposaurus.studsPerUnit = 0.68

-- What Rules/SeedlingMotion.game needs. It has its own body height.
Snaposaurus.stand = 0
Snaposaurus.gait = table.freeze({
	still = 0.5,
	-- Levels 4 to 6 all move at 12 studs a second, which is 6.8 here. Long,
	-- slow strides (Wylie), about 0.7 a second.
	walkSpeed = 7,
	runSpeed = 13,
	walkReach = 2.4,
	runReach = 2.7,
	runPlanted = 0.45,
	maxSteps = 1.6,
	startSeconds = 0.5,
	airSeconds = 0.25,
	landSeconds = 0.25,
	flapRate = 7,
	airGap = 0.5,
	drag = 0.3,
	dragMax = 6,
})

Snaposaurus.flight = table.freeze({
	beats = 1.1,
	beat = 0,
	wingStretch = 0,
	beatBob = 0.45,
	glideSink = 4.7,
	glideAfter = 0.12,
	easeSeconds = 0.5,
	trailBack = 0,
	trailHeight = 0,
	trailRate = 4,
	runHeight = 7,
	runEase = 0.3,
	runSteps = 1.3,
	flapLean = 0,
	glideLean = 0,
	runLean = 0,
	leaveWithin = 1,
	longest = 25,
	-- The body tips up as it flaps, and down as it glides.
	flapPitch = 7,
	glidePitch = -5,
	-- How far up each part of the body points in the air: its share from the
	-- tail's tip to the head, and degrees. It levels out from its slump.
	level = table.freeze({
		table.freeze({ 0, 4 }),
		table.freeze({ 0.3, -4 }),
		table.freeze({ 0.62, -6 }),
		table.freeze({ 0.8, 4 }),
		table.freeze({ 1, -8 }),
	}),
	headTip = 8,
})

-- Two long legs that bend backwards like a bird's (Wylie), slow and heavy.
Snaposaurus.legs = table.freeze({
	-- Walking: how far ahead of the hips the middle of a step is, and how
	-- far out from the standing feet.
	ahead = -0.25,
	walkIn = 0.3,
	-- The share of each stride a foot is on the ground in a walk.
	planted = 0.62,
	lift = 0.9,
	runLift = 1.2,
	-- The hips sink as the weight comes onto each foot, and rock over it.
	crouch = 0.22,
	sink = 0.17,
	runSink = 0.24,
	shift = 0.22,
	rock = 5,
	twist = 4,
	-- In a jump the feet hang and in a flight they trail behind: from the
	-- hips, then the turns of the foot and the toes.
	hang = table.freeze({ 1.3, -5.6, 1.1 }),
	hangTurns = table.freeze({ 40, -24 }),
	trail = table.freeze({ 1.25, -2.9, 6.0 }),
	trailTurns = table.freeze({ 148, -158 }),
	trailWave = 0.2,
	-- Where the foot of the leg meets the foot, over the ground.
	ankle = 0.26,
	-- The share of the leg either side of its joint that bends with it.
	soft = 0.16,
})

--[[
	The body. Walking, the head swings from side to side, scanning the ground,
	and the tail wags the other way to make up for it (Wylie).
]]
Snaposaurus.body = table.freeze({
	-- How far the neck and the tail turn, and how late the tail's tip is.
	scan = 27,
	wag = 24,
	tailLate = 0.9,
	-- The head turns this much further than the neck, and leans into it.
	headScan = 13,
	headLean = 7,
	-- Standing, it still sways, and the chest lifts with each breath.
	stillScan = 7,
	stillWag = 7,
	stillRate = 0.17,
	breath = 1.3,
	breathRate = 0.3,
	-- The heavy head dips a little after each footstep.
	nod = 2.2,
	tailBounce = 2.5,
	-- In the air the tail waves up and down.
	airTail = 6,
	airRate = 0.7,
	-- How far a turn leaves the tail behind.
	drag = 0.5,
	dragMost = 20,
	rate = 1.1,
	calm = 0.45,
	jaw = 0,
	walkJaw = 3,
	airJaw = 10,
})

-- The petals. In a flight they stretch out to the sides as wings (Wylie).
Snaposaurus.petals = table.freeze({
	breathe = 1.6,
	walk = 4.5,
	run = 7,
	most = 14,
	lag = 0.035,
	rate = 2.0,
	calm = 0.32,
	-- As wings: the way the first and the last on each side point, how much
	-- longer they get, and their slope.
	wingWay = table.freeze({ 62, 146 }),
	wingLong = table.freeze({ 2, 1.4 }),
	wingBack = 12,
	-- The front one grows this much over the last.
	wingHigh = 0.7,
	wingSlope = table.freeze({
		table.freeze({ 0, 34 }),
		table.freeze({ 0.3, 20 }),
		table.freeze({ 0.6, 4 }),
		table.freeze({ 0.85, -10 }),
		table.freeze({ 1, -4 }),
	}),
	-- How they open and fold: swings a second, and how calmly.
	openRate = 1.1,
	-- They start to open when the small mouths are this far on their way.
	after = 0.4,
	openCalm = 0.8,
	beat = 27,
	glide = 4,
	late = 1.0,
})

-- The four small mouths on their vines, two above and two below. In a flight
-- they rise and drag back (Wylie).
Snaposaurus.arms = table.freeze({
	-- How far each one weaves (to the side, up, ahead), upper then lower.
	wave = table.freeze({ 0.5, 0.42, 0.45 }),
	lowWave = table.freeze({ 0.26, 0.24, 0.32 }),
	waveRate = 0.3,
	search = 24,
	ripple = 0.10,
	open = 14,
	snap = 24,
	snapEvery = 3.3,
	rate = 1.5,
	calm = 0.42,
	-- In a flight: where each vine goes, from where it grows (to the outside,
	-- up, back). The last place is its mouth.
	trail = table.freeze({
		table.freeze({
			{ 0, 0, 0 },
			{ 0.12, 1.0, 0.1 },
			{ 0.35, 2.0, 1.0 },
			{ 0.6, 2.5, 3.0 },
			{ 0.8, 2.8, 5.0 },
		}),
		table.freeze({
			{ 0, 0, 0 },
			{ 0.12, 1.0, 0.1 },
			{ 0.4, 1.9, 1.1 },
			{ 0.9, 2.2, 3.0 },
			{ 1.2, 2.2, 4.8 },
		}),
		table.freeze({
			{ 0, 0, 0 },
			{ 0.2, 1.0, 0.1 },
			{ 0.65, 2.1, 1.2 },
			{ 1.5, 2.55, 3.6 },
			{ 2.0, 2.4, 6.6 },
		}),
		table.freeze({
			{ 0, 0, 0 },
			{ 0.2, 1.0, 0.1 },
			{ 0.65, 2.1, 1.3 },
			{ 1.4, 2.35, 4.0 },
			{ 1.8, 2.0, 7.4 },
		}),
	}),
	-- They stay this much higher until the petals are flat.
	clear = 1.6,
	-- How soon each mouth turns to follow its vine.
	follow = 2,
	-- They are up when the flight pose is this far in.
	first = 0.5,
	-- How far (to the outside, up) the lower two swing on the way.
	over = table.freeze({ 3, 3 }),
	trailWave = 0.32,
	trailRate = 0.75,
})

-- The four plain vines that wave over the back.
Snaposaurus.vines = table.freeze({
	wave = 0.75,
	walkWave = 1.0,
	rate = 0.36,
	walkRate = 0.6,
	trail = table.freeze({
		{ 0, 0, 0 },
		{ 0.05, 1.0, 0.1 },
		{ 0.2, 2.1, 1.0 },
		{ 0.4, 2.9, 3.0 },
		{ 0.5, 3.5, 5.6 },
	}),
	-- How far apart the four fan out as they trail (side, up), by vine.
	trailFan = table.freeze({
		{ 1.0, 0.5 },
		{ 1.0, 0.9 },
		{ 2.0, 0.1 },
		{ 2.2, 0.4 },
	}),
	drag = 0.07,
	dragMost = 0.9,
})

Snaposaurus.fins = table.freeze({ still = 2, walk = 6, air = 10 })

--[[
	A bite. The head stays down: its jaws open, the four vines in its mouth
	shoot out, strike one after another and whip back in, and the jaws shut
	(Wylie: "the tongue vines do the work of attacking").
]]
Snaposaurus.bite = table.freeze({
	stop = 1.5,
	open = 0.24,
	wide = 42,
	shut = 1.18,
	-- Each vine: when it leaves the mouth, when it hits, how long it holds
	-- on, and when it is back.
	leave = 0.2,
	hit = 0.13,
	hold = 0.34,
	back = 0.26,
	-- In this order, each this much after the one before.
	order = table.freeze({ 0, 2, 1, 3 }),
	after = 0.06,
	-- They wait this share of the body's length down the neck. From the throat
	-- (its share of the way to the side, up, back; from the head) each goes
	-- straight to its own place between the teeth at the front of the mouth
	-- (to the right, up), then keeps going that way for this share of the way
	-- to the target, clear of the snout, before it bends.
	waits = 0.05,
	pulled = 0.6,
	throat = table.freeze({ 0.35, -0.08, 0.05 }),
	doors = table.freeze({
		{ -0.3, -1.0 },
		{ 0.3, -1.05 },
		{ -0.17, -1.25 },
		{ 0.17, -1.3 },
	}),
	doorAt = -3.15,
	straight = 0.22,
	-- They bow out this much on the way (to the side, up), and land this
	-- share of the target's size out from its middle.
	bow = table.freeze({
		{ -1.0, 0.95 },
		{ 1.0, 0.75 },
		{ -0.9, -0.1 },
		{ 0.9, -0.2 },
	}),
	bowed = 0.16,
	spread = 0.62,
	lash = 0.2,
	lashRate = 2.4,
	longest = 14,
	-- The neck strains ahead, and the head turns to the target at most this
	-- far.
	strain = 0.35,
	mostTurn = 32,
	headUp = 5,
})

--[[
	Left alone, it kneels down, lays its head down and sleeps until it moves,
	its tentacles waving all the while (Wylie). Times are seconds from the
	start, or from when it wakes.
]]
-- It has stood still for `after` seconds (as in Config/Seedling.bored), and
-- turns to face its player. It sleeps until it does something.
Snaposaurus.bored = table.freeze({
	after = 5,
	turnSeconds = 0.45,
	stop = math.huge,
	-- It snores (a name in Config/Sounds.ids) over and over from when its
	-- eyes are out, and stops within `soundFade` seconds of waking.
	sound = "snore",
	soundAt = 3.7,
	soundLoops = true,
	soundFade = 0.3,
})
Snaposaurus.sleep = table.freeze({
	kneel = table.freeze({ 0.1, 1.6 }),
	lay = table.freeze({ 0.6, 2.2 }),
	tail = table.freeze({ 0.8, 2.9 }),
	neck = table.freeze({ 0.8, 3.1 }),
	eyes = table.freeze({ 2.8, 3.7 }),
	-- Waking goes the other way.
	wake = 1.1,
	wakeEyes = 0.35,
	-- The hips sink this far, onto the joints of the legs, and the feet draw
	-- in side by side (out, back), one after the other.
	sink = 3.35,
	feet = table.freeze({ 1.75, -0.35 }),
	-- The left leg is the longer one, so its foot stays further back.
	leftAhead = -1.3,
	step = 0.35,
	-- How far up each part of the body points as it lies: its share from the
	-- tail's tip to the head, and degrees.
	lie = table.freeze({
		table.freeze({ 0, 2 }),
		table.freeze({ 0.14, 10 }),
		table.freeze({ 0.28, 43 }),
		table.freeze({ 0.4, 28 }),
		table.freeze({ 0.5, -14 }),
		table.freeze({ 0.64, -16 }),
		table.freeze({ 0.78, -8 }),
		table.freeze({ 0.9, -32.5 }),
		table.freeze({ 1, -4 }),
	}),
	headUp = 24,
	-- It rolls over this far, so its antlers lean away from the petals.
	headRoll = 22,
	-- The tail's tip and the neck curl round this far (degrees), both to the
	-- same side, so the head rests beside the body (Wylie). The tail goes
	-- straight back past the legs first; more `curlLate`, further. The neck's
	-- curl starts at this share of the way from the tail's tip to the head.
	curl = 135,
	curlLate = 2.4,
	neckCurl = -145,
	neckFrom = 0.66,
	-- Slow, deep breaths: how many a second, and how far the back lifts.
	breathRate = 0.24,
	heave = 0.24,
	petals = 3,
	-- The tentacles slow down to this share of their pace. The lower mouths
	-- lie to the sides of the ribs, out of the ground (out, up, back).
	pace = 0.55,
	wave = 1.35,
	vineWave = 1.1,
	-- The plain vines sway together, each this much after the last, so they
	-- keep apart.
	vineLate = 0.45,
	low = table.freeze({ 1.3, 2.0, 0.2 }),
	-- The one on the head's side keeps over its antlers.
	overHead = table.freeze({ 2.6, 4.4, 0.4 }),
	gape = 3,
	-- The eyes sink back into the skull as they go out.
	eyesBack = 0.8,
})

--[[
	Growing out of a Bushiraptor (Wylie: "more of a slump. It sags through the
	petal mane and the new tentacle vines burst out, whipping around"). The new
	look takes over (Config/Evolution.byLevel) level, with a short neck and its
	petals round it as the old mane. Times are seconds after that.
]]
Snaposaurus.grow = table.freeze({
	stop = 4.1,
	-- How far up each part of the body points at first, and how long it is, as
	-- a share of its full length.
	level = table.freeze({
		table.freeze({ 0, -16 }),
		table.freeze({ 0.2, -4 }),
		table.freeze({ 0.4, 4 }),
		table.freeze({ 1, 0 }),
	}),
	long = table.freeze({
		table.freeze({ 0, 0.62 }),
		table.freeze({ 0.44, 0.62 }),
		table.freeze({ 0.62, 0.7 }),
		table.freeze({ 0.78, 0.55 }),
		table.freeze({ 0.86, 0.2 }),
		table.freeze({ 1, 0.2 }),
	}),
	-- The neck gives way first, then the chest, and the tail swings up. The
	-- head drops onto its weight and bounces.
	neck = table.freeze({ 0.35, 1.25 }),
	chest = table.freeze({ 0.55, 1.45 }),
	tail = table.freeze({ 0.75, 2.0 }),
	stretch = table.freeze({ 0.3, 1.4 }),
	bounce = 0.07,
	thud = 0.4,
	-- The hips rise from this much lower, on legs this share as long.
	rise = table.freeze({ 0.3, 1.7 }),
	low = 2.55,
	legs = 0.6,
	feet = table.freeze({ 0.95, 0.2 }),
	step = 0.4,
	-- The body slides through the mane, which ends up on its back: from this
	-- share of the body, its petals lying the way of the neck.
	mane = table.freeze({ 0.45, 1.75 }),
	maneAt = 0.9,
	-- The petals start this share as long, this far out, at these slopes.
	maneLong = 0.72,
	maneRing = 0.62,
	maneSlope = table.freeze({
		table.freeze({ 0, 10 }),
		table.freeze({ 0.4, 4 }),
		table.freeze({ 1, 38 }),
	}),
	-- Those underneath part, and swing up round the outside.
	part = 0.9,
	round = 1.1,
	flare = 13,
	-- The four vines burst out one after another, too far at first, and whip
	-- about until they calm down.
	burst = table.freeze({ 1.7, 1.95 }),
	burstLate = 0.09,
	burstPast = 1.18,
	whip = 2.5,
	whipRate = 1.55,
	calm = table.freeze({ 2.6, 4.0 }),
	-- The small mouths are thrown about too, and snap.
	thrown = 0.8,
	gape = 34,
	tremble = 1.6,
	-- The eyes light up as the head hits the end of its fall.
	eyes = table.freeze({ 0.9, 1.3 }),
})

return table.freeze(Snaposaurus)
