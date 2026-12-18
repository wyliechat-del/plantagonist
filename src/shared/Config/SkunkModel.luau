--[[
	The skunk model (imported by Wylie into ServerStorage as `model`, from
	models/creatures/Skunk.glb, build 26O). Model space is studs before
	scaling, +y up, front (the nose) -z, the ground at y 0. The moves,
	colours, puff numbers and size are in Config/SkunkMoves (generated
	from Skunk.json by scripts/models/skunk_config.py).

	Normal movement (Wylie): a trot with a 40% see-through orange cloud
	trailing behind. Flee: it spins tail to the plant
	(Creatures.frightCoil faceAway), lifts its tail and squirts a stream
	of orange cloud at the plant (no damage), playing `spraySound`.
]]

local SkunkModel = {}

SkunkModel.model = "Skunk"
SkunkModel.body = "Body"
-- The game scale: 1, the size Wylie approved in the previews (about 5.3
-- studs from the nose to the back of the tail).
SkunkModel.scale = 1
-- Parts at the front (-z) and on the right (+x), used to find which way
-- Studio's import faced the model.
SkunkModel.frontPart = table.freeze({ name = "Nose", centre = table.freeze({ 0, 1.57, -2.2 }) })
SkunkModel.rightPart =
	table.freeze({ name = "LegRF", centre = table.freeze({ 0.36, 0.413, -0.495 }) })
-- Studio's import turns models round (degrees about up); as for the fly.
SkunkModel.importTurn = 180
-- How fast the model turns to the way the server faces it (degrees a
-- second): the spin to put its tail to the plant takes
-- SkunkMoves.spinSeconds for half a turn.
SkunkModel.turnSpeed = 600
-- It counts as walking (and leaves its trail) above this speed (studs a second).
SkunkModel.trailMinSpeed = 0.5
-- Puffs are only made for skunks within this distance of the camera.
SkunkModel.puffDistance = 160
-- Played once when the spray starts (Sounds.ids); not if this player
-- first sees the skunk more than `lateSoundSeconds` into its spray.
SkunkModel.spraySound = "skunkSpray"
-- Played with it (Wylie, build 26P).
SkunkModel.fartSound = "skunkFart"
SkunkModel.lateSoundSeconds = 0.2
-- Studs above the model's top for the name label.
SkunkModel.labelGap = 1
-- Tag on each skunk's root part, so the client animates it.
SkunkModel.tag = "SkunkModel"

return table.freeze(SkunkModel)
