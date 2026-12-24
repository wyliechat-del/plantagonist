--[[
	Bushiraptor (level 5) in the game (build 34): its imported model and how
	it moves. The motion is Rules/BushiraptorMotion; bone places are in
	Config/BushiraptorModel.

	Distances are in the model's own units, times in seconds, angles in
	degrees. Places are { to the right, up, back }, so ahead is less than 0.
	Settings that Config/Seedling has too are explained there.
]]

local Bushiraptor = {}

-- Imported from models/plants/Bushiraptor.glb into ServerStorage under this
-- name. Without it, level 5 keeps the placeholder look.
Bushiraptor.model = "Bushiraptor"
Bushiraptor.bonePrefix = "Bone"
-- The first tentacle rests straight up over the hips.
Bushiraptor.topBone = "Vine1_13"
-- Bones that move nothing themselves, which Studio leaves out.
Bushiraptor.unskinned = table.freeze({ "WingR1_1", "WingR1_3", "WingL1_1", "WingL1_3" })
Bushiraptor.levels = table.freeze({ 5 })
-- Hidden until the client shows them: the old green legs, which fade out as it
-- grows out of a Shrubosaurus.
Bushiraptor.wakeOnly = table.freeze({ "Young" })
Bushiraptor.lineEnding = "Line"

Bushiraptor.anchors = table.freeze({
	PlantHead = table.freeze({ bone = "Head", size = 1.7 }),
	PlantPot = table.freeze({ bone = "Pot", size = 1.5 }),
})
Bushiraptor.points = table.freeze({
	Head = table.freeze({ anchor = "PlantHead", at = { 0, 1.0, -0.5 } }),
	Jaw = table.freeze({ anchor = "PlantHead", at = { 0, -0.7, -1.5 } }),
	Back = table.freeze({ anchor = "PlantPot", at = { 0, 1.1, 0.3 } }),
	Tail = table.freeze({ anchor = "PlantPot", at = { 0, 0.5, 3.2 } }),
	Hands = table.freeze({ anchor = "PlantPot", at = { 0.9, -0.4, -2.4 } }),
	Feet = table.freeze({ anchor = "PlantPot", at = { 0, -2.6, 0 } }),
})
Bushiraptor.footSearch = 1
Bushiraptor.footRate = 18
Bushiraptor.terrainLift = 0.25

-- Level 5 is character scale 2.1, so this makes the top of its mane as high
-- as the placeholder's head (about 15.5 studs).
Bushiraptor.studsPerUnit = 1.05

-- How high the middle of the hips stands, and how far it drops to walk.
Bushiraptor.stand = 4.15

-- What Rules/SeedlingMotion.game needs (Config/Seedling explains them).
Bushiraptor.gait = table.freeze({
	still = 0.5,
	walkSpeed = 6,
	runSpeed = 13,
	walkReach = 1.25,
	runReach = 1.55,
	runPlanted = 0.42,
	maxSteps = 1.9,
	startSeconds = 0.4,
	airSeconds = 0.2,
	landSeconds = 0.2,
	flapRate = 7,
	airGap = 0.5,
	drag = 0.3,
	dragMax = 6,
})

-- Two heavy legs, like a T. rex's (Wylie).
Bushiraptor.legs = table.freeze({
	-- Standing: how far out the feet are, how far ahead of the hips, and how
	-- far one is ahead of the other.
	out = 1.08,
	ahead = -0.55,
	apart = 0.5,
	walkOut = 0.86,
	-- The share of each stride a foot is on the ground in a walk.
	planted = 0.6,
	-- How high a foot is lifted in its step.
	lift = 0.85,
	runLift = 1.1,
	-- From the hip to the knee, to the ankle, and on to the foot.
	thigh = 1.8,
	shin = 1.8,
	ankle = 1.2,
	-- The hips sink as the weight comes onto each foot, and rock over it.
	crouch = 0.16,
	sink = 0.15,
	runSink = 0.22,
	shift = 0.16,
	rock = 4,
	twist = 6,
	-- In a jump the feet hang, and in a flight they trail behind: from the
	-- hips, then the turns of the foot, the ankle and the toes.
	hang = table.freeze({ 0.95, -3.0, 0.55 }),
	hangTurns = table.freeze({ 58, 6, -40 }),
	trail = table.freeze({ 0.8, -1.9, 2.75 }),
	trailTurns = table.freeze({ 112, -50, -120 }),
	trailWave = 0.14,
})

