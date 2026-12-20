--[[
	The bombardier beetle model (imported by Wylie into ServerStorage as
	`model`, from models/creatures/BombardierBeetle.glb, build 26P). Model
	space is studs before scaling, +y up, front (the head) -z, the ground
	at y 0. The moves, colours, squirt and flight numbers and size are in
	Config/BombardierBeetleMoves (generated from BombardierBeetle.json by
	scripts/models/bombardier_beetle_config.py).

	Normal movement (Wylie): a six leg walk, googly eyes, a smile, the wing
	cases cracking open a little each step. Flee (Creatures.frightFly): it
	spins its rear to the plant, squirts a stream of orange liquid fire at
	it (no damage) with `squirtSound`, frowns, opens its wing cases and
	flies up and away, then lands.
]]

local BombardierBeetleModel = {}

BombardierBeetleModel.model = "BombardierBeetle"
BombardierBeetleModel.body = "Body"
-- The game scale: 1, the size the previews and the walk were drawn at,
-- so at the game's 2 studs a second its feet don't slide (build 26Q,
-- Wylie OK to make it bigger; was 0.8).
BombardierBeetleModel.scale = 1
-- Parts at the front (-z) and on the right (+x), used to find which way
-- Studio's import faced the model.
BombardierBeetleModel.frontPart =
	table.freeze({ name = "Head", centre = table.freeze({ 0, 0.78, -1.32 }) })
BombardierBeetleModel.rightPart =
	table.freeze({ name = "LegR1", centre = table.freeze({ 0.804, 0.512, -1.256 }) })
-- Studio's import turns models round (degrees about up); as for the skunk.
BombardierBeetleModel.importTurn = 180
-- How fast the model turns to the way the server faces it (degrees a
-- second): the spin to put its rear to the plant, as the skunk's.
BombardierBeetleModel.turnSpeed = 600
-- Drops are only made for beetles within this distance of the camera.
BombardierBeetleModel.dropDistance = 160
-- Played once when the squirt starts (Sounds.ids); not if this player
-- first sees the beetle more than `lateSoundSeconds` into its squirt.
BombardierBeetleModel.squirtSound = "flameThrower"
BombardierBeetleModel.lateSoundSeconds = 0.2
-- Studs above the model's top for the name label.
BombardierBeetleModel.labelGap = 1
-- Tag on each beetle's root part, so the client animates it.
BombardierBeetleModel.tag = "BombardierBeetleModel"

return table.freeze(BombardierBeetleModel)
