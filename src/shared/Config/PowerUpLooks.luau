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

-- The balls round a plant, `size` studs across at scale 1: the Blowfish's, and
-- a defence's shield in its family's colour.
PowerUpLooks.ball = table.freeze({ size = 7, up = 1, transparency = 0.5 })

-- A defence's shield ball popping up round the whole plant, and going.
PowerUpLooks.shield = table.freeze({
	see = 0.25,
	popSeconds = 0.18,
	pop = 0.18,
	wobble = 0.05,
	fadeSeconds = 0.35,
})

-- The Venom family (build 40, Wylie's chart), drawn by Rules/VenomLook. Sizes
-- are studs for a plant of scale 1: the stream grows with the plant that
-- spits (but never smaller than `leastScale`), the rest with its victim.
PowerUpLooks.venom = table.freeze({
	colour = table.freeze({ 150, 70, 200 }),
	dark = table.freeze({ 104, 38, 156 }),
	light = table.freeze({ 206, 150, 242 }),
	leastScale = 0.9,

	-- Ranged: a big blob with a comet tail of `beads` getting smaller over
	-- `tailLength`, which sways by `sway`, and drops coming off it.
	stream = table.freeze({
		blob = 2.4,
		tailLength = 11,
		beads = 44,
		tailEnd = 0.3,
		sway = 0.5,
		drops = 6,
	}),
	-- Where it hits: `drops` thrown out at up to `speed` studs a second,
	-- falling at `gravity`, and `lobes` that spread `spread` across.
	splash = table.freeze({
		seconds = 0.8,
		drops = 26,
		dropSize = 0.75,
		speed = 17,
		gravity = 42,
		lobes = 9,
		lobeSize = 1.9,
		spread = 2.6,
		lobeSeconds = 0.35,
	}),
	-- Melee: a cloud of `puffs` round the victim's head for as long as the
	-- venom lasts, coming in over `growSeconds` and going over `fadeSeconds`.
	cloud = table.freeze({
		puffs = 18,
		puffSize = 2.9,
		across = 5.4,
		tall = 2.4,
		up = 2.3,
		see = 0.05,
		drift = 0.35,
		turnSeconds = 9,
		growSeconds = 0.3,
		fadeSeconds = 0.5,
	}),
	-- Boost: a sting stuck in the victim, `length` long, thicker toward the sack
	-- on its end, which pumps every `pumpSeconds`.
	sting = table.freeze({
		length = 3.6,
		sunk = 0.5,
		thin = 0.12,
		thick = 0.42,
		rings = 12,
		sack = 1.9,
		up = 0.6,
		pumpSeconds = 0.8,
		pump = 0.1,
		inSeconds = 0.12,
		outSeconds = 0.3,
	}),
})

return table.freeze(PowerUpLooks)
