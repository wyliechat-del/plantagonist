--[[
	How some power ups look (build 22). Sizes are studs, colours
	{ red, green, blue } from 0 to 255, times in seconds.
]]

local PowerUpLooks = {}

-- The Blowfish's ball, `size` studs across at scale 1.
-- A defence's shield ball popping up round the whole plant, and going: at
-- least `least` times the plant's height across, and `margin` times what its
-- body needs.
PowerUpLooks.shield = table.freeze({
	least = 1.25,
	margin = 1.15,
	see = 0.25,
	popSeconds = 0.18,
	pop = 0.18,
	wobble = 0.05,
	fadeSeconds = 0.35,
})

-- The Centipede's dash, drawn by Rules/DashLook: how many bolts there are at
-- once, how long each one lives, and the share of that it takes to shoot out.
-- Sizes are studs for a plant of scale 1: how far a bolt reaches (`long`) in
-- how many straight pieces, how far it swings to each side, and how high over
-- the ground it runs (`low`, and up to `high` more).
PowerUpLooks.dash = table.freeze({
	colour = table.freeze({ 255, 208, 0 }),
	light = table.freeze({ 255, 236, 90 }),
	bolts = 7,
	boltSeconds = 0.16,
	shoot = 0.35,
	fadeSeconds = 0.4,
	long = 2.6,
	joints = 4,
	zigzag = 0.5,
	thick = 0.27,
	low = 0.15,
	high = 0.9,
	-- The trail behind the plant: how long it stays, how far apart the places
	-- are that it goes over, and its jagged lines: how many, how far apart,
	-- and how far they swing to the sides and up.
	trail = table.freeze({
		seconds = 0.2,
		secondsPerScale = 0.3,
		gap = 1,
		lines = 2,
		wide = 1.3,
		swing = 0.75,
		high = 0.7,
	}),
	-- The bones the bolts spring from, for the looks of levels 1 to 6.
	feet = table.freeze({
		table.freeze({ "LegR14", "LegL14" }),
		table.freeze({ "LegR12", "LegL12" }),
		table.freeze({ "LegR12", "LegL12" }),
		table.freeze({ "LegR11", "HindL11", "LegL11", "HindR11" }),
		table.freeze({ "FootR", "FootL" }),
		table.freeze({ "FootR", "FootL" }),
	}),
})

