--[[
	The toad model (imported by Wylie into ServerStorage as `model`, from
	models/creatures/Toad.glb, build 26D). Model space is studs before
	scaling, +y up, front (the face) -z, the ground at y 0. The moves, the
	hop timings and the model's size are in Config/ToadMoves (generated
	from Toad.json by scripts/models/toad_config.py).

	Normal movement (Wylie): three little hops, then it sits and flicks its
	tongue (the mouth turns into a pout while the tongue is out). Flee: two
	big leaps away from the plant that scared it, then back to normal. The
	server moves it forward only while it is in the air.
]]

local ToadModel = {}

ToadModel.model = "Toad"
ToadModel.body = "Body"
-- The game scale: 1, the size Wylie approved in the previews (4.5 studs
-- from the front toes to the back feet).
ToadModel.scale = 1
-- A part at the front (-z) of the body's middle, used to find which way
-- Studio's import faced the model. The toad is the same on both sides, so
-- it needs no part on the right.
ToadModel.frontPart = table.freeze({ name = "Mouth", centre = table.freeze({ 0, 2.482, -1.749 }) })
-- Studio's import turns models round (degrees about up); as for the fly.
ToadModel.importTurn = 180
-- Parts only for the preview pictures; removed in the game.
ToadModel.previewOnly = table.freeze({ PreviewGround = true, PreviewMarks = true })
local purple = table.freeze({ 144, 52, 232 }) -- 9034e8 (Wylie)
local black = table.freeze({ 0, 0, 0 })
ToadModel.colours = table.freeze({
	Body = purple,
	EyeBumps = purple,
	FrontLegs = purple,
	FrontWebs = purple,
	Thighs = purple,
	Feet = purple,
	BackWebs = purple,
	Tummy = table.freeze({ 201, 179, 226 }), -- c9b3e2 (Wylie)
	Tongue = table.freeze({ 212, 80, 226 }), -- d450e2 (Wylie)
	Eyes = table.freeze({ 255, 255, 255 }),
	Pupils = black,
	Mouth = black,
	Pout = black,
	BodyLine = black,
	EyeLine = black,
	FrontLine = black,
	ThighLine = black,
	FootLine = black,
	TongueLine = black,
})
-- Parts hidden at rest (shown by their moves: the tongue and the pout).
ToadModel.hiddenAtRest = table.freeze({ Tongue = true, TongueLine = true, Pout = true })
-- Studs above the model's top for the name label.
ToadModel.labelGap = 1
-- Tag on each toad's root part, so the client animates it.
ToadModel.tag = "ToadModel"

return table.freeze(ToadModel)
