--[[
	Budteryx (level 2) in the game (build 30): its imported model and how it
	moves. The motion is Rules/BudteryxMotion, on top of the Seedling's
	(Rules/SeedlingMotion); bone places are in Config/BudteryxModel.

	Distances are in the model's own units, times in seconds, angles in
	degrees. Settings that Config/Seedling has too are explained there.
]]

local Budteryx = {}

-- Imported from models/plants/Budteryx.glb into ServerStorage under this
-- name. Without it, level 2 keeps the placeholder look.
Budteryx.model = "Budteryx"
Budteryx.bonePrefix = "Bone"
-- The head bone moves nothing itself (the petals do), so Studio leaves it
-- out when it imports the model. The top of the neck measures it instead.
Budteryx.topBone = "Neck12"
Budteryx.unskinned = table.freeze({ "Head" })
Budteryx.levels = table.freeze({ 2 })
-- Level 2 is character scale 0.8, so this makes it as tall standing as the
-- placeholder was (about 5.9 studs).
Budteryx.studsPerUnit = 1.1
-- Hidden until the client shows it: the inner mouth.
Budteryx.wakeOnly = table.freeze({ "Mouth" })
Budteryx.lineEnding = "Line"

Budteryx.anchors = table.freeze({
	PlantHead = table.freeze({ bone = "Head", size = 1.7 }),
	PlantPot = table.freeze({ bone = "Pot", size = 1.5 }),
})
Budteryx.points = table.freeze({
	Head = table.freeze({ anchor = "PlantHead", at = { 0, 1.35, -0.7 } }),
	Jaw = table.freeze({ anchor = "PlantHead", at = { 0, -0.75, -1.4 } }),
	Back = table.freeze({ anchor = "PlantPot", at = { 0, 1.2, 1.2 } }),
	Tail = table.freeze({ anchor = "PlantPot", at = { 0, 0.7, 1.3 } }),
	Hands = table.freeze({ anchor = "PlantPot", at = { 1.3, 1.7, 0 } }),
	Feet = table.freeze({ anchor = "PlantPot", at = { 0, -0.7, 0 } }),
})
Budteryx.footSearch = 1
Budteryx.footRate = 18
Budteryx.terrainLift = 0.25

-- How far the legs hold the body up from where it rests in the model.
Budteryx.stand = 1.75

Budteryx.gait = table.freeze({
	still = 0.6,
	walkSpeed = 4,
	runSpeed = 16,
	walkReach = 0.95,
	runReach = 1.45,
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

Budteryx.flight = table.freeze({
	beats = 2.3,
	beat = 40,
	wingStretch = 0.12,
	beatBob = 0.2,
	glideSink = 4.7,
	glideAfter = 0.12,
	easeSeconds = 0.3,
	trailBack = 2.9,
	trailHeight = 1.2,
	trailRate = 6,
	runHeight = 5.6,
	runEase = 0.18,
	runSteps = 2.8,
	flapLean = -16,
	glideLean = -18,
	runLean = 4,
	leaveWithin = 1,
	longest = 25,
})

-- The bite: the petals burst open, the mouth shoots out of them on its own
-- stalk, snaps shut, and it all springs back.
Budteryx.bite = table.freeze({
	open = 0.12,
	out = 0.2,
	shutFrom = 0.23,
	shut = 0.28,
	grip = 0.07,
	back = 0.6,
	stop = 0.85,
	wide = 74,
	jaws = 0.68,
	sink = 0.6,
	fromHeight = 0.5,
	shortest = 1.9,
	longest = 16,
	lowest = 0.75,
	maxPitch = 55,
	-- The mouth's stalk covers this share of the reach, between these
	-- lengths; the neck does the rest, at least `neckLeast`.
	stalkShare = 0.45,
	stalkLeast = 0.8,
	stalkMost = 6,
	neckLeast = 1.6,
	-- The petals start this long after the click, one after another.
	petalLate = 0.012,
	-- The stalk slides out from `stalkFrom` and is back in by `stalkIn`.
	stalkFrom = 0.05,
	stalkIn = 0.5,
	-- How far the body leans into it, in degrees.
	lunge = 9,
})

-- The eyes and the inner mouth are swapped when the petals are this far
-- open (0 shut, 1 open).
Budteryx.eyesUntil = 0.22
Budteryx.mouthFrom = 0.04

-- The two flaps that meet in a smile inside the shut petals, so nobody sees
-- into the head (build 31, Wylie). They swing back by `swing` degrees and are
-- gone once the petals are `openBy` open, or after `seconds` when it gets
-- bored, so its teeth show.
Budteryx.flaps = table.freeze({
	swing = 55,
	openBy = 0.12,
	seconds = 0.25,
})

-- Petal tips: how far they flop, how fast, and how much the head's own
-- movement throws them.
Budteryx.tips = table.freeze({
	flop = 9,
	rate = 2.6,
	throw = 5,
	most = 34,
	walk = 9,
})

-- The tail: how high it points at the body and how much it turns up along
-- its length, standing, walking and in the air (up, as the head goes
-- forward), and how far and fast its leaf wiggles.
Budteryx.tail = table.freeze({
	up = -8,
	curl = 52,
	walkUp = 2,
	walkCurl = 40,
	airUp = 34,
	airCurl = 30,
	wiggle = 13,
	wiggleRate = 2.1,
	walkWiggle = 34,
	airWiggle = 9,
})

-- In the air: where the head goes (over the neck's foot: up, and forwards as
-- less than 0), how it is tipped, and how much bigger the arms get in
-- flight.
Budteryx.air = table.freeze({
	headUp = 0.95,
	headForward = -2.35,
	headTip = 2,
	jumpLean = -13,
	wings = 1.5,
})

-- Bored (Wylie: the same as the Seedling's, with the lips opening a little on
-- each smack).
Budteryx.bored = table.freeze({
	after = 5,
	stop = 3.2,
	turnSeconds = 0.45,
	tapFrom = 0.4,
	tapUntil = 2.9,
	tapRate = 3,
	tapLift = 32,
	smacks = table.freeze({ 0.9, 1.35, 1.8 }),
	smackSeconds = 0.32,
	smackWide = 26,
	sound = "lipSmack",
	soundAt = 0.6,
	headUp = 9,
	headTilt = 10,
	-- How far each row of a petal opens on a smack, from its foot to its tip
	-- (0 shut, 1 as in a bite) and how far the inner mouth opens behind
	-- them. `jawShut` is the shut jaw's angle.
	lips = table.freeze({ 0, 0.02, 0.13, 0.22, 0.2 }),
	jawWide = 14,
	-- The inner mouth moves this far forward and up, so it covers the backs of
	-- the eyeballs inside the head (build 31A, Wylie).
	mouthOut = 0.4,
	mouthUp = 0.08,
	jawShut = 3,
})

-- Growing out of a Seedling (Config/Evolution), in seconds after the new
-- look appears. The `...Start` numbers are shares of the full size.
Budteryx.grow = table.freeze({
	limbsFrom = 0.1,
	limbsUntil = 1.1,
	limbsStart = 0.45,
	legsStart = 0.55,
	neckStart = 0.75,
	tailFrom = 0.5,
	tailUntil = 1.3,
	tailStart = 0.06,
	petalsFrom = 0.15,
	petalsUntil = 1,
	petalStart = 0.32,
	gape = 40,
	closeFrom = 0.85,
	closeUntil = 1.35,
	eyesFrom = 1.4,
	stop = 1.9,
})

-- How the pot shards and the hanging roots swing, in degrees.
Budteryx.swing = table.freeze({
	shards = 9,
	roots = 12,
})

return table.freeze(Budteryx)
