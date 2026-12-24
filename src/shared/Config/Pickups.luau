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

-- Pickups land within this many studs of where they drop.
Pickups.scatterRadius = 6
-- They land inside the arena, where plants can get to them (build 35, Wylie:
-- some fell over the edge fence): a spot with no wall or pen fence in the
-- way and no more than `scatterRise` studs over the ground it came from. The
-- best of `scatterTries` random spots, or right where it dropped.
Pickups.scatterTries = 12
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
-- and fruit in 36C, Wylie): a plant's feet must be no more than this many
-- studs over what the pickup lies on, so flying, jumping or being tossed over
-- one does nothing. It leaves room for a slope.
Pickups.feetHeight = 1.5
-- A pickup on a riverbed counts as lying at the water's surface, so swimming
-- plants can still eat it. Water is looked for this many studs over it.
Pickups.waterLookUp = 20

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
	size = 4,
	colour = table.freeze({ 255, 205, 40 }),
	rings = 10,
	refillSeconds = 1,
	clear = 20,
})

-- Seconds between touch checks on the server.
Pickups.checkEverySeconds = 0.2

return table.freeze(Pickups)
