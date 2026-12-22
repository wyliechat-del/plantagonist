--[[
	World events: rain clouds and rooted trees, and the steady sun.
]]

local Environment = {}

-- The sun stays still: the time of day is held at `clockTime` (checked
-- every `checkSeconds`, in case something else moves it), and Roblox's
-- moving clouds are turned off when `hideClouds` is true, so the light on
-- the conservatory floor doesn't come and go.
Environment.Lighting = table.freeze({
	clockTime = 14,
	checkSeconds = 1,
	hideClouds = true,
})

Environment.Rain = table.freeze({
	-- A new rain cloud appears after a random wait in this range.
	minIntervalSeconds = 60,
	maxIntervalSeconds = 120,
	-- Where clouds appear (build 27J, Wylie): each picks a territory, then
	-- one of its spots { x, z }. All on open ground that is easy to walk to,
	-- clear of the river, bridges and tree decks for the whole
	-- `cloudRadius`. Map: art/rain-spots/rain-spots-v1.png in the project
	-- files.
	spots = table.freeze({
		River = table.freeze({ table.freeze({ -225, -97 }), table.freeze({ -285, -215 }) }),
		Hills = table.freeze({ table.freeze({ 253, -48 }), table.freeze({ 213, -213 }) }),
		Forest = table.freeze({ table.freeze({ -235, 50 }), table.freeze({ -205, 300 }) }),
		Grassland = table.freeze({ table.freeze({ 175, 85 }), table.freeze({ 157, 293 }) }),
	}),
	-- Players are warned (rings, the cloud coming together, lightning) for
	-- `warningSeconds`, then it rains for `rainSeconds` (5 until build 27J).
	warningSeconds = 10,
	rainSeconds = 10,
	-- Build 18: 3 times the old 14, to match the cloud model grown by
	-- `cloudGrowth`.
	cloudRadius = 42,
	-- The cloud model starts at its own size and grows to this many times
	-- it by the time its puffs have joined, staying that size after.
	cloudGrowth = 3,
	cloudHeight = 45,
	-- Water puddles under the cloud (build 27J; the cloud's shadow is
	-- gone), for looks only: `count` flat ovals, from `minRadius` to
	-- `maxRadius` studs (half their length), as narrow as `minNarrow` of
	-- that, at least `gap` apart. Each grows from `startShare` of its size
	-- over the whole rain, then fades over `fadeSeconds`. They lie `lift`
	-- above the highest ground under them, only where the ground is within
	-- `maxSlope` studs of level.
	puddles = table.freeze({
		count = 8,
		minRadius = 5,
		maxRadius = 11,
		minNarrow = 0.65,
		gap = 2,
		startShare = 0.1,
		fadeSeconds = 3,
		thickness = 0.1,
		lift = 0.2,
		maxSlope = 1,
		tries = 400,
		-- Lots of smaller ones between them (build 27K, Wylie), popping up
		-- one by one over the first `overShare` of the rain.
		small = table.freeze({
			count = 45,
			minRadius = 1,
			maxRadius = 3,
			gap = 0.5,
			tries = 600,
			overShare = 0.75,
		}),
		colour = table.freeze({ 96, 150, 190 }),
		transparency = 0.35,
		reflectance = 0.2,
	}),
	-- Glowing rings sweep in across the territory to the spot where rain
	-- will fall: `ringCount` rings, each made of `ringSegments` pieces,
	-- shrinking from `ringStartRadius` over `ringSeconds`, one after another.
	ringCount = 3,
	ringSegments = 36,
	ringStartRadius = 150,
	ringSeconds = 3,
	-- Lightning flashes from the cloud in the last seconds before the rain.
	lightningFlashes = 3,
	lightningSeconds = 3,
})

Environment.Rooting = table.freeze({
	name = "Deciduodocus",
	-- How long a rooted tree stands.
	treeSeconds = 120,
	-- Every `fruitEverySeconds` the tree drops between min and max fruit.
	fruitEverySeconds = 20,
	fruitMin = 2,
	fruitMax = 6,
	-- The rooted player respawns with one fruit (a random power up) to eat.
	respawnFruit = 1,
	-- After rooting the player watches the tree grow for `growSeconds` (from
	-- `growStartScale` of its size) and drop its first fruit. Then a Respawn
	-- button shows; the player respawns anyway after `watchSeconds`.
	growSeconds = 3,
	growStartScale = 0.05,
	growSteps = 30,
	watchSeconds = 20,
	-- The camera circles the tree at this distance and height while watching.
	cameraDistance = 80,
	cameraHeight = 40,
	cameraDegreesPerSecond = 12,
	-- Trees can't root inside the safe field or closer than this to another tree.
	minTreeSpacing = 30,
	-- Placeholder tree size in studs.
	trunkHeight = 40,
	crownSize = 36,
})

return table.freeze(Environment)