-- The tail swings to the side of the foot that is behind, once each stride
-- (Wylie), and its end follows late.
Bushiraptor.tail = table.freeze({
	still = 0.35,
	stillRate = 0.22,
	walk = 1.9,
	run = 1.5,
	late = 1.1,
	-- It bounces a little with each footstep.
	bounce = 0.22,
	-- In the air it waves up and down.
	air = 0.55,
	airRate = 0.8,
	-- How far it is left behind in a turn.
	drag = 0.03,
	dragMost = 1.6,
	rate = 1.1,
	calm = 0.45,
})

Bushiraptor.flight = table.freeze({
	beats = 1.5,
	beat = 0,
	wingStretch = 0,
	beatBob = 0.32,
	glideSink = 4.7,
	glideAfter = 0.12,
	easeSeconds = 0.4,
	trailBack = 2.7,
	trailHeight = 1.1,
	trailRate = 5,
	runHeight = 5.6,
	runEase = 0.18,
	runSteps = 1.6,
	flapLean = 0,
	glideLean = 0,
	runLean = 0,
	leaveWithin = 1,
	longest = 25,
	-- The body tips up as it flaps, and down as it glides.
	flapPitch = 12,
	glidePitch = -6,
})

-- The leaf arms are small, and grow into wings in a flight (Wylie).
Bushiraptor.arms = table.freeze({
	long = 1.75,
	wide = 0.34,
	swing = 9,
	-- How fast they grow (swings a second) and how calmly.
	rate = 1.3,
	calm = 0.75,
	-- A wing rises this much, beats this far, and its tip follows late.
	rise = 8,
	beat = 34,
	glide = 4,
	late = 1.1,
	sweep = 0.24,
})

-- The main head. It is for show: the small mouths do the biting (Wylie).
Bushiraptor.head = table.freeze({
	tip = -3,
	-- Standing, it looks about: how far, and how often.
	look = 16,
	lookEvery = 7.5,
	-- Walking, it dips and turns a little with each step.
	nod = 4,
	turn = 5,
	bob = 0.10,
	jaw = 1,
	walkJaw = 4,
	airJaw = 12,
	rate = 2.2,
	calm = 0.55,
	-- Looking at what is bitten, it turns at most this far, and leans over.
	mostTurn = 42,
	mostDown = 24,
	lean = 0.35,
	-- It lifts this much to look, clear of the lower tentacles.
	rise = 0.45,
})

--[[
	The four tentacles: upper right, upper left, lower right, lower left. The
	upper two come from behind the mane, through the gaps either side of the
	top petal; the lower two from between the mane and the head. `home` is
	where each mouth is from the neck's end.
]]
Bushiraptor.vines = table.freeze({
	home = table.freeze({
		table.freeze({ 1.75, 1.95, -3.9 }),
		table.freeze({ -2.05, 1.6, -3.3 }),
		table.freeze({ 1.95, -1.15, -3.2 }),
		table.freeze({ -1.6, -1.6, -3.75 }),
	}),
	-- The upper two: where each starts, and the gap it comes through (to the
	-- side, up, back). `straight` is how far behind the gap and ahead of
	-- it each is held straight.
	start = table.freeze({ 0.26, 0.28, 0.66 }),
	behind = table.freeze({ 0.62, 0.92, 0.62 }),
	gap = table.freeze({ 1.24, 1.36, 0 }),
	straight = table.freeze({ 0.42, 0.74 }),
	-- The lower two start here, and leave this way.
	lowStart = table.freeze({ 0.33, -0.40, -0.52 }),
	lowWay = table.freeze({ 0.58, -0.72, -0.85 }),
	-- They weave about, hunting (Wylie): how far (to the side, up, ahead)
	-- standing, walking and in the air, and loops a second.
	wave = table.freeze({ 0.42, 0.38, 0.40 }),
	walkWave = table.freeze({ 0.50, 0.46, 0.45 }),
	airWave = table.freeze({ 0.34, 0.32, 0.35 }),
	waveRate = 0.34,
	-- How far each mouth turns as it looks for something to eat.
	search = 34,
	-- They slide round the main head: how far from its middle they stay, at
	-- its back and at its snout.
	clear = table.freeze({ 1.2, 1.12 }),
	-- A bend that runs along them.
	ripple = 0.16,
	slack = 1.1,
	rate = 1.6,
	calm = 0.42,
	-- Each mouth hangs a little open, and snaps now and then.
	open = 13,
	snap = 24,
	snapEvery = 2.9,
	-- In the air they stretch out ahead: the share of the way in to the
	-- middle, and how much further.
	airIn = 0.12,
	airAhead = 0.5,
})

