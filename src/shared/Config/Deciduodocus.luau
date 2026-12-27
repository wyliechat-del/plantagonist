--[[
	The Deciduodocus (level 7): the tree that a Snaposaurus Rex becomes when it
	takes root. How it looks, how it changes, how it stands and how it goes.
	Wylie approved the change and the end as films (2026-12-26); the times
	here are those of the films, in seconds. The motion is
	Rules/DeciduodocusMotion, the model's sizes are Config/DeciduodocusModel.
]]

local Deciduodocus = {}

Deciduodocus.name = "Deciduodocus"
-- The model that Wylie imports into ServerStorage.
Deciduodocus.model = "Deciduodocus"
Deciduodocus.bonePrefix = "Bone"
Deciduodocus.lineEnding = "Line"
Deciduodocus.topBone = "Trunk17_3"
-- Bones that move no mesh, which Studio leaves out: none.
Deciduodocus.unskinned = table.freeze({})
-- How tall it stands, in studs.
Deciduodocus.heightStuds = 60
-- Tags of the trees, and their folder.
Deciduodocus.tag = "DeciduodocusTree"

-- What the server does.
Deciduodocus.game = table.freeze({
	-- The player can respawn once the change is over. The tree stands for as
	-- long as its player stays with it, then this long.
	standSeconds = 120,
	-- Fruit that falls by itself: every so often, between min and max.
	fruitEverySeconds = 20,
	fruitMin = 2,
	fruitMax = 6,
	-- The Drop Fruit button: this many, this often.
	buttonFruit = 3,
	buttonSeconds = 5,
	-- Fruit falls from this high up, and lands this far from the trunk.
	fruitFrom = table.freeze({ 22, 40 }),
	fruitReach = table.freeze({ 14, 30 }),
	fruitTries = 12,
	-- A landing spot this much higher or lower than the tree's foot is no good.
	fruitRise = 12,
	-- At most this many of a tree's fruit lie about at once.
	fruitMost = 24,
	-- The rooted player respawns with this many fruit, of these kinds of
	-- power up only: a Seedling can't use a boost or a defence (Wylie, build
	-- 49).
	respawnFruit = 1,
	respawnKinds = table.freeze({ "melee", "range" }),
	-- Trees can't root closer than this to another tree.
	minTreeSpacing = 30,
	-- Where there is no room for a tree (MapRules.treeRoom): its middle must be
	-- `margin` studs clear of bridges, tree platforms, the river, tunnels, the
	-- cave, ramps, the potting shed and hollow logs, `bridgeEnds` more past the
	-- ends of a bridge, and `gateway` from a gate or a way out of the field.
	room = table.freeze({ margin = 12, bridgeEnds = 6, gateway = 20 }),
	-- What plants bump into: the trunk, from the ground up.
	trunkRadius = 6,
	trunkHeight = 38,
	labelHeight = 64,
})

-- The change, from level 6. Each is { from, to }.
Deciduodocus.change = table.freeze({
	seconds = 13.4,
	rear = { 0.5, 2.7 }, -- the tail goes down and the head up
	front = { 1.9, 4.7 }, -- bark comes up the body
	twist = { 2.6, 5.8 }, -- the legs and the tail wind half a turn
	jaw = { 0.6, 1.6 },
	ribs = { 3.8, 6.2 }, -- the ribs open into branches
	roots = { 3.2, 6.0 },
	crown = { 4.7, 6.9 },
	over = { 5.0, 6.9 }, -- the crown grows over the old antlers
	leaves = { 6.2, 8.2 },
	drop = { 7.2, 8.9 }, -- the flower's petals come down round the roots
	arms = { 6.0, 6.9 },
	wrap = { 6.9, 9.3 }, -- the vines wind on
	lose = { 8.9, 9.6 }, -- and lose their mouths
	heart = { 9.7, 10.3 },
	lit = { 10.1, 11.2 }, -- light runs up the cracks to the eyes
	fall = { 11.5, 12.15 }, -- the first fruit
	-- When its own skull and antlers take over from the Snaposaurus's.
	swap = 2.9,
	-- How big the Snaposaurus is before and after, in the tree's units.
	small = 0.556,
	big = 0.95,
	-- The head: { time, radians }. The last is DeciduodocusModel.bow.
	nod = { { 0, 0 }, { 0.8, -0.10 }, { 2.2, 0.28 }, { 2.9, 0.12 } },
	bowAt = 3.85,
	frontKeys = { { 1.9, -2 }, { 3.0, 6.2 }, { 3.9, 10.6 }, { 4.7, 15.5 } },
	-- How many times a second the Snaposaurus's size is changed.
	sizeSteps = 24,
	-- How thick its arms are at size 1.
	armRadius = { 0.13, 0.13, 0.16, 0.16 },
})

