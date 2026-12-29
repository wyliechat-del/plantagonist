--[[
	NPC plants that wander, eat and fight so small playtests feel busy.
]]

local Npc = {}

-- Bot plants on or off. Off from build 26O to 28 while the creatures were
-- tested; back on in build 29; off again in build 36D for testing (Wylie);
-- on again in build 39, to try the power ups on; off in build 40, as the
-- test arena's plants stood in for them (Config/TestArena, Wylie); on again
-- in build 50, for playtests with real players; off in build 53 (test arena);
-- on again in build 54; off since build 56, until Wylie ends the test mode.
-- The chameleon placement test (Creatures.chameleon.everyPerch) also keeps
-- them off. While they are off, all food counts towards level 6
-- (Plants.addRings), as there may be no other plant to bite, and the Golden
-- Apple is there (Config/Pickups.goldenApple).
Npc.botsOn = false

-- The server adds NPC plants until players plus NPCs reach this number.
Npc.targetPlants = 8
-- NPCs never go above this level, so they stay beatable. They don't root.
Npc.maxLevel = 5

-- Seconds between decisions.
Npc.thinkEverySeconds = 0.5

-- What an NPC notices, in studs.
Npc.sightDistance = 60
-- An NPC flees plants at least this many levels bigger than itself.
Npc.fleeLevelGap = 2
-- An NPC hunts plants at least this many levels smaller than itself.
Npc.huntLevelGap = 1
-- Chance per decision that an NPC uses a loaded power up on its target.
Npc.powerUpChance = 0.3
-- Before each attack on a plant (bite or power up), once the target is in
-- reach and the NPC's bite cooldown is over, the NPC waits a random time
-- between these (seconds), so it can be fought in melee (build 25). A
-- target that leaves reach during the wait isn't attacked.
Npc.attackWaitMin = 0.25
Npc.attackWaitMax = 0.75
-- Seconds between reach checks while an NPC hunts a plant.
Npc.fightCheckSeconds = 0.1

-- A bot that tries to move but gets no further than `stuckStuds` for
-- `stuckSeconds` turns `stuckTurnDegrees` and walks that way for
-- `detourSeconds`, then goes on with what it was doing (build 35, Wylie). If
-- it is stuck again within `stuckMemory` seconds it turns that much more.
Npc.stuckStuds = 1.5
Npc.stuckSeconds = 3
Npc.stuckTurnDegrees = 30
Npc.detourSeconds = 1.5
Npc.stuckMemory = 6

Npc.names = table.freeze({
	"Sprouty",
	"Chompers",
	"Mossy",
	"Fernando",
	"Snapdragon",
	"Leafy",
	"Thistle",
	"Basil",
})

return table.freeze(Npc)
