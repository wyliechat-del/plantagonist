--[[
	The Seedling (level 1) in the game: its imported model, its starting
	animation, its bite and its walk (build 28). The motion itself is in
	Rules/SeedlingMotion; bone places are in Config/SeedlingModel.

	Distances are in the model's own units unless they say studs; one unit is
	`studsPerUnit` studs at character scale 1.
]]

local Seedling = {}

-- Imported from models/plants/Seedling.glb into ServerStorage under this
-- name. Without it, level 1 keeps the placeholder look.
Seedling.model = "Seedling"
-- Plants moved by bones (this look and Config/Budteryx) have this tag; bones
-- are named `bonePrefix` + name.
Seedling.tag = "BendyPlant"
Seedling.bonePrefix = "Bone"
-- The game finds how the import was turned and scaled from the two leg
-- roots and this bone, straight over their middle. All three must move part
-- of the mesh: Studio's import leaves out bones that don't, and `unskinned`
-- lists those.
Seedling.topBone = "Head"
Seedling.unskinned = table.freeze({})
-- The levels that use this model. The rest keep the placeholder look until
-- their own models are made.
Seedling.levels = table.freeze({ 1 })

-- Level 1 is character scale 0.6, so 1.42 makes the standing Seedling as
-- tall as the placeholder was (about 4.4 studs).
Seedling.studsPerUnit = 1.42
-- How far the legs hold the pot off the ground.
Seedling.stand = 0.80

-- Mesh parts that only show during the starting animation, and the parts
-- that show the black keyline (names ending in this).
Seedling.wakeOnly = table.freeze({ "PotWhole", "Shards" })
Seedling.lineEnding = "Line"

-- Parts you can't see, for power up markers and the bee sting: `at` is from
-- the bone, `size` across. No part may be called Head: the character's own
-- head is, and Studio warns about two.
Seedling.anchors = table.freeze({
	PlantHead = table.freeze({ bone = "Head", size = 1.5 }),
	PlantPot = table.freeze({ bone = "Pot", size = 1.5 }),
})
-- Where power ups show, from the anchor.
Seedling.points = table.freeze({
	Head = table.freeze({ anchor = "PlantHead", at = { 0, 0.85, 0 } }),
	Jaw = table.freeze({ anchor = "PlantHead", at = { 0, -0.15, -1.3 } }),
	Back = table.freeze({ anchor = "PlantPot", at = { 0, 1.2, 1.1 } }),
	Tail = table.freeze({ anchor = "PlantPot", at = { 0, 0.5, 1.0 } }),
	Hands = table.freeze({ anchor = "PlantPot", at = { 1.2, 1.7, 0 } }),
	Feet = table.freeze({ anchor = "PlantPot", at = { 0, -0.5, 0 } }),
})

-- The starting animation: the pot wakes, its bottom breaks, the legs lift
-- it, it roars. Times are seconds from its start.
Seedling.wake = table.freeze({
	blink = 0.8,
	brace = 1.95,
	shatter = 2.45,
	land = 3.0,
	inhale = 3.75,
	roar = 4.45,
	snap = 5.75,
	stop = 7.2,
	-- Broken pieces fade out over the last `shardFade` of `shardSeconds`.
	shardSeconds = 2,
	shardFade = 0.6,
	-- The whole of it plays the first time a player joins. After being
	-- eaten or becoming a tree only the part from `shortFrom` to `shortStop`
	-- plays: the pot shakes, breaks and the legs land (Wylie, build 28).
	shortFrom = 1.45,
	shortStop = 3.1,
	-- The player is held still until `free`, when the legs are down. Moving
	-- or biting after that ends the animation (eased over `easeSeconds`).
	free = 3.0,
	easeSeconds = 0.25,
	-- The pottery smash (Sounds.ids.start) plays this long before the pot
	-- breaks (build 29A, Wylie: 1 s earlier). Raise it if it is heard late.
	-- The short animation starts early enough to fit it.
	smashLead = 1,
	-- The roar (Sounds.ids.seedlingRoar) plays this long before the mouth
	-- opens (build 29A, Wylie: 0.5 s earlier), and fades out over `roarFade` once the mouth snaps shut or the
	-- player moves.
	roarLead = 0.5,
	roarFade = 0.2,
	-- It waits up to this long for the model to load before it starts.
	loadSeconds = 6,
})

