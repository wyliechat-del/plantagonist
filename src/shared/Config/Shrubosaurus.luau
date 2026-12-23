--[[
	Shrubosaurus (level 4): how it moves. Not in the game yet: only the
	previews use it (2026-12-23). The motion is Rules/ShrubosaurusMotion, on
	top of the Seedling's (Rules/SeedlingMotion); bone places are in
	Config/ShrubosaurusModel.

	Distances are in the model's own units, times in seconds, angles in
	degrees. Settings that Config/Seedling has too are explained there.
]]

local Shrubosaurus = {}

-- Level 4 is character scale 1.6, so this makes it as tall standing as the
-- placeholder is (about 11.8 studs).
Shrubosaurus.studsPerUnit = 0.98

-- How far the legs hold the body up from where it rests in the model.
Shrubosaurus.stand = 1.5

Shrubosaurus.gait = table.freeze({
	still = 0.5,
	walkSpeed = 8,
	runSpeed = 16,
	-- Long, slow strides (Wylie: "more lumbering"): about 1.15 a second at
	-- its walking speed, where the first draft took 1.7.
	walkReach = 1.66,
	runReach = 1.9,
	runPlanted = 0.42,
	maxSteps = 1.7,
	startSeconds = 0.35,
	airSeconds = 0.18,
	landSeconds = 0.18,
	flapRate = 7,
	airGap = 0.5,
	drag = 0.3,
	dragMax = 6,
})

-- Its four legs, as a dog's: one at a time in a walk, and in pairs from
-- corner to corner in a run. The feet are this far out, ahead of the middle
-- and behind it.
Shrubosaurus.legs = table.freeze({
	-- The front and back feet are far apart, and the back ones further out,
	-- so they pass each other in a stride (Wylie).
	out = 1.6,
	walkOut = 1.15,
	hindOut = 1.95,
	hindSplay = 24,
	front = -1.65,
	hind = 1.85,
	-- The share of each stride a foot is on the ground in a walk.
	planted = 0.56,
	lift = 0.5,
	runLift = 0.6,
	-- How far the legs arch out from under the skirt, and to the front and back.
	bow = 0.95,
	arch = 0.35,
	shin = 0.76,
	foot = 0.27,
	splay = 14,
	-- The heavy body sinks and rocks a little with each step.
	sink = 0.08,
	rock = 3.2,
	-- In a flight, how far back and up each pair trails.
	trailFront = table.freeze({ 0.9, 0.55, 2.0 }),
	trailHind = table.freeze({ 0.7, 0.75, 3.0 }),
})

Shrubosaurus.flight = table.freeze({
	beats = 1.7,
	beat = 0,
	wingStretch = 0,
	beatBob = 0.28,
	glideSink = 4.7,
	glideAfter = 0.12,
	easeSeconds = 0.35,
	trailBack = 2.7,
	trailHeight = 1.1,
	trailRate = 5,
	runHeight = 5.6,
	runEase = 0.18,
	runSteps = 2,
	flapLean = -7,
	glideLean = -9,
	runLean = 4,
	leaveWithin = 1,
	longest = 25,
})

-- The main head: where it is over the neck's foot (up, and forwards as less
-- than 0) standing, walking and in the air. As it walks it weaves from side
-- to side with each step of a front foot (Wylie), by `weave`.
Shrubosaurus.neck = table.freeze({
	up = 1.45,
	ahead = -0.7,
	walkUp = 1.34,
	walkAhead = -1.0,
	airUp = 1.1,
	airAhead = -1.9,
	tip = -7,
	airTip = -2,
	weave = 0.85,
	runWeave = 0.6,
	-- The head turns and leans into the weave.
	turn = 16,
	roll = 9,
	nod = 0.1,
	rate = 1.7,
	calm = 0.5,
})

-- The jaw drops like a reptile's, never as wide as a fly trap.
Shrubosaurus.jaw = table.freeze({
	still = 2,
	walk = 4,
	air = 14,
})

-- The tentacles: where each mouth is from the foot of its tentacle (out, up,
-- and forwards as less than 0). They wave about on their own as it walks
-- (Wylie), and in flight they trail, clear of the wings, and don't flap.
Shrubosaurus.arms = table.freeze({
	still = table.freeze({ 2.6, 1.1, -0.8 }),
	walk = table.freeze({ 2.25, 1.45, -0.75 }),
	air = table.freeze({ 1.75, 1.95, 0.85 }),
	-- How far they wave (out, up, ahead) standing, walking and in the air,
	-- times a second, and the bend that runs along them.
	wave = 0.16,
	walkWave = 0.62,
	airWave = 0.22,
	waveRate = 0.45,
	ripple = 0.07,
	walkRipple = 0.2,
	rate = 1.5,
	calm = 0.4,
	-- A tentacle's length for how far off its mouth is, and the least share
	-- of its full length.
	slack = 1.12,
	shortest = 0.8,
	-- Each mouth hangs a little open, and snaps now and then.
	open = 9,
	snap = 24,
	snapEvery = 2.6,
})

-- The skirt. Angles are how far each petal lifts from where it hangs.
Shrubosaurus.skirt = table.freeze({
	breathe = 1.5,
	-- A bit of a flap with each step (Wylie).
	walk = 9,
	run = 13,
	-- A jump lifts them, and they flop back down.
	jump = 34,
	-- In flight the two side petals beat as wings. The others flap a bit.
	wing = 30,
	other = 8,
	-- The wings are this much longer in the air.
	wingLong = 1.12,
	-- How far the tip lags behind the foot of a petal.
	lag = 0.055,
	rate = 2.3,
	calm = 0.3,
	least = -9,
	most = 60,
})

-- The leaves round the neck's foot and down the back of it flutter.
Shrubosaurus.leaves = table.freeze({
	still = 3,
	walk = 7,
	air = 12,
})

-- The bite: the neck shoots out, and the jaw drops and snaps shut.
Shrubosaurus.bite = table.freeze({
	open = 0.16,
	out = 0.24,
	shutFrom = 0.27,
	shut = 0.33,
	grip = 0.12,
	back = 0.78,
	stop = 1.1,
	wide = 48,
	jaws = 1.5,
	sink = 0.5,
	fromHeight = 0.6,
	shortest = 2.4,
	longest = 16,
	lowest = 1.1,
	maxPitch = 55,
	lunge = 7,
})

-- Bored: the two tentacle mouths yawn, one after the other, and the main
-- head turns to look at each as it does (Wylie).
Shrubosaurus.bored = table.freeze({
	stop = 6.3,
	-- When each yawn starts, right then left, and how long until it is wide,
	-- starts to shut, and is shut.
	yawns = table.freeze({ 0.55, 3.25 }),
	wide = 0.85,
	hold = 1.6,
	shut = 2.05,
	-- How far each half of the mouth turns, and how far the mouth tips up.
	gape = 47,
	tip = 34,
	-- Where the yawning mouth goes.
	reach = table.freeze({ 2.75, 1.75, -0.7 }),
	-- The main head: how far it turns to look, down, and leans away.
	turn = 58,
	down = -17,
	lean = 0.7,
	gaze = 14,
	-- The head starts to turn this long after the yawn starts, and looks away
	-- this long after it has shut.
	notice = 0.12,
	leave = 0.22,
})

return table.freeze(Shrubosaurus)
