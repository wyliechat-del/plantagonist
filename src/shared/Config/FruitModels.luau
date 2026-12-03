--[[
	Fruit models with faces (built by scripts/models/build_<fruit>.py,
	imported by Wylie into ServerStorage). Used for the forest trees' fruit.

	For each power up: the ServerStorage model's name, the part whose middle
	(`bodyCentre`, in the model's own space: +Y up, faces -Z, the base at
	y = 0) places the model, each part's colour (from the model's JSON; the
	game sets them in case Studio reads the GLB colour differently), and the
	leaf that flaps (`parts`, `hinge`, `axis`, from `from` to `to` degrees).
]]

local FruitModels = {}

local WHITE = table.freeze({ 255, 255, 255 })
local BLACK = table.freeze({ 0, 0, 0 })

FruitModels.byPowerUp = table.freeze({
	wasp = table.freeze({
		model = "DragonfruitVenom",
		body = "Skin",
		bodyCentre = table.freeze({ 0, 1, 0 }),
		colours = table.freeze({
			Skin = table.freeze({ 204, 40, 128 }),
			ScaleMid = table.freeze({ 165, 105, 95 }),
			ScaleTip = table.freeze({ 110, 175, 40 }),
			Eyes = WHITE,
			Outline = BLACK,
		}),
	}),
	snake = table.freeze({
		model = "AppleSlash",
		body = "Apple",
		bodyCentre = table.freeze({ 0, 0.96, 0 }),
		colours = table.freeze({
			Apple = table.freeze({ 193, 39, 45 }),
			Stem = table.freeze({ 115, 52, 22 }),
			Leaf = table.freeze({ 140, 198, 63 }),
			Eyes = WHITE,
			Outline = BLACK,
			LeafRim = BLACK,
		}),
		leaf = table.freeze({
			parts = table.freeze({ "Leaf", "LeafRim" }),
			hinge = table.freeze({ 0.006, 2.02, -0.086 }),
			axis = table.freeze({ 0, 0, 1 }),
			from = -15,
			to = 15,
		}),
	}),
	chameleon = table.freeze({
		model = "OrangeStrangle",
		body = "Orange",
		bodyCentre = table.freeze({ 0, 1.011, 0 }),
		colours = table.freeze({
			Orange = table.freeze({ 241, 90, 36 }),
			Stem = table.freeze({ 61, 135, 68 }),
			Leaf = table.freeze({ 61, 135, 68 }),
			Eyes = WHITE,
			Outline = BLACK,
			LeafRim = BLACK,
		}),
		leaf = table.freeze({
			parts = table.freeze({ "Leaf", "LeafRim" }),
			hinge = table.freeze({ 0.006, 2.106, -0.086 }),
			axis = table.freeze({ 0, 0, 1 }),
			from = 15,
			to = -15,
		}),
	}),
})

-- The pineapple (special moves, build 23). Placed from its body's middle
-- with world axes, turned `importTurn` degrees (the GLB import faces it
-- backwards). On each landing its crown spreads: `spread` parts widen by
-- `wide` and shorten by `short` about `hinge`, and turn `turn` degrees
-- about `axis` (the moves from models/creatures/Pineapple.json).
local CROWN_HINGE = table.freeze({ 0, 1.96, 0 })
local function outerSpike(n: number, hinge: { number }, axis: { number })
	return table.freeze({
		parts = table.freeze({ `OuterSpike{n}`, `OuterSpikeRim{n}` }),
		hinge = table.freeze(hinge),
		axis = table.freeze(axis),
		wide = 1,
		short = 1,
		turn = 22,
	})
end
FruitModels.pineapple = table.freeze({
	model = "PineappleSpecial",
	body = "Body",
	bodyCentre = table.freeze({ 0, 1.001, 0 }),
	worldAxes = true,
	importTurn = 180,
	colours = table.freeze({
		Body = table.freeze({ 244, 187, 71 }),
		Lattice = table.freeze({ 250, 149, 30 }),
		Crown = table.freeze({ 93, 124, 44 }),
		CrownLight = table.freeze({ 140, 198, 63 }),
		Eyes = WHITE,
		Outline = BLACK,
		CrownRim = BLACK,
		OuterSpike1 = table.freeze({ 93, 124, 44 }),
		OuterSpike2 = table.freeze({ 140, 198, 63 }),
		OuterSpike3 = table.freeze({ 93, 124, 44 }),
		OuterSpike4 = table.freeze({ 140, 198, 63 }),
		OuterSpike5 = table.freeze({ 93, 124, 44 }),
		OuterSpike6 = table.freeze({ 140, 198, 63 }),
		OuterSpikeRim1 = BLACK,
		OuterSpikeRim2 = BLACK,
		OuterSpikeRim3 = BLACK,
		OuterSpikeRim4 = BLACK,
		OuterSpikeRim5 = BLACK,
		OuterSpikeRim6 = BLACK,
	}),
	spread = table.freeze({
		table.freeze({
			parts = table.freeze({ "Crown", "CrownLight", "CrownRim" }),
			hinge = CROWN_HINGE,
			wide = 1.25,
			short = 0.9,
			turn = 0,
		}),
		outerSpike(1, { 0, 1.96, -0.021 }, { -1, 0, 0 }),
		outerSpike(2, { 0.018, 1.96, -0.011 }, { -0.5, 0, -0.866 }),
		outerSpike(3, { 0.018, 1.96, 0.011 }, { 0.5, 0, -0.866 }),
		outerSpike(4, { 0, 1.96, 0.021 }, { 1, 0, 0 }),
		outerSpike(5, { -0.018, 1.96, 0.011 }, { 0.5, 0, 0.866 }),
		outerSpike(6, { -0.018, 1.96, -0.011 }, { -0.5, 0, 0.866 }),
	}),
})

-- Lost power ups (popped from a plant's slots) drop as their family's
-- fruit (build 23): the key is a power up whose fruit the family uses, or
-- "pineapple".
FruitModels.byFamily = table.freeze({
	Venom = "wasp",
	BiteAndSlash = "snake",
	Strangle = "chameleon",
	SpecialMove = "pineapple",
})

-- Height of every fruit model (studs).
FruitModels.height = 2

-- The bounce from the previews: a hop `height` high, then on landing a
-- squish from the base to `squash` of full height and back, for the last
-- `squashShare` of each `seconds` long bounce. The leaf flaps once a bounce.
FruitModels.bounce = table.freeze({ height = 0.3, squash = 0.8, squashShare = 0.3, seconds = 1.2 })

-- Fruit the client bounces carry this tag.
FruitModels.bounceTag = "BouncingFruit"

return table.freeze(FruitModels)
