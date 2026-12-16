--[[
	The centipede model (imported by Wylie into ServerStorage as `model`,
	from models/creatures/Centipede.glb, build 26K). Model space is studs
	before scaling, +y up, front (the head) -z, the ground at y 0. The
	moves and the model's size are in Config/CentipedeMoves (generated from
	Centipede.json by scripts/models/centipede_config.py).

	Normal movement (Wylie): the legs step in a wave from the head to the
	tail, the body in a slight S, the long antennae waving. Flee: it runs
	straight away from the plant (Creatures.runAway) with a bigger S, the
	head jumping first and the jump fading out half way along the body
	(the jump is in the model's moves, so the server doesn't hop it).
]]

local CentipedeModel = {}

CentipedeModel.model = "Centipede"
CentipedeModel.body = "Plate8"
-- The game scale (Wylie, build 26L: 125% of the previewed size, about
-- 7.5 studs from the head to the last plate; the model's legs are also
-- 125% longer than in 26K, so it stands higher).
CentipedeModel.scale = 1.25
-- Parts at the front (-z) and on the right (+x), used to find which way
-- Studio's import faced the model.
CentipedeModel.frontPart =
	table.freeze({ name = "Head", centre = table.freeze({ 0, 0.61, -2.862 }) })
CentipedeModel.rightPart =
	table.freeze({ name = "LegR8", centre = table.freeze({ 0.873, 0.468, 0.039 }) })
-- Studio's import turns models round (degrees about up); as for the fly.
CentipedeModel.importTurn = 180
-- Parts only for the preview pictures; removed in the game.
CentipedeModel.previewOnly = table.freeze({ PreviewGround = true, PreviewMarks = true })

-- Colours by the start of a part's name (Wylie: body f4bb47, legs and
-- antennae 5b4112, mandibles 8e351a, a lighter f9cf85 line where the
-- plates meet). Longer names are checked first, so PlateLine is black.
CentipedeModel.colourPrefixes = table.freeze({
	{ prefix = "PlateLine", colour = table.freeze({ 0, 0, 0 }) },
	{ prefix = "PlateSeam", colour = table.freeze({ 249, 207, 133 }) },
	{ prefix = "Plate", colour = table.freeze({ 244, 187, 71 }) },
	{ prefix = "HeadLine", colour = table.freeze({ 0, 0, 0 }) },
	{ prefix = "HeadSeam", colour = table.freeze({ 249, 207, 133 }) },
	{ prefix = "Head", colour = table.freeze({ 244, 187, 71 }) },
	{ prefix = "MandibleLine", colour = table.freeze({ 0, 0, 0 }) },
	{ prefix = "Mandibles", colour = table.freeze({ 142, 53, 26 }) },
	{ prefix = "Antenna", colour = table.freeze({ 91, 65, 18 }) },
	{ prefix = "Leg", colour = table.freeze({ 91, 65, 18 }) },
	{ prefix = "TailLegs", colour = table.freeze({ 91, 65, 18 }) },
})

-- The walk eases out over `blendSeconds` as a flee starts and back in as
-- it ends.
CentipedeModel.blendSeconds = 0.15
-- Studs above the model's top for the name label.
CentipedeModel.labelGap = 1
-- Tag on each centipede's root part, so the client animates it.
CentipedeModel.tag = "CentipedeModel"

return table.freeze(CentipedeModel)
