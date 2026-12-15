--[[
	The bull ant model (imported by Wylie into ServerStorage as `model`,
	from models/creatures/BullAnt.glb, build 26J). Model space is studs
	before scaling, +y up, front (the mandibles) -z, the ground at y 0.
	The moves and the model's size are in Config/BullAntMoves (generated
	from BullAnt.json by scripts/models/bull_ant_config.py).

	Normal movement (Wylie): a tripod walk, all six legs in rhythm, a bit
	faster than the spider (Creatures.wanderSpeedShare); the antennae
	punch forward, right then left. Flee: it stands still facing the plant
	(Creatures.frightCoil), angry lids drop over its eyes, the tail rises,
	the head drops and the mandibles snap shut BullAntMoves.snaps times,
	each with `snapSound`. The crawler loop stops while it does.
]]

local BullAntModel = {}

BullAntModel.model = "BullAnt"
BullAntModel.body = "Thorax"
-- The game scale: 1, the size Wylie approved in the previews (about 5.5
-- studs from the mandible tips to the tail).
BullAntModel.scale = 1
-- Parts at the front (-z) and on the right (+x), used to find which way
-- Studio's import faced the model.
BullAntModel.frontPart = table.freeze({ name = "Head", centre = table.freeze({ 0, 1.1, -0.59 }) })
BullAntModel.rightPart =
	table.freeze({ name = "LegR2", centre = table.freeze({ 1.018, 0.654, 0.423 }) })
-- Studio's import turns models round (degrees about up); as for the fly.
BullAntModel.importTurn = 180
-- Parts only for the preview pictures; removed in the game.
BullAntModel.previewOnly = table.freeze({ PreviewGround = true, PreviewMarks = true })

local red = table.freeze({ 193, 39, 45 }) -- c1272d (Wylie)
local brown = table.freeze({ 147, 82, 50 }) -- 935232 (Wylie)
local black = table.freeze({ 0, 0, 0 })
local colours = {
	Head = red,
	Thorax = red,
	Waist = red,
	Eyes = table.freeze({ 255, 255, 255 }),
	Pupils = black,
	HeadLine = black,
	BodyLine = black,
	WaistLine = black,
	Tail = black,
}
for _, side in { "R", "L" } do
	colours["Lid" .. side] = red
	colours["LidLine" .. side] = black
	for _, piece in { "Mandible", "Antenna", "Stalk" } do
		colours[piece .. side] = brown
		colours[piece .. "Line" .. side] = black
	end
	for leg = 1, 3 do
		colours[`Leg{side}{leg}`] = brown
		colours[`LegLine{side}{leg}`] = black
	end
end
BullAntModel.colours = table.freeze(colours)

-- Played once on each mandible snap in the flee (Wylie: 131727399246401).
BullAntModel.snapSound = "bullAntSnap"
-- Studs above the model's top for the name label.
BullAntModel.labelGap = 1
-- Tag on each bull ant's root part, so the client animates it.
BullAntModel.tag = "BullAntModel"

return table.freeze(BullAntModel)
