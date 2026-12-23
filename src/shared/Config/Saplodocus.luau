--[[
	Saplodocus (level 3): how it moves. Not in the game yet: the preview films
	it (scripts/models/preview/saplodocus-frames.luau). The motion is
	Rules/SaplodocusMotion, on top of the Seedling's (Rules/SeedlingMotion);
	bone places are in Config/SaplodocusModel.

	Distances are in the model's own units, times in seconds, angles in
	degrees. Settings that Config/Seedling has too are explained there.
]]

local Saplodocus = {}

-- Level 3 is character scale 1.1, so this makes it as tall standing as the
-- placeholder is (about 8.1 studs).
Saplodocus.studsPerUnit = 1.04

-- How far the legs hold the body up from where it rests in the model.
Saplodocus.stand = 1.5

Saplodocus.gait = table.freeze({
	still = 0.6,
	walkSpeed = 4,
	runSpeed = 16,
	walkReach = 0.95,
	runReach = 1.4,
	runPlanted = 0.36,
	maxSteps = 3,
	startSeconds = 0.2,
	airSeconds = 0.16,
	landSeconds = 0.16,
	flapRate = 9,
	airGap = 0.5,
	drag = 0.3,
	dragMax = 6,
})

Saplodocus.flight = table.freeze({
	beats = 2.2,
	beat = 30,
	wingStretch = 0,
	beatBob = 0.2,
	glideSink = 4.7,
	glideAfter = 0.12,
	easeSeconds = 0.3,
	trailBack = 2.7,
	trailHeight = 1.1,
	trailRate = 6,
	runHeight = 5.6,
	runEase = 0.18,
	runSteps = 2.6,
	flapLean = -12,
	glideLean = -14,
	runLean = 4,
	leaveWithin = 1,
	longest = 25,
})

-- How it walks, like a bird: the head shoots forward and then stays where it
-- is while the body catches up, twice a step (once for each foot).
Saplodocus.bird = table.freeze({
	-- How far the head goes forward and back, standing height lost to it, and
	-- the share of each bob spent shooting forward.
	neck = 0.62,
	runNeck = 0.42,
	dip = 0.16,
	quick = 0.36,
	-- The tail goes up as the head goes forward, by this many degrees.
	tail = 15,
	-- The body rocks nose down and up.
	rock = 4,
	-- How far the legs bend forwards, how much they still bend sideways, and
	-- how far apart the feet are (1 is a Seedling's).
	bend = 1.15,
	bow = 0.12,
	apart = 1.65,
	-- The body leans forward less than a Seedling's as it runs.
	lean = 0.35,
})

-- Where the head is over the neck's foot (up, and forwards as less than 0)
-- standing, walking and in the air.
Saplodocus.neck = table.freeze({
	up = 1.42,
	ahead = -0.95,
	walkUp = 1.3,
	walkAhead = -1.15,
	airUp = 0.75,
	airAhead = -2.7,
	tip = -4,
	airTip = 2,
	-- How quickly and calmly the head follows the body.
	rate = 5.5,
	calm = 0.6,
})

-- The bite: the petals burst open as the neck shoots out, and snap shut on
-- the target.
Saplodocus.bite = table.freeze({
	open = 0.13,
	out = 0.2,
	shutFrom = 0.22,
	shut = 0.28,
	grip = 0.1,
	back = 0.62,
	stop = 0.9,
	wide = 60,
	jaws = 1.75,
	sink = 0.5,
	fromHeight = 0.5,
	shortest = 2.2,
	longest = 16,
	lowest = 1.1,
	maxPitch = 55,
	petalLate = 0.01,
	lunge = 9,
	-- After the snap the petals part a little and shut again: it chews.
	chew = 0.16,
})

-- The teeth show once the petals are this far open, and the red disc behind
-- the lips is gone; past `eyesUntil` in a bite the eyes are gone too.
Saplodocus.teethFrom = 0.06
Saplodocus.eyesUntil = 0.2

Saplodocus.tips = table.freeze({
	flop = 5,
	rate = 2.8,
	throw = 4,
	most = 24,
})

-- The arms: where each hand is from its shoulder (out, up, and forwards as
-- less than 0) standing, in the air and stretched in a yawn.
Saplodocus.arms = table.freeze({
	still = table.freeze({ 1.62, 0.42, -0.85 }),
	air = table.freeze({ 1.95, 0.45, 0.05 }),
	stretch = table.freeze({ 1.55, 1.5, 0.1 }),
	-- They swing by this much as it walks, and beat in flight.
	swing = 0.42,
	beat = 0.55,
	sway = 0.07,
	rate = 2,
	calm = 0.32,
})

-- The fly trap hands take turns: one is open and the other shut. Each half
-- turns this far from the middle.
Saplodocus.hands = table.freeze({
	open = 38,
	shut = 0,
	-- One shuts, then the other opens, in this long.
	swap = 0.2,
	-- Standing or flying, they swap this often. Walking, with each step.
	every = 1.3,
})

-- The big chest leaves: how they hang, how far they flap (degrees) as it
-- breathes, walks and flies, and how far they lift in a jump before they
-- flop back down.
Saplodocus.chest = table.freeze({
	root = 25,
	hang = -80,
	breathe = 3,
	walk = 13,
	fly = 24,
	lift = 86,
	rate = 1.9,
	calm = 0.17,
	-- They hang this far off the body at least, and lift this far at most.
	least = -4,
	most = 125,
})

Saplodocus.tail = table.freeze({
	up = -4,
	curl = 46,
	walkUp = 4,
	walkCurl = 34,
	airUp = 24,
	airCurl = 18,
	wiggle = 7,
	wiggleRate = 1.7,
	walkWiggle = 7,
	airWiggle = 8,
	rate = 3.2,
	calm = 0.45,
})

-- Bored: it turns to its player and taps a foot as the smaller plants do,
-- but has a big yawn instead of smacking its lips (Wylie).
Saplodocus.bored = table.freeze({
	after = 5,
	stop = 4.2,
	turnSeconds = 0.45,
	tapFrom = 0.4,
	tapUntil = 3.9,
	tapRate = 3,
	tapLift = 32,
	smacks = table.freeze({}),
	smackSeconds = 0.32,
	smackWide = 26,
	headUp = 4,
	headTilt = 7,
	-- The yawn: a breath in, wide open, then shut.
	yawnFrom = 0.7,
	yawnWide = 1.75,
	yawnHold = 2.75,
	yawnShut = 3.25,
	-- The eyes rise on top of the head this many times faster than it opens.
	eyesFirst = 2.6,
	-- How far clear of the bending petal they are while it is less than half open.
	eyesClear = 0.24,
	eyesClearBy = 0.06,
	eyesClearUntil = 0.44,
	eyesClearFade = 0.3,
	-- How far the head goes back, up and tips.
	back = 0.75,
	up = 0.3,
	tip = 26,
})

return table.freeze(Saplodocus)
