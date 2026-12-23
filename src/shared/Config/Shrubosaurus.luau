--[[
	Shrubosaurus (level 4) in the game (build 33): its imported model and how
	it moves. The motion is Rules/ShrubosaurusMotion, on top of the Seedling's
	(Rules/SeedlingMotion); bone places are in Config/ShrubosaurusModel.

	Distances are in the model's own units, times in seconds, angles in
	degrees. Settings that Config/Seedling has too are explained there.
]]

local Shrubosaurus = {}

-- Imported from models/plants/Shrubosaurus.glb into ServerStorage under this
-- name. Without it, level 4 keeps the placeholder look.
Shrubosaurus.model = "Shrubosaurus"
Shrubosaurus.bonePrefix = "Bone"
Shrubosaurus.topBone = "Neck12"
-- Bones that move nothing themselves, which Studio leaves out.
Shrubosaurus.unskinned = table.freeze({})
Shrubosaurus.levels = table.freeze({ 4 })
-- Hidden until the client shows them: the skirt in the old flower's colours,
-- which fades out as it grows out of a Saplodocus.
Shrubosaurus.wakeOnly = table.freeze({ "Young" })
Shrubosaurus.lineEnding = "Line"

Shrubosaurus.anchors = table.freeze({
	PlantHead = table.freeze({ bone = "Head", size = 1.7 }),
	PlantPot = table.freeze({ bone = "Pot", size = 1.5 }),
})
Shrubosaurus.points = table.freeze({
	Head = table.freeze({ anchor = "PlantHead", at = { 0, 1.0, -0.5 } }),
	Jaw = table.freeze({ anchor = "PlantHead", at = { 0, -0.7, -1.3 } }),
	Back = table.freeze({ anchor = "PlantPot", at = { 0, 1.7, 0.9 } }),
	Tail = table.freeze({ anchor = "PlantPot", at = { 0, 1.2, 2.2 } }),
	Hands = table.freeze({ anchor = "PlantPot", at = { 1.7, 2.2, -0.9 } }),
	Feet = table.freeze({ anchor = "PlantPot", at = { 0, -1, 0 } }),
})
Shrubosaurus.footSearch = 1
Shrubosaurus.footRate = 18
Shrubosaurus.terrainLift = 0.25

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
	after = 5,
	turnSeconds = 0.45,
	-- Each small mouth's yawn has the Saplodocus's yawn sound (Wylie), started
	-- just after the yawn does. When is a guess, like Saplodocus's.
	sound = "yawn",
	soundsAt = table.freeze({ 0.65, 3.35 }),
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

-- Growing out of a Saplodocus (Wylie: its head peels open backwards and
-- becomes the skirt). The new look takes over (Config/Evolution.byLevel) with
-- its skirt shut round the new head like the old flower. Times are seconds
-- after that. The `...Start` numbers are shares of the
-- full size.
Shrubosaurus.grow = table.freeze({
	stop = 4.15,
	-- The petals peel open from their tips, fold right back, and slide down
	-- the neck to the hips.
	cup = table.freeze({ 0, 8, 38, 72, 88, 94, 97, 97, 92, 70, 30 }),
	peelFrom = 0.05,
	peelUntil = 1.5,
	-- The tips go first: how much later the foot of a petal follows, and how
	-- far the tips curl back on the way.
	peelLate = 0.55,
	peelCurl = 62,
	slideFrom = 1,
	slideUntil = 2.1,
	-- Where on the neck they start (1 is its top).
	slideTop = 0.93,
	petalStart = 1.08,
	-- They swing up as they reach the hips, and flop.
	flop = 32,
	-- From the old flower's colours to the skirt's orange.
	colourFrom = 0.3,
	colourUntil = 1.95,
	-- The new head comes up out of the middle, roars at the sky, and looks
	-- ahead.
	tip = 84,
	headUp = 2.6,
	lookFrom = 1.15,
	lookUntil = 2.2,
	eyesFrom = 1.1,
	roarFrom = 0.9,
	roarWide = 1.5,
	roarHold = 2.75,
	roarShut = 3.2,
	roar = 46,
	-- The arms grow into tentacles.
	armsStart = 0.5,
	armsFrom = 0.2,
	armsUntil = 1.95,
	-- They reach up as the skirt slides down past them: out and up.
	armsReach = table.freeze({ -1.1, 1.5 }),
	-- The two legs step forwards, and two more grow out behind them.
	stepFrom = 0.45,
	stepSeconds = 0.6,
	stepLift = 0.55,
	feetStart = table.freeze({ 0.95, 0.1 }),
	hindFrom = 0.6,
	hindUntil = 1.9,
	hindStart = 0.12,
	-- Each fin on the neck unfolds once the skirt has slid this far past it.
	finAfter = 0.05,
	finOver = 0.22,
	finFlat = 62,
	tremble = 1.1,
})

-- Growing up into a Bushiraptor, before the new look takes over: it crouches
-- a little (`sink`), its skirt lifts (degrees) and it shakes.
Shrubosaurus.leave = table.freeze({
	from = 0.2,
	eyesFrom = 0.3,
	sink = 0.2,
	lift = 6,
	tremble = 1.5,
})

return table.freeze(Shrubosaurus)
