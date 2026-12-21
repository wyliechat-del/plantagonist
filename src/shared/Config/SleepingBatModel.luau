--[[
	The sleeping bat (build 27D, Wylie): the flying bat's design hanging
	upside down by its feet, its wings wrapped round its body. Imported by
	Wylie into ServerStorage as `model`, from models/creatures/SleepingBat.glb
	(the flying bat is "Bat"). Model space is studs before scaling, +y up,
	front (the face) -z, the feet at the origin and the bat hanging below.
	The moves, colours and size are in Config/SleepingBatMoves (generated
	from SleepingBat.json by scripts/models/sleeping_bat_config.py).

	It rocks a little from its feet every 5 s and stretches its wings out a
	little once every 15 s. It makes no sound, gives Fly when eaten and is
	back in the same spot a few seconds later, as the sleeping bats before.
	Where they hang: the forest roosts (Map.Forest.roosts, the tall tree's
	tuft) and the Hills cave (Map.Hills.caveBats).
]]

local SleepingBatModel = {}

SleepingBatModel.model = "SleepingBat"
SleepingBatModel.body = "Body"
SleepingBatModel.scale = 1
-- Parts at the front (-z) and on the right (+x), used to find which way
-- Studio's import faced the model.
SleepingBatModel.frontPart =
	table.freeze({ name = "Snout", centre = table.freeze({ 0, -2.25, -0.786 }) })
SleepingBatModel.rightPart =
	table.freeze({ name = "WingR", centre = table.freeze({ 0.367, -1.4, 0 }) })
-- Studio's import turns models round (degrees about up); as for the bat.
SleepingBatModel.importTurn = 180
-- Studs below the model's lowest point for the name label.
SleepingBatModel.labelGap = 1
-- Tag on each sleeping bat's root part, so the client animates it.
SleepingBatModel.tag = "SleepingBatModel"
-- Attributes on the root: `SleepingBatOrigin`, `SleepingBatSigns`,
-- `SleepingBatScale` (model space to the root's) and `SleepingBatPhase`
-- (its own clock offset, so they don't all rock together).

return table.freeze(SleepingBatModel)
