--[[
	The praying mantis model (imported by Wylie into ServerStorage as
	`model`, from models/creatures/Mantis.glb, build 26E; clockwork walk 26F). Model space is
	studs before scaling, +y up, front (the face) -z, the ground at y 0.
	The moves and the model's size are in Config/MantisMoves (generated
	from Mantis.json by scripts/models/mantis_config.py).

	Normal movement (Wylie): a slow walk, one leg at a time; each front leg
	steps, comes back and steps again; the antennae wave all the time.
	Flee: it stops where it is, rears up on its back legs and folds its
	front legs into the praying pose for MantisMoves.fleeSeconds (the
	server keeps it still: Creatures.frightCoil), while the angelic mantis
	sound plays.
]]

local MantisModel = {}

MantisModel.model = "Mantis"
MantisModel.body = "Chest"
-- The game scale: 1, the size Wylie approved in the previews (about 5.6
-- studs from the front feet to the wing tips).
MantisModel.scale = 1
-- Parts at the front (-z) and on the right (+x), used to find which way
-- Studio's import faced the model.
MantisModel.frontPart = table.freeze({ name = "Head", centre = table.freeze({ 0, 2.235, -1.2 }) })
MantisModel.rightPart =
	table.freeze({ name = "ArmR", centre = table.freeze({ 0.325, 1.311, -1.321 }) })
-- Studio's import turns models round (degrees about up); as for the fly.
MantisModel.importTurn = 180
-- Parts only for the preview pictures; removed in the game.
MantisModel.previewOnly = table.freeze({ PreviewGround = true, PreviewMarks = true })
local red = table.freeze({ 210, 58, 46 }) -- d23a2e (Wylie)
local grey = table.freeze({ 140, 130, 121 }) -- 8c8279 (Wylie)
local black = table.freeze({ 0, 0, 0 })
MantisModel.colours = table.freeze({
	Abdomen = grey,
	Wings = red,
	Chest = red,
	Head = red,
	Eyes = table.freeze({ 255, 255, 255 }),
	Pupils = black,
	AntennaR = black,
	AntennaL = black,
	Outline = black,
	ChestLine = black,
	HeadLine = black,
	ArmR = red,
	ArmL = red,
	ForeR = red,
	ForeL = red,
	ArmLineR = black,
	ArmLineL = black,
	ForeLineR = black,
	ForeLineL = black,
	LegR2 = grey,
	LegL2 = grey,
	LegR3 = grey,
	LegL3 = grey,
	LegLineR2 = black,
	LegLineL2 = black,
	LegLineR3 = black,
	LegLineL3 = black,
})
-- Studs above the model's top for the name label.
MantisModel.labelGap = 1
-- Tag on each mantis's root part, so the client animates it.
MantisModel.tag = "MantisModel"

return table.freeze(MantisModel)
