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

-- Height of every fruit model (studs).
FruitModels.height = 2

-- The bounce from the previews: a hop `height` high, then on landing a
-- squish from the base to `squash` of full height and back, for the last
-- `squashShare` of each `seconds` long bounce. The leaf flaps once a bounce.
FruitModels.bounce = table.freeze({ height = 0.3, squash = 0.8, squashShare = 0.3, seconds = 1.2 })

-- Fruit the client bounces carry this tag.
FruitModels.bounceTag = "BouncingFruit"

return table.freeze(FruitModels)