-- The end. Each is { from, to }.
Deciduodocus.vanish = table.freeze({
	seconds = 13.4,
	red = { 0.7, 1.7 }, -- the heart
	white = { 1.9, 2.8 },
	dusk = { 0.7, 3.0 }, -- it gets dark round the tree
	dawn = { 12.3, 13.4 },
	lit = { 2.5, 3.5 }, -- the light in the cracks turns white
	vines = { 3.1, 4.4 }, -- white, like the next ones
	leaves = { 3.4, 5.0 },
	petals = { 3.8, 5.2 },
	wood = { 6.2, 8.4 },
	fly = { 4.9, 8.4 }, -- white leaves blow away
	spin = { 5.2, 10.0 }, -- the trunk spins thinner
	vinesGone = { 6.0, 7.6 },
	eyesGone = { 6.2, 7.4 },
	gone = { 8.3, 10.7 }, -- it turns to glitter from the ground up
	heartGone = { 9.0, 9.9 },
	lift = 0.10, -- it grows this much taller as it thins
})

-- The camera of the player who took root: { time, value } keys, in the
-- tree's units and degrees round it (0 in front, 90 its right).
Deciduodocus.camera = table.freeze({
	fov = 28,
	azimuth = {
		{ 0, 56 },
		{ 0.8, 54 },
		{ 3.2, 26 },
		{ 6, 10 },
		{ 8.5, -6 },
		{ 10.6, 6 },
		{ 13, 10 },
	},
	elevation = { { 0, 9 }, { 2.8, 4 }, { 6, 5 }, { 8, 6 } },
	distance = {
		{ 0, 27 },
		{ 0.6, 27 },
		{ 2.6, 43 },
		{ 4.2, 40 },
		{ 5.8, 41 },
		{ 7.6, 52 },
		{ 9.6, 51 },
		{ 10.6, 45 },
		{ 11.4, 47 },
		{ 12.2, 51 },
	},
	-- What it looks at: up the middle, and how much of the way to the face.
	up = { { 0, 3.6 }, { 1, 3.8 }, { 2.7, 6.6 }, { 6, 6.9 }, { 7.6, 9.4 } },
	back = { { 0, -1.6 }, { 2.6, -0.3 } },
	toFace = { { 0, 0.35 }, { 1.6, 0.45 }, { 2.8, 0.28 }, { 6, 0.28 }, { 7, 0.15 }, { 8, 0 } },
	face = { 0, 11.8, -1.6 },
	-- It stays this far (studs) off whatever is in its way.
	clear = 2,
	-- The map's trees that stand this much (studs) nearer to the camera than
	-- the tree fade away, and how fast.
	clearBefore = 6,
	clearSeconds = 0.25,
	-- How long it takes to swing round behind the plant at the start.
	easeSeconds = 0.7,
	-- After the change the player moves it: how high up the tree it looks,
	-- and how near and far it can go (studs).
	restHeight = 28,
	minZoom = 30,
	maxZoom = 170,
	startZoom = 92,
	restFov = 45,
	-- How long it takes to get from the film's last view to there.
	settleSeconds = 1.2,
})

-- Its leaves when its player shakes fruit out of it.
Deciduodocus.shake = table.freeze({ seconds = 1.1, lean = 0.22, speed = 26 })

-- A breeze in a standing tree now and then: one gust every `every` seconds,
-- up to `late` seconds late (so 4 to 8 apart), `seconds` long. It moves
-- `clumps` of the leaf clumps, each up to `stagger` seconds after the gust
-- begins. Not drawn further than `farStuds` from the camera.
Deciduodocus.breeze = table.freeze({
	every = 6,
	late = 2,
	seconds = 2.2,
	stagger = 0.8,
	clumps = 5,
	lean = 0.09,
	speed = 7,
	farStuds = 260,
})

