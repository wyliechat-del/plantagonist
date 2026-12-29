--[[
	The power up test arena (build 40, Wylie): one plant of each level stands
	round the safe field, rooted to its spot, with a random set of attack and
	defence power ups that come back as soon as they are used. What each one
	holds is written above it.

	For normal play set `on` to false here and `botsOn` to true in Config/Npc.
	While the bots are off, the Golden Apple is there too.
]]

local TestArena = {}

-- Off from build 50, for playtests with real players; on for build 53, to see
-- the attack panel's Venom splash (Wylie); off again in build 54. On since
-- build 56, until Wylie ends the test mode.
TestArena.on = true

-- One plant each: its level, where it stands round the safe field (degrees,
-- 0 = +X, towards +Z) and how many studs outside the field's edge. It looks
-- straight out, so its back can be reached from the field's side. The spots
-- keep off the 12 ways into the field and the Golden Apple; the two big ones
-- have the widest gaps between ways in.
TestArena.posts = table.freeze({
	table.freeze({ level = 1, angle = 56.25, out = 12 }),
	table.freeze({ level = 2, angle = 101.25, out = 12 }),
	table.freeze({ level = 3, angle = 236.25, out = 13 }),
	table.freeze({ level = 4, angle = 303.75, out = 14 }),
	table.freeze({ level = 5, angle = 0, out = 18 }),
	table.freeze({ level = 6, angle = 180, out = 24 }),
})

-- No tree or cactus grows within this many studs of a spot.
TestArena.clear = 14

-- One fruit of every power up (build 42, Wylie), scattered between the plants
-- and placed the same way: off the ways into the field and out of reach of the
-- plants' attacks. One is back `fruitRefillSeconds` after it is eaten, and no
-- tree or cactus grows within `fruitClear` studs.
TestArena.fruit = table.freeze({
	table.freeze({ powerUp = "spider", angle = 11.25, out = 9 }),
	table.freeze({ powerUp = "wasp", angle = 33.75, out = 8 }),
	table.freeze({ powerUp = "toad", angle = 33.75, out = 24 }),
	table.freeze({ powerUp = "bee", angle = 78.75, out = 9 }),
	table.freeze({ powerUp = "bullAnt", angle = 123.75, out = 8 }),
	table.freeze({ powerUp = "snake", angle = 146.25, out = 8 }),
	table.freeze({ powerUp = "snail", angle = 146.25, out = 24 }),
	table.freeze({ powerUp = "mantis", angle = 168.75, out = 9 }),
	table.freeze({ powerUp = "eel", angle = 191.25, out = 9 }),
	table.freeze({ powerUp = "chameleon", angle = 213.75, out = 8 }),
	table.freeze({ powerUp = "skunk", angle = 213.75, out = 24 }),
	table.freeze({ powerUp = "bombardierBeetle", angle = 258.75, out = 9 }),
	table.freeze({ powerUp = "bat", angle = 281.25, out = 9 }),
	table.freeze({ powerUp = "blowfish", angle = 326.25, out = 8 }),
	table.freeze({ powerUp = "centipede", angle = 326.25, out = 24 }),
	table.freeze({ powerUp = "stickInsect", angle = 348.75, out = 9 }),
})
TestArena.fruitRefillSeconds = 3
TestArena.fruitClear = 6

-- Seconds between looks at each plant: its slots are filled again, and it
-- attacks a player in reach.
TestArena.checkSeconds = 0.1
-- Seconds from one of its attacks to the next. Longer than a Strangle holds,
-- so there is time to get away.
TestArena.attackEverySeconds = 6
-- A player has been in reach this long before the first attack.
TestArena.firstAttackSeconds = 1.5
-- Seconds after it last lost rings until it is back at its own level.
TestArena.regrowSeconds = 5

-- The ground is looked for from this many studs up, so that the plants stand
-- on the terrain's grass, which can answer late while the map is built.
TestArena.lookFrom = 10

-- The writing above the plants: pixels, and the studs it is seen from.
TestArena.label = table.freeze({ width = 340, height = 72, farStuds = 120 })

return table.freeze(TestArena)
