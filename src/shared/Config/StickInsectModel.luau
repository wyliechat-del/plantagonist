--[[
	The stick insect model (imported by Wylie into ServerStorage as
	`model`, from models/creatures/StickInsect.glb, build 26M). Model space
	is studs before scaling, +y up, front (the face) -z, the ground at y 0.
	The moves and the model's size are in Config/StickInsectMoves
	(generated from StickInsect.json by scripts/models/stick_insect_config.py).

	Normal movement (Wylie): a slow tripod walk with all six legs (1 stud a
	second), then a stop where the head looks left and right, then on
	again; the antennae (three segments each) wave all the time. Flee: it
	rears up and backs away from the plant on its back four legs, facing
	it, waving its front legs in the air (Creatures.backAway).
]]

local StickInsectModel = {}

StickInsectModel.model = "StickInsect"
StickInsectModel.body = "Thorax"
-- The game scale: 1, the size Wylie approved in the previews (about 6
-- studs from the head to the tail, the antennae 4 more).
StickInsectModel.scale = 1
-- Parts at the front (-z) and on the right (+x), used to find which way
-- Studio's import faced the model.
StickInsectModel.frontPart =
	table.freeze({ name = "Head", centre = table.freeze({ 0, 1.431, -2.86 }) })
StickInsectModel.rightPart =
	table.freeze({ name = "LegR2", centre = table.freeze({ 0.997, 0.881, -1.25 }) })
-- Studio's import turns models round (degrees about up); as for the fly.
StickInsectModel.importTurn = 180
-- Parts only for the preview pictures; removed in the game.
StickInsectModel.previewOnly = table.freeze({ PreviewGround = true, PreviewMarks = true })
local back = table.freeze({ 244, 187, 71 }) -- f4bb47 (Wylie): fin, middle and back legs
local front = table.freeze({ 161, 99, 59 }) -- a1633b (Wylie): thorax, chest, neck, head, front legs
local dark = table.freeze({ 101, 58, 42 }) -- 653a2a (Wylie): antennae and feet
local vein = table.freeze({ 190, 136, 40 }) -- be8828: the fin's veins
local black = table.freeze({ 0, 0, 0 })
local white = table.freeze({ 255, 255, 255 })
StickInsectModel.colours = table.freeze({
	Abdomen = back,
	Veins = vein,
	Thorax = front,
	Chest = front,
	Neck = front,
	Head = front,
	Eyes = white,
	Pupils = black,
	AntennaR1 = dark,
	AntennaR2 = dark,
	AntennaR3 = dark,
	AntennaL1 = dark,
	AntennaL2 = dark,
	AntennaL3 = dark,
	Outline = black,
	ThoraxLine = black,
	ChestLine = black,
	NeckLine = black,
	HeadLine = black,
	LegR1 = front,
	FootR1 = dark,
	LegR2 = back,
	FootR2 = dark,
	LegR3 = back,
	FootR3 = dark,
	LegL1 = front,
	FootL1 = dark,
	LegL2 = back,
	FootL2 = dark,
	LegL3 = back,
	FootL3 = dark,
})
-- Studs above the model's top for the name label.
StickInsectModel.labelGap = 1
-- Tag on each stick insect's root part, so the client animates it.
StickInsectModel.tag = "StickInsectModel"

return table.freeze(StickInsectModel)
