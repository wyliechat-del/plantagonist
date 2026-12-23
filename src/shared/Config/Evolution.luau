--[[
	Growing up a level (build 30, Wylie): the camera swings to a three quarter
	view of the plant, a flurry of leaves hides the change a little, and the
	plant can't be attacked. Times are seconds from the start.
]]

local Evolution = {}

-- The new look appears at `swapAt`, where the leaves are thickest. A player
-- is held still until `free` and can't be attacked, or attack, until `safe`.
Evolution.swapAt = 1.1
Evolution.free = 3.5
Evolution.safe = 4

-- The camera: gets there by `there`, stays until `leave` and is back where
-- it was by `back`. `turn` is how far round from the plant's front it goes
-- and `lift` how high it looks down from, in degrees. `distance` is how far
-- away, in plant heights, and `look` how far up the plant it looks.
Evolution.camera = table.freeze({
	there = 0.8,
	leave = 2.9,
	back = 3.5,
	turn = 38,
	lift = 9,
	distance = 2.5,
	least = 11,
	look = 0.52,
	-- Kept this far (studs) in front of a wall in the way.
	wallGap = 1,
})

-- The old look shakes harder and harder until it changes.
Evolution.tremble = 1.6

-- The pot smash (levels in `smash` only) is heard at the change.
Evolution.smash = table.freeze({ 2 })

-- The leaves: how many, when the first and last ones start, and how long
-- each flies. They rise round the plant from `low` to `high` plant heights,
-- `near` to `far` heights from its middle, `turns` times round.
Evolution.leaves = table.freeze({
	count = 140,
	first = 0.15,
	last = 1.7,
	seconds = 1.1,
	low = -0.05,
	high = 1.2,
	near = 0.22,
	far = 0.52,
	turns = 1.3,
	-- Length and width in plant heights, and tumbles a second.
	length = 0.15,
	width = 0.075,
	thick = 0.012,
	tumble = 1.4,
	-- Leaves further than this from the camera (studs) aren't drawn.
	seenWithin = 160,
	colours = table.freeze({
		table.freeze({ 142, 208, 78 }),
		table.freeze({ 98, 184, 66 }),
		table.freeze({ 190, 232, 112 }),
		table.freeze({ 58, 142, 52 }),
		table.freeze({ 232, 147, 35 }),
	}),
	-- Every this many leaves is a bit of broken pot, when the pot smashes.
	potEvery = 6,
	potColour = table.freeze({ 205, 104, 58 }),
})

-- Dropping a level: a small burst of leaves flies out of the plant, which
-- changes at once and isn't held (build 31, Wylie). Distances are in heights
-- of the plant it was: from its middle (`middle` up) each leaf goes out by
-- `near` to `far` and up by up to `rise`, then falls by `fall`.
Evolution.burst = table.freeze({
	count = 28,
	seconds = 0.8,
	middle = 0.5,
	start = 0.1,
	near = 0.45,
	far = 0.95,
	rise = 0.35,
	fall = 0.55,
	size = 0.8,
})

return table.freeze(Evolution)
