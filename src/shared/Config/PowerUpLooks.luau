--[[
	How some power ups look (build 22). Sizes are studs, colours
	{ red, green, blue } from 0 to 255, times in seconds.
]]

local PowerUpLooks = {}

-- Bee boost: a sting `length` long sticks out of the target's head towards
-- the attacker (`sunk` of it inside the head), with a venom ball on the end.
PowerUpLooks.sting = table.freeze({
	length = 2,
	thickness = 0.15,
	sunk = 0.3,
	ballSize = 0.6,
	colour = table.freeze({ 40, 30, 20 }),
	ballColour = table.freeze({ 150, 70, 200 }),
})

-- Wasp: a purple squirt `length` long, a blob at the front (`blobSize`
-- across) and drops getting smaller behind it, so it looks like a
-- teardrop. A miss leaves a flat splat `splatSize` across on what it hits
-- (or the ground under where it ran out) for `splatSeconds`.
PowerUpLooks.squirt = table.freeze({
	ids = table.freeze({ "wasp" }),
	length = 2,
	blobSize = 0.9,
	tailSizes = table.freeze({ 0.65, 0.4 }),
	colour = table.freeze({ 150, 70, 200 }),
	splatSize = 2.5,
	splatSeconds = 0.5,
})

-- Snake and chameleon: instead of a ball, `count` strands stretch from the
-- plant's mouth to the shot as it flies (`spread` apart at the mouth per
-- unit of the plant's scale), then pull back over `retractSeconds`. The
-- snake's tongue ends in a fork `forkLength` long.
PowerUpLooks.strands = table.freeze({
	snake = table.freeze({
		count = 1,
		thickness = 0.3,
		spread = 0,
		colour = table.freeze({ 200, 30, 40 }),
		forkLength = 0.8,
	}),
	chameleon = table.freeze({
		count = 3,
		thickness = 0.25,
		spread = 0.5,
		colour = table.freeze({ 240, 130, 30 }),
		forkLength = 0,
	}),
})
PowerUpLooks.retractSeconds = 0.25
-- Snake and chameleon shots carry this tag; each player's screen draws
-- their strands (build 24: drawn by the server they trailed behind a
-- moving plant).
PowerUpLooks.strandTag = "StrandShot"

-- Skunk: when its defence blocks an attack, a see-through orange cloud in
-- the rain cloud's shape (ServerStorage model Config/RainCloudModel.model)
-- covers the plant, `widthShare` times the plant's width across. It stays
-- where it appeared, shows for `showSeconds`, then fades over
-- `fadeSeconds`. Without the model, `plainPuffs` orange balls stand in.
PowerUpLooks.skunkCloud = table.freeze({
	colour = table.freeze({ 240, 140, 30 }),
	transparency = 0.45,
	widthShare = 2.5,
	showSeconds = 1,
	fadeSeconds = 0.5,
	plainPuffs = 5,
})

return table.freeze(PowerUpLooks)