-- The mane. `flop` is how far each petal can swing, ahead and back: the top
-- ones less, as the tentacles go past them.
Bushiraptor.mane = table.freeze({
	flop = table.freeze({ 4, 5, 5, 11, 11 }),
	breathe = 1.5,
	walk = 7,
	run = 9,
	air = 7,
	lag = 0.04,
	rate = 2.4,
	calm = 0.35,
})

-- The leaf spines sway.
Bushiraptor.fins = table.freeze({
	still = 3,
	walk = 9,
	air = 12,
})

-- A bite: the closest small mouth shoots out, snaps shut and springs back,
-- while the main head looks at the target (Wylie).
Bushiraptor.bite = table.freeze({
	open = 0.14,
	out = 0.24,
	shutFrom = 0.27,
	shut = 0.33,
	grip = 0.14,
	back = 0.8,
	stop = 1.15,
	wide = 52,
	-- How far in front of its tentacle's end a mouth bites, and how far into
	-- the target.
	jaws = 0.5,
	sink = 0.5,
	longest = 15,
	-- The head keeps looking until this long after the bite starts.
	lookUntil = 0.95,
	lunge = 5,
	reach = 0.4,
	-- The other mouths turn to look too, and move this share of the way.
	others = 0.7,
	othersMove = 0.10,
})

--[[
	Bored (Wylie): the four small mouths snap at each other over nothing,
	until the main head turns on them with a growl. They all freeze, then shut
	their mouths and look ahead as if nothing happened.
]]
Bushiraptor.bored = table.freeze({
	after = 5,
	turnSeconds = 0.45,
	stop = 7,
	-- The growl (a name in Config/Sounds.ids), when it starts, and how much
	-- of it plays (Wylie: part of it), the last `soundFade` of it fading out.
	sound = "growl",
	soundAt = 2.55,
	soundSeconds = 1.5,
	soundFade = 0.35,
	-- Where the mouths go to squabble.
	places = table.freeze({
		table.freeze({ 2.0, 2.0, -3.9 }),
		table.freeze({ -2.0, 1.95, -3.8 }),
		table.freeze({ 2.05, -0.75, -3.5 }),
		table.freeze({ -2.0, -0.85, -3.6 }),
	}),
	-- Each snap: when the jaws shut, which mouth, and at which one. Each
	-- plays `snapSound` (Wylie, build 35).
	snapSound = "mouthSnap",
	snaps = table.freeze({
		table.freeze({ 0.72, 1, 3 }),
		table.freeze({ 1.12, 3, 1 }),
		table.freeze({ 1.02, 4, 2 }),
		table.freeze({ 1.4, 2, 4 }),
		table.freeze({ 1.62, 1, 2 }),
		table.freeze({ 1.98, 2, 1 }),
		table.freeze({ 1.94, 3, 4 }),
		table.freeze({ 2.3, 4, 3 }),
		table.freeze({ 2.36, 1, 2 }),
		table.freeze({ 2.7, 3, 1 }),
		table.freeze({ 2.72, 2, 4 }),
	}),
	-- A snap stops this far short of the other mouth, which flinches.
	short = 1.15,
	flinch = 0.4,
	wide = 44,
	-- The main head: looks up, then turns on the mouths to its right, and
	-- glares round at those to its left.
	notice = 1.7,
	growl = 2.85,
	glareLeft = 3.9,
	ahead = 5.4,
	turn = 34,
	jaw = 20,
	lids = 0.24,
	-- Frozen: how far they lean away, how open their mouths stay, and when
	-- the first one shuts its mouth; the others follow `each` later.
	shrink = 0.45,
	gape = 24,
	shutFrom = 4.7,
	each = 0.22,
})

