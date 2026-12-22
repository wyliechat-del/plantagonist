--[[
	River fish (build 26V): scenery only. Two schools of small fish swim
	deep in the river. They are drawn on each player's screen only (client
	side), with no collision, so nothing can touch them.

	Each school has a lead fish that swims along its stretch of the river
	and now and then picks a new heading. Every follower copies the lead
	after its own short delay, so a turn runs through the school as a
	ripple, and each follower's spot in the school drifts so they slide
	past and around each other. Motion lives in Rules/FishSchool.
]]

local RiverFish = {}

-- Look (Wylie's drawing, 2026-12-21): pointed nose, diamond body, forked
-- tail. Points are { forward, up } in studs from the fish's middle, nose
-- forward; the shape is cut into triangles, each built from two wedges.
-- Build 26Va: half as bright as Wylie's 6691aa, to show up in the water.
RiverFish.colour = table.freeze({ 51, 72, 85 }) -- 334855
RiverFish.length = 1.5
RiverFish.thickness = 0.1
-- Every fish is drawn this many times the size above (build 26W: 130%,
-- so 1.95 long; build 27H: 1.5 times that, so 2.9 long, with the school's
-- spacing below grown to match). `points` and `thickness` are at size 1.
RiverFish.size = 1.95
RiverFish.points = table.freeze({
	nose = table.freeze({ 0.75, -0.044 }),
	top = table.freeze({ 0.143, 0.207 }),
	bottom = table.freeze({ 0.148, -0.206 }),
	waistTop = table.freeze({ -0.308, 0.057 }),
	waistBottom = table.freeze({ -0.313, -0.056 }),
	tailTop = table.freeze({ -0.75, 0.302 }),
	notch = table.freeze({ -0.499, 0 }),
	tailBottom = table.freeze({ -0.715, -0.256 }),
})
RiverFish.triangles = table.freeze({
	table.freeze({ "nose", "top", "bottom" }),
	table.freeze({ "top", "waistTop", "waistBottom" }),
	table.freeze({ "top", "waistBottom", "bottom" }),
	table.freeze({ "waistTop", "tailTop", "notch" }),
	table.freeze({ "waistTop", "notch", "waistBottom" }),
	table.freeze({ "waistBottom", "notch", "tailBottom" }),
})
RiverFish.material = "SmoothPlastic"
-- Test label above each lead fish (build 26Va), seen through the water.
RiverFish.label = table.freeze({
	show = false, -- off from build 26X (Wylie)
	text = "River Fish",
	height = 2.5, -- studs above the lead fish
	width = 120, -- pixels
	tall = 30,
	textColour = table.freeze({ 255, 255, 255 }),
})
-- Thinnest a wedge may be (Roblox parts have a minimum size).
RiverFish.minPartSize = 0.01

-- The fish's middle sits this high above the riverbed (Map.groundY). The
-- river is Map.River.depth (1.6) deep.
RiverFish.swimHeight = 0.6 -- 0.4 until build 27H; clears the bigger tails

-- The schools: each roams its stretch of Map.River.centreLine, given as
-- studs along the line from its first point (the top edge). The moon
-- bridge is about 279 along and the ford about 499 (its loose rocks
-- from about 477).
RiverFish.schools = table.freeze({
	table.freeze({ from = 10, to = 266 }),
	table.freeze({ from = 293, to = 390 }),
	-- Build 26W: a third school by the ford (upstream side; downstream of
	-- the ford there are only about 35 studs before the map edge).
	table.freeze({ from = 400, to = 470 }),
})
RiverFish.perSchool = 12

-- Fish stay this far inside the water's edge (the river is 40 wide).
RiverFish.bankMargin = 7

-- Lead fish.
RiverFish.cruiseSpeed = 4
RiverFish.burstSpeed = 7.5
-- A turn of at least this many degrees starts a burst of speed, which
-- lasts this long and then eases back to cruising.
RiverFish.burstTurnDegrees = 60
RiverFish.burstTime = 0.7
RiverFish.leadTurnRate = 300 -- degrees a second
-- Every retargetMin..retargetMax seconds (or on reaching the target) the
-- lead picks a new spot to head for: targetAlongMin..targetAlongMax studs
-- further along the river, anywhere across it. With `uTurnChance` the new
-- spot is back the way it came instead.
RiverFish.retargetMin = 1.2
RiverFish.retargetMax = 3.5
RiverFish.targetAlongMin = 10
RiverFish.targetAlongMax = 30
RiverFish.uTurnChance = 0.15
RiverFish.arriveDistance = 2

-- Followers.
-- Each follower copies the lead as it was this many seconds ago (its own
-- value, picked at random), so turns ripple through the school.
RiverFish.delayMin = 0.05
RiverFish.delayMax = 0.35
RiverFish.followTurnRate = 420 -- degrees a second
-- How hard a follower closes on its spot (per second of gap).
RiverFish.spotPull = 2
RiverFish.minSpeed = 2
RiverFish.maxSpeed = 9
-- Spots: anywhere in an oval behind the lead, `schoolBack` long and
-- `schoolWide` wide, starting `schoolFront` behind the lead's middle.
RiverFish.schoolFront = 0.75
RiverFish.schoolBack = 9
RiverFish.schoolWide = 6.75
-- Each spot slides towards a new place in the oval every
-- driftMin..driftMax seconds at driftSpeed, so fish pass each other.
RiverFish.driftMin = 1.5
RiverFish.driftMax = 4
RiverFish.driftSpeed = 0.8
-- Build 26X (Wylie: less clumping): this many followers in each school
-- take spots in a ring outside the oval, out to `outerScale` times its
-- size.
RiverFish.outerFish = 2
RiverFish.outerScale = 3 -- 2 in build 26X; Wylie: stray further
-- Fish closer than `gap` push apart (studs a second at zero distance).
RiverFish.gap = 1.95 -- grown with the fish
RiverFish.gapPush = 5
-- How much lead history is kept (seconds); must cover delayMax.
RiverFish.historyTime = 0.6
-- Longest frame step fed to the schools (seconds), so a stall doesn't
-- throw them across the river.
RiverFish.maxStep = 0.1

return table.freeze(RiverFish)