-- The bite, in seconds from the click: the mouth is wide open by `open`,
-- the neck is all the way out by `out`, the jaws start to close at
-- `shutFrom` and are shut at `shut`; after `grip` the neck springs back,
-- home at `back` and still at `stop`.
Seedling.bite = table.freeze({
	open = 0.09,
	out = 0.13,
	shutFrom = 0.14,
	shut = 0.18,
	grip = 0.05,
	back = 0.42,
	stop = 0.6,
	-- Jaw at its widest, in degrees (the roar is 66).
	wide = 78,
	-- How far in front of the head's middle the mouth bites, and how far
	-- into the target (a share of its size).
	jaws = 0.95,
	sink = 0.6,
	-- The neck reaches from this far over the soil, at least `shortest`
	-- and at most `longest`; the head stays `lowest` off the ground.
	-- `longest` covers the front of its melee power ups (Bite.meleeArea).
	fromHeight = 0.5,
	shortest = 1.6,
	longest = 17.5,
	lowest = 0.75,
	maxPitch = 55,
})

-- Walking and running. Speeds are in units a second (a Seedling's own
-- walking pace in the game is about 20).
Seedling.gait = table.freeze({
	still = 0.6,
	walkSpeed = 2.6,
	runSpeed = 14,
	-- How far a foot reaches forwards and back, and the share of each step
	-- it is on the ground when running (walking is half).
	walkReach = 0.52,
	runReach = 0.85,
	runPlanted = 0.36,
	-- The most steps a second each leg takes; past this the feet slide.
	maxSteps = 3.9,
	startSeconds = 0.18,
	airSeconds = 0.12,
	landSeconds = 0.12,
	flapRate = 9.8,
	-- Off the ground: the feet are this far over it.
	airGap = 0.5,
	-- The loose parts feel this share of the plant's own movement, up to
	-- `dragMax` units a second.
	drag = 0.3,
	dragMax = 6,
})

-- Flying with the bat power up (build 29B, Wylie): the leaves flap as wings,
-- the legs drag behind in the glide, then run just over the ground until it
-- lands. Speeds and distances are in units.
Seedling.flight = table.freeze({
	-- Wing beats a second, how far they swing (degrees each way), how much
	-- longer the leaves get, and how far the pot bobs on each beat.
	beats = 2.8,
	beat = 44,
	wingStretch = 0.12,
	beatBob = 0.13,
	-- Sinking faster than `glideSink` for `glideAfter` seconds is a glide (4
	-- studs a second, like the flap sound: Sounds.air.glideSink).
	glideSink = 4.7,
	glideAfter = 0.12,
	easeSeconds = 0.3,
	-- The legs in the glide: how far behind and how high the feet are, and
	-- how fast they wave.
	trailBack = 1.6,
	trailHeight = 0.75,
	trailRate = 7,
	-- The legs run once the feet are this far over the ground: the glide
	-- takes about 0.6 seconds from there. At least `runSteps` steps a second
	-- each.
	runHeight = 5.6,
	runEase = 0.18,
	runSteps = 3.2,
	-- How the pot leans, in degrees (forwards is less than 0).
	flapLean = -14,
	glideLean = -16,
	runLean = 4,
	-- A flight not off the ground in `leaveWithin` seconds didn't happen;
	-- `longest` seconds is longer than any flight.
	leaveWithin = 1,
	longest = 25,
})

-- Bored (build 29, Wylie): after `after` seconds without moving, jumping or
-- attacking, the plant turns to its player's camera (over `turnSeconds`),
-- taps its foot and smacks its lips, for `stop` seconds. Still not moving,
-- it does it again `after` seconds later.
Seedling.bored = table.freeze({
	after = 5,
	stop = 3.2,
	turnSeconds = 0.45,
	-- Foot taps: from and until (seconds), taps a second, and how far the
	-- toes lift, in degrees.
	tapFrom = 0.4,
	tapUntil = 2.9,
	tapRate = 3,
	tapLift = 32,
	-- When each smack opens, how long it takes to shut and how wide it is.
	-- The sound (Sounds.ids.lipSmack) starts at `soundAt` (build 30, Wylie:
	-- 0.3 s earlier).
	smacks = table.freeze({ 0.9, 1.35, 1.8 }),
	smackSeconds = 0.32,
	smackWide = 26,
	sound = "lipSmack",
	soundAt = 0.6,
	-- Head up at the camera, and tipped to one side.
	headUp = 9,
	headTilt = 10,
})

-- The feet stand on the surface found under the plant, at most this far
-- (units) from where its size says the ground should be, and move there at
-- this rate (higher is quicker).
Seedling.footSearch = 1
Seedling.footRate = 18
-- On terrain they stand this many studs over it, so grass blades, its bumps
-- and the thin mud stains on it don't cover them.
Seedling.terrainLift = 0.25

-- Springs are worked out in steps no longer than this (seconds).
Seedling.springStep = 1 / 120
-- Plants further than `fullWithin` studs from the camera move every
-- `farEvery` frames; past `freezeBeyond` they stand still.
Seedling.fullWithin = 70
Seedling.farEvery = 3
Seedling.freezeBeyond = 220

return table.freeze(Seedling)
