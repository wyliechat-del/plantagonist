--[[
	The chameleon model (imported by Wylie into ServerStorage as `model`,
	from models/creatures/Chameleon.glb, build 26N). Model space is studs
	before scaling, +y up, front (the snout) -z, the perch under its feet
	at y 0. The moves are in Config/ChameleonMoves (generated from
	Chameleon.json by scripts/models/chameleon_config.py).

	Wylie: it never moves. It sits on a perch (Config/Creatures.chameleon)
	and rocks side to side, then forward and back. Flee: it turns to face
	the plant, goes orange with red bands, opens its jaw and spits its
	tongue once at the plant (no damage), then fades back to green.
]]

local ChameleonModel = {}

ChameleonModel.model = "Chameleon"
ChameleonModel.body = "Body"
-- The game scale: 1, the size Wylie approved in the previews (about 4
-- studs from the snout to the hips, the tail curl behind).
ChameleonModel.scale = 1
-- Parts at the front (-z) and on the right (+x), used to find which way
-- Studio's import faced the model.
ChameleonModel.frontPart =
	table.freeze({ name = "Eyes", centre = table.freeze({ 0, 1.676, -1.988 }) })
ChameleonModel.rightPart =
	table.freeze({ name = "LegRF", centre = table.freeze({ 0.383, 0.648, -0.979 }) })
-- Studio's import turns models round (degrees about up); as for the fly.
ChameleonModel.importTurn = 180
-- Parts only for the preview pictures; removed in the game.
ChameleonModel.previewOnly = table.freeze({ PreviewLog = true })
local skin = table.freeze({ 140, 198, 63 }) -- 8cc63f (Wylie)
local yellow = table.freeze({ 247, 225, 53 }) -- f7e135
local pink = table.freeze({ 224, 122, 138 }) -- e07a8a: inside the mouth
local tongue = table.freeze({ 122, 20, 20 }) -- 7a1414 (Wylie: dark red)
local black = table.freeze({ 0, 0, 0 })
local white = table.freeze({ 255, 255, 255 })
ChameleonModel.colours = table.freeze({
	Body = skin,
	Jaw = skin,
	Feet = skin,
	LegRF = skin,
	LegLF = skin,
	LegRB = skin,
	LegLB = skin,
	Bands = yellow,
	Spots = yellow,
	Eyes = white,
	Pupils = black,
	Line = black,
	JawLine = black,
	FeetLine = black,
	LegRFLine = black,
	LegLFLine = black,
	LegRBLine = black,
	LegLBLine = black,
	MouthTop = pink,
	MouthBottom = pink,
	Tongue = tongue,
	TongueTip = tongue,
})
-- Studs above the model's top for the name label.
ChameleonModel.labelGap = 1
-- Tag on each chameleon's root part, so the client animates it.
ChameleonModel.tag = "ChameleonModel"

return table.freeze(ChameleonModel)
