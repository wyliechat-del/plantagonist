--[[
	The cow model (imported by Wylie into ServerStorage as `model`, from
	models/creatures/Cow.glb, build 26Q). Model space is studs before
	scaling, +y up, front (the muzzle) -z, the ground at y 0. The moves,
	colours and size are in Config/CowMoves (generated from Cow.json by
	scripts/models/cow_config.py).

	Wylie's cow, after the "Cow Up A Tree" sculpture: a blocky white body
	with black geometric blocks, pink udder, blocky head with black eyes
	(with glints) on black blocks. Moves: a four beat walk; in the 3 s
	stop the tail swooshes and the ears wiggle; held by a plant it is
	upside down, legs waving, tail flopped over. How cows walk is in
	Creatures.cows and Rules/Cows.
]]

local CowModel = {}

CowModel.model = "Cow"
CowModel.body = "Body"
-- The game scale: 1.5 (Wylie, build 26U: back to build 26S's 150% of the
-- preview, about 8.5 studs long and 6 tall; 1.35 in 26T and 2 in 26R
-- weren't right, 1 before). The hit block (Creatures.cows.blockSize)
-- scales with it. The walk loop is played slower to match (Controllers/Cows).
CowModel.scale = 1.5
-- Parts at the front (-z) and on the right (+x), used to find which way
-- Studio's import faced the model.
CowModel.frontPart = table.freeze({ name = "Muzzle", centre = table.freeze({ 0, 2.68, -2.88 }) })
CowModel.rightPart = table.freeze({ name = "LegRF", centre = table.freeze({ 0.75, 1.025, -1.2 }) })
-- Studio's import turns models round (degrees about up); as for the skunk.
CowModel.importTurn = 180
-- How fast the model turns to the way the server faces it (degrees a
-- second), so a turn at a corner of its way home isn't a snap.
CowModel.turnSpeed = 240
-- The moo (Sounds.ids) played once as each stop starts (build 26R), not
-- if this player first sees the stop later than `lateMooSeconds` into it.
CowModel.moo = "cow"
CowModel.lateMooSeconds = 0.5
-- Studs above the model's top for the name label.
CowModel.labelGap = 1
-- Tag on each cow's root part, so the client animates it.
CowModel.tag = "CowModel"
-- Attributes on the root: `CowMode` ("walk", "pause", "held" or "sit"),
-- `CowModeStart` (server time it began) and `CowPhase` (its own walk
-- phase, so the cows don't all step together).

return table.freeze(CowModel)
