--[[
	Creature spawning and movement. Which creatures exist and what they give
	is in `Config/PowerUps.luau` and `Config/Rings.luau`.
]]

local Creatures = {}

-- How many creatures each territory keeps alive at once.
Creatures.capPerTerritory = 18
-- Each territory always has at least one of each of its own creatures
-- (Wylie, build 26I): a spawn check first spawns any that has none there,
-- removing one of the territory's most common creature to make room
-- when it is full.
Creatures.atLeastOneEach = true

-- Seconds between spawn checks.
Creatures.spawnEverySeconds = 2

-- Movement in studs per second. Catching creatures shouldn't be the
-- challenge, so they are much slower than every plant (a Rex runs at 6).
Creatures.wanderSpeed = 2
-- Creatures that wander slower (or faster) than `wanderSpeed`: times it, by id.
-- Bats drift slowly out of the cave they spawn in.
Creatures.wanderSpeedShare = table.freeze({
	bat = 0.4,
	-- The bull ant walks a bit faster than the spider (Wylie, build 26J);
	-- its walk was drawn for 2.5 studs a second (BullAntMoves.walkSpeed).
	bullAnt = 1.25,
})
-- A creature only dodges at the last moment: when a plant comes within
-- `dodgeDistance` studs it runs at `dodgeSpeed` for `dodgeSeconds`,
-- then can't dodge again for `dodgeCooldown` seconds.
Creatures.dodgeDistance = 6
Creatures.dodgeSpeed = 6
-- A fright starts with a little jump: this high (studs), over this long.
Creatures.frightHopHeight = 2
Creatures.frightHopSeconds = 0.4
Creatures.dodgeSeconds = 1.875
Creatures.dodgeCooldown = 2
-- Creatures that fly in a circle after the fright hop instead of running
-- straight: one full circle over `seconds` (at `dodgeSpeed`), then the
-- dodge ends. Wylie: bees, 3 s (build 25C: twice as wide as 1.5 s, same speed).
Creatures.fleeCircle = table.freeze({
	bee = table.freeze({ seconds = 3 }),
})
-- Creatures that hide instead of running: after the fright hop they stay
-- put for `seconds` (Wylie: the snail shakes in its shell for 2.5 s, then
-- takes 0.5 s to come back out; SnailModel.shakeSeconds + outSeconds).
-- They can still be eaten while they hide.
Creatures.frightHide = table.freeze({
	snail = table.freeze({ seconds = 3 }),
})
-- Creatures that fly up when frightened instead of hopping (Wylie: the
-- wasp, build 25E). The flee lasts `seconds` (the length of the preview's
-- flee clip, WaspModel's flee moves): it runs away as usual while it
-- climbs `height` studs by `upShare` of the flee, holds, and comes back
-- down from `downShare`. If its way is blocked it stops running but
-- finishes the flee. With `faceThreat` it keeps facing the plant that
-- scared it the whole time, so it flies away backwards (Wylie, build 25F).
Creatures.fleeRise = table.freeze({
	wasp = table.freeze({
		seconds = 2.4,
		height = 4,
		upShare = 0.15,
		downShare = 0.85,
		faceThreat = true,
	}),
})
-- Creatures that coil up where they are when frightened, with no hop
-- (Wylie: the snake, build 25G; the jump into the coil is in the model's
-- flee, Config/SnakeMoves). They stay put for `seconds` (the preview's
-- flee clip, SnakeModel.fleeSeconds) and, with `faceThreat`, turn to face
-- the plant that scared them. They can still be eaten while coiled.
-- The mantis (build 26E) stops the same way and prays where it stands
-- for MantisMoves.fleeSeconds. The bull ant (build 26J) stands facing the
-- plant and snaps its mandibles for BullAntMoves.fleeSeconds. The skunk
-- (build 26O) turns its tail to the plant (`faceAway`) and sprays for
-- SkunkMoves.fleeSeconds.
Creatures.frightCoil = table.freeze({
	snake = table.freeze({ seconds = 3, faceThreat = true }),
	mantis = table.freeze({ seconds = 3 }),
	bullAnt = table.freeze({ seconds = 3, faceThreat = true }),
	skunk = table.freeze({ seconds = 3, faceThreat = true, faceAway = true }),
})
-- Creatures that squirt and fly away when frightened (Wylie, build 26P:
-- the bombardier beetle). It turns its rear to the plant (as the skunk)
-- and stays put while it squirts, then flies straight away from the plant
-- and lands, by the shares, height and distance in its moves' `flight`
-- (Config/BombardierBeetleMoves), for its moves' `fleeSeconds`. If its way
-- is blocked it stops going forward but finishes the flee.
Creatures.frightFly = table.freeze({
	bombardierBeetle = true,
})
-- Creatures that run straight away from the plant when frightened,
-- without the server's hop, at `dodgeSpeed` for the model's flee
-- (Wylie, build 26K: the centipede; its jump is in the model's moves,
-- CentipedeMoves.fleeSeconds long, drawn for this speed).
Creatures.runAway = table.freeze({
	centipede = true,
})
-- Creatures that spawn in the hiding grass (Map.HidingGrass) of their own
-- quarter where they can (Wylie, build 25G: snakes in the River
-- quarter's grass patches). A spot up to `edgeMargin` studs outside a
-- circle counts; after `tries` misses they spawn anywhere as usual.
-- Visitors from other quarters spawn by the normal rules.
Creatures.grassSpawn = table.freeze({
	snake = table.freeze({ edgeMargin = 4, tries = 30 }),
})
-- Creatures that stay on the ground instead of bobbing as they go.
Creatures.grounded = table.freeze({
	centipede = true,
	snail = true,
	snake = true,
	toad = true,
	mantis = true,
	bullAnt = true,
	eel = true,
	blowfish = true,
	stickInsect = true,
	skunk = true,
	bombardierBeetle = true,
})
-- Creatures that move in hops (Wylie, build 26D: the toad): forward only
-- while in the air, with a sit after every few hops; frightened, they
-- leap straight away from the plant. Timings and distances are in
-- Config/ToadMoves (from the previews); the client draws the hops.
Creatures.hopper = table.freeze({
	toad = true,
})
-- Creatures that flee with a leap and a fast swim (Wylie, build 26G: the
-- eel): straight away from the plant, at the speeds in Config/EelMoves
-- (the client draws the arch). The flee may leave the water; afterwards
-- the eel wriggles back (Config/EelModel).
Creatures.leapSwim = table.freeze({
	eel = true,
})
-- Creatures that swim under and over the water and puff up into a
-- bouncing ball when frightened (Wylie, build 26I: the blowfish; timings
-- and heights in Config/BlowfishModel and BlowfishMoves). A bounce may
-- land one on the bank; it wriggles back to the water as the eel does.
Creatures.puffer = table.freeze({
	blowfish = true,
})
-- Creatures with a clockwork walk (Wylie, build 26F: the mantis): one leg
-- at a time, the body moving forward only during each step (much slower
-- than `wanderSpeed`, so the feet don't slide). The steps come from the
-- preview, Config/MantisMoves; the client draws the legs.
Creatures.clockwork = table.freeze({
	mantis = true,
	-- Build 26M (Wylie): the stick insect walks one slow tripod cycle, then
	-- stops to look left and right (Config/StickInsectMoves).
	stickInsect = true,
})
-- Creatures that back away from the plant when frightened, facing it, at
-- the distances in their moves' `fleeTravel` (Wylie, build 26M: the stick
-- insect rears up and backs off on its back four legs), with no hop.
Creatures.backAway = table.freeze({
	stickInsect = true,
})
-- Creatures won't walk up anything steeper than this many studs per step,
-- so they go round hills instead of through them.
Creatures.maxClimb = 1.5
-- Where creatures spawn: share in their own territory, in the two
-- neighbouring territories, and in the opposite one.
Creatures.spawnMix = table.freeze({ native = 0.7, neighbour = 0.2, opposite = 0.1 })
-- Creatures that never visit other quarters (build 26C, Wylie): blowfish
-- stay in the river, eels in the river and the marsh (Map.CreatureAreas).
Creatures.stayHome = table.freeze({
	blowfish = true,
	eel = true,
})
-- A wandering creature picks a new spot within this distance.
Creatures.wanderRadius = 30
-- Tries at finding a wander spot in the creature's own area (river, marsh
-- or land; see `Config/Map.luau` CreatureAreas) before settling for any.
Creatures.areaTargetTries = 6

-- Body size in studs by creature size.
Creatures.bodySize = table.freeze({ Small = 1.5, Medium = 2.5, Large = 3.5 })

-- Flies in the conservatory and field.
Creatures.flies = table.freeze({
	cap = 25,
	speed = 3,
	size = 0.8,
	hoverHeight = 3,
})

-- Cows in the Grassland drop cow poo as they wander.
Creatures.cows = table.freeze({
	count = 4,
	speed = 3,
	pooEverySeconds = 25,
	pooCap = 12,
	-- Plants of this level or bigger can pick up a cow with a bite, chew on
	-- it for `holdSeconds` and toss it. No rings, just fun.
	pickUpLevel = 5,
	holdSeconds = 1,
	-- How high above the plant's root the cow is held, per unit of plant scale.
	holdHeight = 4,
	-- Toss speed in studs per second (forward and up), and the fall speed gain.
	tossSpeed = 35,
	tossUpSpeed = 30,
	tossGravity = 120,
	-- The cow's hit block (studs: wide, tall, long), and half its height so
	-- it stands on the ground. 1.5 times the old 3 x 3.5 x 6 (build 26U),
	-- with the model (CowModel.scale 1.5).
	blockSize = table.freeze({ 4.5, 5.25, 9 }),
	standHeight = 2.625,
	-- Poo drops this many studs behind the cow's back end (Wylie, build
	-- 26T; it used to drop under its middle).
	pooBehind = 1,
	-- In a pen (build 26Q, Wylie): walk straight `walkSeconds`, stop
	-- `pauseSeconds` (tail swoosh, ears wiggle), walk on. Within
	-- `fenceMargin` studs of the fence it turns `turnMin` to `turnMax`
	-- degrees back into the pen, in place at `turnSpeed` degrees a second
	-- (my pick). `turnInto`: how much the new heading must point into the
	-- pen (0 is along the fence, 1 straight at its middle). See Rules/Cows.
	walkSeconds = 3,
	pauseSeconds = 3,
	fenceMargin = 6.5,
	turnMin = 60,
	turnMax = 90,
	turnSpeed = 120,
	turnInto = 0.2,
	-- A cow tossed out of the pens walks straight home to the pen it was
	-- tossed from, without stopping (Wylie), round the hay bale rows, the
	-- shed, the pens and the safe field, keeping `avoidMargin` studs off
	-- them (corners `cornerGap` further out). It walks to `gateApproach`
	-- studs outside its pen's gate, pushes the gate open (it swings into
	-- the pen) as its nose gets within `gateTouch` studs of the gate,
	-- walks through to `gateInside` studs inside, and the gate shuts behind
	-- it once its back end is `gateClear` studs past the gate (see
	-- Map.Grassland.penFence for the swing and the sounds).
	avoidMargin = 5.5,
	cornerGap = 1,
	gateApproach = 8,
	gateTouch = 3.5,
	gateInside = 12,
	gateClear = 3.5,
	-- Half the cow's length, from its middle to its nose or tail (26U).
	halfLength = 4.5,
	-- The game turns a held cow upside down (Wylie) about its length.
	-- A tossed cow lands sitting on its backside (Wylie, build 27I), tipped
	-- back `sitDegrees`, for `sitSeconds`, then tips forward onto its
	-- hooves over `standSeconds`. Over the last `sitBlend` seconds of the
	-- fall it turns from its tumble to the sit. `sitPoints` are the parts
	-- that can touch the ground, { studs forward of its middle, studs
	-- above its hooves }: rump, back hooves (back edge), front hooves.
	sitDegrees = 75,
	sitSeconds = 0.5,
	standSeconds = 0.4,
	sitBlend = 0.2,
	sitPoints = table.freeze({
		table.freeze({ -3.05, 1.9 }),
		table.freeze({ -2.5, 0 }),
		table.freeze({ 2, 0 }),
	}),
})