-- Colours and light.
Deciduodocus.look = table.freeze({
	line = table.freeze({ 12, 20, 10 }),
	orange = table.freeze({ 255, 130, 28 }),
	red = table.freeze({ 255, 30, 14 }),
	gold = table.freeze({ 255, 196, 70 }),
	white = table.freeze({ 250, 252, 255 }),
	whiteLine = table.freeze({ 150, 186, 208 }),
	-- Soft: brighter than this turned the wood and the ground orange (build 37).
	heartRange = 22,
	heartBrightness = 0.7,
	eyeRange = 7,
	eyeBrightness = 0.4,
	-- The heart beats: this deep, this many times a second.
	beat = 0.18,
	beatsPerSecond = 0.7,
	-- The glow round the heart and the eyes, across (studs).
	heartHalo = 13.3,
	eyeHalo = 3.2,
	haloSolid = 0.7,
	-- Trees further than this from the camera aren't moved every frame.
	farStuds = 700,
	-- Without the model, a plain trunk and crown in these.
	wood = table.freeze({ 120, 85, 50 }),
	leaf = table.freeze({ 60, 130, 50 }),
	-- At its end the white heart lights the white leaves and wood: how far and
	-- bright, and how many times wider its glow gets.
	-- Brighter than this turned the brown wood grey (2, build 37C).
	whiteRange = 40,
	whiteBrightness = 0.8,
	whiteHalo = 2.2,
	-- How long the flat white over a mesh takes to go once it is white.
	whiteSeconds = 0.6,
	-- How see-through the white over a mesh ends up.
	whiteLeft = 0.08,
	-- How big the glitter is, in studs.
	glitterSize = 1.2,
	-- How much the sparks add up where they overlap (0 to 1). At 1 the gold
	-- turned into one white block (build 37D).
	glitterGlow = 0.5,
	glitterSeconds = 3,
	-- Leaves that blow away at the end, and their size in studs.
	flyingLeaves = 180,
	leafSize = table.freeze({ 1.8, 0.14, 3.2 }),
	-- How fast they rise, and how far apart they set off, in the tree's units.
	leafRise = 2.2,
	leafSpread = 2.4,
	leafSeconds = 5.5,
	-- Glitter: sparks a second while the wood goes, and how many are gold.
	-- One emitter gives `emitterMost` at most, so there are more of them.
	glitter = 1500,
	goldShare = 0.65,
	emitterMost = 400,
	-- At least this wide (studs), or it is one solid white column.
	glitterWide = 17,
	-- What share of it is round the crown while the leaves fly, how high that
	-- is and how wide (shares of the tree's height).
	crownGlitter = 0.3,
	crownGlitterUp = 0.62,
	crownGlitterWide = 0.6,
})

-- The dark cloud round the tree at its end, for everyone near it.
Deciduodocus.cloud = table.freeze({
	-- It darkens the light within this many studs of the tree, fading out.
	nearStuds = 130,
	farStuds = 240,
	ambient = table.freeze({ 30, 40, 58 }),
	brightness = 0.2,
	-- These two change everything on the screen, glowing things too: more of
	-- them turned the white leaves and glitter blue-grey (build 37C).
	exposure = -0.2,
	tint = table.freeze({ 230, 236, 246 }),
	-- Rings of dark puffs: how far out (studs), how high, how many, how big.
	rings = {
		{ far = 64, up = 30, count = 10, size = 66 },
		{ far = 58, up = 50, count = 9, size = 72 },
		{ far = 46, up = 72, count = 7, size = 78 },
		{ far = 20, up = 88, count = 4, size = 80 },
		-- A wide bank behind them, over the bright sky at the edges.
		{ far = 170, up = 62, count = 9, size = 180 },
	},
	-- Soft spots of these in turn, and how solid their middles are.
	colours = { { 14, 18, 30 }, { 30, 36, 52 }, { 20, 25, 40 } },
	solid = 0.72,
	-- Circles in each spot. With 10 their edges showed as rings (build 37C).
	circles = 16,
	degreesPerSecond = 7,
	-- Lightning at the end: when, after the end begins (seconds).
	bolts = table.freeze({ 10.2, 10.75, 11.1, 11.7, 12.05 }),
	boltSeconds = 0.28,
	boltPieces = 9,
	boltJag = 6,
	boltWidth = 0.9,
	boltFar = 50,
	boltTop = 88,
	flash = 0.55,
	boltColour = table.freeze({ 214, 232, 255 }),
})

-- When each sound plays (names in Config/Sounds). They fade over distance.
Deciduodocus.sounds = table.freeze({
	change = {
		{ at = 0.3, name = "treeGrow1" },
		{ at = 2.6, name = "treeGrow2" },
		{ at = 5.6, name = "treeGrow3" },
	},
	vanish = {
		{ at = 1.6, name = "treeAngel" },
		{ at = 4.8, name = "treeTwinkle" },
		{ at = 10.2, name = "treeThunder" },
	},
	fadeSeconds = 1.5,
	nearStuds = 60,
	farStuds = 320,
})

return table.freeze(Deciduodocus)
