--[[
	The fly model (scripts/models/build_fly.py, imported by Wylie into
	ServerStorage as `model`). Copied from models/creatures/Fly.json: each
	part's colour, the see-through parts, the body part and its middle
	(`bodyCentre`, in the model's own space) that places it, and the moves:
	`parts` turn about `hinge` round `axis` between `from` and `to` degrees,
	`cycles` times every `loopSeconds` (the preview clip's length).
]]

local FlyModel = {}

FlyModel.model = "Fly"
FlyModel.body = "Body"
FlyModel.bodyCentre = table.freeze({ 0, -0.096, -0.01 })
-- The model's full height (wings included) in its own space, and the
-- height the game scales it to.
FlyModel.modelHeight = 2.418
FlyModel.height = 1.5
-- Studio's import turns the model round (degrees about up); this turns it
-- back so the eyes lead (they flew backwards in build 17E).
FlyModel.importTurn = 180
FlyModel.colours = table.freeze({
	Body = table.freeze({ 98, 98, 98 }),
	Eyes = table.freeze({ 140, 198, 63 }),
	Pupils = table.freeze({ 0, 0, 0 }),
	Legs = table.freeze({ 0, 0, 0 }),
	Outline = table.freeze({ 0, 0, 0 }),
	WingR = table.freeze({ 147, 39, 143 }),
	WingL = table.freeze({ 147, 39, 143 }),
	WingRimR = table.freeze({ 0, 0, 0 }),
	WingRimL = table.freeze({ 0, 0, 0 }),
})
FlyModel.transparency = table.freeze({
	WingR = 0.6,
	WingL = 0.6,
})
FlyModel.loopSeconds = 1.28
FlyModel.moves = table.freeze({
	table.freeze({
		parts = table.freeze({ "WingR", "WingRimR" }),
		hinge = table.freeze({ 0.144, 0.372, 0.048 }),
		axis = table.freeze({ 0, 0, 1 }),
		from = 30,
		to = -45,
		cycles = 3,
	}),
	table.freeze({
		parts = table.freeze({ "WingL", "WingRimL" }),
		hinge = table.freeze({ -0.144, 0.372, 0.048 }),
		axis = table.freeze({ 0, 0, 1 }),
		from = -30,
		to = 45,
		cycles = 3,
	}),
	table.freeze({
		parts = table.freeze({ "Legs" }),
		hinge = table.freeze({ 0, -0.336, 0.12 }),
		axis = table.freeze({ 1, 0, 0 }),
		from = -7.5,
		to = 7.5,
		cycles = 1,
	}),
})
-- Tag on each fly's root part, so the client animates it.
FlyModel.tag = "FlyModel"

return table.freeze(FlyModel)
