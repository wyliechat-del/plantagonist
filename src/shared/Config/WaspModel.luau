--[[
	The wasp model (imported by Wylie into ServerStorage as `model`, from
	models/creatures/Wasp.glb). Copied from Wasp.json: part colours, the
	thorax (`body`) and its middle (`bodyCentre`, in the model's own space),
	the moves that run all the time (wings, antennae and legs) and the flee.
	Hinges are in model space (studs, before scaling; +y up, front -z).

	`moves` are in the preview's order, outermost first: a part with
	several moves turns by the later (inner) ones first. "all" moves the
	whole wasp, last of all. A move with `event` plays over the flee (keys
	{ share, offset, scale, turn } as in Rules/Motion.keys; turns are
	degrees about `axis` through `hinge`); the others flap between `from`
	and `to` degrees `cycles` times every `loopSeconds`. The preview's flee
	also lifts the wasp; in the game the server does that
	(Creatures.fleeRise), so the "all" keys here only tip it.
]]

local WaspModel = {}

WaspModel.model = "Wasp"
WaspModel.body = "Thorax"
WaspModel.bodyCentre = table.freeze({ 0, 1.479, 0 })
-- Length (antennae to tail) in model space, and the length the game
-- scales it to (Wylie, build 25F: 1 stud bigger than the 3.4 previewed). The lowest point (the
-- feet) is `feetBelowCentre` below the thorax's middle and the top is
-- `height` above the lowest point.
WaspModel.modelLength = 3.407
WaspModel.length = 4.4
WaspModel.feetBelowCentre = 1.605
WaspModel.height = 2.712
-- Parts used to find which way Studio's import faced the model: one at the
-- front (-z) and one on the right (+x) of the thorax's middle.
WaspModel.frontPart = table.freeze({ name = "Head", centre = table.freeze({ 0, 1.732, -0.889 }) })
WaspModel.rightPart =
	table.freeze({ name = "LegR2", centre = table.freeze({ 0.369, 0.575, -0.201 }) })
-- Studio's import turns models round (degrees about up); as for the fly.
WaspModel.importTurn = 180
local purple = table.freeze({ 172, 100, 217 }) -- ac64d9, from Wylie's drawing
local black = table.freeze({ 0, 0, 0 })
local white = table.freeze({ 255, 255, 255 })
WaspModel.colours = table.freeze({
	Head = purple,
	Thorax = purple,
	Fur = purple,
	Abdomen = purple,
	Stripes = black,
	Waist = purple,
	Outline = black,
	TailRim = black,
	Limbs = black,
	AntennaTips = black,
	Eyes = black,
	EyeShine = white,
	LegR1 = black,
	LegL1 = black,
	LegR2 = black,
	LegL2 = black,
	LegR3 = black,
	LegL3 = black,
	WingFrontR = white,
	WingRimFrontR = black,
	WingFrontL = white,
	WingRimFrontL = black,
	WingBackR = white,
	WingRimBackR = black,
	WingBackL = white,
	WingRimBackL = black,
})
-- Wylie: white wings, 50% see-through.
WaspModel.transparency =
	table.freeze({ WingFrontR = 0.5, WingFrontL = 0.5, WingBackR = 0.5, WingBackL = 0.5 })
-- Studs above the model's top for the name label.
WaspModel.labelGap = 1

-- Wings flap 6 times a loop (Wylie: a bit faster than the bee's 5), the
-- outer antennae lift twice and each leg swings out to its side once.
WaspModel.loopSeconds = 1.2
local still = table.freeze({ 0, 0, 0 })
local same = table.freeze({ 1, 1, 1 })
WaspModel.moves = table.freeze({
	table.freeze({
		parts = table.freeze({ "LegR1" }),
		hinge = table.freeze({ 0.261, 1.178, -0.318 }),
		axis = table.freeze({ 0, 0, 1 }),
		from = 0,
		to = 15,
		cycles = 1,
	}),
	table.freeze({
		parts = table.freeze({ "LegL1" }),
		hinge = table.freeze({ -0.261, 1.178, -0.318 }),
		axis = table.freeze({ 0, 0, 1 }),
		from = 0,
		to = -15,
		cycles = 1,
	}),
	table.freeze({
		parts = table.freeze({ "LegR2" }),
		hinge = table.freeze({ 0.261, 1.092, -0.169 }),
		axis = table.freeze({ 0, 0, 1 }),
		from = 0,
		to = 15,
		cycles = 1,
	}),
	table.freeze({
		parts = table.freeze({ "LegL2" }),
		hinge = table.freeze({ -0.261, 1.092, -0.169 }),
		axis = table.freeze({ 0, 0, 1 }),
		from = 0,
		to = -15,
		cycles = 1,
	}),
	table.freeze({
		parts = table.freeze({ "LegR3" }),
		hinge = table.freeze({ 0.261, 1.044, -0.025 }),
		axis = table.freeze({ 0, 0, 1 }),
		from = 0,
		to = 15,
		cycles = 1,
	}),
	table.freeze({
		parts = table.freeze({ "LegL3" }),
		hinge = table.freeze({ -0.261, 1.044, -0.025 }),
		axis = table.freeze({ 0, 0, 1 }),
		from = 0,
		to = -15,
		cycles = 1,
	}),
	table.freeze({
		parts = table.freeze({ "WingFrontR", "WingRimFrontR" }),
		hinge = table.freeze({ 0.287, 1.556, 0.109 }),
		axis = table.freeze({ 0, 0, 1 }),
		from = -25,
		to = 25,
		cycles = 6,
	}),
	table.freeze({
		parts = table.freeze({ "WingFrontL", "WingRimFrontL" }),
		hinge = table.freeze({ -0.287, 1.556, 0.109 }),
		axis = table.freeze({ 0, 0, 1 }),
		from = 25,
		to = -25,
		cycles = 6,
	}),
	table.freeze({
		parts = table.freeze({ "WingBackR", "WingRimBackR" }),
		hinge = table.freeze({ 0.287, 1.556, 0.109 }),
		axis = table.freeze({ 0, 0, 1 }),
		from = -25,
		to = 25,
		cycles = 6,
	}),
	table.freeze({
		parts = table.freeze({ "WingBackL", "WingRimBackL" }),
		hinge = table.freeze({ -0.287, 1.556, 0.109 }),
		axis = table.freeze({ 0, 0, 1 }),
		from = 25,
		to = -25,
		cycles = 6,
	}),
	table.freeze({
		parts = table.freeze({ "AntennaTips" }),
		hinge = table.freeze({ 0, 2.511, -1.136 }),
		axis = table.freeze({ 1, 0, 0 }),
		from = 0,
		to = 35,
		cycles = 2,
	}),
	table.freeze({
		event = "flee",
		parts = "all",
		hinge = table.freeze({ 0, 1.479, 0 }),
		axis = table.freeze({ 1, 0, 0 }),
		keys = table.freeze({
			{ 0, still, same, 0 },
			{ 0.15, still, same, 20 },
			{ 0.85, still, same, 20 },
			{ 1, still, same, 0 },
		}),
	}),
	table.freeze({
		event = "flee",
		parts = table.freeze({ "Abdomen", "Stripes", "TailRim" }),
		hinge = table.freeze({ 0, 0.973, 0.506 }),
		axis = table.freeze({ 1, 0, 0 }),
		keys = table.freeze({
			{ 0, still, same, 0 },
			{ 0.2, still, same, 0 },
			{ 0.2929, still, same, -30 },
			{ 0.3857, still, same, 30 },
			{ 0.4786, still, same, -30 },
			{ 0.5714, still, same, 30 },
			{ 0.6643, still, same, -30 },
			{ 0.7571, still, same, 30 },
			{ 0.85, still, same, 0 },
			{ 1, still, same, 0 },
		}),
	}),
	table.freeze({
		event = "flee",
		parts = table.freeze({ "LegR1", "LegL1" }),
		hinge = table.freeze({ 0, 1.178, -0.318 }),
		axis = table.freeze({ 1, 0, 0 }),
		keys = table.freeze({
			{ 0, still, same, 0 },
			{ 0.15, still, same, 40 },
			{ 0.85, still, same, 40 },
			{ 1, still, same, 0 },
		}),
	}),
	table.freeze({
		event = "flee",
		parts = table.freeze({ "LegR2", "LegL2" }),
		hinge = table.freeze({ 0, 1.092, -0.169 }),
		axis = table.freeze({ 1, 0, 0 }),
		keys = table.freeze({
			{ 0, still, same, 0 },
			{ 0.15, still, same, 40 },
			{ 0.85, still, same, 40 },
			{ 1, still, same, 0 },
		}),
	}),
	table.freeze({
		event = "flee",
		parts = table.freeze({ "LegR3", "LegL3" }),
		hinge = table.freeze({ 0, 1.044, -0.025 }),
		axis = table.freeze({ 1, 0, 0 }),
		keys = table.freeze({
			{ 0, still, same, 0 },
			{ 0.15, still, same, 40 },
			{ 0.85, still, same, 40 },
			{ 1, still, same, 0 },
		}),
	}),
})
-- Tag on each wasp's root part, so the client animates it.
WaspModel.tag = "WaspModel"

return table.freeze(WaspModel)
