--[[
	The nut model (scripts/models/build_nut.py, imported by Wylie into
	ServerStorage as `model`), for the nuts spilled when a plant loses rings.
	Copied from models/creatures/Nut.json: each part's colour, the body part
	and its middle (`bodyCentre`, in the model's own space, whose base is at
	y = 0), and the rock: `swing` degrees either side of upright about the
	base, `shrink` smaller at the ends, once every `rockSeconds`.
]]

local NutModel = {}

NutModel.model = "Nut"
NutModel.body = "Nut"
NutModel.bodyCentre = table.freeze({ 0, 1.062, 0 })
-- The model's height in its own space, and the height the game scales
-- it to.
NutModel.modelHeight = 3.051
NutModel.height = 1.5
-- Studio's import turns the model round (degrees about up); this turns
-- it back so the face is at the front.
NutModel.importTurn = 180
NutModel.colours = table.freeze({
	Nut = table.freeze({ 161, 99, 60 }),
	Cap = table.freeze({ 101, 56, 41 }),
	Leaf = table.freeze({ 140, 198, 63 }),
	Eyes = table.freeze({ 255, 255, 255 }),
	Black = table.freeze({ 0, 0, 0 }),
	Outline = table.freeze({ 0, 0, 0 }),
})
NutModel.swing = 15
NutModel.shrink = 0.15
NutModel.rockSeconds = 1.28
-- Tag on each nut's root part, so the client rocks it.
NutModel.tag = "NutModel"

return table.freeze(NutModel)
