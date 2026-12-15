--[[
	The eel model (imported by Wylie into ServerStorage as `model`, from
	models/creatures/Eel.glb, build 26G). Model space is studs before
	scaling, +y up, front (the snout) -z, the body's bottom at y 0. The
	moves, the flee timings and the model's size are in Config/EelMoves
	(generated from Eel.json by scripts/models/eel_config.py).

	Normal movement: the S wave, the jaw opening and shutting on its own
	clock, the side fins paddling. In the river it swims at the surface
	with its back, fin and eyes out of the water (Wylie). Flee: it leaps
	up in an arch while it moves straight away from the plant, then swims
	away fast (EelMoves). A flee may carry it out of the water; on land it
	wriggles back to the nearest water or swamp (Wylie, build 26G).
]]

local EelModel = {}

EelModel.model = "Eel"
EelModel.body = "Head"
-- The game scale: 1, the size Wylie approved in the previews (about 10
-- studs snout to tail).
EelModel.scale = 1
-- The model point (studs, before scaling) that sits over the middle of
-- the eel's hit block (a Large block): the body's bottom, just behind the
-- head, so the head and the front of the body are what you aim at.
EelModel.blockCentre = table.freeze({ 0, 0, 1 })
-- A part at the front (-z) of the head's middle, used to find which way
-- Studio's import faced the model. The eel is the same on both sides, so
-- it needs no part on the right.
EelModel.frontPart = table.freeze({ name = "Pupils", centre = table.freeze({ 0, 0.95, -0.949 }) })
-- Studio's import turns models round (degrees about up); as for the fly.
EelModel.importTurn = 180
-- Parts only for the preview pictures; removed in the game.
EelModel.previewOnly = table.freeze({ PreviewGround = true, PreviewMarks = true })
-- Studs above the model's top for the name label.
EelModel.labelGap = 1

-- In water, the model height (studs, before scaling, from the body's
-- bottom) that sits at the water's surface: the body's middle, so the
-- back, the fin and the eyes stay out of the water.
EelModel.waterline = 0.48
-- On land, on terrain grass with blades (this material), it lies on top
-- of the blades, `grassLift` studs up (Wylie, build 26H: not sunk into
-- the grass; 1 is a guess at the blades' height). On the plain strip by
-- the water and in the swamp mud it lies on the ground.
EelModel.grassMaterial = "LeafyGrass"
EelModel.grassLift = 1
-- How fast (studs a second) the eel sinks to the ground or rises to the
-- surface when it goes between land and water, so it doesn't jump.
EelModel.settleSpeed = 3

-- Out of the water (after a flee): it wriggles back at `wriggleSpeed`
-- studs a second, its S wave running `wriggleWaveRate` times as fast as
-- in the water. It heads for the nearest water or swamp, looked for in
-- rings `searchStep` studs apart, out to `searchRadius`, at
-- `searchDirections` spots a ring.
EelModel.wriggleSpeed = 2
EelModel.wriggleWaveRate = 2
EelModel.searchStep = 2
EelModel.searchRadius = 40
EelModel.searchDirections = 16

-- The swim eases out over `blendSeconds` as the flee starts and back in
-- as it ends.
EelModel.blendSeconds = 0.2

-- Tag on each eel's root part, so the client animates it.
EelModel.tag = "EelModel"

return table.freeze(EelModel)
