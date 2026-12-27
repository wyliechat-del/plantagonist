local Environment = require("../src/shared/Config/Environment")
local Creatures = require("../src/shared/Config/Creatures")
local HillsShape = require("../src/shared/Config/HillsShape")
local Map = require("../src/shared/Config/Map")
local Pickups = require("../src/shared/Config/Pickups")
local Plants = require("../src/shared/Config/Plants")
local MapRules = require("../src/shared/Rules/Map")
local Deciduodocus = require("../src/shared/Config/Deciduodocus")

return function(t)
	t.test("territories are the four quarters, the field is the middle", function()
		t.expectEqual(MapRules.territoryAt(Map, 200, 200), "Grassland")
		t.expectEqual(MapRules.territoryAt(Map, -200, 200), "Forest")
		t.expectEqual(MapRules.territoryAt(Map, -200, -200), "River")
		t.expectEqual(MapRules.territoryAt(Map, 200, -200), "Hills")
		t.expectEqual(MapRules.territoryAt(Map, 10, -10), "Field")
	end)

	t.test("only levels 1 and 2 may be in the field", function()
		t.expect(MapRules.canBeInField(Map, 2))
		t.expect(not MapRules.canBeInField(Map, 3))
		local x, z = MapRules.pushOut(Map, 30, 40)
		local distance = MapRules.distanceFromCentre(x, z)
		t.expectEqual(math.floor(distance + 0.5), Map.Field.radius + Map.Field.pushOutMargin)
	end)

	t.test("12 exits, 3 per territory", function()
		local angles = MapRules.exitAngles(Map)
		t.expectEqual(#angles, 12)
		t.expect(MapRules.isExitAngle(Map, 45))
		t.expect(MapRules.isExitAngle(Map, 45 + 360))
		t.expect(not MapRules.isExitAngle(Map, 0))
	end)

	t.test("river slows everyone; marsh slows only levels 4 to 6; crossings don't slow", function()
		local rx, rz = Map.River.centreLine[5][1], Map.River.centreLine[5][2]
		t.expectEqual(MapRules.areaAt(Map, rx, rz), "Water")
		t.expectEqual(MapRules.speedFactor(Map, 1, rx, rz, false), Map.River.speedFactor)
		t.expectEqual(MapRules.speedFactor(Map, 6, rx, rz, true), 1, "on a bridge")
		local pad = Map.LilyPads.positions[1]
		t.expectEqual(MapRules.areaAt(Map, pad[1], pad[2]), "Marsh")
		t.expectEqual(MapRules.speedFactor(Map, 3, pad[1], pad[2], false), 1)
		t.expectEqual(MapRules.speedFactor(Map, 4, pad[1], pad[2], false), Map.Marsh.speedFactor)
		t.expectEqual(MapRules.speedFactor(Map, 6, pad[1], pad[2], true), 1, "on a lily pad")
		t.expectEqual(MapRules.speedFactor(Map, 6, -300, -200, false), 1, "green land")
		local path = Map.Path.centreLine[4]
		t.expectEqual(MapRules.speedFactor(Map, 6, path[1], path[2], false), 1, "the path")
	end)

	t.test("all lily pads sit on the marsh, and the river stays in the River quarter", function()
		for _, pad in Map.LilyPads.positions do
			t.expect(MapRules.inMarsh(Map, pad[1], pad[2]), `pad at {pad[1]}, {pad[2]}`)
		end
		for _, point in MapRules.pointsAlong(Map.River.centreLine, 5, 0) do
			local x, z = point[1], point[2]
			if math.abs(x) < Map.halfSize and math.abs(z) < Map.halfSize then
				t.expect(
					x + Map.River.width / 2 <= 0 and z + Map.River.width / 2 <= 0,
					`river at {x}, {z}`
				)
				local clear = MapRules.distanceFromCentre(x, z) - Map.River.width / 2
				t.expect(clear > Map.Field.radius + 10, "river clear of the safe field")
			end
		end
	end)

	t.test("crossings sit on the river and the path starts at the moon bridge", function()
		for _, crossing in { Map.MoonBridge, Map.RopeBridge, Map.Ford } do
			t.expect(MapRules.inRiver(Map, crossing.x, crossing.z), "crossing over water")
		end
		local _, dx, dz =
			MapRules.closestOnLine(Map.River.centreLine, Map.MoonBridge.x, Map.MoonBridge.z)
		local first = Map.Path.centreLine[1]
		local ex, ez =
			Map.MoonBridge.x - dz * Map.MoonBridge.span / 2,
			Map.MoonBridge.z + dx * Map.MoonBridge.span / 2
		local fx, fz =
			Map.MoonBridge.x + dz * Map.MoonBridge.span / 2,
			Map.MoonBridge.z - dx * Map.MoonBridge.span / 2
		local nearest = math.min(
			math.sqrt((ex - first[1]) ^ 2 + (ez - first[2]) ^ 2),
			math.sqrt((fx - first[1]) ^ 2 + (fz - first[2]) ^ 2)
		)
		t.expect(nearest < 6, `path starts {nearest} studs from a bridge end`)
		local last = Map.Path.centreLine[#Map.Path.centreLine]
		t.expect(math.abs(last[1] - Map.Gate.x) < 1, "path ends at the gate")
	end)

	t.test("moon bridge: levels 1 to 4 fit under the middle with room to spare", function()
		local bridge = Map.MoonBridge
		local height = Plants.heightAtScale1 * Plants.scaleByLevel[bridge.passUnderMaxLevel]
		local radius = Plants.radiusAtScale1 * Plants.scaleByLevel[bridge.passUnderMaxLevel]
		for _, offset in { 0, radius * 2 } do
			local underside = MapRules.moonBridgeHeight(Map, offset) - bridge.thickness
			t.expect(
				height + bridge.headroom < underside,
				`level 4 fits {offset} studs off the middle`
			)
		end
		t.expectEqual(MapRules.moonBridgeHeight(Map, bridge.span / 2), 0, "meets the bank")
		-- Not steeper than a plant can walk.
		local slope = 4 * bridge.rise / bridge.span
		t.expect(math.deg(math.atan(slope)) < 50, "walkable slope")
	end)

	t.test("rope bridge and ford rocks stay above the water", function()
		t.expect(MapRules.ropeBridgeHeight(Map, 0) > Map.River.depth, "rope bridge middle")
		t.expect(Map.Ford.minTop > Map.River.depth, "ford rocks")
	end)

	t.test("frog hop: launch speed reaches the hop height", function()
		local gravity = 196.2
		local speed = MapRules.hopLaunchSpeed(gravity, Map.LilyPads.hopHeight)
		t.expect(math.abs(speed * speed / (2 * gravity) - Map.LilyPads.hopHeight) < 1e-6)
	end)

	t.test("three times the lily pads, all on the marsh and not overlapping", function()
		local pads = MapRules.lilyPadLayout(Map)
		t.expectEqual(#pads, #Map.LilyPads.positions * (1 + Map.LilyPads.extraPadsPer))
		local minGap = Map.LilyPads.size * (1 + Map.LilyPads.sizeVariation)
		for i, pad in pads do
			t.expect(MapRules.inMarsh(Map, pad[1], pad[2]), "on the marsh")
			for j = i + 1, #pads do
				local other = pads[j]
				t.expect(
					math.sqrt((pad[1] - other[1]) ^ 2 + (pad[2] - other[2]) ^ 2) >= minGap,
					"no overlap"
				)
			end
		end
		t.expectEqual(MapRules.lilyPadLayout(Map)[30][1], pads[30][1], "same layout every time")
	end)

	t.test("grass clumps: tall enough to hide in, waving only a little", function()
		local grass = Map.HidingGrass
		t.expect(grass.height * grass.sizeRange[1] - grass.clumpSunk >= 7.4, "taller than a plant")
		t.expect(grass.sizeRange[1] < 1 and grass.sizeRange[2] > 1, "sizes go both ways")
		t.expectEqual(#grass.bladeColours, 3)
		local most = 0
		for step = 0, 100 do
			local lean = MapRules.grassWave(Map, step * 0.1, step * 3, -step * 2)
			most = math.max(most, math.abs(lean))
		end
		t.expect(most <= math.rad(grass.waveDegrees) + 1e-9, "never leans past waveDegrees")
		t.expect(most > 0, "it waves")
		t.expect(
			MapRules.grassWave(Map, 1, 0, 0) ~= MapRules.grassWave(Map, 1, 20, 0),
			"blades apart lean differently"
		)
	end)

	t.test("terrain grass stays off the river and the hiding grass", function()
		local river = Map.River
		local point = river.centreLine[3]
		t.expect(MapRules.keepGrassGroundOff(Map, point[1], point[2]), "off the river")
		local patch = Map.HidingGrass.circles[1]
		t.expect(not MapRules.keepGrassGroundOff(Map, patch.x, patch.z), "under the hiding grass")
		local corner = Map.Marsh.outline[1]
		t.expect(MapRules.keepGrassGroundOff(Map, corner[1] - 2, corner[2]), "off the marsh edge")
		t.expect(not MapRules.keepGrassGroundOff(Map, -400, -20), "grass elsewhere")
	end)

	t.test("river reeds: on both banks, out of the water, off the crossings", function()
		local spots = MapRules.riverReedSpots(Map)
		local clumps, singles = 0, 0
		local sides = {}
		for _, spot in spots do
			local x, z = spot[1], spot[2]
			t.expect(not MapRules.inRiver(Map, x, z), "not in the water")
			t.expect(not MapRules.onPath(Map, x, z), "not on the path")
			t.expect(MapRules.territoryAt(Map, x, z) ~= "Field", "not in the safe field")
			if MapRules.territoryAt(Map, x, z) == "Hills" then
				t.expectEqual(MapRules.hillsHeight(Map, HillsShape, x, z), 0, "on flat ground")
			end
			if spot[3] == 0 then
				clumps += 1
			else
				singles += 1
			end
			-- The last stretch runs straight along z = -21.
			if x < -275 then
				sides[if z > -21 then 1 else 2] = true
			end
		end
		t.expect(clumps >= 10 and singles >= 10, "clumps with singles between")
		t.expect(sides[1] and sides[2], "both banks")
		local bridge = Map.MoonBridge
		for _, spot in spots do
			local near = (spot[1] - bridge.x) ^ 2 + (spot[2] - bridge.z) ^ 2
				< (bridge.width / 2) ^ 2
			t.expect(not near, "clear of the moon bridge")
		end
	end)

	t.test("path lights: evenly spaced beside the path, on the grass side", function()
		local spots = MapRules.pathLightSpots(Map)
		t.expectEqual(#spots, Map.PathLights.count)
		for _, spot in spots do
			local distance = MapRules.closestOnLine(Map.Path.centreLine, spot[1], spot[2])
			t.expect(distance > Map.Path.width / 2, "off the path")
			t.expect(
				not MapRules.inPolygon(Map.Marsh.outline, spot[1], spot[2]),
				"not in the marsh"
			)
		end
		local first, last = spots[1], spots[#spots]
		local gate = Map.Path.centreLine[#Map.Path.centreLine]
		local away = function(a, b)
			return math.sqrt((a[1] - b[1]) ^ 2 + (a[2] - b[2]) ^ 2)
		end
		t.expect(away(first, Map.Path.centreLine[1]) > 20, "one gap in from the bridge end")
		t.expect(away(last, gate) > 20, "one gap in from the gates")
	end)

	t.test("rope bridge sway: most in the middle, none at the posts", function()
		local half = Map.RopeBridge.length / 2
		t.expect(
			math.abs(MapRules.ropeBridgeSwayShare(Map.RopeBridge.length, 0) - 1) < 1e-9,
			"full at the middle"
		)
		t.expect(
			MapRules.ropeBridgeSwayShare(Map.RopeBridge.length, half) < 1e-9,
			"none at one end"
		)
		t.expect(
			MapRules.ropeBridgeSwayShare(Map.RopeBridge.length, -half) < 1e-9,
			"none at the other"
		)
		local quarter = MapRules.ropeBridgeSwayShare(Map.RopeBridge.length, half / 2)
		t.expect(quarter > 0.5 and quarter < 1, "a smooth curve between")
		local bridge = Map.RopeBridge
		local middle = bridge.swayPivotHeight
			* math.tan(math.rad(MapRules.ropeBridgeSwayDegrees(Map)))
		t.expect(math.abs(middle - bridge.swayStuds) < 1e-6, "the middle swings swayStuds")
	end)

	t.test("forest: decks one jump apart, bridges never over or under another deck", function()
		local forest = Map.Forest
		local layout = MapRules.forestLayout(Map)
		t.expectEqual(#layout.trees, 3)
		t.expectEqual(#layout.bridges, 3)
		local jump = Plants.jumpHeight - 0.5
		-- Climbing the rock pile: ground to the lowest rock, rock to rock,
		-- then the big rock to the low deck.
		local heights = {}
		for _, piece in forest.rockPile do
			table.insert(heights, piece.height)
		end
		table.sort(heights)
		local previous = 0
		for _, height in heights do
			t.expect(height - previous <= jump, "each rock one hop up")
			previous = height
		end
		t.expect(forest.deckTops[1] - previous <= jump, "top rock to low deck")
		t.expect(forest.deckTops[1] > Plants.jumpHeight, "low deck needs the rocks")
		local function distance(a: { number }, x: number, z: number): number
			return math.sqrt((a[1] - x) ^ 2 + (a[2] - z) ^ 2)
		end
		for _, tree in layout.trees do
			for level = 2, 3 do
				local step = forest.deckTops[level] - forest.deckTops[level - 1]
				t.expect(step <= jump and step > 0, "each deck one jump higher")
				-- Close enough to jump up to, but sticking out past the one
				-- below.
				local lower, upper = tree.decks[level - 1], tree.decks[level]
				local apart = distance({ lower.x, lower.z }, upper.x, upper.z)
				t.expect(apart < forest.deckSize and apart > forest.deckSize / 2, "decks offset")
			end
		end
		local half = Map.RopeBridge.width / 2
		local function samples(bridge: any): { { number } }
			local list = {}
			local a, b = bridge.clearFrom, bridge.clearTo
			local length = distance(a, b[1], b[2])
			local dx, dz = (b[1] - a[1]) / length, (b[2] - a[2]) / length
			for i = 0, 40 do
				local along = length * i / 40
				for _, side in { -half, 0, half } do
					table.insert(
						list,
						{ a[1] + dx * along - dz * side, a[2] + dz * along + dx * side }
					)
				end
			end
			return list
		end
		for _, bridge in layout.bridges do
			for _, point in samples(bridge) do
				for _, tree in layout.trees do
					t.expect(
						distance(tree.trunk, point[1], point[2]) > forest.trunkDiameter / 2,
						"clear of trunks"
					)
					for _, deck in tree.decks do
						t.expect(
							not MapRules.inOctagon(
								deck.x,
								deck.z,
								deck.out[1],
								deck.out[2],
								forest.deckSize,
								point[1],
								point[2]
							),
							"bridge never over or under another deck"
						)
					end
				end
			end
			for _, other in layout.bridges do
				if other ~= bridge then
					for _, point in samples(bridge) do
						t.expect(
							MapRules.distanceToSegment(
								point[1],
								point[2],
								other.clearFrom,
								other.clearTo
							) > half,
							"bridges never cross"
						)
					end
				end
			end
		end
		-- Rock piles stay out from under the higher decks.
		for _, tree in layout.trees do
			local rocks = tree.rocks
			for out = 0, MapRules.rockPileReach(Map), 1 do
				local x, z = rocks.x + rocks.out[1] * out, rocks.z + rocks.out[2] * out
				for level = 2, 3 do
					local deck = tree.decks[level]
					t.expect(
						not MapRules.inOctagon(
							deck.x,
							deck.z,
							deck.out[1],
							deck.out[2],
							forest.deckSize,
							x,
							z
						),
						"rocks not under a higher deck"
					)
				end
			end
		end
		local first = layout.trees[1].decks[1]
		t.expect(not MapRules.forestTreeClear(Map, layout, first.x, first.z, 10))
	end)

	t.test("water lilies grow beside their pads, not on them", function()
		local layout = MapRules.lilyPadLayout(Map)
		local pads = Map.LilyPads
		local radius = pads.size / 2
		for index = 1, pads.lilyFlowers do
			local x, z = MapRules.lilyFlowerSpot(Map, layout, index, radius)
			local pad = layout[index]
			local away = math.sqrt((x - pad[1]) ^ 2 + (z - pad[2]) ^ 2)
			t.expect(math.abs(away - radius - pads.flowerOffset) < 1e-6, "beside its own pad")
		end
	end)

	t.test("grassland grass circles hide plants and stay clear of the cow fields", function()
		for _, circle in Map.Grassland.grassCircles do
			t.expect(MapRules.inHidingGrass(Map, circle.x, circle.z), "hides in the middle")
			t.expectEqual(MapRules.territoryAt(Map, circle.x, circle.z), "Grassland")
			for _, field in Map.Grassland.cowFields do
				local half = field.size / 2
				local nearX = math.clamp(circle.x, field.x - half, field.x + half)
				local nearZ = math.clamp(circle.z, field.z - half, field.z + half)
				local gap = math.sqrt((circle.x - nearX) ^ 2 + (circle.z - nearZ) ^ 2)
				t.expect(gap > circle.radius, "clear of a cow field")
			end
		end
	end)

	t.test("grassland terrain grass stays off the grass circles and cow pens", function()
		local land = Map.Grassland
		for _, circle in land.grassCircles do
			t.expect(MapRules.grasslandGrassGround(Map, circle.x, circle.z), "under a circle")
		end
		for _, field in land.cowFields do
			t.expect(not MapRules.grasslandGrassGround(Map, field.x, field.z), "off a pen")
			local half = field.size / 2
			t.expect(
				MapRules.grasslandGrassGround(Map, field.x + half, field.z),
				"right up to the fence"
			)
		end
		t.expect(MapRules.grasslandGrassGround(Map, 300, 300), "grass elsewhere")
	end)

	t.test("grass clumps fill each circle without too many parts", function()
		local seed = 0
		local function random(): number
			seed = (seed * 9301 + 49297) % 233280
			return seed / 233280
		end
		local grass = Map.HidingGrass
		local total = 0
		local circles = {}
		for _, circle in grass.circles do
			table.insert(circles, circle)
		end
		for _, circle in Map.Grassland.grassCircles do
			table.insert(circles, circle)
		end
		for _, circle in circles do
			local spots = MapRules.grassClumpSpots(Map, circle, random)
			t.expect(#spots >= 60 and #spots <= 130, `about 90 clumps a circle, got {#spots}`)
			local limit = circle.radius - grass.clumpEdgeMargin + 1e-6
			for _, spot in spots do
				local distance = math.sqrt((spot[1] - circle.x) ^ 2 + (spot[2] - circle.z) ^ 2)
				t.expect(distance <= limit, "inside the circle")
			end
			total += #spots
		end
		t.expect(total <= 600, `under 600 grass parts in all, got {total}`)
	end)

	t.test("hiding grass hides levels 1 to 3 until they attack", function()
		local circle = Map.HidingGrass.circles[1]
		t.expect(MapRules.hiddenInGrass(Map, 3, circle.x, circle.z, 10, 0))
		t.expect(not MapRules.hiddenInGrass(Map, 4, circle.x, circle.z, 10, 0), "too big")
		t.expect(not MapRules.hiddenInGrass(Map, 1, circle.x, circle.z, 10, 12), "just attacked")
		t.expect(not MapRules.hiddenInGrass(Map, 1, 0, 0, 10, 0), "not in grass")
	end)

	t.test(
		"native blowfish spawn in the river, native toads in the marsh, others on land",
		function()
			t.expectEqual(MapRules.creatureArea(Map, "blowfish", true), "Water")
			t.expectEqual(MapRules.creatureArea(Map, "toad", true), "Marsh")
			t.expectEqual(MapRules.creatureArea(Map, "toad", false), "Land")
			t.expectEqual(MapRules.creatureArea(Map, "eel", true), "Wet")
			t.expect(MapRules.spawnAllowed("Wet", "Water"), "eels in the river")
			t.expect(MapRules.spawnAllowed("Wet", "Marsh"), "eels in the marsh")
			t.expect(not MapRules.spawnAllowed("Wet", "Land"), "eels not on land")
			local visitors = MapRules.visitorIds(
				{ "toad", "eel", "blowfish", "snake" },
				{ eel = true, blowfish = true }
			)
			t.expectEqual(#visitors, 2)
			local missing = MapRules.missingIds(
				{ "toad", "eel", "blowfish" },
				{ toad = 4, blowfish = 1 }
			)
			t.expectEqual(#missing, 1)
			t.expectEqual(missing[1], "eel")
			t.expectEqual(MapRules.mostCommonId({ "toad", "eel" }, { toad = 4, eel = 6 }), "eel")
			t.expectEqual(MapRules.mostCommonId({ "toad" }, {}), nil)
			local seed = 1
			local function random()
				seed = (seed * 16807 + 12345) % 2147483647
				return seed / 2147483647
			end
			for _, area in { "Water", "Marsh", "Land" } do
				for _ = 1, 20 do
					local x, z = MapRules.randomPointInArea(Map, "River", area, random)
					t.expectEqual(MapRules.areaAt(Map, x, z), area)
					t.expectEqual(MapRules.territoryAt(Map, x, z), "River")
				end
			end
		end
	)

	t.test("random points stay in their territory", function()
		local seed = 0
		local function random()
			seed = (seed * 16807 + 12345) % 2147483647
			return seed / 2147483647
		end
		for _, name in { "Grassland", "Forest", "River", "Hills" } do
			for _ = 1, 50 do
				local x, z = MapRules.randomPointIn(Map, name, random)
				t.expectEqual(MapRules.territoryAt(Map, x, z), name)
			end
		end
		local x, z = MapRules.clampToTerritory(Map, "Hills", -50, 900)
		t.expectEqual(MapRules.territoryAt(Map, x, z), "Hills")
	end)

	local function plantHeight(level)
		return Plants.heightAtScale1 * Plants.scaleByLevel[level]
	end

	t.test("forest bats: all bitable from the decks, clear of the leaves", function()
		local forest = Map.Forest
		local layout = MapRules.forestLayout(Map)
		local batSize = 3.5
		local roosts = MapRules.forestRoosts(Map, layout, batSize)
		t.expectEqual(#roosts, #layout.trees * #forest.roosts + 1)
		for index = 1, #layout.trees * #forest.roosts do
			local roost = roosts[index]
			local tree = layout.trees[roost.tree]
			local out = math.sqrt((roost.x - tree.trunk[1]) ^ 2 + (roost.z - tree.trunk[2]) ^ 2)
			t.expect(out > forest.trunkDiameter / 2 + batSize / 2, "bat clear of the trunk")
		end
		-- Each hangs over a deck, within a level 1 plant's jump and bite,
		-- and isn't buried in a leaf puff (build 35).
		for index = 1, #layout.trees * #forest.roosts do
			local roost = roosts[index]
			local tree = layout.trees[roost.tree]
			local level = MapRules.forestDeckAt(Map, tree, roost.x, roost.z)
			t.expect(level ~= nil, "bat hangs over a deck")
			for _, puff in tree.puffs do
				local gap = math.sqrt(
					(roost.x - puff.x) ^ 2 + (roost.y - puff.y) ^ 2 + (roost.z - puff.z) ^ 2
				) - puff.size / 2
				t.expect(gap > 0.5, `bat {index} is {gap} from the leaves`)
			end
			local deck = tree.decks[level :: number]
			local bottom = roost.y - batSize / 2
			t.expect(
				deck.top + plantHeight(1) + Plants.jumpHeight + 9 > bottom,
				"level 1 reaches it with a jump"
			)
			t.expect(bottom - deck.top > plantHeight(3), "level 3 fits under it")
		end
	end)

	t.test("tall tree: fourth deck, platform, bat and vine pull", function()
		local forest = Map.Forest
		local info = forest.tallTree
		local layout = MapRules.forestLayout(Map)
		local tree = layout.trees[info.tree]
		local tall = tree.tall
		t.expect(tall ~= nil, "the tall tree has its extra parts")
		for index, other in layout.trees do
			if index ~= info.tree then
				t.expect(other.tall == nil, "only one tall tree")
			end
		end
		-- The tall tree is the big tree nearest the middle.
		local function fromMiddle(other)
			return math.sqrt(other.trunk[1] ^ 2 + other.trunk[2] ^ 2)
		end
		for _, other in layout.trees do
			t.expect(fromMiddle(tree) <= fromMiddle(other), "nearest the conservatory")
		end
		-- The extra trunk piece is as big as the upper trunk.
		t.expectEqual(tall.top - tall.base, forest.upperTrunkLength)
		-- The fourth deck is one deck step above the high deck.
		local high = tree.decks[3]
		t.expectEqual(tall.deck.top - high.top, forest.deckTops[3] - forest.deckTops[2])
		-- Part of the high deck is out from under it, to jump up from.
		local open = 0
		for dx = -12, 12, 1 do
			for dz = -12, 12, 1 do
				local x, z = high.x + dx, high.z + dz
				if
					MapRules.inOctagon(
						high.x,
						high.z,
						high.out[1],
						high.out[2],
						forest.deckSize,
						x,
						z,
						1
					) and not MapRules.onTallDeck(Map, tall, x, z, -2)
				then
					open += 1
				end
			end
		end
		t.expect(open > 80, "room on the high deck to jump up from")
		-- No branch lies across the fourth deck within a tall plant's height.
		local branches = table.clone(tree.branches)
		table.insert(branches, tall.branch)
		for _, branch in branches do
			for share = 0, 1, 0.02 do
				local x = branch.base[1] + (branch.tip[1] - branch.base[1]) * share
				local y = branch.base[2] + (branch.tip[2] - branch.base[2]) * share
				local z = branch.base[3] + (branch.tip[3] - branch.base[3]) * share
				local fromTrunk = math.sqrt((x - tree.trunk[1]) ^ 2 + (z - tree.trunk[2]) ^ 2)
				if
					fromTrunk > forest.trunkDiameter / 2
					and MapRules.onTallDeck(Map, tall, x, z, -branch.thickness / 2)
				then
					t.expect(
						y - branch.thickness / 2 > tall.deck.top + plantHeight(3),
						"branch clear of the deck"
					)
				end
			end
		end
		-- The platform sits above the old top puff, on the new trunk piece,
		-- with the new branch and its puff under it.
		local oldTop = tree.puffs[2]
		t.expect(
			tall.ringTop - info.ringThickness > oldTop.y + oldTop.size / 2,
			"platform above the old top puff"
		)
		t.expect(tall.ringTop < tall.top, "platform on the new trunk piece")
		local tip = tall.branch.tip
		local tipOut = math.sqrt((tip[1] - tree.trunk[1]) ^ 2 + (tip[3] - tree.trunk[2]) ^ 2)
		t.expect(
			tipOut - tall.branch.puff / 2 > tall.ringRadius
				or tip[2] + tall.branch.puff / 2 < tall.ringTop - info.ringThickness,
			"new branch puff clear of the platform"
		)
		-- The bat hangs over the platform, within reach of a level 1 plant.
		local batSize = 3.5
		local roosts = MapRules.forestRoosts(Map, layout, batSize)
		local bat = roosts[#roosts]
		t.expectEqual(bat.tree, info.tree)
		t.expectEqual(bat.respawnSeconds, info.batRespawnSeconds)
		local batOut = math.sqrt((bat.x - tree.trunk[1]) ^ 2 + (bat.z - tree.trunk[2]) ^ 2)
		t.expect(batOut < tall.ringRadius, "bat over the platform")
		t.expect(batOut > forest.upperTrunkDiameter / 2 + batSize / 2, "bat clear of the trunk")
		local bottom = bat.y - batSize / 2
		t.expect(bottom > tall.ringTop + plantHeight(1), "level 1 fits under the bat")
		t.expect(
			bottom < tall.ringTop + plantHeight(1) + Plants.jumpHeight + 9,
			"level 1 reaches the bat"
		)
		-- The pull starts at the plant and ends on the platform, rising
		-- all the way up first.
		local lift = 3
		local startX, startZ =
			tall.deck.x + tall.deck.out[1] * 6, tall.deck.z + tall.deck.out[2] * 6
		local start = { startX, tall.deck.top + lift, startZ }
		local landing, anchor = MapRules.vinePullEnds(Map, tree, startX, startZ, lift)
		t.expectEqual(landing[2], tall.ringTop + lift)
		local landOut =
			math.sqrt((landing[1] - tree.trunk[1]) ^ 2 + (landing[3] - tree.trunk[2]) ^ 2)
		t.expect(landOut < tall.ringRadius, "lands on the platform")
		t.expect(anchor[2] > tall.ringTop, "the vine holds on above the platform")
		local x0, y0, z0 = MapRules.vinePullAt(start, landing, info.overshoot, 0)
		t.expect(
			math.abs(x0 - start[1]) + math.abs(y0 - start[2]) + math.abs(z0 - start[3]) < 1e-6,
			"starts at the plant"
		)
		local x1, y1, z1 = MapRules.vinePullAt(start, landing, info.overshoot, 1)
		t.expect(
			math.abs(x1 - landing[1]) + math.abs(y1 - landing[2]) + math.abs(z1 - landing[3]) < 1e-6,
			"ends on the platform"
		)
		local _, yMid = MapRules.vinePullAt(start, landing, info.overshoot, 0.5)
		t.expect(yMid > start[2] and yMid < landing[2] + info.overshoot * 2, "goes up")
		-- Standing on the platform counts as on it; the deck below does not.
		t.expect(
			MapRules.onTopPlatform(Map, tree, landing[1], landing[2], landing[3]),
			"on the platform"
		)
		t.expect(
			not MapRules.onTopPlatform(Map, tree, start[1], start[2], start[3]),
			"the deck is not the platform"
		)
		-- The deck is in the small trees' way, and fruit never lands under it.
		t.expect(
			not MapRules.forestTreeClear(Map, layout, tall.deck.x, tall.deck.z, 4),
			"no small tree in the deck"
		)
	end)

	t.test("forest fruit: lands on a deck, off the trunk, not under another deck", function()
		local forest = Map.Forest
		local layout = MapRules.forestLayout(Map)
		t.expectEqual(#forest.treeFruit, #layout.trees)
		local seed = 7
		local function random()
			seed = (seed * 16807) % 2147483647
			return seed / 2147483647
		end
		for _, tree in layout.trees do
			local levels = {}
			for _ = 1, 200 do
				local x, top, z = MapRules.forestFruitSpot(Map, tree, random)
				t.expect(x ~= nil, "found a spot")
				local level = MapRules.forestDeckAt(Map, tree, x :: number, z :: number)
				t.expect(level ~= nil and tree.decks[level].top == top, "on the deck it says")
				levels[level :: number] = true
				for upper = (level :: number) + 1, 3 do
					local above = tree.decks[upper]
					t.expect(
						not MapRules.inOctagon(
							above.x,
							above.z,
							above.out[1],
							above.out[2],
							forest.deckSize,
							x :: number,
							z :: number
						),
						"not under a higher deck"
					)
				end
				local start =
					MapRules.forestFruitStart(Map, tree, x :: number, top :: number, z :: number)
				t.expect(start > (top :: number) + plantHeight(3), "pops out well above the deck")
			end
			t.expect(levels[1] and levels[2] and levels[3], "lands on all three decks")
		end
		t.expectEqual(MapRules.fruitFallHeight(40, 12, 2, 0.25, 0), 40)
		t.expectEqual(MapRules.fruitFallHeight(40, 12, 2, 0.25, 1), 12)
		t.expect(MapRules.fruitFallHeight(40, 12, 2, 0.25, 0.2) > 40, "pops up first")
		-- A plant on the deck touches it; one on the ground under it doesn't.
		local share = 0.75
		t.expect(MapRules.canTouchRaised(12 + plantHeight(3) / 2, plantHeight(3), 12.8, share))
		t.expect(
			not MapRules.canTouchRaised(plantHeight(3) / 2, plantHeight(3), 12.8, share),
			"not through the planks"
		)
	end)

	t.test(
		"Golden Apple: in the forest, outside the safe field, clear of its big things",
		function()
			local apple = Pickups.goldenApple
			t.expectEqual(MapRules.territoryAt(Map, apple.x, apple.z), "Forest")
			local out = MapRules.distanceFromCentre(apple.x, apple.z)
			t.expect(out > Map.Field.radius + Map.Field.pushOutMargin + apple.size)
			local layout = MapRules.forestLayout(Map)
			t.expect(MapRules.forestTreeClear(Map, layout, apple.x, apple.z, apple.clear))
		end
	)

	t.test("pickups: eaten standing by one, also on terrain grass, not from up high", function()
		-- Terrain grass stands about this much over the ground the ray finds.
		local grass = Map.HidingGrass.clumpLift
		for _, scale in Plants.scaleByLevel do
			local height = Plants.rootHeight * scale
			local function near(feet: number): boolean
				return MapRules.feetDownAt(feet + height, height, 0, Pickups.levelHeight)
			end
			t.expect(near(0), "on the flat ground")
			t.expect(near(grass), "on terrain grass")
			t.expect(near(-1), "a little downhill of it")
			t.expect(not near(grass + Plants.jumpHeight), "at the top of a jump")
			t.expect(not near(Map.Forest.deckTops[1]), "on a deck over it")
		end
	end)

	t.test("hollow logs: branches lean to the top end, fallen top clear of the way in", function()
		local forest = Map.Forest
		for _, log in forest.logs do
			local previous = math.huge
			for _, branch in forest.logBranches do
				local base, tip = MapRules.logBranch(Map, log, branch)
				local baseAlong = MapRules.logLocal(log, base[1], base[3])
				local tipAlong = MapRules.logLocal(log, tip[1], tip[3])
				t.expect(tipAlong > baseAlong, "leans to the top end")
				local lowest = if branch.low
					then Map.groundY + branch.thickness / 2
					else Map.groundY + forest.logWallHeight
				t.expect(tip[2] >= lowest, "points up or level, not into the ground")
				t.expect(math.abs(tipAlong) < log.length / 2 + branch.length, "stays near the log")
				t.expect(branch.thickness < previous, "thinner towards the top end")
				previous = branch.thickness
			end
			local layout = MapRules.forestLayout(Map)
			for _, branch in forest.logBranches do
				local around = MapRules.logBranchAround(Map, layout, log, branch)
				local base, tip = MapRules.logBranch(Map, log, branch, around)
				t.expect(
					MapRules.branchClearOfBridges(Map, layout, base, tip, branch.thickness),
					"branch clear of the rope bridges"
				)
				t.expect(math.abs(around) <= 90, "no branch points into the ground")
			end
			t.expect(not MapRules.forestGrassGround(Map, log.x, log.z), "no terrain grass in a log")
			local topBase, topTip = MapRules.logTopPiece(Map, log)
			-- The way in: the opening and the spot a plant is put out at.
			local half = forest.logInnerWidth / 2
			for along = log.length / 2, log.length / 2 + forest.logExitMargin + 2 do
				for across = -half, half, 1 do
					local x = if log.alongZ then log.x + across else log.x + along
					local z = if log.alongZ then log.z + along else log.z + across
					t.expect(
						MapRules.distanceToSegment(x, z, topBase, topTip)
							> forest.logTopDiameter / 2,
						"fallen top leaves the way in clear"
					)
				end
			end
			local baseAlong = MapRules.logLocal(log, topBase[1], topBase[2])
			t.expect(baseAlong > log.length / 2, "in front of the top end")
		end
	end)

	t.test("tunnels fit levels 1 to 3 under the arch, logs the same", function()
		local hills = Map.Hills
		t.expect(plantHeight(3) < hills.tunnelClearance, "level 3 fits a tunnel")
		t.expect(plantHeight(4) > hills.tunnelClearance, "level 4 doesn't")
		-- Level 3 still fits with its side against the wall.
		local radius = Plants.radiusAtScale1 * Plants.scaleByLevel[3]
		local atSide = MapRules.archHeight(
			hills.tunnelWallHeight,
			hills.tunnelClearance,
			hills.tunnelArchReach,
			radius
		)
		t.expect(atSide > plantHeight(3), "level 3 fits beside the wall")
		t.expectEqual(MapRules.archHeight(7, 10, 6, 0), 7)
		t.expectEqual(MapRules.archHeight(7, 10, 6, 6), 10)
		t.expectEqual(MapRules.archHeight(7, 10, 6, 20), 10)
		local forest = Map.Forest
		t.expect(plantHeight(forest.logMaxLevel) < forest.logClearance, "level 3 fits a log")
		t.expect(plantHeight(forest.logMaxLevel + 1) > forest.logClearance, "level 4 doesn't")
		t.expectEqual(forest.logClearance, hills.tunnelClearance, "logs as high as tunnels")
		t.expectEqual(
			forest.logClearance - forest.logWallHeight,
			forest.logInnerWidth / 2,
			"log arch is a half circle"
		)
		local inLog = MapRules.archHeight(
			forest.logWallHeight,
			forest.logClearance,
			forest.logInnerWidth / 2,
			radius
		)
		t.expect(inLog > plantHeight(3), "level 3 fits beside a log wall")
		-- Put out past the nearer end, and only from inside.
		local log = forest.logs[2]
		local x, z = MapRules.hollowLogExit(Map, log.x + log.length / 2 - 3, 4, log.z)
		t.expectEqual(x, log.x + log.length / 2 + forest.logExitMargin)
		t.expectEqual(z, log.z)
		t.expectEqual(
			MapRules.hollowLogExit(Map, log.x, forest.logClearance + 3, log.z),
			nil,
			"on top"
		)
		t.expectEqual(MapRules.hollowLogExit(Map, log.x, 4, log.z + 20), nil, "outside")
		-- Creatures go in and out of a log only through its ends (log 2
		-- runs east to west, so its sides face north and south).
		local wall = forest.logInnerWidth / 2 + forest.logThickness / 2
		t.expect(
			MapRules.crossesLogWall(Map, log.x, log.z + wall + 3, log.x, log.z + wall + 2, 1),
			"into the side wall"
		)
		t.expect(
			MapRules.crossesLogWall(Map, log.x, log.z, log.x, log.z + 20, 1),
			"straight through the side"
		)
		t.expect(
			not MapRules.crossesLogWall(
				Map,
				log.x + log.length / 2 + 2,
				log.z,
				log.x + log.length / 2 - 1,
				log.z,
				1
			),
			"in through the end"
		)
		t.expect(
			not MapRules.crossesLogWall(Map, log.x, log.z, log.x + 1, log.z, 1),
			"along inside"
		)
		t.expect(
			not MapRules.crossesLogWall(Map, log.x, log.z + wall, log.x, log.z + wall + 0.5, 1),
			"out of a wall it is stuck in"
		)
		-- The cross section: flat floor, the arch peaks at the clearance.
		local inner, outer = MapRules.hollowLogSection(Map, 0)
		t.expectEqual(#inner, #outer)
		t.expectEqual(inner[1][2], 0)
		local top = inner[forest.logArchPieces + 2]
		t.expect(
			math.abs(top[2] - forest.logClearance) < 1e-6 and math.abs(top[1]) < 1e-6,
			"arch top"
		)
	end)

	t.test("rises: First over the tunnels, Second one jump more, Third blocks", function()
		local hills = Map.Hills
		local heights = hills.riseHeights
		t.expect(
			heights[1] >= hills.tunnelClearance + 2,
			"First Rise is a stud over the tunnel roof"
		)
		t.expect(heights[2] - heights[1] < Plants.jumpHeight, "Second Rise is one more jump")
		t.expect(heights[3] - heights[2] > Plants.jumpHeight, "Third Rise can't be jumped")
		t.expect(heights[3] - heights[2] > Plants.flyHeight - 12, "bats can't fly over it")
		-- The pillar right of centre has its own heights.
		local pillar = hills.pillar
		t.expectEqual(MapRules.riseHeight(Map, 3, pillar.x, pillar.z), pillar.heights[3])
		t.expectEqual(MapRules.riseHeight(Map, 1, 200, -300), heights[1])
		t.expectEqual(MapRules.hillsLayer(HillsShape, pillar.x, pillar.z), 3)
		t.expectEqual(MapRules.hillsHeight(Map, HillsShape, pillar.x, pillar.z), pillar.heights[3])
	end)

	t.test("rock over tunnels and the cave sits above the arch on terrain cells", function()
		local hills = Map.Hills
		t.expectEqual(hills.tunnelRockBottom % hills.terrainCell, 0)
		t.expectEqual(hills.caveRockBottom % hills.terrainCell, 0)
		t.expect(hills.tunnelRockBottom > hills.tunnelClearance, "rock above the tunnel arch")
		t.expect(hills.caveRockBottom > hills.caveClearance, "rock above the cave arch")
		t.expect(hills.caveRockTop > hills.caveRockBottom, "the cave is covered")
		t.expect(hills.riseHeights[1] >= hills.tunnelRockBottom, "First Rise covers a tunnel")
		-- Bottom left hill: no terrain cell reaches into its tunnel, and the
		-- tunnel walls reach the nearest terrain cell.
		local ridge = HillsShape.ridge
		local cellReach = hills.terrainCell / 2 * (math.abs(ridge.dx) + math.abs(ridge.dz))
		t.expect(hills.ridgeWallWidth >= 2 * cellReach, "tunnel walls meet the hill's rock")
		for j, row in MapRules.hillsGrid(Map, HillsShape) do
			for i, entry in row do
				local x, z = (i - 0.5) * hills.terrainCell, -(j - 0.5) * hills.terrainCell
				local _, along, across = MapRules.ridgeOffset(HillsShape, x, z)
				if entry[2] > 0 and math.abs(along) <= ridge.length / 2 then
					t.expect(
						math.abs(across) - cellReach >= hills.ridgeTunnelWidth / 2,
						"no rock in the bottom left hill's tunnel"
					)
				end
			end
		end
		local grid = MapRules.hillsGrid(Map, HillsShape)
		for j, row in grid do
			for i, entry in row do
				local x, z = (i - 0.5) * hills.terrainCell, -(j - 0.5) * hills.terrainCell
				if entry[1] > 0 then
					t.expect(
						MapRules.inTunnel(Map, HillsShape, x, z),
						"raised rock only over tunnels"
					)
				end
			end
		end
		-- A tunnel cell is a few studs from a wall; deep in the cave is far.
		t.expect(
			MapRules.distanceToCells(Map, grid, 150, -250, 12, MapRules.isWallCell, true) < 8,
			"tunnel walls are close"
		)
	end)

	t.test("walls shut every tunnel mouth to plants too big for them", function()
		local hills = Map.Hills
		local walls = MapRules.tunnelWalls(Map, HillsShape)
		t.expectEqual(#walls, 6)
		local grid = MapRules.hillsGrid(Map, HillsShape)
		local cell = hills.terrainCell
		local function kind(x: number, z: number): string
			local onRidge, _, across = MapRules.ridgeOffset(HillsShape, x, z)
			if onRidge then
				if math.abs(across) <= hills.ridgeTunnelWidth / 2 then
					return "tunnel"
				elseif math.abs(across) <= MapRules.ridgeBandHalf(Map) then
					return "rock"
				end
			end
			local row = grid[math.floor(-z / cell) + 1]
			local entry = row and row[math.floor(x / cell) + 1]
			if entry == nil or entry[2] == 0 then
				return "open"
			end
			return if entry[1] > 0 then "tunnel" else "rock"
		end
		local function shut(x: number, z: number): boolean
			for _, wall in walls do
				local rx, rz = x - wall.x, z - wall.z
				if
					math.abs(rx * wall.dx + rz * wall.dz) <= wall.width / 2
					and math.abs(rx * wall.dz - rz * wall.dx) <= hills.tunnelWallThickness / 2
				then
					return true
				end
			end
			return false
		end
		-- Walking from inside each tunnel, open ground is never reached.
		local ridge = HillsShape.ridge
		for _, from in { { 284, -120 }, { 120, -265 }, { ridge.x, ridge.z } } do
			t.expectEqual(kind(from[1], from[2]), "tunnel")
			local seen = {}
			local queue = { from }
			local head = 1
			local out = false
			while head <= #queue and not out do
				local x, z = queue[head][1], queue[head][2]
				head += 1
				out = kind(x, z) == "open"
				for _, d in { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } } do
					local nx, nz = x + d[1], z + d[2]
					local key = nx * 1000 + nz
					if not seen[key] and kind(nx, nz) ~= "rock" and not shut(nx, nz) then
						seen[key] = true
						table.insert(queue, { nx, nz })
					end
				end
			end
			t.expect(not out, `a way out of the tunnel at {from[1]}, {from[2]}`)
			t.expect(head > 300, "it looked round the tunnel")
		end
		-- A plant put out of a tunnel lands clear of the walls.
		local x, z = MapRules.tunnelExit(Map, HillsShape, 284, -140)
		t.expect(x ~= nil and z ~= nil and not shut(x, z), "clear of the wall")
	end)

	t.test("hills areas: rises, tunnels, cave and the bottom left hill", function()
		t.expectEqual(
			MapRules.areaAt(Map, Map.Hills.pillar.x, Map.Hills.pillar.z, HillsShape),
			"ThirdRise"
		)
		t.expectEqual(MapRules.areaAt(Map, 230, -110, HillsShape), "Land") -- Second Rise
		t.expectEqual(MapRules.areaAt(Map, 200, -300, HillsShape), "Land") -- ground
		t.expectEqual(MapRules.areaAt(Map, 150, -250, HillsShape), "Tunnel")
		local cave = HillsShape.caveRooms[1]
		local cx, cz = 0, 0
		for _, corner in cave do
			cx += corner[1] / #cave
			cz += corner[2] / #cave
		end
		t.expect(MapRules.inCave(HillsShape, cx, cz), "cave middle is in the cave")
		t.expectEqual(MapRules.areaAt(Map, cx, cz, HillsShape), "Tunnel")
		local bottom, top = MapRules.hillsRock(Map, HillsShape, cx, cz)
		t.expectEqual(bottom, Map.Hills.caveRockBottom)
		t.expect(top >= Map.Hills.caveRockTop, "cave roof is covered")
		local ridge = HillsShape.ridge
		local rise = Map.Hills.riseHeights[1]
		t.expectEqual(MapRules.areaAt(Map, ridge.x, ridge.z, HillsShape), "Tunnel")
		t.expectEqual(MapRules.hillsHeight(Map, HillsShape, ridge.x, ridge.z), rise)
		-- Off the tunnel, the hill is First Rise rock.
		local patch = Map.Hills.firstHill.rockPatches[3]
		local px, pz = (patch[1][1] + patch[3][1]) / 2, (patch[1][2] + patch[3][2]) / 2
		t.expect(MapRules.onFirstHill(Map, HillsShape, px, pz), "patch is on the hill")
		local _, hillTop, hillLayer = MapRules.hillsRock(Map, HillsShape, px, pz)
		t.expectEqual(hillTop, rise)
		t.expectEqual(hillLayer, 1)
		t.expectEqual(MapRules.hillsHeight(Map, HillsShape, px, pz), rise)
		t.expect(
			not MapRules.onFirstHill(Map, HillsShape, ridge.x - 40, ridge.z + 40),
			"off the hill"
		)
		t.expectEqual(MapRules.areaAt(Map, 150, -250), "Land")
	end)

	t.test("ramps climb from the ground to the First Rise in pieces", function()
		local rise = Map.Hills.riseHeights[1]
		local sections = MapRules.rampSections(Map, HillsShape)
		local ramps, extends = table.clone(HillsShape.ramps), {}
		for _ in HillsShape.ramps do
			table.insert(extends, Map.Hills.rampExtend)
		end
		for _, ramp in Map.Hills.firstHill.ramps do
			table.insert(ramps, ramp)
			table.insert(extends, Map.Hills.firstHill.rampExtend)
		end
		t.expectEqual(#sections, #ramps * 3)
		for index, ramp in ramps do
			local hx = (ramp.high[1][1] + ramp.high[2][1]) / 2
			local hz = (ramp.high[1][2] + ramp.high[2][2]) / 2
			local lx = (ramp.low[1][1] + ramp.low[2][1]) / 2
			local lz = (ramp.low[1][2] + ramp.low[2][2]) / 2
			local length = math.sqrt((hx - lx) ^ 2 + (hz - lz) ^ 2)
			local ux, uz = (hx - lx) / length, (hz - lz) / length
			local total = length + extends[index]
			-- Height of this ramp's own pieces (ramps may meet at the foot).
			local function at(share)
				local x, z = hx - ux * total * (1 - share), hz - uz * total * (1 - share)
				local best = 0
				for _, section in sections do
					if section.ramp == index then
						local rx, rz = x - section.x, z - section.z
						local along = rx * section.ax + rz * section.az
						local across = -rx * section.az + rz * section.ax
						if
							math.abs(along) <= section.length / 2
							and math.abs(across) <= section.width / 2
						then
							local height = section.low
								+ (section.high - section.low) * (along / section.length + 0.5)
							best = math.max(best, height)
						end
					end
				end
				return best
			end
			t.expect(at(0.01) < 0.5, `ramp {index} starts at the ground`)
			t.expect(math.abs(at(0.99) - rise) < 0.6, `ramp {index} ends at the First Rise`)
			local last = -1
			for step = 1, 19 do
				local height = at(step / 20)
				t.expect(height >= last - 0.3, `ramp {index} keeps climbing`)
				last = height
			end
			-- Not too steep to walk up.
			for _, section in sections do
				local slope = math.deg(math.atan((section.high - section.low) / section.length))
				t.expect(slope < 30, "ramp slope under 30 degrees")
			end
			t.expectEqual(
				MapRules.hillsHeight(Map, HillsShape, hx + ux * 4, hz + uz * 4),
				rise,
				"the First Rise starts past the top"
			)
			t.expect(
				not MapRules.inField(Map, hx - ux * total, hz - uz * total),
				`ramp {index} stays out of the safe field`
			)
		end
	end)

	t.test("cliff sand wanders between its widths", function()
		local low, high = math.huge, -math.huge
		for x = 0, 350, 7 do
			for z = -350, 0, 7 do
				local width = MapRules.cliffSandWidth(Map, x, z)
				low, high = math.min(low, width), math.max(high, width)
			end
		end
		t.expect(low >= Map.Hills.cliffSandMinWidth, "not under the min")
		t.expect(high <= Map.Hills.cliffSandMaxWidth, "not over the max")
		t.expect(high - low > 4, "the width changes")
	end)

	t.test("a plant too big for the tunnels gets out at the nearest way out", function()
		local cave = HillsShape.caveRooms[1]
		local cx, cz = 0, 0
		for _, corner in cave do
			cx += corner[1] / #cave
			cz += corner[2] / #cave
		end
		local ridge = HillsShape.ridge
		for _, start in { { cx, cz }, { 150, -250 }, { ridge.x, ridge.z } } do
			local x, z = MapRules.tunnelExit(Map, HillsShape, start[1], start[2])
			t.expect(x ~= nil and z ~= nil, `a way out from {start[1]}, {start[2]}`)
			if x and z then
				t.expect(not MapRules.inTunnel(Map, HillsShape, x, z), "out of the tunnel")
				t.expectEqual(MapRules.hillsHeight(Map, HillsShape, x, z), 0)
			end
		end
		-- The bottom left hill's tunnel: out of one of its two ends.
		local x, z = MapRules.tunnelExit(Map, HillsShape, ridge.x, ridge.z)
		local _, along = MapRules.ridgeOffset(HillsShape, x :: number, z :: number)
		t.expect(math.abs(along) > ridge.length / 2, "out of an end, not through the wall")
		t.expectEqual(MapRules.tunnelExit(Map, HillsShape, 200, -300), nil)
	end)

	t.test("cave lanterns: two on each long wall, at the wall, facing in", function()
		local grid = MapRules.hillsGrid(Map, HillsShape)
		local spots = MapRules.caveLanternSpots(Map, HillsShape, grid)
		t.expectEqual(#spots, 2 * Map.Hills.caveLanternsPerWall)
		local cell = Map.Hills.terrainCell
		for _, spot in spots do
			local x, z, nx, nz = spot[1], spot[2], spot[3], spot[4]
			-- Its spot (just in from the wall) is under the cave's rock.
			local ix, iz = x + nx * 0.1, z + nz * 0.1
			local under = grid[math.floor(-iz / cell) + 1][math.floor(ix / cell) + 1]
			t.expect(under[1] > 0, "lantern is under the cave rock")
			t.expect(
				MapRules.distanceToCells(Map, grid, x, z, 4, MapRules.isWallCell, true) < 0.5,
				"lantern is at the wall"
			)
			-- A lantern's light hangs inside the cave, not in the rock.
			local hx, hz = x + nx * 2, z + nz * 2
			local entry = grid[math.floor(-hz / cell) + 1][math.floor(hx / cell) + 1]
			t.expect(not MapRules.isWallCell(entry), "lantern hangs in the open")
		end
		-- Two walls: the spots on each side face opposite ways.
		t.expect(spots[1][3] * spots[3][3] + spots[1][4] * spots[3][4] < 0, "opposite walls")
	end)

	t.test("land creatures may go on the First Rise, not in tunnels", function()
		t.expect(MapRules.creatureAllowed("Land", "FirstRise"), "land on First Rise")
		t.expect(not MapRules.creatureAllowed("Land", "Tunnel"), "land not in tunnels")
		t.expect(not MapRules.creatureAllowed("Land", "ThirdRise"), "nothing on the Third Rise")
		t.expect(not MapRules.creatureAllowed("FirstRise", "Land"), "First Rise creatures stay up")
		t.expect(MapRules.creatureAllowed("Tunnel", "Land"), "bats wander out of the tunnels")
		t.expect(not MapRules.spawnAllowed("Tunnel", "Land"), "but spawn in them")
		t.expectEqual(MapRules.creatureArea(Map, "bat", true), "Tunnel")
		t.expectEqual(MapRules.creatureArea(Map, "snake", true), "Land") -- snakes roam the river land (25G)
		t.expectEqual(MapRules.creatureArea(Map, "bat", false), "Land")
		local seed = 3
		local function random()
			seed = (seed * 16807 + 12345) % 2147483647
			return seed / 2147483647
		end
		for _, home in { "Tunnel", "FirstRise", "Land" } do
			for _ = 1, 20 do
				local x, z = MapRules.randomPointInArea(Map, "Hills", home, random, HillsShape)
				local area = MapRules.areaAt(Map, x, z, HillsShape)
				t.expect(MapRules.spawnAllowed(home, area), `{home} creature spawns in {area}`)
				t.expectEqual(MapRules.territoryAt(Map, x, z), "Hills")
			end
		end
	end)

	t.test("spawn mix: mostly native, some neighbours, a few from opposite", function()
		local neighbours, opposite = MapRules.relatives(Map, "Grassland")
		t.expectEqual(#neighbours, 2)
		t.expectEqual(opposite, "River")
		local mix = { native = 0.7, neighbour = 0.2, opposite = 0.1 }
		local function fixed(value)
			return function()
				return value
			end
		end
		t.expectEqual(MapRules.spawnSource(Map, "Grassland", mix, fixed(0.5)), "Grassland")
		local neighbour = MapRules.spawnSource(Map, "Grassland", mix, fixed(0.8))
		t.expect(neighbour == "Forest" or neighbour == "Hills", "neighbour")
		t.expectEqual(MapRules.spawnSource(Map, "Grassland", mix, fixed(0.95)), "River")
	end)

	t.test("pen fences: four sides, a gate gap facing the middle", function()
		for _, field in Map.Grassland.cowFields do
			local runs, gate, alongX = MapRules.penFenceRuns(field, 7)
			t.expectEqual(#runs, 5, "four sides, one split by the gate")
			local total = 0
			for _, run in runs do
				total += math.sqrt((run[3] - run[1]) ^ 2 + (run[4] - run[2]) ^ 2)
			end
			t.expect(math.abs(total - (field.size * 4 - 7)) < 1e-6, "fence all round but the gate")
			local gateDistance = math.sqrt(gate[1] ^ 2 + gate[2] ^ 2)
			t.expect(gateDistance < math.sqrt(field.x ^ 2 + field.z ^ 2), "gate on the middle side")
			t.expect(type(alongX) == "boolean")
		end
	end)

	t.test("tossed cows: pens found, the way home goes round things to the gate", function()
		local cows = Creatures.cows
		local boxes = MapRules.cowObstacles(Map, cows.avoidMargin)
		for _, field in Map.Grassland.cowFields do
			t.expectEqual(MapRules.cowPenAt(Map, field.x, field.z), field)
			t.expectEqual(MapRules.cowPenAt(Map, field.x + field.size / 2 + 3, field.z), nil)
			local gate, out = MapRules.penGate(field)
			-- Start from several spots around the Grassland.
			-- Including just outside its own fence on each side (inside the
			-- margin), where a tossed cow often lands (build 26R).
			local half = field.size / 2 + 2
			local starts = {
				{ 200, 200 },
				{ 30, 330 },
				{ 330, 330 },
				{ 330, 20 },
				{ 150, 60 },
				{ field.x + half, field.z + 5 },
				{ field.x - half, field.z - 5 },
				{ field.x + 5, field.z + half },
				{ field.x - 5, field.z - half },
			}
			for _, start in starts do
				local path = MapRules.cowHomePath(
					boxes,
					start[1],
					start[2],
					field,
					cows.gateApproach,
					cows.gateInside,
					cows.cornerGap
				)
				local n = #path
				t.expect(n >= 3, "reaches the gate")
				local last = path[n]
				t.expectEqual(MapRules.cowPenAt(Map, last[1], last[2]), field)
				t.expect(
					path[n - 1][1] == gate[1] and path[n - 1][2] == gate[2],
					"through the gate"
				)
				local before = path[n - 2]
				t.expect(
					math.abs(before[1] - (gate[1] + out[1] * cows.gateApproach)) < 1e-6
						and math.abs(before[2] - (gate[2] + out[2] * cows.gateApproach)) < 1e-6,
					"lines up outside the gate"
				)
				-- No walk up to the gate goes through a hay row, the shed,
				-- a pen or the safe field (the first step out of a box the
				-- start is in goes straight out of it).
				local x, z = start[1], start[2]
				for i = 1, n - 2 do
					for _, box in boxes do
						if not MapRules.inBox(box, x, z) then
							t.expect(
								not MapRules.crossesBox(box, x, z, path[i][1], path[i][2]),
								"clear walk"
							)
						end
					end
					local pen = { field.x, field.z, field.size / 2, field.size / 2, 1, 0 }
					t.expect(
						not MapRules.crossesBox(pen, x, z, path[i][1], path[i][2]),
						"round its pen, not through it"
					)
					x, z = path[i][1], path[i][2]
				end
			end
		end
	end)

	t.test("pen gates swing into the pen, shut with a bounce", function()
		local fence = Map.Grassland.penFence
		for _, field in Map.Grassland.cowFields do
			local _, out, along = MapRules.penGate(field)
			local sign = MapRules.gateSwingSign(along, out)
			-- Roblox's turn about up by +a takes (x, z) to (x cos a + z sin a, -x sin a + z cos a).
			local a = math.rad(90 * sign)
			local x = along[1] * math.cos(a) + along[2] * math.sin(a)
			local z = -along[1] * math.sin(a) + along[2] * math.cos(a)
			t.expect(x * -out[1] + z * -out[2] > 0.99, "free end swings into the pen")
		end
		t.expectEqual(MapRules.gateSwing(5, nil, nil, fence), 0)
		t.expectEqual(MapRules.gateSwing(10, 0, nil, fence), fence.gateOpenDegrees)
		t.expect(MapRules.gateSwing(0.3, 0, nil, fence) < fence.gateOpenDegrees, "opening")
		t.expectEqual(MapRules.gateSwing(5, 0, 5, fence), fence.gateOpenDegrees)
		local mid = MapRules.gateSwing(5 + fence.gateShutSeconds / 2, 0, 5, fence)
		t.expect(mid > 0 and mid < fence.gateOpenDegrees, "shutting")
		local bounce =
			MapRules.gateSwing(5 + fence.gateShutSeconds + fence.gateBounceSeconds / 2, 0, 5, fence)
		t.expect(bounce > 0 and bounce <= fence.gateBounceDegrees + 1e-6, "bounce")
		t.expectEqual(MapRules.gateSwing(20, 0, 5, fence), 0)
		-- Opened again after a shut: opens.
		t.expect(MapRules.gateSwing(30.3, 30, 5, fence) > 0, "reopens")
	end)

	t.test("hay bales: 4 stacks in each rectangle", function()
		local hay = Map.Grassland.hayBales
		local spots = MapRules.hayBaleSpots(hay)
		t.expectEqual(#spots, #hay.rows * hay.stacksPerRow * #hay.stack)
		local row = hay.rows[1]
		for index = 1, hay.stacksPerRow * #hay.stack do
			local spot = spots[index]
			local distance = math.sqrt((spot[1] - row.x) ^ 2 + (spot[3] - row.z) ^ 2)
			t.expect(distance <= row.length / 2 + row.width / 2, "inside its rectangle")
			t.expect(spot[2] > 0, "above the ground")
		end
		for _, bale in spots do
			t.expect(MapRules.cowPenAt(Map, bale[1], bale[3], 3) == nil, "out of the pens")
			t.expect(not MapRules.inHidingGrass(Map, bale[1], bale[3]), "out of the grass")
		end
	end)

	t.test("potting shed: inside or not, and put out of the nearer door", function()
		local shed = Map.Grassland.shed
		local cz = (shed.z0 + shed.z1) / 2
		t.expect(MapRules.inShed(Map, shed.x0 + 3, cz), "inside")
		t.expect(not MapRules.inShed(Map, shed.x0 - 3, cz), "outside")
		local x, z = MapRules.shedExit(Map, shed.x0 + 3, cz)
		t.expectEqual(x, shed.x0 - shed.exitMargin, "west door")
		t.expectEqual(z, cz)
		x = MapRules.shedExit(Map, shed.x1 - 3, cz)
		t.expectEqual(x, shed.x1 + shed.exitMargin, "east door")
		t.expectEqual(MapRules.shedExit(Map, 0, 0), nil, "not in the shed")
		t.expect(
			shed.doorHeight > 7.4 * 1.1 and shed.doorHeight < 7.4 * 1.6,
			"level 3 fits, level 4 doesn't"
		)
	end)

	t.test("potting shed: windows fit the long walls, door folds back clear", function()
		local shed = Map.Grassland.shed
		local half = (shed.x1 - shed.x0) / 2
		local w = shed.windowWidth / 2 + shed.trimWidth
		local last = -half + shed.wallThickness
		local spots = table.clone(shed.windows)
		table.sort(spots)
		for _, along in spots do
			t.expect(along - w > last, "window clear of the one before or the corner")
			last = along + w
		end
		t.expect(last < half - shed.wallThickness, "last window clear of the corner")
		-- Swung open, the door must not reach past the end wall's corner.
		local reach = shed.doorWidth * -math.cos(math.rad(shed.doorOpen))
		t.expect(shed.doorWidth / 2 + reach < (shed.z1 - shed.z0) / 2, "door clear of the corner")
	end)

	t.test("conservatory: statues stand outside each door, facing out", function()
		local c = Map.Conservatory
		t.expectEqual(#c.statues, 4)
		local half = c.statueBox[1] / 2
		for _, statue in c.statues do
			local x, z, fx, fz = MapRules.statueSpot(Map, statue)
			-- On the door's axis, facing away from the middle.
			t.expectEqual(x * fz - z * fx, 0)
			t.expect(x * fx + z * fz > 0, `{statue.name} faces out`)
			local d = MapRules.distanceFromCentre(x, z)
			t.expect(d - half > c.halfSize + 10, `{statue.name} clear of the door`)
			t.expect(d + half < Map.Field.radius - 10, `{statue.name} inside the field`)
		end
	end)

	t.test(
		"conservatory: corner spawn spots face the middle, clear of the corner plants",
		function()
			local c = Map.Conservatory
			local fountain = MapRules.fountainRadius(Map)
			local plants = MapRules.cornerPlants(Map)
			for _, corner in c.cornerColours do
				for _, offset in { -1, 0, 1 } do
					local x, z, fx, fz =
						MapRules.conservatorySpawn(Map, corner.signX, corner.signZ, offset)
					t.expect(
						MapRules.distanceFromCentre(x, z) > fountain + 4,
						"clear of the fountain"
					)
					t.expect(x * fx + z * fz < 0, "faces the middle")
					t.expectEqual(math.sign(x), corner.signX)
					t.expectEqual(math.sign(z), corner.signZ)
					for _, plant in plants do
						local gap = math.sqrt((plant.x - x) ^ 2 + (plant.z - z) ^ 2)
						t.expect(gap > c.bush.potWidth / 2 + 1, "clear of the pots")
					end
				end
			end
		end
	)

	t.test("conservatory: 12 bushes and 8 flower pots, clear of statues and doors", function()
		local c = Map.Conservatory
		local plants = MapRules.cornerPlants(Map)
		local bushes, flowers = 0, 0
		local colours = {}
		for _, plant in plants do
			if plant.kind == "bush" then
				bushes += 1
			else
				flowers += 1
				colours[plant.colour] = true
			end
			local reach = c.bush.potWidth / 2
			t.expect(
				math.max(math.abs(plant.x), math.abs(plant.z)) + reach < c.halfSize - 1,
				"inside"
			)
			-- Not in a doorway (doors are in the middle of each wall).
			t.expect(
				math.min(math.abs(plant.x), math.abs(plant.z)) - reach > c.doorWidth / 2,
				"clear of door"
			)
			for _, statue in c.statues do
				local sx, sz = MapRules.statueSpot(Map, statue)
				local gap = math.max(math.abs(plant.x - sx), math.abs(plant.z - sz))
				t.expect(gap > c.statueBox[1] / 2 + reach + 2, "clear of statue")
			end
		end
		t.expectEqual(bushes, 12)
		t.expectEqual(flowers, 8)
		local count = 0
		for _ in colours do
			count += 1
		end
		t.expectEqual(count, 4)
	end)

	t.test("palisade: forest's left and bottom edges, with a gap for the gate", function()
		local palisade = Map.Forest.palisade
		local gate = Map.Forest.gate
		local line = Map.halfSize - palisade.inset
		local sections = MapRules.palisadeSections(Map)
		t.expect(#sections > 20, "many sections")
		local leftCover, bottomCover = 0, 0
		for _, section in sections do
			local x, z, alongX, length = section[1], section[2], section[3], section[4]
			t.expect(
				math.abs(length - palisade.sectionLength) < palisade.sectionLength * 0.2,
				"about one model long"
			)
			if alongX then
				t.expectEqual(z, line)
				t.expect(
					x - length / 2 >= palisade.bottom[1] - 1e-9 and x + length / 2 <= 1e-9,
					"in the forest"
				)
				local gapHalf = gate.leafWidth + gate.postDiameter
				t.expect(math.abs(x - gate.x) >= gapHalf + length / 2 - 1e-9, "clear of the gate")
				bottomCover += length
			else
				t.expectEqual(x, -line)
				t.expect(z - length / 2 >= -1e-9 and z + length / 2 <= line, "in the forest")
				leftCover += length
			end
		end
		t.expect(leftCover > Map.halfSize - 5, "left edge covered")
		t.expect(
			bottomCover > Map.halfSize - 2 * (gate.leafWidth + gate.postDiameter) - 1e-9,
			"bottom covered"
		)
		t.expect(gate.x < 0 and gate.x > -Map.halfSize, "gate in the forest's bottom edge")
	end)

	t.test("randomPointInGrass: river snakes spawn in or by the grass patches", function()
		local grass = Creatures.grassSpawn.snake
		local seed = 7
		local function random()
			seed = (seed * 16807 + 12345) % 2147483647
			return seed / 2147483647
		end
		local found = 0
		for _ = 1, 200 do
			local x, z = MapRules.randomPointInGrass(
				Map,
				"River",
				"Land",
				grass.edgeMargin,
				grass.tries,
				random,
				HillsShape
			)
			if x and z then
				found += 1
				t.expectEqual(MapRules.territoryAt(Map, x, z), "River")
				t.expect(
					MapRules.spawnAllowed("Land", MapRules.areaAt(Map, x, z, HillsShape)),
					"on land"
				)
				local near = false
				for _, circle in Map.HidingGrass.circles do
					local d = math.sqrt((x - circle.x) ^ 2 + (z - circle.z) ^ 2)
					near = near or d <= circle.radius + grass.edgeMargin
				end
				t.expect(near, "in or by a grass circle")
			end
		end
		t.expect(found > 190, "almost always finds a spot")
		local x = MapRules.randomPointInGrass(Map, "Hills", "Land", 4, 10, random, HillsShape)
		t.expectEqual(x, nil)
	end)

	t.test("fenceRunsWithGap: the farm gate cuts the right edge fence in two", function()
		local gate = Map.Grassland.gate
		local runs = MapRules.fenceRunsWithGap(Map.Grassland.edgeFence, gate.line, gate.z, 9, 0.5)
		t.expectEqual(#runs, 3)
		t.expectEqual(runs[1][4], gate.z - 9)
		t.expectEqual(runs[2][2], gate.z + 9)
		t.expectEqual(runs[2][4], 349)
		t.expectEqual(runs[3][1], 349)
		t.expectEqual(runs[3][3], 0)
	end)

	t.test("fenceScaleForTop: the scaled top rail's top lands on the target", function()
		local u = MapRules.fenceScaleForTop(6.45, 1, 10.3, 4.4, 6.6, 0.8)
		local centre = 6.6 * u + (1 + 10.3 * u) / 2 - 4.4 * u
		t.expect(math.abs(centre + 0.8 * u / 2 - 6.45) < 1e-9, "top rail top at 6.45")
	end)

	t.test("pointsAlong: evenly spaced, round corners too", function()
		local spots = MapRules.pointsAlong({ { 0, 0 }, { 10, 0 }, { 10, 10 } }, 4, 2)
		t.expectEqual(#spots, 5)
		t.expectEqual(spots[1][1], 2)
		t.expectEqual(spots[3][1], 10)
		t.expectEqual(spots[3][2], 0)
		t.expectEqual(spots[5][2], 8)
		t.expectEqual(spots[1][3], 1)
	end)

	-- Build 26 added a second MapRules.pointsAlong, which replaced the
	-- first and broke the path, stopping the map build.
	t.test("no Rules module defines the same function twice", function()
		local fs = require("@lune/fs")
		for _, name in fs.readDir("src/shared/Rules") do
			local source = fs.readFile("src/shared/Rules/" .. name)
			local seen = {}
			for fn in source:gmatch("\nfunction ([%w_]+%.[%w_]+)%s*%(") do
				t.expect(seen[fn] == nil, `{name} defines {fn} twice`)
				seen[fn] = true
			end
		end
	end)

	t.test("halfOvalStrips: deepest in the middle, shallow at the ends", function()
		local strips = MapRules.halfOvalStrips(12, 12, 32)
		t.expectEqual(#strips, 32)
		t.expect(strips[16][2] > 11.9, "middle nearly full depth")
		t.expect(strips[1][2] < 3, "ends shallow")
		t.expect(math.abs(strips[1][1] + strips[32][1]) < 1e-9, "symmetric")
	end)

	t.test("caveEyeSpots: 21 eye pairs fit the cave's back wall without overlapping", function()
		local cave = Map.Hills.cave
		local seed = 11
		local function random()
			seed = (seed * 16807 + 12345) % 2147483647
			return seed / 2147483647
		end
		local spots = MapRules.caveEyeSpots(cave, random)
		t.expectEqual(#spots, cave.eyePairs)
		for i, a in spots do
			t.expect(a[3] >= cave.eyeMinWidth and a[3] <= cave.eyeMaxWidth, "size in range")
			t.expect(
				math.abs(a[1]) + a[3] / 2 <= cave.mouthWidth / 2 - cave.eyeMargin + 1e-9,
				"inside"
			)
			t.expect(a[2] - a[3] / 6 >= cave.eyeMargin - 1e-9, "above the floor")
			t.expect(a[2] + a[3] / 6 <= cave.mouthHeight - cave.eyeMargin + 1e-9, "below the top")
			for j = i + 1, #spots do
				local b = spots[j]
				local apartX = math.abs(a[1] - b[1]) - (a[3] + b[3]) / 2
				local apartY = math.abs(a[2] - b[2]) - (a[3] + b[3]) / 6
				t.expect(apartX >= cave.eyeGap or apartY >= cave.eyeGap, "not overlapping")
			end
		end
		-- The cave sits on the right wall in the Hills, on open ground.
		t.expectEqual(MapRules.territoryAt(Map, Map.halfSize - 20, cave.z), "Hills")
	end)

	t.test("nextCaveEye: lights a dark pair, never the one that just went dark", function()
		local seed = 5
		local function random()
			seed = (seed * 16807 + 12345) % 2147483647
			return seed / 2147483647
		end
		local lit = { [1] = true, [2] = true, [3] = true }
		for _ = 1, 50 do
			local index = MapRules.nextCaveEye(5, lit, 4, random)
			t.expectEqual(index, 5)
		end
		t.expectEqual(MapRules.nextCaveEye(3, lit, nil, random), nil)
	end)

	t.test("nearestAllowedSpot: an eel on the bank finds the river close by", function()
		local EelModel = require("../src/shared/Config/EelModel")
		local cx, cz = Map.River.centreLine[3][1], Map.River.centreLine[3][2]
		local x, z = cx + Map.River.width / 2 + 6, cz
		t.expectEqual(MapRules.areaAt(Map, x, z, HillsShape), "Land")
		local wx, wz = MapRules.nearestAllowedSpot(
			Map,
			"Wet",
			x,
			z,
			EelModel.searchStep,
			EelModel.searchRadius,
			EelModel.searchDirections,
			HillsShape
		)
		t.expect(wx ~= nil and wz ~= nil, "found water")
		local area = MapRules.areaAt(Map, wx :: number, wz :: number, HillsShape)
		t.expect(area == "Water" or area == "Marsh", "in the water or the swamp")
		local distance = math.sqrt(((wx :: number) - x) ^ 2 + ((wz :: number) - z) ^ 2)
		t.expect(distance <= 6 + EelModel.searchStep * 2, "close by")
		-- Already in the water: stays put.
		local sx, sz = MapRules.nearestAllowedSpot(Map, "Wet", cx, cz, 2, 40, 16, HillsShape)
		t.expectEqual(sx, cx)
		t.expectEqual(sz, cz)
		-- Nothing near: nil.
		t.expectEqual(MapRules.nearestAllowedSpot(Map, "Wet", 300, 300, 2, 10, 8, HillsShape), nil)
	end)
	t.test("pickPerches: spreads each kind's count evenly, kinds in order", function()
		local perches = {}
		for i = 1, 10 do
			table.insert(perches, { kind = "cactus", n = i })
		end
		table.insert(perches, { kind = "lamp", n = 1 })
		local picked = MapRules.pickPerches(
			perches,
			{ cactus = 3, lamp = 2, rock = 2 },
			{ "lamp", "cactus", "rock" }
		)
		t.expectEqual(#picked, 4)
		t.expectEqual(picked[1].kind, "lamp")
		t.expectEqual(picked[2].n, 2)
		t.expectEqual(picked[3].n, 6)
		t.expectEqual(picked[4].n, 9)
	end)
	t.test("spreadPoints: takes the far corners of a square first", function()
		local points = {}
		for x = 0, 4 do
			for z = 0, 4 do
				table.insert(points, { x, z })
			end
		end
		local picked = MapRules.spreadPoints(points, 4)
		t.expectEqual(#picked, 4)
		for _, p in picked do
			t.expect((p[1] == 0 or p[1] == 4) and (p[2] == 0 or p[2] == 4), "a corner")
		end
		t.expectEqual(#MapRules.spreadPoints({}, 3), 0)
	end)

	t.test("chameleons only take free perches in their own quarter", function()
		local hillsA = { position = { X = 200, Z = -200 } }
		local hillsB = { position = { X = 150, Z = -250 } }
		local forest = { position = { X = -200, Z = 200 } }
		local free = MapRules.freePerches(
			Map,
			{ hillsA, hillsB, forest },
			{ [hillsA] = true },
			"Hills"
		)
		t.expectEqual(#free, 1)
		t.expectEqual(free[1], hillsB)
		t.expectEqual(#MapRules.freePerches(Map, { hillsA }, { [hillsA] = true }, "Hills"), 0)
	end)

	t.test("step sounds go by the ground", function()
		local function on(x: number, z: number, under: string?): string
			return MapRules.stepGround(Map, x, z, under or "ground")
		end
		local shed, gate = Map.Grassland.shed, Map.Grassland.gate
		local pen = Map.Grassland.cowFields[1]
		local log = Map.Forest.logs[1]
		t.expectEqual(on(-21, -300), "river")
		t.expectEqual(on(-21, -300, "other"), "step") -- a bridge or ford rock
		t.expectEqual(on(-21, -300, "lilyPad"), "stepMarsh")
		t.expectEqual(on(-202, -216), "step") -- the marsh path
		t.expectEqual(on(200, -200), "step") -- the desert
		t.expectEqual(on(20, 10), "stepGrass") -- the conservatory
		t.expectEqual(on(20, 10, "other"), "stepGrass")
		t.expectEqual(on(50, 0), "stepGrass") -- the safe field
		t.expectEqual(on(50, -20), "stepGrass")
		t.expectEqual(on((shed.x0 + shed.x1) / 2, (shed.z0 + shed.z1) / 2, "other"), "stepMarsh")
		t.expectEqual(on(pen.x, pen.z), "stepMarsh")
		t.expectEqual(on(gate.line - 5, gate.z), "stepMarsh")
		t.expectEqual(on(gate.line - 5, gate.z + gate.leafWidth + 1), "stepGrass")
		t.expectEqual(on(gate.line - gate.mudOut - 1, gate.z), "stepGrass")
		t.expectEqual(on(log.x, log.z), "step")
		t.expectEqual(on(-292, -288), "stepGrass") -- River quarter hiding grass
		t.expectEqual(on(-120, 330), "stepGrass") -- the forest floor
		local marsh = 0
		for x = -340, -20, 10 do
			for z = -340, -20, 10 do
				if MapRules.inMarsh(Map, x, z) then
					marsh += 1
					t.expectEqual(on(x, z), "stepMarsh")
				end
			end
		end
		t.expect(marsh > 20, "found the marsh")
	end)

	t.test("rain spots: 2 a territory, on dry open ground for the whole cloud", function()
		local rain = Environment.Rain
		local layout = MapRules.forestLayout(Map)
		for name in Map.territories do
			t.expectEqual(#rain.spots[name], 2)
		end
		for name, spots in rain.spots do
			for _, spot in spots do
				for step = 0, 23 do
					local angle = math.rad(step * 15)
					local x = spot[1] + math.cos(angle) * rain.cloudRadius
					local z = spot[2] + math.sin(angle) * rain.cloudRadius
					t.expectEqual(MapRules.territoryAt(Map, x, z), name)
					t.expect(
						math.abs(x) < Map.halfSize and math.abs(z) < Map.halfSize,
						"on the map"
					)
					t.expect(not MapRules.inRiver(Map, x, z), "clear of the river")
					t.expect(not MapRules.inMarsh(Map, x, z), "clear of the marsh")
					t.expect(not MapRules.inShed(Map, x, z), "clear of the shed")
					t.expect(MapRules.cowPenAt(Map, x, z) == nil, "clear of the pens")
				end
				for _, bridge in layout.bridges do
					local away =
						MapRules.distanceToSegment(spot[1], spot[2], bridge.from, bridge.to)
					t.expect(away > rain.cloudRadius, "clear of the rope bridges")
				end
			end
		end
	end)

	t.test("puddles: big and small, inside the rain, apart, on level ground only", function()
		local rain = Environment.Rain
		local seed = 5
		local function random(): number
			seed = (seed * 9301 + 49297) % 233280
			return seed / 233280
		end
		for _ = 1, 40 do
			local spots = MapRules.puddleSpots(rain, 100, -50, random, function()
				return true
			end)
			t.expect(#spots >= rain.puddles.count + 35, `lots of puddles ({#spots})`)
			for i, spot in spots do
				local small = i > rain.puddles.count
				t.expect((spot[3] <= rain.puddles.small.maxRadius) == small, "big ones first")
				t.expect(spot[6] == 0 or small, "big ones start with the rain")
				t.expect(spot[6] < rain.rainSeconds, "appears while it rains")
			end
			for i, spot in spots do
				local out = math.sqrt((spot[1] - 100) ^ 2 + (spot[2] + 50) ^ 2)
				t.expect(out + spot[3] <= rain.cloudRadius + 1e-6, "under the cloud")
				for j = i + 1, #spots do
					local other = spots[j]
					local gap = math.sqrt((spot[1] - other[1]) ^ 2 + (spot[2] - other[2]) ^ 2)
					t.expect(gap >= spot[3] + other[3] + rain.puddles.small.gap - 1e-6, "apart")
				end
			end
		end
		local none = MapRules.puddleSpots(rain, 0, 0, random, function()
			return false
		end)
		t.expectEqual(#none, 0)
	end)

	t.test("drops land inside the arena, where plants can reach", function()
		local limit = Map.halfSize - Map.edgeMargin
		local function anywhere()
			return true
		end
		for _ = 1, 200 do
			local x, z = MapRules.dropSpot(Map, 348, 347, 6, 12, math.random, anywhere)
			t.expect(x <= limit and z <= limit, `landed at {x}, {z}`)
		end
		-- Nowhere to go: right where it was dropped.
		local x, z = MapRules.dropSpot(Map, 100, 20, 6, 12, math.random, function()
			return false
		end)
		t.expect(x == 100 and z == 20)
		-- Nuts and fruit land away from the plant, or nearer in a tight place.
		for _ = 1, 200 do
			local sx, sz = MapRules.dropSpot(Map, 100, 20, 24, 24, math.random, anywhere, 12)
			local away = math.sqrt((sx - 100) ^ 2 + (sz - 20) ^ 2)
			t.expect(away >= 12 - 1e-6 and away <= 24 + 1e-6, `{away} studs away`)
		end
		local nx, nz = MapRules.dropSpot(Map, 100, 20, 24, 300, math.random, function(x2, z2)
			return (x2 - 100) ^ 2 + (z2 - 20) ^ 2 < 64
		end, 12)
		t.expect(nx ~= 100 or nz ~= 20)
		-- Not over a pen's fence.
		local pen = Map.Grassland.cowFields[1]
		for angle = 0, 350, 10 do
			local a = math.rad(angle)
			local px, pz =
				pen.x + math.cos(a) * pen.size * 0.55, pen.z + math.sin(a) * pen.size * 0.55
			local before = MapRules.cowPenAt(Map, px, pz)
			local sx, sz = MapRules.dropSpot(Map, px, pz, 6, 12, math.random, anywhere)
			t.expectEqual(MapRules.cowPenAt(Map, sx, sz), before)
		end
	end)

	t.test("there is no room for a tree on bridges, platforms, the river and gates", function()
		local layout = MapRules.forestLayout(Map)
		local function room(x, z)
			return MapRules.treeRoom(Map, HillsShape, layout, Deciduodocus.game.room, x, z)
		end
		local shed = Map.Grassland.shed
		local spots = {
			["moon bridge"] = { Map.MoonBridge.x, Map.MoonBridge.z },
			["rope bridge"] = { Map.RopeBridge.x, Map.RopeBridge.z },
			["ford"] = { Map.Ford.x, Map.Ford.z },
			["forest gate"] = { Map.Forest.gate.x, Map.halfSize - 8 },
			["river gate"] = { Map.Gate.x, -Map.halfSize + 8 },
			["shed"] = { (shed.x0 + shed.x1) / 2, (shed.z0 + shed.z1) / 2 },
			["cave"] = { Map.halfSize - 8, Map.Hills.cave.z },
		}
		for name, bridge in { ["moon end"] = Map.MoonBridge, ["rope end"] = Map.RopeBridge } do
			local a, b = MapRules.riverBridgeEnds(Map, bridge, (bridge.span or bridge.length) + 8)
			spots[name .. " a"], spots[name .. " b"] = a, b
		end
		for i, tree in layout.trees do
			spots[`rocks {i}`] = { tree.rocks.x, tree.rocks.z }
			for j, deck in tree.decks do
				spots[`deck {i}.{j}`] = { deck.x, deck.z }
			end
		end
		for i, bridge in layout.bridges do
			spots[`forest bridge {i}`] =
				{ (bridge.from[1] + bridge.to[1]) / 2, (bridge.from[2] + bridge.to[2]) / 2 }
		end
		for i, log in Map.Forest.logs do
			spots[`log {i}`] = { log.x, log.z }
		end
		for name, spot in spots do
			t.expect(not room(spot[1], spot[2]), `a tree fits at the {name}`)
		end
		-- But there is still plenty of it in every quarter.
		for _, quarter in { { 1, 1 }, { 1, -1 }, { -1, 1 }, { -1, -1 } } do
			local free, all = 0, 0
			for x = 60, 330, 15 do
				for z = 60, 330, 15 do
					all += 1
					free += if room(x * quarter[1], z * quarter[2]) then 1 else 0
				end
			end
			t.expect(free / all > 0.5, `only {free} of {all} spots have room`)
		end
	end)

	t.test("one jump takes every plant up to the next deck", function()
		local layout = MapRules.forestLayout(Map)
		local forest = Map.Forest
		local hop = forest.deckHop
		for level, scale in Plants.scaleByLevel do
			local radius = Plants.radiusAtScale1 * scale
			for i, tree in layout.trees do
				local decks = table.clone(tree.decks)
				if tree.tall then
					table.insert(decks, tree.tall.deck)
				end
				-- From the foot of the rocks, facing them; and not facing away.
				local rocks = tree.rocks
				local far = MapRules.rockPileReach(Map) + 3
				local x, z = rocks.x + rocks.out[1] * far, rocks.z + rocks.out[2] * far
				local ux, uz = rocks.out[1], rocks.out[2]
				local rock = MapRules.deckHop(Map, layout, x, 0, z, -ux, -uz, radius) :: any
				t.expect(rock, `level {level} can't get onto the rocks of tree {i}`)
				-- It lands on the big block, its body clear of the low deck.
				local block = forest.rockPile[1]
				local out = (rock[1] - rocks.x) * ux + (rock[3] - rocks.z) * uz
				t.expectEqual(rock[2], Map.groundY + forest.rockLift + block.height)
				t.expect(math.abs(out - block.out) <= block.depth / 2 - forest.rockJitter)
				local deck = decks[1]
				t.expect(
					not MapRules.inOctagon(
						deck.x,
						deck.z,
						deck.out[1],
						deck.out[2],
						forest.deckSize,
						rock[1],
						rock[3],
						0.2 - radius
					),
					`level {level} lands under the low deck of tree {i}`
				)
				-- The next jump, facing the tree, is up onto the low deck.
				local low =
					MapRules.deckHop(Map, layout, rock[1], rock[2], rock[3], -ux, -uz, radius)
				t.expect(low and low[2] == deck.top, `level {level} can't get onto tree {i}`)
				t.expect(
					not MapRules.deckHop(Map, layout, x, 0, z, rocks.out[1], rocks.out[2], radius),
					"a jump away from the rocks is a normal one"
				)
				for n = 1, #decks - 1 do
					-- Somewhere on this deck, facing the next one.
					local from, to = decks[n], decks[n + 1]
					local found = 0
					for dx = -10, 10, 2 do
						for dz = -10, 10, 2 do
							local px, pz = from.x + dx, from.z + dz
							local wx, wz = to.x - px, to.z - pz
							local way = math.sqrt(wx * wx + wz * wz)
							if
								not MapRules.inOctagon(
									from.x,
									from.z,
									from.out[1],
									from.out[2],
									forest.deckSize,
									px,
									pz,
									1
								) or way < 1
							then
								continue
							end
							local spot = MapRules.deckHop(
								Map,
								layout,
								px,
								from.top,
								pz,
								wx / way,
								wz / way,
								radius
							)
							if spot then
								found += 1
								t.expectEqual(spot[2], to.top)
								t.expect(
									MapRules.inOctagon(
										to.x,
										to.z,
										to.out[1],
										to.out[2],
										forest.deckSize,
										spot[1],
										spot[3],
										hop.inset
									),
									"lands on the deck"
								)
								local trunk = math.sqrt(
									(spot[1] - tree.trunk[1]) ^ 2 + (spot[3] - tree.trunk[2]) ^ 2
								)
								t.expect(
									trunk >= forest.trunkDiameter / 2 + radius - 1,
									`level {level} lands in the trunk of tree {i}`
								)
							end
						end
					end
					t.expect(
						found >= 15,
						`level {level}: {found} spots up from deck {n} of tree {i}`
					)
				end
			end
		end
	end)

	t.test("a deck hop starts and ends in place and clears the edge", function()
		local from, to = { 0, 1, 0 }, { 10, 13, 4 }
		local x, y, z = MapRules.deckHopAt(from, to, 4, 0)
		t.expect(x == 0 and y == 1 and z == 0)
		x, y, z = MapRules.deckHopAt(from, to, 4, 1)
		t.expect(math.abs(x - 10) + math.abs(y - 13) + math.abs(z - 4) < 1e-6)
		x, y = MapRules.deckHopAt(from, to, 4, 0.5)
		t.expect(y > 13 and x <= 5 + 1e-6, "it goes up before it goes across")
	end)

	t.test("every sleeping bat is in reach from all of the deck under it", function()
		local layout = MapRules.forestLayout(Map)
		local tops = 0
		for n, roost in MapRules.forestRoosts(Map, layout, 2) do
			local tree = layout.trees[roost.tree]
			local function reach(x: number, feetY: number, z: number): boolean
				local from = roost.fromDeck
				return MapRules.batInReach(Map, layout, roost.tree, from, roost.y, x, feetY, z)
			end
			t.expect(not reach(roost.x, 0, roost.z), `bat {n}: not from the ground`)
			if roost.fromDeck == 0 then
				tops += 1
				local x, z, top = tree.trunk[1], tree.trunk[2], tree.tall.ringTop
				t.expect(reach(x + 9, top, z) and reach(x - 9, top, z))
				t.expect(not reach(x, tree.tall.deck.top, z), "not from the fourth deck")
				continue
			end
			t.expect(roost.fromDeck >= 2, `bat {n} is over deck {roost.fromDeck}`)
			for level, deck in tree.decks do
				for _, step in { -11, 0, 11 } do
					local x, z = deck.x + deck.out[1] * step, deck.z + deck.out[2] * step
					if level >= roost.fromDeck then
						t.expect(reach(x, deck.top, z), `bat {n} from deck {level}`)
					else
						t.expect(not reach(x, deck.top, z), `bat {n} not from deck {level}`)
					end
				end
			end
			if tree.tall then
				t.expect(not reach(tree.trunk[1], tree.tall.ringTop, tree.trunk[2]))
			end
		end
		t.expectEqual(tops, 1)
	end)
end