-- The Venom family (build 41, Wylie's chart), drawn by Rules/VenomLook. Sizes
-- are studs for a plant of scale 1: the stream grows with the plant that
-- spits (but never smaller than `leastScale`), the rest with its victim.
PowerUpLooks.venom = table.freeze({
	colour = table.freeze({ 150, 70, 200 }),
	dark = table.freeze({ 104, 38, 156 }),
	light = table.freeze({ 206, 150, 242 }),
	leastScale = 0.9,
	-- A venom shot carries this tag; each player's screen draws the stream
	-- from the plant's mouth (client AttackLooks).
	tag = "VenomShot",

	-- The mouth of a plant that spits: open for this long, the head toward a
	-- place this far from where it rests (units); on a look whose jaw does it,
	-- the jaw at `jaw` degrees. The stream stays with the mouth until it is open.
	spit = table.freeze({
		hold = 0.3,
		toward = table.freeze({ 0, -1.8, -2.2 }),
		jaw = 42,
		openSeconds = 0.12,
	}),
	-- A melee bite's jaws shut this long after it starts.
	landSeconds = 0.2,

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
	-- What sticks to the plant it hit, for as long as the venom lasts (Wylie):
	-- a blob `size` across with `arms` of smaller ones (`blobs` in all), `flat`
	-- as thick as they are wide, over `spreadDegrees` to each side of the hit.
	-- They run down by `slide` studs in all, and `drips` drop off, each every
	-- `dripSeconds`.
	stuck = table.freeze({
		blobs = 28,
		arms = 9,
		size = 1.7,
		flat = 0.32,
		spreadDegrees = 105,
		growSeconds = 0.18,
		fadeSeconds = 0.6,
		slide = 0.5,
		drips = 3,
		dripSeconds = 1.1,
		dripSize = 0.32,
		gravity = 30,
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
		-- Its point is this far behind the head's middle, and as far over it.
		fromHead = 0.9,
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

-- The Slash family (Wylie's chart): the blades are drawn by Rules/SlashLook, the
-- cloud and splash by Rules/VenomLook with these colours.
PowerUpLooks.slash = table.freeze({
	colour = table.freeze({ 214, 40, 44 }),
	dark = table.freeze({ 150, 16, 30 }),
	light = table.freeze({ 240, 92, 84 }),
	shine = table.freeze({ 255, 128, 108 }),
	leastScale = 0.9,
	-- A slash shot carries this tag; each player's screen draws the blades from
	-- the plant's right arm (client AttackLooks).
	tag = "SlashShot",

	-- The throwing arm: back until `wound`, in front at `through`, at rest by
	-- `stop`. The blades leave at `release`. `arms` has each level's: the bone
	-- they leave from (`left`, for a Strangle's vines), and how far back and in front the arm goes. The leaf arms
	-- of levels 1 and 2 turn (degrees up, curl and sweep forward); a mouth on a
	-- vine moves (to the outside, up, back, in the model's units) and opens by
	-- `gape` degrees.
	throw = table.freeze({
		wound = 0.14,
		release = 0.2,
		through = 0.26,
		stop = 0.6,
		gape = 34,
		arms = table.freeze({
			table.freeze({
				from = "LeafR11",
				left = "LeafL11",
				back = table.freeze({ 62, -10, -55 }),
				front = table.freeze({ 12, 0, 85 }),
			}),
			table.freeze({
				from = "LeafR7_2",
				left = "LeafL7_2",
				back = table.freeze({ 62, -10, -55 }),
				front = table.freeze({ 12, 0, 85 }),
			}),
			table.freeze({
				from = "HandR",
				left = "HandL",
				back = table.freeze({ -0.1, 0.35, 1.2 }),
				front = table.freeze({ -0.6, -0.5, -1.6 }),
			}),
			table.freeze({
				from = "HandR",
				left = "HandL",
				back = table.freeze({ -0.3, 0.7, 1.9 }),
				front = table.freeze({ -1.0, -0.1, -1.7 }),
			}),
			-- The two lower mouths.
			table.freeze({
				from = "Hand3",
				left = "Hand4",
				back = table.freeze({ 0.6, 0.2, 1.5 }),
				front = table.freeze({ 0.3, 0.5, -1.6 }),
			}),
			table.freeze({
				from = "Hand4",
				left = "Hand3",
				back = table.freeze({ 0.6, 0.4, 1.5 }),
				front = table.freeze({ 1.4, 0.6, -2.0 }),
			}),
		}),
	}),
	-- Ranged: `count` crescents of `radius` over `arc` degrees, `width` wide in
	-- the middle, one `apart` behind the other and, after `spreadStuds`, `spread`
	-- beside it. The middle one leans by `lean` degrees, the others `fan` more or
	-- less. Each spins like a shuriken, once every `turnStuds`, about a point `hub` of the way out.
	blades = table.freeze({
		count = 3,
		radius = 2,
		arc = 150,
		parts = 13,
		width = 1.05,
		thick = 0.2,
		edge = 0.3,
		apart = 4.2,
		spread = 1.7,
		spreadStuds = 8,
		turnStuds = 11,
		hub = 0.7,
		lean = 18,
		fan = 16,
		growStuds = 2.5,
	}),
	-- Boost: how much faster the blades of a ranged attack fly back.
	backSpeed = 1.4,
	-- Melee: the cloud stays this long.
	cloudSeconds = 1.6,
	cloud = PowerUpLooks.venom.cloud,
	splash = PowerUpLooks.venom.splash,
})

-- The Strangle family (Wylie's chart), drawn by Rules/StrangleLook: two vines,
-- `thick` studs across for a plant of scale 1, with a leaf at every
-- `leafEvery`th part. A boost turns the dark one orange.
PowerUpLooks.strangle = table.freeze({
	colour = table.freeze({ 104, 178, 58 }),
	dark = table.freeze({ 28, 84, 40 }),
	boost = table.freeze({ 240, 132, 24 }),
	leaf = table.freeze({ 132, 204, 76 }),
	leastScale = 0.9,
	-- A strangle shot carries this tag; each player's screen draws the vines
	-- from the plant's left arm (client AttackLooks).
	tag = "StrangleShot",
	thick = 0.42,
	leafEvery = 9,
	leafFrom = 0.3,
	-- The left arm throws as the right one does for a Slash.
	throw = PowerUpLooks.slash.throw,

	-- Ranged: both `long`, `apart` from the middle, once round each other every
	-- `twistStuds`, and they turn once as they fly `turnStuds`.
	flight = table.freeze({
		long = 11,
		parts = 44,
		apart = 0.5,
		twistStuds = 4.5,
		turnStuds = 16,
		leaf = 0.95,
	}),
	-- Round the victim's head, in the units of its model: `turns` each, from
	-- `from` ahead of its middle to `to` behind it (shares of half its length),
	-- `lift` of their thickness off its skin, `weave` more or less at a crossing.
	wrap = table.freeze({
		turns = 3,
		parts = 60,
		thick = 0.62,
		from = 0.8,
		to = 0.75,
		weave = 0.22,
		lift = 0.55,
		leaf = 0.42,
		windSeconds = 0.35,
		squeeze = 0.07,
		squeezeSeconds = 1.1,
	}),
	-- Each level's main head, by its Head bone, in the units of its model: where
	-- its middle is, and half its size (across, up, long).
	heads = table.freeze({
		table.freeze({
			at = table.freeze({ 0, 0.13, -0.6 }),
			half = table.freeze({ 1, 0.5, 0.82 }),
		}),
		table.freeze({
			at = table.freeze({ 0, 0.05, -1 }),
			half = table.freeze({ 0.95, 0.52, 1.45 }),
		}),
		table.freeze({
			at = table.freeze({ 0, 0.09, -0.76 }),
			half = table.freeze({ 1.02, 0.64, 1.27 }),
		}),
		table.freeze({
			at = table.freeze({ 0, 0.08, -1.1 }),
			half = table.freeze({ 0.83, 0.43, 1.18 }),
		}),
		table.freeze({
			at = table.freeze({ 0, 0.08, -1 }),
			half = table.freeze({ 0.92, 0.48, 1.1 }),
		}),
		table.freeze({
			at = table.freeze({ 0, 0.12, -1.5 }),
			half = table.freeze({ 0.95, 0.7, 1.45 }),
		}),
	}),
})

return table.freeze(PowerUpLooks)