-- Chameleons (Wylie, build 26N) never move: each sits on a perch from
-- MapBuilder.chameleonPerches. Wylie's spots: their own cacti in the
-- desert (`cactusKinds`: 2 tall, 2 short, 1 ball, at `cactusSpots`
-- spread out over the open desert), on top of the ball one and
-- clinging to the trunk's side on the others; on the flattest spot of the
-- `perchCounts.rock` Second Rise boulders standing furthest out of the
-- ground; on each forest log (`logSpots`); on the cow pen fences' top rails
-- (`fencePerPen`: 2 on the first pen, 1 on the other); on the side of
-- `perchCounts.lamp` of the River path's lamp posts.
Creatures.chameleon = table.freeze({
	cactusKinds = table.freeze({ "Tall", "Short", "Tall", "Short", "Ball" }),
	-- Where each of those cacti stands (x, z), fixed so the spot map is
	-- exact (build 26N-4; the spread picked in 26N-3, 30 studs from the
	-- map edge, the quarter's edges and the safe field).
	cactusSpots = table.freeze({
		table.freeze({ 32, -318 }),
		table.freeze({ 320, -30 }),
		table.freeze({ 272, -270 }),
		table.freeze({ 96, -62 }),
		table.freeze({ 160, -190 }),
	}),
	perchCounts = table.freeze({ rock = 3, lamp = 2 }),
	fencePerPen = table.freeze({ 2, 1 }),
	-- Where on each forest log (Map.Forest.logs order): "top" of the log,
	-- `logAlong` of the way from its middle (0) to its ends (-1 the bottom
	-- end, 1 the top end), clear of the branches; "lowBranch" on top of
	-- its first low branch, `logBranchShare` of the way out; "fallenTop"
	-- on the small broken off log lying past its top end, `fallenTopAlong`
	-- of the way from its wide end (clear of its branch). Wylie, 26N-4.
	logSpots = table.freeze({ "top", "lowBranch", "fallenTop", "top" }),
	logAlong = -0.5,
	logBranchShare = 0.55,
	fallenTopAlong = 0.65,
	-- Test mode (Wylie, build 26N): one chameleon on every spot in the
	-- series, labelled "Chameleon n/N", and none spawned the usual way; no
	-- bot plants. Off since build 26O (Wylie): chameleons spawn like the
	-- other creatures, each on a free perch in the quarter it spawns for
	-- (none spawns there when all its perches are taken).
	everyPerch = false,
	-- Test mode: seconds until an eaten chameleon's spot gets a new one.
	respawnSeconds = 10,
	-- Height (studs) up a tall cactus or a lamp post where it clings to the
	-- side, and how far out from the middle the ray that finds a lamp
	-- post's side starts. A tall cactus whose trunk isn't found is taken
	-- to be `trunkRadiusFallback` studs round.
	sideHeight = 5,
	sideRayStart = 6,
	trunkRadiusFallback = 0.95,
	-- Rays round a short or tall cactus to find its trunk's side.
	sideRays = 12,
	-- On a boulder: points under its feet and tail curl (studs across,
	-- studs forward; model space at scale 1) that must all be on the rock,
	-- no more than `rockFlatness` studs apart in height.
	footprint = table.freeze({
		table.freeze({ 0.35, 1.15 }),
		table.freeze({ -0.35, 1.15 }),
		table.freeze({ 0.35, -0.75 }),
		table.freeze({ -0.35, -0.75 }),
		table.freeze({ 0, -2.05 }),
		table.freeze({ 0, 2.3 }),
	}),
	rockFlatness = 0.6,
	-- Seconds it takes to turn on its perch to face the plant that scared it.
	turnSeconds = 0.3,
})

return table.freeze(Creatures)
