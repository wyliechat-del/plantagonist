--[[
	Map layout in studs. The centre of the map is (0, 0). The conservatory sits
	in the middle of a round safe field; the four territories are the quarters
	of the square map around it.

	Quarters: Grassland is +X +Z, Forest is -X +Z, River is -X -Z, Hills is +X -Z.
]]

local Map = {}

-- Half the width of the square map (so the map is 700 x 700).
Map.halfSize = 350
Map.groundY = 0
Map.wallHeight = 60

Map.territories = table.freeze({
	Grassland = table.freeze({ signX = 1, signZ = 1, colour = table.freeze({ 120, 190, 90 }) }),
	Forest = table.freeze({ signX = -1, signZ = 1, colour = table.freeze({ 60, 120, 60 }) }),
	River = table.freeze({ signX = -1, signZ = -1, colour = table.freeze({ 108, 158, 66 }) }),
	Hills = table.freeze({ signX = 1, signZ = -1, colour = table.freeze({ 150, 140, 100 }) }),
})

-- The conservatory building in the centre. The look comes from the model
-- named `modelName` in ServerStorage (built by
-- scripts/models/build_conservatory.py and imported in Studio); invisible walls give it collision. Without the model,
-- plain glass walls stand in.
Map.Conservatory = table.freeze({
	halfSize = 30,
	height = 22,
	wallThickness = 2,
	-- The doorway plants walk through: inner width of the door arch, and the
	-- height where the arch starts curving.
	doorWidth = 10.4,
	doorHeight = 10,
	modelName = "Conservatory",
	-- Colours of the model's parts, by part name (from Wylie's panel art).
	colours = table.freeze({
		WallFace = table.freeze({ 243, 212, 158 }),
		WallDepth = table.freeze({ 142, 90, 68 }),
		Frame = table.freeze({ 226, 156, 122 }),
		Glass = table.freeze({ 200, 255, 220 }),
		Grille = table.freeze({ 142, 142, 142 }),
	}),
	glassTransparency = 0.6,
	-- Off so the sun never throws bright patches and shadows on the floor
	-- (build 19, Wylie prefers the plain floor).
	castShadows = false,
	-- The roof and signs are shown as decals, which keep the see-through
	-- parts of their images (the roof image has opaque leading and 60%
	-- see-through glass). This is how far each decal part sits off its
	-- surface, and how thick it is.
	decalOffset = 0.05,
	-- Image asset ids for the decals (from Studio's Asset Manager). 0 means
	-- read the image from the imported part instead.
	imageIds = table.freeze({
		Roof = 0,
		SignOutside = 0,
		SignInside = 0,
	}),
	decalThickness = 0.1,
	-- Coloured light under the stained glass roof: a grid of downward spot
	-- lights, cycling through the roof glass colours.
	roofLights = table.freeze({
		perSide = 4,
		belowRoof = 1,
		range = 24,
		angle = 70,
		brightness = 3.5,
		-- Which colour each light uses, row by row (indexes into `colours`),
		-- so every colour appears 4 times, scattered over the room.
		pattern = table.freeze({ 1, 2, 3, 4, 3, 4, 1, 2, 4, 3, 2, 1, 2, 1, 4, 3 }),
		colours = table.freeze({
			table.freeze({ 203, 33, 162 }),
			table.freeze({ 222, 211, 20 }),
			table.freeze({ 57, 181, 74 }),
			table.freeze({ 220, 117, 66 }),
		}),
	}),
	-- Inside (build 17A, from Wylie's layout drawing). Marsh door is north
	-- (-Z), Desert east (+X), Farm south (+Z), Forest west (-X).
	-- The four statues (models of these names in ServerStorage, imported
	-- from models/statues) stand outside a door each, `statueOutside`
	-- studs out from the wall, with the name facing away from the
	-- building. `side` is the door's direction.
	statues = table.freeze({
		table.freeze({ name = "Ceres", side = table.freeze({ 0, -1 }) }),
		table.freeze({ name = "Diana", side = table.freeze({ 1, 0 }) }),
		table.freeze({ name = "Flora", side = table.freeze({ 0, 1 }) }),
		table.freeze({ name = "Pomona", side = table.freeze({ -1, 0 }) }),
	}),
	statueOutside = 16,
	-- The statue model's pedestal part and its middle in the model, and
	-- the name plate part (which side it is on says which way the statue
	-- faces).
	statuePedestal = "Pedestal",
	statueNamePlate = "Letters",
	statuePedestalCentre = table.freeze({ 0, 2.427, 0 }),
	-- Extra turn (degrees) on top of facing out from the doors. Build 26C
	-- (Wylie): turned round so the name plates face the conservatory.
	statueTurn = 180,
	-- Plants bump into a plain invisible box this size, not the statue.
	statueBox = table.freeze({ 6.7, 14, 6.7 }),
	-- Statue colours by part name. Parts whose names start with "Outline"
	-- take `outline`; other parts not listed take Marble.
	statueColours = table.freeze({
		Marble = table.freeze({ 243, 240, 232 }),
		Pedestal = table.freeze({ 226, 223, 216 }),
		Letters = table.freeze({ 66, 66, 74 }),
		Veins = table.freeze({ 190, 188, 196 }),
		outline = table.freeze({ 0, 0, 0 }),
	}),
	-- Plants appear in a random corner, in front of the corner bush
	-- (`corner` from the middle along both axes), up to `spread` to either
	-- side, `lift` above the floor, facing the middle. On arrival they
	-- spin round `turns` times in `spinSeconds`. The camera starts
	-- `cameraStartHeight` above the floor over the fountain, looking at
	-- the plant's front (at `cameraLookLift` above its middle), moves in to
	-- `cameraClose` studs in front of it (`cameraCloseLift` up) over
	-- `cameraInSeconds`, then back out to Roblox's standard
	-- `cameraStandard` (`cameraStandardLift` up) over `cameraOutSeconds`.
	spawn = table.freeze({
		corner = 19,
		spread = 1,
		lift = 4,
		spinSeconds = 0.75,
		spinTurns = 1,
		cameraStartHeight = 12,
		cameraLookLift = 1,
		cameraClose = 6,
		cameraCloseLift = 1.5,
		cameraStandardLift = 4,
		cameraStandard = 12.5,
		cameraInSeconds = 0.75,
		cameraOutSeconds = 1,
	}),
	-- The build flag stands `flagInset` studs nearer the middle than the
	-- spawn spot of this corner (signs of x and z).
	flagCorner = table.freeze({ -1, 1 }),
	flagInset = 3,
	-- Corner plants: in each corner a bush right in the corner (`corner`
	-- from the middle along both axes), then along each wall a flower pot
	-- at `flower` and a bush at `bush`.
	corner = 23,
	cornerFlower = 17,
	cornerBush = 11,
	-- Flower colour per corner, by the corner's signs: Marsh/Forest pink,
	-- Marsh/Desert yellow, Desert/Farm orange, Farm/Forest red.
	cornerColours = table.freeze({
		table.freeze({ signX = -1, signZ = -1, colour = table.freeze({ 203, 33, 162 }) }),
		table.freeze({ signX = 1, signZ = -1, colour = table.freeze({ 222, 211, 20 }) }),
		table.freeze({ signX = 1, signZ = 1, colour = table.freeze({ 240, 115, 25 }) }),
		table.freeze({ signX = -1, signZ = 1, colour = table.freeze({ 215, 35, 40 }) }),
	}),
	-- Bush: a terracotta pot with a ball of leaves.
	bush = table.freeze({
		potHeight = 3,
		potWidth = 4,
		potColour = table.freeze({ 190, 100, 60 }),
		ballSize = 5,
		ballHeight = 5,
	}),
	-- Flower pot: a terracotta pot, a stem, two leaves and one big flower
	-- (a ring of rounded petals round a pale yellow middle) facing the
	-- middle of the room, tipped up by `faceTilt` degrees.
	flowerPot = table.freeze({
		potHeight = 2.5,
		potWidth = 3,
		stemWidth = 0.35,
		stemColour = table.freeze({ 70, 140, 60 }),
		flowerHeight = 6.5,
		faceTilt = 30,
		leafHeights = table.freeze({ 3.4, 4.3 }),
		leafSize = table.freeze({ 2.2, 0.25, 1 }),
		leafTilt = 30,
		-- Leaves turn this many degrees towards the viewer (the middle).
		leafTurn = 45,
		-- Leaves roll this many degrees along their length so the flat face
		-- tips towards the viewer.
		leafRoll = 50,
		petalCount = 6,
		petalSize = table.freeze({ 1.3, 1.8, 0.35 }),
		petalDistance = 1.3,
		centreSize = table.freeze({ 1.5, 1.5, 0.7 }),
		centreColour = table.freeze({ 250, 235, 150 }),
	}),
	-- Fountain in the middle: three round marble basins on stems, from
	-- the bottom up. `bottom` is above the floor. Each basin has a rim
	-- (`lipWidth` wide, `lipHeight` above the water) made of
	-- `lipSegments` pieces. A spout sits on top. It all stands on a round
	-- plinth.
	fountain = table.freeze({
		plinthWidth = 11,
		plinthHeight = 1,
		tiers = table.freeze({
			table.freeze({ diameter = 9.5, bottom = 0, height = 1.6 }),
			table.freeze({ diameter = 7, bottom = 3.4, height = 1.2 }),
			table.freeze({ diameter = 4, bottom = 6.4, height = 1 }),
		}),
		stemWidths = table.freeze({ 1.8, 1.2 }),
		lipWidth = 0.5,
		lipHeight = 0.4,
		lipSegments = 20,
		spoutWidth = 0.8,
		spoutHeight = 0.6,
		stoneColour = table.freeze({ 226, 223, 216 }),
		rimColour = table.freeze({ 243, 240, 232 }),
		waterColour = table.freeze({ 110, 185, 230 }),
		waterTransparency = 0.25,
		-- Moving water: drops thrown up from the spout, and drops running
		-- over the rims of the top two basins (`perRim` streams each).
		dropColour = table.freeze({ 170, 215, 245 }),
		dropSize = 0.35,
		dropGravity = 20,
		spoutSpeed = 6,
		spoutSpread = 12,
		spoutRate = 30,
		spoutLifetime = 0.6,
		perRim = 12,
		rimSpeed = 1.2,
		rimRate = 4,
		rimLifetime = 0.55,
	}),
})

-- The safe field around the conservatory, ringed by trees with gaps.
Map.Field = table.freeze({
	radius = 75,
	-- Plants above this level can't be inside the field: an invisible ring
	-- wall (collision group `wallGroup`, `wallHeight` tall, in
	-- `wallPieces` pieces round the edge) stops them (build 24). One that
	-- grows past it inside is pushed out.
	maxLevel = 2,
	wallGroup = "FieldWall",
	wallHeight = 40,
	wallPieces = 72,
	wallThickness = 2,
	-- Exits through the tree ring, as angles in degrees inside each quarter.
	exitAnglesInQuarter = table.freeze({ 22.5, 45, 67.5 }),
	exitWidthDegrees = 10,
	treeSpacingDegrees = 3,
	-- How far outside the field edge a pushed-out plant lands.
	pushOutMargin = 6,
})

--[[
	River quarter (redesigned 2026-11-26 from Wylie's map). Points are
	{ x, z } in studs, traced from the map picture
	(/mnt/project-files/plantagonist/art/map-redesign/wylie-revised-map.png).
]]

local function points(list: { { number } }): { { number } }
	for _, point in list do
		table.freeze(point)
	end
	return table.freeze(list)
end

-- River: winds from the top edge, along the Hills border, past the safe
-- field and out of the left edge. Plants wade through it anywhere, slowly.
Map.River = table.freeze({
	-- The ground away from the marsh: terrain grass (LeafyGrass, with its
	-- own blades) in this colour, except under the path and next to the
	-- safe field. Was teal tiles (the quarter's part) until build 14C.
	groundMaterial = "LeafyGrass",
	groundColour = table.freeze({ 108, 158, 66 }),
	-- Studs of plain ground kept clear of terrain grass round the river
	-- edge, so the terrain's own blades don't grow through the water (build
	-- 14D). Since build 16E the terrain runs under the hiding grass.
	groundRiverMargin = 4,
	-- And round the marsh, which keeps its mud (build 14E).
	groundMarshMargin = 4,
	-- Centre line, from the top edge to the left edge.
	centreLine = points({
		{ -21, -356 },
		{ -21, -265 },
		{ -29, -212 },
		{ -51, -171 },
		{ -92, -139 },
		{ -120, -116 },
		{ -145, -82 },
		{ -173, -45 },
		{ -214, -27 },
		{ -271, -21 },
		{ -356, -21 },
	}),
	width = 40,
	-- Everyone wades at this share of their speed unless on a crossing.
	speedFactor = 0.6,
	-- Water depth above the ground. Shallow, so plants wade, not swim.
	depth = 1.6,
	-- Roblox terrain water (moving waves, reflections). Set to false to use a
	-- plain see-through blue part instead.
	terrainWater = true,
	waterColour = table.freeze({ 60, 130, 160 }),
	waterTransparency = 0.6,
	waterReflectance = 0.6,
	waveSize = 0.08,
	waveSpeed = 8,
	-- Colour of the plain part used when `terrainWater` is false.
	plainColour = table.freeze({ 60, 130, 200 }),
})

-- Stone moon bridge: a steep arch that plants up to `passUnderMaxLevel`
-- can walk under through the water. `x`, `z` is its middle; it lies across
-- the river.
Map.MoonBridge = table.freeze({
	x = -120,
	z = -116,
	width = 16,
	-- Length from bank to bank, and how high the middle of the deck is.
	span = 64,
	rise = 15,
	thickness = 2,
	segments = 20,
	parapetHeight = 2.5,
	parapetThickness = 1,
	passUnderMaxLevel = 4,
	-- Bigger plants got stuck under the arch (build 16L): an invisible wall
	-- `barrierGap` studs out from each side of the bridge, bank to bank,
	-- from `barrierDepth` below the ground to just under the arch. It is
	-- in collision group `barrierGroup`, which only touches plants above
	-- `passUnderMaxLevel`.
	barrierGap = 2,
	barrierDepth = 2,
	barrierGroup = "BridgeWall",
	-- Studs to spare above a level 4 plant (Plants.heightAtScale1 times
	-- its scale), checked a little off the middle too.
	headroom = 0.5,
	colour = table.freeze({ 150, 150, 140 }),
	parapetColour = table.freeze({ 130, 130, 122 }),
	-- Short square towers in the parapet stone on the banks beside each end
	-- of the deck, with a gas lamp (Map.PathLights' lantern) on a short post
	-- on top, no cap (build 15B).
	towers = table.freeze({
		size = 3,
		height = 6,
		lampPost = 2,
	}),
})

-- Rope bridge from the marsh to the Hills. It sways a little (client side,
-- for looks).
Map.RopeBridge = table.freeze({
	x = -21,
	z = -302,
	width = 10,
	length = 60,
	-- Deck height at the ends and how far it sags in the middle (keep the
	-- middle above `River.depth`).
	endHeight = 3,
	sag = 0.8,
	plankLength = 1.2,
	plankGap = 0.25,
	plankThickness = 0.4,
	postHeight = 8,
	postDiameter = 1.6,
	ropeHeight = 3.5,
	ropeThickness = 0.35,
	rampLength = 5,
	-- Sway (looks only): the deck, ropes and hangers swing side to side like
	-- a cradle hanging from a line `swayPivotHeight` studs above the deck
	-- ends, the middle moving `swayStuds` each way, once every
	-- `swaySeconds`. The ends stay tied to the posts, so the swing fades to
	-- nothing towards them and the deck bends (builds 15C, 15D, 16A).
	swayStuds = 5,
	swaySeconds = 3,
	swayPivotHeight = 20,
	-- Rope rails are made of straight pieces about this long.
	ropePieceLength = 6,
	-- Tag on every swaying rope bridge model (the swamp's and the forest's),
	-- which the client looks for.
	swayTag = "SwayBridge",
	plankColour = table.freeze({ 140, 105, 70 }),
	postColour = table.freeze({ 115, 85, 55 }),
	ropeColour = table.freeze({ 175, 150, 105 }),
})

-- Rock ford near the left edge: a wide band of flat rocks across the river,
-- close enough together to walk over like a bridge.
Map.Ford = table.freeze({
	x = -300,
	z = -21,
	-- Rocks in each row across the river, and rows along the river.
	rocksAcross = 10,
	rows = 2,
	spacing = 5,
	-- Rock sizes, and top heights above the ground (above `River.depth`).
	minSize = 6.5,
	maxSize = 8.5,
	minTop = 1.9,
	maxTop = 2.5,
	-- The first and last rock in each row are lower, as a step up from the bank.
	bankTop = 1.2,
	-- Rocks tip this many degrees at most, so they don't look laid flat.
	tiltDegrees = 4,
	-- Small rocks scattered in the water near the ford, for looks.
	looseRocks = 26,
	looseMinSize = 1.5,
	looseMaxSize = 4,
	-- How far up and down the river from the ford the loose rocks spread.
	looseSpread = 22,
	-- Splashes: white spray on the upstream side of this many ford rocks.
	splashRocks = 8,
	splashRate = 14,
	splashSpeed = 6,
	splashLifetime = 0.7,
	splashSize = 1.4,
	colours = table.freeze({
		table.freeze({ 120, 115, 105 }),
		table.freeze({ 105, 100, 95 }),
		table.freeze({ 135, 125, 110 }),
		table.freeze({ 95, 95, 90 }),
		table.freeze({ 125, 120, 115 }),
	}),
})

-- Path of separate stone pavers from the moon bridge to the gate.
Map.Path = table.freeze({
	centreLine = points({
		{ -140, -141 },
		{ -165, -155 },
		{ -182, -175 },
		{ -202, -216 },
		{ -214, -257 },
		{ -222, -298 },
		{ -228, -346 },
	}),
	width = 22,
	paverSize = 4.2,
	paverGap = 1,
	paverThickness = 0.3,
	-- Pavers turn up to this many degrees either way, and sit up to this far
	-- off the grid, so the path looks laid by hand.
	paverTurnDegrees = 8,
	paverJitter = 0.4,
	-- One stone per paver (Pavement showed bricks until build 14B).
	paverMaterial = "Limestone",
	colours = table.freeze({
		table.freeze({ 205, 195, 165 }),
		table.freeze({ 190, 180, 150 }),
		table.freeze({ 215, 205, 180 }),
	}),
})

-- Decorative iron gate in the top wall at the end of the path. It does not
-- open. Black iron between cream pillars, with lamps on top.
-- Gaslights along the grass side of the path, from the gates to the moon
-- bridge, one gap in from each end (build 15A). Black iron post with a
-- glass lantern, about as tall as the gate pillars, with a warm glow.
Map.PathLights = table.freeze({
	count = 6,
	-- Studs from the path's edge to the post.
	edgeOffset = 2,
	baseDiameter = 1.6,
	baseHeight = 1.6,
	postDiameter = 0.6,
	-- Height of the crossbar and of the lantern's bottom.
	crossbarHeight = 10,
	crossbarLength = 2.6,
	lanternBottom = 10.8,
	lanternSize = 1.5,
	lanternHeight = 2,
	-- Total height to the top of the finial (gate pillars are 14).
	height = 14.5,
	ironColour = table.freeze({ 25, 25, 25 }),
	glassColour = table.freeze({ 255, 225, 170 }),
	glassTransparency = 0.45,
	flameColour = table.freeze({ 255, 200, 110 }),
	lightBrightness = 1.2,
	lightRange = 20,
})

Map.Gate = table.freeze({
	x = -228,
	-- Total width, and the small side gate's share of it.
	-- Side gate, pillar, big double gate, pillar, side gate, with pillars at
	-- both ends.
	width = 62,
	sideGateWidth = 10,
	height = 12,
	pillarSize = 4,
	pillarHeight = 14,
	barSpacing = 1.2,
	barThickness = 0.35,
	-- How much the top rail of the big gate arches up in the middle.
	archRise = 2,
	lampBrightness = 2,
	lampRange = 18,
	ironColour = table.freeze({ 25, 25, 25 }),
	pillarColour = table.freeze({ 235, 220, 190 }),
	lampColour = table.freeze({ 255, 210, 140 }),
	-- Big padlock on the middle of the double gate.
	padlockSize = 2.6,
	padlockHeight = 5,
	padlockColour = table.freeze({ 190, 150, 60 }),
})

-- Loose stone wall along the edge of the River quarter: from the gate east
-- to the river, and from the gate west to the corner and down the left edge
-- to the river. Each quarter will get its own border.
Map.StoneWall = table.freeze({
	-- Runs of wall as { fromX, fromZ, toX, toZ }, inside the edge.
	runs = table.freeze({
		table.freeze({ -197, -347.5, -44, -347.5 }),
		table.freeze({ -259, -347.5, -347.5, -347.5 }),
		table.freeze({ -347.5, -347.5, -347.5, -44 }),
	}),
	height = 4.5,
	thickness = 3,
	-- Stones on the face and top: lengths and heights vary between these.
	minStoneLength = 2.6,
	maxStoneLength = 4.4,
	minStoneHeight = 1.2,
	maxStoneHeight = 1.8,
	coreColour = table.freeze({ 95, 90, 82 }),
	colours = table.freeze({
		table.freeze({ 150, 140, 125 }),
		table.freeze({ 135, 128, 115 }),
		table.freeze({ 165, 155, 135 }),
		table.freeze({ 120, 115, 105 }),
		table.freeze({ 175, 165, 150 }),
	}),
})

-- Marsh between the path and the river: mud that slows big plants.
Map.Marsh = table.freeze({
	outline = points({
		{ -214, -350 },
		{ -42, -350 },
		{ -42, -249 },
		{ -53, -196 },
		{ -71, -175 },
		{ -108, -155 },
		{ -133, -139 },
		{ -153, -145 },
		{ -171, -167 },
		{ -193, -204 },
		{ -205, -245 },
		{ -212, -294 },
	}),
	slowFromLevel = 4,
	speedFactor = 0.8,
	colour = table.freeze({ 105, 100, 55 }),
	-- The mud is laid in strips this wide (smaller follows the outline more
	-- closely but uses more parts).
	stripWidth = 4,
	-- Reed clumps for looks (no collision).
	reedClumps = 26,
	reedColour = table.freeze({ 110, 130, 60 }),
	cattailColour = table.freeze({ 100, 65, 40 }),
})

-- Reeds along both river banks (build 15A): marsh style clumps every
-- `clumpSpacing` studs along each bank, with single reeds between, kept
-- clear of the bridges, the ford and the path. Looks only.
Map.RiverReeds = table.freeze({
	clumpSpacing = 25,
	-- How far a clump may slide along the bank either way.
	clumpJitter = 5,
	singlesBetween = 2,
	-- Studs out from the water's edge, nearest and furthest.
	bankOffset = table.freeze({ 0.5, 3 }),
	-- Studs kept clear round the bridges' and the ford's ends, and the path.
	crossingClear = 8,
	layoutSeed = 11,
})

-- Lily pads on the marsh. Landing on one springs a plant up for a frog hop:
-- up to `hopHeight` studs, steering at `hopSpeed` studs per second for
-- `hopSeconds`. The map has `extraPadsPer` more pads round each guide
-- position (placed by a fixed seed, so every server matches).
Map.LilyPads = table.freeze({
	positions = points({
		{ -175, -335 },
		{ -146, -326 },
		{ -94, -323 },
		{ -59, -324 },
		{ -206, -306 },
		{ -180, -313 },
		{ -161, -301 },
		{ -135, -305 },
		{ -115, -313 },
		{ -98, -301 },
		{ -73, -306 },
		{ -117, -290 },
		{ -191, -281 },
		{ -171, -273 },
		{ -146, -282 },
		{ -91, -278 },
		{ -69, -280 },
		{ -125, -197 },
		{ -144, -181 },
		{ -113, -181 },
		{ -91, -190 },
		{ -126, -164 },
	}),
	size = 6,
	-- Each pad is up to this share bigger or smaller.
	sizeVariation = 0.12,
	thickness = 0.5,
	-- The classic cut: a wedge from the edge to the middle.
	notchDegrees = 40,
	colour = table.freeze({ 80, 165, 70 }),
	rimColour = table.freeze({ 55, 120, 50 }),
	extraPadsPer = 2,
	extraMinDistance = 7,
	extraMaxDistance = 13,
	layoutSeed = 7,
	-- White water lilies (decoration only), one per guide position, growing
	-- on the water beside its pad, not on it (build 14E). The flower's middle
	-- sits this far out from the pad's edge (its petals reach 1.5).
	lilyFlowers = 22,
	flowerOffset = 1.6,
	petalColour = table.freeze({ 250, 250, 245 }),
	petalTipColour = table.freeze({ 245, 215, 225 }),
	flowerCentreColour = table.freeze({ 250, 205, 60 }),
	hopHeight = 10.3,
	hopSeconds = 0.75,
	hopSpeed = 28,
})

-- Grass to hide in. Plants up to `hideMaxLevel` can't be seen by other
-- players inside it (their name tag still shows). Attacking reveals the
-- attacker for `revealSeconds`.
Map.HidingGrass = table.freeze({
	circles = table.freeze({
		table.freeze({ x = -292, z = -288, radius = 43 }),
		table.freeze({ x = -249, z = -115, radius = 43 }),
	}),
	hideMaxLevel = 3,
	revealSeconds = 3,
	height = 9.5,
	-- How see-through your own plant looks to you while hidden.
	ownTransparency = 0.5,
	-- How often each client checks who is hiding (seconds).
	checkSeconds = 0.2,
	-- The grass is clumps of Wylie's Creator Store grass mesh (build 16D):
	-- one MeshPart per clump, no texture, so each takes one of
	-- `bladeColours`. If ServerStorage holds a MeshPart named
	-- `clumpTemplateName` it is used; otherwise the server makes one from
	-- `clumpMeshId`. Every clump has the proportions `clumpShape` (the size
	-- Wylie saved it at), is `height` studs tall times `sizeRange`, turned
	-- any way, its foot `clumpLift` studs up (onto the terrain grass, which
	-- shows about that much above the flat ground; build 16E) and sunk
	-- `clumpSunk` studs into it. Clumps stand
	-- `clumpSpacing` apart on a staggered grid, up to `clumpSpread` off it,
	-- none closer than `clumpEdgeMargin` to the circle's edge.
	clumpTemplateName = "Grass",
	clumpMeshId = "rbxassetid://3228553749",
	clumpShape = table.freeze({ 3.31, 2.64, 3.65 }),
	clumpSpacing = 8,
	clumpSpread = 2,
	clumpEdgeMargin = 3,
	clumpLift = 2,
	clumpSunk = 0.3,
	-- A soft shadow round each circle (build 16E): `shadowRings` flat,
	-- partly see-through discs of `shadowColour`, one a little wider than
	-- the next, from the circle's edge out to `shadowReach` studs past it.
	-- They overlap, so the shadow is darkest at the grass and fades out.
	-- They sit `shadowLift` studs above the terrain grass surface, found
	-- with a ray down (build 16L; at a fixed height they were buried). If
	-- the ray misses, the surface is taken as `clumpLift` up.
	shadowRings = 3,
	shadowReach = 4,
	shadowColour = table.freeze({ 45, 75, 30 }),
	shadowTransparency = 0.85,
	shadowLift = 0.1,
	sizeRange = table.freeze({ 0.9, 1.1 }),
	bladeColours = table.freeze({
		table.freeze({ 140, 198, 63 }), -- #8cc63f
		table.freeze({ 93, 124, 44 }), -- #5d7c2c
		table.freeze({ 187, 196, 65 }), -- #bbc441
	}),
	-- Each clump waves (on each player's own screen): leans up to
	-- `waveDegrees` and back every `waveSeconds`, the wave moving across
	-- the grass (`waveSpread` of a turn per stud). Only clumps within
	-- `waveDistance` of the camera move, `waveRate` times a second.
	waveDegrees = 2,
	waveSeconds = 4,
	waveSpread = 0.03,
	waveDistance = 90,
	waveRate = 30,
})

-- Creature spawns: native creatures listed here spawn (and wander) only in
-- that area; every other creature keeps out of the water, the marsh, the
-- tunnels and the Third Rise.
Map.CreatureAreas = table.freeze({
	blowfish = "Water",
	-- "Wet" is the river or the marsh (build 26C).
	eel = "Wet",
	toad = "Marsh",
	bat = "Tunnel",
})

-- Hills quarter, from Wylie's Hills map. The outlines of the rises,
-- tunnels, ramps and the bottom left hill are traced from the picture
-- into `Config/HillsShape.luau` (scripts/map/trace_hills.py); heights and
-- looks are here.
Map.Hills = table.freeze({
	-- Height of each rise's flat top above the ground. The First Rise is
	-- higher than a jump (reach it by a ramp or flying) so tunnels fit
	-- under it; the Second is one jump more; the Third blocks walking and
	-- bat flight (Plants.flyHeight 18 above the Second Rise is under it).
	riseHeights = table.freeze({ 12, 18, 30 }),
	-- The rise right of centre is a tall pillar with its own heights.
	pillar = table.freeze({
		x = 264,
		z = -238,
		radius = 30,
		heights = table.freeze({ 12, 24, 48 }),
	}),
	-- Tunnels at ground level fit levels 1 to 3, not 4 (plant heights:
	-- Plants.heightAtScale1 times the level's scale). The roof is an arch:
	-- `tunnelWallHeight` at the walls, `tunnelClearance` in the middle,
	-- reached `tunnelArchReach` studs from a wall.
	tunnelWallHeight = 7,
	tunnelClearance = 10,
	tunnelArchReach = 6,
	-- Terrain rock over a tunnel starts here (a multiple of 4, the terrain
	-- cell size); parts fill between the arch and the rock.
	tunnelRockBottom = 12,
	-- A plant that grows past this level in a tunnel or the cave is put
	-- out at the nearest way out: the search walks the tunnel in steps of
	-- `tunnelExitStep` studs (up to `tunnelExitReach` away), then puts
	-- the plant `tunnelExitMargin` studs further out onto open ground.
	tunnelMaxLevel = 3,
	tunnelExitStep = 2,
	tunnelExitReach = 300,
	tunnelExitMargin = 6,
	-- Invisible walls across the six tunnel mouths (build 33, collision
	-- group `tunnelWallGroup`) stop plants above `tunnelMaxLevel`; smaller
	-- plants pass through. They are this thick (studs).
	tunnelWallGroup = "TunnelWall",
	tunnelWallThickness = 2,
	-- Where they stand, as { x, z } from rock to rock: both ends of the
	-- tunnel on the right, then of the big one with the cave. (The bottom
	-- left hill's tunnel is straight, so its two come from its shape.)
	tunnelMouths = {
		{ { 281, -146 }, { 303, -146 } },
		{ { 265, -94 }, { 287, -94 } },
		{ { 74, -273 }, { 74, -295 } },
		{ { 166, -241 }, { 166, -263 } },
	},
	-- The cave in the middle of the big tunnel: a taller arch.
	caveWallHeight = 9,
	caveClearance = 14,
	caveArchReach = 10,
	-- Two sleeping bats hang from the cave's roof (Wylie, build 27D), at
	-- these { x, z }: near its sides, clear of the flying bat's way through
	-- the cave (Config/BatPaths "Cave"), facing the cave's middle
	-- `caveBatsFace`. Back `caveBatRespawnSeconds` after being eaten.
	caveBats = table.freeze({ table.freeze({ 100, -284 }), table.freeze({ 128, -251 }) }),
	caveBatsFace = table.freeze({ 116, -267 }),
	caveBatRespawnSeconds = 5,
	caveRockBottom = 16,
	-- Rock over the cave is at least this high.
	caveRockTop = 20,
	-- Arch roofs are built in squares this size. Terrain cells are 4.
	archStep = 2,
	terrainCell = 4,
	-- Terrain materials and colours: ground, then each rise. The ground
	-- is brown rock a little darker than the sand (was grey slate,
	-- 112, 112, 108, until build 13E; 186, 158, 118 in 13E).
	groundColour = table.freeze({ 150, 120, 86 }),
	riseColours = table.freeze({
		table.freeze({ 184, 150, 104 }),
		table.freeze({ 140, 104, 70 }),
		table.freeze({ 100, 74, 54 }),
	}),
	-- Patches of grass on the slate ground.
	grassPatches = 14,
	patchMinRadius = 8,
	patchMaxRadius = 20,
	sandColour = table.freeze({ 212, 188, 138 }),
	grassColour = table.freeze({ 122, 150, 78 }),
	-- Sand round the foot of each cliff on the ground; the width wanders
	-- between these.
	cliffSandMinWidth = 4,
	cliffSandMaxWidth = 16,
	-- Leaning rock slabs along the cliff edges of each rise, so the edges
	-- aren't straight walls.
	slabSpacing = 5,
	slabMinWidth = 5,
	slabMaxWidth = 8,
	slabMinThickness = 2,
	slabMaxThickness = 3.5,
	slabMaxTiltDegrees = 12,
	slabMaxTurnDegrees = 14,
	slabColourVariation = 12,
	-- Ramps up to the First Rise: longer than drawn by `rampExtend` (out
	-- into the ground), in two slopes turned a little from each other with
	-- a ledge between at `rampLedgeHeight`. `rampSplit` is where along the
	-- ramp the ledge starts and ends (share of the length).
	rampExtend = 18,
	rampLedgeHeight = 5,
	rampSplit = table.freeze({ 0.45, 0.56 }),
	rampTurnDegrees = 6,
	-- Second Rise boulders round each ramp, and on its surface (leaving a
	-- clear path up the middle).
	rampBoulders = 16,
	rampSurfaceBoulders = 8,
	surfaceBoulderMaxSize = 4,
	boulderMinSize = 2,
	boulderMaxSize = 6,
	-- The bottom left hill: a First Rise hill (riseHeights[1] high) with
	-- steep rock sides and a tunnel along its length (HillsShape.ridge).
	-- The tunnel is built of parts: side walls `ridgeWallWidth` thick and a
	-- roof over them; the rest of the hill is terrain rock.
	ridgeTunnelWidth = 12,
	ridgeWallWidth = 6,
	-- Its outline, ramps and boulder patches, from Wylie's drawing
	-- (2026-11-27, about 13 pixels a stud, with the tunnel ends on the
	-- ends of HillsShape.ridge). The ramps are moved out from the drawing
	-- so their tops meet the outside of the tunnel walls. Ramps are built
	-- like the others (see rampExtend), with ragged pieces at the low end.
	firstHill = table.freeze({
		outline = table.freeze({
			table.freeze({ 83.6, -140.5 }),
			table.freeze({ 98.1, -134.4 }),
			table.freeze({ 122.6, -120.7 }),
			table.freeze({ 127.6, -99.6 }),
			table.freeze({ 120.7, -94.2 }),
			table.freeze({ 135.9, -75.2 }),
			table.freeze({ 118.0, -60.5 }),
			table.freeze({ 102.7, -58.1 }),
			table.freeze({ 100.4, -72.8 }),
			table.freeze({ 80.5, -78.6 }),
			table.freeze({ 77.2, -98.9 }),
			table.freeze({ 82.0, -104.2 }),
			table.freeze({ 64.8, -125.7 }),
		}),
		-- Each ramp's top edge (on the hill) and bottom edge (as drawn).
		ramps = table.freeze({
			table.freeze({
				high = table.freeze({
					table.freeze({ 64.8, -125.7 }),
					table.freeze({ 82.0, -104.2 }),
				}),
				low = table.freeze({
					table.freeze({ 36.2, -115.3 }),
					table.freeze({ 58.2, -88.6 }),
				}),
			}),
			table.freeze({
				high = table.freeze({
					table.freeze({ 120.7, -94.2 }),
					table.freeze({ 135.9, -75.2 }),
				}),
				low = table.freeze({
					table.freeze({ 140.6, -110.0 }),
					table.freeze({ 162.8, -86.5 }),
				}),
			}),
		}),
		-- Patches on top covered with Second Rise boulders, one boulder
		-- for every `patchBoulderArea` square studs.
		rockPatches = table.freeze({
			table.freeze({
				table.freeze({ 79.0, -134.9 }),
				table.freeze({ 92.8, -133.2 }),
				table.freeze({ 103.1, -126.6 }),
				table.freeze({ 82.4, -123.2 }),
			}),
			table.freeze({
				table.freeze({ 108.7, -113.4 }),
				table.freeze({ 117.6, -115.8 }),
				table.freeze({ 124.3, -102.6 }),
				table.freeze({ 116.1, -98.8 }),
				table.freeze({ 107.3, -101.3 }),
			}),
			table.freeze({
				table.freeze({ 83.9, -98.8 }),
				table.freeze({ 97.7, -95.7 }),
				table.freeze({ 99.1, -80.3 }),
				table.freeze({ 82.9, -82.0 }),
			}),
			table.freeze({
				table.freeze({ 107.3, -69.1 }),
				table.freeze({ 114.2, -70.2 }),
				table.freeze({ 117.1, -62.7 }),
				table.freeze({ 104.8, -60.7 }),
			}),
		}),
		patchBoulderArea = 10,
		-- How much further out than drawn its ramps run (less than the
		-- others: the right one meets the foot of the next ramp).
		rampExtend = 6,
		-- Ragged low end of each ramp: broken flat pieces sticking out of
		-- it, `toeLength` studs long, `toeHeight` high, turned up to
		-- `toeTurnDegrees`.
		toePieces = 6,
		toeLength = table.freeze({ 3, 8 }),
		toeHeight = 0.8,
		toeTurnDegrees = 25,
	}),
	-- Cacti (decor; you walk through them). If ServerStorage has a folder
	-- `Cacti` holding models named Ball, Short and Tall, those are used.
	cacti = 40,
	cactusClearance = 6,
	-- Sand round the foot of each cactus on the ground (studs across).
	cactusSandMin = 6,
	cactusSandMax = 12,
	-- How far a cactus's foot sits below the surface, so it looks planted.
	cactusSink = 0.3,
	-- How far a barrel cactus's foot sits above the highest ground the ray
	-- finds under it. In Studio the ground showed about 2 studs higher
	-- than the ray found (builds 12B to 12D), hiding the bottom of the
	-- ball. Lower this if barrels float.
	barrelLift = 2,
	-- Ball cacti are barrel cacti: a nearly round ribbed ball with a pale top.
	ballCactusSize = table.freeze({ 3, 5 }),
	barrelRibs = 12,
	barrelSpinesPerRib = 2,
	barrelTopColour = table.freeze({ 225, 215, 120 }),
	spineColour = table.freeze({ 240, 230, 170 }),
	shortCactusHeight = table.freeze({ 6, 8 }),
	-- Short cacti stand this far above the measured ground instead of
	-- being set in (they looked sunk, like the barrels; see barrelLift).
	shortCactusLift = 2,
	tallCactusHeight = table.freeze({ 11, 15 }),
	cactusColour = table.freeze({ 70, 130, 70 }),
	-- Miner's lanterns on the walls: in the cave, `caveLanternsPerWall` on
	-- each of its two long walls (spread along the cave's length); in the
	-- tunnels, one every `tunnelLanternSpacing` studs. `lanternWallGap`
	-- keeps a lantern clear of the rock face (terrain bulges a little).
	caveLanternsPerWall = 2,
	lanternWallGap = 1,
	caveLanternHeight = 6,
	tunnelLanternSpacing = 24,
	tunnelLanternHeight = 5,
	lanternSize = 1.4,
	lanternColour = table.freeze({ 255, 190, 90 }),
	lanternFrameColour = table.freeze({ 60, 50, 40 }),
	lanternRange = 20,
	lanternBrightness = 1.4,
	-- Cliff wall round the top and right edges: the arena border here.
	-- It starts at the river bank and ends in a tall pillar at the
	-- Grassland.
	cliffStartX = 2,
	cliffMinHeight = 20,
	cliffMaxHeight = 40,
	cliffMinLength = 10,
	cliffMaxLength = 18,
	cliffThickness = 10,
	cliffMaxTiltDegrees = 5,
	cliffColour = table.freeze({ 128, 126, 120 }),
	cliffGrassColour = table.freeze({ 110, 150, 70 }),
	pillarHeight = 52,
	pillarSize = 14,
	-- The cave in the right cliff wall (Wylie, build 25G: the Hills
	-- quarter's gate, at the mark on the Hills map): two fixed tall
	-- blocks `sectionLength` long in all with a `mouthWidth` x
	-- `mouthHeight` opening (about as wide as the forest gate; my choice)
	-- going back the wall's full thickness to a very dark back wall
	-- (`backColour`, 141210). `rimRocks` slate chunks rough up the
	-- opening's edge. An invisible wall across the mouth keeps every
	-- plant out; creatures never get this close to the edge.
	cave = table.freeze({
		z = -234,
		blockHeight = 40,
		sectionLength = 32,
		mouthWidth = 20,
		mouthHeight = 24,
		backColour = table.freeze({ 20, 18, 16 }),
		rimRocks = 9,
		rimRockMinSize = 3,
		rimRockMaxSize = 6,
		-- Rocks in the Second Rise's brown scattered on the ground in
		-- front, up to `rockReach` studs out and `rockSpread` either side
		-- of the middle, sitting on the ground, each with sand round it
		-- like the foot of a rise (`sandBorder` studs past its edge).
		-- Wylie, build 25I: opening 1.5x taller, more rocks, 15 eye pairs
		-- with 5 lit.
		rocks = 16,
		-- Build 25J (Wylie): the rocks are piled against the mouth, partly
		-- blocking it: later rocks land on earlier ones, up to
		-- `pileHeight`. Cacti keep clear of the rocks and their sand.
		-- Build 25K (Wylie): a smaller pile (16 rocks, 5 high, 6 out)
		-- that reaches the wall.
		rockMinSize = 2.5,
		rockMaxSize = 6,
		rockReach = 6,
		rockSpread = 13,
		pileHeight = 5,
		sandBorder = 5,
		-- Eyes on the back wall (Wylie's design: orange almonds, slanted
		-- tops, black slit pupils): `eyePairs` pairs `eyeMinWidth` to
		-- `eyeMaxWidth` across (both eyes), at least `eyeGap` apart and
		-- `eyeMargin` in from the opening's edge. Only `eyesLit` are lit at
		-- once; each stays lit `eyeLitSeconds` and then a random dark pair
		-- lights instead, each on its own timing.
		eyePairs = 15,
		eyesLit = 5,
		eyeLitSeconds = 2,
		eyeMinWidth = 1.4,
		eyeMaxWidth = 3.2,
		eyeGap = 0.5,
		eyeMargin = 1.5,
		eyeColour = table.freeze({ 166, 96, 40 }),
		pupilColour = table.freeze({ 20, 18, 16 }),
		-- Tag on each eye pair, so the client lights them.
		eyeTag = "CaveEyes",
	}),
})

-- Forest (builds 16M, 16O, from Wylie's forest map and bridge guide): three
-- big trees, each with three wooden decks (low, middle, high) stacked round
-- the trunk, joined by three rope bridges like the swamp's: one low, one
-- middle and one high. Small trees fill the rest, kept clear of the big
-- trees and the bridges, and hollow logs that levels 1 to 3 fit through.
Map.Forest = table.freeze({
	-- Each big tree: its trunk ({ x, z }), and where its low, middle and
	-- high decks' middles sit from the trunk ({ x, z } offsets).
	-- `rocksAwayFromBridges` puts its rock pile on the clear side furthest
	-- from the bridges (otherwise the clear side nearest straight out). The decks
	-- overlap like Wylie's circles, each sticking out far enough past the
	-- one below to jump up onto (the pattern is Wylie's, turned so no
	-- bridge passes over or under another deck).
	bigTrees = table.freeze({
		-- Top.
		table.freeze({
			trunk = table.freeze({ -163, 89 }),
			decks = table.freeze({
				table.freeze({ -8.9, 2.8 }),
				table.freeze({ 6.8, 7.7 }),
				table.freeze({ 2.1, -10.4 }),
			}),
		}),
		-- Left (its rock pile on the side furthest from the bridges, away
		-- from its low bridge, build 16T).
		table.freeze({
			trunk = table.freeze({ -271, 203 }),
			rocksAwayFromBridges = true,
			decks = table.freeze({
				table.freeze({ 2.2, -8.8 }),
				table.freeze({ -10.2, 2.0 }),
				table.freeze({ 8.0, 6.9 }),
			}),
		}),
		-- Bottom right.
		table.freeze({
			trunk = table.freeze({ -119, 239 }),
			decks = table.freeze({
				table.freeze({ 7.9, 5.1 }),
				table.freeze({ 1.5, -10.3 }),
				table.freeze({ -9.4, 5.1 }),
			}),
		}),
	}),
	-- The bridges (Wylie's guide): which two trees (by their place in
	-- `bigTrees`) and which deck level.
	bridges = table.freeze({
		table.freeze({ from = 1, to = 2, level = 1 }),
		table.freeze({ from = 1, to = 3, level = 2 }),
		table.freeze({ from = 2, to = 3, level = 3 }),
	}),
	-- Decks: octagons `deckSize` across (flat side to flat side), a flat
	-- side facing the trunk. Tops are studs above the ground, each one jump
	-- (Plants.jumpHeight) above the last.
	deckSize = 24,
	deckThickness = 1,
	deckTops = table.freeze({ 12, 18, 24 }),
	-- Lighter than the rope bridge planks (RopeBridge.plankColour).
	deckColour = table.freeze({ 200, 165, 120 }),
	-- The trunk rises through the decks to `trunkTop`, then narrows to
	-- `upperTrunkDiameter` for `upperTrunkLength` more. Leaf puffs (for
	-- looks only, plants pass through them): `crownSize` across at the
	-- join, `topCrownSize` across with its middle `topCrownLift` above the
	-- trunk's top.
	trunkDiameter = 8.75,
	trunkTop = 46,
	upperTrunkDiameter = 3.5,
	upperTrunkLength = 20,
	crownSize = 20,
	topCrownSize = 15,
	topCrownLift = 2,
	-- Branches up the tree (build 16R, from Wylie's diagram), thickest and
	-- longest at the bottom, each ending in a leaf puff: how high it leaves
	-- the trunk, how thick, how far its tip reaches out from the trunk's
	-- middle, how steeply it angles up (degrees) and its puff size. The
	-- first points away from the high deck, each next one is turned
	-- `branchTurnDegrees` more.
	branches = table.freeze({
		table.freeze({ height = 29, thickness = 3, reach = 20, riseDegrees = 27, puff = 11 }),
		table.freeze({ height = 43, thickness = 2, reach = 16, riseDegrees = 27, puff = 14 }),
		table.freeze({ height = 50, thickness = 1.7, reach = 10, riseDegrees = 39, puff = 8 }),
	}),
	branchTurnDegrees = 120,
	-- Sleeping bats (build 16S). One hangs under the long (first) branch near
	-- the trunk: `along` is how far from the trunk's middle to its tip (0 to
	-- 1). Two hang from the underside of the big leaf puff over the high
	-- deck, a jump and a bite up (build 35, Wylie: they were under the second
	-- branch, buried in the leaves): `out` studs from the trunk's middle,
	-- `turnDegrees` round it from the high deck's way. A plant on the deck under
	-- a bat, or a higher one, can bite it from anywhere on it (Wylie, build 49;
	-- MapRules.batInReach). An eaten bat is back
	-- `batRespawnSeconds` later.
	roosts = table.freeze({
		table.freeze({ branch = 1, along = 0.4 }),
		table.freeze({ out = 8, turnDegrees = 35 }),
		table.freeze({ out = 8, turnDegrees = -35 }),
	}),
	batRespawnSeconds = 5,
	-- The tall tree (build 26Y, Wylie): one big tree (`tree`, its place in
	-- `bigTrees`: the top one, nearest the conservatory) grows one more
	-- trunk piece as big as the upper trunk (`upperTrunkDiameter` by
	-- `upperTrunkLength`) on top of it, with one branch (turned
	-- `branchTurnDegrees` round from the first branch) under a round
	-- platform, and a leaf tuft on top (`tuftSize` across, its middle
	-- `tuftLift` above the new top) with `tuftFruit` still fruit balls.
	-- The puff that was on top stays, at the join.
	tallTree = table.freeze({
		tree = 1,
		branch = table.freeze({
			height = 70,
			thickness = 1.7,
			reach = 15,
			riseDegrees = 15,
			puff = 8,
		}),
		branchTurnDegrees = 60,
		tuftSize = 15,
		tuftLift = 4,
		tuftFruit = 6,
		-- A fourth deck (same octagon as the others) one jump above the
		-- high deck, its middle at `deck` ({ x, z } from the trunk), placed
		-- clear of the first branch. `deckLeaves` autumn leaves lie on it
		-- (the fallen leaves' sizes and colours).
		deck = table.freeze({ -14.8, -4.2 }),
		deckTop = 30,
		deckLeaves = 45,
		-- The round platform round the new trunk piece: top `ringTop` studs
		-- above the ground, `ringDiameter` across, `ringThickness` thick.
		ringTop = 77,
		ringDiameter = 20,
		ringThickness = 1,
		-- The sleeping bat under the tuft: `batOut` from the trunk's middle,
		-- turned `batTurnDegrees` round from the fourth deck's way. Back
		-- `batRespawnSeconds` after being eaten.
		batOut = 6.5,
		batTurnDegrees = 90,
		batRespawnSeconds = 3,
		-- The vine pull: landing on the fourth deck, a vine reaches down
		-- from the tuft (`reachSeconds`), pulls the plant up to the platform
		-- (`pullSeconds`), landing `landOut` from the trunk's middle on the
		-- plant's side and dropping onto it from `overshoot` above, then lets
		-- go and pulls back up (`letGoSeconds`). While pulled the plant
		-- passes through everything (collision group `pullGroup`).
		reachSeconds = 0.4,
		pullSeconds = 2,
		letGoSeconds = 0.3,
		landOut = 7,
		overshoot = 6,
		pullGroup = "VinePull",
		-- The vine: `vineThickness` across, `vineColour`, holding from
		-- `anchorOut` from the trunk's middle under the tuft; it wraps the
		-- plant's middle in a loop of `wrapSegments` pieces.
		vineThickness = 0.6,
		vineColour = table.freeze({ 60, 140, 50 }),
		anchorOut = 5,
		wrapSegments = 10,
		-- The camera while pulled: `cameraDistance` from the plant, turned
		-- `cameraTurnDegrees` from straight out from the trunk, `cameraLift`
		-- above it, moving there over `cameraEaseSeconds`.
		cameraDistance = 40,
		cameraTurnDegrees = 70,
		cameraLift = 4,
		cameraEaseSeconds = 0.4,
		-- Leaves that burst out each time the plant enters a leaf puff:
		-- how many, their length, colours, how fast they fly out and up,
		-- how fast they fall, and how long they last (fading at the end).
		burstLeaves = 5,
		burstLeafLength = 1.2,
		burstLeafColours = table.freeze({
			table.freeze({ 50, 130, 55 }),
			table.freeze({ 70, 155, 60 }),
			table.freeze({ 40, 110, 45 }),
		}),
		burstMinSpeed = 8,
		burstMaxSpeed = 14,
		burstUpSpeed = 5,
		burstGravity = 20,
		burstSeconds = 1.5,
		-- Each burst leaf is up to `burstLeafSpread` longer or shorter, its
		-- sideways speed drops by `burstDrag` of itself a second, it falls
		-- no faster than `burstFallSpeed` and fades over the last
		-- `burstFadeShare` of its time.
		burstLeafSpread = 0.3,
		burstDrag = 2,
		burstFallSpeed = 8,
		burstFadeShare = 0.3,
		-- The wrap's loop is `wrapShare` of the plant's width out from its
		-- middle. The pulled plant is steered back onto the path at
		-- `followGain` studs a second per stud off it. A plant counts as on
		-- the fourth deck when the deck top is within `deckSnap` under it.
		wrapShare = 0.3,
		followGain = 10,
		deckSnap = 0.6,
		-- The server takes a pull only from a plant within `checkMargin` of
		-- the deck, at most once per `pullCooldown` seconds.
		checkMargin = 4,
		pullCooldown = 2,
		-- Fly used on the platform (build 26Z, any bat): level for
		-- `flyLevelSeconds`, then a steady drop to the ground over
		-- `flyDropSeconds`; it lands once `flyLandBelow` under the start
		-- and near the ground. A plant counts as on the platform within
		-- `platformMargin` of its edge and up to `platformCheckHeight` above it.
		flyLevelSeconds = 1,
		flyDropSeconds = 11,
		flyLandBelow = 3,
		platformMargin = 1,
		platformCheckHeight = 30,
	}),
	-- Up to the next deck in one jump (build 38, Wylie: this is not a jumping
	-- game). A plant that jumps within `reach` studs of the next deck's edge,
	-- facing it within `faceDegrees`, is carried up onto it in `seconds`
	-- (longer if that is over `speed` studs a second), `lift` over the
	-- straight line. It lands `inset` in from the edge. From the ground, one
	-- within `rockReach` of the climbing rocks goes up onto their big block
	-- first (Wylie, build 49), at least `rockInset` in from its front, and
	-- the next jump goes to the low deck: a plant is on the rocks with its
	-- feet `rockFeet` up (over the grass and the lowest slab). A plant is on a deck with its feet within `snap` of the top;
	-- the next jump can come `waitSeconds` after landing. `follow` is how hard
	-- it is steered onto its way (studs a second per stud off it).
	deckHop = table.freeze({
		reach = 10,
		rockReach = 10,
		rockInset = 1.25,
		rockFeet = 4,
		faceDegrees = 70,
		seconds = 0.7,
		speed = 32,
		lift = 4,
		inset = 2.5,
		snap = 2,
		waitSeconds = 0.3,
		follow = 10,
	}),
	-- Range fruit (build 16S): the power up each big tree's fruit carries,
	-- in `bigTrees` order (top purple Wasp, left red Snake, bottom right
	-- orange Chameleon). Each tree keeps `fruitWaiting` fruit on its decks;
	-- when one is eaten the next pops out of the leaves `fruitRefillSeconds`
	-- later. A fruit lands at least `fruitDeckInset` in from a deck's edge
	-- and `fruitTrunkGap` from the trunk, never under a higher deck. It
	-- pops `fruitPopHeight` up out of the leaves (the first `fruitPopShare`
	-- of its `fruitFallSeconds`), then falls. If no leaves are over the spot it starts
	-- `fruitDropHeight` above it.
	treeFruit = table.freeze({ "wasp", "snake", "chameleon" }),
	fruitWaiting = 2,
	fruitRefillSeconds = 2,
	fruitDeckInset = 3,
	fruitTrunkGap = 2,
	fruitPopHeight = 2,
	fruitPopShare = 0.25,
	fruitFallSeconds = 1.2,
	fruitDropHeight = 12,
	fruitSpotTries = 50,
	-- Fruit for looks in each tree's leaves (no label, can't be eaten):
	-- `decorFruit` per tree, sunk `decorFruitSink` of their size into a
	-- leaf puff, on its sides or underside (`decorFruitLowest` and
	-- `decorFruitHighest` limit how far down or up the puff, -1 to 1).
	decorFruit = 20,
	decorFruitSink = 0.3,
	decorFruitLowest = -0.7,
	decorFruitHighest = 0.3,
	-- A pile of blocky Second Rise rocks beside each low deck (like Wylie's
	-- desert photo), climbed in short hops. Each piece: how far out from the
	-- deck edge (`out`, to its middle) and to the side, its width (across),
	-- depth (outwards) and height. The pile goes on the side of the low deck
	-- nearest straight out from the trunk that is clear of the other decks
	-- and the bridges, `rockGap` from the deck's corners (negative, so the
	-- big block reaches a little under the deck). While a plant stands on
	-- these rocks there is no wait between jumps.
	rockPile = table.freeze({
		-- The big block, a short hop below the low deck.
		table.freeze({ out = 3.5, side = 0, width = 7, depth = 7, height = 8.5 }),
		-- A smaller block in front, off to one side.
		table.freeze({ out = 8, side = 3, width = 5, depth = 5, height = 6.5 }),
		-- A flat slab.
		table.freeze({ out = 10.5, side = -1, width = 7, depth = 5, height = 4.5 }),
		-- A low slab at the foot.
		table.freeze({ out = 14, side = 0.5, width = 5, depth = 4, height = 2 }),
	}),
	rockGap = -2,
	-- A tall thin shard leaning on the side of the big block: where its
	-- foot is (`out`, `side`), its size, and how far it leans in.
	rockShard = table.freeze({
		out = 3.5,
		side = 4.8,
		width = 1.5,
		depth = 4,
		height = 8,
		leanDegrees = 18,
	}),
	-- Each rock is turned up to `rockTurnDegrees` either way and moved up
	-- to `rockJitter` studs, so the pile looks less tidy.
	rockTurnDegrees = 15,
	rockJitter = 0.75,
	-- Build 23: every rock by the decks (pile, shard and loose rocks) sits
	-- this much higher, so none is level with the grass.
	rockLift = 1,
	-- Loose rocks round the sides of the pile (looks only): how many, their
	-- sizes, how far out along the pile and how far to the side.
	looseRocksMin = 3,
	looseRocksMax = 4,
	looseRockMinSize = 1,
	looseRockMaxSize = 2.5,
	looseRockMinOut = 2,
	looseRockMaxOut = 14,
	looseRockMinSide = 6,
	looseRockMaxSide = 9,
	-- Loose rocks are this share of their size high, sunk this far.
	looseRockMinHeightShare = 0.5,
	looseRockMaxHeightShare = 0.9,
	looseRockSink = 0.3,
	-- Bridge planks reach `bridgeOverlap` studs into the decks,
	-- `bridgeSink` below the deck top, with smaller posts than the swamp
	-- bridge's at the plank ends. Other sizes and the sway are the swamp
	-- bridge's (Map.RopeBridge).
	bridgePostDiameter = 1,
	bridgePostHeight = 5.5,
	bridgeSag = 1.5,
	bridgeOverlap = 2,
	bridgeSink = 0.05,
	-- Small trees: how many, and how far their crowns keep from the big
	-- trees and the bridges.
	trees = 35,
	treeClearance = 4,
	-- Small tree sizes (build 16V: more varied, some much bigger): heights
	-- between `treeMinHeight` and `treeMaxHeight`, except `bigTreeShare`
	-- of them between `bigTreeMinHeight` and `bigTreeMaxHeight`. The crown
	-- is `treeCrownShare` of the height (give or take `treeCrownJitter`),
	-- the trunk `treeTrunkShare` of the height across.
	treeMinHeight = 10,
	treeMaxHeight = 26,
	bigTreeShare = 0.25,
	bigTreeMinHeight = 30,
	bigTreeMaxHeight = 42,
	treeCrownShare = 0.6,
	treeCrownJitter = 0.15,
	treeTrunkShare = 0.13,
	-- Terrain grass over the forest floor (build 16V, Map.River's ground
	-- material and colour), kept `grassLogMargin` studs back from inside
	-- the hollow logs so its blades don't poke through their floors.
	grassLogMargin = 2,
	-- Fallen autumn leaves round each big tree's trunk (build 16V):
	-- `leafCount` flat oval leaves out to `leafRingRadius` from the trunk's
	-- middle, thicker near the trunk (`leafCrowding`: higher packs them
	-- closer in), `leafLift` above the grass surface. Most are between
	-- `leafMinLength` and `leafMaxLength` long, `bigLeafShare` of them up to
	-- `bigLeafMaxLength`; each is `leafWidthShare` as wide as long.
	leafCount = 220,
	leafRingRadius = 16,
	leafCrowding = 1.6,
	leafLift = 0.15,
	leafMinLength = 0.8,
	leafMaxLength = 2.2,
	bigLeafShare = 0.15,
	bigLeafMaxLength = 4,
	leafWidthShare = 0.6,
	leafTiltDegrees = 8,
	leafColours = table.freeze({
		table.freeze({ 150, 85, 35 }),
		table.freeze({ 196, 110, 40 }),
		table.freeze({ 222, 140, 50 }),
		table.freeze({ 120, 70, 40 }),
		table.freeze({ 170, 60, 30 }),
		table.freeze({ 210, 165, 70 }),
	}),
	-- A small mud stain round each small tree's foot, like the potting
	-- shed's (Grassland.shed's mud colour, material and see-through):
	-- `treeMudShare` of the crown across, in `treeMudRings` stacked ovals
	-- each `treeMudShrink` smaller.
	treeMudShare = 0.6,
	treeMudRings = 3,
	treeMudShrink = 0.75,
	-- Hollow log branches turn round the log (towards its side, in
	-- `logBranchTurnStep` degree steps) until they are `logBridgeClearance`
	-- studs clear of every rope bridge.
	logBranchTurnStep = 5,
	logBridgeClearance = 2,
	-- Hollow logs, placed from Wylie's forest map (build 16N). `alongZ`
	-- logs run north to south, the rest east to west.
	logs = table.freeze({
		table.freeze({ x = -298, z = 100, length = 40, alongZ = true }),
		table.freeze({ x = -134, z = 171, length = 40, alongZ = false }),
		table.freeze({ x = -259, z = 260, length = 50, alongZ = false }),
		table.freeze({ x = -62, z = 280, length = 40, alongZ = true }),
	}),
	-- Inside, a log has a flat floor on the ground, `logInnerWidth` wide,
	-- `logWallHeight` high at the walls, arching to `logClearance` in the
	-- middle (a half circle when the arch rises half the width, build 16T:
	-- narrower than a Hills tunnel so it looks round). The wood is
	-- `logThickness` thick all round, in `logArchPieces` pieces each side
	-- of the arch. The inside and the cut ends are lined with lighter wood
	-- `logLining` thick; the cut ends stick out that far.
	logInnerWidth = 9,
	logWallHeight = 5.5,
	logClearance = 10,
	logThickness = 2,
	logArchPieces = 8,
	logLining = 0.3,
	barkColour = table.freeze({ 95, 70, 50 }),
	logInsideColour = table.freeze({ 175, 135, 95 }),
	-- Branches (Wylie's drawing, build 16T), all leaning towards the log's
	-- "top" end (+x, or +z for `alongZ` logs), thickest and longest at the
	-- other end. Each: where along the log (-1 the bottom end, 1 the top
	-- end), round the log (degrees from straight up, + one side, - the
	-- other), thickness and length (`low`: see logLowBranchHeight). Each leans `logBranchLeanDegrees` from
	-- straight out towards the top end, and is sunk by its own radius.
	logBranches = table.freeze({
		table.freeze({ along = -0.6, around = 90, thickness = 3, length = 11, low = true }),
		table.freeze({ along = -0.2, around = -45, thickness = 2.6, length = 9.5 }),
		table.freeze({ along = 0.15, around = 15, thickness = 2.3, length = 8 }),
		table.freeze({ along = 0.5, around = -90, thickness = 2, length = 6.5, low = true }),
	}),
	logBranchLeanDegrees = 40,
	-- A `low` branch (build 16W) comes out of the side wall near the ground,
	-- its middle `logLowBranchHeight` up, level with the ground, on the side
	-- `around` says (+90 or -90).
	logLowBranchHeight = 2.5,
	-- The broken off top of the tree (solid, Wylie's drawing), lying on the
	-- ground past the log's top end: its wide end `logTopGap` past the
	-- opening and `logTopSide` to one side (so the way in stays clear),
	-- turned `logTopTurnDegrees` away from the log's line. It is
	-- `logTopDiameter` across and `logTopLength` long (one even log since
	-- build 16W; the stepped taper looked wrong). Its branch leaves `logTopBranchAlong`
	-- (share of its length) from the wide end, out of the side away from
	-- the hollow log, level with the ground (build 16U), turned
	-- `logTopBranchTurnDegrees` out from the piece's line towards the
	-- narrow end.
	logTopGap = 10,
	logTopSide = 6,
	logTopTurnDegrees = 30,
	logTopLength = 20,
	logTopDiameter = 4.5,
	logTopBranchAlong = 0.3,
	logTopBranchThickness = 2,
	logTopBranchLength = 9,
	logTopBranchTurnDegrees = 35,
	-- A plant that grows past this level inside a log is put out at the
	-- nearer end, `logExitMargin` studs out.
	logMaxLevel = 3,
	logExitMargin = 4,
	-- Plants keep their look out of the wood (build 35, Rules/LogFit), at
	-- levels up to `logMaxLevel` and within `near` studs of a log. `headGap`
	-- studs are kept round the middle of the head and `leafGap` round petals,
	-- leaf arms and tail, both at scale 1. The limits widen by `flare` studs
	-- for each stud past an open end, so nothing jumps on the way in or out.
	logFit = table.freeze({ near = 8, headGap = 1.2, leafGap = 0.2, flare = 1.5 }),
	-- Build 22: an invisible wall across each log end (collision group
	-- `logWallGroup`) stops plants above `logMaxLevel` going in; smaller
	-- plants and everything else pass through.
	logWallGroup = "LogWall",
	-- The palisade of sharp posts round the forest's outer edges (build 19):
	-- copies of Wylie's `model` (scripts/models/build_palisade.py), one
	-- section `sectionLength` long (`modelLength` across with its outline)
	-- after another, along the left edge (`left`: z from, z to) and the
	-- bottom edge (`bottom`: x from, x to, with a gap for the gate). The
	-- logs' middle is `inset` in from the map edge, and their feet sink
	-- `sink` into the grass. The model is placed by its `body` part, whose
	-- middle is `bodyCentre` in the model's own space (feet at y 0). An
	-- invisible wall (pen wall group: only plants bump it) stands on the
	-- line, `wallHeight` tall and `wallThickness` thick. Until the model is
	-- imported each section is a plain block of `plainSize` in `plainColour`.
	palisade = table.freeze({
		model = "Palisade",
		body = "Logs",
		bodyCentre = table.freeze({ 0.047, 5.487, -0.034 }),
		sectionLength = 20,
		modelLength = 20.244,
		inset = 1.3,
		sink = 1,
		left = table.freeze({ 0, 350 }),
		bottom = table.freeze({ -350, 0 }),
		wallHeight = 12,
		wallThickness = 2,
		plainSize = table.freeze({ 20, 11, 2 }),
		plainColour = table.freeze({ 104, 70, 44 }),
		-- Part colours, from models/palisade/Palisade.json.
		colours = table.freeze({
			Logs = table.freeze({ 104, 70, 44 }),
			Tips = table.freeze({ 196, 156, 104 }),
			Outline = table.freeze({ 0, 0, 0 }),
		}),
		-- Every other section is turned round, so the repeats show less.
		flipEveryOther = true,
	}),
	-- The locked gate in the middle of the palisade's bottom edge (build 19,
	-- Wylie's reference picture): two leaves of upright logs, `leafWidth`
	-- each, `logsPerLeaf` logs `logDiameter` across with round tops. The
	-- logs are `sideHeight` tall at the posts and rise to `middleRise` more
	-- at the middle, so the pair has a round top. Two cross boards on the
	-- inside at `braceHeights`. Each leaf hangs on two big arrow shaped
	-- iron hinges (`hingeLength` long strap ending in an arrow head
	-- `arrowSize` across) at the brace heights, from a post `postDiameter`
	-- across and `postHeight` tall. The marsh gate's padlock (Map.Gate)
	-- hangs where the leaves meet (build 21; the chain is gone).
	gate = table.freeze({
		x = -175,
		leafWidth = 8,
		logsPerLeaf = 5,
		logDiameter = 1.6,
		sideHeight = 10,
		middleRise = 3,
		sink = 0.5,
		braceHeights = table.freeze({ 2.5, 7.5 }),
		braceSize = table.freeze({ 0.9, 0.35 }),
		postDiameter = 2.2,
		postHeight = 13,
		hingeLength = 5,
		hingeWidth = 0.6,
		arrowSize = 1.4,
		hingeBarrel = 0.7,
		logColour = table.freeze({ 104, 70, 44 }),
		logTopColour = table.freeze({ 150, 110, 70 }),
		braceColour = table.freeze({ 85, 55, 35 }),
		hingeColour = table.freeze({ 125, 65, 35 }),
		-- Every `bangSeconds` something on the other side hits the gate:
		-- the leaves jolt `joltDegrees` open (into the forest) over
		-- `joltOpenSeconds`, the lock stops them, and they swing back shut
		-- over `joltCloseSeconds`, with sound `bangSound` (Config/Sounds).
		bangSeconds = 15,
		joltDegrees = 6,
		joltOpenSeconds = 0.08,
		joltCloseSeconds = 0.7,
		bangSound = "gateBang",
		soundMaxDistance = 160,
		tag = "ForestGate",
	}),
})

-- Grassland: tall grass to hide in, and cow fields (laid out from Wylie's
-- revised map, build 16A).
Map.Grassland = table.freeze({
	-- Hiding grass circles, filled with grass clumps like the River
	-- quarter's patches (Map.HidingGrass; build 16D replaced the see-through
	-- domes and blade rings of builds 16A to 16C).
	grassCircles = table.freeze({
		table.freeze({ x = 146, z = 70, radius = 43 }),
		table.freeze({ x = 219, z = 177, radius = 43 }),
		table.freeze({ x = 92, z = 284, radius = 43 }),
	}),
	-- The ground: terrain grass like the River quarter's (Map.River's
	-- groundMaterial and colour; a terrain material has one colour). It
	-- runs under the grass circles and up to the pen fences: a terrain
	-- cell is left out only when its middle is more than `groundPenMargin`
	-- inside a pen (negative, so the grass reaches the fence; build 16E).
	groundPenMargin = -1,
	-- Cow pens have a dirt floor.
	penDirtColour = table.freeze({ 115, 85, 55 }),
	-- The pen fence (build 16F) is rebuilt from pieces of Wylie's Creator
	-- Store fence (ServerStorage `modelName`; its parts each have their own
	-- mesh, so it can't just be stretched): `pieces` names the part copied
	-- for each kind. Along each side, sections about `sectionLength` long
	-- (the model's rail length) run post to post, each with two rails at
	-- `railHeights` and `picketsPerSection` pickets; heights are the
	-- model's studs above its foot (`picketCentre`, `capCentre`). Heights
	-- are scaled by `heightScale` (the model stands 10 tall, too high to
	-- jump) and thicknesses by `thicknessScale`. An invisible wall
	-- `wallHeight` tall stops plants walking through; their jump clears it.
	-- (Plants jump `Plants.jumpHeight`, 7.2 studs.)
	-- One shut gate (ServerStorage `gateModelName`, scaled by `gateScale`,
	-- scripts removed) sits in the middle of the side facing the map's
	-- middle. Without the models, plain posts every `plainPostStep` stand in.
	penFence = table.freeze({
		modelName = "plot_fence",
		gateModelName = "Fence_Gate",
		pieces = table.freeze({
			post = "Back Fence Post",
			cap = "Back Fence Post - Cap",
			rail = "Back Horizontal Rail",
			picket = "Back Wooden Picket",
		}),
		sectionLength = 14.283,
		railHeights = table.freeze({ 2.32, 6.6 }),
		picketCentre = 4.21,
		capCentre = 10.12,
		picketsPerSection = 4,
		-- Rails, pickets and the gate are lifted so their middle is halfway
		-- up the visible post: from `groundShow` (the terrain grass shows
		-- about this far above the flat ground) to the post top. The rails
		-- and pickets together span the model's studs around `beamMiddle`
		-- (build 16G).
		groundShow = 1,
		beamMiddle = 4.4,
		heightScale = 0.5,
		-- The Grassland edge fence is taller: scaled so its top rail's top
		-- is level with the farm gate's top rail (Wylie, build 25N; see
		-- MapRules.fenceScaleForTop). Without the fence model it uses
		-- `edgeHeightScale`. The walls stay `wallHeight`.
		edgeHeightScale = 0.7,
		thicknessScale = 0.7,
		wallHeight = 5.5,
		wallThickness = 1,
		gateScale = 0.75,
		-- A cow walking home pushes the gate open (build 26Q): it swings
		-- `gateOpenDegrees` into the pen about its hinge end over
		-- `gateOpenSeconds`, then shuts over `gateShutSeconds` (speeding up,
		-- like a gate on a spring), with a small bounce of
		-- `gateBounceDegrees`. Sounds: parts of Wylie's Wood Drop
		-- (Sounds.ids.penGate, 3.4 s long): `gateOpenSound` the softer
		-- clunk at 0.9 s as it opens, `gateShutSound` the loud first clunk as
		-- it shuts ({ from, seconds, fade } in seconds; my picks from the
		-- sound's loudness, tune by ear). Tag `gateTag` on each pen gate.
		gateOpenDegrees = 85,
		gateOpenSeconds = 0.9,
		gateShutSeconds = 0.5,
		gateBounceDegrees = 6,
		gateBounceSeconds = 0.35,
		gateSound = "penGate",
		gateOpenSound = table.freeze({ from = 0.85, seconds = 0.6, fade = 0.15 }),
		gateShutSound = table.freeze({ from = 0.05, seconds = 0.8, fade = 0.2 }),
		gateSoundMaxDistance = 120,
		gateTag = "PenGate",
		plainPostStep = 8,
		-- The invisible walls are in collision group `wallGroup`, which only
		-- touches plants, so clicks, attack checks and ground rays (all in
		-- the Default group) pass through them. Each plant level has its own
		-- collision group, `plantGroupPrefix` and the level ("PlantLevel3");
		-- each wall group says which levels it stops (build 24).
		wallGroup = "PenWall",
		plantGroupPrefix = "PlantLevel",
	}),
	-- Hay bale stacks (build 16G), from the yellow rectangles on Wylie's
	-- map: each of `rows` is a rectangle (middle x, z; length, width;
	-- `angle` degrees from the x axis towards z, along its length) holding
	-- `stacksPerRow` stacks in a line. Each stack copies the loose pile in
	-- Wylie's Hay_Bales model: `stack` lists each bale's middle (studs
	-- along the row, across it), layer (0 is the bottom) and turn
	-- (degrees). `piles` varies each stack in a row so they don't match:
	-- `spin` degrees clockwise seen from above, `flip` mirrors it so the
	-- loose bale sits on the other side (build 16H), and `forward` moves it
	-- that many studs out of line towards the map's middle (build 16I). A bale is
	-- `baleSize` (long side, width, height; a real bale is 36 x 18 x 14)
	-- of yellow wood with a thin yellow grass cap `capThickness` on each end.
	hayBales = table.freeze({
		rows = table.freeze({
			table.freeze({ x = 233, z = 45, length = 44, width = 20, angle = -41.8 }),
			table.freeze({ x = 36, z = 232, length = 44, width = 20, angle = 48.2 }),
		}),
		stacksPerRow = 4,
		stack = table.freeze({
			table.freeze({ along = -2, across = -1.5, layer = 0, turn = 90 }),
			table.freeze({ along = 2, across = -3.5, layer = 0, turn = 0 }),
			table.freeze({ along = 2, across = 0.5, layer = 0, turn = 0 }),
			table.freeze({ along = 2, across = 4.5, layer = 0, turn = 27 }),
			table.freeze({ along = -1, across = -1.5, layer = 1, turn = 90 }),
			table.freeze({ along = 2, across = -1.5, layer = 1, turn = 90 }),
		}),
		piles = table.freeze({
			table.freeze({ spin = 90, flip = false }),
			table.freeze({ spin = 0, flip = false }),
			table.freeze({ spin = 0, flip = true, forward = 4 }),
			table.freeze({ spin = -90, flip = false }),
		}),
		baleSize = table.freeze({ 6, 3, 14 / 18 * 3 }),
		capThickness = 0.2,
		-- The bottom layer sits this far above the flat ground, on the
		-- terrain grass.
		baseLift = 0.6,
		baleColour = table.freeze({ 222, 190, 95 }),
		capColour = table.freeze({ 210, 180, 70 }),
	}),
	-- The potting shed (build 16I) on the brown box of Wylie's map: walls
	-- from (x0, z0) to (x1, z1) (long sides north and south). Like the
	-- cave it is for levels up to `maxLevel`: an open doorway `doorWidth`
	-- by `doorHeight` in each end (west and east) lets them in, a level 4
	-- (about 12 tall) is stopped by the top. Growing past `maxLevel`
	-- inside puts a plant `exitMargin` studs outside the nearer door. An
	-- open window in each long wall at each of `windows` (studs east of
	-- the middle; two since build 16J, spaced evenly in 16K) lets shots through; bites can't
	-- pass walls or windows. Heights are from the floor, whose top is
	-- `floorTop` above the flat ground (on the terrain grass).
	shed = table.freeze({
		x0 = 215,
		z0 = 260,
		x1 = 280,
		z1 = 293,
		maxLevel = 3,
		exitMargin = 6,
		floorTop = 2,
		wallHeight = 14,
		wallThickness = 1,
		roofRise = 8,
		roofOverhang = 1.5,
		roofThickness = 0.6,
		doorWidth = 8,
		doorHeight = 10,
		windows = table.freeze({ -12.2, 12.2 }),
		windowWidth = 8,
		windowHeight = 5,
		windowSill = 4.5,
		trimWidth = 0.6,
		-- Plants only collide with their middle part, so their bodies
		-- poked through the walls (build 16J). Invisible walls that only
		-- plants bump into stand `plantGap` studs out from each face.
		plantGap = 1.5,
		-- Each window has two glazed panels, hinged at its sides and swung
		-- `panelOpen` degrees outward (0 is shut): a frame of bars
		-- `panelBar` wide, a cross of bars `panelCross` wide, glass.
		panelOpen = 120,
		panelThickness = 0.3,
		panelBar = 0.4,
		panelCross = 0.25,
		doorCross = 0.3,
		glassColour = table.freeze({ 200, 225, 230 }),
		glassTransparency = 0.6,
		-- Each doorway has a door hinged at its north side, swung
		-- `doorOpen` degrees outward (most of the way back to the wall):
		-- a frame of bars `doorBar` wide, a solid lower part up to
		-- `doorPanelShare` of its height, glass above.
		doorOpen = 160,
		doorThickness = 0.4,
		doorBar = 0.6,
		doorPanelShare = 0.45,
		wallColour = table.freeze({ 170, 182, 150 }),
		trimColour = table.freeze({ 235, 230, 210 }),
		roofColour = table.freeze({ 190, 128, 85 }),
		roofMaterial = "RoofShingles",
		floorColour = table.freeze({ 95, 70, 45 }),
		floorMaterial = "Mud",
		-- A muddy stain on the grass outside each doorway (build 16K): a
		-- half oval `mudAcross` wide reaching `mudOut` out, its soft edge
		-- from `mudRings` stacked see-through ovals, each `mudShrink`
		-- smaller than the one under it.
		mudAcross = 14,
		mudOut = 6,
		mudRings = 3,
		mudShrink = 0.75,
		mudTransparency = 0.55,
		-- Studs above the grass surface, so its bumps don't poke through.
		mudLift = 0.15,
		-- Terracotta pots on the north side: each { along, out, layer,
		-- tipped }: studs east of the shed's middle, studs north of the
		-- wall, how many pots up (a pile), lying on its side or not. A pot
		-- is a body `potHeight` tall, `potRadius` wide, and a rim. The
		-- bottom pots stand `potLift` above the flat ground (the top of
		-- the terrain grass, like Map.HidingGrass.clumpLift).
		pots = table.freeze({
			table.freeze({ -23, 2.5, 0, false }),
			table.freeze({ -20.6, 2.5, 0, false }),
			table.freeze({ -18.2, 2.5, 0, false }),
			table.freeze({ -21.8, 2.5, 1, false }),
			table.freeze({ -19.4, 2.5, 1, false }),
			table.freeze({ -20.6, 2.5, 2, false }),
			table.freeze({ -15.5, 4, 0, true }),
			table.freeze({ -26, 4.5, 0, true }),
			table.freeze({ -13.5, 2.5, 0, false }),
			table.freeze({ -28, 2.5, 0, false }),
		}),
		potHeight = 2,
		potRadius = 1.1,
		potColour = table.freeze({ 190, 95, 60 }),
		potLift = 2,
		-- Grass clumps (Map.HidingGrass) `grassScale` of their size along
		-- the north wall, east of the pots: studs east of the middle.
		northGrass = table.freeze({ 8, 12, 15.5, 19, 22.5 }),
		-- Grass and a bush in among the pots, so the pile looks overgrown:
		-- each { along, out } like the pots.
		potGrass = table.freeze({
			table.freeze({ -17.3, 4.4 }),
			table.freeze({ -24.2, 4.6 }),
			table.freeze({ -29.6, 3.6 }),
		}),
		potBush = table.freeze({ -25, 1.8 }),
		potBushSpread = 1.2,
		grassScale = 0.5,
		grassOut = 2.5,
		-- Bushes along the south wall: studs east of the middle; each is
		-- `bushBalls` leafy balls `bushBallSize` across, `bushOut` studs out.
		bushes = table.freeze({ -26, -17, -9, 9, 17, 26 }),
		bushBalls = 3,
		bushBallSize = table.freeze({ 3.5, 5 }),
		bushOut = 3,
		bushColours = table.freeze({
			table.freeze({ 60, 110, 45 }),
			table.freeze({ 80, 135, 55 }),
			table.freeze({ 45, 90, 40 }),
		}),
	}),
	cowFields = table.freeze({
		table.freeze({ x = 96, z = 180, size = 90 }),
		table.freeze({ x = 280, z = 90, size = 60 }),
	}),
	-- The pen fence along the Grassland's outer edges (build 19): from the
	-- end of the Hills cliff wall down the right edge to the corner, then
	-- along the bottom edge to the forest. Each run is { x0, z0, x1, z1 }.
	edgeFence = table.freeze({
		table.freeze({ 349, 0, 349, 349 }),
		table.freeze({ 349, 349, 0, 349 }),
	}),
	-- The Grassland's gate (build 25L, Wylie's pink mark): a plain farm gate
	-- in the right edge fence (x = `line`) halfway along it, at z = `z`. It
	-- never opens. Two leaves `leafWidth` wide hang between square posts
	-- `postSize` across and `postHeight` tall; the edge fence stops at the
	-- post middles. Each leaf has `rails` flat rails (`railSize` tall and
	-- thick) evenly from `railBottom` to `railTop` above the grass, an
	-- upright stile `stileWidth` wide at each end, and a diagonal brace
	-- `braceWidth` wide from the hinge foot up to the middle top. The gap
	-- has its own invisible wall like the fence's.
	gate = table.freeze({
		line = 349,
		z = 175,
		leafWidth = 8,
		postSize = 1.2,
		postHeight = 7,
		rails = 4,
		railBottom = 0.8,
		railTop = 5.2,
		railSize = table.freeze({ 0.5, 0.25 }),
		stileWidth = 0.45,
		braceWidth = 0.45,
		woodColour = table.freeze({ 150, 128, 100 }),
		postColour = table.freeze({ 112, 88, 62 }),
		-- A steel grey chain wrapped once round the two middle stiles at
		-- `chainHeight`: `chainLinks` links `linkSize` (long, wide,
		-- thick) on an oval `chainReach` out from the stiles' faces,
		-- alternately flat and edge on.
		chainHeight = 3.3,
		chainLinks = 10,
		linkSize = table.freeze({ 0.6, 0.32, 0.1 }),
		chainReach = 0.25,
		chainColour = table.freeze({ 118, 122, 128 }),
		chainReflectance = 0.15,
		-- The bump (build 25P, Wylie): a player's plant walking into the
		-- gate (within `bumpDepth` of it) swings both leaves `bumpDegrees`
		-- out over `bumpOpenSeconds`; the chain stops them with sound
		-- `chainSound` (Config/Sounds) and they swing back shut over
		-- `bumpCloseSeconds`. At most one bump every `bumpCooldown` s.
		bumpDepth = 2,
		bumpDegrees = 6,
		bumpOpenSeconds = 0.08,
		bumpCloseSeconds = 0.7,
		bumpCooldown = 1,
		chainSound = "gateChain",
		-- Only this much of the chain sound plays, the last
		-- `chainFadeSeconds` of it fading out.
		chainSoundSeconds = 1,
		-- Seconds into the sound where playing starts (to skip any quiet
		-- lead in at the start of the clip).
		chainSoundStart = 0,
		chainFadeSeconds = 0.15,
		soundMaxDistance = 120,
		tag = "FarmGate",
		-- A mud patch in front (arena side, build 25N; replaced 25L's grey
		-- gravel), like the potting shed's door mud (Grassland.shed's mud
		-- colour, material, rings, shrink and see-through): a half oval the
		-- gate's width (both leaves) reaching `mudOut` out (build 25O: long
		-- side into the field, Wylie's blue line), laid as
		-- `mudStrips` strips `mudLift` above the terrain grass.
		mudOut = 22,
		mudStrips = 32,
		mudLift = 0.15,
		mudThickness = 0.1,
		-- One medium tree to the left of the gate seen from inside the
		-- arena (towards the conservatory end): { studs in from the fence,
		-- studs along from the gate's middle }, the forest small tree style.
		tree = table.freeze({ 8, -19 }),
		treeHeight = 18,
		treeCrown = 11,
		treeTrunk = 2.3,
		-- 3 single grass clumps (looks only, no hiding) by the right side
		-- of the mud's edge, each { studs in, studs along, height }, the
		-- heights 0.5 apart (Wylie, build 25N; the potting shed's grass is
		-- about 4.75 tall).
		-- Build 25O (Wylie's pink rings): 1 by the post, 2 further along
		-- the fence, 3 out in front between them; each 0.5 shorter.
		grass = table.freeze({
			table.freeze({ 2.5, 11, 5 }),
			table.freeze({ 2.5, 16.5, 4.5 }),
			table.freeze({ 6, 13.5, 4 }),
		}),
	}),
})

-- Keep spawned things this far from the map edge and the field edge.
Map.edgeMargin = 12
-- Random points tried when looking for a spot in a creature's area (the
-- tunnels are small, so this is generous).
Map.areaPointTries = 400

return table.freeze(Map)
