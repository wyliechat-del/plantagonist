--[[
	NPC plants that wander, eat and fight so small playtests feel busy.
]]

local Npc = {}

-- Bot plants on or off. Off from build 26O to 28 while the creatures were
-- tested; back on in build 29 (Wylie). The chameleon placement test
-- (Creatures.chameleon.everyPerch) also keeps them off.
Npc.botsOn = true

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
