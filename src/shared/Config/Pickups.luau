--[[
	Things on the ground that a plant eats by touching: nuts, fruit and cow poo.
]]

local Pickups = {}

-- Seconds before an uneaten pickup disappears.
Pickups.nutLifetime = 30
Pickups.fruitLifetime = 45
Pickups.pooLifetime = 90

-- Seconds after landing before a pickup can be eaten, so a bitten plant
-- doesn't swallow its own nuts and fruit straight back.
Pickups.readyDelay = 1

-- Nuts and fruit land between these many studs from where they drop: out of
-- reach of the plant that lost them and the one that hit it (build 39, Wylie:
-- at 0 to 6 they were picked up at once).
Pickups.scatterFrom = 12
Pickups.scatterRadius = 24
-- They land inside the arena, where plants can get to them (build 35, Wylie:
-- some fell over the edge fence): a spot with no wall or pen fence in the
-- way and no more than `scatterRise` studs over the ground it came from. The
-- first good one of `scatterTries` random spots; the last third of them may be
-- nearer than `scatterFrom`, for tight places. Or right where it dropped.
Pickups.scatterTries = 24
Pickups.scatterRise = 3

-- Rings for eating a fruit (on top of the power up it carries).
Pickups.ringsPerFruit = 1

-- How close (in studs, on top of the plant's size) counts as touching.
Pickups.touchDistance = 3

-- Fruit sitting up on a deck (the forest trees' fruit) is only touched by a
-- plant whose middle is within `raisedTouchShare` of its height from the
-- fruit, so a plant under the deck can't eat it through the planks.
Pickups.raisedTouchShare = 0.75

-- Everything here is only touched at ground level (cow poo in build 36B, nuts
-- and fruit in 36C, Wylie), so flying, jumping or being tossed over one does
-- nothing. A plant must have something to stand on no more than `feetHeight`
-- studs under its feet, and its feet no more than `levelHeight` over the
-- ground the pickup was put on. The second is roomy because the ground ray
-- can miss terrain grass, which stands about 2 studs higher (build 36E: no
-- plant's feet were ever low enough to eat the Golden Apple).
Pickups.feetHeight = 1.5
Pickups.levelHeight = 5

-- Size across of a fruit.
Pickups.fruitSize = 1.6

-- The Golden Apple (build 36E, Wylie): a yellow ball for growing fast while
-- testing. Only there while the bot plants are off (Config/Npc.botsOn). It
-- stands at (x, z), just outside the safe field's forest exit, and is back
-- `refillSeconds` after it is eaten. No tree grows within `clear` studs. A
-- plant that is still changing can't eat it, so each change plays to its end.
Pickups.goldenApple = table.freeze({
	name = "Golden Apple",
	x = -70,
	z = 70,
	size = 2,
	colour = table.freeze({ 255, 205, 40 }),
	rings = 10,
	refillSeconds = 3,
	clear = 20,
	-- The ground is looked for from `lookFrom` studs up, every `lookSeconds`
	-- until the terrain grass answers, `lookTries` times at most.
	lookFrom = 10,
	lookSeconds = 0.5,
	lookTries = 20,
})

-- Seconds between touch checks on the server.
Pickups.checkEverySeconds = 0.2

return table.freeze(Pickups)
