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
	-- How long it rains once the shadow has shrunk to a cloud.
	rainSeconds = 5,
	-- The shadow starts this wide (radius, studs) and shrinks to the cloud's
	-- radius over `shadowSeconds`, warning players where the rain will fall.
	shadowSeconds = 10,
	shadowStartRadius = 60,
	-- Build 18: 3 times the old 14, to match the cloud model grown by
	-- `cloudGrowth`.
	cloudRadius = 42,
	-- The cloud model starts at its own size and grows to this many times
	-- it by the time its puffs have joined, staying that size after.
	cloudGrowth = 3,
	cloudHeight = 45,
	-- The shadow goes from `shadowTransparency` to `shadowEndTransparency`
	-- as it shrinks, reaching it when the puffs join (build 24): light
	-- when big, darker under the cloud (Wylie, build 25M): 5% dark when
	-- widest to 50% dark when full (build 25O).
	shadowTransparency = 0.95,
	shadowEndTransparency = 0.5,
	-- Studs the shadow sits above the ground (or the water over the river),
	-- clear of the grass that hid it at 0.4 (build 25).
	shadowLift = 2,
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