--[[
	Growing out of a Shrubosaurus. The new look takes over
	(Config/Evolution.byLevel) standing as the old one did. Then, in Wylie's
	order: the neck shortens and pulls the head down into the petals, which
	become the mane; the four legs merge into two and turn from green to brown
	wood as the body tips forward; the two new tentacles shoot out ahead and
	the tail grows out behind; and the leaf arms fold out. Times are seconds
	after that, from and until.
]]
Bushiraptor.grow = table.freeze({
	stop = 3.3,
	-- How far from the hips each part of the body is as it stands upright
	-- (its share from the tail to the neck), at first and with the neck drawn
	-- in. All of the vines stay under the petals, which hide where they end
	-- (Wylie), and only the smooth neck stands up out of them, at first
	-- `neckLong` times its own length.
	neckLong = 3.3,
	short = table.freeze({ 0.3, 1.3 }),
	neck = table.freeze({
		table.freeze({ 0.61, 0 }),
		table.freeze({ 0.85, 0.85 }),
		table.freeze({ 1, 1.15 }),
	}),
	neckShort = table.freeze({
		table.freeze({ 0.61, 0 }),
		table.freeze({ 0.85, 1.0 }),
		table.freeze({ 1, 1.5 }),
	}),
	headAhead = 0.45,
	-- The petals start this far out and this much longer, hanging at these slopes, and fold forwards round the head.
	ringStart = 0.56,
	petalStart = 1.12,
	hang = table.freeze({
		table.freeze({ 0, 31 }),
		table.freeze({ 0.2, -2 }),
		table.freeze({ 0.5, -51 }),
		table.freeze({ 0.7, -56 }),
		table.freeze({ 0.85, -20 }),
		table.freeze({ 1, 40 }),
	}),
	fold = table.freeze({ 0.8, 1.9 }),
	foldLate = 0.5,
	-- The body tips from upright (degrees) to level, and the hips rise from
	-- this high, on legs that start this share as long.
	level = table.freeze({ 0.75, 1.9 }),
	upright = 88,
	rise = table.freeze({ 0.6, 1.9 }),
	hipStart = 1.6,
	legsStart = 0.42,
	-- The back feet step in from here (out, back), and the front legs swing
	-- back and merge into them. They leave the body here.
	stepFrom = 0.4,
	stepLate = 0.3,
	stepSeconds = 0.6,
	stepLift = 0.4,
	hindFoot = table.freeze({ 1.5, 1.6 }),
	frontHip = table.freeze({ 0.5, 0.35, -0.35 }),
	frontFoot = table.freeze({ 1.55, 0, -2.1 }),
	merge = table.freeze({ 0.4, 1.35 }),
	-- From green to brown wood.
	colour = table.freeze({ 0.75, 1.65 }),
	-- The old tentacles: where their mouths are at first, and how they leave
	-- the body, over the skirt.
	armsAt = table.freeze({ 2.7, -0.8, -1.1 }),
	armsFoot = table.freeze({
		table.freeze({ 0.22, 0.24, -0.1 }),
		table.freeze({ 0.36, 0.38, -0.25 }),
		table.freeze({ 0.52, 0.50, -0.42 }),
		table.freeze({ 0.72, 0.60, -0.6 }),
	}),
	-- The two new ones shoot out from inside the body (this share along
	-- it, and this far back, so no teeth show before), at first a little too
	-- far.
	sprout = table.freeze({ 1.3, 1.65 }),
	sproutFrom = 0.66,
	sproutDeep = 0.6,
	sproutPast = 1.22,
	gape = 38,
	tail = table.freeze({ 1.05, 2.1 }),
	tailStart = 0.07,
	-- The leaf spines stand up, from the neck to the tail's tip. Each takes
	-- `spineOver` of the body's length to rise.
	spines = table.freeze({ 1.5, 2.6 }),
	spineOver = 0.3,
	spineFlat = -135,
	-- The leaf arms fold out from along the body, from this share as long.
	arms = table.freeze({ 2.0, 2.7 }),
	armsStart = 0.3,
	eyesFrom = 0.9,
	tremble = 1,
})

-- Growing into a Snaposauras Rex: its head gets too heavy and it starts to
-- sag, shaking, until the new look takes over.
Bushiraptor.leave = table.freeze({
	from = 0.2,
	eyesFrom = 0.55,
	sink = 0.45,
	pitch = 7,
	head = 24,
	tentacles = 0.2,
	tremble = 1.6,
})

return table.freeze(Bushiraptor)
